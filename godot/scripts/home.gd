extends Control

signal start_requested
signal continue_requested
signal volume_changed(percent: int)
signal fullscreen_changed(enabled: bool)
signal quit_requested

@onready var _menu: Control = %Menu
@onready var _settings: Control = %Settings
@onready var _guide: Control = %Guide
@onready var _start: Button = %Start
@onready var _continue: Button = %Continue
@onready var _open_settings: Button = %OpenSettings
@onready var _open_guide: Button = %OpenGuide
@onready var _settings_back: Button = %SettingsBack
@onready var _guide_back: Button = %GuideBack
@onready var _volume: HSlider = %Volume
@onready var _volume_value: Label = %VolumeValue
@onready var _windowed: Button = %Windowed
@onready var _fullscreen: Button = %Fullscreen
@onready var _best: Label = %CampBest


func _ready() -> void:
	_start.pressed.connect(func(): start_requested.emit())
	_continue.pressed.connect(func(): continue_requested.emit())
	%Quit.pressed.connect(func(): quit_requested.emit())
	_open_settings.pressed.connect(_show_settings)
	_open_guide.pressed.connect(_show_guide)
	_settings_back.pressed.connect(_back)
	_guide_back.pressed.connect(_back)
	_volume.value_changed.connect(func(value: float): volume_changed.emit(roundi(value)))
	_windowed.pressed.connect(func(): fullscreen_changed.emit(false))
	_fullscreen.pressed.connect(func(): fullscreen_changed.emit(true))


func show_menu(best_score: int, can_continue: bool = false, hunts: int = 0, clears: int = 0) -> void:
	show()
	_best.text = "最高击倒  %d" % best_score
	if hunts > 0:
		_best.text += "\n狩猎 %d 局 · 通关 %d 次" % [hunts, clears]
	_continue.visible = can_continue
	_start.focus_neighbor_top = NodePath("../Continue") if can_continue else NodePath("../Quit")
	%Quit.focus_neighbor_bottom = NodePath("../Continue") if can_continue else NodePath("../Start")
	show_run_status("")
	_show_panel(_menu, _continue if can_continue else _start)


func show_run_status(message: String) -> void:
	%RunStatus.text = message
	%RunStatus.visible = not message.is_empty()


func sync_preferences(percent: int, fullscreen: bool) -> void:
	_volume.set_value_no_signal(percent)
	_volume_value.text = "%d%%" % percent
	_fullscreen.set_pressed_no_signal(fullscreen)
	_windowed.set_pressed_no_signal(not fullscreen)


func set_controller_hints(enabled: bool) -> void:
	$Menu/Navigation.text = "方向键或左摇杆  选择     A  确认" if enabled else "↑ ↓  选择     Enter  确认"
	$Settings/SettingsKeys.text = "B  返回" if enabled else "Esc  返回"
	$Guide/Rule1/Detail.text = "用左摇杆或方向键移动，绕开兽群。" if enabled else "WASD 或方向键移动，绕开兽群。"
	$Guide/Rule4/Detail.text = "按手柄菜单键暂停战斗。" if enabled else "按 Esc 或 P 暂停战斗。"


func _unhandled_input(event: InputEvent) -> void:
	if visible and not _menu.visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


func _show_settings() -> void:
	_show_panel(_settings, _volume)


func _show_guide() -> void:
	_show_panel(_guide, _guide_back)


func _back() -> void:
	_show_panel(_menu, _open_settings if _settings.visible else _open_guide)


func _show_panel(panel: Control, focus: Control) -> void:
	_menu.visible = panel == _menu
	_settings.visible = panel == _settings
	_guide.visible = panel == _guide
	focus.grab_focus()
