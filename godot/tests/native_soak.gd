extends SceneTree
# Invoke through native_soak.py so this script and its policy stay outside the release pack.

const Main = preload("res://main.tscn")
const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Progress = preload("res://scripts/hunt_progress.gd")
const Store = preload("res://scripts/run_store.gd")
const WINDOW_SIZE := Vector2i(1920, 1080)
const MAX_HUNT_TICKS := 1200 * 60
const REGION_COUNT := 3
const FIRST_SEED := 97001
const PIXEL_SAMPLE_TICKS := 600

var _policy: RefCounted
var _scene: Control
var _report: FileAccess
var _headless_realtime := false
var _offscreen := false
var _render_target: SubViewport
var _offscreen_frames := 0
var _offscreen_samples := 0
var _last_image_hash := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args.size() > 3 or (args.size() == 3 and args[2] not in ["--probe", "--realtime", "--offscreen", "--verify-restart"]):
		_fail("Pass a fresh absolute report directory and the absolute hunt_test_policy.gd path.")
		return
	var probe := args.size() == 3 and args[2] == "--probe"
	_headless_realtime = args.size() == 3 and args[2] == "--realtime"
	_offscreen = args.has("--offscreen")
	var scratch := args[0]
	if not scratch.is_absolute_path() or not args[1].is_absolute_path() or not DirAccess.dir_exists_absolute(scratch):
		_fail("The report directory and policy must use absolute paths, and the report directory must exist.")
		return
	if args.has("--verify-restart"):
		await _verify_restart(scratch)
		return
	var report_path := scratch.path_join("events.jsonl")
	var saves := scratch.path_join("saves")
	if FileAccess.file_exists(report_path) or DirAccess.dir_exists_absolute(saves) or DirAccess.make_dir_absolute(saves) != OK:
		_fail("Use a fresh report directory.")
		return
	_report = FileAccess.open(report_path, FileAccess.WRITE)
	var policy := load(args[1]) as GDScript
	if _report == null or policy == null or not policy.can_instantiate():
		_fail("Could not open the event report or load the external hunt policy.")
		return
	_policy = policy.new()

	await _open_scene(saves)
	if _scene.arena._atlas == null or _scene.game.phase != Combat.Phase.TITLE or _scene.progress.run_count != 0:
		_fail("Expected an imported sprite atlas and a fresh profile on the title screen.")
		return
	if probe:
		_event("probe", {"version": _version(), "atlas": str(_scene.arena._atlas.get_size()), "ok": true})
		quit(0)
		return
	if (DisplayServer.get_name() == "headless") != _headless_realtime:
		_fail("Use --realtime for a real-time headless run or --window for the native display run.")
		return
	if not is_equal_approx(Engine.time_scale, 1.0) or Engine.physics_ticks_per_second != 60:
		_fail("The soak requires 1× speed and 60 physics ticks per second.")
		return

	_scene._set_volume(0 if _headless_realtime or _offscreen else 6)
	_scene._set_music_volume(0 if _headless_realtime or _offscreen else 6)
	Engine.max_fps = 60
	if _offscreen:
		root.min_size = Vector2i(160, 76)
		root.size = Vector2i(300, 115)
		root.title = "Wilderness Hunt · GPU Stability Test"
		root.unfocusable = true
		RenderingServer.render_loop_enabled = false
		process_frame.connect(_draw_offscreen)
		RenderingServer.frame_post_draw.connect(_count_offscreen_frame)
		await create_timer(0.45).timeout
	else:
		root.size = WINDOW_SIZE
		if not _headless_realtime:
			root.title = "Wilderness Hunt · Stability Test"
			root.move_to_center()
	await process_frame
	var mode := "offscreen_gpu" if _offscreen else ("realtime_headless" if _headless_realtime else "native")
	_event(mode, {
		"version": _version(), "godot": Engine.get_version_info().string, "os": OS.get_name(),
		"driver": DisplayServer.get_name(), "renderer": RenderingServer.get_current_rendering_driver_name(),
		"gpu": RenderingServer.get_video_adapter_name(), "audio": AudioServer.get_driver_name(),
		"window": str(root.size), "pads": Input.get_connected_joypads().size(), "time_scale": Engine.time_scale,
		"physics_hz": Engine.physics_ticks_per_second, "pid": OS.get_process_id(),
		"render_target": str(_render_target.size) if _offscreen else "",
	})
	var start_draws := _drawn_frames()
	var start_desktop_frames := Engine.get_frames_drawn()
	var cleared := 0
	for region in range(REGION_COUNT):
		if not await _hunt_live(region, FIRST_SEED + region):
			break
		cleared += 1
		await create_timer(1.0).timeout
		_scene.get_node("%ReturnHome").pressed.emit()
		if _scene.game.phase != Combat.Phase.TITLE:
			_fail("Could not return home after a completed hunt.")
			return
		await create_timer(1.0).timeout

	_drive(Vector2.ZERO)
	var profile := Progress.new()
	profile.load_from(_scene.profile_path)
	var checkpoint_cleared := _checkpoint_gone()
	var passed := cleared == REGION_COUNT and profile.clear_count == REGION_COUNT and profile.run_count == REGION_COUNT and checkpoint_cleared
	var desktop_frames := Engine.get_frames_drawn() - start_desktop_frames
	if _offscreen:
		passed = passed and desktop_frames == 0
	_event("terminal", {
		"clear": cleared, "attempts": profile.run_count, "persisted_clears": profile.clear_count,
		"checkpoint_cleared": checkpoint_cleared, "draws": _drawn_frames() - start_draws,
		"sampled_images": _offscreen_samples, "desktop_frames": desktop_frames, "passed": passed,
	})
	_stop_offscreen()
	await process_frame
	quit(0 if passed else 1)


func _open_scene(saves: String) -> void:
	_scene = Main.instantiate()
	_scene.score_path = saves.path_join("records.cfg")
	_scene.preferences_path = saves.path_join("preferences.cfg")
	_scene.hunt_path = saves.path_join("checkpoint.cfg")
	_scene.profile_path = saves.path_join("profile.cfg")
	_scene.tutorial_path = saves.path_join("tutorial.cfg")
	if _offscreen:
		_render_target = SubViewport.new()
		_render_target.size = WINDOW_SIZE
		@warning_ignore("integer_division")
		var logical_width := WINDOW_SIZE.x * root.content_scale_size.y / WINDOW_SIZE.y
		_render_target.size_2d_override = Vector2i(logical_width, root.content_scale_size.y)
		_render_target.size_2d_override_stretch = true
		_render_target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(_render_target)
		_render_target.add_child(_scene)
	else:
		root.add_child(_scene)
	await process_frame


func _draw_offscreen() -> void:
	RenderingServer.force_draw(false)


func _count_offscreen_frame() -> void:
	_offscreen_frames += 1


func _drawn_frames() -> int:
	return _offscreen_frames if _offscreen else Engine.get_frames_drawn()


func _sample_offscreen(region: String, ticks: int) -> bool:
	RenderingServer.force_sync()
	var image := _render_target.get_texture().get_image()
	if image == null or image.get_size() != WINDOW_SIZE:
		_event("error", {"message": "No 1080p frame was available for readback.", "region": region, "ticks": ticks})
		return false
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(image.get_data())
	var fingerprint := digest.finish().hex_encode()
	if fingerprint == _last_image_hash:
		_event("error", {"message": "The GPU target stopped changing.", "region": region, "ticks": ticks})
		return false
	if ticks == PIXEL_SAMPLE_TICKS:
		var folder: String = _scene.profile_path.get_base_dir().get_base_dir()
		if image.save_png(folder.path_join(region + "-render.png")) != OK:
			_event("error", {"message": "Unable to save the sampled frame.", "region": region})
			return false
	_last_image_hash = fingerprint
	_offscreen_samples += 1
	_event("image_sample", {"region": region, "ticks": ticks, "draws": _offscreen_frames, "sha256": fingerprint})
	return true


func _stop_offscreen() -> void:
	if not is_instance_valid(_render_target):
		return
	if process_frame.is_connected(_draw_offscreen):
		process_frame.disconnect(_draw_offscreen)
		RenderingServer.frame_post_draw.disconnect(_count_offscreen_frame)
		RenderingServer.render_loop_enabled = true
		RenderingServer.force_sync()
	_render_target.free()


func _verify_restart(scratch: String) -> void:
	if DisplayServer.get_name() != "headless":
		_fail("Use a new headless process to reopen a soak profile.")
		return
	var end_states: Dictionary[String, Dictionary] = {}
	for line in FileAccess.get_file_as_string(scratch.path_join("events.jsonl")).split("\n", false):
		var event: Variant = JSON.parse_string(line)
		if event is Dictionary and event.get("event") == "result" and event.get("region") is String:
			end_states[event.region] = event
	await _open_scene(scratch.path_join("saves"))
	var profile: Progress = _scene.progress
	var journal := profile.recent_hunts()
	var reopened: Array[String] = []
	for region in range(REGION_COUNT):
		var ground: Dictionary = Catalog.REGIONS[region]
		var expected: Dictionary = end_states.get(ground.id, {})
		var matching := journal.filter(func(entry: Dictionary): return entry.region == ground.id)
		if matching.size() != 1 or not profile.has_cleared(region, 0):
			continue
		var entry: Dictionary = matching[0]
		var details: Dictionary = entry.get("playtest", {})
		if entry.won and entry.difficulty == 0 and entry.wave == ground.waves.size() and expected.get("won", false) \
			and entry.wave == expected.get("wave", -1) and details.get("routes") == expected.get("routes") \
			and not details.get("loadout", []).is_empty() and details.get("battle_seconds", 0.0) > 0.0:
			reopened.append(ground.id)
	var passed: bool = (
		profile.run_count == REGION_COUNT and profile.clear_count == REGION_COUNT and journal.size() == REGION_COUNT
		and end_states.size() == REGION_COUNT and reopened.size() == REGION_COUNT and _checkpoint_gone()
		and _scene.game.phase == Combat.Phase.TITLE and not _scene.home.get_node("%Continue").visible
	)
	var report := FileAccess.open(scratch.path_join("profile-restart.json"), FileAccess.WRITE)
	if report == null:
		_fail("Unable to write the cold restart verification.")
		return
	report.store_line(JSON.stringify({
		"passed": passed, "version": _version(), "pid": OS.get_process_id(),
		"clears": profile.clear_count, "journal_runs": journal.size(), "grounds": reopened,
		"checkpoint_cleared": _checkpoint_gone(),
	}))
	report.close()
	quit(0 if passed else 1)


func _hunt_live(region: int, seed_number: int) -> bool:
	var combat: Combat = _scene.game
	combat.rng.seed = seed_number
	_scene._confirm_start(0, region, 0)
	await process_frame
	if _scene.get_node("%HuntGuide").visible:
		_scene.get_node("%GuideAction").pressed.emit()
	if combat.phase != Combat.Phase.PLAY:
		_event("error", {
			"message": "Unable to start the selected region.", "region": region,
			"phase": int(combat.phase), "checkpoint_error": _scene._checkpoint_error,
			"pending_confirmation": _scene._confirmed_action.is_valid(),
		})
		return false
	if not _check_saved_wave(combat, Combat.Phase.PLAY):
		return false

	var heading := Vector2.DOWN
	var ticks := 0
	var boss_ticks := 0
	var camps := 0
	var focus_pauses := 0
	var routes: Array[String] = []
	var purchases: Array[String] = []
	var started := Time.get_ticks_msec()
	var start_draws := _drawn_frames()
	var start_samples := _offscreen_samples
	var region_id: String = Catalog.REGIONS[region].id
	_event("run", {"region": region_id, "seed": seed_number, "difficulty": "normal", "arena": str(combat.size)})
	while ticks < MAX_HUNT_TICKS and combat.phase in [Combat.Phase.PAUSE, Combat.Phase.CAMP, Combat.Phase.PLAY, Combat.Phase.COLLECT]:
		await physics_frame
		match combat.phase:
			Combat.Phase.PAUSE:
				_drive(Vector2.ZERO)
				focus_pauses += 1
				_scene.get_node("%Resume").pressed.emit()
			Combat.Phase.CAMP:
				_drive(Vector2.ZERO)
				camps += 1
				await create_timer(0.65).timeout
				if not combat.route_options.is_empty():
					var route_index := int(_policy.starter_route(region, camps, routes.size(), combat.route_options.size()))
					routes.append(String(combat.route_options[route_index].id))
					_scene.camp._choose_route(route_index)
				_policy.shop(combat, purchases)
				if not _check_saved_wave(combat, Combat.Phase.CAMP):
					break
				_event("camp", {
					"region": region_id, "wave": camps, "hp": combat.player.hp, "materials": combat.materials,
					"draws": _drawn_frames() - start_draws, "elapsed_ms": Time.get_ticks_msec() - started,
				})
				_scene.camp._refresh()
				await create_timer(0.35).timeout
				if not combat.continue_hunt():
					_event("error", {"message": "Unable to continue from camp.", "region": region_id, "wave": camps})
					break
				if not _check_saved_wave(combat, Combat.Phase.PLAY):
					break
			Combat.Phase.PLAY, Combat.Phase.COLLECT:
				if ticks >= 6 and ticks % 6 == 0:
					heading = _policy.pick_direction(combat, heading, (camps * 3) % _policy.STEERING_DIRECTIONS)
				_drive(heading)
				if combat.wave == combat.wave_count() - 1:
					boss_ticks += 1
				ticks += 1
				if _offscreen and ticks % PIXEL_SAMPLE_TICKS == 0 and not _sample_offscreen(region_id, ticks):
					break
	_drive(Vector2.ZERO)
	var draws := _drawn_frames() - start_draws
	var elapsed_ms := Time.get_ticks_msec() - started
	var simulated_ms := ticks * 1000.0 / Engine.physics_ticks_per_second
	var pacing_ok := float(elapsed_ms) >= simulated_ms * 0.98 if _headless_realtime else draws >= ticks * 0.5
	var samples := _offscreen_samples - start_samples
	if _offscreen:
		@warning_ignore("integer_division")
		pacing_ok = pacing_ok and float(elapsed_ms) >= simulated_ms * 0.98 and samples == ticks / PIXEL_SAMPLE_TICKS
	var completed: bool = (
		combat.phase == Combat.Phase.WON and combat.wave == combat.wave_count() - 1
		and camps == combat.wave_count() - 1 and routes.size() == 3 and boss_ticks > 0 and pacing_ok
		and _scene._checkpoint_error.is_empty() and _checkpoint_gone()
	)
	_event("result", {
		"region": region_id, "won": combat.phase == Combat.Phase.WON, "complete": completed, "wave": combat.wave + 1,
		"ticks": ticks, "boss_ticks": boss_ticks, "camps": camps, "routes": routes, "purchases": purchases,
		"hp": combat.player.hp, "draws": draws, "focus_pauses": focus_pauses, "elapsed_ms": elapsed_ms,
		"simulated_ms": roundi(simulated_ms), "pacing_ok": pacing_ok, "sampled_images": samples,
	})
	return completed


func _check_saved_wave(combat: Combat, expected_phase: Combat.Phase) -> bool:
	var stored := Store.read(_scene.hunt_path)
	var passed: bool = (
		_scene._checkpoint_error.is_empty() and Combat.is_valid_snapshot(stored)
		and stored.phase == expected_phase and stored.wave == combat.wave and stored.run_id == combat.run_id
		and stored.materials == combat.materials and stored.weapons == combat.weapons
		and stored.owned_items == combat.owned_items
	)
	if not passed:
		_event("error", {
			"message": "Checkpoint differs from the current hunt.", "region": combat.region().id,
			"wave": combat.wave + 1, "phase": int(expected_phase), "checkpoint_error": _scene._checkpoint_error,
			"saved_wave": stored.get("wave", -1), "saved_phase": stored.get("phase", -1),
		})
	return passed


func _checkpoint_gone() -> bool:
	return not FileAccess.file_exists(_scene.hunt_path) and not FileAccess.file_exists(_scene.hunt_path + ".previous")


func _drive(direction: Vector2) -> void:
	_act(&"move_left", -direction.x)
	_act(&"move_right", direction.x)
	_act(&"move_up", -direction.y)
	_act(&"move_down", direction.y)


func _act(action: StringName, amount: float) -> void:
	if amount > 0.0:
		Input.action_press(action, amount)
	else:
		Input.action_release(action)


func _event(kind: String, fields: Dictionary) -> void:
	fields["event"] = kind
	var line := JSON.stringify(fields)
	_report.store_line(line)
	_report.flush()
	print(kind.to_upper(), " ", line)


func _fail(message: String) -> void:
	if _report != null:
		_event("error", {"message": message})
	printerr(message)
	_stop_offscreen()
	quit(1)


func _version() -> String:
	return String(ProjectSettings.get_setting("application/config/version", ""))
