extends SceneTree

const Scene = preload("res://main.tscn")
const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Progress = preload("res://scripts/hunt_progress.gd")
const Store = preload("res://scripts/run_store.gd")
const Ui = preload("res://scripts/hunt_ui.gd")
const HunterPreview = preload("res://scripts/hunter_preview.gd")

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	var scene = Scene.instantiate()
	var test_path := "user://release-test-%d" % OS.get_process_id()
	scene.hunt_path = test_path + "-hunt.cfg"
	scene.profile_path = test_path + "-profile.cfg"
	scene.score_path = test_path + "-score.cfg"
	scene.preferences_path = test_path + "-settings.cfg"
	scene.tutorial_path = test_path + "-tutorial.cfg"

	var old_profile := ConfigFile.new()
	old_profile.set_value("progress", "version", Progress.VERSION)
	old_profile.set_value("progress", "runs", 3)
	old_profile.set_value("progress", "clears", 1)
	old_profile.set_value("progress", "cleared_routes", {"dry_valley:0": true})
	_check(Store.write_config(scene.profile_path, old_profile) == OK, "writes old profile fixture")

	root.add_child(scene)
	scene.set_physics_process(false)
	await process_frame
	var home: Control = scene.home
	var journal = home.get_node("%Journal")
	var older_view := Progress.new()
	older_view.load_from(scene.profile_path)
	_check(scene.progress.run_count == 3 and scene.progress.has_cleared(0, 0), "loads progress without journal")
	_check(scene.progress.best_wave(0, 0) == scene.game.wave_count(), "old clear without recorded wave retains the final wave")
	_check(TranslationServer.get_locale() == "zh_CN", "Chinese is the initial locale")
	_check(scene.sound_bank._music.playing and scene.sound_bank._music_source.resource_path.ends_with("camp.wav"), "camp music begins on the home screen")

	home.get_node("%OpenSettings").pressed.emit()
	home.get_node("%English").pressed.emit()
	_check(TranslationServer.get_locale() == "en", "language button activates English")
	_check(home.get_node("%CampBest").text.begins_with("Best Kills"), "dynamic home text switches to English")
	_verify_catalog()
	_verify_boss_briefings(scene)
	await _verify_resource_sale(scene)
	home.get_node("%MusicVolume").value = 0
	_check(not scene.sound_bank._music.playing and scene.sound_bank._volume > 0, "muting music leaves sound effects audible")
	home.get_node("%MusicVolume").value = 25
	home.get_node("%Volume").value = 0
	_check(scene.sound_bank._music.playing and scene.sound_bank._volume == 0, "muting effects leaves music audible")
	home.get_node("%ScreenShake").grab_focus()
	_press_joy(JOY_BUTTON_A)
	var settings := ConfigFile.new()
	_check(settings.load(scene.preferences_path) == OK, "saved settings reopen")
	_check(
		settings.get_value("locale", "language", "") == "en"
		and settings.get_value("audio", "music_volume", 0) == 25
		and settings.get_value("audio", "volume", 100) == 0
		and settings.get_value("display", "screen_shake", true) == false,
		"locale, volume settings, and shake are independently persisted"
	)
	await _verify_settings_retry(scene)
	home.get_node("%SettingsBack").pressed.emit()
	await _verify_route_cache_layout(scene)
	await _verify_shop_focus_layout(scene)
	await _verify_hunter_previews(scene)
	home.get_node("%OpenJournal").pressed.emit()
	_check(journal.visible and journal._tabs[0].has_focus(), "journal opens and focuses beast tab")
	_check(journal._list.item_count == 1 and journal._list.get_item_text(0) == "No Beasts Seen Yet", "new journal shows undiscovered beasts")
	_press_joy(JOY_BUTTON_B)
	_check(not journal.visible and home.get_node("%OpenJournal").has_focus(), "controller returns to the journal entry button")

	scene._start_game()
	var music: AudioStreamWAV = scene.sound_bank._music.stream
	_check(
		scene.sound_bank._music.playing
		and scene.sound_bank._music_source.resource_path.ends_with("dry_valley.wav")
		and music.loop_mode == AudioStreamWAV.LOOP_FORWARD
		and music.loop_end == roundi(music.get_length() * music.mix_rate),
		"battle starts a full-length loop for the chosen ground"
	)
	scene.game.toggle_pause()
	_check(scene.sound_bank._music.stream == music, "pausing preserves the battle track")
	scene.game.toggle_pause()
	_check(scene.progress.has_weapon("sling"), "starter weapon is recorded through the start checkpoint")
	var position: Vector2 = scene.game.player.position
	scene.game.impact.emit(position, -1, true)
	scene.arena.tick(0.02)
	_check(scene.arena._shake_offset.is_zero_approx(), "shake setting blocks impact movement")
	scene.arena.set_screen_shake(true)
	scene.game.impact.emit(position, -1, true)
	scene.arena.tick(0.02)
	_check(not scene.arena._shake_offset.is_zero_approx() and scene.game.player.position == position, "shake moves the drawing only")
	scene.arena.tick(0.2)
	_check(scene.arena._shake_offset.is_zero_approx(), "shake returns to rest")

	for frame in range(90):
		scene.game.step(1.0 / 60.0, Vector2.ZERO)
	_check(scene.progress.has_beast(String(Catalog.enemy(0).id)), "real beast spawn registers an encounter")
	scene.game.player.invincible = 0.0
	scene.game._injure(7, Vector2.ZERO, Catalog.EnemyKind.BOAR)
	scene.game.kills = 9
	scene.game._finish(Combat.Phase.LOST, &"lose")
	_check("Boar −7" in scene.get_node("%ResultDamage").text, "localized result names the damage source and actual health lost")
	older_view.discover_beast(String(Catalog.enemy(1).id))
	older_view.flush_discoveries()
	var reopened := Progress.new()
	reopened.load_from(scene.profile_path)
	var recent := reopened.recent_hunts()
	_check(reopened.run_count == 4 and reopened.clear_count == 1 and recent.size() == 1, "journal addition preserves the prior totals")
	if not recent.is_empty():
		_check(recent[0].hunter == "slinger" and recent[0].region == "dry_valley" and recent[0].wave == 1 and recent[0].kills == 9 and not recent[0].won, "recent record stores stable hunter and ground IDs and the outcome")
		var trial: Dictionary = recent[0].get("playtest", {})
		_check(
			is_equal_approx(float(trial.get("battle_seconds", -1)), 1.5)
			and trial.get("complete_clock") == true and trial.get("shop_seconds") == 0
			and trial.get("loadout") == [{"id": "sling", "level": 1}]
			and trial.get("damage", {}).get(Catalog.EnemyKind.BOAR) == 7,
			"recent record restores the active clock, loadout and damage after storage reload"
		)
	_check(
		reopened.has_beast(String(Catalog.enemy(0).id))
		and reopened.has_beast(String(Catalog.enemy(1).id))
		and reopened.has_weapon("sling"),
		"discoveries from both views persist alongside the later run"
	)
	scene.progress.record_result(scene.game)
	_check(scene.progress.recent_hunts().size() == 1 and scene.progress.run_count == 4, "retrying the same result does not duplicate the record")

	scene.get_node("%ChooseHunter").pressed.emit()
	_check(scene.game.phase == Combat.Phase.TITLE and scene.hunter_select.visible, "can choose a different hunter after saving the result")
	_press_joy(JOY_BUTTON_B)
	home.get_node("%OpenJournal").pressed.emit()
	_check(journal._list.get_item_text(0) == "Boar", "encounter appears localized in the journal")
	scene.progress.discover_beast("turning_croc")
	scene.progress.discover_beast("elite_hornback")
	journal._tabs[0].pressed.emit()
	for index in range(journal._list.item_count):
		if journal._list.get_item_text(index) == "Twohorn":
			journal._show_entry(index)
			_check("frontal sweep warning" in journal._details.text and "pierce its front armor" in journal._details.text,
				"the armor encounter teaches both dodging the sweep and piercing the guard")
		if journal._list.get_item_text(index) == "Mudbreaker Croc":
			journal._show_entry(index)
			break
	_check("dodge sideways" in journal._details.text.to_lower() and "tail" in journal._details.text,
		"regional counterplay uses the localized landing and sweep advice")
	journal._tabs[2].pressed.emit()
	_check(journal._list.item_count == Catalog.REGIONS.size() + 1 and "1 Clears" in journal._summary.text, "record tab presents each ground and recent hunts")
	journal._show_entry(Catalog.REGIONS.size())
	_check("9 Beasts Defeated" in journal._details.text, "record details contain the real kill count")
	_check("0:01" in journal._details.text and "Boar −7" in journal._details.text, "localized history renders the recorded time and damage")
	_press_joy(JOY_BUTTON_B)
	home.get_node("%OpenSettings").pressed.emit()
	home.get_node("%Chinese").pressed.emit()
	_check(TranslationServer.get_locale() == "zh_CN" and scene.home.get_node("%CampBest").text.begins_with("最高击倒"), "switching back regenerates formatted Chinese text")
	scene._start_game()
	var loaded_id: String = scene.game.run_id
	scene._confirm_start(0)
	_check(scene._confirmed_action.is_valid(), "a new hunt asks before replacing the existing checkpoint")
	var newer_hunt: Dictionary = scene.game.snapshot()
	newer_hunt.run_id = "separate-window-run"
	_check(Store.save(scene.hunt_path, newer_hunt) == OK, "another window updates the active checkpoint")
	scene._confirmation.hide()
	scene._run_confirmed_action()
	await process_frame
	_check(
		scene.game.run_id == loaded_id and Store.read(scene.hunt_path) == newer_hunt and scene._confirmed_action.is_valid(),
		"an earlier confirmation cannot replace a checkpoint created by another window"
	)
	scene._confirmation.hide()
	scene._confirmation.canceled.emit()
	scene._request_quit(true)
	_check(not scene._quitting and Store.read(scene.hunt_path) == newer_hunt, "stale save-and-quit preserves the newer hunt")
	scene._abandon_hunt()
	_check(Store.read(scene.hunt_path) == newer_hunt, "stale end-hunt preserves the newer hunt")
	scene._resume_hunt()
	_check(scene.game.run_id == newer_hunt.run_id and scene._save_checkpoint() == OK, "resuming takes ownership of the latest checkpoint")
	_verify_result_recovery(scene, test_path + "-recovery")
	_verify_finished_checkpoint(scene)
	await _verify_result_report(scene)
	await _verify_opening_refresh_control(scene)
	await _verify_wave_briefing(scene)
	await _verify_hunter_effect_layout(scene)
	await _verify_battlefield_fit(scene)
	scene.sound_bank.set_volume(0)
	scene.sound_bank.set_music_volume(0)
	await create_timer(0.3).timeout
	for path in [scene.hunt_path, scene.profile_path, scene.score_path, scene.preferences_path, scene.tutorial_path]:
		Store.clear(path)
	print("Release feature checks: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _verify_settings_retry(scene: Control) -> void:
	var home = scene.home
	var locked := Store.begin_update(scene.preferences_path) == OK
	_check(locked, "prepares an unavailable settings file")
	if not locked:
		return
	home.get_node("%ScreenShake").grab_focus()
	_press_joy(JOY_BUTTON_A)
	await process_frame
	var settings := ConfigFile.new()
	_check(
		home._settings_save_retry.is_visible_in_tree() and tr("设置未保存。") == "Settings could not be saved."
		and scene._screen_shake and settings.load(scene.preferences_path) == OK
		and not settings.get_value("display", "screen_shake", true),
		"a blocked settings write explains the unsaved change and leaves the previous file intact"
	)
	Store.end_update(scene.preferences_path)
	home._settings_save_retry.grab_focus()
	_press_joy(JOY_BUTTON_A)
	_check(
		not home._settings_save_retry.is_visible_in_tree() and home._settings_back.has_focus(),
		"retry saves the pending setting and restores focus when its button disappears"
	)
	_check(settings.load(scene.preferences_path) == OK and settings.get_value("display", "screen_shake", false), "retry persists the current value")
	home.get_node("%ScreenShake").grab_focus()
	_press_joy(JOY_BUTTON_A)


func _verify_result_recovery(scene: Control, folder: String) -> void:
	var old_path: String = scene.profile_path
	var profile_path := folder.path_join("progress.cfg")
	scene.profile_path = profile_path
	scene.progress.load_from(profile_path)
	var encounter := String(Catalog.enemy(0).id)
	scene.progress.discover_beast(encounter)

	var saved := Store.read(scene.hunt_path)
	scene.game.wave = scene.game.wave_count() - 1
	scene.game._finish(Combat.Phase.WON, &"win")
	_check(scene.progress.last_save_error != OK and scene.progress.run_count == 0, "a failed result write leaves the confirmed totals unchanged")
	scene.get_node("%ReturnHome").pressed.emit()
	_check(scene.game.phase == Combat.Phase.WON and saved == Store.read(scene.hunt_path), "return home keeps an unsaved victory and its checkpoint")

	_check(DirAccess.make_dir_absolute(folder) == OK, "restores access to the profile directory")
	var other := Progress.new()
	other.load_from(profile_path)
	var other_game := Combat.new()
	other_game.start(0, 1)
	other_game.wave = other_game.wave_count() - 1
	other_game._finish(Combat.Phase.WON, &"win")
	other.record_result(other_game)
	_check(other.last_save_error == OK and other.has_cleared(1, 0), "another window saves its result before the first retries")

	scene.get_node("%ReturnHome").pressed.emit()
	_check(scene.game.phase == Combat.Phase.TITLE and Store.read(scene.hunt_path).is_empty(), "return home finishes the recovered result and removes its checkpoint")
	other.load_from(profile_path)
	_check(
		other.run_count == 2 and other.clear_count == 2 and other.recent_hunts().size() == 2
		and other.has_cleared(0, 0) and other.has_cleared(1, 0) and other.has_beast(encounter),
		"the recovered save preserves both victories and pending discoveries"
	)
	other.record_result(other_game)
	_check(other.run_count == 2, "synchronizing an already saved result remains idempotent")
	Store.clear(profile_path)
	DirAccess.remove_absolute(folder)
	scene.profile_path = old_path


func _verify_finished_checkpoint(scene: Control) -> void:
	scene.progress.load_from(scene.profile_path)
	scene._confirm_start(0)
	var game: Combat = scene.game
	var checkpoint := Store.read(scene.hunt_path)
	var locked := Combat.is_valid_snapshot(checkpoint) and Store.begin_update(scene.hunt_path) == OK
	_check(locked, "locks the active checkpoint while the result is recorded")
	if not locked:
		return
	game.wave = game.wave_count() - 1
	game._finish(Combat.Phase.WON, &"win")
	scene.get_node("%ReturnHome").pressed.emit()
	_check(
		scene.progress.has_recorded_result(checkpoint.run_id) and not scene.home._continue.visible
		and Store.read(scene.hunt_path) == checkpoint,
		"the completed hunt can return home while its old checkpoint remains unavailable for deletion"
	)
	Store.end_update(scene.hunt_path)
	scene._resume_hunt()
	_check(
		game.phase == Combat.Phase.TITLE and not scene.home._continue.visible and Store.read(scene.hunt_path).is_empty(),
		"an outdated Continue action clears the completed checkpoint without replaying the result"
	)

	scene._confirm_start(0)
	scene._save_and_return()
	checkpoint = Store.read(scene.hunt_path)
	var other := Progress.new()
	other.load_from(scene.profile_path)
	var remote := Combat.new()
	var reopened: bool = remote.restore(checkpoint) and scene.home._continue.visible
	_check(reopened, "opens a second copy on the same active hunt")
	if not reopened:
		return
	remote._finish(Combat.Phase.LOST, &"lose")
	other.record_result(remote)
	_check(not scene.progress.has_recorded_result(checkpoint.run_id) and other.has_recorded_result(checkpoint.run_id), "the second copy records a result after the title was shown")
	scene.home._continue.pressed.emit()
	_check(
		game.phase == Combat.Phase.TITLE and not scene.home._continue.visible and Store.read(scene.hunt_path).is_empty(),
		"Continue checks the latest durable results before it restores the active hunt"
	)


func _verify_result_report(scene: Control) -> void:
	var game: Combat = scene.game
	var bounds := scene.get_node("%Result") as Control
	var title := scene.get_node("%ResultTitle") as Label
	var boss_health := scene.get_node("%ResultBossHealth") as Label
	var summary := scene.get_node("%ResultSummary") as Label
	var toggle := scene.get_node("%ResultReportToggle") as Button
	var details := scene.get_node("%ResultDetails") as ScrollContainer
	var report := scene.get_node("%ResultReport") as Label
	var return_home := scene.get_node("%ReturnHome") as Button
	var journal = scene.home.get_node("%Journal")
	var previous_size := root.size
	for fixture in [[Vector2i(720, 450), "en"], [Vector2i(720, 450), "zh_CN"], [Vector2i(1280, 720), "en"]]:
		root.size = fixture[0]
		scene._set_language(fixture[1])
		var context := str(fixture)
		scene._start_game(0, 3, 0)
		if scene.get_node("%HuntGuide").visible:
			scene.get_node("%GuideAction").pressed.emit()
		game.wave = game.wave_count() - 1
		game.weapons.assign(["axe_twin", "bramble_pod", "spear_heavy", "hammer_ripple"])
		game.weapon_levels.assign([3, 2, 3, 1])
		var boss_kind := int(game.region().boss)
		for kind in [-1, int(Catalog.EnemyKind.BOAR), int(Catalog.EnemyKind.RAPTOR), int(Catalog.EnemyKind.HORNBACK)]:
			game.damage_taken[kind] = 23 + kind
		game._trial.battle_seconds = 1020.0
		game._trial.stock_visits = 8
		game._trial.affordable_offers = 12
		for completed in [4, 8, 12]:
			game._trial.routes.append(game.region().routes[completed][0].id)
		var totals := {}
		for id in Catalog.WEAPONS:
			totals[id] = {"damage": 1234, "kills": 6}
		game._trial.weapon_output = totals
		game._spawn_enemy(game.player.position + Vector2(180, 0), boss_kind)
		var boss: Combat.Enemy = game.enemies.back()
		boss.hp = floori(boss.max_hp * 0.25)
		game.player.invincible = 0.0
		game._injure(game.player.max_hp + 100, Vector2.ZERO, boss_kind)
		await process_frame
		await process_frame
		var weapon := scene.tr(String(Catalog.WEAPONS.spear_heavy.name)) + scene.tr(" · %d 级") % 3
		_check(game.phase == Combat.Phase.LOST and title.text == scene.tr("狩猎结束")
			and boss_health.is_visible_in_tree() and ("%d/%d" % [boss.hp, boss.max_hp]) in boss_health.text
			and weapon in summary.text, context + " loss states how close the boss was and names the actual equipped level")
		_check(bounds.get_global_rect().encloses(summary.get_global_rect()) and bounds.get_global_rect().encloses(toggle.get_global_rect())
			and bounds.get_global_rect().encloses(return_home.get_global_rect()), context + " result content and actions fit the court")
		_press_joy(JOY_BUTTON_DPAD_DOWN)
		_check(toggle.has_focus(), context + " default result focus reaches the report by directional navigation")
		_press_joy(JOY_BUTTON_A)
		await process_frame
		await process_frame
		_check(details.is_visible_in_tree() and details.has_focus() and not summary.is_visible_in_tree()
			and bounds.get_global_rect().encloses(details.get_global_rect())
			and bounds.get_global_rect().encloses(return_home.get_global_rect()), context + " opens the report with equivalent reachable actions")
		_check(weapon in report.text and "17:00" in report.text and scene.tr("武器实战贡献") in report.text
			and scene.tr(String(game.region().routes[12][0].name)) in report.text,
			context + " report includes the actual runtime, upgrades, selected route and weapon output")
		_press_joy(JOY_BUTTON_DPAD_DOWN)
		await process_frame
		_check(details.scroll_vertical > 0 and details.has_focus(), context + " scrolling with a controller reveals offscreen stats")
		_press_joy(JOY_BUTTON_B)
		_check(not details.is_visible_in_tree() and toggle.has_focus(), context + " controller cancel restores focus")
		_press_key(KEY_ENTER)
		_check(details.is_visible_in_tree(), context + " keyboard opens the report")
		_press_key(KEY_ESCAPE)
		_check(not details.is_visible_in_tree() and toggle.has_focus(), context + " Escape closes the report")
		await process_frame
		_click_control(toggle)
		_check(details.is_visible_in_tree(), context + " mouse click opens the report")
		var live_report := report.text
		return_home.pressed.emit()
		var reloaded := Progress.new()
		reloaded.load_from(scene.profile_path)
		journal.present(reloaded)
		journal._show_tab(2)
		journal._show_entry(Catalog.REGIONS.size())
		_check(live_report in journal._details.text, context + " persisted journal shows the identical report")
		journal.hide()

	root.size = previous_size
	scene._start_game(0, 3, 0)
	game.wave = game.wave_count() - 1
	game._finish(Combat.Phase.WON, &"win")
	_check(not boss_health.is_visible_in_tree() and scene.get_node("%NextDifficulty").is_visible_in_tree(),
		"a victory has no remaining boss health and unlocks the next difficulty")
	return_home.pressed.emit()


func _verify_opening_refresh_control(scene: Control) -> void:
	var previous_size := root.size
	var previous_language := TranslationServer.get_locale()
	var camp = scene.camp
	root.size = Vector2i(720, 450)
	scene.home.hide()
	for language in ["zh_CN", "en"]:
		scene._set_language(language)
		var model := Combat.new()
		model.rng.seed = 46512
		model.start(0)
		model._enter_camp()
		camp.present(model)
		await process_frame
		await process_frame
		var stock := camp._stock as Control
		var refresh := stock.get_child(0).get_child(-1) as Button
		var note := stock.get_child(1) as Label
		var quote := model.refresh_quote()
		var id: String = model.offers[quote.reserved_index].id
		var caption := scene.tr("刷新会保留%s · 至少持有 %d 材料") % [scene.tr(Catalog.WEAPONS[id].name), quote.minimum_balance]
		_check(refresh.disabled and refresh.focus_mode == Control.FOCUS_NONE
			and note.text == caption and note.get_visible_line_count() == note.get_line_count(),
			language + " displays the protected weapon and required balance at the smallest window")
		var companion: Button = camp._offer_buttons[quote.reserved_index]
		var purchase := scene.tr("添置副武器 · %d 材料") % Combat.CAMP_SUPPLY
		var guide := stock.get_child(2) as Label
		_check(id == "axe" and model.materials == Combat.CAMP_SUPPLY
			and companion.has_focus() and companion.text == purchase
			and camp._stock_scroll.get_global_rect().encloses(companion.get_global_rect())
			and guide != null and guide.text == scene.tr("添置副武器后，两把武器会各自出手。")
			and camp._stock_scroll.get_global_rect().encloses(guide.get_global_rect()),
			language + " a zero-pickup slinger can find the complementary weapon with the default focus")
		var same_row: Button = camp._offer_buttons[0]
		_press_joy(JOY_BUTTON_DPAD_LEFT)
		_check(not same_row.disabled and same_row.has_focus(),
			language + " pressing left from the recommended weapon reaches the other affordable offer")
		_press_key(KEY_RIGHT)
		_check(companion.has_focus() and model.materials == Combat.CAMP_SUPPLY,
			language + " pressing right restores the recommendation without spending materials")
		_press_key(KEY_LEFT)
		_check(same_row.has_focus(), language + " keyboard left follows the same offer row")
		_press_joy(JOY_BUTTON_DPAD_RIGHT)
		_check(companion.has_focus(), language + " controller right follows the same offer row")
		model.materials = Combat.CAMP_SUPPLY - 1
		camp.present(model)
		companion = camp._offer_buttons[quote.reserved_index]
		_check(companion.disabled and companion.focus_mode == Control.FOCUS_NONE
			and companion.text == scene.tr("需 %d 材料") % Combat.CAMP_SUPPLY,
			language + " a short balance does not promote the offhand purchase")
		model.materials = int(quote.minimum_balance)
		camp.present(model)
		await process_frame
		await process_frame
		refresh = stock.get_child(0).get_child(-1) as Button
		_check(not refresh.disabled, language + " allows refresh at the quoted balance")
		_click_control(refresh)
		await process_frame
		await process_frame
		_check(model.materials == Combat.CAMP_SUPPLY and model.refresh_quote().is_empty()
			and model.offers.any(func(offer: Dictionary): return offer.id == id and not offer.purchased),
			language + " charges the fee once while leaving the protected purchase available")
		companion = camp._offer_buttons[model.opening_companion_offer()]
		_check(companion.has_focus() and companion.text == purchase,
			language + " refresh keeps the second weapon discoverable")
		var reopened := Combat.new()
		_check(reopened.restore(model.snapshot()), language + " reloads the real refreshed camp")
		model = reopened
		camp.present(model)
		companion = camp._offer_buttons[model.opening_companion_offer()]
		_check(companion.has_focus() and companion.text == purchase,
			language + " a resumed first camp keeps the second weapon discoverable")
		_press_joy(JOY_BUTTON_A)
		_check(model.weapons[0] == "sling" and model.weapons[1] == "axe" and model.materials == 0
			and model.opening_companion_offer() == -1,
			language + " the focused purchase equips the second weapon without replacing the starter")
		_check(model.continue_hunt(), language + " both weapons are ready at the next wave")
		model._spawn_enemy(model.player.position + Vector2.RIGHT * 84.0, Catalog.EnemyKind.ELITE_HORNBACK)
		model._fire(0.2)
		_check(model._weapon_cooldowns[0] > 0.0 and model._weapon_cooldowns[1] > 0.0,
			language + " both weapons actually attack after leaving camp")
	camp.hide()
	scene.home.show()
	root.size = previous_size
	scene._set_language(previous_language)


func _verify_wave_briefing(scene: Control) -> void:
	var previous_size := root.size
	var previous_language := TranslationServer.get_locale()
	var camp = scene.camp
	root.size = Vector2i(720, 450)
	scene.home.hide()
	for language in ["zh_CN", "en"]:
		scene._set_language(language)
		for difficulty in range(Combat.DIFFICULTY_COUNT):
			var model := Combat.new()
			model.rng.seed = 98212 + difficulty
			model.start(0, 3, difficulty)
			model._enter_camp()
			camp.present(model)
			var duration: int = [38, 41, 45][difficulty]
			var prefix := scene.tr("第 %d 波 · 坚持 %d 秒 · %s") % [2, duration, ""]
			_check(camp._summary.text.begins_with(prefix) and model.continue_hunt() and model.seconds_left == duration,
				language + " early camp duration is the same timer used by the selected difficulty")

		var game := Combat.new()
		game.rng.seed = 98213
		game.start(0, 3, 0)
		game.wave = 11
		game._enter_camp()
		game.materials = 100
		camp.present(game)
		_check(camp._summary.text == scene.tr("第 %d 波 · 坚持 %d 秒 · 先选路线") % [13, 75],
			language + " the route fork displays the upcoming wave and its duration")
		_check(game.choose_route(1), "chooses the Copper Lizard route")
		camp.present(game)
		var lizard := scene.tr("铜壳蜥")
		var without_breaker := scene.tr("%s收壳时全身防护。先清小兽，等亮环消失再打，或添置长矛、岩槌。") % lizard
		var with_breaker := scene.tr("%s收壳时全身防护。用长矛或岩槌的主攻击破甲。") % lizard
		_check(camp._wave_tactic.text == without_breaker,
			language + " Copper Lizards take priority over regular armored beasts in the next-wave advice")
		_check(game.offers[0].id == "hammer", "the tested route advertises a real maul")
		camp._offer_buttons[0].pressed.emit()
		_check(game.weapons[1] == "hammer" and camp._wave_tactic.text == with_breaker,
			language + " buying an armor breaker immediately updates the counterplay")
		_check(game.continue_hunt() and game.seconds_left == 75.0, "the routed wave runs for the advertised time")
		game._enter_camp()
		camp.present(game)
		await process_frame
		await process_frame
		var boss := scene.tr(String(Catalog.enemy(int(game.region().boss)).name))
		_check(camp._wave_tactic.is_visible_in_tree() and camp._wave_tactic.text == with_breaker
			and camp._boss_briefing.is_visible_in_tree()
			and camp._boss_briefing.text.begins_with(scene.tr("首领预告 · %s · %s") % [boss, ""]),
			language + " the wave-fourteen tactic remains visible together with the future boss")
		_check(camp.get_global_rect().encloses(camp._footer.get_global_rect())
			and camp._wave_tactic.get_line_count() == camp._wave_tactic.get_visible_line_count(),
			language + " the full briefing and purchase footer fit the smallest window")

		var refit := Combat.new()
		refit.rng.seed = 97504
		refit.start(0, 3)
		refit.wave = 13
		refit.materials = 160
		refit._enter_camp()
		camp.present(refit)
		await process_frame
		await process_frame
		var counter_index := refit.armor_refit_offer()
		_check(counter_index >= 0, language + " late volcano stock offers a real armor counter")
		if counter_index >= 0:
			var counter_button: Button = camp._offer_buttons[counter_index]
			var labels := counter_button.get_parent().find_children("*", "Label", true, false)
			var marker := "Counters armored elites" if language == "en" else "应对厚甲精英"
			_check(labels.any(func(label: Label): return label.text == marker and label.is_visible_in_tree())
				and not counter_button.disabled and camp.get_global_rect().encloses(camp._footer.get_global_rect()),
				language + " the purchasable card names its purpose and fits the smallest window")
		game.wave = 14
		camp.present(game)
		_check(camp._summary.text == scene.tr("首领 · %s") % boss and not camp._wave_tactic.visible,
			language + " the boss camp replaces the survival timer with the boss objective")

	camp.hide()
	scene.home.show()
	root.size = previous_size
	scene._set_language(previous_language)


func _verify_hunter_effect_layout(scene: Control) -> void:
	var previous_size := root.size
	var previous_language := TranslationServer.get_locale()
	var court: Control = scene.arena
	var indicator: Control = scene.get_node("%HunterEffect")
	var label: Label = scene.get_node("%HunterEffectLabel")
	var icon: TextureRect = scene.get_node("%HunterEffectMark")
	var equipment: Control = scene.get_node("%Equipped")
	var hint: Label = scene.get_node("%AutoFire")
	var game: Combat = scene.game
	var hunter_index := Catalog.HUNTERS.find_custom(func(hunter: Dictionary) -> bool: return hunter.id == "herbalist")
	for window_size in [Vector2i(720, 450), Vector2i(1280, 720)]:
		root.size = window_size
		game.start(hunter_index, 2)
		await process_frame
		await process_frame
		var initial_court := court.get_global_rect()
		_check(not indicator.visible, "the hunt opens with no stale status")
		game._enter_camp()
		game.player.hp = 50
		game.materials = 30
		_check(game.heal() and game.continue_hunt(), "paying for a heal arms the next wave's contact guard")
		for language in ["zh_CN", "en"]:
			scene._set_language(language)
			await process_frame
			await process_frame
			var context := "%s %s" % [window_size, language]
			var expected := "Contact Guard Ready" if language == "en" else "接触减伤已备好"
			_check(indicator.is_visible_in_tree() and label.text == expected and icon.texture == Ui.icon(&"shield"),
				context + " shows the real guard state with its localized label and icon")
			_check(court.get_global_rect().is_equal_approx(initial_court)
				and not indicator.get_global_rect().intersects(equipment.get_global_rect())
				and not indicator.get_global_rect().intersects(hint.get_global_rect()),
				context + " fits the status beside equipment and the footer hint without moving the arena")
		game.player.invincible = 0.0
		game._injure(20, Vector2.ZERO, Catalog.EnemyKind.BOAR, true)
		scene._sync_hud()
		_check(not indicator.visible, "spending the contact guard clears the live status")
	root.size = previous_size
	scene._set_language(previous_language)


func _verify_battlefield_fit(scene: Control) -> void:
	var original_size := root.size
	var original_language := TranslationServer.get_locale()
	var arena: Control = scene.arena
	var timer: Label = scene.time_label
	var original_font_size := timer.get_theme_font_size(&"font_size")
	var game: Combat = scene.game
	game.start(2)
	game.wave = game.wave_count() - 1
	game._begin_wave(false, false)
	scene._sync_hud()
	await process_frame
	await process_frame
	var boss: Combat.Enemy = game.enemies.front()
	var field_size := Vector2(1240.0, 620.0)
	var old_arena_size := arena.size
	var hunter_position := game.player.position
	var boss_position := boss.position
	var at := Vector2(940, 310)
	var zone := Combat.Zone.new(at, Catalog.WEAPONS.bramble, 1, 0.0)
	game.zones.append(zone)
	timer.add_theme_font_size_override(&"font_size", original_font_size + 18)
	for fixture in [[Vector2i(720, 450), "zh_CN"], [Vector2i(1440, 900), "en"]]:
		root.size = fixture[0]
		scene._set_language(fixture[1])
		await process_frame
		await process_frame
		_check(game.size == field_size and game.player.position == hunter_position
			and boss.position == boss_position and zone.position == at,
			"the boss HUD and window keep world coordinates fixed in %s" % fixture[1])
		_check(not arena.size.is_equal_approx(old_arena_size)
			and is_equal_approx(arena.size.aspect(), field_size.aspect()),
			"the visible arena fits the available space without stretching the hunt")
	timer.add_theme_font_size_override(&"font_size", original_font_size)
	root.size = original_size
	scene._set_language(original_language)
	game.return_to_title()


func _verify_catalog() -> void:
	var keys := PackedStringArray()
	for hunter in Catalog.HUNTERS:
		keys.append(String(hunter.name))
		keys.append(String(hunter.description))
	for group in [Catalog.WEAPONS, Catalog.ITEMS]:
		for value in group.values():
			keys.append(String(value.name))
			keys.append(String(value.description))
	for index in range(Catalog.enemy_count()):
		keys.append(String(Catalog.enemy(index).name))
	for region in Catalog.REGIONS:
		keys.append(String(region.name))
		keys.append(String(region.description))
		for routes in region.routes.values():
			for route in routes:
				keys.append(String(route.name))
				keys.append(String(route.approach))
	for key in keys:
		_check(TranslationServer.translate(key) != key, "English catalog translation for " + key)
	var glyphs := {}
	for id: String in Catalog.ITEMS:
		var texture := Ui.icon(StringName("item_" + id))
		if texture == null:
			_check(false, id + " has a camp item glyph")
			continue
		var signature := texture.get_image().get_data().hex_encode().sha256_text()
		_check(not glyphs.has(signature), id + " has a distinct camp item glyph")
		glyphs[signature] = id


func _verify_boss_briefings(scene: Control) -> void:
	scene.hunter_select.present(scene.progress)
	var model := Combat.new()
	for region in range(Catalog.REGIONS.size()):
		scene.hunter_select._regions[region].pressed.emit()
		var boss := Catalog.enemy(int(Catalog.REGIONS[region].boss))
		var name := TranslationServer.translate(String(boss.name))
		_check(name in scene.hunter_select._boss_name.text, "boss name is visible when selecting " + str(region))
		_check(scene.progress.region_available(region) and not scene.hunter_select._start.disabled,
			"normal difficulty is available from the picker on every ground")
		_check(scene.hunter_select._region_preview.region_index == region,
			"the selected hunting ground shows its own preview")

		model.start(0, region)
		model.phase = Combat.Phase.CAMP
		model.wave = model.wave_count() - 5
		scene.camp.present(model)
		_check(not scene.camp._boss_briefing.visible, "boss briefing waits until the last three camps")
		model.wave += 1
		scene.camp.present(model)
		var advice := TranslationServer.translate(Ui.BOSS_GUIDANCE[boss.boss_pattern])
		_check(scene.camp._boss_briefing.visible and name in scene.camp._boss_briefing.text and advice in scene.camp._boss_briefing.text, "the camp gives localized dodging guidance for the selected boss")
		model.wave = model.wave_count() - 2
		scene.camp.present(model)
		_check(name in scene.camp._summary.text and advice == scene.camp._boss_briefing.text, "the final camp shows the boss and a single copy of its advice")
	scene.hunter_select.hide()
	scene.camp.hide()


func _verify_route_cache_layout(scene: Control) -> void:
	var previous_size := root.size
	root.size = Vector2i(720, 450)
	scene.home.hide()
	var model := Combat.new()
	model.rng.seed = 3912
	model.start(0, 3, 2)
	model.wave = 11
	model.weapons.assign(["sling", "axe", "spear", "dart"])
	model.weapon_levels.fill(3)
	model.owned_items.assign(["trail_stone", "ember_purse"])
	model.materials = 70
	model._rebuild_stats()
	model._enter_camp()
	var camp = scene.camp
	camp.present(model)
	camp.show_save_error("进度未保存，请重试保存。")
	await process_frame
	await process_frame

	var route_buttons: Array[Node] = camp._stock.find_children("*", "Button", true, false)
	_check(root.size == Vector2i(720, 450) and route_buttons.size() == 2, "both Volcano route choices are laid out at minimum window size")
	if route_buttons.size() == 2:
		var first := route_buttons[0] as Button
		var second := route_buttons[1] as Button
		var bounds: Rect2 = camp.get_global_rect()
		var briefings := first.get_parent().find_children("*", "Label", false, false)
		var preview := "\n".join(briefings.map(func(label: Label): return label.text))
		_check("Field Cache Each Wave" in preview and "Trail Marker" in preview, "the route fixture shows both field rewards")
		_check(bounds.encloses(first.get_global_rect()) and bounds.encloses(second.get_global_rect())
			and bounds.encloses(camp._footer.get_global_rect()), "route cache and Trail Marker leave both choices and footer entirely visible")
		_check(first.has_focus(), "first route has initial focus")
		_press_key(KEY_RIGHT)
		_check(second.has_focus(), "keyboard reaches the other route")
		var save_button := camp._footer.get_child(2) as Button
		var steps_to_footer := 0
		for _step in range(camp._footer.get_child_count()):
			if save_button.has_focus():
				break
			_press_key(KEY_TAB)
			steps_to_footer += 1
		_check(save_button.has_focus(), "keyboard can continue to the footer before choosing")
		for _step in range(steps_to_footer):
			_press_key(KEY_TAB, true)
		_press_joy(JOY_BUTTON_DPAD_LEFT)
		_check(first.has_focus(), "pad returns to the route with the cache")
		_press_joy(JOY_BUTTON_A)
		await process_frame
		await process_frame
		_check(model.route_options.is_empty() and "Field Cache" in camp._summary.text
			and bounds.encloses(camp._footer.get_global_rect()), "pad chooses the cache route and the shop footer stays visible")
		var shop_scroll := camp._stock.get_parent() as ScrollContainer
		_check(model.offers.size() == Combat.OFFER_COUNT and shop_scroll.get_v_scroll_bar().visible,
			"four offers overflow the stock panel without clipping the footer")
		var continue_button := camp._footer.get_child(3) as Button
		for _step in range(12):
			if continue_button.has_focus():
				break
			_press_key(KEY_TAB)
		_check(not continue_button.disabled and continue_button.has_focus(), "keyboard can reach Continue after choosing the route")

		var long_offers := model.offers.duplicate(true)
		_check(model.continue_hunt(), "starts the route to reach the next camp with a Trail Marker receipt")
		model._route_target_kills = Combat.ROUTE_CHALLENGE_KILLS
		model._enter_camp()
		model.offers.assign(long_offers)
		camp.present(model)
		await process_frame
		await process_frame
		var shop_buttons: Array[Node] = camp._stock.find_children("*", "Button", true, false)
		_check(shop_buttons.size() == Combat.OFFER_COUNT + 1 and bounds.encloses(camp._footer.get_global_rect()),
			"the Trail Marker receipt and boss briefing keep the footer outside the stock scroll")
		if shop_buttons.size() == Combat.OFFER_COUNT + 1:
			var hidden_buy := shop_buttons[3] as Button
			_check(hidden_buy.get_global_rect().position.y >= shop_scroll.get_global_rect().end.y, "a lower purchase starts fully below the viewport")
			_press_joy(JOY_BUTTON_DPAD_DOWN)
			await process_frame
			_check(hidden_buy.has_focus() and shop_scroll.get_global_rect().encloses(hidden_buy.get_global_rect()),
				"pad down scrolls an entirely hidden purchase into view")

	camp.show_save_error("")
	camp.hide()
	scene.home.show()
	root.size = previous_size


func _verify_shop_focus_layout(scene: Control) -> void:
	var previous_size := root.size
	var previous_language := TranslationServer.get_locale()
	scene.home.hide()
	var camp = scene.camp
	for fixture in [
		[Vector2i(720, 450), "en"], [Vector2i(720, 450), "zh_CN"],
		[Vector2i(1200, 750), "zh_CN"], [Vector2i(1280, 720), "en"],
	]:
		root.size = fixture[0]
		scene._set_language(fixture[1])
		var context := "%s %s" % [str(fixture[0]), fixture[1]]
		var model := Combat.new()
		model.rng.seed = 8621
		model.start(0, 3, 2)
		model.wave = 14
		model.weapons.fill("bramble_root")
		model.weapon_levels.fill(1)
		model.owned_items.assign(["thorn_knot", "honey_pouch", "rock_salt", "bone_edge", "binding", "ember_purse", "trail_stone"])
		model._rebuild_stats()
		model.materials = 200
		model._enter_camp()
		model.offers.assign([
			{"id": "hammer_ripple", "kind": "weapon", "price": 24, "purchased": false},
			{"id": "axe_twin", "kind": "weapon", "price": 19, "purchased": false},
			{"id": "spear_heavy", "kind": "weapon", "price": 22, "purchased": false},
			{"id": "bitter_leaves", "kind": "item", "price": 13, "purchased": false},
		])
		camp.present(model)
		camp.show_save_error("进度未保存，请重试保存。")
		await process_frame
		await process_frame
		var equipment: ScrollContainer = camp._equipment_scroll
		var stock: ScrollContainer = camp._stock_scroll
		_check(equipment.is_ancestor_of(camp._gear) and equipment.is_ancestor_of(camp._inventory)
			and equipment.size.y >= 220 and camp.get_global_rect().encloses(camp._footer.get_global_rect()),
			context + " keeps the equipment and items in one usable scroll, with the footer reachable")
		_press_joy(JOY_BUTTON_DPAD_DOWN)
		_check(camp._offer_buttons[2].has_focus(), context + " reaches the second row with a controller")
		_press_joy(JOY_BUTTON_A)
		_check(camp._replacement == 2 and not model.offers[2].purchased, context + " opens replacement without spending")
		_press_joy(JOY_BUTTON_B)
		await process_frame
		await process_frame
		var offer: Button = camp._offer_buttons[2]
		_check(offer.has_focus() and stock.get_global_rect().encloses(offer.get_global_rect()),
			context + " cancel returns to the original offer and reveals the entire button")
		_press_joy(JOY_BUTTON_DPAD_RIGHT)
		await process_frame
		var item: Button = camp._offer_buttons[3]
		var item_mark := (item.get_parent().get_child(0).get_child(0) as TextureRect).texture
		var balance := model.materials
		_click_control(item)
		await process_frame
		await process_frame
		offer = camp._offer_buttons[2]
		_check(model.offers[3].purchased and model.materials == balance - 13 and camp._offer_buttons[3].disabled
			and offer.has_focus() and stock.get_global_rect().encloses(offer.get_global_rect()),
			context + " a mouse click buys the item once and keeps the next purchase on the same row")
		var owned_mark := camp._inventory.get_child(-1).get_child(0) as TextureRect
		_check(owned_mark.texture == item_mark and owned_mark.texture == Ui.icon(&"item_bitter_leaves"),
			context + " preserves the item's glyph from the shop card to the inventory")
		model.materials = 30
		model.offers[2].price = 99
		model.offers[3] = {"id": "bone_cup", "kind": "item", "price": 13, "purchased": false}
		camp.present(model)
		await process_frame
		await process_frame
		_press_joy(JOY_BUTTON_DPAD_DOWN)
		_check(camp._offer_buttons[3].has_focus(), context + " reaches an affordable offer across the next row")
		await process_frame
		var affordable: Button = camp._offer_buttons[3]
		_check(stock.get_global_rect().encloses(affordable.get_global_rect()), context + " scrolls the focused offer into view")
		_press_joy(JOY_BUTTON_DPAD_UP)
		_check(camp._offer_buttons[1].has_focus(), context + " keeps the column when there is an affordable offer above")
		_press_joy(JOY_BUTTON_DPAD_DOWN)
		_press_joy(JOY_BUTTON_A)
		await process_frame
		await process_frame
		_check(model.offers[3].purchased and model.materials == 17,
			context + " confirms the focused purchase after skipping the unavailable offer")
		var next: Button = camp._footer.get_child(-1)
		_press_joy(JOY_BUTTON_DPAD_RIGHT)
		_check(next.has_focus(), context + " reaches Continue Hunting when every offer is unavailable")
		_press_joy(JOY_BUTTON_A)
		_check(model.phase == Combat.Phase.PLAY, context + " begins the next wave with the controller")
	camp.show_save_error("")
	camp.hide()
	scene.home.show()
	root.size = previous_size
	scene._set_language(previous_language)
	await process_frame


func _click_control(control: Control) -> void:
	var position := root.get_final_transform() * control.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _verify_hunter_previews(scene: Control) -> void:
	var picker = scene.hunter_select
	scene.home.get_node("%Start").pressed.emit()
	await process_frame
	_check("Available from the start" in picker._hunter_detail.text and not picker._start.disabled, "starter profile shows availability")
	_check(picker._tile_models.size() == Catalog.HUNTERS.size() and picker._hunter_preview.hunter_index == 0,
		"the roster and selected starter both show the game model")
	_press_joy(JOY_BUTTON_DPAD_RIGHT)
	for _row in range(3):
		_press_joy(JOY_BUTTON_DPAD_DOWN)
		await process_frame
	_press_joy(JOY_BUTTON_A)
	await process_frame
	var hunter: Dictionary = Catalog.HUNTERS[9]
	var weapon: Dictionary = Catalog.WEAPONS[hunter.weapon]
	var details: String = picker._hunter_detail.text
	_check(picker.selected_hunter == 9 and picker._start.disabled, "pad reaches the locked hunter and leaves the start button disabled")
	_check(picker._hunter_preview.hunter_index == 9 and picker._tile_locks[9].visible,
		"locked characters show their own game model and lock state")
	_check("Starts with %s" % TranslationServer.translate(weapon.name) in details and "Passive · %s" % TranslationServer.translate(hunter.description) in details,
		"locked hunter shows the localized starting weapon and passive")
	_check("Trade-off ·" in details and scene.progress.hunter_hint(9) in details, "locked hunter shows the trade-off and actual unlock condition")
	var last_tile: Button = picker._choices.back()
	last_tile.grab_focus()
	_press_joy(JOY_BUTTON_DPAD_RIGHT)
	_check(last_tile.has_focus(), "right at the edge of the roster skips a disabled Start")
	_press_key(KEY_DOWN)
	_check(picker._back.has_focus(), "keyboard down from the final roster row reaches the available footer action")
	_press_joy(JOY_BUTTON_DPAD_UP)
	_check(picker._choices[9].has_focus(), "up from Back returns to the previewed hunter")
	var previous_size := root.size
	root.size = Vector2i(720, 450)
	for language in ["en", "zh_CN"]:
		scene._set_language(language)
		for index in range(Catalog.HUNTERS.size()):
			picker._choices[index].pressed.emit()
			await process_frame
			await process_frame
			var caption: Label = picker._tile_names[index]
			var font := caption.get_theme_font(&"font")
			var font_size := caption.get_theme_font_size(&"font_size")
			var full_width := font.get_string_size(caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var lines := caption.get_line_count()
			var portrait: Control = picker._tile_models[index]
			var caption_area := caption.get_parent() as Control
			_check(lines == caption.get_visible_line_count()
				and (full_width <= caption.size.x + 0.5 or lines > 1)
				and caption_area.get_global_rect().encloses(caption.get_global_rect())
				and portrait.get_global_rect().end.y <= caption.get_global_rect().position.y,
				"%s roster caption shows the full name in %s (%d lines, %.1f px of %.1f px)" % [
					Catalog.HUNTERS[index].id, language, lines, full_width, caption.size.x,
				])
			if index == 4:
				var spear: Dictionary = Catalog.WEAPONS.spear
				var price := "%s %d" % [TranslationServer.translate(spear.name), spear.price]
				_check(price in picker._hunter_detail.text, "Hide Worker shows the real first-camp piercing option and price")
			var profile: Label = picker._hunter_detail
			_check(profile.get_line_count() == profile.get_visible_line_count()
				and picker.get_global_rect().encloses(profile.get_global_rect())
				and picker.get_global_rect().encloses(picker._start.get_global_rect()),
				"%s preview fits at minimum size in %s (%d/%d lines, profile %s, action %s, picker %s)" % [
					Catalog.HUNTERS[index].id, language, profile.get_visible_line_count(), profile.get_line_count(),
					profile.get_global_rect(), picker._start.get_global_rect(), picker.get_global_rect(),
				])
			if language == "en":
				_verify_preview_attack(picker._hunter_preview, index)
	_check(scene.game.phase == Combat.Phase.TITLE and scene.game != picker._hunter_preview.game,
		"the roster's isolated attacks do not start a hunt or change the active combat model")
	root.size = previous_size
	scene._set_language("en")
	picker._choices[0].pressed.emit()
	picker._difficulties[2].pressed.emit()
	picker._choices[2].grab_focus()
	_press_key(KEY_RIGHT)
	_check(picker._start.disabled and picker._choices[2].has_focus(), "locked difficulty also keeps focus on the roster")
	picker._difficulties[0].pressed.emit()
	_press_key(KEY_RIGHT)
	_check(not picker._start.disabled and picker._start.has_focus(), "selecting an available difficulty restores the Start route")
	picker._choices[9].pressed.emit()
	_press_joy(JOY_BUTTON_B)
	_check(scene.home.visible and not picker.visible, "pad cancel returns from the locked profile to the home screen")


func _verify_preview_attack(preview: HunterPreview, index: int) -> void:
	var id := String(Catalog.HUNTERS[index].weapon)
	var mode := String(Catalog.WEAPONS[id].mode)
	var projectile := false
	var zone_flight := false
	var landed_zone := false
	var melee := false
	var effects_fit := true
	var field := Rect2(Vector2.ZERO, preview.game.size).grow(-2.0)
	preview.set_physics_process(false)
	for step in range(180):
		preview._physics_process(1.0 / 60.0)
		projectile = projectile or not preview.game.projectiles.is_empty()
		melee = melee or not preview._swings.is_empty()
		for swing in preview._swings:
			for end in HunterPreview.swing_trace(swing.kind, swing.radius, swing.arc, 1.0):
				effects_fit = effects_fit and field.has_point(swing.position + end.rotated(swing.angle))
		for zone in preview.game.zones:
			zone_flight = zone_flight or zone.flight_left > 0.0
			landed_zone = landed_zone or zone.flight_left <= 0.0
			var extent := Vector2.ONE * zone.radius
			effects_fit = effects_fit and field.encloses(Rect2(zone.position - extent, extent * 2.0))
	preview.set_physics_process(true)
	var effect := projectile if mode == "projectile" else (zone_flight and landed_zone if mode == "zone" else melee)
	_check(preview.game.selected_hunter == index and preview.game.weapons[0] == id and effect and preview.game.kills > 0,
		id + " previews the equipped starter's actual attack and a target defeat")
	_check(effects_fit, id + " keeps the melee trace or landed area inside the preview")


func _verify_resource_sale(scene: Control) -> void:
	var model := Combat.new()
	model.start()
	model._enter_camp()
	model.weapons.assign(["sling", "axe", "spear", "dart"])
	model.weapon_levels.fill(1)
	for id in Catalog.ITEMS:
		if not Combat.is_resalable_resource(id) and not Combat.is_consumable_item(id):
			model.owned_items.append(id)
		if model.owned_items.size() == 19:
			break
	model.materials = 30
	model.offers.assign([
		{"id": "material_bag", "kind": "item", "price": 7, "purchased": false},
		{"id": "rock_salt", "kind": "item", "price": 8, "purchased": false},
		{"id": "axe", "kind": "weapon", "price": 6, "purchased": false},
	])
	_check(model.buy_offer(0) and model.buy_offer(1), "resource sale fixture buys two resources after 19 inventory rows")
	var balance := model.materials
	var camp = scene.camp
	camp.present(model)
	await process_frame
	var buy_button := root.gui_get_focus_owner()
	var sale_btn: Button = camp._resource_sell_buttons.get("material_bag")
	var second_sale: Button = camp._resource_sell_buttons.get("rock_salt")
	_check(sale_btn != null and second_sale != null, "inventory offers both resource sales")
	if sale_btn == null or second_sale == null:
		camp.hide()
		return
	var scroll: ScrollContainer = camp._equipment_scroll
	_check(sale_btn.get_global_rect().position.y >= scroll.get_global_rect().end.y, "initial resource sale is below the inventory viewport")
	_press_joy(JOY_BUTTON_DPAD_LEFT)
	await process_frame
	_check(sale_btn.has_focus() and scroll.scroll_vertical > 0 and scroll.get_global_rect().encloses(sale_btn.get_global_rect()), "pad left from Buy reveals a buried sale")
	_press_joy(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_check(second_sale.has_focus() and scroll.get_global_rect().encloses(second_sale.get_global_rect()), "pad down reveals the second sale")
	_press_joy(JOY_BUTTON_DPAD_UP)
	_check(sale_btn.has_focus(), "pad up returns to the first sale")
	_press_joy(JOY_BUTTON_DPAD_RIGHT)
	_check(buy_button.has_focus(), "pad right returns to the shop")
	_press_joy(JOY_BUTTON_DPAD_LEFT)
	_press_joy(JOY_BUTTON_B)
	_check(buy_button.has_focus(), "pad cancel also leaves the resource list")
	_press_joy(JOY_BUTTON_DPAD_LEFT)
	_press_joy(JOY_BUTTON_A)
	await process_frame
	var dialog: ConfirmationDialog = camp._sell_dialog
	var refund := model.resource_sell_value("material_bag")
	_check(dialog.visible and "Sell 1" in dialog.dialog_text and "Balance After Trade %d" % (balance + refund) in dialog.dialog_text,
		"opening the sale quotes one unit and the resulting balance")
	_press_joy(JOY_BUTTON_B)
	await process_frame
	_check(not dialog.visible and sale_btn.has_focus() and model.materials == balance, "pad cancel restores focus without changing the balance")
	_press_joy(JOY_BUTTON_A)
	await process_frame
	_press_joy(JOY_BUTTON_A)
	await process_frame
	_check(not dialog.visible and model.materials == balance + refund and "material_bag" not in model.owned_items, "pad confirm sells exactly one at the shown price")
	_check(model.offers[0].purchased and not camp._resource_sell_buttons.has("material_bag"), "resale never reopens the prior stock listing")
	model.materials = 0
	camp.present(model)
	await process_frame
	_press_joy(JOY_BUTTON_DPAD_LEFT)
	var save_button := root.gui_get_focus_owner()
	_press_joy(JOY_BUTTON_DPAD_LEFT)
	await process_frame
	_check(camp._resource_sell_buttons["rock_salt"].has_focus(), "pad left via Save and Return reaches a sale when every Buy is disabled")
	_press_joy(JOY_BUTTON_DPAD_RIGHT)
	_check(save_button.has_focus(), "resource focus returns to Save and Return if no Buy is enabled")
	camp.hide()


func _press_joy(index: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 2
		event.button_index = index
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _press_key(code: Key, shifted := false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.shift_pressed = shifted
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _check(success: bool, description: String) -> void:
	if not success:
		_failures += 1
		printerr("FAIL: " + description)
