class_name RealmEncounter
extends RefCounted
## Deterministic depth-driven wave tables. Pure data: no nodes, no RNG, no timers.

## Fear's second room always moves through the bell, the break and the chancel.
const WAVES := [
	[[5],[5,4,4]],
	[[4,4],[5,4,4]],
	[[5,4],[5,5,4]],
	[[5,5],[5,5,5]],
]
const SLOTH_WAVES := [
	[[5],[4,4,5]],
	[[5,3],[5,4,5]],
	[[5,4],[5,4,6]],
	[[5,4],[6,5,6]],
]
const WRATH_FIRST_WAVES := [[6, 6], [8, 9], [9, 10], [9, 11]]
## Furnace terraces use 1.2 times the previous count, rounded per wave.
const WRATH_SECOND_WAVES := [[6, 6, 6], [7, 7, 8], [8, 8, 10], [10, 11, 11]]
## Each court wave includes all four roles. Keep the smaller basin's density.
const SORROW_WAVES := [
	[[4,4],[4,4,4]],
	[[4,4],[4,4,4]],
	[[5,4],[5,4,4]],
	[[5,5],[5,4,4]],
]
const ELITES := [
	[[0],[0,0]],
	[[0,1],[1,1]],
	[[1,1],[1,1]],
	[[1,1],[1,1,1]],
]
const SLOTH_KIND_CYCLE := [0,1,2,0]
const MINIBOSS_CONFIGS := {
	&"sloth": {
		"title": "怠惰铁律守望者",
		"champion_variant": 1,
		"wave0_escorts": [0, 2],
		"wave1_escorts": [0, 2],
		"wave1_signature": &"sloth_mire",
	},
	&"fear": {
		"title": "恐惧凝视裁决者",
		"champion_variant": 0,
		"wave0_escorts": [1, 2],
		"wave1_escorts": [1, 2],
		"wave1_signature": &"fear_reaper",
	},
	&"wrath": {
		"title": "愤怒炽盾统领",
		"champion_variant": 1,
		"wave0_escorts": [0, 2],
		"wave1_escorts": [0, 2, 3],
		"wave1_signature": &"",
	},
	&"sorrow": {
		"title": "悲伤溺潮守卫",
		"champion_variant": 0,
		"wave0_escorts": [1, 2],
		"wave1_escorts": [1, 2, 0],
		"wave1_signature": &"",
	},
}

var depth := 0
var room_index := 0
var realm := &""
var is_miniboss := false
var elite_quota_multiplier := 1

func _init(stage_depth: int, room: int, realm_name: StringName, miniboss: bool = false, elite_mult: int = 1) -> void:
	depth = clampi(stage_depth,0,3)
	room_index = clampi(room,0,1)
	realm = realm_name
	is_miniboss = miniboss
	elite_quota_multiplier = maxi(1, elite_mult)

func miniboss_title() -> String:
	var cfg: Dictionary = MINIBOSS_CONFIGS.get(realm, MINIBOSS_CONFIGS[&"sloth"])
	return str(cfg.get("title", "精英试炼守卫"))

func wave_count() -> int:
	return _counts().size()

func wave_size(wave_index: int) -> int:
	return _counts()[wave_index]

func elite_count(wave_index: int) -> int:
	var mult := maxi(1, elite_quota_multiplier)
	if is_miniboss:
		if wave_index == 0:
			return 1
		return 1 if (wave_index == 1 and mult > 1) else 0
	var quota_room := 1 if realm == &"wrath" else room_index
	var quotas: Array = ELITES[depth][quota_room]
	var base: int = quotas[wave_index] if wave_index < quotas.size() else 0
	return base * mult

func total_enemies() -> int:
	var total := 0
	for count in _counts(): total += count
	return total

## Specials follow regular units and never consume the elite quota.
func wave_slots(wave_index: int) -> Array[Dictionary]:
	if is_miniboss:
		return _miniboss_wave_slots(wave_index)
	var slots: Array[Dictionary] = []
	var signature := _signature_unit(wave_index)
	var charge_mage := realm == &"sloth" and wave_index == 0
	var regular := wave_size(wave_index) - int(signature != &"") - int(charge_mage)
	for index in regular:
		slots.append({"type": &"regular", "variant": _regular_variant(wave_index,index), "elite": false})
	if signature != &"":
		slots.append({"type": signature, "variant": 0, "elite": false})
	if charge_mage:
		slots.append({"type": &"sloth_charge_mage", "variant": 0, "elite": false})
	_mark_elites(slots, regular, wave_index)
	return slots


## 精英配额怎么落到具体槽位上。
## 恐惧领域例外：凝视者（variant 0）是唯一会放「反向操作」的单位，
## 如果按"从尾部往前标"的老规则，它几乎永远当不上精英，那个技能就等于不存在。
## 所以恐惧先把配额花在凝视者身上，剩下的再从尾部补。
func _mark_elites(slots: Array[Dictionary], regular: int, wave_index: int) -> void:
	var quota := elite_count(wave_index)
	if quota <= 0:
		return
	if realm == &"fear":
		for index in regular:
			if quota <= 0:
				return
			if int(slots[index].variant) == 0 and not bool(slots[index].elite):
				slots[index].elite = true
				quota -= 1
	# 剩下的（以及其它领域的全部）仍然从尾部往前标。
	var from_tail := 0
	while quota > 0 and from_tail < regular:
		var slot := regular - 1 - from_tail
		if not bool(slots[slot].elite):
			slots[slot].elite = true
			quota -= 1
		from_tail += 1

func _counts() -> Array:
	if is_miniboss:
		return [_miniboss_wave_slots(0).size(), _miniboss_wave_slots(1).size()]
	if realm == &"wrath":
		return WRATH_FIRST_WAVES[depth] if room_index == 0 else WRATH_SECOND_WAVES[depth]
	if realm == &"sorrow":
		return SORROW_WAVES[depth][room_index]
	var table: Array = SLOTH_WAVES if realm == &"sloth" else WAVES
	return table[depth][room_index]

func _miniboss_wave_slots(wave_index: int) -> Array[Dictionary]:
	var cfg: Dictionary = MINIBOSS_CONFIGS.get(realm, MINIBOSS_CONFIGS[&"sloth"])
	var slots: Array[Dictionary] = []
	if wave_index == 0:
		slots.append({
			"type": &"regular",
			"variant": int(cfg.get("champion_variant", 0)),
			"elite": true,
			"miniboss": true,
			"miniboss_title": str(cfg.get("title", "精英试炼守卫")),
		})
		var escorts: Array = cfg.get("wave0_escorts", [0, 2])
		for variant in escorts:
			slots.append({"type": &"regular", "variant": int(variant), "elite": false, "miniboss": false})
		if depth >= 2:
			slots.append({"type": &"regular", "variant": int(escorts[0]), "elite": false, "miniboss": false})
		return slots
	if wave_index == 1:
		var flankers: Array = cfg.get("wave1_escorts", [0, 2])
		var take := mini(flankers.size(), 2 if depth < 2 else 3)
		for i in take:
			slots.append({"type": &"regular", "variant": int(flankers[i]), "elite": (elite_quota_multiplier > 1 and i == 0), "miniboss": false})
		var sig: StringName = cfg.get("wave1_signature", &"")
		if sig != &"":
			slots.append({"type": sig, "variant": 0, "elite": false, "miniboss": false})
		return slots
	return slots

func _signature_unit(wave_index: int) -> StringName:
	if wave_index == 0:
		if realm == &"fear": return &"fear_reaper"
		if realm == &"sloth" and (room_index == 1 or wave_size(0) >= 5):
			return &"sloth_mire"
	if wave_index == 1 and depth >= 2:
		if realm == &"fear" and room_index == 1: return &"fear_reaper"
		if realm == &"sloth": return &"sloth_mire"
	return &""

func _regular_variant(wave_index: int, index: int) -> int:
	if realm == &"sorrow":
		return index % 4
	if realm == &"sloth":
		return SLOTH_KIND_CYCLE[index%SLOTH_KIND_CYCLE.size()]
	if realm == &"wrath" and wave_index == 0 and index == 3:
		return 3
	return index%3
