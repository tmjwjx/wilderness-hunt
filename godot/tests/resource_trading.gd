extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	_verify_sale_and_restore()
	_verify_price_order()
	_verify_legacy()
	_verify_invalid_receipts()
	print("Resource trading: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)


func _camp() -> Combat:
	var hunt := Combat.new()
	hunt.rng.seed = 84615
	hunt.start()
	hunt._enter_camp()
	hunt.materials = 200
	return hunt


func _offer(id: String, kind: String, price: int) -> Dictionary:
	return {"id": id, "kind": kind, "price": price, "purchased": false}


func _stock(hunt: Combat, bag_price: int) -> void:
	hunt.offers.assign([
		_offer("material_bag", "item", bag_price),
		_offer("resource_scale", "item", 9),
		_offer("axe", "weapon", 6),
		_offer("spear", "weapon", 7),
	])
	hunt._write_checkpoint()


func _verify_sale_and_restore() -> void:
	var hunt := _camp()
	_stock(hunt, 7)
	var base_pickup := hunt.player.pickup
	_check(hunt.buy_offer(0) and hunt.player.pickup == base_pickup + 24.0, "Purchased resources add their normal effects.")
	_check(hunt.resource_sell_value("material_bag") == 2 and hunt.buy_offer(2), "Paid price sets the basic resource refund.")
	var weapon_refund := hunt.sell_value(1)
	_check(hunt.buy_offer(1) and hunt.sell_value(1) == weapon_refund, "New Rope Scale leaves weapon resale unchanged.")
	var quote := hunt.resource_sell_value("material_bag")
	_check(quote == 5 and quote < 7, "Rope Scale improves the refund within the amount actually paid.")
	var saved := hunt.snapshot()
	_check(not hunt.sell_resource("material_bag", quote - 1) and hunt.snapshot() == saved,
		"A stale quote cannot trigger a sale, change the bag or credit materials.")
	_check(hunt.sell_resource("material_bag", quote) and hunt.player.pickup == base_pickup
		and hunt.materials == saved.materials + quote, "Selling one resource removes the passive and credits exactly once.")
	var sold := hunt.snapshot()
	_check(sold.offers[0].purchased and sold.offers[0].resold
		and sold.camp_economy.spent == saved.camp_economy.spent, "The receipt stays closed and selling cannot erase camp spending.")
	var resumed := Combat.new()
	_check(resumed.restore(sold) and resumed.snapshot() == sold, "The sold receipt and balance survive restarting in the same shop.")
	_check(not resumed.sell_resource("material_bag") and not resumed.buy_offer(0)
		and resumed.snapshot() == sold, "Restarting cannot double-pay the refund or reopen the receipt.")
	_check(resumed.refresh_offers() and resumed.offers.any(func(offer: Dictionary):
		return offer.id == "material_bag" and offer.purchased and offer.get("resold", false)
	), "Refreshing stock cannot reopen a purchased and resold offer.")
	_check(resumed.continue_hunt() and resumed.resource_sell_value("material_bag") < 0
		and resumed.snapshot().offers.is_empty(), "Leaving camp clears its receipt and keeps the wave snapshot valid.")


func _verify_price_order() -> void:
	var hunt := _camp()
	_stock(hunt, 7)
	_check(hunt.buy_offer(0) and hunt.continue_hunt(), "First purchased bag persists to the next wave.")
	hunt._enter_camp()
	_stock(hunt, 21)
	_check(hunt.buy_offer(0) and hunt.owned_items.count("material_bag") == 2, "A second stack unit retains its distinct purchase price.")
	var resumed := Combat.new()
	_check(resumed.restore(hunt.snapshot()) and resumed.resource_sell_value("material_bag") == 2, "A restored stack sells the oldest priced unit first.")
	_check(resumed.sell_resource("material_bag", 2) and resumed.owned_items.count("material_bag") == 1
		and resumed.resource_sell_value("material_bag") == 6, "One sale leaves the other unit and its basis intact.")
	_check(resumed.sell_resource("material_bag", 6) and not resumed.owned_items.has("material_bag"),
		"The final unit uses its own paid price on resale.")

	hunt = _camp()
	_stock(hunt, 2)
	_check(hunt.buy_offer(1) and hunt.buy_offer(0) and hunt.resource_sell_value("material_bag") == 1,
		"A marked-down resource never returns its cost or more.")


func _verify_legacy() -> void:
	var hunt := _camp()
	_stock(hunt, 7)
	_check(hunt.buy_offer(2), "The legacy fixture equips a second weapon.")
	var normal_quote := hunt.sell_value(1)
	var old := hunt.snapshot()
	old.owned_items = ["material_bag", "rope_scale"]
	old.erase("resource_costs")
	var resumed := Combat.new()
	_check(resumed.restore(old) and resumed.owned_items == old.owned_items, "An older checkpoint without price receipts restores.")
	_check(resumed.resource_sell_value("material_bag") < 0 and not resumed.sell_resource("material_bag"),
		"A legacy item without a paid price cannot be turned into a refund.")
	_check(resumed.sell_value(1) == normal_quote + 3 and not resumed.buy_offer(1),
		"Legacy Rope Scale retains its weapon refund and shares the unique limit with the new one.")
	_check(resumed.buy_offer(0) and resumed.sell_resource("material_bag") and resumed.owned_items.count("material_bag") == 1,
		"Sell the newly receipted unit while preserving the unpriced legacy unit.")
	_check(Catalog.ITEMS.size() == 48 and not Catalog.ITEMS.has("rope_scale"), "The active list offers only the new scale.")


func _verify_invalid_receipts() -> void:
	var hunt := _camp()
	_stock(hunt, 7)
	_check(hunt.buy_offer(0), "The validation fixture buys a real resource.")
	for costs in [
		{"material_bag": [7, 7]},
		{"material_bag": [1001]},
		{"material_bag": [0]},
		{"material_bag": ["7"]},
		{"axe": [6]},
	]:
		var bad := hunt.snapshot()
		bad.resource_costs = costs
		_check(not Combat.is_valid_snapshot(bad), "Reject an invalid price receipt: %s" % str(costs))
	var bad := hunt.snapshot()
	bad.offers[0].resold = true
	_check(not Combat.is_valid_snapshot(bad), "A resold mark cannot hide a resource that is still held.")
	bad = hunt.snapshot()
	bad.offers[1].resold = true
	_check(not Combat.is_valid_snapshot(bad), "A resold receipt must be a purchased resalable item.")
