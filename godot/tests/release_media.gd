extends SceneTree
# Invoke from the candidate pack with external driver and policy scripts.

const Main = preload("res://main.tscn")
const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Store = preload("res://scripts/run_store.gd")
const CAPTURE_SIZE := Vector2i(1728, 1080)
const VIDEO_FPS := 30
const STEP := 1.0 / 60.0
const MAX_ADVANCE_STEPS := 1200 * 60
const FIRST_SEED := 97001

var _scene: Control
var _game: Combat
var _policy: RefCounted
var _mode := ""
var _output := ""
var _screenshots := PackedStringArray()
var _stages: Array[Dictionary] = []
var _video_segments: Array[Dictionary] = []
var _recorded_frames := 0
var _heading := Vector2.DOWN
var _decision_heading := 0
var _tick := 0
var _last_decision := 0
var _route_count := 0
var _purchases: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _prepare():
		return
	if _mode == "screenshots" and not await _settle_screenshot_window():
		return
	if not await _capture("01-home-zh.png", "home_zh", Combat.Phase.TITLE, 36):
		return
	_scene.home.get_node("%OpenSettings").pressed.emit()
	_scene.home.get_node("%English").pressed.emit()
	_scene.home.get_node("%SettingsBack").pressed.emit()
	if not await _capture("02-home-en.png", "home_en", Combat.Phase.TITLE, 44):
		return

	if not _start_hunt(0) or not await _battle_segment("dry_valley_action", 360):
		return
	if not await _capture("03-dry-valley.png", "dry_valley", Combat.Phase.PLAY):
		return
	if not _advance_to(0, Combat.Phase.CAMP) or not await _capture("04-camp.png", "camp", Combat.Phase.CAMP, 90):
		return
	if not _advance_to(3, Combat.Phase.CAMP) or not await _capture("05-routes.png", "routes", Combat.Phase.CAMP, 105):
		return
	if not _finish_and_open_region(1) or not await _battle_segment("forest_action", 150):
		return
	if not await _capture("06-forest.png", "forest", Combat.Phase.PLAY):
		return
	if not _finish_and_open_region(2):
		return
	if _mode != "video":
		if not await _battle_segment("", 180):
			return
		if not _find_marsh_action() or not await _capture("07-marsh.png", "marsh", Combat.Phase.PLAY):
			return
	if not _finish_and_open_region(3) or not _advance_to(_game.wave_count() - 1, Combat.Phase.PLAY):
		return
	if not _find_boss_tell() or not await _capture("08-volcano-boss.png", "volcano_boss", Combat.Phase.PLAY):
		return
	if not await _battle_segment("volcano_boss_action", 150):
		return
	_write_manifest()


func _settle_screenshot_window() -> bool:
	var drawable_frames := 0
	var deadline := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if root.size == CAPTURE_SIZE and root.can_draw() and _scene._application_active:
			drawable_frames += 1
			if drawable_frames >= 30:
				return true
		else:
			drawable_frames = 0
	return _fail("The screenshot window did not become drawable at 1728×1080.")


func _prepare() -> bool:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or args[2] not in ["screenshots", "video", "check"]:
		return _fail("Pass an empty absolute output folder, absolute hunt_test_policy.gd path, and screenshots|video|check.")
	_mode = args[2]
	_output = args[0]
	if not _absolute(_output) or not _absolute(args[1]):
		return _fail("The output folder and policy paths must be absolute filesystem paths.")
	var folder := DirAccess.open(_output)
	if folder == null:
		return _fail("The output folder does not exist or cannot be read.")
	folder.include_hidden = true
	if not folder.get_files().is_empty() or not folder.get_directories().is_empty():
		return _fail("Use an empty output folder. Place the engine log and Movie Maker output elsewhere.")
	if _mode != "check" and DisplayServer.get_name() == "headless":
		return _fail("Screenshots and video require a rendering display. Use check for headless.")
	var policy_script := load(args[1]) as GDScript
	if policy_script == null or not policy_script.can_instantiate():
		return _fail("Could not load the external hunt policy.")
	_policy = policy_script.new()
	if not _policy.has_method(&"pick_direction") or not _policy.has_method(&"starter_route") or not _policy.has_method(&"shop"):
		return _fail("The capture policy must provide movement, route choices, and camp purchases.")
	var saves := _output.path_join("saves")
	if DirAccess.make_dir_absolute(saves) != OK:
		return _fail("Could not start an isolated save directory.")
	_scene = Main.instantiate()
	_scene.hunt_path = saves.path_join("checkpoint.cfg")
	_scene.profile_path = saves.path_join("profile.cfg")
	_scene.score_path = saves.path_join("records.cfg")
	_scene.preferences_path = saves.path_join("preferences.cfg")
	_scene.tutorial_path = saves.path_join("tutorial.cfg")
	var preferences := ConfigFile.new()
	preferences.set_value("locale", "language", "zh_CN")
	preferences.set_value("audio", "volume", 55 if _mode == "video" else 0)
	preferences.set_value("audio", "music_volume", 30 if _mode == "video" else 0)
	if Store.write_config(_scene.preferences_path, preferences) != OK:
		return _fail("Could not create isolated capture preferences.")
	root.add_child(_scene)
	_scene.set_physics_process(false)
	_game = _scene.game
	root.size = CAPTURE_SIZE
	var base_size := root.content_scale_size
	if base_size.x * CAPTURE_SIZE.y != base_size.y * CAPTURE_SIZE.x:
		return _fail("The capture dimensions must match the game's viewport aspect ratio.")
	if DisplayServer.get_name() != "headless":
		root.move_to_center()
	if _scene.arena._atlas == null or _scene.progress.run_count != 0:
		return _fail("Expected the imported candidate sprite atlas and a fresh profile.")
	create_timer(150.0, true, false, true).timeout.connect(func(): _fail("Timed out while waiting for the capture flow."))
	return true


func _start_hunt(region: int) -> bool:
	if not _scene.progress.region_available(region) or _game.phase != Combat.Phase.TITLE:
		return _fail("The requested region is not unlocked at Home.")
	_tick = 0
	_last_decision = 0
	_decision_heading = 0
	_heading = Vector2.DOWN
	_route_count = 0
	_purchases.clear()
	_game.rng.seed = FIRST_SEED + region
	_scene.home.get_node("%Start").pressed.emit()
	_scene.hunter_select._regions[region].pressed.emit()
	_scene.hunter_select._start.pressed.emit()
	if _scene.get_node("%HuntGuide").visible:
		_scene.get_node("%GuideAction").pressed.emit()
	if _game.phase != Combat.Phase.PLAY or _game.region_index != region or not _scene._checkpoint_error.is_empty():
		return _fail("Could not open a fresh hunt from the candidate roster.")
	return true


func _finish_and_open_region(region: int) -> bool:
	if not _advance_to(_game.wave_count() - 1, Combat.Phase.WON):
		return false
	_scene.get_node("%ReturnHome").pressed.emit()
	return _start_hunt(region)


func _advance_to(wave: int, phase: int) -> bool:
	_set_live_audio(false)
	for _step in range(MAX_ADVANCE_STEPS):
		if _game.phase == phase and _game.wave == wave:
			_sync_visible_hud()
			_set_live_audio(true)
			return true
		match _game.phase:
			Combat.Phase.PLAY, Combat.Phase.COLLECT:
				_battle_tick()
			Combat.Phase.CAMP:
				if not _leave_camp():
					return _fail("The policy could not leave camp.")
			Combat.Phase.PAUSE:
				_scene.get_node("%Resume").pressed.emit()
			_:
				break
	return _fail("Could not reach phase %d, wave %d. Region %s stopped in phase %d, wave %d." % [
		phase, wave + 1, _game.region().id, _game.phase, _game.wave + 1,
	])


func _leave_camp() -> bool:
	if not _game.route_options.is_empty():
		var route := int(_policy.starter_route(_game.region_index, _game.wave + 1, _route_count, _game.route_options.size()))
		if _game.region_index == 3:
			route = [0, 1, 1][_route_count]
		_scene.camp._choose_route(route)
		if not _game.route_options.is_empty():
			return false
		_route_count += 1
	_policy.shop(_game, _purchases)
	_decision_heading = (_decision_heading + 3) % _policy.STEERING_DIRECTIONS
	return _scene._checkpoint_error.is_empty() and _game.continue_hunt()


func _battle_tick() -> void:
	if _tick - _last_decision >= 6:
		_heading = _policy.pick_direction(_game, _heading, _decision_heading)
		_last_decision = _tick
	_game.step(STEP, _heading)
	_scene.arena.tick(STEP)
	_tick += 1


func _battle_segment(label: String, frames: int) -> bool:
	if not label.is_empty():
		_note_video_segment(label, frames)
	for _frame in range(frames):
		for _tick_in_frame in range(2):
			if _game.phase == Combat.Phase.PAUSE:
				_scene.get_node("%Resume").pressed.emit()
			if _game.phase != Combat.Phase.PLAY:
				return _fail("The %s battle segment ended before the planned clip." % _game.region().id)
			_battle_tick()
		if _mode == "video":
			_sync_visible_hud()
			await process_frame
	_sync_visible_hud()
	return true


func _find_boss_tell() -> bool:
	for _step in range(900):
		if _game.phase != Combat.Phase.PLAY:
			break
		for enemy in _game.enemies:
			if Catalog.is_boss(enemy.kind) and enemy.attack_progress >= 0.35:
				_sync_visible_hud()
				return true
		_battle_tick()
	return _fail("The Volcano boss never showed a live attack warning.")


func _find_marsh_action() -> bool:
	for _step in range(360):
		if _game.phase != Combat.Phase.PLAY:
			break
		for enemy in _game.enemies:
			if enemy.position.distance_squared_to(_game.player.position) < 315.0 * 315.0:
				_sync_visible_hud()
				return true
		_battle_tick()
	return _fail("Marsh did not produce a nearby beast for its capture.")


func _capture(filename: String, state: String, phase: int, video_hold := 0) -> bool:
	await process_frame
	if root.size != CAPTURE_SIZE or _game.phase != phase:
		return _fail("Unexpected window size %s or phase %d for %s (expected %s, phase %d)." % [
			str(root.size), _game.phase, filename, str(CAPTURE_SIZE), phase,
		])
	if not _valid_capture_state(state):
		return _fail("The scene does not contain the expected visible state for %s." % filename)
	if _mode != "check":
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image == null or image.is_empty():
			return _fail("No pixels were returned for %s." % filename)
		if image.get_size() != CAPTURE_SIZE:
			return _fail("The root image for %s is %s, expected %s." % [filename, image.get_size(), CAPTURE_SIZE])
		if not _has_image_contrast(image):
			return _fail("The root image for %s was blank." % filename)
		if _mode == "screenshots" and image.save_png(_output.path_join(filename)) != OK:
			return _fail("Could not write %s." % filename)
	if _mode != "video":
		_screenshots.append(filename)
	_stages.append({
		"state": state, "locale": TranslationServer.get_locale(), "phase": _game.phase,
		"region": _game.region().id if phase != Combat.Phase.TITLE else "",
		"wave": _game.wave + 1 if phase != Combat.Phase.TITLE else 0,
		"hp": _game.player.hp, "kills": _game.kills, "beasts": _game.enemies.size(),
		"offers": _game.offers.size(), "routes": _game.route_options.size(), "filename": filename,
	})
	if video_hold > 0:
		_note_video_segment(state, video_hold)
		if _mode == "video":
			for _frame in range(video_hold):
				await process_frame
	return true


func _valid_capture_state(state: String) -> bool:
	match state:
		"home_zh", "home_en":
			var locale := "zh_CN" if state == "home_zh" else "en"
			return _scene.home.is_visible_in_tree() and TranslationServer.get_locale() == locale
		"camp":
			return _scene.camp.is_visible_in_tree() and _game.wave == 0 and _game.offers.size() == Combat.OFFER_COUNT
		"routes":
			return _scene.camp.is_visible_in_tree() and _game.wave == 3 and _game.route_options.size() == 2
		"volcano_boss":
			return _scene.arena.is_visible_in_tree() and _game.region_index == 3 and _game.wave == _game.wave_count() - 1
	return _scene.arena.is_visible_in_tree() and _game.wave == 0 and not _game.enemies.is_empty()


func _note_video_segment(label: String, frames: int) -> void:
	_video_segments.append({"state": label, "start_frame": _recorded_frames, "frames": frames})
	_recorded_frames += frames


func _sync_visible_hud() -> void:
	if _game.kills > _scene.best:
		_scene.best = _game.kills
		_scene.best_label.text = str(_scene.best)
	_scene._sync_hud()


func _set_live_audio(enabled: bool) -> void:
	if _mode == "video":
		_scene.sound_bank.set_volume(55 if enabled else 0)
		_scene.sound_bank.set_music_volume(30 if enabled else 0)


func _write_manifest() -> void:
	var version := String(ProjectSettings.get_setting("application/config/version", ""))
	var manifest := FileAccess.open(_output.path_join("capture.json"), FileAccess.WRITE)
	if version.is_empty() or manifest == null:
		_fail("Could not write the versioned capture manifest.")
		return
	var image_size := [CAPTURE_SIZE.x, CAPTURE_SIZE.y]
	var data := {
		"version": version, "mode": _mode, "size": image_size, "screenshots": _screenshots, "stages": _stages,
		"video": {"fps": VIDEO_FPS, "planned_frames": _recorded_frames,
			"seconds": _recorded_frames / float(VIDEO_FPS), "segments": _video_segments},
	}
	var wrote := manifest.store_string(JSON.stringify(data, "\t") + "\n")
	manifest.close()
	if not wrote:
		_fail("Could not store the capture manifest.")
		return
	print("Capture %s complete for %s (%d states)." % [_mode, version, _stages.size()])
	quit(0)


static func _absolute(path: String) -> bool:
	return path.is_absolute_path() and "://" not in path


static func _has_image_contrast(image: Image) -> bool:
	var lightest := 0.0
	var darkest := 1.0
	for row in range(1, 8):
		for column in range(1, 8):
			var pixel := image.get_pixel(floori(image.get_width() * column / 8.0), floori(image.get_height() * row / 8.0))
			if pixel.a < 0.5:
				continue
			var brightness := pixel.get_luminance()
			lightest = maxf(lightest, brightness)
			darkest = minf(darkest, brightness)
	return lightest - darkest > 0.06


func _fail(message: String) -> bool:
	printerr(message)
	quit(1)
	return false
