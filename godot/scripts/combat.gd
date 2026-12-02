extends RefCounted

signal phase_changed
signal checkpoint_changed
signal beast_encountered(id: String)
signal hunt_challenge_changed
signal cue_played(cue: StringName)
signal impact(at: Vector2, kind: int, burst: bool)
signal armor_struck(at: Vector2, radius: float, toward_source: Vector2, pierced: bool)
signal melee_swing(at: Vector2, angle: float, radius: float, arc: float, kind: String)
signal hunter_attacked(family: StringName, direction: Vector2, slot: int)
signal material_collected(at: Vector2, amount: int)
signal zone_cast(zone: Zone, direction: Vector2)
signal hunter_hurt(direction: Vector2, amount: int)
signal enemy_area_struck(at: Vector2, angle: float, radius: float, arc: float, leaped: bool)
signal beast_pushed(at: Vector2, motion: Vector2, kind: int)

enum Phase { TITLE, PLAY, PAUSE, COLLECT, CAMP, WON, LOST }
enum EnemyKind { BOAR, RAPTOR, HORNBACK, MOUSE, ELITE_BOAR, ELITE_HORNBACK, BOSS }
enum Attack { SEEK, WINDUP, STRIKE, RECOVER }
enum SpawnEdge { TOP, BOTTOM, LEFT, RIGHT }

const Catalog = preload("res://scripts/hunt_catalog.gd")
const Equipment = preload("res://scripts/hunt_equipment.gd")
const SLOT_COUNT := 4
const OFFER_COUNT := 4
const CAMP_SUPPLY := 6
const SOLID_TERRAIN := ["roots", "rocks"]
const MAX_OFFER_PRICE := 1000
const EMBER_BANK_LIMIT := 8
const ROUTE_CHALLENGE_KILLS := 3
const CAMP_INVESTMENT_MINIMUM_RETURN := 2
const CAMP_PRICE_GROWTH := 0.42
const ARMOR_BREAK_FAMILIES := ["spear", "hammer"]
const HEAL_PRICE := 3
const HEAL_AMOUNT := 15
const EDGE := 25.0
const HUNTER_CONTACT_RADIUS := 12.0
const BEAST_SEPARATION_FACTOR := 0.86
const NEARBY_CUE_RANGE := 270.0
const BEAST_RECOIL_TIME := 0.12
const BEAST_STATUS_TIME := 0.64
const BEAST_RECOIL_LIMIT := 9.0
const PROJECTILE_TRACE_LIMIT := 20.0
const HUNTER_STAGGER_TIME := 0.14
const HUNTER_STAGGER_SLOW := 0.45
const ROAMING_TURN_WINDOW := 1.25
const ROAMING_BOOST_TIME := 1.1
const CLEAVE_CHAIN_TIME := 1.6
const CLEAVE_GUARD_TIME := 1.15
const COLLECT_TIME := 2.0
const SPAWN_MARGIN := 33.0
const SPAWN_CLEARANCE := 190.0
const SPAWN_WARNING_TIME := 0.58
const FOREST_RUSTLE_RANGE := 470.0
const ENTRY_HEADINGS := [Vector2.DOWN, Vector2.UP, Vector2.RIGHT, Vector2.LEFT]
const BOSS_REINFORCEMENT_RESUME_WARNING := SPAWN_WARNING_TIME * 0.5
const HORIZONTAL_EDGES := (1 << SpawnEdge.LEFT) | (1 << SpawnEdge.RIGHT)
const VERTICAL_EDGES := (1 << SpawnEdge.TOP) | (1 << SpawnEdge.BOTTOM)
const ALL_EDGES := HORIZONTAL_EDGES | VERTICAL_EDGES
const CHECKPOINT_VERSION := 2
const TRIAL_SECONDS_LIMIT := 604800.0
const DIFFICULTY_COUNT := 3
const ELITE_AFTER := [7, 5, 3]
const SPAWN_PRESSURE := [1.0, 0.84, 0.69]
const OPENING_SECONDS := [[34.0, 38.0, 42.0], [39.0, 41.0, 43.0], []]
const PURSUIT_BOOST := [0.20, 0.08, 0.0]
const SHELL_OPEN_TIME := 1.65
const SHELL_TRIGGER_DAMAGE := 10
const ARMOR_FACING_DOT := 0.55
const REAR_SWIPE_ARC := PI * 0.78
const SHORT_LEAP_REACH := 124.0
const SHORT_LEAP_RADIUS := 42.0
const SHORT_LEAP_WARNING := 0.46
const ARMOR_FRACTURE_TIME := 2.25
const DEEP_SLOW_SPEED := 0.34
const SMALL_BEAST_RADIUS := 17.0
const HERD_NEIGHBOR_DISTANCE := 54.0
const GROUP_JOIN_DISTANCE := 105.0
const GROUP_LEAVE_DISTANCE := 205.0
const GROUP_REJOIN_TIME := 1.25
const MOUSE_PACK_JOIN_DISTANCE := 192.0
const MOUSE_PACK_ENTRY_TIME := 2.35
const MOUSE_PACK_SPLIT_DISTANCE := 94.0
const BADGER_RETREAT_TIME := 0.46
const BADGER_TURN_DISTANCE := 146.0
const LONGHOOF_MUD_SPEED := 1.15
const FISSURE_LOOKAHEAD := 60.0
const BRANCH_EDGE_DISTANCE := 32.0
const BRANCH_CORNER_TRAVEL := 48.0
const ASHBACK_FISSURE_WARNING := 0.82
const ASHBACK_FISSURE_ACTIVE := 0.42
const ASHBACK_FISSURE_STAGGER := 0.25
const GREATJAW_BITE_HALF_WIDTH := 52.0
const GREATJAW_BITE_MAX_REACH := 374.0
const GREATJAW_BITE_SPEED := 475.0
const BOSS_OPEN_TIME := 1.95
const BOAR_CHAIN_OPEN_TIME := 2.65


class Player:
	var position := Vector2.ZERO
	var visual_travel := Vector2.ZERO
	var angle := -0.6
	var hp := 100
	var max_hp := 100
	var speed := 217.0
	var pickup := 34.0
	var damage_scale := 1.0
	var attack_speed := 1.0
	var armor := 0
	var interest := 0
	var pierce := 0
	var slow := 0.0
	var invincible := 0.0
	var stagger_left := 0.0


class Enemy:
	var detour := PackedVector2Array()
	var detour_goal := Vector2.INF
	var position: Vector2
	var kind: int
	var hp: int
	var max_hp: int
	var radius: float
	var angle := 0.0
	var hit := 0.0
	var speed: float
	var base_speed: float
	var damage: int
	var behavior: String
	var tier: String
	var boss_pattern: String
	var elite_follow_up: String
	var lane_attack: String
	var approach_side: float
	var fissure_return: bool
	var returning_around_fissure := false
	var slowed := 0.0
	var slow_report_slots := 0
	var visual_step := 0.0
	var visual_gait := 0.0
	var visual_hit_direction := Vector2.ZERO
	var visual_status_left := 0.0
	var visual_push := Vector2.ZERO
	var visual_push_left := 0.0
	var deep_slowed := 0.0
	var staggered := 0.0
	var burn_damage := 0
	var burn_weapon_slot := -1
	var burn_left := 0.0
	var burn_tick := 0.0
	var fracture := 0.0
	var fracture_slot := -1
	var fracture_until := 0.0
	var attack_hit := false
	var attack := Attack.SEEK
	var attack_time := 0.0
	var attack_progress := 0.0
	var lane_held_this_tick := false
	var attack_direction := Vector2.RIGHT
	var attack_target := Vector2.ZERO
	var follow_up_target := Vector2.ZERO
	var attack_is_ground := false
	var attack_lands := false
	var attack_bite := false
	var attack_arc := 0.0
	var attack_range := 0.0
	var vulnerable := false
	var charge_remaining := 0
	var attack_count := 0
	var attack_chained := false
	var formation_leader: Enemy
	var formation_side := 0.0
	var group_style: String
	var group_slot := -1
	var group_slots := 0
	var group_entry_edge := -1
	var group_entry_until := 0.0
	var group_rejoin_at := 0.0
	var group_return_until := 0.0
	var group_return_direction := Vector2.ZERO
	var rear_swipe: bool
	var landing_swipe: bool
	var shell_duration: float
	var shell_guard := 0.0
	var shell_rearm := 0.0

	func _init(at: Vector2, type: int, spec: Dictionary, pursuit_boost := 0.0) -> void:
		position = at
		kind = type
		hp = int(spec.hp)
		max_hp = hp
		radius = float(spec.radius)
		base_speed = float(spec.speed)
		speed = base_speed * (1.0 + pursuit_boost * (1.0 if radius < 18.0 else 0.68))
		damage = int(spec.damage)
		behavior = String(spec.behavior)
		tier = String(spec.get("tier", "normal"))
		boss_pattern = String(spec.get("boss_pattern", ""))
		elite_follow_up = String(spec.get("elite_follow_up", ""))
		lane_attack = String(spec.get("lane_attack", ""))
		approach_side = -1.0 if fposmod(at.x + at.y, 192.0) < 96.0 else 1.0
		fissure_return = bool(spec.get("fissure_return", false))
		group_style = String(spec.get("group_style", ""))
		rear_swipe = bool(spec.get("rear_swipe", false))
		landing_swipe = bool(spec.get("landing_swipe", false))
		shell_duration = float(spec.get("shell_duration", 0.0))
		attack_time = 1.15 if tier == "boss" else 0.6

	func warns_with_fissures() -> bool:
		return boss_pattern == "eruption" and attack_is_ground

	func uses_boss_lane() -> bool:
		return tier == "boss" and not attack_is_ground and attack_arc == 0.0

	func uses_locked_lane() -> bool:
		return uses_boss_lane() or not lane_attack.is_empty()

	func lane_is_locked() -> bool:
		return uses_locked_lane() and attack in [Attack.WINDUP, Attack.STRIKE]

	func lane_half_width() -> float:
		return GREATJAW_BITE_HALF_WIDTH if attack_bite else radius + HUNTER_CONTACT_RADIUS


class Spawn:
	var position: Vector2
	var kind: int
	var left := SPAWN_WARNING_TIME
	var entrance_heading: Vector2

	func _init(at: Vector2, type: int, heading := Vector2.ZERO) -> void:
		position = at
		kind = type
		entrance_heading = heading


class Projectile:
	var position: Vector2
	var velocity: Vector2
	var damage: int
	var passes: int
	var radius: float
	var targets: Array[Enemy] = []
	var left: float
	var returning := false
	var homebound := false
	var total_passes := 1
	var burn := 0
	var deep_slow_duration := 0.0
	var weapon_slot := -1
	var visual_family: StringName = &"sling"
	var visual_distance := 0.0

	func _init(at: Vector2, direction: Vector2, power: int, hits: int, reach: float, size: float, speed: float = 695.0) -> void:
		position = at
		velocity = direction * speed
		damage = power
		passes = hits
		total_passes = hits
		radius = size
		left = reach / velocity.length()


class Drop:
	var position: Vector2
	var amount: int
	var route_cache: bool
	var healing: int

	func _init(at: Vector2, value: int, recovery: int = 0, is_cache: bool = false) -> void:
		position = at
		amount = value
		healing = recovery
		route_cache = is_cache


class MeleeStrike:
	var mode: String
	var family: String
	var direction: Vector2
	var power: int
	var pierce: int
	var reach: float
	var arc: float
	var width: float
	var push: float
	var weapon_slot := -1
	var left := 0.0
	var impact_origin := Vector2.ZERO

	func _init(spec: Dictionary, weapon_family: String, aim: Vector2, damage: int, passes: int, distance: float) -> void:
		mode = String(spec.mode)
		family = weapon_family
		direction = aim
		power = damage
		pierce = passes
		reach = distance
		arc = float(spec.get("arc", TAU if mode == "slam" else 2.25))
		width = float(spec.radius)
		push = float(spec.get("push", 18.0 if mode == "slam" else 0.0))

	func is_linear() -> bool:
		return mode == "pierce" or mode == "strip"


class Zone:
	var position: Vector2
	var radius: float
	var left: float
	var duration: float
	var damage: int
	var slow: float
	var interval: float
	var cooldown := 0.0
	var dormant: bool
	var arm_duration: float
	var arming: float
	var weapon_slot := -1
	var visual_weapon := &"bramble"
	var pulse_age := INF
	var cast_origin := Vector2.ZERO
	var flight_time := 0.0
	var flight_left := 0.0

	func _init(at: Vector2, spec: Dictionary, power: int, slow_bonus: float) -> void:
		position = at
		radius = float(spec.radius)
		duration = float(spec.get("duration", 1.75))
		left = duration
		damage = power
		slow = float(spec.slow) + slow_bonus
		interval = float(spec.get("tick", 0.4))
		arm_duration = float(spec.get("arm_delay", 0.0))
		arming = arm_duration
		dormant = arming > 0.0
		if dormant:
			left = 2.2


var phase := Phase.TITLE
var size := Vector2(1120.0, 620.0)
var player := Player.new()
var wave := 0
var kills := 0
var materials := 0
var wave_pickup_materials := 0
var camp_supply_materials := 0
var camp_ember_payout := 0
var camp_route_reward := 0
var ember_bank := 0
var mud_ward_prepared := false
var seconds_left := 45.0
var selected_hunter := 0
var region_index := 0
var difficulty_index := 0
var run_id := ""
var metrics := _new_metrics()
var damage_taken: Dictionary[int, int] = {}
var weapons: Array[String] = ["", "", "", ""]
var weapon_levels: Array[int] = [0, 0, 0, 0]
var owned_items: Array[String] = []
var offers: Array[Dictionary] = []
var heal_available := false
var route_options: Array[Dictionary] = []
var enemies: Array[Enemy] = []
var spawns: Array[Spawn] = []
var projectiles: Array[Projectile] = []
var drops: Array[Drop] = []
var zones: Array[Zone] = []
var hazards: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()

var _weapon_cooldowns: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _pending_strikes: Array[MeleeStrike] = []
var _checkpoint: Dictionary = {}
var _route_chosen_after := 0
var _chosen_route := -1
var _resume_phase := Phase.PLAY
var _spawn_in := 0.0
var _spawn_group := 0
var _wave_elapsed := 0.0
var _move := Vector2.ZERO
var _healed_since_wave := false
var _heal_guard_available := false
var _gap_ready := false
var _hazard_ready := false
var _roaming_heading := Vector2.ZERO
var _roaming_turn_at := -INF
var _roaming_turns := 0
var _roaming_boost_until := 0.0
var _branch_knot_ready := false
var _branch_knot_bank := -1
var _branch_knot_side := Vector2.ZERO
var _branch_knot_travel := 0.0
var _mud_stride_left := 0.0
var _mud_ward_active := false
var _mud_contact := false
var _mud_slow_left := 0.0
var _advanced_last_tick := false
var _gear := Equipment.new()
var _refresh_used := false
var _discount_used := false
var _camp_materials_spent := 0
var _resource_costs: Dictionary[String, Array] = {}
var _route_target_kills := 0
var _cleave_guard_left := 0.0
var _cleave_chain := 0
var _cleave_chain_until := 0.0
var _trial := _new_trial_summary()
var _wave_weapon_damage := PackedInt64Array([0, 0, 0, 0])
var _wave_weapon_kills := PackedInt32Array([0, 0, 0, 0])
var _wave_weapon_slowed := PackedInt32Array([0, 0, 0, 0])
var _last_weapon_wave: Array[Dictionary] = []


func _init() -> void:
	rng.randomize()


func start(hunter_index: int = 0, selected_region: int = 0, selected_difficulty: int = 0) -> void:
	if hunter_index < 0 or hunter_index >= Catalog.HUNTERS.size() or not _valid_hunt_indices(selected_region, selected_difficulty):
		return
	selected_hunter = hunter_index
	region_index = selected_region
	difficulty_index = selected_difficulty
	run_id = Crypto.new().generate_random_bytes(16).hex_encode()
	metrics = _new_metrics()
	damage_taken.clear()
	_healed_since_wave = false
	player = Player.new()
	wave = 0
	kills = 0
	materials = 0
	mud_ward_prepared = false
	_trial = _new_trial_summary()
	_last_weapon_wave.clear()
	owned_items.clear()
	_resource_costs.clear()
	weapons.fill("")
	weapon_levels.fill(0)
	weapons[0] = String(Catalog.HUNTERS[selected_hunter].weapon)
	weapon_levels[0] = 1
	_refresh_used = false
	_discount_used = false
	_camp_materials_spent = 0
	ember_bank = 0
	camp_ember_payout = 0
	camp_route_reward = 0
	_route_chosen_after = 0
	_chosen_route = -1
	_rebuild_stats()
	player.hp = player.max_hp
	_begin_wave()


func region() -> Dictionary:
	return Catalog.REGIONS[region_index]


func wave_count() -> int:
	return region().waves.size()


func _routes() -> Dictionary:
	return region().routes


func _wave_spec(wave_index: int) -> Dictionary:
	return region().waves[wave_index]


func wave_duration(wave_index: int) -> float:
	var opening: Array = OPENING_SECONDS[difficulty_index]
	return float(opening[wave_index]) if wave_index < opening.size() else float(_wave_spec(wave_index).seconds)


func _hunter_perk() -> String:
	return String(Catalog.HUNTERS[selected_hunter].get("perk", ""))


static func _new_metrics() -> Dictionary:
	return {"sweep_kills": 0, "elite_kinds": [], "heals_survived": 0, "fissures_avoided": 0}


static func _new_trial_summary(complete: bool = true) -> Dictionary:
	return {
		"battle_seconds": 0.0, "shop_seconds": 0.0, "route_seconds": 0.0,
		"stock_visits": 0, "unaffordable_stocks": 0, "affordable_offers": 0, "routes": [],
		"complete_clock": complete,
	}


func note_camp_time(delta: float) -> void:
	if phase != Phase.CAMP or not is_finite(delta) or delta <= 0.0:
		return
	var field := "shop_seconds" if route_options.is_empty() else "route_seconds"
	_trial[field] = minf(float(_trial[field]) + delta, TRIAL_SECONDS_LIMIT)


func trial_summary() -> Dictionary:
	return _trial.duplicate(true)


func result_statistics() -> Dictionary:
	var statistics := trial_summary()
	var loadout: Array[Dictionary] = []
	for slot in range(weapons.size()):
		if not weapons[slot].is_empty():
			loadout.append({"id": weapons[slot], "level": weapon_levels[slot]})
	statistics["loadout"] = loadout
	statistics["damage"] = damage_taken.duplicate()
	return statistics


func return_to_title() -> void:
	_checkpoint.clear()
	_clear_field()
	offers.clear()
	route_options.clear()
	_set_phase(Phase.TITLE)


func set_size(new_size: Vector2) -> void:
	if new_size.x <= EDGE * 2 or new_size.y <= EDGE * 2:
		return
	var scale := new_size / size
	player.position *= scale
	for bodies in [enemies, spawns, projectiles, drops, zones]:
		for body in bodies:
			body.position *= scale
	for strike in _pending_strikes:
		if strike.mode == "aftershock":
			strike.impact_origin *= scale
	for hazard in hazards:
		var rect: Rect2 = hazard.rect
		hazard.rect = Rect2(rect.position * scale, rect.size * scale)
	size = new_size
	player.position = _limit_player(player.position)
	for drop in drops:
		if drop.route_cache:
			drop.position = _field_cache_position(drop.position)
	for enemy in enemies:
		enemy.detour.clear()
		enemy.attack_target *= scale
		if enemy.lane_is_locked():
			var margin := (Vector2.ONE * maxf(EDGE, enemy.radius)).min(new_size * 0.5)
			enemy.position = enemy.position.clamp(margin, new_size - margin)
			enemy.attack_target = enemy.attack_target.clamp(margin, new_size - margin)
			_align_locked_lane(enemy)
		elif enemy.attack_lands and enemy.attack == Attack.WINDUP:
			_lock_leap_landing(enemy)
		enemy.follow_up_target *= scale


func toggle_pause() -> void:
	if phase in [Phase.PLAY, Phase.COLLECT]:
		_resume_phase = phase
		_set_phase(Phase.PAUSE)
	elif phase == Phase.PAUSE:
		_set_phase(_resume_phase)


func choose_route(index: int) -> bool:
	if phase != Phase.CAMP or index < 0 or index >= route_options.size():
		return false
	_route_chosen_after = wave + 1
	_chosen_route = index
	_trial.routes.append(String(route_options[index].id))
	route_options.clear()
	_stock_offers()
	_write_checkpoint()
	return true


func buy_offer(index: int, slot: int = -1) -> bool:
	if not _can_trade() or index < 0 or index >= offers.size():
		return false
	var offer := offers[index]
	if offer.purchased:
		return false
	var id := String(offer.id)
	var cost := int(offer.price)
	var weapon_offer: bool = offer.kind == "weapon"
	if weapon_offer:
		if slot == -1:
			slot = weapons.find("")
		cost = weapon_purchase_cost(index, slot)
	if cost < 0 or materials < cost:
		return false
	if weapon_offer:
		weapons[slot] = id
		weapon_levels[slot] = 1
	else:
		if not item_purchase_block(id, cost).is_empty():
			return false
		var item := Catalog.item_data(id)
		if item.stat == "instant_heal":
			_restore_hp(int(item.value))
		elif item.stat == "mud_ward":
			mud_ward_prepared = true
		else:
			var old_max := player.max_hp
			owned_items.append(id)
			if is_resalable_resource(id):
				var costs: Array = _resource_costs.get(id, [])
				costs.append(cost)
				_resource_costs[id] = costs
			_rebuild_stats()
			player.hp += player.max_hp - old_max
	_spend_camp_materials(cost)
	offer.purchased = true
	_write_checkpoint()
	cue_played.emit(&"trade")
	return true


func item_purchase_block(id: String, price: int = -1) -> String:
	var item := Catalog.item_data(id)
	var context_block := _item_context_block(item)
	if not context_block.is_empty():
		return context_block
	var stat := String(item.get("stat", ""))
	var route_block := _route_item_block(stat)
	if not route_block.is_empty():
		return route_block
	var limit := _economy_price_limit(item)
	if limit == 0 or (limit > 0 and price > limit):
		return "剩余收益不足"
	match stat:
		"instant_heal":
			return "生命已满" if player.hp == player.max_hp else ""
		"mud_ward":
			return "姜草丸已备好" if mud_ward_prepared else ""
	return "" if _gear.can_add(id, owned_items) else "已达上限"


func _item_context_block(item: Dictionary) -> String:
	var terrains: Array = item.get("terrains", [])
	if not terrains.is_empty() and region().terrain not in terrains:
		return "需要对应地形"
	if item.get("stat") == "wave_heal" and wave >= wave_count() - 2:
		return "需要普通波结算"
	return ""


func _route_item_block(stat: String) -> String:
	if stat == "frugal_supply" and wave + 1 >= _last_route_wave():
		return "本局已无后续路线营地"
	if stat == "route_supply" and wave + 1 >= _last_route_wave() + 2:
		return "本局已无后续路线波次"
	return ""


func _last_route_wave() -> int:
	return int(_routes().keys().max())


func _economy_price_limit(item: Dictionary) -> int:
	var completed := wave + 1
	match item.get("stat", ""):
		"frugal_supply":
			var deposit := int(item.value)
			var future := _ember_potential(completed + 1, deposit) - CAMP_INVESTMENT_MINIMUM_RETURN
			var with_this_camp := mini(CAMP_SUPPLY - _camp_materials_spent,
				_ember_potential(completed, deposit) - CAMP_INVESTMENT_MINIMUM_RETURN)
			return maxi(0, maxi(future, with_this_camp))
		"route_supply":
			var remaining := 0
			for marker in _routes():
				remaining += clampi(int(marker) + 2 - completed, 0, 2)
			return maxi(0, remaining * int(item.value) - CAMP_INVESTMENT_MINIMUM_RETURN)
	return -1


func _ember_potential(first_camp: int, deposit: int) -> int:
	var markers := _routes().keys()
	markers.sort()
	var total := 0
	for marker in markers:
		if marker > wave + 1:
			total += mini(EMBER_BANK_LIMIT, maxi(0, int(marker) - first_camp) * deposit)
			first_camp = int(marker)
	return total


static func is_consumable_item(id: String) -> bool:
	return Catalog.item_data(id).get("stat", "") in ["instant_heal", "mud_ward"]


static func is_resalable_resource(id: String) -> bool:
	return bool(Catalog.item_data(id).get("resalable", false))


func weapon_purchase_cost(index: int, slot: int) -> int:
	if not _can_trade() or index < 0 or index >= offers.size() or slot < 0 or slot >= SLOT_COUNT:
		return -1
	var offer := offers[index]
	if offer.kind != "weapon" or offer.purchased:
		return -1
	return _weapon_offer_cost(offer, not weapons[slot].is_empty())


func _weapon_offer_cost(offer: Dictionary, replacing: bool) -> int:
	var refund := int(_gear.amount("replace_refund")) if replacing else 0
	var family_refund := int(_gear.amount("new_family_refund"))
	if family_refund > 0 and Equipment.family_of(String(offer.id)) not in _camp_weapon_families():
		refund += family_refund
	return maxi(1, int(offer.price) - refund)


func route_feature_quote(index: int) -> int:
	if phase != Phase.CAMP or index < 0 or index >= route_options.size():
		return -1
	var id := String(route_options[index].feature_weapon)
	return _weapon_offer_cost({"id": id, "price": _listed_price(Catalog.WEAPONS[id], false)}, weapons.count("") < SLOT_COUNT)


func _camp_weapon_families() -> Array[String]:
	var families: Array[String] = []
	for offer in offers:
		if offer.kind == "weapon" and offer.purchased:
			var family := Equipment.family_of(String(offer.id))
			if family not in families:
				families.append(family)
	return families


func _spend_camp_materials(cost: int) -> void:
	materials -= cost
	_camp_materials_spent += cost


func heal() -> bool:
	if not _can_trade() or not heal_available or materials < HEAL_PRICE or player.hp == player.max_hp:
		return false
	_spend_camp_materials(HEAL_PRICE)
	_restore_hp(recovery_amount())
	heal_available = false
	_healed_since_wave = true
	_write_checkpoint()
	cue_played.emit(&"heal")
	return true


func recovery_amount() -> int:
	return HEAL_AMOUNT + int(_gear.amount("heal"))


func upgrade_price(slot: int) -> int:
	if not _can_trade() or not _equipped(slot) or weapon_levels[slot] >= 3:
		return -1
	var base := float(Catalog.WEAPONS[weapons[slot]].price)
	var discount := 0 if _discount_used else int(_gear.amount("upgrade_discount"))
	return maxi(3, roundi(base * (0.9 + wave * 0.25) * weapon_levels[slot]) - discount)


func upgrade_weapon(slot: int) -> bool:
	var price := upgrade_price(slot)
	if price < 0 or materials < price:
		return false
	_spend_camp_materials(price)
	weapon_levels[slot] += 1
	_discount_used = true
	_write_checkpoint()
	cue_played.emit(&"upgrade")
	return true


func sell_value(slot: int) -> int:
	if not _can_trade() or not _equipped(slot) or weapons.count("") >= SLOT_COUNT - 1:
		return -1
	var base := int(Catalog.WEAPONS[weapons[slot]].price)
	var rebate := roundi(base * (0.34 + 0.16 * (weapon_levels[slot] - 1)))
	return mini(base - 1, rebate + int(_gear.amount("sale_bonus")))


func sell_weapon(slot: int) -> bool:
	var value := sell_value(slot)
	if value < 0:
		return false
	materials += value
	weapons[slot] = ""
	weapon_levels[slot] = 0
	_write_checkpoint()
	cue_played.emit(&"trade")
	return true


func resource_sell_value(id: String) -> int:
	if not _can_trade() or id not in owned_items or not is_resalable_resource(id):
		return -1
	var costs: Array = _resource_costs.get(id, [])
	if costs.is_empty() or int(costs[0]) <= 1:
		return -1
	var paid := int(costs[0])
	var refund := mini(paid - 1, maxi(1, roundi(float(paid) * 0.30)) + int(_gear.amount("resource_sale_bonus")))
	return refund if materials + refund <= 1000000 else -1


func sell_resource(id: String, expected_refund: int = -1) -> bool:
	var refund := resource_sell_value(id)
	if refund < 0 or (expected_refund >= 0 and expected_refund != refund):
		return false
	var costs: Array = _resource_costs[id]
	costs.pop_front()
	if costs.is_empty():
		_resource_costs.erase(id)
	owned_items.erase(id)
	if id not in owned_items:
		for offer in offers:
			if offer.kind == "item" and offer.id == id and offer.purchased:
				offer.resold = true
				break
	materials += refund
	_rebuild_stats()
	_write_checkpoint()
	cue_played.emit(&"trade")
	return true


func refresh_price() -> int:
	return int(refresh_quote().get("price", -1))


func refresh_quote() -> Dictionary:
	if not _can_trade() or _refresh_used:
		return {}
	var featured := _featured_weapon()
	var reserved_index := opening_companion_offer()
	var reserve_price := 0
	if reserved_index >= 0:
		reserve_price = _weapon_offer_cost(offers[reserved_index], false)
	else:
		reserved_index = armor_refit_offer()
	for index in range(offers.size()):
		var offer := offers[index]
		if not offer.purchased and offer.id != featured and index != reserved_index:
			var price := 4 + wave
			return {"price": price, "minimum_balance": price + reserve_price, "reserved_index": reserved_index}
	return {}


func opening_companion_offer() -> int:
	if not _can_trade() or wave != 0 or weapons.count("") != SLOT_COUNT - 1:
		return -1
	var equipped := weapons.filter(func(id: String): return not id.is_empty())
	var family := Equipment.family_of(equipped[0])
	var reserved := -1
	var price := MAX_OFFER_PRICE + 1
	for index in range(offers.size()):
		var offer := offers[index]
		if offer.kind != "weapon" or offer.purchased or Equipment.family_of(String(offer.id)) == family:
			continue
		var cost := _weapon_offer_cost(offer, false)
		if cost < price:
			reserved = index
			price = cost
	return reserved


func refresh_offers() -> bool:
	var quote := refresh_quote()
	if quote.is_empty() or materials < int(quote.minimum_balance):
		return false
	var featured := _featured_weapon()
	var removed: Array[String] = []
	for index in range(offers.size() - 1, -1, -1):
		var offer := offers[index]
		if not offer.purchased and offer.id != featured and index != int(quote.reserved_index):
			removed.append(String(offer.id))
			offers.remove_at(index)
	_spend_camp_materials(int(quote.price))
	_refresh_used = true
	_add_random_offers(Catalog.WEAPONS, "weapon", mini(2, removed.size()), removed)
	_add_random_offers(Catalog.ITEMS, "item", OFFER_COUNT - offers.size(), removed)
	_add_random_offers(Catalog.WEAPONS, "weapon", OFFER_COUNT - offers.size(), removed)
	_write_checkpoint()
	cue_played.emit(&"trade")
	return true


func _can_trade() -> bool:
	return phase == Phase.CAMP and route_options.is_empty()


func _featured_weapon() -> String:
	return String(_routes()[_route_chosen_after][_chosen_route].feature_weapon) if _route_chosen_after == wave + 1 else ""


func _needs_armor_refit() -> bool:
	var next := wave + 1
	if next <= _last_route_wave() or next >= wave_count() - 1 or weapons.any(_is_armor_breaker):
		return false
	return _spawn_pool(next).any(func(kind: int):
		var beast := Catalog.enemy(kind)
		return beast.behavior == "armor" and beast.tier == "elite"
	)


func _is_armor_breaker(id: String) -> bool:
	return not id.is_empty() and Equipment.family_of(id) in ARMOR_BREAK_FAMILIES


func armor_refit_offer() -> int:
	if not _needs_armor_refit():
		return -1
	var selected := -1
	var lowest_price := MAX_OFFER_PRICE + 1
	var replacing := weapons.count("") == 0
	for index in range(offers.size()):
		var offer := offers[index]
		if offer.kind != "weapon" or offer.purchased or not _is_armor_breaker(offer.id):
			continue
		var price := _weapon_offer_cost(offer, replacing)
		if price < lowest_price:
			selected = index
			lowest_price = price
	return selected


func _equipped(slot: int) -> bool:
	return slot >= 0 and slot < SLOT_COUNT and not weapons[slot].is_empty()


func continue_hunt() -> bool:
	if phase != Phase.CAMP or not route_options.is_empty() or wave + 1 >= wave_count():
		return false
	camp_ember_payout = 0
	camp_route_reward = 0
	wave += 1
	_begin_wave()
	return true


func next_wave_summary() -> String:
	var next := wave + 1
	if next >= wave_count() - 1:
		return tr("首领 · %s") % tr(String(Catalog.enemy(region().boss).name))
	var seconds := ceili(wave_duration(next))
	if not route_options.is_empty():
		return tr("第 %d 波 · 坚持 %d 秒 · 先选路线") % [next + 1, seconds]
	var names := PackedStringArray()
	for kind in _spawn_pool(next):
		var title := String(tr(String(Catalog.enemy(kind).name)))
		if not names.has(title):
			names.append(title)
	var separator := ", " if TranslationServer.get_locale().begins_with("en") else "、"
	return tr("第 %d 波 · 坚持 %d 秒 · %s") % [next + 1, seconds, separator.join(names)]


func step(delta: float, move: Vector2) -> void:
	if phase not in [Phase.PLAY, Phase.COLLECT] or not is_finite(delta) or delta <= 0.0:
		return
	_trial.battle_seconds = minf(float(_trial.battle_seconds) + delta, TRIAL_SECONDS_LIMIT)
	var previous_move := _move
	_move = move.limit_length()
	var start_position := player.position
	var gear_now := _gear_clock()
	_update_mud_contact(_terrain_contains(start_position, "mud"), gear_now)
	if mud_ward_prepared or _mud_ward_active:
		_update_mud_ward(start_position)
	var terrain_speed := _player_speed_factor(start_position)
	var steady := _advanced_last_tick and terrain_speed >= 1.0 and player.stagger_left <= 0.0
	var speed := player.speed + _gear.movement_bonus(_move, previous_move, gear_now, delta, steady, _advanced_last_tick)
	var stride := 1.0 - HUNTER_STAGGER_SLOW * minf(player.stagger_left / delta, 1.0)
	var distance := _move * speed * terrain_speed * stride * delta
	player.position = _move_around_terrain(start_position, distance, HUNTER_CONTACT_RADIUS)
	player.visual_travel = player.position - start_position
	if phase == Phase.PLAY:
		var actual_motion := player.visual_travel
		var perk := _hunter_perk()
		_track_terrain_corner(actual_motion, perk == "gap_sweep")
		if perk == "moving_shot":
			_track_roaming_motion(actual_motion, delta)
	_advanced_last_tick = distance.length_squared() > 0.0 and start_position.distance_squared_to(player.position) >= distance.length_squared() * 0.81
	player.stagger_left = maxf(0.0, player.stagger_left - delta)
	if _mud_contact:
		_mud_slow_left = maxf(0.0, _mud_slow_left - delta)
	_update_player_terrain(start_position, delta, gear_now)
	_collect_drops()
	if phase == Phase.COLLECT:
		seconds_left = maxf(0.0, seconds_left - delta)
		if is_zero_approx(seconds_left):
			_enter_camp()
		return
	_wave_elapsed += delta
	_cleave_guard_left = maxf(0.0, _cleave_guard_left - delta)
	_update_hazards()
	if phase != Phase.PLAY:
		return
	_update_spawns(delta)
	_fire(delta)
	_update_projectiles(delta)
	_update_zones(delta)
	_update_burns(delta)
	_remove_defeated()
	if phase != Phase.PLAY:
		return
	_update_enemies(delta)
	if phase != Phase.PLAY:
		return
	seconds_left = maxf(0.0, seconds_left - delta)
	if is_zero_approx(seconds_left) and not _is_boss_wave():
		enemies.clear()
		spawns.clear()
		projectiles.clear()
		zones.clear()
		_pending_strikes.clear()
		seconds_left = COLLECT_TIME
		_set_phase(Phase.COLLECT)


func _rebuild_stats() -> void:
	var hunter: Dictionary = Catalog.HUNTERS[selected_hunter]
	_gear.rebuild(owned_items)
	player.max_hp = int(hunter.hp)
	player.speed = float(hunter.speed)
	player.pickup = float(hunter.pickup)
	player.damage_scale = float(hunter.damage_scale)
	player.attack_speed = 1.0
	player.armor = 0
	player.interest = 0
	player.pierce = 0
	player.slow = 0.0
	for id in owned_items:
		var item := Catalog.item_data(id)
		if item.has("family") or item.has("families"):
			continue
		var value: float = float(item.value)
		match item.stat:
			"max_hp": player.max_hp += int(value)
			"speed": player.speed += value
			"pickup": player.pickup += value
			"damage_scale": player.damage_scale += value
			"attack_speed": player.attack_speed += value
			"armor": player.armor += int(value)
			"interest": player.interest += int(value)
			"pierce": player.pierce += int(value)
			"slow": player.slow += value


func _set_phase(next: Phase, checkpoint: bool = false) -> void:
	phase = next
	if checkpoint:
		_write_checkpoint()
	phase_changed.emit()


func _clear_field() -> void:
	player.visual_travel = Vector2.ZERO
	enemies.clear()
	spawns.clear()
	projectiles.clear()
	_pending_strikes.clear()
	drops.clear()
	zones.clear()
	hazards.clear()
	_branch_knot_ready = false
	_branch_knot_bank = -1
	_route_target_kills = 0


func _begin_wave(save_checkpoint: bool = true, play_cue: bool = true) -> void:
	_clear_field()
	_wave_weapon_damage.fill(0)
	_wave_weapon_kills.fill(0)
	_wave_weapon_slowed.fill(0)
	wave_pickup_materials = 0
	camp_supply_materials = 0
	offers.clear()
	route_options.clear()
	heal_available = false
	player.position = size * 0.5
	player.invincible = 0.0
	player.stagger_left = 0.0
	player.angle = -0.6
	_wave_elapsed = 0.0
	_spawn_group = 0
	_mud_stride_left = 0.0
	_mud_ward_active = false
	_mud_contact = false
	_mud_slow_left = 0.0
	_advanced_last_tick = false
	_gap_ready = false
	_hazard_ready = false
	_cleave_guard_left = 0.0
	_cleave_chain = 0
	_cleave_chain_until = 0.0
	_clear_roaming_motion()
	_move = Vector2.ZERO
	_heal_guard_available = _healed_since_wave and _hunter_perk() == "heal_guard"
	_gear.begin_wave(_healed_since_wave)
	_weapon_cooldowns.fill(0.18)
	seconds_left = wave_duration(wave)
	_prepare_hazards()
	_place_field_cache()
	_spawn_in = 0.15
	if _is_boss_wave():
		_spawn_enemy(size * Vector2(0.5, 0.15), int(region().boss))
		_spawn_in = 23.0 - 5.0 * difficulty_index
	_set_phase(Phase.PLAY, save_checkpoint)
	if play_cue:
		cue_played.emit(&"wave")


func _enter_camp() -> void:
	_seal_weapon_wave()
	var next := wave + 1
	mud_ward_prepared = false
	if player.hp * 2 < player.max_hp:
		_restore_hp(int(_gear.amount("wave_heal")))
	_record_survived_heal()
	camp_ember_payout = _settle_ember_purse(next)
	camp_route_reward = int(_gear.amount("route_supply")) if _route_target_kills >= ROUTE_CHALLENGE_KILLS else 0
	camp_supply_materials = CAMP_SUPPLY + player.interest + _route_bonus(wave) + camp_ember_payout + camp_route_reward
	materials += camp_supply_materials
	_clear_field()
	_refresh_used = false
	_discount_used = false
	_camp_materials_spent = 0
	offers.clear()
	route_options.clear()
	heal_available = true
	seconds_left = 0.0
	if not _has_route_for(next):
		_route_chosen_after = 0
		_chosen_route = -1
	if _routes().has(next):
		route_options.assign(_routes()[next])
	else:
		_stock_offers()
	_set_phase(Phase.CAMP, true)
	cue_played.emit(&"upgrade")


func _settle_ember_purse(completed_wave: int) -> int:
	var route_camps := _routes()
	if completed_wave > 1 and completed_wave <= _last_route_wave() and _camp_materials_spent <= CAMP_SUPPLY:
		ember_bank = mini(EMBER_BANK_LIMIT, ember_bank + int(_gear.amount("frugal_supply")))
	if not route_camps.has(completed_wave):
		return 0
	var payout := ember_bank
	ember_bank = 0
	return payout


func _stock_offers() -> void:
	var featured := _featured_weapon()
	if not featured.is_empty():
		_add_offer(featured, "weapon")
	elif wave == 0:
		for id in Catalog.opening_weapons(selected_hunter):
			_add_offer(id, "weapon")
	if not offers.any(func(offer: Dictionary): return int(offer.price) <= CAMP_SUPPLY):
		var starter_prices := Catalog.WEAPONS.keys().filter(func(id: String): return int(Catalog.WEAPONS[id].price) <= CAMP_SUPPLY)
		for offer in offers:
			starter_prices.erase(offer.id)
		if not starter_prices.is_empty():
			_add_offer(String(starter_prices[rng.randi_range(0, starter_prices.size() - 1)]), "weapon", true)
	if offers.size() < 2:
		_add_random_offers(Catalog.WEAPONS, "weapon", 2 - offers.size())
	if _needs_armor_refit() and armor_refit_offer() < 0:
		# Keep the fallback supply weapon and use the regular priced slot for the refit.
		offers.pop_back()
		_add_offer("spear", "weapon")
	_add_random_offers(Catalog.ITEMS, "item", OFFER_COUNT - offers.size())
	_count_initial_stock()


func _count_initial_stock() -> void:
	_trial.stock_visits += 1
	var has_eligible_offer := false
	var affordable := 0
	var can_replace := weapons.count("") < SLOT_COUNT
	for offer in offers:
		if not _valid_saved_offer(offer) or offer.purchased:
			continue
		if offer.kind == "item" and not item_purchase_block(String(offer.id), int(offer.price)).is_empty():
			continue
		has_eligible_offer = true
		var cost := _weapon_offer_cost(offer, can_replace) if offer.kind == "weapon" else int(offer.price)
		if cost <= materials:
			affordable += 1
	_trial.affordable_offers += affordable
	if has_eligible_offer and affordable == 0:
		_trial.unaffordable_stocks += 1


func _add_random_offers(catalog: Dictionary, type: String, count: int, excluded: Array[String] = []) -> void:
	if count <= 0:
		return
	var pool := catalog.keys()
	for id in excluded:
		pool.erase(id)
	if type == "item":
		pool = pool.filter(func(id: String):
			var item := Catalog.item_data(id)
			return _gear.can_add(id, owned_items) and _economy_price_limit(item) != 0 \
				and (not is_consumable_item(id) or _item_context_block(item).is_empty())
		)
	for offer in offers:
		pool.erase(offer.id)
	var stock: Array[String] = []
	for _slot in range(mini(count, pool.size())):
		stock.append(String(pool.pop_at(rng.randi_range(0, pool.size() - 1))))
	if type == "item":
		_fill_item_context(stock, pool)
	for id in stock:
		if not id.is_empty():
			_add_offer(id, type)


func _fill_item_context(stock: Array[String], pool: Array) -> void:
	var blocked := stock.filter(func(id: String): return not _item_context_block(Catalog.item_data(id)).is_empty())
	if blocked.is_empty():
		return
	var replacements := pool.filter(func(id: String): return _item_context_block(Catalog.item_data(id)).is_empty())
	var equipped := weapons.filter(func(id: String): return not id.is_empty()).map(Equipment.family_of)
	var compatible := replacements.filter(func(id: String):
		var item := Catalog.item_data(id)
		var families: Array = item.get("families", [item.get("family", "")])
		return families.any(func(family: String): return family.is_empty() or family in equipped)
	)
	# Replace unusable cards without moving the other offers or advancing the encounter RNG.
	var replacement_rng := RandomNumberGenerator.new()
	replacement_rng.seed = rng.state
	for id in blocked:
		var replacement := ""
		var candidates := compatible if not compatible.is_empty() else replacements
		if not candidates.is_empty():
			var pick := replacement_rng.randi_range(0, candidates.size() - 1)
			replacement = String(candidates[pick])
			replacements.erase(replacement)
			compatible.erase(replacement)
		stock[stock.find(id)] = replacement


func _add_offer(id: String, type: String, starter_price: bool = false) -> void:
	var spec: Dictionary = Catalog.WEAPONS[id] if type == "weapon" else Catalog.item_data(id)
	var price := _listed_price(spec, starter_price)
	if type == "item":
		var limit := _economy_price_limit(spec)
		if limit > 0:
			price = mini(price, limit)
	offers.append({"id": id, "kind": type, "price": price, "purchased": false})


func _listed_price(spec: Dictionary, starter_price: bool) -> int:
	var multiplier := 1.0 if starter_price else 1.0 + wave * CAMP_PRICE_GROWTH
	return roundi(float(spec.price) * multiplier)


func _has_route_for(wave_index: int) -> bool:
	return _route_chosen_after > 0 and wave_index >= _route_chosen_after and wave_index < _route_chosen_after + 2


func _route_bonus(wave_index: int) -> int:
	return int(_active_route(wave_index).get("loot_bonus", 0))


func _active_route(wave_index: int) -> Dictionary:
	return _routes()[_route_chosen_after][_chosen_route] if _has_route_for(wave_index) else {}


func field_cache_for(wave_index: int) -> Dictionary:
	return _active_route(wave_index).get("field_cache", {})


func _place_field_cache() -> void:
	var cache := field_cache_for(wave)
	if cache.is_empty():
		return
	var normalized: Vector2 = cache.at
	drops.append(Drop.new(_field_cache_position(normalized * size), int(cache.materials), int(cache.heal), true))


func _field_cache_position(at: Vector2) -> Vector2:
	var position := _limit_player(at)
	if _inside_solid_terrain(position, HUNTER_CONTACT_RADIUS):
		return _nearest_open_landing(position, HUNTER_CONTACT_RADIUS, Vector2.ONE * EDGE)
	return position


func route_challenge_enemy(wave_index: int) -> int:
	return int(_active_route(wave_index).get("bonus_kind", -1)) if _gear.amount("route_supply") > 0.0 else -1


func _spawn_pool(wave_index: int) -> Array:
	var pool: Array = _wave_spec(wave_index).pool.duplicate()
	if _has_route_for(wave_index):
		var kind: int = _routes()[_route_chosen_after][_chosen_route].bonus_kind
		pool.append_array([kind, kind, kind])
	if difficulty_index > 0 and wave_index < wave_count() - 1 and wave_index >= ELITE_AFTER[difficulty_index]:
		var elite := int(region().boss) - 2 + int(wave_index % 2)
		if not pool.has(elite) or difficulty_index == 2:
			pool.append(elite)
	return pool


func _is_boss_wave() -> bool:
	return wave == wave_count() - 1


func _limit_player(position: Vector2) -> Vector2:
	return position.clamp(Vector2(EDGE, EDGE), size - Vector2(EDGE, EDGE))


func _prepare_hazards() -> void:
	var kind := String(region().terrain)
	match kind:
		"roots":
			_add_hazard(Rect2(0.23, 0.24, 0.17, 0.08), kind, 0.0)
			_add_hazard(Rect2(0.57, 0.35, 0.13, 0.11), kind, 0.0)
			_add_hazard(Rect2(0.36, 0.66, 0.23, 0.08), kind, 0.0)
		"mud":
			_add_hazard(Rect2(0.15, 0.32, 0.25, 0.20), kind, 0.0)
			_add_hazard(Rect2(0.61, 0.40, 0.24, 0.20), kind, 7.0)
			_add_hazard(Rect2(0.37, 0.67, 0.26, 0.15), kind, 3.0)
			if _is_boss_wave():
				hazards[0].active = true
		"fissure":
			_add_hazard(Rect2(0.26, 0.19, 0.065, 0.60), kind, 0.0)
			_add_hazard(Rect2(0.53, 0.57, 0.34, 0.10), kind, 4.0)
			_add_hazard(Rect2(0.64, 0.17, 0.07, 0.24), kind, 7.0)
		"dust":
			if wave >= 2:
				_add_hazard(Rect2(0.10, 0.30, 0.58, 0.14), kind, 0.0)
				_add_hazard(Rect2(0.32, 0.63, 0.58, 0.14), kind, 5.0)
			if wave >= 1:
				_add_hazard(Rect2(0.59, 0.18, 0.074, 0.17), "rocks", 0.0)
				_add_hazard(Rect2(0.59, 0.57, 0.074, 0.17), "rocks", 0.0)


func _add_hazard(normalized: Rect2, kind: String, offset: float) -> void:
	match _active_route(wave).get("terrain_layout", ""):
		"mirrored":
			normalized.position.x = 1.0 - normalized.end.x
		"turned":
			normalized = Rect2(
				Vector2(1.0 - normalized.end.y, normalized.position.x),
				Vector2(normalized.size.y, normalized.size.x)
			)
	hazards.append({
		"rect": Rect2(normalized.position * size, normalized.size * size),
		"kind": kind, "active": kind in SOLID_TERRAIN, "warning": false,
		"offset": offset, "touched": false, "inside_when_warned": false,
	})


func _update_hazards() -> void:
	for hazard in hazards:
		if hazard.kind in SOLID_TERRAIN:
			continue
		var cycle := 12.0 - 1.25 * difficulty_index
		var clock := fmod(maxf(0.0, _wave_elapsed - float(hazard.offset)), cycle)
		if hazard.kind == "mud":
			if not _is_boss_wave():
				hazard.warning = clock >= 4.0 and clock < 5.2
				hazard.active = clock >= 5.2
			continue
		if hazard.kind == "fissure":
			if _is_boss_wave():
				var elapsed := _wave_elapsed - float(hazard.get("eruption_at", INF))
				_update_fissure(hazard, elapsed, 0.0, ASHBACK_FISSURE_WARNING, ASHBACK_FISSURE_WARNING + ASHBACK_FISSURE_ACTIVE)
			else:
				_update_fissure(hazard, clock, 4.5, 5.6, 7.7)
			if phase != Phase.PLAY:
				return
			continue
		hazard.warning = clock >= 4.5 and clock < 5.6
		hazard.active = clock >= 5.6 and clock < 7.7


func _update_fissure(hazard: Dictionary, clock: float, warning_at: float, starts_at: float, ends_at: float) -> void:
	var was_warning: bool = hazard.warning
	var was_active: bool = hazard.active
	hazard.warning = clock >= warning_at and clock < starts_at
	hazard.active = clock >= starts_at and clock < ends_at
	hazard.warning_progress = (clock - warning_at) / (starts_at - warning_at) if hazard.warning else 0.0
	var rect: Rect2 = hazard.rect
	var inside := rect.has_point(player.position)
	if hazard.warning:
		if not was_warning:
			hazard.touched = false
			hazard.inside_when_warned = false
			cue_played.emit(&"fissure_warning")
		hazard.inside_when_warned = hazard.inside_when_warned or inside
	if hazard.active and inside:
		hazard.touched = true
		_injure(16 + 2 * difficulty_index, _nearest_fissure_exit(rect, player.position), -1)
	elif was_active and not hazard.active:
		if hazard.inside_when_warned and not hazard.touched:
			metrics.fissures_avoided += 1
			hunt_challenge_changed.emit()
			if _hunter_perk() == "hazard_burst":
				_hazard_ready = true
		hazard.touched = false
		hazard.inside_when_warned = false


static func _nearest_fissure_exit(rect: Rect2, at: Vector2) -> Vector2:
	var offset := at - rect.get_center()
	var gap := rect.size * 0.5 - offset.abs()
	if gap.x <= gap.y:
		return Vector2.LEFT if offset.x <= 0.0 else Vector2.RIGHT
	return Vector2.UP if offset.y <= 0.0 else Vector2.DOWN


func _terrain_contains(position: Vector2, kind: String, padding: float = 0.0) -> bool:
	for hazard in hazards:
		if hazard.active and hazard.kind == kind and hazard.rect.grow(padding).has_point(position):
			return true
	return false


func _inside_solid_terrain(position: Vector2, radius: float) -> bool:
	for hazard in hazards:
		if hazard.active and hazard.kind in SOLID_TERRAIN and hazard.rect.grow(radius).has_point(position):
			return true
	return false


func _player_speed_factor(position: Vector2) -> float:
	if _terrain_contains(position, "mud"):
		if _mud_ward_active or (_mud_contact and _mud_slow_left <= 0.0):
			return 1.0
		return 0.86 if _hunter_perk() == "mud_stride" else 0.68
	return 1.22 if _mud_stride_left > 0.0 else 1.0


func _update_mud_ward(position: Vector2) -> void:
	if not _terrain_contains(position, "mud"):
		_mud_ward_active = false
	elif mud_ward_prepared and not _move.is_zero_approx() and _player_speed_factor(position) < 1.0:
		mud_ward_prepared = false
		_mud_ward_active = true


func _gear_clock() -> float:
	return _wave_elapsed + (COLLECT_TIME - seconds_left if phase == Phase.COLLECT else 0.0)


func _update_mud_contact(wet: bool, now: float) -> void:
	if wet == _mud_contact:
		return
	_mud_contact = wet
	if wet:
		_mud_slow_left = _gear.enter_mud()
	else:
		_mud_ward_active = false
		_gear.leave_mud(now)
		if _hunter_perk() == "mud_stride":
			_mud_stride_left = 1.3


func _update_player_terrain(previous: Vector2, delta: float, now: float) -> void:
	_mud_stride_left = maxf(0.0, _mud_stride_left - delta)
	var perk := _hunter_perk()
	_update_mud_contact(_terrain_contains(player.position, "mud"), now + delta)
	_restore_hp(_gear.dry_recovery(now + delta, player.hp < player.max_hp))
	if perk == "hazard_burst":
		for kind in ["dust", "mud", "fissure"]:
			if _terrain_contains(previous, kind) and not _terrain_contains(player.position, kind):
				_hazard_ready = true


func _move_around_terrain(from: Vector2, motion: Vector2, radius: float) -> Vector2:
	var margin := Vector2.ONE * maxf(EDGE, radius)
	var destination := (from + motion).clamp(margin, size - margin)
	if not _inside_solid_terrain(destination, radius):
		return destination
	var horizontal := Vector2(destination.x, from.y)
	if not is_equal_approx(horizontal.x, from.x) and not _inside_solid_terrain(horizontal, radius):
		return horizontal
	var vertical := Vector2(from.x, destination.y)
	return from if _inside_solid_terrain(vertical, radius) else vertical


func _blocking_terrain(from: Vector2, to: Vector2, padding: float = 0.0) -> Rect2:
	for hazard in hazards:
		if not hazard.active or hazard.kind not in SOLID_TERRAIN:
			continue
		var rect: Rect2 = hazard.rect.grow(padding)
		var top_right := Vector2(rect.end.x, rect.position.y)
		var bottom_left := Vector2(rect.position.x, rect.end.y)
		if rect.has_point(to) or rect.has_point(from):
			return rect
		if (Geometry2D.segment_intersects_segment(from, to, rect.position, top_right) != null
			or Geometry2D.segment_intersects_segment(from, to, top_right, rect.end) != null
			or Geometry2D.segment_intersects_segment(from, to, rect.end, bottom_left) != null
			or Geometry2D.segment_intersects_segment(from, to, bottom_left, rect.position) != null):
			return rect
	return Rect2()


func _steer_enemy(enemy: Enemy, target: Vector2) -> Vector2:
	if not _blocking_terrain(enemy.position, target, enemy.radius).has_area():
		enemy.detour.clear()
		return enemy.position.direction_to(target)
	while enemy.detour.size() > 1 and enemy.position.distance_to(enemy.detour[0]) <= 4.0:
		enemy.detour.remove_at(0)
	var replan_distance := 4.0 if enemy.detour.size() == 1 else 32.0
	if enemy.detour.is_empty() or enemy.detour_goal.distance_squared_to(target) > replan_distance * replan_distance \
		or _blocking_terrain(enemy.position, enemy.detour[0], enemy.radius).has_area():
		enemy.detour_goal = target
		enemy.detour = _terrain_detour(enemy, target)
	if enemy.detour.is_empty() or enemy.position.distance_squared_to(enemy.detour[0]) < 4.0:
		return Vector2.ZERO
	return enemy.position.direction_to(enemy.detour[0])


func _terrain_detour(enemy: Enemy, target: Vector2) -> PackedVector2Array:
	var margin := Vector2.ONE * maxf(EDGE, enemy.radius)
	var goal := target.clamp(margin, size - margin)
	if _inside_solid_terrain(goal, enemy.radius):
		goal = _nearest_open_landing(goal, enemy.radius, margin)
	var graph := AStar2D.new()
	graph.add_point(0, enemy.position)
	graph.add_point(1, goal)
	for hazard in hazards:
		if not hazard.active or hazard.kind not in SOLID_TERRAIN:
			continue
		var bounds: Rect2 = hazard.rect.grow(enemy.radius + 6.0)
		for corner: Vector2 in [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]:
			if corner == corner.clamp(margin, size - margin) and not _inside_solid_terrain(corner, enemy.radius):
				graph.add_point(graph.get_point_count(), corner)
	for i in range(graph.get_point_count()):
		for j in range(i):
			if not _blocking_terrain(graph.get_point_position(i), graph.get_point_position(j), enemy.radius).has_area():
				graph.connect_points(i, j)
	return graph.get_point_path(0, 1).slice(1)


func _collect_drops() -> void:
	for i in range(drops.size() - 1, -1, -1):
		var drop := drops[i]
		if player.position.distance_squared_to(drop.position) <= player.pickup * player.pickup:
			if drop.route_cache and _blocking_terrain(player.position, drop.position).has_area():
				continue
			drops.remove_at(i)
			var elite_drop := not drop.route_cache and drop.amount >= 3
			var extra := _gear.pick_up(drop.amount, elite_drop, player.hp * 2 < player.max_hp, _gear_clock())
			var reward := drop.amount + extra.x
			materials += reward
			wave_pickup_materials += reward
			_restore_hp(drop.healing + extra.y)
			material_collected.emit(drop.position, reward)
			if drop.route_cache:
				cue_played.emit(&"upgrade")


func _restore_hp(amount: int) -> void:
	if amount <= 0 or player.hp >= player.max_hp:
		return
	if phase in [Phase.PLAY, Phase.COLLECT]:
		amount += _gear.healing_bonus()
	player.hp = mini(player.hp + amount, player.max_hp)


func _plan_spawn() -> void:
	var slots := _available_spawn_slots()
	if slots <= 0:
		return
	var pool := _spawn_pool(wave)
	if pool.is_empty():
		return
	var kind := _pick_spawn_kind(pool, slots)
	if kind < 0:
		return
	var candidates: Array[Vector2] = [
		Vector2(rng.randf_range(SPAWN_MARGIN, size.x - SPAWN_MARGIN), SPAWN_MARGIN),
		Vector2(rng.randf_range(SPAWN_MARGIN, size.x - SPAWN_MARGIN), size.y - SPAWN_MARGIN),
		Vector2(SPAWN_MARGIN, rng.randf_range(SPAWN_MARGIN, size.y - SPAWN_MARGIN)),
		Vector2(size.x - SPAWN_MARGIN, rng.randf_range(SPAWN_MARGIN, size.y - SPAWN_MARGIN)),
	]
	var preferred := _preferred_spawn_edges()
	if difficulty_index == 0 and wave == 0 and _spawn_group == 0 and preferred == ALL_EDGES:
		preferred = VERTICAL_EDGES
		var open_edges := 0
		var radius := float(Catalog.enemy(kind).radius)
		for edge in [SpawnEdge.TOP, SpawnEdge.BOTTOM]:
			candidates[edge].x = clampf(candidates[edge].x, player.position.x - 85.0, player.position.x + 85.0)
			if not _blocking_terrain(candidates[edge], player.position, radius).has_area():
				open_edges |= 1 << edge
		if open_edges != 0:
			preferred = open_edges
	var first := _pick_spawn_edge(candidates, kind, preferred)
	if first < 0:
		return
	var pair_interval := 4 if difficulty_index == 1 else 3
	var mixed_spawn_due := difficulty_index > 0 and (_spawn_group + 1) % pair_interval == 0
	var spawn_at := candidates[first]
	if kind == EnemyKind.MOUSE and not _is_boss_wave() and not mixed_spawn_due:
		spawn_at = _mouse_pack_spawn(spawn_at, first, preferred)
	_queue_spawn(spawn_at, kind, first)
	slots -= _spawn_footprint(kind)
	_spawn_group += 1
	if not mixed_spawn_due or _is_boss_wave() or slots <= 0:
		return
	var second_kind := _pick_spawn_kind(pool, slots)
	if second_kind < 0:
		return
	# Prefer opposite approaches on Hard. Primal favors crossing lanes.
	# Unsafe edges still yield to the legal alternatives.
	var pairing := 1 << (first ^ 1)
	if preferred != ALL_EDGES:
		pairing = preferred & ~(1 << first)
	elif difficulty_index == 2:
		pairing = VERTICAL_EDGES if first >= SpawnEdge.LEFT else HORIZONTAL_EDGES
	var second := _pick_spawn_edge(candidates, second_kind, pairing, first)
	if second >= 0:
		_queue_spawn(candidates[second], second_kind, second)


func _queue_spawn(at: Vector2, kind: int, edge: int) -> void:
	var forest: bool = region().terrain == "roots"
	var heading: Vector2 = ENTRY_HEADINGS[edge] if forest else Vector2.ZERO
	spawns.append(Spawn.new(at, kind, heading))
	if forest and at.distance_squared_to(player.position) <= FOREST_RUSTLE_RANGE * FOREST_RUSTLE_RANGE:
		cue_played.emit(&"forest_rustle")


func _mouse_pack_spawn(original: Vector2, selected_edge: int, preferred_edges: int) -> Vector2:
	for mouse in enemies:
		if mouse.kind != EnemyKind.MOUSE or mouse.hp <= 0 or mouse.formation_leader != null or mouse.group_slots == 3:
			continue
		var edge := mouse.group_entry_edge
		if not _mouse_pack_open(mouse) or mouse.group_entry_until - _wave_elapsed <= SPAWN_WARNING_TIME:
			continue
		if (preferred_edges & (1 << edge)) == 0 or (difficulty_index > 0 and edge != selected_edge):
			continue
		var point := original
		if edge in [SpawnEdge.TOP, SpawnEdge.BOTTOM]:
			var side := 1.0 if original.x >= mouse.position.x else -1.0
			point.x = clampf(mouse.position.x + side * 29.0, SPAWN_MARGIN, size.x - SPAWN_MARGIN)
			point.y = SPAWN_MARGIN if edge == SpawnEdge.TOP else size.y - SPAWN_MARGIN
		else:
			var side := 1.0 if original.y >= mouse.position.y else -1.0
			point.x = SPAWN_MARGIN if edge == SpawnEdge.LEFT else size.x - SPAWN_MARGIN
			point.y = clampf(mouse.position.y + side * 29.0, SPAWN_MARGIN, size.y - SPAWN_MARGIN)
		var arrival_gap := MOUSE_PACK_JOIN_DISTANCE - mouse.speed * SPAWN_WARNING_TIME
		if (
			mouse.position.distance_squared_to(point) <= arrival_gap * arrival_gap
			and point.distance_squared_to(player.position) >= SPAWN_CLEARANCE * SPAWN_CLEARANCE
			and not _inside_solid_terrain(point, mouse.radius)
		):
			return point
	return original


func spawn_limits() -> Dictionary:
	return region().get("normal_spawn_limits", {}) if difficulty_index == 0 else {}


func _pick_spawn_kind(pool: Array, slots: int) -> int:
	var limits := spawn_limits()
	if not limits.is_empty():
		pool = _pool_with_spawn_limits(pool, limits)
	if pool.is_empty():
		return -1
	var first := rng.randi_range(0, pool.size() - 1)
	for offset in range(pool.size()):
		var kind: int = pool[(first + offset) % pool.size()]
		if _spawn_footprint(kind) <= slots:
			return kind
	return -1


func _pool_with_spawn_limits(pool: Array, limits: Dictionary) -> Array:
	var remaining := limits.duplicate()
	for enemy in enemies:
		if enemy.hp > 0 and remaining.has(enemy.kind):
			remaining[enemy.kind] -= 1
	for spawn in spawns:
		if remaining.has(spawn.kind):
			remaining[spawn.kind] -= 1
	return pool.filter(func(kind: int): return int(remaining.get(kind, 1)) > 0)


func _preferred_spawn_edges() -> int:
	match _active_route(wave).get("spawn_axis", ""):
		"horizontal": return HORIZONTAL_EDGES
		"vertical": return VERTICAL_EDGES
	return ALL_EDGES


func _pick_spawn_edge(candidates: Array[Vector2], kind: int, preferred: int, excluded_edge: int = -1) -> int:
	var best_rank := -1
	var valid: Array[int] = []
	var beast := Catalog.enemy(kind)
	var radius := float(beast.radius)
	var escort_kind := int(beast.get("escort_kind", -1))
	for edge in range(candidates.size()):
		var point := candidates[edge]
		if edge == excluded_edge or (excluded_edge >= 0 and point.distance_squared_to(candidates[excluded_edge]) < 85.0 * 85.0):
			continue
		if _inside_solid_terrain(point, radius):
			continue
		if escort_kind >= 0 and _escort_positions(point, escort_kind).is_empty():
			continue
		var distant := point.distance_squared_to(player.position) >= SPAWN_CLEARANCE * SPAWN_CLEARANCE
		if not distant and excluded_edge >= 0:
			continue
		var rank := (2 if distant else 0) + (1 if (preferred & (1 << edge)) != 0 else 0)
		if rank > best_rank:
			valid.clear()
			best_rank = rank
		if rank == best_rank:
			valid.append(edge)
	return -1 if valid.is_empty() else valid[rng.randi_range(0, valid.size() - 1)]


func _update_spawns(delta: float) -> void:
	if _is_boss_wave() and not enemies.is_empty() and enemies[0].vulnerable:
		# Reserve time to read a nearly complete marker again after the opening.
		for spawn in spawns:
			spawn.left = maxf(spawn.left, BOSS_REINFORCEMENT_RESUME_WARNING)
		return
	_spawn_in -= delta
	if _spawn_in <= 0.0:
		_plan_spawn()
		var spec := _wave_spec(wave)
		var pace := wave_duration(wave) / maxf(1.0, float(spec.seconds)) if not _is_boss_wave() else 1.0
		_spawn_in = float(spec.interval) * pace * SPAWN_PRESSURE[difficulty_index] * rng.randf_range(0.8, 1.22)
	for index in range(spawns.size() - 1, -1, -1):
		var spawn := spawns[index]
		spawn.left = maxf(0.0, spawn.left - delta)
		if spawn.left <= 0.0:
			spawns.remove_at(index)
			_spawn_enemy(spawn.position, spawn.kind)

func _spawn_footprint(kind: int) -> int:
	return 3 if Catalog.enemy(kind).has("escort_kind") else 1


func _available_spawn_slots() -> int:
	var slots := (5 if _is_boss_wave() else 85) - enemies.size()
	for spawn in spawns:
		slots -= _spawn_footprint(spawn.kind)
	return slots


func _spawn_enemy(at: Vector2, kind: int) -> void:
	if _spawn_footprint(kind) > _available_spawn_slots():
		return
	var beast := Catalog.enemy(kind)
	var escort_kind := int(beast.get("escort_kind", -1))
	var positions: Array[Vector2] = []
	if escort_kind >= 0:
		positions = _escort_positions(at, escort_kind)
		if positions.is_empty():
			return
	var early_chase := lerpf(1.0, 0.30, smoothstep(2.0, 8.0, float(wave)))
	var pursuit_boost: float = PURSUIT_BOOST[difficulty_index] * early_chase
	var leader := Enemy.new(at, kind, beast, 0.0 if Catalog.is_boss(kind) else pursuit_boost)
	if leader.group_style == "edge_pack":
		leader.group_entry_edge = _mouse_entry_edge(at)
		leader.group_entry_until = _wave_elapsed + MOUSE_PACK_ENTRY_TIME
	enemies.append(leader)
	for index in range(positions.size()):
		var escort := Enemy.new(positions[index], escort_kind, Catalog.enemy(escort_kind), pursuit_boost)
		escort.formation_leader = leader
		escort.formation_side = -1.0 if index == 0 else 1.0
		enemies.append(escort)
	beast_encountered.emit(String(beast.id))
	for _position in positions:
		beast_encountered.emit(String(Catalog.enemy(escort_kind).id))


func _mouse_entry_edge(at: Vector2) -> int:
	var gaps := [at.y, size.y - at.y, at.x, size.x - at.x]
	var edge := -1
	var nearest := SPAWN_MARGIN + 12.0
	for index in range(gaps.size()):
		if gaps[index] <= nearest:
			edge = index
			nearest = gaps[index]
	return edge


func _escort_positions(at: Vector2, kind: int) -> Array[Vector2]:
	var forward := at.direction_to(size * 0.5)
	if forward.is_zero_approx():
		forward = Vector2.DOWN
	var beast := Catalog.enemy(kind)
	var positions: Array[Vector2] = []
	for side in [-1.0, 1.0]:
		var position := _limit_player(at + forward * 23.0 + forward.orthogonal() * side * 36.0)
		if _inside_solid_terrain(position, float(beast.radius)):
			return []
		positions.append(position)
	return positions


func hunter_in_dust() -> bool:
	return _terrain_contains(player.position, "dust")


func _target_sight(distance: float) -> float:
	return distance * (0.63 if hunter_in_dust() else 1.0)


func _find_target(distance: float, targeting: String, radius: float) -> Enemy:
	var closest: Enemy
	var sight := _target_sight(distance)
	var sight_squared := sight * sight
	var closest_distance := sight_squared
	var best_priority := -INF
	var binary_priority := targeting == "aligned" or targeting == "isolated"
	var line_targeting := targeting == "spear_line"
	var visible: Array[Enemy] = []
	for enemy in enemies:
		if enemy.hp <= 0:
			continue
		var gap := player.position.distance_squared_to(enemy.position)
		if gap > sight_squared or _blocking_terrain(player.position, enemy.position).has_area():
			continue
		if enemy.tier == "boss" and enemy.vulnerable:
			return enemy
		if binary_priority and best_priority == 1.0 and gap > closest_distance:
			continue
		if line_targeting:
			visible.append(enemy)
		var priority := 0.0 if line_targeting or targeting.is_empty() else _target_priority(enemy, targeting, sight, radius)
		if priority > best_priority or (priority == best_priority and gap <= closest_distance):
			closest = enemy
			closest_distance = gap
			best_priority = priority
	return _prefer_spear_line(closest, visible, radius) if line_targeting else closest


func _prefer_spear_line(nearest: Enemy, visible: Array[Enemy], width: float) -> Enemy:
	if nearest == null or visible.size() < 2:
		return nearest
	var distance := player.position.distance_to(nearest.position)
	if distance <= HUNTER_CONTACT_RADIUS + nearest.radius + 18.0:
		return nearest
	var aim := nearest
	var closest_line_squared := INF
	for candidate in visible:
		var offset := candidate.position - player.position
		var gap := offset.length_squared()
		if gap >= closest_line_squared:
			continue
		var direction := offset.normalized()
		for follower in visible:
			if follower == candidate:
				continue
			if _in_linear_strike(follower.position - player.position, direction, width + follower.radius):
				aim = candidate
				closest_line_squared = gap
				break
	return aim


static func _in_linear_strike(offset: Vector2, direction: Vector2, width: float) -> bool:
	return offset.dot(direction) >= 0.0 and absf(offset.cross(direction)) <= width


func _find_flank_target(primary: Enemy, forward: Vector2, distance: float, projectile_radius: float) -> Enemy:
	var closest: Enemy
	var sight := _target_sight(distance)
	var closest_distance := sight * sight
	var primary_radius := primary.radius + projectile_radius
	var min_alignment := cos(PI / 3.0)
	var max_alignment := cos(PI / 14.0)
	for enemy in enemies:
		if enemy == primary or enemy.hp <= 0:
			continue
		var offset := enemy.position - player.position
		var gap := offset.length_squared()
		if gap <= 0.0 or gap > closest_distance:
			continue
		var alignment := forward.dot(offset.normalized())
		if alignment < min_alignment or alignment > max_alignment:
			continue
		if _blocking_terrain(player.position, enemy.position).has_area():
			continue
		var on_ray := Geometry2D.get_closest_point_to_segment(primary.position, player.position, enemy.position)
		if primary.position.distance_squared_to(on_ray) <= primary_radius * primary_radius:
			continue
		closest = enemy
		closest_distance = gap
	return closest


func _target_priority(enemy: Enemy, targeting: String, sight: float, radius: float) -> float:
	match targeting:
		"tough", "armored":
			if enemy.tier == "boss":
				return 0.0
			return INF if targeting == "armored" and enemy.behavior == "armor" else float(enemy.max_hp)
		"fast":
			return enemy.speed
		"isolated":
			for neighbor in enemies:
				if neighbor != enemy and neighbor.hp > 0 and enemy.position.distance_squared_to(neighbor.position) <= 72.0 * 72.0:
					return 0.0
			return 1.0
		"aligned":
			var direction := player.position.direction_to(enemy.position)
			if direction.is_zero_approx():
				return 0.0
			for neighbor in enemies:
				if neighbor == enemy or neighbor.hp <= 0:
					continue
				var offset := neighbor.position - player.position
				var along := offset.dot(direction)
				if along <= 0.0:
					continue
				var cross := offset.cross(direction)
				var past_end := maxf(0.0, along - sight)
				var hit_radius := radius + neighbor.radius
				var closest := player.position + direction * minf(along, sight)
				if cross * cross + past_end * past_end <= hit_radius * hit_radius and not _blocking_terrain(player.position, closest).has_area():
					return 1.0
		"cluster":
			var coverage := 0.0
			var radius_squared := radius * radius
			for neighbor in enemies:
				if neighbor.hp > 0 and enemy.position.distance_squared_to(neighbor.position) <= radius_squared:
					coverage += 1.0
			return coverage
	return 0.0


func _zone_radius(spec: Dictionary, family: String, include_prepared := true) -> float:
	var radius := float(spec.radius) + _gear.amount("area", family)
	if include_prepared and _branch_knot_ready:
		radius += _gear.amount("edge_area", family)
	return radius


func _track_terrain_corner(motion: Vector2, trail_guard: bool) -> void:
	var needs_knot := not _branch_knot_ready and _gear.amount("edge_area", "bramble") > 0.0
	var needs_sweep := trail_guard and not _gap_ready
	if not needs_knot and not needs_sweep:
		return
	if motion.is_zero_approx():
		_branch_knot_bank = -1
		return
	var bank := -1
	var nearest := INF
	var outside := Vector2.ZERO
	for index in range(hazards.size()):
		var hazard := hazards[index]
		if hazard.kind != "roots" and not (needs_knot and hazard.kind == "fissure"):
			continue
		var rect: Rect2 = hazard.rect
		var offset := player.position - player.position.clamp(rect.position, rect.end)
		var gap := offset.length_squared()
		if gap <= 0.0 or gap > BRANCH_EDGE_DISTANCE * BRANCH_EDGE_DISTANCE:
			continue
		if index == _branch_knot_bank or gap < nearest:
			bank = index
			outside = offset
			nearest = gap
			if index == _branch_knot_bank:
				break
	if bank < 0:
		_branch_knot_bank = -1
		return
	var side := Vector2(signf(outside.x), 0.0) if absf(outside.x) > absf(outside.y) else Vector2(0.0, signf(outside.y))
	if bank == _branch_knot_bank:
		_branch_knot_travel += motion.length()
		var along_side := absf(motion.normalized().dot(side)) <= 0.35
		if _branch_knot_travel >= BRANCH_CORNER_TRAVEL and is_zero_approx(side.dot(_branch_knot_side)) and along_side:
			if needs_knot:
				_branch_knot_ready = true
			if needs_sweep and hazards[bank].kind == "roots":
				_gap_ready = true
			_branch_knot_bank = -1
	else:
		_branch_knot_bank = bank
		_branch_knot_side = side
		_branch_knot_travel = 0.0


func _track_roaming_motion(motion: Vector2, delta: float) -> void:
	var minimum := player.speed * 0.30 * delta
	if motion.length_squared() < minimum * minimum:
		_clear_roaming_motion()
		return
	var heading := motion.normalized()
	if _roaming_heading.is_zero_approx():
		_roaming_heading = heading
		return
	if heading.dot(_roaming_heading) > 0.5:
		return
	_roaming_heading = heading
	_roaming_turns = _roaming_turns + 1 if _wave_elapsed - _roaming_turn_at <= ROAMING_TURN_WINDOW else 1
	_roaming_turn_at = _wave_elapsed
	if _roaming_turns == 2:
		_roaming_boost_until = _wave_elapsed + ROAMING_BOOST_TIME
		_roaming_turns = 0


func _clear_roaming_motion() -> void:
	_roaming_heading = Vector2.ZERO
	_roaming_turn_at = -INF
	_roaming_turns = 0
	_roaming_boost_until = 0.0


func hunter_guard_active() -> bool:
	return _heal_guard_available or _cleave_guard_left > 0.0


func hunter_attack_prepared() -> bool:
	return _gap_ready or _hazard_ready or _wave_elapsed < _roaming_boost_until


func hunter_effect() -> StringName:
	var active_phase := _resume_phase if phase == Phase.PAUSE else phase
	if active_phase in [Phase.PLAY, Phase.COLLECT] and _mud_stride_left > 0.0 and not _mud_contact:
		return &"mud_stride"
	if active_phase != Phase.PLAY:
		return &""
	if _heal_guard_available:
		return &"heal_guard"
	if _cleave_guard_left > 0.0:
		return &"cleave_guard"
	if _gap_ready:
		return &"gap_sweep"
	if _hazard_ready:
		return &"hazard_burst"
	if _wave_elapsed < _roaming_boost_until:
		return &"moving_shot"
	return &""


func weapon_passive_stats(slot: int) -> Dictionary:
	return weapon_preview(weapons[slot], weapon_levels[slot], slot)


func retained_weapon_intervals(incoming: String, slot: int) -> Dictionary[int, Vector2]:
	var changes: Dictionary[int, Vector2] = {}
	var perk := _hunter_perk()
	if perk != "varied_kit":
		return changes
	var loadout := weapons.duplicate()
	loadout[slot] = incoming
	var current_haste := _kit_haste(perk, weapons)
	var next_haste := _kit_haste(perk, loadout)
	if is_equal_approx(current_haste, next_haste):
		return changes
	for index in range(weapons.size()):
		var id := weapons[index]
		if index == slot or id.is_empty():
			continue
		var base := float(Catalog.WEAPONS[id].interval)
		var family := Equipment.family_of(id)
		var level := weapon_levels[index]
		var before := _weapon_interval(base, level, family, current_haste, 1.0)
		var after := _weapon_interval(base, level, family, next_haste, 1.0)
		if not is_equal_approx(before, after):
			changes[index] = Vector2(before, after)
	return changes


func weapon_preview(id: String, level: int, slot: int = -1) -> Dictionary:
	var spec: Dictionary = Catalog.WEAPONS[id]
	var family := Equipment.family_of(id)
	var loadout := weapons.duplicate()
	if slot >= 0:
		loadout[slot] = id
	var perk := _hunter_perk()
	var stats := {
		"damage": maxi(1, roundi(float(spec.damage) * _weapon_damage_scale(level, family))),
		"interval": _weapon_interval(float(spec.interval), level, family, _kit_haste(perk, loadout), 1.0),
		"range": _weapon_reach(float(spec.range), family),
		"mode": String(spec.mode),
		"targeting": String(spec.get("targeting", "")),
	}
	var passes := _weapon_pierce(spec, family, perk)
	match String(spec.mode):
		"zone":
			var zone := Zone.new(Vector2.ZERO, spec, stats.damage, 0.0)
			stats.area = _zone_radius(spec, family, false)
			stats.tick = zone.interval
			stats.duration = zone.duration
			stats.arming = zone.arming
		"projectile":
			stats.targets = 1 + passes
			stats.shots = int(spec.get("shots", 1))
			stats.returning = bool(spec.get("returning", false))
		_:
			var strike := _make_melee_strike(spec, Vector2.RIGHT, stats.damage, passes, stats.range, family)
			if strike.is_linear():
				stats.width = strike.width * 2.0
			else:
				stats.angle = rad_to_deg(strike.arc)
			if strike.mode == "pierce":
				stats.targets = 1 + passes
			if spec.has("backswing"):
				stats.backswing = float(spec.backswing)
			if spec.has("aftershock"):
				stats.aftershock = float(spec.aftershock)
				stats.aftershock_range = _weapon_reach(float(spec.aftershock_range), family)
	return stats


func _weapon_reach(base: float, family: String) -> float:
	return base + _gear.amount("range", family)


func _weapon_pierce(spec: Dictionary, family: String, perk: String) -> int:
	return int(spec.pierce) + player.pierce + (1 if perk == "extra_pierce" and family == "spear" else 0)


func _weapon_damage_scale(level: int, family: String) -> float:
	return player.damage_scale * ((1.0 + 0.23 * (level - 1)) * (1.0 + _gear.family_amount("damage_scale", family)))


func _weapon_interval(interval: float, level: int, family: String, kit_haste: float, speed_bonus: float) -> float:
	var haste := player.attack_speed + _gear.family_amount("attack_speed", family)
	return maxf(0.12, interval / (haste * kit_haste * speed_bonus * (1.0 + 0.08 * (level - 1))))


func _kit_haste(perk: String, loadout: Array[String]) -> float:
	var kit_haste := 1.0
	if perk == "varied_kit":
		var families := {}
		for id in loadout:
			if not id.is_empty():
				families[Equipment.family_of(id)] = true
		kit_haste += 0.07 * maxf(0.0, families.size() - 1)
	return kit_haste


func _fire(delta: float) -> void:
	_update_pending_strikes(delta)
	var perk := _hunter_perk()
	var kit_haste := _kit_haste(perk, weapons)
	for slot in range(SLOT_COUNT):
		var id := weapons[slot]
		if id.is_empty():
			continue
		_weapon_cooldowns[slot] = maxf(0.0, _weapon_cooldowns[slot] - delta)
		if _weapon_cooldowns[slot] > 0.0:
			continue
		var spec: Dictionary = Catalog.WEAPONS[id]
		var mode := String(spec.mode)
		var family := Equipment.family_of(id)
		var level := weapon_levels[slot]
		var reach := _weapon_reach(float(spec.range), family)
		var area := _zone_radius(spec, family) if mode == "zone" else 0.0
		var targeting := String(spec.get("targeting", ""))
		var shape_radius := area if mode == "zone" else float(spec.radius)
		if targeting == "spear_line":
			shape_radius += _gear.amount("area", family)
		var target := _find_target(reach, targeting, shape_radius)
		if target == null:
			continue
		var direction := player.position.direction_to(target.position)
		if direction.is_zero_approx():
			direction = Vector2.from_angle(player.angle)
		player.angle = direction.angle()
		var damage_scale := _weapon_damage_scale(level, family)
		if _hazard_ready:
			damage_scale *= 1.35
			_hazard_ready = false
		var base_power := float(spec.damage) * damage_scale
		var power := maxi(1, roundi(base_power))
		var pierce := _weapon_pierce(spec, family, perk)
		match mode:
			"projectile":
				var count := int(spec.get("shots", 1))
				if perk == "retreat_darts" and family == "dart" and _move.dot(direction) < -0.25:
					pierce += 1
				var spread := float(spec.get("spread", 0.18))
				var radius := float(spec.radius)
				var paired := bool(spec.get("flank_shot", false))
				var flank := _find_flank_target(target, direction, reach, radius) if paired else null
				for shot in range(count):
					var aim := direction.rotated((shot - (count - 1) * 0.5) * spread)
					var shot_target := target
					if paired:
						if shot == 0:
							aim = direction
						elif flank != null:
							shot_target = flank
							aim = player.position.direction_to(flank.position)
						else:
							aim = direction.rotated(spread)
					var distant_sling := family == "sling" and player.position.distance_squared_to(shot_target.position) >= reach * reach * 0.25
					var shot_power := maxi(1, roundi(base_power * 1.25)) if perk == "distance_sling" and distant_sling else power
					var extra_pass := 1 if distant_sling and _gear.use_sharp_stone() else 0
					var missile := Projectile.new(player.position, aim, shot_power, 1 + pierce + extra_pass, reach + 18.0, radius, float(spec.get("velocity", 695.0)))
					missile.returning = bool(spec.get("returning", false))
					missile.burn = int(spec.get("burn", 0))
					missile.deep_slow_duration = _gear.amount("deep_slow", family)
					missile.weapon_slot = slot
					missile.visual_family = StringName(family)
					projectiles.append(missile)
				hunter_attacked.emit(StringName(family), direction, slot)
			"zone":
				var slow_bonus := player.slow + (0.6 if perk == "bramble_slow" and family == "bramble" else 0.0)
				var zone := Zone.new(target.position, spec, power, slow_bonus)
				zone.radius = area
				zone.weapon_slot = slot
				zone.visual_weapon = StringName(id)
				zone.cast_origin = player.position / size
				zone.flight_time = clampf(player.position.distance_to(target.position) / 1150.0, 0.11, 0.25)
				zone.flight_left = zone.flight_time
				zones.append(zone)
				if family == "bramble":
					_branch_knot_ready = false
				hunter_attacked.emit(StringName(family), direction, slot)
				zone_cast.emit(zone, direction)
			_:
				_attack_melee(spec, direction, power, pierce, reach, family, slot)
				if family == "axe":
					_gap_ready = false
		var speed_bonus := 1.2 if mode == "projectile" and _wave_elapsed < _roaming_boost_until else 1.0
		_weapon_cooldowns[slot] = _weapon_interval(float(spec.interval), level, family, kit_haste, speed_bonus)


func _make_melee_strike(spec: Dictionary, direction: Vector2, power: int, pierce: int, reach: float, family: String, prepared := false) -> MeleeStrike:
	var strike := MeleeStrike.new(spec, family, direction, power, pierce, reach)
	var trail_bonus := 0.55 if family == "axe" and prepared else 0.0
	strike.arc = minf(TAU, strike.arc + _gear.amount("angle", family) + trail_bonus)
	strike.width += _gear.amount("area", family)
	return strike


func _attack_melee(spec: Dictionary, direction: Vector2, power: int, pierce: int, reach: float, family: String, slot: int = -1) -> void:
	var strike := _make_melee_strike(spec, direction, power, pierce, reach, family, _gap_ready)
	strike.weapon_slot = slot
	strike.push += _gear.amount("push", family)
	if _hunter_perk() == "hammer_shove" and family == "hammer":
		strike.push = maxf(16.0, strike.push * 1.5)
	var origin := player.position
	var landed := _melee(strike, origin)
	if spec.has("backswing") and landed:
		strike.direction = -direction
		strike.left = float(spec.backswing)
		if not _melee_targets(strike, origin).is_empty():
			_pending_strikes.append(strike)
	elif landed and spec.has("aftershock"):
		strike.mode = "aftershock"
		strike.left = float(spec.aftershock)
		strike.power = maxi(1, roundi(power * 0.4))
		strike.reach = _weapon_reach(float(spec.aftershock_range), family)
		strike.push = 0.0
		strike.impact_origin = origin
		_pending_strikes.append(strike)


func _update_pending_strikes(delta: float) -> void:
	var index := 0
	while index < _pending_strikes.size():
		var strike := _pending_strikes[index]
		strike.left -= delta
		if strike.left > 0.0:
			index += 1
			continue
		_pending_strikes.remove_at(index)
		var origin := strike.impact_origin if strike.mode == "aftershock" else player.position
		_melee(strike, origin)
		if strike.mode == "aftershock":
			cue_played.emit(&"aftershock")


func _melee_targets(strike: MeleeStrike, origin: Vector2) -> Array[Enemy]:
	var direction := strike.direction
	var linear := strike.is_linear()
	var reach_squared := strike.reach * strike.reach
	var facing_limit := cos(strike.arc * 0.5)
	var hits: Array[Enemy] = []
	for enemy in enemies:
		var offset := enemy.position - origin
		if offset.length_squared() > reach_squared or enemy.hp <= 0:
			continue
		var in_shape := _in_linear_strike(offset, direction, strike.width + enemy.radius) if linear else (
			strike.arc >= TAU or offset.is_zero_approx() or offset.normalized().dot(direction) >= facing_limit
		)
		if in_shape and not _blocking_terrain(origin, enemy.position).has_area():
			hits.append(enemy)
	return hits


func _melee(strike: MeleeStrike, origin: Vector2) -> bool:
	var hits := _melee_targets(strike, origin)
	var mode := strike.mode
	var family := strike.family
	if mode == "pierce":
		hits.sort_custom(func(a: Enemy, b: Enemy): return a.position.distance_squared_to(origin) < b.position.distance_squared_to(origin))
		hits.resize(mini(hits.size(), 1 + strike.pierce))
	var aftershock := mode == "aftershock"
	var perk := _hunter_perk()
	var forging := not aftershock and family == "hammer" and perk == "hammer_shove"
	var armor_breaking := not aftershock and family in ARMOR_BREAK_FAMILIES
	var shatter := 0.0 if aftershock else _gear.amount("shatter", family)
	var rear_bonus := _gear.family_amount("rear_damage", family) if mode == "pierce" else 0.0
	var armor_bonus := 0.0 if aftershock else _gear.family_amount("first_armor_damage", family)
	var first_armored: Enemy
	if armor_bonus > 0.0:
		var closest := INF
		for enemy in hits:
			var gap := origin.distance_squared_to(enemy.position)
			if enemy.behavior == "armor" and gap < closest:
				first_armored = enemy
				closest = gap
	for index in range(hits.size()):
		var enemy := hits[index]
		var bonus := rear_bonus if index > 0 else 0.0
		if enemy == first_armored:
			bonus += armor_bonus
		if forging and enemy.behavior == "armor":
			bonus += 0.25
		var hit_power := roundi(strike.power * (1.0 + bonus)) if bonus > 0.0 else strike.power
		_hit_enemy(enemy, hit_power, origin, armor_breaking, not aftershock, strike.weapon_slot)
		if shatter > 0.0 and strike.weapon_slot >= 0 and enemy.hp > 0 and enemy.behavior == "armor":
			enemy.fracture = shatter
			enemy.fracture_slot = strike.weapon_slot
			enemy.fracture_until = _wave_elapsed + ARMOR_FRACTURE_TIME
		if family == "axe" and enemy.hp == 0:
			metrics.sweep_kills += 1
			if region_index == 0:
				hunt_challenge_changed.emit()
			if perk == "cleave_guard":
				_record_cleave_guard()
		if strike.push > 0.0 and enemy.tier != "boss" and not enemy.lane_is_locked():
			_push_beast(enemy, origin.direction_to(enemy.position) * strike.push)
	if mode == "pierce" and hits.size() > 1 and hits.size() == 1 + strike.pierce:
		var last := hits.back() as Enemy
		if last.hp > 0 and last.tier != "boss":
			last.staggered = maxf(last.staggered, _gear.amount("pierce_stagger", family))
	if family == "axe" and hits.size() >= 3:
		var group_push := _gear.amount("group_push", family)
		if group_push > 0.0:
			_push_herd_edges(hits, group_push)
	var shape := strike.width if mode == "strip" else (0.0 if mode == "pierce" else strike.arc)
	melee_swing.emit(origin, strike.direction.angle(), strike.reach, shape, mode)
	if not aftershock:
		hunter_attacked.emit(StringName(family), strike.direction, strike.weapon_slot)
	return not hits.is_empty()


func _record_cleave_guard() -> void:
	_cleave_chain = _cleave_chain + 1 if _wave_elapsed < _cleave_chain_until else 1
	_cleave_chain_until = _wave_elapsed + CLEAVE_CHAIN_TIME
	if _cleave_chain == 3:
		_cleave_guard_left = CLEAVE_GUARD_TIME
		_cleave_chain = 0


func _push_herd_edges(hits: Array[Enemy], push: float) -> void:
	var ungrouped: Array[Enemy] = []
	for enemy in hits:
		if enemy.tier == "normal" and enemy.radius <= SMALL_BEAST_RADIUS:
			ungrouped.append(enemy)
	var spacing_squared := HERD_NEIGHBOR_DISTANCE * HERD_NEIGHBOR_DISTANCE
	while ungrouped.size() >= 3:
		var herd: Array[Enemy] = [ungrouped.pop_back()]
		var member := 0
		while member < herd.size():
			for index in range(ungrouped.size() - 1, -1, -1):
				if herd[member].position.distance_squared_to(ungrouped[index].position) <= spacing_squared:
					herd.append(ungrouped[index])
					ungrouped.remove_at(index)
			member += 1
		if herd.size() >= 3:
			_repel_herd_perimeter(herd, push)


func _repel_herd_perimeter(herd: Array[Enemy], push: float) -> void:
	var center := Vector2.ZERO
	var points := PackedVector2Array()
	for enemy in herd:
		center += enemy.position
		points.append(enemy.position)
	center /= herd.size()
	var perimeter := Geometry2D.convex_hull(points)
	for enemy in herd:
		if enemy.hp > 0 and not enemy.lane_is_locked() and enemy.position in perimeter:
			var motion := center.direction_to(enemy.position) * push
			_push_beast(enemy, motion)


func _push_beast(enemy: Enemy, motion: Vector2) -> void:
	var start := enemy.position
	enemy.position = _move_around_terrain(start, motion, enemy.radius)
	var moved := enemy.position - start
	if moved.length_squared() > 0.01:
		enemy.visual_push = moved.limit_length(BEAST_RECOIL_LIMIT)
		enemy.visual_push_left = BEAST_RECOIL_TIME
		beast_pushed.emit(enemy.position, moved, enemy.kind)


func _update_projectiles(delta: float) -> void:
	var limits := Rect2(Vector2.ZERO, size)
	for index in range(projectiles.size() - 1, -1, -1):
		var projectile := projectiles[index]
		var from := projectile.position
		if projectile.homebound:
			if from.distance_squared_to(player.position) <= 18.0 * 18.0:
				projectiles.remove_at(index)
				continue
			projectile.velocity = from.direction_to(player.position) * projectile.velocity.length()
		projectile.position += projectile.velocity * minf(delta, projectile.left)
		if projectile.visual_distance < PROJECTILE_TRACE_LIMIT:
			projectile.visual_distance = minf(PROJECTILE_TRACE_LIMIT, projectile.visual_distance + projectile.position.distance_to(from))
		projectile.left -= delta
		if _blocking_terrain(from, projectile.position).has_area():
			_expire_projectile(index)
			continue
		var hits: Array[Enemy] = []
		for enemy in enemies:
			if enemy.hp <= 0 or enemy in projectile.targets:
				continue
			var point := Geometry2D.get_closest_point_to_segment(enemy.position, from, projectile.position)
			var radius := enemy.radius + projectile.radius
			if enemy.position.distance_squared_to(point) <= radius * radius:
				hits.append(enemy)
		if hits.size() > 1:
			hits.sort_custom(func(a: Enemy, b: Enemy): return from.distance_squared_to(a.position) < from.distance_squared_to(b.position))
		var incoming := projectile.velocity.normalized()
		for enemy in hits:
			_hit_enemy(enemy, projectile.damage, enemy.position - incoming, false, true, projectile.weapon_slot)
			if projectile.deep_slow_duration > 0.0 and enemy.hp > 0 and enemy.tier != "boss" and enemy.slowed > 0.0:
				if projectile.deep_slow_duration > enemy.deep_slowed:
					_credit_weapon_slow(enemy, projectile.weapon_slot)
				enemy.deep_slowed = maxf(enemy.deep_slowed, projectile.deep_slow_duration)
				enemy.slowed = maxf(enemy.slowed, enemy.deep_slowed)
			if enemy.hp > 0 and projectile.burn > 0:
				if projectile.burn >= enemy.burn_damage:
					enemy.burn_damage = projectile.burn
					enemy.burn_weapon_slot = projectile.weapon_slot
				enemy.burn_left = 1.5
			projectile.targets.append(enemy)
			projectile.passes -= 1
			if projectile.passes == 0:
				break
		if projectile.passes == 0 or projectile.left <= 0.0 or not limits.has_point(projectile.position):
			_expire_projectile(index)


func _expire_projectile(index: int) -> void:
	var projectile := projectiles[index]
	if not projectile.returning or projectile.homebound:
		projectiles.remove_at(index)
		return
	projectile.homebound = true
	projectile.visual_distance = 0.0
	projectile.left = 0.95
	projectile.targets.clear()
	projectile.passes = projectile.total_passes


func _update_burns(delta: float) -> void:
	for enemy in enemies:
		if enemy.burn_left <= 0.0 or enemy.hp <= 0:
			continue
		enemy.burn_left -= delta
		enemy.burn_tick -= delta
		if enemy.burn_tick <= 0.0:
			enemy.burn_tick += 0.45
			var previous_hp := enemy.hp
			_hit_enemy(enemy, enemy.burn_damage, enemy.position, true, false)
			_credit_weapon(enemy.burn_weapon_slot, previous_hp - enemy.hp, enemy.hp == 0)
		if enemy.burn_left <= 0.0:
			enemy.burn_damage = 0
			enemy.burn_weapon_slot = -1
			enemy.burn_tick = 0.0


func _update_zones(delta: float) -> void:
	for index in range(zones.size() - 1, -1, -1):
		var zone := zones[index]
		var ground_time := delta
		if zone.flight_left > 0.0:
			ground_time = maxf(0.0, delta - zone.flight_left)
			zone.flight_left = maxf(0.0, zone.flight_left - delta)
			if zone.flight_left > 0.0:
				continue
			cue_played.emit(&"bramble_land")
		zone.pulse_age += ground_time
		zone.left -= ground_time
		if zone.left <= 0.0:
			zones.remove_at(index)
			continue
		if zone.dormant:
			zone.arming -= ground_time
			if zone.arming > 0.0:
				continue
			for enemy in enemies:
				if enemy.hp > 0 and enemy.position.distance_squared_to(zone.position) <= zone.radius * zone.radius:
					zone.dormant = false
					zone.left = zone.duration
					cue_played.emit(&"bramble_trigger")
					break
			if zone.dormant:
				continue
		else:
			zone.cooldown -= ground_time
		if zone.cooldown > 0.0:
			continue
		zone.cooldown += zone.interval
		zone.pulse_age = 0.0
		for enemy in enemies:
			if enemy.hp > 0 and enemy.position.distance_squared_to(zone.position) <= zone.radius * zone.radius:
				_hit_enemy(enemy, zone.damage, zone.position, false, false, zone.weapon_slot)
				if enemy.tier != "boss":
					if enemy.hp > 0 and zone.slow > enemy.slowed:
						_credit_weapon_slow(enemy, zone.weapon_slot)
					enemy.slowed = maxf(enemy.slowed, zone.slow)


func _hit_enemy(enemy: Enemy, power: int, origin: Vector2, breaks_armor: bool = false, direct: bool = true, weapon_slot: int = -1) -> void:
	var damage := power
	if weapon_slot >= 0 and weapon_slot != enemy.fracture_slot and _wave_elapsed < enemy.fracture_until:
		damage = roundi(float(power) * (1.0 + enemy.fracture))
		_clear_fracture(enemy)
	var guarded := enemy.behavior == "armor" and _blocks_armor_hit(enemy, origin)
	if enemy.tier == "boss":
		damage = roundi(damage * (1.5 if enemy.vulnerable else 0.32))
	elif guarded and not breaks_armor:
		damage = roundi(damage * 0.48)
	var lost_hp := mini(enemy.hp, maxi(1, damage))
	enemy.hp = maxi(0, enemy.hp - maxi(1, damage))
	_credit_weapon(weapon_slot, lost_hp, enemy.hp == 0)
	enemy.hit = 0.045 if guarded and direct and not breaks_armor else 0.085
	enemy.visual_hit_direction = origin.direction_to(enemy.position)
	if enemy.hp > 0 and enemy.tier != "boss" and (enemy.tier == "elite" or enemy.max_hp >= 90):
		enemy.visual_status_left = BEAST_STATUS_TIME
	if direct and not breaks_armor and damage >= SHELL_TRIGGER_DAMAGE and enemy.hp > 0 and enemy.shell_duration > 0.0 and enemy.shell_rearm <= 0.0:
		enemy.shell_guard = enemy.shell_duration
		enemy.shell_rearm = enemy.shell_duration + SHELL_OPEN_TIME
	if guarded and direct:
		var outward := -enemy.visual_hit_direction
		if outward.is_zero_approx():
			outward = Vector2.from_angle(enemy.angle + (PI if enemy.rear_swipe else 0.0))
		armor_struck.emit(enemy.position, enemy.radius, outward, breaks_armor)
		cue_played.emit(&"armor_pierce" if breaks_armor else &"armor_deflect")
	if not guarded or not direct or enemy.hp == 0:
		impact.emit(enemy.position, enemy.kind, enemy.hp == 0)


func _clear_fracture(enemy: Enemy) -> void:
	enemy.fracture = 0.0
	enemy.fracture_slot = -1
	enemy.fracture_until = 0.0


func _blocks_armor_hit(enemy: Enemy, origin: Vector2) -> bool:
	var facing := enemy.position.direction_to(origin).dot(Vector2.from_angle(enemy.angle))
	if enemy.shell_duration > 0.0:
		return enemy.shell_guard > 0.0 and (enemy.tier == "elite" or facing >= ARMOR_FACING_DOT)
	return (-facing if enemy.rear_swipe else facing) >= ARMOR_FACING_DOT


func _remove_defeated() -> void:
	var boss_defeated := false
	for index in range(enemies.size() - 1, -1, -1):
		var enemy := enemies[index]
		if enemy.hp > 0:
			continue
		kills += 1
		if enemy.tier == "boss":
			boss_defeated = true
		else:
			if _route_target_kills < ROUTE_CHALLENGE_KILLS and enemy.kind == route_challenge_enemy(wave):
				_route_target_kills += 1
			var amount := 3 if enemy.tier == "elite" else 1
			if enemy.tier == "elite" and not metrics.elite_kinds.has(enemy.kind):
				metrics.elite_kinds.append(enemy.kind)
				if region_index == 1:
					hunt_challenge_changed.emit()
			drops.append(Drop.new(enemy.position, amount))
		if enemy.group_slot >= 0:
			_leave_ordinary_group(enemy)
		enemies.remove_at(index)
		cue_played.emit(&"kill")
	if boss_defeated:
		_record_survived_heal()
		_finish(Phase.WON, &"win")


func _update_enemies(delta: float) -> void:
	player.invincible = maxf(0.0, player.invincible - delta)
	var largest_radius := 0.0
	for enemy in enemies:
		largest_radius = maxf(largest_radius, enemy.radius)
		enemy.hit = maxf(0.0, enemy.hit - delta)
		if enemy.visual_status_left > 0.0:
			enemy.visual_status_left = maxf(0.0, enemy.visual_status_left - delta)
		if enemy.visual_push_left > 0.0:
			enemy.visual_push_left = maxf(0.0, enemy.visual_push_left - delta)
		enemy.slowed = maxf(0.0, enemy.slowed - delta)
		enemy.deep_slowed = maxf(0.0, enemy.deep_slowed - delta)
		enemy.staggered = maxf(0.0, enemy.staggered - delta)
		if enemy.fracture > 0.0 and _wave_elapsed >= enemy.fracture_until:
			_clear_fracture(enemy)
		if enemy.shell_rearm > 0.0:
			enemy.shell_guard = maxf(0.0, enemy.shell_guard - delta)
			enemy.shell_rearm = maxf(0.0, enemy.shell_rearm - delta)
		var was_locked := enemy.lane_is_locked()
		var before := enemy.position
		_move_enemy(enemy, delta)
		var travel := before.distance_to(enemy.position)
		var gait := minf(1.0, travel / (delta * 88.0))
		enemy.visual_gait = move_toward(enemy.visual_gait, gait, delta * 11.0)
		enemy.visual_step = fposmod(enemy.visual_step + travel * TAU / (18.0 + enemy.radius), TAU)
		# The locked path still owns contact on a frame that reaches recovery.
		enemy.lane_held_this_tick = was_locked or enemy.lane_is_locked()
		if phase != Phase.PLAY:
			return
	for index in range(enemies.size()):
		var enemy := enemies[index]
		if enemy.tier == "boss":
			continue
		var body_radius := enemy.radius
		var kind := enemy.kind
		var can_group := (not enemy.group_style.is_empty() and enemy.formation_leader == null
			and enemy.group_slots != 3 and _wave_elapsed >= enemy.group_rejoin_at)
		var edge_pack := enemy.group_style == "edge_pack"
		if edge_pack:
			can_group = can_group and _mouse_pack_open(enemy)
		var join_distance := MOUSE_PACK_JOIN_DISTANCE if edge_pack else GROUP_JOIN_DISTANCE
		# Reject distant pairs before reading the candidate's group and body data.
		# Exact overlap and contact still run in the original array order.
		# The margin leaves rounded boundary distances to the exact calculation.
		var max_body_reach := (body_radius + largest_radius) * BEAST_SEPARATION_FACTOR
		var max_pair_reach := maxf(max_body_reach, join_distance if can_group else 0.0) + 0.001
		var at := enemy.position
		var can_push := not enemy.lane_held_this_tick
		for partner in range(index + 1, enemies.size()):
			var other := enemies[partner]
			var offset := at - other.position
			if absf(offset.x) > max_pair_reach or absf(offset.y) > max_pair_reach or other.tier == "boss":
				continue
			var gap := offset.length()
			if can_group and kind == other.kind and gap <= join_distance:
				_join_ordinary_group(enemy, other)
			var distance := (body_radius + other.radius) * BEAST_SEPARATION_FACTOR
			if gap >= distance:
				continue
			var direction := offset / gap if gap > 0.0 else Vector2.RIGHT
			var push := direction * (distance - gap) * 0.3
			if can_push:
				at = _move_around_terrain(at, push, body_radius)
				enemy.position = at
			if not other.lane_held_this_tick:
				other.position = _move_around_terrain(other.position, -push, other.radius)
		if enemy.staggered > 0.0 or not can_push:
			continue
		var radius := body_radius + HUNTER_CONTACT_RADIUS
		if at.distance_squared_to(player.position) <= radius * radius:
			var impact_direction := Vector2.from_angle(enemy.angle)
			if enemy.shell_duration > 0.0:
				# Shells keep a separate facing for armor, which can lag behind body contact.
				var away := at.direction_to(player.position)
				if impact_direction.dot(away) < 0.0:
					impact_direction = away
			_damage_player(enemy, impact_direction)
			if phase != Phase.PLAY:
				return


func _join_ordinary_group(leader: Enemy, member: Enemy) -> void:
	if leader.group_slots == 3 or member.formation_leader != null or member.group_slots > 0 or _wave_elapsed < member.group_rejoin_at:
		return
	if leader.group_style == "edge_pack" and (member.group_entry_edge != leader.group_entry_edge or not _mouse_pack_open(member)):
		return
	if _blocking_terrain(leader.position, member.position, member.radius).has_area():
		return
	member.group_slot = 0 if (leader.group_slots & 1) == 0 else 1
	leader.group_slots |= 1 << member.group_slot
	member.formation_leader = leader


func _mouse_pack_open(enemy: Enemy) -> bool:
	return (
		enemy.group_entry_edge >= 0 and _wave_elapsed < enemy.group_entry_until
		and enemy.position.distance_squared_to(player.position) > MOUSE_PACK_SPLIT_DISTANCE * MOUSE_PACK_SPLIT_DISTANCE
	)


func _leave_ordinary_group(member: Enemy) -> void:
	var leader := member.formation_leader
	leader.group_slots &= ~(1 << member.group_slot)
	if leader.group_slots == 0:
		leader.group_return_until = 0.0
	member.group_slot = -1
	member.formation_leader = null
	member.group_rejoin_at = _wave_elapsed + GROUP_REJOIN_TIME


func _move_enemy(enemy: Enemy, delta: float) -> void:
	if enemy.group_slot >= 0:
		var leader := enemy.formation_leader
		var breaks_formation := leader.hp <= 0 or enemy.position.distance_squared_to(leader.position) > GROUP_LEAVE_DISTANCE * GROUP_LEAVE_DISTANCE
		if enemy.group_style == "edge_pack":
			breaks_formation = breaks_formation or not _mouse_pack_open(enemy) or not _mouse_pack_open(leader)
		if breaks_formation:
			_leave_ordinary_group(enemy)
	if enemy.staggered > 0.0:
		return
	var status_speed := DEEP_SLOW_SPEED if enemy.deep_slowed > 0.0 else (0.55 if enemy.slowed > 0.0 else 1.0)
	var slow_factor := status_speed
	if enemy.tier != "boss" and _terrain_contains(enemy.position, "mud"):
		var crossing_in_file := enemy.group_style == "file" and (enemy.group_slots > 0 or enemy.group_slot >= 0)
		slow_factor *= LONGHOOF_MUD_SPEED if crossing_in_file else 0.78
	if enemy.shell_guard > 0.0:
		slow_factor *= 0.6
	if enemy.formation_leader != null:
		if enemy.group_slot >= 0:
			_follow_ordinary_group(enemy, delta, slow_factor)
			return
		if _follow_formation(enemy, delta, slow_factor):
			return
	var toward_player := enemy.position.direction_to(player.position)
	enemy.attack_time -= delta
	match enemy.attack:
		Attack.SEEK:
			var distance := enemy.position.distance_to(player.position)
			var trigger := _attack_trigger_range(enemy)
			if trigger > 0.0 and enemy.attack_time <= 0.0 and distance <= trigger and _can_wind_up(enemy, toward_player):
				_start_windup(enemy, toward_player)
				return
			var direction := _steer_enemy(enemy, player.position)
			if enemy.group_style == "turnback" and enemy.group_slots > 0:
				if is_zero_approx(enemy.group_return_until) and distance <= BADGER_TURN_DISTANCE and not toward_player.is_zero_approx():
					enemy.group_return_until = _wave_elapsed + BADGER_RETREAT_TIME
					enemy.group_return_direction = -toward_player
				if _wave_elapsed < enemy.group_return_until:
					direction = enemy.group_return_direction
			elif enemy.group_style == "flock":
				direction = _heading_around_fissure(enemy, direction, _fissure_in_path(enemy, direction))
			elif enemy.lane_attack in ["reed_dash", "red_pounce"] and distance < 340.0:
				var flank := 0.82 if enemy.lane_attack == "reed_dash" else 0.48
				direction = (direction + direction.orthogonal() * enemy.approach_side * flank).normalized()
			elif enemy.behavior in ["throw", "elite_throw"] and distance < 210.0:
				direction = -toward_player
			if enemy.behavior == "armor":
				if enemy.shell_guard <= 0.0:
					enemy.angle = rotate_toward(enemy.angle, toward_player.angle(), delta * 2.1)
			else:
				var faces_motion := not enemy.group_style.is_empty() or not enemy.lane_attack.is_empty()
				enemy.angle = (direction if faces_motion and not direction.is_zero_approx() else toward_player).angle()
			enemy.position = _move_around_terrain(enemy.position, direction * enemy.speed * slow_factor * delta, enemy.radius)
		Attack.WINDUP:
			var duration := _windup_duration(enemy)
			enemy.attack_progress = clampf(1.0 - enemy.attack_time / duration, 0.001, 1.0)
			if enemy.attack_time <= 0.0:
				enemy.attack_progress = 0.0
				enemy.attack = Attack.STRIKE
				enemy.attack_time = _charge_duration(enemy)
				if enemy.uses_locked_lane():
					_align_locked_lane(enemy, 1.0 if enemy.uses_boss_lane() else status_speed)
					if enemy.attack_bite:
						_flood_warned_marsh_bank()
				elif enemy.attack_is_ground:
					_ground_attack(enemy)
					_start_recovery(enemy)
				elif enemy.attack_arc > 0.0:
					_sweep_enemy(enemy)
					_start_recovery(enemy)
		Attack.STRIKE:
			if enemy.uses_locked_lane():
				_advance_locked_lane(enemy, delta, 1.0 if enemy.uses_boss_lane() else status_speed)
				return
			var motion := enemy.attack_direction * _charge_speed(enemy) * slow_factor * minf(delta, enemy.attack_time + delta)
			var target := _move_around_terrain(enemy.position, motion, enemy.radius)
			var stopped := target.distance_squared_to(enemy.position + motion) > 0.001 or enemy.attack_time <= 0.0
			enemy.position = target
			if stopped:
				_start_recovery(enemy)
		Attack.RECOVER:
			if enemy.returning_around_fissure and enemy.attack_time > 0.0:
				var back := -enemy.attack_direction
				var direction := _heading_around_fissure(enemy, back, _fissure_in_path(enemy, back))
				if not direction.is_zero_approx():
					enemy.angle = direction.angle()
					enemy.position = _move_around_terrain(enemy.position, direction * enemy.speed * slow_factor * 0.72 * delta, enemy.radius)
			if enemy.attack_time <= 0.0:
				enemy.returning_around_fissure = false
				if enemy.charge_remaining > 0:
					_start_windup(enemy, toward_player, true)
				else:
					enemy.attack = Attack.SEEK
					enemy.attack_time = 0.8 if enemy.tier == "boss" else 2.0
					enemy.vulnerable = false


func _follow_ordinary_group(member: Enemy, delta: float, slow_factor: float) -> void:
	var leader := member.formation_leader
	var forward := Vector2.from_angle(leader.angle)
	var direction := Vector2.ZERO
	var distance := member.speed * slow_factor * delta
	if member.group_style == "turnback" and _wave_elapsed < leader.group_return_until:
		direction = leader.group_return_direction
	else:
		var target := leader.position - forward * (34.0 + 26.0 * member.group_slot)
		if member.group_style != "file":
			var side := -1.0 if member.group_slot == 0 else 1.0
			var spacing := 17.0 if member.group_style == "edge_pack" else 25.0
			target = leader.position - forward * (spacing - 1.0) + forward.orthogonal() * side * spacing
		direction = _steer_enemy(member, target)
		var blocked := _fissure_in_path(member, direction) if member.group_style == "flock" else Rect2()
		distance *= 1.18
		if blocked.has_area():
			direction = _heading_around_fissure(member, direction, blocked)
		else:
			distance = minf(distance, member.position.distance_to(target))
	if not direction.is_zero_approx():
		member.position = _move_around_terrain(member.position, direction * distance, member.radius)
		member.angle = direction.angle()


func _heading_around_fissure(enemy: Enemy, desired: Vector2, blocked: Rect2) -> Vector2:
	if not blocked.has_area():
		return desired
	if blocked.has_point(enemy.position):
		var at := enemy.position
		var exits: Array[Vector2] = [
			Vector2(blocked.position.x - 1.0, at.y), Vector2(blocked.end.x + 1.0, at.y),
			Vector2(at.x, blocked.position.y - 1.0), Vector2(at.x, blocked.end.y + 1.0),
		]
		var nearest := exits[0]
		for point in exits:
			if at.distance_squared_to(point) < at.distance_squared_to(nearest):
				nearest = point
		return at.direction_to(nearest)
	for angle in [PI / 3.0, -PI / 3.0, PI * 0.5, -PI * 0.5, PI]:
		var heading := desired.rotated(angle)
		if not _fissure_in_path(enemy, heading).has_area():
			return heading
	return Vector2.ZERO


func _fissure_in_path(enemy: Enemy, direction: Vector2) -> Rect2:
	var start := enemy.position
	var middle := start + direction * (FISSURE_LOOKAHEAD * 0.5)
	var end := start + direction * FISSURE_LOOKAHEAD
	for hazard in hazards:
		if hazard.kind != "fissure" or not (hazard.warning or hazard.active):
			continue
		var rect: Rect2 = hazard.rect.grow(enemy.radius + 5.0)
		if rect.has_point(start) or rect.has_point(middle) or rect.has_point(end):
			return rect
	return Rect2()


func _follow_formation(escort: Enemy, delta: float, slow_factor: float) -> bool:
	# Leaders enter the enemy list first, so both warnings use the same updated timer.
	var leader := escort.formation_leader
	if leader.hp <= 0:
		escort.formation_leader = null
		escort.attack = Attack.SEEK
		escort.attack_time = 0.6
		escort.attack_progress = 0.0
		return false
	if leader.attack == Attack.SEEK:
		var forward := Vector2.from_angle(leader.angle)
		var position := leader.position - forward * 19.0 + forward.orthogonal() * escort.formation_side * 36.0
		var motion := _steer_enemy(escort, position) * minf(escort.position.distance_to(position), escort.speed * 1.25 * slow_factor * delta)
		escort.position = _move_around_terrain(escort.position, motion, escort.radius)
		escort.angle = leader.angle
		return true
	if escort.attack == Attack.STRIKE:
		var distance := _charge_speed(leader) * slow_factor * minf(delta, escort.attack_time)
		escort.position = _move_around_terrain(escort.position, escort.attack_direction * distance, escort.radius)
	if leader.attack == Attack.RECOVER:
		escort.formation_leader = null
		escort.attack_progress = 0.0
		_start_recovery(escort)
		return true
	escort.attack = leader.attack
	escort.attack_direction = leader.attack_direction
	escort.attack_progress = leader.attack_progress
	escort.attack_time = leader.attack_time
	escort.attack_range = leader.attack_range
	escort.angle = leader.angle
	return true


func _attack_trigger_range(enemy: Enemy) -> float:
	if enemy.tier == "boss":
		return 570.0 if enemy.boss_pattern in ["stones", "eruption"] else 410.0
	if enemy.lane_attack == "reed_dash":
		return 160.0
	if enemy.lane_attack == "red_pounce":
		return 237.0
	if enemy.behavior in ["throw", "elite_throw"]:
		return 460.0
	if enemy.behavior in ["leap", "elite_leap"]:
		return 290.0
	if enemy.behavior in ["dash", "elite_dash"]:
		return 210.0
	if enemy.rear_swipe:
		return 95.0
	if enemy.tier == "elite" and enemy.behavior == "armor":
		return 125.0
	return 0.0


func _can_wind_up(enemy: Enemy, toward_player: Vector2) -> bool:
	if enemy.rear_swipe and -Vector2.from_angle(enemy.angle).dot(toward_player) < cos(REAR_SWIPE_ARC * 0.5):
		return false
	return region_index != 0 or not _blocking_terrain(enemy.position, player.position).has_area()


func _windup_duration(enemy: Enemy) -> float:
	if enemy.warns_with_fissures():
		return ASHBACK_FISSURE_WARNING + ASHBACK_FISSURE_ACTIVE + maxi(0, hazards.size() - 1) * ASHBACK_FISSURE_STAGGER
	if enemy.attack_chained and enemy.elite_follow_up == "short_leap":
		return SHORT_LEAP_WARNING
	return 0.84 if enemy.tier == "boss" else 0.61 if enemy.attack_is_ground or enemy.lane_attack in ["mud_lunge", "red_pounce"] else 0.55


func _charge_duration(enemy: Enemy) -> float:
	return 0.72 if enemy.tier == "boss" else 0.32


func _charge_speed(enemy: Enemy) -> float:
	return 560.0 if enemy.tier == "boss" else enemy.base_speed * 3.5


func _start_windup(enemy: Enemy, direction: Vector2, chained: bool = false) -> void:
	var previous_landing := enemy.attack_target
	enemy.attack_hit = false
	enemy.attack_chained = chained
	enemy.attack = Attack.WINDUP
	enemy.vulnerable = false
	enemy.attack_progress = 0.001
	enemy.attack_direction = direction if not direction.is_zero_approx() else Vector2.from_angle(enemy.angle)
	if enemy.rear_swipe:
		enemy.attack_direction = -Vector2.from_angle(enemy.angle)
	else:
		enemy.angle = enemy.attack_direction.angle()
	enemy.attack_arc = 0.0
	enemy.attack_is_ground = false
	enemy.attack_lands = false
	enemy.attack_bite = false
	enemy.attack_range = _charge_speed(enemy) * _charge_duration(enemy)
	enemy.attack_target = player.position
	if chained:
		enemy.charge_remaining -= 1
	else:
		enemy.attack_count += 1
		enemy.charge_remaining = 1 if enemy.behavior in ["elite_dash", "elite_throw", "elite_leap"] else 0
	if enemy.tier == "boss":
		_plan_boss_attack(enemy, chained)
		if enemy.uses_boss_lane() and not enemy.attack_bite:
			enemy.attack_target = _locked_lane_end(enemy, enemy.attack_direction, enemy.attack_range)
			_align_locked_lane(enemy)
	elif not enemy.lane_attack.is_empty():
		_plan_ordinary_lane(enemy)
	elif enemy.rear_swipe:
		enemy.attack_arc = REAR_SWIPE_ARC
		enemy.attack_range = 103.0
	elif enemy.landing_swipe and chained:
		enemy.angle += PI
		enemy.attack_arc = PI * 0.86
		enemy.attack_range = 115.0
	elif enemy.behavior in ["throw", "elite_throw", "leap", "elite_leap"]:
		enemy.attack_is_ground = true
		enemy.attack_lands = enemy.behavior in ["leap", "elite_leap"]
		enemy.attack_range = 56.0 if enemy.tier == "elite" else 43.0
		if not enemy.elite_follow_up.is_empty():
			_plan_elite_landing(enemy, previous_landing)
		if enemy.attack_lands:
			_lock_leap_landing(enemy)
	elif enemy.tier == "elite" and enemy.behavior == "armor":
		enemy.attack_arc = PI * 0.72
		enemy.attack_range = 108.0
	enemy.attack_time = _windup_duration(enemy)
	if enemy.tier == "boss":
		cue_played.emit(&"boss_warning")
	elif enemy.tier == "elite":
		cue_played.emit(&"elite_warning")
	elif enemy.attack_is_ground or player.position.distance_squared_to(enemy.position) <= NEARBY_CUE_RANGE * NEARBY_CUE_RANGE:
		cue_played.emit(&"beast_warning")


func _plan_elite_landing(enemy: Enemy, previous_landing: Vector2) -> void:
	if not enemy.attack_chained:
		if enemy.elite_follow_up in ["retarget_throw", "adjacent_throw"]:
			enemy.follow_up_target = _adjacent_landing_site(enemy)
		return
	match enemy.elite_follow_up:
		"adjacent_throw":
			enemy.attack_target = enemy.follow_up_target
		"retarget_throw":
			var separation := enemy.attack_range * 1.5
			if previous_landing.distance_squared_to(player.position) < separation * separation:
				enemy.attack_target = enemy.follow_up_target
		"short_leap":
			enemy.attack_range = SHORT_LEAP_RADIUS
			return
	_aim_at_landing(enemy)


func _lock_leap_landing(enemy: Enemy) -> void:
	var motion := enemy.attack_target - enemy.position
	if enemy.attack_chained and enemy.elite_follow_up == "short_leap":
		motion = motion.limit_length(SHORT_LEAP_REACH)
	var margin := Vector2.ONE * maxf(EDGE, enemy.radius)
	var landing := _move_around_terrain(enemy.position, motion, enemy.radius).clamp(margin, size - margin)
	# Resizing can leave even the scaled fallback position inside obstacle padding.
	enemy.attack_target = _nearest_open_landing(landing, enemy.radius, margin) if _inside_solid_terrain(landing, enemy.radius) else landing
	_aim_at_landing(enemy)


func _nearest_open_landing(landing: Vector2, radius: float, margin: Vector2) -> Vector2:
	var xs := [landing.x, margin.x, size.x - margin.x]
	var ys := [landing.y, margin.y, size.y - margin.y]
	for hazard in hazards:
		if hazard.active and hazard.kind in SOLID_TERRAIN:
			var bounds: Rect2 = hazard.rect.grow(radius + 0.1)
			xs.append_array([bounds.position.x, bounds.end.x])
			ys.append_array([bounds.position.y, bounds.end.y])
	var closest := landing
	var distance := INF
	for x in xs:
		for y in ys:
			var candidate := Vector2(x, y).clamp(margin, size - margin)
			var gap := candidate.distance_squared_to(landing)
			if gap < distance and not _inside_solid_terrain(candidate, radius):
				closest = candidate
				distance = gap
	return closest


func _aim_at_landing(enemy: Enemy) -> void:
	var aim := enemy.position.direction_to(enemy.attack_target)
	if not aim.is_zero_approx():
		enemy.attack_direction = aim
		enemy.angle = aim.angle()


func _plan_boss_attack(enemy: Enemy, chained: bool) -> void:
	var second_phase := enemy.hp * 2 < enemy.max_hp
	match enemy.boss_pattern:
		"stones":
			if enemy.attack_count % 3 == 0 and not chained:
				enemy.attack_arc = PI
				enemy.attack_range = 122.0
			else:
				enemy.attack_is_ground = true
				enemy.attack_range = 90.0 if second_phase else 68.0
				if chained:
					enemy.attack_target = enemy.follow_up_target
					var aim := enemy.position.direction_to(enemy.attack_target)
					if not aim.is_zero_approx():
						enemy.attack_direction = aim
						enemy.angle = aim.angle()
				elif second_phase:
					enemy.follow_up_target = _adjacent_landing_site(enemy)
		"bite":
			if enemy.attack_count % 3 == 0 and not chained:
				enemy.angle += PI
				enemy.attack_arc = PI * 1.14
				enemy.attack_range = 164.0
			else:
				_plan_greatjaw_bite(enemy)
				if second_phase and not chained:
					_warn_greatjaw_flood()
		"eruption":
			if not chained and (second_phase or enemy.attack_count % 2 == 1):
				enemy.attack_is_ground = true
				enemy.attack_range = 0.0
				enemy.charge_remaining = 1 if second_phase else 0
				for index in range(hazards.size()):
					hazards[index].eruption_at = _wave_elapsed + index * ASHBACK_FISSURE_STAGGER
			return
		_:
			if enemy.attack_count % 3 == 0 and not chained:
				enemy.attack_arc = PI * 0.72
				enemy.attack_range = 170.0
	if second_phase and not chained and enemy.attack_arc == 0.0:
		enemy.charge_remaining = 1


func _adjacent_landing_site(enemy: Enemy) -> Vector2:
	var across := enemy.attack_direction.orthogonal() * (enemy.attack_range * 1.5)
	if enemy.attack_count % 2 == 0:
		across = -across
	var center := enemy.attack_target
	var follow_up := _limit_player(center + across)
	if center.distance_squared_to(follow_up) <= enemy.attack_range * enemy.attack_range:
		follow_up = _limit_player(center - across)
	return follow_up


func _plan_greatjaw_bite(enemy: Enemy) -> void:
	enemy.attack_bite = true
	var reach := clampf(enemy.position.distance_to(player.position) + 62.0, 168.0, GREATJAW_BITE_MAX_REACH)
	enemy.attack_target = _locked_lane_end(enemy, enemy.attack_direction, reach)
	for hazard in hazards:
		if hazard.kind != "mud" or not hazard.active:
			continue
		var bank: Rect2 = hazard.rect
		if bank.has_point(enemy.position):
			break
		var shallow_interior := bank.grow(-minf(6.0, minf(bank.size.x, bank.size.y) * 0.2))
		var shallows := player.position.clamp(shallow_interior.position, shallow_interior.end)
		var direction := enemy.position.direction_to(shallows)
		if direction.dot(enemy.attack_direction) < cos(PI / 12.0):
			continue
		var end := _locked_lane_end(enemy, direction, reach)
		if enemy.position.distance_squared_to(end) < enemy.position.distance_squared_to(shallows):
			continue
		var closest := Geometry2D.get_closest_point_to_segment(player.position, enemy.position, end)
		if player.position.distance_to(closest) <= GREATJAW_BITE_HALF_WIDTH - 8.0:
			enemy.attack_target = end
			break
	_align_locked_lane(enemy)


func _plan_ordinary_lane(enemy: Enemy) -> void:
	var direction := enemy.attack_direction
	var reach := enemy.attack_range
	var distance := enemy.position.distance_to(player.position)
	match enemy.lane_attack:
		"mud_lunge":
			reach = clampf(distance + 15.0, 110.0, 282.0)
		"red_pounce":
			var across := minf(distance * 0.25, enemy.lane_half_width() * 0.7) * enemy.approach_side
			var landing := player.position + direction.orthogonal() * across
			if not landing.is_equal_approx(enemy.position):
				direction = enemy.position.direction_to(landing)
			reach = clampf(enemy.position.distance_to(landing) + 23.0, 100.0, 259.0)
	enemy.attack_target = _locked_lane_end(enemy, direction, reach)
	_align_locked_lane(enemy)


func _locked_lane_end(enemy: Enemy, direction: Vector2, reach: float) -> Vector2:
	var margin := (Vector2.ONE * maxf(EDGE, enemy.radius)).min(size * 0.5)
	var edge := Vector2(size.x - margin.x if direction.x > 0.0 else margin.x, size.y - margin.y if direction.y > 0.0 else margin.y)
	if not is_zero_approx(direction.x):
		reach = minf(reach, (edge.x - enemy.position.x) / direction.x)
	if not is_zero_approx(direction.y):
		reach = minf(reach, (edge.y - enemy.position.y) / direction.y)
	var origin := enemy.position
	var destination := origin + direction * maxf(0.0, reach)
	for hazard in hazards:
		if not hazard.active or hazard.kind not in SOLID_TERRAIN:
			continue
		var bounds: Rect2 = hazard.rect.grow(enemy.radius)
		var corners := [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]
		for index in range(corners.size()):
			var contact = Geometry2D.segment_intersects_segment(origin, destination, corners[index], corners[(index + 1) % corners.size()])
			if contact != null:
				reach = minf(reach, origin.distance_to(contact) - 0.1)
	return origin + direction * maxf(0.0, reach)


func _align_locked_lane(enemy: Enemy, speed_factor: float = 1.0) -> void:
	var remaining := enemy.attack_target - enemy.position
	enemy.attack_range = remaining.length()
	if not remaining.is_zero_approx():
		enemy.attack_direction = remaining.normalized()
		enemy.angle = enemy.attack_direction.angle()
	if enemy.attack == Attack.STRIKE:
		enemy.attack_time = enemy.attack_range / (_locked_lane_speed(enemy) * speed_factor)


func _locked_lane_speed(enemy: Enemy) -> float:
	if enemy.attack_bite:
		return GREATJAW_BITE_SPEED
	match enemy.lane_attack:
		"mud_lunge": return 455.0
		"red_pounce": return 528.0
	return _charge_speed(enemy)


func _advance_locked_lane(enemy: Enemy, delta: float, speed_factor: float) -> void:
	var previous := enemy.position
	enemy.position = previous.move_toward(enemy.attack_target, _locked_lane_speed(enemy) * speed_factor * delta)
	if not enemy.attack_hit:
		var closest := previous if previous == enemy.position else Geometry2D.get_closest_point_to_segment(player.position, previous, enemy.position)
		var half_width := enemy.lane_half_width()
		if player.position.distance_squared_to(closest) <= half_width * half_width \
			and not _blocking_terrain(closest, player.position).has_area():
			_damage_player(enemy, enemy.attack_direction, enemy.lane_attack == "reed_dash")
	_align_locked_lane(enemy, speed_factor)
	if is_zero_approx(enemy.attack_range):
		_start_recovery(enemy)


func _warn_greatjaw_flood() -> void:
	var banks: Array[Dictionary] = []
	var active := -1
	for hazard in hazards:
		if hazard.kind != "mud":
			continue
		if hazard.active:
			active = banks.size()
		banks.append(hazard)
	if banks.size() > 1:
		banks[(active + 1) % banks.size()].warning = true


func _flood_warned_marsh_bank() -> void:
	for hazard in hazards:
		if hazard.kind == "mud" and hazard.warning:
			for bank in hazards:
				if bank.kind == "mud":
					bank.active = bank.warning
					bank.warning = false
			return


func _ground_attack(enemy: Enemy) -> void:
	if enemy.warns_with_fissures():
		return
	enemy_area_struck.emit(enemy.attack_target, enemy.attack_direction.angle(), enemy.attack_range, 0.0, enemy.attack_lands)
	if enemy.attack_target.distance_squared_to(player.position) <= NEARBY_CUE_RANGE * NEARBY_CUE_RANGE:
		cue_played.emit(&"enemy_leap" if enemy.attack_lands else &"enemy_drop")
	if enemy.attack_target.distance_squared_to(player.position) <= enemy.attack_range * enemy.attack_range:
		if enemy.elite_follow_up == "short_leap":
			enemy.charge_remaining = 0
		_damage_player(enemy, enemy.attack_target.direction_to(player.position), false)
	if enemy.attack_lands:
		enemy.position = enemy.attack_target


func _sweep_enemy(enemy: Enemy) -> void:
	enemy_area_struck.emit(enemy.position, enemy.attack_direction.angle(), enemy.attack_range, enemy.attack_arc, false)
	if player.position.distance_squared_to(enemy.position) <= NEARBY_CUE_RANGE * NEARBY_CUE_RANGE:
		cue_played.emit(&"enemy_sweep")
	var relative := player.position - enemy.position
	if relative.length_squared() <= enemy.attack_range * enemy.attack_range \
		and (relative.is_zero_approx() or relative.normalized().dot(enemy.attack_direction) >= cos(enemy.attack_arc * 0.5)) \
		and not _blocking_terrain(enemy.position, player.position).has_area():
		_damage_player(enemy, enemy.attack_direction, false)


func _start_recovery(enemy: Enemy) -> void:
	if enemy.tier == "elite" and not enemy.attack_hit:
		_gear.on_dodge(_wave_elapsed)
	if enemy.fissure_return:
		enemy.returning_around_fissure = _fissure_in_path(enemy, -enemy.attack_direction).has_area()
	enemy.attack = Attack.RECOVER
	enemy.vulnerable = enemy.tier == "boss" and enemy.charge_remaining == 0
	var open_time := BOAR_CHAIN_OPEN_TIME if enemy.boss_pattern == "charge" and enemy.attack_chained else BOSS_OPEN_TIME
	enemy.attack_time = 0.32 if enemy.charge_remaining > 0 else (open_time if enemy.vulnerable else 0.72)


func _damage_player(enemy: Enemy, direction: Vector2, contact: bool = true) -> void:
	if player.invincible <= 0.0:
		enemy.attack_hit = true
	_injure(enemy.damage + difficulty_index * 2, direction, enemy.kind, contact)


func _injure(damage: int, direction: Vector2, kind: int, contact: bool = true) -> void:
	if player.invincible > 0.0 or phase != Phase.PLAY:
		return
	var incoming_damage := damage
	var body_contact := contact and kind >= 0
	if _heal_guard_available and body_contact:
		damage = roundi(float(damage) * 0.65)
		_heal_guard_available = false
	var armor := player.armor + _gear.on_hurt(_wave_elapsed, kind == -1, body_contact, player.hp * 3 <= player.max_hp, incoming_damage)
	if _cleave_guard_left > 0.0:
		armor += 4
	var lost := mini(player.hp, maxi(1, damage - armor))
	player.hp -= lost
	damage_taken[kind] = damage_taken.get(kind, 0) + lost
	player.invincible = 0.72
	player.stagger_left = HUNTER_STAGGER_TIME * maxf(0.0, 1.0 - _gear.amount("flinch_time"))
	var before := player.position
	player.position = _move_around_terrain(before, direction * 22.0, HUNTER_CONTACT_RADIUS)
	var moved := player.position - before
	hunter_hurt.emit(moved.normalized() if not moved.is_zero_approx() else direction.normalized(), lost)
	impact.emit(player.position, -1, true)
	cue_played.emit(&"damage")
	if player.hp == 0:
		_finish(Phase.LOST, &"lose")


func _record_survived_heal() -> void:
	if _healed_since_wave:
		metrics.heals_survived += 1
	_healed_since_wave = false


func _credit_weapon(slot: int, damage: int, defeated: bool) -> void:
	if damage <= 0 or not _equipped(slot):
		return
	_wave_weapon_damage[slot] += damage
	_wave_weapon_kills[slot] += int(defeated)


func _credit_weapon_slow(enemy: Enemy, slot: int) -> void:
	if not _equipped(slot):
		return
	var mask := 1 << slot
	if (enemy.slow_report_slots & mask) == 0:
		enemy.slow_report_slots |= mask
		_wave_weapon_slowed[slot] += 1


func _seal_weapon_wave() -> void:
	_last_weapon_wave.clear()
	if has_weapon_output_gaps(_trial, wave):
		_trial["weapon_output_has_gaps"] = true
	if not _trial.has("weapon_output_start_wave"):
		_trial["weapon_output_start_wave"] = wave + 1
	_trial["weapon_output_through_wave"] = wave + 1
	var totals: Dictionary = _trial.get("weapon_output", {})
	for slot in range(SLOT_COUNT):
		var id := weapons[slot]
		if id.is_empty():
			continue
		var damage := _wave_weapon_damage[slot]
		var defeated := _wave_weapon_kills[slot]
		_last_weapon_wave.append({
			"slot": slot, "id": id, "level": weapon_levels[slot], "damage": damage, "kills": defeated,
			"slowed": _wave_weapon_slowed[slot],
		})
		if damage > 0:
			var prior: Dictionary = totals.get(id, {"damage": 0, "kills": 0})
			totals[id] = {"damage": int(prior.damage) + damage, "kills": int(prior.kills) + defeated}
	if not totals.is_empty():
		_trial["weapon_output"] = totals
	_wave_weapon_damage.fill(0)
	_wave_weapon_kills.fill(0)
	_wave_weapon_slowed.fill(0)


func last_weapon_wave() -> Array[Dictionary]:
	return _last_weapon_wave.duplicate(true)


func weapon_output() -> Dictionary:
	return _trial.get("weapon_output", {}).duplicate(true)


func weapon_output_start_wave() -> int:
	return int(_trial.get("weapon_output_start_wave", 1))


static func has_weapon_output_gaps(stats: Dictionary, completed_waves: int) -> bool:
	return bool(stats.get("weapon_output_has_gaps", false)) or int(stats.get("weapon_output_through_wave", completed_waves)) < completed_waves


func _finish(outcome: Phase, cue: StringName) -> void:
	if phase in [Phase.PLAY, Phase.COLLECT]:
		_seal_weapon_wave()
	_checkpoint.clear()
	_pending_strikes.clear()
	phase = outcome
	phase_changed.emit()
	checkpoint_changed.emit()
	cue_played.emit(cue)


func _write_checkpoint() -> void:
	_checkpoint = {
		"version": CHECKPOINT_VERSION,
		"phase": int(phase),
		"wave": wave,
		"selected_hunter": selected_hunter,
		"region_index": region_index,
		"difficulty_index": difficulty_index,
		"run_id": run_id,
		"metrics": metrics.duplicate(true),
		"damage_taken": damage_taken.duplicate(),
		"trial": trial_summary(),
		"last_weapon_wave": last_weapon_wave(),
		"healed_since_wave": _healed_since_wave,
		"hp": player.hp,
		"kills": kills,
		"materials": materials,
		"wave_pickup_materials": wave_pickup_materials,
		"camp_supply_materials": camp_supply_materials,
		"camp_economy": {
			"spent": _camp_materials_spent,
			"ember_bank": ember_bank,
			"ember_payout": camp_ember_payout,
			"route_reward": camp_route_reward,
		},
		"mud_ward_prepared": mud_ward_prepared,
		"weapons": weapons.duplicate(),
		"equipment": {
			"levels": weapon_levels.duplicate(),
			"refresh_used": _refresh_used,
			"discount_used": _discount_used,
			"camp_spent": _camp_materials_spent > 0,
			"refunded_families": _camp_weapon_families(),
		},
		"owned_items": owned_items.duplicate(),
		"resource_costs": _resource_costs.duplicate(true),
		"offers": offers.duplicate(true),
		"heal_available": heal_available,
		"route_chosen_after": _route_chosen_after,
		"chosen_route": _chosen_route,
		"rng_state": rng.state,
	}
	checkpoint_changed.emit()


func snapshot() -> Dictionary:
	var data := _checkpoint.duplicate(true)
	# Camp time can pass without changing any of the saved shopping decisions.
	if phase == Phase.CAMP and not data.is_empty():
		data["trial"] = trial_summary()
		data["wave_pickup_materials"] = wave_pickup_materials
		data["camp_supply_materials"] = camp_supply_materials
	return data


func restore(data: Dictionary) -> bool:
	data = _upgrade_snapshot(data)
	if not _valid_snapshot_v2(data):
		return false
	_checkpoint = data.duplicate(true)
	_clear_field()
	player = Player.new()
	selected_hunter = data.selected_hunter
	region_index = data.region_index
	difficulty_index = data.difficulty_index
	run_id = data.run_id
	metrics = data.metrics.duplicate(true)
	damage_taken.assign(data.get("damage_taken", {}))
	var saved_trial: Dictionary = data.get("trial", _new_trial_summary(false))
	_trial = saved_trial.duplicate(true)
	if _trial.has("weapon_output_start_wave") and not _trial.has("weapon_output_through_wave") and not data.has("last_weapon_wave"):
		# Older builds preserve aggregate trial data but can omit the latest wave report.
		_trial["weapon_output_has_gaps"] = true
	_last_weapon_wave.assign(data.get("last_weapon_wave", []).duplicate(true))
	_wave_weapon_damage.fill(0)
	_wave_weapon_kills.fill(0)
	_wave_weapon_slowed.fill(0)
	_healed_since_wave = data.healed_since_wave
	wave = data.wave
	kills = data.kills
	materials = data.materials
	var unknown := -1 if data.phase == Phase.CAMP else 0
	wave_pickup_materials = data.get("wave_pickup_materials", unknown)
	camp_supply_materials = data.get("camp_supply_materials", unknown)
	var economy: Dictionary = data.get("camp_economy", {})
	# Older saves tracked whether the player spent anything, without recording the amount.
	_camp_materials_spent = economy.get("spent", (CAMP_SUPPLY + 1) if data.equipment.camp_spent else 0)
	ember_bank = economy.get("ember_bank", 0)
	camp_ember_payout = economy.get("ember_payout", 0)
	camp_route_reward = economy.get("route_reward", 0)
	mud_ward_prepared = data.get("mud_ward_prepared", false)
	_mud_ward_active = false
	weapons.assign(data.weapons)
	weapon_levels.assign(data.equipment.levels)
	_refresh_used = data.equipment.refresh_used
	_discount_used = data.equipment.discount_used
	owned_items.assign(data.owned_items)
	_resource_costs.assign(data.get("resource_costs", {}).duplicate(true))
	offers.assign(data.offers.duplicate(true))
	heal_available = data.heal_available
	_route_chosen_after = data.route_chosen_after
	_chosen_route = data.chosen_route
	rng.state = data.rng_state
	_rebuild_stats()
	player.hp = data.hp
	if data.phase == Phase.PLAY:
		_begin_wave(false, false)
	else:
		seconds_left = 0.0
		route_options.clear()
		if offers.is_empty():
			route_options.assign(_routes()[wave + 1])
		_set_phase(Phase.CAMP)
	return true


static func is_valid_snapshot(data: Dictionary) -> bool:
	return _valid_snapshot_v2(_upgrade_snapshot(data))


static func _upgrade_snapshot(data: Dictionary) -> Dictionary:
	if typeof(data.get("version")) != TYPE_INT or data.version != 1:
		return data
	var upgraded := data.duplicate(true)
	upgraded.version = CHECKPOINT_VERSION
	upgraded.region_index = 0
	upgraded.difficulty_index = 0
	upgraded.run_id = ("legacy:%s:%s" % [data.get("rng_state", 0), data.get("selected_hunter", 0)]).sha256_text()
	upgraded.metrics = _new_metrics()
	upgraded.healed_since_wave = false
	var old_weapons: Variant = data.get("weapons")
	if old_weapons is Array:
		upgraded.equipment = {
			"levels": old_weapons.map(func(id: Variant): return 0 if id == "" else 1),
			"refresh_used": false,
			"discount_used": false,
			"camp_spent": false,
			"refunded_families": [],
		}
	return upgraded


static func _valid_hunt_indices(hunt_region: int, hunt_difficulty: int) -> bool:
	return hunt_region >= 0 and hunt_region < Catalog.REGIONS.size() and hunt_difficulty >= 0 and hunt_difficulty < DIFFICULTY_COUNT


static func _valid_snapshot_v2(data: Dictionary) -> bool:
	for field in ["version", "phase", "wave", "selected_hunter", "region_index", "difficulty_index", "hp", "kills", "materials", "route_chosen_after", "chosen_route", "rng_state"]:
		if typeof(data.get(field)) != TYPE_INT:
			return false
	if data.version != CHECKPOINT_VERSION or data.phase not in [Phase.PLAY, Phase.CAMP]:
		return false
	if not _valid_hunt_indices(data.region_index, data.difficulty_index):
		return false
	var hunt: Dictionary = Catalog.REGIONS[data.region_index]
	var routes: Dictionary = hunt.routes
	if data.wave < 0 or data.wave >= hunt.waves.size() or data.selected_hunter < 0 or data.selected_hunter >= Catalog.HUNTERS.size():
		return false
	if (data.phase == Phase.CAMP and data.wave >= hunt.waves.size() - 1) or data.kills < 0 or data.kills > 1000000 or data.materials < 0 or data.materials > 1000000:
		return false
	if typeof(data.get("run_id")) != TYPE_STRING or data.run_id.is_empty() or data.run_id.length() > 128 or typeof(data.get("healed_since_wave")) != TYPE_BOOL or not _valid_metrics(data.get("metrics"), int(hunt.boss)):
		return false
	if not _valid_damage_taken(data.get("damage_taken", {})):
		return false
	if not _valid_trial_checkpoint(data, routes) or not _valid_last_weapon_wave(data.get("last_weapon_wave", [])):
		return false
	if not data.get("mud_ward_prepared", false) is bool:
		return false
	if typeof(data.get("heal_available")) != TYPE_BOOL or typeof(data.get("weapons")) != TYPE_ARRAY or typeof(data.get("owned_items")) != TYPE_ARRAY or typeof(data.get("offers")) != TYPE_ARRAY:
		return false
	if data.weapons.size() != SLOT_COUNT or data.weapons.count("") == SLOT_COUNT or data.owned_items.size() > 60:
		return false
	for id in data.weapons:
		if typeof(id) != TYPE_STRING or (not id.is_empty() and not Catalog.WEAPONS.has(id)):
			return false
	if not _valid_equipment(data.get("equipment"), data.weapons):
		return false
	if not _valid_camp_economy(data, routes):
		return false
	var max_hp := int(Catalog.HUNTERS[data.selected_hunter].hp)
	for id in data.owned_items:
		if typeof(id) != TYPE_STRING:
			return false
		var item := Catalog.item_data(id)
		if item.is_empty() or item.stat == "mud_ward":
			return false
		if item.stat == "max_hp":
			max_hp += int(item.value)
	if not _valid_resource_costs(data.get("resource_costs", {}), data.owned_items):
		return false
	if data.hp <= 0 or data.hp > max_hp or not _valid_saved_route(data, routes):
		return false
	if data.phase == Phase.PLAY:
		return data.offers.is_empty() and not data.heal_available
	if data.offers.is_empty():
		return routes.has(data.wave + 1) and data.route_chosen_after == 0 and data.heal_available and not data.get("mud_ward_prepared", false)
	if data.offers.size() != OFFER_COUNT:
		return false
	var seen := {}
	var prepared := false
	for offer in data.offers:
		if not _valid_saved_offer(offer) or seen.has(offer.id):
			return false
		seen[offer.id] = true
		var resold: bool = offer.get("resold", false)
		if resold and (not data.has("resource_costs") or offer.id in data.owned_items):
			return false
		if offer.purchased and offer.kind == "item":
			if not resold and not is_consumable_item(offer.id) and offer.id not in data.owned_items:
				return false
			if Catalog.item_data(offer.id).stat == "mud_ward":
				prepared = true
	if prepared != bool(data.get("mud_ward_prepared", false)):
		return false
	return not routes.has(data.wave + 1) or data.route_chosen_after == data.wave + 1


static func _valid_resource_costs(state: Variant, items: Array) -> bool:
	if not state is Dictionary or state.size() > items.size():
		return false
	for id in state:
		if not id is String or not is_resalable_resource(id):
			return false
		var costs: Variant = state[id]
		if not costs is Array or costs.is_empty() or costs.size() > items.count(id):
			return false
		for cost in costs:
			if not cost is int or cost < 1 or cost > MAX_OFFER_PRICE:
				return false
	return true


static func _valid_equipment(state: Variant, ids: Array) -> bool:
	if not state is Dictionary:
		return false
	var levels: Variant = state.get("levels")
	var families: Variant = state.get("refunded_families")
	if not levels is Array or levels.size() != ids.size() or not families is Array or families.size() > 6:
		return false
	for index in range(ids.size()):
		var level: Variant = levels[index]
		if not level is int or level < 0 or level > 3 or (level == 0) != ids[index].is_empty():
			return false
	var seen := {}
	for family in families:
		if not family is String or family not in ["sling", "axe", "spear", "dart", "bramble", "hammer"] or seen.has(family):
			return false
		seen[family] = true
	for field in ["refresh_used", "discount_used", "camp_spent"]:
		if not state.get(field) is bool:
			return false
	return true


static func _valid_camp_economy(data: Dictionary, routes: Dictionary) -> bool:
	var economy: Variant = data.get("camp_economy", {})
	if not economy is Dictionary:
		return false
	if not data.has("camp_economy"):
		return true
	var limits := {"spent": 1000000, "ember_bank": EMBER_BANK_LIMIT, "ember_payout": EMBER_BANK_LIMIT, "route_reward": 3}
	for field in limits:
		var amount: Variant = economy.get(field)
		if not amount is int or amount < 0 or amount > limits[field]:
			return false
	if data.phase == Phase.PLAY:
		return economy.ember_payout == 0 and economy.route_reward == 0
	var supply := int(data.get("camp_supply_materials", -1))
	return (economy.ember_payout == 0 or routes.has(data.wave + 1)) and economy.ember_payout + economy.route_reward <= maxi(0, supply)


static func _valid_damage_taken(state: Variant) -> bool:
	if not state is Dictionary or state.size() > Catalog.enemy_count() + 1:
		return false
	for kind in state:
		var amount: Variant = state[kind]
		if not kind is int or kind < -1 or kind >= Catalog.enemy_count() or not amount is int or amount < 1 or amount > 1000000:
			return false
	return true


static func _valid_trial_checkpoint(data: Dictionary, routes: Dictionary) -> bool:
	var minimum := -1 if data.phase == Phase.CAMP else 0
	for field in ["wave_pickup_materials", "camp_supply_materials"]:
		var amount: Variant = data.get(field, minimum)
		if not amount is int or amount < minimum or amount > 1000000:
			return false
	if not data.has("trial"):
		return true
	var completed_waves := int(data.wave) + (1 if data.phase == Phase.CAMP else 0)
	return valid_trial_summary(data.trial, routes, completed_waves)


static func valid_trial_summary(value: Variant, routes: Dictionary, completed_waves: int, includes_final_wave := false) -> bool:
	if not value is Dictionary or not value.get("complete_clock") is bool or not _valid_weapon_output(value.get("weapon_output", {})):
		return false
	var first_wave: Variant = value.get("weapon_output_start_wave", 1)
	if not first_wave is int or first_wave < 1 or first_wave > completed_waves + 1:
		return false
	if value.has("weapon_output_through_wave"):
		var through: Variant = value.weapon_output_through_wave
		if not through is int or through < first_wave or through > completed_waves + int(includes_final_wave):
			return false
	if not value.get("weapon_output_has_gaps", false) is bool:
		return false
	for field in ["battle_seconds", "shop_seconds", "route_seconds"]:
		var seconds: Variant = value.get(field)
		if not seconds is float and not seconds is int:
			return false
		if not is_finite(float(seconds)) or seconds < 0.0 or seconds > TRIAL_SECONDS_LIMIT:
			return false
	var visits: Variant = value.get("stock_visits")
	var unaffordable: Variant = value.get("unaffordable_stocks")
	var affordable: Variant = value.get("affordable_offers")
	if not visits is int or visits < 0 or visits > completed_waves:
		return false
	if not unaffordable is int or unaffordable < 0 or unaffordable > visits:
		return false
	if not affordable is int or affordable < 0 or affordable > OFFER_COUNT * visits:
		return false
	var selection: Variant = value.get("routes")
	if not selection is Array or selection.size() > routes.size():
		return false
	var route_markers := {}
	for marker in routes:
		for option in routes[marker]:
			route_markers[String(option.id)] = marker
	var previous_marker := 0
	for id in selection:
		if not id is String:
			return false
		var marker := int(route_markers.get(id, 0))
		if marker <= previous_marker or marker > completed_waves:
			return false
		previous_marker = marker
	return true


static func _valid_output_row(row: Variant) -> bool:
	if not row is Dictionary:
		return false
	var damage: Variant = row.get("damage")
	var defeated: Variant = row.get("kills")
	return damage is int and damage >= 0 and damage <= 1000000000 and defeated is int and defeated >= 0 and defeated <= damage


static func _valid_weapon_output(value: Variant) -> bool:
	if not value is Dictionary or value.size() > Catalog.WEAPONS.size():
		return false
	for id in value:
		if not id is String or not Catalog.WEAPONS.has(id) or not _valid_output_row(value[id]):
			return false
	return true


static func _valid_last_weapon_wave(value: Variant) -> bool:
	if not value is Array or value.size() > SLOT_COUNT:
		return false
	var used := {}
	for entry in value:
		if not _valid_output_row(entry):
			return false
		var id: Variant = entry.get("id")
		var slot: Variant = entry.get("slot")
		var level: Variant = entry.get("level")
		if not id is String or not Catalog.WEAPONS.has(id) or not slot is int or slot < 0 or slot >= SLOT_COUNT or used.has(slot):
			return false
		if not level is int or level < 1 or level > 3:
			return false
		var slowed: Variant = entry.get("slowed", 0)
		if not slowed is int or slowed < 0 or slowed > entry.damage:
			return false
		used[slot] = true
	return true


static func _valid_metrics(data: Variant, boss_kind: int) -> bool:
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("elite_kinds")) != TYPE_ARRAY or data.elite_kinds.size() > 2:
		return false
	for field in ["sweep_kills", "heals_survived", "fissures_avoided"]:
		if typeof(data.get(field)) != TYPE_INT or data[field] < 0 or data[field] > 1000000:
			return false
	var seen := {}
	for kind in data.elite_kinds:
		if typeof(kind) != TYPE_INT or kind < boss_kind - 2 or kind >= boss_kind or seen.has(kind):
			return false
		seen[kind] = true
	return true


static func _valid_saved_route(data: Dictionary, routes: Dictionary) -> bool:
	var upcoming: int = data.wave + (1 if data.phase == Phase.CAMP else 0)
	var expected := 0
	for marker in routes:
		if upcoming >= int(marker) and upcoming < int(marker) + 2:
			expected = int(marker)
			break
	if data.phase == Phase.CAMP and upcoming == expected and data.offers.is_empty():
		expected = 0
	return data.route_chosen_after == expected and (data.chosen_route == -1 if expected == 0 else data.chosen_route >= 0 and data.chosen_route < routes[expected].size())


static func _valid_saved_offer(offer: Variant) -> bool:
	if typeof(offer) != TYPE_DICTIONARY:
		return false
	if typeof(offer.get("id")) != TYPE_STRING or typeof(offer.get("kind")) != TYPE_STRING or typeof(offer.get("price")) != TYPE_INT or typeof(offer.get("purchased")) != TYPE_BOOL:
		return false
	if offer.price <= 0 or offer.price > MAX_OFFER_PRICE:
		return false
	var resold: Variant = offer.get("resold", false)
	if not resold is bool or (resold and (not offer.purchased or offer.kind != "item" or not is_resalable_resource(offer.id))):
		return false
	match offer.kind:
		"weapon": return Catalog.WEAPONS.has(offer.id)
		"item": return not Catalog.item_data(offer.id).is_empty()
	return false
