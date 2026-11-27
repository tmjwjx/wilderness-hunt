extends RefCounted

const VERSION := 1
const SAVE_HEADER := "; Wilderness Hunt SHA-256: "
const LOCK_WAIT_MS := 400
const RECOVERABLE_READ_ERRORS := [ERR_FILE_NOT_FOUND, ERR_FILE_CORRUPT, ERR_PARSE_ERROR]
const CHECKPOINT_SUFFIXES := ["", ".previous"]
const FINGERPRINT_BLOCK_SIZE := 65536

static var _owners: Dictionary[String, String] = {}
static var _pending_releases: Dictionary[String, String] = {}


static func load_config(path: String, file: ConfigFile) -> Error:
	var primary_error := _load_file(path, file)
	if primary_error not in RECOVERABLE_READ_ERRORS:
		return primary_error
	file.clear()
	var previous_error := _load_file(path + ".previous", file)
	if previous_error == OK:
		return OK
	file.clear()
	return previous_error if primary_error == ERR_FILE_NOT_FOUND else primary_error


static func read(path: String) -> Dictionary:
	var file := ConfigFile.new()
	if load_config(path, file) != OK:
		return {}
	return _read_snapshot(file)


static func _read_snapshot(file: ConfigFile) -> Dictionary:
	if file.get_value("hunt", "version", 0) != VERSION or not file.has_section_key("hunt", "snapshot"):
		return {}
	var data: Variant = file.get_value("hunt", "snapshot")
	return data if data is Dictionary else {}


static func save(path: String, data: Dictionary) -> Error:
	if data.is_empty():
		return ERR_INVALID_DATA
	return write_config(path, _checkpoint_config(data))


static func replace_checkpoint(path: String, expected: Dictionary, data: Dictionary, saved_state: Dictionary = {}, strict_empty_files: bool = false) -> Error:
	if strict_empty_files and not expected.is_empty():
		return ERR_INVALID_PARAMETER
	var error := begin_update(path)
	if error != OK:
		return error
	var current := ConfigFile.new()
	var read_error := ERR_FILE_NOT_FOUND if strict_empty_files else load_config(path, current)
	if strict_empty_files and not checkpoint_fingerprints(path).is_empty():
		error = ERR_ALREADY_IN_USE
	elif read_error == OK and current.get_value("hunt", "version", 0) != VERSION:
		error = ERR_FILE_UNRECOGNIZED
	elif read_error != OK and read_error not in RECOVERABLE_READ_ERRORS:
		error = read_error
	elif _read_snapshot(current) != expected:
		error = ERR_ALREADY_IN_USE
	elif data.is_empty():
		error = _clear_locked(path)
		if error == OK:
			saved_state.clear()
	else:
		var decoded := ConfigFile.new()
		error = write_locked(path, _checkpoint_config(data), decoded)
		if error == OK:
			# Future comparisons use the exact snapshot decoded from the published bytes.
			saved_state.assign(_read_snapshot(decoded))
	end_update(path)
	return error


static func checkpoint_fingerprints(path: String) -> Dictionary:
	var fingerprints := {}
	if path.is_empty():
		return fingerprints
	for suffix in CHECKPOINT_SUFFIXES:
		var fingerprint: Variant = _checkpoint_fingerprint(path + suffix)
		if fingerprint != null:
			fingerprints[suffix] = fingerprint
	return fingerprints


static func _checkpoint_fingerprint(path: String) -> Variant:
	if DirAccess.dir_exists_absolute(path):
		return ""
	var reader := FileAccess.open(path, FileAccess.READ)
	if reader == null:
		# An empty string marks an unreadable copy so it cannot be treated as an empty slot.
		var error := FileAccess.get_open_error()
		if error == ERR_FILE_NOT_FOUND and not FileAccess.file_exists(path):
			return null
		return ""
	var length := reader.get_length()
	var remaining := length
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK:
		return ""
	while remaining > 0:
		var count := mini(remaining, FINGERPRINT_BLOCK_SIZE)
		var bytes := reader.get_buffer(count)
		if bytes.size() != count or hash.update(bytes) != OK:
			return ""
		remaining -= count
	if reader.get_error() not in [OK, ERR_FILE_EOF] or reader.get_length() != length:
		return ""
	return hash.finish().hex_encode()


static func archive_checkpoint(path: String, expected: Dictionary) -> Error:
	var error := begin_update(path)
	if error != OK:
		return error
	error = _archive_checkpoint_locked(path, expected)
	end_update(path)
	return error


static func _archive_checkpoint_locked(path: String, expected: Dictionary) -> Error:
	var current := checkpoint_fingerprints(path)
	if current != expected:
		return ERR_ALREADY_IN_USE
	if current.is_empty():
		return ERR_FILE_NOT_FOUND
	if current.values().has(""):
		return ERR_FILE_CANT_READ
	var archive := "%s.recovery-%d-%d" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var error := DirAccess.make_dir_absolute(archive)
	if error != OK:
		return error
	for suffix in current:
		var source := path + String(suffix)
		var copy := archive.path_join(source.get_file())
		error = DirAccess.copy_absolute(source, copy)
		if error == OK and _checkpoint_fingerprint(copy) != current[suffix]:
			error = ERR_FILE_CORRUPT
		if error != OK:
			break
	if error == OK and checkpoint_fingerprints(path) != current:
		error = ERR_ALREADY_IN_USE
	if error != OK:
		for copied_file in DirAccess.get_files_at(archive):
			DirAccess.remove_absolute(archive.path_join(copied_file))
		DirAccess.remove_absolute(archive)
		return error
	# Keep verified copies if clearing only part of the active checkpoint succeeds.
	return _clear_locked(path)


static func _checkpoint_config(data: Dictionary) -> ConfigFile:
	var file := ConfigFile.new()
	file.set_value("hunt", "version", VERSION)
	file.set_value("hunt", "snapshot", data)
	return file


static func write_config(path: String, file: ConfigFile) -> Error:
	var error := begin_update(path)
	if error != OK:
		return error
	error = write_locked(path, file)
	end_update(path)
	return error


static func write_locked(path: String, file: ConfigFile, decoded: ConfigFile = null) -> Error:
	if not _owners.has(path):
		return ERR_LOCKED
	var previous := ConfigFile.new()
	var read_error := _load_file(path, previous)
	if read_error == OK:
		var backup_error := _publish(path + ".previous", previous)
		if backup_error != OK:
			return backup_error
	elif read_error not in RECOVERABLE_READ_ERRORS:
		return read_error
	return _publish(path, file, decoded)


static func clear(path: String) -> Error:
	var error := begin_update(path)
	if error != OK:
		return error
	error = _clear_locked(path)
	end_update(path)
	return error


static func _clear_locked(path: String) -> Error:
	# Preserve the primary if removing its recovery copy fails.
	for filename in [path + ".previous", path]:
		if FileAccess.file_exists(filename):
			var error := DirAccess.remove_absolute(filename)
			if error != OK:
				return error
	return OK


static func _load_file(path: String, file: ConfigFile) -> Error:
	var reader := FileAccess.open(path, FileAccess.READ)
	if reader == null:
		return FileAccess.get_open_error()
	var length := reader.get_length()
	var bytes := reader.get_buffer(length)
	var error := reader.get_error()
	reader.close()
	if bytes.size() != length or error not in [OK, ERR_FILE_EOF]:
		return ERR_FILE_CANT_READ
	if bytes.is_empty():
		return ERR_FILE_CORRUPT
	var contents := bytes.get_string_from_utf8()
	if contents.begins_with(SAVE_HEADER):
		var newline := contents.find("\n")
		if newline != SAVE_HEADER.length() + 64:
			return ERR_FILE_CORRUPT
		var checksum := contents.substr(SAVE_HEADER.length(), 64)
		contents = contents.substr(newline + 1)
		if contents.sha256_text() != checksum:
			return ERR_FILE_CORRUPT
	elif SAVE_HEADER.begins_with(contents):
		return ERR_FILE_CORRUPT
	var parse_error := file.parse(contents)
	# A truncated legacy file can still parse successfully after its version line.
	if parse_error == OK and file.get_value("hunt", "version", 0) == VERSION and _read_snapshot(file).is_empty():
		return ERR_FILE_CORRUPT
	return parse_error


static func _publish(path: String, file: ConfigFile, decoded: ConfigFile = null) -> Error:
	var payload := file.encode_to_text()
	if decoded != null:
		var parse_error := decoded.parse(payload)
		if parse_error != OK:
			return parse_error
	var bytes := ("%s%s\n%s" % [SAVE_HEADER, payload.sha256_text(), payload]).to_utf8_buffer()
	var temporary := "%s.tmp-%d-%d" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var writer := FileAccess.open(temporary, FileAccess.WRITE)
	if writer == null:
		return FileAccess.get_open_error()
	var wrote := writer.store_buffer(bytes)
	writer.flush()
	writer.close()
	var error := ERR_FILE_CANT_WRITE
	if wrote and FileAccess.get_file_as_bytes(temporary) == bytes:
		error = DirAccess.rename_absolute(temporary, path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error


static func begin_update(path: String) -> Error:
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	if _pending_releases.has(path):
		_finish_release(path)
	if _owners.has(path) or _pending_releases.has(path):
		return ERR_BUSY
	var marker := "writer-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var lock_path := path + ".lock"
	if FileAccess.file_exists(lock_path):
		return ERR_CANT_CREATE
	var claim := "%s-%s" % [lock_path, marker]
	var error := DirAccess.make_dir_absolute(claim)
	if error != OK:
		return error
	var owner := FileAccess.open(claim.path_join(marker), FileAccess.WRITE)
	if owner == null:
		error = FileAccess.get_open_error()
		DirAccess.remove_absolute(claim)
		return error
	owner.close()

	# Publishing a nonempty directory gives each transaction exclusive ownership.
	var started := Time.get_ticks_msec()
	var checked_owner := false
	while true:
		error = DirAccess.rename_absolute(claim, lock_path)
		if error == OK:
			_owners[path] = marker
			return OK
		var elapsed := Time.get_ticks_msec() - started
		if not checked_owner and elapsed >= 40:
			_discard_abandoned_lock(lock_path)
			checked_owner = true
		if elapsed >= LOCK_WAIT_MS:
			break
		OS.delay_msec(4)
	DirAccess.remove_absolute(claim.path_join(marker))
	DirAccess.remove_absolute(claim)
	return ERR_BUSY if DirAccess.dir_exists_absolute(lock_path) else error


static func end_update(path: String) -> void:
	if not _owners.has(path):
		return
	_pending_releases[path] = _owners[path]
	_owners.erase(path)
	_finish_release(path)


static func _finish_release(path: String) -> void:
	var lock_path := path + ".lock"
	var marker: String = _pending_releases[path]
	if DirAccess.remove_absolute(lock_path.path_join(marker)) == OK:
		_pending_releases.erase(path)
		DirAccess.remove_absolute(lock_path)
		return
	var current := DirAccess.open(lock_path)
	if current != null:
		if not current.get_files().has(marker):
			_pending_releases.erase(path)
		return
	var parent := DirAccess.open(lock_path.get_base_dir())
	if parent != null and not parent.dir_exists(lock_path.get_file()):
		_pending_releases.erase(path)


static func _discard_abandoned_lock(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	var files := directory.get_files()
	if files.is_empty():
		DirAccess.remove_absolute(path)
		return
	if files.size() != 1:
		return
	var parts := files[0].split("-")
	if parts.size() != 3 or parts[0] != "writer" or not parts[1].is_valid_int():
		return
	var pid := int(parts[1])
	if pid <= 0 or _process_may_be_alive(pid):
		return
	if DirAccess.remove_absolute(path.path_join(files[0])) == OK:
		DirAccess.remove_absolute(path)


static func _process_may_be_alive(pid: int) -> bool:
	var output: Array = []
	if OS.get_name() == "Windows":
		var tasklist := OS.get_environment("SystemRoot").path_join("System32/tasklist.exe")
		if OS.execute(tasklist, ["/FO", "CSV", "/NH"], output) != 0 or output.is_empty():
			return true
		var has_process_list := false
		for line in String(output[0]).split("\n"):
			var fields := line.strip_edges().split("\",\"")
			if fields.size() > 1 and fields[1].is_valid_int():
				has_process_list = true
				if int(fields[1]) == pid:
					return true
		return not has_process_list
	# is_process_running() is documented for child processes. ps also sees peers.
	return OS.execute("/bin/ps", ["-p", str(pid), "-o", "pid="], output) != 1
