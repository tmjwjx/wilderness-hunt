extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Arena = preload("res://scripts/arena.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Progress = preload("res://scripts/hunt_progress.gd")
const RunStore = preload("res://scripts/run_store.gd")
var failures := 0

func _initialize() -> void:
	verify.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr(message)

func verify() -> void:
	var original := Combat.new()
	original.start()
	var v1 := original.snapshot()
	for key in [
		"region_index", "difficulty_index", "run_id", "metrics", "damage_taken", "healed_since_wave", "equipment",
		"trial", "wave_pickup_materials", "camp_supply_materials",
	]:
		v1.erase(key)
	v1.version = 1
	check(Combat.is_valid_snapshot(v1), "v1 checkpoint validates")
	var migration := Combat.new()
	check(migration.restore(v1) and migration.snapshot().version == 2 and not migration.run_id.is_empty(), "v1 migrates to normal dry valley v2")
	check(not migration.trial_summary().complete_clock, "v1 resumes with a partial trial clock")
	var timing: Array[float] = []
	for region in range(Catalog.REGIONS.size()):
		for difficulty in range(Combat.DIFFICULTY_COUNT):
			var hunt := Combat.new()
			hunt.rng.seed = 166
			hunt.start(0, region, difficulty)
			check(hunt.wave_count() == 16 and hunt.region_index == region and hunt.difficulty_index == difficulty, "selected region/difficulty")
			hunt.step(0.17, Vector2.ZERO)
			if region == 0:
				timing.append(hunt._spawn_in)
			for wave in range(15):
				check(Combat.is_valid_snapshot(hunt.snapshot()), "valid wave %d/%d/%d" % [region,difficulty,wave])
				hunt.seconds_left = 0.001
				hunt.step(0.02, Vector2.ZERO)
				check(hunt.phase == Combat.Phase.COLLECT, "pickup phase")
				hunt.step(Combat.COLLECT_TIME, Vector2.ZERO)
				check(hunt.phase == Combat.Phase.CAMP and Combat.is_valid_snapshot(hunt.snapshot()), "valid camp")
				if not hunt.route_options.is_empty():
					check(hunt.choose_route(wave % 2), "choose regional route")
					check(Combat.is_valid_snapshot(hunt.snapshot()), "routed camp persists")
				check(hunt.continue_hunt(), "continue region")
				if wave == 1:
					check(not hunt.hazards.is_empty() and hunt.hazards[0].kind == hunt.region().terrain, "regional hazards")
			if not check_enemy_present(hunt):
				continue
			var boss := hunt.enemies[0]
			check(Catalog.is_boss(boss.kind) and boss.kind == hunt.region().boss, "regional boss")
			var resumed := Combat.new()
			check(resumed.restore(hunt.snapshot()) and resumed.region_index == region and resumed.difficulty_index == difficulty and resumed.run_id == hunt.run_id, "v2 resumes region, difficulty and run ID")
			var cues: Array[StringName] = []
			hunt.cue_played.connect(func(cue: StringName): cues.append(cue))
			hunt.player.position = boss.position + Vector2(150.0, 0.0)
			boss.attack_time = 0.0
			hunt.step(0.005, Vector2.ZERO)
			check(boss.attack_progress > 0.0 and cues.count(&"boss_warning") == 1, "boss shows and sounds a warning before striking")
			match region:
				0: check(not boss.attack_is_ground and not boss.attack_bite and boss.attack_arc == 0.0, "Dry Valley opens with a charge lane")
				1: check(boss.attack_is_ground and boss.attack_target == hunt.player.position, "Forest opens with a marked rockfall")
				2: check(boss.attack_bite and not boss.attack_is_ground and not boss.attack_lands, "Marsh opens with a locked bite lane")
				3: check(boss.warns_with_fissures() and not boss.attack_lands, "Volcano opens with a stationary fissure command")
			boss.hp = 0
			hunt.step(0.01, Vector2.ZERO)
			check(hunt.phase == Combat.Phase.WON and hunt.snapshot().is_empty(), "boss win")
	check(timing.size() == 3 and timing[0] > timing[1] and timing[1] > timing[2], "spawn pressure increases by difficulty")
	var terrain := Combat.new()
	terrain.start(0, 1)
	var root: Rect2 = terrain.hazards[0].rect
	var beside := Vector2(root.position.x - 15.0, root.get_center().y)
	check(terrain._move_around_terrain(beside, Vector2(15.5, 0.0), 12.0) == beside, "roots block movement")
	terrain.start(0, 2)
	terrain._wave_elapsed = 6.0
	terrain._update_hazards()
	check(terrain._player_speed_factor(terrain.hazards[0].rect.get_center()) < 1.0, "mud slows")
	terrain.start(0, 3)
	terrain.player.position = terrain.hazards[0].rect.get_center()
	terrain._wave_elapsed = 6.0
	terrain._update_hazards()
	check(terrain.player.hp < terrain.player.max_hp, "fissure causes damage")
	check(terrain.damage_taken.get(-1, 0) == terrain.player.max_hp - terrain.player.hp, "damage sources count health actually lost")
	terrain.player.position = Vector2(70,70)
	terrain._wave_elapsed = 8.0
	terrain._update_hazards()
	check(terrain.metrics.fissures_avoided == 0, "touched fissure not credited")
	verify_terrain_pursuit()
	verify_dry_ridge()
	verify_dust_sight()
	verify_route_approaches()
	verify_paired_approaches()
	verify_boss_reinforcement_windows()
	verify_warning_cues()
	verify_trial_metrics()
	verify_stock_affordability()
	verify_equipment()
	verify_weapon_quote()
	verify_progress()
	print("World hunt checks: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)


func check_enemy_present(hunt: Combat) -> bool:
	var present := not hunt.enemies.is_empty()
	check(present, "a regional boss appears on the last wave")
	return present


func verify_dust_sight() -> void:
	var hunt := Combat.new()
	hunt.start()
	hunt.wave = 2
	hunt._prepare_hazards()
	hunt.player.position = hunt.hazards[0].rect.get_center()
	hunt._wave_elapsed = 5.0
	hunt._update_hazards()
	check(hunt.hazards[0].warning and not hunt.hunter_in_dust() and hunt._target_sight(500.0) == 500.0,
		"Dust warning leaves the hunter's visibility unchanged.")
	hunt._wave_elapsed = 6.0
	hunt._update_hazards()
	check(hunt.hunter_in_dust() and is_equal_approx(hunt._target_sight(500.0), 315.0),
		"Active dust shortens auto-aim sight from a hunter inside the band.")
	check(Arena.dust_beast_tint(180.0, false) == Color.WHITE
		and Arena.dust_beast_tint(550.0, true) == Color.WHITE
		and Arena.dust_beast_tint(270.0, false).a > Arena.dust_beast_tint(500.0, false).a
		and Arena.dust_beast_tint(500.0, false).a >= 0.5,
		"The arena keeps nearby beasts and the boss clear while reducing distant silhouettes.")


func verify_terrain_pursuit() -> void:
	for region in [0,1]:
		var game := Combat.new()
		game.start(0,region,0)
		game.wave = 3
		game._begin_wave(false,false)
		for hazard in game.hazards:
			if hazard.kind not in Combat.SOLID_TERRAIN:
				continue
			var rect: Rect2 = hazard.rect
			for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				for radius: float in [10.0, 24.0, 35.0]:
					var offset := dir * (absf(dir.dot(rect.size))*0.5 + radius + 12.0)
					var enemy := Combat.Enemy.new(rect.get_center()-offset,Catalog.EnemyKind.BOAR,Catalog.enemy(Catalog.EnemyKind.BOAR))
					enemy.radius = radius
					game.player.position = rect.get_center()+offset
					if game._inside_solid_terrain(enemy.position,radius) or game._inside_solid_terrain(game.player.position,radius):
						continue
					for i in range(1200):
						game._move_enemy(enemy,1.0/60.0)
						if enemy.position.distance_to(game.player.position)<8.0:
							break
					check(enemy.position.distance_to(game.player.position) < 8.0, "Pursuit around %s from %s at radius %s" % [hazard.kind, dir, radius])


func verify_dry_ridge() -> void:
	var hunt := Combat.new()
	hunt.set_size(Vector2(1240.0, 620.0))
	hunt.start(1, 0)
	check(hunt.hazards.is_empty(), "The introductory wave stays open.")
	hunt.seconds_left = 0.001
	hunt.step(0.02, Vector2.ZERO)
	hunt.step(Combat.COLLECT_TIME, Vector2.ZERO)
	check(hunt.continue_hunt(), "The second wave starts through the normal camp action.")
	var rocks := hunt.hazards.filter(func(hazard: Dictionary) -> bool: return hazard.kind == "rocks")
	check(rocks.size() == 2 and rocks[0].active and rocks[1].active, "The second Dry Valley wave opens a pass between two solid ridges.")
	if rocks.size() != 2:
		return
	var upper: Rect2 = rocks[0].rect
	var lower: Rect2 = rocks[1].rect
	var gap_y := (upper.end.y + lower.position.y) * 0.5
	var entry := Vector2(upper.position.x - 30.0, gap_y)
	var exit := Vector2(upper.end.x + 30.0, gap_y)
	var approach := Vector2(entry.x, upper.get_center().y)
	var body := Combat.HUNTER_CONTACT_RADIUS
	var boss := Combat.Enemy.new(approach - Vector2(35.0, 0.0), Catalog.EnemyKind.BOSS, Catalog.enemy(Catalog.EnemyKind.BOSS))
	check(hunt._move_around_terrain(approach, Vector2(25.0, 0.0), body) == approach
		and not hunt._blocking_terrain(entry, exit, boss.radius).has_area()
		and hunt._move_around_terrain(entry, exit - entry, body).is_equal_approx(exit),
		"Rocks block movement, and the visible pass fits a hunter or boss.")
	var stopped := hunt._locked_lane_end(boss, Vector2.RIGHT, 260.0)
	check(absf(upper.position.x - boss.radius - stopped.x - 0.1) < 0.01
		and not hunt._inside_solid_terrain(stopped, boss.radius),
		"A locked charge stops at the ridge, matching its planned extent.")
	hunt.player.position = entry
	for offset in [-28.0, 28.0]:
		var chaser := Combat.Enemy.new(exit + Vector2(55.0, offset), Catalog.EnemyKind.BOAR, Catalog.enemy(Catalog.EnemyKind.BOAR))
		for frame in range(220):
			hunt._move_enemy(chaser, 1.0 / 60.0)
			if chaser.position.x < upper.position.x:
				break
		check(chaser.position.x < upper.position.x and chaser.position.y > upper.end.y and chaser.position.y < lower.position.y,
			"Beasts on either side of the passage converge through it when pursuing the hunter.")
	var foremost := Combat.Enemy.new(exit, Catalog.EnemyKind.BOAR, Catalog.enemy(Catalog.EnemyKind.BOAR))
	var further := Combat.Enemy.new(exit + Vector2(39.0, 0.0), Catalog.EnemyKind.BOAR, Catalog.enemy(Catalog.EnemyKind.BOAR))
	var hidden := Combat.Enemy.new(Vector2(exit.x, approach.y), Catalog.EnemyKind.BOAR, Catalog.enemy(Catalog.EnemyKind.BOAR))
	for beast in [foremost, further, hidden]:
		beast.staggered = 3.0
		beast.hp = 300
		hunt.enemies.append(beast)
	for frame in range(44):
		hunt.step(1.0 / 60.0, Vector2.ZERO)
	check(foremost.hp < 300 and further.hp < 300 and hidden.hp == 300,
		"The opening channels a bone spear into two beasts, with cover from the ridge.")


func verify_route_approaches() -> void:
	for region in range(Catalog.REGIONS.size()):
		var baseline := Combat.new()
		baseline.start(0, region, 0)
		baseline.wave = 4
		baseline.hazards.clear()
		baseline._prepare_hazards()
		check(not baseline.hazards.is_empty(), "%s has baseline terrain" % baseline.region().id)
		if baseline.hazards.is_empty():
			continue
		for after_wave in [4, 8, 12]:
			var context := "%s after wave %d" % [baseline.region().id, after_wave]
			var first := verify_route_choice(baseline, after_wave, 0, context)
			var second := verify_route_choice(baseline, after_wave, 1, context)
			check(not first.is_equal_approx(second), context + ": the two choices have different layouts")


func verify_route_choice(baseline: Combat, after_wave: int, choice: int, context: String) -> Rect2:
	var hunt := Combat.new()
	hunt.rng.seed = 1035
	hunt.start(0, baseline.region_index, 0)
	hunt.wave = after_wave - 1
	hunt._enter_camp()
	check(hunt.route_options.size() == 2, context + ": exactly two routes")
	if hunt.route_options.size() != 2:
		return Rect2()
	var route: Dictionary = hunt.route_options[choice]
	context += " / " + String(route.id)
	check(hunt.offers.is_empty() and hunt.materials == Combat.CAMP_SUPPLY and not hunt.continue_hunt(),
		context + ": choices precede trading and route materials start on the next wave")
	var chosen := hunt.choose_route(choice)
	check(chosen, context + ": route can be chosen")
	if not chosen:
		return Rect2()
	check(hunt.offers.size() == Combat.OFFER_COUNT
		and hunt.offers[0].kind == "weapon" and hunt.offers[0].id == route.feature_weapon,
		context + ": current camp stocks the promised weapon")
	var restored := Combat.new()
	var resumed := restored.restore(hunt.snapshot())
	check(resumed and restored.offers == hunt.offers, context + ": route and featured stock persist through restore")
	if not resumed:
		return Rect2()
	var first_layout := Rect2()
	for followup in range(3):
		var continued := hunt.continue_hunt() and restored.continue_hunt()
		check(continued and hunt.wave == after_wave + followup, context + ": depart for wave %d" % (after_wave + followup + 1))
		if not continued:
			return first_layout
		var routed := followup < 2
		check(not hunt.hazards.is_empty() and not restored.hazards.is_empty(), context + ": routed and restored terrain exists")
		if hunt.hazards.is_empty() or restored.hazards.is_empty():
			return first_layout
		var field: Rect2 = hunt.hazards[0].rect
		var original: Rect2 = baseline.hazards[0].rect
		check(field.is_equal_approx(restored.hazards[0].rect) and field.is_equal_approx(original) != routed,
			context + ": terrain changes for two waves and then resets, including after restore")
		if followup == 0:
			first_layout = field
		var expected_pool := baseline._spawn_pool(hunt.wave)
		if routed:
			expected_pool.append_array([route.bonus_kind, route.bonus_kind, route.bonus_kind])
		check(hunt._spawn_pool(hunt.wave) == expected_pool and restored._spawn_pool(hunt.wave) == expected_pool,
			context + ": both routed waves favor the promised beast and the third uses its base pool")
		var expected_edges := Combat.HORIZONTAL_EDGES if route.spawn_axis == "horizontal" else Combat.VERTICAL_EDGES
		check(hunt._preferred_spawn_edges() == (expected_edges if routed else Combat.ALL_EDGES),
			context + ": the preferred edges expire on the third wave")
		for group in range(8):
			hunt._plan_spawn()
			restored._plan_spawn()
			var spawned := hunt.spawns.size() == group + 1 and restored.spawns.size() == group + 1
			check(spawned, context + ": seeded group spawned")
			if not spawned:
				break
			var position: Vector2 = hunt.spawns.back().position
			var edge := spawn_edge(position, hunt.size)
			check(edge >= 0 and (not routed or expected_edges & (1 << edge) != 0),
				context + ": seeded group uses the predicted axis while the route is active")
			check(position.is_equal_approx(restored.spawns.back().position)
				and hunt.spawns.back().kind == restored.spawns.back().kind, context + ": restore repeats seeded encounters")
		var materials_before := hunt.materials
		var expected_supply := Combat.CAMP_SUPPLY + (int(route.loot_bonus) if routed else 0)
		hunt._enter_camp()
		restored._enter_camp()
		check(hunt.materials - materials_before == expected_supply and restored.materials == hunt.materials
			and hunt.camp_supply_materials == expected_supply and restored.camp_supply_materials == expected_supply,
			context + ": actual credited supply includes the promised bonus for exactly two waves")
		check(hunt._featured_weapon().is_empty() and restored._featured_weapon().is_empty(),
			context + ": featured stock is guaranteed only at the route selection camp")
	return first_layout


func verify_paired_approaches() -> void:
	for difficulty in [0, 1, 2]:
		var hunt := Combat.new()
		hunt.rng.seed = 197
		hunt.start(0, 0, difficulty)
		var groups := 3 if difficulty == 2 else 4
		for group in range(groups):
			hunt._plan_spawn()
		check(hunt.spawns.size() == groups + (1 if difficulty > 0 else 0), "only higher difficulties create paired squads")
		if difficulty > 0:
			var first := spawn_edge(hunt.spawns[-2].position, hunt.size)
			var second := spawn_edge(hunt.spawns[-1].position, hunt.size)
			check(first >= 0 and second >= 0 and first != second, "paired squads arrive from distinct legal edges")
			if difficulty == 1:
				check(second == (first ^ 1), "Hard pairs opposite edges")
			else:
				check((first >= Combat.SpawnEdge.LEFT) != (second >= Combat.SpawnEdge.LEFT), "Primal pairs crossing approaches")


func verify_boss_reinforcement_windows() -> void:
	var frame := 1.0 / 60.0
	for region in range(Catalog.REGIONS.size()):
		for difficulty in range(Combat.DIFFICULTY_COUNT):
			var hunt := Combat.new()
			hunt.rng.seed = 660 + region * 3 + difficulty
			hunt.start(0, region, difficulty)
			hunt.wave = hunt.wave_count() - 1
			hunt._begin_wave(false, false)
			var boss := hunt.enemies[0]
			var reinforcement := int(hunt._wave_spec(hunt.wave).pool[0])
			var early_marker := Combat.Spawn.new(Vector2(Combat.SPAWN_MARGIN, 90.0), reinforcement)
			var late_marker := Combat.Spawn.new(Vector2(Combat.SPAWN_MARGIN, 150.0), reinforcement)
			early_marker.left = 0.44
			late_marker.left = 0.02
			hunt.spawns.append_array([early_marker, late_marker])
			hunt._spawn_in = 0.48
			hunt._start_recovery(boss)
			var random_state := hunt.rng.state
			var context := "boss reinforcements %d/%d" % [region, difficulty]
			for _tick in range(36):
				hunt.step(frame, Vector2.ZERO)
			check(boss.vulnerable and hunt.enemies.size() == 1 and hunt.spawns.size() == 2,
				context + ": keeps late and early markers without bringing in reinforcements")
			check(is_equal_approx(hunt._spawn_in, 0.48) and hunt.rng.state == random_state,
				context + ": freezes the next wave of reinforcements")
			check(is_equal_approx(early_marker.left, 0.44) and is_equal_approx(late_marker.left, Combat.SPAWN_WARNING_TIME * 0.5),
				context + ": retains unread warning time and restores a readable late warning")
			for _tick in range(180):
				if not boss.vulnerable:
					break
				hunt.step(frame, Vector2.ZERO)
			check(not boss.vulnerable, context + ": boss exits the counterattack window normally")
			for _tick in range(12):
				hunt.step(frame, Vector2.ZERO)
			check(hunt.enemies.size() == 1 and hunt.spawns.size() == 2,
				context + ": gives time to react after the boss recovers")
			for _tick in range(8):
				hunt.step(frame, Vector2.ZERO)
			check(hunt.enemies.size() == 2 and hunt.spawns.size() == 1 and hunt.spawns[0] == early_marker,
				context + ": admits the first marked beast in warning order")
			for _tick in range(10):
				hunt.step(frame, Vector2.ZERO)
			check(hunt.enemies.size() == 3 and hunt.spawns.size() == 1,
				context + ": resumes normal arrivals and schedules the next marker within the cap")


func spawn_edge(at: Vector2, bounds: Vector2) -> int:
	if is_equal_approx(at.y, Combat.SPAWN_MARGIN):
		return Combat.SpawnEdge.TOP
	if is_equal_approx(at.y, bounds.y - Combat.SPAWN_MARGIN):
		return Combat.SpawnEdge.BOTTOM
	if is_equal_approx(at.x, Combat.SPAWN_MARGIN):
		return Combat.SpawnEdge.LEFT
	if is_equal_approx(at.x, bounds.x - Combat.SPAWN_MARGIN):
		return Combat.SpawnEdge.RIGHT
	return -1


func verify_warning_cues() -> void:
	var hunt := Combat.new()
	hunt.start(0, 3)
	var cues: Array[StringName] = []
	hunt.cue_played.connect(func(cue: StringName): cues.append(cue))
	var elite := Combat.Enemy.new(hunt.player.position + Vector2(60.0, 0.0), 25, Catalog.enemy(25))
	hunt._start_windup(elite, Vector2.LEFT)
	check(cues.count(&"elite_warning") == 1 and elite.attack_progress > 0, "elite heavy strike has its own early cue")
	var fissure: Rect2 = hunt.hazards[0].rect
	hunt.player.position = Vector2(70.0, 70.0)
	hunt._wave_elapsed = 4.7
	hunt._update_hazards()
	check(hunt.hazards[0].warning and not hunt.hazards[0].active and cues.count(&"fissure_warning") == 1,
		"fissure sounds once while still safe")
	hunt._wave_elapsed = 5.7
	hunt._update_hazards()
	hunt._wave_elapsed = 7.8
	hunt._update_hazards()
	check(hunt.metrics.fissures_avoided == 0, "watching a remote eruption does not count as a dodge")
	hunt.player.position = fissure.get_center()
	hunt._wave_elapsed = 16.7
	hunt._update_hazards()
	hunt.player.position = Vector2(70.0, 70.0)
	hunt._wave_elapsed = 17.7
	hunt._update_hazards()
	hunt._wave_elapsed = 19.8
	hunt._update_hazards()
	check(hunt.metrics.fissures_avoided == 1, "leaving a warned fissure before activation counts once")


func verify_trial_metrics() -> void:
	var hunt := Combat.new()
	hunt.start()
	var initial := hunt.snapshot()
	hunt.drops.append(Combat.Drop.new(hunt.player.position, 2))
	hunt.step(0.10, Vector2.ZERO)
	hunt.note_camp_time(12.0)
	hunt.toggle_pause()
	hunt.step(2.0, Vector2.ZERO)
	hunt.note_camp_time(12.0)
	check(is_equal_approx(hunt.trial_summary().battle_seconds, 0.10), "battle timing excludes pause")
	check(hunt.snapshot() == initial, "mid-wave timing leaves checkpoint deterministic")
	hunt.toggle_pause()
	hunt.seconds_left = 0.001
	hunt.step(0.02, Vector2.ZERO)
	check(hunt.phase == Combat.Phase.COLLECT, "trial enters collect phase")
	hunt.drops.append(Combat.Drop.new(hunt.player.position, 3))
	hunt.step(Combat.COLLECT_TIME, Vector2.ZERO)
	hunt.note_camp_time(2.5)

	var current := hunt.trial_summary()
	check(hunt.phase == Combat.Phase.CAMP and hunt.wave_pickup_materials == 5, "actual battle and collect pickups both count")
	check(hunt.camp_supply_materials == Combat.CAMP_SUPPLY and hunt.materials == 5 + Combat.CAMP_SUPPLY, "camp supply counted separately")
	check(is_equal_approx(current.battle_seconds, 0.12 + Combat.COLLECT_TIME), "battle time includes collection")
	check(is_equal_approx(current.shop_seconds, 2.5) and current.route_seconds == 0.0 and current.complete_clock,
		"active camp shop time excludes attempts outside camp")
	check(current.stock_visits == 1 and current.unaffordable_stocks == 0 and current.affordable_offers > 0,
		"first stock is affordable and counted once")
	var saved := hunt.snapshot()
	var resumed := Combat.new()
	check(resumed.restore(saved) and resumed.trial_summary() == current, "idle camp clock survives saved snapshot")
	check(resumed.wave_pickup_materials == 5 and resumed.camp_supply_materials == Combat.CAMP_SUPPLY,
		"pickup and supply amounts survive saved snapshot")
	check(resumed.snapshot() == saved, "camp snapshot round trips without changes")

	var legacy := saved.duplicate(true)
	for key in ["trial", "wave_pickup_materials", "camp_supply_materials"]:
		legacy.erase(key)
	var migrated := Combat.new()
	check(migrated.restore(legacy), "camp snapshot without trial fields still restores")
	check(migrated.wave_pickup_materials == -1 and migrated.camp_supply_materials == -1, "legacy camp does not invent material totals")
	migrated.note_camp_time(0.5)
	check(not migrated.trial_summary().complete_clock and is_equal_approx(migrated.trial_summary().shop_seconds, 0.5),
		"legacy run accumulates a partial clock")
	check(migrated.snapshot().trial == migrated.trial_summary(), "partial clock is saved when returning from camp")

	for index in range(3):
		check(hunt.continue_hunt(), "continue toward first route")
		check(hunt.wave_pickup_materials == 0 and hunt.camp_supply_materials == 0, "new wave resets its material counters")
		hunt.seconds_left = 0.001
		hunt.step(0.02, Vector2.ZERO)
		hunt.step(Combat.COLLECT_TIME, Vector2.ZERO)
	check(not hunt.route_options.is_empty() and hunt.trial_summary().stock_visits == 3, "route choice defers stock count")
	hunt.note_camp_time(1.25)
	var route: Dictionary = hunt.route_options[0]
	check(hunt.choose_route(0), "choose a timed route")
	check(hunt.trial_summary().routes == [String(route.id)] and hunt.trial_summary().stock_visits == 4,
		"route ID and first routed stock are recorded once")
	hunt.note_camp_time(0.75)
	check(is_equal_approx(hunt.trial_summary().route_seconds, 1.25) and is_equal_approx(hunt.trial_summary().shop_seconds, 3.25),
		"route and shop time are split at selection")
	hunt.materials = 120
	check(hunt.refresh_offers() and hunt.trial_summary().stock_visits == 4, "paid refresh is excluded from initial-stock count")
	check(hunt.continue_hunt(), "continue on measured route")
	hunt.drops.append(Combat.Drop.new(hunt.player.position, 4))
	hunt.seconds_left = 0.001
	hunt.step(0.02, Vector2.ZERO)
	hunt.step(Combat.COLLECT_TIME, Vector2.ZERO)
	check(hunt.wave_pickup_materials == 4 and hunt.camp_supply_materials == Combat.CAMP_SUPPLY + int(route.loot_bonus),
		"routed wave displays its actual pickups and route bonus supply")

	saved = hunt.snapshot()
	for change in [
		["battle_seconds", INF], ["shop_seconds", -1.0], ["route_seconds", "1.25"],
		["stock_visits", 16], ["unaffordable_stocks", 16], ["affordable_offers", 64],
		["complete_clock", 1], ["routes", ["unknown"]],
	]:
		var bad := saved.duplicate(true)
		bad.trial[change[0]] = change[1]
		check(not Combat.is_valid_snapshot(bad), "reject invalid trial field %s" % String(change[0]))
	var bad_materials := saved.duplicate(true)
	bad_materials.camp_supply_materials = -2
	check(not Combat.is_valid_snapshot(bad_materials), "reject negative camp supply outside legacy sentinel")


func verify_stock_affordability() -> void:
	var hunt := Combat.new()
	hunt.start()
	hunt._enter_camp()
	var starting_affordable := int(hunt.trial_summary().affordable_offers)
	hunt.materials = Combat.HEAL_PRICE
	hunt.player.hp -= 1
	hunt.offers.assign([{"id": "sling", "kind": "weapon", "price": 6, "purchased": false}])
	hunt._count_initial_stock()
	check(hunt.trial_summary().unaffordable_stocks == 1, "dedicated camp heal is excluded even when affordable")
	hunt.player.hp = hunt.player.max_hp
	hunt.offers.assign([{"id": "red_berries", "kind": "item", "price": 3, "purchased": false}])
	hunt._count_initial_stock()
	check(hunt.trial_summary().unaffordable_stocks == 1 and hunt.trial_summary().affordable_offers == starting_affordable,
		"stock containing only a healing good at full health counts neither a budget failure nor an affordable offer")
	hunt.player.hp -= 1
	hunt._count_initial_stock()
	check(hunt.trial_summary().unaffordable_stocks == 1 and hunt.trial_summary().affordable_offers == starting_affordable + 1,
		"an affordable healing good counts as an offer without a budget failure")
	hunt.materials = 2
	hunt._count_initial_stock()
	check(hunt.trial_summary().unaffordable_stocks == 2 and hunt.trial_summary().affordable_offers == starting_affordable + 1,
		"a relevant healing good over budget counts only as a budget failure")
	hunt.materials = 6
	hunt.offers.assign([
		{"id": "sling", "kind": "weapon", "price": 6, "purchased": false},
		{"id": "axe", "kind": "weapon", "price": 6, "purchased": false},
		{"id": "spear", "kind": "weapon", "price": 7, "purchased": false},
		{"id": "dart", "kind": "weapon", "price": 6, "purchased": true},
	])
	hunt._count_initial_stock()
	check(hunt.trial_summary().unaffordable_stocks == 2 and hunt.trial_summary().affordable_offers == starting_affordable + 3,
		"every eligible affordable offer counts, excluding items over budget or already purchased")


func verify_equipment() -> void:
	var hunt := Combat.new()
	hunt.start()
	hunt.seconds_left = 0.001
	hunt.step(0.02, Vector2.ZERO)
	hunt.step(Combat.COLLECT_TIME, Vector2.ZERO)
	check(hunt.phase == Combat.Phase.CAMP, "can purchase and tune weapons at camp")
	check(hunt.sell_value(0) == -1 and not hunt.sell_weapon(0), "cannot sell the last weapon")
	hunt.materials = 120
	var price := hunt.upgrade_price(0)
	check(hunt.upgrade_weapon(0) and hunt.weapon_levels[0] == 2 and hunt.materials == 120 - price, "upgrade consumes the quoted price")
	check(hunt.upgrade_weapon(0) and hunt.weapon_levels[0] == 3 and not hunt.upgrade_weapon(0), "three-level limit")
	check(hunt.buy_offer(0), "second weapon")
	var bought_id: String = hunt.offers[0].id
	var unsold := hunt.offers.filter(func(offer: Dictionary): return not offer.purchased)
	var retired := unsold.map(func(offer: Dictionary): return offer.id)
	var refresh := hunt.refresh_price()
	var before := hunt.materials
	check(hunt.refresh_offers() and hunt.refresh_price() < 0 and hunt.materials == before - refresh, "refresh is charged once")
	check(not hunt.offers.any(func(offer: Dictionary): return offer.id in retired), "replaced offers do not immediately reappear")
	check(hunt.offers.any(func(offer: Dictionary): return offer.id == bought_id and offer.purchased), "refresh keeps bought stock")
	var sale := hunt.sell_value(1)
	before = hunt.materials
	check(hunt.sell_weapon(1) and hunt.materials == before + sale and hunt.weapon_levels[1] == 0, "sale resets only that slot")
	var saved := hunt.snapshot()
	var copy := Combat.new()
	check(copy.restore(saved) and copy.snapshot() == saved and copy.refresh_price() < 0, "commerce state survives checkpoint")
	hunt.damage_taken[Catalog.EnemyKind.BOAR] = 20
	hunt._write_checkpoint()
	check(copy.restore(hunt.snapshot()) and copy.damage_taken.get(Catalog.EnemyKind.BOAR, 0) == 20, "damage totals survive checkpoint")
	var broken := saved.duplicate(true)
	broken.equipment.levels[0] = 0
	check(not copy.restore(broken), "occupied slot cannot have zero level")


func verify_weapon_quote() -> void:
	var hunt := Combat.new()
	hunt.start()
	hunt._enter_camp()
	hunt.weapons.fill("sling")
	hunt.weapon_levels.fill(1)
	hunt.owned_items.assign(["exchange_bones", "bone_clip"])
	hunt._rebuild_stats()
	hunt.materials = 30
	var quote := hunt.weapon_purchase_cost(1, 2)
	check(hunt.weapon_purchase_cost(1, -1) == -1 and quote == 1, "replacement quote validates slot and combines capped rebates")
	check(hunt.buy_offer(1, 2) and hunt.materials == 30 - quote and hunt.weapons[2] == "axe",
		"replacement deducts precisely the displayed cost")


func verify_progress() -> void:
	var path := OS.get_temp_dir().path_join("world-progress-test-%d.cfg" % OS.get_process_id())
	check(RunStore.clear(path) == OK, "prepare isolated test progress")
	var profile := Progress.new()
	profile.load_from(path)
	check(not profile.region_available(-1) and not profile.region_available(Catalog.REGIONS.size()),
		"fresh profile rejects out-of-range regions")
	check(profile.hunter_available(2) and not profile.hunter_available(3), "fresh profile has three hunters")
	for region in range(Catalog.REGIONS.size()):
		check(profile.region_available(region) and profile.difficulty_available(region, 0)
			and not profile.difficulty_available(region, 1) and not profile.difficulty_available(region, 2),
			"fresh profile opens Ordinary for region %d" % region)
		check(profile.difficulty_hint(region, 0).is_empty() and not profile.difficulty_hint(region, 1).is_empty()
			and not profile.difficulty_hint(region, 2).is_empty(), "each region explains its own higher difficulty")
	var milestone_hunters := [3, 5, 7, 9]
	for region in range(Catalog.REGIONS.size() - 1, -1, -1):
		var game := hunt_result(region, 0, 16, true)
		var unlocked := profile.record_result(game)
		var region_name := tr(String(Catalog.REGIONS[region].name))
		var hunter_name := tr(String(Catalog.HUNTERS[milestone_hunters[region]].name))
		check(unlocked == PackedStringArray([tr("%s · %s") % [region_name, tr(Progress.DIFFICULTIES[1])], hunter_name])
			and profile.has_cleared(region, 0), "first Ordinary victory reports its Hard difficulty and milestone hunter")
		for candidate in range(Catalog.REGIONS.size()):
			check(profile.difficulty_available(candidate, 1) == (candidate >= region)
				and not profile.difficulty_available(candidate, 2), "Ordinary victory only opens Hard for this region")
		check(profile.record_result(game).is_empty(), "duplicate result is not counted twice")
	var restored := Progress.new()
	restored.load_from(path)
	check(restored.run_count == 4 and restored.clear_count == 4 and restored.region_available(3), "four map clears survive restart")
	check(restored.hunter_available(3) and restored.hunter_available(5) and restored.hunter_available(7) and restored.hunter_available(9), "milestone hunters are unlocked")
	check(restored.best_wave(3, 0) == Catalog.REGIONS[3].waves.size(), "tracks best wave per region and difficulty")
	verify_challenge_unlocks(restored, path)
	verify_difficulty_unlocks(restored)
	restored.load_from(path)
	check(restored.unlocked_hunter_count() == 12, "all twelve unlocked hunters survive restart")
	for region in range(Catalog.REGIONS.size()):
		check(restored.difficulty_available(region, 2), "each region's Primal unlock survives restart")
	check(RunStore.clear(path) == OK, "remove isolated test progress")
	verify_legacy_region_access(path)


func verify_legacy_region_access(path: String) -> void:
	var legacy := ConfigFile.new()
	var valley := String(Catalog.REGIONS[0].id)
	var hunter_id := String(Catalog.HUNTERS[3].id)
	legacy.set_value("progress", "version", 1)
	legacy.set_value("progress", "runs", 2)
	legacy.set_value("progress", "clears", 2)
	legacy.set_value("progress", "cleared_routes", {valley + ":0": true, valley + ":1": true})
	legacy.set_value("progress", "unlocked_hunters", {hunter_id: true})
	check(RunStore.write_config(path, legacy) == OK, "prepare progress written when regions opened in order")
	var restored := Progress.new()
	restored.load_from(path)
	check(restored.run_count == 2 and restored.clear_count == 2 and restored.hunter_available(3),
		"prior progress retains counters and hunter unlocks")
	for region in range(Catalog.REGIONS.size()):
		check(restored.difficulty_available(region, 0) and restored.difficulty_available(region, 1) == (region == 0)
			and restored.difficulty_available(region, 2) == (region == 0),
			"prior progress opens all Ordinary hunts and retains region-specific higher difficulties")
	check(RunStore.clear(path) == OK, "remove isolated older progress")


func verify_challenge_unlocks(profile: Progress, path: String) -> void:
	for hunter in [4, 6, 8, 10, 11]:
		check(not profile.hunter_available(hunter), "ordinary milestone clears leave challenge hunter %d locked" % hunter)

	profile.record_result(hunt_result(0, 0, 8, false, {"sweep_kills": 59}))
	profile.record_result(hunt_result(0, 0, 8, false, {"sweep_kills": 1}))
	profile.record_result(hunt_result(1, 0, 8, false, {"sweep_kills": 60}))
	check(not profile.hunter_available(4), "Hide Worker needs 60 axe kills in one valley hunt")
	profile.record_result(hunt_result(0, 0, 8, false, {"sweep_kills": 60}))
	check(profile.hunter_available(4), "60 valley axe kills unlock Hide Worker even on defeat")

	var forest_boss := int(Catalog.REGIONS[1].boss)
	var forest_elites := [forest_boss - 2, forest_boss - 1]
	profile.record_result(hunt_result(1, 0, 12, false, {"elite_kinds": forest_elites}))
	check(not profile.hunter_available(6), "defeat during forest wave 12 does not complete the Reed Tracker challenge")
	profile.record_result(hunt_result(1, 0, 13, false, {"elite_kinds": [forest_elites[0]]}))
	check(not profile.hunter_available(6), "completing wave 12 with one elite species leaves Reed Tracker locked")
	profile.record_result(hunt_result(1, 0, 13, false, {"elite_kinds": forest_elites}))
	check(profile.hunter_available(6), "two forest elite species and wave 12 completed unlock Reed Tracker")

	profile.record_result(hunt_result(1, 0, 8, false, {"heals_survived": 3}))
	var two_recoveries := hunt_result(2, 0, 8, false, {"heals_survived": 2})
	profile.record_result(two_recoveries)
	profile.record_result(two_recoveries)
	check(not profile.hunter_available(8), "two marsh recoveries, duplicate result and other regions do not unlock Herbalist")
	profile.load_from(path)
	profile.record_result(hunt_result(2, 0, 8, false, {"heals_survived": 1}))
	check(profile.hunter_available(8), "a third survived marsh recovery across hunts and a restart unlocks Herbalist")

	profile.record_result(hunt_result(3, 0, 16, true, {"fissures_avoided": 7}))
	profile.record_result(hunt_result(3, 0, 15, false, {"fissures_avoided": 8}))
	check(not profile.hunter_available(10), "victory with seven fissure dodges or eight without a win leaves Ash Runner locked")
	profile.record_result(hunt_result(3, 0, 16, true, {"fissures_avoided": 8}))
	check(profile.hunter_available(10), "eight fissure dodges in one volcano victory unlock Ash Runner")


func verify_difficulty_unlocks(profile: Progress) -> void:
	for region in range(Catalog.REGIONS.size()):
		check(profile.difficulty_available(region, 0) and profile.difficulty_available(region, 1)
			and not profile.difficulty_available(region, 2), "Ordinary opens Hard but not Primal in region %d" % region)
	profile.record_result(hunt_result(0, 1, 16, false))
	check(not profile.difficulty_available(0, 2) and not profile.hunter_available(11),
		"a defeat on Hard's last wave unlocks neither Primal nor Elder Tracker")
	for region in range(Catalog.REGIONS.size()):
		profile.record_result(hunt_result(region, 1, 16, true))
		check(profile.has_cleared(region, 1) and not profile.has_cleared(region, 2), "Hard victory keeps its own clear in region %d" % region)
		check(profile.hunter_available(11), "a Hard victory unlocks Elder Tracker")
		for candidate in range(Catalog.REGIONS.size()):
			check(profile.difficulty_available(candidate, 2) == (candidate <= region),
				"Hard victory in region %d updates Primal access independently for region %d" % [region, candidate])


func hunt_result(region: int, difficulty: int, displayed_wave: int, won: bool, metrics: Dictionary = {}) -> Combat:
	var hunt := Combat.new()
	hunt.start(0, region, difficulty)
	hunt.wave = displayed_wave - 1
	hunt.phase = Combat.Phase.WON if won else Combat.Phase.LOST
	hunt.metrics.merge(metrics, true)
	return hunt
