extends RefCounted


static func stats_line(stats: Dictionary, show_interval := true) -> String:
	if not show_interval:
		return TranslationServer.translate("每次命中 %d · 射程 %d") % [stats.damage, roundi(stats.range)]
	return TranslationServer.translate("每次命中 %d · 每 %.2f 秒出手 · 射程 %d") % [
		stats.damage, stats.interval, roundi(stats.range),
	]


static func effect_line(stats: Dictionary) -> String:
	var effects := PackedStringArray()
	var mode := String(stats.mode)
	match mode:
		"zone":
			effects.append(TranslationServer.translate("落点半径 %d · 持续 %.2f 秒 · 每 %.2f 秒伤害一次") % [
				roundi(stats.area), stats.duration, stats.tick,
			])
			if stats.arming > 0.0:
				effects.append(TranslationServer.translate("落地 %.2f 秒后可由野兽踩中触发") % stats.arming)
		"projectile":
			if stats.returning:
				effects.append(TranslationServer.translate("折返投射 · 每程最多命中 %d 只") % stats.targets)
			elif stats.shots > 1:
				effects.append(TranslationServer.translate("投出 %d 枚 · 每枚最多命中 %d 只") % [stats.shots, stats.targets])
			else:
				effects.append(TranslationServer.translate("直线投射 · 最多命中 %d 只") % stats.targets)
		"pierce":
			effects.append(TranslationServer.translate("向前穿刺 · 宽 %d · 最多命中 %d 只") % [roundi(stats.width), stats.targets])
		"strip":
			effects.append(TranslationServer.translate("向前直线重击 · 宽 %d") % roundi(stats.width))
		"sweep", "slam":
			if stats.angle >= 359.999:
				effects.append(TranslationServer.translate("命中猎人周围一圈"))
			else:
				effects.append(TranslationServer.translate("向前横扫 %d°") % roundi(stats.angle))
			if stats.has("backswing"):
				effects.append(TranslationServer.translate("前方命中且后方横扫范围内有敌时，%.2f 秒后回劈") % stats.backswing)
			if stats.has("aftershock"):
				effects.append(TranslationServer.translate("命中后 %.2f 秒在原地震荡 · 半径 %d") % [
					stats.aftershock, roundi(stats.aftershock_range),
				])
	var priority := _target_line(stats.targeting)
	if priority.is_empty() and mode in ["projectile", "zone"]:
		priority = TranslationServer.translate("优先瞄准最近的野兽")
	if not priority.is_empty():
		effects.append(priority)
	return " · ".join(effects)


static func _target_line(targeting: String) -> String:
	match targeting:
		"spear_line":
			return TranslationServer.translate("优先串起野兽，贴身时先刺最近的")
		"aligned":
			return TranslationServer.translate("优先朝成列的野兽投射")
		"cluster":
			return TranslationServer.translate("优先投向野兽最密集处")
		"isolated":
			return TranslationServer.translate("优先投向落单的野兽")
		"tough":
			return TranslationServer.translate("优先投向高生命上限的野兽")
		"armored":
			return TranslationServer.translate("优先刺向厚甲野兽")
		"fast":
			return TranslationServer.translate("优先投向移动最快的野兽")
	return ""


static func compare(before: Dictionary, after: Dictionary, include_range := false) -> String:
	var parts := PackedStringArray([
		TranslationServer.translate("命中伤害 %d → %d") % [before.damage, after.damage],
		TranslationServer.translate("出手间隔 %.2f → %.2f 秒") % [before.interval, after.interval],
	])
	if include_range and not is_equal_approx(before.range, after.range):
		parts.append(TranslationServer.translate("射程 %d → %d") % [roundi(before.range), roundi(after.range)])
	return " · ".join(parts)


static func retained_interval_line(changes: Dictionary[int, Vector2]) -> String:
	var parts := PackedStringArray()
	for slot in changes:
		var interval := changes[slot]
		if "%.2f" % interval.x != "%.2f" % interval.y:
			parts.append(TranslationServer.translate("%d 槽 %.2f → %.2f 秒") % [slot + 1, interval.x, interval.y])
	return TranslationServer.translate("保留武器的出手间隔 · %s") % " / ".join(parts) if not parts.is_empty() else ""


static func output_line(damage: int, defeated: int) -> String:
	return TranslationServer.translate("%d 有效伤害 · 击倒 %d") % [damage, defeated]


static func ranked_ids(totals: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	ids.assign(totals.keys())
	ids.sort_custom(func(left: String, right: String):
		var a := int(totals[left].damage)
		var b := int(totals[right].damage)
		return left < right if a == b else a > b)
	return ids
