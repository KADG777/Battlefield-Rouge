class_name PrideEffect
extends BoonEffect
## 皇冠律令 · 武器联律（Crown Edicts: cross-weapon linkage）
## 12 张中立卡对应四类武器（枪械/战刃/冲刺/脉冲）两两有向的 12 个组合：
##   例：枪→刀 —— 用枪械触发时，有概率触发一次当前装备在战刃槽的核心（心魔）效果。
## 触发条件：来源武器槽有核心（任意心魔），且目标武器槽当前有核心；
##   之后无论两把武器的核心如何更换心魔，联动关系都保持有效。
## 联律借用目标槽当前核心所属心魔、按触发武器类型打出同类型核心效果；
## 事件带 cross_triggered + cross_sin（该心魔），
## 四系核心逻辑只让目标心魔系响应；不会再次触发联律，也不带动各系被动特性。
## 不占用四心魔核心槽，也不触碰 RunState。

const DASH_TRIGGER_RANGE := 10.0

const KIND_NAMES := {
	&"gun": "枪械",
	&"blade": "战刃",
	&"dash": "冲刺",
	&"pulse": "脉冲",
}
const KIND_TRIGGER_TEXT := {
	&"gun": "枪械命中时",
	&"blade": "战刃命中时",
	&"dash": "冲刺时",
	&"pulse": "脉冲命中时",
}

const RARITY_WEIGHTS := {
	BoonData.Rarity.COMMON: 55,
	BoonData.Rarity.RARE: 32,
	BoonData.Rarity.EPIC: 13,
}

## 每档稀有度对基础参数的倍率（Common / Rare / Epic）：50% / 60% / 70% 概率。
const TIER_CHANCE_MULT: Array[float] = [1.0, 1.2, 1.4]
const TIER_RATIO_MULT: Array[float] = [1.0, 1.15, 1.3]

const CARD_TITLE_FALLBACK := "武器联律"
static var _title_cache: Dictionary = {}

## 12 张卡：来源武器类型 → 目标武器类型。
const WEAPON_PAIRS := [
	[&"gun", &"blade"], [&"gun", &"dash"], [&"gun", &"pulse"],
	[&"blade", &"gun"], [&"blade", &"dash"], [&"blade", &"pulse"],
	[&"dash", &"gun"], [&"dash", &"blade"], [&"dash", &"pulse"],
	[&"pulse", &"gun"], [&"pulse", &"blade"], [&"pulse", &"dash"],
]

const CARD_IDS: Array[String] = [
	"pride_gun_blade", "pride_gun_dash", "pride_gun_pulse",
	"pride_blade_gun", "pride_blade_dash", "pride_blade_pulse",
	"pride_dash_gun", "pride_dash_blade", "pride_dash_pulse",
	"pride_pulse_gun", "pride_pulse_blade", "pride_pulse_dash",
]

const CARD_PAIRS := {
	"pride_gun_blade": {"from_kind": &"gun", "to_kind": &"blade"},
	"pride_gun_dash": {"from_kind": &"gun", "to_kind": &"dash"},
	"pride_gun_pulse": {"from_kind": &"gun", "to_kind": &"pulse"},
	"pride_blade_gun": {"from_kind": &"blade", "to_kind": &"gun"},
	"pride_blade_dash": {"from_kind": &"blade", "to_kind": &"dash"},
	"pride_blade_pulse": {"from_kind": &"blade", "to_kind": &"pulse"},
	"pride_dash_gun": {"from_kind": &"dash", "to_kind": &"gun"},
	"pride_dash_blade": {"from_kind": &"dash", "to_kind": &"blade"},
	"pride_dash_pulse": {"from_kind": &"dash", "to_kind": &"pulse"},
	"pride_pulse_gun": {"from_kind": &"pulse", "to_kind": &"gun"},
	"pride_pulse_blade": {"from_kind": &"pulse", "to_kind": &"blade"},
	"pride_pulse_dash": {"from_kind": &"pulse", "to_kind": &"dash"},
}

## Common 档基础参数（与 .tres 中的 parameters 一致；稀有/史诗由 with_rarity 按倍率生成）。
## 没有内置冷却：每次符合条件的命中/冲刺都独立按概率判定。
const CARD_BASE_PARAMS := {
	"pride_gun_blade": {"chance": 0.50, "ratio": 0.50},
	"pride_gun_dash": {"chance": 0.50, "ratio": 0.50},
	"pride_gun_pulse": {"chance": 0.50, "ratio": 0.50},
	"pride_blade_gun": {"chance": 0.50, "ratio": 0.50},
	"pride_blade_dash": {"chance": 0.50, "ratio": 0.50},
	"pride_blade_pulse": {"chance": 0.50, "ratio": 0.50},
	"pride_dash_gun": {"chance": 0.50, "ratio": 0.50},
	"pride_dash_blade": {"chance": 0.50, "ratio": 0.50},
	"pride_dash_pulse": {"chance": 0.50, "ratio": 0.50},
	"pride_pulse_gun": {"chance": 0.50, "ratio": 0.50},
	"pride_pulse_blade": {"chance": 0.50, "ratio": 0.50},
	"pride_pulse_dash": {"chance": 0.50, "ratio": 0.50},
}


static func roll_rarity(rng: RandomNumberGenerator, rare_epic_bonus: float = 0.0, min_rarity: int = BoonData.Rarity.COMMON) -> int:
	var floor_rarity := clampi(min_rarity, BoonData.Rarity.COMMON, BoonData.Rarity.EPIC)
	if rng == null:
		return floor_rarity
	if floor_rarity >= BoonData.Rarity.EPIC:
		return BoonData.Rarity.EPIC
	if floor_rarity == BoonData.Rarity.RARE:
		var rare_base := float(int(RARITY_WEIGHTS[BoonData.Rarity.RARE]))
		var epic_base := float(int(RARITY_WEIGHTS[BoonData.Rarity.EPIC]))
		var epic_ratio := clampf(epic_base / maxf(rare_base + epic_base, 1.0) + maxf(0.0, rare_epic_bonus) * 0.5, 0.05, 0.90)
		return BoonData.Rarity.EPIC if rng.randf() < epic_ratio else BoonData.Rarity.RARE
	if rare_epic_bonus <= 0.0:
		var total := 0
		for w in RARITY_WEIGHTS.values():
			total += int(w)
		var roll := rng.randi_range(1, total)
		for rarity_key in [BoonData.Rarity.COMMON, BoonData.Rarity.RARE, BoonData.Rarity.EPIC]:
			roll -= int(RARITY_WEIGHTS[rarity_key])
			if roll <= 0:
				return int(rarity_key)
		return BoonData.Rarity.COMMON
	var base_re := float(int(RARITY_WEIGHTS[BoonData.Rarity.RARE]) + int(RARITY_WEIGHTS[BoonData.Rarity.EPIC]))
	var base_total := float(int(RARITY_WEIGHTS[BoonData.Rarity.COMMON])) + base_re
	var target_re := clampf(base_re / base_total + rare_epic_bonus, 0.0, 0.95)
	var common_w := maxi(1, int(round((1.0 - target_re) * 1000.0)))
	var rare_w := maxi(1, int(round(target_re * (float(int(RARITY_WEIGHTS[BoonData.Rarity.RARE])) / base_re) * 1000.0)))
	var epic_w := maxi(1, int(round(target_re * (float(int(RARITY_WEIGHTS[BoonData.Rarity.EPIC])) / base_re) * 1000.0)))
	var weighted := {
		BoonData.Rarity.COMMON: common_w,
		BoonData.Rarity.RARE: rare_w,
		BoonData.Rarity.EPIC: epic_w,
	}
	var sum_w := common_w + rare_w + epic_w
	var roll_w := rng.randi_range(1, sum_w)
	for rarity_key in [BoonData.Rarity.COMMON, BoonData.Rarity.RARE, BoonData.Rarity.EPIC]:
		roll_w -= int(weighted[rarity_key])
		if roll_w <= 0:
			return int(rarity_key)
	return BoonData.Rarity.COMMON


static func describe(card_id: String, params: Dictionary) -> String:
	var meta: Dictionary = CARD_PAIRS.get(card_id, {})
	var from_kind: StringName = meta.get("from_kind", &"gun")
	var to_kind: StringName = meta.get("to_kind", &"blade")
	var from_text: String = KIND_TRIGGER_TEXT.get(from_kind, "命中时")
	var from_name: String = KIND_NAMES.get(from_kind, "武器")
	var to_name: String = KIND_NAMES.get(to_kind, "武器")
	var chance_pct := int(round(float(params.get("chance", 0.50)) * 100.0))
	return "%s，有 %d%% 概率触发一次%s槽心魔的%s效果。" % [from_text, chance_pct, to_name, from_name]


static func card_title(card_id: String) -> String:
	if _title_cache.is_empty():
		for card in BoonCatalog.pride_all():
			_title_cache[card.id] = card.name
	return str(_title_cache.get(card_id, CARD_TITLE_FALLBACK))


static func tier_parameters(card_id: String, rarity: int) -> Dictionary:
	var tier := clampi(rarity, BoonData.Rarity.COMMON, BoonData.Rarity.EPIC)
	var base: Dictionary = CARD_BASE_PARAMS.get(card_id, {})
	if base.is_empty():
		return {}
	var params := base.duplicate(true)
	if params.has("chance"):
		params["chance"] = clampf(snappedf(float(params["chance"]) * TIER_CHANCE_MULT[tier], 0.001), 0.0, BoonManager.CROSS_MAX_CHANCE)
	if params.has("ratio"):
		params["ratio"] = snappedf(float(params["ratio"]) * TIER_RATIO_MULT[tier], 0.01)
	return params


static func with_rarity(base: BoonData, rarity: int) -> BoonData:
	if base == null:
		return null
	var copy := base.duplicate(true) as BoonData
	var tier := clampi(rarity, BoonData.Rarity.COMMON, BoonData.Rarity.EPIC)
	copy.rarity = tier as BoonData.Rarity
	var params := tier_parameters(copy.id, tier)
	if not params.is_empty():
		copy.parameters = params
		copy.description = describe(copy.id, params)
	copy.stat_modifiers = {}
	copy.pom_keys = []
	return copy


func on_event(event: StringName, ctx: Dictionary) -> void:
	if event == &"hit_after":
		_handle_hit_after(ctx)
	elif event == &"pulse_hit":
		_handle_pulse_contact_event(ctx)
	elif event == &"dash_started":
		_handle_dash_start(ctx)


func _handle_hit_after(ctx: Dictionary) -> void:
	if int(ctx.get("proc_depth", 0)) > 0:
		return
	if bool(ctx.get("cross_triggered", false)):
		return
	if float(ctx.get("dealt", 0.0)) <= 0.0:
		return
	var target := ctx.get("target") as Node
	if not _is_enemy(target):
		return
	var kind: StringName = ctx.get("kind", &"")
	if kind == &"gun" or kind == &"blade" or kind == &"pulse":
		_try_stack(kind, target, ctx)


func _handle_pulse_contact_event(ctx: Dictionary) -> void:
	if bool(ctx.get("cross_triggered", false)):
		return
	var target := ctx.get("target") as Node
	if not _is_enemy(target):
		return
	_try_stack(&"pulse", target, ctx)


func _handle_dash_start(ctx: Dictionary) -> void:
	if bool(ctx.get("cross_triggered", false)):
		return
	_try_stack(&"dash", null, ctx)


## 某类武器槽当前装备的核心所属心魔；未装备核心返回 -1。
func _slot_core_sin(weapon_kind: StringName) -> int:
	if manager == null:
		return -1
	if weapon_kind == &"pulse":
		var card := manager.pulse_card()
		return int(card.sin) if card != null and card.core else -1
	var slot := -1
	if weapon_kind == &"gun":
		slot = BoonData.Slot.GUN
	elif weapon_kind == &"blade":
		slot = BoonData.Slot.BLADE
	elif weapon_kind == &"dash":
		slot = BoonData.Slot.DASH
	if slot < 0:
		return -1
	return manager.slot_core_sin(slot)


func _cards_from(source_kind: StringName) -> Array[BoonData]:
	var out: Array[BoonData] = []
	if manager == null:
		return out
	for card in manager.traits:
		var meta: Dictionary = CARD_PAIRS.get(card.id, {})
		if not meta.is_empty() and meta.get("from_kind") == source_kind:
			out.append(card)
	return out


func _try_stack(source_kind: StringName, target: Node, ctx: Dictionary) -> void:
	# 来源武器槽必须有核心（任意心魔）才会触发。
	if _slot_core_sin(source_kind) < 0:
		return
	for card in _cards_from(source_kind):
		var meta: Dictionary = CARD_PAIRS.get(card.id, {})
		var to_kind: StringName = meta.get("to_kind", &"")
		if to_kind == &"":
			continue
		# 目标武器槽当前装备的核心决定要触发哪个心魔系的同类型效果。
		var to_sin := _slot_core_sin(to_kind)
		if to_sin < 0:
			continue
		_attempt_stack(card, source_kind, to_kind, to_sin, target, ctx)


func _is_enemy(target: Node) -> bool:
	return target != null and is_instance_valid(target) and manager != null and manager.is_enemy(target)


func _nearest_enemy(origin: Vector3, max_range: float) -> Node3D:
	if manager == null:
		return null
	var best: Node3D = null
	var best_dist := max_range * max_range
	for enemy in manager.enemies():
		if not manager.is_enemy(enemy):
			continue
		var h := manager.health_of(enemy)
		if h == null or h.is_dead():
			continue
		var offset := enemy.global_position - origin
		offset.y = 0.0
		var dist := offset.length_squared()
		if dist < best_dist:
			best_dist = dist
			best = enemy
	return best


func _attempt_stack(card: BoonData, source_kind: StringName, to_kind: StringName, to_sin: int, target: Node, ctx: Dictionary) -> bool:
	var params: Dictionary = card.parameters
	var chance := clampf(float(params.get("chance", 0.0)), 0.0, BoonManager.CROSS_MAX_CHANCE)
	var ratio := float(params.get("ratio", 0.5))
	if chance <= 0.0:
		return false
	var enemy: Node = target if _is_enemy(target) else null
	if (source_kind == &"gun" or source_kind == &"blade") and enemy == null:
		return false
	# 没有内置冷却：每次符合条件的触发事件都独立按概率判定。
	if manager.rng.randf() >= chance:
		return false

	var hit_direction: Vector3 = ctx.get("direction", Vector3.ZERO)
	if source_kind == &"gun" or source_kind == &"blade":
		# 用触发武器本身的类型去模拟一次受控命中，借用目标槽当前心魔的同类型核心效果。
		var target_node := enemy as Node3D
		var hit_position: Vector3 = target_node.global_position + Vector3.UP if target_node != null else Vector3.ZERO
		if ctx.get("position", null) != null:
			hit_position = ctx.get("position")
		var amount := _cross_damage(ctx, ratio)
		if manager.cross_hit(source_kind, enemy, amount, {"cross_sin": to_sin, "position": hit_position, "direction": hit_direction}):
			manager.cross_feedback(card.id, source_kind, to_kind, to_sin, hit_position)
			return true
		return false

	if source_kind == &"pulse":
		var target_node := enemy as Node3D
		var pulse_pos: Vector3 = target_node.global_position + Vector3.UP if target_node != null else ctx.get("position", Vector3.ZERO)
		if ctx.get("position", null) != null and target_node == null:
			pulse_pos = ctx.get("position")
		var aim := pulse_pos + Vector3.UP * 0.6
		var origin := _pulse_origin(aim)
		var dir := aim - origin
		if dir.length_squared() < 0.0001:
			dir = hit_direction
		if dir.length_squared() < 0.0001 and is_instance_valid(manager.player):
			dir = -manager.player.global_basis.z
		if manager.cross_pulse_cast(origin, dir, {"cross_sin": to_sin}):
			manager.cross_feedback(card.id, source_kind, to_kind, to_sin, pulse_pos)
			return true
		return false

	# source_kind == dash：在最近敌人处（没有敌人则前方一小段落点）触发目标槽心魔的冲刺效果。
	var origin_pos: Vector3 = ctx.get("position", Vector3.ZERO)
	if origin_pos == Vector3.ZERO and is_instance_valid(manager.player):
		origin_pos = manager.player.global_position
	var dash_dir: Vector3 = hit_direction
	if dash_dir.length_squared() < 0.0001 and is_instance_valid(manager.player):
		dash_dir = -manager.player.global_basis.z
	var spawn_pos := origin_pos + dash_dir.normalized() * 2.5
	var nearest := _nearest_enemy(origin_pos, DASH_TRIGGER_RANGE)
	if nearest != null:
		spawn_pos = nearest.global_position
	if manager.cross_dash_cast(spawn_pos, dash_dir, {"cross_sin": to_sin}):
		manager.cross_feedback(card.id, source_kind, to_kind, to_sin, spawn_pos + Vector3.UP)
		return true
	return false


func _pulse_origin(aim: Vector3) -> Vector3:
	if not is_instance_valid(manager.player):
		return Vector3.ZERO
	var eye: Vector3
	if manager.player.has_method("eye_position"):
		eye = manager.player.call("eye_position") as Vector3
	else:
		eye = manager.player.global_position + Vector3.UP * 1.45
	var aim_dir := aim - eye
	if aim_dir.length_squared() > 0.0001:
		eye += aim_dir.normalized() * 0.65
	return eye


func _cross_damage(ctx: Dictionary, ratio: float) -> float:
	var base := float(ctx.get("dealt", 0.0))
	if base <= 0.0:
		base = float(ctx.get("damage", 0.0))
	if base <= 0.0:
		base = BoonManager.CROSS_BASE_DAMAGE
	return maxf(base * maxf(ratio, 0.05), 1.0)
