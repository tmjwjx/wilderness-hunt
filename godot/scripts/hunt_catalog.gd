extends RefCounted

const RegionCatalog = preload("res://scripts/region_catalog.gd")
const GearCatalog = preload("res://scripts/gear_catalog.gd")

# The ordering is shared with the arena renderer and the encounter tables.
enum EnemyKind { BOAR, RAPTOR, HORNBACK, MOUSE, ELITE_BOAR, ELITE_HORNBACK, BOSS }

const BASE_HUNTERS: Array[Dictionary] = [
	{
		"id": "slinger",
		"name": "投石手",
		"description": "目标位于射程外半段时，投索伤害提高 25%。",
		"weapon": "sling",
		"hp": 100, "speed": 217.0, "pickup": 42.0, "damage_scale": 1.0,
		"perk": "distance_sling",
	},
	{
		"id": "fang_hunter",
		"name": "掠牙猎人",
		"description": "骨矛可多穿过一只野兽。",
		"weapon": "spear",
		"hp": 110, "speed": 212.0, "pickup": 38.0, "damage_scale": 1.0,
		"perk": "extra_pierce",
	},
	{
		"id": "forager",
		"name": "采果人",
		"description": "拾取范围更大，刺果减速延长 0.6 秒。",
		"weapon": "bramble",
		"hp": 105, "speed": 217.0, "pickup": 66.0, "damage_scale": 0.9,
		"perk": "bramble_slow",
	},
]

const BASE_WEAPONS: Dictionary[String, Dictionary] = {
	"sling": {
		"name": "旧皮投索",
		"description": "远距离投向最近的野兽，适合边退边打。",
		"price": 6, "mode": "projectile",
		"damage": 20, "interval": 0.39, "range": 555.0,
		"radius": 4.0, "pierce": 0, "slow": 0.0,
	},
	"axe": {
		"name": "磨口石斧",
		"description": "在身前横扫一片区域，适合处理贴身小兽。",
		"price": 6, "mode": "sweep",
		"damage": 37, "interval": 0.66, "range": 104.0,
		"radius": 104.0, "pierce": 0, "slow": 0.0,
	},
	"spear": {
		"name": "兽骨长矛",
		"description": "沿直线穿刺。优先串起附近的野兽，贴身威胁优先。",
		"price": 8, "mode": "pierce",
		"damage": 31, "interval": 0.68, "range": 236.0,
		"radius": 17.0, "pierce": 2, "slow": 0.0, "targeting": "spear_line",
	},
	"dart": {
		"name": "碎石镖",
		"description": "快速投向近处的单只野兽，适合沿外圈扫掉落单目标。",
		"price": 10, "mode": "projectile",
		"damage": 12, "interval": 0.21, "range": 380.0,
		"radius": 3.0, "pierce": 0, "slow": 0.0, "targeting": "isolated",
	},
	"bramble": {
		"name": "裂口刺果",
		"description": "自动把刺果投向射程内的野兽，在落点形成持续伤害和减速区。",
		"price": 11, "mode": "zone",
		"damage": 16, "interval": 1.16, "range": 290.0,
		"radius": 91.0, "pierce": 0, "slow": 1.2,
		"duration": 1.75, "tick": 0.40,
	},
	"hammer": {
		"name": "圆头岩槌",
		"description": "重砸身边一圈野兽，擅长打击厚甲，挥击间隔更长。",
		"price": 13, "mode": "slam",
		"damage": 78, "interval": 1.28, "range": 112.0,
		"radius": 112.0, "pierce": 0, "slow": 0.0,
	},
}

const BASE_ITEMS: Dictionary[String, Dictionary] = {
	"hard_stone": {
		"name": "硬石", "description": "投索与骨镖的伤害 +12%。",
		"price": 8, "stat": "damage_scale", "value": 0.12, "families": ["sling", "dart"], "max_stacks": 4,
	},
	"light_sling": {
		"name": "轻投索", "description": "投索出手频率 +11%。",
		"price": 9, "stat": "attack_speed", "value": 0.11, "family": "sling", "max_stacks": 4,
	},
	"running_sandals": {
		"name": "疾行草鞋", "description": "移动速度 +18。",
		"price": 8, "stat": "speed", "value": 18.0, "max_stacks": 3,
	},
	"hide_guard": {
		"name": "兽皮护身", "description": "生命上限 +18，并恢复 18 点生命。",
		"price": 10, "stat": "max_hp", "value": 18, "max_stacks": 3,
	},
	"sharp_stone": {
		"name": "尖角石", "description": "每波首次投向半程以外的投石可额外穿过一只野兽。",
		"price": 12, "stat": "sharp_stone", "value": 1, "max_stacks": 1, "legacy_id": "horn_stone",
	},
	"material_bag": {
		"name": "材料袋", "description": "材料拾取范围 +24。",
		"price": 7, "stat": "pickup", "value": 24.0, "resalable": true, "max_stacks": 5,
	},
	"vine_plate": {
		"name": "藤甲片", "description": "受到普通接触伤害时减伤 2 点。",
		"price": 10, "stat": "contact_armor", "value": 2, "max_stacks": 3,
	},
	"woven_wrap": {
		"name": "越壑缠足", "description": "连续移动后急转，短时移速 +26。有触发间隔。",
		"price": 13, "stat": "turn_stride", "value": 26.0, "max_stacks": 3,
	},
	"thorn_knot": {
		"name": "冻湿草结", "description": "武器造成的减速延长 0.35 秒。",
		"price": 9, "stat": "slow", "value": 0.35, "max_stacks": 4,
	},
	"ginger_pill": {
		"name": "姜草丸", "description": "抵消下一波第一次泥地减速，离开营地后生效。",
		"price": 6, "stat": "mud_ward", "value": 1,
	},
	"bone_ward": {
		"name": "旧骨护符", "description": "每波首次受到至少 20 点基础伤害时，额外减伤 6 点。",
		"price": 6, "stat": "heavy_guard", "value": 6, "max_stacks": 1,
	},
	"binding": {
		"name": "锤柄缚带", "description": "岩槌出手频率 +17%。",
		"price": 13, "stat": "attack_speed", "value": 0.17, "family": "hammer", "max_stacks": 3,
	},
}

const LEGACY_ITEMS: Dictionary[String, Dictionary] = {
	"rope_scale": {
		"name": "粗绳秤", "description": "出售武器时增加返还材料。",
		"price": 9, "stat": "sale_bonus", "value": 3, "max_stacks": 1,
	},
	"horn_stone": {
		"name": "尖角石", "description": "投射和直刺可额外击中一只野兽。",
		"price": 12, "stat": "pierce", "value": 1,
	},
	"crush_rune": {
		"name": "捣石纹", "description": "岩槌伤害增加 24%。",
		"price": 12, "stat": "damage_scale", "value": 0.24, "family": "hammer",
	},
	"supply_stone": {
		"name": "压袋石", "description": "此后每次波次结算多获得 2 份营地补给。",
		"price": 9, "stat": "interest", "value": 2,
	},
	"bone_charm": {
		"name": "旧骨护符", "description": "生命上限 +10，并恢复 10 点生命。",
		"price": 6, "stat": "max_hp", "value": 10,
	},
}

const HUNTERS: Array[Dictionary] = BASE_HUNTERS + GearCatalog.HUNTERS
static var WEAPONS: Dictionary[String, Dictionary] = BASE_WEAPONS.merged(GearCatalog.WEAPONS)
static var ITEMS: Dictionary[String, Dictionary] = BASE_ITEMS.merged(GearCatalog.ITEMS)

const ENEMIES: Array[Dictionary] = [
	{
		"id": "boar", "name": "野猪", "behavior": "chase", "tier": "normal", "art": 0,
		"hp": 35, "speed": 92.0, "radius": 15.0, "damage": 13,
		"color": Color("a94f34"), "accent": Color("7a422e"),
	},
	{
		"id": "raptor", "name": "迅爪蜥", "behavior": "dash", "tier": "normal", "art": 1,
		"hp": 24, "speed": 134.0, "radius": 11.0, "damage": 11,
		"color": Color("747e45"), "accent": Color("beaf6d"),
	},
	{
		"id": "hornback", "name": "角背兽", "behavior": "armor", "tier": "normal", "art": 2,
		"hp": 94, "speed": 65.0, "radius": 23.0, "damage": 22,
		"color": Color("b78047"), "accent": Color("735130"),
	},
	{
		"id": "mouse", "name": "群啮鼠", "behavior": "chase", "tier": "normal", "art": 3,
		"advice": "从同一侧入场的群啮鼠会短暂结队，靠近后分头追猎。换方向或趁它们成团用快攻清掉。",
		"hp": 16, "speed": 117.0, "radius": 8.0, "damage": 8,
		"color": Color("947752"), "accent": Color("c1a784"), "group_style": "edge_pack",
	},
	{
		"id": "elite_boar", "name": "裂牙猪", "behavior": "elite_dash", "tier": "elite", "art": 4,
		"hp": 178, "speed": 89.0, "radius": 22.0, "damage": 25,
		"color": Color("b4472d"), "accent": Color("d38e59"),
	},
	{
		"id": "elite_hornback", "name": "双角背", "behavior": "armor", "tier": "elite", "art": 5,
		"hp": 255, "speed": 57.0, "radius": 29.0, "damage": 28,
		"color": Color("bc934f"), "accent": Color("7b5137"),
	},
	{
		"id": "ravine_boar", "name": "裂谷巨猪", "behavior": "boss", "tier": "boss", "art": 6, "boss_pattern": "charge",
		"hp": 24180, "speed": 71.0, "radius": 44.0, "damage": 17,
		"color": Color("cf5035"), "accent": Color("973a28"),
	},
]

# Repeated entries are weights. Ordinary waves clear on the timer.
# The last wave uses its pool for reinforcements and ends on boss defeat.
const WAVES: Array[Dictionary] = [
	{"seconds": 45.0, "interval": 1.25, "pool": [EnemyKind.BOAR]},
	{
		"seconds": 45.0, "interval": 1.15,
		"pool": [EnemyKind.BOAR, EnemyKind.BOAR, EnemyKind.BOAR, EnemyKind.RAPTOR],
	},
	{
		"seconds": 45.0, "interval": 1.05,
		"pool": [EnemyKind.BOAR, EnemyKind.BOAR, EnemyKind.RAPTOR, EnemyKind.MOUSE],
	},
	{
		"seconds": 45.0, "interval": 0.98,
		"pool": [EnemyKind.BOAR, EnemyKind.BOAR, EnemyKind.RAPTOR, EnemyKind.MOUSE, EnemyKind.HORNBACK],
	},
	{
		"seconds": 55.0, "interval": 0.94,
		"pool": [EnemyKind.BOAR, EnemyKind.BOAR, EnemyKind.RAPTOR, EnemyKind.MOUSE, EnemyKind.HORNBACK],
	},
	{
		"seconds": 55.0, "interval": 0.88,
		"pool": [EnemyKind.BOAR, EnemyKind.RAPTOR, EnemyKind.RAPTOR, EnemyKind.MOUSE, EnemyKind.HORNBACK],
	},
	{
		"seconds": 55.0, "interval": 0.85,
		"pool": [
			EnemyKind.BOAR, EnemyKind.RAPTOR, EnemyKind.MOUSE, EnemyKind.MOUSE,
			EnemyKind.HORNBACK, EnemyKind.ELITE_BOAR,
		],
	},
	{
		"seconds": 55.0, "interval": 0.81,
		"pool": [
			EnemyKind.BOAR, EnemyKind.RAPTOR, EnemyKind.RAPTOR, EnemyKind.MOUSE,
			EnemyKind.HORNBACK, EnemyKind.HORNBACK, EnemyKind.ELITE_BOAR,
		],
	},
	{
		"seconds": 65.0, "interval": 0.79,
		"pool": [
			EnemyKind.BOAR, EnemyKind.RAPTOR, EnemyKind.MOUSE, EnemyKind.MOUSE, EnemyKind.MOUSE,
			EnemyKind.HORNBACK, EnemyKind.ELITE_HORNBACK,
		],
	},
	{
		"seconds": 65.0, "interval": 0.75,
		"pool": [
			EnemyKind.BOAR, EnemyKind.BOAR, EnemyKind.RAPTOR, EnemyKind.MOUSE,
			EnemyKind.HORNBACK, EnemyKind.HORNBACK, EnemyKind.ELITE_HORNBACK,
		],
	},
	{
		"seconds": 65.0, "interval": 0.71,
		"pool": [
			EnemyKind.BOAR, EnemyKind.RAPTOR, EnemyKind.RAPTOR, EnemyKind.MOUSE, EnemyKind.MOUSE,
			EnemyKind.HORNBACK, EnemyKind.ELITE_BOAR, EnemyKind.ELITE_HORNBACK,
		],
	},
	{
		"seconds": 65.0, "interval": 0.67,
		"pool": [
			EnemyKind.BOAR, EnemyKind.BOAR, EnemyKind.RAPTOR, EnemyKind.MOUSE,
			EnemyKind.MOUSE, EnemyKind.HORNBACK, EnemyKind.ELITE_BOAR, EnemyKind.ELITE_HORNBACK,
		],
	},
	{
		"seconds": 75.0, "interval": 0.63,
		"pool": [
			EnemyKind.BOAR, EnemyKind.RAPTOR, EnemyKind.RAPTOR, EnemyKind.MOUSE,
			EnemyKind.HORNBACK, EnemyKind.HORNBACK, EnemyKind.ELITE_BOAR, EnemyKind.ELITE_HORNBACK,
		],
	},
	{
		"seconds": 75.0, "interval": 0.60,
		"pool": [
			EnemyKind.BOAR, EnemyKind.RAPTOR, EnemyKind.MOUSE, EnemyKind.MOUSE, EnemyKind.MOUSE,
			EnemyKind.HORNBACK, EnemyKind.ELITE_BOAR, EnemyKind.ELITE_HORNBACK,
		],
	},
	{
		"seconds": 75.0, "interval": 0.57,
		"pool": [
			EnemyKind.BOAR, EnemyKind.RAPTOR, EnemyKind.MOUSE, EnemyKind.MOUSE,
			EnemyKind.HORNBACK, EnemyKind.HORNBACK, EnemyKind.ELITE_BOAR, EnemyKind.ELITE_HORNBACK,
		],
	},
	{"seconds": 0.0, "interval": 4.0, "pool": [EnemyKind.MOUSE, EnemyKind.RAPTOR]},
]

# Keys are the one-based wave numbers displayed at the end of each leg.
const ROUTES: Dictionary[int, Array] = {
	4: [
		{
			"id": "stone_ridge", "name": "沿石脊",
			"detail": "随后两波角背兽增多。本次营地保证出现兽骨长矛，随后两波补给各 +2。",
			"spawn_axis": "horizontal", "terrain_layout": "mirrored", "approach": "左右两侧来兽，地形左右对调。",
			"bonus_kind": EnemyKind.HORNBACK, "feature_weapon": "spear", "loot_bonus": 2,
		},
		{
			"id": "grass_slope", "name": "走草坡",
			"detail": "随后两波迅爪蜥增多。本次营地保证出现磨口石斧，随后两波补给各 +1。",
			"spawn_axis": "vertical", "terrain_layout": "turned", "approach": "上下两侧来兽，地形改变朝向。",
			"bonus_kind": EnemyKind.RAPTOR, "feature_weapon": "axe", "loot_bonus": 1,
		},
	],
	8: [
		{
			"id": "rock_gap", "name": "穿缺口",
			"detail": "随后两波迅爪蜥增多。本次营地保证出现兽骨长矛，随后两波补给各 +1。",
			"field_cache": {"at": Vector2(0.18, 0.24), "hint": "西北侧", "materials": 3, "heal": 0},
			"spawn_axis": "horizontal", "terrain_layout": "mirrored", "approach": "左右两侧来兽，地形左右对调。",
			"bonus_kind": EnemyKind.RAPTOR, "feature_weapon": "spear", "loot_bonus": 1,
		},
		{
			"id": "sun_stone", "name": "守晒石",
			"detail": "随后两波野猪增多。本次营地保证出现裂口刺果，随后两波补给各 +2。",
			"spawn_axis": "vertical", "terrain_layout": "turned", "approach": "上下两侧来兽，地形改变朝向。",
			"bonus_kind": EnemyKind.BOAR, "feature_weapon": "bramble", "loot_bonus": 2,
		},
	],
	12: [
		{
			"id": "young_herd", "name": "追幼群",
			"detail": "随后两波群啮鼠增多。本次营地保证出现碎石镖，随后两波补给各 +1。",
			"spawn_axis": "horizontal", "terrain_layout": "mirrored", "approach": "左右两侧来兽，地形左右对调。",
			"bonus_kind": EnemyKind.MOUSE, "feature_weapon": "dart", "loot_bonus": 1,
		},
		{
			"id": "armored_herd", "name": "等厚兽",
			"detail": "随后两波双角背增多。本次营地保证出现圆头岩槌，随后两波补给各 +2。",
			"spawn_axis": "vertical", "terrain_layout": "turned", "approach": "上下两侧来兽，地形改变朝向。",
			"bonus_kind": EnemyKind.ELITE_HORNBACK, "feature_weapon": "hammer", "loot_bonus": 2,
		},
	],
}

const DRY_VALLEY: Dictionary = {
	"id": "dry_valley", "name": "旱谷", "terrain": "dust",
	"description": "在开阔谷地穿过石脊缺口。浮尘预告沙风，身处尘带时远处野兽会变模糊。",
	"waves": WAVES, "routes": ROUTES, "boss": EnemyKind.BOSS,
}
const REGIONS: Array[Dictionary] = [DRY_VALLEY] + RegionCatalog.REGIONS


static func item_data(id: String) -> Dictionary:
	return ITEMS.get(id, LEGACY_ITEMS.get(id, {}))


static func opening_weapons(hunter_index: int) -> Array[String]:
	var hunter := HUNTERS[hunter_index]
	return ["sling", String(hunter.get("opening_support_weapon", "axe")), String(hunter.get("opening_weapon", "spear"))]


static func enemy(index: int) -> Dictionary:
	if index < 0:
		return {}
	if index < ENEMIES.size():
		return ENEMIES[index]
	var regional_index := index - ENEMIES.size()
	if regional_index < RegionCatalog.ENEMIES.size():
		return RegionCatalog.ENEMIES[regional_index]
	return {}


static func is_boss(index: int) -> bool:
	return enemy(index).get("tier", "") == "boss"


static func enemy_count() -> int:
	return ENEMIES.size() + RegionCatalog.ENEMIES.size()
