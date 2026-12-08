extends Node3D
## M1-1 verification: Slot.PULSE=4 serialization compatibility, 4 sin pulse cards,
## DualBoonManager 4-slot pair detection, Boss time-scale clamp, default C-key
## magazine fallback, BoonOffers replacement, HUD AbilitySlot and 4-slot UI panels.

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const ENEMY_SCENE := preload("res://actors/enemy/enemy.tscn")
const INSPECTOR_SCENE := preload("res://ui/codex/build_inspector.tscn")
const PICKER_SCRIPT := preload("res://ui/boon_picker/boon_picker.gd")

const SLOTH_PULSE := preload("res://buffs/resources/sloth/sloth_pulse.tres")
const FEAR_PULSE := preload("res://buffs/resources/fear/fear_pulse.tres")
const WRATH_PULSE := preload("res://buffs/resources/wrath/wrath_pulse.tres")
const SORROW_PULSE := preload("res://buffs/resources/sorrow/sorrow_pulse.tres")
const SLOTH_GUN := preload("res://buffs/resources/sloth/sloth_gun_pulse.tres")
const DUAL_SLUMBER_MAGMA := preload("res://buffs/resources/dual/slumber_magma.tres")

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("[FAIL] %s%s" % [label, " — " + detail if not detail.is_empty() else ""])


func _step(frames: int) -> void:
	for _i in frames:
		await get_tree().physics_frame


func _build_floor() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(shape)
	add_child(body)
	return body


func _spawn_enemy(pos: Vector3, hp := 300.0, shield_pts := 0.0, boss := false) -> Enemy:
	var enemy := ENEMY_SCENE.instantiate() as Enemy
	add_child(enemy)
	enemy.global_position = pos
	enemy.set_physics_process(false)
	enemy.health.max_health = hp
	enemy.health.health = hp
	if shield_pts > 0.0:
		enemy.health.max_shield = shield_pts
		enemy.health.shield_points = shield_pts
	if boss:
		enemy.is_boss = true
	Events.enemy_registered.emit(enemy)
	return enemy


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(90.0, true).timeout.connect(func():
		push_error("PulseSlotTest timed out")
		get_tree().quit(2)
	)
	_build_floor()
	await _step(2)

	# 1. P0 serialization compatibility for all 54 legacy .tres cards + 4 new pulse cards.
	_check("Slot.OTHER stays 3 and Slot.PULSE is 4",
		int(BoonData.Slot.GUN) == 0 and int(BoonData.Slot.BLADE) == 1
		and int(BoonData.Slot.DASH) == 2 and int(BoonData.Slot.OTHER) == 3
		and int(BoonData.Slot.PULSE) == 4)
	var all_cards := BoonCatalog.all()
	_check("Catalog has 58 legacy+pulse + 12 pride = 70 cards", all_cards.size() == 70, "got=%d" % all_cards.size())
	var legacy_cores := 0
	var legacy_non_cores := 0
	var pulse_cores := 0
	var pride_cards := 0
	var pulse_ids := ["sloth_pulse_amber", "fear_pulse_shuttle", "wrath_pulse_shrapnel", "sorrow_pulse_surge"]
	for card in all_cards:
		if card.sin == BoonData.Sin.PRIDE:
			pride_cards += 1
		elif pulse_ids.has(card.id):
			if card.core and card.slot == BoonData.Slot.PULSE:
				pulse_cores += 1
		elif card.core:
			if card.slot in [BoonData.Slot.GUN, BoonData.Slot.BLADE, BoonData.Slot.DASH]:
				legacy_cores += 1
		else:
			if card.slot == BoonData.Slot.OTHER:
				legacy_non_cores += 1
	_check("All 54 legacy .tres keep exact pre-M1 slot enums (12 cores in 0..2, 42 non-cores in OTHER=3)",
		legacy_cores == 12 and legacy_non_cores == 42 and pride_cards == 12,
		"cores=%d non_cores=%d pride=%d" % [legacy_cores, legacy_non_cores, pride_cards])
	_check("All 4 new pulse cards are core in Slot.PULSE=4", pulse_cores == 4, "pulse=%d" % pulse_cores)

	# Spawn player + C-key AbilitySlot.
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.global_position = Vector3(0.0, 0.1, 0.0)
	player.set_physics_process(false)
	var mag_slot := AbilitySlot.new()
	mag_slot.mode = AbilitySlot.Mode.MAGAZINE
	add_child(mag_slot)
	mag_slot.setup(player)
	await get_tree().process_frame
	var boons := player.boons

	# 2. Default C-key magazine fallback when no PULSE card is equipped.
	player.stats.set_modifier(&"test_mag", {Stats.RELOAD_BLAST_DAMAGE: {"add": 50.0}})
	player.weapon.ammo = 0
	player.combat_traits._store_empty_magazine()
	mag_slot.advance(0.016)
	_check("Default C-key retains magazine mode when no PULSE equipped",
		not boons.has_pulse_boon() and player.combat_traits.has_reload_charge()
		and not mag_slot.pulse_mode and mag_slot.count_text == "1/1")
	_check("Default C-key throws reload charge", player.combat_traits.try_throw_reload_charge() and not player.combat_traits.has_reload_charge())
	player.stats.remove_modifier(&"test_mag")

	# 3. DualBoonManager.has_pair with GUN=SLOTH and PULSE=WRATH (no BLADE/DASH).
	boons.equip(SLOTH_GUN)
	boons.equip(WRATH_PULSE)
	_check("GUN=SLOTH + PULSE=WRATH unlocks DualBoonManager.has_pair(SLOTH, WRATH)",
		boons.slots[BoonData.Slot.BLADE].data == null
		and boons.slots[BoonData.Slot.DASH].data == null
		and DualBoonManager.has_pair(boons, BoonData.Sin.SLOTH, BoonData.Sin.WRATH)
		and boons.can_equip(DUAL_SLUMBER_MAGMA))
	_check("Unowned pair still returns false", not DualBoonManager.has_pair(boons, BoonData.Sin.FEAR, BoonData.Sin.SORROW))

	# 4. BoonOffers includes PULSE in core draw & replacement queue.
	_check("Equipped PULSE marks another PULSE card as replacement",
		BoonOffers._would_replace(SLOTH_PULSE, boons) and not BoonOffers._would_replace(SLOTH_GUN, boons) == false)
	var offer_rng := RandomNumberGenerator.new()
	offer_rng.seed = 2026
	var seen_pulse_offer := false
	for _attempt in 40:
		var offers := BoonOffers.pick(boons, offer_rng, 3)
		for card in offers:
			if card.slot == BoonData.Slot.PULSE:
				seen_pulse_offer = true
				break
		if seen_pulse_offer:
			break
	_check("BoonOffers surfaces PULSE cards in draw/replacement queue", seen_pulse_offer)

	# 5. BuildInspector & BoonPicker 4-slot UI.
	var inspector := INSPECTOR_SCENE.instantiate() as BuildInspector
	inspector.player = player
	add_child(inspector)
	var snap := inspector.snapshot()
	_check("BuildInspector snapshot exposes 4 core slots with PULSE at index 3",
		snap.slots.size() == 4 and snap.slots[0] == SLOTH_GUN.id and snap.slots[3] == WRATH_PULSE.id,
		"slots=%s" % [snap.slots])
	inspector.try_open()
	await get_tree().process_frame
	inspector.close()
	await get_tree().create_timer(0.22, true).timeout
	inspector.queue_free()

	var picker := PICKER_SCRIPT.new() as BoonPicker
	add_child(picker)
	picker.setup([SLOTH_PULSE, FEAR_PULSE, SORROW_PULSE], boons)
	await get_tree().process_frame
	_check("BoonPicker owned bar shows all 4 core slots including 脉冲",
		picker._owned.text.contains("枪械") and picker._owned.text.contains("战刃")
		and picker._owned.text.contains("冲刺") and picker._owned.text.contains("脉冲")
		and picker._owned.text.contains(WRATH_PULSE.name),
		"owned=%s" % picker._owned.text)
	picker.dismiss_for_transition()
	picker.queue_free()
	get_tree().paused = false

	# 6. Sloth PULSE: 4.5m amber field, 0.45x slow + Boss BOSS_MIN_TIME_SCALE clamp + group clocks + clean replace.
	boons.clear()
	boons.equip(SLOTH_PULSE)
	mag_slot.advance(0.016)
	_check("HUD C-key switches to Sloth PULSE icon and color (idle hidden, no key label)",
		mag_slot.pulse_mode and mag_slot.slot_ready and not mag_slot.locked
		and not mag_slot.visible and not mag_slot.has_key_label()
		and mag_slot.accent_color == BoonIdentity.accent(SLOTH_PULSE)
		and mag_slot.current_icon == BoonIdentity.icon(SLOTH_PULSE))
	var sloth_minion := _spawn_enemy(Vector3(0.0, 0.0, -5.0), 400.0)
	var sloth_boss := _spawn_enemy(Vector3(1.5, 0.0, -5.5), 1000.0, 0.0, true)
	var cast_ok := boons.try_cast_pulse(Vector3(0.0, 1.4, -0.8), Vector3(0.0, -0.05, -1.0))
	mag_slot.advance(0.016)
	_check("Sloth PULSE casts, enters cooldown, and HUD micro-cell surfaces in cooling state",
		cast_ok and boons.pulse_cooldown_remaining > 8.0 and mag_slot.cooling
		and mag_slot.visible and mag_slot.cooldown_fraction > 0.8)
	await _step(30)
	var sloth_eff := boons.effect_for(SLOTH_PULSE.script_hook) as SlothEffect
	_check("Sloth amber orb deploys 4.5m field VFX and attaches clocks to group",
		sloth_eff != null and sloth_eff.pulse_fields.size() >= 1
		and is_instance_valid(sloth_eff.pulse_fields[0].node)
		and sloth_eff.has_latency(sloth_minion) and sloth_eff.has_latency(sloth_boss),
		"fields=%d minion=%s boss=%s" % [sloth_eff.pulse_fields.size() if sloth_eff else -1,
			sloth_eff.has_latency(sloth_minion) if sloth_eff else false,
			sloth_eff.has_latency(sloth_boss) if sloth_eff else false])
	_check("Sloth amber field slows enemy and respects Boss BOSS_MIN_TIME_SCALE (0.45) without hard CC",
		is_equal_approx(sloth_minion.boon_time_scale, 0.45)
		and sloth_boss.boon_time_scale >= BoonManager.BOSS_MIN_TIME_SCALE - 0.001
		and is_equal_approx(sloth_boss.boon_time_scale, 0.45)
		and not sloth_boss.boon_stunned and boons._boss_cc.is_empty(),
		"minion_ts=%.3f boss_ts=%.3f boss_cc=%d" % [sloth_minion.boon_time_scale, sloth_boss.boon_time_scale, boons._boss_cc.size()])
	# Replace Sloth PULSE with Fear PULSE while still holding SLOTH_GUN -> old Sloth field AND pulse clocks cleanly removed, GUN stays intact.
	boons.equip(SLOTH_GUN)
	var hp_before_replace := sloth_minion.health.health
	boons.equip(FEAR_PULSE)
	await _step(2)
	_check("Replacing PULSE cleans up previous Sloth field, pulse clocks, and movement slow even when same-sin GUN stays equipped",
		boons.slots[BoonData.Slot.GUN].data == SLOTH_GUN
		and boons.pulse_cooldown_remaining == 0.0
		and sloth_eff.pulse_fields.is_empty()
		and not sloth_eff.has_latency(sloth_minion)
		and not sloth_eff.has_latency(sloth_boss)
		and is_equal_approx(sloth_minion.boon_time_scale, 1.0)
		and is_equal_approx(sloth_minion.boon_movement_scale, 1.0)
		and is_equal_approx(sloth_boss.boon_time_scale, 1.0),
		"lat=%s ms=%.2f ts=%.2f" % [sloth_eff.has_latency(sloth_minion), sloth_minion.boon_movement_scale, sloth_minion.boon_time_scale])
	await _step(100)
	_check("Canceled Sloth pulse clock never detonates after PULSE replacement",
		is_equal_approx(sloth_minion.health.health, hp_before_replace),
		"before=%.1f after=%.1f" % [hp_before_replace, sloth_minion.health.health])
	boons.remove(SLOTH_GUN.id)
	sloth_minion.queue_free()
	sloth_boss.queue_free()
	await _step(2)

	# 7. Fear PULSE: default C-key respects pitch aiming (looking up ~51 deg),
	#    homing shuttle hits elevated target, body hit gets NO +25% crit bonus,
	#    weakpoint hit gets +25% crit bonus, kill refunds 50% C cooldown.
	var fear_target := _spawn_enemy(Vector3(0.0, 6.2, -5.0), 180.0)
	fear_target.rotation.y = PI
	player.aim_at(fear_target.global_position + Vector3.UP)
	var fear_cast := boons.try_cast_pulse()
	_check("Fear PULSE casts along pitched view_forward and enters 7s cooldown", fear_cast and boons.pulse_cooldown_remaining > 6.5)
	await _step(25)
	player.aim_at(Vector3(0.0, 1.5, -10.0))
	var fear_eff := boons.effect_for(FEAR_PULSE.script_hook) as FearEffect
	_check("Fear homing shuttle hits elevated target, deals damage, and applies 6s mark (+25% weakpoint crit) + panic",
		fear_eff != null and fear_target.health.health < 180.0
		and fear_eff.has_pulse_mark(fear_target)
		and is_equal_approx(fear_eff.pulse_mark_crit_bonus(fear_target), 0.25)
		and fear_eff.has_panic(fear_target),
		"hp=%.1f mark=%s bonus=%.2f" % [fear_target.health.health,
			fear_eff.has_pulse_mark(fear_target) if fear_eff else false,
			fear_eff.pulse_mark_crit_bonus(fear_target) if fear_eff else 0.0])
	# Verify plain non-facet front torso hit does NOT receive the weakpoint +25% crit bonus,
	# while weakpoint (HEAD) DOES receive +25%.
	var body_pos := fear_target.global_position + Vector3(0.0, 0.25, 0.4)
	var st := fear_eff.status_for(fear_target)
	if st != null and st.contact_index(body_pos, Vector3.FORWARD, 0.0) >= 0:
		body_pos = fear_target.global_position + Vector3(0.45, 0.25, 0.0)
	var body_ctx := {"kind": &"gun", "source": player, "target": fear_target, "damage": 10.0,
		"body_part": Hitbox.BodyPart.BODY, "position": body_pos,
		"direction": Vector3.FORWARD, "proc_depth": 0}
	fear_eff.on_event(&"hit_before", body_ctx)
	var head_ctx := {"kind": &"gun", "source": player, "target": fear_target, "damage": 10.0,
		"body_part": Hitbox.BodyPart.HEAD, "position": fear_target.global_position + Vector3(0.0, 1.7, 0.0),
		"direction": Vector3.FORWARD, "proc_depth": 0}
	fear_eff.on_event(&"hit_before", head_ctx)
	_check("Fear mark adds +25% crit only on weakpoint hits, not plain torso hits",
		is_equal_approx(float(body_ctx.get("crit_chance_add", 0.0)), 0.0)
		and is_equal_approx(float(head_ctx.get("crit_chance_add", 0.0)), 0.25),
		"body=%.2f head=%.2f" % [float(body_ctx.get("crit_chance_add", 0.0)), float(head_ctx.get("crit_chance_add", 0.0))])
	var cd_before_kill := boons.pulse_cooldown_remaining
	boons.apply_damage(fear_target, 500.0, {"kind": &"gun", "proc_depth": 0})
	await _step(2)
	_check("Killing Fear-marked enemy refunds 50% C-key cooldown",
		fear_target.health.is_dead() and boons.pulse_cooldown_remaining <= cd_before_kill - boons.pulse_cooldown_duration * 0.45,
		"before=%.2f after=%.2f dur=%.2f" % [cd_before_kill, boons.pulse_cooldown_remaining, boons.pulse_cooldown_duration])
	fear_target.queue_free()
	await _step(2)

	# 8. Wrath PULSE: parabolic 5m blast, 1.5x crystal shield break, strong knockback, scattered embers.
	boons.equip(WRATH_PULSE)
	var wrath_shielded := _spawn_enemy(Vector3(0.0, 0.0, -5.5), 300.0, 100.0)
	var wrath_cast := boons.try_cast_pulse(Vector3(0.0, 1.4, -0.8), Vector3(0.0, -0.15, -1.0))
	_check("Wrath PULSE casts and enters 8s cooldown", wrath_cast and boons.pulse_cooldown_remaining > 7.5)
	await _step(35)
	var wrath_eff := boons.effect_for(WRATH_PULSE.script_hook) as WrathBoons
	_check("Wrath shrapnel breaks 100 crystal shield with 1.5x (70*1.5=105) + applies knockback + scatters embers",
		wrath_eff != null and wrath_shielded.health.shield_points <= 0.01
		and wrath_shielded.health.health < 300.0
		and wrath_eff.has_spite(wrath_shielded)
		and wrath_eff._pulse_embers.size() >= 4,
		"shield=%.1f hp=%.1f spite=%s embers=%d" % [
			wrath_shielded.health.shield_points, wrath_shielded.health.health,
			wrath_eff.has_spite(wrath_shielded) if wrath_eff else false,
			wrath_eff._pulse_embers.size() if wrath_eff else -1])
	wrath_shielded.queue_free()
	await _step(2)

	# 9. Sorrow PULSE: 7m fan wave, destroys normal enemy projectiles, applies wet + erosion to group.
	boons.equip(SORROW_PULSE)
	var sorrow_e1 := _spawn_enemy(Vector3(-1.5, 0.0, -5.0), 300.0)
	var sorrow_e2 := _spawn_enemy(Vector3(1.5, 0.0, -5.5), 300.0)
	var close_shot := Projectile.spawn(self, Vector3(0.0, 1.2, -0.4), Vector3.BACK, sorrow_e1, 10.0, 4.0, [])
	close_shot.set_physics_process(false)
	var enemy_shot := Projectile.spawn(self, Vector3(0.0, 1.2, -3.5), Vector3.BACK, sorrow_e1, 10.0, 4.0, [])
	enemy_shot.set_physics_process(false)
	var rear_shot := Projectile.spawn(self, Vector3(0.0, 1.2, 3.5), Vector3.FORWARD, sorrow_e1, 10.0, 4.0, [])
	rear_shot.set_physics_process(false)
	var sorrow_cast := boons.try_cast_pulse()
	await _step(4)
	var sorrow_eff := boons.effect_for(SORROW_PULSE.script_hook) as SorrowEffect
	_check("Sorrow 7m fan surge destroys point-blank (0.4m) and forward enemy projectiles (keeps rear) and applies wet + 2 erosion to group",
		sorrow_cast and (not is_instance_valid(close_shot) or close_shot.is_queued_for_deletion())
		and (not is_instance_valid(enemy_shot) or enemy_shot.is_queued_for_deletion())
		and is_instance_valid(rear_shot) and not rear_shot.is_queued_for_deletion()
		and sorrow_eff != null
		and sorrow_eff.erosion_layers(sorrow_e1) >= 2 and sorrow_eff.erosion_layers(sorrow_e2) >= 2
		and sorrow_e1.boon_movement_scale < 0.8 and sorrow_e2.boon_movement_scale < 0.8
		and sorrow_e1.health.health < 300.0 and sorrow_e2.health.health < 300.0,
		"close_valid=%s shot_valid=%s e1_ero=%d e2_ero=%d e1_ms=%.2f" % [
			is_instance_valid(close_shot) and not close_shot.is_queued_for_deletion(),
			is_instance_valid(enemy_shot) and not enemy_shot.is_queued_for_deletion(),
			sorrow_eff.erosion_layers(sorrow_e1) if sorrow_eff else -1,
			sorrow_eff.erosion_layers(sorrow_e2) if sorrow_eff else -1,
			sorrow_e1.boon_movement_scale])
	if is_instance_valid(close_shot):
		close_shot.queue_free()
	if is_instance_valid(rear_shot):
		rear_shot.queue_free()
	# Unload PULSE -> reverts HUD C-key back to magazine mode.
	var prev_boons := RunState.boons.duplicate()
	RunState.boons = [SORROW_PULSE]
	var buff_bar := BuffBar.new()
	add_child(buff_bar)
	buff_bar.refresh()
	_check("BuffBar renders PULSE slot badge without OOB", buff_bar.count_label(0) == "脉")
	buff_bar.queue_free()
	RunState.boons = prev_boons
	boons.remove(SORROW_PULSE.id)
	mag_slot.advance(0.016)
	_check("Unloading PULSE reverts HUD C-key back to default magazine mode",
		not boons.has_pulse_boon() and not mag_slot.pulse_mode)
	sorrow_e1.queue_free()
	sorrow_e2.queue_free()

	# Also verify CombatTraits C-key dispatcher routes to PULSE when equipped and magazine when unequipped.
	boons.equip(SLOTH_PULSE)
	var c_pulse := player.combat_traits.try_activate_c_slot()
	_check("CombatTraits C-key dispatcher casts PULSE when equipped",
		c_pulse and boons.pulse_cooldown_remaining > 8.0)
	boons.remove(SLOTH_PULSE.id)
	player.stats.set_modifier(&"test_mag2", {Stats.RELOAD_BLAST_DAMAGE: {"add": 50.0}})
	player.weapon.ammo = 0
	player.combat_traits._store_empty_magazine()
	var c_mag := player.combat_traits.try_activate_c_slot()
	_check("CombatTraits C-key dispatcher reverts to magazine after PULSE removal",
		c_mag and not player.combat_traits.has_reload_charge() and boons.pulse_cooldown_remaining == 0.0)
	player.stats.remove_modifier(&"test_mag2")

	print("PULSE SLOT TEST: %d/%d checks passed, %d failed" % [_checks - _failures, _checks, _failures])
	if _failures == 0:
		print("ALL PASSED")
	get_tree().quit(0 if _failures == 0 else 1)
