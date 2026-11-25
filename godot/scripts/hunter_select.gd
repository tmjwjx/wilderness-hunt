extends ColorRect

const Catalog = preload("res://scripts/hunt_catalog.gd")
const HuntProgress = preload("res://scripts/hunt_progress.gd")
const Ui = preload("res://scripts/hunt_ui.gd")
const LIGHT := Color("fff0cf")
const PAPER := Color("f1deb8")
const EDGE := Color("9c714e")
const MUTED := Color("76583a")
const ROSTER_COLUMNS := 3
const HUNTER_TRADEOFFS := {
	"distance_sling": "拉开距离才有额外伤害，贴身时按投索的基础伤害结算。",
	"extra_pierce": "穿刺沿直线生效，需要把兽群引成一列。",
	"bramble_slow": "基础伤害降低 10%。",
	"moving_shot": "要维持出手加成，需要持续走位并调整方向。",
	"cleave_guard": "移速较低，需要贴近兽群才能用石斧累积击倒。",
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
var _boss_name: Label
var _region_detail: Label
var _hunter_name: Label
var _hunter_detail: Label
var _difficulty_detail: Label
var _requirements: Label
var _start: Button


func _ready() -> void:
	color = Color("2a1b14f9")
	var margins := MarginContainer.new()
	add_child(margins)
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margins.add_theme_constant_override("margin_" + side, 52)
	for side in ["top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 32)
	var layout := Ui.column(margins, 12)
	Ui.label(layout, "狩猎筹备", 40, LIGHT)
	Ui.label(layout, "选择猎场、难度和出战猎人", 17, Color("e7bc85"))

	var body := HBoxContainer.new()
	body.add_theme_constant_override(&"separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(body)
	var region_card := Ui.panel(PAPER, EDGE)
	region_card.custom_minimum_size.x = 330.0
	body.add_child(region_card)
	var region_column := Ui.column(region_card, 6)
	Ui.label(region_column, "猎场", 23)
	for index in range(Catalog.REGIONS.size()):
		var button := Ui.button(region_column, String(Catalog.REGIONS[index]["name"]), _select_region.bind(index))
		button.toggle_mode = true
		_regions.append(button)
	var region_brief := Ui.column(region_column, 4)
	_boss_name = Ui.label(region_brief, "", 17)
	_region_detail = _details(region_brief)
	Ui.label(region_column, "难度", 23)
	var difficulty_row := HBoxContainer.new()
	difficulty_row.add_theme_constant_override(&"separation", 6)
	region_column.add_child(difficulty_row)
	for index in range(HuntProgress.DIFFICULTIES.size()):
		var button := Ui.button(difficulty_row, HuntProgress.DIFFICULTIES[index], _select_difficulty.bind(index))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		_difficulties.append(button)
	_difficulty_detail = _details(region_column)
	_difficulty_detail.custom_minimum_size.y = 60.0

	var roster_card := Ui.panel(PAPER, EDGE)
	roster_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(roster_card)
	var roster := Ui.column(roster_card, 9)
	Ui.label(roster, "猎人名册", 23)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = ROSTER_COLUMNS
	grid.add_theme_constant_override(&"h_separation", 8)
	grid.add_theme_constant_override(&"v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for index in range(Catalog.HUNTERS.size()):
		var hunter: Dictionary = Catalog.HUNTERS[index]
		var button := Ui.button(grid, String(hunter["name"]), _select_hunter.bind(index))
		button.custom_minimum_size.y = 48.0
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		_choices.append(button)
	for index in range(_choices.size()):
		var button := _choices[index]
		if index >= ROSTER_COLUMNS:
			button.focus_neighbor_top = button.get_path_to(_choices[index - ROSTER_COLUMNS])
		if index + ROSTER_COLUMNS < _choices.size():
			button.focus_neighbor_bottom = button.get_path_to(_choices[index + ROSTER_COLUMNS])
	var profile := Ui.column(roster, 4)
	_hunter_name = Ui.label(profile, "", 20)
	_hunter_detail = _details(profile)
	_hunter_detail.custom_minimum_size.y = 132.0

	_requirements = Ui.label(layout, "", 16, Color("ffd5ab"))
	_requirements.custom_minimum_size.y = 31.0
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override(&"separation", 10)
	layout.add_child(footer)
	Ui.button(footer, "返回营地", func(): cancel_requested.emit())
	var stretch := Control.new()
	stretch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(stretch)
	_start = Ui.button(footer, "出发狩猎", _start_hunt, true)
	_start.custom_minimum_size.x = 166.0


func present(profile: HuntProgress) -> void:
	_progress = profile
	if not _progress.hunter_available(selected_hunter):
		selected_hunter = 0
	if not _progress.region_available(selected_region):
		selected_region = 0
	if not _progress.difficulty_available(selected_region, selected_difficulty):
		selected_difficulty = 0
	_sync()
	show()
	_regions[selected_region].grab_focus()


func _details(parent: Node) -> Label:
	var details := Ui.label(parent, "", 15, MUTED)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return details


func _select_hunter(index: int) -> void:
	selected_hunter = index
	_sync()


func _select_region(index: int) -> void:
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
	for index in range(_regions.size()):
		var available := _progress.region_available(index)
		_regions[index].text = tr(String(Catalog.REGIONS[index]["name"]))
		if not available:
			_regions[index].text += tr(" · 未开放")
		_regions[index].set_pressed_no_signal(index == selected_region)
		_regions[index].tooltip_text = tr(_progress.region_hint(index)) if not available else ""
	for index in range(_difficulties.size()):
		var available := _progress.difficulty_available(selected_region, index)
		_difficulties[index].text = tr(HuntProgress.DIFFICULTIES[index])
		if not available:
			_difficulties[index].text += tr(" · 锁定")
		_difficulties[index].set_pressed_no_signal(index == selected_difficulty)
		_difficulties[index].tooltip_text = tr(_progress.difficulty_hint(selected_region, index)) if not available else ""
	for index in range(_choices.size()):
		var available := _progress.hunter_available(index)
		_choices[index].text = tr(String(Catalog.HUNTERS[index]["name"]))
		if not available:
			_choices[index].text += tr(" · 锁定")
		_choices[index].set_pressed_no_signal(index == selected_hunter)
		_choices[index].tooltip_text = tr(_progress.hunter_hint(index)) if not available else ""

	var region_ready := _progress.region_available(selected_region)
	var hunter_ready := _progress.hunter_available(selected_hunter)
	var difficulty_ready := _progress.difficulty_available(selected_region, selected_difficulty)
	var boss := Catalog.enemy(int(region["boss"]))
	_boss_name.text = tr("首领 · %s") % tr(String(boss["name"]))
	_region_detail.text = tr(String(region["description"]))
	if difficulty_ready:
		_difficulty_detail.text = tr([
			"逐步熟悉地形和兽群行动。", "精英更早进场，兽群从更多方向逼近。", "地形压力与精英混合出现，考验出手和走位。",
		][selected_difficulty])
		if _progress.has_cleared(selected_region, selected_difficulty):
			_difficulty_detail.text += tr(" 已通关。")
	else:
		_difficulty_detail.text = tr(_progress.difficulty_hint(selected_region, selected_difficulty))
	_hunter_name.text = tr(String(hunter["name"]))
	var unlock_condition := _progress.hunter_hint(selected_hunter)
	_hunter_detail.text = "\n".join([
		tr("起手 %s · 生命 %d · 移速 %d") % [tr(String(weapon["name"])), int(hunter["hp"]), int(hunter["speed"])],
		tr("被动 · %s") % tr(String(hunter["description"])),
		tr("取舍 · %s") % tr(HUNTER_TRADEOFFS[hunter.perk]),
		tr("解锁 · %s") % (tr("开局可选") if unlock_condition.is_empty() else unlock_condition),
	])
	_start.disabled = not (region_ready and hunter_ready and difficulty_ready)
	if not region_ready:
		_requirements.text = tr(_progress.region_hint(selected_region))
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
