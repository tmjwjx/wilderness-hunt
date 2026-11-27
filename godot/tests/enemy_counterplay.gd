extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Regions = preload("res://scripts/region_catalog.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	_verify_spiketail()
	_verify_mudbreaker()
	_verify_shell(Regions.Kind.LAVA_LIZARD, false)
	_verify_shell(Regions.Kind.COPPER_LIZARD, true)
	print("Enemy counterplay: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)


func _hunt(region: int) -> Combat:
	var hunt := Combat.new()
	hunt.rng.seed = 53328
	hunt.start(1, region)
	hunt.weapons.fill("")
	hunt.hazards.clear()
	hunt._spawn_in = INF
	return hunt


func _advance(hunt: Combat, seconds: float) -> void:
	for tick in range(ceili(seconds / STEP)):
		hunt.step(STEP, Vector2.ZERO)


func _advance_until(hunt: Combat, enemy: Combat.Enemy, attack: int) -> bool:
	for tick in range(120):
		if enemy.attack == attack:
			return true
		hunt.step(STEP, Vector2.ZERO)
	return enemy.attack == attack


func _verify_spiketail() -> void:
	var hunt := _hunt(1)
	hunt._spawn_enemy(hunt.player.position + Vector2(78, 0), Regions.Kind.SPIKETAIL)
	var enemy := hunt.enemies[0]
	var front := enemy.position + Vector2.RIGHT * 78.0
	var rear := enemy.position + Vector2.LEFT * 78.0
	hunt._hit_enemy(enemy, 25, front)
	_check(enemy.hp == enemy.max_hp - 25, "Spiketail head hits take full damage.")
	hunt._hit_enemy(enemy, 25, rear)
	_check(enemy.hp == enemy.max_hp - 37, "Spiketail armor protects its tail.")
	hunt._hit_enemy(enemy, 25, rear, true)
	_check(enemy.hp == enemy.max_hp - 62, "Armor-breaking hits still work against Spiketail's tail.")

	enemy.attack_time = 0.0
	var initial_hp := hunt.player.hp
	hunt.step(STEP, Vector2.ZERO)
	_check(enemy.attack == Combat.Attack.WINDUP and enemy.attack_arc > 0.0 and not enemy.attack_is_ground
		and enemy.attack_direction.is_equal_approx(Vector2.LEFT) and is_zero_approx(enemy.angle),
		"Spiketail's warned fan points behind the beast while its head stays facing forward.")
	_check(_advance_until(hunt, enemy, Combat.Attack.RECOVER) and hunt.player.hp == initial_hp - enemy.damage,
		"A hunter standing in the warned tail arc takes the swept hit.")

	hunt = _hunt(1)
	hunt._spawn_enemy(hunt.player.position + Vector2(78, 0), Regions.Kind.SPIKETAIL)
	enemy = hunt.enemies[0]
	enemy.attack_time = 0.0
	hunt.player.position = enemy.position + Vector2.RIGHT * 78.0
	hunt.step(STEP, Vector2.ZERO)
	_check(enemy.attack == Combat.Attack.SEEK and is_zero_approx(enemy.attack_progress),
		"A hunter near the head does not trigger the rear sweep.")
	hunt.player.position = enemy.position - Vector2.RIGHT * 78.0
	hunt.step(STEP, Vector2.ZERO)
	hunt.player.position = enemy.position + Vector2.RIGHT * 78.0
	_check(_advance_until(hunt, enemy, Combat.Attack.RECOVER) and hunt.player.hp == hunt.player.max_hp,
		"Circling to the head before the sweep keeps the hunter safe.")

	hunt = _hunt(0)
	hunt._spawn_enemy(hunt.player.position, Catalog.EnemyKind.HORNBACK)
	enemy = hunt.enemies[0]
	hunt._hit_enemy(enemy, 25, enemy.position + Vector2.RIGHT * 80.0)
	_check(enemy.hp == enemy.max_hp - 12, "Dry Valley Hornback keeps its ordinary frontal armor.")

	hunt = _hunt(1)
	hunt.weapons[0] = "dart_return"
	hunt._spawn_enemy(hunt.player.position + Vector2.RIGHT * 105.0, Regions.Kind.SPIKETAIL)
	enemy = hunt.enemies[0]
	enemy.angle = PI
	hunt._fire(0.2)
	var dart_damage := int(Catalog.WEAPONS.dart_return.damage)
	for tick in range(14):
		hunt._update_projectiles(STEP)
	_check(enemy.hp == enemy.max_hp - dart_damage, "The outgoing dart hits the exposed head at full power.")
	for tick in range(90):
		hunt._update_projectiles(STEP)
	var tail_damage := roundi(dart_damage * 0.48)
	_check(enemy.hp == enemy.max_hp - dart_damage - tail_damage, "The return dart approaches from the armored tail.")


func _verify_mudbreaker() -> void:
	var hunt := _hunt(2)
	var landing := hunt.player.position
	hunt._spawn_enemy(landing + Vector2(-160, 0), Regions.Kind.TURNING_CROC)
	var enemy := hunt.enemies[0]
	var cues: Array[StringName] = []
	hunt.cue_played.connect(func(cue: StringName): cues.append(cue))
	enemy.attack_time = 0.0
	hunt.step(STEP, Vector2.ZERO)
	_check(enemy.attack == Combat.Attack.WINDUP and enemy.attack_is_ground and enemy.attack_lands
		and enemy.attack_target.is_equal_approx(landing), "Mudbreaker opens with the warned leap and its promised landing.")
	hunt.player.position = landing + Vector2(0, 83)
	_check(_advance_until(hunt, enemy, Combat.Attack.RECOVER) and enemy.position.is_equal_approx(landing),
		"The leap lands at its first marker and leaves a short recovery before the follow-up.")
	_check(_advance_until(hunt, enemy, Combat.Attack.WINDUP) and enemy.attack_arc > 0.0
		and not enemy.attack_is_ground and not enemy.attack_lands and enemy.attack_direction.is_equal_approx(Vector2.DOWN)
		and Vector2.from_angle(enemy.angle).dot(enemy.attack_direction) < -0.99 and cues.count(&"elite_warning") == 2,
		"The second warning points from the Mudbreaker's tail after it turns.")
	hunt.player.position = landing + Vector2.RIGHT * 83.0
	_check(_advance_until(hunt, enemy, Combat.Attack.RECOVER) and hunt.player.hp == hunt.player.max_hp
		and enemy.position.is_equal_approx(landing), "Sidestepping the follow-up sweep avoids the hit and there is no second leap.")


func _verify_shell(kind: int, protects_rear: bool) -> void:
	var hunt := _hunt(3)
	hunt._spawn_enemy(hunt.player.position + Vector2(345, 0), kind)
	var enemy := hunt.enemies[0]
	var chip_origin := enemy.position + Vector2.RIGHT * 80.0
	hunt._hit_enemy(enemy, 5, chip_origin)
	hunt.zones.append(Combat.Zone.new(enemy.position, Catalog.WEAPONS["bramble"], 20, 0.0))
	hunt.step(STEP, Vector2.ZERO)
	hunt._hit_enemy(enemy, 20, chip_origin, true)
	_check(enemy.hp == enemy.max_hp - 45 and is_zero_approx(enemy.shell_guard),
		"Chip damage, ground ticks, and armor-breaking hits do not trigger curling.")

	hunt = _hunt(3)
	hunt._spawn_enemy(hunt.player.position + Vector2(345, 0), kind)
	enemy = hunt.enemies[0]
	var front := enemy.position + Vector2.RIGHT * 80.0
	var back := enemy.position + Vector2.LEFT * 80.0
	var hit := 20
	var feedback: Array[bool] = []
	hunt.armor_struck.connect(func(_at: Vector2, _radius: float, _toward_source: Vector2, pierced: bool): feedback.append(pierced))
	hunt._hit_enemy(enemy, hit, front)
	_check(enemy.hp == enemy.max_hp - hit and enemy.shell_guard > 0.0 and feedback.is_empty(),
		"An open lizard takes the first hit at full power without a deflection cue.")
	_advance(hunt, 0.25)
	var time_left := enemy.shell_guard
	var old_hp := enemy.hp
	front = enemy.position + Vector2.from_angle(enemy.angle) * 80.0
	back = enemy.position - Vector2.from_angle(enemy.angle) * 80.0
	hunt._hit_enemy(enemy, hit, front)
	_check(old_hp - enemy.hp == 10 and time_left > 0.0 and is_equal_approx(enemy.shell_guard, time_left) and feedback == [false],
		"Frontal guard deflects follow-up hits without refreshing its timer.")
	old_hp = enemy.hp
	hunt._hit_enemy(enemy, hit, back)
	_check(old_hp - enemy.hp == (10 if protects_rear else 20) and feedback.size() == (2 if protects_rear else 1),
		"Only Coppershell's full guard deflects damage in the rear.")
	old_hp = enemy.hp
	hunt._hit_enemy(enemy, hit, front, true)
	_check(old_hp - enemy.hp == hit and feedback.size() == (3 if protects_rear else 2) and feedback.back(),
		"An armor-breaking hit uses the penetration cue and passes through the active shell.")

	_advance(hunt, time_left + STEP)
	old_hp = enemy.hp
	front = enemy.position + Vector2.from_angle(enemy.angle) * 80.0
	hunt._hit_enemy(enemy, hit, front)
	_check(old_hp - enemy.hp == hit and is_zero_approx(enemy.shell_guard) and enemy.shell_rearm > 0.0,
		"An open shell takes full damage and cannot immediately curl again.")
	_advance(hunt, Combat.SHELL_OPEN_TIME + STEP)
	old_hp = enemy.hp
	hunt._hit_enemy(enemy, hit, enemy.position + Vector2.RIGHT * 80.0)
	_check(old_hp - enemy.hp == hit and enemy.shell_guard > 0.0, "A new hit curls the shell again after the full open window.")
