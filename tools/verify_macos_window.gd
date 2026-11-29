extends SceneTree

const Main = preload("res://main.tscn")

func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "macOS" or args.size() != 1 or not args[0].is_absolute_path():
		printerr("Run with a macOS display and an absolute isolated test directory.")
		quit(1)
		return
	var folder := args[0]
	var scene = Main.instantiate()
	scene.hunt_path = folder.path_join("hunt.cfg")
	scene.profile_path = folder.path_join("profile.cfg")
	scene.preferences_path = folder.path_join("preferences.cfg")
	scene.score_path = folder.path_join("score.cfg")
	scene.tutorial_path = folder.path_join("tutorial.cfg")
	root.add_child(scene)
	scene._set_volume(0)
	scene._set_music_volume(0)
	Engine.max_fps = 60
	await create_timer(1.0).timeout
	var original := root.size
	scene.home.get_node("%OpenSettings").pressed.emit()
	var fullscreen := scene.home.get_node("%Fullscreen") as Button
	var windowed := scene.home.get_node("%Windowed") as Button
	fullscreen.pressed.emit()
	await create_timer(0.12).timeout
	windowed.pressed.emit()
	await create_timer(3.3).timeout

	var preferences := ConfigFile.new()
	var passed: bool = (
		root.mode == Window.MODE_WINDOWED and root.size == original
		and windowed.button_pressed and not fullscreen.button_pressed
		and preferences.load(scene.preferences_path) == OK
		and preferences.get_value("display", "fullscreen", true) == false
	)
	print("Quick fullscreen round trip on %s: mode=%d size=%s original=%s [%s]." % [
		RenderingServer.get_video_adapter_name(), root.mode, str(root.size), str(original), "passed" if passed else "failed",
	])
	quit(0 if passed else 1)
