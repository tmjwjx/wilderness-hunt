extends VBoxContainer

signal back_requested

const Catalog = preload("res://scripts/hunt_catalog.gd")
const Progress = preload("res://scripts/hunt_progress.gd")
const Ui = preload("res://scripts/hunt_ui.gd")
const PAPER := Color("fff0cf")
const GOLD := Color("e9bc83")
const UNSEEN := Color("b29b84")
const BEAST_NOTES := {
	"chase": "持续追赶。留出转身和拉开距离的空间。",
	"dash": "蓄力后沿直线突进。看到预警时向侧面移动。",
	"elite_dash": "蓄力后直线猛冲。躲过冲锋后可趁硬直反击。",
	"armor": "甲壳厚实。重击更容易打穿，避开精英的正面横扫。",
	"leap": "预告落点后扑来。横向离开落点标记。",
	"elite_leap": "从远处扑向标记位置。扑空后可趁硬直反击。",
	"throw": "将抛射物砸向预告区域。离开地面标记。",
	"elite_throw": "蓄力投掷大范围抛射物。离开预警圈后再靠近。",
	"charge": "直线冲锋与扇形横扫交替出现。体力过半后留意连击。",
	"stones": "远处砸石，近处横扫。离开落石圈，再等它露出破绽。",
	"bite": "扑向预告落点，近身时会大范围撕咬。离开标记和扇形范围。",
	"eruption": "冲锋与喷发交替出现。留出同时避开首领和裂隙的路线。",
}
const TIER_NAMES := {"normal": "普通野兽", "elite": "精英野兽", "boss": "猎场首领"}

var _progress: Progress
var _tabs: Array[Button] = []
var _summary: Label
var _list: ItemList
var _name: Label
var _details: Label


func _ready() -> void:
	add_theme_constant_override(&"separation", 12)
	Ui.label(self, "狩猎图鉴", 48, PAPER)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override(&"separation", 8)
	add_child(tabs)
	for caption in ["野兽", "武器", "个人记录"]:
		var tab := Ui.button(tabs, caption, _show_tab.bind(_tabs.size()))
		tab.toggle_mode = true
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tabs.append(tab)
	_summary = Ui.label(self, "", 17, GOLD)

	var body := HBoxContainer.new()
	body.add_theme_constant_override(&"separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)
	var list_frame := Ui.panel(Color("292018f5"), Color("835a3d"), 7)
	list_frame.custom_minimum_size.x = 288
	body.add_child(list_frame)
	_list = ItemList.new()
	_list.add_theme_constant_override(&"v_separation", 10)
	_list.add_theme_color_override(&"font_color", PAPER)
	_list.add_theme_color_override(&"font_selected_color", PAPER)
	_list.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	_list.add_theme_stylebox_override(&"selected", get_theme_stylebox(&"pressed", &"Button"))
	_list.add_theme_stylebox_override(&"selected_focus", get_theme_stylebox(&"pressed", &"Button"))
	_list.item_selected.connect(_show_entry)
	list_frame.add_child(_list)
	var details_frame := Ui.panel(Color("2e221af5"), Color("835a3d"), 20)
	details_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(details_frame)
	var details := Ui.column(details_frame, 12)
	_name = Ui.label(details, "", 25, PAPER)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details = Ui.label(details, "", 17, GOLD)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var back := Ui.button(self, "返回主页", func(): back_requested.emit())
	back.custom_minimum_size.x = 165
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.focus_neighbor_top = back.get_path_to(_list)
	_list.focus_neighbor_bottom = _list.get_path_to(back)
	for tab in _tabs:
		tab.focus_neighbor_bottom = tab.get_path_to(_list)


func present(progress: Progress) -> void:
	_progress = progress
	show()
	_show_tab(0)
	_tabs[0].grab_focus()


func _show_tab(page: int) -> void:
	for index in range(_tabs.size()):
		_tabs[index].set_pressed_no_signal(index == page)
	_list.focus_neighbor_top = _list.get_path_to(_tabs[page])
	_list.clear()
	match page:
		0: _list_beasts()
		1: _list_weapons()
		2: _list_records()
	_list.select(0)
	_show_entry(0)
	_list.ensure_current_is_visible()


func _list_beasts() -> void:
	var discovered := 0
	for index in range(Catalog.enemy_count()):
		var beast := Catalog.enemy(index)
		if _progress.has_beast(String(beast.id)):
			discovered += 1
			var note_key := String(beast.get("boss_pattern", beast.behavior))
			var details := "%s\n\n%s" % [tr(TIER_NAMES[beast.tier]), tr(BEAST_NOTES[note_key])]
			_add_entry(tr(String(beast.name)), details)
	if discovered == 0:
		_add_entry(tr("尚未遇见野兽"), tr("遇见野兽后，可在这里查看它们的攻击方式。"), false)
	_summary.text = tr("已遇见野兽 %d/%d") % [discovered, Catalog.enemy_count()]


func _list_weapons() -> void:
	var discovered := 0
	for id: String in Catalog.WEAPONS:
		var weapon: Dictionary = Catalog.WEAPONS[id]
		if _progress.has_weapon(id):
			discovered += 1
			var stats := tr("基础伤害 %d  ·  间隔 %.2f 秒  ·  射程 %d") % [weapon.damage, weapon.interval, weapon.range]
			_add_entry(tr(String(weapon.name)), "%s\n\n%s" % [tr(String(weapon.description)), stats])
	if discovered == 0:
		_add_entry(tr("尚未发现武器"), tr("在营地见到或装备武器后，可在这里查看其基础属性。"), false)
	_summary.text = tr("已发现武器 %d/%d") % [discovered, Catalog.WEAPONS.size()]


func _list_records() -> void:
	_summary.text = tr("%d 局狩猎 · %d 次通关 · %d/%d 位猎人") % [
		_progress.run_count, _progress.clear_count, _progress.unlocked_hunter_count(), Catalog.HUNTERS.size(),
	]
	for index in range(Catalog.REGIONS.size()):
		var region: Dictionary = Catalog.REGIONS[index]
		var lines := PackedStringArray()
		for difficulty in range(Progress.DIFFICULTIES.size()):
			var wave := _progress.best_wave(index, difficulty)
			var outcome := _outcome(wave, _progress.has_cleared(index, difficulty))
			lines.append(tr("%s · %s") % [tr(Progress.DIFFICULTIES[difficulty]), outcome])
		_add_entry(tr(String(region.name)), "\n\n".join(lines))
	var history := _progress.recent_hunts()
	for index in range(history.size()):
		var entry := history[index]
		var region := _find_name(Catalog.REGIONS, String(entry.region))
		var hunter := _find_name(Catalog.HUNTERS, String(entry.hunter))
		var difficulty := tr(Progress.DIFFICULTIES[entry.difficulty])
		var result := _outcome(int(entry.wave), bool(entry.won))
		var title := tr("最近第 %d 局 · %s") % [index + 1, region]
		var detail := "%s\n%s\n\n%s\n%s" % [
			difficulty, hunter, result, tr("击倒 %d 只野兽") % int(entry.kills),
		]
		_add_entry(title, detail)


func _outcome(wave: int, won: bool) -> String:
	if won:
		return tr("第 %d 波 · 通关") % wave
	if wave > 0:
		return tr("止步第 %d 波") % wave
	return tr("暂无完成的狩猎")


func _find_name(entries: Array, id: String) -> String:
	for entry in entries:
		if entry.id == id:
			return tr(String(entry.name))
	return ""


func _add_entry(title: String, details: String, seen := true) -> void:
	var index := _list.add_item(title)
	if not seen:
		_list.set_item_custom_fg_color(index, UNSEEN)
	_list.set_item_metadata(index, details)


func _show_entry(index: int) -> void:
	if index < 0 or index >= _list.item_count:
		return
	_name.text = _list.get_item_text(index)
	_details.text = String(_list.get_item_metadata(index))
