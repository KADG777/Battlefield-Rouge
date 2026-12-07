class_name WeaponAspectCatalog
extends RefCounted
## Pure catalog for M5-2 Weapon Aspects (5 weapons x 3 aspects = 15 aspects).
## Orthogonal to WeaponCatalog Lv1-5 and M3 Cognitive Reforge Hammers.

const MIN_RANK := 1
const MAX_RANK := 3

const KIND_ORIGINAL := &"original"
const KIND_PRIDE := &"pride"
const KIND_RESONANCE := &"resonance"

const PRIDE_UNLOCK_COST := 2
const RESONANCE_UNLOCK_COST := 3
const PRIDE_UPGRADE_COSTS: Array[int] = [2, 3]
const RESONANCE_UPGRADE_COSTS: Array[int] = [3, 4]


class AspectSpec extends RefCounted:
	var id: String = ""
	var weapon_id: String = ""
	var kind: StringName = KIND_ORIGINAL
	var domain: StringName = &"obsidian"
	var display_name: String = ""
	var badge: String = ""
	var tagline: String = ""
	var description: String = ""
	var unlock_anchor_cost: int = 0
	var upgrade_anchor_costs: Array[int] = []
	var rank_values: Array[float] = []
	var rank_label_template: String = ""
	var accent_color: Color = Color("86a8c7")
	var secondary_color: Color = Color("3b465c")

	func _init(
		p_id: String = "",
		p_weapon_id: String = "",
		p_kind: StringName = KIND_ORIGINAL,
		p_domain: StringName = &"obsidian",
		p_display_name: String = "",
		p_badge: String = "",
		p_tagline: String = "",
		p_description: String = "",
		p_unlock_anchor_cost: int = 0,
		p_upgrade_anchor_costs: Array[int] = [],
		p_rank_values: Array[float] = [],
		p_rank_label_template: String = "",
		p_accent_color: Color = Color("86a8c7"),
		p_secondary_color: Color = Color("3b465c")
	) -> void:
		id = p_id
		weapon_id = p_weapon_id
		kind = p_kind
		domain = p_domain
		display_name = p_display_name
		badge = p_badge
		tagline = p_tagline
		description = p_description
		unlock_anchor_cost = p_unlock_anchor_cost
		upgrade_anchor_costs = p_upgrade_anchor_costs.duplicate()
		rank_values = p_rank_values.duplicate()
		rank_label_template = p_rank_label_template
		accent_color = p_accent_color
		secondary_color = p_secondary_color

	func is_original() -> bool:
		return kind == KIND_ORIGINAL

	func can_upgrade() -> bool:
		return not is_original() and not upgrade_anchor_costs.is_empty()

	func max_rank() -> int:
		return MIN_RANK if is_original() else MAX_RANK

	func value_at_rank(rank: int) -> float:
		if rank_values.is_empty():
			return 0.0
		var idx := clampi(rank - MIN_RANK, 0, rank_values.size() - 1)
		return rank_values[idx]

	func upgrade_cost_for_next_rank(current_rank: int) -> int:
		if is_original() or current_rank < MIN_RANK or current_rank >= MAX_RANK:
			return -1
		var idx := current_rank - MIN_RANK
		if idx < 0 or idx >= upgrade_anchor_costs.size():
			return -1
		return upgrade_anchor_costs[idx]

	func duplicate_spec() -> AspectSpec:
		return AspectSpec.new(
			id,
			weapon_id,
			kind,
			domain,
			display_name,
			badge,
			tagline,
			description,
			unlock_anchor_cost,
			upgrade_anchor_costs,
			rank_values,
			rank_label_template,
			accent_color,
			secondary_color
		)


static var _specs_by_id: Dictionary = {}
static var _specs_by_weapon: Dictionary = {}
static var _ordered_specs: Array[AspectSpec] = []
static var _default_by_weapon: Dictionary = {}


static func _ensure_loaded() -> void:
	if not _ordered_specs.is_empty():
		return
	var col_obsidian := Color("7d8b9e")
	var col_obsidian_sub := Color("2d3544")
	var col_pride := Color("d7d3c8")
	var col_pride_sub := Color("9c8b6b")
	var col_fear := Color("8b5cf6")
	var col_fear_sub := Color("4c2885")
	var col_wrath := Color("d4543c")
	var col_wrath_sub := Color("7a241b")
	var col_sloth := Color("56a8a2")
	var col_sloth_sub := Color("265957")
	var col_sorrow := Color("4686d6")
	var col_sorrow_sub := Color("1f4273")

	var built: Array[AspectSpec] = [
		# 1. Obsidian Pistol
		AspectSpec.new(
			"pistol_original",
			"obsidian_pistol",
			KIND_ORIGINAL,
			&"obsidian",
			"原初黑晶",
			"原初形态",
			"经典 6 发半自动与右键扇射",
			"保留黑晶手枪原生结构：稳定半自动点射与右键快速扇射，不改变基础手枪节奏。",
			0,
			[],
			[1.0],
			"原初基准形态",
			col_obsidian,
			col_obsidian_sub
		),
		AspectSpec.new(
			"pistol_duelist",
			"obsidian_pistol",
			KIND_PRIDE,
			&"pride",
			"律令·决斗者",
			"PRIDE 律令型",
			"换弹/切招首枪必暴",
			"换弹完成或挥刃/护盾/脉冲切招后的首发射击必定暴击，伤害提升至 1.4× / 1.6× / 1.8×。",
			PRIDE_UNLOCK_COST,
			PRIDE_UPGRADE_COSTS,
			[1.4, 1.6, 1.8],
			"首枪必暴倍率 %.1f×",
			col_pride,
			col_pride_sub
		),
		AspectSpec.new(
			"pistol_split_eye",
			"obsidian_pistol",
			KIND_RESONANCE,
			&"fear",
			"残响·裂瞳",
			"FEAR 共鸣型",
			"扇射锁弱点 · 减 PULSE 冷却",
			"右键扇射自动锁向视野内带弱点/发慌标记的目标，每次命中缩减 C 键 PULSE 冷却 0.6 / 0.9 / 1.2s。",
			RESONANCE_UNLOCK_COST,
			RESONANCE_UPGRADE_COSTS,
			[0.6, 0.9, 1.2],
			"命中缩减 PULSE %.1fs",
			col_fear,
			col_fear_sub
		),

		# 2. Crystal Rifle
		AspectSpec.new(
			"rifle_original",
			"rifle",
			KIND_ORIGINAL,
			&"obsidian",
			"原初晶振",
			"原初形态",
			"30 发全自动 + ADS 弱点射击",
			"保留晶振步枪原生压制火力与开镜弱点精准射击，适配全部认知改造锤。",
			0,
			[],
			[1.0],
			"原初基准形态",
			col_obsidian,
			col_obsidian_sub
		),
		AspectSpec.new(
			"rifle_metronome",
			"rifle",
			KIND_PRIDE,
			&"pride",
			"律令·节拍器",
			"PRIDE 律令型",
			"0.22s 节拍点射 · 零后坐叠伤",
			"按约 0.22s 节拍手动点射叠加「秩序节拍」（上限 10 层），每层 +4% / +6% / +8% 伤害并消除后坐力；连发过快或超时清零。",
			PRIDE_UNLOCK_COST,
			PRIDE_UPGRADE_COSTS,
			[0.04, 0.06, 0.08],
			"每层 +%d%%（满层 +%d%%）",
			col_pride,
			col_pride_sub
		),
		AspectSpec.new(
			"rifle_ember",
			"rifle",
			KIND_RESONANCE,
			&"wrath",
			"残响·余烬",
			"WRATH 共鸣型",
			"尾弹 6 发爆燃撞墙爆破",
			"弹匣最后 6 发自动转为高击退爆燃弹，击中敌方撞墙时触发 1.3× / 1.5× / 1.7× 额外范围爆破。",
			RESONANCE_UNLOCK_COST,
			RESONANCE_UPGRADE_COSTS,
			[1.3, 1.5, 1.7],
			"撞墙爆破倍率 %.1f×",
			col_wrath,
			col_wrath_sub
		),

		# 3. Crystal Shotgun
		AspectSpec.new(
			"shotgun_original",
			"shotgun",
			KIND_ORIGINAL,
			&"obsidian",
			"原初碎晶",
			"原初形态",
			"7 发 8 弹片近距收束霰弹",
			"保留碎晶霰弹枪原生 8 弹片近距爆发节奏，稳定清场撕裂冲阵目标。",
			0,
			[],
			[1.0],
			"原初基准形态",
			col_obsidian,
			col_obsidian_sub
		),
		AspectSpec.new(
			"shotgun_judgment",
			"shotgun",
			KIND_PRIDE,
			&"pride",
			"律令·审判锤",
			"PRIDE 律令型",
			"ADS 校准印 · 穿晶盾增伤",
			"开镜 ADS 准星锁定目标 0.35s 挂「校准印」，全弹片无视晶盾减伤并增伤 +15% / +25% / +35%。",
			PRIDE_UNLOCK_COST,
			PRIDE_UPGRADE_COSTS,
			[0.15, 0.25, 0.35],
			"校准印穿盾增伤 +%d%%",
			col_pride,
			col_pride_sub
		),
		AspectSpec.new(
			"shotgun_stasis",
			"shotgun",
			KIND_RESONANCE,
			&"sloth",
			"残响·滞时",
			"SLOTH 共鸣型",
			"开火 3m 滞时震波缓速敌弹",
			"每次开火向前方 3m 释放滞时晶波，将贴脸敌弹减速 65%，持续 1.2 / 1.6 / 2.0s。",
			RESONANCE_UNLOCK_COST,
			RESONANCE_UPGRADE_COSTS,
			[1.2, 1.6, 2.0],
			"敌弹减速 65% · 持续 %.1fs",
			col_sloth,
			col_sloth_sub
		),

		# 4. Obsidian Gatling
		AspectSpec.new(
			"gatling_original",
			"gatling",
			KIND_ORIGINAL,
			&"obsidian",
			"原初六管",
			"原初形态",
			"90 发弹鼓 + 预热过热压制",
			"保留黑曜加特林六管转膛预热与 90 发弹鼓高密度火力压制。",
			0,
			[],
			[1.0],
			"原初基准形态",
			col_obsidian,
			col_obsidian_sub
		),
		AspectSpec.new(
			"gatling_thermostat",
			"gatling",
			KIND_PRIDE,
			&"pride",
			"律令·恒温芯",
			"PRIDE 律令型",
			"45%–75% 黄金温区免弹加速",
			"过热条控在 45%–75% 黄金温区时不消耗弹鼓弹药，且射速提升 +12% / +18% / +24%。",
			PRIDE_UNLOCK_COST,
			PRIDE_UPGRADE_COSTS,
			[0.12, 0.18, 0.24],
			"黄金温区免弹 · 射速 +%d%%",
			col_pride,
			col_pride_sub
		),
		AspectSpec.new(
			"gatling_surge",
			"gatling",
			KIND_RESONANCE,
			&"sorrow",
			"残响·潮涌",
			"SORROW 共鸣型",
			"每 15 发涌出 6m 消弹水幕",
			"每倾泻 15 发自动在身周涌出一圈 6m 蓝光消弹水幕，清除普通敌弹并溅射 60 / 85 / 110 范围伤害。",
			RESONANCE_UNLOCK_COST,
			RESONANCE_UPGRADE_COSTS,
			[60.0, 85.0, 110.0],
			"6m 消弹水幕 · 溅射 %d 伤",
			col_sorrow,
			col_sorrow_sub
		),

		# 5. Prism Laser (Star Design)
		AspectSpec.new(
			"laser_original",
			"laser",
			KIND_ORIGINAL,
			&"obsidian",
			"原初棱镜",
			"原初形态",
			"零后坐持续光束 · 2.5s 增温至 2.2×",
			"保留棱镜光束枪零后坐持续聚焦与 2.5s 增温至 2.2× 的纯粹光束曲线。",
			0,
			[],
			[1.0],
			"原初基准形态",
			col_obsidian,
			col_obsidian_sub
		),
		AspectSpec.new(
			"laser_refractor",
			"laser",
			KIND_PRIDE,
			&"pride",
			"律令·折射塔",
			"PRIDE 律令型 · 明星",
			"C 键立柱 · 360° 追踪分束激光",
			"释放 PULSE（C 键）在落点竖起 6s 白金棱镜柱；主光束照射晶柱时自动 360° 分束为 3 / 4 / 5 道追踪激光轰击全场敌人。",
			PRIDE_UNLOCK_COST,
			PRIDE_UPGRADE_COSTS,
			[3.0, 4.0, 5.0],
			"360° 分束追踪 %d 道激光",
			col_pride,
			col_pride_sub
		),
		AspectSpec.new(
			"laser_slumber",
			"laser",
			KIND_RESONANCE,
			&"sloth",
			"残响·沉眠",
			"SLOTH 共鸣型",
			"满档光束结晶冻结 +60% 易伤",
			"满档光束每秒叠加 35% / 45% / 55% 结晶进度，满 100% 强制冻结敌人 1.5s 并附加下一次爆发 +60% 易伤。",
			RESONANCE_UNLOCK_COST,
			RESONANCE_UPGRADE_COSTS,
			[0.35, 0.45, 0.55],
			"结晶速率 %d%%/s · 冻结 1.5s",
			col_sloth,
			col_sloth_sub
		),
	]

	for spec in built:
		_specs_by_id[spec.id] = spec
		_ordered_specs.append(spec)
		if not _specs_by_weapon.has(spec.weapon_id):
			_specs_by_weapon[spec.weapon_id] = []
		(_specs_by_weapon[spec.weapon_id] as Array).append(spec)
		if spec.is_original():
			_default_by_weapon[spec.weapon_id] = spec.id


static func all() -> Array[AspectSpec]:
	_ensure_loaded()
	var copy: Array[AspectSpec] = []
	for spec in _ordered_specs:
		copy.append(spec.duplicate_spec())
	return copy


static func all_ids() -> Array[String]:
	_ensure_loaded()
	var ids: Array[String] = []
	for spec in _ordered_specs:
		ids.append(spec.id)
	return ids


static func default_unlocked_ids() -> Array[String]:
	_ensure_loaded()
	var ids: Array[String] = []
	for wid in WeaponCatalog.IDS:
		var def_id := str(_default_by_weapon.get(wid, ""))
		if not def_id.is_empty():
			ids.append(def_id)
	return ids


static func default_equipped_map() -> Dictionary:
	_ensure_loaded()
	return _default_by_weapon.duplicate()


static func default_aspect_for_weapon(weapon_id: String) -> String:
	_ensure_loaded()
	return str(_default_by_weapon.get(weapon_id, ""))


static func is_valid(aspect_id: String) -> bool:
	_ensure_loaded()
	return _specs_by_id.has(aspect_id)


static func is_original(aspect_id: String) -> bool:
	_ensure_loaded()
	var spec := _specs_by_id.get(aspect_id, null) as AspectSpec
	return spec != null and spec.is_original()


static func get_spec(aspect_id: String) -> AspectSpec:
	_ensure_loaded()
	var spec := _specs_by_id.get(aspect_id, null) as AspectSpec
	return null if spec == null else spec.duplicate_spec()


static func weapon_of(aspect_id: String) -> String:
	_ensure_loaded()
	var spec := _specs_by_id.get(aspect_id, null) as AspectSpec
	return "" if spec == null else spec.weapon_id


static func aspects_for_weapon(weapon_id: String) -> Array[AspectSpec]:
	_ensure_loaded()
	var copy: Array[AspectSpec] = []
	var raw: Array = _specs_by_weapon.get(weapon_id, [])
	for item in raw:
		copy.append((item as AspectSpec).duplicate_spec())
	return copy


static func belongs_to_weapon(weapon_id: String, aspect_id: String) -> bool:
	_ensure_loaded()
	var spec := _specs_by_id.get(aspect_id, null) as AspectSpec
	return spec != null and spec.weapon_id == weapon_id


static func unlock_cost(aspect_id: String) -> int:
	_ensure_loaded()
	var spec := _specs_by_id.get(aspect_id, null) as AspectSpec
	return -1 if spec == null else spec.unlock_anchor_cost


static func upgrade_cost(aspect_id: String, current_rank: int) -> int:
	_ensure_loaded()
	var spec := _specs_by_id.get(aspect_id, null) as AspectSpec
	return -1 if spec == null else spec.upgrade_cost_for_next_rank(current_rank)


static func rank_value(aspect_id: String, rank: int) -> float:
	_ensure_loaded()
	var spec := _specs_by_id.get(aspect_id, null) as AspectSpec
	return 0.0 if spec == null else spec.value_at_rank(rank)


static func format_rank_summary(aspect_id: String, rank: int) -> String:
	_ensure_loaded()
	var spec := _specs_by_id.get(aspect_id, null) as AspectSpec
	if spec == null:
		return ""
	if spec.is_original():
		return spec.rank_label_template
	var val := spec.value_at_rank(rank)
	match aspect_id:
		"rifle_metronome":
			var pct := int(round(val * 100.0))
			return spec.rank_label_template % [pct, pct * 10]
		"shotgun_judgment", "gatling_thermostat", "laser_slumber":
			return spec.rank_label_template % int(round(val * 100.0))
		"gatling_surge", "laser_refractor":
			return spec.rank_label_template % int(round(val))
		_:
			return spec.rank_label_template % val
