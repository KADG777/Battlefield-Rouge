class_name RealmEncounter
extends RefCounted
## Deterministic depth-driven wave tables. Pure data: no nodes, no RNG, no timers.

const WAVES := [
	[[4],[6]],
	[[5],[5,4]],
	[[5,4],[6,5]],
	[[6,5],[6,5,4]],
]
const SLOTH_WAVES := [
	[[4],[4,3]],
	[[5],[4,3]],
	[[4,3],[5,4]],
	[[5,4],[7,6]],
]
## Each kiln wave scales independently from the original count, rounding up.
const WRATH_SECOND_WAVES := [[6, 6], [8, 9], [9, 11], [9, 9, 8]]
const ELITES := [
	[[0],[0]],
	[[0],[0,1]],
	[[1,0],[1,1]],
	[[1,1],[1,1,1]],
]
const SLOTH_KIND_CYCLE := [0,1,2,0]

var depth := 0
var room_index := 0
var realm := &""

func _init(stage_depth: int, room: int, realm_name: StringName) -> void:
	depth = clampi(stage_depth,0,3)
	room_index = clampi(room,0,1)
	realm = realm_name

func wave_count() -> int:
	return _counts().size()

func wave_size(wave_index: int) -> int:
	return _counts()[wave_index]

func elite_count(wave_index: int) -> int:
	if realm == &"sloth" and depth == 3 and room_index == 1 and wave_index == 1:
		return 2
	var quotas: Array = ELITES[depth][room_index]
	return quotas[wave_index] if wave_index < quotas.size() else 0

func total_enemies() -> int:
	var total := 0
	for count in _counts(): total += count
	return total

## Specials follow regular units and never consume the elite quota.
func wave_slots(wave_index: int) -> Array[Dictionary]:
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
	if realm == &"wrath" and room_index == 1:
		return WRATH_SECOND_WAVES[depth]
	var table: Array = SLOTH_WAVES if realm == &"sloth" else WAVES
	return table[depth][room_index]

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
	if realm == &"sloth":
		return SLOTH_KIND_CYCLE[index%SLOTH_KIND_CYCLE.size()]
	if realm == &"wrath" and room_index == 1 and wave_index == 0 and index == 3:
		return 3
	return index%3
