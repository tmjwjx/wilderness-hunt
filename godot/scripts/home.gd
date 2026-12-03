extends Control

const Ui = preload("res://scripts/hunt_ui.gd")
const HuntJournal = preload("res://scripts/hunt_journal.gd")
const HuntProgress = preload("res://scripts/hunt_progress.gd")

signal start_requested
signal continue_requested
signal volume_changed(percent: int)
signal music_volume_changed(percent: int)
signal screen_shake_changed(enabled: bool)
signal language_changed(code: String)
signal fullscreen_changed(enabled: bool)
signal settings_save_retry_requested
signal pause_settings_dismissed
signal quit_requested

@onready var _menu: Control = %Menu
@onready var _settings: Control = %Settings
@onready var _settings_title_offsets := Vector2(_settings.offset_left, _settings.offset_right)
@onready var _guide: Control = %Guide
@onready var _journal: HuntJournal = %Journal
@onready var _start: Button = %Start
@onready var _continue: Button = %Continue
@onready var _open_settings: Button = %OpenSettings
@onready var _open_guide: Button = %OpenGuide
@onready var _open_journal: Button = %OpenJournal
@onready var _settings_back: Button = %SettingsBack
@onready var _guide_back: Button = %GuideBack
@onready var _volume: HSlider = %Volume
@onready var _volume_value: Label = %VolumeValue
@onready var _music_volume: HSlider = %MusicVolume
@onready var _music_volume_value: Label = %MusicVolumeValue
@onready var _screen_shake: Button = %ScreenShake
@onready var _windowed: Button = %Windowed
@onready var _fullscreen: Button = %Fullscreen
@onready var _best: Label = %CampBest
var _best_score := 0
var _progress: HuntProgress
var _run_message := ""
var _controller_hints := false
var _pause_settings_open := false
var _settings_save_status: VBoxContainer
var _settings_save_retry: Button


func _ready() -> void:
	for entry in [
		[_start, &"play"], [_continue, &"resume"], [_open_guide, &"guide"], [_open_journal, &"journal"],
		[_open_settings, &"settings"], [%Quit, &"exit"], [_settings_back, &"back"], [_guide_back, &"back"],
		[_windowed, &"window"], [_fullscreen, &"window"], [%Chinese, &"language"], [%English, &"language"],
	]:
		Ui.set_button_icon(entry[0], entry[1])
	_add_volume_icon($Settings/VolumeHeader, &"sound")
	_add_volume_icon($Settings/MusicHeader, &"music")
	_settings_save_status = Ui.column(_settings, 4)
	_settings.move_child(_settings_save_status, _settings_back.get_index())
	var save_error := Ui.label(_settings_save_status, "设置未保存。", 15, Color("f49477"))
	save_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_settings_save_retry = Ui.button(_settings_save_status, "重试保存设置", func(): settings_save_retry_requested.emit())
	_settings_save_retry.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	Ui.set_button_icon(_settings_save_retry, &"save")
	_settings_save_status.hide()
	_start.pressed.connect(func(): start_requested.emit())
	_continue.pressed.connect(func(): continue_requested.emit())
	%Quit.pressed.connect(func(): quit_requested.emit())
	_open_settings.pressed.connect(_show_settings)
	_open_guide.pressed.connect(_show_guide)
	_open_journal.pressed.connect(_show_journal)
	_settings_back.pressed.connect(_back)
	_guide_back.pressed.connect(_back)
	_journal.back_requested.connect(_back)
	_volume.value_changed.connect(func(value: float): volume_changed.emit(roundi(value)))
	_music_volume.value_changed.connect(func(value: float): music_volume_changed.emit(roundi(value)))
	_screen_shake.toggled.connect(func(enabled: bool): screen_shake_changed.emit(enabled))
	%Chinese.pressed.connect(func(): language_changed.emit("zh_CN"))
	%English.pressed.connect(func(): language_changed.emit("en"))
	_windowed.pressed.connect(func(): fullscreen_changed.emit(false))
	_fullscreen.pressed.connect(func(): fullscreen_changed.emit(true))


func show_menu(best_score: int, can_continue: bool, progress: HuntProgress) -> void:
	show()
	_best_score = best_score
	_progress = progress
	_continue.visible = can_continue
	_start.theme_type_variation = &"" if can_continue else &"HomePrimary"
	Ui.set_button_icon(_start, &"play")
	_start.focus_neighbor_top = NodePath("../Continue") if can_continue else _start.get_path_to(%Quit)
	for bottom_button: Button in [_open_settings, %Quit]:
		bottom_button.focus_neighbor_bottom = bottom_button.get_path_to(_continue if can_continue else _start)
	show_run_status("")
	_show_panel(_menu, _continue if can_continue else _start)
	_refresh_language()


func sync_update_navigation(notice: Button) -> void:
	var first := _continue if _continue.visible else _start
	var entry := notice if notice.visible else first
	for bottom_button: Button in [_open_settings, %Quit]:
		bottom_button.focus_neighbor_bottom = bottom_button.get_path_to(entry)
	first.focus_neighbor_top = first.get_path_to(notice if notice.visible else %Quit)
	notice.focus_neighbor_top = notice.get_path_to(%Quit)
	notice.focus_neighbor_bottom = notice.get_path_to(first)


func show_pause_settings() -> void:
	_set_pause_settings_mode(true)
	show()
	_show_settings()


func close_pause_settings() -> void:
	_set_pause_settings_mode(false)
	_settings.hide()
	hide()


func pause_settings_open() -> bool:
	return _pause_settings_open


func _set_pause_settings_mode(in_hunt: bool) -> void:
	_pause_settings_open = in_hunt
	$CampArt.visible = not in_hunt
	$Contrast.visible = not in_hunt
	$PauseSettingsShade.visible = in_hunt
	var anchor := 0.5 if in_hunt else 0.0
	var half_width := (_settings_title_offsets.y - _settings_title_offsets.x) * 0.5
	_settings.set_anchor_and_offset(SIDE_LEFT, anchor, -half_width if in_hunt else _settings_title_offsets.x, true)
	_settings.set_anchor_and_offset(SIDE_RIGHT, anchor, half_width if in_hunt else _settings_title_offsets.y, true)
	_refresh_settings_back_text()


func show_run_status(message: String) -> void:
	_run_message = message
	%RunStatus.text = tr(message)
	%RunStatus.visible = not message.is_empty()


func show_preferences_save_error(failed: bool) -> void:
	var restore_focus := not failed and _settings_save_retry.has_focus()
	_settings_save_status.visible = failed
	if restore_focus:
		_settings_back.grab_focus()


func sync_preferences(percent: int, fullscreen: bool, music: int = 45, shake: bool = true, language: String = "zh_CN") -> void:
	_volume.set_value_no_signal(percent)
	_volume_value.text = "%d%%" % percent
	_music_volume.set_value_no_signal(music)
	_music_volume_value.text = "%d%%" % music
	_screen_shake.set_pressed_no_signal(shake)
	%Chinese.set_pressed_no_signal(language != "en")
	%English.set_pressed_no_signal(language == "en")
	_fullscreen.set_pressed_no_signal(fullscreen)
	_windowed.set_pressed_no_signal(not fullscreen)
	_refresh_language()


func _add_volume_icon(row: HBoxContainer, id: StringName) -> void:
	var symbol := TextureRect.new()
	symbol.texture = Ui.icon(id)
	symbol.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	symbol.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	symbol.custom_minimum_size = Vector2(21, 21)
	symbol.self_modulate = Color("df9c59")
	symbol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(symbol)
	row.move_child(symbol, 0)


func set_controller_hints(enabled: bool) -> void:
	_controller_hints = enabled
	_refresh_language()


func _refresh_language() -> void:
	$Menu/Title.add_theme_font_size_override(&"font_size", 42 if TranslationServer.get_locale().begins_with("en") else 73)
	_best.text = tr("最高击倒  %d") % _best_score
	if _progress != null and _progress.run_count > 0:
		_best.text += "\n" + tr("狩猎 %d 局 · 通关 %d 次") % [_progress.run_count, _progress.clear_count]
	%RunStatus.text = tr(_run_message)
	_screen_shake.text = tr("屏幕震动 · 开启" if _screen_shake.button_pressed else "屏幕震动 · 关闭")
	Ui.set_button_icon(_screen_shake, &"check" if _screen_shake.button_pressed else &"wave")
	_volume.accessibility_name = tr("音效音量")
	_music_volume.accessibility_name = tr("音乐音量")
	$Menu/Navigation.text = tr("方向键或左摇杆  选择     A  确认" if _controller_hints else "方向键  选择     Enter  确认")
	$Settings/SettingsKeys.text = tr("B  返回" if _controller_hints else "Esc  返回")
	_refresh_settings_back_text()
	$Guide/Rule1/Detail.text = tr("用左摇杆或方向键移动，绕开兽群。" if _controller_hints else "WASD 或方向键移动，绕开兽群。")
	$Guide/Rule4/Detail.text = tr("按手柄菜单键暂停战斗。" if _controller_hints else "按 Esc 或 P 暂停战斗。")


func _refresh_settings_back_text() -> void:
	_settings_back.text = tr("返回暂停" if _pause_settings_open else "返回主页")


func _unhandled_input(event: InputEvent) -> void:
	if visible and not _menu.visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


func _show_settings() -> void:
	_show_panel(_settings, _volume)


func _show_guide() -> void:
	_show_panel(_guide, _guide_back)


func _show_journal() -> void:
	_menu.hide()
	_journal.present(_progress)


func _back() -> void:
	if _pause_settings_open:
		pause_settings_dismissed.emit()
		return
	var previous := _open_guide
	if _journal.visible:
		previous = _open_journal
	elif _settings.visible:
		previous = _open_settings
	_show_panel(_menu, previous)


func _show_panel(panel: Control, focus: Control) -> void:
	_menu.visible = panel == _menu
	_settings.visible = panel == _settings
	_guide.visible = panel == _guide
	_journal.hide()
	focus.grab_focus()
