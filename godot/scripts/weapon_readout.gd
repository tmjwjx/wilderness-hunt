extends RefCounted


static func stats_line(stats: Dictionary, show_interval := true) -> String:
	if not show_interval:
		return TranslationServer.translate("每次命中 %d · 射程 %d") % [stats.damage, roundi(stats.range)]
	return TranslationServer.translate("每次命中 %d · 每 %.2f 秒出手 · 射程 %d") % [
		stats.damage, stats.interval, roundi(stats.range),
	]


static func effect_line(stats: Dictionary) -> String:
	var effects := PackedStringArray()
	if stats.has("area"):
		effects.append(TranslationServer.translate("落点半径 %d · 每 %.2f 秒结算一次") % [roundi(stats.area), stats.tick])
	if stats.has("targets"):
		effects.append(TranslationServer.translate("直线最多命中 %d 个目标") % stats.targets)
	if stats.has("shots"):
		effects.append(TranslationServer.translate("每次投出 %d 枚") % stats.shots)
	return " · ".join(effects)


static func compare(before: Dictionary, after: Dictionary, include_range := false) -> String:
	var parts := PackedStringArray([
		TranslationServer.translate("命中伤害 %d → %d") % [before.damage, after.damage],
		TranslationServer.translate("出手间隔 %.2f → %.2f 秒") % [before.interval, after.interval],
	])
	if include_range and not is_equal_approx(before.range, after.range):
		parts.append(TranslationServer.translate("射程 %d → %d") % [roundi(before.range), roundi(after.range)])
	return " · ".join(parts)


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
