extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Regions = preload("res://scripts/region_catalog.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	_verify_sequential_separation()
	_verify_mice()
	_verify_badgers()
	_verify_badger_root_screen()
	_verify_root_corner_tolerance()
	_verify_longhoof()
	_verify_rock_sheep()
	print("Ordinary beast groups: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)


func _hunt(region: int, hunter_at: Vector2) -> Combat:
	var hunt := Combat.new()
	hunt.rng.seed = 18813
	hunt.start(0, region)
	hunt.weapons.fill("")
	hunt._spawn_in = INF
	hunt.hazards.clear()
	hunt.player.position = hunter_at
	return hunt


func _spawn(hunt: Combat, kind: int, at: Vector2) -> Combat.Enemy:
	hunt._spawn_enemy(at, kind)
	return hunt.enemies.back()


func _hazard(hunt: Combat, rect: Rect2, kind: String) -> void:
	hunt._add_hazard(Rect2(rect.position / hunt.size, rect.size / hunt.size), kind, 0.0)


func _queue_mouse(hunt: Combat, at: Vector2, wait: float) -> void:
	var marker := Combat.Spawn.new(at, Combat.EnemyKind.MOUSE)
	marker.left = wait
	hunt.spawns.append(marker)


func _verify_sequential_separation() -> void:
	var hunt := _hunt(0, Vector2(760, 305))
	var middle := _spawn(hunt, Combat.EnemyKind.BOAR, Vector2(300, 300))
	var left := _spawn(hunt, Combat.EnemyKind.BOAR, Vector2(290, 300))
	var right := _spawn(hunt, Combat.EnemyKind.BOAR, Vector2(326, 300))
	for beast in hunt.enemies:
		beast.staggered = 1.0
	var reach := (middle.radius + right.radius) * Combat.BEAST_SEPARATION_FACTOR
	_check(middle.position.distance_to(right.position) > reach, "The right beast initially sits outside separation reach.")
	hunt._update_enemies(STEP)
	_check(left.position.x < 290.0 and right.position.x > 326.0,
		"The first push moves the middle beast into range of its next neighbor in the same simulation step.")


func _verify_mice() -> void:
	var hunt := _hunt(0, Vector2(760, 305))
	var edge := Combat.SPAWN_MARGIN
	var selected := Vector2(hunt.size.x - edge, 310)
	_queue_mouse(hunt, Vector2(edge, 246), 0.0)
	hunt.step(STEP, Vector2.ZERO)
	var state := hunt.rng.state
	var gathered := hunt._mouse_pack_spawn(selected, Combat.SpawnEdge.RIGHT, Combat.ALL_EDGES)
	_check(is_equal_approx(gathered.x, edge) and absf(gathered.y - 246.0) < 35.0 and hunt.rng.state == state,
		"An eligible scheduled Mouse uses a nearby entry point without a new random draw.")
	_check(hunt._mouse_pack_spawn(selected, Combat.SpawnEdge.RIGHT, Combat.VERTICAL_EDGES).is_equal_approx(selected),
		"Rallying another Mouse does not ignore the route's preferred sides.")
	hunt.difficulty_index = 1
	_check(hunt._mouse_pack_spawn(selected, Combat.SpawnEdge.RIGHT, Combat.ALL_EDGES).is_equal_approx(selected),
		"On higher difficulty, Mouse clustering never changes the already chosen edge.")

	hunt = _hunt(0, Vector2(760, 305))
	_queue_mouse(hunt, Vector2(edge, 246), 0.0)
	_queue_mouse(hunt, Vector2(edge, 298), 0.12)
	_queue_mouse(hunt, Vector2(edge, 333), 0.25)
	var slots := hunt._available_spawn_slots()
	var rng_before := hunt.rng.state
	for _tick in range(19):
		hunt.step(STEP, Vector2.ZERO)
	_check(hunt.enemies.size() == 3 and hunt.spawns.is_empty()
		and hunt._available_spawn_slots() == slots and hunt.rng.state == rng_before,
		"Committing staggered Mouse arrivals spends their original slots and no new random draws.")
	if hunt.enemies.size() != 3:
		return
	var leader := hunt.enemies[0]
	var tail := hunt.enemies[2]
	_check(hunt.enemies[1].formation_leader == leader and tail.formation_leader == leader
		and leader.group_entry_edge == Combat.SpawnEdge.LEFT,
		"New Mice entering from the same edge join an existing small pack.")
	var before := tail.position
	var gap := tail.position.distance_to(leader.position)
	for _tick in range(38):
		hunt.step(STEP, Vector2.ZERO)
	_check(tail.position.x > before.x + 30.0 and tail.position.distance_to(leader.position) < gap - 20.0,
		"A following Mouse advances from the edge and closes toward its leader's lane.")
	hunt.player.position = leader.position + Vector2(75, 0)
	var flank_before := hunt.enemies[1].position
	hunt.step(STEP, Vector2.ZERO)
	_check(hunt.enemies[1].formation_leader == null and tail.formation_leader == null
		and hunt.enemies[1].position.distance_to(hunt.player.position) < flank_before.distance_to(hunt.player.position),
		"The pack splits near the hunter and its members pursue independently.")
	hunt.weapons[0] = "axe"
	hunt._weapon_cooldowns[0] = 0.0
	hunt._fire(0.2)
	var caught := 0
	for mouse in hunt.enemies:
		if mouse.hp <= 0:
			caught += 1
	_check(caught >= 2, "A close sweep can cut down several still-nearby Mice.")

	hunt = _hunt(0, Vector2(760, 305))
	_queue_mouse(hunt, Vector2(edge, 102), 0.0)
	_queue_mouse(hunt, Vector2(118, edge), 0.0)
	hunt.step(STEP, Vector2.ZERO)
	_check(hunt.enemies[0].formation_leader == null and hunt.enemies[1].formation_leader == null,
		"Near neighbors from different arrival edges do not form a Mouse pack.")

	hunt = _hunt(0, Vector2(940, 310))
	_queue_mouse(hunt, Vector2(edge, 210), 0.0)
	_queue_mouse(hunt, Vector2(edge, 254), 0.0)
	hunt.step(STEP, Vector2.ZERO)
	_check(hunt.enemies[1].formation_leader == hunt.enemies[0], "The expiry check starts with a valid pack.")
	hunt._wave_elapsed += Combat.MOUSE_PACK_ENTRY_TIME
	hunt.step(STEP, Vector2.ZERO)
	_check(hunt.enemies[1].formation_leader == null, "A pack farther from the hunter still expires after its entry window.")


func _verify_badgers() -> void:
	var hunt := _hunt(1, Vector2(620, 310))
	var leader := _spawn(hunt, Regions.Kind.BADGER, Vector2(380, 310))
	var rear_left := _spawn(hunt, Regions.Kind.BADGER, Vector2(346, 278))
	var rear_right := _spawn(hunt, Regions.Kind.BADGER, Vector2(352, 340))
	var nearby := _spawn(hunt, Regions.Kind.BADGER, Vector2(406, 351))
	var rng_before := hunt.rng.state
	var free_slots := hunt._available_spawn_slots()
	hunt.step(STEP, Vector2.ZERO)
	_check(rear_left.formation_leader == leader and rear_right.formation_leader == leader
		and rear_left.group_slot != rear_right.group_slot and nearby.formation_leader == null,
		"Nearby Badgers use at most two distinct follower lanes and never chain leaders.")
	_check(hunt.enemies.size() == 4 and hunt._available_spawn_slots() == free_slots and hunt.rng.state == rng_before,
		"Forming a group uses neither extra beast slots nor random draws.")

	hunt.player.position = leader.position + Vector2(120, 0)
	var positions: Array[Vector2] = [leader.position, rear_left.position, rear_right.position]
	hunt.step(STEP, Vector2.ZERO)
	_check(leader.group_return_until > hunt._wave_elapsed and leader.group_return_direction.is_equal_approx(Vector2.LEFT)
		and leader.position.x < positions[0].x and rear_left.position.x < positions[1].x and rear_right.position.x < positions[2].x,
		"The approaching Badger leader and both followers briefly turn back together.")
	for _tick in range(35):
		hunt.step(STEP, Vector2.ZERO)
	var before := leader.position
	hunt.step(STEP, Vector2.ZERO)
	_check(leader.position.x > before.x, "The Badgers resume their approach after one short retreat.")

	nearby.position = Vector2(125, 125)
	rear_left.hp = 0
	hunt.step(STEP, Vector2.ZERO)
	_check(leader.group_slots == 1 << rear_right.group_slot and rear_right.formation_leader == leader,
		"Clearing one tail releases its slot and leaves only the surviving follower.")


func _verify_badger_root_screen() -> void:
	var hunt := _hunt(1, Vector2(720, 310))
	_hazard(hunt, Rect2(400, 270, 20, 80), "roots")
	var left := _spawn(hunt, Regions.Kind.BADGER, Vector2(367, 302))
	var right := _spawn(hunt, Regions.Kind.BADGER, Vector2(439, 318))
	hunt.step(STEP, Vector2.ZERO)
	_check(left.group_slots == 0 and right.formation_leader == null, "Badgers cannot form one group through a wall of roots.")


func _verify_root_corner_tolerance() -> void:
	var hunt := _hunt(1, Vector2(760, 305))
	_hazard(hunt, Rect2(257.6, 148.8, 190.4, 49.6), "roots")
	var from := Vector2(448.0009, 132.7763)
	var to := Vector2(448.0005, 202.1195)
	_check(hunt._blocking_terrain(from, to).has_area(),
		"A path grazing the outside corner retains the engine's segment tolerance.")


func _verify_longhoof() -> void:
	var hunt := _hunt(2, Vector2(860, 310))
	_hazard(hunt, Rect2(230, 190, 470, 245), "mud")
	hunt._wave_elapsed = 6.0
	var leader := _spawn(hunt, Regions.Kind.LONGHOOF, Vector2(500, 310))
	var first := _spawn(hunt, Regions.Kind.LONGHOOF, Vector2(463, 356))
	var second := _spawn(hunt, Regions.Kind.LONGHOOF, Vector2(425, 278))
	var lone := _spawn(hunt, Regions.Kind.LONGHOOF, Vector2(245, 404))
	hunt.step(STEP, Vector2.ZERO)
	_check(first.formation_leader == leader and second.formation_leader == leader and lone.formation_leader == null,
		"Nearby Longhoof form a file while a distant individual chases on its own.")
	var lead_at := leader.position
	var lone_at := lone.position
	hunt.step(STEP, Vector2.ZERO)
	_check(absf(leader.position.distance_to(lead_at) - leader.speed * Combat.LONGHOOF_MUD_SPEED * STEP) < 0.001
		and absf(lone.position.distance_to(lone_at) - lone.speed * 0.78 * STEP) < 0.001,
		"The file crosses mud quickly while an ungrouped Longhoof is slowed.")
	for _tick in range(52):
		hunt.step(STEP, Vector2.ZERO)
	_check(leader.position.x > first.position.x and first.position.x > second.position.x
		and absf(first.position.y - leader.position.y) < 12.0 and absf(second.position.y - leader.position.y) < 12.0,
		"Both followers converge to separate places behind the leader, in single file.")
	leader.hp = 0
	var before := first.position
	hunt.step(STEP, Vector2.ZERO)
	_check(first.formation_leader == null and second.formation_leader == null
		and first.group_rejoin_at > hunt._wave_elapsed and second.group_rejoin_at > hunt._wave_elapsed
		and absf(first.position.distance_to(before) - first.speed * 0.78 * STEP) < 0.001,
		"Cutting down the file's leader immediately removes the mud advantage and prevents instant regrouping.")


func _verify_rock_sheep() -> void:
	var hunt := _hunt(3, Vector2(713, 310))
	var seam := Rect2(491, 220, 43, 190)
	_hazard(hunt, seam, "fissure")
	hunt._wave_elapsed = 4.65
	var leader := _spawn(hunt, Regions.Kind.ROCK_SHEEP, Vector2(447, 310))
	var member := _spawn(hunt, Regions.Kind.ROCK_SHEEP, Vector2(419, 275))
	var before := leader.position
	hunt.step(STEP, Vector2.ZERO)
	_check(hunt.hazards[0].warning and not hunt.hazards[0].active
		and absf(leader.position.y - before.y) > 0.2 and member.formation_leader == leader,
		"Rock Sheep steer aside on the warning and gather on the same safe side.")
	for _tick in range(75):
		hunt.step(STEP, Vector2.ZERO)
		_check(not seam.has_point(leader.position) and not seam.has_point(member.position),
			"Sheep and flockmates avoid the warned and active fissure.")

	hunt = _hunt(3, Vector2(713, 310))
	_hazard(hunt, seam, "fissure")
	hunt._wave_elapsed = 5.8
	leader = _spawn(hunt, Regions.Kind.ROCK_SHEEP, seam.get_center())
	for _tick in range(30):
		hunt.step(STEP, Vector2.ZERO)
	_check(hunt.hazards[0].active and not seam.has_point(leader.position),
		"A sheep caught inside during eruption moves out to safety.")

	hunt = _hunt(3, Vector2(713, 310))
	_hazard(hunt, seam, "fissure")
	hunt.hazards[0].warning = true
	leader = _spawn(hunt, Regions.Kind.ROCK_SHEEP, Vector2(553, 310))
	var unsafe_slot := leader.position - Vector2.RIGHT * 24.0 - Vector2.RIGHT.orthogonal() * 25.0
	member = _spawn(hunt, Regions.Kind.ROCK_SHEEP, unsafe_slot)
	hunt._join_ordinary_group(leader, member)
	for _tick in range(30):
		hunt._follow_ordinary_group(member, STEP, 1.0)
	_check(member.formation_leader == leader and not seam.has_point(member.position),
		"A follower abandons a formation slot on a fissure as soon as its warning starts.")
