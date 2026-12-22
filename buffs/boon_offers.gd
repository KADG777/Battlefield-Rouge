class_name BoonOffers
extends RefCounted
## Uses a zone-owned independent stream; inspecting UI never consumes combat RNG.

const MAX_GOD_POOL := 3
const WEIGHT_SCALE := 4
const OWNED_SIN_AFFINITY_WEIGHT := 7
const RESONANCE_FALLBACK_META := &"resonance_fallback"

static var _rarity_variants: Dictionary = {}


static func owned_core_sins(manager: BoonManager) -> Array[int]:
	var sins: Array[int] = []
	if manager == null:
		return sins
	for slot in BoonData.CORE_SLOTS:
		var card: BoonData = manager.slots[slot].data
		if card != null and card.core and BoonData.is_core_sin(card.sin) and not sins.has(card.sin):
			sins.append(card.sin)
	return sins


static func all_core_slots_filled(manager: BoonManager) -> bool:
	if manager == null:
		return false
	for slot in BoonData.CORE_SLOTS:
		if manager.slots[slot].data == null:
			return false
	return true


static func is_god_pool_locked(manager: BoonManager) -> bool:
	return owned_core_sins(manager).size() >= MAX_GOD_POOL


static func is_resonance_offer(card: BoonData) -> bool:
	return card != null and bool(card.get_meta(RESONANCE_FALLBACK_META, false))


static func as_resonance_offer(card: BoonData) -> BoonData:
	if card == null:
		return null
	var clone := card.duplicate(false) as BoonData
	clone.set_meta(RESONANCE_FALLBACK_META, true)
	return clone


static func _is_card_in_owned_sins(card: BoonData, owned_sins: Array[int]) -> bool:
	if card == null:
		return false
	if card.rarity == BoonData.Rarity.DUAL:
		if card.required_sins.is_empty():
			return false
		for req_sin in card.required_sins:
			if not owned_sins.has(int(req_sin)):
				return false
		return true
	return owned_sins.has(card.sin)


static func with_rarity(card: BoonData, rarity: int) -> BoonData:
	if card == null or card.sin == BoonData.Sin.PRIDE:
		return card
	var clamped := clampi(rarity, BoonData.Rarity.COMMON, BoonData.Rarity.DUAL)
	if int(card.rarity) == clamped:
		return card
	var cache_key := "%s:%d" % [card.resource_path, clamped] if not card.resource_path.is_empty() else ""
	if not cache_key.is_empty() and _rarity_variants.has(cache_key):
		return _rarity_variants[cache_key] as BoonData
	var clone := card.duplicate(false) as BoonData
	clone.rarity = clamped
	if not cache_key.is_empty():
		_rarity_variants[cache_key] = clone
	return clone


static func roll_offered_rarity(card: BoonData, rng: RandomNumberGenerator, rare_epic_bonus: float = 0.0) -> int:
	if card == null or rng == null:
		return int(card.rarity) if card != null else BoonData.Rarity.COMMON
	if card.sin == BoonData.Sin.PRIDE or card.rarity == BoonData.Rarity.DUAL or card.rarity == BoonData.Rarity.LEGENDARY:
		return int(card.rarity)
	var bonus := clampf(rare_epic_bonus, 0.0, 0.5)
	var roll := rng.randf()
	match int(card.rarity):
		BoonData.Rarity.COMMON:
			var leg_p := 0.02 + bonus * 0.10
			var epic_p := 0.10 + bonus * 0.35
			var rare_p := 0.26 + bonus * 0.55
			if roll < leg_p:
				return BoonData.Rarity.LEGENDARY
			if roll < leg_p + epic_p:
				return BoonData.Rarity.EPIC
			if roll < leg_p + epic_p + rare_p:
				return BoonData.Rarity.RARE
			return BoonData.Rarity.COMMON
		BoonData.Rarity.RARE:
			var leg_p := 0.06 + bonus * 0.15
			var epic_p := 0.24 + bonus * 0.45
			if roll < leg_p:
				return BoonData.Rarity.LEGENDARY
			if roll < leg_p + epic_p:
				return BoonData.Rarity.EPIC
			return BoonData.Rarity.RARE
		BoonData.Rarity.EPIC:
			var leg_p := 0.15 + bonus * 0.25
			if roll < leg_p:
				return BoonData.Rarity.LEGENDARY
			return BoonData.Rarity.EPIC
		_:
			return int(card.rarity)


static func _apply_rolled_rarities(cards: Array[BoonData], rng: RandomNumberGenerator, rare_epic_bonus: float) -> Array[BoonData]:
	var rolled: Array[BoonData] = []
	for card in cards:
		var target_r := roll_offered_rarity(card, rng, rare_epic_bonus)
		rolled.append(with_rarity(card, target_r))
	return rolled


static func pick(manager: BoonManager, rng: RandomNumberGenerator, count: int = 3, sin_filter: int = -1, previous: Array[BoonData] = [], starter: bool = false, min_rarity: int = BoonData.Rarity.COMMON, epic_weight_multiplier: int = 1, extra_rare_epic_bonus: float = 0.0) -> Array[BoonData]:
	if sin_filter == BoonData.Sin.PRIDE:
		var owned_ids: Array[String] = []
		if manager != null:
			for held in manager.all_equipped():
				owned_ids.append(held.id)
		var previous_ids: Array[String] = []
		for prev in previous:
			if prev != null:
				previous_ids.append(prev.id)
		var rare_epic_bonus := maxf(0.0, extra_rare_epic_bonus)
		if manager != null and manager.has_method("mirror_rarity_bonuses"):
			rare_epic_bonus += float(manager.mirror_rarity_bonuses().get("rare_epic", 0.0))
		return pick_pride(rng, owned_ids, count, previous_ids, rare_epic_bonus, min_rarity, manager)
	var all_eligible: Array[BoonData] = []
	for card in BoonCatalog.eligible(manager):
		if not BoonData.is_neutral_sin(card.sin):
			all_eligible.append(card)
	var candidates: Array[BoonData] = []
	for card in all_eligible:
		if sin_filter < 0 or card.sin == sin_filter or (card.rarity == BoonData.Rarity.DUAL and card.required_sins.has(sin_filter)):
			candidates.append(card)
	var result: Array[BoonData] = []
	if count <= 0:
		return result
	var rare_epic_bonus := maxf(0.0, extra_rare_epic_bonus)
	if manager != null and manager.has_method("mirror_rarity_bonuses"):
		rare_epic_bonus += maxf(0.0, float(manager.mirror_rarity_bonuses().get("rare_epic", 0.0)))
	if starter:
		# 带颜色的天赋球（sin_filter >= 0）由球色决定心魔：初始三选一和重抽都
		# 只出该心魔的核心卡，绝不换系。
		if sin_filter >= 0:
			return _pick_starter_for_sin(candidates, rng, count, sin_filter, previous, rare_epic_bonus)
		# The opening gift is one realm's three core cards, not three cards from
		# three realms. That way the mechanic card explains a single noun and the
		# player starts the run understanding one system instead of half of four.
		var realms: Array[int] = []
		for card in candidates:
			if card.core and not realms.has(card.sin):
				realms.append(card.sin)
		if realms.is_empty():
			return result
		# 重抽时先把这个领域从候选里排除，否则抽到同一个 sin 就还是那三张，
		# 看起来像"重抽没反应"。
		var prev_starter_ids := _id_set(previous)
		if not previous.is_empty():
			var used: Array[int] = []
			for card in previous:
				if not used.has(card.sin):
					used.append(card.sin)
			var elsewhere: Array[int] = []
			for sin in realms:
				if not used.has(sin):
					elsewhere.append(sin)
			if not elsewhere.is_empty():
				realms = elsewhere
		var opening_sin: int = realms[rng.randi_range(0, realms.size() - 1)]
		var opening_slots: Array[int] = BoonData.CORE_SLOTS.duplicate()
		if opening_slots.size() > count:
			for i in range(opening_slots.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var tmp := opening_slots[i]
				opening_slots[i] = opening_slots[j]
				opening_slots[j] = tmp
		for slot in opening_slots:
			var matching: Array[BoonData] = []
			for card in candidates:
				if card.core and card.slot == slot and card.sin == opening_sin:
					matching.append(card)
			var fresh: Array[BoonData] = []
			for card in matching:
				if not prev_starter_ids.has(card.id):
					fresh.append(card)
			if not fresh.is_empty():
				matching = fresh
			if not matching.is_empty():
				result.append(matching[rng.randi_range(0, matching.size() - 1)])
			if result.size() >= count:
				break
		return _apply_rolled_rarities(result, rng, rare_epic_bonus)
	# 天赋球/门扉颜色已确定心魔：只发这一系的卡（含重抽），不跨系补位、不因
	# 满槽或神池锁定放宽筛选。只有 sin_filter < 0（无颜色来源的随机发牌）才走
	# 下面的全池 Hades 规则。
	if sin_filter >= 0:
		return _pick_strict_sin(candidates, manager, rng, count, sin_filter, previous,
			min_rarity, epic_weight_multiplier, extra_rare_epic_bonus, rare_epic_bonus)
	var owned_sins := owned_core_sins(manager)
	var slots_full := all_core_slots_filled(manager)
	var pool_locked := owned_sins.size() >= MAX_GOD_POOL
	var scoped_eligible: Array[BoonData] = []
	for card in all_eligible:
		if slots_full:
			if _would_replace(card, manager) or not _is_card_in_owned_sins(card, owned_sins):
				continue
		elif pool_locked:
			if not _is_card_in_owned_sins(card, owned_sins):
				continue
		scoped_eligible.append(card)
	var effective_filter := sin_filter
	if effective_filter >= 0 and (slots_full or pool_locked) and not owned_sins.has(effective_filter):
		effective_filter = -1
	candidates.clear()
	var secondary_pool: Array[BoonData] = []
	for card in scoped_eligible:
		var matches_filter := effective_filter < 0 or card.sin == effective_filter \
			or (card.rarity == BoonData.Rarity.DUAL and card.required_sins.has(effective_filter))
		if matches_filter:
			candidates.append(card)
		else:
			secondary_pool.append(card)
	if min_rarity > BoonData.Rarity.COMMON:
		var elevated: Array[BoonData] = []
		for card in candidates:
			if card.rarity >= min_rarity:
				elevated.append(card)
		if elevated.size() < count and effective_filter >= 0:
			for card in secondary_pool:
				if card.rarity >= min_rarity and not elevated.has(card):
					elevated.append(card)
		if elevated.is_empty():
			return result
		candidates = elevated
		secondary_pool.clear()
	var prev_ids := _id_set(previous)
	var fresh: Array[BoonData] = []
	for card in candidates:
		if not prev_ids.has(card.id):
			fresh.append(card)
	# Avoid an identical re-offer when the eligible pool has enough alternatives.
	if fresh.size() >= count:
		candidates = fresh
	var epic_mult := maxi(epic_weight_multiplier, 1)
	if slots_full:
		result.append_array(_draw(candidates, rng, count, manager, epic_mult, extra_rare_epic_bonus, 0))
		if result.size() < count and not secondary_pool.is_empty():
			var topup_pool: Array[BoonData] = []
			var picked_ids := _id_set(result)
			for card in secondary_pool:
				if not picked_ids.has(card.id):
					topup_pool.append(card)
			var fresh_topup: Array[BoonData] = []
			for card in topup_pool:
				if not prev_ids.has(card.id):
					fresh_topup.append(card)
			if fresh_topup.size() >= count - result.size():
				topup_pool = fresh_topup
			result.append_array(_draw(topup_pool, rng, count - result.size(), manager, epic_mult, extra_rare_epic_bonus, 0))
		result = _apply_rolled_rarities(result, rng, rare_epic_bonus)
		if result.size() < count and min_rarity == BoonData.Rarity.COMMON and manager != null:
			result.append_array(_resonance_fallback(manager, rng, count - result.size(), owned_sins, result, previous))
		return result
	result.append_array(_draw(candidates, rng, count, manager, epic_mult, extra_rare_epic_bonus, 1))
	if result.size() < count and pool_locked and not secondary_pool.is_empty():
		var topup_pool: Array[BoonData] = []
		var picked_ids := _id_set(result)
		var existing_swaps := 0
		for card in result:
			if _would_replace(card, manager):
				existing_swaps += 1
		for card in secondary_pool:
			if not picked_ids.has(card.id):
				topup_pool.append(card)
		result.append_array(_draw(topup_pool, rng, count - result.size(), manager, epic_mult, extra_rare_epic_bonus, maxi(0, 1 - existing_swaps)))
	return _apply_rolled_rarities(result, rng, rare_epic_bonus)


## 同色初始球：只取该心魔（球色）的核心卡，三个不同槽位各一张。
## 重抽时优先补进上一轮没展示过的槽位，保证同色重抽能换出新的核心卡。
static func _pick_starter_for_sin(candidates: Array[BoonData], rng: RandomNumberGenerator, count: int,
		sin_filter: int, previous: Array[BoonData], rare_epic_bonus: float) -> Array[BoonData]:
	var result: Array[BoonData] = []
	if count <= 0:
		return result
	var prev_ids := _id_set(previous)
	var cards_by_slot: Dictionary = {}
	var fresh_slots: Array[int] = []
	var repeat_slots: Array[int] = []
	for slot in BoonData.CORE_SLOTS:
		var matching: Array[BoonData] = []
		for card in candidates:
			if card.core and card.sin == sin_filter and card.slot == slot:
				matching.append(card)
		if matching.is_empty():
			continue
		cards_by_slot[slot] = matching
		var has_fresh := false
		for card in matching:
			if not prev_ids.has(card.id):
				has_fresh = true
				break
		if has_fresh:
			fresh_slots.append(slot)
		else:
			repeat_slots.append(slot)
	_shuffle_slots(fresh_slots, rng)
	_shuffle_slots(repeat_slots, rng)
	var opening_slots: Array[int] = []
	opening_slots.append_array(fresh_slots)
	opening_slots.append_array(repeat_slots)
	for slot in opening_slots:
		var matching: Array[BoonData] = cards_by_slot[slot]
		var fresh: Array[BoonData] = []
		for card in matching:
			if not prev_ids.has(card.id):
				fresh.append(card)
		if not fresh.is_empty():
			matching = fresh
		result.append(matching[rng.randi_range(0, matching.size() - 1)])
		if result.size() >= count:
			break
	return _apply_rolled_rarities(result, rng, rare_epic_bonus)


static func _shuffle_slots(slots: Array[int], rng: RandomNumberGenerator) -> void:
	for i in range(slots.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := slots[i]
		slots[i] = slots[j]
		slots[j] = tmp


## 严格同色发牌：候选已由调用方按 sin_filter 过滤，这里只做稀有度下限、去重、
## 加权抽取，以及同系「共振强化」补位。满槽时仍会给出同系核心替换卡，由选卡
## 界面的确认弹窗处理替换；永远不会混入别的心魔。
static func _pick_strict_sin(candidates: Array[BoonData], manager: BoonManager, rng: RandomNumberGenerator,
		count: int, sin_filter: int, previous: Array[BoonData], min_rarity: int,
		epic_weight_multiplier: int, extra_rare_epic_bonus: float, rare_epic_bonus: float) -> Array[BoonData]:
	var result: Array[BoonData] = []
	if count <= 0:
		return result
	var has_core := manager != null and manager.has_sin_core(sin_filter)
	var prev_ids := _id_set(previous)
	var pool: Array[BoonData] = []
	var fresh: Array[BoonData] = []
	var open_cores: Array[BoonData] = []
	var fresh_cores: Array[BoonData] = []
	for candidate in candidates:
		var card := candidate
		var fills_slot := has_core and card.core and card.sin == sin_filter and manager.slots[card.slot].data == null
		if card.rarity < min_rarity:
			# 四系核心的基础品质都是普通。精英奖励只为同系空槽生成稀有副本。
			if not fills_slot or min_rarity != BoonData.Rarity.RARE:
				continue
			card = with_rarity(card, min_rarity)
		pool.append(card)
		if fills_slot:
			open_cores.append(card)
		if not prev_ids.has(card.id):
			fresh.append(card)
			if fills_slot:
				fresh_cores.append(card)
	if fresh.size() >= count:
		pool = fresh
	# 重抽优先换一个空槽。若空槽都展示过，允许保底位重现其中一张。
	if not fresh_cores.is_empty():
		open_cores = fresh_cores
	var epic_mult := maxi(epic_weight_multiplier, 1)
	result.append_array(_draw(pool, rng, count, manager, epic_mult, extra_rare_epic_bonus, 1, open_cores))
	result = _apply_rolled_rarities(result, rng, rare_epic_bonus)
	if result.size() < count and min_rarity == BoonData.Rarity.COMMON and manager != null:
		var only_sin: Array[int] = [sin_filter]
		result.append_array(_resonance_fallback(manager, rng, count - result.size(), only_sin, result, previous))
	return result


static func _resonance_fallback(manager: BoonManager, rng: RandomNumberGenerator, needed: int,
		owned_sins: Array[int], existing: Array[BoonData], previous: Array[BoonData]) -> Array[BoonData]:
	var fallback: Array[BoonData] = []
	if manager == null or needed <= 0:
		return fallback
	var existing_ids := _id_set(existing)
	var eligible_upgrades: Array[BoonData] = []
	for card in manager.upgradeable_boons():
		if existing_ids.has(card.id):
			continue
		if _is_card_in_owned_sins(card, owned_sins):
			eligible_upgrades.append(card)
	if eligible_upgrades.is_empty():
		return fallback
	var prev_ids := _id_set(previous)
	var fresh: Array[BoonData] = []
	for card in eligible_upgrades:
		if not prev_ids.has(card.id):
			fresh.append(card)
	var pool: Array[BoonData] = fresh if fresh.size() >= needed else eligible_upgrades
	var remaining: Array[BoonData] = pool.duplicate()
	var target := mini(needed, remaining.size())
	for i in target:
		var pick_idx := rng.randi_range(i, remaining.size() - 1) if rng != null else i
		var tmp: BoonData = remaining[i]
		remaining[i] = remaining[pick_idx]
		remaining[pick_idx] = tmp
		fallback.append(as_resonance_offer(remaining[i]))
	return fallback


## 加权不放回抽样。每张卡的权重由 _weight 决定，绝不给零权重卡机会。
## 当 R7-A（律令精选）、R7-B（双生共鸣）或心锚信物激活时，按目标组出现率增幅进行高精度整数重加权。
static func _draw(pool: Array[BoonData], rng: RandomNumberGenerator, count: int,
		manager: BoonManager, epic_weight_multiplier: int = 1, extra_rare_epic_bonus: float = 0.0,
		max_swaps: int = -1, open_cores: Array[BoonData] = []) -> Array[BoonData]:
	var picked: Array[BoonData] = []
	if count <= 0:
		return picked
	var rare_epic_bonus := maxf(0.0, extra_rare_epic_bonus)
	var dual_leg_bonus := 0.0
	if manager != null and manager.has_method("mirror_rarity_bonuses"):
		var mirror_bonus: Dictionary = manager.mirror_rarity_bonuses()
		rare_epic_bonus += maxf(0.0, float(mirror_bonus.get("rare_epic", 0.0)))
		dual_leg_bonus = maxf(0.0, float(mirror_bonus.get("dual_legendary", 0.0)))
	var remaining: Array[BoonData] = []
	remaining.assign(pool)
	var swaps_drawn := 0
	if max_swaps == 0 and manager != null:
		var no_swaps: Array[BoonData] = []
		for card in remaining:
			if not _would_replace(card, manager):
				no_swaps.append(card)
		remaining = no_swaps
	var needs_core := not open_cores.is_empty()
	while picked.size() < count and not remaining.is_empty():
		# 前面没抽到空槽核心时，才限制最后一张。沿用原有权重和随机流。
		if needs_core and picked.size() == count - 1:
			remaining.assign(open_cores)
		var weights := _effective_weights(remaining, manager, epic_weight_multiplier, rare_epic_bonus, dual_leg_bonus)
		var total := 0
		for w in weights:
			total += w
		if total <= 0:
			break
		var roll := rng.randi_range(1, total)
		var chosen := 0
		for i in remaining.size():
			roll -= weights[i]
			if roll <= 0:
				chosen = i
				break
		var chosen_card: BoonData = remaining[chosen]
		picked.append(chosen_card)
		if needs_core and open_cores.has(chosen_card):
			needs_core = false
		remaining.remove_at(chosen)
		if max_swaps > 0 and manager != null and _would_replace(chosen_card, manager):
			swaps_drawn += 1
			if swaps_drawn >= max_swaps:
				var filtered_remaining: Array[BoonData] = []
				for card in remaining:
					if not _would_replace(card, manager):
						filtered_remaining.append(card)
				if filtered_remaining.size() >= count - picked.size():
					remaining = filtered_remaining
	return picked


static func _effective_weights(pool: Array[BoonData], manager: BoonManager,
		epic_weight_multiplier: int, rare_epic_bonus: float, dual_leg_bonus: float) -> Array[int]:
	var weights: Array[int] = []
	weights.resize(pool.size())
	for i in pool.size():
		weights[i] = _weight(pool[i], manager, epic_weight_multiplier)
	if rare_epic_bonus > 0.0:
		weights = _reweight_group(pool, weights, true, rare_epic_bonus)
	if dual_leg_bonus > 0.0:
		weights = _reweight_group(pool, weights, false, dual_leg_bonus)
	return weights


static func _reweight_group(pool: Array[BoonData], base_weights: Array[int],
		boost_rare_epic: bool, target_bonus: float) -> Array[int]:
	var target_sum := 0
	var other_sum := 0
	for i in pool.size():
		var card := pool[i]
		var is_target := (card.rarity == BoonData.Rarity.RARE or card.rarity == BoonData.Rarity.EPIC) if boost_rare_epic \
			else (card.rarity == BoonData.Rarity.DUAL or card.rarity == BoonData.Rarity.LEGENDARY)
		if is_target:
			target_sum += base_weights[i]
		else:
			other_sum += base_weights[i]
	if target_sum <= 0 or other_sum <= 0:
		return base_weights
	var p0 := float(target_sum) / float(target_sum + other_sum)
	var p1 := clampf(p0 + target_bonus, p0, 0.95)
	var scale := (p1 / maxf(1.0 - p1, 0.001)) * (float(other_sum) / float(target_sum))
	var scaled: Array[int] = []
	scaled.resize(pool.size())
	for i in pool.size():
		var card := pool[i]
		var is_target := (card.rarity == BoonData.Rarity.RARE or card.rarity == BoonData.Rarity.EPIC) if boost_rare_epic \
			else (card.rarity == BoonData.Rarity.DUAL or card.rarity == BoonData.Rarity.LEGENDARY)
		if is_target:
			scaled[i] = maxi(1, int(round(float(base_weights[i]) * 100.0 * scale)))
		else:
			scaled[i] = maxi(1, base_weights[i] * 100)
	return scaled


## 这张卡装上会顶掉现有核心吗？是的话它属于"替换卡"那一档。
static func _would_replace(card: BoonData, manager: BoonManager) -> bool:
	return manager != null and card != null and card.core and card.rarity != BoonData.Rarity.DUAL \
		and not is_resonance_offer(card) and manager.slots[card.slot].data != null


## Hades-style owned-sin affinity weight:
## Owned core sins receive 1.75x weight (7/4) over unowned sins (4/4 = 1.0x).
## When a core slot is already occupied (before all 4 slots are full), swaps
## take half weight so open-slot cores and owned-sin traits dominate the pool.
static func _weight(card: BoonData, manager: BoonManager = null, epic_weight_multiplier: int = 1) -> int:
	var base: int = [6, 4, 2, 1, 3][card.rarity]
	if card.rarity == BoonData.Rarity.EPIC and epic_weight_multiplier > 1:
		base *= epic_weight_multiplier
	if manager == null:
		return base
	var owned_sins := owned_core_sins(manager)
	var mult := WEIGHT_SCALE
	if not owned_sins.is_empty() and _is_card_in_owned_sins(card, owned_sins):
		mult = OWNED_SIN_AFFINITY_WEIGHT
	var weighted := base * mult
	if _would_replace(card, manager):
		return maxi(1, int(weighted / 2))
	return weighted


## Picks up to `count` distinct upgradeable boons from the player's current loadout.
## Uses the caller's deterministic RNG; returns [] when 0 boons are upgradeable.
static func pick_resonance(manager: BoonManager, rng: RandomNumberGenerator, count: int = 3, previous: Array[BoonData] = []) -> Array[BoonData]:
	var result: Array[BoonData] = []
	if manager == null or count <= 0:
		return result
	var pool := manager.upgradeable_boons()
	if pool.is_empty():
		return result
	if pool.size() <= count:
		return pool
	var prev_ids := _id_set(previous)
	var fresh: Array[BoonData] = []
	var repeats: Array[BoonData] = []
	for card in pool:
		if prev_ids.has(card.id):
			repeats.append(card)
		else:
			fresh.append(card)
	var source: Array[BoonData] = fresh if fresh.size() >= count else pool
	var remaining: Array[BoonData] = []
	remaining.assign(source)
	var target := mini(count, remaining.size())
	for i in target:
		var pick_idx := rng.randi_range(i, remaining.size() - 1) if rng != null else i
		var tmp: BoonData = remaining[i]
		remaining[i] = remaining[pick_idx]
		remaining[pick_idx] = tmp
		result.append(remaining[i])
	return result


static func _id_set(items: Array) -> Dictionary:
	var out: Dictionary = {}
	for item in items:
		if item is BoonData:
			var bid := (item as BoonData).id
			if not bid.is_empty():
				out[bid] = true
		elif item != null:
			var text := String(item)
			if not text.is_empty():
				out[text] = true
	return out


## Non-RNG availability check for Pride door fallback logic.
static func has_unowned_pride(owned_ids: Array = []) -> bool:
	var owned := _id_set(owned_ids)
	for card in BoonCatalog.pride_all():
		if not owned.has(card.id):
			return true
	return false


## Exclusive neutral Pride edict pool (Hermes-equivalent) for PRIDE doors and Shop slot 1.
## Never mixes with the four core sins; rolls Common / Rare / Epic deterministically via rng.
static func pick_pride(rng: RandomNumberGenerator, owned_ids: Array = [], count: int = 3, previous_ids: Array = [], rare_epic_bonus: float = 0.0, min_rarity: int = BoonData.Rarity.COMMON, manager: BoonManager = null) -> Array[BoonData]:
	var result: Array[BoonData] = []
	if count <= 0:
		return result
	var owned := _id_set(owned_ids)
	var prev := _id_set(previous_ids)
	# 抽皇冠卡时优先发「两把对应武器槽都已装核心」的可用联动：
	# 顺序 = 未展示且槽已齐 → 展示过且槽已齐 → 未展示 → 展示过；
	# 槽已齐的卡不够时才用其它皇冠卡补位，不改变总张数与去掉重复的规则。
	var buckets: Array = [[], [], [], []]
	for card in BoonCatalog.pride_all():
		if owned.has(card.id):
			continue
		var ready := pride_card_ready(card, manager)
		if ready:
			buckets[1 if prev.has(card.id) else 0].append(card)
		else:
			buckets[3 if prev.has(card.id) else 2].append(card)
	var selected_base: Array[BoonData] = []
	for bucket in buckets:
		if selected_base.size() >= count:
			break
		var typed: Array[BoonData] = []
		typed.assign(bucket)
		selected_base.append_array(_draw_uniform(typed, rng, count - selected_base.size()))
	for base_card in selected_base:
		var rolled_rarity := PrideEffect.roll_rarity(rng, rare_epic_bonus, min_rarity)
		result.append(PrideEffect.with_rarity(base_card, rolled_rarity))
	return result


## 某类武器槽当前是否装着核心（该槽「已准备」）。
static func weapon_slot_ready(manager: BoonManager, weapon_kind: StringName) -> bool:
	if manager == null:
		return false
	var slot := -1
	if weapon_kind == &"gun":
		slot = BoonData.Slot.GUN
	elif weapon_kind == &"blade":
		slot = BoonData.Slot.BLADE
	elif weapon_kind == &"dash":
		slot = BoonData.Slot.DASH
	elif weapon_kind == &"pulse":
		slot = BoonData.Slot.PULSE
	return slot >= 0 and manager.slot_core_sin(slot) >= 0


## 皇冠卡对应的两类武器槽是否都已装核心（抽到时即可联动）。
static func pride_card_ready(card: BoonData, manager: BoonManager) -> bool:
	if card == null or manager == null:
		return false
	var meta: Dictionary = PrideEffect.CARD_PAIRS.get(card.id, {})
	if meta.is_empty():
		return false
	return weapon_slot_ready(manager, meta.get("from_kind", &"")) \
		and weapon_slot_ready(manager, meta.get("to_kind", &""))


static func _draw_uniform(pool: Array[BoonData], rng: RandomNumberGenerator, count: int) -> Array[BoonData]:
	var picked: Array[BoonData] = []
	if count <= 0 or pool.is_empty():
		return picked
	var remaining := pool.duplicate()
	var target := mini(count, remaining.size())
	for i in target:
		var idx := rng.randi_range(0, remaining.size() - 1) if rng != null else 0
		picked.append(remaining[idx])
		remaining.remove_at(idx)
	return picked
