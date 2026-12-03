extends ColorRect

const Combat = preload("res://scripts/combat.gd")
const GroundPreview = preload("res://scripts/ground_preview.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const HuntProgress = preload("res://scripts/hunt_progress.gd")
const Readout = preload("res://scripts/weapon_readout.gd")
const Ui = preload("res://scripts/hunt_ui.gd")
const MUTED := Color("d7bda1")
const SURFACE := Color("292e29")
const OFFER := Color("40342b")
const EDGE := Color("755846")
const LIGHT := Color("f4e4cc")
const COPPER := Color("df9c59")
const OFFER_COLUMNS := 2
const LEGACY_ITEM_MARKS := {
	"rope_scale": "resource_scale",
	"horn_stone": "sharp_stone",
	"crush_rune": "hammer_rune",
	"bone_charm": "bone_ward",
}

signal exit_requested

var game: Combat
var _hunt_progress: HuntProgress
var _replacement := -1
var _message := ""
var _update_available := false
var _heading: Label
var _summary: Label
var _boss_briefing: Label
var _wave_tactic: Label
var _materials: Label
var _pickup_materials: Label
var _camp_supply: Label
var _ember_payout: Label
var _route_reward: Label
var _ember_balance: Label
var _gear: VBoxContainer
var _inventory: VBoxContainer
var _equipment_scroll: ScrollContainer
var _stock: VBoxContainer
var _stock_scroll: ScrollContainer
var _footer: HBoxContainer
var _status: Label
var _save_status: Label
var _slots: Array[Button] = []
var _offer_buttons: Array[Button] = []
var _upgrade_buttons: Array[Button] = []
var _resource_sell_buttons: Dictionary[String, Button] = {}
var _camp_layout: MarginContainer
var _abilities_button: Button
var _wave_report_button: Button
var _overlay_title: Label
var _overlay_return: Control
var _abilities_overlay: ColorRect
var _abilities_close: Button
var _abilities_text: RichTextLabel
var _sell_dialog: ConfirmationDialog
var _pending_sale: Callable
var _sale_focus: Control
var _swap_slot: Label
var _swap_values: Label
var _swap_effect: Label
var _swap_kit: Label
var _swap_price: Label


func _ready() -> void:
	color = Color("1f231f")
	var margins := MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margins.add_theme_constant_override("margin_" + side, 44)
	for side in ["top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 32)
	add_child(margins)
	_camp_layout = margins
	var layout := Ui.column(margins, 14)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var titles := Ui.column(header, 2)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heading = _label_with_icon(titles, "旱谷营地", &"camp", 38, LIGHT, 32)
	_summary = Ui.label(titles, "", 17, COPPER)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wave_tactic = Ui.label(titles, "", 16, LIGHT)
	_wave_tactic.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wave_tactic.hide()
	_boss_briefing = Ui.label(titles, "", 17, LIGHT)
	_boss_briefing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_boss_briefing.hide()
	var wallet := _panel(Color("423022"), COPPER, 12)
	header.add_child(wallet)
	var wallet_rows := Ui.column(wallet, 2)
	_materials = _label_with_icon(wallet_rows, "", &"material", 21, LIGHT)
	_materials.custom_minimum_size.x = 105.0
	_materials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pickup_materials = Ui.label(wallet_rows, "", 13, LIGHT)
	_camp_supply = Ui.label(wallet_rows, "", 13, LIGHT)
	_ember_payout = Ui.label(wallet_rows, "", 13, LIGHT)
	_route_reward = Ui.label(wallet_rows, "", 13, LIGHT)
	_ember_balance = Ui.label(wallet_rows, "", 13, LIGHT)
	_pickup_materials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_camp_supply.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ember_payout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_route_reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ember_balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var body := HBoxContainer.new()
	body.add_theme_constant_override(&"separation", 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(body)

	var inventory_card := _panel(SURFACE, EDGE)
	inventory_card.custom_minimum_size.x = 386.0
	body.add_child(inventory_card)
	var inventory_layout := Ui.column(inventory_card, 10)
	var gear_header := HBoxContainer.new()
	inventory_layout.add_child(gear_header)
	var gear_title := Ui.label(gear_header, "随身装备", 24, LIGHT)
	gear_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gear_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_wave_report_button = Ui.button(gear_header, "上波战报", _show_weapon_wave)
	_wave_report_button.custom_minimum_size.y = 32.0
	Ui.set_button_icon(_wave_report_button, &"trophy")
	_abilities_button = Ui.button(gear_header, "本局能力", _show_abilities)
	_abilities_button.custom_minimum_size.y = 32.0
	Ui.set_button_icon(_abilities_button, &"info")
	_equipment_scroll = ScrollContainer.new()
	_equipment_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_equipment_scroll.follow_focus = true
	_equipment_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inventory_layout.add_child(_equipment_scroll)
	var equipment := Ui.column(_equipment_scroll, 10)
	equipment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gear = Ui.column(equipment, 5)
	_label_with_icon(equipment, "营地物品", &"material", 18, LIGHT)
	_inventory = Ui.column(equipment, 5)

	var shop_card := _panel(SURFACE, EDGE)
	shop_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(shop_card)
	_stock_scroll = ScrollContainer.new()
	_stock_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_stock_scroll.follow_focus = true
	shop_card.add_child(_stock_scroll)
	_stock = Ui.column(_stock_scroll, 10)
	_stock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status = Ui.label(layout, "", 16, LIGHT)
	_status.custom_minimum_size.y = 28.0
	_save_status = Ui.label(layout, "", 16, Color("ffd0aa"))
	_save_status.hide()
	_footer = HBoxContainer.new()
	_footer.add_theme_constant_override(&"separation", 12)
	layout.add_child(_footer)
	_build_abilities_overlay()
	_sell_dialog = Ui.confirmation_dialog()
	_sell_dialog.confirmed.connect(_confirm_sell)
	_sell_dialog.canceled.connect(_cancel_sell)
	_sell_dialog.window_input.connect(_sale_input)
	add_child(_sell_dialog)
	Ui.set_button_icon(_sell_dialog.get_ok_button(), &"check")
	Ui.set_button_icon(_sell_dialog.get_cancel_button(), &"back")


func _panel(fill: Color, line: Color, padding: float = 16.0) -> PanelContainer:
	var result := Ui.panel(fill, line, padding)
	var style := result.get_theme_stylebox(&"panel") as StyleBoxFlat
	style.set_border_width_all(0)
	style.border_width_top = 1
	style.set_corner_radius_all(3)
	return result


func _label_with_icon(parent: Node, caption: String, id: StringName, font_size: int, ink: Color, dimension := 19) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 7)
	parent.add_child(row)
	var symbol := TextureRect.new()
	symbol.texture = Ui.icon(id)
	symbol.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	symbol.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	symbol.custom_minimum_size = Vector2(dimension, dimension)
	symbol.self_modulate = COPPER
	symbol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(symbol)
	var label := Ui.label(row, caption, font_size, ink)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


static func _weapon_icon(id: String) -> StringName:
	return &"weapon" if id.is_empty() else StringName(Catalog.WEAPONS[id].get("family", id))


static func _item_icon(id: String) -> StringName:
	return StringName("item_" + String(LEGACY_ITEM_MARKS.get(id, id)))


func present(model: Combat, profile: HuntProgress = null) -> void:
	game = model
	_hunt_progress = profile
	_replacement = -1
	_overlay_return = null
	_abilities_overlay.hide()
	_camp_layout.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	_sell_dialog.hide()
	_pending_sale = Callable()
	_sale_focus = null
	_message = ""
	show()
	_refresh()


func show_save_error(message: String) -> void:
	_save_status.text = tr(message)
	_save_status.visible = not message.is_empty()


func _unhandled_input(event: InputEvent) -> void:
	if visible and _replacement >= 0 and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel_replacement()


func set_update_available(available: bool) -> void:
	if available != _update_available:
		_update_available = available
		_sync_status_text()


func _sync_status_text() -> void:
	_status.text = tr("有新版本。保存并返回主页后可更新。") if _update_available and _message.is_empty() else tr(_message)


func _refresh(preferred_slot: int = -1, preferred_resource: String = "", preferred_offer: int = -1) -> void:
	_heading.text = tr("%s营地 · 第 %d 波结束") % [tr(String(Catalog.REGIONS[game.region_index]["name"])), game.wave + 1]
	_summary.text = game.next_wave_summary()
	var objectives := PackedStringArray()
	var route_target := game.route_challenge_enemy(game.wave + 1)
	if route_target >= 0:
		objectives.append(_route_challenge_text(route_target))
	var cache := game.field_cache_for(game.wave + 1)
	if not cache.is_empty():
		objectives.append(_field_cache_text(cache))
	if not objectives.is_empty():
		_summary.text += "\n" + "   |   ".join(objectives)
	var completed_wave := game.wave + 1
	_boss_briefing.visible = completed_wave >= game.wave_count() - 3
	if _boss_briefing.visible:
		var boss := Catalog.enemy(int(game.region().boss))
		var advice := tr(Ui.BOSS_GUIDANCE[boss.boss_pattern])
		if completed_wave < game.wave_count() - 1:
			advice = tr("首领预告 · %s · %s") % [tr(String(boss.name)), advice]
		_boss_briefing.text = advice
	_wave_tactic.text = "" if completed_wave == game.wave_count() - 1 else _next_wave_advice()
	_wave_tactic.visible = not _wave_tactic.text.is_empty()
	_materials.text = tr("材料 %d") % game.materials
	_pickup_materials.visible = game.wave_pickup_materials >= 0
	_pickup_materials.text = tr("拾取 +%d") % game.wave_pickup_materials
	_camp_supply.visible = game.camp_supply_materials >= 0
	_camp_supply.text = tr("营地补给 +%d") % (game.camp_supply_materials - game.camp_ember_payout - game.camp_route_reward)
	_ember_payout.visible = game.camp_ember_payout > 0
	_ember_payout.text = tr("火种袋 +%d") % game.camp_ember_payout
	_route_reward.visible = game.camp_route_reward > 0
	_route_reward.text = tr("路标石 +%d") % game.camp_route_reward
	_ember_balance.visible = game.ember_bank > 0
	_ember_balance.text = tr("火种袋储备 %d/%d") % [game.ember_bank, Combat.EMBER_BANK_LIMIT]
	_sync_status_text()
	_refresh_inventory()
	Ui.clear(_stock)
	Ui.clear(_footer)
	_offer_buttons.clear()
	var first_available: Button
	if _replacement >= 0:
		_show_swap_comparison()
	elif not game.route_options.is_empty():
		first_available = _show_routes()
	else:
		first_available = _show_shop()
	var nearby_offer := _nearby_offer(preferred_offer)

	var missing_hp := game.player.max_hp - game.player.hp
	var recovery_text := tr("补给 +%d 生命 · %d 材料") % [mini(game.recovery_amount(), missing_hp), Combat.HEAL_PRICE]
	if not game.heal_available:
		recovery_text = "本次补给已用"
	elif missing_hp == 0:
		recovery_text = "生命已满"
	var recovery := Ui.button(_footer, recovery_text, _heal)
	Ui.set_button_icon(recovery, &"health")
	_set_action_available(recovery,
		game.route_options.is_empty() and _replacement < 0 and game.heal_available
		and game.materials >= Combat.HEAL_PRICE and missing_hp > 0
	)
	var stretch := Control.new()
	stretch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer.add_child(stretch)
	var save_button: Button
	if _replacement >= 0:
		var cancel := Ui.button(_footer, "取消换装", _cancel_replacement)
		Ui.set_button_icon(cancel, &"back")
	else:
		save_button = Ui.button(_footer, "保存并返回", func(): exit_requested.emit())
		Ui.set_button_icon(save_button, &"save")
	var continue_button := Ui.button(_footer, "继续狩猎", func(): game.continue_hunt(), true)
	_set_action_available(continue_button, game.route_options.is_empty() and _replacement < 0)
	continue_button.custom_minimum_size.x = 138.0
	Ui.set_button_icon(continue_button, &"play")
	var entry := first_available if first_available != null else save_button
	var leftmost := entry
	var offer_index := _offer_buttons.find(entry)
	if offer_index >= 0:
		leftmost = _nearby_offer(offer_index - offer_index % OFFER_COLUMNS)
	_set_action_available(_wave_report_button, _replacement < 0 and not game.last_weapon_wave().is_empty())
	_set_action_available(_abilities_button, _replacement < 0)
	if entry != null and not _abilities_button.disabled:
		_abilities_button.focus_neighbor_right = _abilities_button.get_path_to(entry)
		leftmost.focus_neighbor_left = leftmost.get_path_to(_abilities_button)
	_link_resource_focus(entry, leftmost, continue_button)

	if _replacement >= 0:
		for slot_button in _slots:
			if not slot_button.disabled:
				_focus_in_scroll(slot_button, _equipment_scroll)
				break
	elif preferred_slot >= 0 and preferred_slot < _upgrade_buttons.size() and _upgrade_buttons[preferred_slot] != null and not _upgrade_buttons[preferred_slot].disabled:
		_focus_in_scroll(_upgrade_buttons[preferred_slot], _equipment_scroll)
	elif not preferred_resource.is_empty() and not _resource_sell_buttons.is_empty():
		var sell_button: Button = _resource_sell_buttons.get(preferred_resource, _resource_sell_buttons.values()[0])
		_focus_in_scroll(sell_button, _equipment_scroll)
	elif nearby_offer != null:
		_focus_in_scroll(nearby_offer, _stock_scroll)
	elif first_available != null:
		_focus_in_scroll(first_available, _stock_scroll)
	elif not continue_button.disabled:
		continue_button.grab_focus()


func _next_wave_advice() -> String:
	if not game.route_options.is_empty():
		return ""
	var pool := game._spawn_pool(game.wave + 1)
	var families := _weapon_families()
	var armor_breaker := "spear" in families or "hammer" in families
	var shell_advice := ""
	for kind: int in pool:
		var beast := Catalog.enemy(kind)
		var advice := _shell_tactic(beast, armor_breaker)
		if not advice.is_empty():
			if beast.tier == "elite":
				return advice
			shell_advice = advice
	if not shell_advice.is_empty():
		return shell_advice
	if pool.any(func(kind: int): return Catalog.enemy(kind).behavior == "armor"):
		if armor_breaker:
			return tr("对付厚甲 · 让长矛或岩槌留在有效距离内，石弹可先打掉外围小兽。")
		return tr("对付厚甲 · 长矛和岩槌能破甲。没有破甲武器时，绕到厚甲野兽侧面。")
	if pool.any(func(kind: int): return Catalog.enemy(kind).behavior in ["dash", "leap", "elite_dash", "elite_leap"]):
		return tr("对付突进 · 看到蓄力先横移，趁野兽刚落地时穿过空隙。")
	if "bramble" in families:
		return tr("布置刺果 · 让追来的野兽穿过落点，空出另一侧再捡材料。")
	if "spear" in families:
		return tr("拉成一线 · 顺一个方向把兽群引长，长矛才能把多只野兽串起来。")
	return ""


func _weapon_families() -> Array[String]:
	var families: Array[String] = []
	for id in game.weapons:
		if not id.is_empty():
			families.append(String(Catalog.WEAPONS[id].get("family", id)))
	return families


func _shell_tactic(beast: Dictionary, armor_breaker: bool) -> String:
	if float(beast.get("shell_duration", 0.0)) <= 0.0:
		return ""
	var title := tr(String(beast.name))
	if beast.tier != "elite":
		return tr("%s亮起护壳时，绕到背后或用长矛、岩槌破甲。") % title
	if armor_breaker:
		return tr("%s收壳时全身防护。用长矛或岩槌的主攻击破甲。") % title
	return tr("%s收壳时全身防护。先清小兽，等亮环消失再打，或添置长矛、岩槌。") % title


func _refresh_inventory() -> void:
	Ui.clear(_gear)
	Ui.clear(_inventory)
	_slots.clear()
	_upgrade_buttons.clear()
	_resource_sell_buttons.clear()
	_label_with_icon(_gear, tr("生命 %d / %d") % [game.player.hp, game.player.max_hp], &"health", 16, MUTED)
	for index in range(game.weapons.size()):
		var weapon := game.weapons[index]
		var name_text := tr(String(Catalog.WEAPONS[weapon]["name"])) if not weapon.is_empty() else tr("空槽")
		var caption := "%d   %s" % [index + 1, name_text]
		if not weapon.is_empty():
			caption += tr(" · %d 级") % game.weapon_levels[index]
		_upgrade_buttons.append(null)
		if _replacement >= 0:
			var button := Ui.button(_gear, caption, _replace.bind(index))
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			Ui.set_button_icon(button, _weapon_icon(weapon))
			var cost := game.weapon_purchase_cost(_replacement, index)
			_set_action_available(button, cost >= 0 and cost <= game.materials)
			button.focus_entered.connect(_preview_swap.bind(index))
			button.mouse_entered.connect(func():
				if not button.disabled:
					button.grab_focus())
			_slots.append(button)
		elif weapon.is_empty() or not game.route_options.is_empty():
			_label_with_icon(_gear, caption, _weapon_icon(weapon), 16, LIGHT)
		else:
			_weapon_management_row(index, caption)

	if game.owned_items.is_empty():
		Ui.label(_inventory, "暂无", 15, MUTED)
		return
	var counts := _item_counts()
	for id in counts:
		var item := Catalog.item_data(id)
		var name_text := tr(String(item["name"]))
		var limit := int(item.get("max_stacks", 0))
		var count := int(counts[id])
		var caption := "%s  %d/%d" % [name_text, count, limit] if limit > 0 else "%s × %d" % [name_text, count]
		var title := _label_with_icon(_inventory, caption, _item_icon(id), 15, LIGHT)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var refund := game.resource_sell_value(id) if _replacement < 0 else -1
		if refund < 0:
			continue
		var sell_button := Ui.button(title.get_parent(), tr("出售 +%d") % refund, _request_resource_sale.bind(id))
		sell_button.custom_minimum_size.y = 32.0
		Ui.set_button_icon(sell_button, &"material")
		_resource_sell_buttons[id] = sell_button


func _item_counts() -> Dictionary[String, int]:
	var counts: Dictionary[String, int] = {}
	for id in game.owned_items:
		counts[id] = counts.get(id, 0) + 1
	return counts


func _build_abilities_overlay() -> void:
	_abilities_overlay = ColorRect.new()
	_abilities_overlay.color = Color("130f0de9")
	_abilities_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_abilities_overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_abilities_overlay.add_child(center)
	var card := _panel(SURFACE, COPPER, 22)
	center.add_child(card)
	var body := Ui.column(card, 12)
	_overlay_title = _label_with_icon(body, "本局能力", &"info", 24, LIGHT, 24)
	_abilities_text = RichTextLabel.new()
	_abilities_text.custom_minimum_size = Vector2(530, 320)
	_abilities_text.add_theme_font_size_override(&"normal_font_size", 17)
	_abilities_text.add_theme_color_override(&"default_color", LIGHT)
	body.add_child(_abilities_text)
	_abilities_close = Ui.button(body, "关闭", _close_abilities, true)
	_abilities_close.size_flags_horizontal = Control.SIZE_SHRINK_END
	_abilities_close.custom_minimum_size.x = 112.0
	Ui.set_button_icon(_abilities_close, &"close")
	_abilities_close.gui_input.connect(_abilities_input)
	_abilities_overlay.hide()


func _show_abilities() -> void:
	var hunter: Dictionary = Catalog.HUNTERS[game.selected_hunter]
	var player := game.player
	_abilities_text.clear()
	_overlay_title.text = tr("本局能力")
	if _hunt_progress != null:
		var challenge := _hunt_progress.hunt_challenge_line(game)
		if not challenge.is_empty():
			_abilities_text.add_text(challenge + "\n\n")
	_add_ability(tr(String(hunter.name)), tr("被动 · %s") % tr(String(hunter.description)))
	var attributes := tr("生命 %d / %d · 移速 %d · 拾取范围 %d") % [player.hp, player.max_hp, player.speed, player.pickup]
	_add_ability(tr("猎人属性"), attributes)
	for slot in range(game.weapons.size()):
		var id := game.weapons[slot]
		if not id.is_empty():
			var weapon: Dictionary = Catalog.WEAPONS[id]
			var heading := tr(String(weapon.name)) + tr(" · %d 级") % game.weapon_levels[slot]
			var stats := game.weapon_passive_stats(slot)
			var behavior := Readout.stats_line(stats) + "\n" + Readout.effect_line(stats)
			_add_ability(heading, behavior + "\n" + tr(String(weapon.description)))
	var counts := _item_counts()
	for id in counts:
		var item := Catalog.item_data(id)
		_add_ability("%s × %d" % [tr(String(item.name)), counts[id]], tr(String(item.description)))
	if game.mud_ward_prepared:
		var ginger := Catalog.item_data("ginger_pill")
		_add_ability(tr("姜草丸已备好"), tr(String(ginger.description)))
	_open_report(_abilities_button)


func _show_weapon_wave() -> void:
	var report := game.last_weapon_wave()
	if report.is_empty():
		return
	_overlay_title.text = tr("第 %d 波 · 武器战报") % (game.wave + 1)
	_abilities_text.clear()
	for weapon in report:
		var spec: Dictionary = Catalog.WEAPONS[weapon.id]
		var heading := tr("槽位 %d · %s") % [int(weapon.slot) + 1, tr(String(spec.name))]
		heading += tr(" · %d 级") % int(weapon.level)
		var numbers := Readout.output_line(weapon.damage, weapon.kills)
		var slowed := int(weapon.get("slowed", 0))
		if slowed > 0:
			numbers += tr(" · 减速 %d 只") % slowed
		_add_ability(heading, numbers)
	_abilities_text.add_text(tr("伤害按野兽实际减少的生命计算。")
		+ "
" + tr("战报保留本波开打时的武器，换装后也能查看。"))
	_open_report(_wave_report_button)


func _open_report(origin: Control) -> void:
	_overlay_return = origin
	_camp_layout.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_abilities_overlay.show()
	_abilities_text.scroll_to_line(0)
	_abilities_close.grab_focus()


func _add_ability(heading: String, description: String) -> void:
	_abilities_text.push_bold()
	_abilities_text.add_text(heading)
	_abilities_text.pop()
	_abilities_text.add_text("\n" + description + "\n\n")


func _abilities_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_abilities_close.accept_event()
		_close_abilities()
	elif event.is_action_pressed(&"ui_down", true) or event.is_action_pressed(&"ui_up", true):
		_abilities_close.accept_event()
		var scroll_bar := _abilities_text.get_v_scroll_bar()
		scroll_bar.value += 56 if event.is_action_pressed(&"ui_down", true) else -56


func _close_abilities() -> void:
	_abilities_overlay.hide()
	_camp_layout.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if is_instance_valid(_overlay_return) and _overlay_return.is_visible_in_tree():
		_overlay_return.grab_focus()
	_overlay_return = null


static func _set_action_available(button: Button, available: bool) -> void:
	button.disabled = not available
	button.focus_mode = Control.FOCUS_ALL if available else Control.FOCUS_NONE


func _link_resource_focus(entry: Button, leftmost: Button, continue_button: Button) -> void:
	if _resource_sell_buttons.is_empty():
		return
	var buttons := _resource_sell_buttons.values()
	leftmost.focus_neighbor_left = leftmost.get_path_to(buttons.front())
	if entry.get_parent() == _footer:
		continue_button.focus_neighbor_left = continue_button.get_path_to(entry)
	for index in range(buttons.size()):
		var button: Button = buttons[index]
		button.focus_neighbor_right = button.get_path_to(entry)
		button.focus_neighbor_bottom = button.get_path_to(buttons[index + 1] if index + 1 < buttons.size() else continue_button)
		if index > 0:
			button.focus_neighbor_top = button.get_path_to(buttons[index - 1])
		else:
			button.focus_neighbor_top = button.get_path_to(_abilities_button)
		button.gui_input.connect(_leave_resource_focus.bind(entry))


func _leave_resource_focus(event: InputEvent, entry: Button) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		entry.grab_focus()


func _weapon_management_row(slot: int, caption: String) -> void:
	var group := Ui.column(_gear, 2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	group.add_child(row)
	var title := _label_with_icon(row, caption, _weapon_icon(game.weapons[slot]), 14, LIGHT, 16)
	title.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var upgrade_cost := game.upgrade_price(slot)
	var upgrade_text := tr("强化 %d") % upgrade_cost if upgrade_cost >= 0 else "满级"
	var upgrade := Ui.button(row, upgrade_text, _upgrade_weapon.bind(slot))
	_set_action_available(upgrade, upgrade_cost >= 0 and game.materials >= upgrade_cost)
	upgrade.custom_minimum_size.y = 32.0
	Ui.set_button_icon(upgrade, &"upgrade")
	_upgrade_buttons[slot] = upgrade
	var sell_value := game.sell_value(slot)
	var sell_text := tr("出售 +%d") % sell_value if sell_value >= 0 else "保留"
	var sell := Ui.button(row, sell_text, _request_sell.bind(slot))
	_set_action_available(sell, sell_value >= 0)
	sell.custom_minimum_size.y = 32.0
	Ui.set_button_icon(sell, &"material")
	if upgrade_cost >= 0:
		var before := game.weapon_passive_stats(slot)
		var after := game.weapon_preview(game.weapons[slot], game.weapon_levels[slot] + 1, slot)
		var preview := Ui.label(group, Readout.compare(before, after), 13, MUTED)
		preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _show_routes() -> Button:
	_label_with_icon(_stock, "沿兽迹选择路线", &"route", 23, LIGHT, 24)
	Ui.label(_stock, "决定后两波的敌群和当前营地供货。", 15, MUTED)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override(&"separation", 10)
	_stock.add_child(cards)
	var first: Button
	var limits := game.spawn_limits()
	var families := _weapon_families()
	var armor_breaker := "spear" in families or "hammer" in families
	for index in range(game.route_options.size()):
		var route: Dictionary = game.route_options[index]
		var card := _panel(OFFER, EDGE, 10)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cards.add_child(card)
		var group := Ui.column(card, 4)
		_label_with_icon(group, tr(String(route["name"])), &"route", 20, LIGHT)
		var preview := GroundPreview.new()
		preview.custom_minimum_size.y = 90.0
		group.add_child(preview)
		preview.show_route(game.region_index, game.wave + 1, index)
		var kind := int(route.bonus_kind)
		var enemy := Catalog.enemy(kind)
		var beast := tr(String(enemy.name))
		var briefing := tr("随后两波 · %s增多 · 每波补给 +%d") % [beast, int(route.loot_bonus)]
		if limits.has(kind):
			briefing += "\n" + tr("%s分批入场 · 同时最多 %d 只") % [beast, limits[kind]]
		var approach := String(route.get("approach", ""))
		if not approach.is_empty():
			briefing += "\n" + tr(approach)
		var tactic := _shell_tactic(enemy, armor_breaker)
		if not tactic.is_empty():
			briefing += "\n" + tactic
		if "trail_stone" in game.owned_items:
			briefing += "\n" + _route_challenge_text(kind)
		var detail := Ui.label(group, briefing, 15, MUTED)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var name_text := tr(String(Catalog.WEAPONS[route.feature_weapon].name))
		var quote := game.route_feature_quote(index)
		var cost := tr("本次供货 · %s · %d 材料起") % [name_text, quote]
		var color := COPPER
		if quote > game.materials:
			cost += " · " + tr("还差 %d 材料") % (quote - game.materials)
			color = Color("ffd0aa")
		var price_label := Ui.label(group, cost, 15, color)
		price_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var cache: Dictionary = route.get("field_cache", {})
		if not cache.is_empty():
			var cache_note := Ui.label(group, _field_cache_text(cache, true), 15, COPPER)
			cache_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var button := Ui.button(group, "选择这条路线", _choose_route.bind(index))
		Ui.set_button_icon(button, &"check")
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		if first == null:
			first = button
		else:
			first.focus_neighbor_right = first.get_path_to(button)
			button.focus_neighbor_left = button.get_path_to(first)
	return first


func _route_challenge_text(kind: int) -> String:
	return tr("路标石 · 击倒 %d 只%s") % [Combat.ROUTE_CHALLENGE_KILLS, tr(String(Catalog.enemy(kind).name))]


func _field_cache_text(cache: Dictionary, each_wave := false) -> String:
	var rewards := PackedStringArray()
	if int(cache.materials) > 0:
		rewards.append(tr("+%d 材料") % int(cache.materials))
	if int(cache.heal) > 0:
		rewards.append(tr("+%d 生命") % int(cache.heal))
	var caption := tr("两波各有场内补给 · %s · %s" if each_wave else "场内补给 · %s · %s")
	return caption % [tr(String(cache.hint)), " / ".join(rewards)]


func _show_swap_comparison() -> void:
	var id: String = game.offers[_replacement].id
	var spec: Dictionary = Catalog.WEAPONS[id]
	var card := _panel(OFFER, EDGE, 16)
	_stock.add_child(card)
	var details := Ui.column(card, 8)
	var heading := tr("换入 %s · %d 级") % [tr(String(spec.name)), 1]
	var title := _label_with_icon(details, heading, _weapon_icon(id), 23, LIGHT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var instructions := Ui.label(details, "聚焦左侧槽位查看差异，确认该槽位即可替换。", 14, MUTED)
	instructions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_swap_slot = Ui.label(details, "", 18, LIGHT)
	_swap_values = Ui.label(details, "", 16, LIGHT)
	_swap_effect = Ui.label(details, "", 15, MUTED)
	_swap_kit = Ui.label(details, "", 14, COPPER)
	_swap_price = Ui.label(details, "", 16, COPPER)
	for label in [_swap_slot, _swap_values, _swap_effect, _swap_kit, _swap_price]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_swap(0)


func _preview_swap(slot: int) -> void:
	if _replacement < 0 or not is_instance_valid(_swap_slot):
		return
	var outgoing := game.weapons[slot]
	var incoming: String = game.offers[_replacement].id
	var after := game.weapon_preview(incoming, 1, slot)
	var cost := game.weapon_purchase_cost(_replacement, slot)
	var current := tr("空槽")
	if not outgoing.is_empty():
		current = tr(String(Catalog.WEAPONS[outgoing].name)) + tr(" · %d 级") % game.weapon_levels[slot]
	_swap_slot.text = tr("槽位 %d · %s") % [slot + 1, current]
	var new_effect := Readout.effect_line(after)
	_swap_values.text = Readout.stats_line(after)
	_swap_effect.text = new_effect
	if not outgoing.is_empty():
		var before := game.weapon_passive_stats(slot)
		_swap_values.text = Readout.compare(before, after, true)
		var old_effect := Readout.effect_line(before)
		if old_effect != new_effect:
			_swap_effect.text = "%s\n%s" % [tr("当前 · %s") % old_effect, tr("换入 · %s") % new_effect]
	_swap_kit.text = Readout.retained_interval_line(game.retained_weapon_intervals(incoming, slot))
	_swap_kit.visible = not _swap_kit.text.is_empty()
	_swap_price.text = tr("实付 %d 材料 · 交易后余额 %d") % [cost, game.materials - cost] if cost >= 0 else ""


func _show_shop() -> Button:
	var actions := HBoxContainer.new()
	_stock.add_child(actions)
	var title := _label_with_icon(actions, "营地商店", &"camp", 23, LIGHT, 23)
	title.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var refresh_quote := game.refresh_quote()
	var refresh_text := tr("刷新 · %d 材料") % int(refresh_quote.price) if not refresh_quote.is_empty() else "刷新不可用"
	var refresh := Ui.button(actions, refresh_text, _refresh_shop)
	Ui.set_button_icon(refresh, &"reroll")
	_set_action_available(refresh, not refresh_quote.is_empty() and game.materials >= int(refresh_quote.minimum_balance))
	if not refresh_quote.is_empty() and int(refresh_quote.reserved_index) >= 0:
		var id: String = game.offers[refresh_quote.reserved_index].id
		var weapon := tr(String(Catalog.WEAPONS[id].name))
		var note := tr("刷新会保留%s") % weapon
		if refresh_quote.minimum_balance > refresh_quote.price:
			note = tr("刷新会保留%s · 至少持有 %d 材料") % [weapon, int(refresh_quote.minimum_balance)]
		var reserve := Ui.label(_stock, note, 14, MUTED)
		reserve.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var free_slot := game.weapons.find("")
	var companion := game.opening_companion_offer()
	if companion >= 0:
		var quote := game.weapon_purchase_cost(companion, free_slot)
		if quote > game.materials or _weapon_requires_slot_choice(companion, free_slot, _lowest_weapon_quote(companion)):
			companion = -1
	if companion >= 0:
		var guidance := Ui.label(_stock, tr("添置副武器后，两把武器会各自出手。"), 14, COPPER)
		guidance.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var grid := GridContainer.new()
	grid.columns = OFFER_COLUMNS
	grid.add_theme_constant_override(&"h_separation", 10)
	grid.add_theme_constant_override(&"v_separation", 10)
	_stock.add_child(grid)
	var first: Button
	var armor_refit := game.armor_refit_offer()
	for index in range(game.offers.size()):
		var offer: Dictionary = game.offers[index]
		var is_weapon: bool = offer["kind"] == "weapon"
		var id := String(offer["id"])
		var data: Dictionary = Catalog.WEAPONS[id] if is_weapon else Catalog.item_data(id)
		var accent := COPPER if is_weapon else Ui.LIFE
		var surface := OFFER if is_weapon else Color("303b30")
		if offer.purchased:
			surface = SURFACE
		var card := _panel(surface, accent, 10)
		var card_style := card.get_theme_stylebox(&"panel") as StyleBoxFlat
		card_style.border_width_top = 3 if not offer.purchased else 1
		card.custom_minimum_size = Vector2(0, 152)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(card)
		var group := Ui.column(card, 4)
		var consumable := not is_weapon and Combat.is_consumable_item(id)
		var icon := _weapon_icon(id) if is_weapon else _item_icon(id)
		var item_title := _label_with_icon(group, tr(String(data["name"])), icon, 20, LIGHT, 25)
		item_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var detail := Ui.label(group, tr(String(data["description"])), 14, MUTED)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var price := int(offer.price)
		var quote := _lowest_weapon_quote(index) if is_weapon else price
		var required := quote if quote >= 0 else price
		var chooses_slot := is_weapon and _weapon_requires_slot_choice(index, free_slot, quote)
		if is_weapon:
			if index == armor_refit:
				var recommendation := _label_with_icon(group, tr("应对厚甲精英"), &"shield", 13, COPPER, 14)
				recommendation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var stats := game.weapon_preview(id, 1, -1 if chooses_slot else free_slot)
			var numbers := Ui.label(group, Readout.stats_line(stats, not chooses_slot), 13, MUTED)
			numbers.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var shape := Readout.effect_line(stats)
			if not shape.is_empty():
				var effect := Ui.label(group, shape, 13, COPPER)
				effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			if not chooses_slot and not offer.purchased:
				var changes := Readout.retained_interval_line(game.retained_weapon_intervals(id, free_slot))
				if not changes.is_empty():
					var kit := Ui.label(group, changes, 13, COPPER)
					kit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		else:
			var limit := int(data.get("max_stacks", 0))
			var owned := game.owned_items.count(id)
			var stack_rule := tr("已拥有 %d/%d") % [owned, limit] if limit > 0 else tr("可叠加")
			if owned == 0 and limit > 1:
				stack_rule = tr("最多叠加 %d 件") % limit
			Ui.label(group, tr("消耗品") if consumable else stack_rule, 12, MUTED)
		var caption := tr("购买 · %d 材料") % required
		var blocked := "" if is_weapon else game.item_purchase_block(id, int(offer["price"]))
		if offer["purchased"]:
			caption = "已购"
		elif not blocked.is_empty():
			caption = blocked
		elif game.materials < required:
			caption = tr("需 %d 材料") % required
		elif chooses_slot:
			caption = tr("选槽 · %d 材料起") % required
		elif index == companion:
			caption = tr("添置副武器 · %d 材料") % required
		elif is_weapon and required < price:
			caption = tr("原价 %d · 实付 %d") % [price, required]
		var button := Ui.button(group, caption, _buy.bind(index), index == companion)
		if index == companion:
			button.accessibility_name = "%s · %s" % [tr(String(data.name)), caption]
		Ui.set_button_icon(button, &"check" if offer["purchased"] else &"material")
		_set_action_available(button, _replacement < 0 and not offer.purchased and blocked.is_empty() and game.materials >= required)
		_offer_buttons.append(button)
		if not button.disabled and first == null:
			first = button
	for index in range(_offer_buttons.size()):
		var button := _offer_buttons[index]
		if button.disabled:
			continue
		if index % OFFER_COLUMNS > 0:
			var previous := _offer_buttons[index - 1]
			if not previous.disabled:
				previous.focus_neighbor_right = previous.get_path_to(button)
				button.focus_neighbor_left = button.get_path_to(previous)
		var above := _vertical_offer(index, -1)
		var below := _vertical_offer(index, 1)
		if above != null:
			button.focus_neighbor_top = button.get_path_to(above)
		if below != null:
			button.focus_neighbor_bottom = button.get_path_to(below)
	return _offer_buttons[companion] if companion >= 0 else first


func _vertical_offer(index: int, direction: int) -> Button:
	var column := index % OFFER_COLUMNS
	var step := direction * OFFER_COLUMNS
	for row_start in range(index - column + step, _offer_buttons.size() if direction > 0 else -1, step):
		var neighbor := _nearby_offer(mini(row_start + column, _offer_buttons.size() - 1))
		if neighbor != null:
			return neighbor
	return null


func _nearby_offer(index: int) -> Button:
	if index < 0 or index >= _offer_buttons.size():
		return null
	if not _offer_buttons[index].disabled:
		return _offer_buttons[index]
	var row_start := index - index % OFFER_COLUMNS
	for neighbor in range(row_start, mini(row_start + OFFER_COLUMNS, _offer_buttons.size())):
		if not _offer_buttons[neighbor].disabled:
			return _offer_buttons[neighbor]
	return null


func _focus_in_scroll(button: Button, scroll: ScrollContainer) -> void:
	button.grab_focus()
	# Focus arrives before the rebuilt controls have been laid out.
	await get_tree().process_frame
	if is_instance_valid(button) and button.has_focus():
		scroll.ensure_control_visible(button)


func _choose_route(index: int) -> void:
	if game.choose_route(index):
		_message = "路线已选择。查看营地供货，为下一波做准备。"
		_refresh()


func _lowest_weapon_quote(index: int) -> int:
	var lowest := -1
	for slot in range(game.weapons.size()):
		var quote := game.weapon_purchase_cost(index, slot)
		if quote >= 0 and (lowest < 0 or quote < lowest):
			lowest = quote
	return lowest


func _weapon_requires_slot_choice(index: int, empty: int, lowest: int) -> bool:
	return empty < 0 or lowest < game.weapon_purchase_cost(index, empty)


func _buy(index: int) -> void:
	var empty := game.weapons.find("")
	if game.offers[index]["kind"] == "weapon" and _weapon_requires_slot_choice(index, empty, _lowest_weapon_quote(index)):
		_replacement = index
		_message = "武器槽已满。选择要替换的武器，或取消换装。" if empty < 0 else "选择槽位，查看新装备与实付价格。"
		_refresh()
		return
	_complete_buy(index, -1)


func _replace(slot: int) -> void:
	_complete_buy(_replacement, slot)


func _complete_buy(index: int, slot: int) -> void:
	if game.buy_offer(index, slot):
		var offer := game.offers[index]
		if offer.kind == "weapon":
			_message = tr("已装备 %s · 下波生效") % tr(String(Catalog.WEAPONS[offer.id].name))
		else:
			_message = "已备好姜草丸，下波抵消一次泥地减速。" if offer.id == "ginger_pill" else "已购买。"
	else:
		_message = "当前无法购买，请确认材料与装备槽。"
	_replacement = -1
	_refresh(-1, "", index)


func _cancel_replacement() -> void:
	var previous_offer := _replacement
	_replacement = -1
	_message = "已取消换装。"
	_refresh(-1, "", previous_offer)


func _heal() -> void:
	_message = "已恢复生命。" if game.heal() else "当前无法使用补给。"
	_refresh()


func _upgrade_weapon(slot: int) -> void:
	_message = "武器已强化。" if game.upgrade_weapon(slot) else "当前无法强化这把武器。"
	_refresh(slot)


func _request_sell(slot: int) -> void:
	var refund := game.sell_value(slot)
	if refund < 0:
		return
	var id := game.weapons[slot]
	var level := game.weapon_levels[slot]
	var display_name := tr(String(Catalog.WEAPONS[id]["name"]))
	var sale := tr("出售第 %d 槽的 %s（%d 级），获得 %d 材料。") % [
		slot + 1, display_name, level, refund,
	]
	_show_sale("出售武器", sale, refund, _sell_weapon.bind(slot, id, level, refund))


func _request_resource_sale(id: String) -> void:
	var refund := game.resource_sell_value(id)
	if refund < 0:
		return
	var name_text := tr(String(Catalog.item_data(id).name))
	var sale := tr("出售 1 件%s，获得 %d 材料。") % [name_text, refund]
	_show_sale("出售资源", sale, refund, _sell_resource.bind(id, refund, game.owned_items.count(id), game.materials))


func dismiss_sale() -> void:
	if _sell_dialog.visible:
		_sale_focus = null
		_sell_dialog.hide()
		_cancel_sell()


func _show_sale(title: String, description: String, refund: int, action: Callable) -> void:
	_pending_sale = action
	_sale_focus = get_viewport().gui_get_focus_owner()
	_sell_dialog.title = tr(title)
	_sell_dialog.ok_button_text = tr("确认出售")
	_sell_dialog.cancel_button_text = tr("取消")
	_sell_dialog.dialog_text = description + "\n" + tr("交易后余额 %d") % (game.materials + refund)
	_sell_dialog.popup_centered(Vector2i(440, 170))


func _confirm_sell() -> void:
	var sale := _pending_sale
	_pending_sale = Callable()
	_sale_focus = null
	if sale.is_valid():
		sale.call()


func _cancel_sell() -> void:
	_pending_sale = Callable()
	if is_instance_valid(_sale_focus) and _sale_focus.is_visible_in_tree():
		_sale_focus.grab_focus.call_deferred()
	_sale_focus = null


func _sale_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.is_action_pressed(&"ui_cancel"):
		_sell_dialog.set_input_as_handled()
		_sell_dialog.get_cancel_button().pressed.emit()


func _sell_weapon(slot: int, id: String, level: int, expected_refund: int) -> void:
	var sold := (
		game.weapons[slot] == id and game.weapon_levels[slot] == level
		and game.sell_value(slot) == expected_refund and game.sell_weapon(slot)
	)
	_message = "武器已出售。" if sold else "当前无法出售这把武器。"
	_refresh()


func _sell_resource(id: String, refund: int, count: int, balance: int) -> void:
	var sold := game.owned_items.count(id) == count and game.materials == balance and game.sell_resource(id, refund)
	_message = "已出售 1 件资源。" if sold else "出售条件已变化，请重新确认。"
	_refresh(-1, id)


func _refresh_shop() -> void:
	_message = "供货已刷新。" if game.refresh_offers() else "当前无法刷新供货。"
	_refresh()
