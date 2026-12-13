extends Node
## Comprehensive headless test suite for M5-1 Edicts of Perfection (Heat 1-16),
## 5-weapon x 16-tier First-Clear Bounty Ledger, SimClock floor timer,
## in-run edict modifiers (h1..h10), and StasisHub 3D Edict Altar + UI.

const HUB_SCENE := preload("res://levels/stasis_hub/stasis_hub.tscn")
const SLOTH_1 := preload("res://maps/realms/sloth_1.tscn")
const SLOTH_BOSS := preload("res://maps/realms/sloth_boss.tscn")
const WRATH_1 := preload("res://maps/realms/wrath_1.tscn")
const THRESHOLD := preload("res://levels/climax/threshold_corridor.tscn")
const SORROW_ENEMY := preload("res://actors/enemy/sorrow/sorrow_realm_enemy.tscn")
const ENEMY_SCENE := preload("res://actors/enemy/enemy.tscn")

var _failures: Array[String] = []
var _checks := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _frames(2)
	var prev_meta := MetaProgression._payload()
	MetaProgression.reset_profile()
	RunDirector.reset_run()

	_test_catalog_heat_math()
	_test_unlock_gate_and_persistence()
	_test_bounty_ledger_5_weapons_16_tiers_and_anti_farm()
	_test_h3_simclock_timer_and_overtime_true_damage()
	_test_h1_h2_h4_h5_h7_run_director_wiring()
	await _test_h6_elite_doubling_and_affixes()
	await _test_h8_h9_h10_stage_offers_shop_and_healing()
	await _test_stasis_hub_altar_and_ui()
	await _test_r1_p1_regressions()
	_test_v2_backward_compat_migration()

	RunDirector.reset_run()
	MetaProgression._restore(prev_meta)
	await _frames(2)

	if _failures.is_empty():
		print("M5_EDICTS_HEAT_TEST PASS (%d checks)" % _checks)
		get_tree().quit(0)
	else:
		for f in _failures:
			push_error("FAIL: " + f)
		print("M5_EDICTS_HEAT_TEST FAIL (%d/%d failed)" % [_failures.size(), _checks])
		get_tree().quit(1)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _test_catalog_heat_math() -> void:
	_check(EdictCatalog.ORDER.size() == 10, "catalog must define exactly 10 edicts")
	_check(EdictCatalog.BOSS_SLOTS.size() == 5, "bounty ledger must define 5 boss slots")
	_check(EdictCatalog.MAX_BOUNTY_TIER == 16, "bounty ledger must cover 16 tiers")
	_check(EdictCatalog.heat_for_rank("h1", 1) == 2, "h1 rank1 == +2")
	_check(EdictCatalog.heat_for_rank("h2", 1) == 2, "h2 rank1 == +2")
	_check(EdictCatalog.heat_for_rank("h3", 1) == 1 and EdictCatalog.heat_for_rank("h3", 2) == 3 and EdictCatalog.heat_for_rank("h3", 3) == 6, "h3 == +1/+3/+6")
	_check(EdictCatalog.heat_for_rank("h4", 1) == 2 and EdictCatalog.heat_for_rank("h4", 2) == 5, "h4 == +2/+5")
	_check(EdictCatalog.heat_for_rank("h5", 1) == 1 and EdictCatalog.heat_for_rank("h5", 2) == 2 and EdictCatalog.heat_for_rank("h5", 3) == 3, "h5 == +1/+2/+3")
	_check(EdictCatalog.heat_for_rank("h6", 1) == 2 and EdictCatalog.heat_for_rank("h6", 2) == 4, "h6 == +2/+4")
	_check(EdictCatalog.heat_for_rank("h7", 1) == 1 and EdictCatalog.heat_for_rank("h7", 2) == 3 and EdictCatalog.heat_for_rank("h7", 3) == 6 and EdictCatalog.heat_for_rank("h7", 4) == 10, "h7 == +1/+3/+6/+10")
	_check(EdictCatalog.heat_for_rank("h8", 1) == 2, "h8 == +2")
	_check(EdictCatalog.heat_for_rank("h9", 1) == 1 and EdictCatalog.heat_for_rank("h9", 2) == 2, "h9 == +1/+2")
	_check(EdictCatalog.heat_for_rank("h10", 1) == 1 and EdictCatalog.heat_for_rank("h10", 2) == 2 and EdictCatalog.heat_for_rank("h10", 3) == 3, "h10 == +1/+2/+3")
	_check(EdictCatalog.max_possible_heat() == 39, "max possible heat sum == 39")

	var snap := EdictCatalog.active_snapshot({
		"h1": 1, "h2": 1, "h3": 3, "h4": 2, "h5": 3,
		"h6": 2, "h7": 4, "h8": 1, "h9": 2, "h10": 3,
	}, true)
	_check(int(snap["total_heat"]) == 39, "snapshot total_heat == 39")
	_check(is_equal_approx(float(snap["floor_time_limit_sec"]), 300.0), "h3 rank3 == 300s (5m)")
	_check(is_equal_approx(float(snap["enemy_tempo_mult"]), 1.30), "h4 rank2 == 1.30")
	_check(is_equal_approx(float(snap["enemy_damage_mult"]), 1.45), "h5 rank3 == 1.45")
	_check(int(snap["elite_quota_multiplier"]) == 2 and bool(snap["elite_affixes_enabled"]), "h6 rank2 == 2x + affixes")
	_check(int(snap["extreme_measures_rank"]) == 4, "h7 rank4 == 4")
	_check(int(snap["offer_count"]) == 2, "h8 rank1 == offer_count 2")
	_check(is_equal_approx(float(snap["shop_price_multiplier"]), 1.80), "h9 rank2 == 1.80")
	_check(is_equal_approx(float(snap["healing_multiplier"]), 0.25), "h10 rank3 == 0.25")


func _test_unlock_gate_and_persistence() -> void:
	MetaProgression.reset_profile()
	_check(not MetaProgression.is_edicts_unlocked(), "edicts locked before reconciliation")
	_check(not MetaProgression.set_edict_rank("h1", 1, false), "cannot set edict rank while locked")
	_check(MetaProgression.selected_total_heat() == 0, "locked total heat stays 0")

	MetaProgression.record_archive(-1, false, true)
	_check(MetaProgression.is_edicts_unlocked(), "edicts unlock once reconciled")
	_check(MetaProgression.set_edict_rank("h1", 1, true), "set h1 rank1 persists")
	_check(MetaProgression.set_edict_rank("h3", 2, true), "set h3 rank2 persists")
	_check(MetaProgression.set_edict_rank("h7", 3, true), "set h7 rank3 persists")
	_check(MetaProgression.selected_total_heat() == 11, "total heat == 2+3+6 == 11")

	# Round-trip save & reload
	var saved_ok := MetaProgression.load_save()
	_check(saved_ok, "save file with selected_heat_ranks reloads cleanly")
	_check(MetaProgression.edict_rank("h1") == 1 and MetaProgression.edict_rank("h3") == 2 and MetaProgression.edict_rank("h7") == 3, "reloaded ranks match")


func _test_bounty_ledger_5_weapons_16_tiers_and_anti_farm() -> void:
	MetaProgression.reset_profile()
	MetaProgression.record_archive(-1, false, true)
	var start_anchors := MetaProgression.reality_anchors
	_check(MetaProgression.active_bounty_tier("obsidian_pistol") == 1, "fresh weapon starts at tier 1")

	# Insufficient heat rejected
	var fail_low := MetaProgression.claim_heat_bounty("obsidian_pistol", 0, "sloth")
	_check(not bool(fail_low["claimed"]) and str(fail_low["reason"]) == "insufficient_heat", "heat 0 cannot claim tier 1")

	# Claim all 5 bosses on tier 1 with heat 3 -> immediate anchors, anti-farm on duplicate
	for slot in EdictCatalog.BOSS_SLOTS:
		var res := MetaProgression.claim_heat_bounty("obsidian_pistol", 3, slot, 1, true)
		_check(bool(res["claimed"]) and int(res["tier"]) == 1, "claim tier 1 %s" % slot)
	_check(MetaProgression.reality_anchors == start_anchors + 5, "5 bosses granted 5 anchors immediately")

	# Duplicate claim rejected (even after save reload!)
	_check(MetaProgression.load_save(), "reload after bounty claims succeeds")
	var dup := MetaProgression.claim_heat_bounty("obsidian_pistol", 5, "sloth", 1, true)
	_check(not bool(dup["claimed"]) and str(dup["reason"]) == "already_claimed", "duplicate bounty blocked after reload")
	_check(MetaProgression.reality_anchors == start_anchors + 5, "anchors unchanged on duplicate claim")

	# Active tier advances to 2 for obsidian_pistol, while rifle stays independent at tier 1
	_check(MetaProgression.active_bounty_tier("obsidian_pistol") == 2, "pistol advances to tier 2")
	_check(MetaProgression.active_bounty_tier("rifle") == 1, "rifle remains independent at tier 1")

	# Fill tiers 2..16 for obsidian_pistol -> reaches all_cleared (tier 0)
	for t in range(2, 17):
		for slot in EdictCatalog.BOSS_SLOTS:
			var r := MetaProgression.claim_heat_bounty("obsidian_pistol", 16, slot, t, false)
			_check(bool(r["claimed"]), "pistol tier %d %s claimed" % [t, slot])
	_check(MetaProgression.save(), "save full 16-tier ledger succeeds")
	_check(MetaProgression.active_bounty_tier("obsidian_pistol") == 0, "pistol reports all_cleared (0) after 16 tiers")
	var st := MetaProgression.bounty_tier_status("obsidian_pistol")
	_check(bool(st["all_cleared"]), "bounty_tier_status marks all_cleared")
	var extra := MetaProgression.claim_heat_bounty("obsidian_pistol", 20, "pride")
	_check(not bool(extra["claimed"]) and str(extra["reason"]) == "all_cleared", "no claims beyond tier 16")

	# Verify all 5 weapons are valid independent keys in ledger
	_check(WeaponCatalog.IDS.size() == 5, "5 weapons in catalog")
	for wid in WeaponCatalog.IDS:
		if wid == "obsidian_pistol":
			continue
		var wr := MetaProgression.claim_heat_bounty(wid, 1, "wrath", 1, false)
		_check(bool(wr["claimed"]), "independent bounty claim works for %s" % wid)


func _test_h3_simclock_timer_and_overtime_true_damage() -> void:
	var timer := EdictFloorTimer.new()
	timer.configure(300.0, -1.0, 5.0)  # h3 rank 3 = 5 min
	_check(timer.enabled and is_equal_approx(timer.remaining_seconds, 300.0), "timer starts at 300s")

	# Paused in shop/rest/rift -> no decrement
	timer.set_paused(true, 10.0)
	var dmg_paused := timer.step_sim_clock(40.0)
	_check(is_equal_approx(dmg_paused, 0.0) and is_equal_approx(timer.remaining_seconds, 300.0), "timer paused does not tick")

	# Resume & advance 299s -> 1s left, no damage
	timer.set_paused(false, 40.0)
	var dmg_mid := timer.step_sim_clock(339.0)
	_check(is_equal_approx(dmg_mid, 0.0) and is_equal_approx(timer.remaining_seconds, 1.0), "timer counts down via SimClock delta")

	# Cross 0 by 3.2s -> 3 ticks x 5 = 15 true damage
	var dmg_over := timer.step_sim_clock(343.2)
	_check(timer.is_overtime(), "timer enters overtime")
	_check(is_equal_approx(dmg_over, 15.0), "3 full overtime seconds emit 15 true damage (5/s)")

	# Verify Health.apply_true_damage bypasses shields & invulnerability
	var hp := Health.new()
	hp.max_health = 100.0
	hp.health = 100.0
	hp.max_shield = 50.0
	hp.shield_points = 50.0
	hp.invulnerable = true
	var dealt := hp.apply_true_damage(15.0, null, &"edict_overtime")
	_check(is_equal_approx(dealt, 15.0) and is_equal_approx(hp.health, 85.0) and is_equal_approx(hp.shield_points, 50.0), "overtime true damage bypasses shield & invuln")
	hp.free()


func _test_h1_h2_h4_h5_h7_run_director_wiring() -> void:
	MetaProgression.reset_profile()
	MetaProgression.record_archive(-1, false, true)
	MetaProgression.set_edict_rank("h1", 1, false)  # +2 (Sloth dep)
	MetaProgression.set_edict_rank("h2", 1, false)  # +2 (Fear dep)
	MetaProgression.set_edict_rank("h4", 2, false)  # +5 (1.30 haste)
	MetaProgression.set_edict_rank("h5", 2, false)  # +2 (1.30 damage)
	MetaProgression.set_edict_rank("h7", 4, false)  # +10 (EM 4)
	MetaProgression.set_edict_rank("h3", 1, false)  # +1 (9 min = 540s)
	# Total heat = 22, active tier = 1

	var ok := RunDirector.begin_run(4242, false)
	_check(ok, "RunDirector.begin_run succeeds with active edicts")
	_check(RunDirector.deprivations.has(PsycheFragments.SLOTH), "h1 injects SLOTH deprivation at run start")
	_check(RunDirector.deprivations.has(PsycheFragments.FEAR), "h2 injects FEAR deprivation at run start")
	_check(not RunDirector.has_rest_room(), "h1 removes pre-boss rest sanctuary immediately")
	_check(is_equal_approx(RunDirector.tempo_scale(0), RunDirector.TEMPO_SCALES[0] + RunDirector.SLOTH_HASTE), "h1 adds +0.12 SLOTH_HASTE to tempo_scale")
	_check(is_equal_approx(RunDirector.edict_tempo_multiplier(), 1.30), "h4 rank2 tempo mult == 1.30")
	_check(is_equal_approx(RunDirector.combined_tempo_scale(0), (RunDirector.TEMPO_SCALES[0] + RunDirector.SLOTH_HASTE) * 1.30), "h4 stacks on TEMPO_SCALES + SLOTH_HASTE")
	_check(is_equal_approx(RunDirector.damage_scale(1), RunDirector.DAMAGE_SCALES[1] * 1.30), "h5 rank2 stacks on DAMAGE_SCALES")
	_check(RunDirector.extreme_measures_rank() == 4, "h7 extreme_measures_rank exposed as 4")
	_check(RunDirector.run_bounty_tier == 1, "run_bounty_tier locked at tier 1")
	_check(is_equal_approx(RunDirector.run_floor_timer_remaining, 540.0), "h3 rank1 initializes floor timer at 540s")

	# Active run checkpoint round-trip preserves all edict fields
	var snap: Dictionary = RunDirector.snapshot()
	_check(MetaProgression.save_active_run(snap), "active_run snapshot with edict fields passes strict validator")
	RunDirector.reset_run()
	_check(RunDirector.restore_snapshot(MetaProgression.active_run), "RunDirector.restore_snapshot restores edict fields cleanly")
	_check(RunDirector.run_total_heat == 22 and RunDirector.extreme_measures_rank() == 4 and RunDirector.run_bounty_tier == 1, "restored run preserves heat, EM rank, and bounty tier")
	_check(is_equal_approx(RunDirector.run_floor_timer_remaining, 540.0), "restored run preserves floor timer")
	var anchors_before := MetaProgression.reality_anchors
	RunDirector.room_index = RunDirector.ROOM_BOSS
	var r0 := RunDirector.current_realm()
	var defeated_ok := RunDirector.defeat_realm(r0)
	_check(defeated_ok, "defeat_realm succeeds")
	_check(MetaProgression.reality_anchors == anchors_before + 1, "boss kill immediately grants bounty anchor")
	_check(MetaProgression.bounty_slot_claimed(RunDirector.run_weapon_id, 1, EdictCatalog.boss_slot_for_realm(r0)), "bounty checkbox marked in ledger")
	RunDirector.reset_run()


func _test_h6_elite_doubling_and_affixes() -> void:
	# Quota doubling in RealmEncounter
	var enc_base := RealmEncounter.new(2, 1, &"sloth", false, 1)
	var enc_dbl := RealmEncounter.new(2, 1, &"sloth", false, 2)
	_check(enc_dbl.elite_count(0) == enc_base.elite_count(0) * 2, "h6 doubles elite_count wave 0")
	_check(enc_dbl.elite_count(1) == enc_base.elite_count(1) * 2, "h6 doubles elite_count wave 1")
	var slots_dbl := enc_dbl.wave_slots(0)
	var elite_slots := 0
	for s in slots_dbl:
		if bool(s.get("elite", false)):
			elite_slots += 1
	_check(elite_slots == 2, "h6 promotes 2 shielded elites where base had 1")

	# Test Enemy h4 haste + h6 affixes (regen_shield, split_shot) & Projectile speed boost
	var holder := Node3D.new()
	add_child(holder)
	var e := ENEMY_SCENE.instantiate() as Enemy
	holder.add_child(e)
	await _frames(2)
	var base_run := e.run_speed
	e.apply_edict_haste(1.30)
	_check(is_equal_approx(e.run_speed, base_run * 1.30), "h4 rank2 boosts enemy run_speed by +30%")
	_check(is_equal_approx(e.effective_attack_scale(), 1.30), "h4 rank2 boosts enemy effective_attack_scale by +30%")
	_check(is_equal_approx(e.effective_projectile_speed_scale(), 1.30), "h4 rank2 exposes projectile speed mult 1.30")

	e.apply_elite(0.65, 1.25, 1.10, &"regen_shield")
	_check(e.is_elite and e.elite_affix == &"regen_shield", "apply_elite records regen_shield affix")
	_check(is_equal_approx(e.health.shield_regeneration_delay, Enemy.ELITE_REGEN_AFFIX_DELAY), "regen_shield tightens shield regen delay")

	# Test split_shot spawns 1 main + 2 child projectiles with 1.30x speed
	var e2 := ENEMY_SCENE.instantiate() as Enemy
	holder.add_child(e2)
	await _frames(2)
	e2.apply_edict_haste(1.15)
	e2.apply_elite(0.65, 1.25, 1.10, &"split_shot")
	var proj_parent := Node3D.new()
	holder.add_child(proj_parent)
	var main_p := Projectile.spawn(proj_parent, Vector3(0, 1.5, 0), Vector3.FORWARD, e2, 10.0, 20.0, [])
	_check(is_equal_approx(main_p.speed, 23.0), "Projectile.spawn scales speed by h4 rank1 (+15%: 20 -> 23)")
	_check(proj_parent.get_child_count() == 3, "split_shot affix spawns 2 additional split projectiles (total 3)")
	holder.queue_free()
	await _frames(2)


func _test_h8_h9_h10_stage_offers_shop_and_healing() -> void:
	# h9 shop prices +40% / +80%
	var p_base := ShopPedestal.price_for(ShopPedestal.ItemKind.BOON, 1.0)
	var p_r1 := ShopPedestal.price_for(ShopPedestal.ItemKind.BOON, 1.40)
	var p_r2 := ShopPedestal.price_for(ShopPedestal.ItemKind.BOON, 1.80)
	_check(p_r1 == int(round(float(p_base) * 1.40)), "h9 rank1 shop price +40%")
	_check(p_r2 == int(round(float(p_base) * 1.80)), "h9 rank2 shop price +80%")
	var shop_offers := ShopPedestal.build_shop_offers(77, 0, 0, 2, null, {"price_multiplier": 1.80})
	_check(shop_offers.size() == 3 and int(shop_offers[0]["price"]) == ShopPedestal.price_for(int(shop_offers[0]["item_kind"]), 1.80), "build_shop_offers applies price_multiplier")

	# h8 (2 choices) + h10 (-50% heal) inside real RealmStage
	var snap := EdictCatalog.active_snapshot({"h8": 1, "h9": 2, "h10": 2, "h7": 2, "h3": 2}, true)
	var stage := SLOTH_1.instantiate() as RealmStage
	stage.campaign = true
	stage.depth = 0
	stage.room_index = 0
	stage.skip_entry_reward = true
	stage.edict_snapshot = snap
	add_child(stage)
	await _frames(4)
	_check(stage.edict_offer_count() == 2, "h8 reduces stage offer_count to 2")
	_check(stage.get_extreme_measures_rank() == 2, "stage exposes extreme_measures_rank == 2")
	_check(stage.floor_timer != null and stage.floor_timer.enabled and is_equal_approx(stage.floor_timer.limit_seconds, 420.0), "stage runs h3 rank2 420s floor timer")
	_check(is_equal_approx(stage.player.health.healing_multiplier, 0.50), "h10 rank2 sets player healing_multiplier to 0.50")

	# Verify h10 reduces heal() by 50%
	stage.player.health.health = 40.0
	var healed := stage.player.health.heal(40.0)
	_check(is_equal_approx(healed, 20.0) and is_equal_approx(stage.player.health.health, 60.0), "h10 rank2 cuts heal(40) to 20")

	# Verify h8 produces 2 boon offers and 2 hammer offers
	var boon_offers := BoonOffers.pick(stage.player.boons, stage._offer_rng, stage.edict_offer_count())
	_check(boon_offers.size() == 2, "h8 produces 2 boon choices")
	var hammer_offers := WeaponHammerCatalog.pick_offers(stage._offer_rng, stage.player.equipped_weapon_id, [], stage.edict_offer_count())
	_check(hammer_offers.size() == 2, "h8 produces 2 hammer choices")

	# Verify shop_room pauses h3 floor timer
	stage.queue_free()
	await _frames(2)
	var shop_stage := SLOTH_1.instantiate() as RealmStage
	shop_stage.campaign = true
	shop_stage.shop_room = true
	shop_stage.room_index = 2
	shop_stage.edict_snapshot = snap
	add_child(shop_stage)
	await _frames(4)
	_check(shop_stage.floor_timer.paused, "h3 timer pauses inside shop_room")
	_check(shop_stage.shop_pedestals.size() == 3 and shop_stage.shop_pedestals[0].price == ShopPedestal.price_for(shop_stage.shop_pedestals[0].item_kind, 1.80), "shop_room pedestals apply h9 1.80x multiplier")
	shop_stage.queue_free()
	await _frames(2)


func _test_stasis_hub_altar_and_ui() -> void:
	MetaProgression.reset_profile()
	var hub := HUB_SCENE.instantiate() as StasisHub
	add_child(hub)
	await _frames(4)
	_check(is_instance_valid(hub._edict_altar), "StasisHub has 3D EdictAltar node")
	_check(bool((hub._edict_altar_parts.get("lock_group") as Node3D).visible), "EdictAltar shows lock seal when not reconciled")
	_check(hub.open_edicts_panel() == null, "cannot open EdictsHeatUI before reconciliation")

	# Unlock via reconciliation -> seal hides, UI opens and adjusts Heat live
	MetaProgression.record_archive(-1, false, true)
	await _frames(2)
	_check(not bool((hub._edict_altar_parts.get("lock_group") as Node3D).visible), "EdictAltar unlocks & hides seal after reconciliation")

	var ui := hub.open_edicts_panel()
	_check(is_instance_valid(ui), "EdictsHeatUI opens when reconciled")
	var plus_h4 := ui.find_child("Plus_h4", true, false) as Button
	var plus_h7 := ui.find_child("Plus_h7", true, false) as Button
	_check(plus_h4 != null and plus_h7 != null, "edict stepper buttons exist")
	plus_h4.pressed.emit()
	plus_h7.pressed.emit()
	plus_h7.pressed.emit()
	_check(MetaProgression.selected_total_heat() == 5, "UI buttons update Heat live (+2 +3 == 5)")
	ui.close()
	await _frames(2)
	hub.queue_free()
	await _frames(2)


func _test_r1_p1_regressions() -> void:
	# R1-P1#1a: Wrath divided kiln keeps h3 floor timer ticking & dealing overtime true damage after entering deep kiln
	var snap_h3 := EdictCatalog.active_snapshot({"h3": 3}, true)
	var wrath := WRATH_1.instantiate() as RealmStage
	wrath.campaign = true
	wrath.depth = 0
	wrath.room_index = 0
	wrath.skip_entry_reward = true
	wrath.edict_snapshot = snap_h3
	wrath.floor_timer_remaining = 0.05
	add_child(wrath)
	await _frames(4)
	# Step into deep kiln to spawn wave 2
	wrath.player.global_position = Vector3(0.0, 0.2, -16.0)
	await _frames(4)
	_check(wrath._waves_spawned >= 2, "R1-P1#1a: entering deep kiln spawns wave 2")
	var hp_before := wrath.player.health.health
	var rem_before := wrath.floor_timer.remaining_seconds
	# Wait 75 physics frames (~1.25s) to verify timer keeps ticking & emits overtime true damage
	for _i in 75:
		await get_tree().physics_frame
	_check(wrath.floor_timer.is_overtime() and wrath.floor_timer.overtime_seconds >= 0.8, "R1-P1#1a: h3 timer continues after deep kiln transition")
	_check(wrath.player.health.health <= hp_before - 5.0 + 0.01, "R1-P1#1a: h3 overtime true damage fires after deep kiln transition (before=%.1f after=%.1f)" % [hp_before, wrath.player.health.health])

	# R1-P1#1b: Pausing get_tree().paused does not deduct paused time on resume
	wrath.floor_timer.configure(300.0, 200.0, 5.0)
	wrath.floor_timer.set_paused(false, SimClock.now())
	await get_tree().physics_frame
	var rem_pre_pause := wrath.floor_timer.remaining_seconds
	get_tree().paused = true
	for _i in 30:
		await get_tree().physics_frame
	get_tree().paused = false
	await get_tree().physics_frame
	_check(absf(rem_pre_pause - wrath.floor_timer.remaining_seconds) < 0.12, "R1-P1#1b: resuming from tree pause does not deduct paused duration (pre=%.3f post=%.3f)" % [rem_pre_pause, wrath.floor_timer.remaining_seconds])
	wrath.queue_free()
	await _frames(2)

	# R1-P1#2: FlawlessDoppelganger (Pride) projectiles and slash honor h4 (+30% speed) and h5 (+45% damage)
	var snap_pride := EdictCatalog.active_snapshot({"h4": 2, "h5": 3, "h7": 4}, true)
	var corridor := THRESHOLD.instantiate()
	corridor.set("edict_snapshot", snap_pride)
	corridor.set("extreme_measures_rank", 4)
	add_child(corridor)
	await _frames(4)
	corridor.call("_start_duel")
	await _frames(3)
	var pride_boss := corridor.get("encounter").get("boss") as FlawlessDoppelganger
	_check(pride_boss != null, "R1-P1#2: Pride boss instantiated")
	_check(is_equal_approx(pride_boss.realm_damage_scale, 1.45), "R1-P1#2: Pride boss receives h5 rank3 damage scale 1.45")
	_check(is_equal_approx(pride_boss.effective_projectile_speed_scale(), 1.30), "R1-P1#2: Pride boss receives h4 rank2 speed scale 1.30")
	var spawned_bullets: Array[Node] = []
	var on_reg := func(p: Node) -> void:
		if is_instance_valid(p) and "source" in p and p.get("source") == pride_boss:
			spawned_bullets.append(p)
	Events.projectile_registered.connect(on_reg)
	pride_boss.locked_point = pride_boss.global_position + Vector3(0.0, 1.5, 10.0)
	pride_boss._fire()
	Events.projectile_registered.disconnect(on_reg)
	_check(spawned_bullets.size() == 1, "R1-P1#2: Pride boss _fire emits 1 FlawlessBullet")
	if not spawned_bullets.is_empty():
		var b := spawned_bullets[0]
		_check(is_equal_approx(float(b.get("speed")), 42.0 * 1.30), "R1-P1#2: Pride bullet speed scaled +30%% (got %.2f)" % float(b.get("speed")))
		_check(is_equal_approx(float(b.get("damage")), FlawlessDoppelganger.GUN_DAMAGE * 1.45), "R1-P1#2: Pride bullet damage scaled +45%% (got %.2f)" % float(b.get("damage")))
	corridor.queue_free()
	await _frames(2)

	# R1-P1#3: Real realm enemy (SorrowRealmEnemy) honors h6 split_shot, h4 speed, and h6 blink cooldown
	var holder := Node3D.new()
	add_child(holder)
	var dummy_player := preload("res://actors/player/player.tscn").instantiate() as Player
	dummy_player.position = Vector3(0, 0.1, 8.0)
	holder.add_child(dummy_player)
	var sorrow_split := SORROW_ENEMY.instantiate() as Enemy
	sorrow_split.position = Vector3(0, 0.1, 0)
	holder.add_child(sorrow_split)
	await _frames(3)
	sorrow_split.setup(dummy_player, [])
	sorrow_split.apply_edict_haste(1.30)
	sorrow_split.apply_elite(0.65, 1.25, 1.10, &"split_shot")
	var sorrow_projs: Array[Node] = []
	var on_sorrow := func(p: Node) -> void:
		if is_instance_valid(p) and "source" in p and p.get("source") == sorrow_split:
			sorrow_projs.append(p)
	Events.projectile_registered.connect(on_sorrow)
	sorrow_split.call("spit")
	Events.projectile_registered.disconnect(on_sorrow)
	_check(sorrow_projs.size() == 3, "R1-P1#3: SorrowRealmEnemy split_shot emits 3 projectiles (got %d)" % sorrow_projs.size())
	if not sorrow_projs.is_empty():
		_check(is_equal_approx(float(sorrow_projs[0].get("speed")), SorrowRealmEnemy.CORRODER_GLOB_SPEED * 1.30), "R1-P1#3: SorrowGlob speed scaled +30%% by h4 (got %.2f)" % float(sorrow_projs[0].get("speed")))

	var sorrow_blink := SORROW_ENEMY.instantiate() as Enemy
	sorrow_blink.position = Vector3(3.0, 0.1, 0.0)
	holder.add_child(sorrow_blink)
	await _frames(3)
	sorrow_blink.setup(dummy_player, [])
	sorrow_blink.apply_elite(0.65, 1.25, 1.10, &"blink")
	sorrow_blink.begin_hunt()
	var cd_start: float = sorrow_blink._blink_cooldown
	for _i in 30:
		await get_tree().physics_frame
	_check(sorrow_blink._blink_cooldown < cd_start - 0.3, "R1-P1#3: SorrowRealmEnemy blink cooldown advances under subclass _physics_process (start=%.2f now=%.2f)" % [cd_start, sorrow_blink._blink_cooldown])
	holder.queue_free()
	await _frames(2)

	# R1-P1#4: Transient save failure during boss kill queues pending bounty and flushes cleanly on next floor advance + reload
	MetaProgression.reset_profile()
	MetaProgression.record_archive(-1, false, true)
	MetaProgression.set_edict_rank("h3", 1, true)  # Heat 1
	RunDirector.begin_run(9988, false)
	var anchors_start := MetaProgression.reality_anchors
	var target_realm := RunDirector.current_realm()
	var target_slot := EdictCatalog.boss_slot_for_realm(target_realm)
	RunDirector.room_index = RunDirector.ROOM_BOSS
	# Block .tmp save write by creating a directory at save_path() + ".tmp"
	var tmp_abs := ProjectSettings.globalize_path(MetaProgression.save_path() + ".tmp")
	DirAccess.make_dir_recursive_absolute(tmp_abs)
	var def_ok := RunDirector.defeat_realm(target_realm)
	_check(def_ok, "R1-P1#4: defeat_realm succeeds during transient disk failure")
	_check(not MetaProgression.bounty_slot_claimed(RunDirector.run_weapon_id, 1, target_slot), "R1-P1#4: bounty not falsely marked during write block")
	_check(RunDirector.pending_bounty_claims.size() == 1, "R1-P1#4: failed bounty claim queued in pending_bounty_claims")
	# Restore disk writeability, grant shard, advance to next floor, and reload from disk
	DirAccess.remove_absolute(tmp_abs)
	RunDirector.shards.append(target_realm)
	var adv_ok := RunDirector.advance_room()
	_check(adv_ok, "R1-P1#4: advance_room succeeds after disk recovers")
	_check(RunDirector.pending_bounty_claims.is_empty(), "R1-P1#4: pending_bounty_claims flushed on advance_room")
	_check(MetaProgression.load_save(), "R1-P1#4: save reloads cleanly")
	_check(MetaProgression.bounty_slot_claimed(RunDirector.run_weapon_id, 1, target_slot), "R1-P1#4: bounty checkbox persisted after recovery")
	_check(MetaProgression.reality_anchors == anchors_start + 1, "R1-P1#4: reality_anchors incremented by 1 after recovery")
	# Flushing again or reloading never double-grants
	RunDirector.flush_pending_bounties()
	_check(MetaProgression.reality_anchors == anchors_start + 1, "R1-P1#4: idempotent flush never double-grants")
	RunDirector.reset_run()

	# R2-P1#3b: SlothMire ResinBall honors h4 (+30%) via flight_time shortening & real travel distance
	var mire_holder := Node3D.new()
	add_child(mire_holder)
	var mire_scene := preload("res://actors/enemy/sloth/sloth_mire.tscn")
	var mire_base := mire_scene.instantiate() as SlothMire
	var mire_h4 := mire_scene.instantiate() as SlothMire
	mire_holder.add_child(mire_base)
	mire_holder.add_child(mire_h4)
	await _frames(2)
	mire_h4.apply_edict_haste(1.30)
	var ball_base := SlothMire.ResinBall.new()
	ball_base.source = mire_base
	ball_base.origin = Vector3(0, 1.5, 0)
	ball_base.landing_point = Vector3(0, 0.0, 10.0)
	ball_base.flight_time = 1.3
	ball_base.arc_height = 2.0
	ball_base.speed = 10.0
	mire_holder.add_child(ball_base)
	ball_base.global_position = ball_base.origin
	Events.projectile_registered.emit(ball_base)

	var ball_h4 := SlothMire.ResinBall.new()
	ball_h4.source = mire_h4
	ball_h4.origin = Vector3(4, 1.5, 0)
	ball_h4.landing_point = Vector3(4, 0.0, 10.0)
	ball_h4.flight_time = 1.3
	ball_h4.arc_height = 2.0
	ball_h4.speed = 10.0
	mire_holder.add_child(ball_h4)
	ball_h4.global_position = ball_h4.origin
	Events.projectile_registered.emit(ball_h4)

	_check(is_equal_approx(ball_h4.flight_time, 1.3 / 1.30), "R2-P1#3b: ResinBall flight_time divided by h4 1.30 (got %.3f)" % ball_h4.flight_time)
	for _i in 15:
		await get_tree().physics_frame
	var dist_base := ball_base.global_position.z - ball_base.origin.z
	var dist_h4 := ball_h4.global_position.z - ball_h4.origin.z
	_check(dist_h4 > dist_base * 1.20, "R2-P1#3b: H4 ResinBall travels further in equal frames (base=%.3f h4=%.3f)" % [dist_base, dist_h4])
	mire_holder.queue_free()
	await _frames(2)

	# R2-P1#4b: Boss kill during transient disk failure -> disk recovers -> direct return_to_title -> cold reload confirms bounty claimed
	MetaProgression.reset_profile()
	MetaProgression.record_archive(-1, false, true)
	MetaProgression.set_edict_rank("h3", 1, true)
	RunDirector.begin_run(5511, false)
	var a0 := MetaProgression.reality_anchors
	var r_title := RunDirector.current_realm()
	var s_title := EdictCatalog.boss_slot_for_realm(r_title)
	RunDirector.room_index = RunDirector.ROOM_BOSS
	DirAccess.make_dir_recursive_absolute(tmp_abs)
	_check(RunDirector.defeat_realm(r_title), "R2-P1#4b: defeat_realm succeeds under transient write block")
	_check(RunDirector.pending_bounty_claims.size() == 1, "R2-P1#4b: bounty queued while disk blocked")
	DirAccess.remove_absolute(tmp_abs)
	# Directly invoke real return_to_title() path without advancing floor
	var dummy_scene := Node.new()
	get_tree().root.add_child(dummy_scene)
	var prev_scene := get_tree().current_scene
	get_tree().current_scene = dummy_scene
	RunDirector.return_to_title()
	await _frames(2)
	var spawned_title := get_tree().current_scene
	get_tree().current_scene = prev_scene
	if is_instance_valid(spawned_title) and spawned_title != prev_scene:
		spawned_title.queue_free()
	_check(RunDirector.pending_bounty_claims.is_empty(), "R2-P1#4b: pending bounty flushed on real return_to_title")
	_check(MetaProgression.load_save(), "R2-P1#4b: cold reload succeeds")
	_check(MetaProgression.bounty_slot_claimed(RunDirector.run_weapon_id, 1, s_title), "R2-P1#4b: bounty marked in cold-reloaded save")
	_check(MetaProgression.reality_anchors == a0 + 1, "R2-P1#4b: anchor granted in cold-reloaded save")
	RunDirector.reset_run()


func _test_v2_backward_compat_migration() -> void:
	# Simulate an older v2 payload lacking selected_heat_ranks & heat_bounties
	var legacy_v2 := MetaProgression._payload()
	legacy_v2.erase("selected_heat_ranks")
	legacy_v2.erase("heat_bounties")
	MetaProgression._restore(legacy_v2)
	_check(MetaProgression.selected_total_heat() == 0 and MetaProgression.heat_bounties.is_empty(), "old v2 save without edict keys restores cleanly")
