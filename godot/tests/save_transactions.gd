extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Progress = preload("res://scripts/hunt_progress.gd")
const Store = preload("res://scripts/run_store.gd")
const WORKERS := 4
const RESULTS_PER_WORKER := 18

var _failures := 0
var _children: Array[int] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 3:
		_run_worker.call_deferred(args[0], args[1], int(args[2]))
	elif args.is_empty():
		_verify.call_deferred()
	elif args.size() == 2 and args[0] == "--verify-pack" and args[1].is_absolute_path() and "://" not in args[1] and FileAccess.file_exists(args[1]):
		_verify.call_deferred(args[1])
	else:
		printerr("Use the source project, or pass -- --verify-pack <absolute pack path>.")
		quit(2)


func _verify(pack := "") -> void:
	var folder := OS.get_temp_dir().path_join("save-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_absolute(folder) != OK:
		printerr("Could not create isolated save fixture.")
		quit(1)
		return
	_verify_interruption(folder)
	_verify_legacy_interruption(folder)
	_verify_checkpoint_receipt(folder)
	_verify_checkpoint_archival(folder)
	await _verify_processes(folder, pack)
	for pid in _children:
		if OS.is_process_running(pid):
			OS.kill(pid)
			await _wait_for(func(): return not Store._process_may_be_alive(pid))
	for subfolder in DirAccess.get_directories_at(folder):
		var child_path := folder.path_join(subfolder)
		for file in DirAccess.get_files_at(child_path):
			DirAccess.remove_absolute(child_path.path_join(file))
		DirAccess.remove_absolute(child_path)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	_check(DirAccess.remove_absolute(folder) == OK, "remove the isolated save fixture")
	print("Save transaction checks: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _verify_interruption(folder: String) -> void:
	var path := folder.path_join("hunt.cfg")
	var initial := {"wave": 1, "materials": 20}
	var next := {"wave": 2, "materials": 12}
	_check(Store.save(path, initial) == OK, "initial checkpoint publishes")
	var legacy_reader := ConfigFile.new()
	_check(legacy_reader.load(path) == OK and legacy_reader.get_value("hunt", "snapshot", {}) == initial, "an older build can read the primary with its checksum comment")
	_check(Store.replace_checkpoint(path, initial, next) == OK, "matching checkpoint updates")
	_check(Store.replace_checkpoint(path, initial, {}) == ERR_ALREADY_IN_USE, "stale clear cannot remove a newer run")

	# Simulate loss of the primary between the remove and move on Windows.
	_check(DirAccess.remove_absolute(path) == OK, "simulate interrupted promotion")
	_check(Store.read(path) == initial, "a missing primary recovers the previous checkpoint")
	_check(Store.replace_checkpoint(path, initial, next) == OK, "update a recovered checkpoint")

	# Truncate at a syntactically valid line boundary so the checksum is necessary.
	var content := FileAccess.get_file_as_string(path)
	var boundary := content.rfind("\n", content.length() - 2)
	var damaged := FileAccess.open(path, FileAccess.WRITE)
	if damaged != null:
		_check(damaged.store_string(content.left(boundary + 1)), "simulate a truncated primary")
		damaged.close()
	else:
		_check(false, "open the fixture for truncation")
	_check(Store.read(path) == initial, "checksum rejects the truncated file and recovers the previous checkpoint")
	_check(Store.replace_checkpoint(path, initial, {}) == OK and Store.read(path).is_empty(), "successful clear retires the recovery copy")


func _verify_legacy_interruption(folder: String) -> void:
	var path := folder.path_join("legacy-interruption.cfg")
	var initial := {"wave": 1, "materials": 20}
	var newer := {"wave": 2, "materials": 12}
	_check(Store.save(path, initial) == OK and Store.replace_checkpoint(path, initial, newer) == OK,
		"prepare a valid backup for older checksum-free saves")
	var backup := FileAccess.get_file_as_bytes(path + ".previous")
	for incomplete in ["[hunt]\nversion=1\n", "[hunt]\nversion=1\nsnapshot=[]\n", "[hunt]\nversion=1\nsnapshot={}\n"]:
		_check(_write_bytes(path, incomplete.to_utf8_buffer()) and Store.read(path) == initial,
			"a parseable checkpoint missing its snapshot falls back to the previous copy")
	_check(Store.replace_checkpoint(path, initial, newer) == OK and Store.read(path) == newer
		and FileAccess.get_file_as_bytes(path + ".previous") == backup,
		"a recovered checkpoint can publish without replacing its valid backup with the damaged file")
	var unknown := "[hunt]\nversion=90\nsnapshot={\"wave\":3}\n".to_utf8_buffer()
	_check(_write_bytes(path, unknown) and Store.read(path).is_empty()
		and Store.replace_checkpoint(path, initial, newer) == ERR_FILE_UNRECOGNIZED
		and FileAccess.get_file_as_bytes(path) == unknown,
		"a newer outer version remains protected even with a valid older backup")


func _verify_checkpoint_receipt(folder: String) -> void:
	var path := folder.path_join("clock.cfg")
	var elapsed := 0.0
	for tick in range(5640):
		elapsed += 1.0 / 60.0
	var proposal := {"wave": 1, "trial": {"battle_seconds": elapsed, "shop_seconds": 1.05}}
	var saved := {}
	_check(Store.replace_checkpoint(path, {}, proposal, saved) == OK and saved == Store.read(path),
		"A timed checkpoint returns the exact decoded data published under the lock.")
	var later := proposal.duplicate(true)
	later.wave = 2
	later.trial.battle_seconds += 1.0 / 60.0
	var later_saved := {}
	_check(Store.replace_checkpoint(path, saved, later, later_saved) == OK and later_saved == Store.read(path),
		"A follow-up write uses the published receipt even if float parsing changes the input value.")
	var unchanged := {"marker": 1}
	_check(Store.replace_checkpoint(path, saved, {}, unchanged) == ERR_ALREADY_IN_USE
		and unchanged == {"marker": 1} and Store.read(path) == later_saved,
		"A failed transaction leaves the published receipt and output intact.")
	_check(Store.replace_checkpoint(path, later_saved, {}, unchanged) == OK and unchanged.is_empty()
		and not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".previous"),
		"A finished hunt clears both copies and publishes an empty receipt.")


func _verify_checkpoint_archival(folder: String) -> void:
	var path := folder.path_join("incompatible.cfg")
	var previous := path + ".previous"
	var future := "[hunt]\nversion=90\nsnapshot={\"run_id\":\"future\"}\n".to_utf8_buffer()
	var damaged := PackedByteArray([255, 0, 13, 10, 17, 128, 15])
	_check(Store.checkpoint_fingerprints(path).is_empty() and Store.archive_checkpoint(path, {}) == ERR_FILE_NOT_FOUND,
		"An empty checkpoint has no raw copies to archive.")
	_check(_write_bytes(path, future), "Write a file with an unknown outer checkpoint version.")
	var primary_only := Store.checkpoint_fingerprints(path)
	_check(primary_only == {"": FileAccess.get_sha256(path)} and Store.read(path).is_empty(),
		"Unknown formats still have a raw fingerprint although they cannot be loaded.")
	_check(_write_bytes(previous, damaged), "Write an unparseable backup with binary bytes.")
	var before := Store.checkpoint_fingerprints(path)
	_check(before == {"": FileAccess.get_sha256(path), ".previous": FileAccess.get_sha256(previous)},
		"Both fingerprints cover the original raw bytes.")
	_check(Store.archive_checkpoint(path, primary_only) == ERR_ALREADY_IN_USE and _archives_for(path).is_empty(),
		"Adding a backup makes the earlier decision stale without creating an archive.")
	var changed := future.duplicate()
	changed.append(10)
	_check(_write_bytes(path, changed) and Store.archive_checkpoint(path, before) == ERR_ALREADY_IN_USE
		and _archives_for(path).is_empty() and FileAccess.get_file_as_bytes(path) == changed
		and FileAccess.get_file_as_bytes(previous) == damaged, "Even a byte-only change invalidates a confirmed archive.")
	var published := {"old": true}
	_check(Store.replace_checkpoint(path, {}, {"wave": 1}, published, true) == ERR_ALREADY_IN_USE and published == {"old": true},
		"A new hunt cannot publish over raw checkpoint copies that appeared after an empty read.")
	_check(Store.begin_update(path) == OK and Store.archive_checkpoint(path, Store.checkpoint_fingerprints(path)) == ERR_BUSY,
		"The archive uses the same exclusion lock as a checkpoint write.")
	Store.end_update(path)
	_check(Store.archive_checkpoint(path, Store.checkpoint_fingerprints(path)) == OK, "Archive the exact confirmed primary and backup.")
	var archives := _archives_for(path)
	_check(archives.size() == 1 and Store.checkpoint_fingerprints(path).is_empty(),
		"Only one recovery folder exists and both active slots are empty.")
	if archives.size() == 1:
		var folder_path := folder.path_join(archives[0])
		_check(FileAccess.get_file_as_bytes(folder_path.path_join(path.get_file())) == changed
			and FileAccess.get_file_as_bytes(folder_path.path_join(previous.get_file())) == damaged,
			"Both archived files match their originals byte-for-byte.")
	_check(Store.replace_checkpoint(path, {}, {"wave": 1}, published, true) == OK and published == {"wave": 1},
		"The new hunt can publish after a completed archive.")
	_check(Store.clear(path) == OK and _write_bytes(previous, PackedByteArray()), "Prepare an empty but present backup only.")
	var empty_backup := Store.checkpoint_fingerprints(path)
	_check(empty_backup == {".previous": FileAccess.get_sha256(previous)} and not String(empty_backup.get(".previous", "")).is_empty(),
		"An empty file has a real digest and is distinct from an empty slot or failed read.")
	_check(Store.archive_checkpoint(path, empty_backup) == OK and Store.checkpoint_fingerprints(path).is_empty(),
		"An orphaned backup can be archived even with no primary.")
	_check(DirAccess.make_dir_absolute(path) == OK, "Place a non-file at the active checkpoint path.")
	var unreadable := Store.checkpoint_fingerprints(path)
	_check(unreadable == {"": ""} and Store.archive_checkpoint(path, unreadable) == ERR_FILE_CANT_READ
		and DirAccess.dir_exists_absolute(path), "An unreadable slot never masquerades as missing and is left in place.")
	_check(DirAccess.remove_absolute(path) == OK, "Remove the non-file fixture.")


func _archives_for(path: String) -> PackedStringArray:
	var prefix := path.get_file() + ".recovery-"
	var archives := PackedStringArray()
	for name in DirAccess.get_directories_at(path.get_base_dir()):
		if name.begins_with(prefix):
			archives.append(name)
	return archives


func _write_bytes(path: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var stored := file.store_buffer(bytes)
	file.close()
	return stored


func _verify_processes(folder: String, pack: String) -> void:
	var path := folder.path_join("progress.cfg")
	var owner := _spawn(folder, "hold", 0, pack)
	if owner <= 0:
		return
	if not await _wait_for(func(): return FileAccess.file_exists(folder.path_join("held"))):
		_check(false, "a separate process owns the save")
		return
	_check(Store.begin_update(path) == ERR_BUSY, "an active process keeps ownership")
	if OS.kill(owner) == OK:
		_children.erase(owner)
	else:
		_check(false, "terminate the isolated writer")
		return
	_check(await _wait_for(func(): return not Store._process_may_be_alive(owner)), "isolated writer terminated")
	var lock_error := Store.begin_update(path)
	_check(lock_error == OK, "recover an abandoned lock after a process terminates")
	if lock_error == OK:
		Store.end_update(path)

	var writers: Array[int] = []
	for worker in range(WORKERS):
		var pid := _spawn(folder, "write", worker, pack)
		if pid <= 0:
			return
		writers.append(pid)
	if not await _wait_for(func(): return _every_marker_exists(folder, "ready-")):
		_check(false, "all independent processes reached the save barrier")
		return
	_touch(folder.path_join("start"))
	if not await _wait_for(func(): return _all_stopped(writers)):
		_check(false, "all concurrent writers finished")
		return
	_check(_every_marker_exists(folder, "done-"), "every writer reported success")
	for pid in writers:
		_check(OS.get_process_exit_code(pid) == 0, "writer exits successfully")
	var progress := Progress.new()
	progress.load_from(path)
	var expected := WORKERS * RESULTS_PER_WORKER
	_check(progress.run_count == expected and progress.clear_count == expected, "all %d distinct runs survive concurrent writes" % expected)
	for region in range(WORKERS):
		_check(progress.has_cleared(region, 0) and progress.hunter_available(3 + region * 2), "each writer's clear and reward survive")
	var duplicate := _finished_hunt(0, 0)
	progress.record_result(duplicate)
	_check(progress.run_count == expected, "a repeated run ID still counts once")


func _spawn(folder: String, mode: String, worker: int, pack: String) -> int:
	var args := PackedStringArray(["--headless", "--audio-driver", "Dummy"])
	if pack.is_empty():
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	else:
		args.append_array(["--path", folder, "--main-pack", pack])
	args.append_array([
		"--script", ProjectSettings.globalize_path(get_script().resource_path),
		"--log-file", ProjectSettings.globalize_path(folder.path_join("%s-%d.log" % [mode, worker])),
		"--", folder, mode, str(worker),
	])
	var pid := OS.create_process(OS.get_executable_path(), args)
	_check(pid > 0, "start independent save test process")
	if pid > 0:
		_children.append(pid)
	return pid


func _run_worker(folder: String, mode: String, worker: int) -> void:
	var path := folder.path_join("progress.cfg")
	if mode == "hold":
		if Store.begin_update(path) != OK or not _touch(folder.path_join("held")):
			quit(1)
			return
		while true:
			await create_timer(1.0).timeout
	if not _touch(folder.path_join("ready-%d" % worker)) or not await _wait_for(func(): return FileAccess.file_exists(folder.path_join("start"))):
		quit(1)
		return
	var progress := Progress.new()
	progress.load_from(path)
	for index in range(RESULTS_PER_WORKER):
		progress.record_result(_finished_hunt(worker, index))
		if progress.last_save_error != OK:
			printerr("Worker %d could not record result %d: %s" % [worker, index, error_string(progress.last_save_error)])
			quit(1)
			return
	quit(0 if _touch(folder.path_join("done-%d" % worker)) else 1)


func _finished_hunt(region: int, index: int) -> Combat:
	var game := Combat.new()
	game.start(0, region)
	game.run_id = "fixture-%d-%d" % [region, index]
	game.wave = game.wave_count() - 1
	game._finish(Combat.Phase.WON, &"win")
	return game


func _every_marker_exists(folder: String, prefix: String) -> bool:
	for worker in range(WORKERS):
		if not FileAccess.file_exists(folder.path_join(prefix + str(worker))):
			return false
	return true


func _all_stopped(pids: Array[int]) -> bool:
	return pids.all(func(pid: int): return not OS.is_process_running(pid))


func _wait_for(predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while not predicate.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await create_timer(0.025).timeout
	return true


func _touch(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.close()
	return true


func _check(success: bool, description: String) -> void:
	if not success:
		_failures += 1
		printerr("FAIL: " + description)
