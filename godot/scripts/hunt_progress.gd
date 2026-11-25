extends RefCounted

const Catalog = preload("res://scripts/hunt_catalog.gd")
const Combat = preload("res://scripts/combat.gd")
const Store = preload("res://scripts/run_store.gd")
const VERSION := 1
const TRACKED_RUNS := 96
const STARTING_HUNTERS := 3
const DIFFICULTIES := ["普通", "苛猎", "洪荒"]

var run_count := 0
var clear_count := 0
var last_save_error := OK

var _path := ""
var _clears: Dictionary[String, bool] = {}
var _hunters: Dictionary[String, bool] = {}
var _recent: Array[String] = []
var _marsh_recoveries := 0
var _best_waves: Dictionary[String, int] = {}


func load_from(path: String) -> void:
	_path = path
	run_count = 0
	clear_count = 0
	_marsh_recoveries = 0
	_clears.clear()
	_hunters.clear()
	_recent.clear()
	_best_waves.clear()
	last_save_error = OK

	var file := ConfigFile.new()
	if file.load(path) != OK or file.get_value("progress", "version", 0) != VERSION:
		return

	run_count = _counter(file.get_value("progress", "runs", 0))
	clear_count = mini(run_count, _counter(file.get_value("progress", "clears", 0)))
	_marsh_recoveries = _counter(file.get_value("progress", "marsh_recoveries", 0))
	var clears: Variant = file.get_value("progress", "cleared_routes", {})
	var best_waves: Variant = file.get_value("progress", "best_waves", {})
	for region in range(Catalog.REGIONS.size()):
		for difficulty in range(DIFFICULTIES.size()):
			var key := _clear_key(region, difficulty)
			if clears is Dictionary and clears.get(key, false) == true:
				_clears[key] = true
			if best_waves is Dictionary:
				_best_waves[key] = mini(Catalog.REGIONS[region].waves.size(), _counter(best_waves.get(key, 0)))

	var hunters: Variant = file.get_value("progress", "unlocked_hunters", {})
	if hunters is Dictionary:
		for hunter in Catalog.HUNTERS:
			var id := String(hunter.id)
			if hunters.get(id, false) == true:
				_hunters[id] = true

	var recent: Variant = file.get_value("progress", "recent_runs", [])
	if recent is Array:
		for value in recent.slice(-TRACKED_RUNS):
			if value is String and not value.is_empty() and value.length() <= 160:
				_recent.append(value)


func record_result(game: Combat) -> PackedStringArray:
	var unlocks := PackedStringArray()
	if game.phase not in [Combat.Phase.WON, Combat.Phase.LOST] or game.run_id.is_empty():
		return unlocks
	if _recent.has(game.run_id):
		if last_save_error != OK:
			_save()
		return unlocks

	var region := game.region_index
	var difficulty := game.difficulty_index
	var won := game.phase == Combat.Phase.WON
	var key := _clear_key(region, difficulty)
	var first_clear := won and not has_cleared(region, difficulty)
	run_count += 1
	_recent.append(game.run_id)
	if _recent.size() > TRACKED_RUNS:
		_recent.pop_front()
	_best_waves[key] = maxi(best_wave(region, difficulty), game.wave + 1)
	if won:
		clear_count += 1
		_clears[key] = true
	if first_clear and difficulty == 0 and region + 1 < Catalog.REGIONS.size():
		unlocks.append("%s猎场" % Catalog.REGIONS[region + 1].name)
	if first_clear and difficulty + 1 < DIFFICULTIES.size():
		unlocks.append("%s · %s" % [Catalog.REGIONS[region].name, DIFFICULTIES[difficulty + 1]])
	if region == 2:
		_marsh_recoveries += _counter(game.metrics.get("heals_survived", 0))

	_unlock_if(3, has_cleared(0, 0), unlocks)
	_unlock_if(4, region == 0 and int(game.metrics.get("sweep_kills", 0)) >= 60, unlocks)
	_unlock_if(5, has_cleared(1, 0), unlocks)
	var elite_kinds: Array = game.metrics.get("elite_kinds", [])
	_unlock_if(6, region == 1 and (game.wave >= 12 or won) and elite_kinds.size() >= 2, unlocks)
	_unlock_if(7, has_cleared(2, 0), unlocks)
	_unlock_if(8, _marsh_recoveries >= 3, unlocks)
	_unlock_if(9, has_cleared(3, 0), unlocks)
	_unlock_if(10, region == 3 and won and int(game.metrics.get("fissures_avoided", 0)) >= 8, unlocks)
	_unlock_if(11, won and difficulty >= 1, unlocks)
	_save()
	return unlocks


func _unlock_if(index: int, condition: bool, unlocks: PackedStringArray) -> void:
	if not condition or hunter_available(index):
		return
	var hunter: Dictionary = Catalog.HUNTERS[index]
	_hunters[String(hunter.id)] = true
	unlocks.append(String(hunter.name))


func hunter_available(index: int) -> bool:
	return (
		index >= 0 and index < Catalog.HUNTERS.size()
		and (index < STARTING_HUNTERS or _hunters.has(String(Catalog.HUNTERS[index].id)))
	)


func hunter_hint(index: int) -> String:
	match index:
		3: return "首次通关普通旱谷"
		4: return "在旱谷单局用石斧击倒 60 只野兽"
		5: return "首次通关普通密林"
		6: return "在密林击倒两种精英，并完成第 12 波"
		7: return "首次通关普通泥沼"
		8: return "在泥沼补给后打完下一波，累计完成 3 次"
		9: return "首次通关普通火山"
		10: return "在火山单局躲开 8 次裂隙喷发并通关"
		11: return "通关任一猎场的苛猎难度"
	return ""


func region_available(index: int) -> bool:
	return index >= 0 and index < Catalog.REGIONS.size() and (index == 0 or has_cleared(index - 1, 0))


func region_hint(index: int) -> String:
	if index <= 0 or index >= Catalog.REGIONS.size():
		return ""
	return "通关普通%s后开放" % Catalog.REGIONS[index - 1].name


func difficulty_available(region: int, difficulty: int) -> bool:
	return (
		region_available(region) and difficulty >= 0 and difficulty < DIFFICULTIES.size()
		and (difficulty == 0 or has_cleared(region, difficulty - 1))
	)


func difficulty_hint(region: int, difficulty: int) -> String:
	if not region_available(region):
		return region_hint(region)
	if difficulty <= 0 or difficulty >= DIFFICULTIES.size():
		return ""
	return "通关本猎场的%s难度后开放" % DIFFICULTIES[difficulty - 1]


func has_cleared(region: int, difficulty: int) -> bool:
	return (
		region >= 0 and region < Catalog.REGIONS.size() and difficulty >= 0 and difficulty < DIFFICULTIES.size()
		and _clears.has(_clear_key(region, difficulty))
	)


func best_wave(region: int, difficulty: int) -> int:
	return _best_waves.get(_clear_key(region, difficulty), 0)


func _save() -> void:
	if _path.is_empty():
		return
	var file := ConfigFile.new()
	file.set_value("progress", "version", VERSION)
	file.set_value("progress", "runs", run_count)
	file.set_value("progress", "clears", clear_count)
	file.set_value("progress", "cleared_routes", _clears)
	file.set_value("progress", "unlocked_hunters", _hunters)
	file.set_value("progress", "recent_runs", _recent)
	file.set_value("progress", "marsh_recoveries", _marsh_recoveries)
	file.set_value("progress", "best_waves", _best_waves)
	last_save_error = Store.write_config(_path, file)


static func _clear_key(region: int, difficulty: int) -> String:
	return "%s:%d" % [Catalog.REGIONS[region].id, difficulty]


static func _counter(value: Variant) -> int:
	return clampi(value, 0, 1000000) if value is int else 0
