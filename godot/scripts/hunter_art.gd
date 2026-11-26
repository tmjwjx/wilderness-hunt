extends RefCounted

# Kept in catalog order. Upper bodies are baked with the arena atlas.
const PROFILES: Array[Dictionary] = [
	{"id": "slinger", "width": 15.0, "face": 17.0, "skin": Color("dca069"), "hair": Color("4c2e20"), "cloth": Color("82824a"), "trim": Color("ac994e")},
	{"id": "fang_hunter", "width": 14.0, "face": 15.2, "skin": Color("d79465"), "hair": Color("332921"), "cloth": Color("80736b"), "trim": Color("e0c89a")},
	{"id": "forager", "width": 15.0, "face": 15.3, "skin": Color("e4ab73"), "hair": Color("684230"), "cloth": Color("a36a36"), "trim": Color("d08f43")},
	{"id": "ridge_roamer", "width": 12.6, "face": 14.4, "skin": Color("ce9460"), "hair": Color("5b3829"), "cloth": Color("9b7839"), "trim": Color("f0b85b")},
	{"id": "hide_worker", "width": 19.6, "face": 18.0, "skin": Color("cd8f5b"), "hair": Color("654431"), "cloth": Color("73503d"), "trim": Color("aa7958")},
	{"id": "trail_guard", "width": 16.0, "face": 15.0, "skin": Color("c78762"), "hair": Color("483125"), "cloth": Color("566746"), "trim": Color("87a05c")},
	{"id": "reed_tracker", "width": 13.1, "face": 14.6, "skin": Color("c48a59"), "hair": Color("403329"), "cloth": Color("456f66"), "trim": Color("7ea092")},
	{"id": "bank_hunter", "width": 16.3, "face": 16.5, "skin": Color("bf8558"), "hair": Color("53402d"), "cloth": Color("656748"), "trim": Color("64a48f")},
	{"id": "herbalist", "width": 13.0, "face": 14.3, "skin": Color("cd936c"), "hair": Color("b29b87"), "cloth": Color("725269"), "trim": Color("9e7a93")},
	{"id": "stone_forger", "width": 21.3, "face": 18.0, "skin": Color("bd8058"), "hair": Color("3e3028"), "cloth": Color("674936"), "trim": Color("d9a348")},
	{"id": "ash_runner", "width": 12.2, "face": 14.8, "skin": Color("d1a385"), "hair": Color("c6bdb1"), "cloth": Color("786c66"), "trim": Color("a94635")},
	{"id": "elder_tracker", "width": 16.2, "face": 16.0, "skin": Color("c9956e"), "hair": Color("cdc1ac"), "cloth": Color("998770"), "trim": Color("c0a482")},
]


static func paint(painter, index: int, hurt: bool) -> void:
	var profile := PROFILES[index]
	var width := float(profile.width)
	var face := float(profile.face)
	var skin: Color = profile.skin
	if hurt:
		skin = skin.lerp(Color("ffd6a2"), 0.65)
	var cloth: Color = profile.cloth
	var trim: Color = profile.trim
	var hair: Color = profile.hair
	_back(painter, index, width, cloth, trim, hair)
	painter._shape(PackedVector2Array([
		Vector2(-width, 0), Vector2(-width * 0.56, -6), Vector2(width * 0.61, -6),
		Vector2(width, 2), Vector2(width * 0.75, 16), Vector2(width * 0.32, 20),
		Vector2(1, 17), Vector2(-width * 0.31, 20), Vector2(-width * 0.76, 17),
	]), cloth, 2.4)
	painter.draw_line(Vector2(-width * 0.72, 12), Vector2(width * 0.73, 10), CombatInk.BELT, 3.5, true)
	painter.draw_line(Vector2(-width * 0.57, 11), Vector2(width * 0.61, 10), trim.darkened(0.18), 1.5, true)
	_costume(painter, index, width, cloth, trim)
	if index in [2, 8]:
		_hood(painter, face, trim if index == 2 else cloth, hair)
	painter._oval(Vector2(-face + 0.5, -11), Vector2(4.8, 5.7), skin.darkened(0.18), 1.5)
	painter._oval(Vector2(face - 0.5, -11), Vector2(4.6, 5.4), skin.darkened(0.16), 1.5)
	painter._oval(Vector2(1.0, -12), Vector2(face, 14.6), skin, 1.9)
	_head(painter, index, face, hair, trim)
	var eye_y := -11.0 if index in [4, 8, 9, 11] else -10.0
	for x in [-4.0, 7.5]:
		painter.draw_circle(Vector2(x, eye_y), 1.8 if index in [8, 11] else 2.35, CombatInk.INK, true, -1.0, true)
		painter.draw_line(Vector2(x - 2.7, eye_y - 3.8), Vector2(x + 2.7, eye_y - 4.5), hair.darkened(0.22), 1.6, true)
	painter.draw_line(Vector2(2, -7), Vector2(3.6, -5.5), skin.darkened(0.28), 1.7, true)
	painter.draw_line(Vector2(1, -2.5), Vector2(6.0, -3.0), CombatInk.INK, 1.5, true)
	_face_marks(painter, index, skin, trim)


class CombatInk:
	const INK := Color("3e271f")
	const BELT := Color("51362b")
	const BONE := Color("f1d59f")


static func _back(painter, index: int, width: float, cloth: Color, trim: Color, hair: Color) -> void:
	match index:
		1:
			painter._shape(PackedVector2Array([Vector2(-14,-26), Vector2(-21,-18), Vector2(-21,3), Vector2(-26,11), Vector2(-12,9), Vector2(-8,-15)]), hair, 2.0)
		4, 9:
			painter._shape(PackedVector2Array([Vector2(-width - 5, 7), Vector2(-width, -5), Vector2(0,-8), Vector2(width + 4,-3), Vector2(width + 7,6), Vector2(width,12), Vector2(width - 5,8), Vector2(-width + 3,13)]), trim.darkened(0.15), 2.0)
		5, 7:
			painter._shape(PackedVector2Array([Vector2(-width - 5, -3), Vector2(4,-7), Vector2(width,2), Vector2(3,19), Vector2(-9,16), Vector2(-18,23), Vector2(-17,15), Vector2(-25,16)]), cloth.darkened(0.17), 2.0)
		11:
			painter._shape(PackedVector2Array([Vector2(-16,-23), Vector2(-24,-12), Vector2(-22,11), Vector2(-16,18), Vector2(-11,10), Vector2(8,7), Vector2(18,10), Vector2(19,-15), Vector2(12,-25)]), hair.darkened(0.17), 2.0)


static func _costume(painter, index: int, width: float, cloth: Color, trim: Color) -> void:
	match index:
		0:
			painter._shape(PackedVector2Array([Vector2(-16,-2), Vector2(-7,-6), Vector2(11,-3), Vector2(13,5), Vector2(6,3), Vector2(3,9), Vector2(-3,4), Vector2(-9,7)]), trim, 1.4)
			for x in [-9, -4, 1, 6]:
				painter.draw_circle(Vector2(x, 6 + abs(x - 1) * -0.27), 1.7, CombatInk.BONE, true, -1.0, true)
		1:
			for index_offset in range(3):
				var x := -width - 6.0 + 4.5 * index_offset
				painter._shape(PackedVector2Array([Vector2(x,6), Vector2(x - 3.5,-6), Vector2(x + 2,-13), Vector2(x + 5.5,-8), Vector2(x + 6,5)]), trim.lightened(0.14), 1.4)
		2, 8:
			painter._oval(Vector2(-10,7), Vector2(6.0,5.5), CombatInk.BELT, 1.2)
			painter._oval(Vector2(-9,6), Vector2(3.5,3.3), Color("ae5443") if index == 2 else CombatInk.BONE, 0.8)
		3, 7, 9:
			painter._shape(PackedVector2Array([Vector2(-width,-2), Vector2(-width + 9,-5), Vector2(14,10), Vector2(11,16), Vector2(-width + 3,2)]), trim, 1.3)
		5:
			for offset in [-14, -7, 0]:
				painter._shape(PackedVector2Array([Vector2(offset,1), Vector2(offset - 3,6), Vector2(offset,13), Vector2(offset + 6,9)]), trim, 1.2)
		6, 10:
			var tail := Color("81a694") if index == 6 else Color("aa4936")
			painter._shape(PackedVector2Array([Vector2(-12,-1), Vector2(14,-1), Vector2(13,6), Vector2(-3,6), Vector2(-11,14), Vector2(-20,12), Vector2(-14,7)]), tail, 1.4)
		_:
			painter.draw_line(Vector2(-width * 0.62, -1), Vector2(-4, 9), cloth.lightened(0.21), 4.5, true)
			painter.draw_circle(Vector2(4,7), 2.5, CombatInk.BONE, true, -1.0, true)


static func _hood(painter, face: float, shell: Color, lining: Color) -> void:
	painter._shape(PackedVector2Array([
		Vector2(-face - 7, -5), Vector2(-face - 6, -19), Vector2(-face + 1, -31),
		Vector2(3,-35), Vector2(face - 2,-29), Vector2(face + 7,-19), Vector2(face + 7,-4),
		Vector2(face + 2,5), Vector2(-face - 2,6),
	]), shell, 2.8)
	painter.draw_arc(Vector2(1,-10), face + 2.0, PI, TAU, 22, lining, 2.8, true)


static func _head(painter, index: int, face: float, hair: Color, trim: Color) -> void:
	if index in [2,8]:
		var hood = trim if index == 2 else PROFILES[index].cloth
		painter.draw_polyline(PackedVector2Array([
			Vector2(-face - 1,-4), Vector2(-face + 1,-18), Vector2(-7,-24),
			Vector2(4,-24), Vector2(face - 3,-19), Vector2(face + 1,-7),
		]), hood, 3.4, true)
		if index == 8:
			painter.draw_line(Vector2(-12,-19), Vector2(-8,-20), hair, 2, true)
		return
	var top := -31.0
	if index in [4,9]:
		top = -28.0
	elif index == 11:
		top = -33.0
	painter._shape(PackedVector2Array([
		Vector2(-face - 2,-11), Vector2(-face - 3,-22), Vector2(-face + 2,-21),
		Vector2(-face + 4,top), Vector2(-8,top + 4), Vector2(-4,top - 1),
		Vector2(3,top + 2), Vector2(9,top - 2), Vector2(face,top + 5),
		Vector2(face + 3,-19), Vector2(face - 4,-18), Vector2(face - 8,-15),
		Vector2(2,-19), Vector2(-7,-15), Vector2(-face + 4,-17),
	]), hair, 2.0)
	match index:
		1, 5, 7:
			var x := -face + (2.0 if index == 1 else -1.0)
			for braid in range(4):
				painter._oval(Vector2(x - braid * 1.5, -17 + braid * 5.0), Vector2(4.5, 4.5), hair.lightened(braid * 0.023), 1.2)
			painter.draw_line(Vector2(x - 7, -2), Vector2(x - 3, 0), trim, 2.4, true)
			if index == 7:
				painter.draw_circle(Vector2(12,-19), 2.5, trim, true, -1.0, true)
		3, 9:
			painter.draw_polyline(PackedVector2Array([Vector2(-face - 1,-18), Vector2(-6,-21), Vector2(8,-21), Vector2(face+1,-17)]), trim, 4.3, true)
			painter.draw_circle(Vector2(10,-20), 2.5, CombatInk.BONE, true, -1.0, true)
		6:
			painter.draw_line(Vector2(-12,-19), Vector2(-21,-38), Color("9a8851"), 3.4, true)
			painter.draw_line(Vector2(-10,-21), Vector2(-14,-41), Color("acc279"), 3.0, true)
			painter.draw_line(Vector2(-8,-21), Vector2(-6,-36), Color("7f884a"), 2.6, true)
			painter.draw_line(Vector2(-15,-23), Vector2(-6,-24), trim, 3.2, true)
		10:
			painter._shape(PackedVector2Array([Vector2(-15,-21), Vector2(-10,-30), Vector2(9,-33), Vector2(22,-29), Vector2(16,-23), Vector2(7,-18), Vector2(1,-18), Vector2(6,-23)]), hair.lightened(0.13), 1.5)


static func _face_marks(painter, index: int, skin: Color, trim: Color) -> void:
	match index:
		0, 10:
			var paint_color := Color("a94734") if index == 0 else Color("756d67")
			for x in [-13, -10]:
				painter.draw_line(Vector2(x,-9), Vector2(x + 2.8,-5.5), paint_color, 2.2, true)
		4, 9, 11:
			var beard: Color = PROFILES[index].hair
			var length := 12.0 if index == 11 else (9.0 if index == 9 else 5.5)
			painter._shape(PackedVector2Array([
				Vector2(-13,-7), Vector2(-5,-3), Vector2(3,-1), Vector2(8,-3), Vector2(13,-7),
				Vector2(12,1), Vector2(6,length), Vector2(1,length - 1.0), Vector2(-8,3),
			]), beard, 2.2)
			painter.draw_line(Vector2(-3,2), Vector2(3,length - 2.5), beard.lightened(0.2), 1.7, true)
		7:
			painter.draw_circle(Vector2(-13,-5), 2.0, trim, true, -1.0, true)
		8:
			painter.draw_line(Vector2(-10,-7), Vector2(-7,-5), skin.darkened(0.24), 1.3, true)
