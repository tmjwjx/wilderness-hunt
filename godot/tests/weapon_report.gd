extends SceneTree

const Main = preload("res://main.tscn")
const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Progress = preload("res://scripts/hunt_progress.gd")
const Readout = preload("res://scripts/weapon_readout.gd")
const Report = preload("res://scripts/hunt_report.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene = Main.instantiate()
	var folder := "user://weapon-report-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	scene.hunt_path = folder.path_join("hunt.cfg")
	scene.profile_path = folder.path_join("profile.cfg")
	scene.preferences_path = folder.path_join("settings.cfg")
	scene.score_path = folder.path_join("records.cfg")
	scene.tutorial_path = folder.path_join("tutorial.cfg")
	var settings := ConfigFile.new()
	settings.set_value("audio", "volume", 0)
	settings.set_value("audio", "music_volume", 0)
	_check(settings.save(scene.preferences_path) == OK, "Start the isolated fixture muted.")
	root.add_child(scene)
	scene.set_physics_process(false)
	scene._tutorial_seen = true
	scene._start_game(2, 0, 0)
	var game: Combat = scene.game
	game.weapons[1] = "sling_ember"
	game.weapon_levels[1] = 1
	var burning := _boar(game, Vector2(50, 0), 40)
	var fruit_target := _boar(game, Vector2(-150, 0), 12)
	var stone := Combat.Projectile.new(game.player.position, Vector2.RIGHT, 27, 1, 200, 5, 580)
	stone.weapon_slot = 1
	stone.burn = 8
	game.projectiles.append(stone)
	game._update_projectiles(0.1)
	_check(burning.hp == 13, "The projectile does its direct damage through the normal hit path.")
	game._update_burns(0.05)
	game._update_burns(0.45)
	_check(burning.hp == 0, "The burn delivers a capped final tick.")
	var zone := Combat.Zone.new(fruit_target.position, Catalog.WEAPONS.bramble, 9, 0.0)
	zone.weapon_slot = 0
	game.zones.append(zone)
	game._update_zones(0.01)
	game._update_zones(0.40)
	game._remove_defeated()
	_check(game.kills == 2, "The credited defeats match the wave kill count.")
	_check(game.weapon_output().is_empty(), "The next checkpoint captures only settled waves.")
	game._enter_camp()
	var report := game.last_weapon_wave()
	_check(report.size() == 2 and report[0].damage == 12 and report[0].kills == 1 and report[0].slowed == 1
		and report[1].damage == 40 and report[1].kills == 1, "Area damage and burn count effective damage, and repeated slows count one beast.")
	var camp = scene.camp
	camp._wave_report_button.pressed.emit()
	_check(camp._abilities_overlay.visible and Readout.output_line(40, 1) in camp._abilities_text.get_parsed_text(),
		"The report is reachable and shows the actual output.")
	camp._abilities_close.pressed.emit()
	_check(not camp._abilities_overlay.visible and camp._wave_report_button.has_focus(), "Close restores focus to the report button.")

	game.materials = 20
	var spear_offer := -1
	for index in range(game.offers.size()):
		if game.offers[index].id == "spear":
			spear_offer = index
			break
	_check(game.buy_offer(spear_offer, 0), "A camp purchase replaces the previous weapon and preserves normal stock.")
	var saved := game.snapshot()
	var restored := Combat.new()
	_check(restored.restore(saved) and restored.last_weapon_wave() == report and restored.weapons[0] == "spear"
		and restored.weapon_output().bramble.damage == 12, "The old weapon keeps full credit after replacing and reloading.")
	var malformed := saved.duplicate(true)
	malformed.last_weapon_wave[0].slot = 9
	_check(not Combat.is_valid_snapshot(malformed), "Malformed recorded slots are rejected.")
	malformed = saved.duplicate(true)
	malformed.trial.weapon_output["spear"] = {"damage": 3, "kills": 4}
	_check(not Combat.is_valid_snapshot(malformed), "Malformed aggregate output is rejected.")

	var legacy := saved.duplicate(true)
	legacy.erase("last_weapon_wave")
	legacy.trial.erase("weapon_output")
	legacy.trial.erase("weapon_output_start_wave")
	legacy.trial.erase("weapon_output_through_wave")
	var compatible := Combat.new()
	_check(compatible.restore(legacy) and compatible.last_weapon_wave().is_empty() and compatible.continue_hunt(),
		"Older saves without a report can continue normally.")
	var later := _boar(compatible, Vector2(50, 0), 9)
	compatible._hit_enemy(later, 100, compatible.player.position, false, true, 0)
	compatible._enter_camp()
	_check(compatible.weapon_output_start_wave() == 2 and compatible.weapon_output().spear.damage == 9,
		"Recording started from an older save cites its actual starting wave.")
	_verify_rollback_coverage(saved)

	_check(game.continue_hunt(), "The second wave opens after replacing.")
	var spear_target := _boar(game, Vector2(50, 0), 9)
	game._hit_enemy(spear_target, 100, game.player.position, false, true, 0)
	game._remove_defeated()
	game._finish(Combat.Phase.LOST, &"lose")
	_check(game.weapon_output().spear.damage == 9 and game.weapon_output().bramble.damage == 12
		and scene.get_node("%ResultWeaponOutput").is_visible_in_tree(), "The final wave is counted and the result shows the highest contributor.")
	var progress := Progress.new()
	progress.load_from(scene.profile_path)
	var history := progress.recent_hunts()
	_check(history.size() == 1 and history.front().playtest.weapon_output.sling_ember.damage == 40,
		"All weapon contributions survive profile reload, including sold or replaced weapons.")
	scene.get_node("%ReturnHome").pressed.emit()
	scene.home._show_journal()
	var journal = scene.home._journal
	journal._show_tab(2)
	journal._show_entry(journal._list.item_count - 1)
	_check(Readout.output_line(40, 1) in journal._details.text and Readout.output_line(12, 1) in journal._details.text,
		"The historical hunt lists contributions from both the active and replaced weapons.")
	var historical: Dictionary = history.front().playtest.duplicate(true)
	historical.weapon_output_through_wave = 1
	_check(scene.tr("武器实战贡献 · 已记录波次") in Report.details(historical, "dry_valley", 2),
		"An old build's journal entry identifies missing trailing waves from its saved statistics.")

	root.remove_child(scene)
	scene.free()
	await process_frame
	var directory := DirAccess.open(folder)
	for file in directory.get_files():
		directory.remove(file)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
	print("Weapon report checks: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _verify_rollback_coverage(saved: Dictionary) -> void:
	var previous := saved.duplicate(true)
	previous.erase("last_weapon_wave")
	var resumed := Combat.new()
	_check(resumed.restore(previous) and not Combat.has_weapon_output_gaps(resumed.trial_summary(), 1),
		"An older build saving the same camp does not mark a missing wave.")
	if not resumed.continue_hunt():
		_check(false, "The fixture can advance one wave before rolling forward.")
		return
	resumed._enter_camp()
	var rolled_back := resumed.snapshot()
	rolled_back.erase("last_weapon_wave")
	rolled_back.trial = saved.trial.duplicate(true)
	_check(resumed.restore(rolled_back) and Combat.has_weapon_output_gaps(resumed.trial_summary(), 2),
		"A checkpoint advanced by an older build retains earlier totals and exposes the missing wave.")
	var legacy_rollback := rolled_back.duplicate(true)
	legacy_rollback.trial.erase("weapon_output_through_wave")
	var legacy := Combat.new()
	_check(legacy.restore(legacy_rollback) and Combat.has_weapon_output_gaps(legacy.trial_summary(), 2),
		"Legacy aggregates without a last-wave report are marked as incomplete.")
	var malformed := rolled_back.duplicate(true)
	malformed.trial.weapon_output_through_wave = 3
	_check(not Combat.is_valid_snapshot(malformed), "The reported range cannot extend past the finished wave.")
	if not resumed.continue_hunt():
		_check(false, "The resumed hunt can continue to the next recorded wave.")
		return
	var target := _boar(resumed, Vector2(50, 0), 9)
	resumed._hit_enemy(target, 100, resumed.player.position, false, true, 0)
	resumed._enter_camp()
	var report := resumed.trial_summary()
	_check(report.weapon_output_through_wave == 3 and report.weapon_output_has_gaps
		and report.weapon_output.bramble.damage == 12 and report.weapon_output.spear.damage == 9,
		"Later reporting includes new contributions while retaining the earlier totals and the missing-wave marker.")


func _boar(game: Combat, offset: Vector2, hp: int) -> Combat.Enemy:
	var enemy := Combat.Enemy.new(game.player.position + offset, Catalog.EnemyKind.BOAR, Catalog.enemy(Catalog.EnemyKind.BOAR))
	enemy.hp = hp
	enemy.max_hp = hp
	game.enemies.append(enemy)
	return enemy


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: " + label)
