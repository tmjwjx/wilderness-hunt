extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Equipment = preload("res://scripts/hunt_equipment.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const RunStore = preload("res://scripts/run_store.gd")
const DT := 1.0 / 60.0

var failures := 0


func _initialize() -> void:
	_verify_catalog()
	_verify_checkpoint_store()
	_verify_weapon_hits()
	_verify_forest_opening()
	_verify_first_camp_stock()
	_verify_opening_refresh()
	_verify_run()
	print("First hunt checks: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)


func _check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)
	return ok


func _verify_catalog() -> void:
	_check(Catalog.HUNTERS.size() == 12, "twelve hunters")
	_check(Catalog.WEAPONS.size() == 24, "twenty-four weapons")
	_check(Catalog.ITEMS.size() == 48, "forty-eight camp items")
	_check(Catalog.enemy_count() == 28, "four rosters with beasts, elites and a boss")
	_check(Catalog.WAVES.size() == 16, "sixteen waves")
	_check(Catalog.ROUTES.size() == 3 and Catalog.ROUTES.has(4)
		and Catalog.ROUTES.has(8) and Catalog.ROUTES.has(12), "routes after waves four, eight and twelve")
	for hunter in Catalog.HUNTERS:
		_check(Catalog.WEAPONS.has(hunter.weapon), "hunter starting weapon exists")
	for wave_index in range(Catalog.WAVES.size()):
		var spec: Dictionary = Catalog.WAVES[wave_index]
		_check(float(spec.interval) > 0.0, "positive spawn interval")
		if wave_index < Catalog.WAVES.size() - 1:
			_check(float(spec.seconds) > 0.0, "ordinary wave has a timed objective")
		for enemy_index in spec.pool:
			_check(enemy_index >= 0 and enemy_index < Catalog.ENEMIES.size(), "valid spawn index")
	for after in Catalog.ROUTES:
		_check(Catalog.ROUTES[after].size() == 2, "two route choices at each designated camp")
		for route in Catalog.ROUTES[after]:
			_check(Catalog.WEAPONS.has(route.feature_weapon), "route has a valid featured weapon")


func _verify_checkpoint_store() -> void:
	var path := OS.get_temp_dir().path_join("first-hunt-test-%d.cfg" % OS.get_process_id())
	_check(RunStore.clear(path) == OK and RunStore.read(path).is_empty(), "absent checkpoint")
	var initial := {"rng_state": 9007199254740993, "wave": 3, "weapons": ["example", "", "", ""]}
	var updated := {"rng_state": -7749420375830920751, "wave": 4, "materials": 9}
	_check(RunStore.save(path, initial) == OK and RunStore.read(path) == initial,
		"checkpoint round trip retains the full integer seed")
	_check(RunStore.save(path, updated) == OK and RunStore.read(path) == updated,
		"saving replaces the previous checkpoint")
	_check(RunStore.save(path, {}) == ERR_INVALID_DATA and RunStore.read(path) == updated,
		"an invalid write preserves the previous checkpoint")
	var unsupported := ConfigFile.new()
	unsupported.set_value("hunt", "version", RunStore.VERSION + 1)
	unsupported.set_value("hunt", "snapshot", updated)
	_check(unsupported.save(path) == OK and RunStore.read(path).is_empty(), "unsupported checkpoint version")
	_check(RunStore.clear(path) == OK and RunStore.read(path).is_empty(), "checkpoint removal")


func _verify_weapon_hits() -> void:
	for id in Catalog.WEAPONS:
		var run := Combat.new()
		run.start()
		run.weapons[0] = id
		var at := run.player.position + Vector2(65, 0)
		var target := Combat.Enemy.new(at, Catalog.EnemyKind.BOAR, Catalog.ENEMIES[0])
		target.hp = 500
		run.enemies.append(target)
		for i in range(35):
			run.step(DT, Vector2.ZERO)
		_check(target.hp < 500, "%s uses a working damage path" % id)


func _verify_forest_opening() -> void:
	for seed_number in range(27480, 27496):
		for hunter in range(3):
			var run := Combat.new()
			run.set_size(Vector2(1240, 620))
			run.rng.seed = seed_number
			run.start(hunter, 1, 0)
			var cues: Array[StringName] = []
			run.cue_played.connect(func(cue: StringName): cues.append(cue))
			for _tick in range(20):
				run.step(DT, Vector2.ZERO)
			var context := "%s, seed %d" % [Catalog.HUNTERS[hunter].id, seed_number]
			if not _check(run.spawns.size() == 1, "the first Forest wave warns a single arrival for " + context):
				continue
			var marker := run.spawns[0]
			var radius := float(Catalog.enemy(marker.kind).radius)
			_check(not run._blocking_terrain(marker.position, run.player.position, radius).has_area()
				and marker.position.distance_to(run.player.position) >= Combat.SPAWN_CLEARANCE,
				"the first Forest beast has a clear, safe approach for " + context)
			var heading := Vector2.DOWN if marker.position.y == Combat.SPAWN_MARGIN else Vector2.UP
			_check(marker.entrance_heading == heading and cues == [&"forest_rustle"] and run.enemies.is_empty(),
				"the first Forest marker points inward and rustles before the beast appears for " + context)
			run._update_spawns(marker.left + 0.001)
			_check(run.enemies.size() == 1 and run.enemies[0].position == marker.position,
				"the arriving beast emerges at the indicated point for " + context)


func _verify_first_camp_stock() -> void:
	var opening_choices := {}
	for hunter_index in range(Catalog.HUNTERS.size()):
		var hunter: Dictionary = Catalog.HUNTERS[hunter_index]
		var opening := String(hunter.get("opening_weapon", "spear"))
		var support := String(hunter.get("opening_support_weapon", "axe"))
		var context := "opening stock for %s" % hunter.id
		if not _check(Catalog.WEAPONS.has(opening) and opening not in ["sling", "axe"], context + " uses a valid catalog weapon"):
			continue
		opening_choices[opening] = true
		var run := Combat.new()
		run.rng.seed = 271
		run.start(hunter_index, hunter_index % Catalog.REGIONS.size(), hunter_index % Combat.DIFFICULTY_COUNT)
		run.seconds_left = 0.001
		run.step(DT, Vector2.ZERO)
		run.step(Combat.COLLECT_TIME, Vector2.ZERO)
		if not _check(run.phase == Combat.Phase.CAMP and run.offers.size() == Combat.OFFER_COUNT, context + " opens with four offers"):
			continue
		var weapons: Array = run.offers.filter(func(offer: Dictionary): return offer.kind == "weapon")
		_check(weapons.map(func(offer: Dictionary): return offer.id) == ["sling", support, opening],
			context + " guarantees the affordable sling, the support weapon and a signature option")
		_check(run.materials == Combat.CAMP_SUPPLY
			and run.weapon_purchase_cost(0, 1) == Combat.CAMP_SUPPLY
			and run.weapon_purchase_cost(1, 1) == int(Catalog.WEAPONS[support].price),
			context + " retains a first purchase even without gathering materials")
		var quote := run.weapon_purchase_cost(2, 1)
		_check(quote == int(Catalog.WEAPONS[opening].price), context + " uses the ordinary catalog price")
		var checkpoint := run.snapshot()
		var resumed := Combat.new()
		_check(resumed.restore(checkpoint) and resumed.offers == run.offers, context + " restores without changing stock")
		if hunter.has("opening_weapon"):
			var original_stock := checkpoint.duplicate(true)
			original_stock.offers[1].id = "axe"
			original_stock.offers[1].price = int(Catalog.WEAPONS.axe.price)
			original_stock.offers[2].id = "spear"
			original_stock.offers[2].price = int(Catalog.WEAPONS.spear.price)
			_check(resumed.restore(original_stock) and resumed.offers[2].id == "spear", context + " retains older stock")
		run.materials = quote
		_check(run.buy_offer(2) and run.weapons[0] == hunter.weapon and run.weapons[1] == opening and run.materials == 0,
			context + " can buy the companion and keeps the starting weapon")
	_check(opening_choices.size() > 1, "first-camp weapon selection varies across hunters")
	_check(Catalog.opening_weapons(4) == ["sling", "spear", "axe_twin"],
		"Hide Worker can complement the starting axe with a piercing weapon.")


func _verify_opening_refresh() -> void:
	var checked := 0
	for hunter in range(Catalog.HUNTERS.size()):
		for region in range(Catalog.REGIONS.size()):
			for difficulty in range(Combat.DIFFICULTY_COUNT):
				for seed_number in range(16):
					var context := "%s / %s / %d / %d" % [Catalog.HUNTERS[hunter].id, Catalog.REGIONS[region].id, difficulty, seed_number]
					var run := Combat.new()
					run.rng.seed = 46000 + seed_number
					run.start(hunter, region, difficulty)
					run.seconds_left = 0.001
					run.step(DT, Vector2.ZERO)
					run.step(Combat.COLLECT_TIME, Vector2.ZERO)
					var quote := run.refresh_quote()
					if not _check(not quote.is_empty() and quote.reserved_index >= 0, context + " quotes a complementary weapon"):
						continue
					var held := run.offers[int(quote.reserved_index)]
					var id := String(held.id)
					var before := run.snapshot()
					_check(not run.refresh_offers() and run.snapshot() == before and run.materials == Combat.CAMP_SUPPLY,
						context + " a low balance cannot spend the reserve")
					run.materials = int(quote.minimum_balance)
					var old_ids := run.offers.map(func(offer: Dictionary): return String(offer.id))
					if not _check(run.refresh_offers() and run.offers.size() == Combat.OFFER_COUNT, context + " refresh fills the stock"):
						continue
					var index := run.offers.find(held)
					var overlap := run.offers.filter(func(offer: Dictionary): return String(offer.id) in old_ids)
					_check(overlap == [held] and index >= 0
						and Equipment.family_of(id) != Equipment.family_of(run.weapons[0]),
						context + " only the complementary weapon is retained")
					if index >= 0:
						_check(run.materials == run.weapon_purchase_cost(index, 1) and run.buy_offer(index)
							and run.materials == 0 and run.weapons[1] == id, context + " the quoted reserve pays for the second weapon")
					checked += 1
	print("Opening refresh cases: %d" % checked)


func _verify_run() -> void:
	for hunter_index in range(Catalog.HUNTERS.size()):
		var starter := Combat.new()
		starter.start(hunter_index)
		_check(starter.phase == Combat.Phase.PLAY and starter.wave == 0, "hunter starts the first wave")
		_check(starter.weapons.size() == 4 and starter.weapons[0] == Catalog.HUNTERS[hunter_index].weapon,
			"selected hunter has the right loadout")

	var run := Combat.new()
	run.rng.seed = 249
	run.start()
	var checkpoint := run.snapshot()
	_check(Combat.is_valid_snapshot(checkpoint), "new hunt has a checkpoint")
	var reloaded := Combat.new()
	_check(reloaded.restore(checkpoint) and reloaded.snapshot() == checkpoint, "pre-wave state restores exactly")
	run.player.hp -= 1
	run.materials += 5
	_check(run.snapshot() == checkpoint, "mid-wave changes do not overwrite the wave start")
	_check(run.restore(checkpoint), "wave can be restarted from its checkpoint")
	var malformed := checkpoint.duplicate(true)
	malformed["wave"] = 999
	_check(not run.restore(malformed) and run.snapshot() == checkpoint, "invalid wave is rejected without mutation")

	var route_camps := 0
	for finished_wave in range(1, Catalog.WAVES.size()):
		run.enemies.clear()
		run.spawns.clear()
		run.seconds_left = 0.001
		run.step(DT, Vector2.ZERO)
		for i in range(240):
			if run.phase != Combat.Phase.COLLECT:
				break
			run.step(DT, Vector2.ZERO)
		if not _check(run.phase == Combat.Phase.CAMP, "normal wave ends at camp"):
			return
		_check(run.wave == finished_wave - 1, "camp retains the just-completed wave number")
		if not run.route_options.is_empty():
			route_camps += 1
			_check(not run.continue_hunt(), "route required before departure")
			_check(run.choose_route(0), "choose route")
			_check(run.route_options.is_empty(), "a second selection cannot reroll camp")
		if finished_wave == 1:
			_verify_transactions(run)
		else:
			_check(run.offers.any(func(offer: Dictionary): return int(offer.price) <= Combat.CAMP_SUPPLY),
				"camp stocks an affordable choice")
		var camp_checkpoint := run.snapshot()
		_check(Combat.is_valid_snapshot(camp_checkpoint), "camp checkpoint validates")
		_check(reloaded.restore(camp_checkpoint) and reloaded.snapshot() == camp_checkpoint,
			"camp checkpoint retains transactions and route")
		if not _check(run.continue_hunt(), "depart for next wave"):
			return
	_check(route_camps == 3, "there are exactly three route decisions")
	_check(run.wave == Catalog.WAVES.size() - 1 and run.phase == Combat.Phase.PLAY, "final wave starts")
	run.seconds_left = 0.0
	run.step(DT, Vector2.ZERO)
	_check(run.phase == Combat.Phase.PLAY, "a timer alone cannot defeat the final boss")
	for enemy in run.enemies:
		if enemy.kind == Catalog.EnemyKind.BOSS:
			enemy.hp = 0
			break
	run.step(DT, Vector2.ZERO)
	_check(run.phase == Combat.Phase.WON and run.snapshot().is_empty(), "boss defeat ends run and clears checkpoint")


func _verify_transactions(run: Combat) -> void:
	var index := -1
	for offer_index in range(run.offers.size()):
		if run.offers[offer_index].kind == "weapon":
			index = offer_index
			break
	if not _check(index >= 0, "first camp stocks a weapon"):
		return
	var offer: Dictionary = run.offers[index].duplicate()
	var original_balance := run.materials
	run.materials = 0
	var original_slots := run.weapons.duplicate()
	_check(not run.buy_offer(index) and run.weapons == original_slots and run.materials == 0,
		"insufficient balance is side-effect free")
	run.materials = maxi(original_balance, int(offer.price))
	var starting_balance := run.materials
	_check(run.buy_offer(index), "affordable weapon can be purchased")
	_check(run.materials == starting_balance - int(offer.price) and run.weapons.has(offer.id),
		"buying deducts the price and equips the weapon")
	var after_purchase := run.snapshot()
	_check(not run.buy_offer(index) and run.snapshot() == after_purchase, "sold stock cannot be charged twice")

	var next_weapon := -1
	for offer_index in range(run.offers.size()):
		var candidate := run.offers[offer_index]
		if candidate.kind == "weapon" and not candidate.purchased:
			next_weapon = offer_index
			break
	if not _check(next_weapon >= 0, "first camp offers another weapon"):
		return
	run.weapons.fill(String(offer.id))
	run.weapon_levels.fill(1)
	var offered_weapon := run.offers[next_weapon]
	run.materials = int(offered_weapon.price)
	var ready := run.weapons.duplicate()
	_check(not run.buy_offer(next_weapon) and run.weapons == ready, "full loadout requires explicit slot")
	_check(run.buy_offer(next_weapon, 3) and run.weapons[3] == offered_weapon.id and run.materials == 0,
		"explicit replacement changes only the selected slot")
	run.materials = 6
	run.player.hp -= 20
	var wounded := run.player.hp
	_check(run.heal() and run.player.hp == wounded + 15 and run.materials == 3, "camp recovery restores life once")
	_check(not run.heal() and run.materials == 3, "recovery cannot be charged twice")
