extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const DT := 1.0 / 60.0
const MAX_BOSS_TICKS := 240 * 60
const MAX_HUNT_TICKS := 1200 * 60
const RUN_PROFILES := [
	{"difficulty": 0, "seeds": [97001, 97002, 97003, 97004], "hunters": [0, 0, 0, 0]},
	{"difficulty": 0, "seeds": [97601, 97602, 97603, 97604], "hunters": [1, 2, 1, 2]},
	{"difficulty": 1, "seeds": [97601, 97602, 97603, 97604], "hunters": [1, 2, 1, 2]},
	{"difficulty": 2, "seeds": [97601, 98003, 97603, 97604], "hunters": [1, 2, 1, 2]},
]
const PREDICT := 0.30
const STEERING_DIRECTIONS := 16
var _heading := Vector2.ZERO
var _directions: Array[Vector2] = []

func _initialize() -> void:
	for i in range(STEERING_DIRECTIONS):
		_directions.append(Vector2.from_angle(TAU * i / STEERING_DIRECTIONS))
	_directions.append(Vector2.ZERO)
	_run.call_deferred()


func _run() -> void:
	var clears := 0
	var attempts := 0
	var region_count := Catalog.REGIONS.size()
	var all_difficulties := OS.get_cmdline_user_args().has("--all-difficulties")
	for profile in RUN_PROFILES:
		if profile.difficulty > 0 and not all_difficulties:
			continue
		if profile.seeds.size() != region_count or profile.hunters.size() != region_count:
			printerr("Expected one seed and hunter per hunting ground.")
			quit(1)
			return
		for region in range(region_count):
			attempts += 1
			if _hunt(region, profile.seeds[region], profile.hunters[region], profile.difficulty):
				clears += 1
	print("Deterministic hunt runs cleared: %d/%d" % [clears, attempts])
	quit(0 if clears == attempts else 1)


func _hunt(region: int, seed_number: int, hunter_index: int, difficulty: int) -> bool:
	# The driver reads enemy movement and warnings to choose input. It never
	# overrides health, equipment, currency, wave time, or combat outcomes.
	var combat := Combat.new()
	combat.rng.seed = seed_number
	combat.start(hunter_index, region, difficulty)
	var ticks := 0
	var boss_ticks := 0
	var routes: Array[String] = []
	var camp_count := 0
	var camp_hp: Array[int] = []
	var purchase_log: Array[String] = []
	var preferred_direction := 0
	var last_decision := 0
	_heading = Vector2.DOWN
	print("BEGIN ", Catalog.REGIONS[region].id, " difficulty=", difficulty, " seed=", seed_number)
	while ticks < MAX_HUNT_TICKS and combat.phase in [Combat.Phase.PLAY, Combat.Phase.COLLECT, Combat.Phase.CAMP]:
		if combat.phase == Combat.Phase.CAMP:
			camp_count += 1
			if camp_count >= combat.wave_count():
				break
			camp_hp.append(combat.player.hp)
			if not combat.route_options.is_empty():
				var route_index := (region + camp_count + 1) % combat.route_options.size()
				routes.append(String(combat.route_options[route_index].id))
				if not combat.choose_route(route_index):
					break
			_shop(combat, purchase_log)
			if not combat.continue_hunt():
				break
			preferred_direction = (preferred_direction + 3) % STEERING_DIRECTIONS
			continue
		if combat.wave == combat.wave_count() - 1:
			boss_ticks += 1
			if boss_ticks >= MAX_BOSS_TICKS:
				break
		if ticks - last_decision >= 6:
			_heading = _pick_direction(combat, preferred_direction)
			last_decision = ticks
		combat.step(DT, _heading)
		ticks += 1
	var won := combat.phase == Combat.Phase.WON
	var complete := won and combat.wave == 15 and camp_count == 15 and routes.size() == 3 and boss_ticks > 0
	if not complete:
		printerr("Incomplete hunt: ", Catalog.REGIONS[region].id, " difficulty=", difficulty)
	print("HUNT ", JSON.stringify({
		"region": Catalog.REGIONS[region].id, "difficulty": difficulty, "seed": seed_number, "hunter": Catalog.HUNTERS[hunter_index].id,
		"won": won, "complete": complete, "phase": combat.phase, "wave": combat.wave + 1, "ticks": ticks,
		"virtual_seconds": snappedf(ticks * DT, 0.01), "boss_seconds": snappedf(boss_ticks * DT, 0.01),
		"camps": camp_count, "routes": routes, "camp_hp_before_supplies": camp_hp,
		"hp": combat.player.hp, "materials": combat.materials, "kills": combat.kills,
		"weapons": combat.weapons, "levels": combat.weapon_levels, "purchases": purchase_log, "damage_taken": combat.damage_taken,
	}))
	return complete


func _shop(combat: Combat, purchases: Array[String]) -> void:
	if combat.player.hp + combat.recovery_amount() <= combat.player.max_hp + 12 and combat.heal():
		purchases.append("heal@" + str(combat.wave + 1))
	for _slot in range(Combat.SLOT_COUNT):
		if "" not in combat.weapons:
			break
		var pick := -1
		var score := -INF
		for index in range(combat.offers.size()):
			var offer := combat.offers[index]
			if offer.kind != "weapon" or offer.purchased or int(offer.price) > combat.materials:
				continue
			var data: Dictionary = Catalog.WEAPONS[offer.id]
			var rank := _weapon_score(data, int(offer.price)) - combat.weapons.count(String(offer.id)) * 36.0
			if rank > score:
				pick = index
				score = rank
		if pick < 0 or not combat.buy_offer(pick):
			break
		purchases.append(String(combat.offers[pick].id))
	if combat.player.hp <= combat.player.max_hp * 0.62 and combat.heal():
		purchases.append("heal@" + str(combat.wave + 1))
	for _purchase in range(7):
		var priority := -INF
		var selected := -1
		for index in range(combat.offers.size()):
			var offer := combat.offers[index]
			if offer.purchased or int(offer.price) > combat.materials:
				continue
			if offer.kind == "item":
				var data: Dictionary = Catalog.ITEMS[offer.id]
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


func _pick_direction(combat: Combat, preferred_direction: int) -> Vector2:
	var player_pos := combat.player.position
	var nearest_material := Vector2.INF
	var material_gap_sq := 210.0 * 210.0
	var boss: Combat.Enemy
	for drop in combat.drops:
		var gap := player_pos.distance_squared_to(drop.position)
		if gap < material_gap_sq and not combat._blocking_root(player_pos, drop.position).has_area():
			material_gap_sq = gap
			nearest_material = drop.position
	if combat.phase == Combat.Phase.COLLECT:
		return player_pos.direction_to(nearest_material) if nearest_material != Vector2.INF else _heading
	for enemy in combat.enemies:
		if Catalog.is_boss(enemy.kind):
			boss = enemy
			break
	var best := -INF
	var move := Vector2.ZERO
	var stride := combat.player.speed * PREDICT
	var entries: Array[Vector2] = []
	for item in _directions:
		entries.append(item)
	if nearest_material != Vector2.INF:
		entries.append(player_pos.direction_to(nearest_material))
	for direction in entries:
		var next := combat._move_around_roots(player_pos, direction * stride, 12.0)
		var midpoint := (player_pos + next) * 0.5
		var long := combat._move_around_roots(next, direction * stride * 0.72, 12.0)
		var score := -(direction * stride - (next - player_pos)).length() * 2.0
		score -= (direction * stride * 0.72 - (long - next)).length() * 0.65
		var edge := minf(minf(next.x, next.y), minf(combat.size.x - next.x, combat.size.y - next.y))
		score -= maxf(0.0, 135.0 - edge) * 1.0
		score += direction.dot(_heading) * 13.0 + direction.dot(_directions[preferred_direction]) * 2.5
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
			if enemy.attack_progress > 0.0:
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
