extends RefCounted

const LANGUAGE_FILES := ["res://locales/ui_en.json", "res://locales/content_en.json"]

static var _english: Translation


static func load_languages() -> void:
	if _english != null:
		return
	var translation := Translation.new()
	translation.locale = "en"
	for path in LANGUAGE_FILES:
		var messages: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not messages is Dictionary:
			push_error("Could not load English translation: " + path)
			return
		for message in messages:
			var localized: Variant = messages[message]
			if message is String and localized is String and not message.is_empty() and not localized.is_empty():
				translation.add_message(StringName(message), StringName(localized))
	_english = translation
	TranslationServer.add_translation(_english)


static func set_language(code: String) -> void:
	load_languages()
	TranslationServer.set_locale("en" if code == "en" else "zh_CN")
