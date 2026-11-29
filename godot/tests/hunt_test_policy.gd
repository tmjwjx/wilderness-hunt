extends RefCounted

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Equipment = preload("res://scripts/hunt_equipment.gd")
const PREDICT := 0.30
const STEERING_DIRECTIONS := 16
const STARTER_DRY_ROUTES := [1, 1, 0]

var allowed_weapon_families: Array[String] = []
var _directions: Array[Vector2] = []


func _init() -> void:
	for index in range(STEERING_DIRECTIONS):
		_directions.append(Vector2.from_angle(TAU * index / STEERING_DIRECTIONS))
	_directions.append(Vector2.ZERO)


func starter_route(region: int, camp: int, fork: int, choice_count: int) -> int:
	if region == 0 and fork < STARTER_DRY_ROUTES.size():
		return STARTER_DRY_ROUTES[fork]
	return (region + camp + 1) % choice_count


func route_decision(combat: Combat) -> Dictionary:
	var kit := _loadout_coverage(combat)
	var terrain := String(combat.region().terrain)
	var decisions: Array[Dictionary] = []
	var best := -INF
	var choice := 0
	for index in range(combat.route_options.size()):
		var route := combat.route_options[index]
		var pool := _next_enemies(combat, route)
		var risk := _field_risk(pool, kit)
		var health := float(combat.player.hp) / combat.player.max_hp
		var space := _approach_value(combat, index, route, terrain, kit)
		var stock := _route_stock_value(combat, route, pool, terrain, kit)
		var cache: Dictionary = route.get("field_cache", {})
		var supplies := float(route.loot_bonus) * 0.48 + float(cache.get("materials", 0)) * 0.13
		supplies += float(cache.get("heal", 0)) * 0.18 * (1.0 - health)
		var score := space + stock + supplies - risk * lerpf(15.0, 11.0, health)
		decisions.append({
			"id": route.id, "score": snappedf(score, 0.01), "risk": snappedf(risk, 0.01),
			"space": snappedf(space, 0.01), "stock": snappedf(stock, 0.01), "supplies": snappedf(supplies, 0.01),
		})
		if score > best:
			best = score
			choice = index
	return {
		"index": choice, "terrain": terrain, "wave": combat.wave + 1,
		"kit": combat.weapons.duplicate(), "options": decisions,
	}


func _next_enemies(combat: Combat, route: Dictionary = {}) -> Array[int]:
	var pool: Array[int] = []
	for index in range(combat.wave + 1, mini(combat.wave + 3, combat.wave_count())):
		pool.append_array(combat._spawn_pool(index))
		if route.has("bonus_kind"):
			for _weight in range(3):
				pool.append(int(route.bonus_kind))
	return pool


func _loadout_coverage(combat: Combat) -> Dictionary:
	var kit := {"armor": 0.0, "crowd": 0.0, "reach": 0.0, "quick": 0.0}
	for slot in range(combat.weapons.size()):
		var id := combat.weapons[slot]
		if id.is_empty():
			continue
		var roles := _weapon_coverage(Catalog.WEAPONS[id], combat.weapon_passive_stats(slot))
		for role in kit:
			kit[role] += roles[role]
	return kit


func _weapon_coverage(spec: Dictionary, stats: Dictionary) -> Dictionary:
	var power := sqrt(float(stats.damage) / maxf(float(stats.interval), 0.1) / 55.0)
	var roles := {"armor": 0.0, "crowd": 0.0, "reach": 0.0, "quick": 0.0}
	match String(spec.mode):
		"pierce":
			roles.armor = power * 1.10
			roles.crowd = power * (0.30 + minf(0.43, 0.11 * float(stats.get("targets", 1))))
			roles.reach = power * minf(float(stats.range) / 400.0, 0.68)
		"slam", "strip":
			roles.armor = power * 1.94
			roles.crowd = power * 0.85
		"sweep":
			roles.crowd = power * 1.13
			roles.quick = power * 0.44
		"zone":
			roles.crowd = power * minf(1.75, 1.15 + float(stats.get("area", 0.0)) / 240.0)
			roles.reach = power * minf(float(stats.range) / 500.0, 0.57)
		"projectile":
			roles.reach = power * minf(float(stats.range) / 375.0, 1.38)
			roles.quick = power * minf(1.12, 0.52 / float(stats.interval))
			roles.crowd = power * minf(0.75, 0.14 * (float(stats.get("targets", 1)) + float(stats.get("shots", 1)) - 2.0))
	return roles


func _field_risk(pool: Array[int], kit: Dictionary) -> float:
	var risk := 0.0
	for kind in pool:
		risk += _enemy_pressure(Catalog.enemy(kind), kit)
	return risk / maxf(1.0, pool.size())


func _enemy_pressure(enemy: Dictionary, kit: Dictionary) -> float:
	var burden := pow(maxf(0.4, float(enemy.hp) / 35.0), 0.43) * pow(float(enemy.damage) / 13.0, 0.48)
	if enemy.tier == "elite":
		burden *= 1.21
	match String(enemy.behavior):
		"armor":
			return burden * 1.08 / (1.0 + kit.armor * 0.78 + kit.crowd * 0.12)
		"dash", "leap", "elite_dash", "elite_leap":
			return burden * 1.31 / (1.0 + kit.quick * 0.43 + kit.reach * 0.23 + kit.crowd * 0.18)
		"throw", "elite_throw":
			return burden * 1.37 / (1.0 + kit.reach * 0.47 + kit.quick * 0.21)
		_:
			return burden * 0.79 / (1.0 + kit.crowd * 0.56 + kit.armor * 0.15)


func _approach_value(combat: Combat, index: int, route: Dictionary, terrain: String, kit: Dictionary) -> float:
	var cross_room: bool = route.get("spawn_axis", "") == "horizontal"
	var approach := combat.size.x if cross_room else combat.size.y
	var value := clampf(approach / 750.0 - 0.80, -0.27, 0.68)
	match terrain:
		"roots":
			value += 0.22 * minf(2.0, kit.crowd) + (0.18 if cross_room else 0.0)
		"mud":
			value += 0.25 * minf(2.1, kit.reach) - (0.27 if not cross_room and kit.reach < 1.0 else 0.0)
		"fissure":
			value += 0.23 * minf(2.0, kit.quick + kit.reach)
			var interval := float(combat._wave_spec(combat.wave + 1).interval)
			value += _fissure_escape_span(combat, index, cross_room) / 185.0 * minf(1.4, 0.95 / interval)
		"dust":
			value += 0.16 * minf(2.0, kit.armor) * (1.0 if cross_room else 0.0)
	return value


func _fissure_escape_span(combat: Combat, route_index: int, cross_room: bool) -> float:
	# Generate only the next arena's fixed terrain in an isolated model. Never
	# advance or consult the live run's RNG, purchases or future spawns.
	var layout := Combat.new()
	layout.region_index = combat.region_index
	layout.wave = combat.wave + 1
	layout.size = combat.size
	layout._route_chosen_after = layout.wave
	layout._chosen_route = route_index
	layout._prepare_hazards()
	var origin := combat.size * 0.5
	var perpendicular := Vector2.DOWN if cross_room else Vector2.RIGHT
	var limit := origin.dot(perpendicular) - Combat.EDGE
	var open_span := 0.0
	for sign in [-1.0, 1.0]:
		for distance in range(24, floori(limit) + 1, 24):
			var point: Vector2 = origin + perpendicular * distance * sign
			if layout.hazards.any(func(hazard: Dictionary): return hazard.rect.grow(Combat.HUNTER_CONTACT_RADIUS).has_point(point)):
				break
			open_span += 24.0
	return open_span


func _route_stock_value(combat: Combat, route: Dictionary, pool: Array[int], terrain: String, kit: Dictionary) -> float:
	var id := String(route.feature_weapon)
	if not _weapon_allowed(id):
		return 0.0
	var spec: Dictionary = Catalog.WEAPONS[id]
	var price := roundi(float(spec.price) * (1.0 + Combat.CAMP_PRICE_GROWTH * combat.wave))
	if combat.materials < price:
		return 0.0
	var first_empty := combat.weapons.find("")
	var candidate := _weapon_coverage(spec, combat.weapon_preview(id, 1, first_empty))
	if first_empty < 0 and id in combat.weapons:
		return 0.0
	var gap := _role_gap(pool, terrain, kit, candidate)
	return gap * (2.2 if first_empty >= 0 else 0.85)


func _role_gap(pool: Array[int], terrain: String, kit: Dictionary, candidate: Dictionary) -> float:
	var armor := 0.0
	var crowd := 0.0
	var reach := 0.0
	var quick := 0.0
	for kind in pool:
		var enemy := Catalog.enemy(kind)
		match String(enemy.behavior):
			"armor": armor += 1.0
			"throw", "elite_throw": reach += 1.0
			"dash", "leap", "elite_dash", "elite_leap": quick += 1.0
			_: crowd += 1.0
	var total := maxf(1.0, pool.size())
	var reach_margin := 0.16 if terrain in ["mud", "fissure"] else 0.0
	var crowd_margin := 0.19 if terrain == "roots" else 0.0
	return (
		armor / total * candidate.armor / (1.0 + kit.armor)
		+ (crowd / total + crowd_margin) * candidate.crowd / (1.0 + kit.crowd)
		+ (reach / total + reach_margin) * candidate.reach / (1.0 + kit.reach)
		+ quick / total * candidate.quick / (1.0 + kit.quick)
	)


func shop(combat: Combat, purchases: Array[String], consider_field := false) -> void:
	if combat.player.hp + combat.recovery_amount() <= combat.player.max_hp + 12 and combat.heal():
		purchases.append("heal@" + str(combat.wave + 1))
	var field: Array[int] = []
	if consider_field:
		field = _next_enemies(combat)
	var terrain := String(combat.region().terrain)
	for _slot in range(Combat.SLOT_COUNT):
		var empty := combat.weapons.find("")
		if empty < 0:
			break
		var kit := _loadout_coverage(combat) if consider_field else {}
		var pick := -1
		var score := -INF
		for index in range(combat.offers.size()):
			var offer := combat.offers[index]
			if offer.kind != "weapon" or offer.purchased or not _weapon_allowed(String(offer.id)):
				continue
			if not allowed_weapon_families.is_empty():
				var family := Equipment.family_of(String(offer.id))
				var matching := combat.weapons.filter(func(id: String): return not id.is_empty() and Equipment.family_of(id) == family)
				if matching.size() >= 2:
					continue
			var price := combat.weapon_purchase_cost(index, empty) if consider_field else int(offer.price)
			if price < 0 or price > combat.materials:
				continue
			var data: Dictionary = Catalog.WEAPONS[offer.id]
			var rank := _weapon_score(data, price) - combat.weapons.count(String(offer.id)) * 36.0
			if consider_field:
				var candidate := _weapon_coverage(data, combat.weapon_preview(String(offer.id), 1, empty))
				rank += _role_gap(field, terrain, kit, candidate) * 12.0
			if rank > score:
				pick = index
				score = rank
		if pick < 0 or not combat.buy_offer(pick):
			break
		purchases.append(String(combat.offers[pick].id))
	if combat.player.hp <= combat.player.max_hp * 0.62 and combat.heal():
		purchases.append("heal@" + str(combat.wave + 1))
	if consider_field and combat.weapons.find("") < 0:
		_refit_armor_pressure(combat, field, purchases)
	for _purchase in range(7):
		var priority := -INF
		var selected := -1
		for index in range(combat.offers.size()):
			var offer := combat.offers[index]
			if offer.purchased or int(offer.price) > combat.materials:
				continue
			if offer.kind == "item" and combat.item_purchase_block(String(offer.id), int(offer.price)).is_empty():
				var data := Catalog.item_data(offer.id)
				var rank := _item_score(data, combat)
				if rank > priority:
					selected = index
					priority = rank
		var slot_to_upgrade := -1
		var upgrade_priority := -INF
		for index in range(combat.weapons.size()):
			var cost := combat.upgrade_price(index)
			if cost < 0 or cost > combat.materials:
				continue
			var weapon: Dictionary = Catalog.WEAPONS[combat.weapons[index]]
			var rank := 17.0 + _weapon_score(weapon, cost) * 0.45
			if rank > upgrade_priority:
				upgrade_priority = rank
				slot_to_upgrade = index
		if selected >= 0 and priority > maxf(0.0, upgrade_priority):
			if not combat.buy_offer(selected):
				break
			purchases.append(String(combat.offers[selected].id))
		elif slot_to_upgrade >= 0 and combat.upgrade_weapon(slot_to_upgrade):
			purchases.append("upgrade:" + combat.weapons[slot_to_upgrade])
		elif combat.materials >= 24 and combat.refresh_offers():
			purchases.append("refresh@" + str(combat.wave + 1))
		else:
			break


func _refit_armor_pressure(combat: Combat, pool: Array[int], purchases: Array[String]) -> void:
	if pool.filter(func(kind: int): return Catalog.enemy(kind).behavior == "armor" and Catalog.enemy(kind).tier == "elite").size() * 4 < pool.size():
		return
	var kit := _loadout_coverage(combat)
	var risk := _field_risk(pool, kit)
	var best_gain := 0.16
	var best_offer := -1
	var best_slot := -1
	for index in range(combat.offers.size()):
		var offer := combat.offers[index]
		if offer.kind != "weapon" or offer.purchased or offer.id in combat.weapons:
			continue
		var offered_id := String(offer.id)
		var offered: Dictionary = Catalog.WEAPONS[offered_id]
		if String(offered.mode) not in ["slam", "strip"] or not _weapon_allowed(offered_id):
			continue
		for slot in range(1, combat.weapons.size()):
			var price := combat.weapon_purchase_cost(index, slot)
			if price < 0 or price > combat.materials:
				continue
			var old_roles := _weapon_coverage(Catalog.WEAPONS[combat.weapons[slot]], combat.weapon_passive_stats(slot))
			var new_roles := _weapon_coverage(offered, combat.weapon_preview(offered_id, 1, slot))
			var replaced := kit.duplicate()
			for role in kit:
				replaced[role] += new_roles[role] - old_roles[role]
			var gain := risk - _field_risk(pool, replaced)
			if gain > best_gain:
				best_gain = gain
				best_offer = index
				best_slot = slot
	if best_offer >= 0 and combat.buy_offer(best_offer, best_slot):
		purchases.append("refit:%d:%s@%d" % [best_slot, combat.weapons[best_slot], combat.wave + 1])


func _weapon_allowed(id: String) -> bool:
	return allowed_weapon_families.is_empty() or Equipment.family_of(id) in allowed_weapon_families


func _weapon_score(data: Dictionary, price: int) -> float:
	var ranged := 1.0 if data.mode == "projectile" else 0.8 if data.mode == "zone" else 0.68
	return (float(data.damage) / float(data.interval)) * ranged + minf(float(data.range), 390.0) * 0.10 - price * 0.55


func _item_score(data: Dictionary, combat: Combat) -> float:
	match String(data.stat):
		"armor", "hp", "max_hp": return 67.0
		"damage_scale", "speed", "terrain_armor": return 58.0
		"wave_heal", "elite_heal", "pickup_heal": return 51.0
		"instant_heal": return 62.0 if combat.player.hp < combat.player.max_hp * 0.77 else -50.0
		"interest", "pickup", "frugal_supply": return 42.0 if combat.wave <= 8 else 16.0
		"damage", "rate", "attack_rate", "sustain_speed": return 39.0
		"reach", "hurt_speed", "low_life_armor": return 33.0
		_: return 21.0


func pick_direction(combat: Combat, heading: Vector2, preferred_direction: int) -> Vector2:
	var player_pos := combat.player.position
	var nearest_material := Vector2.INF
	var material_gap_sq := 210.0 * 210.0
	var boss: Combat.Enemy
	for drop in combat.drops:
		var gap := player_pos.distance_squared_to(drop.position)
		if gap < material_gap_sq and not combat._blocking_terrain(player_pos, drop.position).has_area():
			material_gap_sq = gap
			nearest_material = drop.position
	if combat.phase == Combat.Phase.COLLECT:
		return player_pos.direction_to(nearest_material) if nearest_material != Vector2.INF else heading
	for enemy in combat.enemies:
		if Catalog.is_boss(enemy.kind):
			boss = enemy
			break
	var best := -INF
	var move := Vector2.ZERO
	var stride := combat.player.speed * PREDICT
	var short_stride := combat._player_speed_factor(player_pos) * combat.player.speed * (
		PREDICT - Combat.HUNTER_STAGGER_SLOW * minf(combat.player.stagger_left, PREDICT)
	)
	var entries: Array[Vector2] = []
	for item in _directions:
		entries.append(item)
	if nearest_material != Vector2.INF:
		entries.append(player_pos.direction_to(nearest_material))
	for direction in entries:
		var next := _forecast(combat, player_pos, direction, PREDICT, 0.0)
		var midpoint := (player_pos + next) * 0.5
		var long := _forecast(combat, next, direction, PREDICT * 0.72, PREDICT)
		var long_stride := stride * 0.72 * combat._player_speed_factor(next)
		var score := -(direction * short_stride - (next - player_pos)).length() * 2.0
		score -= (direction * long_stride - (long - next)).length() * 0.65
		var edge := minf(minf(next.x, next.y), minf(combat.size.x - next.x, combat.size.y - next.y))
		score -= maxf(0.0, 135.0 - edge) * 1.0
		score += direction.dot(heading) * 13.0 + direction.dot(_directions[preferred_direction]) * 2.5
		if nearest_material != Vector2.INF:
			score += (player_pos.distance_to(nearest_material) - next.distance_to(nearest_material)) * 0.14
		for enemy in combat.enemies:
			var projected := enemy.position + enemy.position.direction_to(player_pos) * enemy.speed * PREDICT
			var danger := minf(next.distance_to(projected), midpoint.distance_to((projected + enemy.position) * 0.5))
			var long_enemy := projected + projected.direction_to(next) * enemy.speed * PREDICT * 0.72
			danger = minf(danger, long.distance_to(long_enemy) + 12.0)
			danger -= enemy.radius + 12.0
			if danger < 110.0 and not (enemy.vulnerable and Catalog.is_boss(enemy.kind)):
				var crowd := (110.0 - danger) / 64.0
				score -= crowd * crowd * (23.0 if Catalog.is_boss(enemy.kind) else 15.5)
			var marked_lane := enemy.uses_locked_lane() and (enemy.attack_bite or not enemy.uses_boss_lane())
			if marked_lane and enemy.attack in [Combat.Attack.WINDUP, Combat.Attack.STRIKE]:
				var near := Geometry2D.get_closest_point_to_segment(next, enemy.position, enemy.attack_target)
				var escape := maxf(0.0, enemy.lane_half_width() + 15.0 - next.distance_to(near))
				score -= escape * (8.0 + enemy.attack_progress * 9.0)
			elif enemy.attack_progress > 0.0 and not enemy.warns_with_fissures():
				if enemy.attack_is_ground:
					var strike_pos := next.lerp(long, clampf((enemy.attack_time - PREDICT) / (PREDICT * 0.72), 0.0, 1.0))
					var escape := maxf(0.0, enemy.attack_range + 22.0 - strike_pos.distance_to(enemy.attack_target))
					score -= escape * (9.0 + enemy.attack_progress * 10.0)
				elif enemy.attack_arc > 0.0:
					var relative := next - enemy.position
					if relative.length() < enemy.attack_range + 14.0 and relative.normalized().dot(enemy.attack_direction) >= cos(enemy.attack_arc * 0.5):
						score -= 180.0 + enemy.attack_progress * 170.0
				else:
					var end := enemy.position + enemy.attack_direction * enemy.attack_range
					var near := Geometry2D.get_closest_point_to_segment(next, enemy.position, end)
					var escape := maxf(0.0, enemy.radius + 25.0 - next.distance_to(near))
					score -= escape * (7.0 + enemy.attack_progress * 9.0)
			elif enemy.attack == Combat.Attack.STRIKE and enemy.uses_boss_lane():
				var near := Geometry2D.get_closest_point_to_segment(next, enemy.position, enemy.attack_target)
				var escape := maxf(0.0, enemy.radius + Combat.HUNTER_CONTACT_RADIUS + 8.0 - next.distance_to(near))
				score -= escape * 11.0
		for hazard in combat.hazards:
			if hazard.rect.grow(16.0).has_point(next) or hazard.rect.grow(10.0).has_point(long):
				if hazard.kind == "fissure" and (hazard.warning or hazard.active):
					score -= 285.0 if hazard.active else 180.0
				elif hazard.kind == "mud" and (hazard.warning or hazard.active):
					score -= 17.0
		if boss != null:
			var distance := next.distance_to(boss.position)
			var wanted := 85.0 if boss.vulnerable else 155.0
			score -= maxf(0, distance - wanted) * (0.44 if boss.vulnerable else 0.21)
		if score > best:
			best = score
			move = direction
	return move


func _forecast(combat: Combat, start: Vector2, direction: Vector2, seconds: float, offset: float) -> Vector2:
	var here := start
	var slice := seconds / 3.0
	for index in range(3):
		var step_time := offset + index * slice
		var stagger := clampf(combat.player.stagger_left - step_time, 0.0, slice)
		var stride := combat.player.speed * combat._player_speed_factor(here) * (slice - Combat.HUNTER_STAGGER_SLOW * stagger)
		here = combat._move_around_terrain(here, direction * stride, Combat.HUNTER_CONTACT_RADIUS)
	return here
