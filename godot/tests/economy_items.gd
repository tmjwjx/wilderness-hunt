extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")

var _failures := 0


func _initialize() -> void:
	_verify_family_refunds()
	_verify_discount_affordability()
	_verify_ember_purse()
	_verify_route_reward()
	_verify_late_stock()
	_verify_armor_refits()
	print("Economy item checks: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _verify_family_refunds() -> void:
	var hunt := Combat.new()
	hunt.start()
	_finish_wave(hunt)
	hunt.materials = 100
	_stock(hunt, ["sling", "sling_sharp", "axe"], ["bone_clip"])
	_check(hunt.buy_offer(0) and hunt.buy_offer(3), "buy a sling before equipping Bone Clip")
	_check(hunt.weapon_purchase_cost(1, 2) == hunt.offers[1].price, "earlier purchases of a family still count in the same camp")
	var axe_cost := int(hunt.offers[2].price) - 3
	var before := hunt.materials
	_check(hunt.weapon_purchase_cost(2, 2) == axe_cost and hunt.buy_offer(2) and hunt.materials == before - axe_cost,
		"first purchase from another family refunds exactly three materials")
	var resumed := Combat.new()
	_check(resumed.restore(hunt.snapshot()) and resumed.weapon_purchase_cost(1, 3) == resumed.offers[1].price,
		"resuming the camp preserves prior family purchases")
	_check(resumed.refresh_offers() and resumed._camp_weapon_families() == ["sling", "axe"],
		"refresh keeps purchased stock and never resets the refund")
	_check(resumed.continue_hunt(), "depart the first shop")
	_finish_wave(resumed)
	_stock(resumed, ["sling_sharp", "axe_fast", "spear"], ["red_berries"])
	var new_camp_cost := int(resumed.offers[0].price) - 3
	before = resumed.materials
	_check(resumed.weapon_purchase_cost(0, 3) == new_camp_cost and resumed.buy_offer(0) and resumed.materials == before - new_camp_cost,
		"the same family can earn its first refund in the next camp")


func _verify_discount_affordability() -> void:
	var hunt := Combat.new()
	hunt.start()
	_finish_wave(hunt)
	hunt.materials = 100
	_stock(hunt, ["sling_sharp", "spear_heavy", "axe"], ["bone_clip"])
	_check(hunt.buy_offer(3), "Equip Bone Clip for the quoted replacement.")
	var quote := hunt.weapon_purchase_cost(2, 0)
	_check(quote > 0 and quote < int(hunt.offers[2].price), "The discount reduces the displayed replacement price.")
	hunt.materials = quote - 1
	hunt._write_checkpoint()
	var before_failure := hunt.snapshot()
	_check(not hunt.buy_offer(2, 0) and hunt.snapshot() == before_failure and hunt.weapons[0] == "sling"
		and not hunt.offers[2].purchased, "A failed quote check leaves the replacement, stock and checkpoint untouched.")
	hunt.materials = quote
	hunt._write_checkpoint()
	var opening := Combat.new()
	_check(opening.restore(hunt.snapshot()), "Reuse the settled offer list in a separate stock-count fixture.")
	var affordable: int = opening._trial.affordable_offers
	var unaffordable: int = opening._trial.unaffordable_stocks
	opening.phase = Combat.Phase.COLLECT
	opening._count_initial_stock()
	_check(opening.weapon_purchase_cost(2, 0) == -1 and opening._trial.affordable_offers == affordable + 1
		and opening._trial.unaffordable_stocks == unaffordable,
		"Stock counts an affordable discounted offer before camp opens, while public quotes still require trade access.")
	_check(hunt.buy_offer(2, 0) and hunt.weapons[0] == "axe" and hunt.materials == 0
		and hunt.offers[2].purchased, "The exact discounted balance is enough to replace a weapon.")
	var restored := Combat.new()
	_check(restored.restore(hunt.snapshot()) and restored.materials == 0 and restored.weapons[0] == "axe"
		and not restored.buy_offer(2, 0), "The settled quote survives the checkpoint with no second deduction.")


func _verify_ember_purse() -> void:
	var hunt := Combat.new()
	hunt.start()
	_finish_wave(hunt)
	hunt.materials = 100
	_stock(hunt, ["sling", "axe", "spear"], ["ember_purse"])
	_check(hunt.buy_offer(3) and hunt.snapshot().camp_economy.spent == 9, "buying Ember Pouch charges its price as camp spend")
	var legacy := hunt.snapshot()
	legacy.erase("camp_economy")
	var old := Combat.new()
	_check(old.restore(legacy) and old.ember_bank == 0 and old.materials == hunt.materials,
		"an earlier checkpoint preserves currency without inventing banked materials")
	_check(hunt.continue_hunt(), "depart the camp where the bag was bought")
	_finish_wave(hunt)
	_check(hunt.ember_bank == 0 and hunt.camp_ember_payout == 0, "spending over six earns no deposit")
	_stock(hunt, ["sling", "axe", "spear"], ["red_berries"], true)
	_check(hunt.buy_offer(0) and hunt.snapshot().camp_economy.spent == 6, "the exact spending boundary is saved")
	_check(hunt.continue_hunt(), "depart at the spending boundary")
	_finish_wave(hunt)
	_check(hunt.ember_bank == 4 and hunt.camp_ember_payout == 0 and hunt.camp_supply_materials == Combat.CAMP_SUPPLY,
		"a low-spend camp banks four for later without changing the current payout")
	var before_route := hunt.snapshot()
	var resumed := Combat.new()
	_check(resumed.restore(before_route) and resumed.ember_bank == 4, "reserved materials survive a camp restart")
	_check(resumed.continue_hunt(), "depart with the saved reserve")
	var wave_start := resumed.snapshot()
	_check(hunt.restore(wave_start) and hunt.ember_bank == 4, "the pre-wave snapshot preserves an unpaid reserve")
	var before := hunt.materials
	_finish_wave(hunt)
	_check(hunt.ember_bank == 0 and hunt.camp_ember_payout == 8 and hunt.materials == before + Combat.CAMP_SUPPLY + 8,
		"the first route camp pays the accumulated reserve exactly once")
	var paid := hunt.snapshot()
	_check(resumed.restore(paid) and resumed.materials == hunt.materials and resumed.camp_ember_payout == 8,
		"the credited route camp reopens with the same settled balance")
	_check(resumed.choose_route(0) and resumed.materials == hunt.materials, "choosing a route cannot pay again")
	for expected_bank in [4, 8, 8]:
		_check(resumed.continue_hunt(), "depart for an ordinary banked wave")
		_finish_wave(resumed)
		_check(resumed.ember_bank == expected_bank and resumed.camp_ember_payout == 0,
			"deposits stop at the cap without granting instant cash")
	_check(resumed.continue_hunt(), "depart toward the next route camp")
	_finish_wave(resumed)
	_check(resumed.ember_bank == 0 and resumed.camp_ember_payout == 8, "the next route camp pays at most eight")

	for field in ["spent", "ember_bank", "ember_payout", "route_reward"]:
		var invalid := paid.duplicate(true)
		invalid.camp_economy[field] = -1
		_check(not Combat.is_valid_snapshot(invalid), "negative economy field is rejected: " + field)
	var over_cap := paid.duplicate(true)
	over_cap.camp_economy.ember_bank = Combat.EMBER_BANK_LIMIT + 1
	_check(not Combat.is_valid_snapshot(over_cap), "a reserve over its limit cannot be loaded")


func _verify_route_reward() -> void:
	var hunt := Combat.new()
	hunt.start()
	for marker in range(4):
		_finish_wave(hunt)
		if marker < 3:
			_check(hunt.continue_hunt(), "advance to the first route selection camp")
	var route: Dictionary = hunt.route_options[0]
	_check(hunt.choose_route(0), "select the first valley route")
	hunt.materials = 100
	_stock(hunt, ["sling", "axe", "spear"], ["trail_stone"])
	_check(hunt.buy_offer(3) and hunt.route_challenge_enemy(hunt.wave + 1) == int(route.bonus_kind),
		"Trail Marker displays the selected route's actual favored beast")
	_check(hunt.continue_hunt(), "start the first route wave")
	_defeat(hunt, int(route.bonus_kind), 2)
	_defeat(hunt, Catalog.EnemyKind.MOUSE, 2)
	_finish_wave(hunt)
	_check(hunt.camp_route_reward == 0 and hunt.camp_supply_materials == Combat.CAMP_SUPPLY + int(route.loot_bonus),
		"two targets and other beasts still fall short, without removing the base route supply")
	_check(hunt.continue_hunt(), "start the second route wave")
	_defeat(hunt, int(route.bonus_kind), Combat.ROUTE_CHALLENGE_KILLS)
	_finish_wave(hunt)
	_check(hunt.camp_route_reward == 3 and hunt.camp_supply_materials == Combat.CAMP_SUPPLY + int(route.loot_bonus) + 3,
		"meeting the target credits three materials in the actual supply")
	var copy := Combat.new()
	_check(copy.restore(hunt.snapshot()) and copy.camp_route_reward == 3 and copy.materials == hunt.materials,
		"the route reward reloads without increasing the wallet")
	_check(copy.continue_hunt() and copy.route_challenge_enemy(copy.wave) == -1, "the challenge expires with the selected route")
	_defeat(copy, int(route.bonus_kind), Combat.ROUTE_CHALLENGE_KILLS)
	_finish_wave(copy)
	_check(copy.camp_route_reward == 0 and copy.camp_supply_materials == Combat.CAMP_SUPPLY,
		"defeating the old target outside the route pays no challenge reward")


func _verify_late_stock() -> void:
	var hunt := Combat.new()
	hunt.start()
	hunt.wave = 10
	_finish_wave(hunt)
	_check(_late_stock_matches(hunt, true, true), "both items remain available one camp before the final route settlement")
	hunt.materials = 1000
	_stock(hunt, ["sling", "axe"], ["ember_purse", "trail_stone"])
	_check(hunt.offers[1].price == roundi(6.0 * (1.0 + hunt.wave * Combat.CAMP_PRICE_GROWTH)),
		"ordinary weapon price growth is unchanged")
	_check(hunt.offers[2].price == 2 and hunt.item_purchase_block("ember_purse", 2).is_empty(),
		"the final eligible Ember Pouch leaves a margin on its one possible deposit and fits the camp budget")
	var overpriced := hunt.snapshot()
	overpriced.offers[2].price = 45
	var previous := Combat.new()
	_check(previous.restore(overpriced) and previous.offers[2].price == 45
		and previous.item_purchase_block("ember_purse", 45) == "剩余收益不足" and not previous.buy_offer(2),
		"a restored active offer keeps its old price and explains why an excessive price cannot be paid")
	previous = Combat.new()
	_check(previous.restore(hunt.snapshot()), "restore the last eligible shopping opportunity")
	previous._spend_camp_materials(5)
	_check(previous.item_purchase_block("ember_purse", 2) == "剩余收益不足",
		"spending five leaves insufficient room to pay the posted price and still qualify")
	_check(hunt.buy_offer(2), "the useful quoted Ember Pouch can still be bought in the final eligible camp")
	_check(hunt.continue_hunt(), "advance to the final route camp")
	_finish_wave(hunt)
	_check(hunt.camp_ember_payout == 4, "the last eligible purchase earns four after paying two")
	_check(hunt.choose_route(0) and _late_stock_matches(hunt, false, true),
		"Ember Pouch expires at the final route camp while Trail Marker remains useful")
	_check(hunt.continue_hunt(), "advance to the first wave on the final route")
	_finish_wave(hunt)
	_check(_late_stock_matches(hunt, false, true), "Trail Marker is still offered before the final routed wave")
	_stock(hunt, ["sling", "axe"], ["trail_stone", "red_berries"])
	_check(hunt.offers[2].price == 1 and hunt.item_purchase_block("trail_stone", 1).is_empty(),
		"the final Trail Marker has a price below its last available reward")
	_check(hunt.continue_hunt(), "advance through the final routed wave")
	_finish_wave(hunt)
	_check(_late_stock_matches(hunt, false, false), "random stock removes both expired items after the final routed wave")

	hunt.materials = 1000
	_stock(hunt, ["sling", "axe"], ["ember_purse", "trail_stone"])
	var legacy_stock := hunt.snapshot()
	var restored := Combat.new()
	_check(restored.restore(legacy_stock) and restored.offers == hunt.offers,
		"late stock written by an earlier build restores without repricing")
	_check(not restored.buy_offer(2) and not restored.buy_offer(3) and restored.snapshot() == legacy_stock,
		"expired items on a resumed shelf cannot charge or modify the checkpoint")
	var before := int(restored.trial_summary().affordable_offers)
	restored._count_initial_stock()
	_check(restored.trial_summary().affordable_offers == before + 2,
		"expired items do not count as eligible affordable stock")

	legacy_stock.erase("camp_economy")
	legacy_stock.equipment.camp_spent = true
	legacy_stock.offers[2].purchased = true
	if "ember_purse" not in legacy_stock.owned_items:
		legacy_stock.owned_items.append("ember_purse")
	_check(restored.restore(legacy_stock) and restored.snapshot() == legacy_stock and "ember_purse" in restored.owned_items,
		"an already purchased late item and its receipt remain intact")


func _verify_armor_refits() -> void:
	for region in [0, 3]:
		var hunt := Combat.new()
		hunt.rng.seed = 97501 + region
		hunt.start(0, region)
		hunt.wave = 13
		hunt.weapons.assign(["sling", "sling_pair", "dart", "axe"])
		hunt.weapon_levels.fill(3)
		hunt.materials = 160
		_finish_wave(hunt)
		var index := hunt.armor_refit_offer()
		_check(index >= 0 and hunt.offers.size() == Combat.OFFER_COUNT and hunt.offers[0].price == Combat.CAMP_SUPPLY,
			"late armored elite waves keep the cheap fallback and offer a counter to the current loadout")
		if index < 0:
			continue
		var weapon: String = hunt.offers[index].id
		var cost := hunt.weapon_purchase_cost(index, 3)
		var refresh := hunt.refresh_quote()
		_check(refresh.reserved_index == index and refresh.minimum_balance == refresh.price,
			"late refresh holds the counter without imposing the opening-camp balance requirement")
		var reopened := Combat.new()
		_check(reopened.restore(hunt.snapshot()) and reopened.armor_refit_offer() == index,
			"resuming the camp identifies the same counter without changing its stock")
		_check(reopened.refresh_offers(), "other stock can be refreshed")
		index = reopened.offers.find_custom(func(offer: Dictionary): return offer.id == weapon)
		_check(index >= 0 and reopened.weapon_purchase_cost(index, 3) == cost,
			"the same counter stays available at the quoted replacement price")
		var before := reopened.materials
		_check(reopened.buy_offer(index, 3) and reopened.weapons[3] == weapon and reopened.materials == before - cost,
			"the normal transaction can replace a fully upgraded weapon with the advertised counter")
		_check(reopened.armor_refit_offer() == -1, "the recommendation clears once a counter is equipped")
		_check(reopened.continue_hunt(), "the late setup can start the next wave normally")
		_finish_wave(reopened)
		_check(reopened.armor_refit_offer() == -1, "the boss camp does not recommend an elite counter")

	var forest := Combat.new()
	forest.start(0, 1)
	forest.wave = 13
	_finish_wave(forest)
	_check(forest.armor_refit_offer() == -1, "ordinary armored enemies do not impose a late equipment recommendation")


func _late_stock_matches(hunt: Combat, ember: bool, trail: bool) -> bool:
	hunt.offers.clear()
	hunt._add_random_offers(Catalog.ITEMS, "item", Catalog.ITEMS.size())
	var has_ember := hunt.offers.any(func(offer: Dictionary): return offer.id == "ember_purse")
	var has_trail := hunt.offers.any(func(offer: Dictionary): return offer.id == "trail_stone")
	return has_ember == ember and has_trail == trail


func _stock(hunt: Combat, weapons: Array[String], items: Array[String], starting_prices := false) -> void:
	hunt.offers.clear()
	for id in weapons:
		hunt._add_offer(id, "weapon", starting_prices)
	for id in items:
		hunt._add_offer(id, "item")
	hunt._write_checkpoint()


func _defeat(hunt: Combat, kind: int, count: int) -> void:
	var position := hunt.player.position + Vector2(180.0, 0.0)
	for index in range(count):
		hunt._spawn_enemy(position, kind)
		hunt.enemies.back().hp = 0
	hunt._remove_defeated()


func _finish_wave(hunt: Combat) -> void:
	hunt.seconds_left = 0.001
	hunt.step(0.02, Vector2.ZERO)
	hunt.step(Combat.COLLECT_TIME, Vector2.ZERO)
	_check(hunt.phase == Combat.Phase.CAMP, "finish a wave through the collection and settlement path")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
