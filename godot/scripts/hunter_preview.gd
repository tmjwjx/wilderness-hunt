extends "res://scripts/arena.gd"

const PREVIEW_SECONDS := 3.6
const PREVIEW_MIN_FIELD := Vector2(308.0, 176.0)

var hunter_index := 0
var _weapon_id := &"sling"
var _clock := PREVIEW_SECONDS
var _animated := false


func _ready() -> void:
	clip_contents = true
	resized.connect(queue_redraw)
	set_physics_process(_animated)


func present_hunter(index: int, animated: bool = false) -> void:
	if hunter_index != index or _animated != animated:
		_clock = PREVIEW_SECONDS
	hunter_index = index
	_animated = animated
	_weapon_id = StringName(Catalog.HUNTERS[index].weapon)
	if animated and game == null:
		attach(Combat.new())
		set_screen_shake(false)
	set_physics_process(animated)
	queue_redraw()


func _sync_size() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	_scale = minf(size.x / PREVIEW_MIN_FIELD.x, size.y / PREVIEW_MIN_FIELD.y)
	game.set_size(size / _scale)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if not is_visible_in_tree() or size.x < 1.0 or size.y < 1.0:
		return
	if _clock >= PREVIEW_SECONDS or game.phase != Combat.Phase.PLAY:
		_start_preview()
	_clock += delta
	var retreat := Vector2(-0.24, -0.10) if _clock >= 0.34 and _clock < 0.88 else Vector2.ZERO
	game.step(delta, retreat)
	tick(delta)


func _start_preview() -> void:
	_clock = 0.0
	# The selected card has its own arena, with a short wave and two targets.
	game.start(hunter_index)
	game.hazards.clear()
	game._spawn_in = PREVIEW_SECONDS + 1.0
	game.player.position = game.size * Vector2(0.27, 0.60)
	var reach := float(game.weapon_passive_stats(0).range)
	var ahead := minf(reach * 0.68, game.size.x * 0.45)
	var at := game.player.position + Vector2(ahead, -7.0)
	game._spawn_enemy(at, Catalog.EnemyKind.BOAR)
	game._spawn_enemy(at + Vector2(minf(29.0, reach * 0.22), 15.0), Catalog.EnemyKind.BOAR)
	reset_effects()


func _draw() -> void:
	draw_set_transform(Vector2.ZERO)
	var trim: Color = HunterArt.PROFILES[hunter_index].trim
	if _animated:
		var earth := Color("aa8054").lerp(trim, 0.15)
		draw_rect(Rect2(Vector2.ZERO, size), earth)
		draw_rect(Rect2(Vector2(3, 3), size - Vector2(6, 6)), earth.darkened(0.22), false, 1.0)
		if game != null and game.phase == Combat.Phase.PLAY and game.selected_hunter == hunter_index:
			super._draw()
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("251a15").lerp(trim, 0.20))
	var center := size * Vector2(0.5, 0.51)
	for layer in range(4):
		draw_circle(center, minf(size.x, size.y) * (0.27 + layer * 0.058), Color(trim, 0.054), true, -1.0, true)
	var plate := size * Vector2(0.5, 0.77)
	draw_set_transform(plate, 0.0, Vector2(1.0, 0.26))
	draw_circle(Vector2.ZERO, minf(size.x * 0.36, size.y * 0.44), Color(trim.darkened(0.42), 0.63), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	var factor := minf(size.x / 131.0, size.y / 102.0)
	paint_hunter(center + Vector2(0.0, size.y * 0.013), hunter_index, _weapon_id, _hunter_pose, factor)
