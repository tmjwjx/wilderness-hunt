extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")

var _failures := 0


func _initialize() -> void:
	_verify_ember_sling()
	_verify_carved_spear()
	_verify_longbone_spear()
	_verify_shard_dart()
	_verify_feather_dart()
	_verify_sharp_sling()
	_verify_twin_sling()
	_verify_exposed_boss()
	print("Weapon targeting checks: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _verify_ember_sling() -> void:
	var hunt := _hunt("sling_ember")
	_place(hunt, Vector2.RIGHT * 70, Combat.EnemyKind.BOAR)
	_place(hunt, Vector2.LEFT * 180, Combat.EnemyKind.HORNBACK)
	_place(hunt, Vector2.DOWN * 145, Combat.EnemyKind.BOSS)
	_fire_towards(hunt, Vector2.LEFT, "Ember Sling favors tougher beasts even near a closed boss.")


func _verify_carved_spear() -> void:
	var hunt := _hunt("spear_heavy")
	var near := _place(hunt, Vector2.RIGHT * 70, Combat.EnemyKind.ELITE_BOAR)
	var armored := _place(hunt, Vector2.LEFT * 180, Combat.EnemyKind.HORNBACK)
	_fire_towards(hunt, Vector2.LEFT, "Carved Spear favors armor over the nearby elite without armor.")
	_check(near.hp == near.max_hp and armored.hp < armored.max_hp, "The armored target is actually struck.")


func _verify_longbone_spear() -> void:
	var hunt := _hunt("spear")
	var solitary := _place(hunt, Vector2(96, 0), Combat.EnemyKind.BOAR)
	var first := _place(hunt, Vector2(110, 53), Combat.EnemyKind.BOAR)
	var rear := _place(hunt, Vector2(154, 74), Combat.EnemyKind.BOAR)
	_fire_towards(hunt, hunt.player.position.direction_to(first.position), "A nearby two-beast line outranks a solitary beast.")
	_check(solitary.hp == solitary.max_hp and first.hp < first.max_hp and rear.hp < rear.max_hp,
		"The projected line actually pierces the two aligned beasts.")

	hunt = _hunt("spear")
	var threat := _place(hunt, Vector2(40, 0), Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(79, 60), Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(132, 98), Combat.EnemyKind.BOAR)
	_fire_towards(hunt, Vector2.RIGHT, "A point-blank beast outranks even a nearby aligned group.")
	_check(threat.hp < threat.max_hp, "The point-blank threat is actually struck.")

	hunt = _hunt("spear")
	_place(hunt, Vector2(90, 0), Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(221, 109), Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(225, 114), Combat.EnemyKind.BOAR)
	_fire_towards(hunt, Vector2.RIGHT, "A line outside the spear range does not steal attention.")

	hunt = _hunt("spear")
	_place(hunt, Vector2(91, 0), Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(110, 53), Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(168, 81), Combat.EnemyKind.BOAR)
	hunt.hazards.append({"kind": "roots", "active": true,
		"rect": Rect2(hunt.player.position + Vector2(139, 61), Vector2(14, 29))})
	_fire_towards(hunt, Vector2.RIGHT, "A hidden second beast across roots does not qualify a line.")

	hunt = _hunt("spear")
	_place(hunt, Vector2(91, 0), Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(110, 53), Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(151, 73), Combat.EnemyKind.BOAR)
	hunt.hazards.append({"kind": "dust", "active": true,
		"rect": Rect2(hunt.player.position - Vector2(16, 16), Vector2(32, 32))})
	_fire_towards(hunt, Vector2.RIGHT, "A second beast beyond the dust-limited sight does not qualify a line.")

	hunt = _hunt("spear_fast")
	_place(hunt, Vector2(96, 0), Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(110, 53), Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(154, 74), Combat.EnemyKind.BOAR)
	_fire_towards(hunt, Vector2.RIGHT, "The quick short spear keeps its own nearest-target behavior.")


func _verify_shard_dart() -> void:
	var hunt := _hunt("dart")
	_place(hunt, Vector2.RIGHT * 70, Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(112, 40), Combat.EnemyKind.MOUSE)
	_place(hunt, Vector2.LEFT * 125, Combat.EnemyKind.BOAR)
	_place(hunt, Vector2.DOWN * 175, Combat.EnemyKind.BOAR)
	_fire_towards(hunt, Vector2.LEFT, "Shard Dart favors the nearest outlying beast over a closer group.")

	hunt = _hunt("dart")
	_place(hunt, Vector2.RIGHT * 70, Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(115, 36), Combat.EnemyKind.MOUSE)
	_fire_towards(hunt, Vector2.RIGHT, "Shard Dart falls back to the nearest beast if none is isolated.")


func _verify_feather_dart() -> void:
	var hunt := _hunt("dart_feather")
	_place(hunt, Vector2.RIGHT * 70, Combat.EnemyKind.HORNBACK)
	_place(hunt, Vector2.LEFT * 175, Combat.EnemyKind.RAPTOR)
	_place(hunt, Vector2.DOWN * 255, Combat.EnemyKind.RAPTOR)
	_fire_towards(hunt, Vector2.LEFT, "Feather Dart favors speed and breaks equal-speed ties by distance.")


func _verify_sharp_sling() -> void:
	var hunt := _hunt("sling_sharp")
	var lone := _place(hunt, Vector2.RIGHT * 64, Combat.EnemyKind.BOAR)
	var first := _place(hunt, Vector2.LEFT * 140, Combat.EnemyKind.BOAR)
	var second := _place(hunt, Vector2.LEFT * 230, Combat.EnemyKind.BOAR)
	_fire_towards(hunt, Vector2.LEFT, "Sharp Sling lines up two beasts over a nearer single target.")
	for tick in range(15):
		hunt._update_projectiles(0.02)
	_check(first.hp < first.max_hp and second.hp < second.max_hp and lone.hp == lone.max_hp,
		"The chosen Sharp Sling shot pierces both lined-up beasts.")

	hunt = _hunt("sling_sharp")
	_place(hunt, Vector2.RIGHT * 64, Combat.EnemyKind.BOAR)
	_place(hunt, Vector2.LEFT * 140, Combat.EnemyKind.BOAR)
	_place(hunt, Vector2.LEFT * 230, Combat.EnemyKind.BOAR)
	_block_left(hunt, 175)
	_fire_towards(hunt, Vector2.RIGHT, "A beast behind roots does not count toward Sharp Sling alignment.")


func _verify_exposed_boss() -> void:
	for id in ["sling_ember", "spear_heavy", "spear", "dart", "dart_feather", "sling_sharp", "sling_pair"]:
		var hunt := _hunt(id)
		_place(hunt, Vector2.RIGHT * 65, Combat.EnemyKind.HORNBACK)
		var boss := _place(hunt, Vector2.LEFT * 185, Combat.EnemyKind.BOSS)
		boss.vulnerable = true
		_fire_towards(hunt, Vector2.LEFT, "%s favors an exposed boss." % id)

	var hunt := _hunt("dart_feather")
	_place(hunt, Vector2.RIGHT * 70, Combat.EnemyKind.BOAR)
	var boss := _place(hunt, Vector2.LEFT * 185, Combat.EnemyKind.BOSS)
	boss.vulnerable = true
	_block_left(hunt, 115)
	_fire_towards(hunt, Vector2.RIGHT, "An exposed boss behind roots does not block a valid ordinary target.")


func _verify_twin_sling() -> void:
	var hunt := _hunt("sling_pair")
	var nearest := _place(hunt, Vector2(110, 0), Combat.EnemyKind.BOAR)
	var flank := _place(hunt, Vector2(170, 100), Combat.EnemyKind.BOAR)
	var collinear := _place(hunt, Vector2(150, 19), Combat.EnemyKind.BOAR)
	var rear := _place(hunt, Vector2(-135, 65), Combat.EnemyKind.BOAR)
	_aim_pair(hunt, Vector2.RIGHT, hunt.player.position.direction_to(flank.position),
		"The main stone aims straight at the nearest beast and the other chooses a separated flank.")
	for tick in range(20):
		hunt._update_projectiles(0.02)
	_check(nearest.hp < nearest.max_hp and flank.hp < flank.max_hp and collinear.hp == collinear.max_hp and rear.hp == rear.max_hp,
		"Both selected targets actually take hits while the off-sector beasts stay clear.")

	hunt = _hunt("sling_pair")
	_place(hunt, Vector2(120, 0), Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(150, 119), Combat.EnemyKind.BOAR)
	var visible := _place(hunt, Vector2(178, -98), Combat.EnemyKind.BOAR)
	hunt.hazards.append({"kind": "roots", "active": true, "rect": Rect2(hunt.player.position + Vector2(72, 49), Vector2(16, 32))})
	_aim_pair(hunt, Vector2.RIGHT, hunt.player.position.direction_to(visible.position),
		"The second stone ignores a closer flank across roots and can fire to either side.")

	hunt = _hunt("sling_pair")
	_place(hunt, Vector2(116, 0), Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(280, 155), Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(475, -180), Combat.EnemyKind.BOAR)
	hunt.hazards.append({"kind": "dust", "active": true, "rect": Rect2(hunt.player.position - Vector2(20, 20), Vector2(40, 40))})
	var fallback := Vector2.RIGHT.rotated(float(Catalog.WEAPONS.sling_pair.spread))
	_aim_pair(hunt, Vector2.RIGHT, fallback, "Without a flank in clear sight, the twin volley keeps a modest forward offset.")

	hunt = _hunt("sling_pair")
	_place(hunt, Vector2(116, 0), Combat.EnemyKind.BOAR)
	_place(hunt, Vector2(450, 194), Combat.EnemyKind.BOAR)
	_aim_pair(hunt, Vector2.RIGHT, fallback, "The second stone does not select a visible flank outside the sling's range.")

	hunt = _hunt("sling_pair")
	_place(hunt, Vector2(32, 0), Combat.EnemyKind.HORNBACK)
	_place(hunt, Vector2(125, 80), Combat.EnemyKind.BOAR)
	_aim_pair(hunt, Vector2.RIGHT, fallback, "A side shot intercepted by the close main beast does not qualify as a separated target.")

	hunt = _hunt("sling_pair")
	_place(hunt, Vector2(110, 0), Combat.EnemyKind.BOAR)
	var boss := _place(hunt, Vector2(-224, 0), Combat.EnemyKind.BOSS)
	boss.vulnerable = true
	flank = _place(hunt, Vector2(-160, 105), Combat.EnemyKind.BOAR)
	_aim_pair(hunt, Vector2.LEFT, hunt.player.position.direction_to(flank.position),
		"A vulnerable boss remains the main target and only the other stone goes toward its flank.")

	hunt = _hunt("sling_pair")
	hunt.owned_items.append("sharp_stone")
	hunt._rebuild_stats()
	hunt._gear.begin_wave(false)
	_place(hunt, Vector2(160, 0), Combat.EnemyKind.BOAR)
	flank = _place(hunt, Vector2(244, 160), Combat.EnemyKind.BOAR)
	_aim_pair(hunt, Vector2.RIGHT, hunt.player.position.direction_to(flank.position), "Each stone has a meaningful range of its own.")
	_check(hunt.projectiles.size() == 2 and hunt.projectiles[0].passes == 1 and hunt.projectiles[1].passes == 2
		and hunt.projectiles[0].damage == 15 and hunt.projectiles[1].damage == 19,
		"The distance bonus and the unique flint pass apply to the distant flank, not the nearby first stone.")
	hunt.projectiles.clear()
	hunt._fire(0.7)
	_check(hunt.projectiles.size() == 2 and hunt.projectiles[0].passes == 1 and hunt.projectiles[1].passes == 1,
		"The second volley cannot repeat the unique flint pass in the same wave.")


func _aim_pair(hunt: Combat, main: Vector2, secondary: Vector2, message: String) -> void:
	hunt._fire(0.2)
	_check(hunt.projectiles.size() == 2 and Vector2.from_angle(hunt.player.angle).is_equal_approx(main)
		and hunt.projectiles[0].velocity.normalized().is_equal_approx(main)
		and hunt.projectiles[1].velocity.normalized().is_equal_approx(secondary), message)


func _hunt(weapon: String) -> Combat:
	var hunt := Combat.new()
	hunt.start()
	hunt.hazards.clear()
	hunt.weapons[0] = weapon
	return hunt


func _place(hunt: Combat, offset: Vector2, kind: int) -> Combat.Enemy:
	var enemy := Combat.Enemy.new(hunt.player.position + offset, kind, Catalog.enemy(kind))
	hunt.enemies.append(enemy)
	return enemy


func _block_left(hunt: Combat, distance: float) -> void:
	hunt.hazards.append({
		"kind": "roots", "active": true,
		"rect": Rect2(hunt.player.position + Vector2(-distance, -30), Vector2(16, 60)),
	})


func _fire_towards(hunt: Combat, direction: Vector2, message: String) -> void:
	hunt._fire(0.2)
	_check(Vector2.from_angle(hunt.player.angle).is_equal_approx(direction), message)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
