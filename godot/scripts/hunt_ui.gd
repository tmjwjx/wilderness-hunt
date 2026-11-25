extends RefCounted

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


static func confirmation_dialog() -> ConfirmationDialog:
	var dialog := ConfirmationDialog.new()
	dialog.focus_exited.connect(_restore_confirmation_focus.bind(dialog), CONNECT_DEFERRED)
	return dialog


static func _restore_confirmation_focus(dialog: ConfirmationDialog) -> void:
	# An outside click can leave an embedded modal visible while its parent takes focus.
	if not is_instance_valid(dialog) or not dialog.is_inside_tree() or not dialog.visible or not dialog.is_embedded():
		return
	if dialog.get_parent().get_window().has_focus():
		dialog.grab_focus()


static func clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
