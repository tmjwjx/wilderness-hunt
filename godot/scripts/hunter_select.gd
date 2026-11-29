extends ColorRect

const Catalog = preload("res://scripts/hunt_catalog.gd")
const HuntProgress = preload("res://scripts/hunt_progress.gd")
const Ui = preload("res://scripts/hunt_ui.gd")
const HunterPreview = preload("res://scripts/hunter_preview.gd")
const GroundPreview = preload("res://scripts/ground_preview.gd")
const LIGHT := Color("f4e4cc")
const MUTED := Color("d7bda1")
const GOLD := Color("df9c59")
const EDGE := Color("674c3c")
const REGION_ACCENTS := [Color("d09154"), Color("87936a"), Color("6b9b91"), Color("dc7950")]
const ROSTER_COLUMNS := 3
const TILE_INSET := 4.0
const TILE_CAPTION_HEIGHT := 46.0
const TERRAIN_TACTICS := {
	"dust": "从第 2 波起借石脊缺口聚兽。看到浮尘时，绕开沙带保留视野。",
	"roots": "留意林缘抖动的枝叶，提前换道。借树根拐角拉开距离。",
	"mud": "沿干路走位，隔着浅泥还击。水面预警出现时，提早撤开。",
	"fissure": "裂隙发亮就先离开，等熄灭再穿过。追击时也留一条退路。",
}
const HUNTER_TRADEOFFS := {
	"distance_sling": "拉开距离才有额外伤害，贴身时按投索的基础伤害结算。",
	"extra_pierce": "穿刺沿直线生效，需要把兽群引成一列。",
	"bramble_slow": "基础伤害降低 10%。",
	"moving_shot": "要维持出手加成，需要持续走位并调整方向。",
	"cleave_guard": "移速较低，靠近兽群边缘用石斧击倒小兽，遇到厚甲时可用骨矛破甲。",
	"gap_sweep": "树根只出现在密林，适合在林间转角作战。",
	"retreat_darts": "额外穿透要求背离当前目标移动。",
	"mud_stride": "提速要先经过湿泥，优势集中在泥沼。",
	"heal_guard": "减伤需要先花材料使用营地补给。",
	"hammer_shove": "起手岩槌挥击间隔较长，快兽容易在空档逼近。",
	"hazard_burst": "增伤依赖地形危险，起步生命较低。",
	"varied_kit": "同一武器家族只计一次，需要给不同家族留出武器槽。",
}

signal hunt_selected(hunter: int, region: int, difficulty: int)
signal cancel_requested

var selected_hunter := 0
var selected_region := 0
var selected_difficulty := 0
var _progress: HuntProgress
var _choices: Array[Button] = []
var _regions: Array[Button] = []
var _difficulties: Array[Button] = []
var _tile_models: Array[HunterPreview] = []
var _tile_names: Array[Label] = []
var _tile_locks: Array[TextureRect] = []
var _region_preview: GroundPreview
var _hunter_preview: HunterPreview
var _boss_name: Label
var _region_detail: Label
var _hunter_name: Label
var _starting_weapon: TextureRect
var _hunter_detail: Label
var _difficulty_detail: Label
var _requirements: Label
var _back: Button
var _start: Button


func _ready() -> void:
	color = Color("211814")
	var margins := MarginContainer.new()
	add_child(margins)
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margins.add_theme_constant_override("margin_" + side, 38)
	for side in ["top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 24)
	var layout := Ui.column(margins, 12)
	Ui.label(layout, "狩猎筹备", 38, LIGHT)

	var body := HBoxContainer.new()
	body.add_theme_constant_override(&"separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(body)
	_build_grounds(body)
	_build_gallery(body)
	_build_profile(body)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override(&"separation", 14)
	layout.add_child(footer)
	_back = Ui.button(footer, "返回营地", func(): cancel_requested.emit())
	Ui.set_button_icon(_back, &"back")
	_requirements = Ui.label(footer, "", 16, MUTED)
	_requirements.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_requirements.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_requirements.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_requirements.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_start = Ui.button(footer, "出发狩猎", _start_hunt, true)
	_start.custom_minimum_size = Vector2(168, 43)
	Ui.set_button_icon(_start, &"play")


func _build_grounds(parent: HBoxContainer) -> void:
	var panel := Ui.panel(Color("30241c"), EDGE, 13)
	panel.custom_minimum_size.x = 336.0
	parent.add_child(panel)
	var column := Ui.column(panel, 6)
	Ui.label(column, "猎场", 23, LIGHT)
	_region_preview = GroundPreview.new()
	_region_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_region_preview.custom_minimum_size.y = 126.0
	column.add_child(_region_preview)
	var region_list := Ui.column(column, 4)
	for index in range(Catalog.REGIONS.size()):
		var button := Ui.button(region_list, "", _select_region.bind(index))
		button.custom_minimum_size.y = 31
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		Ui.set_button_icon(button, StringName(Catalog.REGIONS[index]["id"]))
		_regions.append(button)
	_boss_name = Ui.label(column, "", 16, GOLD)
	_region_detail = _details(column)
	Ui.label(column, "难度", 20, LIGHT)
	var difficulties := HBoxContainer.new()
	difficulties.add_theme_constant_override(&"separation", 4)
	column.add_child(difficulties)
	for index in range(HuntProgress.DIFFICULTIES.size()):
		var button := Ui.button(difficulties, "", _select_difficulty.bind(index))
		button.add_theme_font_size_override(&"font_size", 13)
		button.custom_minimum_size.y = 32
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		_difficulties.append(button)
	_difficulty_detail = _details(column)


func _build_gallery(parent: HBoxContainer) -> void:
	var panel := Ui.panel(Color("291f19"), EDGE, 12)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var column := Ui.column(panel, 8)
	Ui.label(column, "猎人名册", 23, LIGHT)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = ROSTER_COLUMNS
	grid.add_theme_constant_override(&"h_separation", 7)
	grid.add_theme_constant_override(&"v_separation", 7)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for index in range(Catalog.HUNTERS.size()):
		_add_hunter_tile(grid, index)
	for index in range(_choices.size()):
		var button := _choices[index]
		if index >= ROSTER_COLUMNS:
			button.focus_neighbor_top = button.get_path_to(_choices[index - ROSTER_COLUMNS])
		if index + ROSTER_COLUMNS < _choices.size():
			button.focus_neighbor_bottom = button.get_path_to(_choices[index + ROSTER_COLUMNS])


func _add_hunter_tile(grid: GridContainer, index: int) -> void:
	var button := Ui.button(grid, "", _select_hunter.bind(index))
	button.custom_minimum_size = Vector2(92, 111)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.toggle_mode = true
	button.add_theme_stylebox_override(&"normal", _tile_style(Color("5e4737"), Color("251a13"), 1))
	button.add_theme_stylebox_override(&"hover", _tile_style(Color("b47e51"), Color("382619"), 2))
	button.add_theme_stylebox_override(&"pressed", _tile_style(GOLD, Color("543821"), 3))
	var focus := _tile_style(Color("ffe0a4"), Color.TRANSPARENT, 2)
	focus.draw_center = false
	button.add_theme_stylebox_override(&"focus", focus)
	_choices.append(button)

	var portrait := HunterPreview.new()
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(portrait)
	portrait.present_hunter(index)
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait.offset_left = TILE_INSET
	portrait.offset_top = TILE_INSET
	portrait.offset_right = -TILE_INSET
	portrait.offset_bottom = -TILE_CAPTION_HEIGHT - TILE_INSET
	_tile_models.append(portrait)

	var caption := ColorRect.new()
	caption.color = Color("211814fa")
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_left = TILE_INSET
	caption.offset_top = -TILE_CAPTION_HEIGHT - TILE_INSET
	caption.offset_right = -TILE_INSET
	caption.offset_bottom = -TILE_INSET
	var title := Ui.label(caption, "", 14, LIGHT)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_constant_override(&"line_spacing", 0)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.offset_left = 3
	title.offset_top = 2
	title.offset_right = -3
	title.offset_bottom = -2
	_tile_names.append(title)

	var locked := _icon(&"lock")
	locked.self_modulate = Color("ffe0a4")
	portrait.add_child(locked)
	locked.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	locked.offset_left = -32
	locked.offset_top = 4
	locked.offset_right = -5
	locked.offset_bottom = 31
	_tile_locks.append(locked)


func _build_profile(parent: HBoxContainer) -> void:
	var panel := Ui.panel(Color("30241c"), EDGE, 14)
	panel.custom_minimum_size.x = 386
	parent.add_child(panel)
	var column := Ui.column(panel, 8)
	_hunter_preview = HunterPreview.new()
	_hunter_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hunter_preview.custom_minimum_size.y = 180
	_hunter_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_hunter_preview)
	var preview_caption := Ui.label(_hunter_preview, "起手武器演示", 14, Color("2b1d15"))
	preview_caption.position = Vector2(13, 10)
	preview_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hunter_heading := HBoxContainer.new()
	hunter_heading.add_theme_constant_override(&"separation", 8)
	column.add_child(hunter_heading)
	_starting_weapon = _icon(&"weapon")
	hunter_heading.add_child(_starting_weapon)
	_hunter_name = Ui.label(hunter_heading, "", 24, LIGHT)
	_hunter_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hunter_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
	_hunter_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hunter_detail = _details(column)
	_hunter_detail.add_theme_font_size_override(&"font_size", 16)
	_hunter_detail.add_theme_constant_override(&"line_spacing", 4)


func _icon(id: StringName) -> TextureRect:
	var symbol := TextureRect.new()
	symbol.texture = Ui.icon(id)
	symbol.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	symbol.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	symbol.custom_minimum_size = Vector2(22, 22)
	symbol.self_modulate = GOLD
	symbol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return symbol


func _details(parent: Node) -> Label:
	var result := Ui.label(parent, "", 15, MUTED)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return result


func _tile_style(border: Color, fill: Color, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(4)
	return style


func present(profile: HuntProgress, focus_hunter := false) -> void:
	_progress = profile
	if not _progress.hunter_available(selected_hunter):
		selected_hunter = 0
	if not _progress.difficulty_available(selected_region, selected_difficulty):
		selected_difficulty = 0
	_sync()
	show()
	if focus_hunter:
		_choices[selected_hunter].grab_focus()
	else:
		_regions[selected_region].grab_focus()


func _select_hunter(index: int) -> void:
	selected_hunter = index
	_sync()


func _select_region(index: int) -> void:
	if selected_region != index:
		selected_region = index
		selected_difficulty = 0
	_sync()


func _select_difficulty(index: int) -> void:
	selected_difficulty = index
	_sync()


func _sync() -> void:
	var region: Dictionary = Catalog.REGIONS[selected_region]
	var hunter: Dictionary = Catalog.HUNTERS[selected_hunter]
	var weapon: Dictionary = Catalog.WEAPONS[hunter["weapon"]]
	var hunter_ready := _progress.hunter_available(selected_hunter)
	var difficulty_ready := _progress.difficulty_available(selected_region, selected_difficulty)
	_start.disabled = not (hunter_ready and difficulty_ready)
	_start.focus_mode = Control.FOCUS_NONE if _start.disabled else Control.FOCUS_ALL
	for index in range(_regions.size()):
		var button := _regions[index]
		button.text = tr(String(Catalog.REGIONS[index]["name"]))
		button.set_pressed_no_signal(index == selected_region)
		button.focus_neighbor_right = button.get_path_to(_choices[selected_hunter])
	for index in range(_difficulties.size()):
		var button := _difficulties[index]
		var available := _progress.difficulty_available(selected_region, index)
		button.text = tr(HuntProgress.DIFFICULTIES[index])
		button.accessibility_name = button.text if available else button.text + tr(" · 锁定")
		var icon := &"difficulty" if available else &"lock"
		if _progress.has_cleared(selected_region, index):
			icon = &"trophy"
		Ui.set_button_icon(button, icon)
		button.set_pressed_no_signal(index == selected_difficulty)
		button.tooltip_text = tr(_progress.difficulty_hint(selected_region, index)) if not available else ""
	for index in range(_choices.size()):
		var button := _choices[index]
		var available := _progress.hunter_available(index)
		var name_text := tr(String(Catalog.HUNTERS[index]["name"]))
		var tint := Color.WHITE if available or index == selected_hunter else Color("b2a094")
		_tile_names[index].text = name_text
		_tile_names[index].modulate = tint
		_tile_locks[index].visible = not available
		_tile_models[index].modulate = tint
		button.accessibility_name = name_text if available else name_text + tr(" · 锁定")
		button.tooltip_text = name_text if available else tr(_progress.hunter_hint(index))
		button.set_pressed_no_signal(index == selected_hunter)
		if index % ROSTER_COLUMNS == 0:
			button.focus_neighbor_left = button.get_path_to(_regions[selected_region])
		if index % ROSTER_COLUMNS == ROSTER_COLUMNS - 1:
			button.focus_neighbor_right = button.get_path_to(button if _start.disabled else _start)
		if index + ROSTER_COLUMNS >= _choices.size():
			button.focus_neighbor_bottom = button.get_path_to(_back if _start.disabled else _start)
	_back.focus_neighbor_top = _back.get_path_to(_choices[selected_hunter])
	_start.focus_neighbor_top = _start.get_path_to(_choices[selected_hunter])

	var boss := Catalog.enemy(int(region["boss"]))
	_region_preview.show_ground(selected_region)
	_boss_name.add_theme_color_override(&"font_color", REGION_ACCENTS[selected_region])
	_boss_name.text = tr("首领 · %s") % tr(String(boss["name"]))
	_region_detail.text = tr(TERRAIN_TACTICS[region.terrain])
	if difficulty_ready:
		_difficulty_detail.text = tr([
			"逐步熟悉地形和兽群行动。", "精英更早进场，兽群从更多方向逼近。", "地形压力与精英混合出现，考验出手和走位。",
		][selected_difficulty])
		if _progress.has_cleared(selected_region, selected_difficulty):
			_difficulty_detail.text += tr(" 已通关。")
	else:
		_difficulty_detail.text = tr(_progress.difficulty_hint(selected_region, selected_difficulty))
	_hunter_preview.present_hunter(selected_hunter, true)
	_hunter_name.text = tr(String(hunter["name"]))
	_starting_weapon.texture = Ui.icon(StringName(weapon.get("family", hunter["weapon"])))
	var unlock_condition := _progress.hunter_hint(selected_hunter)
	var opening := PackedStringArray()
	for id in Catalog.opening_weapons(selected_hunter):
		var offer: Dictionary = Catalog.WEAPONS[id]
		opening.append("%s %d" % [tr(String(offer.name)), int(offer.price)])
	_hunter_detail.text = "\n".join([
		tr("起手 %s · 生命 %d · 移速 %d") % [tr(String(weapon["name"])), int(hunter["hp"]), int(hunter["speed"])],
		tr("被动 · %s") % tr(String(hunter["description"])),
		tr("取舍 · %s") % tr(HUNTER_TRADEOFFS[hunter.perk]),
		tr("首营武器（材料） · %s") % " / ".join(opening),
		tr("解锁 · %s") % (tr("开局可选") if unlock_condition.is_empty() else unlock_condition),
	])
	if not hunter_ready:
		_requirements.text = tr(unlock_condition)
	elif not difficulty_ready:
		_requirements.text = tr(_progress.difficulty_hint(selected_region, selected_difficulty))
	else:
		_requirements.text = tr("%s · %s · %d 波") % [
			tr(String(region["name"])), tr(HuntProgress.DIFFICULTIES[selected_difficulty]), region["waves"].size(),
		]


func _start_hunt() -> void:
	if not _start.disabled:
		hunt_selected.emit(selected_hunter, selected_region, selected_difficulty)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel_requested.emit()
