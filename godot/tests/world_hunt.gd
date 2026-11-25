extends SceneTree

const Combat = preload("res://scripts/combat.gd")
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
	for key in ["region_index", "difficulty_index", "run_id", "metrics", "healed_since_wave", "equipment"]:
		v1.erase(key)
	v1.version = 1
	check(Combat.is_valid_snapshot(v1), "v1 checkpoint validates")
	var migration := Combat.new()
	check(migration.restore(v1) and migration.snapshot().version == 2 and not migration.run_id.is_empty(), "v1 migrates to normal dry valley v2")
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
			hunt.player.position = boss.position + Vector2(150.0, 0.0)
			boss.attack_time = 0.0
			hunt.step(0.005, Vector2.ZERO)
			check(boss.attack_progress > 0.0, "boss readable warning")
			check(boss.attack_is_ground == (region != 0), "distinct boss attack")
			check(boss.attack_lands == (region == 2), "only marsh boss leaps to ground target")
			boss.hp = 0
			hunt.step(0.01, Vector2.ZERO)
			check(hunt.phase == Combat.Phase.WON and hunt.snapshot().is_empty(), "boss win")
	check(timing.size() == 3 and timing[0] > timing[1] and timing[1] > timing[2], "spawn pressure increases by difficulty")
	var terrain := Combat.new()
	terrain.start(0, 1)
	var root: Rect2 = terrain.hazards[0].rect
	var beside := Vector2(root.position.x - 15.0, root.get_center().y)
	check(terrain._move_around_roots(beside, Vector2(15.5, 0.0), 12.0) == beside, "roots block movement")
	terrain.start(0, 2)
	terrain._wave_elapsed = 6.0
	terrain._update_hazards()
	check(terrain._player_speed_factor(terrain.hazards[0].rect.get_center()) < 1.0, "mud slows")
	terrain.start(0, 3)
	terrain.player.position = terrain.hazards[0].rect.get_center()
	terrain._wave_elapsed = 6.0
	terrain._update_hazards()
	check(terrain.player.hp < terrain.player.max_hp, "fissure causes damage")
	terrain.player.position = Vector2(70,70)
	terrain._wave_elapsed = 8.0
	terrain._update_hazards()
	check(terrain.metrics.fissures_avoided == 0, "touched fissure not credited")
	verify_equipment()
	verify_progress()
	print("World hunt checks: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)


func check_enemy_present(hunt: Combat) -> bool:
	var present := not hunt.enemies.is_empty()
	check(present, "a regional boss appears on the last wave")
	return present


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
	var refresh := hunt.refresh_price()
	var before := hunt.materials
	check(hunt.refresh_offers() and hunt.refresh_price() < 0 and hunt.materials == before - refresh, "refresh is charged once")
	check(hunt.offers.any(func(offer: Dictionary): return offer.id == bought_id and offer.purchased), "refresh keeps bought stock")
	var sale := hunt.sell_value(1)
	before = hunt.materials
	check(hunt.sell_weapon(1) and hunt.materials == before + sale and hunt.weapon_levels[1] == 0, "sale resets only that slot")
	var saved := hunt.snapshot()
	var copy := Combat.new()
	check(copy.restore(saved) and copy.snapshot() == saved and copy.refresh_price() < 0, "commerce state survives checkpoint")
	var broken := saved.duplicate(true)
	broken.equipment.levels[0] = 0
	check(not copy.restore(broken), "occupied slot cannot have zero level")


func verify_progress() -> void:
	var path := "user://world-progress-test-%d.cfg" % OS.get_process_id()
	RunStore.clear(path)
	var profile := Progress.new()
	profile.load_from(path)
	check(profile.region_available(0) and not profile.region_available(1), "fresh profile starts in the valley")
	check(profile.hunter_available(2) and not profile.hunter_available(3), "fresh profile has three hunters")
	var game := Combat.new()
	for region in range(Catalog.REGIONS.size()):
		game.start(0, region, 0)
		game.wave = game.wave_count() - 1
		game.phase = Combat.Phase.WON
		var unlocked := profile.record_result(game)
		check(not unlocked.is_empty() and profile.has_cleared(region, 0), "record first regional victory")
		check(profile.difficulty_available(region, 1), "ordinary opens the next difficulty")
		check(profile.record_result(game).is_empty(), "duplicate result is not counted twice")
	var restored := Progress.new()
	restored.load_from(path)
	check(restored.run_count == 4 and restored.clear_count == 4 and restored.region_available(3), "four map clears survive restart")
	check(restored.hunter_available(3) and restored.hunter_available(5) and restored.hunter_available(7) and restored.hunter_available(9), "milestone hunters are unlocked")
	check(restored.best_wave(3, 0) == game.wave_count(), "tracks best wave per region and difficulty")
	check(RunStore.clear(path) == OK, "remove isolated test progress")
