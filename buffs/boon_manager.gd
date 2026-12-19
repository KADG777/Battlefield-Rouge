class_name BoonManager
extends Node
## Player-owned action pipeline. Zone injects persistence and seed; effects never
## discover systems through groups and never modify the global simulation clock.
signal changed
signal loadout_changed(cards: Array[BoonData])
signal replacement_requested(previous: BoonData, replacement: BoonData)
signal event_dispatched(event: StringName, context: Dictionary)
signal pulse_casted(card: BoonData, context: Dictionary)
signal pulse_landed(position: Vector3)
signal boon_upgraded(card: BoonData, from_level: int, to_level: int)
signal pride_reward_granted(card_id: String, payload: Dictionary)
signal rift_changed
signal rift_transformed(entry: Dictionary)
signal mirror_unbalanced_triggered(damage_bonus: float, slow_duration: float, buff_duration: float)
signal cross_link_fired(card_id: String, from_kind: StringName, to_kind: StringName, to_sin: int, position: Vector3)

const MIRROR_UNBALANCED_SLOW_DURATION := 0.8
const MIRROR_UNBALANCED_BUFF_DURATION := 2.0
const MIRROR_UNBALANCED_TIME_SCALE := 0.45
const MIRROR_UNBALANCED_PROJ_SCALE := 0.35
const MIRROR_UNBALANCED_GRAZE_RADIUS := 2.6
const MIRROR_UNBALANCED_SOURCE := &"mirror_unbalanced_counter"
const MIRROR_UNBALANCED_SLOW_SOURCE := &"mirror_unbalanced_slow"

const BOSS_HARD_CC_WINDOW := 12.0
const BOSS_HARD_CC_CAP := 2.0
const BOSS_HARD_CC_FACTORS: Array[float] = [1.0, 0.5, 0.25, 0.0]
const BOSS_MIN_TIME_SCALE := 0.45
const BOSS_MIN_ATTACK_SCALE := 0.50
const BOSS_MAX_WINDUP_SCALE := 1.65

const BASE_PULSE_DAMAGE := 32.0
const BASE_PULSE_RADIUS := 4.5
const BASE_PULSE_COOLDOWN := 7.5
const BASE_PULSE_KNOCKBACK_FORCE := 5.2
const BASE_PULSE_STAGGER := 0.30

## 皇冠联律：跨武器触发的联律基准伤害（触发源没有直接伤害时使用）。
const CROSS_BASE_DAMAGE := 20.0
const CROSS_MAX_CHANCE := 0.90
## 联律专属表现的爆闪尺寸与时长（比普通赐福触发更大、更久，配合目标心魔色）。
const CROSS_FX_RADIUS := 1.05
const CROSS_FX_DURATION := 0.42

## 异相破绽：敌人身上叠加的不同异常种类越多，受到的伤害与暴击率越高。
## 至少 2 种起效（1 种不算叠加），最多计 4 种；达到 3 种触发一次「崩解」。
const DEBUFF_KIND_CAP := 4
const DEBUFF_DAMAGE_PER_KIND := 0.08
const DEBUFF_CRIT_PER_KIND := 0.03
const DEBUFF_BREAKDOWN_KINDS := 3
const DEBUFF_BREAKDOWN_COOLDOWN := 6.0
const DEBUFF_BREAKDOWN_BASE := 18.0
const DEBUFF_BREAKDOWN_PER_KIND := 6.0
const DEBUFF_BREAKDOWN_VULNERABLE := 0.15
const DEBUFF_BREAKDOWN_VULNERABLE_TIME := 3.0
const DEBUFF_SCAN_INTERVAL := 0.15
const DEBUFF_BREAKDOWN_COLOR := Color(0.93, 0.82, 0.48)

## Diminishing Pom bonus increments per level step (Lv1=1.00 -> Lv2=1.40 -> Lv3=1.65 -> Lv4=1.80 -> Lv5=1.90 -> Lv6=1.98).
const POM_STEP_BONUS: Array[float] = [0.40, 0.25, 0.15, 0.10, 0.08]
const POM_MAX_LEVEL := 99

const RARITY_MULTIPLIERS := {
	BoonData.Rarity.COMMON: 1.00,
	BoonData.Rarity.RARE: 1.25,
	BoonData.Rarity.EPIC: 1.55,
	BoonData.Rarity.LEGENDARY: 1.90,
	BoonData.Rarity.DUAL: 1.40,
}

## Positive-only Stats modifier whitelist eligible for Pom scaling.
## Never includes cooldowns, damage_taken, invulnerability, or enum/flag stats (clock_theme, skill_unlocked).
const SAFE_STAT_MODIFIER_KEYS := {
	Stats.DAMAGE: {"label": "射击伤害", "unit": ""},
	Stats.PRIMARY_DAMAGE: {"label": "主武器伤害", "unit": ""},
	Stats.MELEE_DAMAGE: {"label": "近战伤害", "unit": ""},
	Stats.FIRE_RATE: {"label": "射击速率", "unit": ""},
	Stats.PRIMARY_FIRE_RATE: {"label": "主武器射速", "unit": ""},
	Stats.RELOAD_SPEED: {"label": "换弹速度", "unit": ""},
	Stats.MAGAZINE_SIZE: {"label": "弹匣容量", "unit": ""},
	Stats.MELEE_SPEED: {"label": "挥刃速度", "unit": ""},
	Stats.MELEE_RANGE: {"label": "挥刃距离", "unit": ""},
	Stats.MELEE_ARC: {"label": "横扫弧度", "unit": ""},
	Stats.MAX_HEALTH: {"label": "最大生命", "unit": ""},
	Stats.MAX_SHIELD: {"label": "护盾上限", "unit": ""},
	Stats.SHIELD_REGEN_RATE: {"label": "护盾回复", "unit": ""},
	Stats.MOVE_SPEED: {"label": "移动速度", "unit": ""},
	Stats.ARMOR: {"label": "护甲值", "unit": ""},
	Stats.DASH_RECHARGE: {"label": "冲刺充能", "unit": ""},
	Stats.CRIT_CHANCE: {"label": "暴击率", "unit": "%"},
	Stats.CRIT_MULTIPLIER: {"label": "暴击倍率", "unit": ""},
	Stats.PROJECTILE_SPEED: {"label": "弹道速度", "unit": ""},
	Stats.CLOCK_PROGRESS: {"label": "敲钟进度", "unit": ""},
	Stats.CLOCK_WINDOW: {"label": "完美窗口", "unit": ""},
	Stats.SHIELD_DURATION: {"label": "护盾持续", "unit": "s"},
	Stats.SHIELD_CAPACITY: {"label": "护盾容量", "unit": ""},
	Stats.SHIELD_PULSE_DAMAGE: {"label": "护盾脉冲伤害", "unit": ""},
	Stats.SHIELD_REFLECT_MULTIPLIER: {"label": "护盾反弹倍率", "unit": ""},
	Stats.RELOAD_BLAST_DAMAGE: {"label": "换弹爆破伤害", "unit": ""},
	Stats.PARRY_CAPACITY: {"label": "弹反容量", "unit": ""},
}

## Defense-in-depth blacklist: never scaled even if explicitly listed in pom_keys.
const POM_FORBIDDEN_KEYS := {
	"cooldown": true,
	"shield_cooldown": true,
	"kill_cooldown_refund": true,
	"interval": true,
	"stand_duration": true,
	"settle_duration": true,
	"latency_duration": true,
	"kill_window": true,
	"invuln_duration": true,
	"invulnerable_duration": true,
	"iframe_duration": true,
	"damage_taken": true,
	"health_threshold": true,
	"minimum_targets": true,
	"kill_count": true,
	"freeze_duration": true,
	"root_duration": true,
	"sleep_duration": true,
	"duration": true,
	"time_scale": true,
	"move_scale": true,
	"ads_move_scale": true,
	"attack_scale": true,
	"attack_speed": true,
	"world_scale": true,
	"projectile_scale": true,
	"wet_move_scale": true,
	"boss_min_time_scale": true,
	"boss_min_attack_scale": true,
	"boss_max_windup_scale": true,
	"clock_theme": true,
	"skill_unlocked": true,
	"pool_cap": true,
	"splash_chain_depth": true,
	"pulse_cooldown_scale": true,
	"pulse_cooldown_reduction": true,
	"flow_duration": true,
	"rally_window": true,
	"recoil_reduction": true,
	"extra_dash_charges": true,
	"dash_charges": true,
}

## Safe BoonData.parameters scaling specs:
## mode: "flat" (base * mult), "mul" (1 + (base - 1) * mult), "int_flat" (round(base * mult)).
const SAFE_PARAM_SCALING := {
	"damage": {"mode": &"flat", "label": "技能伤害", "format": &"num"},
	"burst_damage": {"mode": &"flat", "label": "引爆伤害", "format": &"num"},
	"detonation_damage": {"mode": &"flat", "label": "弱点引爆伤害", "format": &"num"},
	"crystal_damage": {"mode": &"flat", "label": "晶刺伤害", "format": &"num"},
	"lava_damage": {"mode": &"flat", "label": "熔岩伤害", "format": &"num"},
	"pool_damage": {"mode": &"flat", "label": "深潭聚爆伤害", "format": &"num"},
	"cascade_damage": {"mode": &"flat", "label": "震荡余波伤害", "format": &"num"},
	"pressure_bonus": {"mode": &"flat", "label": "额外蓄压", "format": &"num"},
	"tear_damage": {"mode": &"flat", "label": "泪晶爆裂伤害", "format": &"num"},
	"splash_damage": {"mode": &"flat", "label": "溅射伤害", "format": &"num"},
	"slam_damage": {"mode": &"flat", "label": "撞墙伤害", "format": &"num"},
	"blast_damage": {"mode": &"flat", "label": "冲击爆破伤害", "format": &"num"},
	"repeat_pressure": {"mode": &"flat", "label": "连击蓄压", "format": &"num"},
	"shield": {"mode": &"flat", "label": "护盾值", "format": &"num"},
	"shield_cap": {"mode": &"flat", "label": "护盾上限", "format": &"num"},
	"shield_regen": {"mode": &"flat", "label": "护盾回复/秒", "format": &"num"},
	"splash_heal": {"mode": &"flat", "label": "溅射治疗", "format": &"num"},
	"splash_heal_extra": {"mode": &"flat", "label": "额外治疗", "format": &"num"},
	"radius": {"mode": &"flat", "label": "影响范围", "format": &"meters"},
	"burst_radius": {"mode": &"flat", "label": "引爆半径", "format": &"meters"},
	"field_radius": {"mode": &"flat", "label": "领域半径", "format": &"meters"},
	"aura_radius": {"mode": &"flat", "label": "光环半径", "format": &"meters"},
	"blast_radius": {"mode": &"flat", "label": "爆炸半径", "format": &"meters"},
	"splash_radius": {"mode": &"flat", "label": "溅射半径", "format": &"meters"},
	"pool_radius": {"mode": &"flat", "label": "水洼半径", "format": &"meters"},
	"panic_radius": {"mode": &"flat", "label": "惊恐扩散半径", "format": &"meters"},
	"lava_radius": {"mode": &"flat", "label": "熔岩半径", "format": &"meters"},
	"retaliation_radius": {"mode": &"flat", "label": "反击半径", "format": &"meters"},
	"tear_radius": {"mode": &"flat", "label": "泪晶爆炸半径", "format": &"meters"},
	"splash_chain_radius": {"mode": &"flat", "label": "连锁溅射半径", "format": &"meters"},
	"range": {"mode": &"flat", "label": "作用距离", "format": &"meters"},
	"aggro_radius": {"mode": &"flat", "label": "嘲讽范围", "format": &"meters"},
	"graze_radius": {"mode": &"flat", "label": "擦边判定", "format": &"meters"},
	"splash_ratio": {"mode": &"flat", "label": "溅射倍率", "format": &"pct"},
	"splash_bonus": {"mode": &"flat", "label": "溅射增伤", "format": &"pct"},
	"splash_bonus_per_tear": {"mode": &"flat", "label": "单泪晶增伤", "format": &"pct"},
	"splash_bonus_cap": {"mode": &"flat", "label": "增伤层数上限", "format": &"num"},
	"max_bonus": {"mode": &"flat", "label": "最大增伤", "format": &"pct", "cap": 0.95},
	"stack_bonus": {"mode": &"flat", "label": "每层增益", "format": &"pct"},
	"crit_chance": {"mode": &"flat", "label": "暴击率", "format": &"pct", "cap": 0.90},
	"critical_add": {"mode": &"flat", "label": "额外暴击率", "format": &"pct", "cap": 0.85},
	"weakpoint_crit_bonus": {"mode": &"flat", "label": "弱点暴击加成", "format": &"pct", "cap": 0.90},
	"chance": {"mode": &"flat", "label": "触发概率", "format": &"pct", "cap": 0.85},
	"evade_chance": {"mode": &"flat", "label": "闪避概率", "format": &"pct", "cap": 0.70},
	"evade_distance": {"mode": &"flat", "label": "闪避位移", "format": &"meters"},
	"splash_reduction": {"mode": &"flat", "label": "每层减伤", "format": &"pct", "cap": 0.12},
	"splash_on_pickup": {"mode": &"int_flat", "label": "拾取充能层数", "format": &"int"},
	"splash_layers": {"mode": &"int_flat", "label": "附加侵蚀层数", "format": &"int"},
	"erosion_stacks": {"mode": &"int_flat", "label": "侵蚀层数", "format": &"int"},
	"ember_count": {"mode": &"int_flat", "label": "余烬弹片数", "format": &"int"},
	"field_duration": {"mode": &"flat", "label": "领域持续", "format": &"sec"},
	"aura_duration": {"mode": &"flat", "label": "光环持续", "format": &"sec"},
	"decoy_duration": {"mode": &"flat", "label": "诱饵持续", "format": &"sec"},
	"pool_duration": {"mode": &"flat", "label": "水洼持续", "format": &"sec"},
	"pool_seconds": {"mode": &"flat", "label": "泉池持续", "format": &"sec"},
	"mark_duration": {"mode": &"flat", "label": "标记持续", "format": &"sec"},
	"panic_duration": {"mode": &"flat", "label": "惊恐持续", "format": &"sec"},
	"wet_duration": {"mode": &"flat", "label": "浸湿持续", "format": &"sec"},
	"knock_strength": {"mode": &"flat", "label": "击退力度", "format": &"num"},
	"launch_strength": {"mode": &"flat", "label": "冲击力度", "format": &"num"},
	"pull_speed": {"mode": &"flat", "label": "牵引速度", "format": &"num"},
	"detonation_multiplier": {"mode": &"mul", "label": "引爆倍率", "format": &"mul_x"},
	"next_attack_multiplier": {"mode": &"mul", "label": "下次攻击倍率", "format": &"mul_x"},
	"pressure_multiplier": {"mode": &"mul", "label": "蓄压倍率", "format": &"mul_x"},
	"radius_multiplier": {"mode": &"mul", "label": "范围倍率", "format": &"mul_x"},
	"shield_multiplier": {"mode": &"mul", "label": "破盾倍率", "format": &"mul_x"},
	"move_multiplier": {"mode": &"mul", "label": "移速加成", "format": &"mul_pct"},
	"recharge_multiplier": {"mode": &"mul", "label": "充能加成", "format": &"mul_pct"},
	"reload_speed": {"mode": &"mul", "label": "换弹速度", "format": &"mul_pct"},
	"dash_recharge": {"mode": &"mul", "label": "冲刺充能", "format": &"mul_pct"},
	"critical_multiplier": {"mode": &"mul", "label": "暴击倍率", "format": &"mul_x", "cap": 3.5},
	"area_multiplier": {"mode": &"mul", "label": "弱点面积", "format": &"mul_x"},
	"retaliation_multiplier": {"mode": &"mul", "label": "反击倍率", "format": &"mul_x"},
	"splash_radius_scale": {"mode": &"mul", "label": "溅射范围倍率", "format": &"mul_x"},
	"flaw_area": {"mode": &"mul", "label": "弱点放大倍率", "format": &"mul_x"},
	"slam_multiplier": {"mode": &"mul", "label": "撞墙倍率", "format": &"mul_x"},
	"damage_multiplier": {"mode": &"mul", "label": "伤害倍率", "format": &"mul_x"},
	"shield_break_multiplier": {"mode": &"mul", "label": "破盾真伤倍率", "format": &"mul_x"},
	"speed_to_damage_ratio": {"mode": &"flat", "label": "移速转全伤", "format": &"pct"},
	"kill_speed_bonus": {"mode": &"flat", "label": "击杀移速", "format": &"pct"},
	"ammo_refill_ratio": {"mode": &"flat", "label": "弹匣回复", "format": &"pct", "cap": 1.0},
	"flawless_dust": {"mode": &"int_flat", "label": "无伤思绪尘", "format": &"int"},
	"flawless_max_health": {"mode": &"int_flat", "label": "无伤生命上限", "format": &"int"},
	"room_enter_dust": {"mode": &"int_flat", "label": "进房思绪尘", "format": &"int"},
	"rally_ratio": {"mode": &"flat", "label": "夺回损血比例", "format": &"pct", "cap": 0.75},
}

var player: CharacterBody3D
var stats: Stats
var health: Health
var weapon: Weapon
var blade: MeleeWeapon
var dash: PlayerDash
var rng := RandomNumberGenerator.new()
var slots: Array[BoonSlot] = []
var traits: Array[BoonData] = []
## Runtime Pom upgrade levels (boon_id -> int >= 1). BoonData Resources remain immutable.
var boon_levels: Dictionary = {}
var boon_rarities: Dictionary = {}
var shield_amount := 0.0
var shield_peak := 0.0
var pulse_cooldown_remaining := 0.0
var pulse_cooldown_duration := 0.0
var _pending: BoonData
var _effects: Dictionary = {}
var _enemies: Dictionary = {}
var _projectiles: Dictionary = {}
var _statuses: Dictionary = {}
var _projectile_statuses: Dictionary = {}
var _modifiers: Dictionary = {}
var _freezes: Dictionary = {}
var _boss_cc: Dictionary = {}
var _shield_left := 0.0
var _feedback: Array[Node3D] = []
var _active := true
var rift: RiftManager = RiftManager.new()
var _mirror_bonuses: Dictionary = {}
var _keepsake_bonuses: Dictionary = {}
var _mirror_mended_rooms: Dictionary = {}
var _unbalanced_slow_left := 0.0
var _unbalanced_triggered_this_dash := false
var _breakdown_cooldown: Dictionary = {}
var _breakdown_scan := 0.0
var _catalog_params: Dictionary = {}

func _init() -> void:
	for index in 5:
		slots.append(BoonSlot.new(index))
	rng.seed = 0xB001
	rift.changed.connect(_on_rift_changed)
	rift.rift_transformed.connect(_on_rift_transformed)

func bind(owner_player: CharacterBody3D, owner_stats: Stats, owner_health: Health,
		owner_weapon: Weapon, owner_blade: MeleeWeapon, owner_dash: PlayerDash) -> void:
	player = owner_player
	stats = owner_stats
	health = owner_health
	weapon = owner_weapon
	blade = owner_blade
	dash = owner_dash
	# The weapon needs the manager back to read the equipped GUN core for tinting.
	weapon.boons = self
	weapon.boon_hook = dispatch
	blade.boon_hook = dispatch
	dash.boon_hook = dispatch
	dash.stats = stats
	health.before_damage.connect(_before_damage)
	health.after_damage.connect(_after_damage)
	health.blocked.connect(_on_player_damage_blocked)
	health.died.connect(_on_player_died)
	health.boon_absorber = _absorb
	if rift != null:
		rift.bind(owner_player, owner_stats, owner_health)
	Events.enemy_registered.connect(register_enemy)
	Events.projectile_registered.connect(register_projectile)
	Events.enemy_killed.connect(_enemy_killed)
	Events.clock_struck.connect(_clock_struck)

func has(id: String) -> bool:
	return get_boon(id) != null

func get_boon(id: String) -> BoonData:
	for card in all_equipped():
		if card.id == id:
			return card
	return null

func all_equipped() -> Array[BoonData]:
	var result: Array[BoonData] = []
	for slot in slots:
		if slot.data != null:
			result.append(slot.data)
	result.append_array(traits)
	return result

## 特性（强化）卡必须已经拥有同系核心卡：先选枪/刃/冲刺定下打法，再深挖该系。
## 双重卡不走这条，它们由 required_sins 自己要求两系核心同时在场。
func has_sin_core(sin: int) -> bool:
	for slot in slots:
		if slot.data != null and slot.data.core and slot.data.sin == sin:
			return true
	return false

func can_equip(card: BoonData) -> bool:
	if card == null or card.id.is_empty() or has(card.id):
		return false
	if not card.core and card.rarity != BoonData.Rarity.DUAL and BoonData.is_core_sin(card.sin) and not has_sin_core(card.sin):
		return false
	for id in card.prerequisites:
		if not has(id):
			return false
	if not card.prerequisite_any.is_empty():
		var found := false
		for id in card.prerequisite_any:
			found = found or has(id)
		if not found:
			return false
	for sin in card.required_sins:
		var found := false
		for slot in slots:
			found = found or (slot.data != null and slot.data.sin == sin)
		if not found:
			return false
	var count := 0
	for trait_card in traits:
		if trait_card.rarity != BoonData.Rarity.DUAL and BoonData.is_core_sin(trait_card.sin) and (card.required_trait_sin < 0 or trait_card.sin == card.required_trait_sin):
			count += 1
	return count >= card.required_trait_count

func request_equip(card: BoonData) -> bool:
	if not can_equip(card):
		return false
	if card.core and slots[card.slot].data != null:
		_pending = card
		replacement_requested.emit(slots[card.slot].data, card)
		return false
	return equip(card)

func confirm_replace(accept: bool) -> bool:
	var card := _pending
	_pending = null
	return equip(card) if accept and card != null else false

## Trusted restore may include traits whose original prerequisite was replaced.
func equip(card: BoonData) -> bool:
	if card == null or card.id.is_empty() or has(card.id):
		return false
	if card.core:
		var previous := slots[card.slot].data
		if previous != null:
			if card.slot == BoonData.Slot.PULSE:
				_reset_pulse_state(previous)
			boon_levels.erase(previous.id)
			boon_rarities.erase(previous.id)
			stats.remove_modifier(StringName("boon:" + previous.id))
		slots[card.slot].data = card
		if card.slot == BoonData.Slot.PULSE:
			pulse_cooldown_remaining = 0.0
			pulse_cooldown_duration = 0.0
	else:
		traits.append(card)
	boon_levels[card.id] = 1
	boon_rarities[card.id] = int(card.rarity)
	stats.set_modifier(StringName("boon:" + card.id), scaled_stat_modifiers(card, 1))
	_sync_effects()
	dispatch(&"boon_equipped", {"card": card, "card_id": card.id})
	_changed()
	return true

func remove(id: String) -> bool:
	var card := get_boon(id)
	if card == null:
		return false
	if card.core:
		if card.slot == BoonData.Slot.PULSE:
			_reset_pulse_state(card)
		slots[card.slot].data = null
	else:
		traits.erase(card)
	boon_levels.erase(card.id)
	boon_rarities.erase(card.id)
	stats.remove_modifier(StringName("boon:" + card.id))
	_sync_effects()
	dispatch(&"boon_removed", {"card": card, "card_id": card.id})
	_changed()
	return true


func rarity_multiplier(card: BoonData) -> float:
	if card == null or card.sin == BoonData.Sin.PRIDE:
		return 1.0
	return float(RARITY_MULTIPLIERS.get(int(card.rarity), 1.0))


func effective_scale_multiplier(card: BoonData, level: int = 1) -> float:
	return snappedf(1.0 + (rarity_multiplier(card) - 1.0) + (pom_multiplier(level) - 1.0), 0.0001)


func pom_multiplier(level: int) -> float:
	if level <= 1:
		return 1.0
	var total := 1.0
	var steps := level - 1
	var last_idx := POM_STEP_BONUS.size() - 1
	for step_idx in steps:
		total += POM_STEP_BONUS[mini(step_idx, last_idx)]
	return snappedf(total, 0.0001)


func get_boon_level(boon_id: String) -> int:
	if boon_id.is_empty() or not has(boon_id):
		return 0
	return clampi(int(boon_levels.get(boon_id, 1)), 1, POM_MAX_LEVEL)


func is_boon_upgradeable(card: BoonData) -> bool:
	if card == null or card.id.is_empty() or not has(card.id):
		return false
	if get_boon_level(card.id) >= POM_MAX_LEVEL:
		return false
	return not _scalable_diffs(card, 1, 2).is_empty()


func upgradeable_boons() -> Array[BoonData]:
	var result: Array[BoonData] = []
	for card in all_equipped():
		if is_boon_upgradeable(card):
			result.append(card)
	return result


func upgrade_boon(boon_id: String, delta: int = 1) -> int:
	var card := get_boon(boon_id)
	if card == null:
		return 0
	var from_lv := get_boon_level(boon_id)
	if delta <= 0 or not is_boon_upgradeable(card):
		return from_lv
	var to_lv := clampi(from_lv + delta, 1, POM_MAX_LEVEL)
	if to_lv == from_lv:
		return from_lv
	boon_levels[boon_id] = to_lv
	stats.set_modifier(StringName("boon:" + card.id), scaled_stat_modifiers(card, to_lv))
	dispatch(&"boon_upgraded", {
		"card": card,
		"card_id": card.id,
		"from_level": from_lv,
		"to_level": to_lv,
	})
	boon_upgraded.emit(card, from_lv, to_lv)
	_changed()
	return to_lv


func preview_upgrade(boon_id: String, delta: int = 1) -> Dictionary:
	var card := get_boon(boon_id)
	if card == null:
		return {
			"boon_id": boon_id,
			"from_lv": 0,
			"to_lv": 0,
			"from_multiplier": 1.0,
			"to_multiplier": 1.0,
			"diffs": [],
		}
	var from_lv := get_boon_level(boon_id)
	var to_lv := clampi(from_lv + maxi(delta, 1), 1, POM_MAX_LEVEL)
	return {
		"boon_id": boon_id,
		"from_lv": from_lv,
		"to_lv": to_lv,
		"from_multiplier": effective_scale_multiplier(card, from_lv),
		"to_multiplier": effective_scale_multiplier(card, to_lv),
		"diffs": _scalable_diffs(card, from_lv, to_lv),
	}


func export_levels() -> Dictionary:
	var out: Dictionary = {}
	for card in all_equipped():
		out[card.id] = get_boon_level(card.id)
	return out


func export_rarities() -> Dictionary:
	var out: Dictionary = {}
	for card in all_equipped():
		if card.sin == BoonData.Sin.PRIDE or card.rarity != BoonData.Rarity.COMMON:
			out[card.id] = int(card.rarity)
	return out


func scaled_parameter(boon_id: String, key: String, fallback: float) -> float:
	var card := get_boon(boon_id)
	if card == null:
		return fallback
	var base_val := float(card.parameters.get(key, fallback))
	var val := base_val
	if card.parameters.has(key):
		var level := get_boon_level(boon_id)
		val = _scale_param_value(card, key, base_val, level)
	if card.slot == BoonData.Slot.PULSE and rift != null:
		if key == "damage" or key == "burst_damage":
			val *= rift.pulse_damage_multiplier()
		elif key == "blast_radius" or key == "field_radius" or key == "burst_radius" or key == "range" or key == "homing_range":
			val *= rift.pulse_radius_multiplier()
	return val


func scaled_stat_modifiers(card: BoonData, level: int = -1) -> Dictionary:
	if card == null or card.stat_modifiers.is_empty():
		return {}
	var lv := level if level >= 1 else maxi(1, get_boon_level(card.id))
	var mult := effective_scale_multiplier(card, lv)
	var out: Dictionary = {}
	for raw_key in card.stat_modifiers:
		var stat_key := StringName(raw_key)
		var entry: Variant = card.stat_modifiers[raw_key]
		if not entry is Dictionary:
			continue
		var scaled_entry: Dictionary = (entry as Dictionary).duplicate(true)
		if SAFE_STAT_MODIFIER_KEYS.has(stat_key) and not POM_FORBIDDEN_KEYS.has(String(stat_key)):
			if scaled_entry.has("add"):
				var base_add := float(scaled_entry["add"])
				if base_add > 0.0:
					scaled_entry["add"] = snappedf(base_add * mult, 0.0001)
			if scaled_entry.has("mul"):
				var base_mul := float(scaled_entry["mul"])
				if base_mul > 1.0:
					scaled_entry["mul"] = snappedf(1.0 + (base_mul - 1.0) * mult, 0.0001)
		out[stat_key] = scaled_entry
	return out


func _param_scaling_spec(card: BoonData, key: String) -> Dictionary:
	if POM_FORBIDDEN_KEYS.has(key) or not SAFE_PARAM_SCALING.has(key):
		return {}
	if not card.pom_keys.is_empty() and not card.pom_keys.has(key):
		return {}
	return SAFE_PARAM_SCALING[key]


func _scale_param_value(card: BoonData, key: String, base_val: float, level: int) -> float:
	var mult := effective_scale_multiplier(card, level)
	if is_equal_approx(mult, 1.0):
		return base_val
	var spec := _param_scaling_spec(card, key)
	if spec.is_empty():
		return base_val
	var mode: StringName = spec.get("mode", &"flat")
	var result := base_val
	match mode:
		&"flat":
			if base_val <= 0.0:
				return base_val
			result = base_val * mult
		&"int_flat":
			if base_val <= 0.0:
				return base_val
			result = roundf(base_val * mult)
		&"mul":
			if base_val <= 1.0:
				return base_val
			result = 1.0 + (base_val - 1.0) * mult
		_:
			return base_val
	if spec.has("cap"):
		result = minf(result, maxf(float(spec["cap"]), base_val))
	return snappedf(result, 0.0001)


func _scalable_diffs(card: BoonData, from_lv: int, to_lv: int) -> Array[Dictionary]:
	var diffs: Array[Dictionary] = []
	if card == null or to_lv <= from_lv:
		return diffs
	var from_stats := scaled_stat_modifiers(card, from_lv)
	var to_stats := scaled_stat_modifiers(card, to_lv)
	for raw_key in card.stat_modifiers:
		var stat_key := StringName(raw_key)
		if not SAFE_STAT_MODIFIER_KEYS.has(stat_key) or POM_FORBIDDEN_KEYS.has(String(stat_key)):
			continue
		var from_entry: Dictionary = from_stats.get(stat_key, {})
		var to_entry: Dictionary = to_stats.get(stat_key, {})
		var meta: Dictionary = SAFE_STAT_MODIFIER_KEYS[stat_key]
		var label_text: String = String(meta.get("label", String(stat_key)))
		var unit: String = String(meta.get("unit", ""))
		if from_entry.has("add") and to_entry.has("add"):
			var f_val := float(from_entry["add"])
			var t_val := float(to_entry["add"])
			if not is_equal_approx(f_val, t_val):
				var fmt := &"pct" if unit == "%" else (&"sec" if unit == "s" else &"num")
				diffs.append({
					"key": String(stat_key),
					"source": "stat_add",
					"label": label_text,
					"from": f_val,
					"to": t_val,
					"from_text": "+" + _format_pom_value(f_val, fmt),
					"to_text": "+" + _format_pom_value(t_val, fmt),
					"unit": unit,
				})
		if from_entry.has("mul") and to_entry.has("mul"):
			var f_mul := float(from_entry["mul"])
			var t_mul := float(to_entry["mul"])
			if not is_equal_approx(f_mul, t_mul):
				diffs.append({
					"key": String(stat_key),
					"source": "stat_mul",
					"label": label_text,
					"from": f_mul,
					"to": t_mul,
					"from_text": _format_pom_value(f_mul, &"mul_pct"),
					"to_text": _format_pom_value(t_mul, &"mul_pct"),
					"unit": "%",
				})
	for raw_key in card.parameters:
		var key := String(raw_key)
		var spec := _param_scaling_spec(card, key)
		if spec.is_empty():
			continue
		var raw_val: Variant = card.parameters[raw_key]
		if not (raw_val is int or raw_val is float):
			continue
		var base_val := float(raw_val)
		var f_val := _scale_param_value(card, key, base_val, from_lv)
		var t_val := _scale_param_value(card, key, base_val, to_lv)
		if is_equal_approx(f_val, t_val):
			continue
		var fmt: StringName = spec.get("format", &"num")
		diffs.append({
			"key": key,
			"source": "param",
			"label": String(spec.get("label", key)),
			"from": f_val,
			"to": t_val,
			"from_text": _format_pom_value(f_val, fmt),
			"to_text": _format_pom_value(t_val, fmt),
			"unit": _unit_for_format(fmt),
		})
	return diffs


static func _format_pom_value(val: float, fmt: StringName) -> String:
	match fmt:
		&"int":
			return "%d" % roundi(val)
		&"pct":
			return "%d%%" % roundi(val * 100.0)
		&"mul_pct":
			return "+%d%%" % roundi((val - 1.0) * 100.0)
		&"mul_x":
			return "×%.2f" % val
		&"meters":
			return "%.1fm" % val
		&"sec":
			return "%.1fs" % val
		_:
			if is_equal_approx(val, roundf(val)):
				return "%d" % roundi(val)
			return "%.1f" % val


static func _unit_for_format(fmt: StringName) -> String:
	match fmt:
		&"pct", &"mul_pct":
			return "%"
		&"meters":
			return "m"
		&"sec":
			return "s"
		&"mul_x":
			return "×"
		_:
			return ""

func pulse_card() -> BoonData:
	if slots.size() <= BoonData.Slot.PULSE:
		return null
	return slots[BoonData.Slot.PULSE].data

func has_pulse_boon() -> bool:
	return pulse_card() != null

func pulse_cooldown_max() -> float:
	var card := pulse_card()
	var base_cd := float(card.parameters.get("cooldown", 8.0)) if card != null else BASE_PULSE_COOLDOWN
	var scale := clampf(stats.get_value(Stats.PULSE_COOLDOWN_SCALE), 0.25, 2.0) if stats != null else 1.0
	return maxf(0.1, base_cd * scale)

func is_pulse_locked() -> bool:
	return rift != null and rift.is_pulse_locked()


func hides_enemy_warnings() -> bool:
	return rift != null and rift.hides_enemy_warnings()


func suppresses_mind_dust() -> bool:
	return rift != null and rift.suppresses_mind_dust()


func export_rift_state() -> Dictionary:
	return rift.export_state() if rift != null else {}


func import_rift_state(state: Dictionary, heal_max_hp_delta := false) -> void:
	if rift != null:
		rift.import_state(state, heal_max_hp_delta)


func notify_combat_room_cleared(room_key: String, room_type: String) -> Array[Dictionary]:
	if rift == null:
		return []
	return rift.on_combat_room_cleared(room_key, room_type)


func _on_rift_changed() -> void:
	rift_changed.emit()
	_changed()


func _on_rift_transformed(entry: Dictionary) -> void:
	rift_transformed.emit(entry)


func can_cast_pulse() -> bool:
	if not _active or pulse_cooldown_remaining > 0.0 or is_pulse_locked():
		return false
	if health != null and health.is_dead():
		return false
	if is_inside_tree() and get_tree().paused:
		return false
	return true

func refund_pulse_cooldown(fraction: float) -> void:
	if pulse_cooldown_remaining <= 0.0 or pulse_cooldown_duration <= 0.0:
		return
	var reduction := pulse_cooldown_duration * clampf(fraction, 0.0, 1.0)
	pulse_cooldown_remaining = maxf(0.0, pulse_cooldown_remaining - reduction)

func reduce_pulse_cooldown(seconds: float) -> void:
	if pulse_cooldown_remaining <= 0.0 or seconds <= 0.0:
		return
	pulse_cooldown_remaining = maxf(0.0, pulse_cooldown_remaining - seconds)

func notify_pulse_landed(position: Vector3) -> void:
	pulse_landed.emit(position)

func try_cast_pulse(origin := Vector3.ZERO, direction := Vector3.ZERO) -> bool:
	if not can_cast_pulse():
		return false
	var card := pulse_card()
	var cast_origin := origin
	var cast_dir := direction
	if cast_dir.length_squared() < 0.0001:
		if is_instance_valid(player) and player.has_method("view_forward"):
			cast_dir = (player.call("view_forward") as Vector3).normalized()
			if cast_origin == Vector3.ZERO and player.has_method("eye_position"):
				cast_origin = (player.call("eye_position") as Vector3) + cast_dir * 0.65
		elif is_instance_valid(player):
			cast_dir = -player.global_basis.z
			if cast_origin == Vector3.ZERO:
				cast_origin = player.global_position + Vector3.UP * 1.45 + cast_dir * 0.6
		else:
			cast_dir = Vector3.FORWARD
	else:
		cast_dir = cast_dir.normalized()
		if cast_origin == Vector3.ZERO and is_instance_valid(player):
			if player.has_method("eye_position"):
				cast_origin = (player.call("eye_position") as Vector3) + cast_dir * 0.65
			else:
				cast_origin = player.global_position + Vector3.UP * 1.45 + cast_dir * 0.6
	if card == null:
		return _cast_base_mind_pulse(origin, cast_dir)
	var base_cd := float(card.parameters.get("cooldown", 8.0))
	var ctx := {
		"kind": &"pulse",
		"card": card,
		"card_id": card.id,
		"source": player,
		"origin": cast_origin,
		"position": cast_origin,
		"direction": cast_dir.normalized(),
		"proc_depth": 0,
		"handled": false,
		"cooldown": base_cd,
	}
	dispatch(&"pulse_cast", ctx)
	if not bool(ctx.get("handled", false)):
		return false
	var raw_cd := float(ctx.get("cooldown", base_cd))
	var cd_scale := clampf(stats.get_value(Stats.PULSE_COOLDOWN_SCALE), 0.25, 2.0) if stats != null else 1.0
	pulse_cooldown_duration = maxf(0.1, raw_cd * cd_scale)
	pulse_cooldown_remaining = pulse_cooldown_duration
	pulse_casted.emit(card, ctx)
	return true


func _cast_base_mind_pulse(explicit_origin: Vector3, cast_dir: Vector3) -> bool:
	var wave_center := explicit_origin
	if wave_center == Vector3.ZERO and is_instance_valid(player):
		wave_center = player.global_position
	var los_origin := wave_center + Vector3.UP * 1.0
	var flat_forward := Vector3(cast_dir.x, 0.0, cast_dir.z)
	if flat_forward.length_squared() < 0.0001:
		flat_forward = Vector3.FORWARD
	else:
		flat_forward = flat_forward.normalized()
	var hit_count := 0
	for enemy: Node3D in enemies():
		var target_health := health_of(enemy)
		if target_health == null or target_health.is_dead() or not is_enemy(enemy):
			continue
		var offset := enemy.global_position - wave_center
		if absf(offset.y) > 3.0:
			continue
		var horiz := Vector3(offset.x, 0.0, offset.z)
		var dist := horiz.length()
		if dist > BASE_PULSE_RADIUS:
			continue
		var target_point := enemy.global_position + Vector3.UP * 1.0
		if dist > 1.1 and not line_clear(los_origin, target_point):
			continue
		var push_dir := (horiz / dist) if dist > 0.001 else flat_forward
		apply_damage(enemy, BASE_PULSE_DAMAGE, {
			"kind": &"pulse",
			"tag": &"base_mind_pulse",
			"base_pulse": true,
			"position": target_point,
			"direction": push_dir,
			"proc_depth": 0,
		})
		if not target_health.is_dead() and not bool(enemy.get("is_boss")) and enemy.has_method("apply_impact"):
			enemy.call("apply_impact", push_dir, BASE_PULSE_KNOCKBACK_FORCE, BASE_PULSE_STAGGER)
		hit_count += 1
	var vfx_parent: Node = player.get_parent() if is_instance_valid(player) and player.get_parent() != null else get_parent()
	var vfx_node := BaseMindPulseVfx.spawn(vfx_parent, wave_center, BASE_PULSE_RADIUS)
	if vfx_node != null:
		_feedback.append(vfx_node)
	var cd_scale := clampf(stats.get_value(Stats.PULSE_COOLDOWN_SCALE), 0.25, 2.0) if stats != null else 1.0
	pulse_cooldown_duration = maxf(0.1, BASE_PULSE_COOLDOWN * cd_scale)
	pulse_cooldown_remaining = pulse_cooldown_duration
	var ctx := {
		"kind": &"pulse",
		"card": null,
		"card_id": &"base_mind_pulse",
		"base_pulse": true,
		"source": player,
		"origin": wave_center,
		"position": wave_center,
		"direction": flat_forward,
		"radius": BASE_PULSE_RADIUS,
		"damage": BASE_PULSE_DAMAGE,
		"hit_count": hit_count,
		"vfx_node": vfx_node,
		"proc_depth": 0,
		"handled": true,
		"cooldown": BASE_PULSE_COOLDOWN,
	}
	pulse_casted.emit(null, ctx)
	return true

func _reset_pulse_state(previous: BoonData) -> void:
	pulse_cooldown_remaining = 0.0
	pulse_cooldown_duration = 0.0
	if previous != null:
		for effect: BoonEffect in _effects.values():
			effect.on_event(&"pulse_unequipped", {"card": previous, "card_id": previous.id})

func notify_room_entered(room_key: String = "") -> void:
	dispatch(&"room_entered", {"room_key": room_key, "source": player})


func notify_room_cleared(room_key: String = "") -> void:
	dispatch(&"room_cleared", {"room_key": room_key, "source": player})


func restore(cards: Array, levels: Dictionary = {}, rarities: Dictionary = {}) -> void:
	clear()
	_active = true
	for card in cards:
		if card is BoonData:
			var resolved := card as BoonData
			if rarities.has(resolved.id) and int(resolved.rarity) != int(rarities[resolved.id]):
				var target_r := int(rarities[resolved.id])
				if resolved.sin == BoonData.Sin.PRIDE:
					resolved = PrideEffect.with_rarity(resolved, target_r)
				else:
					resolved = BoonOffers.with_rarity(resolved, target_r)
			equip(resolved)
	var applied_level := false
	for raw_id in levels:
		var bid := String(raw_id)
		var card := get_boon(bid)
		if card == null:
			continue
		var lv := clampi(int(levels[raw_id]), 1, POM_MAX_LEVEL)
		if lv != get_boon_level(bid):
			boon_levels[bid] = lv
			stats.set_modifier(StringName("boon:" + card.id), scaled_stat_modifiers(card, lv))
			applied_level = true
	if applied_level:
		dispatch(&"boon_upgraded", {"restored": true})
		_changed()

func effect_for(script: Script) -> BoonEffect:
	return _effects.get(script) as BoonEffect

func _sync_effects() -> void:
	var wanted: Array[Script] = []
	for card in all_equipped():
		if card.script_hook != null and not wanted.has(card.script_hook):
			wanted.append(card.script_hook)
	for script in _effects.keys():
		if not wanted.has(script) and _effects.has(script):
			var effect := _effects.get(script) as BoonEffect
			_effects.erase(script)
			if effect != null:
				effect.cleanup()
	for script in wanted:
		if not _effects.has(script):
			var effect := script.new() as BoonEffect
			if effect != null:
				_effects[script] = effect
				effect.setup(self)

func _changed() -> void:
	changed.emit()
	loadout_changed.emit(all_equipped())

func set_mirror_bonuses(bonuses: Dictionary) -> void:
	_mirror_bonuses = bonuses.duplicate(true)
	if float(_mirror_bonuses.get("unbalanced_counter_bonus", 0.0)) <= 0.0:
		remove_modifier(MIRROR_UNBALANCED_SOURCE)
		_unbalanced_slow_left = 0.0

func mirror_bonuses() -> Dictionary:
	return _mirror_bonuses.duplicate(true)

func set_keepsake_bonuses(bonuses: Dictionary) -> void:
	_keepsake_bonuses = bonuses.duplicate(true)
	if is_instance_valid(stats):
		var spd := maxf(0.0, float(_keepsake_bonuses.get("flawless_speed_bonus", 0.0)))
		if spd > 0.0:
			stats.set_modifier(&"keepsake_flawless_pebble", {Stats.MOVE_SPEED: {"mul": 1.0 + spd}})
		else:
			stats.remove_modifier(&"keepsake_flawless_pebble")

func keepsake_bonuses() -> Dictionary:
	return _keepsake_bonuses.duplicate(true)

func privileged_status_multiplier() -> float:
	return 1.4 + maxf(0.0, float(_mirror_bonuses.get("privileged_status_add", 0.0)))

func mirror_renunciation_reward() -> Dictionary:
	var rank := int(_mirror_bonuses.get("renunciation_rank", 0))
	if rank <= 0:
		return {}
	return {
		"rank": rank,
		"max_health_add": int(_mirror_bonuses.get("renunciation_hp", 0)),
		"mind_dust": int(_mirror_bonuses.get("renunciation_dust", 0)),
	}

func mirror_rarity_bonuses() -> Dictionary:
	return {
		"rare_epic": maxf(0.0, float(_mirror_bonuses.get("rare_epic_rate_bonus", 0.0))),
		"dual_legendary": maxf(0.0, float(_mirror_bonuses.get("dual_legendary_rate_bonus", 0.0))),
	}

func unbalanced_slow_remaining() -> float:
	return _unbalanced_slow_left

func unbalanced_damage_remaining() -> float:
	return modifier_remaining(MIRROR_UNBALANCED_SOURCE)

## R2-B Breathing Mend: heals a fraction of missing HP once per cleared combat room.
func apply_mirror_room_clear_mend(room_key: String = "") -> float:
	if not is_instance_valid(health) or health.is_dead():
		return 0.0
	var ratio := maxf(0.0, float(_mirror_bonuses.get("breathing_mend_ratio", 0.0)))
	if ratio <= 0.0:
		return 0.0
	if not room_key.is_empty():
		if _mirror_mended_rooms.has(room_key):
			return 0.0
		_mirror_mended_rooms[room_key] = true
	var missing := maxf(0.0, health.max_health - health.health)
	if missing <= 0.0:
		return 0.0
	var healed := health.heal(missing * ratio)
	if healed > 0.0 and is_instance_valid(player):
		feedback(player.global_position + Vector3.UP * 1.1, Color("b48cf2"), 0.85)
	return healed

func _player_has_active_shield() -> bool:
	if is_instance_valid(health) and health.shield_points > 0.0:
		return true
	if shield_amount > 0.0:
		return true
	if is_instance_valid(player):
		var shield_node: Variant = player.get("shield")
		if shield_node != null and is_instance_valid(shield_node) and shield_node.has_method("is_active") and bool(shield_node.call("is_active")):
			return true
		var fragments_node: Variant = player.get("fragments")
		if fragments_node != null and is_instance_valid(fragments_node) and float(fragments_node.get("barrier")) > 0.0:
			return true
	return false

func _apply_mirror_outgoing_modifiers(context: Dictionary) -> void:
	if context.get("source") != player or context.get("mirror_outgoing_applied", false):
		return
	context["mirror_outgoing_applied"] = true
	if not _keepsake_bonuses.is_empty():
		var ks_dmg := maxf(0.0, float(_keepsake_bonuses.get("flawless_damage_bonus", 0.0)))
		if ks_dmg > 0.0:
			context.damage = float(context.get("damage", 0.0)) * (1.0 + ks_dmg)
	if _mirror_bonuses.is_empty() or not is_instance_valid(health):
		return
	var first_edge := float(_mirror_bonuses.get("first_edge_bonus", 0.0))
	if first_edge > 0.0:
		var full_hp := health.health >= health.max_health - 0.01
		if full_hp or _player_has_active_shield():
			context.damage = float(context.get("damage", 0.0)) * (1.0 + first_edge)
	var scar_per_10 := float(_mirror_bonuses.get("scar_resonance_per_10pct", 0.0))
	if scar_per_10 > 0.0 and health.max_health > 0.0:
		var missing_ratio := clampf(1.0 - health.health / health.max_health, 0.0, 1.0)
		var stacks := int(floor(missing_ratio * 10.0 + 0.0001))
		if stacks > 0:
			var total_bonus := float(stacks) * scar_per_10
			context.damage = float(context.get("damage", 0.0)) * (1.0 + total_bonus)
			context["crit_chance_add"] = float(context.get("crit_chance_add", 0.0)) + total_bonus
	var focus_weak := float(_mirror_bonuses.get("focus_weakpoint_bonus", 0.0))
	if focus_weak > 0.0 and not bool(context.get("true_damage", false)):
		if int(context.get("body_part", Hitbox.BodyPart.BODY)) == Hitbox.BodyPart.HEAD:
			context.damage = float(context.get("damage", 0.0)) * (1.0 + focus_weak)

## R4-B Unbalanced Counter: triggers 0.8s local enemy/projectile micro-slow
## (respecting BOSS_MIN_TIME_SCALE and never mutating Engine.time_scale) and
## +25%/+40%/+55% damage for 2.0s when grazing an enemy attack during a dash.
func trigger_unbalanced_counter_graze() -> bool:
	var dmg_bonus := float(_mirror_bonuses.get("unbalanced_counter_bonus", 0.0))
	if dmg_bonus <= 0.0 or _unbalanced_triggered_this_dash:
		return false
	_unbalanced_triggered_this_dash = true
	_unbalanced_slow_left = MIRROR_UNBALANCED_SLOW_DURATION
	for enemy in enemies():
		set_status(enemy, MIRROR_UNBALANCED_SLOW_SOURCE, MIRROR_UNBALANCED_SLOW_DURATION, 1.0, MIRROR_UNBALANCED_TIME_SCALE)
	for proj in projectiles():
		if proj.get("source") != player:
			set_projectile_scale(proj, MIRROR_UNBALANCED_SLOW_SOURCE, MIRROR_UNBALANCED_PROJ_SCALE, MIRROR_UNBALANCED_SLOW_DURATION)
	set_modifier(MIRROR_UNBALANCED_SOURCE, {Stats.DAMAGE: {"mul": 1.0 + dmg_bonus}}, MIRROR_UNBALANCED_BUFF_DURATION)
	if is_instance_valid(player):
		feedback(player.global_position + Vector3.UP * 1.0, Color("c49bff"), 1.05)
	mirror_unbalanced_triggered.emit(dmg_bonus, MIRROR_UNBALANCED_SLOW_DURATION, MIRROR_UNBALANCED_BUFF_DURATION)
	return true

func _on_player_damage_blocked(_amount: float, source: Node) -> void:
	if not _active or source == null or source == player:
		return
	if is_instance_valid(health) and health.dash_invulnerable:
		trigger_unbalanced_counter_graze()

func _check_unbalanced_dash_graze() -> void:
	if _unbalanced_triggered_this_dash or float(_mirror_bonuses.get("unbalanced_counter_bonus", 0.0)) <= 0.0:
		return
	if not is_instance_valid(player) or not is_instance_valid(dash) or not dash.is_dashing():
		return
	var center := player.global_position + Vector3.UP * 1.0
	var radius_sq := MIRROR_UNBALANCED_GRAZE_RADIUS * MIRROR_UNBALANCED_GRAZE_RADIUS
	for proj in projectiles():
		if proj.get("source") == player:
			continue
		if proj.global_position.distance_squared_to(center) <= radius_sq:
			trigger_unbalanced_counter_graze()
			return

func dispatch(event: StringName, context: Dictionary) -> void:
	if not _active:
		return
	if event == &"dash_started":
		_unbalanced_triggered_this_dash = false
		_check_unbalanced_dash_graze()
	if event == &"hit_before":
		_scale_outgoing_damage(context)
		_apply_mirror_outgoing_modifiers(context)
		if rift != null and context.get("source") == player and not context.get("rift_post_dash_applied", false):
			var dash_mul := rift.post_dash_damage_multiplier()
			if dash_mul > 1.0:
				context.damage = float(context.get("damage", 0.0)) * dash_mul
				context["rift_post_dash_applied"] = true
	if event == &"parry":
		_scale_player_projectile(context.get("projectile"))
	for effect: BoonEffect in _effects.values():
		effect.on_event(event, context)
	if rift != null:
		rift.on_event(event, context)
	if event == &"hit_before" and not context.get("critical", false) and not context.get("rift_crit_checked", false):
		context["rift_crit_checked"] = true
		var depth := int(context.get("proc_depth", 0))
		var chance := 0.0
		if depth == 0:
			chance = stats.get_value(Stats.CRIT_CHANCE) + float(context.get("crit_chance_add", 0.0))
			if context.get("source") == player:
				chance += debuff_crit_bonus(context.get("target") as Node)
		elif context.get("source") == player and rift != null:
			chance = rift.aftershock_crit_bonus()
		if chance > 0.0 and rng.randf() < chance:
			context.critical = true
			context.critical_multiplier = stats.get_value(Stats.CRIT_MULTIPLIER)
			context.damage *= context.critical_multiplier * float(context.get("critical_damage_scale", 1.0))
	event_dispatched.emit(event, context)

func _before_damage(context: Dictionary) -> void:
	if not context.get("skip_damage_multiplier", false) and not context.get("true_damage", false) and not context.get("unbuffered", false):
		context.damage *= stats.get_value(Stats.DAMAGE_TAKEN)
	dispatch(&"damage_before", context)

func _after_damage(context: Dictionary) -> void:
	dispatch(&"damage_after", context)

func _on_player_died(_source: Node) -> void:
	_active = false
	clear()

func _clock_struck(position: Vector3) -> void:
	dispatch(&"clock_struck", {"source": player, "position": position})

func register_enemy(enemy: Node3D) -> void:
	if not is_instance_valid(enemy) or _enemies.has(enemy.get_instance_id()):
		return
	_enemies[enemy.get_instance_id()] = weakref(enemy)
	var target_health := health_of(enemy)
	if target_health != null:
		target_health.before_damage.connect(_enemy_before_damage)
		target_health.after_damage.connect(_enemy_damage)
	for source in _freezes:
		set_status(enemy, source, _freezes[source], 1.0, 0.0)
	dispatch(&"enemy_registered", {"enemy": enemy, "target": enemy, "health": target_health})

func register_projectile(projectile: Node3D) -> void:
	if not is_instance_valid(projectile) or _projectiles.has(projectile.get_instance_id()):
		return
	_projectiles[projectile.get_instance_id()] = weakref(projectile)
	_scale_player_projectile(projectile)
	if is_enemy(projectile.get("source")):
		for source in _freezes:
			set_projectile_scale(projectile, source, 0.0, _freezes[source])
	dispatch(&"projectile_registered", {"projectile": projectile})
	if is_enemy(projectile.get("source")):
		dispatch(&"enemy_shot", {"enemy": projectile.get("source"), "projectile": projectile})

func _scale_player_projectile(projectile: Node) -> void:
	if not is_instance_valid(projectile) or projectile.get("source") != player:
		return
	if "boon_hook" in projectile and not projectile.boon_hook.is_valid():
		projectile.boon_hook = dispatch
	if "speed" in projectile and not projectile.has_meta(&"boon_speed_applied"):
		projectile.speed *= stats.get_value(Stats.PROJECTILE_SPEED)
		projectile.set_meta(&"boon_speed_applied", true)

func _enemy_before_damage(context: Dictionary) -> void:
	# Direct Health callers (reload shockwaves, environmental abilities) still
	# participate, while a context already passed through hit_before cannot double.
	_scale_outgoing_damage(context)
	_apply_mirror_outgoing_modifiers(context)
	if context.get("source") == player and not bool(context.get("skip_debuff_bonus", false)):
		var victim := context.get("target") as Node
		if victim == null and context.get("health") is Node:
			victim = (context.get("health") as Node).get_parent()
		var flags := enemy_debuff_flags(victim)
		var kinds := 0
		for key in flags.keys():
			if bool(flags[key]):
				kinds += 1
		if kinds >= 2:
			var covered := 2 if _privileged_status_active(victim, flags) else 1
			var steps := mini(kinds, DEBUFF_KIND_CAP) - covered
			if steps > 0:
				var fragility := DEBUFF_DAMAGE_PER_KIND * float(steps)
				context.damage = float(context.get("damage", 0.0)) * (1.0 + fragility)
				context["debuff_fragility"] = kinds
				context["debuff_fragility_bonus"] = fragility
	if context.get("source") == player:
		if rift != null and not context.get("rift_post_dash_applied", false):
			var dash_mul := rift.post_dash_damage_multiplier()
			if dash_mul > 1.0:
				context.damage = float(context.get("damage", 0.0)) * dash_mul
				context["rift_post_dash_applied"] = true
		if not context.get("critical", false) and not context.get("rift_crit_checked", false):
			context["rift_crit_checked"] = true
			var depth := int(context.get("proc_depth", 0))
			var aftershock_bonus := rift.aftershock_crit_bonus() if rift != null else 0.0
			var mirror_crit_add := float(context.get("crit_chance_add", 0.0))
			var debuff_crit := debuff_crit_bonus(context.get("target") as Node)
			var chance := 0.0
			if depth == 0 and (aftershock_bonus > 0.0 or mirror_crit_add > 0.0 or debuff_crit > 0.0):
				chance = stats.get_value(Stats.CRIT_CHANCE) + mirror_crit_add + debuff_crit
			elif depth > 0 and aftershock_bonus > 0.0:
				chance = aftershock_bonus
			if chance > 0.0 and rng.randf() < chance:
				context.critical = true
				context.critical_multiplier = stats.get_value(Stats.CRIT_MULTIPLIER)
				context.damage *= context.critical_multiplier * float(context.get("critical_damage_scale", 1.0))
	dispatch(&"enemy_damage_before", context)

func _scale_outgoing_damage(context: Dictionary) -> void:
	if context.get("source") != player or context.get("damage_scaled", false):
		return
	context.damage = float(context.get("damage", 0.0)) * stats.get_value(Stats.DAMAGE)
	context.damage_scaled = true

func _enemy_damage(context: Dictionary) -> void:
	dispatch(&"enemy_damage", context)

func _enemy_killed(enemy: Node3D) -> void:
	var target_health := health_of(enemy)
	var context: Dictionary = target_health.last_damage_context.duplicate() if target_health != null else {}
	context.merge({"enemy": enemy, "target": enemy, "health": target_health}, true)
	dispatch(&"enemy_killed", context)

func _live_nodes(registry: Dictionary) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for id in registry.keys():
		var node = registry[id].get_ref()
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			registry.erase(id)
		else:
			result.append(node)
	return result

func enemies() -> Array[Node3D]:
	return _live_nodes(_enemies)

func projectiles() -> Array[Node3D]:
	return _live_nodes(_projectiles)

func health_of(node: Node) -> Health:
	if not is_instance_valid(node):
		return null
	if node is Health:
		return node
	if node is Hitbox:
		return node.health
	return node.get_node_or_null("Health") as Health

func hitbox_of(node: Node) -> Hitbox:
	if node is Hitbox:
		return node
	if not is_instance_valid(node):
		return null
	var boxes := node.find_children("*", "Hitbox", true, false)
	for box in boxes:
		if box.body_part == Hitbox.BodyPart.BODY:
			return box as Hitbox
	return boxes[0] as Hitbox if not boxes.is_empty() else null

func is_enemy(node: Node) -> bool:
	if not is_instance_valid(node) or node == player:
		return false
	var target_health := health_of(node)
	return target_health != null and target_health.team != health.team

func line_clear(from: Vector3, to: Vector3) -> bool:
	if not is_instance_valid(player) or not player.is_inside_tree():
		return false
	if from.distance_squared_to(to) < 0.00001:
		return true
	var query := PhysicsRayQueryParameters3D.create(from, to, CollisionLayers.WORLD)
	return player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func targets_in_radius(center: Vector3, radius: float, visible: bool = true) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for enemy in enemies():
		var target_health := health_of(enemy)
		if not is_enemy(enemy) or target_health.is_dead():
			continue
		var box := hitbox_of(enemy)
		var point := box.global_position if box != null else enemy.global_position + Vector3.UP
		if point.distance_to(center) <= radius and (not visible or line_clear(center, point)):
			result.append(enemy)
	return result

func apply_damage(target: Node, amount: float, context: Dictionary = {}) -> float:
	var target_health := health_of(target)
	if target_health == null or target_health.is_dead() or int(context.get("proc_depth", 1)) > 4:
		return 0.0
	var ctx := context.duplicate()
	var owner_node := target_health.get_parent()
	var box := hitbox_of(owner_node)
	ctx.merge({"kind": &"proc", "tag": &"boon", "proc_depth": 1, "source": player,
		"target": owner_node, "health": target_health, "hitbox": box, "damage": amount,
		"position": owner_node.global_position, "direction": Vector3.ZERO,
		"body_part": Hitbox.BodyPart.BODY, "critical": false, "cancelled": false}, false)
	ctx.merge({"target": owner_node, "health": target_health, "hitbox": box, "damage": amount}, true)
	dispatch(&"hit_before", ctx)
	var hp_before := target_health.health
	var dealt := 0.0
	if not ctx.cancelled:
		if box != null:
			dealt = box.apply_hit_at(maxf(ctx.damage, 0.0), ctx.source, ctx.position, ctx.direction, false, ctx)
		else:
			dealt = target_health.apply_damage(maxf(ctx.damage, 0.0), ctx.body_part, ctx.source, ctx)
	ctx.dealt = minf(dealt, hp_before)
	ctx.killed = target_health.is_dead()
	dispatch(&"hit_after", ctx)
	return dealt

func aoe(center: Vector3, radius: float, amount: float, context: Dictionary = {}) -> void:
	for target in targets_in_radius(center, radius):
		apply_damage(target, amount, context)


## ── 皇冠联律：跨心魔同型叠加 ──────────────────────────────────────────
## 某个槽位（GUN/BLADE/DASH/PULSE）当前装备的核心卡所属心魔系；未装备核心返回 -1。
func slot_core_sin(slot: int) -> int:
	if slot < 0 or slot >= slots.size():
		return -1
	var card := slots[slot].data
	if card == null or not card.core:
		return -1
	return int(card.sin)


## 某个槽位是否装备了对应心魔系的核心卡。
func slot_has_sin_core(slot: int, sin: int) -> bool:
	return slot_core_sin(slot) == sin


func cross_slot_ready(weapon_kind: StringName) -> bool:
	if weapon_kind == &"gun":
		return slots.size() > BoonData.Slot.GUN and slots[BoonData.Slot.GUN].data != null
	if weapon_kind == &"blade":
		return slots.size() > BoonData.Slot.BLADE and slots[BoonData.Slot.BLADE].data != null
	if weapon_kind == &"dash":
		return slots.size() > BoonData.Slot.DASH and slots[BoonData.Slot.DASH].data != null
	if weapon_kind == &"pulse":
		return pulse_card() != null
	return false


## 读取某张卡资源里作者写定的参数（不管是否已装备），供跨心魔借用未装备核心时使用。
func authored_parameter(boon_id: String, key: String, fallback: float) -> float:
	if not _catalog_params.has(boon_id):
		var found: Dictionary = {}
		for card in BoonCatalog.all():
			if card.id == boon_id:
				found = card.parameters.duplicate(true)
				break
		_catalog_params[boon_id] = found
	return float((_catalog_params[boon_id] as Dictionary).get(key, fallback))


## 以 weapon_kind（gun / blade）的命中语义，对目标模拟一次受控的联律命中。
## context.cross_sin 指定借用哪个心魔系的同型核心效果；该系必须有核心装备在身上。
## 这次命中带 cross_triggered 标记：不会再次触发皇冠联律，也不会扩散到各系被动特性。
func cross_hit(weapon_kind: StringName, target: Node, amount: float, context: Dictionary = {}) -> bool:
	if not _active or amount <= 0.0:
		return false
	if weapon_kind != &"gun" and weapon_kind != &"blade":
		return false
	var cross_sin := int(context.get("cross_sin", -1))
	if cross_sin < 0 or not has_sin_core(cross_sin):
		return false
	if not is_instance_valid(target):
		return false
	var target_health := health_of(target)
	if target_health == null or target_health.is_dead():
		return false
	var target_node := target as Node3D
	var hit_position: Vector3 = context.get("position", target_node.global_position + Vector3.UP if target_node != null else Vector3.ZERO)
	var hit_direction: Vector3 = context.get("direction", Vector3.ZERO)
	var ctx := {
		"kind": weapon_kind,
		"tag": &"pride_cross",
		"proc_depth": 0,
		"source": player,
		"position": hit_position,
		"direction": hit_direction,
		"damage_scaled": true,
		"cross_triggered": true,
		"cross_sin": cross_sin,
	}
	apply_damage(target, amount, ctx)
	return true


## 触发心魔系 cross_sin 的同型脉冲核心：朝 direction 释放一次脉冲，不占用 C 键冷却。
func cross_pulse_cast(origin: Vector3, direction: Vector3, context: Dictionary = {}) -> bool:
	var cross_sin := int(context.get("cross_sin", -1))
	if not _active or cross_sin < 0 or not has_sin_core(cross_sin):
		return false
	if health != null and health.is_dead():
		return false
	if is_pulse_locked():
		return false
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	if dir.length_squared() < 0.0001 and is_instance_valid(player):
		dir = (-player.global_basis.z).normalized()
	var card := pulse_card()
	var ctx := {
		"kind": &"pulse",
		"card": card,
		"card_id": card.id if card != null else &"pride_cross_pulse",
		"source": player,
		"origin": origin,
		"position": origin,
		"direction": dir,
		"proc_depth": 0,
		"handled": false,
		"cooldown": 0.0,
		"tag": &"pride_cross_pulse",
		"cross_triggered": true,
		"cross_sin": cross_sin,
	}
	dispatch(&"pulse_cast", ctx)
	return bool(ctx.get("handled", false))


## 触发心魔系 cross_sin 的同型冲刺核心——在 position 处引发一次冲刺核心效果，不消耗冲刺次数。
func cross_dash_cast(position: Vector3, direction: Vector3, context: Dictionary = {}) -> bool:
	var cross_sin := int(context.get("cross_sin", -1))
	if not _active or cross_sin < 0 or not has_sin_core(cross_sin):
		return false
	if health != null and health.is_dead():
		return false
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	dispatch(&"cross_dash", {
		"kind": &"dash",
		"tag": &"pride_cross_dash",
		"source": player,
		"position": position,
		"origin": position,
		"direction": dir,
		"dealt": 0.0,
		"proc_depth": 0,
		"cross_triggered": true,
		"cross_sin": cross_sin,
	})
	return true


## 联律成功触发时的专属表现：目标心魔色的大爆闪，并广播给 HUD 播放联律提示与提示音。
func cross_feedback(card_id: String, from_kind: StringName, to_kind: StringName, to_sin: int, point: Vector3) -> void:
	if player != null and player.get_parent() != null:
		var color: Color = BoonPalette.COLORS[clampi(to_sin, 0, BoonPalette.COLORS.size() - 1)]
		var node := BoonVfxStyle.spawn_volumetric_burst(
			player.get_parent(), point, color, CROSS_FX_RADIUS, CROSS_FX_DURATION, true, 1.0, 1.25
		)
		if node != null:
			_feedback.append(node)
	cross_link_fired.emit(card_id, from_kind, to_kind, to_sin, point)


## ── 异相破绽：不同异常种类叠加 ─────────────────────────────────────────
## 统计目标当前叠加的不同异常种类：迟滞、恐慌裂面、溶蚀、击退失衡、
## 其他控制/减速、易伤、冻结。同一种异常无论层数只计 1 种。
func enemy_debuff_flags(enemy: Node) -> Dictionary:
	if not is_instance_valid(enemy):
		return {"latency": false, "panic": false, "erosion": false, "spite": false, "control": false}
	var latency := false
	var panic := false
	var erosion := false
	var spite := false
	var control := false
	for child in enemy.get_children():
		if child is LatencyStatus:
			latency = latency or bool(child.get("active"))
		elif child is PanicFlawStatus:
			panic = panic or bool(child.call("is_active"))
		elif child is ErosionStatus:
			erosion = erosion or (bool(child.get("active")) and int(child.get("layers")) > 0)
		elif child is SpiteStatus:
			spite = spite or bool(child.call("is_active"))
		elif child is CrystalSlumberStatus:
			# 冻结归入「控制」一种异常，不单独再计一种。
			control = control or bool(child.call("is_frozen"))
	var entry: Dictionary = _statuses.get(enemy.get_instance_id(), {})
	var sources: Dictionary = entry.get("sources", {})
	for source in sources.keys():
		if source == &"sloth_latency":
			# 迟滞自带的减速已计入 latency 种类，不重复计作控制。
			latency = true
			continue
		var value: Dictionary = sources[source]
		if bool(value.get("stun", false)) or float(value.get("time", 1.0)) <= 0.05:
			control = true
		elif float(value.get("move", 1.0)) < 0.995 or float(value.get("time", 1.0)) < 0.995:
			control = true
	if not control and "boon_stunned" in enemy and bool(enemy.get("boon_stunned")):
		control = true
	if not control and enemy.has_method("effective_external_slow_scale"):
		if float(enemy.call("effective_external_slow_scale")) < 0.995:
			control = true
	return {"latency": latency, "panic": panic, "erosion": erosion, "spite": spite, "control": control}


## 统计目标当前叠加的不同异常种类：迟滞、恐慌裂面、溶蚀、击退失衡、
## 其他控制/减速、易伤、冻结。同一种异常无论层数只计 1 种。
func enemy_debuff_kinds(enemy: Node) -> int:
	var flags := enemy_debuff_flags(enemy)
	var kinds := 0
	for key in flags.keys():
		if bool(flags[key]):
			kinds += 1
	return kinds


## 双系特权（DualBoonManager privileged_status_multiplier）已覆盖的四种核心异常数。
func _core_sin_status_count(flags: Dictionary) -> int:
	var count := 0
	for key in ["latency", "panic", "erosion", "spite"]:
		if bool(flags.get(key, false)):
			count += 1
	return count


## 双系特权（1.4×）是否会在本次伤害上生效：已装备任意卡且目标带有 ≥2 种核心系异常。
## 生效时破绽不再重复给前两种异常加成，只追加第 3 种起的额外部分。
func _privileged_status_active(enemy: Node, flags: Dictionary) -> bool:
	return _core_sin_status_count(flags) >= 2 and not all_equipped().is_empty()


func debuff_crit_bonus(enemy: Node) -> float:
	var flags := enemy_debuff_flags(enemy)
	var kinds := enemy_debuff_kinds(enemy)
	if kinds < 2:
		return 0.0
	var covered := 2 if _privileged_status_active(enemy, flags) else 1
	var steps := mini(kinds, DEBUFF_KIND_CAP) - covered
	if steps <= 0:
		return 0.0
	return DEBUFF_CRIT_PER_KIND * float(steps)


func _tick_debuff_breakdown(delta: float) -> void:
	for id in _breakdown_cooldown.keys():
		var left := float(_breakdown_cooldown.get(id, 0.0)) - delta
		if left <= 0.0:
			_breakdown_cooldown.erase(id)
		else:
			_breakdown_cooldown[id] = left
	_breakdown_scan -= delta
	if _breakdown_scan > 0.0:
		return
	_breakdown_scan = DEBUFF_SCAN_INTERVAL
	for enemy in enemies():
		if not is_instance_valid(enemy) or _breakdown_cooldown.has(enemy.get_instance_id()):
			continue
		var kinds := enemy_debuff_kinds(enemy)
		if kinds < DEBUFF_BREAKDOWN_KINDS:
			continue
		_trigger_debuff_breakdown(enemy, kinds)


func _trigger_debuff_breakdown(enemy: Node3D, kinds: int) -> void:
	var id := enemy.get_instance_id()
	_breakdown_cooldown[id] = DEBUFF_BREAKDOWN_COOLDOWN
	var point := enemy.global_position + Vector3.UP
	var capped := mini(kinds, DEBUFF_KIND_CAP)
	var amount := DEBUFF_BREAKDOWN_BASE + DEBUFF_BREAKDOWN_PER_KIND * float(capped)
	dispatch(&"debuff_breakdown", {"target": enemy, "kinds": kinds, "position": point})
	apply_damage(enemy, amount, {
		"kind": &"proc",
		"tag": &"debuff_breakdown",
		"proc_depth": 1,
		"position": point,
		"damage_scaled": true,
		"skip_debuff_bonus": true,
	})
	if is_instance_valid(enemy) and enemy.has_method("apply_counter_vulnerability"):
		enemy.call("apply_counter_vulnerability", DEBUFF_BREAKDOWN_VULNERABLE_TIME, DEBUFF_BREAKDOWN_VULNERABLE, &"debuff_breakdown")
	feedback(point, DEBUFF_BREAKDOWN_COLOR, 0.9)

func grant_shield(amount: float, duration: float = 0.0, capacity_hint: float = 0.0) -> void:
	shield_amount += maxf(amount, 0.0)
	shield_peak = maxf(maxf(shield_peak, shield_amount), maxf(capacity_hint, 0.0))
	_shield_left = maxf(_shield_left, duration) if duration > 0.0 else -1.0

func shield_display_max() -> float:
	if shield_amount <= 0.0:
		return 0.0
	return maxf(shield_peak, shield_amount)

func _absorb(amount: float) -> float:
	var absorbed := minf(amount, shield_amount)
	shield_amount -= absorbed
	if shield_amount <= 0.001:
		shield_amount = 0.0
		shield_peak = 0.0
	return amount - absorbed

func set_modifier(source: StringName, modifiers: Dictionary, duration: float = 0.0) -> void:
	_modifiers[source] = duration if duration > 0.0 else -1.0
	stats.set_modifier(source, modifiers)

func remove_modifier(source: StringName) -> void:
	_modifiers.erase(source)
	stats.remove_modifier(source)


func modifier_remaining(source: StringName) -> float:
	return maxf(0.0, float(_modifiers.get(source, 0.0))) if _modifiers.has(source) else 0.0

func set_status(enemy: Node, source: StringName, duration: float, move_scale: float = 1.0,
		time_scale: float = 1.0, stun: bool = false, windup_scale: float = 1.0, block_shield_regen: bool = false, attack_scale: float = 1.0) -> void:
	if not is_instance_valid(enemy) or not "boon_time_scale" in enemy:
		return
	if (stun or time_scale <= 0.05) and duration > 0.0 and _is_boss(enemy):
		var stage := boss_cc_stage(enemy)
		var factor: float = BOSS_HARD_CC_FACTORS[mini(stage, BOSS_HARD_CC_FACTORS.size() - 1)]
		var effective := minf(duration, BOSS_HARD_CC_CAP) * factor
		if effective <= 0.0:
			stun = false
			if time_scale <= 0.05:
				time_scale = 1.0
			if not block_shield_regen and is_equal_approx(move_scale, 1.0) \
					and is_equal_approx(time_scale, 1.0) and is_equal_approx(windup_scale, 1.0) \
					and is_equal_approx(attack_scale, 1.0):
				return
		else:
			duration = effective
			var entry := _boss_cc_entry(enemy)
			entry.stage = stage + 1
			entry.left = BOSS_HARD_CC_WINDOW
	var id := enemy.get_instance_id()
	if not _statuses.has(id):
		_statuses[id] = {"node": weakref(enemy), "sources": {}}
	_statuses[id].sources[source] = {"left": duration if duration > 0.0 else -1.0,
		"move": clampf(move_scale, 0.0, 2.0), "time": clampf(time_scale, 0.0, 2.0), "stun": stun, "windup": maxf(windup_scale, 1.0), "block_regen": block_shield_regen, "attack": maxf(attack_scale, 0.0)}
	_refresh_status(_statuses[id])

func clear_status(enemy: Node, source: StringName) -> void:
	if is_instance_valid(enemy) and _statuses.has(enemy.get_instance_id()):
		var entry: Dictionary = _statuses[enemy.get_instance_id()]
		entry.sources.erase(source)
		_refresh_status(entry)

func status_remaining(enemy: Node, source: StringName) -> float:
	if not is_instance_valid(enemy):
		return 0.0
	var id := enemy.get_instance_id()
	if not _statuses.has(id):
		return 0.0
	var sources: Dictionary = _statuses[id].sources
	if not sources.has(source):
		return 0.0
	return maxf(float(sources[source].left), 0.0)

func _refresh_status(entry: Dictionary) -> void:
	var enemy = entry.node.get_ref()
	if not is_instance_valid(enemy):
		return
	enemy.boon_movement_scale = 1.0
	enemy.boon_time_scale = 1.0
	enemy.boon_stunned = false
	if "boon_attack_scale" in enemy:
		enemy.boon_attack_scale = 1.0
	var block_regen := false
	if "boon_windup_scale" in enemy:
		enemy.boon_windup_scale = 1.0
	for value: Dictionary in entry.sources.values():
		enemy.boon_movement_scale = minf(enemy.boon_movement_scale, value.move)
		enemy.boon_time_scale = minf(enemy.boon_time_scale, value.time)
		enemy.boon_stunned = enemy.boon_stunned or value.stun
		block_regen = block_regen or value.block_regen
		if "boon_attack_scale" in enemy:
			enemy.boon_attack_scale = minf(enemy.boon_attack_scale, value.attack)
		if "boon_windup_scale" in enemy:
			enemy.boon_windup_scale = maxf(enemy.boon_windup_scale, value.windup)
	var target_health := health_of(enemy)
	if target_health != null:
		target_health.set_shield_regeneration_blocked(StringName("boon_status_%s" % get_instance_id()), block_regen)
	if _is_boss(enemy) and not enemy.boon_stunned and enemy.boon_time_scale > 0.05:
		enemy.boon_time_scale = maxf(enemy.boon_time_scale, BOSS_MIN_TIME_SCALE)
		if "boon_attack_scale" in enemy:
			enemy.boon_attack_scale = maxf(enemy.boon_attack_scale, BOSS_MIN_ATTACK_SCALE)
		if "boon_windup_scale" in enemy:
			enemy.boon_windup_scale = minf(enemy.boon_windup_scale, BOSS_MAX_WINDUP_SCALE)
	if enemy.has_method("set_boon_animation_scale"):
		enemy.set_boon_animation_scale(0.0 if enemy.boon_stunned else enemy.boon_time_scale)

func boss_cc_stage(enemy: Node) -> int:
	if not is_instance_valid(enemy):
		return 0
	var entry: Dictionary = _boss_cc.get(enemy.get_instance_id(), {})
	return int(entry.get("stage", 0))

func boss_cc_immune(enemy: Node) -> bool:
	return boss_cc_stage(enemy) >= BOSS_HARD_CC_FACTORS.size() - 1

func _is_boss(enemy: Node) -> bool:
	return is_instance_valid(enemy) and "is_boss" in enemy and bool(enemy.get("is_boss"))

func _boss_cc_entry(enemy: Node) -> Dictionary:
	var id := enemy.get_instance_id()
	if not _boss_cc.has(id):
		_boss_cc[id] = {"node": weakref(enemy), "stage": 0, "left": 0.0}
	return _boss_cc[id]

func set_projectile_scale(projectile: Node, source: StringName, scale_value: float, duration: float = 0.0) -> void:
	if not is_instance_valid(projectile) or not "boon_time_scale" in projectile:
		return
	var id := projectile.get_instance_id()
	if not _projectile_statuses.has(id):
		_projectile_statuses[id] = {"node": weakref(projectile), "sources": {}}
	if is_equal_approx(scale_value, 1.0):
		_projectile_statuses[id].sources.erase(source)
	else:
		_projectile_statuses[id].sources[source] = {"left": duration if duration > 0.0 else -1.0, "scale": maxf(scale_value, 0.0)}
	_refresh_projectile(_projectile_statuses[id])

func _refresh_projectile(entry: Dictionary) -> void:
	var projectile = entry.node.get_ref()
	if not is_instance_valid(projectile):
		return
	projectile.boon_time_scale = 1.0
	for value: Dictionary in entry.sources.values():
		projectile.boon_time_scale = minf(projectile.boon_time_scale, value.scale)

func freeze_world(duration: float, source: StringName = &"boon_freeze") -> void:
	if duration <= 0.0:
		return
	_freezes[source] = maxf(float(_freezes.get(source, 0.0)), duration)
	for enemy in enemies():
		set_status(enemy, source, duration if _is_boss(enemy) else _freezes[source], 1.0, 0.0)
	for projectile in projectiles():
		if is_enemy(projectile.get("source")):
			set_projectile_scale(projectile, source, 0.0, _freezes[source])

func clear_world_freeze(source: StringName) -> void:
	_freezes.erase(source)
	for enemy in enemies():
		clear_status(enemy, source)
	for entry: Dictionary in _projectile_statuses.values():
		entry.sources.erase(source)
		_refresh_projectile(entry)

func feedback(position: Vector3, color: Color, radius: float = 0.5) -> void:
	if player == null or player.get_parent() == null:
		return
	var node := BoonVfxStyle.spawn_volumetric_burst(player.get_parent(), position, color, maxf(radius, 0.08), 0.28, true)
	if node != null:
		_feedback.append(node)

func _physics_process(delta: float) -> void:
	if not _active or get_tree().paused:
		return
	if pulse_cooldown_remaining > 0.0:
		pulse_cooldown_remaining = maxf(0.0, pulse_cooldown_remaining - delta)
	if _unbalanced_slow_left > 0.0:
		_unbalanced_slow_left = maxf(0.0, _unbalanced_slow_left - delta)
	_check_unbalanced_dash_graze()
	for source in _modifiers.keys():
		if not _modifiers.has(source):
			continue
		var remaining := float(_modifiers.get(source, 0.0))
		if remaining > 0.0:
			remaining -= delta
			_modifiers[source] = remaining
			if remaining <= 0.0:
				remove_modifier(source)
	for source in _freezes.keys():
		_freezes[source] -= delta
		if _freezes[source] <= 0.0:
			_freezes.erase(source)
	_tick_statuses(_statuses, delta, false)
	_tick_statuses(_projectile_statuses, delta, true)
	_tick_boss_cc(delta)
	_tick_debuff_breakdown(delta)
	if _shield_left > 0.0:
		_shield_left -= delta
		if _shield_left <= 0.0:
			shield_amount = 0.0
			shield_peak = 0.0
	for effect: BoonEffect in _effects.values():
		effect.tick(delta)
	if rift != null:
		rift.tick(delta)
	_feedback = _feedback.filter(func(node): return is_instance_valid(node))

func _tick_statuses(registry: Dictionary, delta: float, projectile: bool) -> void:
	for id in registry.keys():
		var entry: Dictionary = registry[id]
		if not is_instance_valid(entry.node.get_ref()):
			registry.erase(id)
			continue
		for source in entry.sources.keys():
			var value: Dictionary = entry.sources[source]
			if value.left > 0.0:
				value.left -= delta
				if value.left <= 0.0:
					entry.sources.erase(source)
		if projectile:
			_refresh_projectile(entry)
		else:
			_refresh_status(entry)
		if entry.sources.is_empty():
			registry.erase(id)

func _tick_boss_cc(delta: float) -> void:
	for id in _boss_cc.keys():
		var entry: Dictionary = _boss_cc[id]
		var enemy = entry.node.get_ref()
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			_boss_cc.erase(id)
			continue
		entry.left -= delta
		if entry.left <= 0.0:
			_boss_cc.erase(id)

func clear(notify: bool = true) -> void:
	for effect: BoonEffect in _effects.values():
		effect.cleanup()
	_effects.clear()
	for card in all_equipped():
		stats.remove_modifier(StringName("boon:" + card.id))
	for source in _modifiers.keys():
		remove_modifier(source)
	for slot in slots:
		slot.data = null
	traits.clear()
	boon_levels.clear()
	boon_rarities.clear()
	_pending = null
	shield_amount = 0.0
	shield_peak = 0.0
	pulse_cooldown_remaining = 0.0
	pulse_cooldown_duration = 0.0
	_freezes.clear()
	for entry: Dictionary in _statuses.values():
		entry.sources.clear()
		_refresh_status(entry)
	for entry: Dictionary in _projectile_statuses.values():
		entry.sources.clear()
		_refresh_projectile(entry)
	_statuses.clear()
	_projectile_statuses.clear()
	_boss_cc.clear()
	for node in _feedback:
		if is_instance_valid(node):
			node.queue_free()
	_feedback.clear()
	if rift != null:
		rift.clear(false)
	if notify:
		_changed()

func _exit_tree() -> void:
	clear(false)
