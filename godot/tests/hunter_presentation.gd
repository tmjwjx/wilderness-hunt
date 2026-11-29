extends SceneTree

const Arena = preload("res://scripts/arena.gd")
const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Regions = preload("res://scripts/region_catalog.gd")
const HunterArt = preload("res://scripts/hunter_art.gd")
const WeaponArt = preload("res://scripts/weapon_art.gd")
const Preview = preload("res://scripts/hunter_preview.gd")
const STEP := 1.0 / 60.0

var _failures := 0


class Gallery extends "res://scripts/arena.gd":
	func _ready() -> void:
		game = Combat.new()
		_atlas = load(ATLAS_PATH)
		_scale = 1.55

	func _draw() -> void:
		draw_rect(Rect2(0, 0, 1200, 750), Color("342720"))
		for hunter in range(Catalog.HUNTERS.size()):
			@warning_ignore("integer_division")
			var corner := Vector2((hunter % 4) * 300, (hunter / 4) * 250)
			draw_rect(Rect2(corner + Vector2(7, 8), Vector2(286, 230)), Color("685140"))
			draw_string(ThemeDB.fallback_font, corner + Vector2(18, 31), String(Catalog.HUNTERS[hunter].id), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("f3d5ac"))
			game.selected_hunter = hunter
			var weapon: String = Catalog.HUNTERS[hunter].weapon
			game.weapons[0] = weapon
			_hunter_pose.reset()
			var idle_at := (corner + Vector2(78, 111)) / _scale
			_draw_hunter_motion(idle_at)
			_hunter_pose.tick(0.11, Vector2(18, 0))
			_hunter_pose.attack(StringName(Catalog.WEAPONS[weapon].get("family", weapon)), Vector2.RIGHT.rotated(-0.28))
			_draw_hunter_motion((corner + Vector2(189, 147)) / _scale)
			draw_set_transform_matrix(Transform2D.IDENTITY)


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	_verify_profiles_and_atlas()
	_verify_weapon_variants()
	_verify_motion()
	_verify_pickup_and_beast_motion()
	_verify_combat_actions()
	_verify_follow_ups()
	_verify_battle_feedback()
	var args := OS.get_cmdline_user_args()
	if _failures == 0 and args.size() == 2 and args[0] == "--capture":
		await _capture(args[1])
	print("Hunter presentation: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)


func _verify_profiles_and_atlas() -> void:
	var texture := load(Arena.ATLAS_PATH) as Texture2D
	var image := texture.get_image() if texture != null else null
	_check(texture != null and texture.get_size() == Vector2(Arena.atlas_size()), "Arena loads the rebuilt atlas.")
	_check(image != null and not image.is_empty() and Catalog.HUNTERS.size() == HunterArt.PROFILES.size(), "Atlas and hunter profiles are present.")
	if image == null or image.is_empty():
		return
	for weapon in Arena.HUNTER_WEAPONS:
		var corner := Vector2i((Arena.weapon_atlas_center(weapon) - Arena.WEAPON_FRAME * 0.5) * Arena.ATLAS_SCALE)
		var frame := image.get_region(Rect2i(corner, Vector2i(Arena.WEAPON_FRAME * Arena.ATLAS_SCALE)))
		_check(frame.get_used_rect().has_area(), "Held weapon has its own cached vector drawing: " + weapon)
	for kind in range(Catalog.enemy_count()):
		if Catalog.is_boss(kind):
			continue
		var size := Arena.beast_frame(kind)
		var first := _atlas_frame(image, Arena.beast_walk_cell(kind, 0), size)
		var second := _atlas_frame(image, Arena.beast_walk_cell(kind, 1), size)
		_check(first.get_used_rect().has_area() and second.get_used_rect().has_area() and first.get_data() != second.get_data(),
			"Each ordinary and elite beast has two distinct foot poses.")
	var silhouettes: Array[PackedByteArray] = []
	for hunter in range(Catalog.HUNTERS.size()):
		_check(HunterArt.PROFILES[hunter].id == Catalog.HUNTERS[hunter].id, "Sprite profile follows stable catalog order.")
		var idle := _atlas_frame(image, Arena.hunter_cell(hunter, false), Arena.HUNTER_FRAME)
		var hit := _atlas_frame(image, Arena.hunter_cell(hunter, true), Arena.HUNTER_FRAME)
		_check(idle.get_used_rect().has_area() and hit.get_used_rect().has_area() and idle.get_data() != hit.get_data(),
			"Each hunter has a distinct hurt frame.")
		var bytes := idle.get_data()
		var alpha := PackedByteArray()
		alpha.resize(bytes.size() / 4)
		for pixel in range(alpha.size()):
			alpha[pixel] = int(bytes[pixel * 4 + 3] > 120)
		for other in silhouettes:
			_check(alpha != other, "Every hunter's outline has its own shape.")
		silhouettes.append(alpha)


func _verify_weapon_variants() -> void:
	var sheet := load(WeaponArt.SHEET_PATH) as Texture2D
	var image := sheet.get_image() if sheet != null else null
	_check(image != null and not image.is_empty(), "The imported equipment texture is available.")
	if image == null or image.is_empty():
		return
	var silhouettes: Array[PackedByteArray] = []
	for id: String in Catalog.WEAPONS:
		var frame := WeaponArt.frame(StringName(id))
		if not Catalog.WEAPONS[id].has("family"):
			_check(not frame.has_area(), "The base weapons still use their existing artwork.")
			continue
		var image_rect := Rect2i(Vector2i.ZERO, image.get_size())
		_check(frame.has_area() and image_rect.encloses(frame), "The equipment ID has a real texture frame: " + id)
		if not frame.has_area() or not image_rect.encloses(frame):
			continue
		var sprite := image.get_region(frame)
		var used := sprite.get_used_rect()
		_check(used.has_area() and Rect2i(Vector2i.ONE, frame.size - Vector2i(2, 2)).encloses(used),
			"The weapon fits its frame with transparent spacing: " + id)
		sprite.convert(Image.FORMAT_RGBA8)
		var bytes := sprite.get_data()
		var alpha := PackedByteArray()
		alpha.resize(bytes.size() / 4)
		for pixel in range(alpha.size()):
			alpha[pixel] = int(bytes[pixel * 4 + 3] > 120)
		_check(alpha not in silhouettes, "Equipment variants have distinct silhouettes: " + id)
		silhouettes.append(alpha)
	_check(silhouettes.size() == 18, "All eighteen derived weapons have artwork.")

	var arena := _new_arena("sling")
	var preview := Preview.new()
	root.add_child(preview)
	for hunter in range(Catalog.HUNTERS.size()):
		arena.game.start(hunter)
		preview.present_hunter(hunter)
		var starter := StringName(Catalog.HUNTERS[hunter].weapon)
		_check(arena._hunter_idle_weapon() == starter and preview._weapon_id == starter,
			"The roster and held slot both use the same complete weapon ID.")
	preview.free()
	arena.free()


func _atlas_frame(image: Image, cell: int, frame: Vector2) -> Image:
	var start := Vector2i((Arena.atlas_center(cell) - frame * 0.5) * Arena.ATLAS_SCALE)
	return image.get_region(Rect2i(start, Vector2i(frame * Arena.ATLAS_SCALE)))


func _new_arena(weapon: String) -> Arena:
	var arena := Arena.new()
	arena.size = Vector2(1120.0, 620.0)
	root.add_child(arena)
	var game := Combat.new()
	arena.attach(game)
	game.start(0, 0)
	game._spawn_in = INF
	game.hazards.clear()
	game.weapons.assign([weapon, "", "", ""])
	return arena


func _verify_motion() -> void:
	var arena := _new_arena("sling")
	var game := arena.game
	var pose := arena._hunter_pose
	var original := game.player.position
	game.step(STEP, Vector2.LEFT)
	arena.tick(STEP)
	_check(game.player.visual_travel.is_equal_approx(game.player.position - original)
		and pose.gait > 0.0 and pose.facing == -1.0 and pose.step_offset(true) != pose.step_offset(false),
		"Actual travel drives opposite leg phases and lets the hunter face the way they walk.")
	var phase := pose.gait_phase
	game.player.position = Vector2(Combat.EDGE, game.size.y * 0.5)
	game.step(STEP, Vector2.LEFT)
	arena.tick(STEP)
	_check(game.player.visual_travel.is_zero_approx() and is_equal_approx(pose.gait_phase, phase), "Blocked input does not take a step.")
	for _frame in range(16):
		game.step(STEP, Vector2.ZERO)
		arena.tick(STEP)
	var bob := pose.body_bob()
	game.step(0.11, Vector2.ZERO)
	arena.tick(0.11)
	_check(is_zero_approx(pose.gait) and not is_equal_approx(pose.body_bob(), bob), "Idle has breathing motion with both feet still.")
	arena.set_screen_shake(false)
	game._injure(5, Vector2.DOWN, -1)
	_check(pose.hurt_amount() > 0.9 and is_zero_approx(arena._shake_left) and game.player.visual_travel.is_zero_approx(),
		"Actual damage creates character recoil independent of screen shake or walking.")
	game.toggle_pause()
	var before := pose.hurt_left
	arena.tick(0.5)
	_check(pose.hurt_left == before, "Combat pose timing freezes during pause.")
	game.toggle_pause()
	game.step(0.24, Vector2.ZERO)
	arena.tick(0.24)
	_check(is_zero_approx(pose.hurt_left), "Hurt settles after gameplay resumes.")
	arena.free()


func _verify_pickup_and_beast_motion() -> void:
	var arena := _new_arena("sling")
	var game := arena.game
	var start := game.player.position + Vector2(35, 0)
	game.drops.append(Combat.Drop.new(start, 1))
	game._collect_drops()
	_check(game.drops.is_empty() and game.materials == 1 and arena._pickup_flights.size() == 1,
		"Pickup rewards once and queues a visible flight.")
	if not arena._pickup_flights.is_empty():
		var flight := arena._pickup_flights[0]
		_check((flight.origin * game.size).is_equal_approx(start), "The material starts where it was on the ground.")
		game.toggle_pause()
		arena.tick(0.05)
		_check(flight.left == flight.duration, "Material movement waits during a pause.")
		game.toggle_pause()
		arena.tick(0.11)
		_check(flight.left > 0.0 and flight.left < flight.duration, "The material remains visible in flight.")
		arena.tick(0.28)
		_check(arena._pickup_flights.is_empty() and game.materials == 1, "Arrival does not award a second pickup.")
	game._spawn_enemy(game.player.position + Vector2(220, 0), Combat.EnemyKind.BOAR)
	var beast := game.enemies.back() as Combat.Enemy
	game._update_enemies(STEP)
	var step := beast.visual_step
	_check(beast.speed > 100.0 and step > 0.0 and beast.visual_gait > 0.0, "A pursuing boar uses the faster speed and visibly steps.")
	beast.staggered = 0.3
	game._update_enemies(0.15)
	_check(is_zero_approx(beast.visual_gait) and beast.visual_step == step, "An immobilized beast does not walk in place.")
	arena.free()


func _verify_combat_actions() -> void:
	for family in ["sling", "dart", "spear", "axe", "hammer", "bramble"]:
		var id: String = "sling_pair" if family == "sling" else family
		var arena := _new_arena(id)
		var game := arena.game
		var events: Array[StringName] = []
		game.hunter_attacked.connect(func(emitted: StringName, _direction: Vector2, _slot: int): events.append(emitted))
		game._fire(0.2)
		_check(events.is_empty(), "Dry targeting starts no hunter attack.")
		game._spawn_enemy(game.player.position + Vector2(-62, 0), Combat.EnemyKind.HORNBACK)
		game._fire(0.2)
		_check(events == [StringName(family)] and arena._weapon_recoil[0] > 0.0 and arena._weapon_aim[0] == Vector2.LEFT
			and arena._hunter_pose.attack_left == 0.0,
			"A purchased " + family + " swings from its floating slot once.")

		if family == "sling":
			_check(game.projectiles.size() == 2, "Two sling stones still share one fire event.")
		arena.free()

	var primary := _new_arena("sling")
	primary.game._spawn_enemy(primary.game.player.position + Vector2(-62, 0), Combat.EnemyKind.HORNBACK)
	primary.game._fire(0.2)
	_check(primary._hunter_pose.attack_family == &"sling" and primary._hunter_pose.facing == -1.0,
		"The held starting sling still gets a hand gesture.")
	primary.free()


func _verify_follow_ups() -> void:
	var arena := _new_arena("axe_twin")
	var game := arena.game
	var axe_directions: Array[Vector2] = []
	game.hunter_attacked.connect(func(_family: StringName, direction: Vector2, _slot: int): axe_directions.append(direction))
	game._spawn_enemy(game.player.position + Vector2(55, 0), Combat.EnemyKind.HORNBACK)
	game._spawn_enemy(game.player.position + Vector2(-74, 0), Combat.EnemyKind.HORNBACK)
	game._fire(0.2)
	_check(axe_directions.size() == 1, "Scheduling an axe backswing does not animate it early.")
	game._update_pending_strikes(0.3)
	_check(axe_directions.size() == 2 and axe_directions[0].dot(axe_directions[1]) < -0.95,
		"The executed backswing turns the hunter for a second real swing.")
	arena.free()

	arena = _new_arena("hammer_ripple")
	game = arena.game
	var hammer_events: Array[StringName] = []
	game.hunter_attacked.connect(func(family: StringName, _direction: Vector2, _slot: int): hammer_events.append(family))
	game._spawn_enemy(game.player.position + Vector2(46, 0), Combat.EnemyKind.HORNBACK)
	game._fire(0.2)
	game._update_pending_strikes(0.7)
	_check(hammer_events == [&"hammer"], "A ground aftershock does not animate a second hammer swing.")
	arena.free()


func _verify_battle_feedback() -> void:
	_verify_steps_and_recoil()
	_verify_projectile_feedback()
	_verify_thorn_release_points()
	_verify_beast_feedback_and_budget()
	_verify_armor_feedback()
	_verify_enemy_strikes()
	_verify_leap_and_fissure_feedback()
	for kind in ["sweep", "pierce", "strip", "slam", "aftershock"]:
		var trace := Arena.swing_trace(kind, 240.0, 2.2, 0.7)
		var length := 0.0
		for index in range(1, trace.size()):
			length += trace[index - 1].distance_to(trace[index])
		_check(trace.size() >= 2 and length <= 36.0, "Each melee effect uses a short trace, including " + kind + ".")
		_check(trace != Arena.swing_trace(kind, 240.0, 2.2, 0.2), "The short " + kind + " trace animates over the resolved strike.")


func _verify_armor_feedback() -> void:
	var arena := _new_arena("sling")
	var game := arena.game
	game._spawn_enemy(game.player.position + Vector2.RIGHT * 90.0, Combat.EnemyKind.ELITE_HORNBACK)
	var beast := game.enemies[0]
	beast.angle = PI
	var sling_damage := int(game.weapon_passive_stats(0).damage)
	game._fire(0.2)
	game._update_projectiles(0.3)
	var armor := arena._armor_impacts
	_check(beast.max_hp - beast.hp == roundi(sling_damage * 0.48)
		and armor.size() == 1 and not armor[0].pierced
		and armor[0].direction.is_equal_approx(Vector2.LEFT)
		and (armor[0].origin * game.size).is_equal_approx(beast.position),
		"The reduced projectile hit marks the real side of frontal armor.")
	var start_hp := beast.hp
	game.weapons[0] = "spear"
	game._weapon_cooldowns.fill(0.0)
	game._fire(0.2)
	_check(start_hp - beast.hp == int(game.weapon_passive_stats(0).damage)
		and armor.size() == 2 and armor[1].pierced and armor[1].direction.is_equal_approx(Vector2.LEFT),
		"The actual spear strike penetrates the guarded side and selects split fragments.")
	game.toggle_pause()
	arena.tick(Arena.ARMOR_IMPACT_TIME + STEP)
	_check(armor.size() == 2, "Armor feedback stays still during pause.")
	game.toggle_pause()
	arena.tick(Arena.ARMOR_IMPACT_TIME + STEP)
	_check(armor.is_empty(), "Armor feedback expires without accumulating.")

	game.player.position = beast.position + Vector2.RIGHT * 90.0
	game.weapons[0] = "sling"
	game._weapon_cooldowns.fill(0.0)
	start_hp = beast.hp
	game._fire(0.2)
	game._update_projectiles(0.3)
	_check(start_hp - beast.hp == sling_damage and armor.is_empty(),
		"An ordinary flank shot applies full damage with ordinary feedback.")
	beast.burn_damage = 4
	beast.burn_left = 1.0
	game._update_burns(STEP)
	_check(armor.is_empty(), "A persistent damage tick does not masquerade as a breaking strike.")

	for _hit in range(Arena.MAX_ARMOR_IMPACTS + 3):
		game._hit_enemy(beast, 1, beast.position + Vector2.LEFT * 30.0)
	_check(armor.size() == Arena.MAX_ARMOR_IMPACTS, "Crowded armor effects stay within the draw budget.")
	game._enter_camp()
	_check(armor.is_empty(), "The next camp clears every remaining armor effect.")
	arena.free()


func _verify_steps_and_recoil() -> void:
	var arena := _new_arena("sling")
	var game := arena.game
	var planted := {}
	for _frame in range(42):
		game.step(STEP, Vector2.RIGHT)
		arena.tick(STEP)
		var foot := arena._hunter_pose.landing_foot
		if foot >= 0:
			planted[foot] = true
	_check(planted.has(0) and planted.has(1) and not arena._sparks.is_empty(), "Real motion alternates planted feet and emits local dust.")
	arena.set_screen_shake(false)
	var start := game.player.position
	var health := game.player.hp
	game.player.armor = 3
	game._injure(7, Vector2.DOWN, -1)
	var moved := game.player.position - start
	var torso := arena._hunter_torso_transform(game.player.position, arena._hunter_pose, 1.0, 0.0, 1.0)
	_check(moved.is_equal_approx(Vector2.DOWN * 22.0) and arena._hunter_pose.hurt_direction == Vector2.DOWN
		and torso.origin.y > game.player.position.y and is_zero_approx(arena._shake_left),
		"Damage keeps the simulation displacement and leans in the actual direction independently of settings.")
	_check(arena._hurt_amount == 4 and arena._hurt_amount == health - game.player.hp
		and arena._hurt_left > 0.0 and (arena._hurt_origin * game.size).is_equal_approx(game.player.position),
		"Damage feedback shows the actual amount after armor even with screen shake disabled.")
	game._injure(100, Vector2.RIGHT, -1)
	_check(arena._hurt_amount == 4 and game.player.hp == health - 4,
		"Invulnerability prevents false damage numbers.")
	game.player.invincible = 0.0
	game.player.position.x = Combat.EDGE
	game._injure(4, Vector2.LEFT, -1)
	_check(is_equal_approx(game.player.position.x, Combat.EDGE) and arena._hunter_pose.hurt_direction == Vector2.LEFT,
		"A wall blocks physical recoil but preserves the incoming cue direction.")
	arena.tick(Arena.HURT_MARK_TIME + STEP)
	_check(is_zero_approx(arena._hurt_left), "The damage number expires while the hunt plays.")

	game.player.invincible = 0.0
	game.player.position = Vector2(380, 180)
	game.enemies.clear()
	var enemy_at := game.player.position + Vector2.LEFT * 38.0
	game._spawn_enemy(enemy_at, Regions.Kind.COPPER_LIZARD)
	var armor := game.enemies.back() as Combat.Enemy
	armor.angle = PI
	armor.attack_time = 10.0
	start = game.player.position
	game._update_enemies(STEP)
	_check(game.player.position.is_equal_approx(start + Vector2.RIGHT * 22.0)
		and arena._hunter_pose.hurt_direction == Vector2.RIGHT,
		"A side collision knocks the hunter away from the beast's body and animates in that direction.")

	game.player.invincible = 0.0
	game.player.position = start
	armor.position = enemy_at
	armor.angle = 0.62
	game._update_enemies(STEP)
	var expected := start + Vector2.from_angle(armor.angle) * 22.0
	_check(game.player.position.is_equal_approx(expected),
		"An outward impact keeps the attacking beast's momentum and the matching hurt pose.")
	arena.free()


func _verify_thorn_release_points() -> void:
	for id: String in ["bramble", "bramble_root", "bramble_berry", "bramble_pod"]:
		var arena := _new_arena(id)
		var game := arena.game
		if id == "bramble":
			game.start(2)
		game._spawn_enemy(game.player.position + Vector2.RIGHT * 135.0, Combat.EnemyKind.ELITE_HORNBACK)
		game._fire(0.2)
		_check(game.zones.size() == 1, "A real thorn weapon casts its zone: " + id)
		if game.zones.size() != 1:
			arena.free()
			continue
		var zone := game.zones[0]
		var released := zone.cast_origin * game.size
		var landed := zone.position
		_check(zone.visual_weapon == StringName(id) and zone.flight_left > 0.0 and is_inf(zone.pulse_age)
			and (released.x > game.player.position.x if id == "bramble" else released.x < game.player.position.x),
			"The payload matches the real equipped item and leaves its hand or floating slot: " + id)
		var midair := Arena.thorn_flight_point(released, landed, 0.5)
		_check(Arena.thorn_flight_point(released, landed, 0.0).is_equal_approx(released)
			and Arena.thorn_flight_point(released, landed, 1.0).is_equal_approx(landed)
			and midair.y < released.lerp(landed, 0.5).y,
			"The short arc starts at the release and ends at the actual impact: " + id)
		arena.free()


func _verify_projectile_feedback() -> void:
	var arena := _new_arena("dart_return")
	var game := arena.game
	game._spawn_enemy(game.player.position + Vector2.RIGHT * 230.0, Combat.EnemyKind.HORNBACK)
	game._fire(0.2)
	_check(game.projectiles.size() == 1, "The dart fixture fires a real projectile.")
	if game.projectiles.is_empty():
		arena.free()
		return
	var dart := game.projectiles[0]
	_check(dart.visual_family == &"dart" and is_zero_approx(Arena.projectile_trace_length(dart)),
		"A new dart carries its correct material and starts with no trail.")
	game._update_projectiles(0.004)
	_check(Arena.projectile_trace_length(dart) > 0.0 and Arena.projectile_trace_length(dart) < 5.0,
		"Short flight cannot paint a long trail behind the launch point.")
	game._update_projectiles(0.035)
	_check(is_equal_approx(Arena.projectile_trace_length(dart), 19.0), "The trace caps well below projectile reach.")
	game._expire_projectile(0)
	_check(dart.homebound and is_zero_approx(Arena.projectile_trace_length(dart)),
		"Returning darts restart the trace when they change direction.")
	arena.free()


func _verify_beast_feedback_and_budget() -> void:
	var arena := _new_arena("hammer")
	var game := arena.game
	var point := game.player.position + Vector2(50, 0)
	game._spawn_enemy(point, Combat.EnemyKind.ELITE_HORNBACK)
	var armored := game.enemies[0]
	game._fire(0.2)
	_check(armored.position.x > point.x and armored.visual_push.x > 0.0
		and armored.visual_push.length() <= Combat.BEAST_RECOIL_LIMIT + 0.001 and armored.visual_push_left > 0.0
		and armored.visual_hit_direction == Vector2.RIGHT and Arena.beast_status(armored) == &"health",
		"A real hammer impact and push provide capped, directional feedback and a brief health mark.")
	armored.staggered = 0.2
	_check(Arena.beast_status(armored) == &"stagger", "Stagger takes priority over recent health.")
	armored.attack = Combat.Attack.WINDUP
	_check(Arena.beast_status(armored) == &"", "An active tell takes precedence over small status marks.")
	armored.attack = Combat.Attack.SEEK
	armored.attack_time = 10.0
	armored.staggered = 0.0
	armored.slowed = 2.0
	for _frame in range(45):
		game._update_enemies(STEP)
	_check(Arena.beast_status(armored) == &"slow" and is_zero_approx(armored.visual_push_left),
		"Only the slow marker remains after push and health feedback expire.")
	game._spawn_enemy(game.player.position + Vector2(0, -180), Combat.EnemyKind.BOAR)
	var small := game.enemies.back() as Combat.Enemy
	game._hit_enemy(small, 2, game.player.position)
	_check(Arena.beast_status(small) == &"", "A small beast has no health bar on ordinary impact.")
	game._spawn_enemy(game.player.position + Vector2(0, 185), Combat.EnemyKind.BOSS)
	var boss := game.enemies.back() as Combat.Enemy
	game._hit_enemy(boss, 6, game.player.position)
	_check(Arena.beast_status(boss) == &"", "Boss health remains solely in the main HUD.")

	for index in range(120):
		arena._on_impact(point, Combat.EnemyKind.BOAR, index % 2 != 0)
		arena._on_material_collected(point, 1)
		arena._on_swing(point, 0.1 * index, 100.0, 2.2, "sweep")
		arena._on_enemy_struck(point + Vector2(index, 0), 0.0, 45.0, 0.0, false)
	_check(arena._sparks.size() == Arena.MAX_SPARKS and arena._pickup_flights.size() == Arena.MAX_PICKUP_FLIGHTS
		and arena._swings.size() == Arena.MAX_SWINGS and arena._enemy_strikes.size() == Arena.MAX_ENEMY_STRIKES
		and (arena._enemy_strikes[-1].origin * game.size).is_equal_approx(point + Vector2(119, 0)),
		"Crowded effects stay within budget and retain the latest resolved enemy strike.")
	game.return_to_title()
	_check(arena._sparks.is_empty() and arena._swings.is_empty() and arena._pickup_flights.is_empty()
		and arena._enemy_strikes.is_empty(),
		"Leaving the arena retires transient effects.")
	arena.free()


func _verify_enemy_strikes() -> void:
	var arena := _new_arena("sling")
	var game := arena.game
	game.start(0, 1)
	game.hazards.clear()
	var target := game.player.position
	game._spawn_enemy(target - Vector2(260, 0), int(game.region().boss))
	var ape := game.enemies[0]
	game._start_windup(ape, Vector2.RIGHT)
	_check(not Arena._throw_in_flight(ape) and arena._enemy_strikes.is_empty(), "A windup begins before the stone is released.")
	var duration := ape.attack_time
	game._move_enemy(ape, duration * 0.75)
	var launch := Arena._throw_point(ape, Arena.THROW_RELEASE)
	var midair := Arena._throw_point(ape, (Arena.THROW_RELEASE + 1.0) * 0.5)
	_check(Arena._throw_in_flight(ape) and midair.y < launch.y and Arena._throw_point(ape, 1.0).is_equal_approx(target),
		"The Ancient Ape's stone starts at the raised hand and curves into the exact locked target.")
	game.set_size(Vector2(1350.0, 620.0))
	target = ape.attack_target
	_check(Arena._throw_point(ape, 1.0).is_equal_approx(target), "The flight keeps the target after an arena resize.")
	game.player.position = target + Vector2(0, ape.attack_range + 5.0)
	game._move_enemy(ape, duration * 0.26)
	_check(game.player.hp == game.player.max_hp and not Arena._throw_in_flight(ape)
		and arena._enemy_strikes.size() == 1, "Dodging a real throw leaves its landing effect without deducting health.")
	if not arena._enemy_strikes.is_empty():
		var landed := arena._enemy_strikes[0]
		_check((landed.origin * game.size).is_equal_approx(target) and landed.radius == ape.attack_range
			and is_zero_approx(landed.arc) and not landed.leaped,
			"The stone impact uses the same center and radius as its windup and actual damage.")
	game.toggle_pause()
	arena.tick(Arena.ENEMY_STRIKE_TIME + STEP)
	_check(arena._enemy_strikes.size() == 1, "An open pause freezes a landed attack.")
	game.toggle_pause()
	arena.tick(Arena.ENEMY_STRIKE_TIME + STEP)
	_check(arena._enemy_strikes.is_empty(), "Resuming retires the elapsed attack effect.")

	ape.attack_count = 2
	game.player.position = ape.position + Vector2(60, 0)
	game._start_windup(ape, Vector2.RIGHT)
	var health := game.player.hp
	game._move_enemy(ape, ape.attack_time + STEP)
	_check(arena._enemy_strikes.size() == 1 and game.player.hp < health and arena._hurt_amount == health - game.player.hp,
		"A real sweep produces visible impact and the matching damage number in one step.")
	if not arena._enemy_strikes.is_empty():
		var swept := arena._enemy_strikes[0]
		_check((swept.origin * game.size).is_equal_approx(ape.position) and swept.arc == ape.attack_arc
			and swept.radius == ape.attack_range and is_equal_approx(swept.angle, ape.attack_direction.angle()),
			"The sweep reflects the attacking beast's exact fan, reach and direction.")
	arena.free()


func _verify_leap_and_fissure_feedback() -> void:
	var arena := _new_arena("sling")
	var game := arena.game
	game.start(0, 1)
	game.hazards.clear()
	game._spawn_enemy(game.player.position - Vector2(140, 0), Regions.Kind.LEOPARD)
	var leopard := game.enemies[0]
	game._start_windup(leopard, Vector2.RIGHT)
	var duration := leopard.attack_time
	var landing := leopard.attack_target
	game.player.position += Vector2.DOWN * 135.0
	game._move_enemy(leopard, duration * 0.75)
	_check(leopard.attack_lands and not Arena._throw_in_flight(leopard), "A leopard winds up for a leap without drawing a projectile.")
	game._move_enemy(leopard, duration * 0.26)
	_check(leopard.position.is_equal_approx(landing) and arena._enemy_strikes.size() == 1
		and arena._enemy_strikes[0].leaped and (arena._enemy_strikes[0].origin * game.size).is_equal_approx(landing),
		"A leaping beast marks its actual landing even when the hunter has moved away.")
	game.return_to_title()
	game.start(0, 3)
	game._spawn_enemy(game.player.position - Vector2(200, 0), int(game.region().boss))
	var ashback := game.enemies[0]
	game._start_windup(ashback, Vector2.RIGHT)
	duration = ashback.attack_time
	game._move_enemy(ashback, duration * 0.75)
	_check(ashback.warns_with_fissures() and not Arena._throw_in_flight(ashback), "Ashback's eruption keeps its terrain-only warning.")
	game._move_enemy(ashback, duration * 0.26)
	_check(arena._enemy_strikes.is_empty(), "The eruption does not draw a false circular landing marker.")
	arena.free()


func _capture(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		_check(false, "A gallery capture needs native drawing.")
		return
	root.size = Vector2i(1200, 750)
	root.add_child(Gallery.new())
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	_check(frame != null and frame.save_png(path) == OK, "Saved the native hunter gallery.")
