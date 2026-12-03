extends Control

const Combat = preload("res://scripts/combat.gd")
const Readout = preload("res://scripts/weapon_readout.gd")
const Report = preload("res://scripts/hunt_report.gd")
const LoadoutView = preload("res://scripts/loadout_view.gd")
const ArenaView = preload("res://scripts/arena.gd")
const SoundBank = preload("res://scripts/sound_bank.gd")
const HomeScreen = preload("res://scripts/home.gd")
const CampView = preload("res://scripts/camp_view.gd")
const HunterSelect = preload("res://scripts/hunter_select.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const Ui = preload("res://scripts/hunt_ui.gd")
const RunStore = preload("res://scripts/run_store.gd")
const HuntProgress = preload("res://scripts/hunt_progress.gd")
const Localization = preload("res://scripts/localization.gd")
const METER_NORMAL := Color("a6bd73")
const METER_LOW := Color("f49477")
const HP_NORMAL := Color("f5e8c7")
const HUD_ACCENT := Color("e9b36f")
const HUD_ACTIVE := Color("ffe0a4")
const HUD_QUIET := Color("c8aa81")
const ALERT_SECONDS := 8
const FINISHED_CHECKPOINT_ERROR := "无法清除已结束的狩猎进度。"

const BATTLE_MARKS := {
	&"RecordMark": &"trophy", &"HealthMark": &"health", &"WaveMark": &"wave", &"TimerMark": &"time",
	&"KillsMark": &"kills", &"MaterialsMark": &"material", &"BossMark": &"hunt", &"CollectMark": &"material",
	&"PauseSeal": &"pause", &"GuideSeal": &"guide",
	&"GuideMoveMark": &"controls", &"GuideAttackMark": &"weapon", &"GuideWarningsMark": &"shield",
	&"GuideMaterialsMark": &"material",
}
const BATTLE_ACTIONS := {
	&"Resume": &"resume", &"PauseGuide": &"guide", &"PauseSettings": &"settings", &"SaveReturn": &"camp", &"SaveQuit": &"save",
	&"EndRun": &"exit", &"RetryResultSave": &"save", &"Retry": &"reroll", &"ChooseHunter": &"hunt",
	&"ReturnHome": &"camp", &"GuideSkip": &"right",
}

const HUNTER_EFFECTS := {
	&"heal_guard": ["接触减伤已备好", &"shield"],
	&"cleave_guard": ["横扫防护生效", &"shield"],
	&"gap_sweep": ["下次石斧横扫加宽", &"axe"],
	&"hazard_burst": ["下一击伤害提高", &"weapon"],
	&"moving_shot": ["投射武器加速", &"sling"],
	&"mud_stride": ["离泥加速", &"route"],
}

var game := Combat.new()
var progress := HuntProgress.new()
var best := 0
var _saved_best := 0
var score_path := "user://records.cfg"
var preferences_path := "user://settings.cfg"
var hunt_path := "user://active_hunt.cfg"
var profile_path := "user://hunt_progress.cfg"
var tutorial_path := "user://tutorial_seen.cfg"
var _confirmation := Ui.confirmation_dialog()
var _confirmed_action: Callable
var _updater_ready := false
var _update_button: Button
var _update_notice: Button
var _checkpoint_error := ""
var _saved_hunt: Dictionary = {}
var _controller := -1
var _result_recorded := false
var _result_new_hunter := -1
var _tutorial_seen := false
var _first_wave_guide := false
var _unlocks := PackedStringArray()
var _last_health := Vector2i(-1, -1)
var _life_trail_tween: Tween
var _material_tween: Tween
var _last_materials := -1
var _timer_alert := false
var _boss_vulnerable := false
var _last_loadout: Array[String] = []
var _last_levels: Array[int] = []
var _last_loadout_locale := ""
var _last_hunter_effect: StringName = &""
var _last_hunter_effect_locale := ""
var _loadout := LoadoutView.new()
var _loadout_paused_hunt := false
var _sound_volume := 100
var _audible_volume := 100
var _music_volume := 45
var _screen_shake := true
var _language := "zh_CN"
var _fullscreen := false
var _applying_macos_window_mode := false
var _quitting := false
var _application_active := true

@onready var arena: ArenaView = %Arena
@onready var sound_bank: SoundBank = $SoundBank
@onready var home: HomeScreen = %Home
@onready var camp: CampView = %Camp
@onready var hunter_select: HunterSelect = %HunterSelect
@onready var pause_button: Button = %Pause
@onready var resume_button: Button = %Resume
@onready var retry_button: Button = %Retry
@onready var choose_hunter_button: Button = %ChooseHunter
@onready var sound_button: Button = %Sound
@onready var materials_label: Label = %Materials
@onready var life_label: Label = %Health
@onready var wave_label: Label = %Wave
@onready var time_label: Label = %Timer
@onready var kills_label: Label = %Kills
@onready var best_label: Label = %Best
@onready var life_fill: ColorRect = %LifeFill
@onready var life_trail: ColorRect = %LifeTrail
@onready var wave_fill: ColorRect = %WaveFill
@onready var _equipment_slots: Array[TextureRect] = [%EquipmentMark1, %EquipmentMark2, %EquipmentMark3, %EquipmentMark4]


func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	var launch_check := ""
	if not arguments.is_empty() and arguments[0] == "--verify-launch":
		if arguments.size() != 2 or not _isolate_launch_verification(arguments[1]):
			push_error("Launch verification requires a fresh absolute directory.")
			_confirmation.free()
			get_tree().quit.call_deferred(2)
			return
		launch_check = arguments[1]
	Localization.load_languages()
	get_tree().auto_accept_quit = false
	get_window().min_size = Vector2i(720, 450)
	_place_main_window()
	var record := ConfigFile.new()
	if RunStore.load_config(score_path, record) == OK:
		best = maxi(0, int(record.get_value("score", "best", 0)))
	_saved_best = best
	best_label.text = str(best)
	progress.load_from(profile_path)
	_load_tutorial_progress()
	Input.joy_connection_changed.connect(_on_controller_connection)
	var controllers := Input.get_connected_joypads()
	if not controllers.is_empty():
		_set_controller(controllers[0])
	game.set_size(Vector2(%CourtFit.ratio * ArenaView.HEIGHT, ArenaView.HEIGHT))
	arena.attach(game)
	game.phase_changed.connect(_on_phase_changed)
	game.hunt_challenge_changed.connect(_sync_challenge_hint)
	game.cue_played.connect(sound_bank.play)
	game.hunter_attacked.connect(sound_bank.play_attack)
	game.material_collected.connect(sound_bank.play_pickup)
	game.checkpoint_changed.connect(_save_checkpoint)
	game.beast_encountered.connect(progress.discover_beast)
	home.start_requested.connect(_open_hunter_selection)
	home.continue_requested.connect(_resume_hunt)
	home.quit_requested.connect(_request_quit)
	home.volume_changed.connect(_set_volume)
	home.music_volume_changed.connect(_set_music_volume)
	home.screen_shake_changed.connect(_set_screen_shake)
	home.language_changed.connect(_set_language)
	home.fullscreen_changed.connect(_set_fullscreen)
	home.settings_save_retry_requested.connect(_save_preferences)
	home.pause_settings_dismissed.connect(_close_pause_settings)
	retry_button.pressed.connect(func(): _confirm_start(game.selected_hunter, game.region_index, game.difficulty_index))
	choose_hunter_button.pressed.connect(_choose_hunter_after_result)
	%RetryResultSave.pressed.connect(_retry_result_save)
	hunter_select.hunt_selected.connect(_confirm_start)
	hunter_select.cancel_requested.connect(_return_from_selection)
	camp.exit_requested.connect(_save_and_return)
	pause_button.pressed.connect(game.toggle_pause)
	resume_button.pressed.connect(game.toggle_pause)
	%PauseGuide.pressed.connect(_show_hunt_guide.bind(false))
	%PauseSettings.pressed.connect(_open_pause_settings)
	%GuideAction.pressed.connect(_dismiss_hunt_guide)
	%GuideSkip.pressed.connect(_dismiss_hunt_guide)
	%SaveReturn.pressed.connect(_save_and_return)
	%SaveQuit.pressed.connect(_request_quit.bind(true))
	%EndRun.pressed.connect(_confirm_abandon)
	%ReturnHome.pressed.connect(_return_home_after_result)
	%NextDifficulty.pressed.connect(_challenge_next_difficulty)
	%ResultReportToggle.pressed.connect(_toggle_result_report)
	%ResultDetails.gui_input.connect(Ui.scroll_vertical_input.bind(%ResultDetails))
	sound_button.toggled.connect(_set_sound_enabled)
	add_child(_confirmation)
	add_child(_loadout)
	_loadout.dismissed.connect(_close_loadout)
	%PauseLoadout.pressed.connect(_open_loadout.bind(-1))
	for slot in range(_equipment_slots.size()):
		var button := _equipment_slots[slot].get_parent() as Button
		button.pressed.connect(_open_loadout.bind(slot))
	_setup_battle_ui()
	_confirmation.confirmed.connect(_run_confirmed_action)
	_confirmation.canceled.connect(func(): _confirmed_action = Callable())
	_confirmation.window_input.connect(_confirmation_input)
	_load_preferences()
	if not launch_check.is_empty():
		sound_bank.set_volume(0)
		sound_bank.set_music_volume(0)
	_on_phase_changed()
	if not launch_check.is_empty():
		_report_launch_verification(launch_check)
	else:
		_setup_updater()


func _setup_updater() -> void:
	if OS.get_name() != "macOS" or OS.has_feature("editor") or DisplayServer.get_name() == "headless":
		return
	var extension := OS.get_executable_path().get_base_dir().path_join("../Resources/HuntUpdates.gdextension").simplify_path()
	if not FileAccess.file_exists(extension):
		return
	GDExtensionManager.load_extension(extension)
	if not ClassDB.class_exists(&"WildernessUpdater"):
		push_error("The Mac update extension could not be loaded.")
		return
	_updater_ready = ClassDB.class_call_static(&"WildernessUpdater", &"start")
	if not _updater_ready:
		return
	var settings: Control = home.get_node("%Settings")
	_update_button = Ui.button(settings, "检查更新", _check_update)
	settings.move_child(_update_button, home.get_node("%SettingsBack").get_index())
	_update_button.tooltip_text = str(ProjectSettings.get_setting("application/config/version"))
	var menu: Control = home.get_node("%Menu")
	_update_notice = Ui.button(menu, "有新版本 · 查看更新", _check_update)
	menu.move_child(_update_notice, home.get_node("%Continue").get_index())
	_update_notice.hide()
	var timer := Timer.new()
	timer.wait_time = 2.0
	add_child(timer)
	timer.timeout.connect(_sync_update_controls)
	timer.start()
	_sync_update_controls()
	ClassDB.class_call_static(&"WildernessUpdater", &"probe")


func _sync_update_controls() -> void:
	if not _updater_ready:
		return
	var safe := game.phase == Combat.Phase.TITLE and _checkpoint_error.is_empty() and progress.last_save_error == OK
	ClassDB.class_call_static(&"WildernessUpdater", &"allow_install" if safe else &"defer_install")
	_update_button.visible = game.phase == Combat.Phase.TITLE
	_update_button.disabled = not safe
	var available: bool = ClassDB.class_call_static(&"WildernessUpdater", &"available")
	_update_notice.visible = safe and available
	home.sync_update_navigation(_update_notice)
	camp.set_update_available(available)


func _check_update() -> void:
	_sync_update_controls()
	if _update_button.visible and not _update_button.disabled:
		ClassDB.class_call_static(&"WildernessUpdater", &"check")


func _setup_battle_ui() -> void:
	for mark: StringName in BATTLE_MARKS:
		var display := get_node(NodePath("%" + String(mark))) as TextureRect
		display.texture = Ui.icon(BATTLE_MARKS[mark])
		display.self_modulate = HUD_ACCENT
	Ui.style_button(%EndRun, &"danger")
	Ui.set_button_icon(%PauseLoadout, &"weapon")
	Ui.set_button_icon(%NextDifficulty, &"difficulty")
	%ResultDetails.add_theme_stylebox_override(&"focus", get_theme_stylebox(&"focus", &"Button"))
	retry_button.focus_neighbor_bottom = retry_button.get_path_to(%ResultReportToggle)
	%ResultDetails.focus_neighbor_bottom = %ResultDetails.get_path_to(%ResultReportToggle)
	for action: StringName in BATTLE_ACTIONS:
		var button := get_node(NodePath("%" + String(action))) as Button
		Ui.set_button_icon(button, BATTLE_ACTIONS[action])
	Ui.set_button_icon(_confirmation.get_ok_button(), &"check")
	Ui.set_button_icon(_confirmation.get_cancel_button(), &"back")


func _isolate_launch_verification(folder: String) -> bool:
	if not folder.is_absolute_path() or "://" in folder:
		return false
	var directory := DirAccess.open(folder)
	if directory == null:
		return false
	directory.include_hidden = true
	if not directory.get_files().is_empty() or not directory.get_directories().is_empty():
		return false
	score_path = folder.path_join("records.cfg")
	preferences_path = folder.path_join("settings.cfg")
	hunt_path = folder.path_join("checkpoint.cfg")
	profile_path = folder.path_join("profile.cfg")
	tutorial_path = folder.path_join("tutorial.cfg")
	return true


func _report_launch_verification(folder: String) -> void:
	await get_tree().process_frame
	var ready := game.phase == Combat.Phase.TITLE and home.is_visible_in_tree() and arena._atlas != null and progress.run_count == 0
	var report := FileAccess.open(folder.path_join("launch.json"), FileAccess.WRITE)
	if report == null:
		get_tree().quit(1)
		return
	var written := report.store_string(JSON.stringify({
		"ok": ready, "version": ProjectSettings.get_setting("application/config/version"),
		"platform": OS.get_name(), "display": DisplayServer.get_name(),
	}) + "\n")
	report.close()
	get_tree().quit(0 if ready and written else 1)


func _place_main_window() -> void:
	var window := get_window()
	if DisplayServer.get_name() == "headless" or window.is_embedded() or window.mode != Window.MODE_WINDOWED:
		return
	var screen := window.current_screen
	var usable := Vector2(DisplayServer.screen_get_usable_rect(screen).size)
	var base_size := Vector2(window.content_scale_size)
	var fit := minf(usable.x / base_size.x, usable.y / base_size.y) * 0.72
	var scale := minf(fit, 2.0)
	window.size = Vector2i((base_size * scale).round())
	window.move_to_center()


func _physics_process(delta: float) -> void:
	if game.phase == Combat.Phase.CAMP:
		if _application_active:
			game.note_camp_time(delta)
		return
	if game.phase not in [Combat.Phase.PLAY, Combat.Phase.COLLECT]:
		return
	var movement := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	game.step(delta, movement)
	arena.tick(delta)
	if game.kills > best:
		best = game.kills
		best_label.text = str(best)
	_sync_hud()


func _input(event: InputEvent) -> void:
	if (OS.get_name() == "macOS" and event is InputEventKey and event.pressed and not event.echo
		and event.keycode == KEY_W and event.meta_pressed and not (event.ctrl_pressed or event.alt_pressed or event.shift_pressed)):
		get_viewport().set_input_as_handled()
		_request_quit()
		return
	if event is InputEventJoypadButton and event.pressed:
		_set_controller(event.device)
	elif event is InputEventJoypadMotion and absf(event.axis_value) >= 0.35:
		_set_controller(event.device)
	elif (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed():
		_set_controller(-1)
	if home.pause_settings_open():
		if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause_run"):
			get_viewport().set_input_as_handled()
			_close_pause_settings()
		return
	if %ResultDetails.is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_toggle_result_report()
		return
	if _loadout.visible:
		if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause_run"):
			get_viewport().set_input_as_handled()
			_close_loadout()
		return
	if %HuntGuide.visible:
		if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause_run"):
			get_viewport().set_input_as_handled()
			_dismiss_hunt_guide()
		return
	if event.is_action_pressed(&"pause_run") and game.phase in [Combat.Phase.PLAY, Combat.Phase.PAUSE, Combat.Phase.COLLECT]:
		get_viewport().set_input_as_handled()
		game.toggle_pause()


func _set_controller(device: int) -> void:
	if device == _controller:
		return
	_controller = device
	_sync_input_hints()


func _sync_input_hints() -> void:
	var using_controller := _controller >= 0
	home.set_controller_hints(using_controller)
	%Controls.text = tr("左摇杆 / 方向键  移动      菜单键  暂停" if using_controller else "WASD / 方向键  移动      Esc  暂停")


func _sync_challenge_hint() -> void:
	var detail := ""
	if game.phase in [Combat.Phase.PLAY, Combat.Phase.COLLECT, Combat.Phase.PAUSE]:
		detail = progress.hunt_challenge_progress(game)
	var message := tr("武器自动出手 · 经过即可拾取材料") if detail.is_empty() else tr("挑战进度 · %s") % detail
	if %AutoFire.text != message:
		%AutoFire.text = message


func _on_controller_connection(device: int, connected: bool) -> void:
	if not connected and device == _controller:
		_set_controller(-1)
		if game.phase in [Combat.Phase.PLAY, Combat.Phase.COLLECT]:
			game.toggle_pause()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_application_active = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_application_active = false
		if game.phase in [Combat.Phase.PLAY, Combat.Phase.COLLECT]:
			game.toggle_pause()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		_request_quit()


func _open_hunter_selection() -> void:
	home.hide()
	hunter_select.present(progress)


func _return_from_selection() -> void:
	hunter_select.hide()
	_show_home()


func _confirm_start(index: int, region: int = 0, difficulty: int = 0) -> void:
	if not progress.hunter_available(index) or not progress.region_available(region) or not progress.difficulty_available(region, difficulty):
		return
	var expected := RunStore.read(hunt_path)
	if Combat.is_valid_snapshot(expected):
		if _checkpoint_is_finished(expected):
			var error := _retire_finished_checkpoint(expected)
			if error == OK:
				_start_game(index, region, difficulty, {})
			elif error == ERR_ALREADY_IN_USE:
				_confirm_start.call_deferred(index, region, difficulty)
			else:
				_confirm("存档异常", FINISHED_CHECKPOINT_ERROR, "重试", _confirm_start.bind(index, region, difficulty))
			return
		_confirm(
			"开始新的狩猎",
			"开始新的一局会替换现有的可继续狩猎记录。",
			"开始新局",
			_start_confirmed_hunt.bind(index, region, difficulty, expected)
		)
		return
	var files := RunStore.checkpoint_fingerprints(hunt_path)
	if files.is_empty():
		_start_game(index, region, difficulty, {})
	elif Combat.is_valid_snapshot(RunStore.read(hunt_path)):
		_confirm_start.call_deferred(index, region, difficulty)
	else:
		_confirm(
			"归档现有存档",
			"此版本无法继续现有狩猎。\n归档会保留原文件，然后开始新局。",
			"归档并开始",
			_archive_incompatible_hunt.bind(index, region, difficulty, files)
		)


func _start_confirmed_hunt(index: int, region: int, difficulty: int, expected: Dictionary) -> void:
	if RunStore.read(hunt_path) != expected:
		_confirm_start.call_deferred(index, region, difficulty)
		return
	_start_game(index, region, difficulty, expected)


func _archive_incompatible_hunt(index: int, region: int, difficulty: int, expected: Dictionary) -> void:
	if Combat.is_valid_snapshot(RunStore.read(hunt_path)):
		_confirm_start.call_deferred(index, region, difficulty)
		return
	var error := RunStore.archive_checkpoint(hunt_path, expected)
	if error == OK:
		_start_game(index, region, difficulty, {})
	elif error in [ERR_ALREADY_IN_USE, ERR_FILE_NOT_FOUND]:
		_confirm_start.call_deferred(index, region, difficulty)
	else:
		_confirm.call_deferred(
			"存档归档失败",
			"尚未开始新局。\n请检查存档目录权限后重试。",
			"重试",
			_confirm_start.bind(index, region, difficulty)
		)


func _start_game(index: int = 0, region: int = 0, difficulty: int = 0, expected: Variant = null) -> void:
	_saved_hunt = RunStore.read(hunt_path) if expected == null else expected
	hunter_select.hide()
	arena.reset_effects()
	_result_recorded = false
	_result_new_hunter = -1
	_unlocks.clear()
	game.start(index, region, difficulty)
	_show_opening_guide()


func _resume_hunt() -> void:
	var saved := RunStore.read(hunt_path)
	if Combat.is_valid_snapshot(saved) and _checkpoint_is_finished(saved):
		_show_home()
		if _checkpoint_error.is_empty():
			home.show_run_status("这次狩猎已结算。")
		return
	arena.reset_effects()
	_result_recorded = false
	_result_new_hunter = -1
	_unlocks.clear()
	if not game.restore(saved):
		_show_home()
		home.show_run_status("无法继续这次狩猎，可以开始新局。")
	else:
		_saved_hunt = saved
		_sync_journal()
		_show_opening_guide()


func _load_tutorial_progress() -> void:
	var file := ConfigFile.new()
	_tutorial_seen = progress.run_count > 0
	if RunStore.load_config(tutorial_path, file) == OK:
		_tutorial_seen = _tutorial_seen or file.get_value("guide", "seen", false) == true


func _show_opening_guide() -> void:
	if not _tutorial_seen and game.wave == 0:
		_show_hunt_guide(true)


func _remember_briefing_dismissal() -> void:
	if _tutorial_seen:
		return
	_tutorial_seen = true
	var file := ConfigFile.new()
	file.set_value("guide", "seen", true)
	var error := RunStore.write_config(tutorial_path, file)
	if error != OK:
		push_warning("Could not save hunt briefing progress: %s" % error_string(error))


func _show_hunt_guide(first_wave: bool) -> void:
	if game.phase != (Combat.Phase.PLAY if first_wave else Combat.Phase.PAUSE):
		return
	_first_wave_guide = first_wave
	if first_wave:
		game.toggle_pause()
	%Paused.hide()
	%HuntGuideTitle.text = tr("初次狩猎" if first_wave else "操作与提示")
	%GuideAction.text = tr("继续狩猎" if first_wave else "返回暂停")
	%GuideTactic.text = _starter_tactic()
	%GuideTactic.visible = first_wave and not %GuideTactic.text.is_empty()
	Ui.set_button_icon(%GuideAction, &"resume" if first_wave else &"back")
	%GuideSkip.visible = first_wave
	pause_button.disabled = true
	%HuntGuide.show()
	%GuideAction.grab_focus()


func _starter_tactic() -> String:
	if game.weapons[0].is_empty():
		return ""
	var id := game.weapons[0]
	var weapon: Dictionary = Catalog.WEAPONS[id]
	match String(weapon.get("family", id)):
		"bramble": return tr("刺果打法 · 果子落地后，绕到刺果区另一侧，让追来的野兽穿过它。")
		"spear": return tr("长矛打法 · 沿一个方向后退，让身前的野兽排成一线。")
		"sling": return tr("投索打法 · 边退边打，等兽群稀疏后再折回去捡材料。")
	return ""


func _dismiss_hunt_guide() -> void:
	if not %HuntGuide.visible:
		return
	var resume := _first_wave_guide
	_first_wave_guide = false
	%HuntGuide.hide()
	if game.phase != Combat.Phase.PAUSE:
		return
	if resume:
		_remember_briefing_dismissal()
		game.toggle_pause()
	else:
		%Paused.show()
		pause_button.disabled = false
		%PauseGuide.grab_focus()


func _open_pause_settings() -> void:
	if game.phase != Combat.Phase.PAUSE or %HuntGuide.visible or _loadout.visible or home.pause_settings_open():
		return
	%Paused.hide()
	%Shell.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	home.show_pause_settings()


func _close_pause_settings() -> void:
	home.close_pause_settings()
	%Shell.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if game.phase == Combat.Phase.PAUSE:
		%Paused.show()
		%PauseSettings.grab_focus()


func _choose_hunter_after_result() -> void:
	if game.phase in [Combat.Phase.WON, Combat.Phase.LOST] and _checkpoint_error.is_empty():
		var hunter := _result_new_hunter if _result_new_hunter >= 0 else game.selected_hunter
		var region := game.region_index
		var difficulty := game.difficulty_index
		game.return_to_title()
		home.hide()
		hunter_select.selected_hunter = hunter
		hunter_select.selected_region = region
		hunter_select.selected_difficulty = difficulty
		hunter_select.present(progress, true)


func _has_checkpoint() -> bool:
	var saved := RunStore.read(hunt_path)
	return Combat.is_valid_snapshot(saved) and not _checkpoint_is_finished(saved)


func _checkpoint_is_finished(saved: Dictionary) -> bool:
	var run_id := String(Combat._upgrade_snapshot(saved).run_id)
	if progress.has_recorded_result(run_id):
		return true
	var latest := HuntProgress.new()
	latest.load_from(profile_path)
	return latest.has_recorded_result(run_id)


func _retire_finished_checkpoint(saved: Dictionary) -> Error:
	var error := RunStore.replace_checkpoint(hunt_path, saved, {})
	if error == OK:
		if _saved_hunt == saved:
			_saved_hunt.clear()
		if _checkpoint_error == FINISHED_CHECKPOINT_ERROR:
			_show_checkpoint_error("")
	elif error != ERR_ALREADY_IN_USE:
		_show_checkpoint_error(FINISHED_CHECKPOINT_ERROR)
	return error


func _show_home() -> void:
	var saved := RunStore.read(hunt_path)
	var valid := Combat.is_valid_snapshot(saved)
	var finished := valid and _checkpoint_is_finished(saved)
	var can_resume := valid and not finished
	if finished and _retire_finished_checkpoint(saved) == ERR_ALREADY_IN_USE:
		can_resume = _has_checkpoint()
	home.show_menu(best, can_resume, progress)
	if not _checkpoint_error.is_empty():
		home.show_run_status(_checkpoint_error)
	elif not finished and not can_resume and not RunStore.checkpoint_fingerprints(hunt_path).is_empty():
		home.show_run_status("此版本无法继续旧存档。开始新局前可以归档。")


func _save_checkpoint() -> Error:
	_save_best_record()
	var data: Dictionary = game.snapshot()
	if not data.is_empty():
		_sync_journal()
	if data.is_empty() and game.phase in [Combat.Phase.WON, Combat.Phase.LOST] and progress.last_save_error != OK:
		var message := "狩猎结果未写入，已保留可继续的狩猎进度。" if _has_checkpoint() else "狩猎结果未写入，请重试。"
		_show_checkpoint_error(message)
		return progress.last_save_error
	var saved_state := {}
	var error := RunStore.replace_checkpoint(hunt_path, _saved_hunt, data, saved_state, _saved_hunt.is_empty())
	var message := ""
	if error == ERR_ALREADY_IN_USE:
		message = "狩猎进度已在另一窗口更新。"
	elif error != OK:
		message = FINISHED_CHECKPOINT_ERROR if data.is_empty() else "进度未保存，请重试保存。"
		push_warning("Could not save hunt: %s" % error_string(error))
	else:
		_saved_hunt = saved_state
	_show_checkpoint_error(message)
	return error


func _sync_journal() -> void:
	var seen := game.weapons.duplicate()
	for offer in game.offers:
		if offer.kind == "weapon":
			seen.append(String(offer.id))
	progress.discover_weapons(seen)
	progress.flush_discoveries()


func _save_best_record() -> void:
	best = maxi(best, game.kills)
	if best <= _saved_best:
		return
	var error := RunStore.begin_update(score_path)
	if error != OK:
		push_warning("Could not save best score: %s" % error_string(error))
		return
	var record := ConfigFile.new()
	error = RunStore.load_config(score_path, record)
	if error in [OK, ERR_FILE_NOT_FOUND]:
		best = maxi(best, int(record.get_value("score", "best", 0)))
		best_label.text = str(best)
		record.set_value("score", "best", best)
		error = RunStore.write_locked(score_path, record)
	RunStore.end_update(score_path)
	if error == OK:
		_saved_best = best
	else:
		push_warning("Could not save best score: %s" % error_string(error))


func _save_and_return() -> void:
	if _save_checkpoint() == OK:
		game.return_to_title()


func _request_quit(save_progress := false) -> void:
	if _quitting or _confirmation.visible:
		return
	var phase := game.phase
	if phase == Combat.Phase.CAMP:
		camp.dismiss_sale()
	if phase in [Combat.Phase.WON, Combat.Phase.LOST]:
		if not _checkpoint_error.is_empty():
			_retry_result_save()
		if progress.last_save_error != OK:
			_confirm_quit_without_save("无法保存本局结算。直接退出会丢失这次结算。")
			return
	else:
		var active_save_failed := not _checkpoint_error.is_empty() and phase in [Combat.Phase.PLAY, Combat.Phase.COLLECT, Combat.Phase.PAUSE]
		if (save_progress or phase == Combat.Phase.CAMP or active_save_failed) and _save_checkpoint() != OK:
			if not save_progress:
				_confirm_quit_without_save("无法保存当前进度。直接退出会丢失未保存的狩猎进度。")
			return
	_finish_quit()


func _confirm_quit_without_save(message: String) -> void:
	if game.phase in [Combat.Phase.PLAY, Combat.Phase.COLLECT]:
		game.toggle_pause()
	_confirm("退出游戏", message, "直接退出", _finish_quit)
	_confirmation.get_cancel_button().grab_focus()


func _finish_quit() -> void:
	_quitting = true
	set_physics_process(false)
	_save_best_record()
	progress.flush_discoveries()
	sound_bank.set_volume(0)
	sound_bank.set_music_volume(0)
	await get_tree().create_timer(0.3).timeout
	get_tree().quit()


func _show_checkpoint_error(message: String) -> void:
	_checkpoint_error = message
	var present := not message.is_empty()
	%CheckpointStatus.text = tr("存档异常") if present else ""
	%CheckpointStatus.visible = present
	%PauseStatus.text = tr(message)
	%PauseStatus.visible = present
	camp.show_save_error(message)
	if game.phase in [Combat.Phase.WON, Combat.Phase.LOST]:
		_sync_next_difficulty()
		%ResultStatus.text = tr(message)
		%ResultStatus.visible = present
		%RetryResultSave.visible = present
		retry_button.disabled = present
		choose_hunter_button.disabled = present
		if present:
			%RetryResultSave.grab_focus()


func _retry_result_save() -> void:
	if game.phase not in [Combat.Phase.WON, Combat.Phase.LOST]:
		return
	_record_result_unlocks()
	if _save_checkpoint() == OK:
		retry_button.grab_focus()


func _return_home_after_result() -> void:
	if game.phase not in [Combat.Phase.WON, Combat.Phase.LOST]:
		return
	if progress.last_save_error != OK:
		_retry_result_save()
	if progress.last_save_error == OK:
		game.return_to_title()


func _record_result_unlocks() -> void:
	var locked: Array[int] = []
	for index in range(Catalog.HUNTERS.size()):
		if not progress.hunter_available(index):
			locked.append(index)
	var newly_unlocked := progress.record_result(game)
	if not newly_unlocked.is_empty():
		_unlocks = newly_unlocked
		for index in locked:
			var title := tr(String(Catalog.HUNTERS[index].name))
			if title in newly_unlocked and progress.hunter_available(index):
				_result_new_hunter = index
				break
	%ResultUnlocks.text = tr("新解锁 · %s") % tr("、").join(_unlocks)
	%ResultUnlocks.visible = not _unlocks.is_empty()


func _confirm_abandon() -> void:
	_confirm(
		"结束本局",
		"结束本局会清除可继续狩猎的进度。",
		"结束本局",
		_abandon_hunt
	)


func _abandon_hunt() -> void:
	var error := RunStore.replace_checkpoint(hunt_path, _saved_hunt, {}, {}, _saved_hunt.is_empty())
	if error == OK:
		_saved_hunt.clear()
		_save_best_record()
		progress.flush_discoveries()
		_show_checkpoint_error("")
		game.return_to_title()
	elif error == ERR_ALREADY_IN_USE:
		_show_checkpoint_error("狩猎进度已在另一窗口更新。")
	else:
		_show_checkpoint_error("无法清除狩猎进度，请重试。")


func _confirm(title_text: String, message: String, action_text: String, action: Callable) -> void:
	_confirmed_action = action
	_confirmation.title = tr(title_text)
	_confirmation.dialog_text = tr(message)
	_confirmation.ok_button_text = tr(action_text)
	_confirmation.cancel_button_text = tr("取消")
	_confirmation.popup_centered(Vector2i(440, 180))


func _run_confirmed_action() -> void:
	var action := _confirmed_action
	_confirmed_action = Callable()
	if action.is_valid():
		action.call()


func _confirmation_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.is_action_pressed(&"ui_cancel"):
		_confirmation.set_input_as_handled()
		_confirmation.get_cancel_button().pressed.emit()


func _set_sound_enabled(enabled: bool) -> void:
	_set_volume(_audible_volume if enabled else 0)


func _load_preferences() -> void:
	var settings := ConfigFile.new()
	if RunStore.load_config(preferences_path, settings) == OK:
		_sound_volume = clampi(int(settings.get_value("audio", "volume", 100)), 0, 100)
		_audible_volume = clampi(int(settings.get_value("audio", "last_audible", 100)), 1, 100)
		_music_volume = clampi(int(settings.get_value("audio", "music_volume", 45)), 0, 100)
		_screen_shake = bool(settings.get_value("display", "screen_shake", true))
		_language = "en" if settings.get_value("locale", "language", "zh_CN") == "en" else "zh_CN"
		_fullscreen = bool(settings.get_value("display", "fullscreen", false))
	Localization.set_language(_language)
	_sync_preferences()
	_sync_input_hints()
	if _fullscreen:
		_apply_window_mode()


func _save_preferences() -> void:
	var settings := ConfigFile.new()
	settings.set_value("audio", "volume", _sound_volume)
	settings.set_value("audio", "last_audible", _audible_volume)
	settings.set_value("audio", "music_volume", _music_volume)
	settings.set_value("display", "fullscreen", _fullscreen)
	settings.set_value("display", "screen_shake", _screen_shake)
	settings.set_value("locale", "language", _language)
	var error := RunStore.write_config(preferences_path, settings)
	home.show_preferences_save_error(error != OK)
	if error != OK:
		push_warning("Could not save preferences: %s" % error_string(error))


func _set_volume(percent: int) -> void:
	_sound_volume = clampi(percent, 0, 100)
	if _sound_volume > 0:
		_audible_volume = _sound_volume
	_sync_preferences()
	_save_preferences()


func _set_music_volume(percent: int) -> void:
	_music_volume = clampi(percent, 0, 100)
	_sync_preferences()
	_save_preferences()


func _set_screen_shake(enabled: bool) -> void:
	_screen_shake = enabled
	_sync_preferences()
	_save_preferences()


func _set_language(code: String) -> void:
	_language = "en" if code == "en" else "zh_CN"
	Localization.set_language(_language)
	_sync_preferences()
	_sync_input_hints()
	_sync_challenge_hint()
	if game.phase == Combat.Phase.PAUSE:
		pause_button.text = tr("继续")
		_sync_pause_labels()
	_sync_hud()
	_save_preferences()


func _set_fullscreen(enabled: bool) -> void:
	_fullscreen = enabled
	_apply_window_mode()
	_sync_preferences()
	_save_preferences()


func _apply_window_mode() -> void:
	var window := get_window()
	if DisplayServer.get_name() == "headless" or window.is_embedded():
		return
	if OS.get_name() != "macOS":
		window.mode = Window.MODE_FULLSCREEN if _fullscreen else Window.MODE_WINDOWED
		return
	if _applying_macos_window_mode:
		return
	_applying_macos_window_mode = true
	# AppKit may discard a mode change while a fullscreen animation is in progress.
	for _attempt in range(4):
		var requested := _fullscreen
		var expected := Window.MODE_FULLSCREEN if requested else Window.MODE_WINDOWED
		window.mode = expected
		await get_tree().create_timer(0.75).timeout
		if requested == _fullscreen and window.mode == expected:
			_applying_macos_window_mode = false
			return
	_applying_macos_window_mode = false
	_fullscreen = window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	_sync_preferences()
	_save_preferences()


func _sync_preferences() -> void:
	get_window().title = tr("洪荒猎场")
	sound_bank.set_volume(_sound_volume)
	sound_bank.set_music_volume(_music_volume)
	arena.set_screen_shake(_screen_shake)
	sound_button.set_pressed_no_signal(_sound_volume > 0)
	sound_button.text = tr("音效开" if _sound_volume > 0 else "音效关")
	Ui.set_button_icon(sound_button, &"sound" if _sound_volume > 0 else &"mute")
	home.sync_preferences(_sound_volume, _fullscreen, _music_volume, _screen_shake, _language)


func _on_phase_changed() -> void:
	_sync_update_controls()
	var phase := game.phase
	if phase != Combat.Phase.PAUSE and home.pause_settings_open():
		_close_pause_settings()
	if phase != Combat.Phase.PAUSE and _loadout.visible:
		_loadout.hide()
		_loadout_paused_hunt = false
		%Shell.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	sound_bank.set_music_state(game.region_index, phase in [Combat.Phase.PLAY, Combat.Phase.PAUSE, Combat.Phase.COLLECT])
	%Terrain.set_region(game.region_index)
	%Shell.visible = phase != Combat.Phase.TITLE and phase != Combat.Phase.CAMP
	home.visible = phase == Combat.Phase.TITLE
	hunter_select.hide()
	%Paused.visible = phase == Combat.Phase.PAUSE
	%HuntGuide.hide()
	%CollectHint.visible = phase == Combat.Phase.COLLECT
	%Result.visible = phase in [Combat.Phase.WON, Combat.Phase.LOST]
	camp.visible = phase == Combat.Phase.CAMP
	pause_button.disabled = phase not in [Combat.Phase.PLAY, Combat.Phase.COLLECT, Combat.Phase.PAUSE]
	pause_button.text = tr("继续" if phase == Combat.Phase.PAUSE else "暂停")
	Ui.set_button_icon(pause_button, &"resume" if phase == Combat.Phase.PAUSE else &"pause")
	if phase in [Combat.Phase.TITLE, Combat.Phase.CAMP]:
		_last_health = Vector2i(-1, -1)
		_last_materials = -1

	match phase:
		Combat.Phase.TITLE:
			_show_home()
		Combat.Phase.PLAY, Combat.Phase.COLLECT:
			arena.grab_focus()
		Combat.Phase.PAUSE:
			_sync_pause_labels()
			resume_button.grab_focus()
		Combat.Phase.CAMP:
			camp.present(game, progress)
		Combat.Phase.WON, Combat.Phase.LOST:
			var won := phase == Combat.Phase.WON
			%ResultSeal.texture = Ui.icon(&"trophy" if won else &"shield")
			%ResultSeal.self_modulate = HUD_ACTIVE if won else METER_LOW
			if not _result_recorded:
				_result_recorded = true
				_record_result_unlocks()
			var region: Dictionary = Catalog.REGIONS[game.region_index]
			%ResultTitle.text = tr("击败%s") % tr(String(Catalog.enemy(int(region["boss"]))["name"])) if won else tr("狩猎结束")
			var outcome := tr("第 %d 波 · 通关") % game.wave_count() if won else tr("止步第 %d 波") % (game.wave + 1)
			var stats := game.result_statistics()
			var hunter := tr(String(Catalog.HUNTERS[game.selected_hunter].name))
			%ResultSummary.text = tr("%s · %s · %s\n%s · 击倒 %d 只野兽\n%s") % [
				tr(String(region.name)), tr(HuntProgress.DIFFICULTIES[game.difficulty_index]), hunter,
				outcome, game.kills, Report.loadout_line(stats.loadout),
			]
			%ResultBossHealth.text = _remaining_boss_health(won)
			%ResultBossHealth.visible = not %ResultBossHealth.text.is_empty()
			%ResultReport.text = Report.details(stats, String(region.id), game.wave + 1)
			_show_result_report(false)
			%ResultDamage.text = Report.damage_line(stats.damage, 3)
			%ResultDamage.show()
			var output := _result_weapon_output(stats)
			%ResultWeaponOutput.text = output
			%ResultWeaponOutput.visible = not output.is_empty()
			var hint := _result_tactic() if not won else ""
			%ResultTactic.text = hint
			%ResultTactic.visible = not hint.is_empty()
			retry_button.grab_focus()
	_sync_challenge_hint()
	_sync_hud()


func _sync_pause_labels() -> void:
	%PauseChallenge.text = progress.hunt_challenge_line(game)
	%PauseChallenge.visible = not %PauseChallenge.text.is_empty()
	%PauseStatus.text = tr(_checkpoint_error)
	%PauseStatus.visible = not _checkpoint_error.is_empty()


func _remaining_boss_health(won: bool) -> String:
	if won or game.wave != game.wave_count() - 1:
		return ""
	for enemy in game.enemies:
		if enemy.tier == "boss" and enemy.hp > 0:
			return tr("%s · 剩余生命 %d/%d") % [tr(String(Catalog.enemy(enemy.kind).name)), enemy.hp, enemy.max_hp]
	return ""


func _show_result_report(show_report: bool) -> void:
	%ResultOverview.visible = not show_report
	%ResultSeal.visible = not show_report
	%ResultDetails.visible = show_report
	%ResultReportToggle.text = tr("返回结算" if show_report else "查看完整战报")
	Ui.set_button_icon(%ResultReportToggle, &"back" if show_report else &"info")
	if show_report:
		%ResultDetails.scroll_vertical = 0
		%ResultDetails.grab_focus()


func _toggle_result_report() -> void:
	var show_report: bool = not %ResultDetails.visible
	_show_result_report(show_report)
	if not show_report:
		%ResultReportToggle.grab_focus()


func _result_weapon_output(stats: Dictionary) -> String:
	var totals: Dictionary = stats.get("weapon_output", {})
	var ids := Readout.ranked_ids(totals)
	if ids.is_empty():
		return ""
	var best_weapon := ids[0]
	var name_text := tr(String(Catalog.WEAPONS[best_weapon].name))
	var numbers := Readout.output_line(totals[best_weapon].damage, totals[best_weapon].kills)
	if Combat.has_weapon_output_gaps(stats, game.wave + 1):
		return tr("已记录波次最高伤害 · %s · %s") % [name_text, numbers]
	var first_wave := game.weapon_output_start_wave()
	if first_wave > 1:
		return tr("第 %d 波起最高伤害 · %s · %s") % [first_wave, name_text, numbers]
	return tr("全局最高伤害 · %s · %s") % [name_text, numbers]


func _result_tactic() -> String:
	if game.damage_taken.is_empty():
		return ""
	var source := -1
	var most := 0
	for kind: int in game.damage_taken:
		if game.damage_taken[kind] > most:
			source = kind
			most = game.damage_taken[kind]
	if source < 0:
		return tr("下局可以试试 · 裂隙开始发亮就横移，等地面熄灭再折返。")
	var beast := Catalog.enemy(source)
	var advice := String(beast.get("advice", ""))
	if Catalog.is_boss(source):
		advice = Ui.BOSS_GUIDANCE.get(beast.get("boss_pattern", ""), advice)
	if advice.is_empty():
		match String(beast.get("behavior", "")):
			"charge", "dash": advice = "野兽蓄力时向侧面移动，躲开冲锋再回到攻击距离。"
			"armor": advice = "绕到厚甲野兽的侧面，或在营地换上破甲武器。"
			_: advice = "从兽群旁边绕行，留一条能退开的路线，等空出间隙再拾取材料。"
	return tr("下局可以试试 · %s") % tr(advice)


func _next_difficulty() -> int:
	var next := game.difficulty_index + 1
	if game.phase != Combat.Phase.WON or not _checkpoint_error.is_empty() or next >= HuntProgress.DIFFICULTIES.size():
		return -1
	return next if progress.has_cleared(game.region_index, game.difficulty_index) else -1


func _sync_next_difficulty() -> void:
	var next := _next_difficulty()
	%NextDifficulty.visible = next >= 0
	if next >= 0:
		%NextDifficulty.text = tr("挑战%s难度") % tr(HuntProgress.DIFFICULTIES[next])


func _challenge_next_difficulty() -> void:
	var next := _next_difficulty()
	if next >= 0:
		_confirm_start(game.selected_hunter, game.region_index, next)


func _sync_hud() -> void:
	_sync_hunter_effect()
	_sync_life_meter()
	%HuntContext.text = "%s · %s" % [tr(String(Catalog.REGIONS[game.region_index]["name"])), tr(HuntProgress.DIFFICULTIES[game.difficulty_index])]
	wave_label.text = "%02d/%02d" % [game.wave + 1, game.wave_count()]
	%HuntProgressFill.anchor_right = float(game.wave + 1) / game.wave_count()
	var boss := game.wave == game.wave_count() - 1
	var phase := game._resume_phase if game.phase == Combat.Phase.PAUSE else game.phase
	var collecting := phase == Combat.Phase.COLLECT
	var seconds := ceili(game.seconds_left)
	var alert := not boss and not collecting and seconds <= ALERT_SECONDS
	var clock := "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]
	time_label.text = tr("首领战") if boss else clock
	if _timer_alert != alert:
		_timer_alert = alert
		var ink := METER_LOW if alert else HUD_ACCENT
		time_label.add_theme_color_override(&"font_color", ink)
		%TimerMark.self_modulate = ink
		wave_fill.color = ink
	wave_fill.anchor_right = 1.0 if boss else clampf(game.seconds_left / maxf(1.0, Combat.COLLECT_TIME if collecting else game.wave_duration(game.wave)), 0.0, 1.0)
	kills_label.text = str(game.kills)
	_sync_materials()
	_sync_loadout()
	_sync_boss()
	if game.phase in [Combat.Phase.WON, Combat.Phase.LOST]:
		_sync_next_difficulty()


func _sync_life_meter() -> void:
	var health := Vector2i(game.player.hp, game.player.max_hp)
	if health == _last_health:
		return
	var previous := _last_health
	_last_health = health
	life_label.text = "%d/%d" % [health.x, health.y]
	var ratio := clampf(float(health.x) / maxi(1, health.y), 0.0, 1.0)
	var ink := METER_LOW if ratio <= 0.25 else METER_NORMAL
	life_label.add_theme_color_override(&"font_color", METER_LOW if ratio <= 0.25 else HP_NORMAL)
	%HealthMark.self_modulate = ink
	life_fill.color = ink
	life_fill.anchor_right = ratio
	if is_instance_valid(_life_trail_tween):
		_life_trail_tween.kill()
	if game.phase == Combat.Phase.PLAY and previous.y == health.y and previous.x > health.x:
		life_trail.anchor_right = maxf(life_trail.anchor_right, float(previous.x) / previous.y)
		_life_trail_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_life_trail_tween.tween_interval(0.10)
		_life_trail_tween.tween_property(life_trail, "anchor_right", ratio, 0.26)
	else:
		life_trail.anchor_right = ratio


func _sync_materials() -> void:
	if game.materials == _last_materials:
		return
	var gained := game.materials > _last_materials and _last_materials >= 0 and game.phase in [Combat.Phase.PLAY, Combat.Phase.COLLECT]
	_last_materials = game.materials
	materials_label.text = str(game.materials)
	if is_instance_valid(_material_tween):
		_material_tween.kill()
	materials_label.self_modulate = Color.WHITE
	if gained:
		materials_label.self_modulate = Color(1.17, 0.92, 0.62)
		_material_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_material_tween.tween_property(materials_label, "self_modulate", Color.WHITE, 0.30)


func _sync_hunter_effect() -> void:
	var effect := game.hunter_effect()
	if effect == _last_hunter_effect and _last_hunter_effect_locale == _language:
		return
	_last_hunter_effect = effect
	_last_hunter_effect_locale = _language
	%HunterEffect.visible = not effect.is_empty()
	if %HunterEffect.visible:
		var appearance: Array = HUNTER_EFFECTS[effect]
		%HunterEffectLabel.text = tr(appearance[0])
		%HunterEffectMark.texture = Ui.icon(appearance[1])
		%HunterEffectMark.self_modulate = HUD_ACTIVE


func _open_loadout(slot: int) -> void:
	if _loadout.visible or %HuntGuide.visible or home.pause_settings_open() or game.phase not in [Combat.Phase.PLAY, Combat.Phase.COLLECT, Combat.Phase.PAUSE]:
		return
	if game.weapons.count("") == game.weapons.size():
		return
	_loadout_paused_hunt = game.phase != Combat.Phase.PAUSE
	if _loadout_paused_hunt:
		game.toggle_pause()
	%Shell.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_loadout.present(game, slot)


func _close_loadout() -> void:
	_loadout.hide()
	%Shell.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if game.phase == Combat.Phase.PAUSE:
		if _loadout_paused_hunt:
			game.toggle_pause()
		else:
			%PauseLoadout.grab_focus()
	_loadout_paused_hunt = false


func _sync_loadout() -> void:
	if _last_loadout == game.weapons and _last_levels == game.weapon_levels and _last_loadout_locale == _language:
		return
	_last_loadout.assign(game.weapons)
	_last_levels.assign(game.weapon_levels)
	_last_loadout_locale = _language
	for slot in range(_equipment_slots.size()):
		var icon := _equipment_slots[slot]
		var id := game.weapons[slot]
		var button := icon.get_parent() as Button
		button.disabled = id.is_empty()
		button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
		if id.is_empty():
			icon.texture = null
			button.tooltip_text = ""
			button.accessibility_name = tr("空槽")
			continue
		var weapon: Dictionary = Catalog.WEAPONS[id]
		icon.texture = Ui.icon(StringName(weapon.get("family", id)))
		icon.self_modulate = HUD_ACTIVE if game.weapon_levels[slot] >= 3 else HUD_ACCENT if game.weapon_levels[slot] == 2 else HUD_QUIET
		button.tooltip_text = tr(String(weapon.name)) + tr(" · %d 级") % game.weapon_levels[slot]
		button.accessibility_name = tr("查看装备 · %s") % button.tooltip_text


func _sync_boss() -> void:
	if game.phase not in [Combat.Phase.PLAY, Combat.Phase.COLLECT, Combat.Phase.PAUSE]:
		%BossHeader.hide()
		return
	for enemy in game.enemies:
		if Catalog.is_boss(enemy.kind):
			var boss_name := tr(String(Catalog.enemy(enemy.kind)["name"]))
			%BossName.text = tr("%s · 弱点暴露") % boss_name if enemy.vulnerable else boss_name
			if _boss_vulnerable != enemy.vulnerable:
				_boss_vulnerable = enemy.vulnerable
				%BossMark.texture = Ui.icon(&"spear" if enemy.vulnerable else &"hunt")
				%BossMark.self_modulate = HUD_ACTIVE if enemy.vulnerable else HUD_ACCENT
			%BossHealth.max_value = enemy.max_hp
			%BossHealth.value = enemy.hp
			%BossHeader.show()
			return
	%BossHeader.hide()
