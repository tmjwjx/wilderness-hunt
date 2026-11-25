extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Equipment = preload("res://scripts/hunt_equipment.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	_verify_contact_armor()
	_verify_low_health_guard()
	_verify_camp_guard()
	_verify_mud_exposure()
	_verify_dry_recovery()
	_verify_stagger()
	_verify_skill_speed()
	print("Survival equipment: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)


func _hunt(items: Array[String], marsh: bool = false) -> Combat:
	var hunt := Combat.new()
	hunt.rng.seed = 11371
	hunt.start(0, 2 if marsh else 0)
	hunt.owned_items.assign(items)
	hunt._rebuild_stats()
	if marsh:
		hunt.wave = hunt.wave_count() - 1
	hunt._begin_wave(false, false)
	hunt.enemies.clear()
	hunt.weapons.fill("")
	hunt._spawn_in = INF
	return hunt


func _hit(hunt: Combat, damage: int, kind := 0, contact := true) -> int:
	var before := hunt.player.hp
	hunt.player.invincible = 0.0
	hunt._injure(damage, Vector2.ZERO, kind, contact)
	return before - hunt.player.hp


func _verify_contact_armor() -> void:
	var hunt := _hunt(["vine_plate", "vine_plate", "reed_coat"], true)
	hunt.player.position = hunt.hazards[0].rect.get_center()
	hunt.step(STEP, Vector2.ZERO)
	hunt.player.position = hunt.size * 0.5
	hunt.step(STEP, Vector2.ZERO)
	_check(_hit(hunt, 13, -1) == 13, "Vine Plates and Reed Cloak ignore terrain damage.")
	_check(_hit(hunt, 13, 0, false) == 13, "Telegraphed attacks leave contact armor unspent.")
	_check(_hit(hunt, 13) == 4, "The first dry-ground contact combines both Vine Plates and the cloak.")
	_check(_hit(hunt, 13) == 9, "The cloak protects against only one contact.")
	hunt.weapons[0] = "sling"
	hunt._write_checkpoint()
	var snapshot := hunt.snapshot()
	var resumed := Combat.new()
	_check(resumed.restore(snapshot) and resumed.owned_items == hunt.owned_items,
		"Previously purchased armor keeps its stable item ID at wave restart.")


func _verify_low_health_guard() -> void:
	var hunt := _hunt(["shield_shard"])
	hunt.player.hp = 32
	_check(_hit(hunt, 8) == 5, "Shieldbone helps on the first low-health hit.")
	hunt._wave_elapsed = 0.8
	_check(_hit(hunt, 8) == 5, "Shieldbone stays active for the second hit.")
	hunt._wave_elapsed = 1.6
	_check(_hit(hunt, 8) == 5, "Shieldbone covers a third hit.")
	hunt._wave_elapsed = 2.4
	_check(_hit(hunt, 8) == 8, "Shieldbone does not cover a fourth hit.")
	hunt = _hunt(["shield_shard"])
	hunt.player.hp = 30
	_hit(hunt, 8)
	hunt._wave_elapsed = 3.2
	_check(_hit(hunt, 8) == 8, "An expired Shieldbone window cannot restart on the same wave.")
	hunt = _hunt(["shield_shard"])
	hunt.player.hp = 30
	_hit(hunt, 8)
	hunt.player.hp = 55
	hunt._wave_elapsed = 0.8
	_check(_hit(hunt, 8) == 5, "Healing above the threshold does not end the Shieldbone window.")


func _verify_camp_guard() -> void:
	var hunt := _hunt(["hide_needle"])
	hunt._enter_camp()
	hunt.player.hp = 50
	hunt.materials = 30
	_check(hunt.heal() and hunt.continue_hunt(), "The guard fixture recovers normally at camp.")
	_check(_hit(hunt, 12) == 7 and _hit(hunt, 12) == 12, "Hide Needle protects the first early hit only.")
	hunt._enter_camp()
	hunt.player.hp = 50
	_check(hunt.heal() and hunt.continue_hunt(), "A later camp can prepare another guard.")
	hunt._wave_elapsed = 12.1
	_check(_hit(hunt, 12) == 12, "A wave that has passed its opening no longer uses Hide Needle.")


func _verify_mud_exposure() -> void:
	for count in [0, 1, 2]:
		var items: Array[String] = []
		for i in range(count):
			items.append("heavy_boots")
		var hunt := _hunt(items, true)
		var wet: Vector2 = hunt.hazards[0].rect.get_center()
		hunt.player.position = wet
		hunt.step(1.18, Vector2.ZERO)
		_check(hunt._player_speed_factor(wet) < 1.0, "Mud entry applies the normal initial speed penalty.")
		hunt.step(0.12, Vector2.ZERO)
		_check((hunt._player_speed_factor(wet) >= 1.0) == (count == 2), "Two wraps shorten the same initial slowdown interval.")
		hunt.step(0.37, Vector2.ZERO)
		_check((hunt._player_speed_factor(wet) >= 1.0) == (count > 0), "Even one wrap expires while staying in the mud.")
		hunt.player.position = hunt.size * 0.5
		hunt.step(STEP, Vector2.ZERO)
		hunt.player.position = wet
		hunt.step(STEP, Vector2.ZERO)
		_check(hunt._player_speed_factor(wet) < 1.0, "Re-entry starts a new slowdown window.")


func _verify_dry_recovery() -> void:
	var hunt := _hunt(["reed_root"], true)
	var wet: Vector2 = hunt.hazards[0].rect.get_center()
	var dry := hunt.size * 0.5
	hunt.player.hp = 45
	hunt.player.position = wet
	hunt.step(STEP, Vector2.ZERO)
	hunt.player.position = dry
	hunt.step(STEP, Vector2.ZERO)
	hunt.step(0.6, Vector2.ZERO)
	_check(hunt.player.hp == 45, "Dry recovery waits instead of healing on exit.")
	_hit(hunt, 5, -1)
	hunt.step(0.6, Vector2.ZERO)
	_check(hunt.player.hp == 40, "Taking damage restarts the safe period.")
	hunt.step(0.32, Vector2.ZERO)
	_check(hunt.player.hp == 46, "Safe dry ground grants one small heal after the new wait.")
	hunt.player.position = wet
	hunt.step(STEP, Vector2.ZERO)
	hunt.player.position = dry
	hunt.step(1.0, Vector2.ZERO)
	_check(hunt.player.hp == 46, "A second dry exit cannot heal in the same wave.")

	hunt = _hunt(["reed_root"], true)
	hunt.player.position = wet
	hunt.step(STEP, Vector2.ZERO)
	hunt.player.position = dry
	hunt.step(1.0, Vector2.ZERO)
	_hit(hunt, 10)
	hunt.player.position = wet
	hunt.step(STEP, Vector2.ZERO)
	hunt.player.position = dry
	hunt.step(1.0, Vector2.ZERO)
	_check(hunt.player.hp == hunt.player.max_hp - 4, "A full-health crossing leaves dry recovery available for later.")


func _verify_stagger() -> void:
	var bare := _hunt([])
	var padded := _hunt(["padded_shoulders", "padded_shoulders"])
	var start := bare.player.position
	for hunt in [bare, padded]:
		hunt._injure(7, Vector2.RIGHT, 0)
		_check(hunt.player.position.x - start.x == 22.0, "Mantles adjust movement recovery time.")
		hunt.step(0.13, Vector2.RIGHT)
	_check(padded.player.position.x > bare.player.position.x and padded.player.stagger_left == 0.0
		and bare.player.stagger_left > 0.0, "Stacked shoulder padding measurably restores control sooner.")


func _gear(items: Array[String]) -> Equipment:
	var gear := Equipment.new()
	gear.rebuild(items)
	gear.begin_wave(false)
	return gear


func _verify_skill_speed() -> void:
	var gear := _gear(["woven_wrap", "woven_wrap"])
	_check(gear.movement_bonus(Vector2.RIGHT, Vector2.RIGHT, 0.7, 0.7, true) == 0.0,
		"Woven Wraps do not grant passive speed.")
	_check(gear.movement_bonus(Vector2.DOWN, Vector2.RIGHT, 0.95, 0.25, true) == 52.0,
		"Woven Wraps stack after enough movement and a turn.")
	_check(gear.movement_bonus(Vector2.RIGHT, Vector2.DOWN, 2.10, 1.15, true) == 0.0,
		"Woven Wraps cannot retrigger before their interval.")
	gear = _gear(["side_bone_ring"])
	_check(gear.movement_bonus(Vector2.DOWN, Vector2.RIGHT, 0.2, 0.2, true) == 0.0
		and gear.movement_bonus(Vector2.RIGHT, Vector2.DOWN, 0.4, 0.2, true) == 0.0,
		"Sidestep Ring needs a turn sequence.")
	_check(gear.movement_bonus(Vector2.DOWN, Vector2.RIGHT, 0.6, 0.2, true) == 27.0,
		"The third sharp turn activates Sidestep Ring.")
	gear = _gear(["gale_feather"])
	_check(gear.movement_bonus(Vector2.RIGHT, Vector2.RIGHT, 1.5, 1.5, false) == 0.0,
		"Slowed or blocked movement cannot charge Windfeather.")
	_check(gear.movement_bonus(Vector2.RIGHT, Vector2.RIGHT, 3.0, 1.5, true) == 23.0
		and gear.movement_bonus(Vector2.ZERO, Vector2.RIGHT, 3.1, 0.1, true) == 0.0,
		"Windfeather winds up at speed and ends when the hunter stops.")
	gear = _gear(["quick_return", "flat_sole"])
	gear.on_hurt(0.0, false, true, false, 19)
	_check(gear.movement_bonus(Vector2.RIGHT, Vector2.RIGHT, 0.1, 0.1, true) == 0.0,
		"Light hits do not grant Quickstep.")
	gear.on_hurt(0.2, false, false, false, 20)
	_check(gear.movement_bonus(Vector2.RIGHT, Vector2.RIGHT, 0.3, 0.1, true) == 30.0,
		"A heavy hit activates Quickstep.")
	gear.on_dodge(1.5)
	_check(gear.movement_bonus(Vector2.RIGHT, Vector2.RIGHT, 1.6, 0.1, true) == 0.0
		and gear.movement_bonus(Vector2.DOWN, Vector2.RIGHT, 1.8, 0.2, true) == 36.0,
		"Flatsole's reward waits for the next sharp turn.")
