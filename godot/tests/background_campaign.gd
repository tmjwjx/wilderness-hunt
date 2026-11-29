extends SceneTree
# Run through native_soak.py --background. This fixture never creates a desktop window.

const Main = preload("res://main.tscn")
const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Progress = preload("res://scripts/hunt_progress.gd")
const Store = preload("res://scripts/run_store.gd")
const DT := 1.0 / 60.0
const MAX_TICKS := 1200 * 60
const FIRST_SEED := 97001

var _policy: RefCounted
var _scene: Control
var _save_dir := ""
var _report: FileAccess
var _restored_camps := 0
var _full_campaign := false
var _difficulty_actions := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" or args.size() < 2:
		_fail("A background campaign requires headless mode, a fresh report directory and a policy path.")
		return
	var folder := args[0]
	_full_campaign = args.has("--all-difficulties")
	_save_dir = folder.path_join("saves")
	if args.has("--verify-restart"):
		await _verify_restart(folder)
		return
	var report_path := folder.path_join("events.jsonl")
	if not folder.is_absolute_path() or not args[1].is_absolute_path() or FileAccess.file_exists(report_path) or DirAccess.make_dir_absolute(_save_dir) != OK:
		_fail("Use a fresh absolute report directory and an absolute policy path.")
		return
	_report = FileAccess.open(report_path, FileAccess.WRITE)
	var policy := load(args[1]) as GDScript
	if _report == null or policy == null or not policy.can_instantiate():
		_fail("Unable to load the hunt policy or report file.")
		return
	_policy = policy.new()
	var preferences := ConfigFile.new()
	preferences.set_value("audio", "volume", 0)
	preferences.set_value("audio", "music_volume", 0)
	if preferences.save(_save_dir.path_join("preferences.cfg")) != OK:
		_fail("Unable to write isolated preferences.")
		return
	await _reopen_scene()
	if _scene.arena._atlas == null or _scene.progress.run_count != 0 or _scene.progress.unlocked_hunter_count() != Progress.STARTING_HUNTERS:
		_fail("Expected an imported atlas and a fresh player profile.")
		return
	_event("background", {
		"version": ProjectSettings.get_setting("application/config/version"), "driver": DisplayServer.get_name(),
		"os": OS.get_name(), "simulation_step": DT, "all_difficulties": _full_campaign,
	})
	var rounds := Progress.DIFFICULTIES.size() if _full_campaign else 1
	for region in range(Catalog.REGIONS.size()):
		for difficulty in range(rounds):
			if not await _hunt(region, difficulty):
				_fail("The campaign failed in %s at difficulty %d" % [Catalog.REGIONS[region].id, difficulty])
				return
		_scene.get_node("%ReturnHome").pressed.emit()
		if _scene.game.phase != Combat.Phase.TITLE:
			_fail("Returning from the final result did not open the title.")
			return
	await _reopen_scene()
	var checks := _profile_checks()
	var expected_runs := Catalog.REGIONS.size() * rounds
	var passed: bool = checks.complete and _restored_camps == expected_runs \
		and _difficulty_actions == (_restored_camps - Catalog.REGIONS.size())
	_event("terminal", {
		"passed": passed, "clear": checks.clears, "attempts": checks.attempts,
		"restored_camps": _restored_camps, "hard_unlocked": checks.hard_unlocked,
		"primal_unlocked": checks.primal_unlocked, "difficulty_actions": _difficulty_actions,
		"checkpoint_cleared": _checkpoint_gone(),
		"hunters_unlocked": checks.hunters_unlocked,
	})
	_clear_input()
	quit(0 if passed else 1)


func _verify_restart(folder: String) -> void:
	if not folder.is_absolute_path() or not DirAccess.dir_exists_absolute(_save_dir):
		_fail("The restart check needs the campaign's existing isolated saves.")
		return
	await _reopen_scene()
	var checks := _profile_checks()
	var resume := _scene.home.get_node("%Continue") as Button
	checks.passed = checks.complete and _scene.game.phase == Combat.Phase.TITLE and not resume.is_visible_in_tree()
	if checks.passed and _full_campaign:
		checks.roster_started = await _verify_earned_hunters()
		checks.passed = (
			checks.roster_started.size() == Catalog.HUNTERS.size() - Progress.STARTING_HUNTERS
			and _profile_checks().complete
		)
	var report := FileAccess.open(folder.path_join("profile-restart.json"), FileAccess.WRITE)
	if report == null or not report.store_string(JSON.stringify(checks)):
		_fail("Unable to write the cold restart results.")
		return
	report.close()
	quit(0 if checks.passed else 1)


func _verify_earned_hunters() -> Array[String]:
	var started: Array[String] = []
	for index in range(Progress.STARTING_HUNTERS, Catalog.HUNTERS.size()):
		_scene.home.get_node("%Start").pressed.emit()
		var picker = _scene.hunter_select
		picker._choices[index].pressed.emit()
		if not picker._start.is_visible_in_tree() or picker._start.disabled:
			break
		picker._start.pressed.emit()
		var game: Combat = _scene.game
		if game.phase != Combat.Phase.PLAY or game.selected_hunter != index or not _checkpoint_matches():
			break
		game.toggle_pause()
		_scene.get_node("%EndRun").pressed.emit()
		await process_frame
		_scene._confirmation.get_ok_button().pressed.emit()
		await process_frame
		if game.phase != Combat.Phase.TITLE or not _checkpoint_gone():
			break
		started.append(String(Catalog.HUNTERS[index].id))
	return started


func _profile_checks() -> Dictionary:
	var profile = _scene.progress
	var rounds := Progress.DIFFICULTIES.size() if _full_campaign else 1
	var expected := Catalog.REGIONS.size() * rounds
	var cleared_combinations := 0
	var hard_unlocked := 0
	var primal_unlocked := 0
	for region in range(Catalog.REGIONS.size()):
		hard_unlocked += int(profile.difficulty_available(region, 1))
		primal_unlocked += int(profile.difficulty_available(region, 2))
		for difficulty in range(rounds):
			cleared_combinations += int(profile.has_cleared(region, difficulty))
	var history: Array[Dictionary] = profile.recent_hunts()
	var recorded := 0
	for entry in history:
		if not entry.get("playtest", {}).get("weapon_output", {}).is_empty():
			recorded += 1
	var hunters_unlocked: int = profile.unlocked_hunter_count()
	return {
		"complete": profile.run_count == expected and profile.clear_count == expected and cleared_combinations == expected
			and history.size() == expected and recorded == expected and _checkpoint_gone()
			and (not _full_campaign or hunters_unlocked == Catalog.HUNTERS.size()),
		"attempts": profile.run_count, "clears": profile.clear_count, "tracked_hunts": recorded,
		"cleared_combinations": cleared_combinations, "hard_unlocked": hard_unlocked, "primal_unlocked": primal_unlocked,
		"hunters_unlocked": hunters_unlocked,
	}


func _reopen_scene() -> void:
	_clear_input()
	if is_instance_valid(_scene):
		_scene.free()
	_scene = Main.instantiate()
	_scene.score_path = _save_dir.path_join("records.cfg")
	_scene.preferences_path = _save_dir.path_join("preferences.cfg")
	_scene.hunt_path = _save_dir.path_join("checkpoint.cfg")
	_scene.profile_path = _save_dir.path_join("profile.cfg")
	_scene.tutorial_path = _save_dir.path_join("tutorial.cfg")
	root.add_child(_scene)
	_scene.set_physics_process(false)
	await process_frame


func _hunt(region: int, difficulty: int) -> bool:
	var game: Combat = _scene.game
	var locked := PackedInt32Array()
	for index in range(Progress.STARTING_HUNTERS, Catalog.HUNTERS.size()):
		if not _scene.progress.hunter_available(index):
			locked.append(index)
	var hunter := int([1, 2, 1, 2][region]) if _full_campaign else 0
	var seed_number := FIRST_SEED + region if not _full_campaign else 97601 + region
	if difficulty == 2 and region == 1:
		seed_number = 98003
	game.rng.seed = seed_number
	if difficulty == 0:
		_scene.home.get_node("%Start").pressed.emit()
		_scene.hunter_select._select_region(region)
		_scene.hunter_select._select_hunter(hunter)
		_scene.hunter_select._start.pressed.emit()
	else:
		var next := _scene.get_node("%NextDifficulty") as Button
		if not next.is_visible_in_tree() or next.disabled:
			return false
		next.pressed.emit()
		_difficulty_actions += 1
	if _scene.get_node("%HuntGuide").visible:
		_scene.get_node("%GuideAction").pressed.emit()
	if game.phase != Combat.Phase.PLAY or game.region_index != region or game.selected_hunter != hunter \
		or game.difficulty_index != difficulty or not _checkpoint_matches():
		_event("start_failed", {"phase": game.phase, "region": region, "difficulty": difficulty})
		return false
	var region_id := String(Catalog.REGIONS[region].id)
	var ticks := 0
	var camps := 0
	var resumed := false
	var heading := Vector2.DOWN
	var routes := PackedStringArray()
	var shopping: Array[String] = []
	while ticks < MAX_TICKS:
		match game.phase:
			Combat.Phase.CAMP:
				camps += 1
				_clear_input()
				if not game.route_options.is_empty():
					var route := int(_policy.route_decision(game).index)
					routes.append(String(game.route_options[route].id))
					_scene.camp._choose_route(route)
				if region == 0 and difficulty == 2 and game.metrics.sweep_kills < Progress.AXE_KILLS_REQUIRED:
					_invest_in_axes(game, shopping)
				_policy.shop(game, shopping, true)
				if not _checkpoint_matches():
					return false
				if not resumed and camps == 4:
					var saved := Store.read(_scene.hunt_path)
					_scene.camp.exit_requested.emit()
					if game.phase != Combat.Phase.TITLE:
						return false
					await _reopen_scene()
					var resume := _scene.home.get_node("%Continue") as Button
					if not resume.is_visible_in_tree() or resume.disabled:
						return false
					resume.pressed.emit()
					game = _scene.game
					if game.phase != Combat.Phase.CAMP or Store.read(_scene.hunt_path) != saved or not _same_checkpoint(game.snapshot(), saved):
						return false
					resumed = true
					_restored_camps += 1
				_scene.camp._refresh()
				_scene.camp._footer.get_child(-1).pressed.emit()
				if game.phase != Combat.Phase.PLAY or not _checkpoint_matches():
					_event("departure_failed", {"phase": game.phase, "camp": camps})
					return false
				await process_frame
			Combat.Phase.PLAY, Combat.Phase.COLLECT:
				if ticks % 6 == 0:
					heading = _policy.pick_direction(game, heading, (camps * 3) % _policy.STEERING_DIRECTIONS)
					_drive(heading)
				_scene._physics_process(DT)
				ticks += 1
			_:
				break
	_clear_input()
	var complete := (
		game.phase == Combat.Phase.WON and camps == game.wave_count() - 1 and routes.size() == 3
		and resumed and _checkpoint_gone() and not game.weapon_output().is_empty()
	)
	var rewards := PackedStringArray()
	for index in locked:
		if _scene.progress.hunter_available(index):
			rewards.append(String(Catalog.HUNTERS[index].id))
	_event("result", {
		"region": region_id, "difficulty": difficulty, "hunter": hunter, "seed": seed_number,
		"complete": complete, "wave": game.wave + 1, "camps": camps,
		"phase": game.phase, "simulated_seconds": snappedf(ticks * DT, 0.01), "routes": Array(routes),
		"purchases": shopping, "weapon_output": game.weapon_output(), "hp": game.player.hp,
		"unlocked_hunters": rewards, "challenge_metrics": game.metrics,
	})
	return complete


func _invest_in_axes(game: Combat, shopping: Array[String]) -> void:
	var axe_slot := game.weapons.find("axe")
	if axe_slot >= 0 and game.upgrade_weapon(axe_slot):
		shopping.append("upgrade:axe")
		return
	if game.weapons.find("") < 0 or game.weapons.count("axe") >= 2:
		return
	for index in range(game.offers.size()):
		if game.offers[index].id == "axe" and game.buy_offer(index):
			shopping.append("axe")
			return


func _checkpoint_matches() -> bool:
	var stored := Store.read(_scene.hunt_path)
	var current: Dictionary = _scene.game.snapshot()
	var same := _same_checkpoint(stored, current)
	var valid := Combat.is_valid_snapshot(stored)
	if not valid or not same or not _scene._checkpoint_error.is_empty():
		var differences := PackedStringArray()
		for key in current:
			if current[key] != stored.get(key):
				differences.append(key)
		_event("checkpoint_failed", {"wave": _scene.game.wave + 1, "valid": valid,
			"error": _scene._checkpoint_error, "differing_fields": Array(differences)})
	return _scene._checkpoint_error.is_empty() and valid and same


func _same_checkpoint(disk: Dictionary, memory: Dictionary) -> bool:
	if disk == memory:
		return true
	if not disk.get("trial") is Dictionary or not memory.get("trial") is Dictionary:
		return false
	# ConfigFile serializes elapsed time with finite decimal precision.
	var canonical := memory.duplicate(true)
	for key in ["battle_seconds", "shop_seconds", "route_seconds"]:
		if absf(float(disk.trial[key]) - float(memory.trial[key])) > 0.000001:
			return false
		canonical.trial[key] = disk.trial[key]
	return disk == canonical


func _checkpoint_gone() -> bool:
	return Store.checkpoint_fingerprints(_scene.hunt_path).is_empty()


func _drive(direction: Vector2) -> void:
	var amounts := [-direction.x, direction.x, -direction.y, direction.y]
	var names := [&"move_left", &"move_right", &"move_up", &"move_down"]
	for index in range(names.size()):
		if amounts[index] > 0.0:
			Input.action_press(names[index], amounts[index])
		else:
			Input.action_release(names[index])


func _clear_input() -> void:
	_drive(Vector2.ZERO)


func _event(kind: String, fields: Dictionary) -> void:
	fields["event"] = kind
	var line := JSON.stringify(fields)
	if _report != null:
		_report.store_line(line)
		_report.flush()
	print(kind.to_upper(), " ", line)


func _fail(message: String) -> void:
	_clear_input()
	if _report != null:
		_event("error", {"message": message})
	printerr(message)
	quit(1)
