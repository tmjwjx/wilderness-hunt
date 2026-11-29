extends SceneTree

const TILE_SIZE := Vector2i(256, 76)
const TILE_COUNT := 3
const BAKE_SCALE := 3


class RootTile extends Node2D:
	const WOOD_EDGE := Color("453624")
	const MOSS := Color("696f3e")
	const BED := [
		Vector2(0, 24), Vector2(10, 12), Vector2(25, 5), Vector2(51, 1), Vector2(91, 3),
		Vector2(125, 0), Vector2(167, 3), Vector2(207, 2), Vector2(237, 6), Vector2(250, 16),
		Vector2(256, 30), Vector2(255, 51), Vector2(241, 66), Vector2(220, 74), Vector2(175, 76),
		Vector2(130, 73), Vector2(87, 76), Vector2(38, 73), Vector2(13, 66), Vector2(3, 56),
	]
	var variant := 0

	func _draw() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 1199 + variant * 167
		var bend := float([-5.0, 1.0, 7.0][variant])
		if variant == 1:
			draw_set_transform(Vector2(256, 0), 0.0, Vector2(-1.0, 1.0))
		draw_colored_polygon(PackedVector2Array(BED), Color("514733b9"))
		draw_colored_polygon(PackedVector2Array(BED.map(func(point: Vector2) -> Vector2:
			return Vector2(128, 38) + (point - Vector2(128, 38)) * Vector2(0.95, 0.85)
		)), Color("6d6148e6"))

		for index in range(82):
			var point := Vector2(rng.randf_range(13.0, 244.0), rng.randf_range(12.0, 64.0))
			var tint := Color("524735bc") if index % 3 != 0 else Color("a48b5f83")
			draw_circle(point, rng.randf_range(0.44, 1.8), tint, true, -1.0, true)
		for index in range(7):
			var at := Vector2(20.0 + index * 34.0 + rng.randf_range(-8.0, 8.0), 9.0 if index % 2 == 0 else 65.0)
			_stone(at, rng.randf_range(0.65, 1.05))

		_branch([Vector2(11, 38), Vector2(69, 34), Vector2(118, 18 + bend),
			Vector2(154, 14), Vector2(182, 7)], 10.6, 1.6, Color("826645"))
		_branch([Vector2(14, 38), Vector2(51, 49), Vector2(99, 55 + bend),
			Vector2(128, 59), Vector2(157, 68)], 12.5, 1.2, Color("7c5736"))
		_branch([Vector2(92, 39), Vector2(143, 35 + bend), Vector2(190, 49),
			Vector2(221, 57), Vector2(246, 54)], 8.0, 1.7, Color("98724a"))
		_branch([Vector2(145, 36), Vector2(171, 39), Vector2(197, 35), Vector2(221, 36)],
			4.5, 1.2, Color("755535"))
		_branch([Vector2(7, 32), Vector2(51, 27 + bend), Vector2(95, 35 - bend),
			Vector2(139, 38), Vector2(182, 27 + bend), Vector2(226, 29), Vector2(251, 21)],
			13.2, 2.0, [Color("93683e"), Color("a1784c"), Color("856342")][variant])

		for index in range(6):
			var x := 23.0 + index * 38.0 + rng.randf_range(-8.0, 8.0)
			var y := (20.0 if index % 2 == 0 else 48.0) + rng.randf_range(-5.0, 6.0)
			_moss(Vector2(x, y), rng.randf_range(0.68, 1.27))
		_fern(Vector2(33.0 + variant * 53.0, 60.0), -1.0 if variant == 1 else 1.0)
		_fern(Vector2(205.0 - variant * 24.0, 20.0), -1.0)

	func _branch(anchors: Array[Vector2], thick: float, tip: float, bark: Color) -> void:
		var curve := Curve2D.new()
		curve.bake_interval = 4.0
		for index in range(anchors.size()):
			var before := anchors[maxi(0, index - 1)]
			var after := anchors[mini(anchors.size() - 1, index + 1)]
			var handle := (after - before) * 0.15
			curve.add_point(anchors[index], -handle, handle)
		var path := curve.get_baked_points()
		draw_colored_polygon(_ribbon(path, thick + 1.8, tip + 0.9, 0.55), WOOD_EDGE)
		draw_colored_polygon(_ribbon(path, thick, tip, 0.0), bark)
		draw_colored_polygon(_ribbon(path, thick * 0.66, tip * 0.45, -1.5), bark.lightened(0.12))
		var grain := PackedVector2Array()
		for index in range(2, path.size() - 3):
			var t := float(index) / float(path.size() - 1)
			grain.append(path[index] + Vector2(0.0, -lerpf(thick * 0.44, tip * 0.33, t)))
		if grain.size() > 1:
			draw_polyline(grain, bark.lightened(0.29), 0.82, true)
		if thick > 12.6:
			_wood_knot(path, roundi(float(path.size() - 1) * (0.23 + 0.09 * variant)), bark)

	func _wood_knot(path: PackedVector2Array, index: int, bark: Color) -> void:
		var direction := path[index - 1].direction_to(path[index + 1])
		for layer in range(2):
			var contour := PackedVector2Array()
			for point in range(15):
				var angle := float(point) * TAU / 14.0
				contour.append(path[index] + direction * cos(angle) * (7.5 - 2.4 * layer)
					+ direction.orthogonal() * sin(angle) * (2.8 - 0.8 * layer))
			draw_polyline(contour, bark.darkened(0.23 + 0.07 * layer), 0.88, true)

	func _ribbon(path: PackedVector2Array, start: float, end: float, bias: float) -> PackedVector2Array:
		var upper := PackedVector2Array()
		var lower := PackedVector2Array()
		var last := path.size() - 1
		for index in range(path.size()):
			var origin := path[index] + Vector2(0.0, bias)
			var normal := (path[mini(last, index + 1)] - path[maxi(0, index - 1)]).normalized().orthogonal()
			var progress := float(index) / float(last)
			var offset := normal * lerpf(end, start, pow(1.0 - progress, 0.76))
			upper.append(origin - offset)
			lower.append(origin + offset)
		lower.reverse()
		upper.append_array(lower)
		return upper

	func _stone(at: Vector2, factor: float) -> void:
		var outline := PackedVector2Array([
			Vector2(-7, 2), Vector2(-4, -3), Vector2(1, -4), Vector2(6, -1), Vector2(7, 2), Vector2(1, 4),
		])
		for index in range(outline.size()):
			outline[index] = at + outline[index] * factor
		draw_colored_polygon(outline, Color("777464"))
		draw_line(at + Vector2(-4.0, -2.4) * factor, at + Vector2(1.5, -3.3) * factor, Color("aca38a"), 0.88, true)

	func _moss(at: Vector2, factor: float) -> void:
		for index in range(5):
			var center := at + Vector2(float(index) * 2.9, sin(float(index) * 1.73) * 2.7) * factor
			var color := MOSS.lightened(0.07 * float(index % 3))
			draw_circle(center, (3.3 if index % 2 == 0 else 2.3) * factor, color, true, -1.0, true)

	func _fern(at: Vector2, direction: float) -> void:
		var stem := Vector2(1.0 * direction, -12.0)
		draw_line(at, at + stem, Color("4b5735"), 1.3, true)
		for index in range(3):
			var node := at + stem * (0.27 * float(index + 1))
			for side in [-1.0, 1.0]:
				draw_colored_polygon(PackedVector2Array([
					node, node + Vector2(4.8 * side, -2.1), node + Vector2(3.4 * side, -4.8),
				]), MOSS.lightened(0.10 + float(index) * 0.04))


class TransparencyProbe extends Node2D:
	func _draw() -> void:
		draw_rect(Rect2(0, 0, 4, 4), Color(1.0, 1.0, 1.0, 0.5))


func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.size() != 1 or not args[0].is_absolute_path():
		printerr("Run with a native renderer and pass an absolute PNG output path.")
		quit(2)
		return
	var sheet_size := Vector2i(TILE_SIZE.x * TILE_COUNT, TILE_SIZE.y) * BAKE_SCALE
	root.unfocusable = true
	var sheet := SubViewport.new()
	sheet.size = sheet_size + Vector2i(0, 4)
	sheet.transparent_bg = true
	sheet.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sheet)
	for variant in range(TILE_COUNT):
		var clip := Control.new()
		clip.position = Vector2(variant * TILE_SIZE.x * BAKE_SCALE, 0)
		clip.size = Vector2(TILE_SIZE * BAKE_SCALE)
		clip.clip_contents = true
		sheet.add_child(clip)
		var tile := RootTile.new()
		tile.variant = variant
		tile.scale = Vector2.ONE * BAKE_SCALE
		clip.add_child(tile)
	var probe := TransparencyProbe.new()
	probe.position.y = float(sheet_size.y)
	sheet.add_child(probe)
	RenderingServer.render_loop_enabled = false
	await process_frame
	RenderingServer.force_draw(false)
	RenderingServer.force_sync()
	var image := sheet.get_texture().get_image()
	if image == null or image.is_empty():
		printerr("The forest roots render target is empty.")
		quit(1)
		return
	image.convert(Image.FORMAT_RGBA8)
	var sample := image.get_pixel(1, sheet_size.y + 1)
	if absf(sample.a - 0.5) > 0.025:
		printerr("Failed to read the transparency probe.")
		quit(1)
		return
	image.crop(sheet_size.x, sheet_size.y)
	if sample.r < 0.65:
		var data := image.get_data()
		for pixel in range(0, data.size(), 4):
			var alpha := int(data[pixel + 3])
			if alpha > 0 and alpha < 255:
				for channel in range(3):
					data[pixel + channel] = mini(255, roundi(data[pixel + channel] * 255.0 / alpha))
		image.set_data(sheet_size.x, sheet_size.y, false, Image.FORMAT_RGBA8, data)
	var result := image.save_png(args[0])
	RenderingServer.render_loop_enabled = true
	RenderingServer.force_sync()
	sheet.free()
	await process_frame
	print("Forest root sheet ", image.get_size(), ": ", error_string(result))
	quit(0 if result == OK else 1)
