extends Control

const GROUND := Color("d4aa6d")
const RIDGE := Color("a87a4e")
const SEED := 715

var _scale := 1.0


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	if size.y < 1.0:
		return
	_scale = size.y / 620.0
	var bounds := size / _scale
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	_place(Vector2.ZERO)
	draw_rect(Rect2(Vector2.ZERO, bounds), GROUND)

	for i in range(25):
		var at := Vector2(rng.randf_range(0, bounds.x), rng.randf_range(0, bounds.y))
		var radius := Vector2(rng.randf_range(29, 177), rng.randf_range(13, 61))
		_place(at, rng.randf_range(-0.32, 0.32), radius)
		draw_circle(Vector2.ZERO, 1.0, Color("edc88b29") if i % 3 == 0 else Color("a3754121"), true, -1.0, true)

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
		draw_colored_polygon(vertices, RIDGE)

	_place(Vector2.ZERO)
	for i in range(int(bounds.x * 0.91)):
		var at := Vector2(rng.randf_range(0, bounds.x), rng.randf_range(0, bounds.y)).floor()
		var tip := at + Vector2(rng.randf_range(0.8, 4.3), rng.randf_range(-1.0, 1.0))
		var color := Color("91603d50") if i % 3 == 0 else Color("f3d59c80")
		draw_line(at, tip, color, 1.0, true)

	for i in range(63):
		var at := Vector2(rng.randf_range(18, bounds.x - 18), rng.randf_range(17, bounds.y - 17))
		var factor := rng.randf_range(0.52, 1.23)
		if i % 3 != 0:
			_grass(at, factor, rng)
		else:
			_stone(at, factor, rng.randf_range(-0.9, 0.9))

	_bones(bounds * Vector2(0.13, 0.89), 0.68, 0.63)
	_bones(bounds * Vector2(0.92, 0.08), 0.50, -0.7)
	_grass(bounds * Vector2(0.055, 0.095), 2.0, rng)
	_grass(bounds * Vector2(0.955, 0.94), 2.1, rng)


func _place(at: Vector2, angle := 0.0, stretch := Vector2.ONE) -> void:
	draw_set_transform(at * _scale, angle, stretch * _scale)


func _grass(at: Vector2, factor: float, rng: RandomNumberGenerator) -> void:
	_place(at, 0.0, Vector2.ONE * factor)
	draw_line(Vector2(-6.0, 1.0), Vector2(6.0, 1.0), Color("93683c72"), 2.0, true)
	for i in range(4):
		var tip := Vector2(i * 4.7 - 7.1, -rng.randf_range(4.0, 13.0))
		var root := Vector2((i - 1.5) * 0.6, 0)
		var colors := [Color("746941ba"), Color("8b7847c0"), Color("96904fbb"), Color("74734699")]
		draw_colored_polygon(PackedVector2Array([root - Vector2(1.15, 0), tip, root + Vector2(2.0, 0)]), colors[i])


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
