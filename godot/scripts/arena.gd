extends Control

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const HunterArt = preload("res://scripts/hunter_art.gd")
const HunterPose = preload("res://scripts/hunter_pose.gd")
const WeaponArt = preload("res://scripts/weapon_art.gd")
const FOREST_ROOTS = preload("res://assets/forest-roots.png")
const ROOT_ART_TILE := Vector2(768, 228)
const TERRAIN_BED_SIZE := 64
const HEIGHT := 620.0
const OUTLINE := Color("38251c")
const SHADOW := Color("794f3583")
const BONE := Color("fce5b2")
const SWING_LIFETIME := 0.14
const MAX_SPARKS := 72
const MAX_SWINGS := 8
const MAX_PICKUP_FLIGHTS := 12
const MAX_PROJECTILE_TRACES := 24
const MAX_BEAST_STATUS := 10
const MAX_ENEMY_STRIKES := 10
const ENEMY_STRIKE_TIME := 0.26
const MAX_ARMOR_IMPACTS := 9
const ARMOR_IMPACT_TIME := 0.22
const THROW_RELEASE := 0.66
const HURT_MARK_TIME := 0.52
const PEBBLE_CORE_FRAME := Vector2(16, 15)
const FOOT_DUST := Color("b39a745e")
const WATER_STEP := Color("a5c2ae75")
const BONE_TRAIL := Color("f1d7a975")
const STONE_TRAIL := Color("d2ad7970")
const EMBER_TRAIL := Color("e18f536e")
const SHAKE_LIFETIME := 0.16
const THORN_BURST_TIME := 0.22
const THORN_FLIGHT_MARGIN := 11.0
const THORN_INKS := {
	&"bramble": [Color("526540"), Color("a6b66d")],
	&"bramble_root": [Color("465839"), Color("b5b972")],
	&"bramble_berry": [Color("71504c"), Color("e4a38c")],
	&"bramble_pod": [Color("5b633a"), Color("d8c476")],
}
const HUNTER_SCALE := 1.05
const WEAPON_RECOIL_TIME := 0.19
const WEAPON_FLOAT_OFFSETS := [Vector2(-53, 11), Vector2(52, 9), Vector2(-40, -33), Vector2(36, -40)]
const THORN_PULSE_TIME := 0.19
const ATLAS_PATH := "res://assets/arena-sprites.png"
const ATLAS_SCALE := 1.5
const ATLAS_COLUMNS := 12
const ATLAS_CELL := Vector2(208, 160)
const HUNTER_FRAME := Vector2(82, 88)
const MATERIAL_FRAME := Vector2(34, 32)
const PEBBLE_FRAME := Vector2(44, 22)
const SPARK_FRAME := Vector2(10, 10)
const WEAPON_FRAME := Vector2(78, 34)
const HUNTER_WEAPONS := [&"sling", &"dart", &"spear", &"axe", &"hammer", &"bramble"]


class Spark:
	var position: Vector2
	var velocity: Vector2
	var life: float
	var left: float
	var color: Color

	func _init(at: Vector2, impulse: Vector2, duration: float, ink: Color) -> void:
		position = at
		velocity = impulse
		life = duration
		left = duration
		color = ink


class PickupFlight:
	var origin: Vector2
	var amount: int
	var duration: float
	var left: float

	func _init(at: Vector2, value: int, travel: float) -> void:
		origin = at
		amount = value
		duration = travel
		left = travel


class Swing:
	var position: Vector2
	var angle: float
	var radius: float
	var arc: float
	var kind: String
	var left := SWING_LIFETIME

	func _init(at: Vector2, facing: float, reach: float, spread: float, mode: String) -> void:
		position = at
		angle = facing
		radius = reach
		arc = spread
		kind = mode


class EnemyStrike:
	var origin: Vector2
	var angle: float
	var radius: float
	var arc: float
	var leaped: bool
	var left := ENEMY_STRIKE_TIME

	func _init(at: Vector2, facing: float, reach: float, spread: float, leap: bool) -> void:
		origin = at
		angle = facing
		radius = reach
		arc = spread
		leaped = leap


class ArmorImpact:
	var origin: Vector2
	var direction: Vector2
	var radius: float
	var pierced: bool
	var left := ARMOR_IMPACT_TIME

	func _init(at: Vector2, reach: float, outward: Vector2, breaks_guard: bool) -> void:
		origin = at
		radius = reach
		direction = outward
		pierced = breaks_guard


static var _terrain_bed := _make_terrain_bed()

var game: Combat
var _sparks: Array[Spark] = []
var _swings: Array[Swing] = []
var _enemy_strikes: Array[EnemyStrike] = []
var _armor_impacts: Array[ArmorImpact] = []
var _rng := RandomNumberGenerator.new()
var _scale := 1.0
var _sprite := Transform2D.IDENTITY
var _screen_shake := true
var _shake_left := 0.0
var _shake_offset := Vector2.ZERO
var _shake_direction := Vector2.RIGHT
var _atlas: Texture2D
var _hunter_pose := HunterPose.new()
var _pickup_flights: Array[PickupFlight] = []
var _weapon_recoil := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _weapon_aim: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _float_clock := 0.0
var _hurt_left := 0.0
var _hurt_amount := 0
var _hurt_origin := Vector2.ZERO


func attach(round: Combat) -> void:
	game = round
	load_sprite_atlas()
	game.impact.connect(_on_impact)
	game.armor_struck.connect(_on_armor_struck)
	game.hunter_hurt.connect(_on_hunter_hurt)
	game.enemy_area_struck.connect(_on_enemy_struck)
	game.beast_pushed.connect(_on_beast_pushed)
	game.melee_swing.connect(_on_swing)
	game.hunter_attacked.connect(_on_weapon_fired)
	game.material_collected.connect(_on_material_collected)
	game.zone_cast.connect(_on_zone_cast)
	game.phase_changed.connect(_on_phase_changed)
	resized.connect(_sync_size)
	_sync_size()


func load_sprite_atlas() -> void:
	if ResourceLoader.exists(ATLAS_PATH):
		_atlas = load(ATLAS_PATH) as Texture2D
		if _atlas != null and _atlas.get_size() != Vector2(atlas_size()):
			_atlas = null


func reset_effects() -> void:
	_sparks.clear()
	_swings.clear()
	_enemy_strikes.clear()
	_armor_impacts.clear()
	_hurt_left = 0.0
	_pickup_flights.clear()
	_weapon_recoil.fill(0.0)
	_float_clock = 0.0
	_hunter_pose.reset()
	_reset_shake()


func set_screen_shake(enabled: bool) -> void:
	_screen_shake = enabled
	if not enabled:
		_reset_shake()
		queue_redraw()


func _reset_shake() -> void:
	_shake_left = 0.0
	_shake_offset = Vector2.ZERO
	_shake_direction = Vector2.RIGHT


func _on_phase_changed() -> void:
	if game.phase not in [Combat.Phase.PLAY, Combat.Phase.COLLECT]:
		_reset_shake()
	if game.phase in [Combat.Phase.TITLE, Combat.Phase.CAMP, Combat.Phase.WON, Combat.Phase.LOST]:
		_hunter_pose.reset()
		_pickup_flights.clear()
		_weapon_recoil.fill(0.0)
	if game.phase in [Combat.Phase.TITLE, Combat.Phase.CAMP]:
		_sparks.clear()
		_swings.clear()
		_enemy_strikes.clear()
		_armor_impacts.clear()
		_hurt_left = 0.0
	queue_redraw()


func tick(delta: float) -> void:
	if game.phase not in [Combat.Phase.PLAY, Combat.Phase.COLLECT]:
		return
	_hunter_pose.tick(delta, game.player.visual_travel)
	if _hunter_pose.landing_foot >= 0:
		_on_hunter_landing()
	_float_clock = fposmod(_float_clock + delta * 3.2, TAU)
	for slot in range(_weapon_recoil.size()):
		_weapon_recoil[slot] = maxf(0.0, _weapon_recoil[slot] - delta)
	for index in range(_pickup_flights.size() - 1, -1, -1):
		var flight := _pickup_flights[index]
		flight.left -= delta
		if flight.left <= 0.0:
			_pickup_flights.remove_at(index)
			var at := game.player.position + Vector2(0.0, -5.0)
			_add_spark(at, Vector2(-24, -46), 0.15, Color("ffd584"))
			_add_spark(at, Vector2(34, -37), 0.15, Color("fff0bb"))
	if _shake_left > 0.0:
		_shake_left = maxf(0.0, _shake_left - delta)
		var remaining := _shake_left / SHAKE_LIFETIME
		var phase := (1.0 - remaining) * TAU * 2.5
		var damping := remaining * remaining
		_shake_offset = (cos(phase) * _shake_direction * 3.5 + sin(phase) * _shake_direction.orthogonal() * 1.6) * damping
	for index in range(_sparks.size() - 1, -1, -1):
		var spark := _sparks[index]
		spark.left -= delta
		spark.position += spark.velocity * delta
		if spark.left <= 0.0:
			_sparks.remove_at(index)
	for index in range(_swings.size() - 1, -1, -1):
		_swings[index].left -= delta
		if _swings[index].left <= 0.0:
			_swings.remove_at(index)
	for index in range(_enemy_strikes.size() - 1, -1, -1):
		_enemy_strikes[index].left -= delta
		if _enemy_strikes[index].left <= 0.0:
			_enemy_strikes.remove_at(index)
	for index in range(_armor_impacts.size() - 1, -1, -1):
		_armor_impacts[index].left -= delta
		if _armor_impacts[index].left <= 0.0:
			_armor_impacts.remove_at(index)
	_hurt_left = maxf(0.0, _hurt_left - delta)
	queue_redraw()


func _sync_size() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	_scale = minf(size.x / game.size.x, size.y / game.size.y)
	queue_redraw()


func _add_spark(at: Vector2, velocity: Vector2, duration: float, color: Color) -> void:
	if _sparks.size() < MAX_SPARKS:
		_sparks.append(Spark.new(at, velocity, duration, color))


func _on_hunter_landing() -> void:
	var side := -1.0 if _hunter_pose.landing_foot == 0 else 1.0
	var at := game.player.position + Vector2(side * _hunter_pose.facing * 8.0, 20.0)
	var travel := game.player.visual_travel.normalized()
	var wet := game._terrain_contains(game.player.position, "mud")
	var color := WATER_STEP if wet else FOOT_DUST
	var across := Vector2.DOWN if absf(travel.x) > absf(travel.y) else Vector2.RIGHT
	_add_spark(at - across * 3.0, -travel * 26.0 - across * 12.0, 0.16, color)
	_add_spark(at + across * 3.0, -travel * 20.0 + across * 9.0, 0.13, color)


func _on_beast_pushed(at: Vector2, motion: Vector2, kind: int) -> void:
	var heading := motion.normalized()
	var ink: Color = Catalog.enemy(kind).get("color", BONE)
	ink.a = 0.45
	var from := at - motion.limit_length(13.0)
	_add_spark(from, -heading * 64.0 + heading.orthogonal() * 17.0, 0.16, ink)
	_add_spark(from, -heading * 43.0 - heading.orthogonal() * 13.0, 0.12, FOOT_DUST)


func _on_impact(at: Vector2, kind: int, burst: bool) -> void:
	if kind == -1 and _hunter_pose.hurt_left <= 0.0:
		_hunter_pose.hurt()
	if _screen_shake and (kind == -1 or (burst and kind == int(game.region().boss))):
		_shake_left = SHAKE_LIFETIME
		_shake_direction = _hunter_pose.hurt_direction if kind == -1 else Vector2.RIGHT
	var color := BONE
	if kind >= 0 and burst:
		color = Catalog.enemy(kind).get("color", BONE)
	var count := 6 if kind == -1 else (8 if burst else 3)
	for index in range(mini(count, MAX_SPARKS - _sparks.size())):
		var angle := _rng.randf_range(-0.96, 0.96) + _hunter_pose.hurt_direction.angle() if kind == -1 else _rng.randf_range(0.0, TAU)
		var impulse := Vector2.from_angle(angle) * _rng.randf_range(36.0, 134.0)
		_add_spark(at, impulse, _rng.randf_range(0.13, 0.25), color)


func _on_armor_struck(at: Vector2, radius: float, toward_source: Vector2, pierced: bool) -> void:
	if _armor_impacts.size() == MAX_ARMOR_IMPACTS:
		_armor_impacts.pop_front()
	_armor_impacts.append(ArmorImpact.new(at / game.size, radius, toward_source, pierced))


func _on_swing(at: Vector2, angle: float, radius: float, arc: float, kind: String) -> void:
	if _swings.size() >= MAX_SWINGS:
		_swings.remove_at(0)
	_swings.append(Swing.new(at, angle, radius, arc, kind))


func _on_enemy_struck(at: Vector2, angle: float, radius: float, arc: float, leaped: bool) -> void:
	if _enemy_strikes.size() == MAX_ENEMY_STRIKES:
		_enemy_strikes.pop_front()
	_enemy_strikes.append(EnemyStrike.new(at / game.size, angle, radius, arc, leaped))


func _on_hunter_hurt(direction: Vector2, amount: int) -> void:
	_hunter_pose.hurt(direction)
	_hurt_amount = amount
	_hurt_origin = game.player.position / game.size
	_hurt_left = HURT_MARK_TIME


func _on_weapon_fired(family: StringName, direction: Vector2, slot: int) -> void:
	if slot < 0 or _starter_held(slot):
		_hunter_pose.attack(family, direction)
	else:
		_weapon_aim[slot] = direction
		_weapon_recoil[slot] = WEAPON_RECOIL_TIME


func _on_material_collected(at: Vector2, amount: int) -> void:
	var duration := lerpf(0.19, 0.28, clampf(at.distance_to(game.player.position) / 100.0, 0.0, 1.0))
	if _pickup_flights.size() >= MAX_PICKUP_FLIGHTS:
		_pickup_flights.remove_at(0)
	_pickup_flights.append(PickupFlight.new(at / game.size, amount, duration))


func _draw() -> void:
	if game == null:
		return

	for index in range(game.hazards.size()):
		_draw_hazard(game.hazards[index], index)
	for zone in game.zones:
		if zone.flight_left <= 0.0:
			_draw_thorn_patch(zone)
		else:
			_draw_thorn_landing_marker(zone)
	for strike in _enemy_strikes:
		_draw_enemy_strike(strike)
	for drop in game.drops:
		if drop.route_cache:
			_draw_route_cache(drop.position, drop.healing > 0)
		else:
			_draw_material(drop.position, drop.amount)
	for marker in game.spawns:
		if marker.entrance_heading.is_zero_approx():
			var radius: float = float(Catalog.enemy(marker.kind)["radius"]) + 7.0 + marker.left * 13.0
			_draw_dust(marker.position, radius, 0.62 - marker.left * 0.49)
	for enemy in game.enemies:
		_draw_attack_telegraph(enemy, true, enemy.tier != "boss")
	var dusted := game.hunter_in_dust()
	var status_marks := 0
	for enemy in game.enemies:
		var facing := cos(enemy.angle)
		var tint := dust_beast_tint(enemy.position.distance_to(game.player.position), enemy.tier == "boss") if dusted else Color.WHITE
		if enemy.tier == "boss" and enemy.attack == Combat.Attack.WINDUP:
			_draw_boss_windup(enemy, facing, tint)
		else:
			_draw_beast_motion(enemy, facing, tint)
		if _throw_in_flight(enemy):
			_draw_incoming_throw(enemy)
		if enemy.shell_guard > 0.0:
			_place(enemy.position, 1.0, false, enemy.angle)
			var half_arc := PI if enemy.tier == "elite" else acos(Combat.ARMOR_FACING_DOT)
			draw_arc(Vector2.ZERO, enemy.radius + 7.0, -half_arc, half_arc, 24, Color("ffc16d"), 3.0, true)
		if enemy.vulnerable:
			_place(enemy.position)
			draw_arc(Vector2.ZERO, enemy.radius + 11.0, 0.0, TAU, 44, Color("fff1b8"), 3.0, true)
		if status_marks < MAX_BEAST_STATUS and enemy.position.distance_squared_to(game.player.position) <= 330.0 * 330.0:
			var mark := beast_status(enemy)
			if not mark.is_empty():
				_draw_beast_status(enemy, mark)
				status_marks += 1
	var trace_start := maxi(0, game.projectiles.size() - MAX_PROJECTILE_TRACES)
	for index in range(game.projectiles.size()):
		_draw_projectile(game.projectiles[index], index >= trace_start)
	for swing in _swings:
		_draw_swing(swing)

	# Keep boss and terrain boundaries legible when beast bodies cover the floor.
	for hazard in game.hazards:
		_draw_terrain_alert(hazard)
	for enemy in game.enemies:
		if enemy.tier == "boss":
			_draw_attack_telegraph(enemy, false, true)
	for marker in game.spawns:
		if not marker.entrance_heading.is_zero_approx():
			_draw_forest_arrival(marker)

	var hunter := game.player
	if hunter.hp > 0:
		if game.hunter_guard_active() or game.hunter_attack_prepared():
			_place(hunter.position + Vector2(0.0, 10.0))
			if game.hunter_guard_active():
				draw_arc(Vector2.ZERO, 31.0, 0.0, TAU, 24, Color("91c3a4d0"), 2.5, true)
			else:
				draw_arc(Vector2.ZERO, 31.0, PI * 0.15, PI * 0.85, 12, Color("ffd383e0"), 3.0, true)
		_draw_floating_weapons(hunter.position)
		_draw_hunter_motion(hunter.position)
		if hunter.invincible > 0.0:
			_place(hunter.position)
			draw_arc(Vector2.ZERO, 25.0, 0.0, TAU, 40, Color("fff0ba9f"), 2.0, true)

	for zone in game.zones:
		if zone.flight_left > 0.0:
			_draw_thorn_flight(zone)

	for flight in _pickup_flights:
		var progress := clampf(1.0 - flight.left / flight.duration, 0.0, 1.0)
		var destination := hunter.position + Vector2(0.0, -5.0)
		var at := (flight.origin * game.size).lerp(destination, progress * progress)
		at.y -= sin(progress * PI) * 8.0
		_draw_material(at, flight.amount, lerpf(1.08, 0.55, progress * progress))


	for armor in _armor_impacts:
		_draw_armor_impact(armor)
	for spark in _sparks:
		var color := spark.color
		color.a *= spark.left / spark.life
		if _atlas == null:
			_place(spark.position)
			draw_circle(Vector2.ZERO, 2.3 * sqrt(color.a), color, true, -1.0, true)
		else:
			_place(spark.position, sqrt(color.a))
			_draw_sprite(material_cell() + 2, SPARK_FRAME, color)
	if _hurt_left > 0.0:
		_draw_hurt_mark()


func _draw_armor_impact(armor: ArmorImpact) -> void:
	var remaining := armor.left / ARMOR_IMPACT_TIME
	var travel := 1.0 - remaining
	var at := armor.origin * game.size
	_place(at, 1.0, false, armor.direction.angle())
	var rim := armor.radius + 4.0
	if armor.pierced:
		var chalk := Color(1.0, 0.91, 0.75, remaining)
		var tip := Vector2(rim - 13.0 - travel * 9.0, 0.0)
		# The split points into the body while fragments separate along the armor.
		for side: float in [-1.0, 1.0]:
			var joint := Vector2(rim - 4.0, side * (5.0 + travel * 6.0))
			var shard := Vector2(rim + 7.0 + travel * 4.0, side * (11.0 + travel * 13.0))
			draw_line(tip, joint, chalk, 2.8, true)
			draw_line(joint + Vector2(2.0, side * 3.0), shard, chalk, 2.0, true)
	else:
		var copper := Color(1.0, 0.73, 0.42, remaining)
		var radius := rim + travel * 6.0
		var arc := 0.43 + travel * 0.19
		draw_arc(Vector2.ZERO, radius, -arc, arc, 10, Color(0.25, 0.13, 0.08, remaining * 0.9), 5.0, true)
		draw_arc(Vector2.ZERO, radius, -arc, arc, 10, copper, 2.7, true)
		for side: float in [-1.0, 1.0]:
			var chip := Vector2(radius + travel * 13.0, side * (5.0 + travel * 12.0))
			draw_line(chip - Vector2(5.0, side * 2.0), chip, copper, 2.0, true)


static func projectile_trace_length(projectile: Combat.Projectile) -> float:
	return minf(projectile.visual_distance, 19.0 if projectile.visual_family == &"dart" else 16.0)


func _draw_projectile(projectile: Combat.Projectile, show_trace: bool) -> void:
	var dart := projectile.visual_family == &"dart"
	var ember := projectile.burn > 0
	_place(projectile.position, 1.0, false, projectile.velocity.angle())
	if show_trace:
		var length := projectile_trace_length(projectile)
		if length > 5.0:
			var ink := BONE_TRAIL if dart else (EMBER_TRAIL if ember else STONE_TRAIL)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-length, 0), Vector2(-4, -1.6), Vector2(1, 0), Vector2(-4, 1.6),
			]), ink)
	if dart:
		var shaft := Color("b89b73") if projectile.homebound else Color("f0d8a7")
		draw_line(Vector2(-6, 0), Vector2(4, 0), shaft, 2.3, true)
		draw_colored_polygon(PackedVector2Array([Vector2(2, -2.9), Vector2(8, 0), Vector2(2, 2.9)]), BONE)
	elif _atlas != null:
		var tint := Color("ffd08e") if ember else Color.WHITE
		_draw_atlas_region(atlas_center(material_cell() + 1), PEBBLE_CORE_FRAME, tint)
		if ember:
			draw_line(Vector2(-1.8, -1.1), Vector2(2.2, -0.7), Color("f2b56a"), 1.8, true)
	else:
		var stone := Color("a16941") if ember else Color("776750")
		_shape(PackedVector2Array([Vector2(-5, 0), Vector2(-2, -3), Vector2(3, -4), Vector2(5, 0), Vector2(1, 4)]), stone, 1.3)


static func beast_status(enemy: Combat.Enemy) -> StringName:
	if enemy.tier == "boss" or enemy.hp <= 0 or enemy.attack == Combat.Attack.WINDUP or enemy.attack == Combat.Attack.STRIKE:
		return &""
	if enemy.staggered > 0.0:
		return &"stagger"
	if enemy.visual_status_left > 0.0 and enemy.hp < enemy.max_hp:
		return &"health"
	if enemy.slowed > 0.0:
		return &"slow"
	return &""


func _draw_beast_status(enemy: Combat.Enemy, mark: StringName) -> void:
	_place(enemy.position)
	match mark:
		&"health":
			var width := clampf(enemy.radius * 1.12, 19.0, 31.0)
			var top := -enemy.radius - (19.0 if enemy.tier == "elite" else 10.0)
			var fade := minf(enemy.visual_status_left * 5.0, 1.0)
			var background := Color(0.23, 0.14, 0.10, 0.78 * fade)
			var ink := Color(0.81, 0.59, 0.34, 0.92 * fade)
			draw_rect(Rect2(-width * 0.5, top, width, 3.5), background)
			draw_rect(Rect2(-width * 0.5 + 1.0, top + 1.0, (width - 2.0) * float(enemy.hp) / enemy.max_hp, 1.5), ink)
		&"stagger":
			var at := Vector2(0, -enemy.radius - 15.0)
			draw_line(at + Vector2(-5, -3), at + Vector2(-2, 2), Color("f8dfab"), 1.6, true)
			draw_line(at + Vector2(1, -5), at + Vector2(4, 0), Color("f8dfab"), 1.6, true)
		&"slow":
			var half_width := clampf(enemy.radius * 0.32, 3.5, 8.0)
			var floor_y := enemy.radius * 0.78
			var ink := Color("a5c3a9bd") if enemy.deep_slowed > 0.0 else Color("8dac9979")
			draw_line(Vector2(-half_width, floor_y), Vector2(-1, floor_y + 2), ink, 1.6, true)
			draw_line(Vector2(2, floor_y + 2), Vector2(half_width + 2, floor_y), ink, 1.6, true)


func _draw_thorn_landing_marker(zone: Combat.Zone) -> void:
	_place(zone.position)
	var ink := Color("ead7a782")
	for index in range(4):
		var direction := Vector2.from_angle(TAU * index / 4.0 + PI * 0.25)
		draw_line(direction * 9.0, direction * 5.0, ink, 1.6, true)


static func thorn_arm_fill(zone: Combat.Zone) -> float:
	return clampf(1.0 - zone.arming / zone.arm_duration, 0.0, 1.0) if zone.arm_duration > 0.0 else 1.0


func _draw_thorn_patch(zone: Combat.Zone) -> void:
	_place(zone.position)
	var radius := zone.radius
	if zone.dormant:
		draw_circle(Vector2.ZERO, radius, Color("513f331e"), true, -1.0, true)
		var fill := thorn_arm_fill(zone)
		var boundary := Color("756348c4") if fill < 1.0 else Color("d8bc738d")
		for index in range(8):
			var angle := TAU * index / 8.0
			draw_arc(Vector2.ZERO, radius, angle, angle + 0.42, 6, boundary, 2.0, true)
		draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 24, Color("503628"), 2.8, true)
		if fill > 0.0:
			draw_arc(Vector2.ZERO, 12.0, -PI * 0.5, -PI * 0.5 + TAU * fill, 24, Color("eac779"), 2.0, true)
		_place(zone.position, 0.56)
		_draw_thorn_seed(zone.visual_weapon)
		return

	var colors: Array = THORN_INKS.get(zone.visual_weapon, THORN_INKS[&"bramble"])
	var bed: Color = colors[0]
	var accents: Color = colors[1]
	var flash := clampf(1.0 - zone.pulse_age / THORN_PULSE_TIME, 0.0, 1.0)
	var bloom := clampf((zone.duration - zone.left) / THORN_BURST_TIME, 0.0, 1.0)
	draw_circle(Vector2.ZERO, radius, Color(bed.lerp(accents, 0.22 * flash), 0.19 + flash * 0.16), true, -1.0, true)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(bed.darkened(0.20), 0.86), 2.0, true)
	var tip := accents.lightened(flash * 0.40)
	for index in range(9):
		var direction := Vector2.from_angle(TAU * index / 9.0 + sin(index * 4.2) * 0.16)
		var stem := direction * radius * (0.55 + 0.20 * sin(index * 5.6))
		var leaf := direction.rotated(0.6)
		draw_line(stem, stem + direction * 7.0, Color(bed.darkened(0.17), 0.83), 1.5, true)
		if zone.visual_weapon == &"bramble_berry":
			draw_circle(stem + leaf * 5.0, 2.4, tip, true, -1.0, true)
		else:
			draw_colored_polygon(PackedVector2Array([stem, stem + leaf * 8.0, stem + direction * 7.0]), tip)
	if bloom < 1.0:
		var spread := ease(bloom, 0.42)
		for index in range(7):
			var direction := Vector2.from_angle(TAU * index / 7.0 + 0.18)
			var distance := radius * spread * (0.45 + 0.23 * sin(index * 5.0))
			var chip := direction * distance + Vector2.UP * sin(bloom * PI) * 13.0
			draw_line(chip, chip - direction * (6.0 - bloom * 4.0), Color(0.40, 0.22, 0.12, 1.0 - bloom), 3.6, true)
			draw_circle(chip, 2.5, Color(0.91, 0.46, 0.25, 1.0 - bloom), true, -1.0, true)
	if flash > 0.0:
		draw_arc(Vector2.ZERO, radius * lerpf(0.98, 0.22, flash), 0.0, TAU, 48, Color(accents.lightened(0.36), 0.86 * flash), 2.7, true)


func _on_zone_cast(zone: Combat.Zone, direction: Vector2) -> void:
	var margin := Vector2.ONE * THORN_FLIGHT_MARGIN
	if not _starter_held(zone.weapon_slot):
		var at := game.player.position + _floating_weapon_offset(zone.weapon_slot)
		zone.cast_origin = at.clamp(margin, game.size - margin) / game.size
		return
	var facing := signf(direction.x) if absf(direction.x) > 0.17 else _hunter_pose.facing
	var bulk := float(HunterArt.PROFILES[game.selected_hunter].width)
	var aim := Vector2(direction.x * facing, direction.y)
	var grip := _bramble_release(_weapon_rest(bulk), aim)
	var body := _hunter_torso_transform(game.player.position, _hunter_pose, facing, 1.0, HUNTER_SCALE)
	zone.cast_origin = (body * (grip + aim * 7.0)).clamp(margin, game.size - margin) / game.size


static func thorn_flight_point(start: Vector2, landing: Vector2, progress: float) -> Vector2:
	var reach := start.distance_to(landing)
	var clearance := maxf(0.0, minf(start.y, landing.y) - THORN_FLIGHT_MARGIN)
	var apex := minf(clampf(reach * 0.19, 12.0, 37.0), clearance)
	return start.lerp(landing, progress) + Vector2.UP * (4.0 * apex * progress * (1.0 - progress))


func _draw_thorn_flight(zone: Combat.Zone) -> void:
	var start := zone.cast_origin * game.size
	var progress := clampf(1.0 - zone.flight_left / zone.flight_time, 0.0, 1.0)
	var ground := start.lerp(zone.position, progress)
	var air_point := thorn_flight_point(start, zone.position, progress)
	var rise := ground.y - air_point.y
	_place(ground)
	_oval(Vector2(0, 8.0 * (1.0 - progress)), Vector2(5.6, 2.3), Color(0.28, 0.18, 0.11, 0.39 - rise * 0.006))

	var angle := (zone.position - start).angle() + progress * TAU
	_place(air_point, 0.65 if zone.visual_weapon != &"bramble" else 1.0, false, angle)
	_draw_thorn_seed(zone.visual_weapon)


func _draw_thorn_seed(id: StringName) -> void:
	if WeaponArt.paint(self, id, Vector2(-10.0, 0.0)):
		return
	_shape(PackedVector2Array([Vector2(-6, -3), Vector2(-3, -6), Vector2(3, -6), Vector2(7, -2),
		Vector2(6, 3), Vector2(2, 6), Vector2(-5, 5), Vector2(-7, 1)]), Color("a34434"), 1.8)
	_shape(PackedVector2Array([Vector2(-1, -5), Vector2(-3, -10), Vector2(4, -8), Vector2(3, -5)]), Color("929954"), 1.15)
	draw_line(Vector2(-4, -1), Vector2(-2, -3), Color("f3a366"), 1.8, true)
	draw_line(Vector2(3, 2), Vector2(5, 0), Color("6d3026"), 1.5, true)


static func dust_beast_tint(distance: float, boss: bool) -> Color:
	if boss or distance <= 180.0:
		return Color.WHITE
	return Color.WHITE.lerp(Color(0.92, 0.84, 0.70, 0.52), smoothstep(180.0, 380.0, distance))


static func atlas_size() -> Vector2i:
	var rows := ceili(float(beast_walk_cell(Catalog.enemy_count(), 0)) / ATLAS_COLUMNS)
	return Vector2i(ATLAS_CELL * ATLAS_SCALE * Vector2(ATLAS_COLUMNS, rows))


static func atlas_center(index: int) -> Vector2:
	@warning_ignore("integer_division")
	var tile := Vector2(index % ATLAS_COLUMNS, index / ATLAS_COLUMNS)
	return (tile + Vector2(0.5, 0.5)) * ATLAS_CELL


static func beast_cell(kind: int, hit: bool) -> int:
	return kind * 2 + int(hit)


static func beast_walk_cell(kind: int, stride: int) -> int:
	return material_cell() + 5 + kind * 2 + stride


static func hunter_cell(hunter: int, hit: bool) -> int:
	return (Catalog.enemy_count() + hunter) * 2 + int(hit)


static func material_cell() -> int:
	return (Catalog.enemy_count() + Catalog.HUNTERS.size()) * 2


static func weapon_atlas_center(weapon: StringName) -> Vector2:
	var index := maxi(0, HUNTER_WEAPONS.find(weapon))
	@warning_ignore("integer_division")
	var tile := Vector2((index % 2) * 2 - 1, index / 2 - 1)
	return atlas_center(material_cell() + 4) + tile * 42.0


static func beast_frame(kind: int) -> Vector2:
	match int(Catalog.enemy(kind).get("art", kind)):
		Catalog.EnemyKind.BOSS: return Vector2(204, 148)
		Catalog.EnemyKind.ELITE_HORNBACK: return Vector2(108, 80)
		Catalog.EnemyKind.ELITE_BOAR: return Vector2(94, 70)
		Catalog.EnemyKind.HORNBACK: return Vector2(78, 60)
		Catalog.EnemyKind.MOUSE: return Vector2(50, 34)
		_: return Vector2(68, 52)


func _draw_sprite(index: int, frame: Vector2, modulate_color := Color.WHITE) -> void:
	_draw_atlas_region(atlas_center(index), frame, modulate_color)


func _draw_atlas_region(center: Vector2, frame: Vector2, modulate_color := Color.WHITE) -> void:
	var source := Rect2((center - frame * 0.5) * ATLAS_SCALE, frame * ATLAS_SCALE)
	draw_texture_rect_region(_atlas, Rect2(-frame * 0.5, frame), source, modulate_color)


func _draw_material(at: Vector2, amount: int, factor := 1.0) -> void:
	_place(at, factor * (1.25 if amount > 1 else 1.0))
	if _atlas != null:
		_draw_sprite(material_cell(), MATERIAL_FRAME)
		return
	_oval(Vector2(1, 5), Vector2(8, 4), SHADOW)
	_shape(PackedVector2Array([
		Vector2(-7, 2), Vector2(-2, -7), Vector2(4, -6),
		Vector2(7, 1), Vector2(2, 6),
	]), Color("edb04c"), 1.4)
	draw_line(Vector2(-2, -5), Vector2(3, -3), Color("fff2b1"), 1.6, true)


func _draw_route_cache(at: Vector2, heals: bool) -> void:
	_place(at)
	var marker := PackedVector2Array([Vector2(0, -29), Vector2(32, 0), Vector2(0, 29), Vector2(-32, 0)])
	draw_colored_polygon(marker, Color("fce5b233"))
	marker.append(marker[0])
	draw_polyline(marker, OUTLINE, 4.0, true)
	draw_polyline(marker, BONE, 1.5, true)
	_oval(Vector2(0, 12), Vector2(16, 6), SHADOW)
	_shape(PackedVector2Array([
		Vector2(-7, -10), Vector2(-11, -18), Vector2(10, -18), Vector2(7, -10),
		Vector2(15, -2), Vector2(15, 10), Vector2(8, 16), Vector2(-8, 16),
		Vector2(-15, 10), Vector2(-15, -2),
	]), Color("9e6b40"), 2.4)
	draw_line(Vector2(-8, -10), Vector2(8, -10), BONE, 2.5, true)
	if heals:
		draw_circle(Vector2(0, 3), 8.0, Color("41583e"), true, -1.0, true)
		draw_line(Vector2(-4, 3), Vector2(4, 3), BONE, 2.3, true)
		draw_line(Vector2(0, -1), Vector2(0, 7), BONE, 2.3, true)
	else:
		_shape(PackedVector2Array([
			Vector2(0, -4), Vector2(5, 0), Vector2(4, 7), Vector2(-4, 7), Vector2(-5, 0),
		]), Color("eeb04d"), 1.5)


func _draw_hazard(hazard: Dictionary, index: int) -> void:
	var rect: Rect2 = hazard["rect"]
	if hazard.kind == "roots":
		_draw_forest_root(rect, index)
		return
	if hazard.kind == "rocks":
		_draw_dry_ridge(rect, index)
		return
	var active: bool = hazard["active"]
	var warning: bool = hazard["warning"]
	_place(Vector2.ZERO)
	match hazard["kind"]:
		"mud":
			_draw_mud(rect, active)
		"dust":
			if active or warning:
				_draw_dust_band(rect, active)
		"fissure":
			_draw_fissure_ground(rect, active, warning)


func _draw_forest_root(bounds: Rect2, index: int) -> void:
	var layout := String(game._active_route(game.wave).get("terrain_layout", ""))
	var turned := layout == "turned"
	var extent := Vector2(bounds.size.y, bounds.size.x) if turned else bounds.size
	_place(bounds.get_center(), 1.0, layout == "mirrored", PI * 0.5 if turned else 0.0)
	var source := Rect2(Vector2((index % 3) * ROOT_ART_TILE.x, 0.0), ROOT_ART_TILE)
	draw_texture_rect_region(FOREST_ROOTS, Rect2(-extent * 0.5, extent), source)


func _draw_dry_ridge(bounds: Rect2, index: int) -> void:
	var layout := String(game._active_route(game.wave).get("terrain_layout", ""))
	var turned := layout == "turned"
	var extent := Vector2(bounds.size.y, bounds.size.x) if turned else bounds.size
	_place(bounds.get_center(), 1.0, (layout == "mirrored") != (index % 2 == 1),
		PI * 0.5 if turned else 0.0, extent / 100.0)
	_oval(Vector2(2.0, 31.0), Vector2(52.0, 24.0), Color("65452d52"))
	_shape(PackedVector2Array([
		Vector2(-49, -24), Vector2(-30, -48), Vector2(9, -50), Vector2(46, -30),
		Vector2(50, 24), Vector2(29, 48), Vector2(-18, 49), Vector2(-48, 28),
	]), Color("96765a"), 3.5)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-46, 26), Vector2(-17, 24), Vector2(15, 14), Vector2(46, 18),
		Vector2(28, 45), Vector2(-18, 46),
	]), Color("6c4f3b"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-46, -22), Vector2(-29, -45), Vector2(8, -47), Vector2(38, -30),
		Vector2(13, -18), Vector2(-20, 3),
	]), Color("baa07f"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-23, 2), Vector2(13, -19), Vector2(42, -28), Vector2(47, 17),
		Vector2(16, 19), Vector2(-18, 27),
	]), Color("a78666"))
	draw_polyline(PackedVector2Array([
		Vector2(-4, -45), Vector2(-13, -23), Vector2(0, -8), Vector2(-9, 7), Vector2(-14, 27),
	]), Color("634633"), 2.7, true)
	draw_multiline(PackedVector2Array([
		Vector2(3, -8), Vector2(27, -12), Vector2(27, -12), Vector2(36, -4),
		Vector2(-35, 7), Vector2(-30, 19), Vector2(15, 25), Vector2(12, 39),
	]), Color("79553e"), 2.1, true)


func _draw_mud(rect: Rect2, active: bool) -> void:
	draw_texture_rect(_terrain_bed, rect, false, Color("3f6563c3") if active else Color("61736362"))
	if active:
		var inner := rect.grow(-9.0)
		draw_colored_polygon(PackedVector2Array([
			inner.position + inner.size * Vector2(0.04, 0.25), inner.position + inner.size * Vector2(0.29, 0.10),
			inner.position + inner.size * Vector2(0.56, 0.15), inner.position + inner.size * Vector2(0.79, 0.09),
			inner.position + inner.size * Vector2(0.94, 0.22), inner.position + inner.size * Vector2(0.77, 0.34),
			inner.position + inner.size * Vector2(0.56, 0.29), inner.position + inner.size * Vector2(0.27, 0.43),
			inner.position + inner.size * Vector2(0.1, 0.39),
		]), Color("b1c2a128"))
	var shadows := PackedVector2Array()
	var ripples := PackedVector2Array()
	for row in range(3):
		for column in range(7):
			var seed := float(column) * 1.43 + float(row) * 2.6
			var x := (float(column) + 0.60 + sin(seed * 1.7) * 0.32) / 7.45
			var phase := _float_clock + seed
			var point := rect.position + rect.size * Vector2(x, (0.23 + float(row) * 0.25))
			point.y += sin(seed * 2.1) * 8.0 + (sin(phase) * 3.7 if active else 0.0)
			var distance := minf((16.0 + cos(phase) * 8.0) if active else 5.0 + cos(seed) * 2.0, rect.end.x - point.x - 2.0)
			var crest := point + Vector2(distance * 0.45, -2.0 if active else -0.7)
			var tip := point + Vector2(distance, -0.55)
			var offset := Vector2.DOWN * 2.4
			shadows.append_array([point + offset, crest + offset, crest + offset, tip + offset])
			ripples.append_array([point, crest, crest, tip])
	draw_multiline(shadows, Color("2c534c86") if active else Color("57655368"), 1.7, true)
	draw_multiline(ripples, Color("c1ded4ab") if active else Color("c5bb8470"), 1.4, true)
	var reeds := PackedVector2Array()
	for index in range(4):
		var x := 0.18 + float(index) * 0.21
		var y := 0.84 if index % 2 == 0 else 0.20
		var at := rect.position + rect.size * Vector2(x, y)
		reeds.append_array([at, at + Vector2(-4.0, -6.0), at, at + Vector2(2.0, -10.0)])
	draw_multiline(reeds, Color("354d479f") if active else Color("59614380"), 1.4, true)


func _draw_dust_band(rect: Rect2, active: bool) -> void:
	draw_texture_rect(_terrain_bed, rect, false, Color("f7ca819c") if active else Color("edc88a58"))
	var along := Vector2.RIGHT if rect.size.x > rect.size.y else Vector2.DOWN
	var across := along.orthogonal()
	var length := rect.size.dot(along)
	var half_width := absf(rect.size.dot(across)) * 0.5
	var origin := rect.get_center() - along * (length * 0.5 - 3.0)
	var highlights := PackedVector2Array()
	var shade := PackedVector2Array()
	var usable := length - 6.0
	var count := clampi(roundi(length / 34.0), 7, 23)
	for index in range(count):
		var phase := fposmod(_float_clock / TAU + float(index) * 0.618, 1.0)
		var offset := sin(float(index) * 7.19) * half_width * 0.82
		var sweep := minf(usable * (1.0 - phase), (36.0 if active else 19.0) * sin(PI * phase))
		var point := origin + along * (phase * usable) + across * offset
		highlights.append(point)
		highlights.append(point + along * sweep - across * 3.0)
		shade.append(point + across * 2.4)
		shade.append(point + along * (sweep * 0.82))
	draw_multiline(shade, Color("97633a69") if active else Color("9a78494e"), 2.4, true)
	draw_multiline(highlights, Color("fff1b48c") if active else Color("fbe6ae69"), 1.4, true)


func _draw_fissure_ground(rect: Rect2, active: bool, warning: bool) -> void:
	draw_texture_rect(_terrain_bed, rect, false,
		Color("a8341be0") if active else Color("78534467") if warning else Color("5c4a4545"))
	var along := Vector2.RIGHT if rect.size.x > rect.size.y else Vector2.DOWN
	var across := along.orthogonal()
	var length := rect.size.dot(along)
	var half_width := absf(rect.size.dot(across)) * 0.5
	var origin := rect.get_center() - along * (length * 0.5 - 5.0)
	var seam := PackedVector2Array()
	var branches := PackedVector2Array()
	var steps := maxi(3, ceili(length / 14.0))
	for index in range(steps + 1):
		var point := origin + along * ((length - 10.0) * float(index) / float(steps))
		point += across * (sin(float(index) * 2.39) + 0.4 * sin(float(index) * 0.65)) * half_width * 0.28
		seam.append(point)
		if index > 1 and index < steps - 1 and index % 3 == 0:
			var side := -1.0 if index % 6 == 3 else 1.0
			branches.append(point)
			branches.append(point + along * 5.0 + across * side * half_width * 0.49)
	if not branches.is_empty():
		draw_multiline(branches, Color("ffc381b4") if active else Color("3d2926ad"), 1.8, true)
	draw_polyline(seam, Color("6f271bc9") if active else Color("372724bb"), 8.0 if active else 5.5, true)
	draw_polyline(seam, Color("ff823bf0") if active else Color("78453a9a"), 5.8 if active else 2.1, true)
	if active:
		var heat := 0.79 + sin(_float_clock) * 0.13
		draw_polyline(seam, Color(1.0, 0.83, 0.48, heat), 2.7, true)
	elif warning:
		draw_polyline(seam, Color("d27a45b7"), 1.6, true)


static func _make_terrain_bed() -> ImageTexture:
	var image := Image.create_empty(TERRAIN_BED_SIZE, TERRAIN_BED_SIZE, false, Image.FORMAT_RGBA8)
	var last := TERRAIN_BED_SIZE - 1
	for y in range(TERRAIN_BED_SIZE):
		for x in range(TERRAIN_BED_SIZE):
			var edge_distance := float(mini(mini(x, last - x), mini(y, last - y)))
			var grain := sin(0.42 * float(x) + 0.8 * float(y)) * 1.6 + sin(0.71 * float(y)) * 1.2
			var alpha := smoothstep(0.0, 8.0, edge_distance + grain) * smoothstep(0.0, 3.0, edge_distance)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(image)


func _draw_terrain_alert(hazard: Dictionary) -> void:
	var rect: Rect2 = hazard.rect
	if hazard.kind == "mud" and hazard.warning:
		_place(Vector2.ZERO)
		draw_rect(rect, Color("243d36ca"), false, 4.0)
		draw_rect(rect, Color("e2c687"), false, 2.0)
		draw_rect(rect.grow(-4.0), Color("a9d3bbbc"), false, 1.6)
	elif hazard.kind == "fissure":
		if hazard.active:
			_place(Vector2.ZERO)
			draw_rect(rect, Color("633821"), false, 4.6)
			draw_rect(rect, Color("ff9d52"), false, 2.5)
		elif hazard.warning:
			_place(Vector2.ZERO)
			_draw_fissure_warning(rect, clampf(float(hazard.get("warning_progress", 0.0)), 0.0, 1.0))


func _draw_fissure_warning(rect: Rect2, progress: float) -> void:
	var along := Vector2.RIGHT if rect.size.x > rect.size.y else Vector2.DOWN
	var across := along.orthogonal()
	var length := rect.size.dot(along)
	var edge := maxf(0.0, absf(rect.size.dot(across)) * 0.5 - 3.0)
	var origin := rect.get_center() - along * length * 0.5
	var rail := maxf(0.0, length - 8.0)
	for side in [-1.0, 1.0]:
		var start: Vector2 = origin + along * 4.0 + across * edge * side
		draw_line(start, start + along * rail, Color("633821"), 4.4, true)
		draw_line(start, start + along * rail * progress, Color("ffd18a"), 2.5, true)
	_draw_fissure_corners(rect.grow(-2.0), Color("ffe0a4"))


func _draw_fissure_corners(rect: Rect2, ink: Color) -> void:
	var arm := minf(12.0, minf(rect.size.x, rect.size.y) * 0.23)
	for x in [0.0, 1.0]:
		for y in [0.0, 1.0]:
			var corner := rect.position + rect.size * Vector2(x, y)
			var inward := Vector2(1.0 - x * 2.0, 1.0 - y * 2.0)
			var bracket := PackedVector2Array([
				corner + Vector2(inward.x * arm, 0.0), corner, corner + Vector2(0.0, inward.y * arm),
			])
			draw_polyline(bracket, ink, 2.3, true)


func _draw_attack_telegraph(enemy: Combat.Enemy, with_fill: bool, with_edge: bool) -> void:
	var winding_up := enemy.attack_progress > 0.0 and not enemy.warns_with_fissures()
	var in_lane := enemy.attack == Combat.Attack.STRIKE and enemy.uses_locked_lane()
	if not (winding_up or in_lane):
		return
	if _is_water_lane(enemy):
		_draw_water_lane(enemy, with_fill, with_edge)
	elif winding_up:
		_draw_warning(enemy, with_fill, with_edge)
	else:
		_draw_active_lane(enemy, with_fill, with_edge)


func _draw_warning(enemy: Combat.Enemy, with_fill: bool, with_edge: bool) -> void:
	var angle := enemy.attack_direction.angle()
	_place(enemy.position, 1.0, false, angle)
	var strength := lerpf(0.14, 0.38, enemy.attack_progress)
	var imminent := smoothstep(0.61, 1.0, enemy.attack_progress)
	var fill := Color(0.77, 0.20, 0.10, strength)
	var border := Color("b13a23e8").lerp(Color("ffbf76"), imminent * 0.77)
	if enemy.attack_is_ground:
		_place(enemy.attack_target)
		if with_fill:
			draw_circle(Vector2.ZERO, enemy.attack_range, fill, true, -1.0, true)
		if not with_edge:
			return
		draw_arc(Vector2.ZERO, enemy.attack_range, 0.0, TAU, 40, Color("462619cd"), 4.8, true)
		draw_arc(Vector2.ZERO, enemy.attack_range, 0.0, TAU, 40, border, 2.5, true)
		draw_arc(Vector2.ZERO, enemy.attack_range * 0.9, -PI * 0.5, -PI * 0.5 + TAU * enemy.attack_progress,
			32, Color("ffd595dd"), 2.0, true)
		var mark := enemy.attack_range * 0.26
		for side: float in [-1.0, 1.0]:
			draw_line(Vector2(-mark, -mark * side), Vector2(mark, mark * side), border, 2.2, true)
	elif enemy.attack_arc > 0.0:
		var ends := _fan(enemy.attack_range, enemy.attack_arc)
		ends.insert(0, Vector2.ZERO)
		if with_fill:
			draw_colored_polygon(ends, fill)
		if with_edge:
			ends.append(Vector2.ZERO)
			draw_polyline(ends, Color("462619bf"), 4.6, true)
			draw_polyline(ends, border, 2.5, true)
	else:
		var frames := _lane_outline(enemy.attack_range, enemy.lane_half_width()) if enemy.uses_locked_lane() or enemy.fissure_return else PackedVector2Array([
			Vector2(0, -enemy.radius), Vector2(enemy.attack_range - 15.0, -enemy.radius),
			Vector2(enemy.attack_range, 0), Vector2(enemy.attack_range - 15.0, enemy.radius),
			Vector2(0, enemy.radius),
		])
		if with_fill:
			draw_colored_polygon(frames, fill)
		if not with_edge:
			return
		frames.append(frames[0])
		draw_polyline(frames, Color("462619bf"), 4.4, true)
		draw_polyline(frames, border, 2.5, true)
		var arrows := clampi(floori(enemy.attack_range / 38.0), 1, 5)
		for index in range(arrows):
			var x := enemy.attack_range * (index + 1.0) / (arrows + 1.0)
			var arrow := PackedVector2Array([
				Vector2(x - 5.0, -6.0), Vector2(x + 2.0, 0), Vector2(x - 5.0, 6.0)
			])
			if enemy.tier == "boss":
				draw_polyline(arrow, OUTLINE, 4.4, true)
			draw_polyline(arrow, border.lerp(BONE, 0.55) if enemy.tier == "boss" else border, 1.8, true)


func _is_water_lane(enemy: Combat.Enemy) -> bool:
	return enemy.attack_bite or enemy.lane_attack == "mud_lunge"


func _draw_active_lane(enemy: Combat.Enemy, with_fill: bool, with_edge: bool) -> void:
	_place(enemy.position, 1.0, false, enemy.attack_direction.angle())
	var path := _lane_outline(enemy.attack_range, enemy.lane_half_width())
	if with_fill:
		draw_colored_polygon(path, Color("cc562f36"))
	if with_edge:
		path.append(path[0])
		draw_polyline(path, Color("4f281cbf"), 4.0, true)
		draw_polyline(path, Color("ffbb7ebd"), 2.0, true)


static func _throw_in_flight(enemy: Combat.Enemy) -> bool:
	return (enemy.attack == Combat.Attack.WINDUP and enemy.attack_is_ground and not enemy.attack_lands
		and not enemy.warns_with_fissures() and enemy.attack_progress >= THROW_RELEASE)


static func _throw_point(enemy: Combat.Enemy, progress: float) -> Vector2:
	var travel := clampf((progress - THROW_RELEASE) / (1.0 - THROW_RELEASE), 0.0, 1.0)
	var offset := enemy.attack_direction * enemy.radius * 0.45 + Vector2.UP * enemy.radius
	if enemy.tier == "boss":
		offset = Vector2(-23.0 if cos(enemy.angle) < 0.0 else 23.0, _raised_stone_height(enemy))
	var hand := enemy.position + offset
	var lift := minf(74.0, 21.0 + hand.distance_to(enemy.attack_target) * 0.17)
	return hand.lerp(enemy.attack_target, travel) + Vector2.UP * sin(PI * travel) * lift


func _draw_incoming_throw(enemy: Combat.Enemy) -> void:
	var at := _throw_point(enemy, enemy.attack_progress)
	var prior := _throw_point(enemy, enemy.attack_progress - 0.035)
	var radius := 8.8 if enemy.tier == "boss" else 5.4
	var mud: bool = Catalog.enemy(enemy.kind).id in ["mud_frog", "cheek_frog"]
	_place(Vector2.ZERO)
	draw_line(prior, at, Color("bdd5b281") if mud else Color("f7cf956e"), radius, true)
	_place(at, 1.0, false, prior.angle_to_point(at))
	if mud:
		_oval(Vector2.ZERO, Vector2(radius * 1.25, radius), Color("759b73"), 1.8)
		draw_line(Vector2(-radius * 0.48, -1.5), Vector2(radius * 0.36, -2.5), Color("c4d6a1"), 1.4, true)
	else:
		_shape(PackedVector2Array([
			Vector2(-radius, -radius * 0.24), Vector2(-radius * 0.48, -radius * 0.85),
			Vector2(radius * 0.54, -radius * 0.68), Vector2(radius, radius * 0.12),
			Vector2(radius * 0.35, radius * 0.68), Vector2(-radius * 0.64, radius * 0.62),
		]), Color("c5a275"), 2.0)


func _draw_enemy_strike(strike: EnemyStrike) -> void:
	var remaining := strike.left / ENEMY_STRIKE_TIME
	var opacity := remaining * remaining
	var reach := strike.radius * lerpf(1.0, 0.56, opacity)
	_place(strike.origin * game.size, 1.0, false, strike.angle)
	var edge := Color(1.0, 0.66, 0.38, opacity * 0.88)
	if strike.arc > 0.0:
		var fan := _fan(strike.radius, strike.arc)
		draw_polyline(fan, Color(0.44, 0.17, 0.10, opacity * 0.85), 9.0, true)
		draw_polyline(fan, edge, 3.2, true)
		return
	draw_circle(Vector2.ZERO, reach, Color(0.76, 0.38, 0.19, opacity * 0.25), true, -1.0, true)
	draw_arc(Vector2.ZERO, strike.radius, 0.0, TAU, 32, edge, 3.0, true)
	for index in range(7 if strike.leaped else 5):
		var direction := Vector2.from_angle(float(index) * 2.4)
		var tip := reach * (0.5 + float(index % 3) * 0.16)
		draw_line(direction * tip, direction * (tip + 8.0), edge, 2.6, true)


func _draw_hurt_mark() -> void:
	var remaining := _hurt_left / HURT_MARK_TIME
	var opacity := smoothstep(0.0, 0.53, remaining)
	var label := "−%d" % _hurt_amount
	var font := get_theme_default_font()
	var point := _hurt_origin * game.size + Vector2(0, lerpf(-66.0, -37.0, remaining))
	point = point.clamp(Vector2(25, 25), game.size - Vector2(25, 16))
	point.x -= font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x * 0.5
	_place(point)
	draw_string_outline(font, Vector2.ZERO, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, Color(0.24, 0.10, 0.08, opacity))
	draw_string(font, Vector2.ZERO, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1.0, 0.83, 0.63, opacity))


func _draw_water_lane(enemy: Combat.Enemy, with_fill: bool, with_edge: bool) -> void:
	var length := enemy.attack_range
	var width := enemy.lane_half_width()
	_place(enemy.position, 1.0, false, enemy.attack_direction.angle())
	var strength := lerpf(0.18, 0.40, enemy.attack_progress) if enemy.attack == Combat.Attack.WINDUP else 0.24
	var fill := Color(0.15, 0.47, 0.43, strength)
	var urgency := smoothstep(0.58, 1.0, enemy.attack_progress)
	var border := Color("8bd8bde8").lerp(Color("d9eed0"), urgency * 0.76)
	if is_zero_approx(length):
		if with_fill:
			draw_circle(Vector2.ZERO, width, fill, true, -1.0, true)
		if with_edge:
			draw_arc(Vector2.ZERO, width, 0.0, TAU, 24, border, 2.8, true)
		return
	var outline := _lane_outline(length, width)
	if with_fill:
		draw_colored_polygon(outline, fill)
	if not with_edge:
		return
	outline.append(outline[0])
	draw_polyline(outline, Color("243d36ca"), 5.0, true)
	draw_polyline(outline, border, 2.8, true)
	var bubbles := clampi(ceili(length / 40.0), 1, 6)
	for index in range(bubbles):
		var x := length * (index + 1.0) / (bubbles + 1.0)
		var y := sin(x * 0.13) * width * 0.42
		var mark := 4.5 + fmod(x * 0.15, 6.0) + enemy.attack_progress * 4.0
		draw_arc(Vector2(x, y), mark, 0.0, TAU, 12, Color("dcf4dbaa"), 1.6, true)
		if enemy.attack_bite:
			draw_polyline(PackedVector2Array([
				Vector2(x - 3.0, y - 4.0), Vector2(x + 3.0, y), Vector2(x - 3.0, y + 4.0),
			]), border, 1.8, true)


func _lane_outline(length: float, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	if is_zero_approx(length):
		for index in range(24):
			points.append(Vector2.from_angle(TAU * index / 24.0) * radius)
		return points
	for index in range(13):
		var angle := -PI * 0.5 + PI * index / 12.0
		points.append(Vector2(length, 0.0) + Vector2.from_angle(angle) * radius)
	for index in range(13):
		var angle := PI * 0.5 + PI * index / 12.0
		points.append(Vector2.from_angle(angle) * radius)
	return points


static func swing_trace(kind: String, reach: float, arc: float, progress: float) -> PackedVector2Array:
	if kind in ["slam", "aftershock"]:
		var at := minf(reach, 58.0) * lerpf(0.36, 0.84, progress)
		return PackedVector2Array([Vector2(at - 8.0, -2.5), Vector2(at - 2.0, 0.5), Vector2(at + 6.0, -4.0)])
	if kind in ["strip", "pierce"]:
		var tip := lerpf(minf(reach, 24.0), reach, minf(1.0, progress * 1.55))
		return PackedVector2Array([Vector2(maxf(0, tip - 29.0), 0), Vector2(tip, 0)])
	var edge := minf(reach * 0.69, 69.0)
	var half_arc := minf(arc * 0.5, PI)
	var middle := lerpf(-half_arc, half_arc, progress)
	var span := minf(0.51, half_arc * 2.0)
	var start := maxf(-half_arc, middle - span)
	var points := PackedVector2Array()
	for index in range(6):
		points.append(Vector2.from_angle(lerpf(start, middle, index / 5.0)) * edge)
	return points


func _draw_swing(swing: Swing) -> void:
	_place(swing.position, 1.0, false, swing.angle)
	var remaining := swing.left / SWING_LIFETIME
	var progress := 1.0 - remaining
	var trace := swing_trace(swing.kind, swing.radius, swing.arc, progress)
	if trace[0].is_equal_approx(trace[-1]):
		return
	var amber := Color(0.99, 0.75, 0.48, remaining * remaining * 0.72)
	var bone := Color(1.0, 0.91, 0.72, remaining * remaining * 0.84)
	if swing.kind in ["slam", "aftershock"]:
		for angle in [-0.82, 0.18, 1.28]:
			var crack := PackedVector2Array()
			for point in trace:
				crack.append(point.rotated(angle))
			draw_polyline(crack, amber, 1.6 if swing.kind == "aftershock" else 2.1, true)
	elif swing.kind == "pierce":
		draw_polyline(trace, bone, 2.0, true)
		var tip := trace[-1]
		draw_polyline(PackedVector2Array([tip + Vector2(-8, -3.8), tip, tip + Vector2(-8, 3.8)]), amber, 1.4, true)
	elif swing.kind == "strip":
		draw_polyline(trace, bone, 2.5, true)
		var tip := trace[-1]
		draw_line(tip + Vector2(-9, -5), tip + Vector2(1, -7), amber, 1.4, true)
		draw_line(tip + Vector2(-7, 4), tip + Vector2(1, 5), amber, 1.4, true)
	else:
		draw_polyline(trace, bone, 2.4, true)


func _fan(radius: float, arc: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(19):
		var angle := lerpf(-arc * 0.5, arc * 0.5, index / 18.0)
		points.append(Vector2.from_angle(angle) * radius)
	return points


func _place(at: Vector2, factor := 1.0, flip := false, angle := 0.0, pose := Vector2.ONE) -> void:
	var stretch := pose * Vector2(-1.0 if flip else 1.0, 1.0)
	_sprite = Transform2D(angle, stretch * _scale * factor, 0.0, (at + _shake_offset) * _scale)
	draw_set_transform_matrix(_sprite)


func _oval(at: Vector2, radius: Vector2, fill: Color, stroke := 0.0) -> void:
	if stroke > 0.0:
		_draw_ellipse(at, radius, OUTLINE)
	_draw_ellipse(at, radius - Vector2.ONE * stroke, fill)
	draw_set_transform_matrix(_sprite)


func _draw_ellipse(at: Vector2, radii: Vector2, color: Color) -> void:
	var radius := minf(radii.x, radii.y)
	draw_set_transform_matrix(_sprite * Transform2D(0.0, radii / radius, 0.0, at))
	draw_circle(Vector2.ZERO, radius, color, true, -1.0, true)


func _shape(vertices: PackedVector2Array, fill: Color, stroke := 2.0) -> void:
	draw_colored_polygon(vertices, fill)
	if stroke > 0.0:
		vertices.append(vertices[0])
		draw_polyline(vertices, OUTLINE, stroke, true)


func _draw_hunter(at: Vector2, facing: float, factor: float, damaged := false) -> void:
	_place(at, factor, facing < 0.0)
	HunterArt.paint(self, game.selected_hunter, damaged)


func _draw_hunter_motion(at: Vector2) -> void:
	paint_hunter(at, game.selected_hunter, _hunter_idle_weapon(), _hunter_pose)


func paint_hunter(at: Vector2, hunter_index: int, idle_weapon: StringName, pose: HunterPose, factor := HUNTER_SCALE) -> void:
	var profile := HunterArt.PROFILES[hunter_index]
	var skin: Color = profile.skin
	var cloth: Color = profile.cloth
	var facing := pose.facing
	var attack := pose.attack_amount()
	var recoil := pose.hurt_amount()
	var damaged := recoil > 0.28
	var aim := Vector2(pose.attack_aim.x * facing, pose.attack_aim.y)
	var family := pose.attack_family if attack > 0.0 else StringName(Catalog.WEAPONS.get(String(idle_weapon), {}).get("family", idle_weapon))
	var bulk := float(profile.width)
	_place(at, factor, facing < 0.0)
	_oval(Vector2(0, 19), Vector2(21, 6.5), SHADOW)
	_draw_hunter_boot(Vector2(-bulk * 0.44, 15), pose.step_offset(true), cloth.darkened(0.37), skin.darkened(0.24))
	_draw_hunter_boot(Vector2(bulk * 0.45, 16), pose.step_offset(false), cloth.darkened(0.30), skin.darkened(0.15))
	var court_transform := Transform2D(0.0, Vector2.ONE * _scale, 0.0, _shake_offset * _scale)
	_sprite = court_transform * _hunter_torso_transform(at, pose, facing, attack, factor)
	draw_set_transform_matrix(_sprite)
	if _atlas == null:
		HunterArt.paint(self, hunter_index, damaged)
	else:
		_draw_sprite(hunter_cell(hunter_index, damaged), HUNTER_FRAME)
	_draw_hunter_weapon(family, idle_weapon, aim, attack, bulk, skin.lerp(Color("ffd6a2"), recoil * 0.52), cloth)


func _hunter_torso_transform(at: Vector2, pose: HunterPose, facing: float, attack: float, factor: float) -> Transform2D:
	var recoil := pose.hurt_amount()
	var contact := pose.landing_amount()
	var torso := at + Vector2(facing * attack * 2.8, pose.body_bob()) + pose.hurt_direction * recoil * 4.7
	var lean := facing * (0.045 * pose.gait + attack * 0.09) + pose.hurt_direction.x * recoil * 0.24
	var stretch := Vector2(facing * (1.0 + recoil * 0.07 + contact * 0.049), 1.0 - recoil * 0.10 - contact * 0.062)
	return Transform2D(lean, stretch * factor, 0.0, torso)


func _starter_held(slot: int) -> bool:
	return slot == 0 and game.weapons[0] == Catalog.HUNTERS[game.selected_hunter].weapon


func _hunter_idle_weapon() -> StringName:
	return StringName(game.weapons[0]) if _starter_held(0) else &""


func _floating_weapon_offset(slot: int) -> Vector2:
	var bob := sin(_float_clock + slot * 1.55)
	var recoil := _weapon_recoil[slot] / WEAPON_RECOIL_TIME
	var edge_margin := Vector2(88.0, 71.0)
	var center := game.player.position.clamp(edge_margin, game.size - edge_margin)
	return center - game.player.position + WEAPON_FLOAT_OFFSETS[slot] + Vector2(1.6 * bob, 4.0 * bob) + _weapon_aim[slot] * (recoil * 10.0)


func _draw_floating_weapons(at: Vector2) -> void:
	for slot in range(game.weapons.size()):
		var id := game.weapons[slot]
		if id.is_empty() or _starter_held(slot):
			continue
		var offset := _floating_weapon_offset(slot)
		var facing := -1.0 if offset.x < 0.0 else 1.0
		var angle := -0.46 * facing + sin(_float_clock + slot * 1.55) * 0.09
		var recoil := _weapon_recoil[slot] / WEAPON_RECOIL_TIME
		if recoil > 0.0:
			facing = -1.0 if _weapon_aim[slot].x < 0.0 else 1.0
			angle = lerp_angle(angle, _weapon_aim[slot].angle() - (PI if facing < 0.0 else 0.0), recoil)
		_place(at + Vector2(offset.x, 24.0 + offset.y * 0.28))
		_oval(Vector2.ZERO, Vector2(13.0, 3.3), Color("70422948"))
		var family := StringName(Catalog.WEAPONS[id].get("family", id))
		var size_factor := 1.12 if family in [&"sling", &"dart"] else 0.92
		_place(at + offset, size_factor + recoil * 0.07, facing < 0.0, angle)
		_draw_equipped_weapon(StringName(id), family)


func _draw_equipped_weapon(id: StringName, family: StringName) -> void:
	if WeaponArt.paint(self, id):
		return
	if _atlas == null:
		_draw_held_weapon(family)
	else:
		_draw_atlas_region(weapon_atlas_center(family), WEAPON_FRAME)


func _draw_hunter_boot(hip: Vector2, stride: Vector2, leather: Color, skin: Color) -> void:
	var foot := hip + Vector2(1.0, 6.0) + stride
	draw_line(hip, foot, OUTLINE, 8.0, true)
	draw_line(hip, foot, skin, 5.1, true)
	_oval(foot + Vector2(1.0, 1.0), Vector2(5.6, 3.9), leather, 1.35)
	draw_line(foot + Vector2(-2.5, 0), foot + Vector2(2.5, -0.7), leather.lightened(0.24), 1.6, true)


func _weapon_rest(bulk: float) -> Vector2:
	return Vector2(bulk * 0.85 + 5.0, 7.0)


func _bramble_release(rest: Vector2, aim: Vector2) -> Vector2:
	return rest + aim * 12.0 + Vector2(1, -7)


func _draw_hunter_weapon(weapon: StringName, id: StringName, aim: Vector2, attack: float, bulk: float, skin: Color, cloth: Color) -> void:
	var shoulder := Vector2(bulk * 0.65, 1.0)
	var rest := _weapon_rest(bulk)
	var idle_angle := -0.36
	var release := rest + aim * 11.0 + Vector2(0, -6)
	match weapon:
		&"sling":
			idle_angle = -0.48
			release += Vector2(1, -4)
		&"dart":
			release = rest + aim * 15.0 + Vector2(2, -6)
		&"spear":
			idle_angle = -1.11
			release = rest + aim * 16.0
		&"axe":
			idle_angle = -0.94
			release = rest + aim * 12.0 + Vector2(2, -5)
		&"hammer":
			idle_angle = -1.22
			release = rest + aim * 13.0 + Vector2(1, 8)
		&"bramble":
			idle_angle = -0.15
			release = _bramble_release(rest, aim)
	var hand := rest.lerp(release, attack)
	var rotation := lerp_angle(idle_angle, aim.angle(), attack)
	if weapon == &"sling" or weapon == &"axe":
		rotation += sin(attack * PI) * 0.50
	if weapon in [&"spear", &"hammer"] and attack > 0.18:
		var off_hand := hand - Vector2.from_angle(rotation) * 11.0
		draw_line(Vector2(-bulk * 0.62, 4), off_hand, OUTLINE, 6.1, true)
		draw_line(Vector2(-bulk * 0.62, 4), off_hand, cloth.darkened(0.17), 3.8, true)
	draw_line(shoulder, hand, OUTLINE, 8.3, true)
	draw_line(shoulder, hand, skin, 5.5, true)
	draw_line(shoulder, shoulder.lerp(hand, 0.44), cloth.lightened(0.12), 4.2, true)
	var weapon_transform := _sprite * Transform2D(rotation, hand)
	if weapon != &"" and (game == null or weapon != &"bramble" or attack <= 0.0):
		var throw_stretch := 1.0 + attack * (0.22 if weapon == &"sling" or weapon == &"bramble" else 0.0)
		draw_set_transform_matrix(weapon_transform * Transform2D(Vector2(throw_stretch, 0.0), Vector2.DOWN, Vector2.ZERO))
		_draw_equipped_weapon(id, weapon)
	draw_set_transform_matrix(weapon_transform)
	draw_circle(Vector2.ZERO, 4.0, OUTLINE, true, -1.0, true)
	draw_circle(Vector2.ZERO, 2.7, skin, true, -1.0, true)
	draw_set_transform_matrix(_sprite)


func _draw_held_weapon(weapon: StringName) -> void:
	var wood := Color("99704b")
	var stone := Color("85766d")
	match weapon:
		&"spear":
			draw_line(Vector2(-16, 0), Vector2(24, 0), OUTLINE, 4.8, true)
			draw_line(Vector2(-16, 0), Vector2(24, 0), wood, 2.4, true)
			_shape(PackedVector2Array([Vector2(19,-5), Vector2(32,0), Vector2(19,5), Vector2(21,0)]), BONE, 1.5)
		&"axe":
			draw_line(Vector2(-10, 0), Vector2(18, 0), OUTLINE, 5.5, true)
			draw_line(Vector2(-10, 0), Vector2(18, 0), wood, 2.6, true)
			_shape(PackedVector2Array([Vector2(12,-4), Vector2(15,-11), Vector2(25,-9), Vector2(30,-1), Vector2(20,5), Vector2(13,4)]), stone.lightened(0.08), 1.9)
			draw_line(Vector2(24,-7), Vector2(28,-1), Color("bba995"), 1.7, true)
		&"hammer":
			draw_line(Vector2(-13, 0), Vector2(23, 0), OUTLINE, 6.3, true)
			draw_line(Vector2(-13, 0), Vector2(23, 0), wood, 3.2, true)
			_shape(PackedVector2Array([Vector2(15,-7), Vector2(26,-10), Vector2(34,-5), Vector2(34,6), Vector2(24,10), Vector2(15,6)]), stone.darkened(0.12), 2.2)
			draw_line(Vector2(19,-6), Vector2(28,-6), Color("be9b6b"), 2.0, true)
		&"dart":
			draw_line(Vector2(-3, 0), Vector2(17, 0), OUTLINE, 4.0, true)
			draw_line(Vector2(-3, 0), Vector2(17, 0), Color("d8b383"), 2.0, true)
			_shape(PackedVector2Array([Vector2(11,-3.5), Vector2(22,0), Vector2(11,3.5)]), BONE, 1.2)
		&"bramble":
			var berries := Vector2(8.0, -0.5)
			draw_line(berries, berries + Vector2(3, -9), Color("768752"), 2.8, true)
			_shape(PackedVector2Array([berries + Vector2(2,-5), berries + Vector2(4,-12), berries + Vector2(9,-8)]), Color("a1a563"), 1.1)
			for offset in [Vector2(-2,0), Vector2(3,-2), Vector2(4,3)]:
				draw_circle(berries + offset, 3.9, OUTLINE, true, -1.0, true)
				draw_circle(berries + offset, 2.8, Color("bc5c47"), true, -1.0, true)
		_:
			var apex := Vector2(14.0, -5.0)
			var bottom := Vector2(10.0, 6.0)
			draw_polyline(PackedVector2Array([Vector2.ZERO, apex, apex.lerp(bottom, 0.55) + Vector2(4,0), bottom, Vector2.ZERO]), Color("906247"), 2.4, true)
			draw_circle(bottom, 3.8, OUTLINE, true, -1.0, true)
			draw_circle(bottom, 2.6, stone, true, -1.0, true)


func _draw_beast_motion(enemy: Combat.Enemy, facing: float, tint: Color) -> void:
	var hit := enemy.hit > 0.0
	var gait := 0.0 if enemy.attack == Combat.Attack.WINDUP else enemy.visual_gait
	var stride := sin(enemy.visual_step) * gait
	var grounded := absf(cos(enemy.visual_step))
	var lift := (1.0 - grounded) * gait * minf(enemy.radius * 0.26, 5.2)
	var stretch := Vector2(1.0 + 0.047 * grounded * gait, 1.0 - 0.05 * grounded * gait)
	var angle := stride * 0.065 * (-1.0 if facing < 0.0 else 1.0)
	if enemy.attack == Combat.Attack.STRIKE:
		stretch = stretch.lerp(Vector2(1.14, 0.88), gait)
	var at := enemy.position + Vector2.UP * lift
	if enemy.visual_push_left > 0.0:
		var remaining := enemy.visual_push_left / Combat.BEAST_RECOIL_TIME
		at -= enemy.visual_push * remaining * remaining
	if hit:
		var recoil := enemy.hit / 0.085
		at += enemy.visual_hit_direction * recoil * 2.4
		angle += enemy.visual_hit_direction.x * recoil * 0.11
		stretch *= Vector2(1.0 + recoil * 0.08, 1.0 - recoil * 0.07)
		var visibility := tint.a
		tint = tint.lerp(Color("ffcca7"), recoil * 0.23)
		tint.a = visibility
	if enemy.attack == Combat.Attack.WINDUP:
		var coil := enemy.attack_progress
		at -= enemy.attack_direction * coil * 2.0
		stretch *= Vector2(1.0 + coil * 0.05, 1.0 - coil * 0.08)
	if _atlas == null:
		_draw_beast(at, enemy.kind, facing, 1.0, hit, tint, stretch, stride, angle)
		return
	var frame := beast_cell(enemy.kind, hit)
	if not hit and enemy.tier != "boss" and absf(stride) > 0.32:
		frame = beast_walk_cell(enemy.kind, int(stride > 0.0))
	_place(at, 1.0, facing < 0.0, angle, stretch)
	_draw_sprite(frame, beast_frame(enemy.kind), tint)


func _draw_beast(at: Vector2, kind: int, facing: float, factor: float, hit := false, tint := Color.WHITE, pose := Vector2.ONE, stride := 0.0, angle := 0.0) -> void:
	var spec := Catalog.enemy(kind)
	var art := int(spec.get("art", kind))
	var body: Color = spec.get("color", Color("b7684a"))
	var accent: Color = spec.get("accent", body.lightened(0.15))
	body *= tint
	accent *= tint
	_place(at, factor, facing < 0.0, angle, pose)
	match art:
		Catalog.EnemyKind.BOAR:
			_draw_boar(hit, body, accent, stride)
		Catalog.EnemyKind.RAPTOR:
			_draw_raptor(hit, body, accent, stride)
		Catalog.EnemyKind.HORNBACK:
			_draw_hornback(hit, body, accent, stride)
		Catalog.EnemyKind.MOUSE:
			_draw_mouse(hit, body, accent, stride)
		Catalog.EnemyKind.ELITE_BOAR:
			_place(at, 1.42 * factor, facing < 0.0, angle, pose)
			_draw_boar(hit, body, accent, stride)
			_draw_elite_marks()
		Catalog.EnemyKind.ELITE_HORNBACK:
			_place(at, 1.33 * factor, facing < 0.0, angle, pose)
			_draw_hornback(hit, body, accent, stride)
			_draw_elite_marks()
		Catalog.EnemyKind.BOSS:
			_place(at, 2.5 * factor, facing < 0.0, angle, pose)
			_draw_boss(String(spec.get("boss_pattern", "charge")), hit, body, accent)
			_draw_elite_marks()


func _draw_boss_windup(enemy: Combat.Enemy, facing: float, tint: Color) -> void:
	var tension := smoothstep(0.0, 0.82, enemy.attack_progress)
	var pose := Vector2(1.09, 0.78)
	if enemy.warns_with_fissures():
		pose = Vector2(0.96, 1.20)
	elif enemy.attack_is_ground:
		pose = Vector2(0.95, 1.16)
	elif enemy.attack_bite:
		pose = Vector2(1.16, 0.85)
	elif enemy.attack_arc > 0.0:
		pose = Vector2(1.13, 0.92)
	pose = Vector2.ONE.lerp(pose, tension)
	# Offset the sprite as it stretches to keep its feet near the ground anchor.
	var body := enemy.position + Vector2(0.0, (1.0 - pose.y) * enemy.radius * 0.48)
	if _atlas == null:
		_draw_beast(body, enemy.kind, facing, 1.0, enemy.hit > 0.0, tint, pose)
	else:
		_place(body, 1.0, facing < 0.0, 0.0, pose)
		_draw_sprite(beast_cell(enemy.kind, enemy.hit > 0.0), beast_frame(enemy.kind), tint)
	if enemy.boss_pattern == "stones" and enemy.attack_is_ground and not _throw_in_flight(enemy):
		_place(enemy.position, 1.0, facing < 0.0)
		var raised := smoothstep(0.0, THROW_RELEASE, enemy.attack_progress)
		var stone := Vector2(23.0, lerpf(10.0, _raised_stone_height(enemy), raised))
		draw_line(Vector2(25.0, 7.0), stone + Vector2(-5.0, 5.0), OUTLINE, 12.0, true)
		draw_line(Vector2(25.0, 7.0), stone + Vector2(-5.0, 5.0), Color("9f7956"), 8.0, true)
		_shape(PackedVector2Array([
			stone + Vector2(-14.0, 1.0), stone + Vector2(-8.0, -11.0), stone + Vector2(7.0, -12.0),
			stone + Vector2(14.0, -3.0), stone + Vector2(11.0, 8.0), stone + Vector2(-6.0, 9.0),
		]), Color("b19471"), 2.4)
	elif enemy.boss_pattern == "charge" and enemy.attack_arc == 0.0:
		_place(enemy.position, 1.0, false, enemy.attack_direction.angle())
		var scuff := Color(0.94, 0.74, 0.45, tension * 0.8)
		for side: float in [-1.0, 1.0]:
			var foot := Vector2(enemy.radius * 0.46, side * enemy.radius * 0.5)
			draw_line(foot + Vector2(-15.0 * tension, 4.0 * side), foot, scuff, 3.2, true)


static func _raised_stone_height(enemy: Combat.Enemy) -> float:
	return maxf(-enemy.radius - 8.0, 13.0 - enemy.position.y)


func _draw_boss(pattern: String, hit: bool, body: Color, accent: Color) -> void:
	match pattern:
		"stones":
			_oval(Vector2(-2, 16), Vector2(28, 10), SHADOW)
			for side in [-1, 1]:
				_oval(Vector2(side * 20, 7), Vector2(10, 17), body.darkened(0.15), 2.4)
			_oval(Vector2(0, 0), Vector2(20, 18), BONE if hit else body, 2.3)
			_oval(Vector2(6, -11), Vector2(13, 11), accent, 1.9)
			_oval(Vector2(12, -8), Vector2(9, 5.5), accent.lightened(0.15), 1.4)
			draw_circle(Vector2(13, -13), 1.7, OUTLINE, true, -1.0, true)
			_shape(PackedVector2Array([
				Vector2(17, 8), Vector2(23, 3), Vector2(30, 5), Vector2(31, 12), Vector2(24, 16),
			]), Color("78654e"), 1.4)
		"bite":
			_oval(Vector2(-4, 9), Vector2(31, 8), SHADOW)
			_shape(PackedVector2Array([
				Vector2(-13, -7), Vector2(-24, -3), Vector2(-37, 2), Vector2(-29, 7), Vector2(-10, 7),
			]), body.darkened(0.1), 1.7)
			_oval(Vector2(-8, 0), Vector2(20, 11), BONE if hit else body, 2.2)
			_shape(PackedVector2Array([
				Vector2(3, -8), Vector2(13, -9), Vector2(34, -3), Vector2(34, 4), Vector2(29, 8), Vector2(6, 8),
			]), accent, 2.0)
			draw_line(Vector2(13, 3), Vector2(33, 2), OUTLINE, 1.8, true)
			for index in range(4):
				var tooth := Vector2(16 + index * 4, 3)
				draw_colored_polygon(PackedVector2Array([tooth, tooth + Vector2(2, 4), tooth + Vector2(3, 0)]), BONE)
			_oval(Vector2(11, -7), Vector2(4.5, 3.8), Color("e6bf75"), 1.0)
			draw_circle(Vector2(12, -7), 1.2, OUTLINE, true, -1.0, true)
		"eruption":
			_draw_hornback(hit, body, accent)
			for index in range(4):
				var x := index * 7.6 - 23.0
				_shape(PackedVector2Array([
					Vector2(x - 1, -11), Vector2(x + 2, -18 - 2 * (index % 2)), Vector2(x + 6, -16), Vector2(x + 8, -9),
				]), accent, 1.6)
				draw_line(Vector2(x + 3, -15), Vector2(x + 5, -11), Color("f89e68"), 1.4, true)
		_:
			_draw_boar(hit, body, accent)
			_shape(PackedVector2Array([
				Vector2(11, 5), Vector2(19, -5), Vector2(25, -6), Vector2(20, 5), Vector2(17, 8),
			]), BONE, 1.2)


func _draw_elite_marks() -> void:
	for index in range(3):
		draw_line(
			Vector2(-8.0 - 4.0 * index, -4.0 + 2.5 * index),
			Vector2(-3.0 - 4.0 * index, -2.0 + 2.5 * index),
			Color("8a3026"), 1.9, true
		)


func _draw_mouse(hit: bool, body: Color, accent: Color, stride := 0.0) -> void:
	_oval(Vector2(0, 6), Vector2(13, 4), SHADOW)
	_oval(Vector2(-4.0 - stride * 3.0, 5.0 - maxf(0.0, stride) * 2.0), Vector2(3.4, 2.8), accent, 1.1)
	_oval(Vector2(4.0 + stride * 3.0, 5.0 + minf(0.0, stride) * 2.0), Vector2(3.4, 2.8), accent, 1.1)
	draw_polyline(PackedVector2Array([
		Vector2(-8, 2), Vector2(-14, 2), Vector2(-18, -1), Vector2(-17, -4)
	]), OUTLINE, 1.6, true)
	_oval(Vector2(-2, 0), Vector2(9.0, 6.6), BONE if hit else body, 1.4)
	_oval(Vector2(5, -4), Vector2(3.9, 4.5), Color("a76755"), 1.2)
	_shape(PackedVector2Array([Vector2(2, -3), Vector2(7, -4), Vector2(13, 1), Vector2(5, 4)]), accent, 1.1)
	draw_circle(Vector2(7, -1), 1.0, OUTLINE, true, -1.0, true)


func _draw_boar(hit: bool, body: Color, accent: Color, stride := 0.0) -> void:
	_oval(Vector2(0, 9), Vector2(18, 6), SHADOW)
	_oval(Vector2(-9.0 - stride * 5.0, 9.0 - maxf(0.0, stride) * 4.0), Vector2(4.3, 5.2), Color("663e2c"), 1.5)
	_oval(Vector2(8.0 + stride * 5.0, 9.0 + minf(0.0, stride) * 4.0), Vector2(4.3, 5.2), Color("663e2c"), 1.5)
	_oval(Vector2(-4, 0), Vector2(15, 10), BONE if hit else body, 2.0)
	_shape(PackedVector2Array([
		Vector2(-15, -5), Vector2(-11, -13), Vector2(-6, -10), Vector2(-4, -15),
		Vector2(0, -11), Vector2(5, -12), Vector2(6, -6),
	]), Color("663d30"), 1.4)
	_oval(Vector2(7, -2), Vector2(10.2, 9.5), accent, 1.9)
	_shape(PackedVector2Array([Vector2(3, -8), Vector2(1, -17), Vector2(10, -11)]), accent, 1.8)
	_oval(Vector2(15, 2), Vector2(6.8, 4.6), Color("e0a084"), 1.5)
	draw_circle(Vector2(11, -5), 1.9, OUTLINE, true, -1.0, true)
	draw_circle(Vector2(18, 1), 1.0, OUTLINE, true, -1.0, true)
	_shape(PackedVector2Array([Vector2(12, 6), Vector2(14, 1), Vector2(17, 0), Vector2(17, 6)]), BONE, 1.15)


func _draw_raptor(hit: bool, body: Color, accent: Color, stride := 0.0) -> void:
	_oval(Vector2(0, 8), Vector2(15, 5.2), SHADOW)
	_shape(PackedVector2Array([
		Vector2(-6, 2), Vector2(-17, 0), Vector2(-22, -7), Vector2(-14, -4), Vector2(-4, -2),
	]), Color("6e7345"), 1.3)
	_oval(Vector2(-5.0 - stride * 5.6, 7.0 - maxf(0.0, stride) * 3.8), Vector2(3.5, 4.3), Color("b29b54"), 1.2)
	_oval(Vector2(3.0 + stride * 5.6, 8.0 + minf(0.0, stride) * 3.8), Vector2(3.8, 4.4), Color("b29b54"), 1.2)
	_oval(Vector2(0, 0), Vector2(11, 7.6), BONE if hit else body, 1.8)
	_shape(PackedVector2Array([Vector2(-5, -4), Vector2(-5, -11), Vector2(0, -7), Vector2(3, -12), Vector2(6, -6)]), Color("ad633f"), 1.4)
	_oval(Vector2(9, -5), Vector2(9.0, 6.3), accent, 1.6)
	draw_line(Vector2(11, -2), Vector2(16, -2), OUTLINE, 1.0, true)
	draw_circle(Vector2(10, -7), 1.8, OUTLINE, true, -1.0, true)


func _draw_hornback(hit: bool, body: Color, accent: Color, stride := 0.0) -> void:
	_oval(Vector2(0, 15), Vector2(26, 10), SHADOW)
	_oval(Vector2(-12.0 - stride * 5.0, 12.0 - maxf(0.0, stride) * 4.2), Vector2(6.4, 7.0), Color("80603e"), 2.1)
	_oval(Vector2(10.0 + stride * 5.0, 12.0 + minf(0.0, stride) * 4.2), Vector2(6.3, 7.0), Color("80603e"), 2.1)
	_oval(Vector2(-5, 0), Vector2(24, 15), BONE if hit else body, 2.4)
	for i in range(4):
		var x := i * 8.2 - 21.0
		var y := -9.0 - sin(i * 0.85) * 5.0
		_shape(PackedVector2Array([
			Vector2(x - 3, y + 7), Vector2(x, y - 6), Vector2(x + 5, y - 7),
			Vector2(x + 8, y - 1), Vector2(x + 6, y + 9),
		]), accent, 1.5)
	_oval(Vector2(13, 1), Vector2(15, 10.0), Color("936544"), 2.1)
	_shape(PackedVector2Array([Vector2(18, -5), Vector2(29, -13), Vector2(26, 0), Vector2(20, 2)]), BONE, 1.7)
	_shape(PackedVector2Array([Vector2(22, 4), Vector2(33, 1), Vector2(28, 9), Vector2(22, 10)]), BONE, 1.7)
	draw_circle(Vector2(15, -3), 2.1, OUTLINE, true, -1.0, true)
	draw_arc(Vector2(11, 1), 8.0, 1.6, 3.3, 12, Color("d3a376"), 1.4, true)


func _draw_forest_arrival(marker: Combat.Spawn) -> void:
	var radius := float(Catalog.enemy(marker.kind)["radius"]) + 10.0
	var progress := 1.0 - clampf(marker.left / Combat.SPAWN_WARNING_TIME, 0.0, 1.0)
	var angle := marker.entrance_heading.angle()
	_place(marker.position, 1.0, false, angle)
	var bank := PackedVector2Array([
		Vector2(-18.0, -22.0), Vector2(-7.0, -27.0), Vector2(12.0, -19.0), Vector2(18.0, 0.0),
		Vector2(12.0, 19.0), Vector2(-7.0, 27.0), Vector2(-18.0, 22.0),
	])
	draw_colored_polygon(bank, Color(0.23, 0.31, 0.19, 0.53 + progress * 0.24))
	var rim := Color(0.94, 0.85, 0.56, 0.68 + progress * 0.30)
	draw_arc(Vector2.ZERO, radius, -1.18, 1.18, 22, Color("303821e0"), 5.0, true)
	draw_arc(Vector2.ZERO, radius, -1.18, 1.18, 22, rim, 2.5, true)
	for index in range(6):
		var side := -1.0 if index % 2 == 0 else 1.0
		var order := floorf(index * 0.5)
		var drift := fposmod(progress + order * 0.25, 1.0)
		var leaf := Vector2(-14.0 + drift * 37.0, side * (8.0 + order * 5.5 + sin(drift * PI) * 4.0))
		var stem := Vector2(7.0, side * (2.0 - drift * 5.0))
		var flank := stem.orthogonal() * 0.33
		draw_colored_polygon(PackedVector2Array([leaf - stem, leaf - flank, leaf + stem, leaf + flank]),
			rim.lerp(Color("9fa257"), order * 0.25))
	var tip := radius + 13.0 + progress * 5.0
	var direction := PackedVector2Array([Vector2(tip - 9.0, -8.0), Vector2(tip, 0.0), Vector2(tip - 9.0, 8.0)])
	draw_polyline(direction, Color("34351f"), 5.5, true)
	draw_polyline(direction, rim, 3.0, true)


func _draw_dust(at: Vector2, radius: float, opacity: float) -> void:
	_place(at)
	var ink := Color(0.52, 0.24, 0.14, opacity)
	for i in range(8):
		var angle := i * TAU / 8.0
		draw_arc(Vector2.ZERO, radius, angle, angle + 0.25, 4, ink, 2.0, true)


func _draw_pebble(at: Vector2, angle: float, factor := 1.0) -> void:
	_place(at, factor, false, angle)
	draw_line(Vector2(-17, 0), Vector2(-5, 0), Color("f0ce8fb7"), 2.0, true)
	_shape(PackedVector2Array([
		Vector2(-4, 0), Vector2(-1, -4), Vector2(3, -3), Vector2(5, 0), Vector2(2, 4), Vector2(-2, 3),
	]), Color("776750"), 1.4)
	draw_line(Vector2(-1, -2), Vector2(2, -2), Color("e2c7a1"), 1.35, true)
