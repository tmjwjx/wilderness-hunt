extends RefCounted

const VERSION := 1


static func read(path: String) -> Dictionary:
	var file := ConfigFile.new()
	if file.load(path) != OK or file.get_value("hunt", "version", 0) != VERSION:
		return {}
	var data: Variant = file.get_value("hunt", "snapshot", null)
	return data if data is Dictionary else {}


static func save(path: String, data: Dictionary) -> Error:
	if data.is_empty():
		return ERR_INVALID_DATA

	var file := ConfigFile.new()
	file.set_value("hunt", "version", VERSION)
	file.set_value("hunt", "snapshot", data)
	return write_config(path, file)


static func write_config(path: String, file: ConfigFile) -> Error:
	var temporary_path := "%s.tmp-%d" % [path, OS.get_process_id()]
	var error := file.save(temporary_path)
	if error == OK:
		error = DirAccess.rename_absolute(temporary_path, path)
	if error != OK and FileAccess.file_exists(temporary_path):
		DirAccess.remove_absolute(temporary_path)
	return error


static func clear(path: String) -> Error:
	if not FileAccess.file_exists(path):
		return OK
	return DirAccess.remove_absolute(path)
