extends SceneTree


func _initialize() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 1:
		printerr("An output path is required for the third-party notices.")
		quit(1)
		return

	var version: Dictionary = Engine.get_version_info()
	var sections := PackedStringArray([
		"Wilderness Hunt — third-party notices",
		"Godot Engine %s\n\n%s" % [version.string, Engine.get_license_text().strip_edges()],
	])
	for component in Engine.get_copyright_info():
		var component_lines := PackedStringArray([component.name])
		for part in component.parts:
			component_lines.append_array(part.copyright)
			component_lines.append("License: %s" % part.license)
		sections.append("\n".join(component_lines))

	var licenses := Engine.get_license_info()
	var names := licenses.keys()
	names.sort()
	for name in names:
		sections.append("%s\n\n%s" % [name, String(licenses[name]).strip_edges()])

	var font := FileAccess.get_file_as_string("res://assets/NotoSansSC-OFL.txt").strip_edges()
	if font.is_empty():
		printerr("The bundled Noto Sans SC license is missing.")
		quit(1)
		return
	sections.append("Noto Sans SC\n\n" + font)

	var file := FileAccess.open(arguments[0], FileAccess.WRITE)
	if file == null:
		printerr("Could not create the notices file.")
		quit(1)
		return
	var written := file.store_string("\n\n".join(sections) + "\n")
	file.close()
	quit(0 if written else 1)
