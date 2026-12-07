extends Node
## M2-2 Headless Acceptance Suite:
## 1) Crown Supply Shop: 0 enemies, 2 unlocked doors on entry, 3 black-gold pedestals,
##    exact pricing (150/100/125/60/80 + 220 reserved Hammer), Pride fallback & stub,
##    deterministic shelf + save/reload persistence, all item effects, insufficient dust guard.
## 2) Shielded Elite Miniboss Rooms: all 4 realms deterministic encounters & clears,
##    1.6x HP & shield vs ordinary shielded elite, M1-3 +15 Mind Dust on elite kill,
##    RARE+ & 2x Epic weight boon reward (including reroll), Lv+2 Resonance reward.

var _passed := 0
var _failed := 0


func _check(label: String, condition: bool, detail := "") -> void:
	if condition:
		_passed += 1
		print("PASS: " + label)
	else:
		_failed += 1
		push_error("FAIL: " + label + ("" if detail.is_empty() else " — " + detail))


func _frames(count: int = 3) -> void:
	for _i in count:
		await get_tree().physics_frame
	await get_tree().process_frame


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	await get_tree().process_frame
	get_tree().current_scene = null

	await _test_shop_pricing_and_determinism()
	await _test_shop_room_flow_and_effects()
	await _test_shop_save_reload_consistency()
	await _test_miniboss_four_realms_and_stats()
	await _test_miniboss_rewards_rare_and_double_resonance()
	await _test_codex_r1_regressions()

	RunDirector.reset_run()
	print("M2 SHOP & MINIBOSS SUMMARY: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_shop_pricing_and_determinism() -> void:
	_check("Shop exact prices (150/150/220/100/125/60/80)",
		ShopPedestal.price_for(ShopPedestal.ItemKind.BOON) == 150
		and ShopPedestal.price_for(ShopPedestal.ItemKind.PRIDE_EDICT) == 150
		and ShopPedestal.price_for(ShopPedestal.ItemKind.HAMMER) == 220
		and ShopPedestal.price_for(ShopPedestal.ItemKind.RESONANCE) == 100
		and ShopPedestal.price_for(ShopPedestal.ItemKind.VITALITY) == 125
		and ShopPedestal.price_for(ShopPedestal.ItemKind.HEAL) == 60
		and ShopPedestal.price_for(ShopPedestal.ItemKind.REROLL) == 80)

	var a := ShopPedestal.build_shop_offers(202612, 1, 2, 2)
	var b := ShopPedestal.build_shop_offers(202612, 1, 2, 2)
	_check("Shop shelf generation is 100% deterministic for same seed/depth/realm/room",
		a.size() == 3 and b.size() == 3
		and int(a[0]["item_kind"]) == int(b[0]["item_kind"])
		and int(a[1]["item_kind"]) == int(b[1]["item_kind"])
		and int(a[2]["item_kind"]) == int(b[2]["item_kind"]))

	# Verify Pride graceful fallback when Pride enum/pool is not yet merged, and stub activation when present.
	var saw_pride_stub := false
	var saw_hammer_stub := false
	var saw_resonance := false
	var saw_vitality := false
	var saw_heal := false
	var saw_reroll := false
	var fallback_only_boon := true
	for s in range(100, 140):
		var default_shelf := ShopPedestal.build_shop_offers(s, 0, s % 4, 2)
		if not ShopPedestal.has_pride_pool():
			if int(default_shelf[0]["item_kind"]) != ShopPedestal.ItemKind.BOON:
				fallback_only_boon = false
		if int(default_shelf[1]["item_kind"]) == ShopPedestal.ItemKind.RESONANCE:
			saw_resonance = true
		elif int(default_shelf[1]["item_kind"]) == ShopPedestal.ItemKind.VITALITY:
			saw_vitality = true
		if int(default_shelf[2]["item_kind"]) == ShopPedestal.ItemKind.HEAL:
			saw_heal = true
		elif int(default_shelf[2]["item_kind"]) == ShopPedestal.ItemKind.REROLL:
			saw_reroll = true

		var stub_shelf := ShopPedestal.build_shop_offers(s, 0, s % 4, 2, null, {
			"pride_pool_available": true,
			"allow_hammer": true,
		})
		if int(stub_shelf[0]["item_kind"]) == ShopPedestal.ItemKind.PRIDE_EDICT:
			saw_pride_stub = true
		if int(stub_shelf[0]["item_kind"]) == ShopPedestal.ItemKind.HAMMER:
			saw_hammer_stub = true

	_check("Slot 1 gracefully falls back to BOON when Pride pool absent", fallback_only_boon)
	_check("Slot 1 supports Pride (150) & M3 Hammer (220) extensions via pool check",
		saw_pride_stub and saw_hammer_stub)
	_check("Slot 2 rolls RESONANCE/VITALITY and Slot 3 rolls HEAL/REROLL",
		saw_resonance and saw_vitality and saw_heal and saw_reroll)


func _test_shop_room_flow_and_effects() -> void:
	# Stage A: Test BOON (150), VITALITY (125), HEAL (60) + insufficient dust + double-buy block + proximity F
	RunDirector.reset_run()
	RunDirector.add_mind_dust(100) # Deliberately < 150 to test insufficient dust guard

	var stage := preload("res://maps/realms/sloth_rest.tscn").instantiate() as RealmStage
	stage.rest_room = false
	stage.shop_room = true
	stage.room_type = RunDirector.ROOM_TYPE_SHOP
	stage.room_index = 2
	stage.run_seed = 77701
	stage.shop_offer_options = {
		"override_offers": [
			ShopPedestal.ItemKind.BOON,
			ShopPedestal.ItemKind.VITALITY,
			ShopPedestal.ItemKind.HEAL,
		],
	}
	stage.configure_run(0, [], [], 50.0, [])
	var failed_events: Array[Dictionary] = []
	stage.shop_purchase_failed.connect(func(_s, idx, title, price, cur):
		failed_events.append({"idx": idx, "title": title, "price": price, "cur": cur}))
	add_child(stage)
	await _frames(4)

	_check("Shop room spawns 0 enemies, clears on arrival, and immediately unlocks 2 normal exit doors",
		stage.enemies.is_empty()
		and stage.cleared
		and stage.exit_ready
		and stage.exit_door_entries.size() == 2
		and stage.shop_pedestals.size() == 3
		and stage.get_node_or_null("ShopPlaceholderNotice") == null)

	# Insufficient dust must not deduct, must emit shop_purchase_failed, must not mark sold out or open picker.
	var denied := stage.purchase_shop_pedestal(0)
	_check("Insufficient Mind Dust blocks purchase with 0 deduction and no effect",
		not denied
		and RunDirector.mind_dust == 100
		and not stage.shop_pedestals[0].sold_out
		and not is_instance_valid(stage.selection)
		and failed_events.size() == 1
		and int(failed_events[0]["price"]) == 150)

	# Add enough dust to buy all 3 slots: 150 + 125 + 60 = 335 (total 435, expect 100 left)
	RunDirector.add_mind_dust(335)

	# Buy Slot 0 (BOON, 150) via proximity interaction (F)
	stage.player.position = stage.shop_pedestals[0].global_position + Vector3(0.0, 0.1, 1.8)
	await _frames(2)
	_check("Approaching pedestal activates can_interact_shop() and nearest_shop_pedestal()",
		stage.can_interact_shop() and stage.nearest_shop_pedestal() == stage.shop_pedestals[0])

	var bought_boon := stage.request_shop_purchase()
	await _frames(2)
	_check("Buying BOON (150) deducts dust, marks sold out, and opens BoonPicker",
		bought_boon
		and RunDirector.mind_dust == 285
		and stage.shop_pedestals[0].sold_out
		and is_instance_valid(stage.selection)
		and not stage.selection._offered.is_empty())

	# Complete boon pick and verify the 2 exit doors stay intact & unlocked
	var picked_card: BoonData = stage.selection._offered[0]
	stage.selection._choose(picked_card)
	await _frames(2)
	_check("Completing shop BoonPicker equips boon and keeps 2 exit doors unlocked",
		stage.player.boons.has(picked_card.id)
		and stage.exit_ready
		and stage.exit_door_entries.size() == 2)

	# Attempting to buy sold-out slot 0 again must fail and deduct 0 dust
	var second_buy := stage.purchase_shop_pedestal(0)
	_check("Sold-out pedestal cannot be purchased twice",
		not second_buy and RunDirector.mind_dust == 285)

	# Buy Slot 2 (HEAL, 60): player starts at 50/100 HP -> +40% (40 HP) => 90/100 HP
	var hp_before_heal := stage.player.health.health
	var bought_heal := stage.purchase_shop_pedestal(2)
	_check("Buying HEAL (60) heals +40% max HP and deducts 60 dust",
		bought_heal
		and RunDirector.mind_dust == 225
		and stage.shop_pedestals[2].sold_out
		and is_equal_approx(stage.player.health.health - hp_before_heal, 40.0))

	# Buy Slot 1 (VITALITY, 125): max HP 100 -> 125 AND current HP 90 -> 115
	var max_before := stage.player.health.max_health
	var cur_before := stage.player.health.health
	var bought_vit := stage.purchase_shop_pedestal(1)
	_check("Buying VITALITY (125) grants +25 max HP and heals +25 HP",
		bought_vit
		and RunDirector.mind_dust == 100
		and stage.shop_pedestals[1].sold_out
		and is_equal_approx(stage.player.health.max_health - max_before, 25.0)
		and is_equal_approx(stage.player.health.health - cur_before, 25.0)
		and stage.all_shop_sold_out())

	stage.queue_free()
	await _frames(2)

	# Stage B: Test RESONANCE (100) + REROLL (80) + PRIDE_EDICT graceful fallback (150)
	RunDirector.reset_run()
	RunDirector.add_mind_dust(350)
	var sloth_core := load("res://buffs/resources/sloth/sloth_gun_pulse.tres") as BoonData
	var stage2 := preload("res://maps/realms/fear_rest.tscn").instantiate() as RealmStage
	stage2.rest_room = false
	stage2.shop_room = true
	stage2.room_type = RunDirector.ROOM_TYPE_SHOP
	stage2.room_index = 2
	stage2.rerolls_remaining = 2
	stage2.shop_offer_options = {
		"override_offers": [
			ShopPedestal.ItemKind.PRIDE_EDICT,
			ShopPedestal.ItemKind.RESONANCE,
			ShopPedestal.ItemKind.REROLL,
		],
	}
	stage2.configure_run(0, [], [], 100.0, [sloth_core], {sloth_core.id: 1})
	add_child(stage2)
	await _frames(4)

	# Buy RESONANCE (100) -> opens ResonancePicker -> upgrades sloth_core Lv.1 -> Lv.2
	var bought_res := stage2.purchase_shop_pedestal(1)
	await _frames(2)
	_check("Buying RESONANCE (100) deducts 100 dust and opens ResonancePicker",
		bought_res
		and RunDirector.mind_dust == 250
		and stage2.shop_pedestals[1].sold_out
		and is_instance_valid(stage2.resonance_selection))
	var res_picker := stage2.resonance_selection as ResonancePicker
	res_picker._choose(sloth_core)
	await _frames(2)
	_check("Shop ResonancePicker upgrades boon Lv.1 -> Lv.2 and keeps exits unlocked",
		stage2.player.boons.get_boon_level(sloth_core.id) == 2
		and stage2.exit_ready
		and stage2.exit_door_entries.size() == 2)

	# Buy REROLL (80) -> rerolls_remaining 2 -> 3
	var bought_reroll := stage2.purchase_shop_pedestal(2)
	_check("Buying REROLL (80) increments rerolls_remaining (+1) and deducts 80 dust",
		bought_reroll
		and RunDirector.mind_dust == 170
		and stage2.shop_pedestals[2].sold_out
		and stage2.rerolls_remaining == 3)

	# Buy PRIDE_EDICT (150) -> opens BoonPicker cleanly (graceful fallback if M2-3 absent)
	var bought_pride := stage2.purchase_shop_pedestal(0)
	await _frames(2)
	_check("Buying PRIDE_EDICT (150) deducts 150 dust and opens valid BoonPicker",
		bought_pride
		and RunDirector.mind_dust == 20
		and stage2.shop_pedestals[0].sold_out
		and is_instance_valid(stage2.selection)
		and not stage2.selection._offered.is_empty())
	stage2.selection.dismiss_for_transition()
	stage2.queue_free()
	await _frames(2)


func _test_shop_save_reload_consistency() -> void:
	RunDirector.reset_run()
	RunDirector.begin_run(445566, false)
	RunDirector.floor_index = 0
	RunDirector.room_index = RunDirector.ROOM_BRANCH
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_SHOP
	RunDirector.current_room_reward = int(DoorRewardMarker.Reward.SHOP)
	RunDirector.floor_shop_visited = true
	RunDirector.add_mind_dust(300)
	RunDirector.shop_purchased_slots = [1]
	var snap := RunDirector.snapshot()
	_check("RunDirector snapshot includes valid shop_purchased_slots and passes MetaProgression validation",
		snap.has("shop_purchased_slots")
		and MetaProgression._valid_active_run(snap, {}))

	var expected_shelf := ShopPedestal.build_shop_offers(RunDirector.run_seed, 0, RunDirector.current_realm(), RunDirector.ROOM_BRANCH)
	RunDirector.reset_run()
	var restored_ok := RunDirector.restore_snapshot(snap)
	var reloaded_shelf := ShopPedestal.build_shop_offers(RunDirector.run_seed, 0, RunDirector.current_realm(), RunDirector.ROOM_BRANCH)
	_check("Restoring shop snapshot preserves purchased slots and deterministic shelf",
		restored_ok
		and RunDirector.shop_purchased_slots == [1]
		and int(expected_shelf[0]["item_kind"]) == int(reloaded_shelf[0]["item_kind"])
		and int(expected_shelf[1]["item_kind"]) == int(reloaded_shelf[1]["item_kind"])
		and int(expected_shelf[2]["item_kind"]) == int(reloaded_shelf[2]["item_kind"]))

	# Verify mounted stage respects restored shop_purchased_slots
	var shop_stage := preload("res://maps/realms/sloth_rest.tscn").instantiate() as RealmStage
	shop_stage.rest_room = false
	shop_stage.shop_room = true
	shop_stage.room_type = RunDirector.ROOM_TYPE_SHOP
	shop_stage.room_index = RunDirector.ROOM_BRANCH
	shop_stage.run_seed = RunDirector.run_seed
	shop_stage.shop_purchased_slots = RunDirector.shop_purchased_slots.duplicate()
	shop_stage.configure_run(0, [], [], 100.0, [])
	add_child(shop_stage)
	await _frames(3)
	_check("Reloaded shop stage marks previously purchased slot as sold_out",
		not shop_stage.shop_pedestals[0].sold_out
		and shop_stage.shop_pedestals[1].sold_out
		and not shop_stage.shop_pedestals[2].sold_out)
	shop_stage.queue_free()
	await _frames(2)


func _test_miniboss_four_realms_and_stats() -> void:
	var scenes := [
		{"realm": 0, "name": "sloth", "path": "res://maps/realms/sloth_1.tscn"},
		{"realm": 1, "name": "fear", "path": "res://maps/realms/fear_1.tscn"},
		{"realm": 2, "name": "wrath", "path": "res://maps/realms/wrath_1.tscn"},
		{"realm": 3, "name": "sorrow", "path": "res://maps/realms/sorrow_1.tscn"},
	]
	for info in scenes:
		var enc := RealmEncounter.new(1, 0, StringName(info["name"]), true)
		var w0 := enc.wave_slots(0)
		var w1 := enc.wave_slots(1)
		_check("RealmEncounter miniboss config valid for %s" % info["name"],
			enc.wave_count() == 2
			and w0.size() >= 3
			and bool(w0[0].get("miniboss", false))
			and bool(w0[0].get("elite", false))
			and w1.size() >= 2)

	# Verify exact 1.6x HP & Shield vs ordinary shielded elite + M1-3 +15 dust + 4-realm clear
	for info in scenes:
		RunDirector.reset_run()
		RunDirector.begin_run(55100 + int(info["realm"]), false)
		RunDirector.floor_index = 0
		RunDirector.room_index = RunDirector.ROOM_BRANCH
		RunDirector.current_room_type = RunDirector.ROOM_TYPE_MINIBOSS
		RunDirector.current_is_miniboss = true
		var dust_start := RunDirector.mind_dust

		var stage := (load(info["path"]) as PackedScene).instantiate() as RealmStage
		stage.campaign = true
		stage.room_index = RunDirector.ROOM_BRANCH
		stage.room_type = RunDirector.ROOM_TYPE_MINIBOSS
		stage.is_miniboss = true
		stage.skip_entry_reward = true
		stage.configure_run(0, [], [], 100.0, [])
		stage.enemy_defeated.connect(RunDirector._enemy_defeated)
		stage.stage_cleared.connect(RunDirector._stage_cleared)
		RunDirector.current_stage = stage
		add_child(stage)
		await _frames(4)

		var champ := stage.miniboss_champion
		_check("%s miniboss spawns reinforced shielded champion with halo & scale" % info["name"],
			is_instance_valid(champ)
			and champ.is_elite
			and champ.is_miniboss_elite
			and not champ.miniboss_title.is_empty()
			and champ.health.max_shield > 0.0
			and champ.get_node_or_null("EliteHalo/MinibossInnerCrown") != null)

		# Compare against a same-variant ordinary shielded elite in the same stage
		var enc0 := RealmEncounter.new(0, 0, StringName(info["name"]), true)
		var ref_slot := enc0.wave_slots(0)[0].duplicate()
		var ordinary_elite := stage._instantiate_slot(ref_slot)
		ordinary_elite.position = Vector3(0, 0.1, 0)
		stage.add_child(ordinary_elite)
		ordinary_elite.apply_realm_scaling(stage.hp_multiplier, stage.difficulty_multiplier, stage._effective_tempo())
		ordinary_elite.apply_elite()
		var hp_ratio := champ.health.max_health / maxf(ordinary_elite.health.max_health, 0.001)
		var shield_ratio := champ.health.max_shield / maxf(ordinary_elite.health.max_shield, 0.001)
		_check("%s miniboss champion has 1.6x HP & shield vs ordinary shielded elite" % info["name"],
			absf(hp_ratio - 1.6) <= 0.02 and absf(shield_ratio - 1.6) <= 0.03,
			"hp_ratio=%.3f shield_ratio=%.3f" % [hp_ratio, shield_ratio])
		ordinary_elite.queue_free()

		# Kill champion and verify M1-3 +15 Mind Dust elite kill reward triggers
		champ.health.shield_points = 0.0
		champ.health.apply_damage(champ.health.max_health + 100.0, Hitbox.BodyPart.BODY, stage.player, {"true_damage": true})
		await _frames(2)
		_check("%s miniboss champion kill awards M1-3 DUST_ELITE_KILL (+15)" % info["name"],
			RunDirector.mind_dust - dust_start >= RunDirector.DUST_ELITE_KILL,
			"delta=%d" % (RunDirector.mind_dust - dust_start))

		# Clear all remaining enemies across both waves -> stage clears & spawns orb
		var safety := 0
		while not stage.cleared and safety < 8:
			safety += 1
			for actor in stage.enemies.duplicate():
				if is_instance_valid(actor) and not actor.health.is_dead():
					actor.health.shield_points = 0.0
					actor.health.apply_damage(actor.health.max_health + 100.0, Hitbox.BodyPart.BODY, stage.player, {"true_damage": true})
			await _frames(2)
		_check("%s miniboss trial clears cleanly and spawns reward orb" % info["name"],
			stage.cleared and stage.orb_pending())

		RunDirector.current_stage = null
		stage.queue_free()
		await _frames(2)


func _test_miniboss_rewards_rare_and_double_resonance() -> void:
	# 1) Boon reward rarity guarantee (RARE+) & Epic weight x2 across 20 seeds + reroll
	var fear_core := load("res://buffs/resources/fear/gaze_pierce.tres") as BoonData
	var wrath_core := load("res://buffs/resources/wrath/wrath_blade_sweep.tres") as BoonData
	var epic_card := load("res://buffs/resources/fear/abyssal_blindness.tres") as BoonData

	var w1 := BoonOffers._weight(epic_card, null, 1)
	var w2 := BoonOffers._weight(epic_card, null, 2)
	_check("Miniboss boon offer doubles EPIC card weight (x2)", w2 == w1 * 2, "w1=%d w2=%d" % [w1, w2])

	var stage := preload("res://maps/realms/fear_1.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.room_index = RunDirector.ROOM_BRANCH
	stage.room_type = RunDirector.ROOM_TYPE_MINIBOSS
	stage.is_miniboss = true
	stage.room_reward = int(DoorRewardMarker.Reward.FEAR)
	stage.rerolls_remaining = 3
	stage.configure_run(0, [], [], 100.0, [fear_core, wrath_core])
	add_child(stage)
	await _frames(4)

	# Verify 20 seeds of BoonOffers.pick with min_rarity=RARE produce 100% RARE+ cards
	var all_rare_plus := true
	for s in range(900, 920):
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var offer := BoonOffers.pick(stage.player.boons, rng, 3, int(BoonData.Sin.FEAR), [], false, BoonData.Rarity.RARE, 2)
		if offer.is_empty():
			all_rare_plus = false
		for c in offer:
			if c.rarity < BoonData.Rarity.RARE:
				all_rare_plus = false
	_check("Miniboss BoonOffers guarantees RARE+ across 20 seeds", all_rare_plus)

	# Trigger actual stage miniboss clear reward + reroll
	stage._fulfill_room_reward()
	await _frames(2)
	var initial_ok := is_instance_valid(stage.selection) and not stage.selection._offered.is_empty()
	if initial_ok:
		for c in stage.selection._offered:
			if c.rarity < BoonData.Rarity.RARE:
				initial_ok = false
	_check("Miniboss stage boon clear opens RARE+ BoonPicker", initial_ok)

	stage._reroll_reward()
	await _frames(1)
	var reroll_ok := is_instance_valid(stage.selection) and not stage.selection._offered.is_empty()
	if reroll_ok:
		for c in stage.selection._offered:
			if c.rarity < BoonData.Rarity.RARE:
				reroll_ok = false
	_check("Miniboss stage boon reroll preserves RARE+ guarantee", reroll_ok)
	stage.selection.dismiss_for_transition()
	stage.queue_free()
	await _frames(2)

	# 2) Miniboss RESONANCE reward provides double resonance (Lv+2)
	var res_stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	res_stage.campaign = true
	res_stage.room_index = RunDirector.ROOM_BRANCH
	res_stage.room_type = RunDirector.ROOM_TYPE_MINIBOSS
	res_stage.is_miniboss = true
	res_stage.room_reward = int(DoorRewardMarker.Reward.RESONANCE)
	res_stage.configure_run(0, [], [], 100.0, [fear_core], {fear_core.id: 1})
	add_child(res_stage)
	await _frames(4)

	var preview2 := res_stage.player.boons.preview_upgrade(fear_core.id, 2)
	_check("BoonManager.preview_upgrade(id, 2) previews Lv.1 -> Lv.3",
		int(preview2.get("from_lv", 0)) == 1 and int(preview2.get("to_lv", 0)) == 3)

	res_stage._fulfill_room_reward()
	await _frames(2)
	var picker := res_stage.resonance_selection as ResonancePicker
	_check("Miniboss RESONANCE reward opens ResonancePicker with level_delta == 2",
		is_instance_valid(picker) and picker.level_delta == 2)
	if is_instance_valid(picker):
		picker._choose(fear_core)
	await _frames(2)
	_check("Miniboss RESONANCE choice upgrades boon by +2 levels (Lv.1 -> Lv.3)",
		res_stage.player.boons.get_boon_level(fear_core.id) == 3 and res_stage.exit_ready)
	res_stage.queue_free()
	await _frames(2)


func _test_codex_r1_regressions() -> void:
	# 1) Deferred checkpoint for picker-backed shop purchases (quitting mid-picker never swallows dust)
	var saved_override: String = MetaProgression.override_path
	MetaProgression.override_path = "user://test_m2_2_codex_r1_profile.json"
	MetaProgression.reset_profile()
	RunDirector.reset_run()
	RunDirector.begin_run(12, false)
	RunDirector.floor_index = 0
	RunDirector.room_index = RunDirector.ROOM_BRANCH
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_SHOP
	RunDirector.current_room_reward = int(DoorRewardMarker.Reward.SHOP)
	RunDirector.floor_shop_visited = true
	var pre_add_dust := RunDirector.mind_dust
	RunDirector.add_mind_dust(160)
	var expected_mid_dust := pre_add_dust + 160
	RunDirector._checkpoint_active_run()

	var shop_stage := preload("res://maps/realms/sloth_rest.tscn").instantiate() as RealmStage
	shop_stage.campaign = true
	shop_stage.rest_room = false
	shop_stage.shop_room = true
	shop_stage.room_type = RunDirector.ROOM_TYPE_SHOP
	shop_stage.room_index = RunDirector.ROOM_BRANCH
	shop_stage.run_seed = 12
	shop_stage.shop_offer_options = {
		"override_offers": [
			ShopPedestal.ItemKind.BOON,
			ShopPedestal.ItemKind.VITALITY,
			ShopPedestal.ItemKind.HEAL,
		],
	}
	shop_stage.configure_exit_doors(RunDirector.exit_doors_for_current_room())
	shop_stage.configure_run(0, [], [], 100.0, [])
	shop_stage.shop_item_purchased.connect(RunDirector._shop_item_purchased)
	shop_stage.shop_transaction_settled.connect(RunDirector._shop_transaction_settled)
	shop_stage.reward_selected.connect(RunDirector._reward_selected)
	RunDirector.current_stage = shop_stage
	add_child(shop_stage)
	await _frames(4)

	var bought := shop_stage.purchase_shop_pedestal(0)
	await _frames(2)
	var mid_picker_snap: Dictionary = MetaProgression.active_run.duplicate(true)
	_check("Quitting mid-picker preserves pre-purchase dust & unsold slot on disk",
		bought
		and is_instance_valid(shop_stage.selection)
		and int(mid_picker_snap.get("mind_dust", -1)) == expected_mid_dust
		and (mid_picker_snap.get("shop_purchased_slots", []) as Array).is_empty())

	var chosen: BoonData = shop_stage.selection._offered[0]
	shop_stage.selection._choose(chosen)
	await _frames(2)
	var settled_snap: Dictionary = MetaProgression.active_run.duplicate(true)
	_check("Settling shop BoonPicker atomically checkpoints dust, sold slot, and chosen boon",
		int(settled_snap.get("mind_dust", -1)) == expected_mid_dust - 150
		and (settled_snap.get("shop_purchased_slots", []) as Array) == [0]
		and (settled_snap.get("boon_ids", []) as Array).has(chosen.id)
		and MetaProgression._valid_active_run(settled_snap, {}))

	RunDirector.current_stage = null
	shop_stage.queue_free()
	await _frames(2)

	# 2) Campaign shop rooms always generate exactly 2 legal exit doors (Room 3 & Room 4, Sloth alive & deprived)
	var all_shops_two_doors := true
	for seed_val in [1, 12, 42, 777]:
		RunDirector.reset_run()
		RunDirector.begin_run(seed_val, false)
		# Room 3 shop
		RunDirector.room_index = RunDirector.ROOM_BRANCH
		RunDirector.current_room_type = RunDirector.ROOM_TYPE_SHOP
		RunDirector.floor_shop_visited = true
		var r3_doors := RunDirector.exit_doors_for_current_room()
		if r3_doors.size() != 2 or not MetaProgression._valid_active_run(RunDirector.snapshot(), {}):
			all_shops_two_doors = false
		# Room 4 shop (Sloth alive -> Rest + Boss)
		RunDirector.room_index = RunDirector.ROOM_COMBAT_4
		RunDirector.current_room_type = RunDirector.ROOM_TYPE_SHOP
		var r4_alive := RunDirector.exit_doors_for_current_room()
		if r4_alive.size() != 2 or not MetaProgression._valid_active_run(RunDirector.snapshot(), {}):
			all_shops_two_doors = false
		# Room 4 shop (Sloth deprived -> 2 legal Boss doors, never Rest)
		RunDirector.deprivations.assign([PsycheFragments.SLOTH])
		var r4_deprived := RunDirector.exit_doors_for_current_room()
		if r4_deprived.size() != 2 or not MetaProgression._valid_active_run(RunDirector.snapshot(), {}):
			all_shops_two_doors = false
		for d in r4_deprived:
			if str(d.get("room_type", "")) == RunDirector.ROOM_TYPE_REST:
				all_shops_two_doors = false
	_check("Campaign shop rooms always emit exactly 2 valid exit doors (Room 3 & Room 4)", all_shops_two_doors)

	# 2b) Legacy 1-door Room 4 shop snapshot refreshes to 2 legal doors (Rest + Boss) on restore
	RunDirector.reset_run()
	RunDirector.begin_run(12, false)
	RunDirector.floor_index = 0
	RunDirector.room_index = RunDirector.ROOM_COMBAT_4
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_SHOP
	RunDirector.floor_shop_visited = true
	var legacy_snap := RunDirector.snapshot()
	legacy_snap["pending_doors"] = [
		{"index": 0, "room_index": RunDirector.ROOM_REST, "room_type": RunDirector.ROOM_TYPE_REST, "reward_type": -1, "is_miniboss": false, "label": "静息石室"},
	]
	RunDirector.reset_run()
	var legacy_ok := RunDirector.restore_snapshot(legacy_snap)
	var restored_r4_doors := RunDirector.exit_doors_for_current_room()
	_check("Restoring legacy 1-door Room 4 shop snapshot refreshes to 2 valid exits (Rest + Boss)",
		legacy_ok
		and restored_r4_doors.size() == 2
		and int(restored_r4_doors[0].get("room_index", -1)) == RunDirector.ROOM_REST
		and int(restored_r4_doors[1].get("room_index", -1)) == RunDirector.ROOM_BOSS)

	# 3) Miniboss with 0 eligible RARE+ boons (seed 12: sloth_pulse only -> Wrath miniboss) never leaks COMMON
	var sloth_pulse := load("res://buffs/resources/sloth/sloth_pulse.tres") as BoonData
	var mb_stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	mb_stage.campaign = true
	mb_stage.room_index = RunDirector.ROOM_BRANCH
	mb_stage.room_type = RunDirector.ROOM_TYPE_MINIBOSS
	mb_stage.is_miniboss = true
	mb_stage.room_reward = int(DoorRewardMarker.Reward.WRATH)
	mb_stage.run_seed = 12
	mb_stage.configure_run(0, [], [], 100.0, [sloth_pulse], {sloth_pulse.id: 1})
	add_child(mb_stage)
	await _frames(4)

	mb_stage._fulfill_room_reward()
	await _frames(2)
	var fallback_res := mb_stage.resonance_selection as ResonancePicker
	_check("Empty RARE+ miniboss pool never offers COMMON and converts to Double Resonance (Lv+2)",
		is_instance_valid(fallback_res)
		and fallback_res.level_delta == 2
		and not is_instance_valid(mb_stage.selection as BoonPicker))
	if is_instance_valid(fallback_res):
		fallback_res._choose(sloth_pulse)
	await _frames(2)
	_check("Empty RARE+ miniboss Double Resonance fallback upgrades sloth_pulse Lv.1 -> Lv.3",
		mb_stage.player.boons.get_boon_level(sloth_pulse.id) == 3 and mb_stage.exit_ready)
	mb_stage.queue_free()
	await _frames(2)

	var abs_save := ProjectSettings.globalize_path(MetaProgression.save_path())
	if FileAccess.file_exists(abs_save):
		DirAccess.remove_absolute(abs_save)
	if FileAccess.file_exists(abs_save + ".bak"):
		DirAccess.remove_absolute(abs_save + ".bak")
	MetaProgression.override_path = saved_override
	MetaProgression.load_save()
