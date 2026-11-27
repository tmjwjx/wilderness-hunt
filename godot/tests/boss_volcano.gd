extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	_verify_ordinary_fissures()
	_verify_eruption()
	_verify_late_chain()
	print("Volcano boss: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)


func _boss_hunt() -> Combat:
	var hunt := Combat.new()
	hunt.start(0, 3)
	hunt.wave = hunt.wave_count() - 1
	hunt._begin_wave(false, false)
	hunt.weapons.fill("")
	hunt._spawn_in = INF
	return hunt


func _advance_until(hunt: Combat, condition: Callable) -> bool:
	for tick in range(240):
		if condition.call():
			return true
		hunt.step(STEP, Vector2.ZERO)
	return condition.call()


func _any_fissure_lit(hunt: Combat) -> bool:
	return hunt.hazards.any(func(hazard: Dictionary): return hazard.warning or hazard.active)


func _verify_ordinary_fissures() -> void:
	var hunt := Combat.new()
	hunt.start(0, 3)
	var fissure: Dictionary = hunt.hazards[0]
	var rect: Rect2 = fissure.rect
	hunt.player.position = rect.get_center()
	hunt._wave_elapsed = 4.7
	hunt._update_hazards()
	_check(fissure.warning and not fissure.active and hunt.player.hp == hunt.player.max_hp,
		"Ordinary waves still warn at the normal terrain timer.")
	hunt._wave_elapsed = 5.05
	hunt._update_hazards()
	_check(is_equal_approx(fissure.warning_progress, 0.5) and hunt.player.hp == hunt.player.max_hp,
		"The on-ground warning is halfway filled halfway through the actual warning window.")
	hunt._wave_elapsed = 5.7
	hunt._update_hazards()
	_check(fissure.active and not fissure.warning and is_zero_approx(fissure.warning_progress) and hunt.damage_taken.get(-1, 0) == 16,
		"Eruption clears the warning progress and deals ordinary damage.")
	_check(hunt.player.position.is_equal_approx(rect.get_center() + Vector2.LEFT * 22.0),
		"A hit in the middle of a vertical fissure pushes toward its nearest side.")
	var horizontal := Rect2(100, 100, 350, 64)
	hunt.hazards.clear()
	hunt._add_hazard(Rect2(horizontal.position / hunt.size, horizontal.size / hunt.size), "fissure", 0.0)
	hunt.player.position = horizontal.get_center() + Vector2(85, 8)
	hunt.player.invincible = 0.0
	var before := hunt.player.position
	hunt._update_hazards()
	_check(hunt.player.position.is_equal_approx(before + Vector2.DOWN * 22.0),
		"A hit in a horizontal fissure uses the nearest edge even far from its long-axis center.")


func _verify_eruption() -> void:
	var hunt := _boss_hunt()
	var boss := hunt.enemies[0]
	var first: Dictionary = hunt.hazards[0]
	var second: Dictionary = hunt.hazards[1]
	var third: Dictionary = hunt.hazards[2]
	var first_rect: Rect2 = first.rect
	var second_rect: Rect2 = second.rect
	var safe := hunt.size * Vector2(0.5, 0.5)
	var cues: Array[StringName] = []
	hunt.cue_played.connect(func(cue: StringName): cues.append(cue))
	hunt._wave_elapsed = 5.7
	hunt._update_hazards()
	_check(not _any_fissure_lit(hunt) and cues.is_empty(), "Boss-wave fissures wait for Ashback instead of the terrain timer.")

	hunt.player.position = first_rect.get_center()
	boss.attack_time = 0.0
	hunt.step(STEP, Vector2.ZERO)
	_check(boss.warns_with_fissures() and boss.attack_range == 0.0 and not boss.attack_lands,
		"Ashback uses arena fissures for its windup instead of a circular strike or leap.")
	_check(_advance_until(hunt, func() -> bool: return first.warning) and not second.warning and not third.warning,
		"The first real fissure warns alone.")
	hunt.player.position = safe
	_check(_advance_until(hunt, func() -> bool: return second.warning) and first.warning and not third.warning
		and float(first.warning_progress) > float(second.warning_progress),
		"The fissures show their own warning progress during Ashback's staggered buildup.")
	_check(_advance_until(hunt, func() -> bool: return third.warning) and first.warning and second.warning,
		"The third real fissure is announced separately.")
	hunt.player.position = second_rect.get_center()
	_check(_advance_until(hunt, func() -> bool: return second.active) and hunt.player.hp == hunt.player.max_hp - 16,
		"Standing within the second rectangle at eruption time causes one real terrain hit.")
	_check(hunt.damage_taken.get(-1, 0) == 16 and not hunt.damage_taken.has(boss.kind),
		"Fissure damage is attributed to terrain and records actual health lost.")
	hunt.player.position = safe
	_check(_advance_until(hunt, func() -> bool: return not first.active) and (third.warning or third.active),
		"The first fissure opens again before the rest finish, giving the hunter a safe lane.")
	hunt.player.position = first_rect.get_center()
	_check(_advance_until(hunt, func() -> bool: return boss.attack == Combat.Attack.RECOVER)
		and boss.vulnerable and cues.count(&"fissure_warning") == 3, "An early eruption finishes and exposes Ashback after three warnings.")
	_check(hunt.metrics.fissures_avoided == 1 and hunt.player.hp == hunt.player.max_hp - 16,
		"Clearing a warned fissure earns one dodge, while the hit and the remote fissure earn none.")
	_check(_advance_until(hunt, func() -> bool: return boss.attack == Combat.Attack.WINDUP)
		and not boss.warns_with_fissures() and boss.attack_range > 0.0 and not _any_fissure_lit(hunt),
		"In the first phase Ashback follows the eruption with a separate, linear charge cycle.")


func _verify_late_chain() -> void:
	var hunt := _boss_hunt()
	var boss := hunt.enemies[0]
	var safe := hunt.size * Vector2(0.5, 0.5)
	var cues: Array[StringName] = []
	hunt.cue_played.connect(func(cue: StringName): cues.append(cue))
	hunt.player.position = safe
	boss.attack_count = 1
	boss.hp = floori(boss.max_hp * 0.5) - 1
	boss.attack_time = 0.0
	hunt.step(STEP, Vector2.ZERO)
	_check(boss.warns_with_fissures() and boss.charge_remaining == 1, "The late sequence always puts the eruption before the charge.")
	_check(_advance_until(hunt, func() -> bool: return boss.attack == Combat.Attack.RECOVER)
		and not boss.vulnerable and hunt.player.hp == hunt.player.max_hp and not _any_fissure_lit(hunt),
		"Every fissure finishes before the chain advances, and standing outside the rectangles is safe.")
	_check(_advance_until(hunt, func() -> bool: return boss.attack == Combat.Attack.WINDUP)
		and not boss.warns_with_fissures() and not boss.attack_is_ground and boss.attack_arc == 0.0
		and boss.attack_range > 0.0 and cues.count(&"boss_warning") == 2 and not _any_fissure_lit(hunt),
		"The late charge has its own line and sound warning after the eruptions.")
	var origin := boss.position
	hunt.player.position = origin + boss.attack_direction * 120.0 + boss.attack_direction.orthogonal() * 125.0
	_check(_advance_until(hunt, func() -> bool: return boss.attack == Combat.Attack.RECOVER)
		and boss.position.distance_to(origin) > 120.0 and boss.vulnerable and hunt.player.hp == hunt.player.max_hp,
		"A sidestep evades the charge and the weakness window opens after both hazards.")
