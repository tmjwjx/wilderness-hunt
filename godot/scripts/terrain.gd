extends Control

const GROUND := [Color("d4aa6d"), Color("a9a174"), Color("8e9b80"), Color("88726a")]
const RIDGE := [Color("a87a4e"), Color("676644"), Color("536a58"), Color("544544")]
const DUST_LIGHT := [Color("edc88b29"), Color("c2bd8b43"), Color("b1c9a13d"), Color("c6a68d32")]
const DUST_DARK := [Color("a3754121"), Color("5d654d42"), Color("425d523b"), Color("4c41444c")]
const SEED := 715

var _scale := 1.0
var _region := 0


func _ready() -> void:
	resized.connect(queue_redraw)


func set_region(index: int) -> void:
	if _region != index:
		_region = clampi(index, 0, GROUND.size() - 1)
		queue_redraw()


func _draw() -> void:
	if size.y < 1.0:
		return
	_scale = size.y / 620.0
	var bounds := size / _scale
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 109 * _region
	_place(Vector2.ZERO)
	draw_rect(Rect2(Vector2.ZERO, bounds), GROUND[_region])

	for i in range(25):
		var at := Vector2(rng.randf_range(0, bounds.x), rng.randf_range(0, bounds.y))
		var radius := Vector2(rng.randf_range(29, 177), rng.randf_range(13, 61))
		_place(at, rng.randf_range(-0.32, 0.32), radius)
		draw_circle(Vector2.ZERO, 1.0, DUST_LIGHT[_region] if i % 3 == 0 else DUST_DARK[_region], true, -1.0, true)

	for side in [-1, 1]:
		var baseline := 0.0 if side == 1 else bounds.y
		var vertices := PackedVector2Array([Vector2(0, baseline)])
		var x := 0.0
		while x < bounds.x:
			var depth := rng.randf_range(3.0, 14.0)
			vertices.append(Vector2(x, baseline + depth * side))
			x += rng.randf_range(18.0, 53.0)
		vertices.append(Vector2(bounds.x, baseline + side * 10.0))
		vertices.append(Vector2(bounds.x, baseline))
		_place(Vector2.ZERO)
		draw_colored_polygon(vertices, RIDGE[_region])

	_place(Vector2.ZERO)
	for i in range(int(bounds.x * 0.91)):
		var at := Vector2(rng.randf_range(0, bounds.x), rng.randf_range(0, bounds.y)).floor()
		var tip := at + Vector2(rng.randf_range(0.8, 4.3), rng.randf_range(-1.0, 1.0))
		var color: Color = RIDGE[_region]
		color.a = 0.32 if i % 3 == 0 else 0.13
		draw_line(at, tip, color, 1.0, true)

	for i in range(63):
		var at := Vector2(rng.randf_range(18, bounds.x - 18), rng.randf_range(17, bounds.y - 17))
		var factor := rng.randf_range(0.52, 1.23)
		if _region != 0 and i % 3 == 0:
			_region_mark(at, factor)
		elif i % 3 != 0:
			_grass(at, factor, rng)
		else:
			_stone(at, factor, rng.randf_range(-0.9, 0.9))

	if _region == 0:
		_bones(bounds * Vector2(0.13, 0.89), 0.68, 0.63)
		_bones(bounds * Vector2(0.92, 0.08), 0.50, -0.7)
	else:
		_region_mark(bounds * Vector2(0.13, 0.89), 1.4)
		_region_mark(bounds * Vector2(0.92, 0.08), 1.4)
	_grass(bounds * Vector2(0.055, 0.095), 2.0, rng)
	_grass(bounds * Vector2(0.955, 0.94), 2.1, rng)
	if _region == 1:
		_draw_forest_brush(bounds)


func _draw_forest_brush(bounds: Vector2) -> void:
	var edges := [
		[Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, bounds.x],
		[Vector2(0.0, bounds.y), Vector2.RIGHT, Vector2.UP, bounds.x],
		[Vector2.ZERO, Vector2.DOWN, Vector2.RIGHT, bounds.y],
		[Vector2(bounds.x, 0.0), Vector2.DOWN, Vector2.LEFT, bounds.y],
	]
	for edge in edges:
		var tangent: Vector2 = edge[1]
		var inward: Vector2 = edge[2]
		var length := float(edge[3])
		var columns := maxi(2, ceili(length / 53.0))
		var stride := length / columns
		for column in range(columns):
			var variation := float(column) * 1.71 + inward.x * 2.13 + inward.y * 0.76
			var offset := (column + 0.5 + sin(variation * 1.23) * 0.17) * stride
			var base: Vector2 = edge[0] + tangent * offset + inward * (7.0 + cos(variation * 0.83) * 3.0)
			var height := 27.0 + cos(variation) * 9.0
			var width := stride / 53.0 * (1.14 + sin(variation * 0.62) * 0.13)
			_place(base, inward.angle(), Vector2(1.0, width))
			var silhouette := PackedVector2Array([
				Vector2(-12, -28), Vector2(9, -24), Vector2(13, -16), Vector2(height - 4.0, -12),
				Vector2(height * 0.62, -5), Vector2(height, 2 + sin(variation) * 7.0), Vector2(height * 0.60, 12),
				Vector2(9, 22), Vector2(-12, 28),
			])
			draw_colored_polygon(silhouette, Color("51543b").lerp(Color("69704a"), (sin(variation) + 1.0) * 0.35))
			for side in [-1.0, 1.0]:
				var stem := Vector2(-3.0, side * 8.0)
				var fork := Vector2(10.0, side * 12.0)
				var tip := Vector2(height - 4.0, side * 10.0)
				draw_polyline(PackedVector2Array([stem, fork, tip]), Color("343b29"), 2.1, true)
				draw_line(fork, fork + Vector2(6.0, side * 6.0), Color("343b29"), 1.6, true)
				draw_colored_polygon(PackedVector2Array([
					fork, fork + Vector2(5.0, -side * 6.0), tip, fork + Vector2(4.0, side * 3.0),
				]), Color("87905b"))


func _place(at: Vector2, angle := 0.0, stretch := Vector2.ONE) -> void:
	draw_set_transform(at * _scale, angle, stretch * _scale)


func _region_mark(at: Vector2, factor: float) -> void:
	_place(at, 0.0, Vector2.ONE * factor)
	match _region:
		1:
			var ink := Color("57695078")
			draw_line(Vector2(-8, 7), Vector2(7, -6), ink, 1.6, true)
			for index in range(4):
				var stalk := Vector2(index * 3.5 - 7.0, 6.0 - index * 3.5)
				draw_colored_polygon(PackedVector2Array([
					stalk, stalk + Vector2(-4, -5), stalk + Vector2(3, -4),
				]), ink)
				draw_colored_polygon(PackedVector2Array([
					stalk, stalk + Vector2(5, 2), stalk + Vector2(4, -2),
				]), Color("6c744d75"))
		2:
			for index in range(3):
				var center := Vector2(index * 2 - 3, 0)
				draw_arc(center, 4.5 + index * 2.4, 0.22, 2.6, 10, Color("536e6664"), 1.1, true)
		3:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-8, 1), Vector2(-5, -5), Vector2(3, -7), Vector2(7, -2), Vector2(6, 4), Vector2(-2, 5),
			]), Color("4e4346a0"))
			draw_colored_polygon(PackedVector2Array([
				Vector2(-5, -5), Vector2(3, -7), Vector2(7, -2), Vector2(0, 0), Vector2(-4, -1),
			]), Color("a28b8290"))


func _grass(at: Vector2, factor: float, rng: RandomNumberGenerator) -> void:
	_place(at, 0.0, Vector2.ONE * factor)
	draw_line(Vector2(-6.0, 1.0), Vector2(6.0, 1.0), Color("93683c72"), 2.0, true)
	for i in range(4):
		var tip := Vector2(i * 4.7 - 7.1, -rng.randf_range(4.0, 13.0))
		var root := Vector2((i - 1.5) * 0.6, 0)
		var ink: Color = RIDGE[_region].lightened(float(i) * 0.1)
		ink.a = 0.73
		draw_colored_polygon(PackedVector2Array([root - Vector2(1.15, 0), tip, root + Vector2(2.0, 0)]), ink)


func _stone(at: Vector2, factor: float, angle: float) -> void:
	_place(at, angle, Vector2.ONE * factor)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-6, 3), Vector2(-5, -1), Vector2(-1, -4), Vector2(3, -3), Vector2(7, 2), Vector2(4, 4),
	]), Color("9a754f97"))
	draw_line(Vector2(-4, 0), Vector2(-1, -2), Color("e3c69c"), 1.0, true)


func _bones(at: Vector2, factor: float, angle: float) -> void:
	_place(at, angle, Vector2.ONE * factor)
	var shade := Color("9f704990")
	var ivory := Color("f0d3a3b8")
	for i in range(5):
		var center := Vector2(i * 6.2 - 12.0, 2.0)
		var radius := 9.0 + sin(i * 0.70) * 4.0
		draw_arc(center + Vector2(0, 1), radius, -1.72, 0.4, 9, shade, 2.9, true)
		draw_arc(center, radius, -1.72, 0.4, 9, ivory, 2.0, true)
	draw_line(Vector2(-15, 2), Vector2(18, 6), ivory, 2.7, true)
