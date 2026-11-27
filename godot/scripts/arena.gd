extends Control

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const HunterArt = preload("res://scripts/hunter_art.gd")
const HunterPose = preload("res://scripts/hunter_pose.gd")
const HEIGHT := 620.0
const OUTLINE := Color("38251c")
const SHADOW := Color("794f3583")
const BONE := Color("fce5b2")
const SWING_LIFETIME := 0.24
const SHAKE_LIFETIME := 0.16
const THORN_BURST_TIME := 0.22
const THORN_FLIGHT_MARGIN := 11.0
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


var game: Combat
var _sparks: Array[Spark] = []
var _swings: Array[Swing] = []
var _rng := RandomNumberGenerator.new()
var _scale := 1.0
var _sprite := Transform2D.IDENTITY
var _screen_shake := true
var _shake_left := 0.0
var _shake_offset := Vector2.ZERO
var _atlas: Texture2D
var _hunter_pose := HunterPose.new()
var _pickup_flights: Array[PickupFlight] = []
var _weapon_recoil := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _weapon_aim: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _float_clock := 0.0


func attach(round: Combat) -> void:
	game = round
	load_sprite_atlas()
	game.impact.connect(_on_impact)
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


func _on_phase_changed() -> void:
	if game.phase not in [Combat.Phase.PLAY, Combat.Phase.COLLECT]:
		_reset_shake()
	if game.phase in [Combat.Phase.TITLE, Combat.Phase.CAMP, Combat.Phase.WON, Combat.Phase.LOST]:
		_hunter_pose.reset()
		_pickup_flights.clear()
		_weapon_recoil.fill(0.0)
	queue_redraw()


func tick(delta: float) -> void:
	if game.phase not in [Combat.Phase.PLAY, Combat.Phase.COLLECT]:
		return
	_hunter_pose.tick(delta, game.player.visual_travel)
	_float_clock = fposmod(_float_clock + delta * 3.2, TAU)
	for slot in range(_weapon_recoil.size()):
		_weapon_recoil[slot] = maxf(0.0, _weapon_recoil[slot] - delta)
	for index in range(_pickup_flights.size() - 1, -1, -1):
		var flight := _pickup_flights[index]
		flight.left -= delta
		if flight.left <= 0.0:
			_pickup_flights.remove_at(index)
			var at := game.player.position + Vector2(0.0, -5.0)
			_sparks.append(Spark.new(at, Vector2(-24, -46), 0.15, Color("ffd584")))
			_sparks.append(Spark.new(at, Vector2(34, -37), 0.15, Color("fff0bb")))
	if _shake_left > 0.0:
		_shake_left = maxf(0.0, _shake_left - delta)
		var remaining := _shake_left / SHAKE_LIFETIME
		var phase := (1.0 - remaining) * TAU * 2.5
		_shake_offset = Vector2(cos(phase) * 3.5, sin(phase) * 2.0) * remaining * remaining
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
	queue_redraw()


func _sync_size() -> void:
	if size.y < 1.0:
		return
	_scale = size.y / HEIGHT
	game.set_size(Vector2(size.x / _scale, HEIGHT))
	queue_redraw()


func _on_impact(at: Vector2, kind: int, burst: bool) -> void:
	if kind == -1:
		_hunter_pose.hurt()
	if _screen_shake and (kind == -1 or (burst and kind == int(game.region().boss))):
		_shake_left = SHAKE_LIFETIME
	var color := BONE
	if kind >= 0 and burst:
		color = Catalog.enemy(kind).get("color", BONE)
	for i in range(12 if burst else 4):
		var impulse := Vector2.from_angle(_rng.randf_range(0.0, TAU)) * _rng.randf_range(42.0, 148.0)
		_sparks.append(Spark.new(at, impulse, _rng.randf_range(0.17, 0.36), color))


func _on_swing(at: Vector2, angle: float, radius: float, arc: float, kind: String) -> void:
	_swings.append(Swing.new(at, angle, radius, arc, kind))


func _on_weapon_fired(family: StringName, direction: Vector2, slot: int) -> void:
	if slot < 0 or _starter_held(slot):
		_hunter_pose.attack(family, direction)
	else:
		_weapon_aim[slot] = direction
		_weapon_recoil[slot] = WEAPON_RECOIL_TIME


func _on_material_collected(at: Vector2, amount: int) -> void:
	var duration := lerpf(0.19, 0.28, clampf(at.distance_to(game.player.position) / 100.0, 0.0, 1.0))
	_pickup_flights.append(PickupFlight.new(at / game.size, amount, duration))


func _draw() -> void:
	if game == null:
		return

	for hazard in game.hazards:
		_draw_hazard(hazard)
	for zone in game.zones:
		if zone.flight_left <= 0.0:
			_draw_thorn_patch(zone)
	for drop in game.drops:
		if drop.route_cache:
			_draw_route_cache(drop.position, drop.healing > 0)
		else:
			_draw_material(drop.position, drop.amount)
	for marker in game.spawns:
		var radius: float = float(Catalog.enemy(marker.kind)["radius"]) + 7.0 + marker.left * 13.0
		_draw_dust(marker.position, radius, 0.62 - marker.left * 0.49)
	for enemy in game.enemies:
		if enemy.attack_progress > 0.0:
			_draw_warning(enemy)
		elif (enemy.attack_bite or enemy.lane_attack == "mud_lunge") and enemy.attack == Combat.Attack.STRIKE:
			_draw_water_lane(enemy)
	var dusted := game.hunter_in_dust()
	for enemy in game.enemies:
		var facing := cos(enemy.angle)
		var tint := dust_beast_tint(enemy.position.distance_to(game.player.position), enemy.tier == "boss") if dusted else Color.WHITE
		if enemy.tier == "boss" and enemy.attack == Combat.Attack.WINDUP:
			_draw_boss_windup(enemy, facing, tint)
		else:
			_draw_beast_motion(enemy, facing, tint)
		if enemy.shell_guard > 0.0:
			_place(enemy.position, 1.0, false, enemy.angle)
			var half_arc := PI if enemy.tier == "elite" else acos(Combat.ARMOR_FACING_DOT)
			draw_arc(Vector2.ZERO, enemy.radius + 7.0, -half_arc, half_arc, 24, Color("ffc16d"), 3.0, true)
		if enemy.vulnerable:
			_place(enemy.position)
			draw_arc(Vector2.ZERO, enemy.radius + 11.0, 0.0, TAU, 44, Color("fff1b8"), 3.0, true)
	for projectile in game.projectiles:
		if _atlas == null:
			_draw_pebble(projectile.position, projectile.velocity.angle())
		else:
			_place(projectile.position, 1.0, false, projectile.velocity.angle())
			_draw_sprite(material_cell() + 1, PEBBLE_FRAME)
	for swing in _swings:
		_draw_swing(swing)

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

	_place(Vector2.ZERO)
	for spark in _sparks:
		var color := spark.color
		color.a = spark.left / spark.life
		if _atlas == null:
			draw_circle(spark.position, 2.3 * color.a, color, true, -1.0, true)
		else:
			_place(spark.position, color.a)
			_draw_sprite(material_cell() + 2, SPARK_FRAME, color)


func _draw_thorn_patch(zone: Combat.Zone) -> void:
	_place(zone.position)
	var radius := zone.radius
	if zone.dormant:
		draw_circle(Vector2.ZERO, radius, Color("513f331e"), true, -1.0, true)
		for index in range(8):
			var angle := TAU * index / 8.0
			draw_arc(Vector2.ZERO, radius, angle, angle + 0.42, 8, Color("756348cc"), 2.2, true)
		draw_circle(Vector2.ZERO, 6.0, Color("503628"), true, -1.0, true)
		draw_circle(Vector2(0, -1), 3.8, Color("c59d58"), true, -1.0, true)
		return

	var pulse_time := maxf(0.0, zone.interval - zone.cooldown)
	var flash := clampf(1.0 - pulse_time / THORN_PULSE_TIME, 0.0, 1.0)
	var bloom := clampf((zone.duration - zone.left) / THORN_BURST_TIME, 0.0, 1.0)
	draw_circle(Vector2.ZERO, radius, Color("4654365c").lerp(Color("86985689"), flash), true, -1.0, true)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 56, Color("3f4d30bd"), 2.0, true)
	for index in range(9):
		var direction := Vector2.from_angle(TAU * index / 9.0 + sin(index * 4.2) * 0.16)
		var stem := direction * radius * (0.55 + 0.20 * sin(index * 5.6))
		var leaf := direction.rotated(0.6)
		draw_line(stem, stem + direction * 7.0, Color("4b5437bc"), 1.5, true)
		draw_colored_polygon(PackedVector2Array([stem, stem + leaf * 8.0, stem + direction * 7.0]),
			Color("859451").lerp(Color("ccd888"), flash))
	if bloom < 1.0:
		var spread := ease(bloom, 0.42)
		for index in range(7):
			var direction := Vector2.from_angle(TAU * index / 7.0 + 0.18)
			var distance := radius * spread * (0.45 + 0.23 * sin(index * 5.0))
			var chip := direction * distance + Vector2.UP * sin(bloom * PI) * 13.0
			draw_line(chip, chip - direction * (6.0 - bloom * 4.0), Color(0.40, 0.22, 0.12, 1.0 - bloom), 3.6, true)
			draw_circle(chip, 2.5, Color(0.91, 0.46, 0.25, 1.0 - bloom), true, -1.0, true)
	if flash > 0.0:
		draw_arc(Vector2.ZERO, radius * lerpf(0.98, 0.22, flash), 0.0, TAU, 48, Color(0.92, 0.96, 0.64, 0.82 * flash), 2.7, true)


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


func _draw_thorn_flight(zone: Combat.Zone) -> void:
	var start := zone.cast_origin * game.size
	var progress := clampf(1.0 - zone.flight_left / zone.flight_time, 0.0, 1.0)
	var ground := start.lerp(zone.position, progress)
	var reach := start.distance_to(zone.position)
	var clearance := maxf(0.0, minf(start.y, zone.position.y) - THORN_FLIGHT_MARGIN)
	var apex := minf(clampf(reach * 0.19, 12.0, 37.0), clearance)
	var rise := 4.0 * apex * progress * (1.0 - progress)
	_place(ground)
	_oval(Vector2(0, 8.0 * (1.0 - progress)), Vector2(5.6, 2.3), Color(0.28, 0.18, 0.11, 0.39 - rise * 0.006))

	var angle := (zone.position - start).angle() + progress * TAU
	_place(ground + Vector2.UP * rise, 1.0, false, angle)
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


func _draw_hazard(hazard: Dictionary) -> void:
	var rect: Rect2 = hazard["rect"]
	var active: bool = hazard["active"]
	var warning: bool = hazard["warning"]
	_place(Vector2.ZERO)
	match hazard["kind"]:
		"roots":
			draw_rect(rect, Color("5d4d35b8"))
			draw_rect(rect, Color("514127"), false, 2.5)
			for offset in range(8, int(rect.size.x) - 4, 17):
				var at := rect.position + Vector2(offset, 4)
				draw_polyline(PackedVector2Array([
					at, at + Vector2(3, rect.size.y * 0.51), at + Vector2(-2, rect.size.y - 8),
				]), Color("8c7655"), 3.1, true)
		"mud":
			draw_rect(rect, Color("425a5e66") if active else Color("63797a36"))
			var bank := Color("e2c687") if warning else Color("435d5e9c") if active else Color("586b6390")
			draw_rect(rect, bank, false, 1.8)
			if warning:
				draw_rect(rect.grow(-4.0), Color("a9d3bbbc"), false, 1.6)
			for offset in range(14, int(rect.size.x) - 9, 27):
				var at := rect.position + Vector2(offset, rect.size.y * 0.55)
				draw_line(at, at + Vector2(8, 0), Color("d4dec471"), 1.3, true)
		"dust":
			if not active and not warning:
				return
			draw_rect(rect, Color("efc88658") if active else Color("f8d39a37"))
			for offset in range(12, int(rect.size.x) - 8, 33):
				var at := rect.position + Vector2(offset, rect.size.y * 0.48)
				draw_line(at, at + Vector2(16, -3), Color("82653e99"), 1.6, true)
		"fissure":
			draw_rect(rect, Color("b53520a0") if active else Color("753a3361"))
			if active or warning:
				draw_rect(rect, Color("ffd07c") if warning else Color("ff9d52"), false, 2.5)
			var along := Vector2.RIGHT if rect.size.x > rect.size.y else Vector2.DOWN
			var length := rect.size.dot(along)
			var origin := rect.get_center() - along * length * 0.5
			var seam := PackedVector2Array()
			for offset in range(4, int(length), 14):
				seam.append(origin + along * offset + along.orthogonal() * sin(float(offset) * 0.21) * 6.0)
			if seam.size() > 1:
				draw_polyline(seam, Color("ffd084") if active or warning else Color("582d25ab"), 2.3, true)


func _draw_warning(enemy: Combat.Enemy) -> void:
	if enemy.warns_with_fissures():
		return
	if enemy.attack_bite or enemy.lane_attack == "mud_lunge":
		_draw_water_lane(enemy)
		return
	var angle := enemy.attack_direction.angle()
	_place(enemy.position, 1.0, false, angle)
	var strength := lerpf(0.16, 0.43, enemy.attack_progress)
	var fill := Color(0.77, 0.20, 0.10, strength)
	var border := Color("a8321de8")
	if enemy.attack_is_ground:
		_place(enemy.attack_target)
		draw_circle(Vector2.ZERO, enemy.attack_range, fill, true, -1.0, true)
		draw_arc(Vector2.ZERO, enemy.attack_range, 0.0, TAU, 44, border, 3.0, true)
		var mark := enemy.attack_range * 0.31
		draw_line(Vector2(-mark, -mark), Vector2(mark, mark), border, 2.5, true)
		draw_line(Vector2(-mark, mark), Vector2(mark, -mark), border, 2.5, true)
	elif enemy.attack_arc > 0.0:
		var ends := _fan(enemy.attack_range, enemy.attack_arc)
		var boundary := ends.duplicate()
		ends.insert(0, Vector2.ZERO)
		draw_colored_polygon(ends, fill)
		boundary.insert(0, Vector2.ZERO)
		boundary.append(Vector2.ZERO)
		draw_polyline(boundary, border, 2.5, true)
	else:
		var frames := _lane_outline(enemy.attack_range, enemy.lane_half_width()) if enemy.uses_locked_lane() or enemy.fissure_return else PackedVector2Array([
			Vector2(0, -enemy.radius), Vector2(enemy.attack_range - 15.0, -enemy.radius),
			Vector2(enemy.attack_range, 0), Vector2(enemy.attack_range - 15.0, enemy.radius),
			Vector2(0, enemy.radius),
		])
		draw_colored_polygon(frames, fill)
		frames.append(frames[0])
		draw_polyline(frames, border, 2.5, true)
		for x in range(26, floori(enemy.attack_range) - 17, 32):
			draw_polyline(PackedVector2Array([
				Vector2(x - 5.0, -6.0), Vector2(x + 2.0, 0), Vector2(x - 5.0, 6.0)
			]), border, 1.8, true)


func _draw_water_lane(enemy: Combat.Enemy) -> void:
	var length := enemy.attack_range
	var width := enemy.lane_half_width()
	_place(enemy.position, 1.0, false, enemy.attack_direction.angle())
	var strength := lerpf(0.18, 0.40, enemy.attack_progress) if enemy.attack == Combat.Attack.WINDUP else 0.24
	var fill := Color(0.15, 0.47, 0.43, strength)
	var border := Color("8bd8bde8")
	if is_zero_approx(length):
		draw_circle(Vector2.ZERO, width, fill, true, -1.0, true)
		draw_arc(Vector2.ZERO, width, 0.0, TAU, 24, border, 2.8, true)
		return
	var outline := _lane_outline(length, width)
	draw_colored_polygon(outline, fill)
	outline.append(outline[0])
	draw_polyline(outline, border, 2.8, true)
	for x in range(16, floori(length) + 1, 34):
		var y := sin(x * 0.13) * width * 0.42
		var mark := 4.5 + fmod(x * 0.15, 6.0) + enemy.attack_progress * 4.0
		draw_arc(Vector2(x, y), mark, 0.0, TAU, 12, Color("dcf4dbaa"), 1.6, true)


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


func _draw_swing(swing: Swing) -> void:
	_place(swing.position, 1.0, false, swing.angle)
	var alpha := swing.left / SWING_LIFETIME
	var color := Color(1.0, 0.92, 0.64, alpha * 0.86)
	if swing.kind == "pierce":
		draw_line(Vector2(15, 0), Vector2(swing.radius, 0), color, 4.0, true)
		draw_line(Vector2(swing.radius - 15.0, -6.0), Vector2(swing.radius, 0), color, 3.0, true)
		draw_line(Vector2(swing.radius - 15.0, 6.0), Vector2(swing.radius, 0), color, 3.0, true)
	elif swing.kind == "slam":
		draw_arc(Vector2.ZERO, swing.radius, 0.0, TAU, 32, color, 4.0, true)
		draw_arc(Vector2.ZERO, swing.radius * 0.78, 0.0, TAU, 28, Color(1.0, 0.82, 0.46, alpha * 0.65), 1.7, true)
	elif swing.kind == "strip":
		var half_width := minf(swing.arc, swing.radius)
		var end := sqrt(swing.radius * swing.radius - half_width * half_width)
		var corners := PackedVector2Array([
			Vector2(0.0, -half_width), Vector2(end, -half_width), Vector2(swing.radius, 0.0),
			Vector2(end, half_width), Vector2(0.0, half_width),
		])
		draw_colored_polygon(corners, Color(1.0, 0.89, 0.54, alpha * 0.24))
		draw_line(Vector2(6.0, 0.0), Vector2(swing.radius, 0.0), color, 5.0, true)
	elif swing.kind == "aftershock":
		draw_arc(Vector2.ZERO, swing.radius, 0.0, TAU, 44, Color(1.0, 0.82, 0.46, alpha * 0.72), 2.0, true)
	else:
		var ends := _fan(swing.radius, swing.arc)
		draw_polyline(ends, color, 5.0, true)
		ends.insert(0, Vector2.ZERO)
		draw_colored_polygon(ends, Color(1.0, 0.89, 0.54, alpha * 0.16))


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
	var weapon := pose.attack_family if attack > 0.0 else idle_weapon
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
	_draw_hunter_weapon(weapon, aim, attack, bulk, skin.lerp(Color("ffd6a2"), recoil * 0.52), cloth)


func _hunter_torso_transform(at: Vector2, pose: HunterPose, facing: float, attack: float, factor: float) -> Transform2D:
	var recoil := pose.hurt_amount()
	var torso := at + Vector2(facing * (attack * 2.8 - recoil * 4.2), pose.body_bob() + recoil * 2.1)
	var lean := facing * (0.045 * pose.gait + attack * 0.09 - recoil * 0.24)
	var stretch := Vector2(facing * (1.0 + recoil * 0.07), 1.0 - recoil * 0.10)
	return Transform2D(lean, stretch * factor, 0.0, torso)


func _starter_held(slot: int) -> bool:
	return slot == 0 and game.weapons[0] == Catalog.HUNTERS[game.selected_hunter].weapon


func _hunter_idle_weapon() -> StringName:
	if not _starter_held(0):
		return &""
	var id := game.weapons[0]
	return StringName(Catalog.WEAPONS[id].get("family", id))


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


func _draw_hunter_weapon(weapon: StringName, aim: Vector2, attack: float, bulk: float, skin: Color, cloth: Color) -> void:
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
		if _atlas == null:
			draw_set_transform_matrix(weapon_transform)
			_draw_held_weapon(weapon)
		else:
			var throw_stretch := 1.0 + attack * (0.22 if weapon == &"sling" or weapon == &"bramble" else 0.0)
			draw_set_transform_matrix(weapon_transform * Transform2D(Vector2(throw_stretch, 0.0), Vector2.DOWN, Vector2.ZERO))
			_draw_atlas_region(weapon_atlas_center(weapon), WEAPON_FRAME)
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
	if enemy.boss_pattern == "stones" and enemy.attack_is_ground:
		_place(body, 1.0, facing < 0.0)
		var stone := Vector2(23.0, maxf(lerpf(10.0, -enemy.radius - 9.0, tension), 13.0 - body.y))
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
