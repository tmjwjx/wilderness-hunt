extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	_verify_starters()
	_verify_ridge_roamer()
	_verify_hideworker()
	_verify_path_warden()
	_verify_reed_tracker()
	_verify_marsh_stalker()
	_verify_healer()
	_verify_stoneforger()
	_verify_ash_runner()
	_verify_hunt_elder()
	print("Hunter perks: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)


func _hunt(id: String, region: int = 0) -> Combat:
	var hunt := Combat.new()
	hunt.rng.seed = 43562
	for index in range(Catalog.HUNTERS.size()):
		if Catalog.HUNTERS[index].id == id:
			hunt.start(index, region)
			break
	hunt.hazards.clear()
	hunt._spawn_in = INF
	return hunt


func _beast(hunt: Combat, offset: Vector2, kind: int = Catalog.EnemyKind.BOAR) -> Combat.Enemy:
	hunt._spawn_enemy(hunt.player.position + offset, kind)
	var enemy := hunt.enemies.back() as Combat.Enemy
	enemy.hp = 500
	enemy.max_hp = 500
	return enemy


func _fire(hunt: Combat) -> void:
	hunt._weapon_cooldowns.fill(0.0)
	hunt._fire(STEP)


func _hit(hunt: Combat, damage: int, kind: int = 0, contact: bool = true) -> int:
	var before := hunt.player.hp
	hunt.player.invincible = 0.0
	hunt._injure(damage, Vector2.ZERO, kind, contact)
	return before - hunt.player.hp


func _terrain(hunt: Combat, rect: Rect2, kind: String) -> void:
	hunt._add_hazard(Rect2(rect.position / hunt.size, rect.size / hunt.size), kind, 0.0)


func _verify_starters() -> void:
	var hunt := _hunt("slinger")
	var enemy := _beast(hunt, Vector2.RIGHT * 150.0)
	_fire(hunt)
	_check(hunt.projectiles.back().damage == 20, "Slinger uses base damage in the near half of its range.")
	enemy.position = hunt.player.position + Vector2.RIGHT * 350.0
	_fire(hunt)
	_check(hunt.projectiles.back().damage == 25, "Slinger boosts distant sling shots.")

	hunt = _hunt("fang_hunter")
	var last: Combat.Enemy
	for distance in [42.0, 85.0, 130.0, 200.0]:
		last = _beast(hunt, Vector2.RIGHT * distance)
	_fire(hunt)
	_check(last.hp < last.max_hp, "The starting spear reaches one extra beast in Fang Hunter's line.")

	hunt = _hunt("forager")
	_beast(hunt, Vector2.RIGHT * 90.0)
	_fire(hunt)
	var zone := hunt.zones.back() as Combat.Zone
	_check(zone.damage < int(Catalog.WEAPONS.bramble.damage) and hunt.player.pickup == 66.0
		and is_equal_approx(zone.slow, float(Catalog.WEAPONS.bramble.slow) + 0.6),
		"Forager trades raw damage for wider pickup and longer slow.")


func _verify_ridge_roamer() -> void:
	var hunt := _hunt("ridge_roamer")
	hunt.step(0.1, Vector2.RIGHT)
	hunt.step(0.1, Vector2.DOWN)
	_check(not hunt.hunter_attack_prepared(), "A single turn does not arm Ridge Roamer.")
	hunt.step(0.1, Vector2.LEFT)
	_check(hunt.hunter_attack_prepared(), "A second turn in continuous genuine movement arms the quick shots.")
	_check(hunt.hunter_effect() == &"moving_shot", "The HUD identifies the movement-based projectile haste.")
	_beast(hunt, Vector2.RIGHT * 120.0)
	_fire(hunt)
	var normal_interval := float(Catalog.WEAPONS.dart.interval)
	_check(is_equal_approx(hunt._weapon_cooldowns[0], normal_interval / 1.2), "Roaming shortens the actual projectile cooldown.")
	hunt.step(STEP, Vector2.ZERO)
	_fire(hunt)
	_check(not hunt.hunter_attack_prepared() and is_equal_approx(hunt._weapon_cooldowns[0], normal_interval),
		"Standing still clears the turn sequence and the firing benefit.")
	_check(hunt.hunter_effect().is_empty(), "Standing still removes the projectile haste indicator.")
	hunt.player.position = Vector2(Combat.EDGE, Combat.EDGE)
	for move in [Vector2.LEFT, Vector2.UP, Vector2.LEFT]:
		hunt.step(STEP, move)
	_check(not hunt.hunter_attack_prepared(), "Pressing into a blocked edge cannot charge quick shots.")


func _verify_hideworker() -> void:
	var hunt := _hunt("hide_worker")
	_beast(hunt, Vector2(54, 13)).hp = 1
	_beast(hunt, Vector2(67, -12)).hp = 1
	_fire(hunt)
	hunt._remove_defeated()
	_check(not hunt.hunter_guard_active() and _hit(hunt, 12) == 12, "Two axe defeats do not grant protection.")
	_beast(hunt, Vector2(65, 0)).hp = 1
	_fire(hunt)
	hunt._remove_defeated()
	_check(hunt.hunter_guard_active() and hunt.metrics.sweep_kills == 3 and _hit(hunt, 12) == 8,
		"The third close axe defeat grants the stated four-point protection.")
	_check(hunt.hunter_effect() == &"cleave_guard", "The HUD identifies the timed cleave guard.")
	hunt.step(Combat.CLEAVE_GUARD_TIME + 0.1, Vector2.ZERO)
	_check(not hunt.hunter_guard_active() and hunt.hunter_effect().is_empty(),
		"Hideworker loses short protection and its indicator after the time window.")
	_beast(hunt, Vector2(65, 0)).hp = 1
	_fire(hunt)
	_check(not hunt.hunter_guard_active(), "A new axe streak starts at one after a proc.")


func _verify_path_warden() -> void:
	var hunt := _hunt("trail_guard", 1)
	var rect := Rect2(420, 250, 130, 86)
	_terrain(hunt, rect, "roots")
	hunt.player.position = Vector2(444, 231)
	for tick in range(50):
		if hunt.player.position.x >= rect.end.x + 17.0:
			break
		hunt.step(STEP, Vector2.RIGHT)
	_check(not hunt.hunter_attack_prepared(), "A single root edge does not grant a wider sweep.")
	for tick in range(15):
		if hunt.hunter_attack_prepared():
			break
		hunt.step(STEP, Vector2.DOWN)
	_check(hunt.hunter_attack_prepared(), "The real path around the same barrier's corner prepares a wider swing.")
	_check(hunt.hunter_effect() == &"gap_sweep", "The HUD identifies the prepared axe swing.")
	_beast(hunt, Vector2.RIGHT * 72.0)
	var arcs: Array[float] = []
	hunt.melee_swing.connect(func(_p: Vector2, _a: float, _r: float, arc: float, _m: String): arcs.append(arc))
	_fire(hunt)
	_fire(hunt)
	var ordinary := float(Catalog.WEAPONS.axe_wide.arc)
	_check(arcs.size() == 2 and is_equal_approx(arcs[0], ordinary + 0.55) and is_equal_approx(arcs[1], ordinary)
		and not hunt.hunter_attack_prepared() and hunt.hunter_effect().is_empty(),
		"The corner bonus and its indicator last for exactly one real axe swing.")


func _verify_reed_tracker() -> void:
	var hunt := _hunt("reed_tracker")
	hunt.step(STEP, Vector2.LEFT)
	_beast(hunt, Vector2.RIGHT * 120.0)
	_fire(hunt)
	_check(hunt.projectiles.back().total_passes == 3, "Backpedaling darts pierce an additional target.")
	hunt.step(STEP, Vector2.RIGHT)
	_fire(hunt)
	_check(hunt.projectiles.back().total_passes == 2, "Moving toward the beast restores normal dart penetration.")


func _verify_marsh_stalker() -> void:
	var hunt := _hunt("bank_hunter", 2)
	var mud := Rect2(400, 230, 100, 110)
	_terrain(hunt, mud, "mud")
	hunt._wave_elapsed = 6.0
	hunt._update_hazards()
	hunt.player.position = Vector2(494, 260)
	_check(is_equal_approx(hunt._player_speed_factor(hunt.player.position), 0.86), "Marsh Stalker loses less speed in mud.")
	hunt.step(0.08, Vector2.RIGHT)
	_check(not mud.has_point(hunt.player.position) and is_equal_approx(hunt._player_speed_factor(hunt.player.position), 1.22),
		"Moving onto dry ground starts the terrain speed bonus.")
	_check(hunt.hunter_effect() == &"mud_stride", "The HUD identifies the dry-ground sprint.")
	hunt.step(0.08, Vector2.LEFT)
	_check(mud.has_point(hunt.player.position) and hunt.hunter_effect().is_empty(),
		"Returning to the mud removes the dry-ground sprint indicator.")


func _verify_healer() -> void:
	var hunt := _hunt("herbalist", 2)
	hunt._enter_camp()
	hunt.player.hp = 50
	hunt.materials = 30
	_check(hunt.heal() and hunt.continue_hunt() and hunt.hunter_guard_active(),
		"Paying for camp recovery arms Bitterleaf Healer on the next wave.")
	_check(hunt.hunter_effect() == &"heal_guard", "The HUD identifies the prepared contact guard.")
	hunt.toggle_pause()
	_check(hunt.hunter_effect() == &"heal_guard", "Pausing retains the prepared contact guard indicator.")
	hunt.toggle_pause()
	_check(_hit(hunt, 10, -1) == 10 and _hit(hunt, 10, 0, false) == 10 and hunt.hunter_guard_active(),
		"Terrain and warned attacks don't spend the contact guard.")
	_check(_hit(hunt, 20) == 13 and not hunt.hunter_guard_active() and _hit(hunt, 20) == 20,
		"The next ordinary contact alone receives 35 percent reduction.")
	_check(hunt.hunter_effect().is_empty(), "The first contact spends the guard and removes its indicator.")


func _verify_stoneforger() -> void:
	var hunt := _hunt("stone_forger")
	var light := _beast(hunt, Vector2(42, 23))
	var armor := _beast(hunt, Vector2(83, 5), Catalog.EnemyKind.HORNBACK)
	var light_origin := light.position
	var armor_origin := armor.position
	_fire(hunt)
	var base_power := roundi(float(Catalog.WEAPONS.hammer_shove.damage) * hunt.player.damage_scale)
	_check(light.hp == light.max_hp - base_power and armor.hp == armor.max_hp - roundi(base_power * 1.25),
		"Stoneforger's armor bonus applies to real armored hits even when a light beast is closer.")
	_check(is_equal_approx(light.position.distance_to(light_origin), 60.0)
		and is_equal_approx(armor.position.distance_to(armor_origin), 60.0), "Both beasts receive the stronger shove.")


func _verify_ash_runner() -> void:
	var hunt := _hunt("ash_runner", 3)
	_terrain(hunt, Rect2(365, 250, 46, 115), "fissure")
	hunt._wave_elapsed = 6.0
	hunt._update_hazards()
	hunt.player.position = Vector2(409, 310)
	hunt.step(STEP, Vector2.RIGHT)
	_check(hunt.hunter_attack_prepared(), "Ash Runner is primed after stepping out of an active fissure.")
	_check(hunt.hunter_effect() == &"hazard_burst", "The HUD identifies the prepared damage boost.")
	_beast(hunt, Vector2.RIGHT * 110.0)
	_fire(hunt)
	var expected := roundi(float(Catalog.WEAPONS.sling_ember.damage) * hunt.player.damage_scale * 1.35)
	_check(hunt.projectiles.back().damage == expected and not hunt.hunter_attack_prepared() and hunt.hunter_effect().is_empty(),
		"The damage boost and its indicator last for exactly one actual attack.")


func _verify_hunt_elder() -> void:
	var hunt := _hunt("elder_tracker")
	hunt.weapons[1] = "spear_fast"
	hunt.weapon_levels[1] = 1
	_beast(hunt, Vector2.RIGHT * 87.0)
	_fire(hunt)
	var interval := float(Catalog.WEAPONS.spear_fast.interval)
	_check(is_equal_approx(hunt._weapon_cooldowns[0], interval), "Copies of the same spear family grant no haste.")
	hunt.weapons[1] = "dart"
	_fire(hunt)
	_check(is_equal_approx(hunt._weapon_cooldowns[0], interval / 1.07), "Adding a different weapon family grants Hunt Elder haste.")
	hunt.weapons[1] = "spear"
	_fire(hunt)
	_check(is_equal_approx(hunt._weapon_cooldowns[0], interval), "A basic spear and its variant still count as one family.")
	hunt.weapons[1] = "sling"
	hunt.weapons[2] = "dart"
	hunt.weapon_levels[2] = 1
	_fire(hunt)
	var pace := interval / 1.14
	_check(is_equal_approx(hunt._weapon_cooldowns[0], pace) and is_equal_approx(hunt.weapon_passive_stats(0).interval, pace),
		"Basic sling and dart count as two families in both real attacks and the preview.")
	hunt.weapons[2] = "sling_pair"
	_fire(hunt)
	_check(is_equal_approx(hunt._weapon_cooldowns[0], interval / 1.07),
		"A basic sling and its variant count as a single family.")
