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
	_verify_thornfruit_flight()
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
	var baseline := hunt.weapon_passive_stats(0)
	hunt.owned_items.append("wrapped_hide")
	hunt._rebuild_stats()
	var preview := hunt.weapon_passive_stats(0)
	var first := _beast(hunt, Vector2(62, 0))
	var behind := _beast(hunt, Vector2(-85, 0))
	var shifted := _beast(hunt, Vector2(-85, 104))
	hunt._fire(0.18)
	check(first.hp < first.max_hp and behind.hp == behind.max_hp and swings.size() == 1,
		"Spine Axes land the front cut immediately and hold the back cut.")
	check(preview.angle > baseline.angle and not swings.is_empty()
		and is_equal_approx(preview.angle, rad_to_deg(swings[0].width))
		and not hunt._pending_strikes.is_empty() and is_equal_approx(preview.backswing, hunt._pending_strikes[0].left),
		"The axe preview includes permanent angle bonuses and the actual back-cut delay.")
	hunt._fire(0.20)
	check(behind.hp == behind.max_hp and swings.size() == 1, "The back cut waits for its full wind-up.")
	hunt.player.position += Vector2(0, 104)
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
	check(swings.size() == 1 and swings[0].kind == "strip" and swings[0].width == 24.0
		and is_equal_approx(hunt.weapon_passive_stats(0).width, 2.0 * swings[0].width),
		"Slab Maul previews the full width of the strip used by combat and the renderer.")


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
	var preview := hunt.weapon_passive_stats(0)
	check(is_equal_approx(preview.angle, 360.0) and not hunt._pending_strikes.is_empty()
		and is_equal_approx(preview.aftershock, hunt._pending_strikes[0].left),
		"Tremor Maul previews a circle and the actual aftershock delay.")
	hunt._fire(0.20)
	check(outer.hp == outer.max_hp and swings.size() == 1, "The aftershock is delayed.")
	hunt.player.position += Vector2(-110, 0)
	hunt._fire(0.07)
	var secondary_damage := outer.max_hp - outer.hp
	check(secondary_damage > 0 and secondary_damage < first_damage and outside.hp == outside.max_hp,
		"The wider aftershock hits lightly inside the original radius after moving away.")
	check(swings.size() == 2 and swings[1].kind == "aftershock" and swings[1].origin == origin
		and is_equal_approx(preview.aftershock_range, swings[1].radius),
		"The second ring starts at the original impact and uses the advertised radius.")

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


func _verify_thornfruit_flight() -> void:
	var hunt := _hunt("bramble")
	hunt.owned_items.append("thorn_bunch")
	hunt._rebuild_stats()
	var preview := hunt.weapon_passive_stats(0)
	var target := _beast(hunt, Vector2(205, -10))
	var inside := _beast(hunt, Vector2(232, 30))
	var outside := _beast(hunt, Vector2(250, 90))
	var launch := hunt.player.position
	hunt._fire(0.18)
	check(hunt.zones.size() == 1, "Thornfruit fires at a target in reach.")
	if hunt.zones.is_empty():
		return
	var zone := hunt.zones[0]
	var landing := target.position
	check(is_equal_approx(preview.area, zone.radius) and is_equal_approx(preview.duration, zone.duration)
		and is_equal_approx(preview.tick, zone.interval), "Thornfruit previews the actual ground effect including the radius bonus.")
	hunt._update_zones(zone.flight_time * 0.5)
	check(zone.flight_left > 0.0 and zone.left == zone.duration and target.hp == target.max_hp,
		"An airborne fruit does not use up ground lifetime or damage beasts.")
	check(is_inf(zone.pulse_age), "An airborne fruit has no damage pulse to draw.")
	target.position += Vector2.RIGHT * (zone.radius + 12.0)
	hunt.set_size(hunt.size * Vector2(1.2, 1.0))
	check(zone.position.is_equal_approx(landing * Vector2(1.2, 1.0))
		and (zone.cast_origin * hunt.size).is_equal_approx(launch * Vector2(1.2, 1.0)),
		"The throw keeps its original landing point and scales with the court.")
	hunt._update_zones(zone.flight_left)
	check(is_zero_approx(zone.flight_left) and target.hp == target.max_hp and outside.hp == outside.max_hp
		and inside.hp == inside.max_hp - zone.damage and is_equal_approx(inside.slowed, zone.slow),
		"The first pulse happens on landing and uses the beasts' current positions.")
	check(is_zero_approx(zone.pulse_age), "The ground flash starts when the impact resolves.")
	hunt._update_zones(zone.interval - 0.01)
	check(inside.hp == inside.max_hp - zone.damage and zone.pulse_age > 0.0, "The repeat interval starts at landing.")
	hunt._update_zones(0.02)
	check(inside.hp == inside.max_hp - 2 * zone.damage and is_zero_approx(zone.pulse_age),
		"The next real damage pulse restarts the visual timing.")


func _verify_barb_pouch() -> void:
	var hunt := _hunt("bramble_pod")
	var bait := _beast(hunt, Vector2(88, 0))
	hunt._fire(0.18)
	check(hunt.zones.size() == 1 and hunt.zones[0].dormant, "Barb Pouch is inactive in flight.")
	if hunt.zones.is_empty():
		return
	var zone := hunt.zones[0]
	var cues: Array[StringName] = []
	hunt.cue_played.connect(func(cue: StringName): cues.append(cue))
	check(is_equal_approx(hunt.weapon_passive_stats(0).arming, zone.arming), "Barb Pouch previews the actual arming time.")
	hunt._update_zones(zone.flight_time * 0.5)
	check(is_equal_approx(zone.arming, float(Catalog.WEAPONS.bramble_pod.arm_delay)), "Barb Pouch only starts arming on landing.")
	hunt._update_zones(zone.flight_left + 0.16)
	check(bait.hp == bait.max_hp and bait.slowed == 0.0 and is_equal_approx(zone.arming, zone.arm_duration - 0.16)
		and cues == [&"bramble_land"] and is_inf(zone.pulse_age), "A beast at the center cannot trigger an unarmed pouch.")
	bait.position = zone.position + Vector2(100, 0)
	hunt._update_zones(0.32)
	check(zone.dormant and zone.arming <= 0.0 and is_inf(zone.pulse_age),
		"An armed pouch waits while its trigger area is empty.")
	bait.position = zone.position
	hunt._update_zones(0.02)
	check(not zone.dormant and bait.hp < bait.max_hp and bait.slowed > 0.0 and is_equal_approx(zone.left, zone.duration),
		"Entry activates damage, slow, and the full zone duration.")
	check(cues == [&"bramble_land", &"bramble_trigger"] and is_zero_approx(zone.pulse_age),
		"Landing and the actual trap trigger have separate cues.")
	var after_trigger := bait.hp
	hunt._update_zones(0.37)
	check(bait.hp == after_trigger, "Time spent dormant does not advance the damage pulse clock.")
	hunt._update_zones(0.02)
	check(bait.hp < after_trigger, "The next damage pulse follows the normal interval.")
	check(cues.size() == 2, "The trigger cue does not repeat for periodic damage.")

	hunt = _hunt("bramble_pod")
	bait = _beast(hunt, Vector2(88, 0))
	hunt._fire(0.18)
	bait.hp = 0
	hunt._update_zones(hunt.zones[0].flight_time + 2.3)
	check(hunt.zones.is_empty(), "A dormant pouch expires while the trigger area is empty.")
