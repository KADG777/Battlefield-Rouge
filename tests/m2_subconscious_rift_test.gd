extends Node
## M2-4 Headless Acceptance Suite — Subconscious Rift (Chaos 8 Curses × 8 Blessings):
## 1) Safety gate (hp <= 20 rejected with 0 HP lost; hp > 20 deducts 20 true HP bypassing shield/invuln/damage_taken, leaves >= 1 HP)
## 2) Floor spawn cap (<= 1 per floor, strictly Room 1/2/4) & Rift transition room (0 enemies, 0 Boss countdown consumed, 1 return door)
## 3) Countdown red line: shop / rest / rift rooms NEVER decrement rooms_left; ONLY combat & miniboss clears decrement and transform at 0
## 4) All 8 temporary curses real mechanics (move speed, reload +45%, dash CD +60%, hide bars+warnings, damage taken +25%, fire rate -20%, PULSE lock, mind dust suppression)
## 5) All 8 permanent blessings real mechanics (primary dmg, melee+parry dmg, PULSE dmg+radius, max HP+heal, all-source crit, +1 dash & 1.5s +25% post-dash dmg, mind dust+will_shards economy, immortal_echo extra defiance)
## 6) Snapshot save -> restore 100% consistency, schema validation, and reset_run() zeroing
## 7) RiftPicker (3 cards + reroll), RealmHUD top status bar + transform/reject banners, and Tab BuildInspector records

var _passed := 0
var _failed := 0


func _check(label: String, condition: bool, detail := "") -> void:
	if condition:
		_passed += 1
		print("PASS: " + label)
	else:
		_failed += 1
		push_error("FAIL: " + label + ("" if detail.is_empty() else " — " + detail))


func _find_boon(id: String) -> BoonData:
	for card in BoonCatalog.all():
		if card.id == id:
			return card
	return null


func _frames(count: int = 3) -> void:
	for _i in count:
		await get_tree().physics_frame
	await get_tree().process_frame


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	await get_tree().process_frame
	get_tree().current_scene = null

	await _test_hp_safety_gate_and_true_cost()
	await _test_floor_spawn_and_boss_countdown_invariance()
	await _test_countdown_only_combat_and_miniboss()
	await _test_all_eight_curses()
	await _test_all_eight_blessings()
	await _test_snapshot_save_restore_and_reset()
	await _test_picker_hud_and_inspector_ui()
	await _test_codex_r1_regressions()

	RunDirector.reset_run()
	print("M2 SUBCONSCIOUS RIFT SUMMARY: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _spawn_combat_stage(rift_enabled := true, hp := 100.0) -> RealmStage:
	var stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.room_index = 0
	stage.room_type = RunDirector.ROOM_TYPE_COMBAT
	stage.rift_portal_enabled = rift_enabled
	stage.skip_entry_reward = true
	stage.configure_run(0, [], [], hp, [])
	add_child(stage)
	await _frames(4)
	return stage


func _clear_stage_enemies(stage: RealmStage) -> void:
	while not stage.cleared:
		for actor in stage.enemies.duplicate():
			if is_instance_valid(actor):
				var h: Health = actor.get("health") as Health
				if h != null and not h.is_dead():
					h.apply_damage(99999.0, Hitbox.BodyPart.BODY)
		await _frames(3)
		if stage.cleared or (stage.living_enemies() == 0 and not stage.has_pending_waves()):
			break


func _test_hp_safety_gate_and_true_cost() -> void:
	RunDirector.reset_run()
	var stage := await _spawn_combat_stage(true, 100.0)
	var portal := stage.rift_portal
	_check("Combat stage spawns floor RiftPortal when enabled", is_instance_valid(portal))

	# Combat lock: cannot enter while enemies remain alive; unlocks once room is cleared.
	stage.player.position = portal.position + Vector3(0.0, 0.1, 1.2)
	await _frames(2)
	_check("Portal refuses entry while enemies remain alive",
		not stage.can_interact_rift_portal() and not portal.can_enter(stage.player) and not stage.request_rift_interact())
	await _clear_stage_enemies(stage)

	# Case 1: hp == 20.0 strictly rejected with 0 HP lost, player alive.
	stage.player.health.health = 20.0
	var reject_msgs: Array[String] = []
	stage.rift_entry_rejected.connect(func(_s, msg: String): reject_msgs.append(msg))
	stage.player.position = portal.position + Vector3(0.0, 0.1, 1.2)
	await _frames(2)
	_check("Portal refuses entry at hp == 20", not portal.can_enter(stage.player))
	var interacted := stage.request_rift_interact()
	_check("Low-HP interact consumes press with rejection feedback", interacted and not reject_msgs.is_empty() and reject_msgs[0].contains("生命不足"))
	_check("hp == 20 deals 0 damage and keeps player alive", is_equal_approx(stage.player.health.health, 20.0) and not stage.player.health.is_dead())
	_check("Portal remains unconsumed after low-HP rejection", not portal.consumed)

	# Case 2: hp == 12.0 also rejected.
	stage.player.health.health = 12.0
	var res_low := portal.try_enter(stage.player)
	_check("hp == 12 rejected with insufficient_hp and 0 damage", not bool(res_low.ok) and res_low.reason == "insufficient_hp" and is_equal_approx(stage.player.health.health, 12.0))

	# Case 3: hp == 21.0 WITH shield, invulnerability, AND fragile_shell (+25% dmg taken):
	# must bypass ALL of them, deduct fixed 20 true HP, and leave exact 1.0 HP alive!
	stage.player.health.health = 21.0
	stage.player.health.max_shield = 80.0
	stage.player.health.grant_shield(50.0)
	stage.player.health.invulnerable = true
	stage.player.boons.rift.accept_offer({"curse_id": "fragile_shell", "rooms_left": 2, "blessing_id": "shattered_gun_soul", "tier": 0})
	var res_ok := portal.try_enter(stage.player)
	_check("hp == 21 allowed to enter Rift portal", bool(res_ok.ok))
	_check("Deducts exact 20.0 true HP leaving 1.0 HP alive", is_equal_approx(float(res_ok.dealt), 20.0) and is_equal_approx(stage.player.health.health, 1.0) and not stage.player.health.is_dead(), "hp=%s dealt=%s" % [stage.player.health.health, res_ok.dealt])
	_check("Rift entry cost bypasses shield (shield untouched at 50)", is_equal_approx(stage.player.health.shield_points, 50.0))

	stage.queue_free()
	await _frames(2)


func _test_floor_spawn_and_boss_countdown_invariance() -> void:
	var prev_path := MetaProgression.override_path
	var tmp := ProjectSettings.globalize_path("user://test_m2_4_rift_flow.json")
	if FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(tmp)
	MetaProgression.override_path = tmp
	MetaProgression.load_save()

	# Verify deterministic <= 1 per floor strictly in Room 1/2/4 across 30 seeds.
	var valid_slots := true
	for s in range(100, 130):
		RunDirector.reset_run()
		RunDirector.run_seed = s * 97
		for f in 4:
			var slot := RunDirector.rift_spawn_slot_for_floor(f)
			if slot != RunDirector.ROOM_COMBAT_1 and slot != RunDirector.ROOM_COMBAT_2 and slot != RunDirector.ROOM_COMBAT_4:
				valid_slots = false
	_check("Deterministic floor Rift slot is strictly in {Room 1, Room 2, Room 4} (30 seeds × 4 floors)", valid_slots)

	# Full transition flow: Room 0 -> Rift transition room -> single return door -> Room 1 (Boss countdown unchanged).
	RunDirector.reset_run()
	RunDirector.active = true
	RunDirector.run_id = "rift_flow_run_1"
	RunDirector.run_seed = 424242
	RunDirector.order = [0, 1, 2, 3]
	RunDirector.floor_index = 0
	RunDirector.room_index = RunDirector.ROOM_COMBAT_1
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_COMBAT
	RunDirector.hp = 90.0
	var doors_before := RunDirector.exit_doors_for_current_room()
	var scheduled_next_slot := int(doors_before[0].get("room_index", -1))
	var rooms_to_boss_before := RunDirector.ROOM_BOSS - RunDirector.room_index

	var entered := RunDirector.enter_rift_transition(true)
	_check("enter_rift_transition succeeds and persists checkpoint", entered)
	_check("Rift transition keeps room_index unchanged (0 Boss countdown consumed)", RunDirector.room_index == RunDirector.ROOM_COMBAT_1 and (RunDirector.ROOM_BOSS - RunDirector.room_index) == rooms_to_boss_before)
	_check("Rift transition sets room_type == 'rift' and floor_rift_spawned == true", RunDirector.current_room_type == RunDirector.ROOM_TYPE_RIFT and RunDirector.floor_rift_spawned)
	_check("should_spawn_floor_rift() returns false once floor_rift_spawned is set", not RunDirector.should_spawn_floor_rift())
	var rift_doors := RunDirector.exit_doors_for_current_room()
	_check("Rift transition room has exactly 1 return exit door pointing to originally scheduled next room", rift_doors.size() == 1 and int(rift_doors[0].room_index) == scheduled_next_slot)

	# Instantiate actual Rift transition stage: 0 enemies, sealed gate until contract accepted, then opens single door.
	var rift_stage := preload("res://maps/realms/sloth_rest.tscn").instantiate() as RealmStage
	rift_stage.campaign = true
	rift_stage.rest_room = false
	rift_stage.shop_room = false
	rift_stage.rift_room = true
	rift_stage.room_type = RunDirector.ROOM_TYPE_RIFT
	rift_stage.room_index = RunDirector.room_index
	rift_stage.skip_entry_reward = true
	rift_stage.configure_exit_doors(rift_doors)
	rift_stage.configure_run(0, [], [], 70.0, [])
	add_child(rift_stage)
	await _frames(4)
	_check("Rift transition room spawns 0 enemies", rift_stage.enemies.is_empty())
	_check("Rift transition room exit door is sealed before choosing contract", not rift_stage.exit_ready)
	var picker := rift_stage.open_rift_picker() as RiftPicker
	await _frames(2)
	_check("Rift transition room opens RiftPicker with 3 offers", is_instance_valid(picker) and picker.offers_snapshot().size() == 3)
	picker.choose_index(0)
	await _frames(2)
	_check("Choosing Rift contract unlocks the single return door immediately", rift_stage.exit_ready and rift_stage.exit_door_entries.size() == 1)

	# Advance out of Rift transition room -> lands on originally scheduled Room 1 (slot 1).
	var advanced := RunDirector.advance_room(rift_doors[0])
	_check("Exiting Rift transition room advances cleanly to originally scheduled Room 2 (slot 1)", advanced and RunDirector.room_index == scheduled_next_slot and RunDirector.current_room_type == RunDirector.ROOM_TYPE_COMBAT)

	# Also test RIFT exit door safety gate via RunDirector._stage_exit.
	rift_stage.queue_free()
	await _frames(2)
	var gate_stage := await _spawn_combat_stage(false, 18.0)
	RunDirector.current_stage = gate_stage
	RunDirector.floor_rift_spawned = false
	RunDirector.room_index = 1
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_COMBAT
	var door_rejected: Array[bool] = [false]
	gate_stage.rift_entry_rejected.connect(func(_s, _m): door_rejected[0] = true)
	gate_stage.player.health.health = 18.0
	RunDirector._stage_exit(gate_stage, {"room_index": 2, "room_type": "rift", "reward_type": int(DoorRewardMarker.Reward.RIFT), "is_miniboss": false})
	_check("RIFT exit door rejects hp <= 20 without deducting HP or entering Rift", door_rejected[0] and is_equal_approx(gate_stage.player.health.health, 18.0) and RunDirector.current_room_type != RunDirector.ROOM_TYPE_RIFT)
	gate_stage.player.health.health = 65.0
	RunDirector._transitioning = false
	RunDirector._stage_exit(gate_stage, {"room_index": 2, "room_type": "rift", "reward_type": int(DoorRewardMarker.Reward.RIFT), "is_miniboss": false})
	_check("RIFT exit door deducts 20 true HP and enters Rift transition room without incrementing room_index", is_equal_approx(gate_stage.player.health.health, 45.0) and RunDirector.current_room_type == RunDirector.ROOM_TYPE_RIFT and RunDirector.room_index == 1)
	RunDirector._epoch += 1
	RunDirector._transitioning = false
	gate_stage.queue_free()
	await _frames(2)
	DirAccess.remove_absolute(tmp)
	MetaProgression.override_path = prev_path
	MetaProgression.load_save()


func _test_countdown_only_combat_and_miniboss() -> void:
	RunDirector.reset_run()
	var stage := await _spawn_combat_stage(false, 100.0)
	var rm: RiftManager = stage.player.boons.rift
	var transformed_events: Array[Dictionary] = []
	stage.player.boons.rift_transformed.connect(func(e: Dictionary): transformed_events.append(e))

	rm.accept_offer({
		"curse_id": "dash_overload",
		"rooms_left": 2,
		"blessing_id": "shattered_gun_soul",
		"tier": RiftManager.TIER_RARE,
	})
	_check("Accepted curse starts with rooms_left == 2", rm.active_rift_curses.size() == 1 and int(rm.active_rift_curses[0].rooms_left) == 2)

	# Non-combat rooms must NEVER decrement rooms_left.
	rm.on_combat_room_cleared("0:2_shop", RunDirector.ROOM_TYPE_SHOP)
	rm.on_combat_room_cleared("0:4_rest", RunDirector.ROOM_TYPE_REST)
	rm.on_combat_room_cleared("0:1_rift", RunDirector.ROOM_TYPE_RIFT)
	_check("Shop, Rest, and Rift rooms do NOT decrement rooms_left", int(rm.active_rift_curses[0].rooms_left) == 2 and rm.completed_rift_blessings.is_empty())

	# Combat room clear decrements 2 -> 1 (deduped by room_key).
	rm.on_combat_room_cleared("0:0", RunDirector.ROOM_TYPE_COMBAT)
	rm.on_combat_room_cleared("0:0", RunDirector.ROOM_TYPE_COMBAT)
	_check("Combat room clear decrements rooms_left once (2 -> 1) with room_key dedupe", int(rm.active_rift_curses[0].rooms_left) == 1)

	# Miniboss room clear decrements 1 -> 0, unloads curse, activates permanent blessing!
	var done := rm.on_combat_room_cleared("0:2", RunDirector.ROOM_TYPE_MINIBOSS)
	_check("Miniboss room clear zeroes curse, unloads curse, and activates permanent blessing", done.size() == 1 and rm.active_rift_curses.is_empty() and rm.completed_rift_blessings.size() == 1)
	_check("Transformation signal fired and dash recharge restored while primary damage +50% active",
		transformed_events.size() == 1
		and is_equal_approx(stage.player.stats.get_value(Stats.DASH_RECHARGE), 1.0)
		and is_equal_approx(stage.player.stats.get_value(Stats.PRIMARY_DAMAGE), 1.50))

	stage.queue_free()
	await _frames(2)


func _test_all_eight_curses() -> void:
	RunDirector.reset_run()
	RunDirector.active = true
	var stage := await _spawn_combat_stage(false, 100.0)
	RunDirector.current_stage = stage
	var p := stage.player
	var rm := p.boons.rift

	# 1. weightless_cadence: move speed -20%
	rm.clear()
	rm.accept_offer({"curse_id": "weightless_cadence", "rooms_left": 2, "blessing_id": "shattered_gun_soul", "tier": 0})
	_check("Curse 1 (失重步频): MOVE_SPEED == 0.80 (-20%)", is_equal_approx(p.stats.get_value(Stats.MOVE_SPEED), 0.80))

	# 2. sluggish_reload: reload duration +45% (RELOAD_SPEED = 1 / 1.45)
	rm.clear()
	rm.accept_offer({"curse_id": "sluggish_reload", "rooms_left": 2, "blessing_id": "shattered_gun_soul", "tier": 0})
	var reload_dur_scale := 1.0 / p.stats.get_value(Stats.RELOAD_SPEED)
	_check("Curse 2 (迟滞换弹): reload duration scale == 1.45 (+45%)", absf(reload_dur_scale - 1.45) < 0.001, "scale=%s" % reload_dur_scale)

	# 3. dash_overload: dash cooldown +60% (DASH_RECHARGE = 1 / 1.60)
	rm.clear()
	rm.accept_offer({"curse_id": "dash_overload", "rooms_left": 2, "blessing_id": "shattered_gun_soul", "tier": 0})
	var dash_cd_scale := 1.0 / p.stats.get_value(Stats.DASH_RECHARGE)
	_check("Curse 3 (冲刺过载): dash cooldown scale == 1.60 (+60%)", absf(dash_cd_scale - 1.60) < 0.001, "scale=%s" % dash_cd_scale)

	# 4. blind_reticle: hides enemy overhead health bars & attack warning rings
	rm.clear()
	var bars := EnemyHealthBars.new()
	add_child(bars)
	bars.setup(p, stage, stage.enemies)
	_check("Curse 4 baseline: warnings & enemy health bars enabled before blind_reticle", p.realm_effects.warnings_enabled and bars._can_show())
	rm.accept_offer({"curse_id": "blind_reticle", "rooms_left": 1, "blessing_id": "shattered_gun_soul", "tier": 0})
	var enemies_hidden := true
	for e in stage.enemies:
		if is_instance_valid(e) and "warnings_enabled" in e and bool(e.get("warnings_enabled")):
			enemies_hidden = false
	_check("Curse 4 (盲目准星): hides player warnings, enemy warnings, and EnemyHealthBars", not p.realm_effects.warnings_enabled and enemies_hidden and not bars._can_show())
	rm.on_combat_room_cleared("blind_clear", "combat")
	_check("Curse 4 restored cleanly after curse ends", p.realm_effects.warnings_enabled and bars._can_show())
	bars.queue_free()

	# 5. fragile_shell: incoming damage +25%
	rm.clear()
	rm.accept_offer({"curse_id": "fragile_shell", "rooms_left": 2, "blessing_id": "shattered_gun_soul", "tier": 0})
	p.health.health = 100.0
	p.health.shield_points = 0.0
	var dealt := p.health.apply_damage(20.0, Hitbox.BodyPart.BODY, null, {})
	_check("Curse 5 (易碎心壳): incoming damage +25% (20 -> 25)", is_equal_approx(dealt, 25.0), "dealt=%s" % dealt)

	# 6. heavy_trigger: weapon fire rate -20%
	rm.clear()
	rm.accept_offer({"curse_id": "heavy_trigger", "rooms_left": 2, "blessing_id": "shattered_gun_soul", "tier": 0})
	_check("Curse 6 (沉重扳机): weapon effective fire rate == 0.80 (-20%)", is_equal_approx(p.weapon._effective_fire_rate(), 0.80))

	# 7. stagnant_pulse: locks C-key PULSE skill
	rm.clear()
	var pulse_card := _find_boon("sloth_pulse_amber")
	p.boons.equip(pulse_card)
	_check("Curse 7 baseline: PULSE castable before stagnant_pulse", p.boons.can_cast_pulse())
	rm.accept_offer({"curse_id": "stagnant_pulse", "rooms_left": 1, "blessing_id": "shattered_gun_soul", "tier": 0})
	_check("Curse 7 (滞涩脉冲): blocks can_cast_pulse() and C-slot activation", not p.boons.can_cast_pulse() and not p.combat_traits.try_activate_c_slot())
	rm.on_combat_room_cleared("pulse_clear", "combat")
	_check("Curse 7 unlocked after curse expires", p.boons.can_cast_pulse())

	# 8. dust_dissipation: suppresses mind dust gains during curse
	rm.clear()
	RunDirector._clear_mind_dust()
	rm.accept_offer({"curse_id": "dust_dissipation", "rooms_left": 1, "blessing_id": "shattered_gun_soul", "tier": 0})
	RunDirector.add_mind_dust(100)
	_check("Curse 8 (尘埃散逸): suppresses RunDirector.add_mind_dust to 0", RunDirector.mind_dust == 0)
	rm.on_combat_room_cleared("dust_clear", "combat")
	RunDirector.add_mind_dust(100)
	_check("Curse 8 restores mind dust gain after expiry", RunDirector.mind_dust == 100)

	stage.queue_free()
	await _frames(2)


func _test_all_eight_blessings() -> void:
	RunDirector.reset_run()
	RunDirector.active = true
	var stage := await _spawn_combat_stage(false, 100.0)
	RunDirector.current_stage = stage
	var p := stage.player
	var rm := p.boons.rift

	# 1. shattered_gun_soul: Primary weapon damage +35% / +50% / +65%
	var gun_ok := true
	var expected_gun := [1.35, 1.50, 1.65]
	for t in 3:
		rm.clear()
		rm.grant_completed_blessing("shattered_gun_soul", t)
		if not is_equal_approx(p.stats.get_value(Stats.PRIMARY_DAMAGE), expected_gun[t]) or not is_equal_approx(p.stats.get_value(Stats.MELEE_DAMAGE), 1.0):
			gun_ok = false
	_check("Blessing 1 (碎镜枪魂): PRIMARY_DAMAGE +35%/+50%/+65% without leaking to melee", gun_ok)

	# 2. rift_blade_edge: Melee & Parry damage +55% / +75% / +100%
	var blade_ok := true
	var expected_blade := [1.55, 1.75, 2.00]
	for t in 3:
		rm.clear()
		rm.grant_completed_blessing("rift_blade_edge", t)
		var parry_ctx := {"damage": 40.0, "projectile": null}
		p.boons.dispatch(&"parry", parry_ctx)
		if not is_equal_approx(p.stats.get_value(Stats.MELEE_DAMAGE), expected_blade[t]) or not is_equal_approx(float(parry_ctx.damage), 40.0 * expected_blade[t]):
			blade_ok = false
	_check("Blessing 2 (裂隙刃锋): MELEE_DAMAGE & parry reflected damage +55%/+75%/+100%", blade_ok)

	# 3. runaway_pulse: PULSE damage & radius +45% / +65% / +85%
	var pulse_ok := true
	var expected_pulse := [1.45, 1.65, 1.85]
	p.boons.equip(_find_boon("wrath_pulse_shrapnel"))
	rm.clear()
	var base_pulse_dmg := p.boons.scaled_parameter("wrath_pulse_shrapnel", "damage", 70.0)
	var base_pulse_rad := p.boons.scaled_parameter("wrath_pulse_shrapnel", "blast_radius", 5.0)
	for t in 3:
		rm.clear()
		rm.grant_completed_blessing("runaway_pulse", t)
		var dmg := p.boons.scaled_parameter("wrath_pulse_shrapnel", "damage", 70.0)
		var rad := p.boons.scaled_parameter("wrath_pulse_shrapnel", "blast_radius", 5.0)
		if absf(dmg - base_pulse_dmg * expected_pulse[t]) > 0.01 or absf(rad - base_pulse_rad * expected_pulse[t]) > 0.01:
			pulse_ok = false
	_check("Blessing 3 (失控脉冲): PULSE damage & blast_radius +45%/+65%/+85%", pulse_ok)

	# 4. deep_capacity: Max HP +35 / +50 / +65 and heals by same delta
	var cap_ok := true
	var expected_hp := [35.0, 50.0, 65.0]
	for t in 3:
		rm.clear()
		var base_max := p.health.max_health
		p.health.health = 50.0
		rm.grant_completed_blessing("deep_capacity", t)
		if not is_equal_approx(p.health.max_health, base_max + expected_hp[t]) or not is_equal_approx(p.health.health, 50.0 + expected_hp[t]):
			cap_ok = false
	_check("Blessing 4 (深层扩容): Max HP +35/+50/+65 and heals by exact delta", cap_ok)

	# 5. aftershock_crit: All-source crit chance +12% / +18% / +24%
	var crit_ok := true
	var expected_crit := [0.12, 0.18, 0.24]
	var base_crit := float(p.stats.base.get(Stats.CRIT_CHANCE, 0.0))
	for t in 3:
		rm.clear()
		rm.grant_completed_blessing("aftershock_crit", t)
		if absf(p.stats.get_value(Stats.CRIT_CHANCE) - (base_crit + expected_crit[t])) > 0.0001 or absf(rm.aftershock_crit_bonus() - expected_crit[t]) > 0.0001:
			crit_ok = false
	_check("Blessing 5 (余波暴击): all-source crit chance +12%/+18%/+24%", crit_ok)

	# 6. void_stride: +1 dash charge & 1.5s +25% post-dash damage
	rm.clear()
	var base_dash_cap := p.dash_max_charges()
	rm.grant_completed_blessing("void_stride", 0)
	_check("Blessing 6 (虚空步履): dash max charges +1", p.dash_max_charges() == base_dash_cap + 1)
	p.boons.dispatch(&"dash_started", {"source": p})
	_check("Blessing 6: post-dash window active immediately with +25% multiplier", rm.is_post_dash_active() and is_equal_approx(rm.post_dash_damage_multiplier(), 1.25))
	var hit_ctx := {"source": p, "damage": 100.0, "damage_scaled": true, "proc_depth": 0, "critical": true}
	p.boons.dispatch(&"hit_before", hit_ctx)
	_check("Blessing 6: outgoing hit_before scaled +25% during 1.5s window (100 -> 125)", is_equal_approx(float(hit_ctx.damage), 125.0))
	rm.tick(1.6)
	_check("Blessing 6: post-dash window expires after 1.5s", not rm.is_post_dash_active() and is_equal_approx(rm.post_dash_damage_multiplier(), 1.0))

	# 7. abundant_fissure: Mind Dust & Will Shards +45% / +65% / +85%
	var econ_ok := true
	var expected_dust := [145, 165, 185]
	var expected_will := [29, 33, 37]
	for t in 3:
		rm.clear()
		RunDirector._clear_mind_dust()
		RunDirector.earned_will = 0
		rm.grant_completed_blessing("abundant_fissure", t)
		RunDirector.add_mind_dust(100)
		RunDirector.add_earned_will(20)
		if RunDirector.mind_dust != expected_dust[t] or RunDirector.earned_will != expected_will[t]:
			econ_ok = false
	_check("Blessing 7 (丰饶裂痕): Mind Dust (+45%/+65%/+85%) & Will Shards (+45%/+65%/+85%)", econ_ok)

	# 8. immortal_echo (Legendary): +1 extra Death Defiance (works even with meta defiance == 0)
	rm.clear()
	MetaProgression.levels["defiance"] = 0
	MetaProgression.defiance_consumed = true
	MetaProgression.apply_to_player(p)
	rm.grant_completed_blessing("immortal_echo", RiftManager.TIER_LEGENDARY)
	_check("Blessing 8 (不灭回响): grants +1 extra_defiance_charges", rm.extra_defiance_charges == 1)
	p.health.health = 25.0
	p.health.apply_damage(80.0, Hitbox.BodyPart.BODY, null, {})
	_check("Blessing 8: intercepts lethal hit, revives to 40% max HP, consumes charge (1 -> 0)",
		not p.health.is_dead() and is_equal_approx(p.health.health, p.health.max_health * 0.4) and rm.extra_defiance_charges == 0)
	# The revival plays the death-shatter -> reassembly cinematic and keeps
	# invulnerability through it plus a 1s grace; once that window ends the next
	# lethal hit kills normally.
	p.health.revival_invulnerable = false
	p.health._revival_invulnerable_left = 0.0
	p.health.apply_damage(999.0, Hitbox.BodyPart.BODY, null, {})
	_check("Blessing 8: second lethal hit kills normally once charge is spent", p.health.is_dead())

	stage.queue_free()
	await _frames(2)


func _test_snapshot_save_restore_and_reset() -> void:
	var prev_path := MetaProgression.override_path
	var tmp := ProjectSettings.globalize_path("user://test_m2_4_rift_snap.json")
	if FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(tmp)
	MetaProgression.override_path = tmp
	MetaProgression.load_save()
	RunDirector.reset_run()
	RunDirector.active = true
	RunDirector.run_id = "rift_snap_run"
	RunDirector.run_seed = 778899
	RunDirector.order = [0, 1, 2, 3]
	RunDirector.floor_index = 0
	RunDirector.room_index = 1
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_COMBAT
	RunDirector.floor_rift_spawned = true

	var stage := await _spawn_combat_stage(false, 80.0)
	RunDirector.current_stage = stage
	var rm := stage.player.boons.rift
	rm.accept_offer({"curse_id": "heavy_trigger", "rooms_left": 2, "blessing_id": "aftershock_crit", "tier": RiftManager.TIER_EPIC})
	rm.grant_completed_blessing("deep_capacity", RiftManager.TIER_RARE) # +50 max HP (150)
	rm.grant_completed_blessing("shattered_gun_soul", RiftManager.TIER_EPIC) # +65% primary dmg
	rm.grant_completed_blessing("immortal_echo", RiftManager.TIER_LEGENDARY) # +1 defiance
	stage.player.health.health = 92.0
	RunDirector.capture_player(stage.player)
	var saved_ok := RunDirector._checkpoint_active_run()
	_check("Snapshot with active Rift curses & completed blessings passes schema & saves to disk", saved_ok)

	var snap := RunDirector.snapshot()
	# Verify schema rejects malformed rift_state.
	var bad_snap := snap.duplicate(true)
	bad_snap["rift_state"] = {"active_curses": [{"curse_id": "fake_curse", "blessing_id": "shattered_gun_soul", "rooms_left": 2, "tier": 0}]}
	_check("Schema rejects malformed rift_state curse_id", not MetaProgression._valid_active_run(bad_snap, {}))

	# Reset run must clear everything to 0.
	RunDirector.reset_run()
	_check("reset_run() zeroes rift_state and floor_rift_spawned", RunDirector.rift_state.is_empty() and not RunDirector.floor_rift_spawned)

	# Restore from disk snapshot into a fresh player & verify 100% parity without phantom healing.
	var restored_ok := RunDirector.restore_snapshot(MetaProgression.active_run)
	_check("restore_snapshot succeeds from persisted Rift checkpoint", restored_ok)
	stage.queue_free()
	await _frames(2)

	var fresh_stage := await _spawn_combat_stage(false, 100.0)
	RunDirector.restore_player(fresh_stage.player)
	var rm2 := fresh_stage.player.boons.rift
	_check("Restored active_rift_curses matches 100%",
		rm2.active_rift_curses.size() == 1
		and String(rm2.active_rift_curses[0].curse_id) == "heavy_trigger"
		and int(rm2.active_rift_curses[0].rooms_left) == 2
		and String(rm2.active_rift_curses[0].blessing_id) == "aftershock_crit"
		and int(rm2.active_rift_curses[0].tier) == RiftManager.TIER_EPIC)
	_check("Restored completed_rift_blessings & extra_defiance_charges match 100%",
		rm2.completed_rift_blessings.size() == 3 and rm2.extra_defiance_charges == 1)
	_check("Restored stats & exact HP (no phantom healing) match 100%",
		is_equal_approx(fresh_stage.player.health.max_health, 150.0)
		and is_equal_approx(fresh_stage.player.health.health, 92.0)
		and is_equal_approx(fresh_stage.player.stats.get_value(Stats.PRIMARY_DAMAGE), 1.65)
		and is_equal_approx(fresh_stage.player.stats.get_value(Stats.PRIMARY_FIRE_RATE), 0.80))

	fresh_stage.queue_free()
	await _frames(2)
	DirAccess.remove_absolute(tmp)
	MetaProgression.override_path = prev_path
	MetaProgression.load_save()


func _test_picker_hud_and_inspector_ui() -> void:
	RunDirector.reset_run()
	var stage := await _spawn_combat_stage(false, 100.0)
	stage.rerolls_remaining = 2

	# Test RiftPicker + reroll.
	var picker := stage.open_rift_picker() as RiftPicker
	await _frames(2)
	var before_offers := picker.offers_snapshot()
	_check("RiftPicker presents 3 distinct curse-blessing offers", before_offers.size() == 3)
	picker._request_reroll()
	await _frames(2)
	_check("RiftPicker reroll decrements rerolls_remaining (2 -> 1)", stage.rerolls_remaining == 1)
	picker.choose_index(0)
	await _frames(2)

	# Verify HUD top status strip formatting & transformation banner.
	stage.player.boons.rift.clear()
	stage.player.boons.rift.accept_offer({
		"curse_id": "dash_overload",
		"rooms_left": 2,
		"blessing_id": "shattered_gun_soul",
		"tier": RiftManager.TIER_RARE,
	})
	await _frames(2)
	var hud_lines := stage.hud.rift_curse_texts()
	_check("RealmHUD top status bar renders formatted curse + rooms_left + target blessing",
		hud_lines.size() == 1 and hud_lines[0] == "⚡ 冲刺过载 · 剩 2 房 → 碎镜枪魂 +50%",
		"got=%s" % [hud_lines])

	# Trigger transformation & check banner + Tab BuildInspector snapshot.
	stage.player.boons.rift.on_combat_room_cleared("ui_1", "combat")
	stage.player.boons.rift.on_combat_room_cleared("ui_2", "combat")
	await _frames(2)
	_check("RealmHUD shows Rift transformation banner on zeroing", stage.hud.rift_transform_text().contains("裂隙蜕变完成") and stage.hud.rift_transform_text().contains("碎镜枪魂"))
	_check("RealmHUD hides top curse strip once all curses transformed", stage.hud.rift_curse_texts().is_empty())

	# Add one active curse alongside completed blessing and open Tab BuildInspector.
	stage.player.boons.rift.accept_offer({
		"curse_id": "fragile_shell",
		"rooms_left": 3,
		"blessing_id": "void_stride",
		"tier": RiftManager.TIER_COMMON,
	})
	var opened := stage.hud.inspector.try_open()
	await _frames(2)
	var snap := stage.hud.inspector.snapshot()
	_check("Tab BuildInspector opens cleanly and exposes rift_curses + rift_blessings",
		opened and (snap.rift_curses as Array).size() == 1 and (snap.rift_blessings as Array).size() == 1)
	stage.hud.inspector.close()

	stage.queue_free()
	await _frames(2)


func _test_codex_r1_regressions() -> void:
	var prev_path := MetaProgression.override_path
	var tmp := ProjectSettings.globalize_path("user://test_m2_4_codex_r1.json")
	if FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(tmp)
	MetaProgression.override_path = tmp
	MetaProgression.load_save()

	# R1 #2 & #4: RIFT as first exit door never loops back into RIFT; early floor entry returns to next main-line room.
	RunDirector.reset_run()
	RunDirector.active = true
	RunDirector.run_id = "codex_r1_loop"
	RunDirector.run_seed = 1
	RunDirector.order = [0, 1, 2, 3]
	RunDirector.floor_index = 0
	RunDirector.room_index = 0
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_COMBAT
	RunDirector.hp = 90.0
	RunDirector.pending_doors = [
		{"index": 0, "room_index": 1, "room_type": "rift", "reward_type": int(DoorRewardMarker.Reward.RIFT), "is_miniboss": false, "label": "潜意识裂隙"},
	]
	RunDirector._doors_bound_floor = 0
	RunDirector._doors_bound_room = 0
	RunDirector._doors_bound_has_rest = true
	RunDirector._doors_bound_room_type = RunDirector.ROOM_TYPE_COMBAT
	var ok_loop := RunDirector.enter_rift_transition(false)
	var ret_doors := RunDirector.exit_doors_for_current_room()
	_check("R1 #2/#4: Rift return door strips RIFT type and points to scheduled next room (slot 1)",
		ok_loop and ret_doors.size() == 1
		and int(ret_doors[0].room_index) == 1
		and str(ret_doors[0].room_type) != RunDirector.ROOM_TYPE_RIFT
		and int(ret_doors[0].reward_type) != int(DoorRewardMarker.Reward.RIFT),
		"ret=%s" % [ret_doors])

	# R1 #5: Rift reroll persists rerolls + rift_reroll_count on disk so reload preserves rerolled offers.
	var rift_stage := preload("res://maps/realms/sloth_rest.tscn").instantiate() as RealmStage
	rift_stage.campaign = true
	rift_stage.rest_room = false
	rift_stage.shop_room = false
	rift_stage.rift_room = true
	rift_stage.room_type = RunDirector.ROOM_TYPE_RIFT
	rift_stage.room_index = 0
	rift_stage.run_seed = RunDirector.run_seed
	rift_stage.rerolls_remaining = 2
	rift_stage.skip_entry_reward = true
	rift_stage.configure_exit_doors(ret_doors)
	rift_stage.configure_run(0, [], [], 70.0, [])
	add_child(rift_stage)
	await _frames(4)
	RunDirector.current_stage = rift_stage
	rift_stage.reroll_spent.connect(RunDirector._reroll_spent)
	var picker := rift_stage.open_rift_picker() as RiftPicker as RiftPicker
	await _frames(2)
	picker._request_reroll()
	await _frames(2)
	var rerolled_offers := picker.offers_snapshot()
	picker.close()
	rift_stage.queue_free()
	await _frames(2)
	RunDirector.reset_run()
	var fresh_meta := MetaProgressionStore.new()
	fresh_meta.override_path = tmp
	var loaded_disk := fresh_meta.load_save()
	RunDirector.restore_snapshot(fresh_meta.active_run)
	_check("R1 #5: Cold disk JSON load after Rift reroll preserves rerolls == 1 and rift_reroll_count == 1",
		loaded_disk and RunDirector.rerolls == 1 and RunDirector.rift_reroll_count == 1)
	fresh_meta.free()
	var rift_stage_2 := preload("res://maps/realms/sloth_rest.tscn").instantiate() as RealmStage
	rift_stage_2.campaign = true
	rift_stage_2.rest_room = false
	rift_stage_2.shop_room = false
	rift_stage_2.rift_room = true
	rift_stage_2.room_type = RunDirector.ROOM_TYPE_RIFT
	rift_stage_2.room_index = 0
	rift_stage_2.run_seed = RunDirector.run_seed
	rift_stage_2.rerolls_remaining = RunDirector.rerolls
	rift_stage_2.rift_reroll_count = RunDirector.rift_reroll_count
	rift_stage_2.skip_entry_reward = true
	rift_stage_2.configure_exit_doors(ret_doors)
	rift_stage_2.configure_run(0, [], [], 70.0, [])
	add_child(rift_stage_2)
	await _frames(4)
	var picker_2 := rift_stage_2.open_rift_picker() as RiftPicker
	await _frames(2)
	_check("R1 #5: Reloaded RiftPicker reproduces exact rerolled 3 offers", picker_2.offers_snapshot() == rerolled_offers)
	picker_2.close()
	rift_stage_2.queue_free()
	await _frames(2)

	# R1 #6: Disk write failure during floor Rift portal entry atomically rolls back HP & portal.
	var barrier := ProjectSettings.globalize_path("user://test_m2_4_barrier_file")
	var bf := FileAccess.open(barrier, FileAccess.WRITE)
	bf.store_string("block")
	bf.close()
	MetaProgression.override_path = barrier + "/cannot-save.json"
	RunDirector.reset_run()
	RunDirector.active = true
	RunDirector.run_id = "codex_r1_diskfail"
	RunDirector.run_seed = 77
	RunDirector.order = [0, 1, 2, 3]
	RunDirector.floor_index = 0
	RunDirector.room_index = 0
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_COMBAT
	var fail_stage := await _spawn_combat_stage(true, 100.0)
	await _clear_stage_enemies(fail_stage)
	fail_stage.player.health.health = 100.0
	RunDirector.current_stage = fail_stage
	fail_stage.rift_portal_entered.connect(RunDirector._stage_rift_entered)
	fail_stage.player.position = fail_stage.rift_portal.position + Vector3(0.0, 0.1, 1.0)
	await _frames(2)
	var fail_interacted := fail_stage.request_rift_interact()
	await _frames(2)
	_check("R1 #6: Checkpoint failure rolls back HP to 100 and unconsumes Rift portal",
		fail_interacted and is_equal_approx(fail_stage.player.health.health, 100.0) and not fail_stage.rift_portal.consumed and not fail_stage.transitioning,
		"interacted=%s hp=%s consumed=%s" % [fail_interacted, fail_stage.player.health.health, fail_stage.rift_portal.consumed])
	fail_stage.queue_free()
	await _frames(2)
	if is_instance_valid(RunDirector._save_notice):
		RunDirector._save_notice.queue_free()
		RunDirector._save_notice = null
		RunDirector._save_retry = null
	DirAccess.remove_absolute(barrier)
	MetaProgression.override_path = tmp
	MetaProgression.load_save()

	# R1 #7: cleared_room_keys persists through export/import so reloading a cleared room cannot double-decrement.
	var stage7 := await _spawn_combat_stage(false, 100.0)
	var rm7 := stage7.player.boons.rift
	rm7.accept_offer({"curse_id": "heavy_trigger", "rooms_left": 3, "blessing_id": "aftershock_crit", "tier": 0})
	rm7.on_combat_room_cleared("0:0", "combat")
	var exported7 := rm7.export_state()
	rm7.clear()
	rm7.import_state(exported7, false)
	rm7.on_combat_room_cleared("0:0", "combat")
	_check("R1 #7: Persisted cleared_room_keys blocks duplicate decrement after reload (rooms_left stays 2)",
		rm7.active_rift_curses.size() == 1 and int(rm7.active_rift_curses[0].rooms_left) == 2)

	# R1 #8: Sloth PULSE burst_damage & burst_radius scale with runaway_pulse.
	stage7.player.boons.equip(_find_boon("sloth_pulse_amber"))
	rm7.clear()
	var base_sb_dmg := stage7.player.boons.scaled_parameter("sloth_pulse_amber", "burst_damage", 60.0)
	var base_sb_rad := stage7.player.boons.scaled_parameter("sloth_pulse_amber", "burst_radius", 3.0)
	rm7.grant_completed_blessing("runaway_pulse", RiftManager.TIER_COMMON)
	var new_sb_dmg := stage7.player.boons.scaled_parameter("sloth_pulse_amber", "burst_damage", 60.0)
	var new_sb_rad := stage7.player.boons.scaled_parameter("sloth_pulse_amber", "burst_radius", 3.0)
	_check("R1 #8: Sloth PULSE burst_damage & burst_radius scale +45% under Common runaway_pulse",
		absf(new_sb_dmg - base_sb_dmg * 1.45) < 0.01 and absf(new_sb_rad - base_sb_rad * 1.45) < 0.01,
		"dmg=%s rad=%s" % [new_sb_dmg, new_sb_rad])

	# R1 #9: Real direct Health.apply_damage path (as used by ReloadCharge) triggers aftershock_crit.
	rm7.clear()
	for _k in 5:
		rm7.grant_completed_blessing("aftershock_crit", RiftManager.TIER_EPIC)
	var real_enemy: Enemy = stage7.enemies[0] if not stage7.enemies.is_empty() else null
	var real_direct_ok := false
	if is_instance_valid(real_enemy) and real_enemy.health != null:
		real_enemy.health.max_health = 500.0
		real_enemy.health.health = 500.0
		var dealt_direct := real_enemy.health.apply_damage(50.0, Hitbox.BodyPart.BODY, stage7.player)
		real_direct_ok = bool(real_enemy.health.last_damage_context.get("critical", false)) and dealt_direct >= 50.0 * stage7.player.stats.get_value(Stats.CRIT_MULTIPLIER) - 0.5
	_check("R1 #9: Real direct Health.apply_damage path (ReloadCharge) triggers aftershock_crit", real_direct_ok)

	# R1 #10: Final duel kill will_shards uses abundant_fissure multiplier (5*1.45=7 + 20*1.45=29 = 36).
	RunDirector.reset_run()
	RunDirector.active = true
	RunDirector.floor_index = 4
	RunDirector.earned_will = 0
	rm7.clear()
	rm7.grant_completed_blessing("abundant_fissure", RiftManager.TIER_COMMON)
	RunDirector.current_stage = stage7
	var w_kill := RunDirector.add_earned_will(RunDirector.KILL_WILL)
	var w_room := RunDirector.add_earned_will(RunDirector.ROOM_WILL)
	_check("R1 #10: Common abundant_fissure scales KILL_WILL(5->7) + ROOM_WILL(20->29) = 36",
		w_kill == 7 and w_room == 29 and RunDirector.earned_will == 36)

	# R1 #3: Static dependency check: zone/realm_stage.gd does not reference ui/boon_picker/rift_picker or RiftPicker.
	var rs_text := FileAccess.get_file_as_string("res://zone/realm_stage.gd")
	_check("R1 #3: zone/realm_stage.gd has no direct ui/boon_picker/rift_picker or RiftPicker dependency",
		not rs_text.contains("ui/boon_picker/rift_picker") and not rs_text.contains("RiftPicker"))

	stage7.queue_free()
	await _frames(2)
	if FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(tmp)
	MetaProgression.override_path = prev_path
	MetaProgression.load_save()
