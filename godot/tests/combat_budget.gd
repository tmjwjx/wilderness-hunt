extends SceneTree

# Measure fixed-step gameplay with a full late-wave arena. Output excludes rendering.
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Combat = preload("res://scripts/combat.gd")
const STEP := 1.0 / 60.0
const ENEMY_CAP := 85
const WARMUP := 180
const TICKS := 960


class TimedCombat extends "res://scripts/combat.gd":
	var enemies_us := 0
	var weapons_us := 0
	var projectiles_us := 0
	var zones_us := 0

	func _update_enemies(delta: float) -> void:
		var before := Time.get_ticks_usec()
		super._update_enemies(delta)
		enemies_us += Time.get_ticks_usec() - before

	func _fire(delta: float) -> void:
		var before := Time.get_ticks_usec()
		super._fire(delta)
		weapons_us += Time.get_ticks_usec() - before

	func _update_projectiles(delta: float) -> void:
		var before := Time.get_ticks_usec()
		super._update_projectiles(delta)
		projectiles_us += Time.get_ticks_usec() - before

	func _update_zones(delta: float) -> void:
		var before := Time.get_ticks_usec()
		super._update_zones(delta)
		zones_us += Time.get_ticks_usec() - before

	func reset_times() -> void:
		enemies_us = 0
		weapons_us = 0
		projectiles_us = 0
		zones_us = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		printerr("Combat budget requires a headless engine.")
		quit(1)
		return
	var failures := 0
	for region in range(Catalog.REGIONS.size()):
		if not _sample(region):
			failures += 1
	print("Combat budget: %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func _sample(region: int) -> bool:
	var model := TimedCombat.new()
	model.rng.seed = 37112 + region
	model.start(0, region, 2)
	model.wave = 14
	model.weapons.assign(["sling", "axe", "bramble", "dart_return"])
	model.weapon_levels.fill(3)
	model._begin_wave(false, false)
	model.player.invincible = 999.0
	var trace := HashingContext.new()
	trace.start(HashingContext.HASH_SHA256)
	var samples := PackedInt64Array()
	var peak := 0
	var minimum := ENEMY_CAP
	var elapsed := 0
	for tick in range(WARMUP + TICKS):
		if tick == WARMUP:
			model.reset_times()
		if tick % 6 == 0:
			_fill_field(model)
		var t := float(tick) / 87.0
		var target := model.size * Vector2(0.5 + 0.37 * cos(t), 0.5 + 0.32 * sin(t))
		var movement := model.player.position.direction_to(target)
		var before := Time.get_ticks_usec()
		model.step(STEP, movement)
		if tick < WARMUP:
			continue
		var step_time := Time.get_ticks_usec() - before
		samples.append(step_time)
		elapsed += step_time
		minimum = mini(minimum, model.enemies.size())
		peak = maxi(peak, model.enemies.size())
		if tick % 24 == 0:
			var field := []
			for beast in model.enemies:
				field.append([beast.kind, beast.position, beast.hp, beast.attack, beast.group_slot,
					beast.formation_leader.position if beast.formation_leader != null else Vector2.ZERO])
			trace.update(var_to_bytes([model.player.position, model.kills, model.materials, model.rng.state, field]))
	var durations := samples.duplicate()
	durations.sort()
	print("BUDGET ", JSON.stringify({
		"region": Catalog.REGIONS[region].id, "digest": trace.finish().hex_encode(),
		"min_beasts": minimum, "max_beasts": peak, "mean_us": float(elapsed) / TICKS,
		"p95_us": durations[ceili(TICKS * 0.95) - 1],
		"enemy_us": float(model.enemies_us) / TICKS, "weapons_us": float(model.weapons_us) / TICKS,
		"projectiles_us": float(model.projectiles_us) / TICKS, "zones_us": float(model.zones_us) / TICKS,
		"kills": model.kills, "phase": model.phase,
	}))
	return model.phase == Combat.Phase.PLAY and minimum >= 60 and peak == ENEMY_CAP and model.kills > 0


func _fill_field(model: TimedCombat) -> void:
	var pool := model._spawn_pool(model.wave)
	for _attempt in range(100):
		if model.enemies.size() + model.spawns.size() >= ENEMY_CAP:
			break
		var at := Vector2(model.rng.randf_range(28, model.size.x - 28), model.rng.randf_range(28, model.size.y - 28))
		var kind: int = pool[model.rng.randi_range(0, pool.size() - 1)]
		if at.distance_squared_to(model.player.position) >= 95.0 * 95.0 and not model._terrain_contains(at, "roots", float(Catalog.enemy(kind).radius)):
			model._spawn_enemy(at, kind)
