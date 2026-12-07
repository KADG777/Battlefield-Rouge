class_name KeepsakeCatalog
extends RefCounted
## Static catalog for the 8 M4-2 Mind Anchor Keepsakes and 1★ -> 2★ -> 3★ clear-room ranking.
## Pure data and helpers with zero dependency on UI or scene trees.

const DEFAULT_KEEPSAKE_ID := "pride_emblem"
const MIN_RANK := 1
const MAX_RANK := 3
const STAR_2_CLEARS := 12
const STAR_3_CLEARS := 28

const IDS: Array[String] = [
	"sloth_gear",
	"fear_monocle",
	"wrath_newsprint",
	"sorrow_boat",
	"pride_emblem",
	"silent_hourglass",
	"flawless_pebble",
	"anchor_watch",
]

const SPECS := {
	"sloth_gear": {
		"id": "sloth_gear",
		"name": "停摆齿轮",
		"en_name": "STALLED GEAR",
		"category": "怠惰 · Sloth",
		"icon_kind": "gear",
		"accent": "c9a452",
		"trim": "8e7238",
		"default_unlocked": false,
		"guaranteed_sin": 0,
		"guaranteed_door_reward": 0,
		"rare_epic_bonuses": [0.10, 0.15, 0.20],
		"unlock_kind": "realm_defeat_or_encounters",
		"unlock_realm": 0,
		"unlock_encounters": 2,
		"unlock_hint": "首次击败怠惰 Boss，或遭遇怠惰领域 2 次解锁。",
		"lore": "一枚在零点前停滞的黄铜钟轮，仍向着最沉缓的执念牵引门扉。",
	},
	"fear_monocle": {
		"id": "fear_monocle",
		"name": "裂隙单镜",
		"en_name": "RIFT MONOCLE",
		"category": "恐惧 · Fear",
		"icon_kind": "monocle",
		"accent": "9c6ce8",
		"trim": "6d49ad",
		"default_unlocked": false,
		"guaranteed_sin": 1,
		"guaranteed_door_reward": 1,
		"rare_epic_bonuses": [0.10, 0.15, 0.20],
		"unlock_kind": "realm_defeat_or_encounters",
		"unlock_realm": 1,
		"unlock_encounters": 2,
		"unlock_hint": "首次击败恐惧 Boss，或遭遇恐惧领域 2 次解锁。",
		"lore": "沿着紫晶断纹打磨的单片棱镜，能映出隐藏在暗廊里的注视。",
	},
	"wrath_newsprint": {
		"id": "wrath_newsprint",
		"name": "焦黑报页",
		"en_name": "SCORCHED NEWSPRINT",
		"category": "暴怒 · Wrath",
		"icon_kind": "newsprint",
		"accent": "e05844",
		"trim": "9c382a",
		"default_unlocked": false,
		"guaranteed_sin": 2,
		"guaranteed_door_reward": 2,
		"rare_epic_bonuses": [0.10, 0.15, 0.20],
		"unlock_kind": "realm_defeat_or_encounters",
		"unlock_realm": 2,
		"unlock_encounters": 2,
		"unlock_hint": "首次击败暴怒 Boss，或遭遇暴怒领域 2 次解锁。",
		"lore": "炉灰边角尚留余温的焦折纸页，字行间压着未曾熄灭的火气。",
	},
	"sorrow_boat": {
		"id": "sorrow_boat",
		"name": "折纸空舟",
		"en_name": "ORIGAMI BOAT",
		"category": "悲伤 · Sorrow",
		"icon_kind": "boat",
		"accent": "4da8e8",
		"trim": "3473a3",
		"default_unlocked": false,
		"guaranteed_sin": 3,
		"guaranteed_door_reward": 3,
		"rare_epic_bonuses": [0.10, 0.15, 0.20],
		"unlock_kind": "realm_defeat_or_encounters",
		"unlock_realm": 3,
		"unlock_encounters": 2,
		"unlock_hint": "首次击败悲伤 Boss，或遭遇悲伤领域 2 次解锁。",
		"lore": "顺着水庭浅潮漂走的折纸孤舟，载着未曾寄出的告辞。",
	},
	"pride_emblem": {
		"id": "pride_emblem",
		"name": "铂金冠印",
		"en_name": "PLATINUM EMBLEM",
		"category": "傲慢 · Pride",
		"icon_kind": "emblem",
		"accent": "e6e8ee",
		"trim": "9fa8b8",
		"default_unlocked": true,
		"guaranteed_sin": -1,
		"guaranteed_door_reward": -1,
		"starting_dust": [60, 100, 150],
		"first_pride_min_rarity": 1,
		"unlock_kind": "default",
		"unlock_hint": "默认已解锁。",
		"lore": "静滞圣殿授予初始行者的冷白冠印，令第一道傲慢律令绝不流于凡俗。",
	},
	"silent_hourglass": {
		"id": "silent_hourglass",
		"name": "静默沙漏",
		"en_name": "SILENT HOURGLASS",
		"category": "潜意识裂隙",
		"icon_kind": "hourglass",
		"accent": "b48cf2",
		"trim": "7e57bd",
		"default_unlocked": false,
		"guaranteed_sin": -1,
		"guaranteed_door_reward": -1,
		"rift_free_entry": true,
		"rift_rarity_bonuses": [0.15, 0.25, 0.35],
		"unlock_kind": "rift_entries",
		"unlock_count": 1,
		"unlock_hint": "首次踏入潜意识裂隙解锁。",
		"lore": "细砂在真空腔内悬停不落，替踏入裂隙者免去献血代价。",
	},
	"flawless_pebble": {
		"id": "flawless_pebble",
		"name": "无瑕白石",
		"en_name": "FLAWLESS PEBBLE",
		"category": "完美执念",
		"icon_kind": "pebble",
		"accent": "f4f3ee",
		"trim": "c8b27c",
		"default_unlocked": false,
		"guaranteed_sin": -1,
		"guaranteed_door_reward": -1,
		"flawless_damage_per_clear": [0.02, 0.03, 0.04],
		"flawless_speed_per_clear": [0.01, 0.01, 0.01],
		"unlock_kind": "flawless_clears",
		"unlock_count": 3,
		"unlock_hint": "累计无伤清空 3 个战斗房解锁。",
		"lore": "不见一痕裂纹的圣殿原晶，唯独回应毫无破绽的清场节拍。",
	},
	"anchor_watch": {
		"id": "anchor_watch",
		"name": "锚定怀表",
		"en_name": "ANCHOR WATCH",
		"category": "自我残响",
		"icon_kind": "watch",
		"accent": "e2b15a",
		"trim": "9c7738",
		"default_unlocked": false,
		"guaranteed_sin": -1,
		"guaranteed_door_reward": -1,
		"revive_heal": [40.0, 65.0, 90.0],
		"revive_invuln": 2.0,
		"unlock_kind": "climax_or_deaths",
		"unlock_deaths": 3,
		"unlock_hint": "抵达终局，或累计阵亡 3 次解锁。",
		"lore": "表盖内刻着归返现实的坐标，在意识将散之际强行拉回一拍心跳。",
	},
}


static func all_ids() -> Array[String]:
	return IDS.duplicate()


static func is_valid(id: String) -> bool:
	return SPECS.has(id)


static func spec(id: String) -> Dictionary:
	return SPECS.get(id, {})


static func display_name(id: String) -> String:
	return str(spec(id).get("name", id))


static func english_name(id: String) -> String:
	return str(spec(id).get("en_name", id.to_upper()))


static func category_label(id: String) -> String:
	return str(spec(id).get("category", ""))


static func accent_color(id: String) -> Color:
	return Color(str(spec(id).get("accent", "e6e8ee")))


static func trim_color(id: String) -> Color:
	return Color(str(spec(id).get("trim", "9fa8b8")))


static func icon_kind(id: String) -> String:
	return str(spec(id).get("icon_kind", "emblem"))


static func rank_for_clears(clears: int) -> int:
	if clears >= STAR_3_CLEARS:
		return 3
	if clears >= STAR_2_CLEARS:
		return 2
	return 1


static func next_rank_threshold(clears: int) -> int:
	if clears < STAR_2_CLEARS:
		return STAR_2_CLEARS
	return STAR_3_CLEARS


static func progress_fraction(clears: int) -> float:
	if clears >= STAR_3_CLEARS:
		return 1.0
	if clears < STAR_2_CLEARS:
		return clampf(float(maxi(0, clears)) / float(STAR_2_CLEARS), 0.0, 1.0)
	return clampf(float(clears - STAR_2_CLEARS) / float(STAR_3_CLEARS - STAR_2_CLEARS), 0.0, 1.0)


static func progress_text(clears: int) -> String:
	var count := maxi(0, clears)
	if count >= STAR_3_CLEARS:
		return "%d/%d · 满星" % [STAR_3_CLEARS, STAR_3_CLEARS]
	if count < STAR_2_CLEARS:
		return "%d/%d" % [count, STAR_2_CLEARS]
	return "%d/%d" % [count, STAR_3_CLEARS]


static func stars_text(rank: int) -> String:
	var r := clampi(rank, MIN_RANK, MAX_RANK)
	var out := ""
	for i in MAX_RANK:
		out += "★" if i < r else "☆"
	return out


static func is_sin_guarantee_keepsake(id: String) -> bool:
	return guaranteed_sin(id) >= 0


static func guaranteed_sin(id: String) -> int:
	return int(spec(id).get("guaranteed_sin", -1))


static func guaranteed_door_reward(id: String) -> int:
	return int(spec(id).get("guaranteed_door_reward", -1))


static func rare_epic_bonus(id: String, rank: int) -> float:
	var table: Array = spec(id).get("rare_epic_bonuses", [])
	if table.is_empty():
		return 0.0
	var idx := clampi(rank - 1, 0, table.size() - 1)
	return float(table[idx])


static func starting_mind_dust(id: String, rank: int) -> int:
	var table: Array = spec(id).get("starting_dust", [])
	if table.is_empty():
		return 0
	var idx := clampi(rank - 1, 0, table.size() - 1)
	return int(table[idx])


static func grants_first_pride_rare_floor(id: String) -> bool:
	return int(spec(id).get("first_pride_min_rarity", 0)) >= 1


static func grants_free_rift_entry(id: String) -> bool:
	return bool(spec(id).get("rift_free_entry", false))


static func rift_rarity_bonus(id: String, rank: int) -> float:
	var table: Array = spec(id).get("rift_rarity_bonuses", [])
	if table.is_empty():
		return 0.0
	var idx := clampi(rank - 1, 0, table.size() - 1)
	return float(table[idx])


static func flawless_damage_per_clear(id: String, rank: int) -> float:
	var table: Array = spec(id).get("flawless_damage_per_clear", [])
	if table.is_empty():
		return 0.0
	var idx := clampi(rank - 1, 0, table.size() - 1)
	return float(table[idx])


static func flawless_speed_per_clear(id: String, rank: int) -> float:
	var table: Array = spec(id).get("flawless_speed_per_clear", [])
	if table.is_empty():
		return 0.0
	var idx := clampi(rank - 1, 0, table.size() - 1)
	return float(table[idx])


static func anchor_revive_heal(id: String, rank: int) -> float:
	var table: Array = spec(id).get("revive_heal", [])
	if table.is_empty():
		return 0.0
	var idx := clampi(rank - 1, 0, table.size() - 1)
	return float(table[idx])


static func anchor_revive_invuln(id: String) -> float:
	return float(spec(id).get("revive_invuln", 0.0))


static func meets_unlock_condition(id: String, counters: Dictionary) -> bool:
	var s := spec(id)
	if s.is_empty():
		return false
	match str(s.get("unlock_kind", "")):
		"default":
			return true
		"realm_defeat_or_encounters":
			var realm := int(s.get("unlock_realm", -1))
			var defeated: Array = counters.get("defeated_realms", [])
			if defeated.has(realm):
				return true
			var encounters: Dictionary = counters.get("realm_encounters", {})
			var enc_count := int(encounters.get(str(realm), encounters.get(realm, 0)))
			return enc_count >= int(s.get("unlock_encounters", 2))
		"rift_entries":
			return int(counters.get("rift_entries", 0)) >= int(s.get("unlock_count", 1))
		"flawless_clears":
			return int(counters.get("flawless_clears", 0)) >= int(s.get("unlock_count", 3))
		"climax_or_deaths":
			if bool(counters.get("climax_reached", false)):
				return true
			return int(counters.get("deaths", 0)) >= int(s.get("unlock_deaths", 3))
	return false


static func unlock_hint(id: String) -> String:
	return str(spec(id).get("unlock_hint", ""))


static func unlock_progress_text(id: String, counters: Dictionary, unlocked: bool) -> String:
	if unlocked:
		return "已解锁"
	var s := spec(id)
	match str(s.get("unlock_kind", "")):
		"realm_defeat_or_encounters":
			var realm := int(s.get("unlock_realm", -1))
			var encounters: Dictionary = counters.get("realm_encounters", {})
			var enc_count := int(encounters.get(str(realm), encounters.get(realm, 0)))
			var need := int(s.get("unlock_encounters", 2))
			return "未解锁 · 遭遇 %d/%d 次（或首次击败对应 Boss）" % [mini(enc_count, need), need]
		"rift_entries":
			var count := int(counters.get("rift_entries", 0))
			return "未解锁 · 踏入潜意识裂隙 %d/1 次" % mini(count, 1)
		"flawless_clears":
			var count := int(counters.get("flawless_clears", 0))
			return "未解锁 · 累计无伤清房 %d/3 次" % mini(count, 3)
		"climax_or_deaths":
			var deaths := int(counters.get("deaths", 0))
			return "未解锁 · 抵达终局 或 阵亡 %d/3 次" % mini(deaths, 3)
	return unlock_hint(id)


static func describe_effect(id: String, rank: int) -> String:
	var r := clampi(rank, MIN_RANK, MAX_RANK)
	match id:
		"sloth_gear":
			return "下一次祝福门必出怠惰，且怠惰祝福稀有/史诗率 +%d%%（1★/2★/3★：+10%%/15%%/20%%）。" % int(round(rare_epic_bonus(id, r) * 100.0))
		"fear_monocle":
			return "下一次祝福门必出恐惧，且恐惧祝福稀有/史诗率 +%d%%（1★/2★/3★：+10%%/15%%/20%%）。" % int(round(rare_epic_bonus(id, r) * 100.0))
		"wrath_newsprint":
			return "下一次祝福门必出暴怒，且暴怒祝福稀有/史诗率 +%d%%（1★/2★/3★：+10%%/15%%/20%%）。" % int(round(rare_epic_bonus(id, r) * 100.0))
		"sorrow_boat":
			return "下一次祝福门必出悲伤，且悲伤祝福稀有/史诗率 +%d%%（1★/2★/3★：+10%%/15%%/20%%）。" % int(round(rare_epic_bonus(id, r) * 100.0))
		"pride_emblem":
			return "开局自带 +%d 思绪尘（+60/+100/+150），且本局首次傲慢门必为稀有起跳。" % starting_mind_dust(id, r)
		"silent_hourglass":
			return "踏入潜意识裂隙免扣 20 真血，且裂隙赐福稀有/史诗率 +%d%%（+15%%/+25%%/+35%%）。" % int(round(rift_rarity_bonus(id, r) * 100.0))
		"flawless_pebble":
			return "每无伤清 1 个战斗房，本局永久 +%d%% 全伤害与 +1%% 移速（+2%%/+3%%/+4%%；换下本信物后清零）。" % int(round(flawless_damage_per_clear(id, r) * 100.0))
		"anchor_watch":
			return "致命伤触发 1 次额外保底急救，回复 %d 生命并获得 2s 无敌（40/65/90 HP；每局仅 1 次，排在圣镜复活后）。" % int(round(anchor_revive_heal(id, r)))
	return ""


static func rank_tier_lines(id: String) -> Array[String]:
	match id:
		"sloth_gear", "fear_monocle", "wrath_newsprint", "sorrow_boat":
			return [
				"1★  定向心魔门保底 · 稀有/史诗率 +10%",
				"2★  定向心魔门保底 · 稀有/史诗率 +15%（12 房）",
				"3★  定向心魔门保底 · 稀有/史诗率 +20%（28 房）",
			]
		"pride_emblem":
			return [
				"1★  开局 +60 思绪尘 · 首扇傲慢门稀有起跳",
				"2★  开局 +100 思绪尘 · 首扇傲慢门稀有起跳（12 房）",
				"3★  开局 +150 思绪尘 · 首扇傲慢门稀有起跳（28 房）",
			]
		"silent_hourglass":
			return [
				"1★  潜意识裂隙免扣 20 真血 · 稀有率 +15%",
				"2★  潜意识裂隙免扣 20 真血 · 稀有率 +25%（12 房）",
				"3★  潜意识裂隙免扣 20 真血 · 稀有率 +35%（28 房）",
			]
		"flawless_pebble":
			return [
				"1★  每无伤战斗房 +2% 伤害 / +1% 移速（换下清零）",
				"2★  每无伤战斗房 +3% 伤害 / +1% 移速（12 房）",
				"3★  每无伤战斗房 +4% 伤害 / +1% 移速（28 房）",
			]
		"anchor_watch":
			return [
				"1★  保底急救回复 40 HP + 2s 无敌（每局 1 次）",
				"2★  保底急救回复 65 HP + 2s 无敌（12 房）",
				"3★  保底急救回复 90 HP + 2s 无敌（28 房）",
			]
	return []
