extends Control

const Combat = preload("res://scripts/combat.gd")
const ArenaView = preload("res://scripts/arena.gd")
const SoundBank = preload("res://scripts/sound_bank.gd")
const HomeScreen = preload("res://scripts/home.gd")
const CampView = preload("res://scripts/camp_view.gd")
const HunterSelect = preload("res://scripts/hunter_select.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const RunStore = preload("res://scripts/run_store.gd")
const HuntProgress = preload("res://scripts/hunt_progress.gd")
const METER_NORMAL := Color("74834a")
const METER_LOW := Color("ad4730")
const HP_NORMAL := Color("332218")

var game := Combat.new()
var progress := HuntProgress.new()
var best := 0
var _saved_best := 0
var score_path := "user://records.cfg"
var preferences_path := "user://settings.cfg"
var hunt_path := "user://active_hunt.cfg"
var profile_path := "user://hunt_progress.cfg"
var _confirmation := ConfirmationDialog.new()
var _confirmed_action: Callable
var _checkpoint_error := ""
var _controller := -1
var _result_recorded := false
var _unlocks := PackedStringArray()
var _last_health := Vector2i(-1, -1)
var _sound_volume := 100
var _audible_volume := 100
var _fullscreen := false

@onready var arena: ArenaView = %Arena
@onready var sound_bank: SoundBank = $SoundBank
@onready var home: HomeScreen = %Home
@onready var camp: CampView = %Camp
@onready var hunter_select: HunterSelect = %HunterSelect
@onready var pause_button: Button = %Pause
@onready var resume_button: Button = %Resume
@onready var retry_button: Button = %Retry
@onready var sound_button: Button = %Sound
@onready var materials_label: Label = %Materials
@onready var life_label: Label = %Health
@onready var wave_label: Label = %Wave
@onready var time_label: Label = %Timer
@onready var kills_label: Label = %Kills
@onready var best_label: Label = %Best
@onready var life_fill: ColorRect = %LifeFill


func _ready() -> void:
	get_window().min_size = Vector2i(720, 450)
	_place_main_window()
	var record := ConfigFile.new()
	if record.load(score_path) == OK:
		best = maxi(0, int(record.get_value("score", "best", 0)))
	_saved_best = best
	best_label.text = str(best)
	progress.load_from(profile_path)
	Input.joy_connection_changed.connect(_on_controller_connection)
	var controllers := Input.get_connected_joypads()
	if not controllers.is_empty():
		_set_controller(controllers[0])
	arena.attach(game)
	game.phase_changed.connect(_on_phase_changed)
	game.cue_played.connect(sound_bank.play)
	game.checkpoint_changed.connect(_save_checkpoint)
	home.start_requested.connect(_open_hunter_selection)
	home.continue_requested.connect(_resume_hunt)
	home.quit_requested.connect(func(): get_tree().quit())
	home.volume_changed.connect(_set_volume)
	home.fullscreen_changed.connect(_set_fullscreen)
	retry_button.pressed.connect(func(): _start_game(game.selected_hunter, game.region_index, game.difficulty_index))
	%RetryResultSave.pressed.connect(_retry_result_save)
	hunter_select.hunt_selected.connect(_confirm_start)
	hunter_select.cancel_requested.connect(_return_from_selection)
	camp.exit_requested.connect(_save_and_return)
	pause_button.pressed.connect(game.toggle_pause)
	resume_button.pressed.connect(game.toggle_pause)
	%SaveReturn.pressed.connect(_save_and_return)
	%EndRun.pressed.connect(_confirm_abandon)
	%ReturnHome.pressed.connect(game.return_to_title)
	sound_button.toggled.connect(_set_sound_enabled)
	add_child(_confirmation)
	_confirmation.confirmed.connect(_run_confirmed_action)
	_confirmation.canceled.connect(func(): _confirmed_action = Callable())
	_load_preferences()
	_on_phase_changed()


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
	if event is InputEventJoypadButton and event.pressed:
		_set_controller(event.device)
	elif event is InputEventJoypadMotion and absf(event.axis_value) >= 0.35:
		_set_controller(event.device)
	elif (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed():
		_set_controller(-1)
	if event.is_action_pressed(&"pause_run") and game.phase in [Combat.Phase.PLAY, Combat.Phase.PAUSE, Combat.Phase.COLLECT]:
		get_viewport().set_input_as_handled()
		game.toggle_pause()


func _set_controller(device: int) -> void:
	if device == _controller:
		return
	_controller = device
	var using_controller := device >= 0
	home.set_controller_hints(using_controller)
	%Controls.text = "左摇杆 / 方向键  移动      菜单键  暂停" if using_controller else "WASD / 方向键  移动      Esc  暂停"


func _on_controller_connection(device: int, connected: bool) -> void:
	if not connected and device == _controller:
		_set_controller(-1)
		if game.phase in [Combat.Phase.PLAY, Combat.Phase.COLLECT]:
			game.toggle_pause()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and game.phase in [Combat.Phase.PLAY, Combat.Phase.COLLECT]:
		game.toggle_pause()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		_save_best_record()


func _open_hunter_selection() -> void:
	home.hide()
	hunter_select.present(progress)


func _return_from_selection() -> void:
	hunter_select.hide()
	_show_home()


func _confirm_start(index: int, region: int = 0, difficulty: int = 0) -> void:
	if not progress.hunter_available(index) or not progress.region_available(region) or not progress.difficulty_available(region, difficulty):
		return
	if _has_checkpoint():
		_confirm(
			"开始新的狩猎",
			"开始新的一局会替换现有的可继续狩猎记录。",
			"开始新局",
			_start_game.bind(index, region, difficulty)
		)
	else:
		_start_game(index, region, difficulty)


func _start_game(index: int = 0, region: int = 0, difficulty: int = 0) -> void:
	hunter_select.hide()
	arena.reset_effects()
	_result_recorded = false
	_unlocks.clear()
	game.start(index, region, difficulty)


func _resume_hunt() -> void:
	arena.reset_effects()
	_result_recorded = false
	_unlocks.clear()
	if not game.restore(RunStore.read(hunt_path)):
		_show_home()
		home.show_run_status("无法继续这次狩猎，可以开始新局。")


func _has_checkpoint() -> bool:
	return Combat.is_valid_snapshot(RunStore.read(hunt_path))


func _show_home() -> void:
	home.show_menu(best, _has_checkpoint(), progress.run_count, progress.clear_count)
	if not _checkpoint_error.is_empty():
		home.show_run_status(_checkpoint_error)


func _save_checkpoint() -> Error:
	_save_best_record()
	var data: Dictionary = game.snapshot()
	if data.is_empty() and game.phase in [Combat.Phase.WON, Combat.Phase.LOST] and progress.last_save_error != OK:
		var message := "狩猎结果未写入，已保留可继续的狩猎进度。" if _has_checkpoint() else "狩猎结果未写入，请重试。"
		_show_checkpoint_error(message)
		return progress.last_save_error
	var error := RunStore.clear(hunt_path) if data.is_empty() else RunStore.save(hunt_path, data)
	var message := ""
	if error != OK:
		message = "无法清除已结束的狩猎进度。" if data.is_empty() else "进度未保存，请重试保存。"
		push_warning("Could not save hunt: %s" % error_string(error))
	_show_checkpoint_error(message)
	return error


func _save_best_record() -> void:
	best = maxi(best, game.kills)
	if best <= _saved_best:
		return
	var record := ConfigFile.new()
	record.load(score_path)
	best = maxi(best, int(record.get_value("score", "best", 0)))
	best_label.text = str(best)
	record.set_value("score", "best", best)
	var error := RunStore.write_config(score_path, record)
	if error == OK:
		_saved_best = best
	else:
		push_warning("Could not save best score: %s" % error_string(error))


func _save_and_return() -> void:
	if _save_checkpoint() == OK:
		game.return_to_title()


func _show_checkpoint_error(message: String) -> void:
	_checkpoint_error = message
	var present := not message.is_empty()
	%CheckpointStatus.text = "存档异常" if present else ""
	%CheckpointStatus.visible = present
	%PauseStatus.text = message
	%PauseStatus.visible = present
	camp.show_save_error(message)
	if game.phase in [Combat.Phase.WON, Combat.Phase.LOST]:
		%ResultStatus.text = message
		%ResultStatus.visible = present
		%RetryResultSave.visible = present
		retry_button.disabled = present
		if present:
			%RetryResultSave.grab_focus()


func _retry_result_save() -> void:
	if game.phase not in [Combat.Phase.WON, Combat.Phase.LOST]:
		return
	progress.record_result(game)
	if _save_checkpoint() == OK:
		retry_button.grab_focus()


func _confirm_abandon() -> void:
	_confirm(
		"结束本局",
		"结束本局会清除可继续狩猎的进度。",
		"结束本局",
		_abandon_hunt
	)


func _abandon_hunt() -> void:
	if RunStore.clear(hunt_path) == OK:
		_save_best_record()
		_show_checkpoint_error("")
		game.return_to_title()
	else:
		_show_checkpoint_error("无法清除狩猎进度，请重试。")


func _confirm(title_text: String, message: String, action_text: String, action: Callable) -> void:
	_confirmed_action = action
	_confirmation.title = title_text
	_confirmation.dialog_text = message
	_confirmation.ok_button_text = action_text
	_confirmation.cancel_button_text = "取消"
	_confirmation.popup_centered(Vector2i(440, 180))


func _run_confirmed_action() -> void:
	var action := _confirmed_action
	_confirmed_action = Callable()
	if action.is_valid():
		action.call()


func _set_sound_enabled(enabled: bool) -> void:
	_set_volume(_audible_volume if enabled else 0)


func _load_preferences() -> void:
	var settings := ConfigFile.new()
	if settings.load(preferences_path) == OK:
		_sound_volume = clampi(int(settings.get_value("audio", "volume", 100)), 0, 100)
		_audible_volume = clampi(int(settings.get_value("audio", "last_audible", 100)), 1, 100)
		_fullscreen = bool(settings.get_value("display", "fullscreen", false))
	_sync_preferences()
	if _fullscreen:
		_apply_window_mode()


func _save_preferences() -> void:
	var settings := ConfigFile.new()
	settings.set_value("audio", "volume", _sound_volume)
	settings.set_value("audio", "last_audible", _audible_volume)
	settings.set_value("display", "fullscreen", _fullscreen)
	var error := settings.save(preferences_path)
	if error != OK:
		push_warning("Could not save preferences: %s" % error_string(error))


func _set_volume(percent: int) -> void:
	_sound_volume = clampi(percent, 0, 100)
	if _sound_volume > 0:
		_audible_volume = _sound_volume
	_sync_preferences()
	_save_preferences()


func _set_fullscreen(enabled: bool) -> void:
	_fullscreen = enabled
	_apply_window_mode()
	_sync_preferences()
	_save_preferences()


func _apply_window_mode() -> void:
	var window := get_window()
	if DisplayServer.get_name() != "headless" and not window.is_embedded():
		window.mode = Window.MODE_FULLSCREEN if _fullscreen else Window.MODE_WINDOWED


func _sync_preferences() -> void:
	sound_bank.set_volume(_sound_volume)
	sound_button.set_pressed_no_signal(_sound_volume > 0)
	sound_button.text = "音效开" if _sound_volume > 0 else "音效关"
	home.sync_preferences(_sound_volume, _fullscreen)


func _on_phase_changed() -> void:
	var phase := game.phase
	%Terrain.set_region(game.region_index)
	%Shell.visible = phase != Combat.Phase.TITLE and phase != Combat.Phase.CAMP
	home.visible = phase == Combat.Phase.TITLE
	hunter_select.hide()
	%Paused.visible = phase == Combat.Phase.PAUSE
	%CollectHint.visible = phase == Combat.Phase.COLLECT
	%Result.visible = phase in [Combat.Phase.WON, Combat.Phase.LOST]
	camp.visible = phase == Combat.Phase.CAMP
	pause_button.disabled = phase not in [Combat.Phase.PLAY, Combat.Phase.COLLECT, Combat.Phase.PAUSE]
	pause_button.text = "继续" if phase == Combat.Phase.PAUSE else "暂停"

	match phase:
		Combat.Phase.TITLE:
			_show_home()
		Combat.Phase.PLAY, Combat.Phase.COLLECT:
			arena.grab_focus()
		Combat.Phase.PAUSE:
			%PauseStatus.visible = not _checkpoint_error.is_empty()
			resume_button.grab_focus()
		Combat.Phase.CAMP:
			camp.present(game)
		Combat.Phase.WON, Combat.Phase.LOST:
			var won := phase == Combat.Phase.WON
			if not _result_recorded:
				_result_recorded = true
				_unlocks = progress.record_result(game)
			var region: Dictionary = Catalog.REGIONS[game.region_index]
			%ResultTitle.text = "击败%s" % Catalog.enemy(int(region["boss"]))["name"] if won else "狩猎结束"
			var outcome := "第 %d 波 · 通关" % game.wave_count() if won else "止步第 %d 波" % (game.wave + 1)
			var equipment: Array[String] = []
			for id in game.weapons:
				if not id.is_empty():
					equipment.append(String(Catalog.WEAPONS[id]["name"]))
			%ResultSummary.text = "%s · %s\n%s · 击倒 %d 只野兽\n%s" % [
				region["name"], HuntProgress.DIFFICULTIES[game.difficulty_index], outcome, game.kills, "  /  ".join(equipment),
			]
			%ResultUnlocks.text = "新解锁 · %s" % "、".join(_unlocks)
			%ResultUnlocks.visible = not _unlocks.is_empty()
			retry_button.grab_focus()
	_sync_hud()


func _sync_hud() -> void:
	var current_health := Vector2i(game.player.hp, game.player.max_hp)
	if current_health != _last_health:
		_last_health = current_health
		life_label.text = "%d/%d" % [current_health.x, current_health.y]
		var ratio := float(current_health.x) / current_health.y
		var low := ratio <= 0.25
		life_label.add_theme_color_override(&"font_color", METER_LOW if low else HP_NORMAL)
		life_fill.color = METER_LOW if low else METER_NORMAL
		life_fill.anchor_right = ratio
	%HuntContext.text = "%s · %s" % [Catalog.REGIONS[game.region_index]["name"], HuntProgress.DIFFICULTIES[game.difficulty_index]]
	wave_label.text = "%02d/%02d" % [game.wave + 1, game.wave_count()]
	var seconds := ceili(game.seconds_left)
	var timer := "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]
	time_label.text = "首领战" if game.wave == game.wave_count() - 1 else timer
	kills_label.text = str(game.kills)
	materials_label.text = str(game.materials)
	_sync_boss()


func _sync_boss() -> void:
	for enemy in game.enemies:
		if Catalog.is_boss(enemy.kind):
			var boss_name := String(Catalog.enemy(enemy.kind)["name"])
			%BossName.text = boss_name + " · 弱点暴露" if enemy.vulnerable else boss_name
			%BossHealth.max_value = enemy.max_hp
			%BossHealth.value = enemy.hp
			%BossHeader.show()
			return
	%BossHeader.hide()
