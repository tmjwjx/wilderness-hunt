extends SceneTree

const Main = preload("res://main.tscn")
const Combat = preload("res://scripts/combat.gd")
const Progress = preload("res://scripts/hunt_progress.gd")
const Store = preload("res://scripts/run_store.gd")
const HUNT_WARNING := "无法保存当前进度。直接退出会丢失未保存的狩猎进度。"
const RESULT_WARNING := "无法保存本局结算。直接退出会丢失这次结算。"
const CASES := ["camp", "result", "conflict", "wave"]

var _failures := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 3 and args[0] == "--worker":
		_run_worker.call_deferred(args[1], args[2])
	elif args.size() == 3 and args[0] == "--briefing":
		_run_briefing_worker.call_deferred(args[1], args[2])
	elif args.size() == 3 and args[0] in ["--crash-write", "--crash-resume"]:
		_run_crash_case.call_deferred(args[0], args[1], args[2])
	elif args.is_empty():
		_verify.call_deferred()
	elif args.size() == 2 and args[0] == "--verify-pack" and args[1].is_absolute_path() and "://" not in args[1] and FileAccess.file_exists(args[1]):
		_verify.call_deferred(args[1])
	else:
		printerr("Use the source project, or pass -- --verify-pack <absolute pack path>.")
		quit(2)


func _verify(pack := "") -> void:
	var folder := OS.get_temp_dir().path_join("quit-guard-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_absolute(folder) != OK:
		printerr("Could not create isolated quit fixtures.")
		quit(1)
		return
	# The real Main quit timer stops its SceneTree. Each case owns a process
	# so no timer or paused modal can leak into a different fixture.
	for scenario in CASES:
		var fixture := folder.path_join(scenario)
		if not _check(DirAccess.make_dir_absolute(fixture) == OK, "create quit case folder " + scenario):
			continue
		var pid := _spawn_worker("--worker", scenario, fixture, pack)
		if not _check(pid > 0, "spawn independent quit case " + scenario):
			continue
		var deadline := Time.get_ticks_msec() + 12000
		while OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
			await create_timer(0.03).timeout
		if not _check(not OS.is_process_running(pid), "real quit timer completes for " + scenario):
			OS.kill(pid)
			continue
		var receipt := ConfigFile.new()
		if _check(OS.get_process_exit_code(pid) == 0 and receipt.load(fixture.path_join("verified.cfg")) == OK,
				"worker reached the intended close and exited successfully: " + scenario):
			_check_after_exit(fixture, scenario, receipt)
	for scenario in ["camp", "wave"]:
		await _verify_abrupt_recovery(folder, scenario, pack)
	await _verify_briefing_flow(folder, pack)
	_clear_fixture(folder)
	print("Window quit guard: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _spawn_worker(mode: String, scenario: String, folder: String, pack: String) -> int:
	var child_args := PackedStringArray(["--headless", "--audio-driver", "Dummy"])
	if pack.is_empty():
		child_args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	else:
		child_args.append_array(["--path", folder, "--main-pack", pack])
	child_args.append_array([
		"--log-file", folder.path_join(mode.trim_prefix("--") + ".log"),
		"--script", ProjectSettings.globalize_path(get_script().resource_path), "--", mode, scenario, folder,
	])
	return OS.create_process(OS.get_executable_path(), child_args)


func _verify_briefing_flow(folder: String, pack: String) -> void:
	var fixture := folder.path_join("briefing")
	if not _check(DirAccess.make_dir_absolute(fixture) == OK, "create isolated first-hunt briefing profile"):
		return
	for stage in ["close_unread", "accept_on_continue", "continue_without_repeating"]:
		var worker := _spawn_worker("--briefing", stage, fixture, pack)
		if not _check(worker > 0, "start independent briefing process " + stage):
			break
		var deadline := Time.get_ticks_msec() + 8000
		while OS.is_process_running(worker) and Time.get_ticks_msec() < deadline:
			await create_timer(0.03).timeout
		if OS.is_process_running(worker):
			OS.kill(worker)
			_check(false, "briefing worker completes the real close " + stage)
			break
		var finished := OS.get_process_exit_code(worker) == 0
		if not finished:
			printerr(FileAccess.get_file_as_string(fixture.path_join("briefing.log")))
		if not _check(finished, "first-hunt briefing and quit across a cold launch: " + stage):
			break
		print("First-hunt briefing verified: " + stage)


func _run_briefing_worker(stage: String, folder: String) -> void:
	var scene := _make_scene("briefing", folder)
	await process_frame
	await process_frame
	var game: Combat = scene.game
	var guide := scene.get_node("%HuntGuide") as Control
	if stage == "close_unread":
		scene.home.get_node("%Start").pressed.emit()
		scene.hunter_select._choices[2].pressed.emit()
		scene.hunter_select._start.pressed.emit()
		_check(game.selected_hunter == 2 and guide.visible and game.phase == Combat.Phase.PAUSE,
			"the first hunt displays the selected hunter's briefing before its clock starts")
		_check(not FileAccess.file_exists(scene.tutorial_path), "showing the guide does not mark it read")
	else:
		var saved := Store.read(scene.hunt_path)
		_check(Combat.is_valid_snapshot(saved) and saved.wave == 0 and scene.home.get_node("%Continue").visible,
			"the previous close leaves the first-wave Continue action available")
		scene.home.get_node("%Continue").pressed.emit()
		_check(game.run_id == saved.run_id and is_equal_approx(game.seconds_left, game.wave_duration(0)),
			"the same hunt resumes at the first-wave boundary")
		if stage == "accept_on_continue":
			_check(guide.visible and game.phase == Combat.Phase.PAUSE, "an unread briefing reopens on Continue")
			_press_enter()
		_check(not guide.visible and game.phase == Combat.Phase.PLAY,
			"a dismissed briefing lets the same hunt play without another prompt")
		var receipt := ConfigFile.new()
		_check(receipt.load(scene.tutorial_path) == OK and receipt.get_value("guide", "seen", false) == true,
			"dismissing the first-wave briefing durably acknowledges it")
	_close_window()
	if not _check(scene._quitting, "the normal window-close path runs from the briefing fixture") or _failures != 0:
		quit(1)


func _verify_abrupt_recovery(folder: String, scenario: String, pack: String) -> void:
	var fixture := folder.path_join("abrupt-" + scenario)
	if not _check(DirAccess.make_dir_absolute(fixture) == OK, "create abrupt exit fixture " + scenario):
		return
	var writer := _spawn_worker("--crash-write", scenario, fixture, pack)
	if not _check(writer > 0, "start the isolated checkpoint writer " + scenario):
		return
	var marker := fixture.path_join("writer-ready")
	var deadline := Time.get_ticks_msec() + 7000
	while OS.is_process_running(writer) and not FileAccess.file_exists(marker) and Time.get_ticks_msec() < deadline:
		await create_timer(0.03).timeout
	var ready := OS.is_process_running(writer) and FileAccess.file_exists(marker)
	var killed := OS.kill(writer) == OK if OS.is_process_running(writer) else false
	if not _check(ready and killed, "force-stop only the isolated writer after a durable save " + scenario):
		return
	deadline = Time.get_ticks_msec() + 2000
	while Store._process_may_be_alive(writer) and Time.get_ticks_msec() < deadline:
		await create_timer(0.03).timeout
	if not _check(not Store._process_may_be_alive(writer), "the isolated writer stopped " + scenario):
		return
	var readback := _spawn_worker("--crash-resume", scenario, fixture, pack)
	if not _check(readback > 0, "cold-start the isolated hunt " + scenario):
		return
	deadline = Time.get_ticks_msec() + 12000
	while OS.is_process_running(readback) and Time.get_ticks_msec() < deadline:
		await create_timer(0.03).timeout
	if OS.is_process_running(readback):
		OS.kill(readback)
		_check(false, "cold recovery process should exit " + scenario)
		return
	if _check(OS.get_process_exit_code(readback) == 0, "cold recovery and a subsequent write succeed " + scenario):
		print("Abrupt recovery verified: " + scenario)


func _run_crash_case(mode: String, scenario: String, folder: String) -> void:
	if scenario not in ["camp", "wave"]:
		quit(1)
		return
	var scene := _make_scene(scenario, folder)
	await process_frame
	var game: Combat = scene.game
	var receipt_path := folder.path_join("before-crash.cfg")
	var receipt := ConfigFile.new()
	if mode == "--crash-write":
		scene._confirm_start(0)
		game._enter_camp()
		var index := game.opening_companion_offer()
		if not _check(index >= 0 and game.buy_offer(index), "purchase the companion before an abrupt exit"):
			quit(1)
			return
		if scenario == "wave":
			if not _check(game.continue_hunt(), "save the start of the next wave"):
				quit(1)
				return
			var start := game.player.position
			for _tick in range(45):
				game.step(1.0 / 60.0, Vector2.RIGHT)
			_check(game.player.position != start and game.seconds_left < game.wave_duration(game.wave),
				"advance combat past the persisted start")
		var checkpoint := Store.read(scene.hunt_path)
		receipt.set_value("crash", "checkpoint", checkpoint)
		receipt.set_value("crash", "offer", index)
		if not _check(_failures == 0 and Combat.is_valid_snapshot(checkpoint)
				and Store.begin_update(scene.hunt_path) == OK and receipt.save(receipt_path) == OK,
				"the writer owns the checkpoint lock after persisting the intended snapshot"):
			quit(1)
			return
		var marker := FileAccess.open(folder.path_join("writer-ready"), FileAccess.WRITE)
		if marker == null:
			quit(1)
			return
		marker.close()
		await create_timer(10.0).timeout
		quit(1)
		return

	var restored := Store.read(scene.hunt_path)
	if not _check(receipt.load(receipt_path) == OK and Combat.is_valid_snapshot(restored)
			and restored == receipt.get_value("crash", "checkpoint")
			and DirAccess.dir_exists_absolute(scene.hunt_path + ".lock")
			and scene.home.get_node("%Continue").visible, "a cold launch sees the saved hunt and the interrupted lock"):
		quit(1)
		return
	scene._resume_hunt()
	_check(game.run_id == restored.run_id and game.wave == restored.wave and game.phase == restored.phase
		and game.weapons == restored.weapons and game.materials == restored.materials and game.player.hp == restored.hp,
		"cold-reopened gameplay matches the last save")
	if scenario == "camp":
		var purchased := int(receipt.get_value("crash", "offer"))
		_check(game.phase == Combat.Phase.CAMP and not game.buy_offer(purchased) and game.materials == restored.materials,
			"resumed purchases cannot charge materials a second time")
		_check(game.continue_hunt() and game.wave == restored.wave + 1, "resume the camp and start the next wave")
	else:
		_check(game.phase == Combat.Phase.PLAY and is_equal_approx(game.seconds_left, game.wave_duration(game.wave)),
			"combat restarts at its saved wave boundary")
	_check(scene._save_checkpoint() == OK and not DirAccess.dir_exists_absolute(scene.hunt_path + ".lock"),
		"normal saving recovers the interrupted lock")
	quit(0 if _failures == 0 else 1)


func _run_worker(scenario: String, folder: String) -> void:
	if scenario not in CASES:
		quit(1)
		return
	create_timer(10.0).timeout.connect(func():
		printerr("Worker did not complete the production quit timer: " + scenario)
		quit(1)
	)
	var scene = _make_scene(scenario, folder)
	await process_frame
	scene.game.rng.seed = 97001
	scene._confirm_start(0)
	var initial := Store.read(scene.hunt_path)
	_check(scene.game.phase == Combat.Phase.PLAY and Combat.is_valid_snapshot(initial), "starts with a persisted wave checkpoint")
	var expected := {}
	match scenario:
		"camp": expected = await _quit_camp(scene)
		"result": expected = await _quit_result(scene, initial)
		"conflict": expected = await _quit_conflicting_wave(scene)
		"wave": expected = _quit_clean_wave(scene, initial)
	_check(scene._quitting, "the expected final action starts the actual Main quit timer")
	var receipt := ConfigFile.new()
	receipt.set_value("quit", "expected", expected)
	if _failures != 0 or receipt.save(folder.path_join("verified.cfg")) != OK:
		quit(1)


func _quit_camp(scene: Control) -> Dictionary:
	var game: Combat = scene.game
	game._enter_camp()
	var initial := Store.read(scene.hunt_path)
	var buy := root.gui_get_focus_owner() as Button
	var offer_index: int = scene.camp._offer_buttons.find(buy)
	if not _check(offer_index >= 0 and not buy.disabled and Store.begin_update(scene.hunt_path) == OK,
			"locks the save while the first camp purchase is available"):
		return {}
	buy.pressed.emit()
	_check(game.offers[offer_index].purchased and game.weapons[1] == game.offers[offer_index].id and Store.read(scene.hunt_path) == initial,
		"the real Buy action changes equipment while the save stays blocked")
	if OS.get_name() == "macOS":
		_press_w(true)
	else:
		_close_window()
	await process_frame
	_check_quit_prompt(scene, HUNT_WARNING)
	_check(Store.read(scene.hunt_path) == initial, "failed close cannot publish the blocked purchase")
	_press_pad(JOY_BUTTON_B)
	await _wait_past_quit_delay()
	_check(not scene._confirmation.visible and not scene._quitting and game.phase == Combat.Phase.CAMP,
		"cancel leaves the unsaved purchase and camp open")
	Store.end_update(scene.hunt_path)
	_close_window()
	var durable := Store.read(scene.hunt_path)
	_check(durable.get("weapons") == game.weapons and durable.get("materials") == game.materials
		and durable.get("offers", [])[offer_index].purchased and not scene._confirmation.visible,
		"a new close saves the actual purchase before quitting")
	return {"weapon": game.weapons[1], "materials": game.materials, "offer_index": offer_index}


func _quit_result(scene: Control, initial: Dictionary) -> Dictionary:
	var game: Combat = scene.game
	game.wave = game.wave_count() - 1
	game._finish(Combat.Phase.WON, &"win")
	_check(scene.progress.last_save_error != OK and Store.read(scene.hunt_path) == initial,
		"missing profile parent blocks the win and keeps its prior wave checkpoint")
	_close_window()
	await process_frame
	_check_quit_prompt(scene, RESULT_WARNING)
	_check(Store.read(scene.hunt_path) == initial, "failed result close preserves its prior wave checkpoint")
	_press_enter()
	await _wait_past_quit_delay()
	_check(not scene._confirmation.visible and not scene._quitting and game.phase == Combat.Phase.WON,
		"Enter follows the default Cancel action and leaves the win on screen")
	_check(DirAccess.make_dir_absolute(scene.profile_path.get_base_dir()) == OK, "restore the profile parent")
	_close_window()
	_close_window()
	_check(scene.progress.last_save_error == OK and scene.progress.run_count == 1 and scene.progress.clear_count == 1
		and not scene._confirmation.visible, "the next close retries the durable result exactly once")
	return {"run_id": game.run_id}


func _quit_conflicting_wave(scene: Control) -> Dictionary:
	var other := Combat.new()
	other.start(1)
	_check(Store.save(scene.hunt_path, other.snapshot()) == OK, "another writer publishes a different hunt")
	var foreign := Store.checkpoint_fingerprints(scene.hunt_path)
	var game: Combat = scene.game
	game._enter_camp()
	_check(game.continue_hunt() and game.phase == Combat.Phase.PLAY and not scene._checkpoint_error.is_empty(),
		"enter a live wave whose checkpoint conflicts with the other hunt")
	_close_window()
	await process_frame
	_check_quit_prompt(scene, HUNT_WARNING)
	_check(game.phase == Combat.Phase.PAUSE and Store.checkpoint_fingerprints(scene.hunt_path) == foreign,
		"the dirty active wave pauses behind the modal while both foreign-file fingerprints stay intact")
	var dialog: ConfirmationDialog = scene._confirmation
	dialog.get_ok_button().grab_focus()
	_press_pad(JOY_BUTTON_A)
	_check(Store.read(scene.hunt_path).get("run_id") == other.run_id, "explicit discard keeps the competing hunt")
	return {"fingerprints": foreign, "run_id": other.run_id}


func _quit_clean_wave(scene: Control, initial: Dictionary) -> Dictionary:
	var game: Combat = scene.game
	var original_position := game.player.position
	for _tick in range(45):
		game.step(1.0 / 60.0, Vector2.RIGHT)
	_check(game.player.position != original_position and game.trial_summary().battle_seconds > 0,
		"an ordinary wave has advanced beyond its displayed start")
	var before := Store.checkpoint_fingerprints(scene.hunt_path)
	_press_w(false)
	_check(not scene._quitting and not scene._confirmation.visible, "W by itself cannot close the hunt")
	_close_window()
	_check(not scene._confirmation.visible and Store.read(scene.hunt_path) == initial
		and Store.checkpoint_fingerprints(scene.hunt_path) == before, "clean window close leaves the wave-start bytes untouched")
	return {"fingerprints": before, "run_id": game.run_id}


func _make_scene(scenario: String, folder: String) -> Control:
	var scene := Main.instantiate()
	scene.hunt_path = folder.path_join("hunt.cfg")
	scene.profile_path = folder.path_join("missing/profile.cfg" if scenario == "result" else "profile.cfg")
	scene.preferences_path = folder.path_join("preferences.cfg")
	scene.score_path = folder.path_join("records.cfg")
	scene.tutorial_path = folder.path_join("tutorial.cfg")
	var settings := ConfigFile.new()
	settings.set_value("audio", "volume", 0)
	settings.set_value("audio", "music_volume", 0)
	var language := "en" if scenario in ["result", "wave"] else "zh_CN"
	settings.set_value("locale", "language", language)
	_check(settings.save(scene.preferences_path) == OK, "prepare silent isolated settings")
	root.add_child(scene)
	scene.set_physics_process(false)
	if scenario != "briefing":
		scene._tutorial_seen = true
	_check(TranslationServer.get_locale() == language, "the requested language is active")
	return scene


func _check_after_exit(folder: String, scenario: String, receipt: ConfigFile) -> void:
	var path := folder.path_join("hunt.cfg")
	var expected: Dictionary = receipt.get_value("quit", "expected", {})
	var stored := Store.read(path)
	if scenario == "camp":
		_check(Combat.is_valid_snapshot(stored) and stored.phase == Combat.Phase.CAMP
			and stored.weapons[1] == expected.weapon and stored.materials == expected.materials
			and stored.offers[expected.offer_index].purchased and stored.offers[expected.offer_index].id == expected.weapon,
			"the purchase can still be resumed after its window closes")
	elif scenario == "result":
		var reopened := Progress.new()
		reopened.load_from(folder.path_join("missing/profile.cfg"))
		_check(reopened.run_count == 1 and reopened.clear_count == 1 and reopened.recent_hunts().size() == 1
			and reopened.has_recorded_result(expected.run_id) and Store.checkpoint_fingerprints(path).is_empty(),
			"the recorded win is durable and its old checkpoint is retired")
	else:
		_check(Combat.is_valid_snapshot(stored) and stored.run_id == expected.run_id
			and Store.checkpoint_fingerprints(path) == expected.fingerprints, "window close did not replace the existing checkpoint: " + scenario)


func _close_window() -> void:
	_notify_window_branch(root)
	root.close_requested.emit()


func _notify_window_branch(node: Node) -> void:
	# The WM sends the notification to this window's nodes. Nested Window
	# objects such as the confirmation have their own close lifecycle.
	node.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	for child in node.get_children():
		if not child is Window:
			_notify_window_branch(child)


func _check_quit_prompt(scene: Control, warning: String) -> void:
	var dialog: ConfirmationDialog = scene._confirmation
	var english := TranslationServer.get_locale() == "en"
	_check(dialog.visible and not scene._quitting and dialog.title == ("Quit Game" if english else "退出游戏")
		and dialog.ok_button_text == ("Quit Without Saving" if english else "直接退出")
		and dialog.dialog_text == TranslationServer.translate(warning)
		and (not english or dialog.dialog_text != warning), "the localized discard prompt blocks the close")
	_check(dialog.get_cancel_button().has_focus(), "the confirmation defaults focus to Cancel")


func _wait_past_quit_delay() -> void:
	await create_timer(0.35).timeout


func _press_pad(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 2
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _press_enter() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _press_w(command: bool) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_W
		event.meta_pressed = command
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _clear_fixture(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder):
		_clear_fixture(folder.path_join(name))
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _check(passed: bool, note: String) -> bool:
	if not passed:
		_failures += 1
		printerr("FAIL: " + note)
	return passed
