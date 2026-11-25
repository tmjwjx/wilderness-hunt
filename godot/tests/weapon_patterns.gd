extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")

var failures := 0
var swings: Array[Dictionary] = []


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	_verify_spine_axes()
	_verify_slab_maul()
	_verify_tremor_maul()
	_verify_barb_pouch()
	print("Weapon patterns: %s." % ("passed" if failures == 0 else "%d failures" % failures))
	quit(0 if failures == 0 else 1)


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr(message)


func _hunt(weapon: String) -> Combat:
	swings.clear()
	var hunt := Combat.new()
	hunt.rng.seed = 45002
	hunt.start()
	hunt.weapons[0] = weapon
	hunt.hazards.clear()
	hunt._spawn_in = 1000.0
	hunt.melee_swing.connect(_record_swing)
	return hunt


func _record_swing(origin: Vector2, angle: float, radius: float, width: float, kind: String) -> void:
	swings.append({"origin": origin, "angle": angle, "radius": radius, "width": width, "kind": kind})


func _beast(hunt: Combat, offset: Vector2) -> Combat.Enemy:
	hunt._spawn_enemy(hunt.player.position + offset, Catalog.EnemyKind.BOAR)
	var enemy := hunt.enemies.back() as Combat.Enemy
	enemy.hp = 500
	enemy.max_hp = 500
	return enemy


func _verify_spine_axes() -> void:
	var hunt := _hunt("axe_twin")
	var first := _beast(hunt, Vector2(62, 0))
	var behind := _beast(hunt, Vector2(-85, 0))
	var shifted := _beast(hunt, Vector2(-85, 74))
	hunt._fire(0.18)
	check(first.hp < first.max_hp and behind.hp == behind.max_hp and swings.size() == 1,
		"Spine Axes land the front cut immediately and hold the back cut.")
	hunt._fire(0.20)
	check(behind.hp == behind.max_hp and swings.size() == 1, "The back cut waits for its full wind-up.")
	hunt.player.position += Vector2(0, 74)
	hunt._fire(0.05)
	check(behind.hp == behind.max_hp and shifted.hp < shifted.max_hp and swings.size() == 2,
		"The second cut uses the hunter's new position and the original opposite direction.")
	if swings.size() == 2:
		check(swings[1].origin == hunt.player.position and is_equal_approx(absf(swings[1].angle), PI),
			"The back cut trail follows the hunter.")

	hunt = _hunt("axe_twin")
	_beast(hunt, Vector2(62, 0))
	hunt._fire(0.18)
	hunt._fire(0.26)
	check(swings.size() == 1, "Surrounded stance is required for a second cut.")

	hunt = _hunt("axe_twin")
	_beast(hunt, Vector2(62, 0))
	_beast(hunt, Vector2(-85, 0))
	hunt._fire(0.18)
	hunt.seconds_left = 0.01
	hunt.step(0.02, Vector2.ZERO)
	check(hunt.phase == Combat.Phase.COLLECT and hunt._pending_strikes.is_empty(),
		"A delayed cut cannot fire in the next phase.")


func _verify_slab_maul() -> void:
	var hunt := _hunt("hammer_flat")
	var armored := int(Catalog.EnemyKind.HORNBACK)
	hunt._spawn_enemy(hunt.player.position + Vector2(65, 0), armored)
	var first := hunt.enemies.back() as Combat.Enemy
	first.hp = 500
	first.angle = PI
	var aligned := _beast(hunt, Vector2(128, 26))
	var off_axis := _beast(hunt, Vector2(120, 63))
	var behind := _beast(hunt, Vector2(-100, 0))
	hunt._fire(0.18)
	check(first.hp == 500 - int(Catalog.WEAPONS.hammer_flat.damage) and aligned.hp < aligned.max_hp,
		"Slab Maul breaks frontal armor and strikes multiple bodies along its short line.")
	check(off_axis.hp == off_axis.max_hp and behind.hp == behind.max_hp,
		"Slab Maul leaves beasts outside the strip untouched, including inside the old wedge.")
	check(swings.size() == 1 and swings[0].kind == "strip" and swings[0].width == 24.0,
		"Slab Maul sends the actual hit width to the renderer.")


func _verify_tremor_maul() -> void:
	var hunt := _hunt("hammer_ripple")
	var origin := hunt.player.position
	var inner := _beast(hunt, Vector2(80, 0))
	var outer := _beast(hunt, Vector2(146, 0))
	var outside := _beast(hunt, Vector2(0, 178))
	hunt._fire(0.18)
	var first_damage := inner.max_hp - inner.hp
	check(first_damage > 0 and outer.hp == outer.max_hp and swings.size() == 1,
		"Tremor Maul starts with a close hit.")
	hunt._fire(0.20)
	check(outer.hp == outer.max_hp and swings.size() == 1, "The aftershock is delayed.")
	hunt.player.position += Vector2(-110, 0)
	hunt._fire(0.07)
	var secondary_damage := outer.max_hp - outer.hp
	check(secondary_damage > 0 and secondary_damage < first_damage and outside.hp == outside.max_hp,
		"The wider aftershock hits lightly inside the original radius after moving away.")
	check(swings.size() == 2 and swings[1].kind == "aftershock" and swings[1].origin == origin,
		"The second ring starts at the original impact.")

	hunt = _hunt("hammer_ripple")
	_beast(hunt, Vector2(146, 0))
	hunt._fire(0.18)
	hunt._fire(0.30)
	check(hunt._pending_strikes.is_empty() and swings.is_empty(), "An outer target alone cannot trigger the aftershock.")

	hunt = _hunt("hammer_ripple")
	_beast(hunt, Vector2(68, 0))
	outer = _beast(hunt, Vector2(126, 0))
	hunt._fire(0.18)
	hunt.set_size(hunt.size * Vector2(1.24, 1.0))
	hunt._fire(0.27)
	check(outer.hp < outer.max_hp, "A resize scales the planned aftershock center with the battlefield.")


func _verify_barb_pouch() -> void:
	var hunt := _hunt("bramble_pod")
	var bait := _beast(hunt, Vector2(88, 0))
	hunt._fire(0.18)
	check(hunt.zones.size() == 1 and hunt.zones[0].dormant, "Barb Pouch lands as an inactive seed pouch.")
	if hunt.zones.is_empty():
		return
	var zone := hunt.zones[0]
	hunt._update_zones(0.16)
	check(bait.hp == bait.max_hp and bait.slowed == 0.0, "A beast at the center cannot trigger an unarmed pouch.")
	bait.position = zone.position + Vector2(100, 0)
	hunt._update_zones(0.32)
	check(zone.dormant, "An armed pouch waits while its trigger area is empty.")
	bait.position = zone.position
	hunt._update_zones(0.02)
	check(not zone.dormant and bait.hp < bait.max_hp and bait.slowed > 0.0 and is_equal_approx(zone.left, zone.duration),
		"Entry activates damage, slow, and the full zone duration.")
	var after_trigger := bait.hp
	hunt._update_zones(0.37)
	check(bait.hp == after_trigger, "Time spent dormant does not advance the damage pulse clock.")
	hunt._update_zones(0.02)
	check(bait.hp < after_trigger, "The next damage pulse follows the normal interval.")

	hunt = _hunt("bramble_pod")
	bait = _beast(hunt, Vector2(88, 0))
	hunt._fire(0.18)
	bait.hp = 0
	hunt._update_zones(2.3)
	check(hunt.zones.is_empty(), "A dormant pouch expires while the trigger area is empty.")
