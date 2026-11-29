extends SceneTree

const Scene = preload("res://main.tscn")
const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Store = preload("res://scripts/run_store.gd")

const WINDOW_SIZE := Vector2i(1920, 1080)
const ENEMY_CAP := 85
const WARMUP_FRAMES := 30
const SAMPLED_FRAMES := 180

var _scene: Control
var _game: Combat
var _passed := true


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("The frame-time test needs a native game window.")
		quit(1)
		return

	_scene = Scene.instantiate()
	var path := "user://peak-test-%d" % OS.get_process_id()
	_scene.hunt_path = path + "-hunt.cfg"
	_scene.score_path = path + "-score.cfg"
	_scene.preferences_path = path + "-settings.cfg"
	_scene.profile_path = path + "-profile.cfg"
	_scene.tutorial_path = path + "-tutorial.cfg"
	root.add_child(_scene)
	if _scene.arena._atlas == null:
		printerr("The arena sprite atlas needs to be imported before sampling.")
		quit(1)
		return
	_scene._tutorial_seen = true
	_scene._set_volume(0)
	_scene._set_music_volume(0)
	_game = _scene.game

	Engine.max_fps = 60
	root.size = WINDOW_SIZE
	root.move_to_center()
	# macOS can briefly deactivate the new window while applying its first resize.
	var drawable_frames := 0
	for _frame in range(240):
		await process_frame
		if root.can_draw() and _scene._application_active and DisplayServer.window_get_size() == WINDOW_SIZE:
			drawable_frames += 1
			if drawable_frames == WARMUP_FRAMES:
				break
		else:
			drawable_frames = 0
	if drawable_frames < WARMUP_FRAMES:
		printerr("The test window did not become drawable at 1920×1080.")
		quit(1)
		return
	print("Device: %s, %s %s, %s. Screen %s Hz, window %s." % [
		RenderingServer.get_video_adapter_name(), OS.get_name(), OS.get_version(),
		RenderingServer.get_current_rendering_driver_name(), DisplayServer.screen_get_refresh_rate(),
		str(DisplayServer.window_get_size()),
	])
	for region in range(Catalog.REGIONS.size()):
		await _sample_region(region)

	for filename in [_scene.hunt_path, _scene.score_path, _scene.preferences_path, _scene.profile_path, _scene.tutorial_path]:
		Store.clear(filename)
	print("High-density frame-time budget: %s" % ("passed" if _passed else "failed"))
	quit(0 if _passed else 1)


func _sample_region(region: int) -> void:
	_scene._start_game(0, region, 0)
	_game.rng.seed = 37112 + region
	_game.wave = 14
	var equipment: Array[String] = ["sling", "axe", "bramble", "dart_return"]
	_game.weapons.assign(equipment)
	_game.weapon_levels.fill(3)
	_game._begin_wave(false, false)
	# Keep the pressure fixture running for the whole sample. This test measures drawing.
	_game.player.invincible = 999.0
	_fill_field()

	var durations: Array[float] = []
	var minimum_enemies := ENEMY_CAP
	var first_draw := 0
	var previous_tick := 0
	var playing_frames := 0
	var drawable_frames := 0
	var elapsed := 0.0
	for tick in range(WARMUP_FRAMES + SAMPLED_FRAMES + 1):
		await process_frame
		var now := Time.get_ticks_usec()
		if tick == WARMUP_FRAMES:
			first_draw = Engine.get_frames_drawn()
		elif tick > WARMUP_FRAMES:
			var ms := float(now - previous_tick) / 1000.0
			durations.append(ms)
			elapsed += ms
			minimum_enemies = mini(minimum_enemies, _game.enemies.size())
			if _game.phase == Combat.Phase.PLAY:
				playing_frames += 1
			if root.can_draw() and DisplayServer.window_get_size() == WINDOW_SIZE:
				drawable_frames += 1
		previous_tick = now
		if tick % 9 == 0:
			_fill_field()
		var t := float(tick) / 70.0
		var target := _game.size * Vector2(0.5 + 0.35 * cos(t), 0.5 + 0.30 * sin(t))
		_drive(_game.player.position.direction_to(target))
	_drive(Vector2.ZERO)

	durations.sort()
	var drawn := Engine.get_frames_drawn() - first_draw
	var p95 := durations[ceili(0.95 * durations.size()) - 1]
	var fps := SAMPLED_FRAMES * 1000.0 / elapsed
	var passed := (
		drawn >= SAMPLED_FRAMES - 2 and playing_frames == SAMPLED_FRAMES and minimum_enemies >= 60
		and drawable_frames == SAMPLED_FRAMES and fps >= 59.0 and p95 <= 20.0
	)
	_passed = _passed and passed
	print("%s: %.2f FPS, p95 %.2f ms, %d draws, %d–%d beasts, %s." % [
		Catalog.REGIONS[region].id, fps, p95, drawn, minimum_enemies, ENEMY_CAP, "passed" if passed else "failed",
	])
	if not passed:
		print("Gate detail: %d/%d active battle frames, %d drawable, phase %d, window %s." % [
			playing_frames, SAMPLED_FRAMES, drawable_frames, _game.phase, str(DisplayServer.window_get_size()),
		])


func _fill_field() -> void:
	var pool := _game._spawn_pool(_game.wave)
	for attempt in range(100):
		if _game.enemies.size() + _game.spawns.size() >= ENEMY_CAP:
			break
		var at := Vector2(
			_game.rng.randf_range(28, _game.size.x - 28),
			_game.rng.randf_range(28, _game.size.y - 28),
		)
		var kind: int = pool[_game.rng.randi_range(0, pool.size() - 1)]
		if at.distance_squared_to(_game.player.position) < 95.0 * 95.0:
			continue
		if not _game._terrain_contains(at, "roots", float(Catalog.enemy(kind).radius)):
			_game._spawn_enemy(at, kind)


func _drive(direction: Vector2) -> void:
	_act(&"move_left", -direction.x)
	_act(&"move_right", direction.x)
	_act(&"move_up", -direction.y)
	_act(&"move_down", direction.y)


func _act(action: StringName, amount: float) -> void:
	if amount >= 0.05:
		Input.action_press(action, amount)
	else:
		Input.action_release(action)
