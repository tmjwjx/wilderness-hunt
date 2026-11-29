extends RefCounted

const SHEET_PATH := "res://assets/weapon-variants.png"
const FRAME := Vector2i(78, 34)
const SCALE := 2
const COLUMNS := 3
const VARIANTS := [
	&"sling_pair", &"sling_sharp", &"sling_ember",
	&"axe_wide", &"axe_fast", &"axe_twin",
	&"spear_reed", &"spear_fast", &"spear_heavy",
	&"dart_return", &"dart_cluster", &"dart_feather",
	&"bramble_root", &"bramble_berry", &"bramble_pod",
	&"hammer_shove", &"hammer_flat", &"hammer_ripple",
]

static var _sheet: Texture2D


static func frame(id: StringName) -> Rect2i:
	var index := VARIANTS.find(id)
	if index < 0:
		return Rect2i()
	@warning_ignore("integer_division")
	var tile := Vector2i(index % COLUMNS, index / COLUMNS)
	return Rect2i(tile * FRAME * SCALE, FRAME * SCALE)


static func paint(canvas: CanvasItem, id: StringName, offset := Vector2.ZERO) -> bool:
	var source := frame(id)
	if not source.has_area():
		return false
	if _sheet == null:
		_sheet = load(SHEET_PATH) as Texture2D
	if _sheet == null:
		return false
	var size := Vector2(FRAME)
	canvas.draw_texture_rect_region(_sheet, Rect2(offset - size * 0.5, size), Rect2(source))
	return true
