extends RefCounted

const HUNTERS: Array[Dictionary] = [
	{
		"id": "ridge_roamer", "name": "砾坡游猎者",
		"description": "保持移动并连续两次变向后，投射武器短暂加快 20%。", "weapon": "dart", "hp": 95,
		"opening_weapon": "sling_pair",
		"speed": 224.0, "pickup": 43.0, "damage_scale": 1.0, "perk": "moving_shot",
	},
	{
		"id": "hide_worker", "name": "兽皮工",
		"description": "短时间内用石斧击倒三只野兽，获得短暂防护，每次受伤减 4 点。", "weapon": "axe", "hp": 116,
		"opening_support_weapon": "spear",
		"opening_weapon": "axe_twin",
		"speed": 202.0, "pickup": 36.0, "damage_scale": 1.0, "perk": "cleave_guard",
	},
	{
		"id": "trail_guard", "name": "林径巡守",
		"description": "沿同一片树根绕过转角后，下一次石斧横扫更宽。", "weapon": "axe_wide", "hp": 108,
		"opening_weapon": "dart",
		"speed": 211.0, "pickup": 40.0, "damage_scale": 1.0, "perk": "gap_sweep",
	},
	{
		"id": "reed_tracker", "name": "芦荡追踪者",
		"description": "后撤时骨镖额外穿透一只目标。", "weapon": "dart_return", "hp": 99,
		"opening_weapon": "dart_feather",
		"speed": 222.0, "pickup": 45.0, "damage_scale": 1.0, "perk": "retreat_darts",
	},
	{
		"id": "bank_hunter", "name": "泥岸采猎者",
		"description": "踩进浅泥受到的减速更轻，离开湿地后短时加速。", "weapon": "spear_reed", "hp": 105,
		"opening_weapon": "spear_heavy",
		"speed": 209.0, "pickup": 48.0, "damage_scale": 1.0, "perk": "mud_stride",
	},
	{
		"id": "herbalist", "name": "苦叶草药师",
		"description": "在营地补给后，下一波首次普通接触受伤减少 35%。", "weapon": "bramble_root", "hp": 112,
		"opening_weapon": "bramble_pod",
		"speed": 207.0, "pickup": 54.0, "damage_scale": 0.96, "perk": "heal_guard",
	},
	{
		"id": "stone_forger", "name": "火山锻石人",
		"description": "岩槌把野兽推得更远。重击厚甲目标时伤害额外增加 25%。", "weapon": "hammer_shove", "hp": 112,
		"opening_weapon": "bramble_root",
		"speed": 205.0, "pickup": 39.0, "damage_scale": 1.03, "perk": "hammer_shove",
	},
	{
		"id": "ash_runner", "name": "踏灰者",
		"description": "离开危险地带或躲开裂隙喷发后，下一次攻击更强。", "weapon": "sling_ember", "hp": 94,
		"opening_weapon": "sling_sharp",
		"speed": 231.0, "pickup": 43.0, "damage_scale": 0.98, "perk": "hazard_burst",
	},
	{
		"id": "elder_tracker", "name": "逐兽长者",
		"description": "从第二类武器起，每多装备一类，所有武器的出手频率增加 7%。", "weapon": "spear_fast", "hp": 104,
		"opening_weapon": "bramble_berry",
		"speed": 216.0, "pickup": 48.0, "damage_scale": 1.0, "perk": "varied_kit",
	},
]

const WEAPONS: Dictionary[String, Dictionary] = {
	"sling_pair": {
		"name": "双股投索", "description": "一石投向正面目标，另一石优先投向侧翼野兽。",
		"family": "sling", "mode": "projectile", "price": 10,
		"damage": 15, "interval": 0.51, "range": 480.0, "radius": 4.0,
		"pierce": 0, "slow": 0.0, "shots": 2, "spread": 0.17, "flank_shot": true,
	},
	"sling_sharp": {
		"name": "尖砾投索", "description": "优先瞄准同线的野兽，一发可击中前后两只。",
		"family": "sling", "mode": "projectile", "price": 12,
		"damage": 26, "interval": 0.55, "range": 590.0, "radius": 4.0,
		"pierce": 1, "slow": 0.0, "velocity": 780, "targeting": "aligned",
	},
	"sling_ember": {
		"name": "余烬飞石", "description": "优先投向耐打的野兽，命中后短时间持续灼伤。",
		"family": "sling", "mode": "projectile", "price": 14,
		"damage": 27, "interval": 0.68, "range": 515.0, "radius": 5.0,
		"pierce": 0, "slow": 0.0, "velocity": 580, "burn": 8, "targeting": "tough",
	},
	"axe_wide": {
		"name": "枝柄宽斧", "description": "挥击角度更宽，适合围着兽群边缘走。",
		"family": "axe", "mode": "sweep", "price": 9,
		"damage": 33, "interval": 0.8, "range": 108.0, "radius": 108.0,
		"pierce": 0, "slow": 0.0, "arc": 3.45,
	},
	"axe_fast": {
		"name": "裂刃短斧", "description": "射程极短，出手快，贴身能连续横扫。",
		"family": "axe", "mode": "sweep", "price": 10,
		"damage": 24, "interval": 0.38, "range": 79.0, "radius": 79.0,
		"pierce": 0, "slow": 0.0, "arc": 1.72,
	},
	"axe_twin": {
		"name": "兽脊双斧", "description": "前后都有野兽时分两次横扫，第二斧跟随你的走位。",
		"family": "axe", "mode": "sweep", "price": 15,
		"damage": 39, "interval": 0.84, "range": 115.0, "radius": 115.0,
		"pierce": 0, "slow": 0.0, "arc": 1.42, "backswing": 0.24,
	},
	"spear_reed": {
		"name": "芦绳尖矛", "description": "射程更远，窄线出手，适合在干地隔泥还击。",
		"family": "spear", "mode": "pierce", "price": 12,
		"damage": 32, "interval": 0.82, "range": 300.0, "radius": 12.0,
		"pierce": 2, "slow": 0.0,
	},
	"spear_fast": {
		"name": "兽牙短矛", "description": "中近距离快速穿刺，边退边处理追来的野兽。",
		"family": "spear", "mode": "pierce", "price": 10,
		"damage": 25, "interval": 0.42, "range": 177.0, "radius": 18.0,
		"pierce": 1, "slow": 0.0,
	},
	"spear_heavy": {
		"name": "刻痕重矛", "description": "优先直刺厚甲野兽，可穿过更多目标。",
		"family": "spear", "mode": "pierce", "price": 15,
		"damage": 59, "interval": 1.02, "range": 245.0, "radius": 20.0,
		"pierce": 4, "slow": 0.0, "targeting": "armored",
	},
	"dart_return": {
		"name": "回旋骨镖", "description": "骨镖回返时再度伤害经过的野兽。",
		"family": "dart", "mode": "projectile", "price": 13,
		"damage": 16, "interval": 0.49, "range": 405.0, "radius": 5.0,
		"pierce": 1, "slow": 0.0, "velocity": 745, "returning": true,
	},
	"dart_cluster": {
		"name": "簇骨镖", "description": "近中距离扇射三镖，兽群分散时能打多只。",
		"family": "dart", "mode": "projectile", "price": 12,
		"damage": 11, "interval": 0.46, "range": 289.0, "radius": 3.0,
		"pierce": 0, "slow": 0.0, "shots": 3, "spread": 0.19,
	},
	"dart_feather": {
		"name": "翎羽镖", "description": "远距离优先投向跑得快的野兽。",
		"family": "dart", "mode": "projectile", "price": 12,
		"damage": 14, "interval": 0.27, "range": 465.0, "radius": 3.0,
		"pierce": 0, "slow": 0.0, "velocity": 960, "targeting": "fast",
	},
	"bramble_root": {
		"name": "缠根种球", "description": "优先投向密集兽群，留下更大、更持久的减速区。",
		"family": "bramble", "mode": "zone", "price": 13,
		"damage": 13, "interval": 1.29, "range": 302.0, "radius": 109.0,
		"pierce": 0, "slow": 1.5, "duration": 2.28, "tick": 0.48, "targeting": "cluster",
	},
	"bramble_berry": {
		"name": "苦浆荚", "description": "形成小范围高频伤害区，等待兽群经过。",
		"family": "bramble", "mode": "zone", "price": 14,
		"damage": 17, "interval": 1.12, "range": 340.0, "radius": 72.0,
		"pierce": 0, "slow": 0.64, "duration": 1.45, "tick": 0.25,
	},
	"bramble_pod": {
		"name": "刺壳种囊", "description": "种囊落地后短暂蓄势，有野兽靠近才散开并强力减速。",
		"family": "bramble", "mode": "zone", "price": 10,
		"damage": 12, "interval": 0.67, "range": 165.0, "radius": 73.0,
		"pierce": 0, "slow": 1.6, "duration": 1.26, "tick": 0.38, "arm_delay": 0.24,
	},
	"hammer_shove": {
		"name": "火砾槌", "description": "重击并把近处野兽推得更远，让出侧移空间。",
		"family": "hammer", "mode": "slam", "price": 14,
		"damage": 67, "interval": 1.2, "range": 120.0, "radius": 120.0,
		"pierce": 0, "slow": 0.0, "push": 40.0,
	},
	"hammer_flat": {
		"name": "扁岩重槌", "description": "沿身前短线重砸，适合狭道内的厚甲兽。",
		"family": "hammer", "mode": "strip", "price": 15,
		"damage": 104, "interval": 1.45, "range": 150.0, "radius": 24.0,
		"pierce": 0, "slow": 0.0,
	},
	"hammer_ripple": {
		"name": "震脊槌", "description": "重击命中后，从原落点扩出一圈较轻的余震。",
		"family": "hammer", "mode": "slam", "price": 17,
		"damage": 69, "interval": 1.53, "range": 116.0, "radius": 116.0,
		"pierce": 0, "slow": 0.0, "push": 24.0, "aftershock": 0.26, "aftershock_range": 160.0,
	},
}

const ITEMS: Dictionary[String, Dictionary] = {
	"wrapped_hide": {
		"name": "缠柄兽皮", "description": "石斧的横扫角度增加 24°。",
		"price": 9, "stat": "angle", "value": 0.42,
		"family": "axe", "max_stacks": 4,
	},
	"bone_edge": {
		"name": "骨刃", "description": "骨矛穿过第一只野兽后，对后排野兽伤害 +18%。",
		"price": 10, "stat": "rear_damage", "value": 0.18,
		"family": "spear", "max_stacks": 3,
	},
	"feather_string": {
		"name": "羽绳", "description": "骨镖射程增加 48。",
		"price": 9, "stat": "range", "value": 48,
		"family": "dart", "max_stacks": 4,
	},
	"hammer_rune": {
		"name": "捣石纹", "description": "每次挥槌击中的第一只厚甲野兽额外承受 24% 伤害。",
		"price": 12, "stat": "first_armor_damage", "value": 0.24,
		"family": "hammer", "max_stacks": 1, "legacy_id": "crush_rune",
	},
	"thorn_bunch": {
		"name": "扎刺草束", "description": "刺果的覆盖半径增加 15。",
		"price": 10, "stat": "area", "value": 15,
		"family": "bramble", "max_stacks": 3,
	},
	"grooved_stone": {
		"name": "刻沟砾石", "description": "投索命中已减速的野兽时，短时间内进一步减慢它。",
		"price": 11, "stat": "deep_slow", "value": 0.65,
		"family": "sling", "max_stacks": 1,
	},
	"forked_bone": {
		"name": "开叉骨枝", "description": "骨矛一次穿满可命中的一列野兽时，最后一只会短暂踉跄。",
		"price": 10, "stat": "pierce_stagger", "value": 0.34,
		"family": "spear", "max_stacks": 1,
	},
	"leaf_sigil": {
		"name": "扫叶符", "description": "石斧一次命中至少三只聚在一起的小兽时，推开兽群外缘。",
		"price": 10, "stat": "group_push", "value": 13,
		"family": "axe", "max_stacks": 1,
	},
	"branch_knot": {
		"name": "结绳挡枝", "description": "沿同一片树根或裂口连续绕过转角后，下一次刺果覆盖半径增加。",
		"price": 11, "stat": "edge_area", "value": 24,
		"terrains": ["roots", "fissure"],
		"family": "bramble", "max_stacks": 1,
	},
	"heavy_boots": {
		"name": "厚靴纹", "description": "进入浅泥后只在前一小段时间减速。每件再缩短 0.45 秒。",
		"price": 8, "stat": "mud_time", "value": 0.45, "max_stacks": 3,
		"terrains": ["mud"],
	},
	"armor_grit": {
		"name": "碎甲砾", "description": "岩槌命中厚甲兽后短暂留下破甲，另一件武器命中时消耗破甲并提高伤害。",
		"price": 12, "stat": "shatter", "value": 0.24,
		"family": "hammer", "max_stacks": 1,
	},
	"padded_shoulders": {
		"name": "缓冲肩垫", "description": "受伤后移动受阻的时间缩短 18%。",
		"price": 8, "stat": "flinch_time", "value": 0.18, "max_stacks": 3,
	},
	"dried_greaves": {
		"name": "干泥护腿", "description": "受到地形伤害时减伤 4 点。",
		"price": 9, "stat": "terrain_armor", "value": 4, "max_stacks": 3,
		"terrains": ["fissure"],
	},
	"shield_shard": {
		"name": "盾骨残片", "description": "生命不超过三分之一时，每波首次受伤开启 3 秒防护，最多挡 3 次伤害，每次减 3 点。",
		"price": 10, "stat": "low_life_armor", "value": 3,
		"max_stacks": 1,
	},
	"reed_coat": {
		"name": "芦衣", "description": "离开浅泥后 2 秒内，首次受到的普通接触伤害减少。",
		"price": 10, "stat": "exit_armor", "value": 5,
		"terrains": ["mud"],
		"max_stacks": 1,
	},
	"hide_needle": {
		"name": "补皮针", "description": "营地补给后，下一波前 12 秒内首次受伤额外减伤。",
		"price": 8, "stat": "camp_guard", "value": 5,
		"max_stacks": 1,
	},
	"gale_feather": {
		"name": "逐风羽", "description": "保持正常速度移动一段时间后短时提速。有触发间隔。",
		"price": 11, "stat": "sustain_speed", "value": 23,
		"max_stacks": 1,
	},
	"quick_return": {
		"name": "速归符", "description": "承受至少 20 点基础伤害的重击后短时提速。",
		"price": 10, "stat": "hurt_speed", "value": 30,
		"max_stacks": 1,
	},
	"side_bone_ring": {
		"name": "侧步骨环", "description": "连续急转时，第三次变向短时提速。",
		"price": 11, "stat": "turn_haste", "value": 27,
		"max_stacks": 1,
	},
	"climbing_rope": {
		"name": "爬坡绳", "description": "离开浅泥后短时间提速。",
		"price": 10, "stat": "exit_haste", "value": 33,
		"terrains": ["mud"],
		"max_stacks": 1,
	},
	"light_pouch": {
		"name": "轻兜", "description": "拾取材料后短时间提速，有触发间隔。",
		"price": 10, "stat": "pickup_haste", "value": 30,
		"max_stacks": 1,
	},
	"flat_sole": {
		"name": "扁底靴", "description": "躲过精英的攻击后，紧接的一次急转短时提速。",
		"price": 12, "stat": "dodge_haste", "value": 36,
		"max_stacks": 1,
	},
	"red_berries": {
		"name": "红浆果", "description": "买入即恢复最多 18 点生命。",
		"price": 6, "stat": "instant_heal", "value": 18,
		"max_stacks": 0,
	},
	"bitter_leaves": {
		"name": "苦叶束", "description": "生命较低时拾取材料能回血，每波有次数限制。",
		"price": 10, "stat": "pickup_heal", "value": 2,
		"max_stacks": 1,
	},
	"jerky": {
		"name": "干肉串", "description": "普通波结束时生命低于一半，恢复 5 点生命。",
		"price": 10, "stat": "wave_heal", "value": 5,
		"max_stacks": 1,
	},
	"honey_pouch": {
		"name": "野蜜囊", "description": "每波首次捡起精英的掉落时恢复生命。",
		"price": 12, "stat": "elite_heal", "value": 9,
		"max_stacks": 1,
	},
	"rock_salt": {
		"name": "岩盐包", "description": "营地补给额外恢复 5 点生命。",
		"price": 8, "stat": "heal", "value": 5, "resalable": true, "max_stacks": 4,
	},
	"reed_root": {
		"name": "芦根片", "description": "离开浅泥后在干地安全停留片刻，恢复 6 点生命。每波限一次。",
		"price": 10, "stat": "exit_heal", "value": 6,
		"terrains": ["mud"],
		"max_stacks": 1,
	},
	"bone_cup": {
		"name": "磨骨杯", "description": "营地补给后，下一波首次恢复生命时多回复 6 点。",
		"price": 8, "stat": "next_heal", "value": 6,
		"max_stacks": 1, "resalable": true,
	},
	"stone_anvil": {
		"name": "精工砧", "description": "每个营地的首次武器强化少花 4 份材料。",
		"price": 9, "stat": "upgrade_discount", "value": 4,
		"max_stacks": 1,
	},
	"exchange_bones": {
		"name": "交换用骨串", "description": "替换掉一把武器时返还少量材料。",
		"price": 9, "stat": "replace_refund", "value": 4,
		"max_stacks": 1,
	},
	"trail_stone": {
		"name": "路标石", "description": "每个路线波击倒 3 只预告增加的野兽后，额外结算 3 材料。",
		"price": 10, "stat": "route_supply", "value": 3,
		"max_stacks": 1,
	},
	"ember_purse": {
		"name": "火种袋", "description": "本营地花费不超过 6 材料时存下 4，最多存 8。到路线营地发放。",
		"price": 9, "stat": "frugal_supply", "value": 4,
		"max_stacks": 1,
	},
	"mushroom_basket": {
		"name": "野菌篓", "description": "每波拾取多份材料后，额外得到一小份材料。",
		"price": 10, "stat": "drop_bonus", "value": 3,
		"max_stacks": 1, "resalable": true,
	},
	"bone_clip": {
		"name": "骨夹", "description": "每个营地，每个武器家族的首次购买返还 3 材料。",
		"price": 9, "stat": "new_family_refund", "value": 3,
		"max_stacks": 1,
	},
	"resource_scale": {
		"name": "粗绳秤", "description": "出售有购入记录的资源物品时额外返还 3 份材料，最多返还实付减 1。",
		"price": 9, "stat": "resource_sale_bonus", "value": 3,
		"max_stacks": 1, "legacy_id": "rope_scale",
	},
}
