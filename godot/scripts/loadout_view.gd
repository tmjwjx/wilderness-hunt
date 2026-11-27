extends ColorRect

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Ui = preload("res://scripts/hunt_ui.gd")
const Readout = preload("res://scripts/weapon_readout.gd")

signal dismissed

var _choices: VBoxContainer
var _name: Label
var _numbers: Label
var _effects: Label
var _description: Label
var _back: Button
var _buttons: Dictionary[int, Button] = {}
var _game: Combat


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color("150f0be8")
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plate := Ui.panel(Ui.CARD, Ui.EDGE, 24.0)
	center.add_child(plate)
	plate.custom_minimum_size.x = 650.0
	var body := Ui.column(plate, 16)
	Ui.label(body, "当前装备", 30, Ui.BONE)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 16)
	body.add_child(columns)
	_choices = Ui.column(columns, 6)
	_choices.custom_minimum_size.x = 205.0
	var detail := Ui.column(columns, 9)
	detail.custom_minimum_size.x = 355.0
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name = Ui.label(detail, "", 23, Ui.COPPER)
	_numbers = Ui.label(detail, "", 16, Ui.BONE)
	_effects = Ui.label(detail, "", 15, Ui.COPPER)
	_description = Ui.label(detail, "", 16, Ui.BONE)
	for label in [_name, _numbers, _effects, _description]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var note := Ui.label(body, "数值已计入常驻加成，临时触发效果以实战为准。", 13, Ui.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_back = Ui.button(body, "返回", func(): dismissed.emit(), true)
	_back.size_flags_horizontal = Control.SIZE_SHRINK_END
	Ui.set_button_icon(_back, &"back")
	hide()


func present(model: Combat, slot: int) -> void:
	_game = model
	Ui.clear(_choices)
	_buttons.clear()
	for index in range(model.weapons.size()):
		var id := model.weapons[index]
		if id.is_empty():
			continue
		var weapon: Dictionary = Catalog.WEAPONS[id]
		var choice := Ui.button(_choices, tr(String(weapon.name)), _select.bind(index))
		choice.toggle_mode = true
		choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
		Ui.style_button(choice, &"selection")
		Ui.set_button_icon(choice, StringName(weapon.get("family", id)))
		_buttons[index] = choice
	if _buttons.is_empty():
		return
	show()
	_select(slot if _buttons.has(slot) else _buttons.keys().front())


func _select(slot: int) -> void:
	for index in _buttons:
		_buttons[index].set_pressed_no_signal(index == slot)
	var weapon: Dictionary = Catalog.WEAPONS[_game.weapons[slot]]
	_name.text = tr(String(weapon.name)) + tr(" · %d 级") % _game.weapon_levels[slot]
	var stats := _game.weapon_passive_stats(slot)
	_numbers.text = Readout.stats_line(stats)
	_effects.text = Readout.effect_line(stats)
	_effects.visible = not _effects.text.is_empty()
	_description.text = tr(String(weapon.description))
	_buttons[slot].grab_focus()
