extends VBoxContainer

signal back_requested

const Catalog = preload("res://scripts/hunt_catalog.gd")
const Combat = preload("res://scripts/combat.gd")
const Progress = preload("res://scripts/hunt_progress.gd")
const Readout = preload("res://scripts/weapon_readout.gd")
const Ui = preload("res://scripts/hunt_ui.gd")
const PAPER := Color("f4e4cc")
const GOLD := Color("df9c59")
const UNSEEN := Color("b69c89")
const MUTED := Color("d7bda1")
const BEAST_NOTES := {
	"chase": "持续追赶。留出转身和拉开距离的空间。",
	"dash": "蓄力后沿直线突进。看到预警时向侧面移动。",
	"elite_dash": "蓄力后直线猛冲。躲过冲锋后可趁硬直反击。",
	"armor": "甲壳厚实。重击更容易打穿，避开精英的正面横扫。",
	"leap": "预告落点后扑来。横向离开落点标记。",
	"elite_leap": "从远处扑向标记位置。扑空后可趁硬直反击。",
	"throw": "将抛射物砸向预告区域。离开地面标记。",
	"elite_throw": "蓄力投掷大范围抛射物。离开预警圈后再靠近。",
}
const TIER_NAMES := {"normal": "普通野兽", "elite": "精英野兽", "boss": "猎场首领"}
const ROUTE_ENTRIES := {"horizontal": "兽群优先从左右入场。", "vertical": "兽群优先从上下入场。"}
const ROUTE_LAYOUTS := {"mirrored": "地形左右对调。", "turned": "地形改变朝向。"}

var _progress: Progress
var _tabs: Array[Button] = []
var _summary: Label
var _list: ItemList
var _details_scroll: ScrollContainer
var _name: Label
var _entry_icon: TextureRect
var _details: Label


func _ready() -> void:
	add_theme_constant_override(&"separation", 12)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override(&"separation", 13)
	add_child(heading)
	heading.add_child(_icon(&"journal", 33))
	Ui.label(heading, "狩猎图鉴", 43, PAPER)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override(&"separation", 8)
	add_child(tabs)
	var captions := ["野兽", "武器", "猎场与记录", "猎人"]
	for index in range(captions.size()):
		var tab := Ui.button(tabs, captions[index], _show_tab.bind(index))
		Ui.set_button_icon(tab, [&"hunt", &"weapon", &"trophy", &"shield"][index])
		tab.toggle_mode = true
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tabs.append(tab)
	_summary = Ui.label(self, "", 17, GOLD)

	var body := HBoxContainer.new()
	body.add_theme_constant_override(&"separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)
	var list_frame := _panel(Color("271d17fa"), 9)
	list_frame.custom_minimum_size.x = 286
	body.add_child(list_frame)
	_list = ItemList.new()
	_list.add_theme_constant_override(&"v_separation", 11)
	_list.add_theme_constant_override(&"icon_margin", 9)
	_list.fixed_icon_size = Vector2i(19, 19)
	_list.add_theme_color_override(&"font_color", PAPER)
	_list.add_theme_color_override(&"font_selected_color", PAPER)
	_list.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	var selected := StyleBoxFlat.new()
	selected.bg_color = Color("503827")
	selected.border_color = GOLD
	selected.border_width_left = 2
	selected.content_margin_left = 8
	selected.content_margin_right = 4
	_list.add_theme_stylebox_override(&"selected", selected)
	_list.add_theme_stylebox_override(&"selected_focus", selected)
	_list.item_selected.connect(_show_entry)
	list_frame.add_child(_list)
	var details_frame := _panel(Color("33261efa"), 22)
	details_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(details_frame)
	_details_scroll = ScrollContainer.new()
	_details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_details_scroll.focus_mode = Control.FOCUS_ALL
	_details_scroll.add_theme_stylebox_override(&"focus", get_theme_stylebox(&"focus", &"Button"))
	_details_scroll.gui_input.connect(_scroll_details)
	details_frame.add_child(_details_scroll)
	var details := Ui.column(_details_scroll, 12)
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var entry_heading := HBoxContainer.new()
	entry_heading.add_theme_constant_override(&"separation", 10)
	details.add_child(entry_heading)
	_entry_icon = _icon(&"journal", 25)
	entry_heading.add_child(_entry_icon)
	_name = Ui.label(entry_heading, "", 25, PAPER)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details = Ui.label(details, "", 17, MUTED)
	_details.add_theme_constant_override(&"line_spacing", 4)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var back := Ui.button(self, "返回主页", func(): back_requested.emit())
	back.custom_minimum_size.x = 165
	Ui.set_button_icon(back, &"back")
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.focus_neighbor_top = back.get_path_to(_list)
	_list.focus_neighbor_bottom = _list.get_path_to(back)
	_list.focus_neighbor_right = _list.get_path_to(_details_scroll)
	_details_scroll.focus_neighbor_bottom = _details_scroll.get_path_to(back)
	_details_scroll.focus_neighbor_left = _details_scroll.get_path_to(_list)
	for tab in _tabs:
		tab.focus_neighbor_bottom = tab.get_path_to(_list)


func _panel(fill: Color, padding: float) -> PanelContainer:
	var result := Ui.panel(fill, Color("755846"), padding)
	var style := result.get_theme_stylebox(&"panel") as StyleBoxFlat
	style.set_border_width_all(0)
	style.border_width_top = 1
	style.set_corner_radius_all(3)
	return result


func _icon(id: StringName, dimension: int) -> TextureRect:
	var symbol := TextureRect.new()
	symbol.texture = Ui.icon(id)
	symbol.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	symbol.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	symbol.custom_minimum_size = Vector2(dimension, dimension)
	symbol.self_modulate = GOLD
	symbol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return symbol


func present(progress: Progress) -> void:
	_progress = progress
	show()
	_show_tab(0)
	_tabs[0].grab_focus()


func _show_tab(page: int) -> void:
	for index in range(_tabs.size()):
		_tabs[index].set_pressed_no_signal(index == page)
	_list.focus_neighbor_top = _list.get_path_to(_tabs[page])
	_details_scroll.focus_neighbor_top = _details_scroll.get_path_to(_tabs[page])
	_list.clear()
	match page:
		0: _list_beasts()
		1: _list_weapons()
		2: _list_records()
		3: _list_hunters()
	_list.select(0)
	_show_entry(0)
	_list.ensure_current_is_visible()


func _list_beasts() -> void:
	var discovered := 0
	for index in range(Catalog.enemy_count()):
		var beast := Catalog.enemy(index)
		if _progress.has_beast(String(beast.id)):
			discovered += 1
			var advice := ""
			if beast.tier == "boss":
				advice = tr(Ui.BOSS_GUIDANCE[beast.boss_pattern])
				advice += "\n\n" + tr("首领生命低于一半时，部分招式会连击。躲过最后一击，再趁它露出弱点反击。")
			elif beast.has("escort_kind"):
				advice = tr("带两只灰鬃兽一起冲锋。横移躲开队伍，趁它们分开时攻击头兽。")
			else:
				advice = tr(beast.get("advice", BEAST_NOTES[beast.behavior]))
			var details := "%s\n\n%s" % [tr(TIER_NAMES[beast.tier]), advice]
			_add_entry(tr(String(beast.name)), details, true, &"trophy" if beast.tier == "boss" else &"hunt")
	if discovered == 0:
		_add_entry(tr("尚未遇见野兽"), tr("遇见野兽后，可在这里查看它们的攻击方式。"), false, &"lock")
	_summary.text = tr("已遇见野兽 %d/%d") % [discovered, Catalog.enemy_count()]


func _list_weapons() -> void:
	var discovered := 0
	for id: String in Catalog.WEAPONS:
		var weapon: Dictionary = Catalog.WEAPONS[id]
		if _progress.has_weapon(id):
			discovered += 1
			var stats := tr("基础伤害 %d  ·  间隔 %.2f 秒  ·  射程 %d") % [weapon.damage, weapon.interval, weapon.range]
			_add_entry(tr(String(weapon.name)), "%s\n\n%s" % [tr(String(weapon.description)), stats], true, StringName(weapon.get("family", id)))
	if discovered == 0:
		_add_entry(tr("尚未发现武器"), tr("在营地见到或装备武器后，可在这里查看其基础属性。"), false, &"lock")
	_summary.text = tr("已发现武器 %d/%d") % [discovered, Catalog.WEAPONS.size()]


func _list_hunters() -> void:
	_summary.text = tr("猎人已开放 %d/%d") % [_progress.unlocked_hunter_count(), Catalog.HUNTERS.size()]
	for index in range(Catalog.HUNTERS.size()):
		var hunter: Dictionary = Catalog.HUNTERS[index]
		var weapon: Dictionary = Catalog.WEAPONS[hunter.weapon]
		var available := _progress.hunter_available(index)
		var requirement := _progress.hunter_hint(index)
		var status := tr("开局可选") if requirement.is_empty() else tr("已解锁") if available else tr("锁定")
		var lines := PackedStringArray([
			status,
			tr("起手 %s · 生命 %d · 移速 %d") % [tr(String(weapon.name)), int(hunter.hp), int(hunter.speed)],
			tr("被动 · %s") % tr(String(hunter.description)),
		])
		if not requirement.is_empty():
			lines.append(tr("解锁 · %s") % requirement)
		if hunter.id == "herbalist" and not available:
			lines.append(tr("泥沼补给进度 · %d/%d（已结算）") % [_progress.marsh_unlock_progress(), Progress.MARSH_RECOVERIES_REQUIRED])
		_add_entry(tr(String(hunter.name)), "\n\n".join(lines), available, &"check" if available else &"lock")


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
			if wave == 0 and not _progress.difficulty_available(index, difficulty):
				outcome = tr("锁定 · %s") % tr(_progress.difficulty_hint(index, difficulty))
			lines.append(tr("%s · %s") % [tr(Progress.DIFFICULTIES[difficulty]), outcome])
		lines.append(_ground_reference(region))
		_add_entry(tr(String(region.name)), "\n\n".join(lines), true, StringName(region.id))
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
		if entry.get("playtest") is Dictionary:
			detail += "\n\n" + _run_details(entry.playtest, String(entry.region), int(entry.wave))
		_add_entry(title, detail, true, &"trophy" if bool(entry.won) else &"route")


func _ground_reference(region: Dictionary) -> String:
	var boss := Catalog.enemy(int(region.boss))
	var sections := PackedStringArray([
		tr(String(region.description)),
		"%s\n%s" % [tr("首领 · %s") % tr(String(boss.name)), tr(Ui.BOSS_GUIDANCE[boss.boss_pattern])],
	])
	var route_waves: Array = region.routes.keys()
	route_waves.sort()
	for wave: int in route_waves:
		sections.append(tr("第 %d 波后分岔 · 影响第 %d–%d 波") % [wave, wave + 1, wave + 2])
		for route: Dictionary in region.routes[wave]:
			sections.append(_route_reference(route))
	return "\n\n".join(sections)


func _route_reference(route: Dictionary) -> String:
	var beast := Catalog.enemy(int(route.bonus_kind))
	var weapon: Dictionary = Catalog.WEAPONS[route.feature_weapon]
	var entry := tr(ROUTE_ENTRIES[route.spawn_axis])
	var layout := tr(ROUTE_LAYOUTS[route.terrain_layout])
	var lines := PackedStringArray([
		tr(String(route.name)),
		tr("更多%s · 营地供货 %s · 每波结算 +%d 材料") % [
			tr(String(beast.name)), tr(String(weapon.name)), int(route.loot_bonus),
		],
		"%s %s" % [entry, layout],
	])
	var cache: Dictionary = route.get("field_cache", {})
	if not cache.is_empty():
		var rewards := PackedStringArray()
		if int(cache.materials) > 0:
			rewards.append(tr("+%d 材料") % int(cache.materials))
		if int(cache.heal) > 0:
			rewards.append(tr("+%d 生命") % int(cache.heal))
		lines.append(tr("两波各有场内补给 · %s · %s") % [tr(String(cache.hint)), " / ".join(rewards)])
	return "\n".join(lines)


func _run_details(stats: Dictionary, region_id: String, completed_waves: int) -> String:
	var clock := tr("战斗 %s · 商店 %s · 选路线 %s") % [
		_clock_text(stats.battle_seconds), _clock_text(stats.shop_seconds), _clock_text(stats.route_seconds),
	]
	if not stats.complete_clock:
		clock += "\n" + tr("计时、路线和购物统计从续玩开始。")
	var shops := tr("营地商店 %d 次 · 无可负担商品 %d 次") % [stats.stock_visits, stats.unaffordable_stocks]
	if stats.stock_visits > 0:
		shops += "\n" + tr("初始货架平均可买 %.1f 件") % (float(stats.affordable_offers) / stats.stock_visits)

	var routes := _route_names(region_id, stats.routes)
	var route_text := tr("路线 · %s") % "  →  ".join(routes) if not routes.is_empty() else tr("无路线记录")
	var weapons := PackedStringArray()
	for weapon in stats.loadout:
		var title := tr(String(Catalog.WEAPONS[weapon.id].name))
		weapons.append(title + (tr(" · %d 级") % weapon.level))
	var loadout := tr("最终武器 · %s") % "  /  ".join(weapons)

	var damage: Dictionary = stats.damage
	var damage_text := tr("已记录受伤 0")
	if not damage.is_empty():
		var kinds := damage.keys()
		kinds.sort_custom(func(left: int, right: int): return damage[left] > damage[right] if damage[left] != damage[right] else left < right)
		var sources := PackedStringArray()
		for kind: int in kinds:
			var title := tr("裂隙喷发") if kind == -1 else tr(String(Catalog.enemy(kind).name))
			sources.append("%s −%d" % [title, damage[kind]])
		damage_text = tr("受伤来源 · %s") % "  /  ".join(sources)
	var report := "%s\n%s\n\n%s\n\n%s\n\n%s" % [clock, shops, route_text, loadout, damage_text]
	var totals: Dictionary = stats.get("weapon_output", {})
	if not totals.is_empty():
		var first_wave := int(stats.get("weapon_output_start_wave", 1))
		var heading := tr("武器实战贡献") if first_wave == 1 else tr("武器实战贡献 · 自第 %d 波起") % first_wave
		if Combat.has_weapon_output_gaps(stats, completed_waves):
			heading = tr("武器实战贡献 · 已记录波次")
		var rows := PackedStringArray([heading])
		for id in Readout.ranked_ids(totals):
			var title := tr(String(Catalog.WEAPONS[id].name))
			rows.append(title + " · " + Readout.output_line(totals[id].damage, totals[id].kills))
		report += "\n\n" + "\n".join(rows)
	return report


func _route_names(region_id: String, ids: Array) -> PackedStringArray:
	var captions := {}
	for region in Catalog.REGIONS:
		if region.id == region_id:
			for group in region.routes.values():
				for route in group:
					captions[route.id] = route.name
			break
	var names := PackedStringArray()
	for id in ids:
		if captions.has(id):
			names.append(tr(String(captions[id])))
	return names


static func _clock_text(seconds: float) -> String:
	var whole := floori(seconds)
	return "%d:%02d" % [floori(whole / 60.0), whole % 60]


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


func _add_entry(title: String, details: String, seen: bool, id: StringName) -> void:
	var index := _list.add_item(title, Ui.icon(id))
	if not seen:
		_list.set_item_custom_fg_color(index, UNSEEN)
	_list.set_item_metadata(index, details)


func _show_entry(index: int) -> void:
	if index < 0 or index >= _list.item_count:
		return
	_name.text = _list.get_item_text(index)
	_entry_icon.texture = _list.get_item_icon(index)
	_details.text = String(_list.get_item_metadata(index))
	_details_scroll.scroll_vertical = 0


func _scroll_details(event: InputEvent) -> void:
	var direction := 0
	if event.is_action_pressed(&"ui_down", true):
		direction = 1
	elif event.is_action_pressed(&"ui_up", true):
		direction = -1
	if direction == 0:
		return
	var scrollbar := _details_scroll.get_v_scroll_bar()
	var old_position := _details_scroll.scroll_vertical
	var position := clampi(old_position + direction * 64, 0, maxi(0, ceili(scrollbar.max_value - scrollbar.page)))
	if old_position != position:
		_details_scroll.scroll_vertical = position
		_details_scroll.accept_event()
