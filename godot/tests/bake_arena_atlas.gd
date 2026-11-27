extends SceneTree
# Regenerate with a native Godot window: godot --path godot --script res://tests/bake_arena_atlas.gd

const Arena = preload("res://scripts/arena.gd")


class Sheet extends "res://scripts/arena.gd":
	func _ready() -> void:
		game = Combat.new()
		_scale = ATLAS_SCALE

	func _draw() -> void:
		for kind in range(Catalog.enemy_count()):
			for hit in [false, true]:
				_draw_beast(atlas_center(beast_cell(kind, hit)), kind, 1.0, 1.0, hit)
			if not Catalog.is_boss(kind):
				for stride in range(2):
					var center := atlas_center(beast_walk_cell(kind, stride))
					_draw_beast(center, kind, 1.0, 1.0, false, Color.WHITE, Vector2.ONE, float(stride * 2 - 1))
		for hunter in range(Catalog.HUNTERS.size()):
			game.selected_hunter = hunter
			for hit in [false, true]:
				_draw_hunter(atlas_center(hunter_cell(hunter, hit)), 1.0, 1.0, hit)
		for weapon in HUNTER_WEAPONS:
			_place(weapon_atlas_center(weapon))
			_draw_held_weapon(weapon)
		_draw_material(atlas_center(material_cell()), 1)
		_draw_pebble(atlas_center(material_cell() + 1), 0.0)
		_place(atlas_center(material_cell() + 2))
		draw_circle(Vector2.ZERO, 2.3, Color.WHITE, true, -1.0, true)
		_place(atlas_center(material_cell() + 3))
		draw_rect(Rect2(-5, -5, 10, 10), Color(0.8, 0.4, 0.2, 0.5))


func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("The sprite atlas needs a native render target.")
		quit(1)
		return

	root.size = Vector2i(320, 192)
	var viewport := SubViewport.new()
	viewport.size = Arena.atlas_size()
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.add_child(Sheet.new())
	root.add_child(viewport)
	await RenderingServer.frame_post_draw

	var image := viewport.get_texture().get_image()
	if image == null or image.is_empty():
		printerr("The sprite atlas render target is empty.")
		quit(1)
		return
	image.convert(Image.FORMAT_RGBA8)
	var probe := Vector2i(Arena.atlas_center(Arena.material_cell() + 3) * Arena.ATLAS_SCALE)
	var sampled := image.get_pixelv(probe)
	if absf(sampled.a - 0.5) > 0.025:
		printerr("Atlas transparency probe is missing: ", sampled)
		quit(1)
		return

	# Native transparent targets may store premultiplied colors.
	if sampled.r < 0.65:
		var bytes := image.get_data()
		for pixel in range(0, bytes.size(), 4):
			var alpha := int(bytes[pixel + 3])
			if alpha > 0 and alpha < 255:
				for channel in range(3):
					bytes[pixel + channel] = mini(255, roundi(bytes[pixel + channel] * 255.0 / alpha))
		image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, bytes)
	image.fill_rect(Rect2i(probe - Vector2i(14, 14), Vector2i(28, 28)), Color.TRANSPARENT)

	for kind in range(Sheet.Catalog.enemy_count()):
		for hit in [false, true]:
			if not _check_frame(image, Arena.beast_cell(kind, hit), Arena.beast_frame(kind)):
				quit(1)
				return
		if not Sheet.Catalog.is_boss(kind):
			for stride in range(2):
				if not _check_frame(image, Arena.beast_walk_cell(kind, stride), Arena.beast_frame(kind)):
					quit(1)
					return
	for hunter in range(Sheet.Catalog.HUNTERS.size()):
		for hit in [false, true]:
			if not _check_frame(image, Arena.hunter_cell(hunter, hit), Arena.HUNTER_FRAME):
				quit(1)
				return

	var path := ProjectSettings.globalize_path(Arena.ATLAS_PATH)
	var result := image.save_png(path)
	if result == OK:
		print("Saved ", image.get_size(), " arena atlas to ", path)
	else:
		printerr("Could not save arena atlas: ", result)
	quit(0 if result == OK else 1)


func _check_frame(image: Image, index: int, frame: Vector2) -> bool:
	var center := Arena.atlas_center(index) * Arena.ATLAS_SCALE
	var cell_size := Arena.ATLAS_CELL * Arena.ATLAS_SCALE
	var tile := Rect2i(Vector2i(center - cell_size * 0.5), Vector2i(cell_size))
	var artwork := image.get_region(tile).get_used_rect()
	var safe_bounds := Rect2i(Vector2i((cell_size - frame * Arena.ATLAS_SCALE) * 0.5), Vector2i(frame * Arena.ATLAS_SCALE))
	if artwork.has_area() and safe_bounds.encloses(artwork):
		return true
	printerr("Arena sprite ", index, " has invalid bounds ", artwork, ", expected within ", safe_bounds)
	return false
