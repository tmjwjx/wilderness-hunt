extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Regions = preload("res://scripts/region_catalog.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	_verify_mud_croc()
	_verify_lane_under_pressure()
	_verify_birds()
	_verify_ashmane()
	print("Ordinary beast attacks: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)


func _hunt(region: int, kind: int, at: Vector2, hunter: Vector2) -> Combat:
	var hunt := Combat.new()
	hunt.rng.seed = 11309
	hunt.start(0, region)
	hunt.player.position = hunter
	hunt.weapons.fill("")
	hunt._spawn_in = INF
	hunt.hazards.clear()
	hunt._spawn_enemy(at, kind)
	return hunt


func _hazard(hunt: Combat, rect: Rect2, key: String) -> void:
	hunt._add_hazard(Rect2(rect.position / hunt.size, rect.size / hunt.size), key, 0.0)


func _until(hunt: Combat, enemy: Combat.Enemy, state: int) -> bool:
	for _tick in range(150):
		if enemy.attack == state:
			return true
		hunt.step(STEP, Vector2.ZERO)
	return enemy.attack == state


func _start_tell(hunt: Combat) -> Combat.Enemy:
	var beast := hunt.enemies[0]
	beast.attack_time = 0.0
	hunt.step(STEP, Vector2.ZERO)
	return beast


func _verify_mud_croc() -> void:
	for inside in [false, true]:
		var start := Vector2(430, 300)
		var hunt := _hunt(2, Regions.Kind.MUD_CROC, start, start + Vector2(175, 0))
		_hazard(hunt, Rect2(395, 257, 92, 81), "mud")
		hunt._wave_elapsed = 5.65
		var seed := hunt.rng.state
		var slots := hunt._available_spawn_slots()
		var beast := _start_tell(hunt)
		var target := beast.attack_target
		_check(beast.lane_attack == "mud_lunge" and beast.attack == Combat.Attack.WINDUP
			and beast.attack_progress > 0.0 and beast.uses_locked_lane() and not beast.attack_is_ground
			and hunt._terrain_contains(start, "mud") and beast.position.is_equal_approx(start),
			"Mud Croc marks a fixed water-tell lane while still in the shallows.")
		hunt.player.position = start + Vector2(112, beast.lane_half_width() - 1.0 if inside else beast.lane_half_width() + 1.0)
		_check(_until(hunt, beast, Combat.Attack.STRIKE) and beast.attack_target.is_equal_approx(target)
			and hunt.player.hp == hunt.player.max_hp, "The water tell does not track the hunter or hit early.")
		hunt.step(STEP, Vector2.ZERO)
		_check(beast.position.x > start.x and beast.position.x < target.x, "Mud Croc travels along the water lane without teleporting.")
		_check(_until(hunt, beast, Combat.Attack.RECOVER) and beast.position.is_equal_approx(target)
			and hunt.player.hp == hunt.player.max_hp - (beast.damage if inside else 0),
			"The swept lunge hits inside the rendered width and misses just outside it.")
		_check(hunt.rng.state == seed and hunt.enemies.size() == 1 and hunt._available_spawn_slots() == slots,
			"The ordinary attack has no extra random draws or spawn footprint.")


func _verify_lane_under_pressure() -> void:
	var start := Vector2(400, 300)
	var hunt := _hunt(2, Regions.Kind.MUD_CROC, start, start + Vector2.RIGHT * 175.0)
	var croc := _start_tell(hunt)
	var destination := croc.attack_target
	var direction := croc.attack_direction
	hunt._spawn_enemy(start + Vector2.DOWN * 5.0, Catalog.EnemyKind.BOAR)
	hunt.step(STEP, Vector2.ZERO)
	_check(croc.position.is_equal_approx(start) and croc.attack_target.is_equal_approx(destination)
		and croc.attack_direction.is_equal_approx(direction), "An overlapping beast cannot shift a locked warning.")
	hunt.enemies.remove_at(1)
	hunt.player.position = start - Vector2.RIGHT * 65.0
	hunt._attack_melee(Catalog.WEAPONS.hammer_shove, Vector2.RIGHT, 10, 0, 120.0, "hammer")
	_check(croc.hp == croc.max_hp - 10 and croc.position.is_equal_approx(start),
		"A blow lands without pushing the committed attacker off its warning.")
	hunt.player.position = destination + direction.orthogonal() * (croc.lane_half_width() + 1.0)
	_check(_until(hunt, croc, Combat.Attack.RECOVER) and croc.position.is_equal_approx(destination)
		and hunt.player.hp == hunt.player.max_hp, "The originally shown boundary stays reliable through the final movement.")

	hunt = _hunt(2, Regions.Kind.MUD_CROC, start, start + Vector2.RIGHT * 175.0)
	croc = _start_tell(hunt)
	destination = croc.attack_target
	direction = croc.attack_direction
	_check(_until(hunt, croc, Combat.Attack.STRIKE), "The crowded endpoint fixture begins the actual lunge.")
	var side := direction.orthogonal()
	croc.position = destination - direction * 2.0
	hunt._align_locked_lane(croc)
	hunt._spawn_enemy(destination - side * 4.0, Catalog.EnemyKind.BOAR)
	hunt.player.position = destination + side * (croc.lane_half_width() + 4.5)
	hunt.step(STEP, Vector2.ZERO)
	_check(croc.attack == Combat.Attack.RECOVER and croc.position.is_equal_approx(destination)
		and hunt.player.hp == hunt.player.max_hp, "The final step cannot cause a separate pushed body hit outside the marked lane.")


func _verify_birds() -> void:
	var start := Vector2(470, 300)
	var flight_lengths: Array[float] = []
	for kind in [Regions.Kind.REED_BIRD, Regions.Kind.RED_BIRD]:
		var is_reed: bool = kind == Regions.Kind.REED_BIRD
		var hunt := _hunt(2 if is_reed else 3, kind, start, start + Vector2(134 if is_reed else 202, 0))
		var bird := hunt.enemies[0]
		hunt.step(STEP, Vector2.ZERO)
		var lateral := absf(bird.position.y - start.y)
		_check(lateral > (1.0 if is_reed else 0.6), "The bird approaches from the side rather than in a straight chase.")
		bird.position = start
		bird = _start_tell(hunt)
		var direction := bird.attack_direction
		var target := bird.attack_target
		flight_lengths.append(bird.attack_range)
		_check(bird.attack_progress > 0.0 and bird.uses_locked_lane() and not bird.attack_is_ground
			and (is_zero_approx(direction.y) if is_reed else absf(direction.y) > 0.06),
			"Reedbird locks a quick skim and Redbeak locks an oblique pounce.")
		hunt.player.position = start + direction * bird.attack_range * 0.6 + direction.orthogonal() * (bird.lane_half_width() + 2.0)
		_check(_until(hunt, bird, Combat.Attack.RECOVER) and bird.position.is_equal_approx(target)
			and hunt.player.hp == hunt.player.max_hp, "Sidestepping the bird's marked rail avoids its locked attack.")
		hunt = _hunt(2 if is_reed else 3, kind, start, start + Vector2(134 if is_reed else 202, 0))
		bird = _start_tell(hunt)
		var ending := bird.attack_target
		hunt.player.position = ending + bird.attack_direction * (bird.lane_half_width() - 0.2)
		_check(_until(hunt, bird, Combat.Attack.RECOVER) and bird.position.is_equal_approx(ending)
			and hunt.player.hp == hunt.player.max_hp - bird.damage, "The final portion of the warned bird lane also hits.")
	_check(flight_lengths[0] < 150.0 and flight_lengths[1] > flight_lengths[0] + 70.0,
		"The short Reedbird skim and longer Redbeak pounce retain distinct reach.")


func _verify_ashmane() -> void:
	var start := Vector2(440, 310)
	for near_fissure in [false, true]:
		var hunt := _hunt(3, Regions.Kind.ASH_MANE, start, start + Vector2(126, 0))
		var seam := Rect2(467, 300, 40, 90)
		if near_fissure:
			_hazard(hunt, seam, "fissure")
		hunt._wave_elapsed = 4.24
		var beast := _start_tell(hunt)
		_check(beast.attack_progress > 0.0 and not beast.uses_locked_lane(), "Ashmane retains its ordinary short charge.")
		hunt.player.position += Vector2(0, 125.0)
		_check(_until(hunt, beast, Combat.Attack.RECOVER) and beast.position.x > seam.end.x,
			"Ashmane finishes its short charge before choosing its return.")
		var from := beast.position
		_check(beast.returning_around_fissure == near_fissure, "The return detour requires a fissure on the path back.")
		for _tick in range(40):
			hunt.step(STEP, Vector2.ZERO)
			if near_fissure:
				_check(not seam.has_point(beast.position), "The Ashmane recovery path stays on the safe side of the fissure.")
		if near_fissure:
			_check(absf(beast.position.y - from.y) > 12.0 and beast.position.x < from.x,
				"The Ashmane turns along the bank rather than simply stopping or reversing through the fissure.")
		else:
			_check(beast.position.is_equal_approx(from), "Away from fissures, ordinary charge recovery stays stationary.")
