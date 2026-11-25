extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Regions = preload("res://scripts/region_catalog.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_verify_longarm_ape()
	_verify_bigcheek_frog()
	_verify_branch_leopard()
	_verify_leap_blocked_by_roots()
	_verify_leap_target_after_resize()
	print("Elite follow-ups: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _verify_longarm_ape() -> void:
	var hunt := _hunt(1)
	var ape := _start_attack(hunt, Regions.Kind.LONG_ARM_APE)
	var first := ape.attack_target
	var runner := first + Vector2.DOWN * 136.0
	hunt.player.position = runner
	var hp := hunt.player.hp
	_check(_advance_until(hunt, ape, Combat.Attack.RECOVER) and hunt.player.hp == hp,
		"Longarm Ape resolves its first warning at the original site.")
	var first_impact := hunt._wave_elapsed
	_check(_advance_until(hunt, ape, Combat.Attack.WINDUP) and ape.attack_chained and ape.attack_target.is_equal_approx(runner),
		"Longarm Ape aims its second warning at the runner's new location.")
	_check(hunt._wave_elapsed > first_impact + 0.25, "Both stone impacts have separate warning and recovery intervals.")
	hunt.player.position = first
	_check(_advance_until(hunt, ape, Combat.Attack.RECOVER) and hunt.player.hp == hp,
		"Moving back to the area where the first stone fell avoids the second.")

	hunt = _hunt(1)
	ape = _start_attack(hunt, Regions.Kind.LONG_ARM_APE)
	first = ape.attack_target
	hp = hunt.player.hp
	_check(_advance_until(hunt, ape, Combat.Attack.RECOVER) and hunt.player.hp == hp - ape.damage,
		"The first stone damages a hunter who stays in its warning circle.")
	_check(_advance_until(hunt, ape, Combat.Attack.WINDUP) and first.distance_to(ape.attack_target) > ape.attack_range,
		"Longarm Ape selects a different second landing even if the hunter stays still.")
	hunt.player.position = ape.attack_target
	_check(_advance_until(hunt, ape, Combat.Attack.RECOVER) and hunt.player.hp == hp - 2 * ape.damage,
		"The second stone resolves damage on its own timer at the warned location.")


func _verify_bigcheek_frog() -> void:
	var hunt := _hunt(2)
	hunt.player.position = Vector2(315.0, Combat.EDGE + 5.0)
	var frog := _start_attack(hunt, Regions.Kind.CHEEK_FROG)
	var first := frog.attack_target
	var second := frog.follow_up_target
	var gap := first.distance_to(second)
	_check(gap > frog.attack_range and gap < frog.attack_range * 2.0 and second.y > first.y,
		"Both frog landing centers are adjacent and inside the arena, even next to its edge.")
	hunt.player.position = first + Vector2.LEFT * 140.0
	var hp := hunt.player.hp
	_check(_advance_until(hunt, frog, Combat.Attack.RECOVER) and hunt.player.hp == hp,
		"Frog mud lands first at the initially signaled location.")
	_check(_advance_until(hunt, frog, Combat.Attack.WINDUP) and frog.attack_chained and frog.attack_target.is_equal_approx(second),
		"The neighboring second mud circle was locked before the first impact.")
	hunt.player.position = first
	_check(_advance_until(hunt, frog, Combat.Attack.RECOVER) and hunt.player.hp == hp,
		"The first mud site stays safe while the adjacent second site resolves.")


func _verify_branch_leopard() -> void:
	var hunt := _hunt(1)
	var leopard := _start_attack(hunt, Regions.Kind.BRANCH_LEOPARD)
	var first := leopard.attack_target
	var first_warning := leopard.attack_time
	var first_radius := leopard.attack_range
	var hp := hunt.player.hp
	hunt.player.position = first + Vector2.DOWN * 205.0
	_check(_advance_until(hunt, leopard, Combat.Attack.RECOVER) and leopard.position.is_equal_approx(first) and hunt.player.hp == hp,
		"Branch Leopard still dives to its first predicted landing circle when it misses.")
	_check(_advance_until(hunt, leopard, Combat.Attack.WINDUP) and leopard.attack_chained and leopard.attack_lands
		and is_equal_approx(first.distance_to(leopard.attack_target), Combat.SHORT_LEAP_REACH)
		and leopard.attack_time < first_warning and leopard.attack_range < first_radius,
		"A miss triggers one visibly shorter second leap from the first landing site.")
	var second := leopard.attack_target
	hunt.player.position = second
	_check(_advance_until(hunt, leopard, Combat.Attack.RECOVER) and leopard.position.is_equal_approx(second)
		and hunt.player.hp == hp - leopard.damage and leopard.charge_remaining == 0,
		"The second pounce lands at its own warning, damages there, and ends the sequence.")

	hunt = _hunt(1)
	leopard = _start_attack(hunt, Regions.Kind.BRANCH_LEOPARD)
	hp = hunt.player.hp
	_check(_advance_until(hunt, leopard, Combat.Attack.RECOVER) and hunt.player.hp == hp - leopard.damage and leopard.charge_remaining == 0,
		"A first pounce that lands on the hunter has no follow-up.")
	_check(_advance_until(hunt, leopard, Combat.Attack.SEEK) and not leopard.attack_chained,
		"After the successful pounce the leopard returns to its ordinary seek.")


func _verify_leap_blocked_by_roots() -> void:
	var hunt := _hunt(1)
	var first := hunt.player.position
	_add_root(hunt, Rect2(first + Vector2(-45.0, 130.0), Vector2(90.0, 16.0)))
	var leopard := _start_attack(hunt, Regions.Kind.BRANCH_LEOPARD)
	hunt.player.position = first + Vector2.DOWN * 160.0
	var blocked := first + Vector2.DOWN * Combat.SHORT_LEAP_REACH
	_check(hunt._terrain_contains(blocked, "roots", leopard.radius)
		and not hunt._terrain_contains(hunt.player.position, "roots", Combat.HUNTER_CONTACT_RADIUS)
		and blocked.distance_to(hunt.player.position) < Combat.SHORT_LEAP_RADIUS,
		"The uncorrected short-leap center would be blocked by the root and damage a hunter beyond it.")
	_check(_advance_until(hunt, leopard, Combat.Attack.RECOVER) and leopard.position.is_equal_approx(first),
		"The first leap reaches the near side of the root.")
	_check(_advance_until(hunt, leopard, Combat.Attack.WINDUP) and leopard.attack_chained,
		"The missed first leap still enables a second warning.")
	var landing := leopard.attack_target
	_check(landing.is_equal_approx(first) and not hunt._terrain_contains(landing, "roots", leopard.radius),
		"The second warning stays on the legal side when neither movement axis can reach the target.")
	_check(_advance_until(hunt, leopard, Combat.Attack.RECOVER) and leopard.position.is_equal_approx(landing)
		and hunt.player.hp == hunt.player.max_hp, "The warning, body and damage agree on the corrected spot.")


func _verify_leap_target_after_resize() -> void:
	var hunt := _hunt(1)
	var first := hunt.player.position
	_add_root(hunt, Rect2(first + Vector2(-66.0, -40.0), Vector2(50.0, 80.0)))
	var leopard := _start_attack(hunt, Regions.Kind.LEOPARD)
	var origin := leopard.position
	_add_root(hunt, Rect2(origin + Vector2(16.0, -40.0), Vector2(50.0, 80.0)))
	_check(leopard.attack_target.is_equal_approx(first), "An ordinary leap keeps a safe unscaled target.")
	var scale := Vector2(0.79, 1.0)
	hunt.set_size(hunt.size * scale)
	var landing := leopard.attack_target
	_check(hunt._terrain_contains(first * scale, "roots", leopard.radius)
		and hunt._terrain_contains(origin * scale, "roots", leopard.radius)
		and not hunt._terrain_contains(landing, "roots", leopard.radius) and not landing.is_equal_approx(first * scale),
		"Resizing finds a legal circle even when both the original target and fallback now overlap root padding.")
	_check(_advance_until(hunt, leopard, Combat.Attack.RECOVER) and leopard.position.is_equal_approx(landing)
		and hunt.player.hp == hunt.player.max_hp, "An ordinary leopard lands and damages at the rescaled warning.")


func _add_root(hunt: Combat, rect: Rect2) -> void:
	hunt.hazards.append({"kind": "roots", "rect": rect, "active": true, "warning": false})


func _hunt(region: int) -> Combat:
	var hunt := Combat.new()
	hunt.start(0, region)
	hunt.weapons.fill("")
	hunt.hazards.clear()
	hunt._spawn_in = INF
	return hunt


func _start_attack(hunt: Combat, kind: int) -> Combat.Enemy:
	hunt._spawn_enemy(hunt.player.position + Vector2.RIGHT * 245.0, kind)
	var enemy := hunt.enemies[0]
	enemy.attack_time = 0.0
	hunt.step(STEP, Vector2.ZERO)
	_check(enemy.attack == Combat.Attack.WINDUP and enemy.attack_is_ground, "The elite begins a ground warning.")
	return enemy


func _advance_until(hunt: Combat, enemy: Combat.Enemy, state: int) -> bool:
	for tick in range(150):
		if enemy.attack == state:
			return true
		hunt.step(STEP, Vector2.ZERO)
	return enemy.attack == state


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
