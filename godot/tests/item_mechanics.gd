extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")

var _failures := 0


func _initialize() -> void:
	_verify_ginger()
	_verify_bone_guard()
	_verify_legacy_items()
	print("Item mechanics checks: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _verify_ginger() -> void:
	var hunt := Combat.new()
	hunt.start(0, 2)
	_enter_camp(hunt)
	_offer_item(hunt, "ginger_pill")
	var balance := hunt.materials
	var price := int(hunt.offers[0].price)
	_check(hunt.buy_offer(0) and hunt.materials == balance - price, "buying a ginger pill charges its listed price")
	_check(hunt.mud_ward_prepared and not hunt.owned_items.has("ginger_pill"), "ginger is prepared as a consumable")
	_check(not hunt.buy_offer(0) and hunt.materials == balance - price, "a purchased pill cannot charge twice")

	var camp := hunt.snapshot()
	var invalid := camp.duplicate(true)
	invalid["mud_ward_prepared"] = false
	_check(not Combat.is_valid_snapshot(invalid), "purchased camp pill must retain its pending dose")
	var resumed := Combat.new()
	_check(resumed.restore(camp) and resumed.mud_ward_prepared, "camp checkout restores the pending dose")
	_check(resumed.continue_hunt(), "start the wave with a prepared dose")
	var checkpoint := resumed.snapshot()
	_check(checkpoint.mud_ward_prepared and Combat.is_valid_snapshot(checkpoint), "the wave-start checkpoint preserves the dose")

	resumed._wave_elapsed = 6.0
	resumed._update_hazards()
	var mud: Rect2 = resumed.hazards[0].rect
	resumed.player.position = mud.get_center()
	resumed.step(0.02, Vector2.ZERO)
	_check(resumed.mud_ward_prepared, "standing still in mud leaves the dose available")
	var before := resumed.player.position
	resumed.step(0.02, Vector2.RIGHT)
	_check(not resumed.mud_ward_prepared and is_equal_approx(resumed.player.position.x - before.x, resumed.player.speed * 0.02),
		"the first crossing retains full speed")
	before = resumed.player.position
	resumed.step(0.02, Vector2.RIGHT)
	_check(is_equal_approx(resumed.player.position.x - before.x, resumed.player.speed * 0.02), "the protection lasts throughout that crossing")
	resumed.player.position = Vector2(70, 70)
	resumed.step(0.02, Vector2.ZERO)
	resumed.player.position = mud.get_center()
	before = resumed.player.position
	resumed.step(0.02, Vector2.RIGHT)
	_check(is_equal_approx(resumed.player.position.x - before.x, resumed.player.speed * 0.02 * 0.68), "a second crossing slows the player")

	var replay := Combat.new()
	_check(replay.restore(checkpoint) and replay.mud_ward_prepared, "replaying the wave restores its starting conditions")
	_enter_camp(replay)
	_check(not replay.mud_ward_prepared, "an unused dose expires at the end of that wave")

	for region in range(Catalog.REGIONS.size()):
		var shop := Combat.new()
		shop.start(0, region)
		shop._add_random_offers(Catalog.ITEMS, "item", Catalog.ITEMS.size())
		var contains_ginger := shop.offers.any(func(offer: Dictionary): return offer.id == "ginger_pill")
		_check(contains_ginger == (region == 2), "random stock offers ginger only in a region with mud")


func _verify_bone_guard() -> void:
	var hunt := Combat.new()
	hunt.start()
	_enter_camp(hunt)
	_offer_item(hunt, "bone_ward")
	_check(hunt.buy_offer(0) and hunt.owned_items.count("bone_ward") == 1, "the updated charm occupies one unique ownership entry")
	_check(hunt.item_purchase_block("bone_ward") == "已达上限", "a second charm is blocked by its ownership limit")
	_check(hunt.continue_hunt(), "equip the charm in the next wave")
	_check(_hit(hunt, 19) == 19, "a small hit keeps the protection available")
	_check(_hit(hunt, 20) == 14, "the first qualifying hit is reduced by six")
	_check(_hit(hunt, 20) == 20, "the next qualifying hit uses the normal damage")
	_enter_camp(hunt)
	_check(hunt.continue_hunt() and _hit(hunt, 20) == 14, "the charge returns at the next wave")


func _verify_legacy_items() -> void:
	_check(Catalog.ITEMS.size() == 48 and not Catalog.ITEMS.has("bone_charm") and not Catalog.ITEMS.has("supply_stone"),
		"legacy items do not add entries to the active catalog")
	var hunt := Combat.new()
	hunt.start()
	hunt.owned_items.assign(["bone_charm", "supply_stone"])
	hunt._rebuild_stats()
	hunt.player.hp = hunt.player.max_hp
	hunt._write_checkpoint()
	var old := hunt.snapshot()
	old.erase("mud_ward_prepared")
	var restored := Combat.new()
	_check(restored.restore(old) and restored.player.hp == 110 and restored.player.max_hp == 110,
		"pre-update bone charm retains the life bonus and checkpoint")
	_enter_camp(restored)
	_check(restored.camp_supply_materials == Combat.CAMP_SUPPLY + 2, "legacy supply stone retains its previous income")
	_offer_item(restored, "supply_stone")
	_check(Combat.is_valid_snapshot(restored.snapshot()) and restored.buy_offer(0),
		"a legacy offer retained in a checkpoint remains tradable")


func _enter_camp(hunt: Combat) -> void:
	hunt.seconds_left = 0.001
	hunt.step(0.02, Vector2.ZERO)
	hunt.step(Combat.COLLECT_TIME, Vector2.ZERO)
	_check(hunt.phase == Combat.Phase.CAMP, "reach camp through the normal collection transition")


func _offer_item(hunt: Combat, id: String) -> void:
	hunt.materials = 100
	hunt.offers.assign([])
	for weapon in ["sling", "spear", "axe"]:
		hunt._add_offer(weapon, "weapon")
	hunt._add_offer(id, "item")
	hunt.offers.reverse()
	hunt._write_checkpoint()


func _hit(hunt: Combat, damage: int) -> int:
	hunt.player.invincible = 0.0
	var hp := hunt.player.hp
	hunt._injure(damage, Vector2.ZERO, 0)
	return hp - hunt.player.hp


func _check(success: bool, description: String) -> void:
	if not success:
		_failures += 1
		printerr("FAIL: " + description)
