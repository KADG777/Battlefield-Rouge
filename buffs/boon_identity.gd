class_name BoonIdentity
extends RefCounted
## Shared data identity; world markers do not depend on UI controls.
const COLORS: Array[Color] = BoonPalette.COLORS
const SIN_NAMES: Array[String] = ["怠惰", "恐惧", "暴怒", "悲伤", "傲慢", "裂隙"]
const SLOT_NAMES: Array[String] = ["枪械", "战刃", "冲刺", "被动", "脉冲"]
const RARITIES: Array[String] = ["普通", "稀有", "史诗", "传奇", "双重共鸣"]
const ICONS: Array[Texture2D] = [
	preload("res://assets/ui/boons/sloth.svg"), preload("res://assets/ui/boons/fear.svg"),
	preload("res://assets/ui/boons/wrath.svg"), preload("res://assets/ui/boons/sorrow.svg"),
	preload("res://assets/ui/boons/pride.svg"), preload("res://assets/ui/boons/rift.svg"),
]
const DUAL_ICON := preload("res://assets/ui/boons/dual.svg")

static func accent(data: BoonData) -> Color:
	if data.rarity == BoonData.Rarity.DUAL:
		return Color("f4d989")
	return COLORS[clampi(int(data.sin), 0, COLORS.size() - 1)]

static func icon(data: BoonData) -> Texture2D:
	if data.icon != null:
		return data.icon
	if data.rarity == BoonData.Rarity.DUAL:
		return DUAL_ICON
	return ICONS[clampi(int(data.sin), 0, ICONS.size() - 1)]

static func identity(data: BoonData) -> String:
	if data.rarity == BoonData.Rarity.DUAL:
		return "双重共鸣"
	if data.sin == BoonData.Sin.PRIDE:
		return "皇冠律令"
	if data.sin == BoonData.Sin.RIFT:
		return "潜意识裂隙"
	return SIN_NAMES[clampi(int(data.sin), 0, SIN_NAMES.size() - 1)]
