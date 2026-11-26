extends SceneTree

const Main = preload("res://main.tscn")
const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Progress = preload("res://scripts/hunt_progress.gd")
const Store = preload("res://scripts/run_store.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)


func _scene_for(prefix: String) -> Control:
	var scene := Main.instantiate()
	scene.hunt_path = prefix + "-hunt.cfg"
	scene.profile_path = prefix + "-profile.cfg"
	scene.score_path = prefix + "-score.cfg"
	scene.preferences_path = prefix + "-settings.cfg"
	scene.tutorial_path = prefix + "-tutorial.cfg"
	root.add_child(scene)
	scene.set_physics_process(false)
	scene._tutorial_seen = true
	return scene


func _verify() -> void:
	var prefix := "user://clock-continuity-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var settings := ConfigFile.new()
	settings.set_value("audio", "volume", 0)
	settings.set_value("audio", "music_volume", 0)
	_check(Store.write_config(prefix + "-settings.cfg", settings) == OK, "Prepare isolated silent settings for the accelerated fixture.")
	var scene := _scene_for(prefix)
	for region in range(1, Catalog.REGIONS.size()):
		scene._confirm_start(0, region, 1)
		_check(scene.game.phase == Combat.Phase.TITLE and Store.read(scene.hunt_path).is_empty(),
			"A fresh profile cannot begin Hard on region %d." % region)
		scene._confirm_start(0, region, 0)
		_check(scene.game.phase == Combat.Phase.PLAY and scene.game.region_index == region
			and Store.read(scene.hunt_path).get("region_index") == region,
			"A fresh profile can begin and save an Ordinary hunt in region %d." % region)
		scene.queue_free()
		await process_frame
		_check(Store.clear(prefix + "-hunt.cfg") == OK, "Clean the isolated Ordinary hunt checkpoint.")
		scene = _scene_for(prefix)
	scene._confirm_start(0, 0, 0)
	var game := scene.game as Combat
	var camp := {}
	for wave in range(2):
		game._spawn_in = INF
		for tick in range(3000):
			if game.phase == Combat.Phase.CAMP:
				break
			game.step(STEP, Vector2.ZERO)
		camp = Store.read(scene.hunt_path)
		_check(game.phase == Combat.Phase.CAMP and camp.get("phase") == Combat.Phase.CAMP
			and camp.get("wave") == wave and scene._checkpoint_error.is_empty(),
			"The actual camp checkpoint persists after timed physics frames.")
		for tick in range(63):
			game.note_camp_time(STEP)
		_check(game.continue_hunt(), "Leave the timed camp through the production model.")
		var resumed := Store.read(scene.hunt_path)
		_check(resumed.get("phase") == Combat.Phase.PLAY and resumed.get("wave") == wave + 1
			and scene._saved_hunt == resumed and scene._checkpoint_error.is_empty(),
			"The next wave persists against the exact timed camp data.")

	game.wave = game.wave_count() - 1
	game._finish(Combat.Phase.WON, &"win")
	_check(scene.progress.difficulty_available(0, 1) and not scene.progress.difficulty_available(1, 1)
		and scene.progress.clear_count == 1
		and Store.read(scene.hunt_path).is_empty() and scene._checkpoint_error.is_empty(),
		"The finished result unlocks Hard only for the completed region and clears the previous checkpoint.")
	var result_unlocks := scene.get_node("%ResultUnlocks") as Label
	var valley_hard := tr("%s · %s") % [tr(String(Catalog.REGIONS[0].name)), tr(Progress.DIFFICULTIES[1])]
	var valley_hunter := tr(String(Catalog.HUNTERS[3].name))
	var expected_unlocks := tr("新解锁 · %s") % tr("、").join(PackedStringArray([valley_hard, valley_hunter]))
	_check(result_unlocks.visible and result_unlocks.text == expected_unlocks,
		"The result only announces the regional Hard difficulty and milestone hunter.")
	scene.get_node("%ReturnHome").pressed.emit()
	scene._confirm_start(0, 1, 0)
	_check(game.phase == Combat.Phase.PLAY and game.region_index == 1 and not scene._confirmed_action.is_valid(),
		"The next region starts without a replacement prompt for the finished run.")
	var active := Combat.new()
	active.start(0, 1, 0)
	_check(Store.save(scene.hunt_path, camp) == OK, "Place the old finished checkpoint in the isolated fixture.")
	scene.queue_free()
	await process_frame
	scene = _scene_for(prefix)
	_check(scene.progress.clear_count == 1 and Store.read(scene.hunt_path).is_empty(),
		"Opening an older profile retires a leftover checkpoint of an already-recorded result.")
	_check(Store.save(scene.hunt_path, active.snapshot()) == OK, "Place a genuinely unfinished run in the isolated fixture.")
	scene.queue_free()
	await process_frame
	scene = _scene_for(prefix)
	_check(Store.read(scene.hunt_path).get("run_id") == active.run_id and scene.progress.clear_count == 1,
		"A different live run is preserved when opening the same profile.")
	for filename in [scene.hunt_path, scene.profile_path, scene.score_path, scene.preferences_path, scene.tutorial_path]:
		_check(Store.clear(filename) == OK, "Clean the isolated fixture.")
	scene.queue_free()
	await process_frame
	print("Timed checkpoint continuity: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)
