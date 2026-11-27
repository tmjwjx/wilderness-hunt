extends SceneTree

const Camp := preload("res://scripts/camp_view.gd")
const Catalog := preload("res://scripts/hunt_catalog.gd")
const Combat := preload("res://scripts/combat.gd")
const Locale := preload("res://scripts/localization.gd")
const Store := preload("res://scripts/run_store.gd")
var _failures: Array[String] = []
var _records: Array[Dictionary] = []
var _checkpoint := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" or args.size() > 1 or (args.size() == 1 and not args[0].is_absolute_path()):
		printerr("Use a headless engine with an optional absolute receipt path.")
		quit(2)
		return
	var folder := OS.get_temp_dir().path_join("wilderness-route-fixture-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_absolute(folder) != OK:
		quit(2)
		return
	_checkpoint = folder.path_join("hunt.cfg")
	root.size = Vector2i(720, 450)
	var camp := Camp.new()
	root.add_child(camp)
	camp.size = root.content_scale_size
	for language in ["zh_CN", "en"]:
		Locale.set_language(language)
		for region in range(Catalog.REGIONS.size()):
			for completed in [4, 8, 12]:
				for option in range(Catalog.REGIONS[region].routes[completed].size()):
					await _verify_choice(camp, language, region, completed, option)
	Store.clear(_checkpoint)
	DirAccess.remove_absolute(folder)
	if args.size() == 1:
		var file := FileAccess.open(args[0], FileAccess.WRITE)
		if file == null or not file.store_string(JSON.stringify({
			"version": ProjectSettings.get_setting("application/config/version"),
			"records": _records, "failures": _failures,
		}, "  ") + "\n"):
			printerr("Could not write route evidence.")
			quit(2)
			return
		file.close()
	for problem in _failures:
		printerr(problem)
	print("Route preview checks: %d cases, %d failure(s)." % [_records.size(), _failures.size()])
	quit(0 if _failures.is_empty() and _records.size() == 48 else 1)


func _verify_choice(camp: Control, language: String, region: int, completed: int, option: int) -> void:
	var before := _failures.size()
	var game := Combat.new()
	game.rng.seed = 18601 + region * 100 + completed
	game.start(0, region)
	game.wave = completed - 1
	game.owned_items.append("trail_stone")
	if language == "en":
		game.owned_items.append_array(["exchange_bones", "bone_clip"])
		game.weapons.assign(["sling", "axe", "dart", "spear" if option == 0 else ""])
		for slot in range(game.weapons.size()):
			game.weapon_levels[slot] = 0 if game.weapons[slot].is_empty() else 1
	game._rebuild_stats()
	game._enter_camp()
	game.materials = 6 if (region + option) % 2 == 0 else 120
	camp.present(game)
	await process_frame
	await process_frame
	var route: Dictionary = game.route_options[option].duplicate(true)
	var key := "%s/%s" % [language, route.id]
	var choice := _route_button(camp._stock, option)
	if not _require(choice != null and choice.is_visible_in_tree() and not choice.disabled, key + " route button unavailable"):
		return
	choice.grab_focus()
	await process_frame
	_require(camp._stock_scroll.get_global_rect().encloses(choice.get_global_rect()), key + " focus brings the route button into view")
	var group := choice.get_parent()
	var labels := PackedStringArray()
	for node in group.find_children("*", "Label", true, false):
		var label := node as Label
		labels.append(label.text)
		_require(label.get_line_count() == label.get_visible_line_count(), key + " label wraps in the route card")
	var preview := "\n".join(labels)
	var animal := camp.tr(String(Catalog.enemy(route.bonus_kind).name))
	var weapon := camp.tr(String(Catalog.WEAPONS[route.feature_weapon].name))
	_require(preview.contains(camp.tr(String(route.name))) and preview.contains(camp.tr(String(route.approach))),
		key + " route title and approach")
	_require(preview.contains(animal) and preview.contains(weapon) and preview.contains("+%d" % route.loot_bonus),
		key + " route text disagrees with catalog effects")
	var limits: Dictionary = game.region().get("normal_spawn_limits", {})
	var limit_caption := camp.tr("%s分批入场 · 同时最多 %d 只") % [animal, limits.get(int(route.bonus_kind), 0)]
	_require(preview.contains(limit_caption) == limits.has(int(route.bonus_kind)),
		key + " route text explains the ordinary-difficulty species limit when applicable")
	if Catalog.enemy(int(route.bonus_kind)).get("shell_duration", 0.0) > 0.0:
		var template := "%s亮起护壳时，绕到背后或用长矛、岩槌破甲。"
		if Catalog.enemy(int(route.bonus_kind)).tier == "elite":
			template = "%s收壳时全身防护。先清小兽，等亮环消失再打，或添置长矛、岩槌。"
		_require(preview.contains(camp.tr(template) % animal), key + " shows the correct shell countermeasure before committing")
	_require(preview.contains(camp.tr("路标石 · 击倒 %d 只%s") % [Combat.ROUTE_CHALLENGE_KILLS, animal]),
		key + " route challenge text")
	_require(camp.get_global_rect().encloses(camp._footer.get_global_rect()), key + " footer stays reachable")
	var cache: Dictionary = route.get("field_cache", {})
	if not cache.is_empty():
		_require(preview.contains(camp.tr(String(cache.hint))) and preview.contains(camp.tr("+%d 材料") % cache.materials)
			and (int(cache.heal) == 0 or preview.contains(camp.tr("+%d 生命") % cache.heal)), key + " cache preview")
	var before_quote := game.snapshot()
	var quote := game.route_feature_quote(option)
	var advertised_price := camp.tr("本次供货 · %s · %d 材料起") % [weapon, quote]
	_require(quote > 0 and preview.contains(advertised_price) and game.snapshot() == before_quote,
		key + " price preview from live stock math does not modify the camp")
	var shortage := maxi(0, quote - game.materials)
	_require((camp.tr("还差 %d 材料") % shortage in preview) == (shortage > 0),
		key + " has a shortage warning only when materials are insufficient")
	choice.pressed.emit()
	var next := camp._footer.get_child(-1) as Button
	if not _require(game.route_options.is_empty() and not next.disabled and game.offers.size() == Combat.OFFER_COUNT
			and game.offers[0].id == route.feature_weapon and game.trial_summary().routes == [route.id], key + " route selection or featured stock"):
		return
	_require(camp._summary.text.contains(camp.tr(animal)), key + " next wave brief omits route beast")
	var costs: Array[int] = []
	for slot in range(game.weapons.size()):
		costs.append(game.weapon_purchase_cost(0, slot))
	_require(quote == costs.min(), key + " quoted price matches the best legal slot after choosing")
	if not _require(Store.save(_checkpoint, game.snapshot()) == OK, key + " writes the routed camp"):
		return
	var resumed := Combat.new()
	if not _require(resumed.restore(Store.read(_checkpoint)) and resumed.offers == game.offers and resumed.trial_summary().routes == [route.id],
			key + " saved route or stock changed during restore"):
		return
	var waves := []
	for followup in range(3):
		if not _require(game.continue_hunt() and resumed.continue_hunt(), key + " continue from routed camp failed"):
			return
		var routed := followup < 2
		var expected_pool: Array = game.region().waves[game.wave].pool.duplicate()
		if routed:
			expected_pool.append_array([route.bonus_kind, route.bonus_kind, route.bonus_kind])
		_require(game._spawn_pool(game.wave) == expected_pool and resumed._spawn_pool(resumed.wave) == expected_pool,
			key + " actual or restored beast pool differed")
		var expected_edges := Combat.HORIZONTAL_EDGES if route.spawn_axis == "horizontal" else Combat.VERTICAL_EDGES
		_require(game._preferred_spawn_edges() == (expected_edges if routed else Combat.ALL_EDGES)
			and resumed._preferred_spawn_edges() == game._preferred_spawn_edges(), key + " actual/restore entry axis")
		var drops := game.drops.filter(func(drop: Combat.Drop): return drop.route_cache)
		var restored_drops := resumed.drops.filter(func(drop: Combat.Drop): return drop.route_cache)
		var expected_drops := 1 if routed and not cache.is_empty() else 0
		if not _require(drops.size() == expected_drops and restored_drops.size() == expected_drops, key + " actual/restore cache count"):
			return
		var received := {}
		if expected_drops == 1:
			var drop: Combat.Drop = drops[0]
			var other: Combat.Drop = restored_drops[0]
			_require(drop.amount == cache.materials and drop.healing == cache.heal and drop.position.is_equal_approx(other.position)
				and drop.amount == other.amount and drop.healing == other.healing, key + " actual/restore collectible differing from preview")
			received = {"materials": drop.amount, "heal": drop.healing}
		var spawns := []
		for group_index in range(8):
			game._plan_spawn()
			resumed._plan_spawn()
			if not _require(game.spawns.size() == group_index + 1 and resumed.spawns.size() == game.spawns.size(),
					key + " seeded spawn queue differs"):
				return
			var event: Combat.Spawn = game.spawns.back()
			var replayed: Combat.Spawn = resumed.spawns.back()
			var side := _edge(event.position, game.size)
			_require(event.kind == replayed.kind and event.position.is_equal_approx(replayed.position) and event.kind in expected_pool
				and side >= 0 and (not routed or expected_edges & (1 << side) != 0), key + " spawned beast, entry side, or replay mismatch")
			spawns.append({"kind": event.kind, "edge": side})

		var stock_before := game.materials
		var next_bonus := int(route.loot_bonus) if routed else 0
		game._enter_camp()
		resumed._enter_camp()
		_require(game.materials - stock_before == Combat.CAMP_SUPPLY + next_bonus
			and resumed.materials == game.materials, key + " actual camp supply differs from preview")
		waves.append({"number": game.wave + 1, "axis_active": routed, "bonus_supply": next_bonus, "field_cache": received, "spawns": spawns})
	_records.append({"locale": language, "region": game.region().id, "selected_after_wave": completed,
		"route": route.id, "preview": preview, "has_cache": not cache.is_empty(), "featured_weapon": route.feature_weapon,
		"quote": quote, "shortage": shortage,
		"followups": waves, "ok": before == _failures.size()})


func _edge(at: Vector2, bounds: Vector2) -> int:
	if is_equal_approx(at.y, Combat.SPAWN_MARGIN):
		return Combat.SpawnEdge.TOP
	if is_equal_approx(at.y, bounds.y - Combat.SPAWN_MARGIN):
		return Combat.SpawnEdge.BOTTOM
	if is_equal_approx(at.x, Combat.SPAWN_MARGIN):
		return Combat.SpawnEdge.LEFT
	if is_equal_approx(at.x, bounds.x - Combat.SPAWN_MARGIN):
		return Combat.SpawnEdge.RIGHT
	return -1


func _route_button(stock: Control, index: int) -> Button:
	for node in stock.find_children("*", "Button", true, false):
		var button := node as Button
		for connection in button.pressed.get_connections():
			var action: Callable = connection.callable
			if action.get_method() == &"_choose_route" and action.get_bound_arguments() == [index]:
				return button
	return null


func _require(accepted: bool, problem: String) -> bool:
	if not accepted:
		_failures.append(problem)
	return accepted
