extends RefCounted

const Catalog = preload("res://scripts/hunt_catalog.gd")
const Combat = preload("res://scripts/combat.gd")
const Store = preload("res://scripts/run_store.gd")
const VERSION := 1
const TRACKED_RUNS := 96
const JOURNAL_RUNS := 24
const STARTING_HUNTERS := 3
const MARSH_RECOVERIES_REQUIRED := 3
const AXE_KILLS_REQUIRED := 60
const FOREST_CHALLENGE_WAVE := 12
const FISSURE_DODGES_REQUIRED := 8
const REGIONAL_CHALLENGERS := [4, 6, 8, 10]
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
var _beasts: Dictionary[String, bool] = {}
var _weapons: Dictionary[String, bool] = {}
var _journal: Array[Dictionary] = []
var _discoveries_pending := false


func load_from(path: String) -> void:
	_path = path
	var file := ConfigFile.new()
	if Store.load_config(path, file) != OK or file.get_value("progress", "version", 0) != VERSION:
		file.clear()
	_load_values(file)


func _load_values(file: ConfigFile) -> void:
	run_count = 0
	clear_count = 0
	_marsh_recoveries = 0
	_clears.clear()
	_hunters.clear()
	_recent.clear()
	_best_waves.clear()
	_beasts.clear()
	_weapons.clear()
	_journal.clear()
	_discoveries_pending = false
	last_save_error = OK

	run_count = _counter(file.get_value("progress", "runs", 0))
	clear_count = mini(run_count, _counter(file.get_value("progress", "clears", 0)))
	_marsh_recoveries = _counter(file.get_value("progress", "marsh_recoveries", 0))
	var clears: Variant = file.get_value("progress", "cleared_routes", {})
	var best_waves: Variant = file.get_value("progress", "best_waves", {})
	for region in range(Catalog.REGIONS.size()):
		for difficulty in range(DIFFICULTIES.size()):
			var key := _clear_key(region, difficulty)
			var wave_count := int(Catalog.REGIONS[region].waves.size())
			if clears is Dictionary and clears.get(key, false) == true:
				_clears[key] = true
				_best_waves[key] = wave_count
			elif best_waves is Dictionary:
				_best_waves[key] = mini(wave_count, _counter(best_waves.get(key, 0)))

	var hunters: Variant = file.get_value("progress", "unlocked_hunters", {})
	if hunters is Dictionary:
		for index in range(STARTING_HUNTERS, Catalog.HUNTERS.size()):
			var id := String(Catalog.HUNTERS[index].id)
			if hunters.get(id, false) == true:
				_hunters[id] = true

	var recent: Variant = file.get_value("progress", "recent_runs", [])
	if recent is Array:
		for value in recent.slice(-TRACKED_RUNS):
			if value is String and not value.is_empty() and value.length() <= 160:
				_recent.append(value)

	_merge_discoveries(file)
	var history: Variant = file.get_value("journal", "hunts", [])
	if history is Array:
		for entry in history.slice(-JOURNAL_RUNS):
			if _valid_journal_entry(entry):
				var saved_entry: Dictionary = entry.duplicate(true)
				if saved_entry.has("playtest") and not _valid_playtest(saved_entry.playtest, saved_entry.region, saved_entry.wave - 1):
					saved_entry.erase("playtest")
				_journal.append(saved_entry)


func discover_beast(id: String) -> void:
	if not _beasts.has(id):
		_beasts[id] = true
		_discoveries_pending = true


func discover_weapons(ids: Array[String]) -> void:
	for id in ids:
		if not id.is_empty() and not _weapons.has(id):
			_weapons[id] = true
			_discoveries_pending = true


func flush_discoveries() -> void:
	if not _discoveries_pending or _path.is_empty():
		return
	var error := Store.begin_update(_path)
	if error != OK:
		push_warning("Could not save journal discoveries: %s" % error_string(error))
		return
	_flush_discoveries_locked()
	Store.end_update(_path)


func _flush_discoveries_locked() -> void:
	var file := ConfigFile.new()
	var error := Store.load_config(_path, file)
	if error == ERR_FILE_NOT_FOUND:
		file.set_value("progress", "version", VERSION)
	elif error != OK or file.get_value("progress", "version", 0) != VERSION:
		push_warning("Could not load journal discoveries for save: %s" % _path)
		return
	_merge_discoveries(file)
	_write_discoveries(file)
	error = Store.write_locked(_path, file)
	if error == OK:
		_discoveries_pending = false
	else:
		push_warning("Could not save journal discoveries: %s" % error_string(error))


func has_beast(id: String) -> bool:
	return _beasts.has(id)


func has_weapon(id: String) -> bool:
	return _weapons.has(id)


func has_recorded_result(run_id: String) -> bool:
	return _recent.has(run_id)


func recent_hunts() -> Array[Dictionary]:
	var hunts := _journal.duplicate(true)
	hunts.reverse()
	return hunts


func unlocked_hunter_count() -> int:
	return STARTING_HUNTERS + _hunters.size()


func marsh_unlock_progress() -> int:
	return mini(_marsh_recoveries, MARSH_RECOVERIES_REQUIRED)


static func _valid_journal_entry(entry: Variant) -> bool:
	if not entry is Dictionary:
		return false
	var region: Variant = entry.get("region")
	var hunter: Variant = entry.get("hunter")
	var difficulty: Variant = entry.get("difficulty")
	var wave: Variant = entry.get("wave")
	var kills: Variant = entry.get("kills")
	if not region is String or not hunter is String or not difficulty is int or not wave is int or not kills is int or not entry.get("won") is bool:
		return false
	if difficulty < 0 or difficulty >= DIFFICULTIES.size() or kills < 0 or not Catalog.HUNTERS.any(func(known: Dictionary): return known.id == hunter):
		return false
	for known in Catalog.REGIONS:
		if known.id == region:
			return wave >= 1 and wave <= known.waves.size()
	return false


static func _valid_playtest(data: Variant, region_id: String, completed_waves: int) -> bool:
	if not data is Dictionary or not Combat._valid_damage_taken(data.get("damage")):
		return false
	var loadout: Variant = data.get("loadout")
	if not loadout is Array or loadout.size() > Combat.SLOT_COUNT:
		return false

	for slot in loadout:
		if not slot is Dictionary or not slot.get("id") is String or not Catalog.WEAPONS.has(slot.id):
			return false
		var level: Variant = slot.get("level")
		if not level is int or level < 1 or level > 3:
			return false

	for region in Catalog.REGIONS:
		if region.id == region_id:
			return Combat.valid_trial_summary(data, region.routes, completed_waves, true)
	return false


func record_result(game: Combat) -> PackedStringArray:
	if game.phase not in [Combat.Phase.WON, Combat.Phase.LOST] or game.run_id.is_empty():
		return PackedStringArray()
	if _path.is_empty():
		return _apply_result(game)

	var error := Store.begin_update(_path)
	if error != OK:
		last_save_error = error
		return PackedStringArray()
	var unlocks := _record_saved_result(game)
	Store.end_update(_path)
	return unlocks


func _record_saved_result(game: Combat) -> PackedStringArray:
	var previous := ConfigFile.new()
	var error := Store.load_config(_path, previous)
	if error == OK and previous.get_value("progress", "version", 0) != VERSION:
		error = ERR_INVALID_DATA
	if error not in [OK, ERR_FILE_NOT_FOUND]:
		last_save_error = error
		return PackedStringArray()

	_reload_with_discoveries(previous)
	if _recent.has(game.run_id):
		if _discoveries_pending:
			_flush_discoveries_locked()
		return PackedStringArray()

	var unlocks := _apply_result(game)
	error = _save()
	if error != OK:
		_reload_with_discoveries(previous)
		last_save_error = error
		return PackedStringArray()
	_discoveries_pending = false
	return unlocks


func _apply_result(game: Combat) -> PackedStringArray:
	var unlocks := PackedStringArray()
	if _recent.has(game.run_id):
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
	var playtest := game.trial_summary()
	var loadout: Array[Dictionary] = []
	for index in range(game.weapons.size()):
		if not game.weapons[index].is_empty():
			loadout.append({"id": game.weapons[index], "level": game.weapon_levels[index]})
	playtest["loadout"] = loadout
	playtest["damage"] = game.damage_taken.duplicate()
	_journal.append({
		"region": Catalog.REGIONS[region].id,
		"hunter": Catalog.HUNTERS[game.selected_hunter].id,
		"difficulty": difficulty,
		"wave": game.wave + 1,
		"kills": game.kills,
		"won": won,
		"playtest": playtest,
	})
	if _journal.size() > JOURNAL_RUNS:
		_journal.pop_front()
	_best_waves[key] = maxi(best_wave(region, difficulty), game.wave + 1)
	if won:
		clear_count += 1
		_clears[key] = true
	if first_clear and difficulty + 1 < DIFFICULTIES.size():
		unlocks.append(tr("%s · %s") % [tr(String(Catalog.REGIONS[region].name)), tr(DIFFICULTIES[difficulty + 1])])
	if region == 2:
		_marsh_recoveries += _counter(game.metrics.get("heals_survived", 0))

	_unlock_if(3, has_cleared(0, 0), unlocks)
	_unlock_if(4, region == 0 and int(game.metrics.get("sweep_kills", 0)) >= AXE_KILLS_REQUIRED, unlocks)
	_unlock_if(5, has_cleared(1, 0), unlocks)
	var elite_kinds: Array = game.metrics.get("elite_kinds", [])
	_unlock_if(6, region == 1 and (game.wave >= FOREST_CHALLENGE_WAVE or won) and elite_kinds.size() >= 2, unlocks)
	_unlock_if(7, has_cleared(2, 0), unlocks)
	_unlock_if(8, _marsh_recoveries >= MARSH_RECOVERIES_REQUIRED, unlocks)
	_unlock_if(9, has_cleared(3, 0), unlocks)
	_unlock_if(10, region == 3 and won and int(game.metrics.get("fissures_avoided", 0)) >= FISSURE_DODGES_REQUIRED, unlocks)
	_unlock_if(11, won and difficulty >= 1, unlocks)
	return unlocks


func _unlock_if(index: int, condition: bool, unlocks: PackedStringArray) -> void:
	if not condition or hunter_available(index):
		return
	var hunter: Dictionary = Catalog.HUNTERS[index]
	_hunters[String(hunter.id)] = true
	unlocks.append(tr(String(hunter.name)))


func hunter_available(index: int) -> bool:
	return (
		index >= 0 and index < Catalog.HUNTERS.size()
		and (index < STARTING_HUNTERS or _hunters.has(String(Catalog.HUNTERS[index].id)))
	)


func hunter_hint(index: int) -> String:
	match index:
		3: return tr("首次通关普通旱谷")
		4: return tr("在旱谷单局用石斧击倒 %d 只野兽") % AXE_KILLS_REQUIRED
		5: return tr("首次通关普通密林")
		6: return tr("在密林同一局击倒两种精英，并完成第 %d 波") % FOREST_CHALLENGE_WAVE
		7: return tr("首次通关普通泥沼")
		8: return tr("在泥沼补给后打完下一波，累计完成 %d 次") % MARSH_RECOVERIES_REQUIRED
		9: return tr("首次通关普通火山")
		10: return tr("在火山单局躲开 %d 次裂隙喷发并通关") % FISSURE_DODGES_REQUIRED
		11: return tr("通关任一猎场的苛猎难度")
	return ""


func hunt_challenge_progress(game: Combat, show_completion := false) -> String:
	var target := int(REGIONAL_CHALLENGERS[game.region_index])
	if hunter_available(target):
		return ""
	var details := ""
	var ready := false
	match game.region_index:
		0:
			details = tr("石斧击倒 %d/%d") % [mini(game.metrics.sweep_kills, AXE_KILLS_REQUIRED), AXE_KILLS_REQUIRED]
			ready = int(game.metrics.sweep_kills) >= AXE_KILLS_REQUIRED
		1:
			var phase := game._resume_phase if game.phase == Combat.Phase.PAUSE else game.phase
			var survived := game.wave + int(phase in [Combat.Phase.CAMP, Combat.Phase.COLLECT, Combat.Phase.WON])
			details = tr("精英种类 %d/2 · 完成波次 %d/%d") % [
				game.metrics.elite_kinds.size(), mini(survived, FOREST_CHALLENGE_WAVE), FOREST_CHALLENGE_WAVE,
			]
			ready = game.metrics.elite_kinds.size() >= 2 and survived >= FOREST_CHALLENGE_WAVE
		2:
			var recovered := _marsh_recoveries + int(game.metrics.heals_survived)
			details = tr("存活补给 %d/%d · 本局新增 %d") % [
				mini(recovered, MARSH_RECOVERIES_REQUIRED),
				MARSH_RECOVERIES_REQUIRED, game.metrics.heals_survived,
			]
			ready = recovered >= MARSH_RECOVERIES_REQUIRED
		3:
			details = tr("躲避裂隙 %d/%d · 同局通关") % [
				mini(game.metrics.fissures_avoided, FISSURE_DODGES_REQUIRED), FISSURE_DODGES_REQUIRED,
			]
			if show_completion and int(game.metrics.fissures_avoided) >= FISSURE_DODGES_REQUIRED:
				details = tr("已达到躲避次数，本局通关后解锁。")
	if show_completion and ready:
		details += "\n" + tr("已达到挑战条件，本局结算后解锁。")
	return details


func hunt_challenge_line(game: Combat) -> String:
	var details := hunt_challenge_progress(game, true)
	if details.is_empty():
		return ""
	var target := int(REGIONAL_CHALLENGERS[game.region_index])
	return tr("猎人挑战 · %s · %s") % [tr(String(Catalog.HUNTERS[target].name)), details]


func region_available(index: int) -> bool:
	return index >= 0 and index < Catalog.REGIONS.size()


func difficulty_available(region: int, difficulty: int) -> bool:
	return (
		region_available(region) and difficulty >= 0 and difficulty < DIFFICULTIES.size()
		and (difficulty == 0 or has_cleared(region, difficulty - 1))
	)


func difficulty_hint(region: int, difficulty: int) -> String:
	if not region_available(region) or difficulty <= 0 or difficulty >= DIFFICULTIES.size():
		return ""
	return tr("通关本猎场的%s难度后开放") % tr(DIFFICULTIES[difficulty - 1])


func has_cleared(region: int, difficulty: int) -> bool:
	return (
		region >= 0 and region < Catalog.REGIONS.size() and difficulty >= 0 and difficulty < DIFFICULTIES.size()
		and _clears.has(_clear_key(region, difficulty))
	)


func best_wave(region: int, difficulty: int) -> int:
	return _best_waves.get(_clear_key(region, difficulty), 0)


func _reload_with_discoveries(file: ConfigFile) -> void:
	var pending := _discoveries_pending
	var beasts := _beasts.duplicate()
	var weapons := _weapons.duplicate()
	_load_values(file)
	_beasts.merge(beasts)
	_weapons.merge(weapons)
	_discoveries_pending = pending


func _merge_discoveries(file: ConfigFile) -> void:
	var beasts: Variant = file.get_value("journal", "beasts", {})
	if beasts is Dictionary:
		for index in range(Catalog.enemy_count()):
			var id := String(Catalog.enemy(index).id)
			if beasts.get(id) == true:
				_beasts[id] = true
	var weapons: Variant = file.get_value("journal", "weapons", {})
	if weapons is Dictionary:
		for id: String in Catalog.WEAPONS:
			if weapons.get(id) == true:
				_weapons[id] = true


func _write_discoveries(file: ConfigFile) -> void:
	file.set_value("journal", "beasts", _beasts)
	file.set_value("journal", "weapons", _weapons)


func _save() -> Error:
	var file := ConfigFile.new()
	file.set_value("progress", "version", VERSION)
	file.set_value("progress", "runs", run_count)
	file.set_value("progress", "clears", clear_count)
	file.set_value("progress", "cleared_routes", _clears)
	file.set_value("progress", "unlocked_hunters", _hunters)
	file.set_value("progress", "recent_runs", _recent)
	file.set_value("progress", "marsh_recoveries", _marsh_recoveries)
	file.set_value("progress", "best_waves", _best_waves)
	_write_discoveries(file)
	file.set_value("journal", "hunts", _journal)
	return Store.write_locked(_path, file)


static func _clear_key(region: int, difficulty: int) -> String:
	return "%s:%d" % [Catalog.REGIONS[region].id, difficulty]


static func _counter(value: Variant) -> int:
	return clampi(value, 0, 1000000) if value is int else 0
