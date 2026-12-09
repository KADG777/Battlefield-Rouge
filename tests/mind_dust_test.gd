extends Node3D

var checks := 0
var failures := 0


func check(label: String, ok: bool) -> void:
	checks += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		failures += 1


func _ready() -> void:
	var prev_override := MetaProgression.override_path
	var temp_save := "user://mind_dust_test_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	MetaProgression.override_path = temp_save
	MetaProgression.reset_profile()
	MetaProgression.will_shards = 250
	MetaProgression.save()

	_test_constants_and_wallet_api()
	await _test_combat_rewards_and_dedup()
	await _test_snapshot_restore_and_reset_isolation()
	await _test_hud_badge_and_pause_freeze()

	MetaProgression.override_path = prev_override
	var abs_save := ProjectSettings.globalize_path(temp_save)
	if FileAccess.file_exists(abs_save):
		DirAccess.remove_absolute(abs_save)
	if FileAccess.file_exists(abs_save + ".bak"):
		DirAccess.remove_absolute(abs_save + ".bak")
	MetaProgression.load_save()
	get_tree().paused = false
	print("ALL PASSED (%d checks)" % checks if failures == 0 else "FAIL (%d/%d)" % [failures, checks])
	get_tree().quit(0 if failures == 0 else 1)


func _test_constants_and_wallet_api() -> void:
	check("RunDirector exposes Mind Dust scale constants",
		RunDirector.DUST_ROOM_CLEAR == 30
		and RunDirector.DUST_ELITE_KILL == 15
		and RunDirector.DUST_BOSS_KILL == 80
		and RunDirector.DUST_DOOR_REWARD == 100)
	check("RunState exposes matching Mind Dust scale constants",
		RunState.DUST_ROOM_CLEAR == 30
		and RunState.DUST_ELITE_KILL == 15
		and RunState.DUST_BOSS_KILL == 80
		and RunState.DUST_DOOR_REWARD == 100)

	RunDirector.reset_run()
	var shards_before := MetaProgression.will_shards
	var events_dir: Array[Array] = []
	var on_dir := func(amount: int, delta: int) -> void:
		events_dir.append([amount, delta])
	RunDirector.mind_dust_changed.connect(on_dir)

	RunDirector.add_mind_dust(0)
	RunDirector.add_mind_dust(-10)
	check("non-positive add_mind_dust is ignored without signal", RunDirector.mind_dust == 0 and events_dir.is_empty())

	RunDirector.add_mind_dust(30)
	RunDirector.add_mind_dust(15)
	check("add_mind_dust accumulates and emits exact (amount, delta)",
		RunDirector.mind_dust == 45 and events_dir == [[30, 30], [45, 15]])

	check("spend_mind_dust rejects insufficient balance without going negative",
		not RunDirector.spend_mind_dust(46) and RunDirector.mind_dust == 45 and events_dir.size() == 2)
	check("spend_mind_dust rejects non-positive amounts",
		not RunDirector.spend_mind_dust(0) and not RunDirector.spend_mind_dust(-5) and RunDirector.mind_dust == 45 and events_dir.size() == 2)
	check("spend_mind_dust deducts when affordable and emits negative delta",
		RunDirector.spend_mind_dust(25) and RunDirector.mind_dust == 20 and events_dir.back() == [20, -25])
	check("spend_mind_dust allows exact balance spend to zero",
		RunDirector.spend_mind_dust(20) and RunDirector.mind_dust == 0 and events_dir.back() == [0, -20])
	check("RunDirector wallet mutations never touch MetaProgression.will_shards",
		MetaProgression.will_shards == shards_before)
	RunDirector.mind_dust_changed.disconnect(on_dir)

	RunState.clear_fixture()
	RunState.start_new_run()
	var events_state: Array[Array] = []
	var on_state := func(amount: int, delta: int) -> void:
		events_state.append([amount, delta])
	RunState.mind_dust_changed.connect(on_state)
	RunState.add_mind_dust(RunState.DUST_ROOM_CLEAR)
	check("RunState add_mind_dust increments and emits signal",
		RunState.mind_dust == 30 and events_state == [[30, 30]])
	check("RunState spend_mind_dust guards underflow",
		not RunState.spend_mind_dust(31) and RunState.mind_dust == 30 and events_state.size() == 1)
	check("RunState spend_mind_dust deducts cleanly",
		RunState.spend_mind_dust(12) and RunState.mind_dust == 18 and events_state.back() == [18, -12])
	RunState.start_new_run()
	check("RunState start_new_run zeroes mind_dust", RunState.mind_dust == 0)
	RunState.mind_dust_changed.disconnect(on_state)


func _test_combat_rewards_and_dedup() -> void:
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(4242)
	var start_dust := MetaProgression.starting_mind_dust()
	RunDirector.order.assign([0, 1, 2, 3])
	RunDirector.floor_index = 0
	RunDirector.room_index = RunDirector.ROOM_COMBAT_1

	var combat_log: Array[Array] = []
	var on_dust := func(amount: int, delta: int) -> void:
		combat_log.append([amount, delta])
	RunDirector.mind_dust_changed.connect(on_dust)

	# 1. Ordinary combat room: regular kill (+0), elite kill (+15), room clear (+30).
	var combat_stage := (load("res://maps/realms/sloth_1.tscn") as PackedScene).instantiate() as RealmStage
	combat_stage.campaign = true
	combat_stage.skip_entry_reward = true
	combat_stage.set_physics_process(false)
	add_child(combat_stage)
	await get_tree().process_frame
	combat_stage.player.set_physics_process(false)
	combat_stage.player.set_process(false)
	RunDirector.current_stage = combat_stage
	combat_stage.enemy_defeated.connect(RunDirector._enemy_defeated)
	combat_stage.stage_cleared.connect(RunDirector._stage_cleared)

	check("ordinary room starts with real enemies", combat_stage.enemies.size() >= 2)
	var regular_enemy: Enemy = combat_stage.enemies[0]
	var elite_enemy: Enemy = combat_stage.enemies[1]
	regular_enemy.is_elite = false
	elite_enemy.apply_elite()

	regular_enemy.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, combat_stage.player, {"true_damage": true})
	check("killing a non-elite enemy grants no Mind Dust", RunDirector.mind_dust == start_dust and combat_log.is_empty())

	elite_enemy.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, combat_stage.player, {"true_damage": true})
	check("killing a shielded elite grants exactly +15 Mind Dust and emits signal",
		RunDirector.mind_dust == start_dust + 15 and combat_log == [[start_dust + 15, 15]])
	# Re-firing enemy_defeated for the same actor must be ignored.
	RunDirector._enemy_defeated(combat_stage, elite_enemy)
	check("duplicate elite defeat event never double-pays", RunDirector.mind_dust == start_dust + 15 and combat_log.size() == 1)

	# Clear every remaining enemy (and wave if any) until the room emits stage_cleared.
	var guard := 0
	while not combat_stage.cleared and guard < 12:
		guard += 1
		for actor in combat_stage.enemies.duplicate():
			if is_instance_valid(actor) and not actor.health.is_dead():
				actor.is_elite = false
				actor.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, combat_stage.player, {"true_damage": true})
		await get_tree().process_frame
		await get_tree().process_frame

	check("clearing an ordinary combat room grants exactly +30 Mind Dust",
		combat_stage.cleared and RunDirector.mind_dust == start_dust + 45 and combat_log == [[start_dust + 15, 15], [start_dust + 45, 30]])
	RunDirector._stage_cleared(combat_stage)
	check("duplicate stage_cleared never double-pays", RunDirector.mind_dust == start_dust + 45 and combat_log.size() == 2)
	combat_stage.queue_free()
	await get_tree().process_frame

	# 2. Rest room never grants Mind Dust.
	RunDirector.room_index = RunDirector.ROOM_REST
	var rest_stage := (load("res://maps/realms/sloth_rest.tscn") as PackedScene).instantiate() as RealmStage
	rest_stage.campaign = true
	add_child(rest_stage)
	await get_tree().process_frame
	RunDirector.current_stage = rest_stage
	rest_stage.cleared = true
	RunDirector._stage_cleared(rest_stage)
	check("rest sanctuary never awards Mind Dust", RunDirector.mind_dust == start_dust + 45 and combat_log.size() == 2)
	rest_stage.queue_free()
	await get_tree().process_frame

	# 3. Boss room: killing the inner demon boss grants +80 once; realm_defeated
	# and post-shard stage_cleared must not double-pay +80 or add +30.
	RunDirector.room_index = RunDirector.ROOM_BOSS
	var boss_stage := (load("res://maps/realms/sloth_boss.tscn") as PackedScene).instantiate() as RealmStage
	boss_stage.campaign = true
	add_child(boss_stage)
	await get_tree().process_frame
	boss_stage.player.set_physics_process(false)
	boss_stage.player.set_process(false)
	RunDirector.current_stage = boss_stage
	boss_stage.enemy_defeated.connect(RunDirector._enemy_defeated)
	boss_stage.realm_defeated.connect(RunDirector._realm_defeated)
	boss_stage.stage_cleared.connect(RunDirector._stage_cleared)

	check("boss room instantiated real boss", is_instance_valid(boss_stage.boss))
	boss_stage.boss.health.apply_damage(999999.0, Hitbox.BodyPart.BODY, boss_stage.player, {"true_damage": true})
	await get_tree().process_frame
	await get_tree().process_frame
	check("killing the realm boss grants exactly +80 Mind Dust once",
		boss_stage.boss_defeated and RunDirector.mind_dust == start_dust + 125 and combat_log == [[start_dust + 15, 15], [start_dust + 45, 30], [start_dust + 125, 80]])
	# Simulate shard pickup triggering boss stage_cleared.
	boss_stage._on_shard_collected(boss_stage.realm)
	check("boss room shard clear does not also award +30 ordinary room dust",
		boss_stage.cleared and RunDirector.mind_dust == start_dust + 125 and combat_log.size() == 3)
	# Direct duplicate boss calls remain idempotent.
	RunDirector._realm_defeated(boss_stage)
	RunDirector._stage_cleared(boss_stage)
	check("replayed boss settlement signals stay idempotent",
		RunDirector.mind_dust == start_dust + 125 and combat_log.size() == 3)
	boss_stage.queue_free()
	await get_tree().process_frame

	# 4. Final duel boss grants +80 once.
	RunDirector.floor_index = 4
	RunDirector.room_index = 0
	var dummy_target := CharacterBody3D.new()
	add_child(dummy_target)
	var fake_boss := (load("res://actors/enemy/enemy.tscn") as PackedScene).instantiate() as Enemy
	add_child(fake_boss)
	fake_boss.setup(dummy_target, [])
	fake_boss.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, dummy_target, {"true_damage": true})
	var fake_encounter := Node.new()
	fake_encounter.set_script(GDScript.new())
	var fake_stage := Node.new()
	var stage_script := GDScript.new()
	stage_script.source_code = "extends Node\nvar encounter\n"
	stage_script.reload()
	fake_stage.set_script(stage_script)
	var enc_script := GDScript.new()
	enc_script.source_code = "extends Node\nvar boss\n"
	enc_script.reload()
	fake_encounter.set_script(enc_script)
	fake_encounter.boss = fake_boss
	fake_stage.encounter = fake_encounter
	add_child(fake_stage)
	add_child(fake_encounter)
	RunDirector.current_stage = fake_stage
	RunDirector.final_duel_defeated(fake_stage, fake_boss)
	RunDirector.final_duel_defeated(fake_stage, fake_boss)
	check("final duel boss defeat grants +80 once and deduplicates",
		RunDirector.mind_dust == start_dust + 205 and combat_log.back() == [start_dust + 205, 80] and combat_log.size() == 4)
	fake_stage.queue_free()
	fake_encounter.queue_free()
	fake_boss.queue_free()
	dummy_target.queue_free()
	RunDirector.mind_dust_changed.disconnect(on_dust)
	await get_tree().process_frame


func _test_snapshot_restore_and_reset_isolation() -> void:
	RunDirector.begin_run(7777)
	var start_dust := MetaProgression.starting_mind_dust()
	var expected_dust := start_dust + 75
	var shards_initial := MetaProgression.will_shards
	RunDirector.order.assign([0, 1, 2, 3])
	RunDirector.prepare_departure()
	RunDirector.add_mind_dust(75)
	var snap := RunDirector.snapshot()
	check("snapshot serializes current mind_dust", int(snap.get("mind_dust", -1)) == expected_dust)

	check("advance_room checkpoints mind_dust into MetaProgression.active_run",
		RunDirector.advance_room() and int(MetaProgression.active_run.get("mind_dust", -1)) == expected_dust)

	# Cold-reload from disk into a fresh MetaProgressionStore + fresh RunDirector instance.
	var cold := MetaProgressionStore.new()
	cold.override_path = MetaProgression.save_path()
	add_child(cold)
	check("cold store reloads mind_dust intact from disk",
		cold.has_active_run() and int(cold.active_run.get("mind_dust", -1)) == expected_dust)

	var restored = load("res://autoload/run_director.gd").new()
	add_child(restored)
	check("restore_snapshot restores mind_dust across rooms",
		restored.restore_snapshot(cold.active_run) and restored.mind_dust == expected_dust)

	# Legacy snapshot without mind_dust key defaults cleanly to 0.
	var legacy_snap: Dictionary = cold.active_run.duplicate(true)
	legacy_snap.erase("mind_dust")
	check("legacy snapshot without mind_dust restores cleanly to 0",
		restored.restore_snapshot(legacy_snap) and restored.mind_dust == 0)

	# Negative mind_dust snapshot is rejected by both schema validator and restore_snapshot.
	var bad_snap: Dictionary = cold.active_run.duplicate(true)
	bad_snap["mind_dust"] = -15
	check("negative mind_dust snapshot is rejected by MetaProgressionStore and RunDirector",
		not MetaProgression.save_active_run(bad_snap) and not restored.restore_snapshot(bad_snap))

	# Verify resume_run restores mind_dust through the full path.
	var dummy := Node.new()
	dummy.name = "DustResumeDummy"
	get_tree().root.add_child(dummy)
	get_tree().current_scene = dummy
	var fake_packed := PackedScene.new()
	var fake_root := Node.new()
	fake_root.name = "DustFakeStage"
	fake_packed.pack(fake_root)
	fake_root.free()
	MetaProgression.active_run = cold.active_run.duplicate(true)
	check("resume_run preserves mind_dust from active_run snapshot",
		restored.resume_run(fake_packed) and restored.mind_dust == expected_dust)
	if is_instance_valid(restored.current_stage):
		restored.current_stage.queue_free()
	restored.queue_free()
	cold.queue_free()
	await get_tree().process_frame

	# Death zeroes mind_dust and never bleeds into will_shards.
	RunDirector.begin_run(8888)
	RunDirector.add_mind_dust(110)
	var shards_before_death := MetaProgression.will_shards
	RunDirector.record_death(&"combat")
	check("death forces mind_dust to zero", RunDirector.mind_dust == 0)
	check("death settlement keeps MetaProgression.will_shards isolated from mind_dust",
		MetaProgression.will_shards == shards_before_death)

	# Returning to StasisHub forces mind_dust to zero.
	RunDirector.begin_run(8889)
	RunDirector.add_mind_dust(65)
	MetaProgression.clear_active_run()
	RunDirector.enter_hub("test_return")
	check("returning to StasisHub zeroes mind_dust", RunDirector.mind_dust == 0)
	check("returning to StasisHub leaves will_shards untouched",
		MetaProgression.will_shards == shards_before_death)
	if get_tree().current_scene is StasisHub:
		var hub := get_tree().current_scene
		get_tree().current_scene = self
		hub.queue_free()
	await get_tree().process_frame

	# Abandoning an active run zeroes mind_dust without polluting will_shards.
	RunDirector.begin_run(8890)
	RunDirector.prepare_departure()
	RunDirector.add_mind_dust(90)
	RunDirector.advance_room()
	var shards_before_abandon := MetaProgression.will_shards
	check("abandon_active_run clears mind_dust and preserves will_shards isolation",
		RunDirector.abandon_active_run() and RunDirector.mind_dust == 0 and MetaProgression.will_shards == shards_before_abandon)

	# Reconciliation / finish_campaign zeroes mind_dust without polluting will_shards.
	RunDirector.begin_run(8891)
	RunDirector.add_mind_dust(140)
	var shards_before_finish := MetaProgression.will_shards
	RunDirector.finish_campaign()
	check("finish_campaign zeroes mind_dust and isolates will_shards",
		RunDirector.mind_dust == 0 and MetaProgression.will_shards == shards_before_finish)

	# Explicit reset_run() zeroes mind_dust.
	RunDirector.begin_run(8892)
	RunDirector.add_mind_dust(55)
	RunDirector.reset_run()
	check("explicit reset_run zeroes mind_dust and keeps will_shards intact",
		RunDirector.mind_dust == 0 and MetaProgression.will_shards == shards_initial)


func _test_hud_badge_and_pause_freeze() -> void:
	# Test RealmHUD MindDustBadge.
	RunDirector.begin_run(9901)
	var start_dust := MetaProgression.starting_mind_dust()
	var stage := (load("res://maps/realms/sloth_1.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	add_child(stage)
	await get_tree().process_frame
	stage.player.set_physics_process(false)
	stage.player.set_process(false)
	var realm_badge: MindDustBadge = stage.hud.mind_dust_badge
	check("RealmHUD mounts MindDustBadge in top-right chrome",
		is_instance_valid(realm_badge) and realm_badge.displayed_amount() == start_dust)

	RunDirector.add_mind_dust(RunDirector.DUST_ROOM_CLEAR)
	check("RealmHUD badge updates amount and spawns +30 popup",
		realm_badge.displayed_amount() == start_dust + 30
		and realm_badge.active_popup_count() == 1
		and realm_badge.last_popup_text() == "+30")

	RunDirector.add_mind_dust(RunDirector.DUST_ELITE_KILL)
	check("RealmHUD badge stacks rapid +15 popup on a separate lane",
		realm_badge.displayed_amount() == start_dust + 45
		and realm_badge.active_popup_count() == 2
		and realm_badge.last_popup_text() == "+15")

	# Pause freeze check: advancing frames while paused must not advance popup elapsed time.
	var elapsed_before := float(realm_badge._popups[0]["elapsed"])
	get_tree().paused = true
	for _i in 6:
		await get_tree().process_frame
	var elapsed_while_paused := float(realm_badge._popups[0]["elapsed"])
	check("MindDustBadge floating popup freezes while paused",
		is_equal_approx(elapsed_while_paused, elapsed_before) and realm_badge.active_popup_count() == 2)
	get_tree().paused = false

	# Unpaused fade-out completes cleanly.
	realm_badge.step_animation(MindDustBadge.POPUP_DURATION + 0.1)
	check("MindDustBadge floating popups fade out and clear cleanly",
		realm_badge.active_popup_count() == 0 and realm_badge.displayed_amount() == start_dust + 45)

	# Reset zeroes badge without spawning a misleading popup.
	RunDirector.reset_run()
	check("reset syncs RealmHUD badge to 0 without spawning false delta popup",
		realm_badge.displayed_amount() == 0 and realm_badge.active_popup_count() == 0)
	stage.queue_free()
	await get_tree().process_frame

	# Test ui/hud.tscn MindDustBadge wiring.
	RunState.start_fixture(RunFixture.by_id("FX-001"))
	var zone_scene := (load("res://maps/zone_1.tscn") as PackedScene).instantiate()
	add_child(zone_scene)
	await get_tree().process_frame
	var hud := zone_scene.get_node("HUD") as CanvasLayer
	var hud_badge := hud.get_node("MindDustBadge") as MindDustBadge
	check("ui/hud.tscn mounts MindDustBadge below top-right Minimap",
		is_instance_valid(hud_badge) and hud_badge.displayed_amount() == 0)
	RunState.add_mind_dust(30)
	check("ui/hud.tscn badge responds to RunState.mind_dust_changed with +30 popup",
		hud_badge.displayed_amount() == 30
		and hud_badge.active_popup_count() == 1
		and hud_badge.last_popup_text() == "+30")
	hud_badge.step_animation(MindDustBadge.POPUP_DURATION + 0.1)
	check("ui/hud.tscn badge popup fades out cleanly", hud_badge.active_popup_count() == 0)
	RunState.clear_fixture()
	RunState.start_new_run()
	zone_scene.queue_free()
	await get_tree().process_frame
