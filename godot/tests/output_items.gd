extends SceneTree

const Catalog = preload("res://scripts/hunt_catalog.gd")
const Combat = preload("res://scripts/combat.gd")

var _failures := 0


func _initialize() -> void:
	_verify_family_bonuses()
	_verify_pointed_flint()
	_verify_bone_edge()
	_verify_maul_mark()
	_verify_unique_and_legacy_items()
	print("Output item checks: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _verify_family_bonuses() -> void:
	var hunt := _hunt(["hard_stone", "hard_stone", "light_sling", "light_sling", "binding"], ["sling", "dart", "spear", "hammer"])
	var target := _place_target(hunt, Vector2(65, 0))
	hunt._fire(0.2)
	_check(hunt.projectiles.size() == 2, "the sling and dart both fire")
	if hunt.projectiles.size() == 2:
		_check(hunt.projectiles[0].damage == roundi(_damage("sling") * 1.24)
			and hunt.projectiles[1].damage == roundi(_damage("dart") * 1.24), "Hardstone stacks on slings and darts")
	_check(_lost_hp(target) == _damage("spear") + _damage("hammer"), "Hardstone leaves spear and maul damage unchanged")
	for slot in range(hunt.weapons.size()):
		var weapon := hunt.weapons[slot]
		var multiplier: float = [1.22, 1.0, 1.0, 1.17][slot]
		_check(is_equal_approx(hunt._weapon_cooldowns[slot], float(Catalog.WEAPONS[weapon].interval) / multiplier),
			"only Light Sling Cord and Maul Binding change their respective family cooldowns: %s" % weapon)


func _verify_pointed_flint() -> void:
	var hunt := _hunt(["sharp_stone"], ["sling", "dart"])
	_place_target(hunt, Vector2(110, 0))
	hunt._fire(0.2)
	_check(_passes(hunt) == [1, 1], "a near sling throw and a dart leave the new charge intact")
	hunt.enemies.clear()
	hunt.projectiles.clear()
	var first := _place_target(hunt, Vector2(315, 0))
	var second := _place_target(hunt, Vector2(390, 0))
	hunt._fire(0.5)
	_check(_passes(hunt) == [2, 1], "the first qualifying stone gains one pass while dart pierce stays unchanged")
	for tick in range(33):
		hunt._update_projectiles(0.02)
	_check(_lost_hp(first) > 0 and _lost_hp(second) > 0, "the charged stone actually hits both targets")
	hunt.projectiles.clear()
	hunt._fire(0.5)
	_check(_passes(hunt) == [1, 1], "later distant throws in the same wave are ordinary")

	hunt.weapons.assign(["sling_pair", "sling", "", ""])
	hunt._begin_wave(false, false)
	hunt.hazards.clear()
	_place_target(hunt, Vector2(315, 0))
	hunt._fire(0.2)
	_check(_passes(hunt) == [2, 1, 1], "the next wave restores one pass to only one stone across multi-shot slings and slots")


func _verify_bone_edge() -> void:
	var hunt := _hunt(["bone_edge", "bone_edge"], ["spear"])
	var rear := _place_target(hunt, Vector2(190, 0))
	var front := _place_target(hunt, Vector2(65, 0))
	var middle := _place_target(hunt, Vector2(125, 0))
	hunt._fire(0.2)
	var damage := _damage("spear")
	_check(_lost_hp(front) == damage, "first target keeps normal spear damage")
	_check(_lost_hp(middle) == roundi(damage * 1.36) and _lost_hp(rear) == roundi(damage * 1.36),
		"Bone Edge stacks on every later thrust hit in spatial order")


func _verify_maul_mark() -> void:
	var hunt := _hunt(["hammer_rune"], ["hammer"])
	var far := _place_target(hunt, Vector2(-85, 0), Combat.EnemyKind.HORNBACK)
	var near := _place_target(hunt, Vector2(64, 0), Combat.EnemyKind.HORNBACK)
	var soft := _place_target(hunt, Vector2(0, 45))
	hunt._fire(0.2)
	var damage := _damage("hammer")
	_check(_lost_hp(near) == roundi(damage * 1.24) and _lost_hp(far) == damage and _lost_hp(soft) == damage,
		"Maul Mark affects only the first armored target in the swing")
	hunt._fire(1.4)
	_check(_lost_hp(near) == 2 * roundi(damage * 1.24), "the mark resets for each primary swing")

	hunt = _hunt(["hammer_rune"], ["hammer_ripple"])
	_place_target(hunt, Vector2(70, 0))
	far = _place_target(hunt, Vector2(148, 0), Combat.EnemyKind.HORNBACK)
	hunt._fire(0.2)
	_check(_lost_hp(far) == 0, "the outer armored beast remains beyond the main impact")
	hunt._fire(0.3)
	_check(_lost_hp(far) == roundi(_damage("hammer_ripple") * 0.4), "the weaker aftershock does not apply Maul Mark a second time")


func _verify_unique_and_legacy_items() -> void:
	_check(Catalog.ITEMS.size() == 48 and not Catalog.ITEMS.has("horn_stone") and not Catalog.ITEMS.has("crush_rune"),
		"historical IDs leave room for the 48 active IDs")
	for id in ["sharp_stone", "hammer_rune"]:
		var hunt := _hunt([], ["sling"])
		hunt._enter_camp()
		hunt.materials = 100
		hunt.offers.clear()
		hunt._add_offer(id, "item")
		_check(hunt.buy_offer(0) and hunt.owned_items.count(id) == 1, "the modern item can be bought once: %s" % id)
		hunt.offers.clear()
		hunt._add_offer(id, "item")
		var balance := hunt.materials
		_check(not hunt.buy_offer(0) and hunt.materials == balance, "a second copy is blocked without charging: %s" % id)
		hunt.offers.clear()
		hunt._add_random_offers(Catalog.ITEMS, "item", Catalog.ITEMS.size())
		_check(not hunt.offers.any(func(offer: Dictionary) -> bool: return offer.id == id),
			"restocking excludes the owned unique item: %s" % id)

	var previous := _hunt([], ["sling"]).snapshot()
	previous.owned_items = ["horn_stone", "horn_stone", "crush_rune", "crush_rune"]
	var restored := Combat.new()
	_check(Combat.is_valid_snapshot(previous) and restored.restore(previous), "older checkpoints retain valid duplicated item IDs")
	_check(restored.player.pierce == 2 and is_equal_approx(restored._gear.family_amount("damage_scale", "hammer"), 0.48),
		"legacy duplicates keep their original stacking effects")
	_check(not restored.item_purchase_block("sharp_stone").is_empty() and not restored.item_purchase_block("hammer_rune").is_empty(),
		"historical copies also occupy the corresponding unique purchase limit")


func _hunt(items: Array[String], weapons: Array[String]) -> Combat:
	var hunt := Combat.new()
	hunt.start()
	hunt.owned_items.assign(items)
	for slot in range(weapons.size()):
		hunt.weapons[slot] = weapons[slot]
		hunt.weapon_levels[slot] = 1
	hunt._rebuild_stats()
	hunt._begin_wave(false, false)
	hunt.hazards.clear()
	return hunt


func _place_target(hunt: Combat, offset: Vector2, kind: int = Combat.EnemyKind.BOAR) -> Combat.Enemy:
	var enemy := Combat.Enemy.new(hunt.player.position + offset, kind, Catalog.enemy(kind))
	enemy.max_hp = 500
	enemy.hp = enemy.max_hp
	hunt.enemies.append(enemy)
	return enemy


func _lost_hp(enemy: Combat.Enemy) -> int:
	return enemy.max_hp - enemy.hp


func _damage(weapon: String) -> int:
	return int(Catalog.WEAPONS[weapon].damage)


func _passes(hunt: Combat) -> Array[int]:
	var values: Array[int] = []
	for projectile in hunt.projectiles:
		values.append(projectile.total_passes)
	return values


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
