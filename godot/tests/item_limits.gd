extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Equipment = preload("res://scripts/hunt_equipment.gd")
const Store = preload("res://scripts/run_store.gd")

const CUMULATIVE_LIMITS := {
	"hard_stone": 4, "light_sling": 4, "wrapped_hide": 4, "bone_edge": 3, "feather_string": 4, "binding": 3,
	"thorn_knot": 4, "thorn_bunch": 3, "heavy_boots": 3,
	"hide_guard": 3, "vine_plate": 3, "padded_shoulders": 3, "dried_greaves": 3,
	"running_sandals": 3, "woven_wrap": 3, "rock_salt": 4, "material_bag": 5,
}

const TERRAIN_REQUIREMENTS := {
	"heavy_boots": ["mud"], "reed_coat": ["mud"], "climbing_rope": ["mud"], "reed_root": ["mud"],
	"ginger_pill": ["mud"], "branch_knot": ["roots", "fissure"], "dried_greaves": ["fissure"],
}

var _failures := 0


func _initialize() -> void:
	_verify_catalog()
	_verify_purchase_and_refresh()
	_verify_item_context()
	_verify_stock_replacement()
	_verify_old_inventory()
	print("Item limits: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _verify_catalog() -> void:
	_check(Catalog.ITEMS.size() == 48, "The active shop still has 48 items.")
	var equipment := Equipment.new()
	for id in CUMULATIVE_LIMITS:
		var limit: int = CUMULATIVE_LIMITS[id]
		var spec := Catalog.item_data(id)
		_check(Catalog.ITEMS.has(id) and spec.get("max_stacks") == limit, "%s has the authored finite cap." % id)
		var items: Array[String] = []
		items.resize(limit - 1)
		items.fill(id)
		_check(equipment.can_add(id, items), "%s can be purchased below the cap." % id)
		items.append(id)
		_check(not equipment.can_add(id, items), "%s cannot be purchased at the cap." % id)
	for id in Catalog.ITEMS:
		if id not in CUMULATIVE_LIMITS and id not in ["red_berries", "ginger_pill"]:
			_check(Catalog.ITEMS[id].get("max_stacks") == 1, "%s remains unique." % id)
	_check(Combat.is_consumable_item("red_berries") and Combat.is_consumable_item("ginger_pill"),
		"Both consumables retain their existing purchase rules.")
	for id in ["sharp_stone", "hammer_rune", "resource_scale"]:
		var held: Array[String] = [String(Catalog.item_data(id).legacy_id)]
		_check(not equipment.can_add(id, held), "%s still shares the unique limit with its retired ID." % id)


func _verify_purchase_and_refresh() -> void:
	var hunt := _camp()
	var limit := int(CUMULATIVE_LIMITS.hard_stone)
	for count in range(1, limit + 1):
		_stock(hunt, "hard_stone")
		_check(hunt.buy_offer(0) and hunt.owned_items.count("hard_stone") == count,
			"Pay for a valid permanent stack through the shop.")
		_check(hunt.continue_hunt(), "Depart for the next camp.")
		_open_camp(hunt)
	_check(is_equal_approx(hunt._gear.amount("damage_scale", "sling"), 0.48)
		and is_equal_approx(hunt._gear.amount("damage_scale", "dart"), 0.48),
		"All purchased stacks contribute to each applicable family.")
	_stock(hunt, "hard_stone")
	var checkpoint := hunt.snapshot()
	var resumed := Combat.new()
	_check(resumed.restore(checkpoint) and resumed.item_purchase_block("hard_stone", 8) == "已达上限",
		"A legacy offer at the cap remains on its loaded shelf but cannot be purchased.")
	_check(not resumed.buy_offer(0) and resumed.snapshot() == checkpoint,
		"Reject the purchase without changing currency, receipt or checkpoint.")
	_check(resumed.refresh_offers() and not resumed.offers.any(func(offer: Dictionary): return offer.id == "hard_stone"),
		"Paid refresh removes old unpurchased stock at the cap.")
	resumed.offers.clear()
	resumed._add_random_offers(Catalog.ITEMS, "item", Catalog.ITEMS.size())
	_check(not resumed.offers.any(func(offer: Dictionary): return offer.id == "hard_stone"),
		"The full random-stock pool excludes capped items.")


func _verify_item_context() -> void:
	for region in range(Catalog.REGIONS.size()):
		var hunt := Combat.new()
		hunt.rng.seed = 95214 + region
		hunt.start(0, region)
		_open_camp(hunt)
		hunt.materials = 100
		hunt.offers.clear()
		hunt._add_random_offers(Catalog.ITEMS, "item", Catalog.ITEMS.size())
		var eligible := hunt.offers.map(func(offer: Dictionary): return String(offer.id))
		var terrain := String(hunt.region().terrain)
		for id in TERRAIN_REQUIREMENTS:
			var expected: Array = TERRAIN_REQUIREMENTS[id]
			var allowed := terrain in expected
			_check(Catalog.ITEMS[id].terrains == expected and (id in eligible) == allowed,
				"%s appears only in the intended terrain at %s." % [id, terrain])
			_stock(hunt, id)
			var previous := hunt.snapshot()
			var reopened := Combat.new()
			_check(reopened.restore(previous) and reopened.snapshot() == previous, "An old shelf keeps every original offer.")
			if allowed:
				_check(reopened.buy_offer(0), "%s can still be purchased at %s." % [id, terrain])
			else:
				_check(reopened.item_purchase_block(id) == "需要对应地形" and not reopened.buy_offer(0) and reopened.snapshot() == previous,
					"An unusable saved offer has an explanation and cannot spend materials.")
			_check(reopened.refresh_offers() and reopened.offers.all(func(offer: Dictionary):
				return offer.kind == "weapon" or terrain in TERRAIN_REQUIREMENTS.get(String(offer.id), [terrain])),
				"Refreshed inventory uses the same terrain rules.")

	var hunt := _camp()
	_stock(hunt, "jerky")
	_check(hunt.buy_offer(0), "Dried Meat can be bought while ordinary waves remain.")
	hunt = _camp()
	hunt.wave = hunt.wave_count() - 2
	_stock(hunt, "jerky")
	var before := hunt.snapshot()
	var reopened := Combat.new()
	_check(reopened.restore(before) and reopened.item_purchase_block("jerky") == "需要普通波结算"
		and not reopened.buy_offer(0) and reopened.snapshot() == before,
		"The boss camp retains a legacy Dried Meat offer while blocking a purchase without an eligible wave.")
	reopened.offers.clear()
	reopened._add_random_offers(Catalog.ITEMS, "item", Catalog.ITEMS.size())
	_check(reopened.offers.all(func(offer: Dictionary): return offer.id != "jerky"),
		"New final-wave inventory excludes Dried Meat.")


func _verify_stock_replacement() -> void:
	var hunt := _camp()
	var catalog := {}
	for id in ["heavy_boots", "hard_stone", "branch_knot", "material_bag", "running_sandals", "reed_coat", "wrapped_hide"]:
		catalog[id] = Catalog.item_data(id)
	var repaired := 0
	for sample_seed in range(16):
		var original_draw := RandomNumberGenerator.new()
		original_draw.seed = 95100 + sample_seed
		var candidates := catalog.keys()
		var picked: Array[String] = []
		for _index in range(3):
			picked.append(String(candidates.pop_at(original_draw.randi_range(0, candidates.size() - 1))))
		hunt.rng.seed = original_draw.seed
		hunt.offers.clear()
		hunt._add_random_offers(catalog, "item", 3)
		var ids := hunt.offers.map(func(offer: Dictionary): return String(offer.id))
		_check(hunt.rng.state == original_draw.state and ids.size() == 3 and ids[0] not in [ids[1], ids[2]] and ids[1] != ids[2],
			"Substitution draws the original number of tickets and produces three distinct offers.")
		if ids.size() != picked.size():
			continue
		for index in range(picked.size()):
			if TERRAIN_REQUIREMENTS.has(picked[index]):
				_check(not TERRAIN_REQUIREMENTS.has(ids[index]), "An unusable ticket is filled in the same slot with an eligible item.")
				repaired += 1
			else:
				_check(ids[index] == picked[index], "A legal card stays in its original slot.")
	_check(repaired > 0, "The sample actually exercises substitutions.")
	var stock: Array[String] = ["reed_coat"]
	hunt._fill_item_context(stock, ["thorn_bunch", "material_bag"])
	_check(stock == ["material_bag"], "Replacement prefers an item usable by the equipped hunter.")
	stock.assign(["reed_coat"])
	hunt._fill_item_context(stock, ["thorn_bunch"])
	_check(stock == ["thorn_bunch"], "An eligible item for a future weapon remains a valid fallback.")


func _verify_old_inventory() -> void:
	var hunt := _camp()
	_stock(hunt, "material_bag")
	var old := hunt.snapshot()
	var receipts := [7, 9, 11, 13, 15, 17]
	var bags: Array[String] = []
	bags.resize(receipts.size())
	bags.fill("material_bag")
	old.owned_items = bags
	old.resource_costs = {"material_bag": receipts}
	var path := OS.get_temp_dir().path_join("item-limits-old-%d.cfg" % OS.get_process_id())
	_check(Store.clear(path) == OK and Store.save(path, old) == OK, "Prepare a checkpoint with the prior uncapped inventory.")
	var resumed := Combat.new()
	_check(resumed.restore(Store.read(path)) and resumed.snapshot() == old,
		"Restore all six legacy bags and every receipt without truncating them.")
	_check(is_equal_approx(resumed.player.pickup, float(Catalog.HUNTERS[0].pickup) + 144.0),
		"Over-cap units keep their previously purchased effects.")
	_check(resumed.item_purchase_block("material_bag") == "已达上限" and not resumed.buy_offer(0),
		"An over-cap legacy inventory cannot add another stack.")
	var before := resumed.materials
	_check(resumed.resource_sell_value("material_bag") == 2 and resumed.sell_resource("material_bag", 2)
		and resumed.materials == before + 2 and not resumed.buy_offer(0),
		"Resale pays the oldest receipt and buying stays blocked at five bags.")
	_check(resumed.resource_sell_value("material_bag") == 3 and resumed.sell_resource("material_bag", 3)
		and resumed.buy_offer(0) and resumed.owned_items.count("material_bag") == 5,
		"Selling down to four reopens normal purchase without changing the resale rule.")
	_check(resumed.snapshot().resource_costs.material_bag == [11, 13, 15, 17, 8] and Combat.is_valid_snapshot(resumed.snapshot()),
		"Resale and repurchase preserve the remaining paid-price order.")
	_check(Store.clear(path) == OK, "Clean up the isolated checkpoint.")


func _camp() -> Combat:
	var hunt := Combat.new()
	hunt.rng.seed = 86400
	hunt.start()
	_open_camp(hunt)
	hunt.materials = 200
	return hunt


func _open_camp(hunt: Combat) -> void:
	hunt._enter_camp()
	if not hunt.route_options.is_empty():
		_check(hunt.choose_route(0), "Select the normal route before shopping.")


func _stock(hunt: Combat, target: String) -> void:
	hunt.offers.assign([
		{"id": target, "kind": "item", "price": 8, "purchased": false},
		{"id": "red_berries", "kind": "item", "price": 6, "purchased": false},
		{"id": "axe", "kind": "weapon", "price": 6, "purchased": false},
		{"id": "spear", "kind": "weapon", "price": 8, "purchased": false},
	])
	hunt._write_checkpoint()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
