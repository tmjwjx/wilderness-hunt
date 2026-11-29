extends SceneTree

const Scene = preload("res://main.tscn")
const Store = preload("res://scripts/run_store.gd")
const Combat = preload("res://scripts/combat.gd")
const Readout = preload("res://scripts/weapon_readout.gd")
const DEVICE := 2

var failures := 0


func _initialize() -> void:
	verify.call_deferred()


func verify() -> void:
	var scene = Scene.instantiate()
	var test_path := "user://controller-test-%d" % OS.get_process_id()
	scene.hunt_path = test_path + "-hunt.cfg"
	scene.profile_path = test_path + "-profile.cfg"
	scene.score_path = test_path + "-score.cfg"
	scene.preferences_path = test_path + "-preferences.cfg"
	scene.tutorial_path = test_path + "-tutorial.cfg"
	root.add_child(scene)
	scene.set_physics_process(false)
	await process_frame
	await process_frame

	_button(JOY_BUTTON_A)
	_check(scene.hunter_select.visible and not scene.home.visible, "A opens the focused homepage action")
	_check(scene._controller == DEVICE and "A" in scene.home.get_node("Menu/Navigation").text, "updates device hints")
	_button(JOY_BUTTON_B)
	_check(scene.home.visible and not scene.hunter_select.visible, "B returns from selection")
	_button(JOY_BUTTON_A)
	scene.hunter_select._regions[2].pressed.emit()
	scene.hunter_select._start.grab_focus()
	_button(JOY_BUTTON_A)
	_check(scene.game.phase == Combat.Phase.PAUSE and scene.get_node("%HuntGuide").visible, "A starts a new hunt with the first-wave guide")
	_check(not FileAccess.file_exists(scene.tutorial_path), "the controller briefing has not been acknowledged yet")
	_button(JOY_BUTTON_B)
	_check(scene.game.phase == Combat.Phase.PLAY and not scene.get_node("%HuntGuide").visible, "B skips the first-wave guide")
	var briefing := ConfigFile.new()
	_check(Store.load_config(scene.tutorial_path, briefing) == OK and briefing.get_value("guide", "seen", false) == true,
		"the deliberate controller skip is remembered")

	_axis(JOY_AXIS_LEFT_X, 0.9)
	_check(Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down").x > 0.0, "left stick drives movement")
	var before: Vector2 = scene.game.player.position
	scene._physics_process(1.0 / 60.0)
	_check(scene.game.player.position.x > before.x, "real player advances with the stick")
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_button(JOY_BUTTON_START)
	_check(scene.game.phase == Combat.Phase.PAUSE, "menu button pauses a hunt")
	scene.get_node("%PauseGuide").grab_focus()
	_button(JOY_BUTTON_A)
	_check(scene.get_node("%HuntGuide").visible, "A reopens the controls from pause")
	_button(JOY_BUTTON_B)
	_check(scene.game.phase == Combat.Phase.PAUSE and not scene.get_node("%HuntGuide").visible, "B returns to pause without resuming combat")
	_button(JOY_BUTTON_START)
	_check(scene.game.phase == Combat.Phase.PLAY, "menu button resumes a hunt")
	Input.joy_connection_changed.emit(DEVICE, false)
	_check(scene.game.phase == Combat.Phase.PAUSE and scene._controller == -1, "disconnection pauses and restores keyboard hints")
	await _verify_pause_settings(scene)
	await _verify_camp_abilities(scene)
	await _verify_confirmation_focus(scene)

	scene.sound_bank.set_volume(0)
	scene.sound_bank.set_music_volume(0)
	await create_timer(0.7).timeout
	for path in [scene.hunt_path, scene.profile_path, scene.score_path, scene.preferences_path, scene.tutorial_path]:
		Store.clear(path)
	print("Controller input checks: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)


func _verify_pause_settings(scene: Control) -> void:
	var previous_size := root.size
	root.size = Vector2i(720, 450)
	await process_frame
	await process_frame
	var game: Combat = scene.game
	var home = scene.home
	var settings := scene.get_node("%PauseSettings") as Button
	var position := game.player.position
	var time := game.seconds_left
	var checkpoint := Store.read(scene.hunt_path)
	scene.get_node("%PauseLoadout").grab_focus()
	_button(JOY_BUTTON_DPAD_DOWN)
	_check(settings.has_focus(), "the pause menu reaches Settings using the controller")
	_button(JOY_BUTTON_A)
	await process_frame
	await process_frame
	_check(home.pause_settings_open() and home._settings.is_visible_in_tree() and home._volume.has_focus()
		and not scene.get_node("%Paused").visible and home._settings.anchor_left == 0.5
		and is_equal_approx(home.get_global_rect().get_center().x, home._settings.get_global_rect().get_center().x)
		and home.get_global_rect().encloses(home._settings.get_global_rect()),
		"Settings opens as a centered, focusable overlay at the smallest window")
	_click(scene.pause_button.get_global_rect().get_center())
	_check(home.pause_settings_open() and game.phase == Combat.Phase.PAUSE, "clicking the dimmed header cannot resume play")

	home._volume.grab_focus()
	_button(JOY_BUTTON_DPAD_LEFT)
	home._music_volume.grab_focus()
	_button(JOY_BUTTON_DPAD_LEFT)
	home.get_node("%Fullscreen").grab_focus()
	_button(JOY_BUTTON_A)
	home.get_node("%English").grab_focus()
	_button(JOY_BUTTON_A)
	_check(scene._sound_volume == 95 and scene._music_volume == 40 and scene._fullscreen
		and TranslationServer.get_locale() == "en" and scene.pause_button.text == "Resume"
		and home._settings_back.text == "Back to Pause",
		"volume, window mode and language apply immediately to the paused game")
	home.get_node("%Windowed").grab_focus()
	_button(JOY_BUTTON_A)
	var locked := Store.begin_update(scene.preferences_path) == OK
	_check(locked, "test can simulate an unavailable settings file")
	if locked:
		home.get_node("%ScreenShake").grab_focus()
		_button(JOY_BUTTON_A)
		_check(home._settings_save_retry.is_visible_in_tree() and not scene._screen_shake, "unsaved shake changes show a retry within pause")
		Store.end_update(scene.preferences_path)
		home._settings_save_retry.grab_focus()
		_button(JOY_BUTTON_A)
		_check(not home._settings_save_retry.is_visible_in_tree() and home._settings_back.has_focus(),
			"retry persists the setting and restores visible button focus")
	var saved := ConfigFile.new()
	_check(saved.load(scene.preferences_path) == OK and saved.get_value("audio", "volume") == 95
		and saved.get_value("audio", "music_volume") == 40
		and not saved.get_value("display", "fullscreen", true) and not saved.get_value("display", "screen_shake", true)
		and saved.get_value("locale", "language") == "en", "all settings are saved through the existing preferences file")

	scene._physics_process(1.0)
	_check(game.seconds_left == time and game.player.position == position and Store.read(scene.hunt_path) == checkpoint,
		"changing settings neither advances nor rewrites the active hunt")
	_button(JOY_BUTTON_B)
	_check(not home.visible and game.phase == Combat.Phase.PAUSE and settings.has_focus(),
		"controller B dismisses settings and restores pause focus")
	_button(JOY_BUTTON_A)
	_press_escape()
	_check(not home.visible and settings.has_focus() and game.phase == Combat.Phase.PAUSE,
		"Escape only closes settings")
	_button(JOY_BUTTON_A)
	home._settings_back.pressed.emit()
	_check(not home.visible and settings.has_focus() and home._settings.anchor_left == 0.0,
		"the visible Back action restores pause and the ordinary title placement")
	_button(JOY_BUTTON_START)
	_check(game.phase == Combat.Phase.PLAY and game.seconds_left == time and game.player.position == position,
		"resuming returns to the exact remaining battle time and position")

	game.seconds_left = 0.001
	scene._physics_process(1.0 / 60.0)
	var collecting := game.seconds_left
	_button(JOY_BUTTON_START)
	settings.grab_focus()
	_button(JOY_BUTTON_A)
	_button(JOY_BUTTON_START)
	_check(not home.visible and game.phase == Combat.Phase.PAUSE and settings.has_focus(),
		"menu button leaves settings without resuming pickup")
	_button(JOY_BUTTON_START)
	_check(game.phase == Combat.Phase.COLLECT and game.seconds_left == collecting, "the pickup window is restored with its original timer")
	_button(JOY_BUTTON_START)
	settings.grab_focus()
	_button(JOY_BUTTON_A)
	game.toggle_pause()
	_check(not home.pause_settings_open() and not home.visible
		and scene.get_node("%Shell").focus_behavior_recursive == Control.FOCUS_BEHAVIOR_INHERITED,
		"a phase transition clears the overlay and releases the battle input lock")
	_button(JOY_BUTTON_START)
	game.seconds_left = time
	root.size = previous_size
	await process_frame


func _press_escape() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ESCAPE
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _verify_camp_abilities(scene: Control) -> void:
	var game: Combat = scene.game
	game.toggle_pause()
	game._enter_camp()
	game.materials = 200
	game.offers.assign([
		{"id": "material_bag", "kind": "item", "price": 7, "purchased": false},
		{"id": "light_sling", "kind": "item", "price": 9, "purchased": false},
		{"id": "ginger_pill", "kind": "item", "price": 6, "purchased": false},
		{"id": "axe", "kind": "weapon", "price": 6, "purchased": false},
		{"id": "spear", "kind": "weapon", "price": 7, "purchased": false},
		{"id": "dart", "kind": "weapon", "price": 7, "purchased": false},
		{"id": "hammer", "kind": "weapon", "price": 7, "purchased": false},
	])
	var camp = scene.camp
	var base_interval := float(game.weapon_passive_stats(0).interval)
	_check(game.buy_offer(0) and game.buy_offer(1) and game.buy_offer(2), "buys passive effects and prepares the next-wave consumable")
	for index in range(3, 6):
		_check(game.buy_offer(index), "fills a weapon slot")
	camp.present(game)
	await process_frame
	_button(JOY_BUTTON_DPAD_LEFT)
	_check(root.gui_get_focus_owner() == camp._resource_sell_buttons.get("material_bag"), "shop still reaches the resource sale")
	_button(JOY_BUTTON_DPAD_UP)
	_check(root.gui_get_focus_owner() == camp._abilities_button, "resource sale reaches Hunt Abilities")
	_button(JOY_BUTTON_A)
	await process_frame
	var abilities := camp._abilities_text.get_parsed_text() as String
	var interval := float(game.weapon_passive_stats(0).interval)
	_check(camp._abilities_overlay.visible and interval < base_interval, "A opens Hunt Abilities with the equipped weapon's modified attack interval")
	var weapon := game.weapon_passive_stats(0)
	_check(abilities.contains(Readout.stats_line(weapon)) and abilities.contains(Readout.effect_line(weapon)),
		"weapon stats and attack shape match the battle calculation")
	_check(abilities.contains(camp.tr("生命 %d / %d · 移速 %d · 拾取范围 %d") % [game.player.hp, game.player.max_hp, game.player.speed, game.player.pickup]), "hunter stats include purchased bonuses")
	_check(abilities.contains(camp.tr("姜草丸已备好")), "prepared next-wave consumable appears in Hunt Abilities")
	_click((camp._footer.get_child(-1) as Control).get_global_rect().get_center())
	_check(game.phase == Combat.Phase.CAMP and camp._abilities_close.has_focus(), "a click outside the abilities panel preserves its focus and blocks underlying camp actions")
	_button(JOY_BUTTON_B)
	await process_frame
	_check(not camp._abilities_overlay.visible and root.gui_get_focus_owner() == camp._abilities_button and game.phase == Combat.Phase.CAMP, "B closes only Hunt Abilities and restores focus")
	_button(JOY_BUTTON_DPAD_RIGHT)
	_button(JOY_BUTTON_A)
	await process_frame
	_check(root.gui_get_focus_owner() == camp._slots.front() and camp._abilities_button.disabled, "full loadout enters the replacement slots")
	_button(JOY_BUTTON_DPAD_UP)
	_check(root.gui_get_focus_owner() != camp._abilities_button, "disabled Hunt Abilities does not take replacement focus")
	_button(JOY_BUTTON_B)
	await process_frame
	_check(camp._replacement == -1 and not camp._abilities_button.disabled, "B cancels replacement and restores Hunt Abilities")


func _click(position: Vector2) -> void:
	var window_position := position * Vector2(root.size) / Vector2(root.content_scale_size)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = window_position
		event.global_position = window_position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _verify_confirmation_focus(scene: Control) -> void:
	var camp = scene.camp
	var game: Combat = scene.game
	var next_wave := camp._footer.get_child(-1) as Button
	var sale_button := camp._resource_sell_buttons["material_bag"] as Button
	var balance := game.materials
	sale_button.grab_focus()
	_button(JOY_BUTTON_A)
	await _click_outside(next_wave)
	_check(camp._sell_dialog.visible and camp._sell_dialog.has_focus(), "an outside click returns focus to the sale confirmation")
	_button(JOY_BUTTON_B)
	await process_frame
	_check(not camp._sell_dialog.visible and game.phase == Combat.Phase.CAMP
		and game.materials == balance and game.owned_items.has("material_bag"), "B cancels the sale without changing the hunt")
	await process_frame
	next_wave.pressed.emit()
	_button(JOY_BUTTON_START)
	var end := scene.get_node("%EndRun") as Button
	end.grab_focus()
	_button(JOY_BUTTON_A)
	var saved := Store.read(scene.hunt_path)
	scene._confirmation.get_cancel_button().grab_focus()
	await _click_outside(scene.pause_button)
	_check(scene._confirmation.visible and scene._confirmation.has_focus(), "an outside click returns focus to the end hunt confirmation")
	_button(JOY_BUTTON_B)
	await process_frame
	_check(not scene._confirmation.visible and game.phase == Combat.Phase.PAUSE
		and Store.read(scene.hunt_path) == saved, "B leaves the paused hunt and its checkpoint intact")


func _click_outside(control: Control) -> void:
	_click(control.get_global_rect().get_center())
	await process_frame
	await process_frame


func _button(index: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = DEVICE
		event.button_index = index
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _axis(index: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = DEVICE
	event.axis = index
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _check(success: bool, label: String) -> void:
	if not success:
		failures += 1
		printerr("FAIL: " + label)
