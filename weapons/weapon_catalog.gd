class_name WeaponCatalog
extends RefCounted
## Pure weapon arsenal catalog and level progression specs.

const DEFAULT_WEAPON_ID := "obsidian_pistol"
const MIN_LEVEL := 1
const MAX_LEVEL := 5
const IDS: Array[String] = ["obsidian_pistol", "rifle", "shotgun", "gatling", "laser"]
const DEFAULT_UPGRADE_ANCHOR_COSTS: Array[int] = [1, 2, 3, 4]


class WeaponLevelSpec extends RefCounted:
	var level: int = MIN_LEVEL
	var damage_mul: float = 1.0
	var fire_rate_mul: float = 1.0
	var magazine_mul: float = 1.0
	var special_stat_key: String = ""
	var special_stat_value: float = 1.0
	var affix: String = ""

	func _init(
		p_level: int = MIN_LEVEL,
		p_damage_mul: float = 1.0,
		p_fire_rate_mul: float = 1.0,
		p_magazine_mul: float = 1.0,
		p_special_stat_key: String = "",
		p_special_stat_value: float = 1.0,
		p_affix: String = ""
	) -> void:
		level = p_level
		damage_mul = p_damage_mul
		fire_rate_mul = p_fire_rate_mul
		magazine_mul = p_magazine_mul
		special_stat_key = p_special_stat_key
		special_stat_value = p_special_stat_value
		affix = p_affix

	func duplicate_spec() -> WeaponLevelSpec:
		return WeaponLevelSpec.new(
			level,
			damage_mul,
			fire_rate_mul,
			magazine_mul,
			special_stat_key,
			special_stat_value,
			affix
		)


class WeaponSpec extends RefCounted:
	var id: String = ""
	var display_name: String = ""
	var summary: String = ""
	var default_unlocked: bool = false
	var unlock_will_cost: int = 0
	var upgrade_anchor_costs: Array[int] = []
	var levels: Array[WeaponLevelSpec] = []
	var data_path: String = ""

	func _init(
		p_id: String = "",
		p_display_name: String = "",
		p_summary: String = "",
		p_default_unlocked: bool = false,
		p_unlock_will_cost: int = 0,
		p_upgrade_anchor_costs: Array[int] = [],
		p_levels: Array[WeaponLevelSpec] = [],
		p_data_path: String = ""
	) -> void:
		id = p_id
		display_name = p_display_name
		summary = p_summary
		default_unlocked = p_default_unlocked
		unlock_will_cost = p_unlock_will_cost
		upgrade_anchor_costs = p_upgrade_anchor_costs.duplicate()
		levels = p_levels.duplicate()
		data_path = p_data_path

	func duplicate_spec() -> WeaponSpec:
		var cloned_levels: Array[WeaponLevelSpec] = []
		for item in levels:
			cloned_levels.append(item.duplicate_spec())
		return WeaponSpec.new(
			id,
			display_name,
			summary,
			default_unlocked,
			unlock_will_cost,
			upgrade_anchor_costs,
			cloned_levels,
			data_path
		)

	func level_spec(level: int) -> WeaponLevelSpec:
		if level < MIN_LEVEL or level > MAX_LEVEL:
			return null
		var idx := level - MIN_LEVEL
		if idx < 0 or idx >= levels.size():
			return null
		return levels[idx].duplicate_spec()

	func anchor_cost_for_next_level(current_level: int) -> int:
		if current_level < MIN_LEVEL or current_level >= MAX_LEVEL:
			return -1
		var idx := current_level - MIN_LEVEL
		if idx < 0 or idx >= upgrade_anchor_costs.size():
			return -1
		return upgrade_anchor_costs[idx]


static var _specs_by_id: Dictionary = {}
static var _ordered_specs: Array[WeaponSpec] = []


static func _ensure_loaded() -> void:
	if not _ordered_specs.is_empty():
		return
	var built: Array[WeaponSpec] = [
		WeaponSpec.new(
			"obsidian_pistol",
			"黑晶手枪",
			"精准半自动点射与右键快速扇射兼备的初始武器。",
			true,
			0,
			DEFAULT_UPGRADE_ANCHOR_COSTS,
			[
				WeaponLevelSpec.new(1, 1.00, 1.00, 1.00, "fan_spread_mul", 1.00, "基础黑晶腔体，均衡点射与扇射"),
				WeaponLevelSpec.new(2, 1.15, 1.05, 1.00, "fan_spread_mul", 0.94, "弹道收束，扇射散布微幅收紧"),
				WeaponLevelSpec.new(3, 1.32, 1.10, 1.125, "fan_spread_mul", 0.88, "晶匣扩容，连续点射节奏加快"),
				WeaponLevelSpec.new(4, 1.50, 1.15, 1.125, "fan_spread_mul", 0.81, "高压激发，扇射控枪显著提升"),
				WeaponLevelSpec.new(5, 1.70, 1.20, 1.25, "fan_spread_mul", 0.75, "完美共振腔体，全射程精准压制"),
			],
			"res://weapons/obsidian_pistol/obsidian_pistol.tres"
		),
		WeaponSpec.new(
			"rifle",
			"晶振步枪",
			"稳定中远程全自动火力，开镜具备高精准压制能力。",
			false,
			60,
			DEFAULT_UPGRADE_ANCHOR_COSTS,
			[
				WeaponLevelSpec.new(1, 1.00, 1.00, 1.00, "ads_crit_mul", 1.00, "标准晶振枪管，均衡全自动连射"),
				WeaponLevelSpec.new(2, 1.15, 1.05, 1.05, "ads_crit_mul", 1.05, "谐振校准，开镜弱点伤害提升"),
				WeaponLevelSpec.new(3, 1.32, 1.10, 1.10, "ads_crit_mul", 1.10, "高频节拍供弹，持续压制增强"),
				WeaponLevelSpec.new(4, 1.50, 1.15, 1.15, "ads_crit_mul", 1.15, "精密狙镜耦合，中远距离爆发强化"),
				WeaponLevelSpec.new(5, 1.70, 1.20, 1.20, "ads_crit_mul", 1.20, "超频晶振核心，满态全自动贯穿"),
			],
			"res://weapons/rifle/rifle.tres"
		),
		WeaponSpec.new(
			"shotgun",
			"碎晶霰弹枪",
			"近距高爆发多弹片齐射，擅长瞬间撕裂冲阵目标。",
			false,
			90,
			DEFAULT_UPGRADE_ANCHOR_COSTS,
			[
				WeaponLevelSpec.new(1, 1.00, 1.00, 1.00, "pellet_spread_mul", 1.00, "基础碎晶弹膛，扇面多片齐射"),
				WeaponLevelSpec.new(2, 1.15, 1.04, 1.00, "pellet_spread_mul", 0.94, "收束喉管，弹片分布更为集中"),
				WeaponLevelSpec.new(3, 1.32, 1.08, 1.15, "pellet_spread_mul", 0.88, "快装弹仓，近距连发节奏加快"),
				WeaponLevelSpec.new(4, 1.50, 1.13, 1.15, "pellet_spread_mul", 0.82, "重晶破甲弹片，近身爆发跃升"),
				WeaponLevelSpec.new(5, 1.70, 1.18, 1.30, "pellet_spread_mul", 0.76, "裂核重膛，高密度弹幕瞬间清场"),
			],
			"res://weapons/shotgun/shotgun.tres"
		),
		WeaponSpec.new(
			"gatling",
			"黑曜加特林",
			"预热加速的多管重机枪，倾泻持久的高密度弹雨。",
			false,
			140,
			DEFAULT_UPGRADE_ANCHOR_COSTS,
			[
				WeaponLevelSpec.new(1, 1.00, 1.00, 1.00, "spin_up_mul", 1.00, "基础六管转膛，稳态持续倾泻"),
				WeaponLevelSpec.new(2, 1.15, 1.05, 1.08, "spin_up_mul", 0.93, "磁浮轴承，枪管预热时间缩短"),
				WeaponLevelSpec.new(3, 1.32, 1.11, 1.16, "spin_up_mul", 0.86, "扩容弹鼓，高射速持续压制"),
				WeaponLevelSpec.new(4, 1.50, 1.16, 1.24, "spin_up_mul", 0.79, "冷晶散热套筒，急速起转压阵"),
				WeaponLevelSpec.new(5, 1.70, 1.22, 1.32, "spin_up_mul", 0.72, "黑曜风暴驱动，瞬间全速弹幕"),
			],
			"res://weapons/gatling/gatling.tres"
		),
		WeaponSpec.new(
			"laser",
			"棱镜光束枪",
			"持续聚焦的能量光束武器，随锁敌时间不断攀升输出。",
			false,
			180,
			DEFAULT_UPGRADE_ANCHOR_COSTS,
			[
				WeaponLevelSpec.new(1, 1.00, 1.00, 1.00, "beam_heat_mul", 1.00, "基础折射棱镜，持续光束灼烧"),
				WeaponLevelSpec.new(2, 1.15, 1.04, 1.05, "beam_heat_mul", 0.94, "导热晶体，光束蓄热速率降低"),
				WeaponLevelSpec.new(3, 1.32, 1.08, 1.10, "beam_heat_mul", 0.88, "聚能阵列，持续锁定增伤加速"),
				WeaponLevelSpec.new(4, 1.50, 1.13, 1.15, "beam_heat_mul", 0.81, "相位稳流阀，延长满载照射窗口"),
				WeaponLevelSpec.new(5, 1.70, 1.18, 1.20, "beam_heat_mul", 0.75, "纯晶终极棱镜，低温高能贯穿"),
			],
			"res://weapons/laser/laser.tres"
		),
	]
	for spec in built:
		_specs_by_id[spec.id] = spec
		_ordered_specs.append(spec)


static func is_valid(id: String) -> bool:
	_ensure_loaded()
	return _specs_by_id.has(id)


static func all() -> Array[WeaponSpec]:
	_ensure_loaded()
	var copy: Array[WeaponSpec] = []
	for spec in _ordered_specs:
		copy.append(spec.duplicate_spec())
	return copy


static func get_spec(id: String) -> WeaponSpec:
	_ensure_loaded()
	var spec := _specs_by_id.get(id, null) as WeaponSpec
	return null if spec == null else spec.duplicate_spec()


static func view_scene_path(id: String) -> String:
	if not is_valid(id):
		return ""
	return "res://weapons/%s/%s_view.tscn" % [id, id]


static func unlock_cost(id: String) -> int:
	_ensure_loaded()
	var spec := _specs_by_id.get(id, null) as WeaponSpec
	return -1 if spec == null else spec.unlock_will_cost


static func upgrade_anchor_cost(id: String, current_level: int) -> int:
	_ensure_loaded()
	var spec := _specs_by_id.get(id, null) as WeaponSpec
	return -1 if spec == null else spec.anchor_cost_for_next_level(current_level)


static func level_spec(id: String, level: int) -> WeaponLevelSpec:
	_ensure_loaded()
	var spec := _specs_by_id.get(id, null) as WeaponSpec
	return null if spec == null else spec.level_spec(level)


static func level_multipliers(id: String, level: int) -> Dictionary:
	var spec := level_spec(id, level)
	if spec == null:
		return {}
	return {
		"damage_mul": spec.damage_mul,
		"fire_rate_mul": spec.fire_rate_mul,
		"magazine_mul": spec.magazine_mul,
		"special_stat_key": spec.special_stat_key,
		"special_stat_value": spec.special_stat_value,
		"affix": spec.affix,
	}
