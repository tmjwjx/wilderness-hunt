extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const CASES := [
	{"region": 0, "end_wave": 8, "choice": 0, "materials": 3, "heal": 0},
	{"region": 1, "end_wave": 4, "choice": 1, "materials": 3, "heal": 0},
	{"region": 2, "end_wave": 12, "choice": 1, "materials": 3, "heal": 4},
	{"region": 3, "end_wave": 12, "choice": 0, "materials": 4, "heal": 4},
]

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)


func _verify() -> void:
	for case_data in CASES:
		_verify_route(case_data)
	_verify_pickup_occlusion()
	print("Route field caches: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _verify_route(case_data: Dictionary) -> void:
	var hunt := Combat.new()
	hunt.rng.seed = 47321
	hunt.start(0, case_data.region)
	hunt.wave = int(case_data.end_wave) - 1
	hunt.owned_items.append("honey_pouch")
	hunt._rebuild_stats()
	hunt.player.hp -= 20
	hunt._enter_camp()
	var chosen := hunt.route_options[int(case_data.choice)]
	var other := hunt.route_options[1 - int(case_data.choice)]
	var cache: Dictionary = chosen.field_cache
	var name: String = chosen.id
	_check(not other.has("field_cache") and hunt.field_cache_for(hunt.wave + 1).is_empty(), name + " offers an explicit route tradeoff.")
	_check(hunt.choose_route(case_data.choice), name + " can be selected through the real camp action.")
	_check(hunt.field_cache_for(hunt.wave + 1) == cache and hunt.field_cache_for(hunt.wave + 2) == cache
		and hunt.field_cache_for(hunt.wave + 3).is_empty(), name + " previews two supply waves only.")
	var seed := hunt.rng.state
	var balance := hunt.materials
	var starting_hp := hunt.player.hp
	_check(hunt.continue_hunt() and hunt.rng.state == seed and hunt.materials == balance, name + " places a cache without RNG or automatic awards.")
	_check(hunt.drops.size() == 1, name + " creates one object at wave start.")
	if hunt.drops.is_empty():
		return
	var drop := hunt.drops[0]
	_check(drop.route_cache and drop.amount == case_data.materials and drop.healing == case_data.heal
		and drop.position.is_equal_approx(cache.at * hunt.size)
		and not hunt._terrain_contains(drop.position, "roots", Combat.HUNTER_CONTACT_RADIUS),
		name + " spawns the described reward in a clear location.")

	var checkpoint := hunt.snapshot()
	var resumed := Combat.new()
	_check(resumed.restore(checkpoint) and resumed.drops.size() == 1 and resumed.drops[0].position.is_equal_approx(drop.position)
		and resumed.materials == balance and resumed.player.hp == starting_hp,
		name + " restores the same unclaimed cache from the wave start.")
	hunt.player.position = drop.position
	hunt._collect_drops()
	hunt._collect_drops()
	_check(hunt.drops.is_empty() and hunt.materials == balance + case_data.materials
		and hunt.wave_pickup_materials == case_data.materials and hunt.player.hp == starting_hp + case_data.heal,
		name + " grants only its own reward once, with no elite-drop heal.")
	_check(hunt.snapshot() == checkpoint, name + " keeps restart coherent with the wave-start checkpoint.")

	hunt._enter_camp()
	_check(hunt.continue_hunt() and hunt.drops.size() == 1, name + " gives a second cache on the next routed wave.")
	var uncollected := hunt.materials
	var camp_advance := Combat.CAMP_SUPPLY + hunt.player.interest + hunt._route_bonus(hunt.wave)
	hunt._enter_camp()
	_check(hunt.materials == uncollected + camp_advance and hunt.wave_pickup_materials == 0,
		name + " leaves an unclaimed field reward out of the camp payout.")
	_check(hunt.continue_hunt() and hunt.drops.is_empty(), name + " does not carry the cache into an unrouted wave.")


func _verify_pickup_occlusion() -> void:
	var hunt := Combat.new()
	hunt.start(0, 1)
	hunt.hazards.clear()
	hunt.hazards.append({
		"kind": "roots", "active": true,
		"rect": Rect2(480, 250, 20, 100),
	})
	hunt.drops.append(Combat.Drop.new(Vector2(520, 300), 3, 4, true))
	hunt.player.pickup = 120.0
	hunt.player.position = Vector2(465, 300)
	hunt._collect_drops()
	_check(hunt.drops.size() == 1 and hunt.materials == 0, "Even an expanded pickup radius cannot reach a route cache through roots.")
	hunt.player.position = Vector2(515, 347)
	hunt._collect_drops()
	_check(hunt.drops.is_empty() and hunt.materials == 3, "Approaching from its open side collects the cache normally.")
	hunt.drops.append(Combat.Drop.new(Vector2(520, 300), 3, 4, true))
	hunt.set_size(hunt.size * Vector2(0.5, 1.0))
	var position := hunt.drops[0].position
	_check(position.x > 250.0 and not hunt._terrain_contains(position, "roots", Combat.HUNTER_CONTACT_RADIUS),
		"A resize keeps the cache on its original clear side of the roots.")
