extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Regions = preload("res://scripts/region_catalog.gd")
const STEP := 0.02

var failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	_verify_rootball_coverage()
	_verify_rootball_line_of_sight()
	_verify_herd_charge()
	_verify_herd_leader_loss()
	_verify_herd_capacity()
	_verify_copper_reinforcements()
	print("First-release content mechanics: %s." % ("passed" if failures == 0 else "%d failures" % failures))
	quit(0 if failures == 0 else 1)


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr(message)


func _hunt(hunter: int, region: int) -> Combat:
	var hunt := Combat.new()
	hunt.rng.seed = 53328
	hunt.start(hunter, region)
	# Leave only the configured targets and spawns in each combat fixture.
	hunt.hazards.clear()
	hunt._spawn_in = 1000.0
	return hunt


func _rootball_hunt() -> Combat:
	for index in range(Catalog.HUNTERS.size()):
		if Catalog.HUNTERS[index].id == "herbalist":
			return _hunt(index, 0)
	check(false, "The herbalist must have a normal Rootball loadout.")
	return _hunt(0, 0)


func _place_enemies(hunt: Combat, offsets: Array[Vector2]) -> void:
	for offset in offsets:
		hunt._spawn_enemy(hunt.player.position + offset, Catalog.EnemyKind.BOAR)


func _throw_and_check(hunt: Combat, offset: Vector2, message: String) -> void:
	var expected := hunt.player.position + offset
	hunt.step(0.2, Vector2.ZERO)
	check(hunt.zones.size() == 1 and hunt.zones[0].position.is_equal_approx(expected), message)


func _verify_rootball_coverage() -> void:
	var hunt := _rootball_hunt()
	var solo := Vector2(-65, 0)
	var near := Vector2(175, 0)
	var far := Vector2(260, 0)
	_place_enemies(hunt, [solo, near, far, Vector2(210, 35)])
	_throw_and_check(hunt, near, "Rootball targets three clustered beasts ahead of a nearer solo beast.")
	check(hunt.enemies[0].hp == hunt.enemies[0].max_hp and hunt.enemies[1].hp < hunt.enemies[1].max_hp
		and hunt.enemies[2].hp < hunt.enemies[2].max_hp and hunt.enemies[3].hp < hunt.enemies[3].max_hp,
		"Rootball damages the selected cluster and leaves the outlying beast untouched.")

	hunt = _rootball_hunt()
	hunt.weapons[0] = "bramble"
	_place_enemies(hunt, [solo, near, far, Vector2(210, 35)])
	_throw_and_check(hunt, solo, "The ordinary Bramble still targets the nearest beast.")

	hunt = _rootball_hunt()
	_place_enemies(hunt, [solo, near, Vector2(290, 0)])
	_throw_and_check(hunt, solo, "Equal Rootball coverage favors the closest enemy.")

	hunt = _rootball_hunt()
	hunt.owned_items.append("thorn_bunch")
	hunt._rebuild_stats()
	_place_enemies(hunt, [solo, near, Vector2(290, 0)])
	_throw_and_check(hunt, near, "The Rootball loadout bonus changes which enemy can cover the cluster.")
	check(not hunt.zones.is_empty() and is_equal_approx(hunt.zones[0].radius, float(Catalog.WEAPONS.bramble_root.radius) + 15.0),
		"Rootball uses the same equipment-adjusted radius to target and to strike.")


func _verify_rootball_line_of_sight() -> void:
	var solo := Vector2(-65, 0)
	var cluster := Vector2(175, 0)
	var pack: Array[Vector2] = [solo, cluster, Vector2(210, 24), Vector2(210, -24)]
	var hunt := _rootball_hunt()
	hunt.hazards.append({"kind": "roots", "active": true, "rect": Rect2(hunt.player.position + Vector2(98, -45), Vector2(35, 90))})
	_place_enemies(hunt, pack)
	_throw_and_check(hunt, solo, "Blocked cluster centers cannot be selected through forest roots.")

	hunt = _rootball_hunt()
	_place_enemies(hunt, [solo, Vector2(330, 0), Vector2(350, 30), Vector2(350, -30)])
	_throw_and_check(hunt, solo, "Out-of-range cluster centers cannot be selected.")

	hunt = _rootball_hunt()
	_place_enemies(hunt, pack)
	var boss := Vector2(-178, 70)
	hunt._spawn_enemy(hunt.player.position + boss, Catalog.EnemyKind.BOSS)
	hunt.enemies.back().vulnerable = true
	_throw_and_check(hunt, boss, "A valid exposed boss overrides cluster coverage.")

	hunt = _rootball_hunt()
	_place_enemies(hunt, pack)
	hunt._spawn_enemy(hunt.player.position + boss, Catalog.EnemyKind.BOSS)
	hunt.enemies.back().vulnerable = true
	hunt.hazards.append({"kind": "roots", "active": true, "rect": Rect2(hunt.player.position + Vector2(-136, 37), Vector2(42, 52))})
	_throw_and_check(hunt, cluster, "An exposed boss behind roots does not suppress a valid cluster target.")


func _herd_hunt() -> Combat:
	var hunt := _hunt(1, 3)
	var spawn := Combat.Spawn.new(hunt.player.position + Vector2(-225, 0), Regions.Kind.CHARRED_MANE)
	spawn.left = 0.0
	hunt.spawns.append(spawn)
	return hunt


func _advance_until(hunt: Combat, enemy: Combat.Enemy, attack: int) -> bool:
	for tick in range(100):
		if enemy.attack == attack:
			return true
		hunt.step(STEP, Vector2.ZERO)
	return false


func _verify_herd_charge() -> void:
	var hunt := _herd_hunt()
	var encountered: Array[String] = []
	var cues: Array[StringName] = []
	hunt.beast_encountered.connect(func(id: String): encountered.append(id))
	hunt.cue_played.connect(func(cue: StringName): cues.append(cue))
	var rng_before := hunt.rng.state
	hunt.step(STEP, Vector2.ZERO)
	check(hunt.enemies.size() == 3 and hunt.rng.state == rng_before,
		"The ordinary spawn commit creates the Herdleader with two escorts and leaves the RNG sequence intact.")
	if hunt.enemies.size() != 3:
		return
	var leader := hunt.enemies[0]
	var escorts: Array[Combat.Enemy] = [hunt.enemies[1], hunt.enemies[2]]
	check(encountered == ["charred_mane", "ash_mane", "ash_mane"], "Herd members are discovered through the standard signal.")
	for escort in escorts:
		check(escort.kind == Regions.Kind.ASH_MANE and escort.radius < leader.radius and escort.formation_leader == leader,
			"Both escorts are smaller Ash Manes and belong only to this leader.")

	check(_advance_until(hunt, leader, Combat.Attack.WINDUP), "The Herdleader begins a normal warned charge.")
	for escort in escorts:
		check(escort.attack == Combat.Attack.WINDUP and escort.attack_direction.is_equal_approx(leader.attack_direction)
			and is_equal_approx(escort.attack_progress, leader.attack_progress), "Escorts show the first charge warning on the leader's timer.")
	check(cues.count(&"elite_warning") == 1, "The group emits a single elite charge warning.")
	var direction := leader.attack_direction
	check((escorts[0].position - leader.position).dot(direction.orthogonal()) < 0.0
		and (escorts[1].position - leader.position).dot(direction.orthogonal()) > 0.0, "Escorts flank the leader's line.")
	hunt.player.position += Vector2(0, 110)
	check(_advance_until(hunt, leader, Combat.Attack.STRIKE), "The leader commits the first charge.")
	var starts: Array[Vector2] = [escorts[0].position, escorts[1].position]
	for escort in escorts:
		check(escort.attack == Combat.Attack.STRIKE and escort.attack_direction.is_equal_approx(direction),
			"Both escorts start the dash in the original warned direction.")
	check(_advance_until(hunt, leader, Combat.Attack.RECOVER), "The group completes its initial charge.")
	for index in range(escorts.size()):
		var escort := escorts[index]
		check((escort.position - starts[index]).dot(direction) > 65.0 and escort.formation_leader == null and escort.attack == Combat.Attack.RECOVER,
			"An escort finishes its own dash and breaks away into normal recovery.")
	check(_advance_until(hunt, leader, Combat.Attack.WINDUP), "The elite keeps its existing follow-up charge.")
	check(escorts.all(func(escort: Combat.Enemy): return escort.attack != Combat.Attack.WINDUP),
		"The second elite warning applies only to the Herdleader.")


func _verify_herd_leader_loss() -> void:
	var hunt := _herd_hunt()
	hunt.step(STEP, Vector2.ZERO)
	if hunt.enemies.size() != 3:
		check(false, "Leader-loss fixture needs two escorts.")
		return
	var leader := hunt.enemies[0]
	check(_advance_until(hunt, leader, Combat.Attack.WINDUP), "Leader-loss fixture starts during the first tell.")
	leader.hp = 0
	hunt.step(STEP, Vector2.ZERO)
	check(hunt.enemies.size() == 2, "Losing the leader leaves its two escorts active.")
	for escort in hunt.enemies:
		check(escort.formation_leader == null and escort.attack == Combat.Attack.SEEK and is_zero_approx(escort.attack_progress),
			"Removing the leader releases the escort and cancels its synchronized warning.")
	var remaining := hunt.enemies[0] if hunt.enemies.size() == 2 else null
	if remaining != null:
		check(_advance_until(hunt, remaining, Combat.Attack.WINDUP), "A released ash beast can start an independent attack.")


func _verify_herd_capacity() -> void:
	var hunt := _herd_hunt()
	var pending := Combat.Spawn.new(Vector2(82, 82), Regions.Kind.ROCK_SHEEP)
	pending.left = 8.0
	hunt.spawns.append(pending)
	for index in range(82):
		var at := Vector2(110.0 + (index % 11) * 58.0, 75.0 + floorf(index / 11.0) * 54.0)
		hunt._spawn_enemy(at, Regions.Kind.ROCK_SHEEP)
	check(hunt.enemies.size() == 81 and hunt._available_spawn_slots() == 0,
		"A pending leader reserves three slots alongside the ordinary pending beast.")
	hunt.step(STEP, Vector2.ZERO)
	check(hunt.enemies.size() == 84 and hunt.spawns.size() == 1 and hunt.enemies[81].kind == Regions.Kind.CHARRED_MANE,
		"Committing the reserved marker produces a full leader group at the cap.")
	pending.left = 0.0
	hunt.step(STEP, Vector2.ZERO)
	check(hunt.enemies.size() + hunt.spawns.size() <= 85, "A due marker stays within the normal wave cap.")

	hunt = _hunt(1, 3)
	hunt.wave = 14
	for index in range(83):
		hunt._spawn_enemy(Vector2(90 + index, 90), Regions.Kind.ROCK_SHEEP)
	hunt._spawn_enemy(Vector2(145, 105), Regions.Kind.CHARRED_MANE)
	check(hunt.enemies.size() == 83, "Direct spawns defer the whole leader group when only two slots remain.")
	var pool := hunt._spawn_pool(hunt.wave)
	var seed_with_leader := -1
	for sample_seed in range(100):
		hunt.rng.seed = sample_seed
		if pool[hunt.rng.randi_range(0, pool.size() - 1)] == Regions.Kind.CHARRED_MANE:
			seed_with_leader = sample_seed
			break
	check(seed_with_leader >= 0, "Capacity fixture includes a deterministic leader draw.")
	hunt.rng.seed = seed_with_leader
	hunt._plan_spawn()
	check(hunt.spawns.size() == 1 and hunt.spawns[0].kind != Regions.Kind.CHARRED_MANE,
		"A leader roll with two slots left schedules a legal single beast.")
	var rng_before := hunt.rng.state
	var oversized: Array[int] = [Regions.Kind.CHARRED_MANE]
	var random := RandomNumberGenerator.new()
	random.state = rng_before
	random.randi_range(0, oversized.size() - 1)
	check(hunt._pick_spawn_kind(oversized, 2) == -1 and hunt.rng.state == random.state,
		"An oversized-only pool defers after exactly the ordinary draw.")

	hunt = _herd_hunt()
	hunt.wave = hunt.wave_count() - 1
	hunt._spawn_enemy(Vector2(90, 90), Regions.Kind.ASH_GIANT)
	hunt._spawn_enemy(Vector2(145, 105), Regions.Kind.ROCK_SHEEP)
	hunt.step(STEP, Vector2.ZERO)
	check(hunt.enemies.size() == 5 and hunt.spawns.is_empty(), "A full leader group can use the final two free boss-wave slots.")
	hunt._spawn_enemy(Vector2(160, 120), Regions.Kind.ROCK_SHEEP)
	check(hunt.enemies.size() == 5, "The boss wave retains its five-beast cap.")


func _verify_copper_reinforcements() -> void:
	var hunt := _hunt(9, 3)
	hunt.wave = 11
	hunt._enter_camp()
	if not hunt.choose_route(1) or not hunt.continue_hunt():
		check(false, "Copper cap fixture enters the chosen Volcano route.")
		return
	var copper := int(Regions.Kind.COPPER_LIZARD)
	var sheep := int(Regions.Kind.ROCK_SHEEP)
	check(hunt._spawn_pool(hunt.wave).count(copper) == 4, "Hold the Vent still gives Copper Lizards higher spawn weight.")
	for index in range(3):
		hunt._spawn_enemy(Vector2(100 + index * 72, 80), copper)
	hunt.spawns.append(Combat.Spawn.new(Vector2(360, 80), copper))
	var only_copper := [copper]
	var rng_before := hunt.rng.state
	check(hunt._pick_spawn_kind(only_copper, 6) == -1 and hunt.rng.state == rng_before,
		"Three living Copper Lizards and one marker fill the species cap before drawing.")
	check(hunt._pick_spawn_kind([copper, sheep, copper], 6) == sheep,
		"A full Copper group leaves the rest of the wave free to reinforce.")
	hunt.enemies[0].hp = 0
	check(hunt._pick_spawn_kind(only_copper, 6) == copper, "A defeated Copper Lizard frees a reinforcement slot.")
	hunt.enemies[0].hp = 1
	for difficulty in [1, 2]:
		hunt.difficulty_index = difficulty
		check(hunt._pick_spawn_kind(only_copper, 6) == copper, "Hard and Primal keep their Copper Lizard pressure.")
