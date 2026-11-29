extends SceneTree

const Main = preload("res://main.tscn")
const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/hunt_catalog.gd")
const VIEW_SIZE := Vector2i(1728, 1080)
const LOGICAL_SIZE := Vector2i(1200, 750)
const MIN_CHANNEL_CHANGE := 0.04
const CASES := [
	[0, 0, "rift_boar_lane"],
	[1, 0, "ape_stone"],
	[2, 0, "greatjaw_bite_flood"],
	[2, 2, "greatjaw_tail"],
	[3, 0, "ashback_fissures"],
	[3, 0, "ashback_eruption"],
]

var _scene: Control
var _target := SubViewport.new()
var _folder: String
var _game: Combat


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "macOS" or args.size() != 1 or not args[0].is_absolute_path():
		printerr("Use the native macOS renderer and pass a fresh, absolute output directory.")
		quit(2)
		return
	var output := DirAccess.open(args[0])
	if output == null or not output.get_files().is_empty() or not output.get_directories().is_empty():
		printerr("The output directory must exist and be empty.")
		quit(2)
		return
	_folder = args[0]
	_target.size = VIEW_SIZE
	_target.size_2d_override = LOGICAL_SIZE
	_target.size_2d_override_stretch = true
	_target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_target)
	_scene = Main.instantiate()
	_scene.profile_path = _folder.path_join("profile.cfg")
	_scene.score_path = _folder.path_join("records.cfg")
	_scene.hunt_path = _folder.path_join("hunt.cfg")
	_scene.preferences_path = _folder.path_join("settings.cfg")
	_scene.tutorial_path = _folder.path_join("tutorial.cfg")
	_target.add_child(_scene)
	_scene.set_physics_process(false)
	_scene._tutorial_seen = true
	_scene._set_volume(0)
	_scene._set_music_volume(0)
	_game = _scene.game
	root.min_size = Vector2i(160, 76)
	root.size = Vector2i(300, 115)
	root.unfocusable = true
	RenderingServer.render_loop_enabled = false
	process_frame.connect(_render)
	await create_timer(0.5).timeout
	var failed := false
	for fixture in CASES:
		if not await _capture_fixture(fixture):
			printerr("Warning edge was hidden or the fixture could not be captured: ", fixture[2])
			failed = true
	process_frame.disconnect(_render)
	RenderingServer.render_loop_enabled = true
	RenderingServer.force_sync()
	_target.free()
	await process_frame
	quit(1 if failed else 0)


func _capture_fixture(fixture: Array) -> bool:
	var region: int = fixture[0]
	var label: String = fixture[2]
	_game.rng.seed = 19207 + region
	_scene._start_game(0, region, 0)
	_game.wave = _game.wave_count() - 1
	_game._begin_wave(true, false)
	var boss := _game.enemies[0]
	boss.position = Vector2(370, 265)
	_game.player.position = Vector2(626, 274)
	boss.attack_count = fixture[1]
	if label == "greatjaw_bite_flood":
		boss.hp = floori(boss.max_hp * 0.37)
	_game._start_windup(boss, boss.position.direction_to(_game.player.position))
	boss.attack_progress = 0.60 if label == "ape_stone" else 0.89
	_game.player.position = Vector2(817, 480)

	var samples: Array[Vector2] = []
	var hazard: Dictionary = {}
	match label:
		"rift_boar_lane", "greatjaw_bite_flood":
			var direction := boss.attack_direction
			for along in [0.41, 0.56, 0.68, 0.78, 0.87]:
				for side in [-1.0, 1.0]:
					samples.append(boss.position + direction * boss.attack_range * along + direction.orthogonal() * boss.lane_half_width() * side)
			if label == "greatjaw_bite_flood":
				for bank in _game.hazards:
					if not bank.warning:
						continue
					hazard = bank
					var bank_rect: Rect2 = bank.rect
					samples.append(bank_rect.position + Vector2(46, 0))
					samples.append(bank_rect.position + Vector2(86, 0))
		"ape_stone":
			for angle in range(0, 360, 30):
				samples.append(boss.attack_target + Vector2.from_angle(deg_to_rad(angle)) * boss.attack_range)
		"greatjaw_tail":
			for angle in range(-80, 81, 20):
				samples.append(boss.position + Vector2.from_angle(boss.attack_direction.angle() + deg_to_rad(angle)) * boss.attack_range)
		_:
			hazard = _game.hazards[0]
			var rect: Rect2 = hazard.rect
			var eruption := label == "ashback_eruption"
			var elapsed := Combat.ASHBACK_FISSURE_WARNING + 0.12 if eruption else Combat.ASHBACK_FISSURE_WARNING * 0.7
			_game._update_fissure(hazard, elapsed, 0.0, Combat.ASHBACK_FISSURE_WARNING,
				Combat.ASHBACK_FISSURE_WARNING + Combat.ASHBACK_FISSURE_ACTIVE)
			for along in [0.12, 0.22, 0.34, 0.42, 0.57]:
				var y: float = rect.position.y + rect.size.y * along
				var margin := 0.0 if eruption else 3.0
				samples.append(Vector2(rect.position.x + margin, y))
				samples.append(Vector2(rect.end.x - margin, y))

	# Put opaque beast bodies directly over the test points, then fill the nearby floor.
	var boar := Catalog.EnemyKind.BOAR
	for sample in samples:
		_game.enemies.append(Combat.Enemy.new(sample + Vector2(0, 4), boar, Catalog.enemy(boar)))
	for index in range(44):
		var point := Vector2(305 + (index % 10) * 68, 104 + floorf(float(index) / 10.0) * 89)
		_game.enemies.append(Combat.Enemy.new(point, boar, Catalog.enemy(boar)))
	var crowded := await _read_frame()
	if _game.phase != Combat.Phase.PLAY or crowded == null or crowded.save_png(_folder.path_join(label + ".png")) != OK:
		return false

	boss.attack_progress = 0.0
	boss.attack = Combat.Attack.SEEK
	if not hazard.is_empty():
		hazard.warning = false
		hazard.active = false
	var control := await _read_frame()
	if control == null:
		return false
	var changes := PackedFloat32Array()
	var visible_points := 0
	for sample in samples:
		var position: Vector2 = _scene.arena.get_global_transform() * (sample * _scene.arena._scale)
		var pixel := Vector2i((position * (Vector2(VIEW_SIZE) / Vector2(LOGICAL_SIZE))).round())
		var a := crowded.get_pixelv(pixel)
		var b := control.get_pixelv(pixel)
		var channel_change := maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b)))
		changes.append(channel_change)
		if channel_change >= MIN_CHANNEL_CHANGE:
			visible_points += 1
	print(JSON.stringify({
		"case": label, "changes": Array(changes), "beasts": _game.enemies.size(),
		"visible_points": visible_points, "sample_points": samples.size(),
		"version": ProjectSettings.get_setting("application/config/version"),
	}))
	return visible_points == samples.size()


func _read_frame() -> Image:
	_scene.arena.queue_redraw()
	for index in range(4):
		await process_frame
	RenderingServer.force_sync()
	var image := _target.get_texture().get_image()
	return image if image != null and image.get_size() == VIEW_SIZE else null


func _render() -> void:
	RenderingServer.force_draw(false)
