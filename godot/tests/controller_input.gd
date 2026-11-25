extends SceneTree

const Scene = preload("res://main.tscn")
const Store = preload("res://scripts/run_store.gd")
const Combat = preload("res://scripts/combat.gd")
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
	scene.hunter_select._start.grab_focus()
	_button(JOY_BUTTON_A)
	_check(scene.game.phase == Combat.Phase.PAUSE and scene.get_node("%HuntGuide").visible, "A starts a new hunt with the first-wave guide")
	_button(JOY_BUTTON_B)
	_check(scene.game.phase == Combat.Phase.PLAY and not scene.get_node("%HuntGuide").visible, "B skips the first-wave guide")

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

	scene.sound_bank.set_volume(0)
	scene.sound_bank.set_music_volume(0)
	await create_timer(0.7).timeout
	for path in [scene.hunt_path, scene.profile_path, scene.score_path, scene.preferences_path, scene.tutorial_path]:
		Store.clear(path)
	print("Controller input checks: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)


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
