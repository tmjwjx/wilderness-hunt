extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const STEP := 1.0 / 60.0
const MARSH := 2

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	_verify_locked_bite()
	_verify_swept_hits()
	_verify_shallow_lane_preference()
	_verify_resize_and_bank()
	_verify_tail_sweep()
	_verify_tide()
	print("Greatjaw marsh encounter: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)


func _duel() -> Combat:
	var hunt := Combat.new()
	hunt.rng.seed = 71108
	hunt.start(0, MARSH)
	hunt.wave = hunt.wave_count() - 1
	hunt._begin_wave(true, false)
	hunt.weapons.fill("")
	hunt._spawn_in = INF
	var boss := hunt.enemies[0]
	hunt.player.position = boss.position + Vector2(175.0, 0.0)
	boss.attack_time = 0.0
	return hunt


func _wait_for(hunt: Combat, boss: Combat.Enemy, attack: int) -> bool:
	for _tick in range(180):
		if boss.attack == attack:
			return true
		hunt.step(STEP, Vector2.ZERO)
	return boss.attack == attack


func _verify_locked_bite() -> void:
	var hunt := _duel()
	var boss := hunt.enemies[0]
	var start := boss.position
	var cues: Array[StringName] = []
	hunt.cue_played.connect(func(cue: StringName): cues.append(cue))
	hunt.step(STEP, Vector2.ZERO)
	var target := boss.attack_target
	var width := Combat.GREATJAW_BITE_HALF_WIDTH
	_check(boss.attack == Combat.Attack.WINDUP and boss.attack_progress > 0.0 and boss.attack_bite
		and not boss.attack_is_ground and not boss.attack_lands and is_zero_approx(boss.attack_arc)
		and boss.attack_direction.is_equal_approx(Vector2.RIGHT) and is_equal_approx(boss.attack_range, start.distance_to(target))
		and cues.count(&"boss_warning") == 1, "The first attack warns the locked lane and sounds the boss cue.")
	for _tick in range(24):
		hunt.step(STEP, Vector2.DOWN)
	_check(boss.position.is_equal_approx(start) and boss.attack_target.is_equal_approx(target)
		and hunt.player.position.y - start.y > width, "Moving sideways during the tell leaves the fixed lane.")
	_check(_wait_for(hunt, boss, Combat.Attack.STRIKE), "The bite has a travelling strike phase.")
	hunt.step(STEP, Vector2.ZERO)
	_check(boss.position.x > start.x and boss.position.x < target.x and is_equal_approx(boss.position.y, start.y),
		"The boss travels along the warned line without teleporting or steering at the hunter.")
	_check(_wait_for(hunt, boss, Combat.Attack.RECOVER) and boss.position.is_equal_approx(target)
		and boss.vulnerable and hunt.player.hp == hunt.player.max_hp, "A clean sidestep leaves the intended recovery opening.")


func _verify_swept_hits() -> void:
	for inside in [true, false]:
		var hunt := _duel()
		var boss := hunt.enemies[0]
		hunt.step(STEP, Vector2.ZERO)
		var width := Combat.GREATJAW_BITE_HALF_WIDTH
		hunt.player.position = boss.position + Vector2(130, width - 1.0 if inside else width + 1.0)
		_check(_wait_for(hunt, boss, Combat.Attack.RECOVER), "The bite reaches recovery after sweeping the lane.")
		var expected_hp := hunt.player.max_hp - (boss.damage if inside else 0)
		_check(hunt.player.hp == expected_hp, "Only a hunter center within the drawn bite lane gets hit.")

	var hunt := _duel()
	var boss := hunt.enemies[0]
	hunt.step(STEP, Vector2.ZERO)
	var target := boss.attack_target
	hunt.player.position = target + Vector2.RIGHT * (Combat.GREATJAW_BITE_HALF_WIDTH - 0.2)
	_check(_wait_for(hunt, boss, Combat.Attack.RECOVER) and boss.position.is_equal_approx(target)
		and hunt.player.hp == hunt.player.max_hp - boss.damage, "The final fraction of the swept bite still hits at its rounded endpoint.")


func _verify_shallow_lane_preference() -> void:
	var hunt := _duel()
	var boss := hunt.enemies[0]
	var bank: Rect2 = hunt.hazards[0].rect
	boss.position = Vector2(bank.end.x + 52.0, bank.position.y - 108.0)
	hunt.player.position = Vector2(bank.end.x + 15.0, bank.get_center().y + 10.0)
	var direct := boss.position.direction_to(hunt.player.position)
	var dry_at_hunter := boss.position + direct * (hunt.player.position.y - boss.position.y) / direct.y
	hunt.step(STEP, Vector2.ZERO)
	var start := boss.position
	var direction := boss.attack_direction
	var wet_at_hunter := start + direction * (hunt.player.position.y - start.y) / direction.y
	_check(not bank.has_point(dry_at_hunter) and bank.has_point(wet_at_hunter)
		and not direction.is_equal_approx(direct) and direction.dot(direct) >= cos(PI / 12.0),
		"A plausible bite nudges its aim through flooded shallows while the direct lane passes dry ground.")
	_check(_wait_for(hunt, boss, Combat.Attack.RECOVER) and hunt.player.hp == hunt.player.max_hp - boss.damage,
		"A hunter who stays in the shallow-water warning still takes the bite.")


func _verify_resize_and_bank() -> void:
	var hunt := _duel()
	var boss := hunt.enemies[0]
	boss.position = Vector2(hunt.size.x - 160.0, 108.0)
	hunt.player.position = boss.position + Vector2(105.0, 78.0)
	hunt.step(STEP, Vector2.ZERO)
	var before := boss.attack_target
	_check(is_equal_approx(before.x, hunt.size.x - boss.radius) and before.y > boss.position.y,
		"The diagonal warning stops at the legal bank without shifting its angle.")
	var next_size := hunt.size * Vector2(1.2, 1.4)
	var scale := next_size / hunt.size
	hunt.set_size(next_size)
	var adjusted := before * scale
	_check(boss.attack_target.is_equal_approx(adjusted) and boss.attack_direction.is_equal_approx(boss.position.direction_to(adjusted))
		and is_equal_approx(boss.attack_range, boss.position.distance_to(adjusted)), "Resizing keeps warning and travel aligned to the same scaled lane.")
	hunt.player.position = boss.position + Vector2(0.0, 185.0)
	_check(_wait_for(hunt, boss, Combat.Attack.STRIKE), "The resized warning still turns into a bite.")
	for _tick in range(20):
		if boss.position.x >= hunt.size.x - 85.0:
			break
		hunt.step(STEP, Vector2.ZERO)
	var smaller := hunt.size * Vector2(0.5, 0.65)
	var inset := Vector2.ONE * boss.radius
	var scaled_position := boss.position * (smaller / hunt.size)
	var scaled_target := boss.attack_target * (smaller / hunt.size)
	_check(scaled_position.x > smaller.x - boss.radius and scaled_target.x > smaller.x - boss.radius,
		"The shrinking fixture places the uncorrected center and target beyond the legal bank.")
	hunt.set_size(smaller)
	var clamped_end := scaled_target.clamp(inset, smaller - inset)
	_check(boss.position.is_equal_approx(scaled_position.clamp(inset, smaller - inset))
		and boss.attack_target.is_equal_approx(clamped_end)
		and is_equal_approx(boss.attack_range, boss.position.distance_to(clamped_end)),
		"Shrinking the room during a strike keeps both the boss center and locked endpoint inside the legal bank.")
	_check(_wait_for(hunt, boss, Combat.Attack.RECOVER) and boss.position.is_equal_approx(clamped_end),
		"The bite finishes at the corrected lane endpoint without retargeting.")


func _verify_tail_sweep() -> void:
	var hunt := _duel()
	var boss := hunt.enemies[0]
	boss.attack_count = 2
	hunt.player.position = boss.position + Vector2(128.0, 0.0)
	hunt.step(STEP, Vector2.ZERO)
	var at := boss.position
	_check(boss.attack_progress > 0.0 and not boss.attack_bite and boss.attack_arc > PI
		and Vector2.from_angle(boss.angle).dot(boss.attack_direction) < -0.99,
		"The third warning is the existing broad fan with the tail pointing into it.")
	_check(_wait_for(hunt, boss, Combat.Attack.RECOVER) and boss.position.is_equal_approx(at)
		and hunt.player.hp == hunt.player.max_hp - boss.damage, "The tail strikes within its fan without advancing the boss.")


func _verify_tide() -> void:
	var hunt := _duel()
	var boss := hunt.enemies[0]
	var initial_save := hunt.snapshot()
	var first: Rect2 = hunt.hazards[0].rect
	var second: Rect2 = hunt.hazards[1].rect
	_check(hunt.hazards[0].active and not hunt.hazards[1].active and not hunt.hazards[2].active,
		"The boss encounter starts with one flooded mud bank and two open paths.")
	boss.hp = floori(boss.max_hp * 0.5) - 1
	hunt._wave_elapsed = 20.0
	hunt.step(STEP, Vector2.ZERO)
	_check(hunt.hazards[0].active and hunt.hazards[1].warning and not hunt.hazards[1].active
		and is_equal_approx(hunt._player_speed_factor(second.get_center()), 1.0),
		"Below half HP, the next bank is marked during the primary bite while it is still dry.")
	hunt.player.position += Vector2(0.0, 155.0)
	_check(_wait_for(hunt, boss, Combat.Attack.STRIKE) and not hunt.hazards[0].active
		and hunt.hazards[1].active and not hunt.hazards[1].warning
		and is_equal_approx(hunt._player_speed_factor(first.get_center()), 1.0)
		and hunt._player_speed_factor(second.get_center()) < 1.0, "The bite onset floods that marked bank and reopens the old path.")
	_check(_wait_for(hunt, boss, Combat.Attack.RECOVER) and not boss.vulnerable, "The late follow-up holds the opening until both bites finish.")
	hunt.player.position = boss.position - Vector2(145.0, 0.0)
	_check(_wait_for(hunt, boss, Combat.Attack.WINDUP) and boss.attack_bite
		and hunt.hazards[1].active and not hunt.hazards[2].warning, "The chained bite keeps the latest tide without an extra switch.")
	hunt.player.position += Vector2(0.0, 110.0)
	_check(_wait_for(hunt, boss, Combat.Attack.RECOVER) and boss.vulnerable, "Greatjaw exposes its flank after the late pair.")
	_check(_wait_for(hunt, boss, Combat.Attack.SEEK), "Greatjaw returns to seeking after the late pair.")
	hunt.player.position = boss.position + Vector2(145.0, 0.0)
	_check(_wait_for(hunt, boss, Combat.Attack.WINDUP) and hunt.hazards[2].warning and hunt.hazards[1].active,
		"The next primary bite announces the next dry-to-wet bank.")

	var restored := Combat.new()
	_check(restored.restore(initial_save) and restored.hazards[0].active and not restored.hazards[1].active
		and not restored.hazards[2].warning, "Resuming the pre-wave save restarts the encounter's tide.")
	hunt.start(0, MARSH)
	hunt._wave_elapsed = 4.3
	hunt._update_hazards()
	_check(hunt.hazards[0].warning and not hunt.hazards[0].active,
		"Ordinary marsh waves retain their independent periodic mud warning.")
