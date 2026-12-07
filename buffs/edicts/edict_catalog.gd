class_name EdictCatalog
extends RefCounted
## Static catalog and pure rule engine for M5-1 Edicts of Perfection (Heat 1-16).
## Pure data + pure functions: no scene tree, UI, or wall-clock dependencies.

const MAX_BOUNTY_TIER := 16
const BOUNTY_ANCHOR_REWARD := 1
const OVERTIME_DPS := 5.0

const BOSS_SLOTS: Array[String] = ["sloth", "fear", "wrath", "sorrow", "pride"]

const BOSS_SLOT_NAMES := {
	"sloth": "沉眠巨像",
	"fear": "审判之瞳",
	"wrath": "狂暴尖塔",
	"sorrow": "沉歌鲸",
	"pride": "完美替身",
}

const BOSS_SLOT_SHORT := {
	"sloth": "怠惰",
	"fear": "恐惧",
	"wrath": "愤怒",
	"sorrow": "悲伤",
	"pride": "傲慢",
}

const BOSS_SLOT_ACCENTS := {
	"sloth": Color("b89248"),
	"fear": Color("7d63a8"),
	"wrath": Color("a6423d"),
	"sorrow": Color("4e7f9e"),
	"pride": Color("c2b8a3"),
}

const REALM_TO_BOSS_SLOT := {
	0: "sloth",
	1: "fear",
	2: "wrath",
	3: "sorrow",
}

const ELITE_AFFIXES: Array[StringName] = [&"blink", &"split_shot", &"regen_shield"]

const ELITE_AFFIX_NAMES := {
	&"blink": "瞬移",
	&"split_shot": "分裂弹",
	&"regen_shield": "再生盾",
}

const FLOOR_TIME_LIMITS := [0.0, 540.0, 420.0, 300.0]  # 0 / 9 / 7 / 5 min
const HASTE_MULTS := [1.0, 1.15, 1.30]
const DAMAGE_MULTS := [1.0, 1.15, 1.30, 1.45]
const SHOP_PRICE_MULTS := [1.0, 1.40, 1.80]
const HEALING_MULTS := [1.0, 0.75, 0.50, 0.25]

const EXTREME_MEASURES_MIN_RANK := {
	"sloth": 1,
	"fear": 2,
	"wrath": 3,
	"sorrow": 4,
	"pride": 4,
}

const EXTREME_MEASURES_TIERS := [
	"未启用",
	"1 档 · 怠惰「沉眠巨像」极端形态",
	"2 档 · 怠惰 + 恐惧「审判之瞳」极端形态",
	"3 档 · 怠惰 + 恐惧 + 愤怒「狂暴尖塔」极端形态",
	"4 档 · 四心魔全界极端形态 + 傲慢三阶段「破碎王冠」",
]

const ORDER: Array[String] = [
	"h1", "h2", "h3", "h4", "h5",
	"h6", "h7", "h8", "h9", "h10",
]

const EDICTS := {
	"h1": {
		"id": "h1",
		"code": "H1",
		"name": "剥夺先行·怠惰",
		"subtitle": "Early Deprivation · Sloth",
		"max_rank": 1,
		"heat_steps": [2],
		"rank_labels": ["关闭", "开局失去战前休息室，全局敌方节拍 +0.12"],
		"summary": "开局自带怠惰剥夺：移除每层战前休息室，且全局敌方节拍额外 +0.12。",
	},
	"h2": {
		"id": "h2",
		"code": "H2",
		"name": "剥夺先行·恐惧",
		"subtitle": "Early Deprivation · Fear",
		"max_rank": 1,
		"heat_steps": [2],
		"rank_labels": ["关闭", "开局隐藏敌方攻击红圈与受击方向"],
		"summary": "开局自带恐惧剥夺：隐藏敌方攻击地面红圈与受击方向指示。",
	},
	"h3": {
		"id": "h3",
		"code": "H3",
		"name": "绩效倒计时",
		"subtitle": "Tight Deadline",
		"max_rank": 3,
		"heat_steps": [1, 3, 6],
		"rank_labels": [
			"关闭",
			"每层限时 9 分钟 · 超时 5 真伤/秒",
			"每层限时 7 分钟 · 超时 5 真伤/秒",
			"每层限时 5 分钟 · 超时 5 真伤/秒",
		],
		"summary": "每层启用 SimClock 限时（9 / 7 / 5 分钟）；商店、休息室与裂隙暂停计时，超时每秒受 5 点真伤。",
	},
	"h4": {
		"id": "h4",
		"code": "H4",
		"name": "高压节拍",
		"subtitle": "Forced Overtime",
		"max_rank": 2,
		"heat_steps": [2, 5],
		"rank_labels": [
			"关闭",
			"敌方移速、攻频与弹速 +15%",
			"敌方移速、攻频与弹速 +30%",
		],
		"summary": "叠加于现有深度节拍之上，提升敌方移速、攻频与弹速 +15% / +30%。",
	},
	"h5": {
		"id": "h5",
		"code": "H5",
		"name": "硬壳增压",
		"subtitle": "Hard Labor",
		"max_rank": 3,
		"heat_steps": [1, 2, 3],
		"rank_labels": [
			"关闭",
			"敌方全来源伤害 +15%",
			"敌方全来源伤害 +30%",
			"敌方全来源伤害 +45%",
		],
		"summary": "叠加于现有深度伤害倍率之上，敌方全来源伤害 +15% / +30% / +45%。",
	},
	"h6": {
		"id": "h6",
		"code": "H6",
		"name": "晶盾精英化",
		"subtitle": "Benefits Package",
		"max_rank": 2,
		"heat_steps": [2, 4],
		"rank_labels": [
			"关闭",
			"护盾精英配额翻倍",
			"护盾精英配额翻倍 + 随机词缀（瞬移/分裂弹/再生盾）",
		],
		"summary": "1 档使护盾精英配额翻倍；2 档额外为精英赋予瞬移、分裂弹或强化再生盾词缀。",
	},
	"h7": {
		"id": "h7",
		"code": "H7",
		"name": "极端心魔",
		"subtitle": "Extreme Measures",
		"max_rank": 4,
		"heat_steps": [1, 3, 6, 10],
		"rank_labels": EXTREME_MEASURES_TIERS,
		"summary": "按档位解锁四心魔 Boss 极端强化（1 怠惰 / 2 +恐惧 / 3 +愤怒 / 4 +悲伤），4 档额外开启终局傲慢三阶段「破碎王冠」。",
	},
	"h8": {
		"id": "h8",
		"code": "H8",
		"name": "苛刻择一",
		"subtitle": "Approval Process",
		"max_rank": 1,
		"heat_steps": [2],
		"rank_labels": ["关闭", "祝福、心智共振与改造锤缩减为 2 选 1"],
		"summary": "所有祝福、心智共振与认知重铸锤选项由 3 选 1 缩减为 2 选 1。",
	},
	"h9": {
		"id": "h9",
		"code": "H9",
		"name": "昂贵补给",
		"subtitle": "Convenience Fee",
		"max_rank": 2,
		"heat_steps": [1, 2],
		"rank_labels": [
			"关闭",
			"皇冠补给站价格 +40%",
			"皇冠补给站价格 +80%",
		],
		"summary": "皇冠补给站商店内一切思绪尘标价上涨 +40% / +80%。",
	},
	"h10": {
		"id": "h10",
		"code": "H10",
		"name": "克制复原",
		"subtitle": "Lasting Consequences",
		"max_rank": 3,
		"heat_steps": [1, 2, 3],
		"rank_labels": [
			"关闭",
			"局内回血效果 -25%",
			"局内回血效果 -50%",
			"局内回血效果 -75%",
		],
		"summary": "沉睡碎片、商店、休息室与祝福回血效果降低 25% / 50% / 75%（不削弱圣镜/信物保底复活）。",
	},
}


static func all_ids() -> Array[String]:
	return ORDER.duplicate()


static func is_valid_edict(edict_id: String) -> bool:
	return EDICTS.has(edict_id)


static func is_valid_boss_slot(boss_slot: String) -> bool:
	return BOSS_SLOTS.has(boss_slot)


static func boss_slot_for_realm(realm: int) -> String:
	return str(REALM_TO_BOSS_SLOT.get(realm, ""))


static func extreme_min_rank(boss_slot: String) -> int:
	if not EXTREME_MEASURES_MIN_RANK.has(boss_slot):
		return 99
	return int(EXTREME_MEASURES_MIN_RANK[boss_slot])


static func is_boss_extreme_active(boss_slot: String, rank: int) -> bool:
	if not is_valid_boss_slot(boss_slot):
		return false
	return clampi(rank, 0, max_rank("h7")) >= extreme_min_rank(boss_slot)


static func is_realm_extreme_active(realm: int, rank: int) -> bool:
	var slot := boss_slot_for_realm(realm)
	if slot.is_empty():
		return false
	return is_boss_extreme_active(slot, rank)


static func spec(edict_id: String) -> Dictionary:
	return EDICTS.get(edict_id, {})


static func max_rank(edict_id: String) -> int:
	var s: Dictionary = EDICTS.get(edict_id, {})
	return int(s.get("max_rank", 0))


static func heat_steps(edict_id: String) -> Array:
	var s: Dictionary = EDICTS.get(edict_id, {})
	return s.get("heat_steps", [])


static func heat_for_rank(edict_id: String, rank: int) -> int:
	if rank <= 0 or not EDICTS.has(edict_id):
		return 0
	var steps: Array = heat_steps(edict_id)
	var idx := clampi(rank - 1, 0, steps.size() - 1)
	return int(steps[idx]) if idx < steps.size() else 0


static func max_possible_heat() -> int:
	var total := 0
	for id in ORDER:
		total += heat_for_rank(id, max_rank(id))
	return total


static func default_ranks() -> Dictionary:
	var out: Dictionary = {}
	for id in ORDER:
		out[id] = 0
	return out


static func sanitize_ranks(raw: Variant) -> Dictionary:
	var out := default_ranks()
	if not (raw is Dictionary):
		return out
	var d: Dictionary = raw
	for id in ORDER:
		if d.has(id):
			out[id] = clampi(int(d[id]), 0, max_rank(id))
	return out


static func rank_of(ranks: Dictionary, edict_id: String) -> int:
	if not EDICTS.has(edict_id):
		return 0
	return clampi(int(ranks.get(edict_id, 0)), 0, max_rank(edict_id))


static func total_heat(ranks: Dictionary) -> int:
	var total := 0
	for id in ORDER:
		total += heat_for_rank(id, rank_of(ranks, id))
	return total


static func rank_description(edict_id: String, rank: int) -> String:
	var s: Dictionary = EDICTS.get(edict_id, {})
	var labels: Array = s.get("rank_labels", [])
	if labels.is_empty():
		return ""
	var idx := clampi(rank, 0, labels.size() - 1)
	return str(labels[idx])


static func next_step_delta(edict_id: String, current_rank: int) -> int:
	var mr := max_rank(edict_id)
	if current_rank >= mr:
		return 0
	return heat_for_rank(edict_id, current_rank + 1) - heat_for_rank(edict_id, current_rank)


static func active_snapshot(ranks: Dictionary, unlocked := true) -> Dictionary:
	var clean := sanitize_ranks(ranks) if unlocked else default_ranks()
	var r1 := rank_of(clean, "h1")
	var r2 := rank_of(clean, "h2")
	var r3 := rank_of(clean, "h3")
	var r4 := rank_of(clean, "h4")
	var r5 := rank_of(clean, "h5")
	var r6 := rank_of(clean, "h6")
	var r7 := rank_of(clean, "h7")
	var r8 := rank_of(clean, "h8")
	var r9 := rank_of(clean, "h9")
	var r10 := rank_of(clean, "h10")

	var start_deps: Array[int] = []
	if r1 >= 1:
		start_deps.append(PsycheFragments.SLOTH)
	if r2 >= 1:
		start_deps.append(PsycheFragments.FEAR)

	return {
		"unlocked": unlocked,
		"ranks": clean,
		"total_heat": total_heat(clean),
		"starting_deprivations": start_deps,
		"floor_time_limit_sec": float(FLOOR_TIME_LIMITS[r3]),
		"overtime_dps": OVERTIME_DPS if r3 >= 1 else 0.0,
		"enemy_tempo_mult": float(HASTE_MULTS[r4]),
		"enemy_projectile_speed_mult": float(HASTE_MULTS[r4]),
		"enemy_damage_mult": float(DAMAGE_MULTS[r5]),
		"elite_quota_multiplier": 2 if r6 >= 1 else 1,
		"elite_affixes_enabled": r6 >= 2,
		"extreme_measures_rank": r7,
		"offer_count": 2 if r8 >= 1 else 3,
		"shop_price_multiplier": float(SHOP_PRICE_MULTS[r9]),
		"healing_multiplier": float(HEALING_MULTS[r10]),
	}


static func sanitize_bounties(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw
	for raw_weapon in src:
		var wid := str(raw_weapon)
		if not WeaponCatalog.is_valid(wid):
			continue
		var raw_tiers: Variant = src[raw_weapon]
		if not (raw_tiers is Dictionary):
			continue
		var clean_tiers: Dictionary = {}
		for raw_tier in raw_tiers:
			var t_int := int(str(raw_tier))
			if t_int < 1 or t_int > MAX_BOUNTY_TIER:
				continue
			var raw_slots: Variant = raw_tiers[raw_tier]
			if not (raw_slots is Array):
				continue
			var clean_slots: Array[String] = []
			for s in raw_slots:
				var slot := str(s)
				if is_valid_boss_slot(slot) and not clean_slots.has(slot):
					clean_slots.append(slot)
			if not clean_slots.is_empty():
				clean_tiers[str(t_int)] = clean_slots
		if not clean_tiers.is_empty():
			out[wid] = clean_tiers
	return out


static func active_bounty_tier(bounties: Dictionary, weapon_id: String) -> int:
	if not WeaponCatalog.is_valid(weapon_id):
		return 0
	var wt: Dictionary = bounties.get(weapon_id, {})
	for tier in range(1, MAX_BOUNTY_TIER + 1):
		var slots: Variant = wt.get(str(tier), [])
		if not (slots is Array) or (slots as Array).size() < BOSS_SLOTS.size():
			return tier
	return 0  # All 16 tiers completed for this weapon


static func is_bounty_claimed(bounties: Dictionary, weapon_id: String, tier: int, boss_slot: String) -> bool:
	if tier < 1 or tier > MAX_BOUNTY_TIER or not is_valid_boss_slot(boss_slot):
		return false
	var wt: Dictionary = bounties.get(weapon_id, {})
	var slots: Variant = wt.get(str(tier), [])
	return (slots is Array) and (slots as Array).has(boss_slot)


static func format_clock(seconds: float) -> String:
	var clamped := maxf(0.0, seconds)
	var mins := int(floor(clamped / 60.0))
	var secs := int(floor(clamped)) % 60
	return "%02d:%02d" % [mins, secs]
