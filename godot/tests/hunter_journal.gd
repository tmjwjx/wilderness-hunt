extends SceneTree

const Main = preload("res://main.tscn")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Combat = preload("res://scripts/combat.gd")
const Progress = preload("res://scripts/hunt_progress.gd")
const Store = preload("res://scripts/run_store.gd")
const Ui = preload("res://scripts/hunt_ui.gd")

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	var folder := OS.get_temp_dir().path_join("hunter-journal-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		quit(1)
		return
	var scene = Main.instantiate()
	scene.hunt_path = folder.path_join("hunt.cfg")
	scene.profile_path = folder.path_join("profile.cfg")
	scene.score_path = folder.path_join("records.cfg")
	scene.preferences_path = folder.path_join("settings.cfg")
	scene.tutorial_path = folder.path_join("tutorial.cfg")
	var preferences := ConfigFile.new()
	preferences.set_value("audio", "volume", 0)
	preferences.set_value("audio", "music_volume", 0)
	_check(preferences.save(scene.preferences_path) == OK, "the isolated fixture starts muted")
	root.size = Vector2i(720, 450)
	root.add_child(scene)
	scene.set_physics_process(false)
	scene.sound_bank.set_volume(0)
	scene.sound_bank.set_music_volume(0)
	await process_frame
	await _verify_journal(scene.home, scene.progress, 0, false)
	scene._tutorial_seen = true
	scene._start_game(0, 0, 0)
	var footer := scene.get_node("%AutoFire") as Label
	var game: Combat = scene.game
	game.weapons[0] = "axe"
	game._spawn_enemy(game.player.position + Vector2(60, 0), Combat.EnemyKind.BOAR)
	game._fire(0.2)
	_check(game.metrics.sweep_kills == 1 and tr("石斧击倒 %d/%d") % [1, Progress.AXE_KILLS_REQUIRED] in footer.text,
		"A real axe defeat updates the active challenge without pausing.")
	scene.game.metrics.sweep_kills = 10
	scene.game.toggle_pause()
	var challenge := scene.get_node("%PauseChallenge") as Label
	_check(challenge.is_visible_in_tree() and tr("石斧击倒 %d/%d") % [10, Progress.AXE_KILLS_REQUIRED] in challenge.text,
		"Pausing shows the actual current hunter challenge tally.")
	scene.game.toggle_pause()
	scene.game.metrics.sweep_kills = Progress.AXE_KILLS_REQUIRED
	scene.game._enter_camp()
	scene.camp._abilities_button.pressed.emit()
	var abilities: String = scene.camp._abilities_text.get_parsed_text()
	_check(tr("已达到挑战条件，本局结算后解锁。") in abilities and not scene.progress.hunter_available(4),
		"Camp states that a completed threshold still waits for the result.")
	scene.camp._abilities_close.pressed.emit()
	var volcano := Combat.new()
	volcano.start(0, 3)
	volcano.metrics.fissures_avoided = Progress.FISSURE_DODGES_REQUIRED
	_check(tr("已达到躲避次数，本局通关后解锁。") in scene.progress.hunt_challenge_line(volcano),
		"The volcano challenge still requires a victory after the dodge target.")
	scene.game.return_to_title()

	var first := _recoveries_in_one_hunt(2)
	_check(first.metrics.heals_survived == 2, "two purchased recoveries survive real wave transitions")
	scene.progress.record_result(first)
	scene.progress.record_result(first)
	var reopened := Progress.new()
	reopened.load_from(scene.profile_path)
	_check(reopened.run_count == 1 and reopened.marsh_unlock_progress() == 2, "only settled recoveries count after reloading, even when a result is replayed")
	scene._set_language("en")
	await _verify_journal(scene.home, reopened, 2, false)

	var second := _recoveries_in_one_hunt(1)
	var unlocks := reopened.record_result(second)
	_check(tr(String(Catalog.HUNTERS[8].name)) in unlocks, "a third recovery unlocks the Herbalist across hunts")
	reopened = Progress.new()
	reopened.load_from(scene.profile_path)
	_check(reopened.marsh_unlock_progress() == Progress.MARSH_RECOVERIES_REQUIRED, "completed recovery progress survives profile reload")
	await _verify_journal(scene.home, reopened, Progress.MARSH_RECOVERIES_REQUIRED, true)

	scene.sound_bank.set_volume(0)
	scene.sound_bank.set_music_volume(0)
	await create_timer(0.3).timeout
	for path in [scene.hunt_path, scene.profile_path, scene.score_path, scene.preferences_path, scene.tutorial_path]:
		Store.clear(path)
	DirAccess.remove_absolute(folder)
	print("Hunter journal checks: %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_journal(home: Control, progress: Progress, recoveries: int, herbalist_available: bool) -> void:
	home.show_menu(0, false, progress)
	home._open_journal.grab_focus()
	_press(JOY_BUTTON_A)
	await process_frame
	await process_frame
	var journal = home._journal
	for _step in range(3):
		_press(JOY_BUTTON_DPAD_RIGHT)
	_press(JOY_BUTTON_A)
	_press(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_check(journal._list.has_focus() and journal._list.item_count == Catalog.HUNTERS.size(), "the gamepad reaches all twelve hunter pages")
	_check(journal._summary.text == tr("猎人已开放 %d/%d") % [progress.unlocked_hunter_count(), Catalog.HUNTERS.size()], "the summary counts actual unlocks")

	var bounds: Rect2 = home.get_global_rect()
	for tab: Button in journal._tabs:
		_check(bounds.encloses(tab.get_global_rect()), "all four tabs fit at the smallest window")
	for index in range(Catalog.HUNTERS.size()):
		var hunter: Dictionary = Catalog.HUNTERS[index]
		var available := progress.hunter_available(index)
		var requirements := progress.hunter_hint(index)
		var icon := Ui.icon(&"check" if available else &"lock")
		var text := String(journal._details.text)
		_check(journal._name.text == tr(String(hunter.name)) and journal._list.get_item_icon(index) == icon, "each row shows the current hunter and unlock state")
		_check(tr(String(Catalog.WEAPONS[hunter.weapon].name)) in text and tr(String(hunter.description)) in text, "each hunter shows the actual starting weapon and passive")
		_check(requirements.is_empty() or requirements in text, "the journal and roster share the unlock requirements")
		if index == 8:
			var progress_text := tr("泥沼补给进度 · %d/%d（已结算）") % [recoveries, Progress.MARSH_RECOVERIES_REQUIRED]
			if herbalist_available:
				_check(available and tr("已解锁") in text and progress_text not in text, "a completed recovery shows the unlocked state")
			else:
				_check(not available and progress_text in text, "the locked Herbalist shows the persisted count")
		_press(JOY_BUTTON_DPAD_DOWN)
		await process_frame
	_press(JOY_BUTTON_B)
	_check(home._open_journal.has_focus(), "cancel returns to the journal entry")


func _recoveries_in_one_hunt(count: int) -> Combat:
	var game := Combat.new()
	game.start(0, 2)
	game._enter_camp()
	for _step in range(count):
		game.player.hp -= 25
		_check(game.heal() and game.continue_hunt(), "buys a recovery and returns to battle")
		game.seconds_left = 0.01
		game.step(1.0 / 60.0, Vector2.ZERO)
		game.step(Combat.COLLECT_TIME, Vector2.ZERO)
	_check(game.continue_hunt(), "exits the next camp and reaches the result fixture")
	game._injure(game.player.hp + 100, Vector2.ZERO, Catalog.EnemyKind.BOAR)
	_check(game.phase == Combat.Phase.LOST, "ends the hunt through ordinary health loss")
	return game


func _press(index: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 2
		event.button_index = index
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _check(value: bool, description: String) -> void:
	if not value:
		_failures += 1
		printerr("FAIL: " + description)
