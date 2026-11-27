extends "res://scripts/arena.gd"

const CYCLE := 3.2
const STRIKE_AT := 2.1

var hunter_index := 0
var _weapon_id := &"sling"
var _weapon_family := &"sling"
var _pose := HunterPose.new()
var _clock := 0.0
var _elapsed := 0.0
var _animated := false


func _ready() -> void:
	clip_contents = true
	resized.connect(queue_redraw)
	set_process(_animated)


func present_hunter(index: int, animated: bool = false) -> void:
	if hunter_index != index or _animated != animated:
		_pose.reset()
		_clock = 0.0
		_elapsed = 0.0
	hunter_index = index
	_animated = animated
	var id := String(Catalog.HUNTERS[index].weapon)
	_weapon_id = StringName(id)
	_weapon_family = StringName(Catalog.WEAPONS[id].get("family", id))
	set_process(animated)
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_elapsed += delta
	if _elapsed < 1.0 / 30.0:
		return
	var previous := _clock
	_clock = fposmod(_clock + _elapsed, CYCLE)
	var stepping := _clock >= 0.44 and _clock < 1.76
	var direction := cos((_clock - 0.44) * TAU / 1.32)
	_pose.tick(_elapsed, Vector2.RIGHT * (direction * 180.0 * _elapsed if stepping else 0.0))
	if previous < STRIKE_AT and _clock >= STRIKE_AT:
		_pose.attack(_weapon_family, Vector2.RIGHT)
	_elapsed = 0.0
	queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2.ZERO)
	var trim: Color = HunterArt.PROFILES[hunter_index].trim
	draw_rect(Rect2(Vector2.ZERO, size), Color("251a15").lerp(trim, 0.20))
	var center := size * Vector2(0.5, 0.51)
	for layer in range(4):
		draw_circle(center, minf(size.x, size.y) * (0.27 + layer * 0.058), Color(trim, 0.054), true, -1.0, true)
	var plate := size * Vector2(0.5, 0.77)
	draw_set_transform(plate, 0.0, Vector2(1.0, 0.26))
	draw_circle(Vector2.ZERO, minf(size.x * 0.36, size.y * 0.44), Color(trim.darkened(0.42), 0.63), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	var stride_progress := clampf((_clock - 0.44) / 1.32, 0.0, 1.0)
	var travel := sin(stride_progress * TAU) * minf(size.x * 0.08, 24.0) if _animated else 0.0
	var factor := minf(size.x / 131.0, size.y / (110.0 if _animated else 102.0))
	paint_hunter(center + Vector2(travel, size.y * 0.013), hunter_index, _weapon_id, _pose, factor)
