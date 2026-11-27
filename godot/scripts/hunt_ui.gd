extends RefCounted

const Icons = preload("res://scripts/hunt_icons.gd")
const CHARCOAL := Color("211914")
const CARD := Color("30241c")
const BONE := Color("f5e8c7")
const MUTED := Color("c8aa81")
const COPPER := Color("e9b36f")
const DANGER := Color("e47e60")
const LIFE := Color("a6bd73")
const EDGE := Color("755846")
const FOCUS := Color("ffe0a4")

const BUTTON_STATES := [&"normal", &"hover", &"pressed", &"hover_pressed"]
const BUTTON_SURFACES := {
	&"standard": [CARD, Color("443025"), Color("4d3528"), Color("553c2c")],
	&"primary": [COPPER, Color("f1c58c"), Color("ce9457"), Color("dfaa70")],
	&"selection": [CARD, Color("473326"), Color("65402a"), Color("714b31")],
	&"danger": [Color("4c2e26"), Color("683c2d"), Color("723e2e"), Color("814837")],
}
const ICON_TINTS := {
	&"icon_normal_color": &"font_color",
	&"icon_hover_color": &"font_hover_color",
	&"icon_pressed_color": &"font_pressed_color",
	&"icon_hover_pressed_color": &"font_hover_pressed_color",
	&"icon_focus_color": &"font_focus_color",
	&"icon_disabled_color": &"font_disabled_color",
}

const BOSS_GUIDANCE := {
	"charge": "从冲锋路线侧面让开。后段躲过第二次冲锋，就有更长的反击时间。",
	"stones": "走出落石圆圈，近处留意拍击。后段遇到成对落石，可穿过先落地的一侧。",
	"bite": "从气泡标出的扑咬路线侧方撤出，近处留意尾扫。后段沿干路避开涨水。",
	"eruption": "先离开依次发亮的裂隙，再横移躲过冲锋。用已经熄灭的裂隙换位。",
}


static func panel(color: Color, border: Color, padding: float = 16.0) -> PanelContainer:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, padding)
	var result := PanelContainer.new()
	result.add_theme_stylebox_override(&"panel", style)
	return result


static func column(parent: Node, gap: int = 10) -> VBoxContainer:
	var result := VBoxContainer.new()
	result.add_theme_constant_override(&"separation", gap)
	parent.add_child(result)
	return result


static func label(parent: Node, caption: String, font_size: int = 16, color: Color = Color("342319")) -> Label:
	var result := Label.new()
	result.text = caption
	result.add_theme_font_size_override(&"font_size", font_size)
	result.add_theme_color_override(&"font_color", color)
	parent.add_child(result)
	return result


static func button(parent: Node, caption: String, action: Callable, primary: bool = false) -> Button:
	var result := Button.new()
	result.text = caption
	result.custom_minimum_size.y = 38.0
	if primary:
		result.theme_type_variation = &"PrimaryButton"
	result.pressed.connect(action)
	parent.add_child(result)
	return result


static func icon(id: StringName) -> Texture2D:
	return Icons.texture(id)


static func set_button_icon(button: Button, id: StringName) -> void:
	button.icon = icon(id)
	if button.icon == null:
		return
	button.expand_icon = false
	button.add_theme_constant_override(&"icon_max_width", 18)
	button.add_theme_constant_override(&"h_separation", maxi(8, button.get_theme_constant(&"h_separation")))
	_sync_icon_tints(button)


static func style_button(button: Button, kind: StringName = &"standard") -> void:
	var surfaces: Array = BUTTON_SURFACES.get(kind, BUTTON_SURFACES[&"standard"])
	var text_color := CHARCOAL if kind == &"primary" else BONE
	var edge := DANGER if kind == &"danger" else EDGE
	for index in range(BUTTON_STATES.size()):
		var selected := kind == &"selection" and index >= 2
		var border := COPPER if selected or (index > 0 and kind != &"danger") else edge
		button.add_theme_stylebox_override(BUTTON_STATES[index], _button_box(surfaces[index], border, 2 if selected else 1))
	for color_name in ICON_TINTS.values():
		button.add_theme_color_override(color_name, text_color)
	button.add_theme_stylebox_override(&"disabled", _button_box(CHARCOAL, Color("594639")))
	button.add_theme_color_override(&"font_disabled_color", Color("a89480"))
	var focus := _button_box(Color.TRANSPARENT, FOCUS, 2)
	focus.draw_center = false
	focus.set_expand_margin_all(2.0)
	button.add_theme_stylebox_override(&"focus", focus)
	if button.icon != null:
		_sync_icon_tints(button)


static func _button_box(fill: Color, border: Color, border_width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(5)
	style.set_content_margin(SIDE_LEFT, 10.0)
	style.set_content_margin(SIDE_RIGHT, 10.0)
	style.set_content_margin(SIDE_TOP, 6.0)
	style.set_content_margin(SIDE_BOTTOM, 6.0)
	return style


static func _sync_icon_tints(button: Button) -> void:
	for icon_color in ICON_TINTS:
		button.add_theme_color_override(icon_color, button.get_theme_color(ICON_TINTS[icon_color]))


static func confirmation_dialog() -> ConfirmationDialog:
	var dialog := ConfirmationDialog.new()
	dialog.focus_exited.connect(_restore_confirmation_focus.bind(weakref(dialog)), CONNECT_DEFERRED)
	return dialog


static func _restore_confirmation_focus(reference: WeakRef) -> void:
	var dialog := reference.get_ref() as ConfirmationDialog
	# An outside click can leave an embedded modal visible while its parent takes focus.
	if not is_instance_valid(dialog) or not dialog.is_inside_tree() or not dialog.visible or not dialog.is_embedded():
		return
	if dialog.get_parent().get_window().has_focus():
		dialog.grab_focus()


static func scroll_vertical_input(event: InputEvent, scroll: ScrollContainer) -> void:
	var direction := 0
	if event.is_action_pressed(&"ui_down", true):
		direction = 1
	elif event.is_action_pressed(&"ui_up", true):
		direction = -1
	if direction == 0:
		return
	var scrollbar := scroll.get_v_scroll_bar()
	var old_position := scroll.scroll_vertical
	var position := clampi(old_position + direction * 64, 0, maxi(0, ceili(scrollbar.max_value - scrollbar.page)))
	if old_position != position:
		scroll.scroll_vertical = position
		scroll.accept_event()


static func clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
