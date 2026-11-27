extends SceneTree

const MainScene = preload("res://main.tscn")
const Combat = preload("res://scripts/combat.gd")
const Readout = preload("res://scripts/weapon_readout.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Locale = preload("res://scripts/localization.gd")
const Store = preload("res://scripts/run_store.gd")

var failures := 0
var folder := ""


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	var scene = MainScene.instantiate()
	folder = "user://loadout-decisions-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK:
		quit(1)
		return
	scene.hunt_path = folder.path_join("hunt.cfg")
	scene.profile_path = folder.path_join("progress.cfg")
	scene.preferences_path = folder.path_join("settings.cfg")
	scene.score_path = folder.path_join("score.cfg")
	scene.tutorial_path = folder.path_join("tutorial.cfg")
	root.add_child(scene)
	scene.set_physics_process(false)
	scene._set_volume(0)
	scene._set_music_volume(0)
	await process_frame
	scene._start_game(2, 0, 0)
	_check(scene.get_node("%GuideTactic").is_visible_in_tree(), "A new Forager sees a specific way to use the starter.")
	scene.get_node("%GuideAction").pressed.emit()

	var game: Combat = scene.game
	var slot := scene.get_node("%EquipmentMark1").get_parent() as Button
	var empty := scene.get_node("%EquipmentMark2").get_parent() as Button
	_check(not slot.disabled and empty.disabled, "Equipped and empty slots have different activation states.")
	slot.pressed.emit()
	var loadout = scene._loadout
	_check(loadout.visible and game.phase == Combat.Phase.PAUSE and loadout._effects.visible,
		"Clicking a populated slot pauses and opens the weapon behavior.")
	_check(loadout._numbers.text == Readout.stats_line(game.weapon_passive_stats(0)), "Inspection uses current combat values.")
	_click_key(KEY_ESCAPE)
	_check(not loadout.visible and game.phase == Combat.Phase.PLAY, "Close restores a hunt paused by inspection.")
	game.toggle_pause()
	scene.get_node("%PauseLoadout").pressed.emit()
	_check(loadout.visible, "Pause provides a focusable inspection entry.")
	_click_key(KEY_ESCAPE)
	_check(not loadout.visible and game.phase == Combat.Phase.PAUSE
		and root.gui_get_focus_owner() == scene.get_node("%PauseLoadout"), "Close returns to the original pause page and focus.")
	game.toggle_pause()

	game._enter_camp()
	game.materials = 95
	game.offers.assign([{"id": "spear", "kind": "weapon", "price": 8, "purchased": false}])
	var camp = scene.camp
	camp.present(game)
	var before := game.weapon_passive_stats(0)
	var next := game.weapon_preview("bramble", 2, 0)
	_check(_text_in(camp._gear, Readout.compare(before, next)), "The equipped weapon shows its exact next upgrade.")
	camp._upgrade_weapon(0)
	_check(game.weapon_passive_stats(0) == next, "Buying the upgrade matches the preview.")
	game.weapons.assign(["bramble", "sling", "axe", "hammer"])
	game.weapon_levels.assign([2, 1, 1, 1])
	camp.present(game)
	camp._buy(0)
	var balance := game.materials
	_check(camp._slots.size() == 4 and not camp._slots[0].disabled, "All held slots can be compared before replacing.")
	var prior := game.weapons.duplicate()
	var previous_stats := game.weapon_passive_stats(0)
	var expected := game.weapon_preview("spear", 1, 0)
	var actual_cost := game.weapon_purchase_cost(0, 0)
	_check(_text_in(camp._stock, Readout.compare(previous_stats, expected, true)), "A replacement compares the selected outgoing weapon.")
	_check(camp._swap_effect.text.contains(Readout.effect_line(previous_stats))
		and camp._swap_effect.text.contains(Readout.effect_line(expected)), "A replacement explains both the outgoing zone and incoming line.")
	var second_expected := game.weapon_preview("spear", 1, 1)
	camp._slots[1].focus_entered.emit()
	_check(_text_in(camp._stock, Readout.compare(game.weapon_passive_stats(1), second_expected, true)),
		"Moving focus compares the second weapon without buying.")
	camp._cancel_replacement()
	_check(game.weapons == prior and game.materials == balance and not game.offers[0].purchased,
		"Cancel leaves inventory, price and offer intact.")
	camp._buy(0)
	camp._slots[0].pressed.emit()
	_check(game.weapons[0] == "spear" and game.materials == balance - actual_cost
		and game.weapon_passive_stats(0) == expected and game.offers[0].purchased, "A confirmed swap matches the selected quote and combat values.")

	_check(Store.begin_update(scene.hunt_path) == OK, "Simulate a temporarily busy checkpoint.")
	camp._request_sell(0)
	_check(camp._sell_dialog.visible, "Sale opens its confirmation.")
	scene._request_quit()
	_check(not camp._sell_dialog.visible and scene._confirmation.visible,
		"Quit with a failed save replaces the sale prompt without stacking exclusive windows.")
	_check(game.weapons[0] == "spear" and game.materials == balance - actual_cost,
		"Closing over a sale prompt does not sell anything.")
	scene._confirmation.hide()
	Store.end_update(scene.hunt_path)
	scene._save_checkpoint()

	game._begin_wave()
	game.damage_taken[0] = 20
	game._finish(Combat.Phase.LOST, &"lose")
	_check(scene.get_node("%ResultTactic").is_visible_in_tree() and not scene.get_node("%NextDifficulty").visible,
		"A loss offers advice but not a locked difficulty.")
	scene._start_game(2, 0, 0)
	game._finish(Combat.Phase.WON, &"win")
	var next_action := scene.get_node("%NextDifficulty") as Button
	_check(next_action.is_visible_in_tree(), "A recorded normal victory offers the next unlocked difficulty.")
	next_action.pressed.emit()
	_check(game.phase == Combat.Phase.PLAY and game.difficulty_index == 1, "The follow-up starts a real Hard hunt in the same region.")

	game._enter_camp()
	game.materials = 100
	game.offers.assign([{"id": "exchange_bones", "kind": "item", "price": 9, "purchased": false},
		{"id": "axe", "kind": "weapon", "price": 6, "purchased": false}])
	_check(game.buy_offer(0), "Buy the fixture replacement discount.")
	var discount := game.weapon_purchase_cost(1, 0)
	game.materials = discount
	camp.present(game)
	var offer_button: Button = camp._offer_buttons[1]
	var insertion := game.weapon_preview("axe", 1, 1)
	_check(offer_button.text == scene.tr("选槽 · %d 材料起") % discount
		and _text_in(offer_button.get_parent(), Readout.stats_line(insertion, false))
		and not _text_in(offer_button.get_parent(), Readout.stats_line(insertion)),
		"An open slot does not make its attack interval part of a discounted replacement quote.")
	offer_button.pressed.emit()
	_check(camp._slots.size() == 4 and not camp._slots[0].disabled and camp._slots[1].disabled and not game.offers[1].purchased,
		"A cheaper replacement is available even with an open slot, with no automatic purchase.")
	if not camp._slots.is_empty():
		camp._slots[0].pressed.emit()
	_check(game.weapons[0] == "axe" and game.weapons[1].is_empty() and game.materials == 0,
		"The discounted choice spends exactly the quoted balance.")

	_check(game.continue_hunt(), "The modified Hard build can start its next wave.")
	scene.hunter_select.selected_region = 3
	scene.hunter_select.selected_difficulty = 0
	game._injure(game.player.hp + 100, Vector2.ZERO, 0)
	scene.get_node("%ChooseHunter").pressed.emit()
	var picker = scene.hunter_select
	_check(picker.visible and picker.selected_hunter == 2 and picker.selected_region == 0 and picker.selected_difficulty == 1
		and picker._choices[2].has_focus(), "Choosing another hunter keeps the just-played ground and difficulty.")
	picker._regions[0].pressed.emit()
	_check(picker.selected_difficulty == 1, "Confirming the same ground keeps Hard selected.")
	picker._select_region(1)
	picker._start.pressed.emit()
	game._finish(Combat.Phase.WON, &"win")
	_check(scene.progress.hunter_available(5), "Clearing Forest unlocks its hunter.")
	scene.get_node("%ChooseHunter").pressed.emit()
	_check(picker.selected_region == 1 and picker.selected_difficulty == 0 and picker.selected_hunter == 5
		and picker._choices[5].has_focus(), "The hunter picker highlights the newly earned hunter on the same ground.")

	await _verify_weapon_labels(scene)
	await _verify_elder_trade(scene)
	root.remove_child(scene)
	scene.free()
	await process_frame
	var directory := DirAccess.open(folder)
	for file in directory.get_files():
		directory.remove(file)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
	print("Loadout decision checks: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)


func _verify_weapon_labels(scene: Control) -> void:
	root.size = Vector2i(720, 450)
	var game: Combat = scene.game
	game._enter_camp()
	game.materials = 100
	game.weapons.assign(["axe_twin", "hammer_ripple", "sling", "dart"])
	game.weapon_levels.assign([1, 1, 1, 1])
	var camp = scene.camp
	for language in ["zh_CN", "en"]:
		Locale.set_language(language)
		for id in Catalog.WEAPONS:
			var stats := game.weapon_preview(id, 1, 0)
			var effect := Readout.effect_line(stats)
			_check(not effect.is_empty() and not "%" in effect
				and (language != "en" or effect.unicode_at(0) < 128), "%s has a formatted attack profile in %s." % [id, language])
		game.offers.assign([{"id": "hammer_ripple", "kind": "weapon", "price": 17, "purchased": false},
			{"id": "bramble_pod", "kind": "weapon", "price": 10, "purchased": false}])
		camp.present(game)
		await process_frame
		await process_frame
		for index in range(camp._offer_buttons.size()):
			var button := camp._offer_buttons[index] as Button
			button.grab_focus()
			await process_frame
			var id: String = game.offers[index].id
			var effect := Readout.effect_line(game.weapon_preview(id, 1, game.weapons.find("")))
			_check(_text_in(button.get_parent(), effect) and camp._stock_scroll.get_global_rect().encloses(button.get_global_rect()),
				"%s attack profile and purchase action are reachable at the smallest window in %s." % [id, language])
			for child in button.get_parent().get_children():
				if child is Label:
					_check(child.get_line_count() == child.get_visible_line_count(),
						"%s weapon text fits its card in %s." % [id, language])

		camp._buy(1)
		camp._slots[1].grab_focus()
		await process_frame
		await process_frame
		var before := game.weapon_passive_stats(1)
		var after := game.weapon_preview("bramble_pod", 1, 1)
		var bounds: Rect2 = camp._stock_scroll.get_global_rect()
		_check(camp._swap_effect.text.contains(Readout.effect_line(before))
			and camp._swap_effect.text.contains(Readout.effect_line(after))
			and camp._swap_effect.get_visible_line_count() == camp._swap_effect.get_line_count()
			and bounds.encloses(camp._swap_effect.get_global_rect())
			and bounds.encloses(camp._swap_price.get_global_rect()), "Both attack profiles and the final price fit in %s." % language)
		camp._cancel_replacement()


func _verify_elder_trade(scene: Control) -> void:
	var camp = scene.camp
	root.size = Vector2i(720, 450)
	for language in ["zh_CN", "en"]:
		Locale.set_language(language)
		var hunt := Combat.new()
		var elder := Catalog.HUNTERS.find_custom(func(hunter: Dictionary): return hunter.id == "elder_tracker")
		hunt.start(elder)
		hunt._enter_camp()
		hunt.weapons.assign(["spear_fast", "spear", "sling", ""])
		hunt.weapon_levels.assign([1, 2, 3, 0])
		hunt.materials = 80
		hunt.offers.assign([{"id": "axe", "kind": "weapon", "price": 9, "purchased": false}])
		camp.present(hunt)
		var effect := Readout.retained_interval_line(hunt.retained_weapon_intervals("axe", 3))
		var direct_button: Button = camp._offer_buttons[0]
		_check(not effect.is_empty() and _text_in(direct_button.get_parent(), effect)
			and direct_button.text == scene.tr("购买 · %d 材料") % 9,
			language + " adding a new family to a free slot previews its effect on the existing kit")

		hunt.weapons[3] = "dart"
		hunt.weapon_levels[3] = 1
		camp.present(hunt)
		camp._offer_buttons[0].pressed.emit()
		var pace := hunt.retained_weapon_intervals("axe", 1)
		var slower := hunt.retained_weapon_intervals("spear", 2)
		_check(pace.size() == 3 and not pace.has(1) and slower[0].y > slower[0].x,
			"Removing a unique family slows retained weapons and replacing a duplicate with a new family speeds them up.")
		camp._slots[1].grab_focus()
		await process_frame
		await process_frame
		_check(camp._swap_kit.visible and camp._swap_kit.text == Readout.retained_interval_line(pace)
			and camp._swap_slot.text.ends_with(scene.tr(" · %d 级") % 2)
			and camp._stock_scroll.get_global_rect().encloses(camp._swap_kit.get_global_rect())
			and camp._stock_scroll.get_global_rect().encloses(camp._swap_price.get_global_rect()),
			language + " the retained intervals and final price fit the smallest comparison view")
		camp._slots[2].grab_focus()
		_check(not camp._swap_kit.visible and hunt.materials == 80 and hunt.weapons[0] == "spear_fast",
			"Changing focus recomputes the preview without changing the trade or equipment.")
		camp._slots[1].pressed.emit()
		_check(hunt.materials == 71 and hunt.weapons[1] == "axe" and hunt.weapon_levels[1] == 1
			and hunt.continue_hunt(), "Confirming the selected slot pays the quoted price and starts the next wave.")
		hunt._spawn_enemy(hunt.player.position + Vector2.RIGHT * 78.0, Catalog.EnemyKind.ELITE_HORNBACK)
		hunt._fire(0.2)
		for slot in pace:
			_check(is_equal_approx(hunt._weapon_cooldowns[slot], pace[slot].y),
				language + " the next real attack uses the advertised retained interval")


func _text_in(node: Node, caption: String) -> bool:
	if node is Label and caption in node.text:
		return true
	for child in node.get_children():
		if _text_in(child, caption):
			return true
	return false


func _click_key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", label)
