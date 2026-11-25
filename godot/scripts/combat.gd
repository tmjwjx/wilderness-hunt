extends RefCounted

signal phase_changed
signal checkpoint_changed
signal cue_played(cue: StringName)
signal impact(at: Vector2, kind: int, burst: bool)
signal melee_swing(at: Vector2, angle: float, radius: float, arc: float, kind: String)

enum Phase { TITLE, PLAY, PAUSE, COLLECT, CAMP, WON, LOST }
enum EnemyKind { BOAR, RAPTOR, HORNBACK, MOUSE, ELITE_BOAR, ELITE_HORNBACK, BOSS }
enum Attack { SEEK, WINDUP, STRIKE, RECOVER }

const Catalog = preload("res://scripts/hunt_catalog.gd")
const SLOT_COUNT := 4
const OFFER_COUNT := 4
const CAMP_SUPPLY := 6
const CAMP_PRICE_GROWTH := 0.42
const HEAL_PRICE := 3
const HEAL_AMOUNT := 15
const EDGE := 25.0
const COLLECT_TIME := 2.0
const CHECKPOINT_VERSION := 1


class Player:
	var position := Vector2.ZERO
	var angle := -0.6
	var hp := 100
	var max_hp := 100
	var speed := 217.0
	var pickup := 34.0
	var damage_scale := 1.0
	var attack_speed := 1.0
	var armor := 0
	var interest := 0
	var pierce := 0
	var slow := 0.0
	var invincible := 0.0


class Enemy:
	var position: Vector2
	var kind: int
	var hp: int
	var max_hp: int
	var radius: float
	var angle := 0.0
	var hit := 0.0
	var speed: float
	var damage: int
	var behavior: String
	var slowed := 0.0
	var attack := Attack.SEEK
	var attack_time := 0.0
	var attack_progress := 0.0
	var attack_direction := Vector2.RIGHT
	var attack_arc := 0.0
	var attack_range := 0.0
	var vulnerable := false
	var charge_remaining := 0
	var attack_count := 0

	func _init(at: Vector2, type: int, spec: Dictionary) -> void:
		position = at
		kind = type
		hp = int(spec.hp)
		max_hp = hp
		radius = float(spec.radius)
		speed = float(spec.speed)
		damage = int(spec.damage)
		behavior = String(spec.behavior)
		attack_time = 1.15 if type == EnemyKind.BOSS else 0.6


class Spawn:
	var position: Vector2
	var kind: int
	var left := 0.58

	func _init(at: Vector2, type: int) -> void:
		position = at
		kind = type


class Projectile:
	var position: Vector2
	var velocity: Vector2
	var origin: Vector2
	var damage: int
	var passes: int
	var radius: float
	var targets: Array[Enemy] = []
	var left: float

	func _init(at: Vector2, direction: Vector2, power: int, hits: int, reach: float, size: float) -> void:
		position = at
		origin = at
		velocity = direction * 695.0
		damage = power
		passes = hits
		radius = size
		left = reach / velocity.length()


class Drop:
	var position: Vector2
	var amount: int

	func _init(at: Vector2, value: int) -> void:
		position = at
		amount = value


class Zone:
	var position: Vector2
	var radius: float
	var left: float
	var duration: float
	var damage: int
	var slow: float
	var interval: float
	var cooldown := 0.0

	func _init(at: Vector2, spec: Dictionary, power: int, slow_bonus: float) -> void:
		position = at
		radius = float(spec.radius)
		duration = float(spec.get("duration", 1.75))
		left = duration
		damage = power
		slow = float(spec.slow) + slow_bonus
		interval = float(spec.get("tick", 0.4))


var phase := Phase.TITLE
var size := Vector2(1120.0, 620.0)
var player := Player.new()
var wave := 0
var kills := 0
var materials := 0
var seconds_left: float = Catalog.WAVES[0].seconds
var selected_hunter := 0
var weapons: Array[String] = ["", "", "", ""]
var owned_items: Array[String] = []
var offers: Array[Dictionary] = []
var heal_available := false
var route_options: Array[Dictionary] = []
var enemies: Array[Enemy] = []
var spawns: Array[Spawn] = []
var projectiles: Array[Projectile] = []
var drops: Array[Drop] = []
var zones: Array[Zone] = []
var rng := RandomNumberGenerator.new()

var _weapon_cooldowns: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _checkpoint: Dictionary = {}
var _route_chosen_after := 0
var _chosen_route := -1
var _resume_phase := Phase.PLAY
var _spawn_in := 0.0


func _init() -> void:
	rng.randomize()


func start(hunter_index: int = 0) -> void:
	if hunter_index < 0 or hunter_index >= Catalog.HUNTERS.size():
		return
	selected_hunter = hunter_index
	player = Player.new()
	wave = 0
	kills = 0
	materials = 0
	owned_items.clear()
	weapons.fill("")
	weapons[0] = String(Catalog.HUNTERS[selected_hunter].weapon)
	_route_chosen_after = 0
	_chosen_route = -1
	_rebuild_stats()
	player.hp = player.max_hp
	_begin_wave()


func return_to_title() -> void:
	_checkpoint.clear()
	_clear_field()
	offers.clear()
	route_options.clear()
	_set_phase(Phase.TITLE)


func set_size(new_size: Vector2) -> void:
	if new_size.x <= EDGE * 2 or new_size.y <= EDGE * 2:
		return
	var scale := new_size / size
	player.position *= scale
	for bodies in [enemies, spawns, projectiles, drops, zones]:
		for body in bodies:
			body.position *= scale
	for projectile in projectiles:
		projectile.origin *= scale
	size = new_size
	player.position = _limit_player(player.position)


func toggle_pause() -> void:
	if phase in [Phase.PLAY, Phase.COLLECT]:
		_resume_phase = phase
		_set_phase(Phase.PAUSE)
	elif phase == Phase.PAUSE:
		_set_phase(_resume_phase)


func choose_route(index: int) -> bool:
	if phase != Phase.CAMP or index < 0 or index >= route_options.size():
		return false
	_route_chosen_after = wave + 1
	_chosen_route = index
	route_options.clear()
	_stock_offers()
	_write_checkpoint()
	return true


func buy_offer(index: int, slot: int = -1) -> bool:
	if phase != Phase.CAMP or index < 0 or index >= offers.size():
		return false
	var offer := offers[index]
	if offer.purchased or materials < int(offer.price):
		return false
	var id := String(offer.id)
	if offer.kind == "weapon":
		if slot == -1:
			slot = weapons.find("")
		if slot < 0 or slot >= SLOT_COUNT:
			return false
		weapons[slot] = id
	else:
		var old_max := player.max_hp
		owned_items.append(id)
		_rebuild_stats()
		player.hp += player.max_hp - old_max
	materials -= int(offer.price)
	offer.purchased = true
	_write_checkpoint()
	return true


func heal() -> bool:
	if phase != Phase.CAMP or not heal_available or not route_options.is_empty() or materials < HEAL_PRICE or player.hp == player.max_hp:
		return false
	materials -= HEAL_PRICE
	player.hp = mini(player.hp + HEAL_AMOUNT, player.max_hp)
	heal_available = false
	_write_checkpoint()
	return true


func continue_hunt() -> bool:
	if phase != Phase.CAMP or not route_options.is_empty() or wave + 1 >= Catalog.WAVES.size():
		return false
	wave += 1
	_begin_wave()
	return true


func next_wave_summary() -> String:
	var next := wave + 1
	if next >= Catalog.WAVES.size() - 1:
		return "首领 · %s" % String(Catalog.ENEMIES[EnemyKind.BOSS].name)
	if not route_options.is_empty():
		return "查看兽迹，确定下一段的兽群与供货"
	var names := PackedStringArray()
	for kind in _spawn_pool(next):
		var title := String(Catalog.ENEMIES[kind].name)
		if not names.has(title):
			names.append(title)
	return "第 %d 波 · %s" % [next + 1, "、".join(names)]


func step(delta: float, move: Vector2) -> void:
	if phase not in [Phase.PLAY, Phase.COLLECT] or delta <= 0.0:
		return
	player.position = _limit_player(player.position + move.limit_length() * player.speed * delta)
	_collect_drops()
	if phase == Phase.COLLECT:
		seconds_left = maxf(0.0, seconds_left - delta)
		if is_zero_approx(seconds_left):
			_enter_camp()
		return
	_update_spawns(delta)
	_fire(delta)
	_update_projectiles(delta)
	_update_zones(delta)
	_remove_defeated()
	if phase != Phase.PLAY:
		return
	_update_enemies(delta)
	if phase != Phase.PLAY:
		return
	seconds_left = maxf(0.0, seconds_left - delta)
	if is_zero_approx(seconds_left) and not _is_boss_wave():
		enemies.clear()
		spawns.clear()
		projectiles.clear()
		zones.clear()
		seconds_left = COLLECT_TIME
		_set_phase(Phase.COLLECT)


func _rebuild_stats() -> void:
	var hunter: Dictionary = Catalog.HUNTERS[selected_hunter]
	player.max_hp = int(hunter.hp)
	player.speed = float(hunter.speed)
	player.pickup = float(hunter.pickup)
	player.damage_scale = float(hunter.damage_scale)
	player.attack_speed = 1.0
	player.armor = 0
	player.interest = 0
	player.pierce = 0
	player.slow = 0.0
	for id in owned_items:
		var item: Dictionary = Catalog.ITEMS[id]
		var value: float = float(item.value)
		match item.stat:
			"max_hp": player.max_hp += int(value)
			"speed": player.speed += value
			"pickup": player.pickup += value
			"damage_scale": player.damage_scale += value
			"attack_speed": player.attack_speed += value
			"armor": player.armor += int(value)
			"interest": player.interest += int(value)
			"pierce": player.pierce += int(value)
			"slow": player.slow += value


func _set_phase(next: Phase, checkpoint: bool = false) -> void:
	phase = next
	if checkpoint:
		_write_checkpoint()
	phase_changed.emit()


func _clear_field() -> void:
	enemies.clear()
	spawns.clear()
	projectiles.clear()
	drops.clear()
	zones.clear()


func _begin_wave(save_checkpoint: bool = true, play_cue: bool = true) -> void:
	_clear_field()
	offers.clear()
	route_options.clear()
	heal_available = false
	player.position = size * 0.5
	player.invincible = 0.0
	player.angle = -0.6
	_weapon_cooldowns.fill(0.18)
	seconds_left = float(Catalog.WAVES[wave].seconds)
	_spawn_in = 0.15
	if _is_boss_wave():
		enemies.append(Enemy.new(size * Vector2(0.5, 0.15), EnemyKind.BOSS, Catalog.ENEMIES[EnemyKind.BOSS]))
		_spawn_in = 23.0
	_set_phase(Phase.PLAY, save_checkpoint)
	if play_cue:
		cue_played.emit(&"wave")


func _enter_camp() -> void:
	var next := wave + 1
	materials += CAMP_SUPPLY + player.interest + _route_bonus(wave)
	_clear_field()
	offers.clear()
	route_options.clear()
	heal_available = true
	seconds_left = 0.0
	if not _has_route_for(next):
		_route_chosen_after = 0
		_chosen_route = -1
	if Catalog.ROUTES.has(next):
		route_options.assign(Catalog.ROUTES[next])
	else:
		_stock_offers()
	_set_phase(Phase.CAMP, true)
	cue_played.emit(&"upgrade")


func _stock_offers() -> void:
	if _route_chosen_after == wave + 1:
		_add_offer(String(Catalog.ROUTES[_route_chosen_after][_chosen_route].feature_weapon), "weapon")
	elif wave == 0:
		for id in ["sling", "axe", "spear"]:
			_add_offer(id, "weapon")
	if not offers.any(func(offer: Dictionary): return int(offer.price) <= CAMP_SUPPLY):
		var starter_prices := Catalog.WEAPONS.keys().filter(func(id: String): return int(Catalog.WEAPONS[id].price) <= CAMP_SUPPLY)
		for offer in offers:
			starter_prices.erase(offer.id)
		if not starter_prices.is_empty():
			_add_offer(String(starter_prices[rng.randi_range(0, starter_prices.size() - 1)]), "weapon", true)
	if offers.size() < 2:
		_add_random_offers(Catalog.WEAPONS, "weapon", 2 - offers.size())
	_add_random_offers(Catalog.ITEMS, "item", OFFER_COUNT - offers.size())


func _add_random_offers(catalog: Dictionary, type: String, count: int) -> void:
	var pool := catalog.keys()
	for offer in offers:
		pool.erase(offer.id)
	for i in range(mini(count, pool.size())):
		var index := rng.randi_range(0, pool.size() - 1)
		_add_offer(String(pool[index]), type)
		pool.remove_at(index)


func _add_offer(id: String, type: String, starter_price: bool = false) -> void:
	var spec: Dictionary = Catalog.WEAPONS[id] if type == "weapon" else Catalog.ITEMS[id]
	var multiplier := 1.0 if starter_price else 1.0 + wave * CAMP_PRICE_GROWTH
	offers.append({"id": id, "kind": type, "price": roundi(float(spec.price) * multiplier), "purchased": false})


func _has_route_for(wave_index: int) -> bool:
	return _route_chosen_after > 0 and wave_index >= _route_chosen_after and wave_index < _route_chosen_after + 2


func _route_bonus(wave_index: int) -> int:
	return int(Catalog.ROUTES[_route_chosen_after][_chosen_route].loot_bonus) if _has_route_for(wave_index) else 0


func _spawn_pool(wave_index: int) -> Array:
	var pool: Array = Catalog.WAVES[wave_index].pool.duplicate()
	if _has_route_for(wave_index):
		var kind: int = Catalog.ROUTES[_route_chosen_after][_chosen_route].bonus_kind
		pool.append_array([kind, kind, kind])
	return pool


func _is_boss_wave() -> bool:
	return wave == Catalog.WAVES.size() - 1


func _limit_player(position: Vector2) -> Vector2:
	return position.clamp(Vector2(EDGE, EDGE), size - Vector2(EDGE, EDGE))


func _collect_drops() -> void:
	for i in range(drops.size() - 1, -1, -1):
		if player.position.distance_squared_to(drops[i].position) <= player.pickup * player.pickup:
			materials += drops[i].amount
			drops.remove_at(i)


func _plan_spawn() -> void:
	var pool := _spawn_pool(wave)
	if pool.is_empty():
		return
	var kind: int = pool[rng.randi_range(0, pool.size() - 1)]
	const MARGIN := 33.0
	var candidates: Array[Vector2] = [
		Vector2(rng.randf_range(MARGIN, size.x - MARGIN), MARGIN),
		Vector2(rng.randf_range(MARGIN, size.x - MARGIN), size.y - MARGIN),
		Vector2(MARGIN, rng.randf_range(MARGIN, size.y - MARGIN)),
		Vector2(size.x - MARGIN, rng.randf_range(MARGIN, size.y - MARGIN)),
	]
	var distant: Array[Vector2] = []
	for point in candidates:
		if point.distance_squared_to(player.position) >= 190.0 * 190.0:
			distant.append(point)
	var sites := distant if not distant.is_empty() else candidates
	spawns.append(Spawn.new(sites[rng.randi_range(0, sites.size() - 1)], kind))


func _update_spawns(delta: float) -> void:
	_spawn_in -= delta
	var boss_vulnerable := _is_boss_wave() and not enemies.is_empty() and enemies[0].vulnerable
	if _spawn_in <= 0.0 and not boss_vulnerable:
		var cap := 5 if _is_boss_wave() else 85
		if enemies.size() + spawns.size() < cap:
			_plan_spawn()
		_spawn_in = float(Catalog.WAVES[wave].interval) * rng.randf_range(0.8, 1.22)
	for index in range(spawns.size() - 1, -1, -1):
		var spawn := spawns[index]
		spawn.left = maxf(0.0, spawn.left - delta)
		if spawn.left <= 0.0 and not boss_vulnerable:
			enemies.append(Enemy.new(spawn.position, spawn.kind, Catalog.ENEMIES[spawn.kind]))
			spawns.remove_at(index)


func _find_target(distance: float) -> Enemy:
	var closest: Enemy
	var closest_distance := distance * distance
	for enemy in enemies:
		if enemy.hp <= 0:
			continue
		var gap := player.position.distance_squared_to(enemy.position)
		if enemy.kind == EnemyKind.BOSS and enemy.vulnerable and gap <= distance * distance:
			return enemy
		if gap <= closest_distance:
			closest = enemy
			closest_distance = gap
	return closest


func _fire(delta: float) -> void:
	var perk := String(Catalog.HUNTERS[selected_hunter].get("perk", ""))
	for slot in range(SLOT_COUNT):
		var id := weapons[slot]
		if id.is_empty():
			continue
		_weapon_cooldowns[slot] = maxf(0.0, _weapon_cooldowns[slot] - delta)
		if _weapon_cooldowns[slot] > 0.0:
			continue
		var spec: Dictionary = Catalog.WEAPONS[id]
		var target := _find_target(float(spec.range))
		if target == null:
			continue
		var mode := String(spec.mode)
		var direction := player.position.direction_to(target.position)
		if direction.is_zero_approx():
			direction = Vector2.from_angle(player.angle)
		player.angle = direction.angle()
		var damage_scale := player.damage_scale
		if perk == "distance_sling" and id == "sling" and player.position.distance_to(target.position) >= float(spec.range) * 0.5:
			damage_scale *= 1.25
		var power := maxi(1, roundi(float(spec.damage) * damage_scale))
		var pierce := int(spec.pierce) + player.pierce + (1 if perk == "extra_pierce" and id == "spear" else 0)
		match mode:
			"projectile":
				projectiles.append(Projectile.new(player.position, direction, power, 1 + pierce, float(spec.range) + 18.0, float(spec.radius)))
			"zone":
				var slow_bonus := player.slow + (0.6 if perk == "bramble_slow" and id == "bramble" else 0.0)
				zones.append(Zone.new(target.position, spec, power, slow_bonus))
			_:
				_melee(spec, mode, direction, power, pierce)
		_weapon_cooldowns[slot] = maxf(0.12, float(spec.interval) / player.attack_speed)
		cue_played.emit(&"shot")


func _melee(spec: Dictionary, mode: String, direction: Vector2, power: int, pierce: int) -> void:
	var reach := float(spec.range)
	var arc := TAU if mode == "slam" else float(spec.get("arc", 2.25))
	var hits: Array[Enemy] = []
	for enemy in enemies:
		var offset := enemy.position - player.position
		if offset.length_squared() > reach * reach or enemy.hp <= 0:
			continue
		if mode == "pierce":
			if offset.dot(direction) >= 0.0 and absf(offset.cross(direction)) <= float(spec.radius) + enemy.radius:
				hits.append(enemy)
		elif arc >= TAU or offset.is_zero_approx() or offset.normalized().dot(direction) >= cos(arc * 0.5):
			hits.append(enemy)
	if mode == "pierce":
		var origin := player.position
		hits.sort_custom(func(a: Enemy, b: Enemy): return a.position.distance_squared_to(origin) < b.position.distance_squared_to(origin))
		hits.resize(mini(hits.size(), 1 + pierce))
		arc = 0.0
	for enemy in hits:
		_hit_enemy(enemy, power, player.position, mode == "pierce" or mode == "slam")
		if mode == "slam" and enemy.kind != EnemyKind.BOSS:
			enemy.position += player.position.direction_to(enemy.position) * 18.0
	melee_swing.emit(player.position, direction.angle(), reach, arc, mode)


func _update_projectiles(delta: float) -> void:
	var limits := Rect2(Vector2.ZERO, size)
	for index in range(projectiles.size() - 1, -1, -1):
		var projectile := projectiles[index]
		var from := projectile.position
		projectile.position += projectile.velocity * minf(delta, projectile.left)
		projectile.left -= delta
		var hits: Array[Enemy] = []
		for enemy in enemies:
			if enemy.hp <= 0 or enemy in projectile.targets:
				continue
			var point := Geometry2D.get_closest_point_to_segment(enemy.position, from, projectile.position)
			var radius := enemy.radius + projectile.radius
			if enemy.position.distance_squared_to(point) <= radius * radius:
				hits.append(enemy)
		if hits.size() > 1:
			hits.sort_custom(func(a: Enemy, b: Enemy): return from.distance_squared_to(a.position) < from.distance_squared_to(b.position))
		for enemy in hits:
			_hit_enemy(enemy, projectile.damage, projectile.origin)
			projectile.targets.append(enemy)
			projectile.passes -= 1
			if projectile.passes == 0:
				break
		if projectile.passes == 0 or projectile.left <= 0.0 or not limits.has_point(projectile.position):
			projectiles.remove_at(index)


func _update_zones(delta: float) -> void:
	for index in range(zones.size() - 1, -1, -1):
		var zone := zones[index]
		zone.left -= delta
		zone.cooldown -= delta
		if zone.left <= 0.0:
			zones.remove_at(index)
			continue
		if zone.cooldown > 0.0:
			continue
		zone.cooldown += zone.interval
		for enemy in enemies:
			if enemy.hp > 0 and enemy.position.distance_squared_to(zone.position) <= zone.radius * zone.radius:
				_hit_enemy(enemy, zone.damage, zone.position)
				if enemy.kind != EnemyKind.BOSS:
					enemy.slowed = maxf(enemy.slowed, zone.slow)


func _hit_enemy(enemy: Enemy, power: int, origin: Vector2, breaks_armor: bool = false) -> void:
	var damage := power
	var frontal := enemy.position.direction_to(origin).dot(Vector2.from_angle(enemy.angle)) >= 0.55
	if enemy.kind == EnemyKind.BOSS:
		damage = roundi(power * (1.5 if enemy.vulnerable else 0.32))
	elif enemy.behavior == "armor" and frontal and not breaks_armor:
		damage = roundi(power * 0.48)
	enemy.hp = maxi(0, enemy.hp - maxi(1, damage))
	enemy.hit = 0.085
	impact.emit(enemy.position, enemy.kind, enemy.hp == 0)


func _remove_defeated() -> void:
	var boss_defeated := false
	for index in range(enemies.size() - 1, -1, -1):
		var enemy := enemies[index]
		if enemy.hp > 0:
			continue
		kills += 1
		if enemy.kind == EnemyKind.BOSS:
			boss_defeated = true
		else:
			var amount := 3 if enemy.kind in [EnemyKind.ELITE_BOAR, EnemyKind.ELITE_HORNBACK] else 1
			drops.append(Drop.new(enemy.position, amount))
		enemies.remove_at(index)
		cue_played.emit(&"kill")
	if boss_defeated:
		_finish(Phase.WON, &"win")


func _update_enemies(delta: float) -> void:
	player.invincible = maxf(0.0, player.invincible - delta)
	for enemy in enemies:
		enemy.hit = maxf(0.0, enemy.hit - delta)
		enemy.slowed = maxf(0.0, enemy.slowed - delta)
		_move_enemy(enemy, delta)
		if phase != Phase.PLAY:
			return
	for index in range(enemies.size()):
		var enemy := enemies[index]
		for partner in range(index + 1, enemies.size()):
			var other := enemies[partner]
			if enemy.kind == EnemyKind.BOSS or other.kind == EnemyKind.BOSS:
				continue
			var offset := enemy.position - other.position
			var gap := offset.length()
			var distance := (enemy.radius + other.radius) * 0.86
			if gap >= distance:
				continue
			var direction := offset / gap if gap > 0.0 else Vector2.RIGHT
			var push := direction * (distance - gap) * 0.3
			enemy.position += push
			other.position -= push
		if enemy.kind == EnemyKind.BOSS and (enemy.attack != Attack.STRIKE or enemy.attack_arc > 0.0):
			continue
		var radius := enemy.radius + 12.0
		if enemy.position.distance_squared_to(player.position) <= radius * radius:
			_damage_player(enemy, Vector2.from_angle(enemy.angle))
			if phase != Phase.PLAY:
				return


func _move_enemy(enemy: Enemy, delta: float) -> void:
	var direction := enemy.position.direction_to(player.position)
	enemy.attack_time -= delta
	var slow_factor := 0.55 if enemy.slowed > 0.0 else 1.0
	match enemy.attack:
		Attack.SEEK:
			var boss := enemy.kind == EnemyKind.BOSS
			var charger := boss or enemy.behavior in ["dash", "elite_dash"] or enemy.kind == EnemyKind.ELITE_HORNBACK
			var trigger_distance := 410.0 if boss else 210.0
			if charger and enemy.attack_time <= 0.0 and enemy.position.distance_squared_to(player.position) <= trigger_distance * trigger_distance:
				_start_windup(enemy, direction)
				return
			if enemy.behavior == "armor":
				enemy.angle = rotate_toward(enemy.angle, direction.angle(), delta * 2.1)
			else:
				enemy.angle = direction.angle()
			enemy.position += direction * enemy.speed * slow_factor * delta
		Attack.WINDUP:
			var duration := _windup_duration(enemy)
			enemy.attack_progress = clampf(1.0 - enemy.attack_time / duration, 0.001, 1.0)
			if enemy.attack_time <= 0.0:
				enemy.attack_progress = 0.0
				enemy.attack = Attack.STRIKE
				enemy.attack_time = _charge_duration(enemy)
				if enemy.attack_arc > 0.0:
					_sweep_enemy(enemy)
					_start_recovery(enemy)
		Attack.STRIKE:
			var attempted := enemy.position + enemy.attack_direction * _charge_speed(enemy) * slow_factor * minf(delta, enemy.attack_time + delta)
			var margin := Vector2.ONE * enemy.radius
			enemy.position = attempted.clamp(margin, size - margin)
			if enemy.attack_time <= 0.0 or attempted != enemy.position:
				_start_recovery(enemy)
		Attack.RECOVER:
			if enemy.attack_time <= 0.0:
				if enemy.charge_remaining > 0:
					_start_windup(enemy, direction, true)
				else:
					enemy.attack = Attack.SEEK
					enemy.attack_time = 0.8 if enemy.kind == EnemyKind.BOSS else 2.0
					enemy.vulnerable = false


func _windup_duration(enemy: Enemy) -> float:
	return 0.8 if enemy.kind == EnemyKind.BOSS else 0.55


func _charge_duration(enemy: Enemy) -> float:
	return 0.72 if enemy.kind == EnemyKind.BOSS else 0.32


func _charge_speed(enemy: Enemy) -> float:
	return 560.0 if enemy.kind == EnemyKind.BOSS else enemy.speed * 3.5


func _start_windup(enemy: Enemy, direction: Vector2, chained: bool = false) -> void:
	enemy.attack = Attack.WINDUP
	enemy.vulnerable = false
	enemy.attack_time = _windup_duration(enemy)
	enemy.attack_progress = 0.001
	enemy.attack_direction = direction if not direction.is_zero_approx() else Vector2.from_angle(enemy.angle)
	enemy.angle = enemy.attack_direction.angle()
	enemy.attack_arc = 0.0
	enemy.attack_range = _charge_speed(enemy) * _charge_duration(enemy)
	if chained:
		enemy.charge_remaining -= 1
		return
	enemy.attack_count += 1
	var boss := enemy.kind == EnemyKind.BOSS
	var sweep := enemy.kind == EnemyKind.ELITE_HORNBACK or (boss and enemy.attack_count % 3 == 0)
	if sweep:
		enemy.attack_arc = PI * 0.72
		enemy.attack_range = 170.0 if boss else 108.0
	enemy.charge_remaining = 1 if enemy.behavior == "elite_dash" or (boss and not sweep and enemy.hp * 2 < enemy.max_hp) else 0


func _sweep_enemy(enemy: Enemy) -> void:
	var relative := player.position - enemy.position
	if relative.length_squared() <= enemy.attack_range * enemy.attack_range and (relative.is_zero_approx() or relative.normalized().dot(enemy.attack_direction) >= cos(enemy.attack_arc * 0.5)):
		_damage_player(enemy, enemy.attack_direction)


func _start_recovery(enemy: Enemy) -> void:
	enemy.attack = Attack.RECOVER
	enemy.vulnerable = enemy.kind == EnemyKind.BOSS and enemy.charge_remaining == 0
	enemy.attack_time = 0.24 if enemy.charge_remaining > 0 else (1.9 if enemy.vulnerable else 0.72)


func _damage_player(enemy: Enemy, direction: Vector2) -> void:
	if player.invincible > 0.0 or phase != Phase.PLAY:
		return
	player.hp = maxi(0, player.hp - maxi(1, enemy.damage - player.armor))
	player.invincible = 0.72
	player.position = _limit_player(player.position + direction * 22.0)
	impact.emit(player.position, -1, true)
	cue_played.emit(&"damage")
	if player.hp == 0:
		_finish(Phase.LOST, &"lose")


func _finish(outcome: Phase, cue: StringName) -> void:
	_checkpoint.clear()
	phase = outcome
	checkpoint_changed.emit()
	phase_changed.emit()
	cue_played.emit(cue)


func _write_checkpoint() -> void:
	_checkpoint = {
		"version": CHECKPOINT_VERSION,
		"phase": int(phase),
		"wave": wave,
		"selected_hunter": selected_hunter,
		"hp": player.hp,
		"kills": kills,
		"materials": materials,
		"weapons": weapons.duplicate(),
		"owned_items": owned_items.duplicate(),
		"offers": offers.duplicate(true),
		"heal_available": heal_available,
		"route_chosen_after": _route_chosen_after,
		"chosen_route": _chosen_route,
		"rng_state": rng.state,
	}
	checkpoint_changed.emit()


func snapshot() -> Dictionary:
	return _checkpoint.duplicate(true)


func restore(data: Dictionary) -> bool:
	if not is_valid_snapshot(data):
		return false
	_checkpoint = data.duplicate(true)
	_clear_field()
	player = Player.new()
	selected_hunter = data.selected_hunter
	wave = data.wave
	kills = data.kills
	materials = data.materials
	weapons.assign(data.weapons)
	owned_items.assign(data.owned_items)
	offers.assign(data.offers.duplicate(true))
	heal_available = data.heal_available
	_route_chosen_after = data.route_chosen_after
	_chosen_route = data.chosen_route
	rng.state = data.rng_state
	_rebuild_stats()
	player.hp = data.hp
	if data.phase == Phase.PLAY:
		_begin_wave(false, false)
	else:
		seconds_left = 0.0
		route_options.clear()
		if offers.is_empty():
			route_options.assign(Catalog.ROUTES[wave + 1])
		_set_phase(Phase.CAMP)
	return true


static func is_valid_snapshot(data: Dictionary) -> bool:
	for field in ["version", "phase", "wave", "selected_hunter", "hp", "kills", "materials", "route_chosen_after", "chosen_route", "rng_state"]:
		if typeof(data.get(field)) != TYPE_INT:
			return false
	if data.version != CHECKPOINT_VERSION or data.phase not in [Phase.PLAY, Phase.CAMP]:
		return false
	if data.wave < 0 or data.wave >= Catalog.WAVES.size() or data.selected_hunter < 0 or data.selected_hunter >= Catalog.HUNTERS.size():
		return false
	if (data.phase == Phase.CAMP and data.wave >= Catalog.WAVES.size() - 1) or data.kills < 0 or data.kills > 1000000 or data.materials < 0 or data.materials > 1000000:
		return false
	if typeof(data.get("heal_available")) != TYPE_BOOL or typeof(data.get("weapons")) != TYPE_ARRAY or typeof(data.get("owned_items")) != TYPE_ARRAY or typeof(data.get("offers")) != TYPE_ARRAY:
		return false
	if data.weapons.size() != SLOT_COUNT or data.weapons.count("") == SLOT_COUNT or data.owned_items.size() > 60:
		return false
	for id in data.weapons:
		if typeof(id) != TYPE_STRING or (not id.is_empty() and not Catalog.WEAPONS.has(id)):
			return false
	var max_hp := int(Catalog.HUNTERS[data.selected_hunter].hp)
	for id in data.owned_items:
		if typeof(id) != TYPE_STRING or not Catalog.ITEMS.has(id):
			return false
		var item: Dictionary = Catalog.ITEMS[id]
		if item.stat == "max_hp":
			max_hp += int(item.value)
	if data.hp <= 0 or data.hp > max_hp or not _valid_saved_route(data):
		return false
	if data.phase == Phase.PLAY:
		return data.offers.is_empty() and not data.heal_available
	if data.offers.is_empty():
		return Catalog.ROUTES.has(data.wave + 1) and data.route_chosen_after == 0 and data.heal_available
	if data.offers.size() != OFFER_COUNT:
		return false
	var seen := {}
	for offer in data.offers:
		if not _valid_saved_offer(offer) or seen.has(offer.id):
			return false
		seen[offer.id] = true
		if offer.purchased and offer.kind == "item" and offer.id not in data.owned_items:
			return false
	return not Catalog.ROUTES.has(data.wave + 1) or data.route_chosen_after == data.wave + 1


static func _valid_saved_route(data: Dictionary) -> bool:
	var upcoming: int = data.wave + (1 if data.phase == Phase.CAMP else 0)
	var expected := 0
	for marker in Catalog.ROUTES:
		if upcoming >= int(marker) and upcoming < int(marker) + 2:
			expected = int(marker)
			break
	if data.phase == Phase.CAMP and upcoming == expected and data.offers.is_empty():
		expected = 0
	return data.route_chosen_after == expected and (data.chosen_route == -1 if expected == 0 else data.chosen_route >= 0 and data.chosen_route < Catalog.ROUTES[expected].size())


static func _valid_saved_offer(offer: Variant) -> bool:
	if typeof(offer) != TYPE_DICTIONARY:
		return false
	if typeof(offer.get("id")) != TYPE_STRING or typeof(offer.get("kind")) != TYPE_STRING or typeof(offer.get("price")) != TYPE_INT or typeof(offer.get("purchased")) != TYPE_BOOL:
		return false
	if offer.price <= 0 or offer.price > 1000:
		return false
	match offer.kind:
		"weapon": return Catalog.WEAPONS.has(offer.id)
		"item": return Catalog.ITEMS.has(offer.id)
	return false
