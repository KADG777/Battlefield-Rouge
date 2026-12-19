extends Node3D
## Headless acceptance suite for 皇冠律令·武器联律（12 张武器类型有向组合，基础 50%）与异相破绽（不同异常叠加）。

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const ENEMY_SCENE := preload("res://actors/enemy/enemy.tscn")
const SLOTH_STAGE := preload("res://maps/realms/sloth_1.tscn")
const FEAR_BLADE := preload("res://buffs/resources/fear/flash_backstab.tres")
const FEAR_DASH := preload("res://buffs/resources/fear/tremor_decoy.tres")
const FEAR_GUN := preload("res://buffs/resources/fear/gaze_pierce.tres")
const SLOTH_BLADE := preload("res://buffs/resources/sloth/sloth_blade_cleave.tres")
const SLOTH_ETERNAL := preload("res://buffs/resources/sloth/sloth_eternal.tres")
const WRATH_GUN := preload("res://buffs/resources/wrath/wrath_gun_cannon.tres")
const WRATH_BLADE := preload("res://buffs/resources/wrath/wrath_blade_sweep.tres")
const WRATH_PULSE := preload("res://buffs/resources/wrath/wrath_pulse.tres")
const SLOTH_GUN := preload("res://buffs/resources/sloth/sloth_gun_pulse.tres")
const SLOTH_DASH := preload("res://buffs/resources/sloth/sloth_dash_ripple.tres")
const DUAL_SLUMBER_MAGMA := preload("res://buffs/resources/dual/slumber_magma.tres")
const INSPECTOR_SCENE := preload("res://ui/codex/build_inspector.tscn")

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("FAIL: %s%s" % [label, "" if detail.is_empty() else " (%s)" % detail])


func _frames(count: int = 2) -> void:
	for _i in count:
		await get_tree().physics_frame


func _pride_card(id: String, rarity: int = BoonData.Rarity.COMMON) -> BoonData:
	for card in BoonCatalog.pride_all():
		if card.id == id:
			return PrideEffect.with_rarity(card, rarity)
	return null


func _forced(id: String, params: Dictionary = {}) -> BoonData:
	var card := _pride_card(id, BoonData.Rarity.COMMON)
	if card == null:
		return null
	card.parameters = card.parameters.duplicate(true)
	card.parameters["chance"] = 1.0
	for key in params.keys():
		card.parameters[key] = params[key]
	return card


func _spawn_player_enemy(enemy_hp: float = 500.0) -> Array:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	player.stats.base[Stats.CRIT_CHANCE] = 0.0
	await _frames(1)
	var m := player.boons
	var enemy := ENEMY_SCENE.instantiate() as Enemy
	add_child(enemy)
	enemy.set_physics_process(false)
	enemy.global_position = Vector3(0.0, 0.0, -3.0)
	# 让敌人面向玩家（不处于背刺位），避免恐惧刀/枪的背刺暴击干扰伤害断言。
	enemy.look_at(Vector3(0.0, 0.0, 0.0), Vector3.UP)
	enemy.health.max_health = enemy_hp
	enemy.health.health = enemy_hp
	Events.enemy_registered.emit(enemy)
	await _frames(1)
	return [player, m, enemy]


func _hit(m: BoonManager, enemy: Enemy, amount: float, kind: StringName) -> float:
	var before := enemy.health.health
	m.apply_damage(enemy, amount, {
		"kind": kind, "proc_depth": 0, "damage_scaled": true,
		"position": enemy.global_position + Vector3.UP,
		"direction": Vector3.FORWARD,
	})
	return before - enemy.health.health


func _dash(m: BoonManager, player: Player) -> float:
	var charges := player.dash.charges()
	m.dispatch(&"dash_started", {
		"source": player, "position": player.global_position, "origin": player.global_position,
		"direction": Vector3(0.0, 0.0, -1.0), "duration": 0.2, "distance": 4.0,
	})
	return charges


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	get_tree().create_timer(90.0, true).timeout.connect(func() -> void:
		push_error("PRIDE EDICTS TEST TIMED OUT")
		get_tree().quit(2))
	await get_tree().process_frame
	get_tree().current_scene = null
	await _frames(2)

	await _test_enum_and_catalog()
	await _test_exclusive_pool_and_neutrality()
	await _test_pride_offers_prefer_prepared_slots()
	await _test_blade_link_triggers_gun_and_follows_core_change()
	await _test_requires_core_in_both_weapon_slots()
	await _test_gun_triggers_dash_core_without_cooldown()
	await _test_dash_triggers_gun_core()
	await _test_pulse_blade_links()
	await _test_cross_recursion_guard()
	await _test_cross_feedback_presentation()
	await _test_debuff_fragility()
	await _test_pride_door_e2e()

	print("PRIDE EDICTS TEST: %d checks, %d failed" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _test_enum_and_catalog() -> void:
	_check("BoonData.Sin preserves 0..3 and locks PRIDE=4, RIFT=5",
		int(BoonData.Sin.SLOTH) == 0 and int(BoonData.Sin.FEAR) == 1
		and int(BoonData.Sin.WRATH) == 2 and int(BoonData.Sin.SORROW) == 3
		and int(BoonData.Sin.PRIDE) == 4 and int(BoonData.Sin.RIFT) == 5)
	var all_cards := BoonCatalog.all()
	var pride_cards := BoonCatalog.pride_all()
	var legacy_count := 0
	for card in all_cards:
		if card.sin != BoonData.Sin.PRIDE:
			legacy_count += 1
	_check("58 legacy cards load intact alongside 12 Pride cross-weapon edicts",
		legacy_count == 58 and pride_cards.size() == 12 and all_cards.size() == 70,
		"legacy=%d pride=%d total=%d" % [legacy_count, pride_cards.size(), all_cards.size()])

	var seen: Dictionary = {}
	var all_valid := true
	var all_kinds := ["gun", "blade", "dash", "pulse"]
	var pair_names: Dictionary = {}
	for card in pride_cards:
		seen[card.id] = true
		if card.sin != BoonData.Sin.PRIDE or card.core or card.slot != BoonData.Slot.OTHER:
			all_valid = false
		if card.name.is_empty() or card.description.is_empty() or card.script_hook != PrideEffect:
			all_valid = false
		if BoonIdentity.identity(card) != "皇冠律令" or BoonIdentity.icon(card) == null:
			all_valid = false
		if not PrideEffect.CARD_PAIRS.has(card.id) or not PrideEffect.CARD_BASE_PARAMS.has(card.id):
			all_valid = false
		if not card.stat_modifiers.is_empty():
			all_valid = false
		if not is_equal_approx(float(card.parameters.get("chance", 0.0)), 0.5):
			all_valid = false
		var meta: Dictionary = PrideEffect.CARD_PAIRS.get(card.id, {})
		var fk: StringName = meta.get("from_kind", &"")
		var tk: StringName = meta.get("to_kind", &"")
		if fk == tk or not all_kinds.has(String(fk)) or not all_kinds.has(String(tk)):
			all_valid = false
		pair_names["%s>%s" % [String(fk), String(tk)]] = true
	for eid in PrideEffect.CARD_IDS:
		if not seen.has(eid):
			all_valid = false
	_check("All 12 Pride cards carry Sin.PRIDE, core=false, slot=OTHER, 12 directed weapon-pair metadata, base 50% chance, icon and PrideEffect hook",
		all_valid and pair_names.size() == 12, "pairs=%d valid=%s" % [pair_names.size(), str(all_valid)])

	var gun_blade := _pride_card("pride_gun_blade", BoonData.Rarity.COMMON)
	_check("Card copy matches the short weapon-link line",
		gun_blade != null and gun_blade.description == "枪械命中时，有 50% 概率触发一次战刃槽心魔的枪械效果。",
		gun_blade.description if gun_blade != null else "null")
	var base := _pride_card("pride_gun_dash", BoonData.Rarity.COMMON)
	var orig_rarity := base.rarity
	var rare := PrideEffect.with_rarity(base, BoonData.Rarity.RARE)
	var epic := PrideEffect.with_rarity(base, BoonData.Rarity.EPIC)
	_check("Rarity tiers raise the trigger chance 50% / 60% / 70% with no built-in cooldown and never mutate base",
		base.rarity == orig_rarity and epic.rarity == BoonData.Rarity.EPIC and epic != base
		and is_equal_approx(float(base.parameters.get("chance", 0.0)), 0.50)
		and is_equal_approx(float(rare.parameters.get("chance", 0.0)), 0.60)
		and is_equal_approx(float(epic.parameters.get("chance", 0.0)), 0.70)
		and not base.parameters.has("cooldown") and not rare.parameters.has("cooldown") and not epic.parameters.has("cooldown")
		and rare.description != base.description and epic.description != rare.description,
		"base=%s rare=%s epic=%s" % [str(base.parameters), str(rare.parameters), str(epic.parameters)])


func _test_exclusive_pool_and_neutrality() -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	await _frames(1)
	var manager := player.boons
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261207

	var leaked := false
	for i in 40:
		var normal := BoonOffers.pick(manager, rng, 3, -1, [], i < 8)
		for card in normal:
			if BoonData.is_neutral_sin(card.sin):
				leaked = true
	for sin_i in 4:
		var filtered := BoonOffers.pick(manager, rng, 3, sin_i)
		for card in filtered:
			if BoonData.is_neutral_sin(card.sin):
				leaked = true
	_check("Normal four-sin BoonOffers.pick never mixes in PRIDE or RIFT", not leaked)

	var draw1 := BoonOffers.pick_pride(rng, [], 3)
	var ids1: Array[String] = []
	var valid_draw := draw1.size() == 3
	for card in draw1:
		if card.sin != BoonData.Sin.PRIDE or card.core or card.slot != BoonData.Slot.OTHER or ids1.has(card.id):
			valid_draw = false
		ids1.append(card.id)
	_check("pick_pride returns 3 distinct neutral Pride cards (core=false, slot=OTHER)", valid_draw)

	var reroll := BoonOffers.pick_pride(rng, [], 3, ids1)
	var overlap := false
	for card in reroll:
		if ids1.has(card.id):
			overlap = true
	_check("pick_pride reroll avoids repeating previous 3 cards when pool permits", reroll.size() == 3 and not overlap)

	var draw_excl := BoonOffers.pick_pride(rng, ids1, 3)
	var owned_leaked := false
	for card in draw_excl:
		if ids1.has(card.id):
			owned_leaked = true
	_check("pick_pride excludes already-owned IDs", draw_excl.size() == 3 and not owned_leaked)

	var all_ids: Array[String] = []
	for c in BoonCatalog.pride_all():
		all_ids.append(c.id)
	_check("pick_pride returns [] when all 12 Pride cards are owned", BoonOffers.pick_pride(rng, all_ids, 3).is_empty())

	var p1 := _pride_card("pride_gun_dash", BoonData.Rarity.COMMON)
	var p2 := _pride_card("pride_dash_gun", BoonData.Rarity.EPIC)
	_check("Pride edicts can be equipped without any core sin boon",
		manager.can_equip(p1) and manager.equip(p1) and manager.can_equip(p2) and manager.equip(p2))
	var cores_empty := true
	for slot_idx in BoonData.CORE_SLOTS:
		if manager.slots[slot_idx].data != null:
			cores_empty = false
	_check("Equipping Pride edicts never occupies GUN/BLADE/DASH/PULSE core slots", cores_empty)

	manager.equip(WRATH_GUN)
	_check("Pride edicts do not falsely satisfy four-sin legendary trait count", not manager.can_equip(SLOTH_ETERNAL))
	manager.equip(SLOTH_BLADE)
	_check("Pride edicts do not block four-sin Dual boon unlock eligibility", manager.can_equip(DUAL_SLUMBER_MAGMA))

	var inspector := INSPECTOR_SCENE.instantiate() as BuildInspector
	inspector.player = player
	add_child(inspector)
	inspector.try_open()
	await _frames(1)
	var snap: Dictionary = inspector.snapshot()
	_check("BuildInspector opens cleanly with Pride edicts and preserves 4 core slots",
		snap.slots.size() == 4 and manager.traits.size() == 2)
	inspector.close(true)
	inspector.queue_free()

	player.queue_free()
	await _frames(1)


func _test_pride_offers_prefer_prepared_slots() -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	await _frames(1)
	var m := player.boons
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261219
	# 没有核心时：照常抽 3 张不同皇冠卡。
	var bare := BoonOffers.pick_pride(rng, [], 3, [], 0.0, BoonData.Rarity.COMMON, m)
	_check("Without any weapon core, pick_pride still returns 3 distinct cards",
		bare.size() == 3 and bare[0].id != bare[1].id and bare[1].id != bare[2].id and bare[0].id != bare[2].id)
	# 枪、刀、冲刺三槽都装核心：6 张可用联动内必出 3 张，不会出含脉冲槽的卡。
	m.equip(WRATH_GUN)
	m.equip(SLOTH_BLADE)
	m.equip(FEAR_DASH)
	var prepared := [&"gun", &"blade", &"dash"]
	var draw3 := BoonOffers.pick(m, rng, 3, BoonData.Sin.PRIDE)
	var all_prepared := draw3.size() == 3
	for card in draw3:
		var meta: Dictionary = PrideEffect.CARD_PAIRS.get(card.id, {})
		if not prepared.has(meta.get("from_kind")) or not prepared.has(meta.get("to_kind")):
			all_prepared = false
	_check("Pride offers prefer cards whose two weapon slots are prepared (3 of 6 usable cards, no pulse cards)",
		all_prepared, str(draw3.map(func(c): return c.id)))
	# 只有枪+冲刺两槽有核心：2 张可用卡都优先出，第 3 张才由其它卡补位。
	m.clear()
	m.equip(WRATH_GUN)
	m.equip(FEAR_DASH)
	var draw2 := BoonOffers.pick_pride(rng, [], 3, [], 0.0, BoonData.Rarity.COMMON, m)
	var ids: Array[String] = []
	for card in draw2:
		ids.append(card.id)
	_check("With gun+dash cores, both usable cards come first and one non-ready card fills the 3rd slot",
		draw2.size() == 3 and ids.has("pride_gun_dash") and ids.has("pride_dash_gun")
		and BoonOffers.pride_card_ready(draw2[0], m) and BoonOffers.pride_card_ready(draw2[1], m)
		and not BoonOffers.pride_card_ready(draw2[2], m),
		str(ids))
	# 重抽：可用的 2 张都已经展示过时仍优先重复可用的，而不是给未展示但不可用的卡。
	var reroll := BoonOffers.pick_pride(rng, [], 3, draw2, 0.0, BoonData.Rarity.COMMON, m)
	var reroll_ids: Array[String] = []
	for card in reroll:
		reroll_ids.append(card.id)
	_check("Reroll still prefers the prepared weapon cards when available alternatives are not usable",
		reroll_ids.has("pride_gun_dash") and reroll_ids.has("pride_dash_gun"), str(reroll_ids))
	player.queue_free()
	await _frames(1)


func _test_blade_link_triggers_gun_and_follows_core_change() -> void:
	var trio: Array = await _spawn_player_enemy()
	var player: Player = trio[0]
	var m: BoonManager = trio[1]
	var enemy: Enemy = trio[2]
	# 战刃=恐惧（来源），枪槽=暴怒核心（借用心魔）；选「刃起枪响」后战刃命中触发暴怒系的战刃效果（击退）。
	m.equip(FEAR_BLADE)
	m.equip(WRATH_GUN)
	m.equip(_forced("pride_blade_gun"))
	var delta := _hit(m, enemy, 50.0, &"blade")
	_check("Blade hit triggers the borrowed sin's blade effect (Wrath blade knock, 50% linked damage)",
		is_equal_approx(delta, 75.0) and enemy.get_node_or_null("SpiteStatus") != null,
		"delta=%.2f" % delta)

	# 把枪槽核心换成怠惰（怠惰枪核心只提供心魔）：同一张「刀→枪」卡依然生效，额外触发怠惰系的战刃效果（挂迟滞）。
	m.equip(SLOTH_GUN)
	m._physics_process(0.7)
	delta = _hit(m, enemy, 50.0, &"blade")
	var sloth := m.effect_for(SlothEffect) as SlothEffect
	_check("After swapping the gun-slot core sin, the same blade->gun card now triggers the new sin's blade effect (Sloth latency)",
		is_equal_approx(delta, 75.0) and sloth != null and sloth.has_latency(enemy),
		"delta=%.2f latency=%s" % [delta, str(sloth != null and sloth.has_latency(enemy))])
	player.queue_free()
	enemy.queue_free()
	await _frames(1)


func _test_requires_core_in_both_weapon_slots() -> void:
	# 1) 有来源核心（战刃），但枪槽没有核心可借 → 不触发。
	var trio: Array = await _spawn_player_enemy()
	var player: Player = trio[0]
	var m: BoonManager = trio[1]
	var enemy: Enemy = trio[2]
	m.equip(FEAR_BLADE)
	m.equip(_forced("pride_blade_gun"))
	var delta := _hit(m, enemy, 50.0, &"blade")
	_check("Blade->gun does NOT trigger while the gun slot has no core to borrow",
		is_equal_approx(delta, 50.0) and enemy.get_node_or_null("SpiteStatus") == null, "delta=%.2f" % delta)

	# 枪槽装上核心（任意心魔）后立刻恢复联动：来源核心是恐惧、借用核心是暴怒，不再要求同系。
	m.equip(WRATH_GUN)
	delta = _hit(m, enemy, 50.0, &"blade")
	_check("Adding any gun-slot core re-enables the link (Fear blade borrows Wrath's blade effect, cross-sin allowed)",
		is_equal_approx(delta, 75.0) and enemy.get_node_or_null("SpiteStatus") != null, "delta=%.2f" % delta)
	player.queue_free()
	enemy.queue_free()
	await _frames(1)

	# 2) 枪槽有核心可借，但来源战刃槽没有核心 → 不触发。
	var trio2: Array = await _spawn_player_enemy()
	var player2: Player = trio2[0]
	var m2: BoonManager = trio2[1]
	var enemy2: Enemy = trio2[2]
	m2.equip(WRATH_GUN)
	m2.equip(_forced("pride_blade_gun"))
	delta = _hit(m2, enemy2, 50.0, &"blade")
	_check("Blade->gun does NOT trigger without a core in the blade slot (source weapon needs a core)",
		is_equal_approx(delta, 50.0) and enemy2.get_node_or_null("SpiteStatus") == null, "delta=%.2f" % delta)
	player2.queue_free()
	enemy2.queue_free()
	await _frames(1)


func _test_gun_triggers_dash_core_without_cooldown() -> void:
	var trio: Array = await _spawn_player_enemy()
	var player: Player = trio[0]
	var m: BoonManager = trio[1]
	var enemy: Enemy = trio[2]
	# 枪=暴怒（来源），冲刺=恐惧（借用心魔）；「枪驰影随」让枪械命中触发恐惧系的枪械效果（凝视穿刺=恐慌）。
	m.equip(WRATH_GUN)
	m.equip(FEAR_DASH)
	m.equip(_forced("pride_gun_dash"))
	var fear := m.effect_for(FearEffect) as FearEffect
	var delta := _hit(m, enemy, 50.0, &"gun")
	_check("Gun hit triggers borrowed sin's gun effect (Fear gun panic) without using a dash charge",
		is_equal_approx(delta, 75.0) and fear != null and fear.has_panic(enemy) and player.dash.charges() >= 1,
		"delta=%.2f panic=%s" % [delta, str(fear != null and fear.has_panic(enemy))])
	var panic_status := enemy.get_node_or_null("PanicFlawStatus") as PanicFlawStatus
	if panic_status != null:
		panic_status.permanent = false
		panic_status.remaining = 0.0
	var second_delta := _hit(m, enemy, 50.0, &"gun")
	_check("No built-in cooldown: an immediate second gun hit triggers the linked gun effect again",
		is_equal_approx(second_delta, 75.0) and fear != null and fear.has_panic(enemy),
		"delta=%.2f panic=%s" % [second_delta, str(fear != null and fear.has_panic(enemy))])
	if panic_status != null:
		panic_status.permanent = false
		panic_status.remaining = 0.0
	# 把冲刺核心换成怠惰：同一张「枪→冲刺」卡继续生效，追加效果跟随新心魔（怠惰枪=迟滞），不再恐慌。
	m.equip(SLOTH_DASH)
	m._physics_process(0.7)
	delta = _hit(m, enemy, 50.0, &"gun")
	var sloth := m.effect_for(SlothEffect) as SlothEffect
	_check("After swapping the dash-slot core sin, the same gun->dash card triggers the new sin's gun effect (Sloth latency)",
		is_equal_approx(delta, 75.0) and sloth != null and sloth.has_latency(enemy) and fear != null and not fear.has_panic(enemy),
		"delta=%.2f latency=%s panic=%s" % [delta, str(sloth != null and sloth.has_latency(enemy)), str(fear != null and fear.has_panic(enemy))])
	player.queue_free()
	enemy.queue_free()
	await _frames(1)


func _test_dash_triggers_gun_core() -> void:
	var trio: Array = await _spawn_player_enemy()
	var player: Player = trio[0]
	var m: BoonManager = trio[1]
	var enemy: Enemy = trio[2]
	# 冲刺=恐惧（来源），枪槽=暴怒核心（借用心魔）；「影掠枪鸣」在冲刺时触发暴怒系的冲刺效果（撞角击退），对最近敌人。
	m.equip(FEAR_DASH)
	m.equip(WRATH_GUN)
	m.equip(_forced("pride_dash_gun"))
	var before_hp := enemy.health.health
	var charges := _dash(m, player)
	var delta := before_hp - enemy.health.health
	_check("Dash triggers the borrowed sin's dash effect (Wrath ram knock) on the nearest enemy without spending a charge",
		is_equal_approx(delta, 0.0) and enemy.get_node_or_null("SpiteStatus") != null and player.dash.charges() == charges,
		"delta=%.2f spite=%s" % [delta, str(enemy.get_node_or_null("SpiteStatus") != null)])
	player.queue_free()
	enemy.queue_free()
	await _frames(1)


func _test_pulse_blade_links() -> void:
	# 脉冲=暴怒（来源），战刃槽=怠惰（借用心魔）；「脉涌刃起」让脉冲命中触发怠惰系的脉冲效果（琥珀脉冲球），不占 C 键冷却。
	var trio: Array = await _spawn_player_enemy()
	var player: Player = trio[0]
	var m: BoonManager = trio[1]
	var enemy: Enemy = trio[2]
	m.equip(WRATH_PULSE)
	m.equip(SLOTH_BLADE)
	m.equip(_forced("pride_pulse_blade"))
	_hit(m, enemy, 40.0, &"pulse")
	var sloth := m.effect_for(SlothEffect) as SlothEffect
	var orbs: Array = sloth.get("_pulse_orbs") if sloth != null else []
	_check("Pulse hit triggers the borrowed sin's pulse effect (Sloth pulse orb) without using the C-key cooldown",
		orbs.size() == 1 and is_equal_approx(m.pulse_cooldown_remaining, 0.0),
		"orbs=%d cd=%.2f" % [orbs.size(), m.pulse_cooldown_remaining])
	player.queue_free()
	enemy.queue_free()
	await _frames(1)

	# 战刃=恐惧（来源），脉冲槽=暴怒核心（借用心魔）；「刃落脉涌」让战刃命中触发暴怒系的战刃效果（击退）。
	var trio2: Array = await _spawn_player_enemy()
	var player2: Player = trio2[0]
	var m2: BoonManager = trio2[1]
	var enemy2: Enemy = trio2[2]
	m2.equip(FEAR_BLADE)
	m2.equip(WRATH_PULSE)
	m2.equip(_forced("pride_blade_pulse"))
	var delta := _hit(m2, enemy2, 50.0, &"blade")
	_check("Blade hit triggers the borrowed sin's blade effect (Wrath blade knock) at 50% linked damage",
		is_equal_approx(delta, 75.0) and enemy2.get_node_or_null("SpiteStatus") != null,
		"delta=%.2f" % delta)
	player2.queue_free()
	enemy2.queue_free()
	await _frames(1)


func _test_cross_recursion_guard() -> void:
	var trio: Array = await _spawn_player_enemy(1000.0)
	var player: Player = trio[0]
	var m: BoonManager = trio[1]
	var enemy: Enemy = trio[2]
	# 枪=暴怒、冲刺=恐惧；同时带「枪→冲刺」（枪命中触发恐惧枪=恐慌）与「冲刺→枪」（冲刺触发暴怒冲刺=撞角）。
	m.equip(WRATH_GUN)
	m.equip(FEAR_DASH)
	m.equip(_forced("pride_gun_dash"))
	m.equip(_forced("pride_dash_gun"))
	var fear := m.effect_for(FearEffect) as FearEffect
	var delta := _hit(m, enemy, 50.0, &"gun")
	_check("Gun hit borrows Fear gun panic and the linked hit is marked cross_triggered",
		is_equal_approx(delta, 75.0) and fear != null and fear.has_panic(enemy), "delta=%.2f" % delta)
	var decoys_before: int = (fear.get("_decoys") as Array).size() if fear != null else 0
	var hp_before := enemy.health.health
	_dash(m, player)
	var delta_dash := hp_before - enemy.health.health
	var decoys_after: int = (fear.get("_decoys") as Array).size() if fear != null else 0
	# 冲刺自身召 1 个诱饵；交叉冲刺效果（暴怒撞角）带 cross_triggered，不会反触发「枪→冲刺」再召一次或再打伤害。
	_check("Dash forward-triggers Wrath dash effect without bouncing back into another gun->dash link",
		is_equal_approx(delta_dash, 0.0) and decoys_after == decoys_before + 1 and enemy.get_node_or_null("SpiteStatus") != null,
		"delta=%.2f decoys=%d->%d" % [delta_dash, decoys_before, decoys_after])
	player.queue_free()
	enemy.queue_free()
	await _frames(1)


func _test_cross_feedback_presentation() -> void:
	var trio: Array = await _spawn_player_enemy(1000.0)
	var player: Player = trio[0]
	var m: BoonManager = trio[1]
	var enemy: Enemy = trio[2]
	# 战刃=恐惧，枪槽=暴怒核心；「刃起枪响」借暴怒 → 联律触发时提示应标注暴怒。
	m.equip(FEAR_BLADE)
	m.equip(WRATH_GUN)
	m.equip(_forced("pride_blade_gun"))
	var layer := CombatFeedbackLayer.new()
	add_child(layer)
	layer.setup(player)
	await _frames(1)
	var fired: Array = []
	m.cross_link_fired.connect(func(card_id: String, from_kind: StringName, to_kind: StringName, to_sin: int, pos: Vector3) -> void:
		fired.append([card_id, from_kind, to_kind, to_sin, pos]))
	var feedback_before := m._feedback.size()
	var delta := _hit(m, enemy, 50.0, &"blade")
	_check("Cross trigger emits cross_link_fired and spawns a sin-colored feedback burst",
		is_equal_approx(delta, 75.0) and fired.size() == 1
		and str(fired[0][0]) == "pride_blade_gun" and fired[0][1] == &"blade"
		and fired[0][2] == &"gun" and int(fired[0][3]) == BoonData.Sin.WRATH
		and m._feedback.size() >= feedback_before + 1,
		"delta=%.2f fired=%s fb=%d->%d" % [delta, str(fired), feedback_before, m._feedback.size()])
	var expected_tint: Color = BoonPalette.COLORS[int(BoonData.Sin.WRATH)]
	_check("Cross-Link hit marker pops in the borrowed sin color without a crosshair banner",
		layer.hitmarker.modulate.is_equal_approx(expected_tint) and layer.get("cross_text") == null,
		"marker=%s" % str(layer.hitmarker.modulate))
	_check("Cross-Link trigger plays a dedicated chime cue",
		is_instance_valid(layer.cross_audio) and layer.cross_audio.stream != null
		and is_equal_approx(layer.cross_audio.pitch_scale, 1.0 + 0.05 * float(BoonData.Sin.WRATH)))
	# 联律伤害数字应染成目标心魔色并比普通白字更大。
	var normal_entry: DamageNumbers.Entry = layer.damage_numbers.spawn_number(Vector3.ZERO, 12.0)
	var cross_entry: DamageNumbers.Entry = layer.damage_numbers.spawn_number(Vector3.ZERO, 12.0, false, false, false, false, false, int(BoonData.Sin.WRATH))
	var expected_number: Color = BoonPalette.COLORS[int(BoonData.Sin.WRATH)].lerp(Color.WHITE, 0.18)
	_check("Cross-Link damage number is sin-colored and larger than a normal number",
		normal_entry.color == DamageNumbers.COLOR_NORMAL and cross_entry.color.is_equal_approx(expected_number)
		and cross_entry.font_size == normal_entry.font_size + 6
		and cross_entry.lifetime > normal_entry.lifetime,
		"normal=%d cross=%d" % [normal_entry.font_size, cross_entry.font_size])
	player.queue_free()
	enemy.queue_free()
	layer.queue_free()
	await _frames(1)


func _test_debuff_fragility() -> void:
	var trio: Array = await _spawn_player_enemy(1000.0)
	var player: Player = trio[0]
	var m: BoonManager = trio[1]
	var enemy: Enemy = trio[2]

	m.set_status(enemy, &"test_slow", 30.0, 0.5)
	_check("Single debuff kind counts as 1 (no fragility yet)",
		m.enemy_debuff_kinds(enemy) == 1, "kinds=%d" % m.enemy_debuff_kinds(enemy))
	var d1 := _hit(m, enemy, 100.0, &"proc")
	_check("One debuff kind grants no bonus damage", is_equal_approx(d1, 100.0), "d1=%.2f" % d1)

	m.set_status(enemy, &"sloth_latency", 30.0, 0.5)
	_check("Two distinct kinds grant +8% damage and +3% crit",
		m.enemy_debuff_kinds(enemy) == 2 and is_equal_approx(m.debuff_crit_bonus(enemy), 0.03),
		"kinds=%d crit=%.3f" % [m.enemy_debuff_kinds(enemy), m.debuff_crit_bonus(enemy)])
	var d2 := _hit(m, enemy, 100.0, &"proc")
	_check("Two debuff kinds raise incoming damage by 8%", is_equal_approx(d2, 108.0), "d2=%.2f" % d2)

	var panic := PanicFlawStatus.new()
	panic.actor = enemy
	panic.health = enemy.health
	enemy.add_child(panic)
	panic.apply(30.0, false, 1)
	_check("Adding panic facets reaches 3 distinct debuff kinds",
		m.enemy_debuff_kinds(enemy) == 3, "kinds=%d" % m.enemy_debuff_kinds(enemy))

	var hp_before := enemy.health.health
	m._physics_process(0.2)
	var breakdown_delta := hp_before - enemy.health.health
	_check("Three distinct kinds trigger breakdown: 18 + 6x3 = 36 damage and 15% vulnerability for 3s",
		is_equal_approx(breakdown_delta, 36.0) and enemy.counter_vulnerable_left > 0.0 and enemy.counter_vulnerable_bonus >= 0.149,
		"delta=%.2f vuln_left=%.2f bonus=%.2f" % [breakdown_delta, enemy.counter_vulnerable_left, enemy.counter_vulnerable_bonus])

	hp_before = enemy.health.health
	m._physics_process(0.2)
	_check("Breakdown has a 6s per-target cooldown and does not fire twice immediately",
		is_equal_approx(enemy.health.health, hp_before))

	player.queue_free()
	enemy.queue_free()
	await _frames(1)


func _test_pride_door_e2e() -> void:
	var prev_path := MetaProgression.override_path
	MetaProgression.override_path = "user://pride_edicts_test_%d.json" % OS.get_process_id()
	MetaProgression.load_save()
	RunDirector.reset_run()
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(4242, false)
	RunDirector.room_index = RunDirector.ROOM_BRANCH
	RunDirector.entry_reward_claimed = true

	var first := _pride_card("pride_gun_dash", BoonData.Rarity.COMMON)
	var second := _pride_card("pride_dash_gun", BoonData.Rarity.RARE)
	RunDirector.boons = [first, second]
	RunDirector.boon_levels = {"pride_gun_dash": 1, "pride_dash_gun": 1}
	RunDirector.boon_rarities = {
		"pride_gun_dash": int(BoonData.Rarity.COMMON),
		"pride_dash_gun": int(BoonData.Rarity.RARE),
	}
	RunDirector.current_room_reward = int(DoorRewardMarker.Reward.PRIDE)
	RunDirector._reward_bound_floor = 0
	RunDirector._reward_bound_room = RunDirector.ROOM_BRANCH

	RunDirector.install_stage(SLOTH_STAGE)
	await _frames(4)
	var stage := RunDirector.current_stage as RealmStage
	stage.player.set_physics_process(false)
	await _clear_stage(stage)

	stage.claim_talent()
	await _frames(2)
	var picker := stage.selection as BoonPicker
	var offer_ok := is_instance_valid(picker) and picker._offered.size() == 3
	var first_ids: Array[String] = []
	if offer_ok:
		for c in picker._offered:
			if c.sin != BoonData.Sin.PRIDE or c.core or c.slot != BoonData.Slot.OTHER:
				offer_ok = false
			if c.id == "pride_gun_dash" or c.id == "pride_dash_gun" or first_ids.has(c.id):
				offer_ok = false
			first_ids.append(c.id)
	_check("PRIDE door F-claim opens BoonPicker with 3 distinct unowned cross-weapon cards and a visible Pride quote",
		offer_ok and is_instance_valid(picker._pride_quote) and picker._pride_quote.visible and not picker._pride_quote.text.is_empty())

	stage.rerolls_remaining = 2
	stage._reroll_reward()
	await _frames(1)
	var reroll_ok := picker._offered.size() == 3
	for c in picker._offered:
		if c.sin != BoonData.Sin.PRIDE or first_ids.has(c.id):
			reroll_ok = false
	_check("PRIDE picker reroll draws 3 fresh Pride cards without leaking four-sin cards", reroll_ok)

	var picked_card: BoonData = picker._offered[0]
	picker._choose(picked_card)
	await _frames(2)
	_check("Choosing a Pride card equips it without occupying core slots and unlocks exits",
		stage.player.boons.has(picked_card.id) and stage.exit_ready
		and stage.player.boons.slots[BoonData.Slot.GUN].data == null
		and stage.player.boons.slots[BoonData.Slot.PULSE].data == null)

	RunDirector.capture_player(stage.player)
	RunDirector.advance_room()
	var snap := RunDirector._active_run_snapshot()
	var restored = load("res://autoload/run_director.gd").new()
	add_child(restored)
	_check("Snapshot preserves Pride rolled rarities",
		restored.restore_snapshot(snap)
		and int(restored.boon_rarities.get("pride_dash_gun", -1)) == int(BoonData.Rarity.RARE))
	var bad_snap := snap.duplicate(true)
	bad_snap["boon_rarities"] = {"missing_boon": 2}
	_check("MetaProgression rejects snapshot with boon_rarities referencing unowned boon",
		not MetaProgression.save_active_run(bad_snap))
	restored.queue_free()

	if is_instance_valid(RunDirector.current_stage):
		RunDirector.current_stage.free()
		RunDirector.current_stage = null
		get_tree().current_scene = null
	RunDirector.reset_run()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(MetaProgression.override_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(MetaProgression.override_path + suffix))
	MetaProgression.override_path = prev_path


func _clear_stage(stage: RealmStage) -> void:
	stage.wave_spawned.connect(func(s: RealmStage, _w: int, _t: int) -> void:
		for actor in s.enemies:
			actor.set_physics_process(false))
	var guard := 0
	while (stage.living_enemies() > 0 or stage.has_pending_waves()) and guard < 16:
		for actor in stage.enemies:
			actor.set_physics_process(false)
			if is_instance_valid(actor) and not actor.health.is_dead():
				actor.health.apply_damage(100000.0, Hitbox.BodyPart.BODY, stage.player, {"true_damage": true})
		await _frames(4)
		guard += 1
