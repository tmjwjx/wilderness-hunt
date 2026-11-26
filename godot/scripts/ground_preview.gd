extends "res://scripts/arena.gd"

const Terrain := preload("res://scripts/terrain.gd")

var region_index := -1
var _terrain: Control


func _ready() -> void:
	clip_contents = true
	_terrain = Terrain.new()
	_terrain.show_behind_parent = true
	_terrain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_terrain)
	_terrain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game = Combat.new()
	resized.connect(_sync_size)
	show_ground(0)


func show_ground(index: int) -> void:
	if region_index == index:
		return
	region_index = index
	_terrain.set_region(index)
	game.start(0, index)
	game.wave = 2
	game.hazards.clear()
	game._prepare_hazards()
	_sync_size()
	queue_redraw()


func _draw() -> void:
	if game == null:
		return
	for hazard in game.hazards:
		var sample := hazard.duplicate()
		sample["active"] = true
		_draw_hazard(sample)
