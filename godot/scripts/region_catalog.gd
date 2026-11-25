extends RefCounted

# Dry Valley occupies indices 0–6 in HuntCatalog.
enum Kind {
	LEOPARD = 7, ROOT_APE, SPIKETAIL, BADGER, BRANCH_LEOPARD, LONG_ARM_APE, ANCIENT_APE,
	MUD_CROC, REED_BIRD, MUD_FROG, LONGHOOF, TURNING_CROC, CHEEK_FROG, GREAT_JAW,
	ASH_MANE, RED_BIRD, LAVA_LIZARD, ROCK_SHEEP, CHARRED_MANE, COPPER_LIZARD, ASH_GIANT,
}

const ENEMIES: Array[Dictionary] = [
	{
		"id": "leopard", "name": "斑纹豹", "behavior": "leap", "tier": "normal", "art": 1,
		"hp": 34, "speed": 114.0, "radius": 13.0, "damage": 12,
		"color": Color("b08547"), "accent": Color("51401f"),
	},
	{
		"id": "root_ape", "name": "树根猿", "behavior": "throw", "tier": "normal", "art": 0,
		"hp": 52, "speed": 78.0, "radius": 17.0, "damage": 11,
		"color": Color("7c5943"), "accent": Color("d0b17a"),
	},
	{
		"id": "spiketail", "name": "刺尾兽", "behavior": "armor", "tier": "normal", "art": 2,
		"advice": "尾部会预告扇形横扫。从侧面绕向头部，避开厚甲和尾巴。",
		"hp": 104, "speed": 67.0, "radius": 22.0, "damage": 21,
		"color": Color("657237"), "accent": Color("a7a760"), "rear_swipe": true,
	},
	{
		"id": "badger", "name": "尖耳獾", "behavior": "chase", "tier": "normal", "art": 3,
		"advice": "几只尖耳獾靠近时会结成小群，领头逼近后带队折返。先清掉群尾留出回旋空间。",
		"hp": 23, "speed": 113.0, "radius": 10.0, "damage": 9,
		"color": Color("7c765f"), "accent": Color("cdbd97"), "group_style": "turnback",
	},
	{
		"id": "branch_leopard", "name": "伏枝豹", "behavior": "elite_leap", "tier": "elite", "art": 4,
		"advice": "第一次扑空后还会补一次短扑。等第二次落地再贴近。", "elite_follow_up": "short_leap",
		"hp": 212, "speed": 96.0, "radius": 22.0, "damage": 26,
		"color": Color("a8762f"), "accent": Color("e4be72"),
	},
	{
		"id": "long_arm_ape", "name": "长臂猿", "behavior": "elite_throw", "tier": "elite", "art": 5,
		"advice": "连投两块石头，第二块会重新找落点。第一块落地后，可从已落石的一侧绕。", "elite_follow_up": "retarget_throw",
		"hp": 288, "speed": 65.0, "radius": 27.0, "damage": 25,
		"color": Color("645042"), "accent": Color("d4ac77"),
	},
	{
		"id": "ancient_ape", "name": "长臂古猿", "behavior": "boss", "tier": "boss", "art": 6, "boss_pattern": "stones",
		"hp": 28927, "speed": 70.0, "radius": 44.0, "damage": 18,
		"color": Color("513927"), "accent": Color("b79158"),
	},
	{
		"id": "mud_croc", "name": "伏泥鳄", "behavior": "leap", "tier": "normal", "art": 2,
		"advice": "水面先冒泡，再沿水纹冲咬。从干路边缘横移，避开整条冲线。", "lane_attack": "mud_lunge",
		"hp": 70, "speed": 82.0, "radius": 18.0, "damage": 18,
		"color": Color("586640"), "accent": Color("a9ae78"),
	},
	{
		"id": "reed_bird", "name": "苇翎鸟", "behavior": "dash", "tier": "normal", "art": 1,
		"advice": "会先横向绕行，再沿短线急掠。远投截击，或等它停下转身时贴近。", "lane_attack": "reed_dash",
		"hp": 27, "speed": 126.0, "radius": 11.0, "damage": 12,
		"color": Color("647d75"), "accent": Color("d9c68a"),
	},
	{
		"id": "mud_frog", "name": "泥背蛙", "behavior": "throw", "tier": "normal", "art": 3,
		"hp": 43, "speed": 75.0, "radius": 14.0, "damage": 13,
		"color": Color("7e6e46"), "accent": Color("afaa67"),
	},
	{
		"id": "longhoof", "name": "长蹄鹿", "behavior": "chase", "tier": "normal", "art": 0,
		"advice": "聚在一起的长蹄鹿成行加速穿过泥带。先截击领头鹿，打散队列。",
		"hp": 49, "speed": 110.0, "radius": 15.0, "damage": 12,
		"color": Color("8b634f"), "accent": Color("cfb28e"), "group_style": "file",
	},
	{
		"id": "turning_croc", "name": "翻泥鳄", "behavior": "elite_leap", "tier": "elite", "art": 5,
		"advice": "先扑向落点，再转身扫尾。从落点侧方撤离，等尾扫过后还击。",
		"hp": 246, "speed": 76.0, "radius": 29.0, "damage": 28,
		"color": Color("495d41"), "accent": Color("c2bf80"), "landing_swipe": true,
	},
	{
		"id": "cheek_frog", "name": "大颊蛙", "behavior": "elite_throw", "tier": "elite", "art": 4,
		"advice": "两团泥依次落在相邻区域。先避开第一处，再从已经落过泥的一侧穿过。", "elite_follow_up": "adjacent_throw",
		"hp": 265, "speed": 63.0, "radius": 24.0, "damage": 24,
		"color": Color("847140"), "accent": Color("c1ae6e"),
	},
	{
		"id": "great_jaw", "name": "巨颚鳄", "behavior": "boss", "tier": "boss", "art": 6, "boss_pattern": "bite",
		"hp": 32430, "speed": 75.0, "radius": 46.0, "damage": 19,
		"color": Color("40583e"), "accent": Color("adbd79"),
	},
	{
		"id": "ash_mane", "name": "灰鬃兽", "behavior": "dash", "tier": "normal", "art": 0,
		"advice": "短冲后遇到即将喷发或正在喷发的裂口，会从侧边绕回。留意它回身的方向。", "fissure_return": true,
		"hp": 65, "speed": 106.0, "radius": 17.0, "damage": 17,
		"color": Color("8d5243"), "accent": Color("d49467"),
	},
	{
		"id": "red_bird", "name": "赤喙鸟", "behavior": "leap", "tier": "normal", "art": 1,
		"advice": "从侧面逼近，再沿标出的斜线扑击。看到进路后横向闪开。", "lane_attack": "red_pounce",
		"hp": 35, "speed": 127.0, "radius": 12.0, "damage": 13,
		"color": Color("b56944"), "accent": Color("e3b060"),
	},
	{
		"id": "lava_lizard", "name": "熔壳蜥", "behavior": "armor", "tier": "normal", "art": 2,
		"advice": "受到重创后会短暂缩身。亮弧标出护壳，绕到露出的背后或等它舒展。",
		"hp": 114, "speed": 71.0, "radius": 23.0, "damage": 22,
		"color": Color("75594e"), "accent": Color("c78452"), "shell_duration": 0.78,
	},
	{
		"id": "rock_sheep", "name": "岩腹羊", "behavior": "chase", "tier": "normal", "art": 3,
		"advice": "岩腹羊避开预警或喷发的裂隙，在安全地带聚拢。把羊群引到宽地，再用穿刺去打。",
		"hp": 40, "speed": 98.0, "radius": 13.0, "damage": 13,
		"color": Color("a48e75"), "accent": Color("dfc69a"), "group_style": "flock",
	},
	{
		"id": "charred_mane", "name": "焦鬃头兽", "behavior": "elite_dash", "tier": "elite", "art": 4,
		"hp": 249, "speed": 98.0, "radius": 24.0, "damage": 30,
		"color": Color("87422d"), "accent": Color("ec9d57"), "escort_kind": Kind.ASH_MANE,
	},
	{
		"id": "copper_lizard", "name": "铜壳蜥", "behavior": "armor", "tier": "elite", "art": 5,
		"advice": "受到重创后全身缩入硬壳。先清旁边的小兽，等亮环消失再集中打击。",
		"hp": 322, "speed": 63.0, "radius": 29.0, "damage": 31,
		"color": Color("91634b"), "accent": Color("d49e66"), "shell_duration": 1.10,
	},
	{
		"id": "ash_giant", "name": "灰脊巨兽", "behavior": "boss", "tier": "boss", "art": 6, "boss_pattern": "eruption",
		"hp": 26950, "speed": 75.0, "radius": 46.0, "damage": 20,
		"color": Color("5d3b36"), "accent": Color("e49450"),
	},
]

# Stage durations follow the sixteen-wave plan. Repeated kinds weight the spawn draw.
const FOREST_WAVES: Array[Dictionary] = [
	{"seconds": 45.0, "interval": 1.40, "pool": [Kind.BADGER]},
	{"seconds": 45.0, "interval": 1.33, "pool": [Kind.BADGER, Kind.BADGER, Kind.BADGER, Kind.LEOPARD]},
	{"seconds": 45.0, "interval": 1.26, "pool": [Kind.BADGER, Kind.BADGER, Kind.BADGER, Kind.LEOPARD, Kind.ROOT_APE]},
	{"seconds": 45.0, "interval": 1.16, "pool": [Kind.SPIKETAIL, Kind.BADGER, Kind.BADGER, Kind.LEOPARD, Kind.ROOT_APE]},
	{"seconds": 55.0, "interval": 1.10, "pool": [Kind.LEOPARD, Kind.SPIKETAIL, Kind.BADGER, Kind.BADGER, Kind.ROOT_APE]},
	{"seconds": 55.0, "interval": 1.04, "pool": [Kind.ROOT_APE, Kind.BADGER, Kind.BADGER, Kind.LEOPARD, Kind.SPIKETAIL]},
	{"seconds": 55.0, "interval": 0.94, "pool": [Kind.BADGER, Kind.BADGER, Kind.LEOPARD, Kind.ROOT_APE, Kind.SPIKETAIL, Kind.BRANCH_LEOPARD]},
	{"seconds": 55.0, "interval": 0.90, "pool": [Kind.LEOPARD, Kind.BADGER, Kind.ROOT_APE, Kind.SPIKETAIL, Kind.BRANCH_LEOPARD]},
	{"seconds": 65.0, "interval": 0.86, "pool": [Kind.ROOT_APE, Kind.ROOT_APE, Kind.LEOPARD, Kind.BADGER, Kind.SPIKETAIL, Kind.LONG_ARM_APE]},
	{"seconds": 65.0, "interval": 0.82, "pool": [Kind.BADGER, Kind.BADGER, Kind.LEOPARD, Kind.ROOT_APE, Kind.SPIKETAIL, Kind.BRANCH_LEOPARD]},
	{"seconds": 65.0, "interval": 0.78, "pool": [Kind.SPIKETAIL, Kind.SPIKETAIL, Kind.ROOT_APE, Kind.LEOPARD, Kind.BADGER, Kind.LONG_ARM_APE]},
	{"seconds": 65.0, "interval": 0.75, "pool": [Kind.SPIKETAIL, Kind.BADGER, Kind.LEOPARD, Kind.ROOT_APE, Kind.BRANCH_LEOPARD, Kind.LONG_ARM_APE]},
	{
		"seconds": 75.0, "interval": 0.72,
		"pool": [
			Kind.LEOPARD, Kind.LEOPARD, Kind.BADGER, Kind.ROOT_APE,
			Kind.SPIKETAIL, Kind.BRANCH_LEOPARD, Kind.LONG_ARM_APE,
		],
	},
	{
		"seconds": 75.0, "interval": 0.70,
		"pool": [
			Kind.ROOT_APE, Kind.ROOT_APE, Kind.BADGER, Kind.LEOPARD,
			Kind.SPIKETAIL, Kind.BRANCH_LEOPARD, Kind.LONG_ARM_APE,
		],
	},
	{
		"seconds": 75.0, "interval": 0.68,
		"pool": [
			Kind.SPIKETAIL, Kind.BADGER, Kind.BADGER, Kind.ROOT_APE,
			Kind.LEOPARD, Kind.BRANCH_LEOPARD, Kind.LONG_ARM_APE,
		],
	},
	{"seconds": 0.0, "interval": 4.0, "pool": [Kind.BADGER, Kind.LEOPARD]},
]

const MARSH_WAVES: Array[Dictionary] = [
	{"seconds": 45.0, "interval": 1.27, "pool": [Kind.LONGHOOF, Kind.LONGHOOF, Kind.REED_BIRD]},
	{"seconds": 45.0, "interval": 1.22, "pool": [Kind.LONGHOOF, Kind.REED_BIRD, Kind.MUD_FROG]},
	{"seconds": 45.0, "interval": 1.15, "pool": [Kind.REED_BIRD, Kind.REED_BIRD, Kind.LONGHOOF, Kind.MUD_FROG]},
	{"seconds": 45.0, "interval": 1.10, "pool": [Kind.MUD_CROC, Kind.LONGHOOF, Kind.REED_BIRD, Kind.MUD_FROG]},
	{"seconds": 55.0, "interval": 1.04, "pool": [Kind.MUD_CROC, Kind.MUD_CROC, Kind.LONGHOOF, Kind.REED_BIRD, Kind.MUD_FROG]},
	{"seconds": 55.0, "interval": 0.99, "pool": [Kind.MUD_FROG, Kind.MUD_FROG, Kind.LONGHOOF, Kind.REED_BIRD, Kind.MUD_CROC]},
	{"seconds": 55.0, "interval": 0.95, "pool": [Kind.LONGHOOF, Kind.REED_BIRD, Kind.MUD_FROG, Kind.MUD_CROC, Kind.TURNING_CROC]},
	{"seconds": 55.0, "interval": 0.92, "pool": [Kind.REED_BIRD, Kind.REED_BIRD, Kind.MUD_CROC, Kind.LONGHOOF, Kind.MUD_FROG, Kind.TURNING_CROC]},
	{"seconds": 65.0, "interval": 0.89, "pool": [Kind.MUD_FROG, Kind.MUD_FROG, Kind.REED_BIRD, Kind.LONGHOOF, Kind.MUD_CROC, Kind.CHEEK_FROG]},
	{"seconds": 65.0, "interval": 0.85, "pool": [Kind.LONGHOOF, Kind.LONGHOOF, Kind.REED_BIRD, Kind.MUD_CROC, Kind.MUD_FROG, Kind.TURNING_CROC]},
	{"seconds": 65.0, "interval": 0.82, "pool": [Kind.MUD_CROC, Kind.MUD_CROC, Kind.REED_BIRD, Kind.LONGHOOF, Kind.MUD_FROG, Kind.CHEEK_FROG]},
	{"seconds": 65.0, "interval": 0.78, "pool": [Kind.LONGHOOF, Kind.REED_BIRD, Kind.MUD_CROC, Kind.MUD_FROG, Kind.TURNING_CROC, Kind.CHEEK_FROG]},
	{
		"seconds": 75.0, "interval": 0.75,
		"pool": [
			Kind.REED_BIRD, Kind.REED_BIRD, Kind.MUD_FROG, Kind.LONGHOOF,
			Kind.MUD_CROC, Kind.TURNING_CROC, Kind.CHEEK_FROG,
		],
	},
	{
		"seconds": 75.0, "interval": 0.72,
		"pool": [
			Kind.MUD_CROC, Kind.MUD_CROC, Kind.REED_BIRD, Kind.LONGHOOF,
			Kind.MUD_FROG, Kind.TURNING_CROC, Kind.CHEEK_FROG,
		],
	},
	{
		"seconds": 75.0, "interval": 0.70,
		"pool": [
			Kind.LONGHOOF, Kind.REED_BIRD, Kind.MUD_CROC, Kind.MUD_FROG,
			Kind.MUD_FROG, Kind.TURNING_CROC, Kind.CHEEK_FROG,
		],
	},
	{"seconds": 0.0, "interval": 4.0, "pool": [Kind.REED_BIRD, Kind.LONGHOOF]},
]

const VOLCANO_WAVES: Array[Dictionary] = [
	{"seconds": 45.0, "interval": 1.31, "pool": [Kind.ROCK_SHEEP, Kind.ROCK_SHEEP, Kind.ASH_MANE]},
	{"seconds": 45.0, "interval": 1.24, "pool": [Kind.ROCK_SHEEP, Kind.ASH_MANE, Kind.RED_BIRD]},
	{"seconds": 45.0, "interval": 1.17, "pool": [Kind.RED_BIRD, Kind.RED_BIRD, Kind.ASH_MANE, Kind.ROCK_SHEEP]},
	{"seconds": 45.0, "interval": 1.12, "pool": [Kind.LAVA_LIZARD, Kind.ROCK_SHEEP, Kind.ASH_MANE, Kind.RED_BIRD]},
	{"seconds": 55.0, "interval": 1.06, "pool": [Kind.ROCK_SHEEP, Kind.ROCK_SHEEP, Kind.ASH_MANE, Kind.RED_BIRD, Kind.LAVA_LIZARD]},
	{"seconds": 55.0, "interval": 1.01, "pool": [Kind.LAVA_LIZARD, Kind.LAVA_LIZARD, Kind.ROCK_SHEEP, Kind.RED_BIRD, Kind.ASH_MANE]},
	{"seconds": 55.0, "interval": 0.97, "pool": [Kind.ASH_MANE, Kind.ASH_MANE, Kind.RED_BIRD, Kind.ROCK_SHEEP, Kind.LAVA_LIZARD, Kind.CHARRED_MANE]},
	{"seconds": 55.0, "interval": 0.93, "pool": [Kind.RED_BIRD, Kind.ROCK_SHEEP, Kind.ASH_MANE, Kind.LAVA_LIZARD, Kind.CHARRED_MANE]},
	{"seconds": 65.0, "interval": 0.89, "pool": [Kind.LAVA_LIZARD, Kind.ROCK_SHEEP, Kind.ROCK_SHEEP, Kind.ASH_MANE, Kind.RED_BIRD, Kind.COPPER_LIZARD]},
	{"seconds": 65.0, "interval": 0.86, "pool": [Kind.ASH_MANE, Kind.ASH_MANE, Kind.RED_BIRD, Kind.ROCK_SHEEP, Kind.LAVA_LIZARD, Kind.CHARRED_MANE]},
	{"seconds": 65.0, "interval": 0.83, "pool": [Kind.LAVA_LIZARD, Kind.LAVA_LIZARD, Kind.ROCK_SHEEP, Kind.RED_BIRD, Kind.ASH_MANE, Kind.COPPER_LIZARD]},
	{
		"seconds": 65.0, "interval": 0.80,
		"pool": [
			Kind.ROCK_SHEEP, Kind.ASH_MANE, Kind.RED_BIRD,
			Kind.LAVA_LIZARD, Kind.CHARRED_MANE, Kind.COPPER_LIZARD,
		],
	},
	{
		"seconds": 75.0, "interval": 0.77,
		"pool": [
			Kind.RED_BIRD, Kind.RED_BIRD, Kind.ASH_MANE, Kind.ROCK_SHEEP,
			Kind.LAVA_LIZARD, Kind.CHARRED_MANE, Kind.COPPER_LIZARD,
		],
	},
	{
		"seconds": 75.0, "interval": 0.74,
		"pool": [
			Kind.LAVA_LIZARD, Kind.LAVA_LIZARD, Kind.RED_BIRD, Kind.ROCK_SHEEP,
			Kind.ASH_MANE, Kind.CHARRED_MANE, Kind.COPPER_LIZARD,
		],
	},
	{
		"seconds": 75.0, "interval": 0.72,
		"pool": [
			Kind.ROCK_SHEEP, Kind.ROCK_SHEEP, Kind.ASH_MANE, Kind.RED_BIRD,
			Kind.LAVA_LIZARD, Kind.CHARRED_MANE, Kind.COPPER_LIZARD,
		],
	},
	{"seconds": 0.0, "interval": 4.0, "pool": [Kind.ROCK_SHEEP, Kind.RED_BIRD]},
]

const FOREST_ROUTES: Dictionary[int, Array] = {
	4: [
		{
			"id": "forest_path", "name": "走林径",
			"detail": "随后两波刺尾兽增多。本次营地保证出现兽骨长矛，随后两波补给各 +2。",
			"spawn_axis": "horizontal", "terrain_layout": "mirrored", "approach": "左右两侧来兽，地形左右对调。",
			"bonus_kind": Kind.SPIKETAIL, "feature_weapon": "spear", "loot_bonus": 2,
		},
		{
			"id": "forest_edge", "name": "绕林缘",
			"detail": "随后两波尖耳獾增多。本次营地保证出现磨口石斧，随后两波补给各 +1。",
			"field_cache": {"at": Vector2(0.80, 0.70), "hint": "东南侧", "materials": 3, "heal": 0},
			"spawn_axis": "vertical", "terrain_layout": "turned", "approach": "上下两侧来兽，地形改变朝向。",
			"bonus_kind": Kind.BADGER, "feature_weapon": "axe", "loot_bonus": 1,
		},
	],
	8: [
		{
			"id": "fallen_log", "name": "越倒木",
			"detail": "随后两波斑纹豹增多。本次营地保证出现圆头岩槌，随后两波补给各 +1。",
			"spawn_axis": "horizontal", "terrain_layout": "mirrored", "approach": "左右两侧来兽，地形左右对调。",
			"bonus_kind": Kind.LEOPARD, "feature_weapon": "hammer", "loot_bonus": 1,
		},
		{
			"id": "canopy_shadow", "name": "循树冠影",
			"detail": "随后两波树根猿增多。本次营地保证出现旧皮投索，随后两波补给各 +2。",
			"spawn_axis": "vertical", "terrain_layout": "turned", "approach": "上下两侧来兽，地形改变朝向。",
			"bonus_kind": Kind.ROOT_APE, "feature_weapon": "sling", "loot_bonus": 2,
		},
	],
	12: [
		{
			"id": "forest_crossroads", "name": "守岔路",
			"detail": "随后两波尖耳獾增多。本次营地保证出现磨口石斧，随后两波补给各 +1。",
			"spawn_axis": "horizontal", "terrain_layout": "mirrored", "approach": "左右两侧来兽，地形左右对调。",
			"bonus_kind": Kind.BADGER, "feature_weapon": "axe", "loot_bonus": 1,
		},
		{
			"id": "deep_forest", "name": "钻深林",
			"detail": "随后两波伏枝豹增多。本次营地保证出现裂口刺果，随后两波补给各 +2。",
			"spawn_axis": "vertical", "terrain_layout": "turned", "approach": "上下两侧来兽，地形改变朝向。",
			"bonus_kind": Kind.BRANCH_LEOPARD, "feature_weapon": "bramble", "loot_bonus": 2,
		},
	],
}

const MARSH_ROUTES: Dictionary[int, Array] = {
	4: [
		{
			"id": "dry_track", "name": "沿干路",
			"detail": "随后两波伏泥鳄增多。本次营地保证出现磨口石斧，随后两波补给各 +1。",
			"spawn_axis": "horizontal", "terrain_layout": "mirrored", "approach": "左右两侧来兽，地形左右对调。",
			"bonus_kind": Kind.MUD_CROC, "feature_weapon": "axe", "loot_bonus": 1,
		},
		{
			"id": "shallows", "name": "走浅滩",
			"detail": "随后两波泥背蛙增多。本次营地保证出现旧皮投索，随后两波补给各 +2。",
			"spawn_axis": "vertical", "terrain_layout": "turned", "approach": "上下两侧来兽，地形改变朝向。",
			"bonus_kind": Kind.MUD_FROG, "feature_weapon": "sling", "loot_bonus": 2,
		},
	],
	8: [
		{
			"id": "low_water", "name": "等水退",
			"detail": "随后两波翻泥鳄增多。本次营地保证出现圆头岩槌，随后两波补给各 +2。",
			"spawn_axis": "horizontal", "terrain_layout": "mirrored", "approach": "左右两侧来兽，地形左右对调。",
			"bonus_kind": Kind.TURNING_CROC, "feature_weapon": "hammer", "loot_bonus": 2,
		},
		{
			"id": "high_water", "name": "趁涨水绕行",
			"detail": "随后两波苇翎鸟增多。本次营地保证出现裂口刺果，随后两波补给各 +1。",
			"spawn_axis": "vertical", "terrain_layout": "turned", "approach": "上下两侧来兽，地形改变朝向。",
			"bonus_kind": Kind.REED_BIRD, "feature_weapon": "bramble", "loot_bonus": 1,
		},
	],
	12: [
		{
			"id": "reed_bend", "name": "绕芦荡",
			"detail": "随后两波大颊蛙增多。本次营地保证出现碎石镖，随后两波补给各 +2。",
			"spawn_axis": "horizontal", "terrain_layout": "mirrored", "approach": "左右两侧来兽，地形左右对调。",
			"bonus_kind": Kind.CHEEK_FROG, "feature_weapon": "dart", "loot_bonus": 2,
		},
		{
			"id": "shore_point", "name": "越滩头",
			"detail": "随后两波长蹄鹿增多。本次营地保证出现圆头岩槌，随后两波补给各 +1。",
			"field_cache": {"at": Vector2(0.76, 0.77), "hint": "东南滩头", "materials": 3, "heal": 4},
			"spawn_axis": "vertical", "terrain_layout": "turned", "approach": "上下两侧来兽，地形改变朝向。",
			"bonus_kind": Kind.LONGHOOF, "feature_weapon": "hammer", "loot_bonus": 1,
		},
	],
}

const VOLCANO_ROUTES: Dictionary[int, Array] = {
	4: [
		{
			"id": "fissure_detour", "name": "避开裂口",
			"detail": "随后两波岩腹羊增多。本次营地保证出现磨口石斧，随后两波补给各 +1。",
			"spawn_axis": "horizontal", "terrain_layout": "mirrored", "approach": "左右两侧来兽，地形左右对调。",
			"bonus_kind": Kind.ROCK_SHEEP, "feature_weapon": "axe", "loot_bonus": 1,
		},
		{
			"id": "rock_wall", "name": "沿石壁走",
			"detail": "随后两波熔壳蜥增多。本次营地保证出现兽骨长矛，随后两波补给各 +2。",
			"spawn_axis": "vertical", "terrain_layout": "turned", "approach": "上下两侧来兽，地形改变朝向。",
			"bonus_kind": Kind.LAVA_LIZARD, "feature_weapon": "spear", "loot_bonus": 2,
		},
	],
	8: [
		{
			"id": "ash_slope", "name": "经过灰坡",
			"detail": "随后两波赤喙鸟增多。本次营地保证出现裂口刺果，随后两波补给各 +1。",
			"spawn_axis": "horizontal", "terrain_layout": "mirrored", "approach": "左右两侧来兽，地形左右对调。",
			"bonus_kind": Kind.RED_BIRD, "feature_weapon": "bramble", "loot_bonus": 1,
		},
		{
			"id": "scree_gully", "name": "经砾谷",
			"detail": "随后两波灰鬃兽增多。本次营地保证出现旧皮投索，随后两波补给各 +2。",
			"spawn_axis": "vertical", "terrain_layout": "turned", "approach": "上下两侧来兽，地形改变朝向。",
			"bonus_kind": Kind.ASH_MANE, "feature_weapon": "sling", "loot_bonus": 2,
		},
	],
	12: [
		{
			"id": "cool_window", "name": "趁降温冲过",
			"detail": "随后两波焦鬃头兽增多。本次营地保证出现碎石镖，随后两波补给各 +2。",
			"field_cache": {"at": Vector2(0.77, 0.57), "hint": "东侧裂隙外", "materials": 4, "heal": 4},
			"spawn_axis": "horizontal", "terrain_layout": "mirrored", "approach": "左右两侧来兽，地形左右对调。",
			"bonus_kind": Kind.CHARRED_MANE, "feature_weapon": "dart", "loot_bonus": 2,
		},
		{
			"id": "hold_the_vent", "name": "守换气口",
			"detail": "随后两波铜壳蜥增多。本次营地保证出现圆头岩槌，随后两波补给各 +2。",
			"spawn_axis": "vertical", "terrain_layout": "turned", "approach": "上下两侧来兽，地形改变朝向。",
			"bonus_kind": Kind.COPPER_LIZARD, "feature_weapon": "hammer", "loot_bonus": 2,
		},
	],
}

const REGIONS: Array[Dictionary] = [
	{
		"id": "forest", "name": "密林", "terrain": "roots",
		"description": "在树根之间穿行，利用拐角对付跃袭与远投。",
		"waves": FOREST_WAVES, "routes": FOREST_ROUTES, "boss": Kind.ANCIENT_APE,
	},
	{
		"id": "marsh", "name": "泥沼", "terrain": "mud",
		"description": "浅泥会减慢脚步，注意水面预警和干路两侧的来敌。",
		"waves": MARSH_WAVES, "routes": MARSH_ROUTES, "boss": Kind.GREAT_JAW,
	},
	{
		"id": "volcano", "name": "火山", "terrain": "fissure",
		"description": "看清发亮的裂隙，提早为下一次喷发留出撤离路线。",
		"waves": VOLCANO_WAVES, "routes": VOLCANO_ROUTES, "boss": Kind.ASH_GIANT,
	},
]
