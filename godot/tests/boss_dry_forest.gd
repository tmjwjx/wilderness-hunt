extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	_verify_boar()
	_verify_ape()
	print("Dry Valley and Forest bosses: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)


func _encounter(region: int) -> Combat:
	var game := Combat.new()
	game.rng.seed = 52944
	game.start(0, region, 2)
	game.wave = game.wave_count() - 1
	game._begin_wave(false, false)
	game._spawn_in = INF
	game.weapons.fill("")
	game.hazards.clear()
	game.enemies[0].position = Vector2(385, 310)
	game.player.position = Vector2(600, 310)
	return game


func _advance_until(game: Combat, boss: Combat.Enemy, attack: Combat.Attack) -> bool:
	for tick in range(180):
		if boss.attack == attack:
			return true
		game.step(STEP, Vector2.ZERO)
	return boss.attack == attack


func _verify_boar() -> void:
	var game := _encounter(0)
	var boss := game.enemies[0]
	boss.hp = boss.max_hp / 2 - 1
	var cues: Array[StringName] = []
	game.cue_played.connect(func(cue: StringName): cues.append(cue))
	boss.attack_time = 0.0
	var before := boss.position
	_check(_advance_until(game, boss, Combat.Attack.WINDUP) and boss.attack_direction == Vector2.RIGHT and boss.charge_remaining == 1,
		"The late boar starts a charge aimed down the warned lane.")
	game.player.position += Vector2.DOWN * 150.0
	_check(_advance_until(game, boss, Combat.Attack.RECOVER) and boss.position.x > before.x
		and is_equal_approx(boss.position.y, before.y) and not boss.vulnerable,
		"Side-stepping dodges the first charge and does not open a damage window.")
	_check(_advance_until(game, boss, Combat.Attack.WINDUP) and boss.charge_remaining == 0
		and boss.attack_chained and cues.count(&"boss_warning") == 2,
		"The second charge has its own warning.")
	var perpendicular := boss.attack_direction.orthogonal()
	game.player.position = boss.position + boss.attack_direction * 140.0 - perpendicular * 136.0
	_check(_advance_until(game, boss, Combat.Attack.RECOVER) and boss.vulnerable
		and is_equal_approx(boss.attack_time, Combat.BOAR_CHAIN_OPEN_TIME) and game.player.hp == game.player.max_hp,
		"Evading the second lane opens the longer counterattack window.")
	for tick in range(120):
		game.step(STEP, Vector2.ZERO)
	_check(boss.vulnerable and boss.attack_time > 0.0, "The chained opening lasts past the ordinary two-second window.")

	game = _encounter(0)
	boss = game.enemies[0]
	boss.attack_count = 2
	boss.attack_time = 0.0
	game.player.position = boss.position + Vector2.RIGHT * 115.0
	_check(_advance_until(game, boss, Combat.Attack.WINDUP) and boss.attack_arc > 0.0 and boss.charge_remaining == 0,
		"The boar keeps a distinct warned head sweep.")
	game.player.position = boss.position + Vector2.LEFT * 115.0
	_check(_advance_until(game, boss, Combat.Attack.RECOVER) and boss.vulnerable
		and is_equal_approx(boss.attack_time, Combat.BOSS_OPEN_TIME) and game.player.hp == game.player.max_hp,
		"A missed sweep opens the ordinary window.")

	game = _encounter(0)
	boss = game.enemies[0]
	boss.attack = Combat.Attack.STRIKE
	boss.attack_direction = Vector2.RIGHT
	boss.attack_time = STEP
	boss.attack_target = boss.position + Vector2.RIGHT * 5.0
	var hit_radius := boss.radius + Combat.HUNTER_CONTACT_RADIUS
	game.player.position = boss.attack_target + Vector2.RIGHT * (hit_radius - 1.0)
	game.step(STEP, Vector2.ZERO)
	_check(boss.attack == Combat.Attack.RECOVER and game.player.hp < game.player.max_hp,
		"The final movement of a warned charge can still deal its contact hit.")

	game = _encounter(0)
	boss = game.enemies[0]
	var bank := game.size.x - boss.radius
	boss.position = Vector2(bank - 1.0, 260.0)
	game.player.position = Vector2(bank, 261.0 + hit_radius + 3.0)
	game._start_windup(boss, Vector2.ONE.normalized())
	var end := Vector2(bank, 261.0)
	_check(boss.attack_target.is_equal_approx(end), "The warned lane stops where its ray meets the arena boundary.")
	_check(_advance_until(game, boss, Combat.Attack.RECOVER) and boss.position.is_equal_approx(end)
		and game.player.hp == game.player.max_hp,
		"The charge ends on the warned ray without sliding into a hunter past its border.")


func _verify_ape() -> void:
	var game := _encounter(1)
	var boss := game.enemies[0]
	boss.hp = boss.max_hp / 2 - 1
	boss.attack_time = 0.0
	var first := game.player.position
	_check(_advance_until(game, boss, Combat.Attack.WINDUP) and boss.attack_is_ground
		and boss.attack_target == first and boss.charge_remaining == 1,
		"Ancient Ape places a visible first rock marker in its late phase.")
	var second := boss.follow_up_target
	_check(first.distance_to(second) > boss.attack_range and first.distance_to(second) < boss.attack_range * 2.0,
		"The paired rocks mark adjacent areas with space to cross the side struck first.")
	game.player.position = first + Vector2.RIGHT * 120.0
	_check(_advance_until(game, boss, Combat.Attack.RECOVER) and not boss.vulnerable,
		"The ape keeps its guard during the first landing.")
	_check(_advance_until(game, boss, Combat.Attack.WINDUP) and boss.attack_target == second
		and boss.attack_target != game.player.position and boss.attack_chained
		and boss.attack_direction.is_equal_approx(boss.position.direction_to(second)),
		"The second warning uses the paired site promised by the first attack.")
	game.player.position = first
	_check(_advance_until(game, boss, Combat.Attack.RECOVER) and boss.vulnerable and game.player.hp == game.player.max_hp,
		"Crossing back through the first impact point dodges the second rock and opens a counterattack.")

	game = _encounter(1)
	boss = game.enemies[0]
	boss.hp = boss.max_hp / 2 - 1
	boss.attack_time = 0.0
	game.player.position = Vector2(650, 30)
	_check(_advance_until(game, boss, Combat.Attack.WINDUP), "The ape can start a paired attack by a boundary.")
	_check(boss.attack_target.distance_to(boss.follow_up_target) > boss.attack_range,
		"An edge redirects a compressed follow-up onto the other side.")
	var expected := boss.follow_up_target * Vector2(1.2, 1.0)
	game.set_size(game.size * Vector2(1.2, 1.0))
	_check(boss.follow_up_target.is_equal_approx(expected), "A resize keeps the planned second marker on the scaled field.")
	game.player.position = boss.follow_up_target
	_check(_advance_until(game, boss, Combat.Attack.RECOVER)
		and _advance_until(game, boss, Combat.Attack.WINDUP) and boss.attack_target.is_equal_approx(expected),
		"The ape warns at the resized site before damage.")
	_check(_advance_until(game, boss, Combat.Attack.RECOVER) and game.player.hp < game.player.max_hp,
		"Standing in the second warning costs health.")
