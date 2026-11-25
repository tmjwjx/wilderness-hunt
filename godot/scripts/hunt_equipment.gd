extends RefCounted

const Catalog = preload("res://scripts/hunt_catalog.gd")
const HEAVY_HIT_THRESHOLD := 20
const DRY_RECOVERY_TIME := 0.9
const CAMP_GUARD_TIME := 12.0

var recovered_at_camp := false
var _camp_guard := false
var _heavy_guard_available := false
var _sharp_stone_available := false
var _exit_armor_until := 0.0
var _shield_until := -1.0
var _shield_hits := 0
var _dry_since := -1.0
var _values: Dictionary[String, float] = {}
var _speed_until: Dictionary[String, float] = {}
var _walking_time := 0.0
var _steady_time := 0.0
var _wind_ready_at := 0.0
var _stride_ready_at := 0.0
var _pickup_ready_at := 0.0
var _dodge_turn_until := 0.0
var _last_turn_at := -INF
var _turn_count := 0
var _collected := 0
var _pickup_heals := 0
var _elite_healed := false
var _exit_healed := false


func rebuild(items: Array[String]) -> void:
	_values.clear()
	for id in items:
		var spec := Catalog.item_data(id)
		var families: Array = spec.get("families", [spec.get("family", "")])
		for family in families:
			var key := _key(String(spec.stat), String(family))
			_values[key] = _values.get(key, 0.0) + float(spec.value)


func amount(stat: String, family: String = "") -> float:
	var base := float(_values.get(stat, 0.0))
	return base if family.is_empty() else base + _values.get(_key(stat, family), 0.0)


func family_amount(stat: String, family: String) -> float:
	return float(_values.get(_key(stat, family), 0.0))


func can_add(id: String, items: Array[String]) -> bool:
	var spec := Catalog.item_data(id)
	if spec.is_empty():
		return false
	var cap := int(spec.get("max_stacks", 0))
	return cap == 0 or items.count(id) + items.count(String(spec.get("legacy_id", ""))) < cap


func begin_wave(healed: bool) -> void:
	recovered_at_camp = healed
	_camp_guard = healed and amount("camp_guard") > 0.0
	_heavy_guard_available = amount("heavy_guard") > 0.0
	_sharp_stone_available = amount("sharp_stone") > 0.0
	_exit_armor_until = 0.0
	_shield_until = -1.0
	_shield_hits = 3
	_dry_since = -1.0
	_speed_until.clear()
	_walking_time = 0.0
	_steady_time = 0.0
	_wind_ready_at = 0.0
	_stride_ready_at = 0.0
	_pickup_ready_at = 0.0
	_dodge_turn_until = 0.0
	_last_turn_at = -INF
	_turn_count = 0
	_collected = 0
	_pickup_heals = 0
	_elite_healed = false
	_exit_healed = false


func use_sharp_stone() -> bool:
	if not _sharp_stone_available:
		return false
	_sharp_stone_available = false
	return true


func movement_bonus(move: Vector2, previous: Vector2, now: float, delta: float, full_stride: bool, advanced: bool = true) -> float:
	var moving := advanced and move.length_squared() > 0.25
	_walking_time = _walking_time + delta if moving else 0.0
	_steady_time = _steady_time + delta if moving and full_stride else 0.0
	if not moving or not full_stride:
		_speed_until.erase("sustain_speed")
	if not moving:
		_turn_count = 0
	if _steady_time >= 1.4 and now >= _wind_ready_at and amount("sustain_speed") > 0.0:
		_trigger_speed("sustain_speed", now)
		_wind_ready_at = now + 2.6
		_steady_time = 0.0
	if moving and previous.length_squared() > 0.25 and move.normalized().dot(previous.normalized()) < 0.45:
		_on_turn(now)
	var bonus := 0.0
	for stat in _speed_until:
		if now < _speed_until[stat]:
			bonus = maxf(bonus, amount(stat))
	return bonus


func _on_turn(now: float) -> void:
	if _walking_time >= 0.9 and now >= _stride_ready_at and amount("turn_stride") > 0.0:
		_trigger_speed("turn_stride", now)
		_stride_ready_at = now + 1.65
	if now < _dodge_turn_until:
		_trigger_speed("dodge_haste", now)
		_dodge_turn_until = 0.0
	var since_last := now - _last_turn_at
	if since_last < 0.14:
		return
	_last_turn_at = now
	_turn_count = _turn_count + 1 if since_last <= 0.9 else 1
	if _turn_count == 3:
		_trigger_speed("turn_haste", now)
		_turn_count = 0


func enter_mud() -> float:
	_dry_since = -1.0
	_exit_armor_until = 0.0
	var reduction := amount("mud_time")
	return maxf(0.35, 2.1 - reduction) if reduction > 0.0 else INF


func pick_up(count: int, elite: bool, low_life: bool, now: float) -> Vector2i:
	var money := 0
	var healing := 0
	var prior := _collected
	_collected += count
	if prior < 12 and _collected >= 12:
		money = int(amount("drop_bonus"))
	if elite and not _elite_healed and amount("elite_heal") > 0.0:
		_elite_healed = true
		healing += int(amount("elite_heal"))
	if low_life and _pickup_heals < 4 and amount("pickup_heal") > 0.0:
		_pickup_heals += 1
		healing += int(amount("pickup_heal"))
	if now >= _pickup_ready_at:
		_trigger_speed("pickup_haste", now)
		_pickup_ready_at = now + 1.6
	return Vector2i(money, healing)


func leave_mud(now: float) -> void:
	_exit_armor_until = now + 2.0
	_trigger_speed("exit_haste", now)
	if not _exit_healed and amount("exit_heal") > 0.0:
		_dry_since = now


func dry_recovery(now: float, needs_healing: bool) -> int:
	if _dry_since < 0.0 or now < _dry_since + DRY_RECOVERY_TIME:
		return 0
	_dry_since = -1.0
	if not needs_healing:
		return 0
	_exit_healed = true
	return int(amount("exit_heal"))


func on_dodge(now: float) -> void:
	if amount("dodge_haste") > 0.0:
		_dodge_turn_until = now + 1.6


func on_hurt(now: float, terrain: bool, contact: bool, low_life: bool, incoming_damage: int) -> int:
	if incoming_damage >= HEAVY_HIT_THRESHOLD:
		_trigger_speed("hurt_speed", now)
	if _dry_since >= 0.0:
		_dry_since = now
	var armor := amount("terrain_armor") if terrain else 0.0
	if contact:
		armor += amount("contact_armor")
	var shield := amount("low_life_armor")
	if low_life and shield > 0.0 and _shield_until < 0.0:
		_shield_until = now + 3.0
	if shield > 0.0 and _shield_hits > 0 and now < _shield_until:
		_shield_hits -= 1
		armor += shield
	if contact and now < _exit_armor_until:
		armor += amount("exit_armor")
		_exit_armor_until = 0.0
	if _camp_guard and now < CAMP_GUARD_TIME:
		armor += amount("camp_guard")
		_camp_guard = false
	if _heavy_guard_available and incoming_damage >= HEAVY_HIT_THRESHOLD:
		armor += amount("heavy_guard")
		_heavy_guard_available = false
	return int(armor)


func healing_bonus() -> int:
	if not recovered_at_camp:
		return 0
	recovered_at_camp = false
	return int(amount("next_heal"))


func _trigger_speed(stat: String, now: float) -> void:
	if amount(stat) > 0.0:
		_speed_until[stat] = now + 1.1


static func family_of(id: String) -> String:
	return String(Catalog.WEAPONS[id].get("family", id))


static func _key(stat: String, family: String) -> String:
	return stat if family.is_empty() else family + ":" + stat
