extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")

var _failures := 0


func _initialize() -> void:
	_verify_ember_sling()
	_verify_carved_spear()
	_verify_shard_dart()
	_verify_feather_dart()
	_verify_sharp_sling()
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
	for id in ["sling_ember", "spear_heavy", "dart", "dart_feather", "sling_sharp"]:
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
