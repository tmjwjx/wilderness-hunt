extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Policy = preload("hunt_test_policy.gd")
const DT := 1.0 / 60.0
const MAX_BOSS_TICKS := 240 * 60
const MAX_HUNT_TICKS := 1200 * 60
const ROSTER_GROUNDS := [0, 0, 2, 0, 0, 1, 2, 2, 2, 3, 3, 1]
const RUN_PROFILES := [
	{
		"difficulty": 0, "seeds": [97001, 97002, 97003, 97004], "hunters": [0, 0, 0, 0],
		"plans": {
			0: {"routes": Policy.STARTER_DRY_ROUTES},
			3: {"routes": [0, 1, 1], "swaps": {12: {"slot": 3, "weapon": "hammer"}}},
		},
	},
	{"difficulty": 0, "seeds": [97601, 97602, 97603, 97604], "hunters": [1, 2, 1, 2]},
	{
		"difficulty": 1, "seeds": [97601, 97602, 97603, 97604], "hunters": [1, 2, 1, 2],
		"plans": {
			3: {"routes": [0, 0, 1], "swaps": {12: {"slot": 3, "weapon": "hammer"}}},
		},
	},
	{
		"difficulty": 2, "seeds": [97601, 98003, 97603, 97604], "hunters": [1, 2, 1, 2],
		"plans": {
			0: {"routes": [1, 0, 0]},
			1: {"routes": [0, 0, 0], "swaps": {8: {"slot": 3, "weapon": "hammer"}}},
			2: {"routes": [0, 1, 1]},
			3: {
				"routes": [0, 1, 1],
				"swaps": {
					5: {"slot": 3, "weapon": "hammer"},
					10: {"slot": 3, "weapon": "spear_heavy"},
				},
			},
		},
	},
]

const VARIETY_PROFILES := [
	{
		"difficulty": 0, "seeds": [97001, 97002, 97003, 97004], "hunters": [4, 4, 4, 9],
		"families": ["axe", "spear", "hammer"],
	},
	{
		"difficulty": 0, "seeds": [97001, 97002, 97003, 97004], "hunters": [2, 2, 2, 2],
		"families": ["sling", "dart", "bramble"],
	},
]

var _policy := Policy.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var clears := 0
	var attempts := 0
	var region_count := Catalog.REGIONS.size()
	var args := OS.get_cmdline_user_args()
	var all_difficulties := args.has("--all-difficulties")
	var adaptive := not args.has("--pressure")
	print("Hunt validation mode: ", "adaptive" if adaptive else "fixed-pressure")
	if args.has("--roster"):
		_verify_roster(adaptive)
		return
	var profiles := VARIETY_PROFILES if args.has("--build-variety") else RUN_PROFILES
	for profile in profiles:
		_policy.allowed_weapon_families.assign(profile.get("families", []))
		if profile.difficulty > 0 and not all_difficulties:
			continue
		if profile.seeds.size() != region_count or profile.hunters.size() != region_count:
			printerr("Expected one seed and hunter per hunting ground.")
			quit(1)
			return
		for region in range(region_count):
			attempts += 1
			var plan: Dictionary = profile.get("plans", {}).get(region, {})
			if _hunt(region, profile.seeds[region], profile.hunters[region], profile.difficulty, plan, adaptive):
				clears += 1
	print("Deterministic hunt runs cleared: %d/%d" % [clears, attempts])
	quit(0 if clears == attempts else 1)


func _verify_roster(adaptive: bool) -> void:
	if ROSTER_GROUNDS.size() != Catalog.HUNTERS.size():
		printerr("Give each hunter a normal difficulty benchmark ground.")
		quit(1)
		return
	var clears := 0
	for hunter in range(Catalog.HUNTERS.size()):
		var region := int(ROSTER_GROUNDS[hunter])
		if _hunt(region, 97501 + region, hunter, 0, {}, adaptive):
			clears += 1
	print("Roster clears: %d/%d" % [clears, Catalog.HUNTERS.size()])
	quit(0 if clears == Catalog.HUNTERS.size() else 1)


func _hunt(region: int, seed_number: int, hunter_index: int, difficulty: int, plan: Dictionary, adaptive: bool = true) -> bool:
	# The driver reads enemy movement and warnings to choose input. It never
	# overrides health, equipment, currency, wave time, or combat outcomes.
	var combat := Combat.new()
	combat.rng.seed = seed_number
	combat.start(hunter_index, region, difficulty)
	var ticks := 0
	var boss_ticks := 0
	var routes: Array[String] = []
	var route_decisions: Array[Dictionary] = []
	var camp_count := 0
	var camp_hp: Array[int] = []
	var purchase_log: Array[String] = []
	var route_choices: Array = plan.get("routes", [])
	var swaps: Dictionary = plan.get("swaps", {})
	var preferred_direction := 0
	var last_decision := 0
	var heading := Vector2.DOWN
	print("BEGIN ", Catalog.REGIONS[region].id, " difficulty=", difficulty, " seed=", seed_number)
	while ticks < MAX_HUNT_TICKS and combat.phase in [Combat.Phase.PLAY, Combat.Phase.COLLECT, Combat.Phase.CAMP]:
		if combat.phase == Combat.Phase.CAMP:
			camp_count += 1
			if camp_count >= combat.wave_count():
				break
			camp_hp.append(combat.player.hp)
			if not combat.route_options.is_empty():
				var route_index: int
				if adaptive:
					var advice := _policy.route_decision(combat)
					route_decisions.append(advice)
					route_index = int(advice.index)
				else:
					route_index = int(route_choices[routes.size()]) if routes.size() < route_choices.size() else (region + camp_count + 1) % combat.route_options.size()
				routes.append(String(combat.route_options[route_index].id))
				if not combat.choose_route(route_index):
					break
			if not adaptive and swaps.has(camp_count):
				_try_planned_swap(combat, swaps[camp_count], purchase_log)
			_policy.shop(combat, purchase_log, adaptive)
			if not combat.continue_hunt():
				break
			preferred_direction = (preferred_direction + 3) % Policy.STEERING_DIRECTIONS
			continue
		if combat.wave == combat.wave_count() - 1:
			boss_ticks += 1
			if boss_ticks >= MAX_BOSS_TICKS:
				break
		if ticks - last_decision >= 6:
			heading = _policy.pick_direction(combat, heading, preferred_direction)
			last_decision = ticks
		combat.step(DT, heading)
		ticks += 1
	var won := combat.phase == Combat.Phase.WON
	var complete := won and combat.wave == 15 and camp_count == 15 and routes.size() == 3 and boss_ticks > 0
	if not complete:
		printerr("Incomplete hunt: ", Catalog.REGIONS[region].id, " difficulty=", difficulty)
	print("HUNT ", JSON.stringify({
		"region": Catalog.REGIONS[region].id, "difficulty": difficulty, "seed": seed_number, "hunter": Catalog.HUNTERS[hunter_index].id,
		"won": won, "complete": complete, "phase": combat.phase, "wave": combat.wave + 1, "ticks": ticks,
		"virtual_seconds": snappedf(ticks * DT, 0.01), "boss_seconds": snappedf(boss_ticks * DT, 0.01),
		"camps": camp_count, "routes": routes, "camp_hp_before_supplies": camp_hp, "route_decisions": route_decisions,
		"hp": combat.player.hp, "materials": combat.materials, "kills": combat.kills,
		"weapons": combat.weapons, "levels": combat.weapon_levels, "purchases": purchase_log, "damage_taken": combat.damage_taken,
		"weapon_families": _policy.allowed_weapon_families,
	}))
	return complete


func _try_planned_swap(game: Combat, swap: Dictionary, purchases: Array[String]) -> void:
	if _buy_planned_weapon(game, swap, purchases):
		return
	if game.refresh_offers():
		purchases.append("refresh@%d" % (game.wave + 1))
		if _buy_planned_weapon(game, swap, purchases):
			return
	purchases.append("out_of_stock:%s@%d" % [swap.weapon, game.wave + 1])


func _buy_planned_weapon(game: Combat, swap: Dictionary, purchases: Array[String]) -> bool:
	for index in range(game.offers.size()):
		var offer := game.offers[index]
		if offer.kind == "weapon" and offer.id == swap.weapon and game.buy_offer(index, swap.slot):
			purchases.append("swap:%d:%s@%d" % [swap.slot, swap.weapon, game.wave + 1])
			return true
	return false
