extends "res://scripts/arena.gd"

const Terrain := preload("res://scripts/terrain.gd")

var region_index := -1
var _terrain: Control
var _route_axis := ""


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_terrain = Terrain.new()
	_terrain.show_behind_parent = true
	_terrain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_terrain)
	_terrain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game = Combat.new()
	resized.connect(_sync_size)
	show_ground(0)


func show_ground(index: int) -> void:
	if region_index == index and _route_axis.is_empty():
		return
	_setup(index, 2)
	_refresh_preview()


func show_route(index: int, completed_waves: int, route_slot: int) -> void:
	_setup(index, completed_waves)
	var route: Dictionary = game.region().routes[completed_waves][route_slot]
	game._route_chosen_after = completed_waves
	game._chosen_route = route_slot
	_route_axis = String(route.spawn_axis)
	_refresh_preview()


func _setup(index: int, wave_index: int) -> void:
	region_index = index
	_route_axis = ""
	_terrain.set_region(index)
	game.start(0, index)
	game.wave = wave_index


func _refresh_preview() -> void:
	game.hazards.clear()
	game._prepare_hazards()
	_sync_size()
	queue_redraw()


func _draw() -> void:
	if game == null:
		return
	for index in range(game.hazards.size()):
		var sample := game.hazards[index].duplicate()
		sample["active"] = true
		_draw_hazard(sample, index)
	_draw_route_marks()


func _draw_route_marks() -> void:
	if _route_axis.is_empty():
		return
	draw_set_transform(Vector2.ZERO)
	var horizontal := _route_axis == "horizontal"
	var direction := Vector2.RIGHT if horizontal else Vector2.DOWN
	var inset := 7.0
	var middle := size * 0.5
	var edge_offset := (middle.x - inset) if horizontal else (middle.y - inset)
	_route_arrow(middle - direction * edge_offset, direction)
	_route_arrow(middle + direction * edge_offset, -direction)
	var cache := game.field_cache_for(game.wave)
	if not cache.is_empty():
		var at := game._field_cache_position(Vector2(cache.at) * game.size) * _scale
		var points := PackedVector2Array([at + Vector2(0, -5), at + Vector2(5, 0),
			at + Vector2(0, 5), at + Vector2(-5, 0)])
		draw_colored_polygon(points, Color("ffe0a4"))
		points.append(points[0])
		draw_polyline(points, Color("493021"), 1.3, true)


func _route_arrow(start: Vector2, direction: Vector2) -> void:
	var end := start + direction * 18.0
	var tail := end - direction * 5.0
	var across := direction.orthogonal() * 4.0
	var line := PackedVector2Array([start, end, tail + across, end, tail - across])
	draw_polyline(line, Color("493021"), 4.2, true)
	draw_polyline(line, Color("ffe0a4"), 2.0, true)
