extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Regions = preload("res://scripts/region_catalog.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	_verify_armorbreaker()
	_verify_grooved_pebble()
	_verify_forked_bone()
	_verify_leaf_charm()
	_verify_root_knot()
	for id in ["armor_grit", "grooved_stone", "forked_bone", "leaf_sigil", "branch_knot"]:
		_check(Catalog.ITEMS.has(id) and int(Catalog.item_data(id).max_stacks) == 1, "Control item keeps its unique stock ID: " + id)
	print("Control items: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)


func _hunt(loadout: Array[String], item: String, region: int = 0) -> Combat:
	var hunt := Combat.new()
	hunt.rng.seed = 16331
	hunt.start(0, region)
	hunt._spawn_in = INF
	hunt.hazards.clear()
	hunt.weapons.fill("")
	for index in range(loadout.size()):
		hunt.weapons[index] = loadout[index]
		hunt.weapon_levels[index] = 1
	hunt.owned_items.append(item)
	hunt._rebuild_stats()
	return hunt


func _spawn(hunt: Combat, offset: Vector2, kind: int = Combat.EnemyKind.BOAR) -> Combat.Enemy:
	hunt._spawn_enemy(hunt.player.position + offset, kind)
	return hunt.enemies.back()


func _verify_armorbreaker() -> void:
	var hunt := _hunt(["hammer", "spear"], "armor_grit")
	var armored := _spawn(hunt, Vector2(44.0, 0.0), Combat.EnemyKind.ELITE_HORNBACK)
	var ordinary := _spawn(hunt, Vector2(40.0, 28.0))
	hunt._weapon_cooldowns[1] = 10.0
	var hammer_damage := int(Catalog.WEAPONS.hammer.damage)
	hunt._fire(0.2)
	_check(armored.hp == armored.max_hp - hammer_damage and armored.fracture_slot == 0
		and armored.fracture_until > hunt._wave_elapsed and is_zero_approx(ordinary.fracture),
		"Only a thick-armor target receives the hammer's short mark.")
	var armor_hp := armored.hp
	hunt._weapon_cooldowns[0] = 0.0
	hunt._fire(STEP)
	_check(armor_hp - armored.hp == hammer_damage and armored.fracture_slot == 0,
		"A second hit from the same hammer still deals ordinary damage and leaves the mark.")
	armor_hp = armored.hp
	armored.burn_damage = 5
	armored.burn_left = 0.45
	hunt._update_burns(STEP)
	_check(armor_hp - armored.hp == 5 and armored.fracture_slot == 0, "Burn ticks cannot spend a different weapon's mark.")
	armor_hp = armored.hp
	hunt._weapon_cooldowns[1] = 0.0
	hunt._fire(STEP)
	var spear_damage := int(Catalog.WEAPONS.spear.damage)
	_check(armor_hp - armored.hp == roundi(spear_damage * 1.24) and is_zero_approx(armored.fracture),
		"A spear in another equipped slot spends the mark for one amplified hit.")
	armor_hp = armored.hp
	hunt._weapon_cooldowns[1] = 0.0
	hunt._fire(STEP)
	_check(armor_hp - armored.hp == spear_damage, "Later hits do not receive the spent bonus.")

	hunt = _hunt(["hammer", "spear"], "armor_grit")
	armored = _spawn(hunt, Vector2(52.0, 0.0), Combat.EnemyKind.ELITE_HORNBACK)
	hunt._weapon_cooldowns[1] = 10.0
	hunt._fire(0.2)
	hunt._wave_elapsed = armored.fracture_until + STEP
	hunt._weapon_cooldowns[1] = 0.0
	armor_hp = armored.hp
	hunt._fire(STEP)
	_check(armor_hp - armored.hp == spear_damage, "A mark that ran out before the follow-up grants no bonus.")


func _verify_grooved_pebble() -> void:
	for already_slowed in [false, true]:
		var hunt := _hunt(["sling"], "grooved_stone")
		var target := _spawn(hunt, Vector2(94.0, 0.0))
		target.slowed = 0.15 if already_slowed else 0.0
		hunt._fire(0.2)
		hunt._update_projectiles(0.2)
		_check(target.hp == target.max_hp - int(Catalog.WEAPONS.sling.damage),
			"Grooved Pebble does not add damage to the sling attack.")
		_check((target.deep_slowed > 0.0) == already_slowed,
			"Grooved Pebble makes a slow stronger only if the target was slowed before impact.")
		if already_slowed:
			var before := target.position
			hunt.step(STEP, Vector2.ZERO)
			_check(absf(target.position.distance_to(before) - target.speed * Combat.DEEP_SLOW_SPEED * STEP) < 0.001,
				"The extra slow reduces actual movement, beyond the base slow.")
			hunt.weapons.fill("")
			target.slowed = 100.0
			for _tick in range(42):
				hunt.step(STEP, Vector2.ZERO)
			before = target.position
			hunt.step(STEP, Vector2.ZERO)
			_check(is_zero_approx(target.deep_slowed) and absf(target.position.distance_to(before) - target.speed * 0.55 * STEP) < 0.001,
				"After the added slow ends, the original slow continues at its normal speed.")


func _verify_forked_bone() -> void:
	var limit := int(Catalog.WEAPONS.spear.pierce) + 1
	for shortened in [false, true]:
		var hunt := _hunt(["spear"], "forked_bone")
		var line: Array[Combat.Enemy] = []
		for index in range(limit - int(shortened)):
			line.append(_spawn(hunt, Vector2(65.0 + index * 40.0, 0.0)))
		hunt._fire(0.2)
		for index in range(line.size()):
			_check((line[index].staggered > 0.0) == (not shortened and index == line.size() - 1),
				"Forked Bone staggers only the final surviving beast of a filled spear strike.")
		if not shortened:
			var last := line.back() as Combat.Enemy
			var before := last.position
			hunt.step(STEP, Vector2.ZERO)
			_check(last.position.is_equal_approx(before), "The final target briefly loses movement while staggered.")


func _verify_leaf_charm() -> void:
	var hunt := _hunt(["axe"], "leaf_sigil", 3)
	var offsets: Array[Vector2] = [Vector2(47, -23), Vector2(83, -20), Vector2(74, 23), Vector2(68, 0)]
	var herd: Array[Combat.Enemy] = []
	for offset in offsets:
		herd.append(_spawn(hunt, offset, Regions.Kind.ROCK_SHEEP))
	hunt._fire(0.2)
	for index in range(3):
		var motion := herd[index].position - (hunt.player.position + offsets[index])
		_check(motion.length() >= 12.9 and motion.dot(offsets[index] - offsets[3]) > 0,
			"Each surviving outer beast is pushed outward from the center of its group.")
	_check(herd[3].position.is_equal_approx(hunt.player.position + offsets[3]), "A beast inside the group stays in place.")

	hunt = _hunt(["axe"], "leaf_sigil", 3)
	var small_one := _spawn(hunt, Vector2(45.0, -11.0), Regions.Kind.ROCK_SHEEP)
	var small_two := _spawn(hunt, Vector2(72.0, 17.0), Regions.Kind.ROCK_SHEEP)
	_spawn(hunt, Vector2(80.0, 0.0), Regions.Kind.COPPER_LIZARD)
	hunt._fire(0.2)
	_check(small_one.position.is_equal_approx(hunt.player.position + Vector2(45, -11))
		and small_two.position.is_equal_approx(hunt.player.position + Vector2(72, 17)),
		"Two small beasts and a large elite do not qualify as a group of small beasts.")


func _verify_root_knot() -> void:
	var blocked := _hunt(["bramble"], "branch_knot", 1)
	var root := Rect2(420, 250, 130, 86)
	blocked._add_hazard(Rect2(root.position / blocked.size, root.size / blocked.size), "roots", 0.0)
	blocked.player.position = Vector2(444, 236)
	for _tick in range(8):
		blocked.step(STEP, Vector2.RIGHT)
	var at := blocked.player.position
	var progress := blocked._branch_knot_travel
	_check(progress > 0.0 and progress < Combat.BRANCH_CORNER_TRAVEL, "The blocked fixture first walks part of the root edge.")
	for _tick in range(40):
		blocked.step(STEP, Vector2.DOWN)
	_check(blocked.player.position.is_equal_approx(at) and not blocked._branch_knot_ready
		and blocked._branch_knot_bank == -1 and is_equal_approx(blocked._branch_knot_travel, progress),
		"Holding input into an impassable root edge ends the corner approach and adds no distance.")

	for terrain in ["roots", "fissure"]:
		var hunt := _hunt(["bramble"], "branch_knot", 1 if terrain == "roots" else 3)
		var rect := Rect2(420, 250, 130, 86)
		hunt._add_hazard(Rect2(rect.position / hunt.size, rect.size / hunt.size), terrain, 0.0)
		hunt.player.position = Vector2(444, 231)
		for _tick in range(50):
			if hunt.player.position.x >= rect.end.x + 17.0:
				break
			hunt.step(STEP, Vector2.RIGHT)
		_check(not hunt._branch_knot_ready, "Walking along only one " + terrain + " edge does not charge Root Knot.")
		for _tick in range(15):
			if hunt._branch_knot_ready:
				break
			hunt.step(STEP, Vector2.DOWN)
		_check(hunt._branch_knot_ready, "Continuous movement around the same " + terrain + " corner charges Root Knot.")
		hunt.step(0.15, Vector2.ZERO)
		_check(hunt._branch_knot_ready and hunt.zones.is_empty(), "A charged Root Knot waits for a real cast.")
		_spawn(hunt, Vector2(74.0, 0.0))
		hunt.step(STEP, Vector2.ZERO)
		var base_radius := float(Catalog.WEAPONS.bramble.radius)
		_check(hunt.zones.size() == 1 and is_equal_approx(hunt.zones[0].radius, base_radius + 24.0)
			and not hunt._branch_knot_ready, "The next Bramble cast consumes Root Knot once for its actual zone radius.")
		hunt._weapon_cooldowns[0] = 0.0
		hunt.step(STEP, Vector2.ZERO)
		_check(hunt.zones.size() == 2 and is_equal_approx(hunt.zones[1].radius, base_radius),
			"The second Bramble cast has ordinary coverage until the knot is charged again.")
