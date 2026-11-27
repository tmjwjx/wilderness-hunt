extends RefCounted

const Catalog = preload("res://scripts/hunt_catalog.gd")
const Combat = preload("res://scripts/combat.gd")
const Readout = preload("res://scripts/weapon_readout.gd")


static func details(stats: Dictionary, region_id: String, completed_waves: int) -> String:
	var clock := TranslationServer.translate("战斗 %s · 商店 %s · 选路线 %s") % [
		_clock_text(stats.battle_seconds), _clock_text(stats.shop_seconds), _clock_text(stats.route_seconds),
	]
	if not stats.complete_clock:
		clock += "\n" + TranslationServer.translate("计时、路线和购物统计从续玩开始。")
	var shops := TranslationServer.translate("营地商店 %d 次 · 无可负担商品 %d 次") % [stats.stock_visits, stats.unaffordable_stocks]
	if stats.stock_visits > 0:
		shops += "\n" + TranslationServer.translate("初始货架平均可买 %.1f 件") % (float(stats.affordable_offers) / stats.stock_visits)

	var routes := _route_names(region_id, stats.routes)
	var route_text: String = TranslationServer.translate("路线 · %s") % "  →  ".join(routes) if not routes.is_empty() else TranslationServer.translate("无路线记录")
	var loadout := loadout_line(stats.loadout)

	var damage_text := damage_line(stats.damage)
	var report := "%s\n%s\n\n%s\n\n%s\n\n%s" % [clock, shops, route_text, loadout, damage_text]
	var totals: Dictionary = stats.get("weapon_output", {})
	if not totals.is_empty():
		var first_wave := int(stats.get("weapon_output_start_wave", 1))
		var heading: String = TranslationServer.translate("武器实战贡献") if first_wave == 1 else TranslationServer.translate("武器实战贡献 · 自第 %d 波起") % first_wave
		if Combat.has_weapon_output_gaps(stats, completed_waves):
			heading = TranslationServer.translate("武器实战贡献 · 已记录波次")
		var rows := PackedStringArray([heading])
		for id in Readout.ranked_ids(totals):
			var title := TranslationServer.translate(String(Catalog.WEAPONS[id].name))
			rows.append(title + " · " + Readout.output_line(totals[id].damage, totals[id].kills))
		report += "\n\n" + "\n".join(rows)
	return report


static func _route_names(region_id: String, ids: Array) -> PackedStringArray:
	var captions := {}
	for region in Catalog.REGIONS:
		if region.id == region_id:
			for group in region.routes.values():
				for route in group:
					captions[route.id] = route.name
			break
	var names := PackedStringArray()
	for id in ids:
		if captions.has(id):
			names.append(TranslationServer.translate(String(captions[id])))
	return names


static func _clock_text(seconds: float) -> String:
	var whole := floori(seconds)
	return "%d:%02d" % [floori(whole / 60.0), whole % 60]


static func loadout_line(loadout: Array) -> String:
	var weapons := PackedStringArray()
	for weapon in loadout:
		var title := TranslationServer.translate(String(Catalog.WEAPONS[weapon.id].name))
		weapons.append(title + (TranslationServer.translate(" · %d 级") % weapon.level))
	return TranslationServer.translate("最终武器 · %s") % "  /  ".join(weapons)


static func damage_line(damage: Dictionary, limit := -1) -> String:
	if damage.is_empty():
		return TranslationServer.translate("已记录受伤 0")
	var kinds := damage.keys()
	kinds.sort_custom(func(left: int, right: int): return damage[left] > damage[right] if damage[left] != damage[right] else left < right)
	var sources := PackedStringArray()
	for kind: int in kinds.slice(0, limit if limit >= 0 else kinds.size()):
		var title := TranslationServer.translate("裂隙喷发") if kind == -1 else TranslationServer.translate(String(Catalog.enemy(kind).name))
		sources.append("%s −%d" % [title, damage[kind]])
	var caption := "主要受伤来源 · %s" if limit >= 0 else "受伤来源 · %s"
	return TranslationServer.translate(caption) % "  /  ".join(sources)
