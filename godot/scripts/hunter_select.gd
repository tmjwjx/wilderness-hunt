extends ColorRect

const Catalog = preload("res://scripts/hunt_catalog.gd")
const Ui = preload("res://scripts/hunt_ui.gd")
const LIGHT := Color("fff0cf")
const PAPER := Color("f1deb8")
const EDGE := Color("9c714e")

signal hunter_selected(index: int)
signal cancel_requested

var _choices: Array[Button] = []


func _ready() -> void:
	color = Color("2a1b14f9")
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var layout := Ui.column(center, 17)
	Ui.label(layout, "选择猎人", 44, LIGHT)
	Ui.label(layout, "旱谷 · 普通  /  16 波狩猎", 18, Color("e7bc85"))
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override(&"separation", 14)
	layout.add_child(cards)
	for index in range(Catalog.HUNTERS.size()):
		var hunter: Dictionary = Catalog.HUNTERS[index]
		var card := Ui.panel(PAPER, EDGE)
		card.custom_minimum_size = Vector2(316, 278)
		cards.add_child(card)
		var group := Ui.column(card, 9)
		Ui.label(group, String(hunter["name"]), 27)
		var weapon: Dictionary = Catalog.WEAPONS[hunter["weapon"]]
		Ui.label(group, "起手 · %s" % weapon["name"], 18, Color("805533"))
		var description := Ui.label(group, String(hunter["description"]), 16)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.size_flags_vertical = Control.SIZE_EXPAND_FILL
		Ui.label(group, "生命 %d  /  移速 %d" % [hunter["hp"], hunter["speed"]], 15)
		var button := Ui.button(group, "选择%s" % hunter["name"], func(): hunter_selected.emit(index), true)
		_choices.append(button)
	var back := Ui.button(layout, "返回营地", func(): cancel_requested.emit())
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


func present() -> void:
	show()
	_choices.front().grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel_requested.emit()
