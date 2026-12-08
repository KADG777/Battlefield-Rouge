class_name BoonPresentation
extends BoonIdentity
## Shared authored identity for cards and their corresponding world reward (V3 Honed Matte Obsidian).

static func label(text: String, size: int, color: Color, weight := 500, mono := false, spacing := 0) -> Label:
	return CrystalStyle.make_etched_label(text, size, color, weight, mono, spacing)


static func panel(background: Color, border: Color, width: int = 2) -> StyleBoxFlat:
	return CrystalStyle.make_flat_stylebox(background, border, width, 20, 18, 2)


## Restrained V3 mineral accent tailored for honed matte obsidian carved crystal cards.
static func crystal_accent(data: BoonData) -> Color:
	if data == null:
		return CrystalStyle.MUTED_BRONZE
	return CrystalStyle.boon_accent(data.sin, data.rarity == BoonData.Rarity.DUAL)


## Restrained V3 mineral rim highlight for card headers, keycaps, and hover cues.
static func crystal_rim(data: BoonData) -> Color:
	if data == null:
		return CrystalStyle.MUTED_BRONZE_LIGHT
	return CrystalStyle.boon_rim(data.sin, data.rarity == BoonData.Rarity.DUAL)


## Kept for caller compatibility (BuildInspector / DualBoonCodex); returns restrained V3 mineral accent.
static func paper_accent(data: BoonData) -> Color:
	return crystal_accent(data)


## 单行版机制说明，给选卡界面底部那一栏用。
## max_lines 控制列几条要点：普通卡三条，双重卡要放两系，所以各取两条以免撑破底栏。
static func realm_help_inline(sin: int, max_lines: int = 3) -> String:
	if sin == BoonData.Sin.PRIDE:
		return "皇冠律令   中立效率强化 · 不占用四心魔核心主动槽 · 可参与心智共振"
	if sin == BoonData.Sin.RIFT:
		return "潜意识裂隙   高风险异变词条 · 独立中立池"
	var data: Dictionary = RealmIntro.INTRO[clampi(sin, 0, RealmIntro.INTRO.size() - 1)]
	var source: Array = data["lines"]
	var parts: PackedStringArray = []
	for i in mini(max_lines, source.size()):
		parts.append(String(source[i]))
	return String(data["title"]) + "   " + " · ".join(parts)
