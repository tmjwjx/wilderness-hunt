extends SceneTree

const Arena = preload("res://scripts/arena.gd")
const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const HunterArt = preload("res://scripts/hunter_art.gd")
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
	_verify_motion()
	_verify_pickup_and_beast_motion()
	_verify_combat_actions()
	_verify_follow_ups()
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
	var image := Image.load_from_file(ProjectSettings.globalize_path(Arena.ATLAS_PATH))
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
