extends SceneTree

const GroundPreview = preload("res://scripts/ground_preview.gd")
const Main = preload("res://main.tscn")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Combat = preload("res://scripts/combat.gd")
const Ui = preload("res://scripts/hunt_ui.gd")

var _failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	var folder := OS.get_temp_dir().path_join("ground-reference-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		quit(1)
		return
	var scene := Main.instantiate()
	scene.hunt_path = folder.path_join("hunt.cfg")
	scene.profile_path = folder.path_join("profile.cfg")
	scene.score_path = folder.path_join("records.cfg")
	scene.preferences_path = folder.path_join("settings.cfg")
	scene.tutorial_path = folder.path_join("tutorial.cfg")
	var preferences := ConfigFile.new()
	preferences.set_value("audio", "volume", 0)
	preferences.set_value("audio", "music_volume", 0)
	_check(preferences.save(scene.preferences_path) == OK, "the isolated fixture starts muted")
	root.size = Vector2i(720, 450)
	root.add_child(scene)
	scene.set_physics_process(false)
	await process_frame
	for language in ["zh_CN", "en"]:
		scene._set_language(language)
		await _verify_picker(scene)
		await _verify_journal(scene)
	_verify_route_data()
	scene.sound_bank.set_volume(0)
	scene.sound_bank.set_music_volume(0)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("Ground reference checks: %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_picker(scene: Control) -> void:
	var picker = scene.hunter_select
	scene._open_hunter_selection()
	for region in range(Catalog.REGIONS.size()):
		picker._regions[region].grab_focus()
		_press(JOY_BUTTON_A)
		await process_frame
		await process_frame
		var bounds: Rect2 = picker.get_global_rect()
		_check(picker.selected_region == region and not picker._start.disabled, "the gamepad selects each available ground")
		_check(picker._region_detail.get_visible_line_count() == picker._region_detail.get_line_count()
			and bounds.encloses(picker._start.get_global_rect()), "the selected ground's advice and start fit in the compact window")
		if TranslationServer.get_locale() == "en":
			var untranslated: String = picker.TERRAIN_TACTICS[Catalog.REGIONS[region].terrain]
			_check(picker._region_detail.text != untranslated, "ground tactics are localized in English")
	_press(JOY_BUTTON_B)
	_check(scene.home.visible and not picker.visible, "cancel returns to the home screen")


func _verify_journal(scene: Control) -> void:
	var home = scene.home
	var journal = home._journal
	home._open_journal.grab_focus()
	_press(JOY_BUTTON_A)
	await process_frame
	await process_frame
	_press(JOY_BUTTON_DPAD_RIGHT)
	_press(JOY_BUTTON_DPAD_RIGHT)
	_press(JOY_BUTTON_A)
	_press(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_check(journal._list.has_focus() and journal._list.item_count == Catalog.REGIONS.size(), "all ground guides are available before the first hunt")
	for region: Dictionary in Catalog.REGIONS:
		_check(journal._name.text == tr(String(region.name)) and tr("锁定") in journal._details.text, "each fresh ground shows its locked difficulties")
		var boss := Catalog.enemy(int(region.boss))
		_check(tr(String(boss.name)) in journal._details.text and tr(Ui.BOSS_GUIDANCE[boss.boss_pattern]) in journal._details.text, "each ground offers its own boss counterplay")
		for wave: int in region.routes:
			_check(tr("第 %d 波后分岔 · 影响第 %d–%d 波") % [wave, wave + 1, wave + 2] in journal._details.text, "the guide gives the exact waves affected by the route choice")
			for route: Dictionary in region.routes[wave]:
				var beast := tr(String(Catalog.enemy(int(route.bonus_kind)).name))
				var weapon := tr(String(Catalog.WEAPONS[route.feature_weapon].name))
				var details := tr("更多%s · 营地供货 %s · 每波结算 +%d 材料") % [beast, weapon, int(route.loot_bonus)]
				_check(tr(String(route.name)) in journal._details.text and details in journal._details.text, "every route shows its live threat and reward")
				var direction := tr("兽群优先从左右入场。" if route.spawn_axis == "horizontal" else "兽群优先从上下入场。")
				var layout := tr("地形左右对调。" if route.terrain_layout == "mirrored" else "地形改变朝向。")
				_check("%s %s" % [direction, layout] in journal._details.text, "route directions and layout are visible in the same guide")
				if route.has("field_cache"):
					var cache: Dictionary = route.field_cache
					_check(tr(String(cache.hint)) in journal._details.text and tr("+%d 材料") % int(cache.materials) in journal._details.text, "the guide shows the field cache location and its material amount")
					if int(cache.heal) > 0:
						_check(tr("+%d 生命") % int(cache.heal) in journal._details.text, "the guide shows the field cache healing")
		_press(JOY_BUTTON_DPAD_RIGHT)
		_press(JOY_BUTTON_DPAD_DOWN)
		await process_frame
		_check(journal._details_scroll.has_focus() and journal._details_scroll.scroll_vertical > 0, "the gamepad scrolls the long route guide")
		_press(JOY_BUTTON_DPAD_LEFT)
		_press(JOY_BUTTON_DPAD_DOWN)
		await process_frame
	_press(JOY_BUTTON_B)
	_check(home._open_journal.has_focus(), "cancel restores the journal entry focus")


func _verify_route_data() -> void:
	var preview := GroundPreview.new()
	root.add_child(preview)
	preview.size = Vector2(300, 90)
	for region_index in range(Catalog.REGIONS.size()):
		var region: Dictionary = Catalog.REGIONS[region_index]
		for wave: int in region.routes:
			for route_index in range(region.routes[wave].size()):
				var route: Dictionary = region.routes[wave][route_index]
				var game := Combat.new()
				game.start(0, region_index)
				game.wave = wave - 1
				game._enter_camp()
				_check(game.choose_route(route_index), "the named route is selectable at its documented wave")
				_check(game.offers.any(func(offer: Dictionary): return offer.id == route.feature_weapon), "the route guarantees the previewed weapon")
				_check(game.continue_hunt(), "the route opens its first battlefield")
				var edges := Combat.HORIZONTAL_EDGES if route.spawn_axis == "horizontal" else Combat.VERTICAL_EDGES
				_check(game._preferred_spawn_edges() == edges, "the route uses the previewed enemy approaches")
				preview.show_route(region_index, wave, route_index)
				_check(preview._route_axis == route.spawn_axis and preview.game.hazards.size() == game.hazards.size(), "the camp map reflects the selected approach and hazard count")
				for index in range(game.hazards.size()):
					var actual: Rect2 = game.hazards[index].rect
					var drawn: Rect2 = preview.game.hazards[index].rect
					var expected := Rect2(actual.position / game.size, actual.size / game.size)
					var normalized := Rect2(drawn.position / preview.game.size, drawn.size / preview.game.size)
					_check(normalized.is_equal_approx(expected), "the preview shows actual normalized battlefield hazard positions")
				_check(preview.game.field_cache_for(wave) == game.field_cache_for(wave), "the preview uses the battlefield cache data")
				for affected_wave in [wave, wave + 1]:
					_check(game._active_route(affected_wave).id == route.id and game._route_bonus(affected_wave) == int(route.loot_bonus), "both affected waves use the documented route and payout")
				_check(game._active_route(wave + 2).is_empty(), "the route ends after two waves")
	preview.free()


func _press(index: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 2
		event.button_index = index
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)
