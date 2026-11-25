extends SceneTree

const Main = preload("res://main.tscn")
const Combat = preload("res://scripts/combat.gd")
const Store = preload("res://scripts/run_store.gd")

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	var folder := "user://rollback-guard-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.make_dir_absolute(folder) != OK:
		quit(1)
		return
	await _verify_archive(folder, true)
	await _verify_archive(folder, false)
	await _verify_unexpected_first_file(folder)
	_clear_fixture(folder)
	print("Rollback confirmation: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _verify_archive(folder: String, unknown_outer: bool) -> void:
	var stem := "outer" if unknown_outer else "model"
	var path := folder.path_join(stem + "-hunt.cfg")
	var previous := path + ".previous"
	if unknown_outer:
		_write_raw(path, "[hunt]\nversion=9999\nsnapshot={}\n".to_utf8_buffer())
	else:
		var model := Combat.new()
		model.start()
		var future := model.snapshot()
		future.version = Combat.CHECKPOINT_VERSION + 100
		_check(Store.save(path, future) == OK, "writes a checkpoint with a future model version")
	var original := FileAccess.get_file_as_bytes(path)
	var backup := "[hunt]\nversion=9999\nsnapshot={\"rev\":1}\n".to_utf8_buffer()
	_write_raw(previous, backup)
	var scene = _scene_for(folder, stem, "en" if unknown_outer else "zh_CN")
	await process_frame
	var status := scene.home.get_node("%RunStatus") as Label
	_check(status.visible and not scene.home.get_node("%Continue").visible, "incompatible data is reported at Home without a Continue action")

	scene.home.get_node("%Start").pressed.emit()
	scene.hunter_select._start.grab_focus()
	_press(JOY_BUTTON_A)
	await process_frame
	var dialog: ConfirmationDialog = scene._confirmation
	var archive_action := String(TranslationServer.translate("归档并开始"))
	_check(dialog.visible and dialog.ok_button_text == archive_action and scene.game.phase == Combat.Phase.TITLE,
		"starting from the roster asks to archive before changing phase")
	_press(JOY_BUTTON_B)
	await process_frame
	_check(not dialog.visible and not scene._confirmed_action.is_valid() and scene.hunter_select.visible
		and FileAccess.get_file_as_bytes(path) == original and FileAccess.get_file_as_bytes(previous) == backup
		and _archives(path).is_empty(), "cancel leaves both raw checkpoint files and the roster intact")

	scene.hunter_select._start.grab_focus()
	_press(JOY_BUTTON_A)
	await process_frame
	backup = "[hunt]\nversion=9999\nsnapshot={\"rev\":2}\n".to_utf8_buffer()
	_write_raw(previous, backup)
	_press(JOY_BUTTON_A)
	await process_frame
	await process_frame
	_check(dialog.visible and dialog.ok_button_text == archive_action and scene.game.phase == Combat.Phase.TITLE
		and FileAccess.get_file_as_bytes(path) == original and FileAccess.get_file_as_bytes(previous) == backup
		and _archives(path).is_empty(), "a newer recovery copy needs fresh confirmation with no archive or overwrite")

	_press(JOY_BUTTON_A)
	await process_frame
	var archived := _archives(path)
	_check(scene.game.phase == Combat.Phase.PLAY and Combat.is_valid_snapshot(Store.read(path)) and archived.size() == 1,
		"fresh confirmation starts a playable hunt after publishing one archive")
	if archived.size() == 1:
		var archive := folder.path_join(archived[0])
		_check(FileAccess.get_file_as_bytes(archive.path_join(path.get_file())) == original
			and FileAccess.get_file_as_bytes(archive.path_join(previous.get_file())) == backup,
			"both files are archived byte for byte, including the latest recovery copy")
	scene.queue_free()
	await process_frame


func _verify_unexpected_first_file(folder: String) -> void:
	var stem := "race"
	var path := folder.path_join(stem + "-hunt.cfg")
	var unexpected := "Unknown checkpoint bytes {{".to_utf8_buffer()
	var scene = _scene_for(folder, stem, "en", func(): _write_raw(path, unexpected))
	await process_frame
	scene.home.get_node("%Start").pressed.emit()
	scene.hunter_select._start.grab_focus()
	_press(JOY_BUTTON_A)
	await process_frame
	_check(scene.game.phase == Combat.Phase.PLAY and not scene._checkpoint_error.is_empty()
		and FileAccess.get_file_as_bytes(path) == unexpected, "a raw file arriving at the first save is never replaced")
	_check(scene._save_checkpoint() == ERR_ALREADY_IN_USE and FileAccess.get_file_as_bytes(path) == unexpected,
		"retry also protects the concurrently installed bytes")
	scene._abandon_hunt()
	_check(FileAccess.get_file_as_bytes(path) == unexpected, "abandon cannot remove the unrelated checkpoint")
	scene.queue_free()
	await process_frame


func _scene_for(folder: String, stem: String, language: String, first_checkpoint := Callable()) -> Control:
	var prefix := folder.path_join(stem)
	var scene := Main.instantiate()
	scene.hunt_path = prefix + "-hunt.cfg"
	scene.profile_path = prefix + "-progress.cfg"
	scene.score_path = prefix + "-score.cfg"
	scene.preferences_path = prefix + "-settings.cfg"
	scene.tutorial_path = prefix + "-tutorial.cfg"
	var settings := ConfigFile.new()
	settings.set_value("audio", "volume", 0)
	settings.set_value("audio", "music_volume", 0)
	settings.set_value("locale", "language", language)
	_check(Store.write_config(scene.preferences_path, settings) == OK, "prepares isolated settings")
	if first_checkpoint.is_valid():
		scene.game.checkpoint_changed.connect(first_checkpoint, CONNECT_ONE_SHOT)
	root.add_child(scene)
	scene.set_physics_process(false)
	scene._tutorial_seen = true
	return scene


func _archives(path: String) -> PackedStringArray:
	var matches := PackedStringArray()
	for entry in DirAccess.get_directories_at(path.get_base_dir()):
		if entry.begins_with(path.get_file() + ".recovery-"):
			matches.append(entry)
	return matches


func _write_raw(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "opens raw fixture for writing")
		return
	_check(file.store_buffer(bytes), "writes raw checkpoint fixture")
	file.close()


func _clear_fixture(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder):
		_clear_fixture(folder.path_join(name))
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _press(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 2
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _check(passed: bool, note: String) -> void:
	if not passed:
		_failures += 1
		printerr("FAIL: " + note)
