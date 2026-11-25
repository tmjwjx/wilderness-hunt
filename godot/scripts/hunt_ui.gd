extends RefCounted

const BOSS_GUIDANCE := {
	"charge": "看见冲锋箭头就向侧面走，近身留意扇形横扫。",
	"stones": "看到落石圆圈就走出边缘，近身留意扇形横扫。",
	"bite": "离开标记的扑咬落点，近身留意扇形撕咬。",
	"eruption": "先离开喷发圆圈，再横向躲开冲锋箭头。",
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


static func clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
