class_name WeaponHammerCatalog
extends RefCounted
## Pure authoritative catalog of the 30 Daedalus-style Cognitive Reforge Hammers
## (5 weapons x 6 pure-mechanic mods, 1 mutually exclusive pair per weapon).
## Strictly orthogonal to WeaponCatalog Lv1-5 meta progression and free of RunState coupling.

const MAX_HAMMERS_PER_RUN := 2
const FALLBACK_DUST_AMOUNT := 100
const SHOP_PRICE := 220


class HammerSpec extends RefCounted:
	var id: String = ""
	var weapon_id: String = ""
	var slot_code: String = ""
	var display_name: String = ""
	var badge: String = ""
	var description: String = ""
	var exclusive_with: String = ""

	func _init(
		p_id: String = "",
		p_weapon_id: String = "",
		p_slot_code: String = "",
		p_display_name: String = "",
		p_badge: String = "",
		p_description: String = "",
		p_exclusive_with: String = ""
	) -> void:
		id = p_id
		weapon_id = p_weapon_id
		slot_code = p_slot_code
		display_name = p_display_name
		badge = p_badge
		description = p_description
		exclusive_with = p_exclusive_with

	func duplicate_spec() -> HammerSpec:
		return HammerSpec.new(
			id,
			weapon_id,
			slot_code,
			display_name,
			badge,
			description,
			exclusive_with
		)


static var _ordered_specs: Array[HammerSpec] = []
static var _specs_by_id: Dictionary = {}
static var _specs_by_weapon: Dictionary = {}


static func _ensure_loaded() -> void:
	if not _ordered_specs.is_empty():
		return
	var built: Array[HammerSpec] = [
		# --- obsidian_pistol (6 mods, H2 <-> H3) ---
		HammerSpec.new(
			"pistol_finale_six",
			"obsidian_pistol",
			"H1",
			"终章六发",
			"末发分裂",
			"第 6 发（末发）必暴击、穿透 2 名敌人并分裂 3 枚扇形回响弹，右键扇射耗空同样触发。",
			""
		),
		HammerSpec.new(
			"pistol_wild_fan",
			"obsidian_pistol",
			"H2",
			"狂野双扇",
			"瞬倾扇射",
			"右键扇射变为 0.03s 极速瞬倾剩余全部弹药，并移除 0.85× 伤害衰减，化作贴脸爆发霰射。",
			"pistol_rail_hammer"
		),
		HammerSpec.new(
			"pistol_rail_hammer",
			"obsidian_pistol",
			"H3",
			"蓄能重锤",
			"磁轨穿盾",
			"右键替换为 0.65s 蓄力磁轨狙击（耗 3 弹），零散布穿透光钉造成 3.4× 伤害并直碎护盾精英晶盾。",
			"pistol_wild_fan"
		),
		HammerSpec.new(
			"pistol_deflect_reload",
			"obsidian_pistol",
			"H4",
			"偏折快装",
			"换弹弹反",
			"换弹前 0.35s 展开偏折弧光，成功弹反前方敌弹立刻瞬间满弹，且下一发伤害 +80%。",
			""
		),
		HammerSpec.new(
			"pistol_ricochet_trick",
			"obsidian_pistol",
			"H5",
			"跳弹戏法",
			"折射追击",
			"子弹命中敌人或墙体自动向 12m 内另一名敌人折射 1 次（85% 伤，可与暴怒跳弹叠乘）。",
			""
		),
		HammerSpec.new(
			"pistol_exec_refund",
			"obsidian_pistol",
			"H6",
			"处决回弹",
			"暴杀续弹",
			"弱点或暴击击杀立刻直补 2 发弹药并重置射击间隔，精准连点永不断档。",
			""
		),
		# --- rifle (6 mods, H1 <-> H2) ---
		HammerSpec.new(
			"rifle_resonant_burst",
			"rifle",
			"H1",
			"谐振三连发",
			"三连穿刺",
			"改写为 0.09s 极速无后坐三连点射，第 3 发必定触发高倍率弱点穿刺。",
			"rifle_sniper_core"
		),
		HammerSpec.new(
			"rifle_sniper_core",
			"rifle",
			"H2",
			"狙镜锁核",
			"开镜贯通",
			"右键 ADS 降速为 0.28s 精确射手模式，每发耗 2 弹、2.8× 伤害并贯穿敌群；腰射保持全自动。",
			"rifle_resonant_burst"
		),
		HammerSpec.new(
			"rifle_zero_suppression",
			"rifle",
			"H3",
			"零耗压制",
			"锁靶免弹",
			"连续命中同一目标 5 发后进入谐振流：后续命中不消耗弹匣且射速逐发飙升至 1.45×。",
			""
		),
		HammerSpec.new(
			"rifle_dash_recharge",
			"rifle",
			"H4",
			"冲刺快充",
			"闪避续匣",
			"每次冲刺自动回复 40% 弹匣，且冲刺后 1.2s 内前 6 发零散布并附带轻微追踪修正。",
			""
		),
		HammerSpec.new(
			"rifle_crystal_grenade",
			"rifle",
			"H5",
			"碎晶榴弹",
			"八发晶爆",
			"每射出第 8 发自动附带 1 枚微型晶簇爆炸弹（3.5m 范围爆炸与强硬直），强化清群。",
			""
		),
		HammerSpec.new(
			"rifle_shatter_overpen",
			"rifle",
			"H6",
			"裂片过穿",
			"穿敌扇裂",
			"ADS 开镜子弹击穿首个目标后，在目标身后扇形迸射 3 枚 45% 伤害碎晶弹片打击后排。",
			""
		),
		# --- shotgun (6 mods, H1 <-> H2) ---
		HammerSpec.new(
			"shotgun_rail_slug",
			"shotgun",
			"H1",
			"磁轨独头",
			"穿甲独头",
			"8 枚弹片合一为 1 枚超重穿甲独头弹（1.35× 总伤、射程翻倍、穿透 2 敌并强击退）。",
			"shotgun_wide_fan"
		),
		HammerSpec.new(
			"shotgun_wide_fan",
			"shotgun",
			"H2",
			"扇幕广域",
			"十四横扫",
			"弹片数增至 14 枚并改写为横向 16° × 纵向 2° 水平一字宽幕，一枪横扫整排触发群体赐福。",
			"shotgun_rail_slug"
		),
		HammerSpec.new(
			"shotgun_double_barrel",
			"shotgun",
			"H3",
			"双膛齐鸣",
			"右键双轰",
			"右键 ADS 改为双发齐射（单次耗 2 发、16 弹片瞬间倾泻），附带后坐滑退与贴脸瞬破晶盾。",
			""
		),
		HammerSpec.new(
			"shotgun_recoil_leap",
			"shotgun",
			"H4",
			"后坐跃迁",
			"空射飞跃",
			"空中开火产生强反冲实现二段滞空与急退；空中或冲刺后 1s 内射击免耗弹药并增伤 35%。",
			""
		),
		HammerSpec.new(
			"shotgun_blade_synergy",
			"shotgun",
			"H5",
			"刀枪合流",
			"挥刃装弹",
			"意志短刃命中或弹反成功立刻装填 3 发霰弹，且下一枪附带 100% 破盾加成。",
			""
		),
		HammerSpec.new(
			"shotgun_delayed_detonate",
			"shotgun",
			"H6",
			"延时裂核",
			"嵌片引爆",
			"弹片嵌入目标 0.6s 后二次炸裂（每片 +35% 范围伤）；单目标嵌 ≥6 片或独头直击触发大爆破硬直。",
			""
		),
		# --- gatling (6 mods, H2 <-> H3) ---
		HammerSpec.new(
			"gatling_maglev_spin",
			"gatling",
			"H1",
			"磁浮零预热",
			"瞬转机动",
			"彻底移除 0.55s 预热时间（按下即满速），并将开火移速从 0.62× 解放至 0.95×。",
			""
		),
		HammerSpec.new(
			"gatling_critical_melt",
			"gatling",
			"H2",
			"临界过热喷射",
			"红温熔流",
			"热量 ≥75% 时不再过热锁死，转为持续喷出 12m 锥形穿透熔流且伤害 ×1.4。",
			"gatling_vent_blast"
		),
		HammerSpec.new(
			"gatling_vent_blast",
			"gatling",
			"H3",
			"泄压震爆",
			"右键泄炮",
			"激活右键泄压炮：瞬间清空过热槽并轰出高爆冲击弹（最高 280 伤与强击退）。",
			"gatling_critical_melt"
		),
		HammerSpec.new(
			"gatling_casing_mines",
			"gatling",
			"H4",
			"弹壳地雷阵",
			"抛壳布雷",
			"每倾泻 10 发向脚边与前方抛洒 1 枚高温晶壳地雷（触敌引爆 55 范围伤），边退边铺雷区。",
			""
		),
		HammerSpec.new(
			"gatling_twin_ap",
			"gatling",
			"H5",
			"双联穿甲",
			"双管贯甲",
			"射速调整为 0.55×（0.12s），改为双管同步射出大口径穿甲弹（2.2× 单发伤、贯穿且散布减半）。",
			""
		),
		HammerSpec.new(
			"gatling_vamp_cool",
			"gatling",
			"H6",
			"吸血散热",
			"击杀降温",
			"每次击杀敌人立刻削减 35% 过热值并向弹鼓直补 15 发子弹，清波全程不断火。",
			""
		),
		# --- laser (6 mods, H1 <-> H2) ---
		HammerSpec.new(
			"laser_tri_prism",
			"laser",
			"H1",
			"三棱链射",
			"三叉链光",
			"主光束命中目标时自动向 10m 内至多 2 名邻近敌人折射分叉光束（各 55% 伤并触发心魔特效）。",
			"laser_pulse_cannon"
		),
		HammerSpec.new(
			"laser_pulse_cannon",
			"laser",
			"H2",
			"脉冲狙击炮",
			"蓄能巨束",
			"取消持续扫射，改为长按 0.8s 充能释放瞬间贯穿全场的超宽棱镜巨束（按满档 2.2× 爆发结算）。",
			"laser_tri_prism"
		),
		HammerSpec.new(
			"laser_heat_lock",
			"laser",
			"H3",
			"极温锁档",
			"快热保档",
			"增温时间由 2.5s 压缩至 1.1s，且停火后 2.2s 内锁定当前增温档位不回落。",
			""
		),
		HammerSpec.new(
			"laser_scorch_trail",
			"laser",
			"H4",
			"灼痕光轨",
			"灼地减速",
			"光束扫过地面或墙体留存 3.0s 高温棱镜灼痕，踏入敌人持续受 45% 光束 DPS 并减速 25%。",
			""
		),
		HammerSpec.new(
			"laser_mirror_bounce",
			"laser",
			"H5",
			"镜面折返",
			"镜墙增伤",
			"光束命中实体墙体或石柱精确镜像反射 1 次，反射段伤害 +45%，可卡掩体盲区折射输出。",
			""
		),
		HammerSpec.new(
			"laser_critical_implode",
			"laser",
			"H6",
			"临界引爆",
			"照射内爆",
			"满档（≥1.8×）持续照射同一目标 0.8s 触发棱镜内爆（4m 范围 140 真伤并清空 30% 热量）。",
			""
		),
	]
	for spec in built:
		_ordered_specs.append(spec)
		_specs_by_id[spec.id] = spec
		if not _specs_by_weapon.has(spec.weapon_id):
			var bucket: Array[HammerSpec] = []
			_specs_by_weapon[spec.weapon_id] = bucket
		(_specs_by_weapon[spec.weapon_id] as Array[HammerSpec]).append(spec)


static func all() -> Array[HammerSpec]:
	_ensure_loaded()
	var copy: Array[HammerSpec] = []
	for spec in _ordered_specs:
		copy.append(spec.duplicate_spec())
	return copy


static func all_ids() -> Array[String]:
	_ensure_loaded()
	var ids: Array[String] = []
	for spec in _ordered_specs:
		ids.append(spec.id)
	return ids


static func is_valid(hammer_id: String) -> bool:
	_ensure_loaded()
	return _specs_by_id.has(hammer_id)


static func get_spec(hammer_id: String) -> HammerSpec:
	_ensure_loaded()
	if not _specs_by_id.has(hammer_id):
		return null
	return (_specs_by_id[hammer_id] as HammerSpec).duplicate_spec()


static func weapon_of(hammer_id: String) -> String:
	_ensure_loaded()
	if not _specs_by_id.has(hammer_id):
		return ""
	return (_specs_by_id[hammer_id] as HammerSpec).weapon_id


static func for_weapon(weapon_id: String) -> Array[HammerSpec]:
	_ensure_loaded()
	var copy: Array[HammerSpec] = []
	if not _specs_by_weapon.has(weapon_id):
		return copy
	for spec in (_specs_by_weapon[weapon_id] as Array[HammerSpec]):
		copy.append(spec.duplicate_spec())
	return copy


static func exclusive_partner(hammer_id: String) -> String:
	_ensure_loaded()
	if not _specs_by_id.has(hammer_id):
		return ""
	return (_specs_by_id[hammer_id] as HammerSpec).exclusive_with


static func are_mutually_exclusive(a: String, b: String) -> bool:
	_ensure_loaded()
	if a.is_empty() or b.is_empty() or a == b:
		return false
	if not _specs_by_id.has(a) or not _specs_by_id.has(b):
		return false
	var spec_a := _specs_by_id[a] as HammerSpec
	var spec_b := _specs_by_id[b] as HammerSpec
	return spec_a.exclusive_with == b or spec_b.exclusive_with == a


static func exclusive_pairs() -> Array[Array]:
	_ensure_loaded()
	var pairs: Array[Array] = []
	var seen := {}
	for spec in _ordered_specs:
		if spec.exclusive_with.is_empty():
			continue
		var key := "%s|%s" % [spec.id, spec.exclusive_with] if spec.id < spec.exclusive_with else "%s|%s" % [spec.exclusive_with, spec.id]
		if seen.has(key):
			continue
		seen[key] = true
		pairs.append([spec.id, spec.exclusive_with])
	return pairs


static func can_equip(weapon_id: String, equipped_ids: Array[String], candidate_id: String) -> bool:
	_ensure_loaded()
	if equipped_ids.size() >= MAX_HAMMERS_PER_RUN:
		return false
	if not _specs_by_id.has(candidate_id):
		return false
	var spec := _specs_by_id[candidate_id] as HammerSpec
	if spec.weapon_id != weapon_id:
		return false
	for owned in equipped_ids:
		if owned == candidate_id or are_mutually_exclusive(owned, candidate_id):
			return false
	return true


static func eligible_for_weapon(weapon_id: String, equipped_ids: Array[String]) -> Array[HammerSpec]:
	_ensure_loaded()
	var result: Array[HammerSpec] = []
	if equipped_ids.size() >= MAX_HAMMERS_PER_RUN:
		return result
	if not _specs_by_weapon.has(weapon_id):
		return result
	for spec in (_specs_by_weapon[weapon_id] as Array[HammerSpec]):
		if can_equip(weapon_id, equipped_ids, spec.id):
			result.append(spec.duplicate_spec())
	return result


static func pick_offers(
	rng: RandomNumberGenerator,
	weapon_id: String,
	equipped_ids: Array[String],
	count: int = 3
) -> Array[HammerSpec]:
	var pool := eligible_for_weapon(weapon_id, equipped_ids)
	if pool.is_empty() or count <= 0:
		return []
	if rng != null:
		for i in range(pool.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp := pool[i]
			pool[i] = pool[j]
			pool[j] = tmp
	else:
		for i in range(pool.size() - 1, 0, -1):
			var j := randi_range(0, i)
			var tmp := pool[i]
			pool[i] = pool[j]
			pool[j] = tmp
	var picked: Array[HammerSpec] = []
	for i in mini(count, pool.size()):
		picked.append(pool[i])
	return picked


static func sanitize_for_weapon(weapon_id: String, raw_ids: Array[String]) -> Array[String]:
	_ensure_loaded()
	var clean: Array[String] = []
	for hammer_id in raw_ids:
		if can_equip(weapon_id, clean, hammer_id):
			clean.append(hammer_id)
	return clean


static func is_valid_active_hammers(raw: Variant) -> bool:
	_ensure_loaded()
	if not raw is Array:
		return false
	var arr: Array = raw
	if arr.size() > MAX_HAMMERS_PER_RUN:
		return false
	var seen: Array[String] = []
	var bound_weapon := ""
	for entry in arr:
		if not entry is String:
			return false
		var hid := str(entry)
		if not is_valid(hid):
			return false
		var wid := weapon_of(hid)
		if bound_weapon.is_empty():
			bound_weapon = wid
		elif bound_weapon != wid:
			return false
		for prev in seen:
			if prev == hid or are_mutually_exclusive(prev, hid):
				return false
		seen.append(hid)
	return true
