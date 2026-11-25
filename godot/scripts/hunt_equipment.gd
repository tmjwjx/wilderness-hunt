extends RefCounted

const Catalog = preload("res://scripts/hunt_catalog.gd")
const HEAVY_HIT_THRESHOLD := 20

var recovered_at_camp := false
var _camp_guard := false
var _heavy_guard_available := false
var _exit_armor_until := 0.0
var _values: Dictionary[String, float] = {}
var _walking_time := 0.0
var _boost_until := 0.0
var _pickup_ready_at := 0.0
var _turn_ready_at := 0.0
var _collected := 0
var _pickup_heals := 0
var _elite_healed := false
var _exit_healed := false


func rebuild(items: Array[String]) -> void:
	_values.clear()
	for id in items:
		var spec := Catalog.item_data(id)
		var key := _key(String(spec.stat), String(spec.get("family", "")))
		_values[key] = _values.get(key, 0.0) + float(spec.value)


func amount(stat: String, family: String = "") -> float:
	var base := float(_values.get(stat, 0.0))
	return base if family.is_empty() else base + _values.get(_key(stat, family), 0.0)


func family_amount(stat: String, family: String) -> float:
	return float(_values.get(_key(stat, family), 0.0))


func can_add(id: String, items: Array[String]) -> bool:
	var spec := Catalog.item_data(id)
	var cap := int(spec.get("max_stacks", 0))
	return not spec.is_empty() and (cap == 0 or items.count(id) < cap)


func begin_wave(healed: bool) -> void:
	recovered_at_camp = healed
	_camp_guard = healed and amount("camp_guard") > 0.0
	_heavy_guard_available = amount("heavy_guard") > 0.0
	_exit_armor_until = 0.0
	_walking_time = 0.0
	_boost_until = 0.0
	_pickup_ready_at = 0.0
	_turn_ready_at = 0.0
	_collected = 0
	_pickup_heals = 0
	_elite_healed = false
	_exit_healed = false


func movement_bonus(move: Vector2, previous: Vector2, now: float, delta: float) -> float:
	_walking_time = _walking_time + delta if move.length_squared() > 0.05 else 0.0
	if move.length_squared() > 0.25 and previous.length_squared() > 0.25 and move.dot(previous) < 0.22 and now >= _turn_ready_at:
		_trigger_speed("turn_haste", now)
		_turn_ready_at = now + 1.6
	var sustained := amount("sustain_speed") if _walking_time >= 1.4 else 0.0
	return sustained + (_speed_boost if now < _boost_until else 0.0)


var _speed_boost := 0.0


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


func leave_mud(now: float) -> int:
	_exit_armor_until = now + 2.0
	_trigger_speed("exit_haste", now)
	if _exit_healed:
		return 0
	_exit_healed = true
	return int(amount("exit_heal"))


func on_dodge(now: float) -> void:
	_trigger_speed("dodge_haste", now)


func on_hurt(now: float, terrain: bool, low_life: bool, incoming_damage: int) -> int:
	_trigger_speed("hurt_speed", now)
	var armor := amount("terrain_armor") if terrain else 0.0
	if low_life:
		armor += amount("low_life_armor")
	if now < _exit_armor_until:
		armor += amount("exit_armor")
		_exit_armor_until = 0.0
	if _camp_guard:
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
	var speed := amount(stat)
	if speed <= 0.0:
		return
	_speed_boost = maxf(speed, _speed_boost) if now < _boost_until else speed
	_boost_until = now + 1.1


static func family_of(id: String) -> String:
	return String(Catalog.WEAPONS[id].get("family", id))


static func _key(stat: String, family: String) -> String:
	return stat if family.is_empty() else family + ":" + stat
