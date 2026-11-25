extends ColorRect

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Ui = preload("res://scripts/hunt_ui.gd")
const INK := Color("342319")
const MUTED := Color("76583a")
const PAPER := Color("f1deb8")
const EDGE := Color("9c714e")
const LIGHT := Color("fff0cf")

signal exit_requested

var game: Combat
var _replacement := -1
var _message := ""
var _heading: Label
var _summary: Label
var _materials: Label
var _gear: VBoxContainer
var _inventory: VBoxContainer
var _stock: VBoxContainer
var _footer: HBoxContainer
var _status: Label
var _save_status: Label
var _slots: Array[Button] = []


func _ready() -> void:
	color = Color("291a13f7")
	var margins := MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margins.add_theme_constant_override("margin_" + side, 44)
	for side in ["top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 32)
	add_child(margins)
	var layout := Ui.column(margins, 14)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var titles := Ui.column(header, 2)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heading = Ui.label(titles, "旱谷营地", 40, LIGHT)
	_summary = Ui.label(titles, "", 17, Color("e7bc85"))
	var wallet := Ui.panel(Color("6e462d"), Color("c59160"), 12)
	header.add_child(wallet)
	_materials = Ui.label(wallet, "", 21, LIGHT)
	_materials.custom_minimum_size.x = 132.0
	_materials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var body := HBoxContainer.new()
	body.add_theme_constant_override(&"separation", 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(body)

	var inventory_card := Ui.panel(PAPER, EDGE)
	inventory_card.custom_minimum_size.x = 326.0
	body.add_child(inventory_card)
	var inventory_layout := Ui.column(inventory_card, 10)
	Ui.label(inventory_layout, "随身装备", 24)
	_gear = Ui.column(inventory_layout, 5)
	Ui.label(inventory_layout, "营地物品", 19)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inventory_layout.add_child(scroll)
	_inventory = Ui.column(scroll, 5)
	_inventory.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var shop_card := Ui.panel(PAPER, EDGE)
	shop_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(shop_card)
	_stock = Ui.column(shop_card, 10)
	_status = Ui.label(layout, "", 16, LIGHT)
	_status.custom_minimum_size.y = 28.0
	_save_status = Ui.label(layout, "", 16, Color("ffd0aa"))
	_save_status.hide()
	_footer = HBoxContainer.new()
	_footer.add_theme_constant_override(&"separation", 12)
	layout.add_child(_footer)


func present(model: Combat) -> void:
	game = model
	_replacement = -1
	_message = ""
	show()
	_refresh()


func show_save_error(message: String) -> void:
	_save_status.text = message
	_save_status.visible = not message.is_empty()


func _unhandled_input(event: InputEvent) -> void:
	if visible and _replacement >= 0 and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel_replacement()


func _refresh() -> void:
	_heading.text = "旱谷营地 · 第 %d 波结束" % (game.wave + 1)
	_summary.text = game.next_wave_summary()
	_materials.text = "材料 %d" % game.materials
	_status.text = _message
	_refresh_inventory()
	Ui.clear(_stock)
	Ui.clear(_footer)
	var first_available: Button
	if not game.route_options.is_empty():
		first_available = _show_routes()
	else:
		first_available = _show_shop()

	var recovery_text := "补给 +%d 生命 · %d 材料" % [Combat.HEAL_AMOUNT, Combat.HEAL_PRICE]
	var recovery := Ui.button(_footer, recovery_text, _heal)
	recovery.disabled = (
		not game.route_options.is_empty() or _replacement >= 0 or not game.heal_available
		or game.materials < Combat.HEAL_PRICE or game.player.hp >= game.player.max_hp
	)
	var stretch := Control.new()
	stretch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer.add_child(stretch)
	if _replacement >= 0:
		Ui.button(_footer, "取消换装", _cancel_replacement)
	else:
		Ui.button(_footer, "保存并返回", func(): exit_requested.emit())
	var continue_button := Ui.button(_footer, "继续狩猎", func(): game.continue_hunt(), true)
	continue_button.disabled = not game.route_options.is_empty() or _replacement >= 0
	continue_button.custom_minimum_size.x = 138.0

	if _replacement >= 0:
		_slots.front().grab_focus()
	elif first_available != null:
		first_available.grab_focus()
	elif not continue_button.disabled:
		continue_button.grab_focus()


func _refresh_inventory() -> void:
	Ui.clear(_gear)
	Ui.clear(_inventory)
	_slots.clear()
	Ui.label(_gear, "生命 %d / %d" % [game.player.hp, game.player.max_hp], 17, MUTED)
	for index in range(game.weapons.size()):
		var weapon := game.weapons[index]
		var name_text: String = Catalog.WEAPONS[weapon]["name"] if not weapon.is_empty() else "空槽"
		var caption := "%d   %s" % [index + 1, name_text]
		if _replacement < 0:
			Ui.label(_gear, caption, 17)
		else:
			var button := Ui.button(_gear, caption, _replace.bind(index))
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			_slots.append(button)

	if game.owned_items.is_empty():
		Ui.label(_inventory, "暂无", 15, MUTED)
		return
	var counts := {}
	for id in game.owned_items:
		counts[id] = counts.get(id, 0) + 1
	for id in counts:
		Ui.label(_inventory, "%s × %d" % [Catalog.ITEMS[id]["name"], counts[id]], 15)


func _show_routes() -> Button:
	Ui.label(_stock, "沿兽迹选择路线", 24)
	Ui.label(_stock, "决定后两波的敌群和当前营地供货。", 15, MUTED)
	var first: Button
	for index in range(game.route_options.size()):
		var route: Dictionary = game.route_options[index]
		var card := Ui.panel(Color("fff0d0"), EDGE, 13)
		_stock.add_child(card)
		var group := Ui.column(card, 5)
		Ui.label(group, String(route["name"]), 21)
		var detail := Ui.label(group, String(route["detail"]), 16, MUTED)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var button := Ui.button(group, "选择这条路线", _choose_route.bind(index))
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		if first == null:
			first = button
	return first


func _show_shop() -> Button:
	Ui.label(_stock, "营地商店", 24)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 10)
	grid.add_theme_constant_override(&"v_separation", 10)
	_stock.add_child(grid)
	var first: Button
	for index in range(game.offers.size()):
		var offer: Dictionary = game.offers[index]
		var is_weapon: bool = offer["kind"] == "weapon"
		var data: Dictionary = (Catalog.WEAPONS if is_weapon else Catalog.ITEMS)[offer["id"]]
		var card := Ui.panel(Color("fff0d0"), EDGE, 10)
		card.custom_minimum_size = Vector2(0, 152)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(card)
		var group := Ui.column(card, 4)
		Ui.label(group, String(data["name"]), 20)
		var detail := Ui.label(group, String(data["description"]), 14, MUTED)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
		if is_weapon:
			var stats := "基础伤害 %d  ·  间隔 %.2f 秒  ·  射程 %d" % [
				data["damage"], data["interval"], data["range"],
			]
			Ui.label(group, stats, 12, MUTED)
		var caption := "购买 · %d 材料" % int(offer["price"])
		if offer["purchased"]:
			caption = "已购"
		elif game.materials < int(offer["price"]):
			caption = "需 %d 材料" % int(offer["price"])
		var button := Ui.button(group, caption, _buy.bind(index))
		button.disabled = _replacement >= 0 or offer["purchased"] or game.materials < int(offer["price"])
		if not button.disabled and first == null:
			first = button
	return first


func _choose_route(index: int) -> void:
	if game.choose_route(index):
		_message = "路线已选择。查看营地供货，为下一波做准备。"
		_refresh()


func _buy(index: int) -> void:
	if game.offers[index]["kind"] == "weapon" and "" not in game.weapons:
		_replacement = index
		_message = "武器槽已满。选择要替换的武器，或取消换装。"
		_refresh()
		return
	_complete_buy(index, -1)


func _replace(slot: int) -> void:
	_complete_buy(_replacement, slot)


func _complete_buy(index: int, slot: int) -> void:
	_message = "已购买。" if game.buy_offer(index, slot) else "当前无法购买，请确认材料与装备槽。"
	_replacement = -1
	_refresh()


func _cancel_replacement() -> void:
	_replacement = -1
	_message = "已取消换装。"
	_refresh()


func _heal() -> void:
	_message = "已恢复生命。" if game.heal() else "当前无法使用补给。"
	_refresh()
