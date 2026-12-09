extends Node
## Comprehensive headless test suite for M5-3 Extreme Measures (h7 ranks 0-4):
## - Exact EdictCatalog h7 1-4 tier alignment
## - Four Realm Bosses (Sloth/Fear/Wrath/Sorrow) gating, rank-0 parity, early P2, and new combos
## - RealmStage & ThresholdCorridor extreme_measures_rank propagation
## - Pride (FlawlessDoppelganger) Phase 3 "Shattered Crown" state machine,
##   breakable/parryable CrownPrismShards, Four-Sin Echoes, and Reconciliation + Bounty settlement.

const SLOTH_BOSS_SCENE := preload("res://maps/realms/sloth_boss.tscn")
const FEAR_BOSS_SCENE := preload("res://actors/boss/fear_oculus/fear_oculus.tscn")
const WRATH_BOSS_SCENE := preload("res://actors/boss/wrath_spire/wrath_spire.tscn")
const SORROW_BOSS_SCENE := preload("res://actors/boss/sorrow_monolith/sorrow_monolith.tscn")
const FLAWLESS_SCENE := preload("res://actors/boss/flawless_doppelganger/flawless_doppelganger.tscn")
const THRESHOLD_SCENE := preload("res://levels/climax/threshold_corridor.tscn")
const PLAYER_SCENE := preload("res://actors/player/player.tscn")

var _failures: Array[String] = []
var _checks := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _frames(2)
	var prev_meta := MetaProgression._payload()
	MetaProgression.reset_profile()
	RunDirector.reset_run()

	_test_h7_catalog_alignment()
	await _test_sloth_extreme_and_stage_wiring()
	await _test_fear_wrath_sorrow_gating_and_combos()
	await _test_pride_rank0_and_rank3_no_p3()
	await _test_pride_p3_state_machine_shards_parry_and_echoes()
	await _test_r1_review_regressions()
	await _test_climax_end_to_end_p3_reconciliation_and_bounty()

	RunDirector.reset_run()
	MetaProgression._restore(prev_meta)
	await _frames(2)

	if _failures.is_empty():
		print("M5_EXTREME_MEASURES_TEST PASS (%d checks)" % _checks)
		get_tree().quit(0)
	else:
		for f in _failures:
			push_error("FAIL: " + f)
		print("M5_EXTREME_MEASURES_TEST FAIL (%d/%d failed)" % [_failures.size(), _checks])
		get_tree().quit(1)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("CHECK FAILED: " + msg)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _physics_frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _make_dummy_arena() -> Node3D:
	var root := Node3D.new()
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = CollisionLayers.WORLD
	floor_body.collision_mask = CollisionLayers.NONE
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	shape.shape = box
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(shape)
	root.add_child(floor_body)
	add_child(root)
	return root


func _test_h7_catalog_alignment() -> void:
	_check(EdictCatalog.extreme_min_rank("sloth") == 1, "h7 min rank sloth == 1")
	_check(EdictCatalog.extreme_min_rank("fear") == 2, "h7 min rank fear == 2")
	_check(EdictCatalog.extreme_min_rank("wrath") == 3, "h7 min rank wrath == 3")
	_check(EdictCatalog.extreme_min_rank("sorrow") == 4, "h7 min rank sorrow == 4")
	_check(EdictCatalog.extreme_min_rank("pride") == 4, "h7 min rank pride == 4")

	# Rank 0 activates nothing
	for slot in EdictCatalog.BOSS_SLOTS:
		_check(not EdictCatalog.is_boss_extreme_active(slot, 0), "rank 0 disables " + slot)

	# Rank 1: sloth only
	_check(EdictCatalog.is_boss_extreme_active("sloth", 1), "rank 1 activates sloth")
	_check(not EdictCatalog.is_boss_extreme_active("fear", 1), "rank 1 keeps fear off")
	_check(not EdictCatalog.is_boss_extreme_active("wrath", 1), "rank 1 keeps wrath off")
	_check(not EdictCatalog.is_boss_extreme_active("sorrow", 1), "rank 1 keeps sorrow off")
	_check(not EdictCatalog.is_boss_extreme_active("pride", 1), "rank 1 keeps pride off")

	# Rank 2: sloth + fear
	_check(EdictCatalog.is_boss_extreme_active("sloth", 2), "rank 2 activates sloth")
	_check(EdictCatalog.is_boss_extreme_active("fear", 2), "rank 2 activates fear")
	_check(not EdictCatalog.is_boss_extreme_active("wrath", 2), "rank 2 keeps wrath off")

	# Rank 3: sloth + fear + wrath
	_check(EdictCatalog.is_boss_extreme_active("wrath", 3), "rank 3 activates wrath")
	_check(not EdictCatalog.is_boss_extreme_active("sorrow", 3), "rank 3 keeps sorrow off")
	_check(not EdictCatalog.is_boss_extreme_active("pride", 3), "rank 3 keeps pride off")

	# Rank 4: all 4 realm bosses + pride P3
	for slot in EdictCatalog.BOSS_SLOTS:
		_check(EdictCatalog.is_boss_extreme_active(slot, 4), "rank 4 activates " + slot)
	for realm_id in 4:
		_check(EdictCatalog.is_realm_extreme_active(realm_id, 4), "rank 4 activates realm %d" % realm_id)

	# Panel labels match active implementation (no stale placeholder suffix)
	for r in range(1, 5):
		var desc := EdictCatalog.rank_description("h7", r)
		_check(not desc.contains("预留"), "h7 rank %d label has no stale placeholder text" % r)


func _test_sloth_extreme_and_stage_wiring() -> void:
	# Rank 0 baseline stage check
	var stage0 := SLOTH_BOSS_SCENE.instantiate() as RealmStage
	stage0.campaign = false
	stage0.boss_room = true
	stage0.room_index = RunDirector.ROOM_BOSS
	stage0.run_seed = 5301
	stage0.extreme_measures_rank = 0
	add_child(stage0)
	await _frames(4)
	var boss0 := stage0.boss as SlothColossus
	_check(boss0 != null, "sloth stage0 spawned boss")
	_check(not boss0.extreme_measures_active, "sloth rank 0 keeps extreme inactive")
	_check(is_equal_approx(boss0.phase2_threshold(), 0.50), "sloth rank 0 phase2 threshold == 0.50")
	# 30% damage must NOT trigger P2 at rank 0
	boss0.health.apply_damage(boss0.health.max_health * 0.30, Hitbox.BodyPart.BODY, stage0.player)
	_check(boss0.boss_phase == 1, "sloth rank 0 stays in P1 at 70% HP")
	stage0.queue_free()
	await _frames(3)

	# Rank 1 stage check via edict_snapshot
	var snap1 := EdictCatalog.active_snapshot({"h7": 1}, true)
	var stage1 := SLOTH_BOSS_SCENE.instantiate() as RealmStage
	stage1.campaign = false
	stage1.boss_room = true
	stage1.room_index = RunDirector.ROOM_BOSS
	stage1.run_seed = 5302
	stage1.edict_snapshot = snap1
	add_child(stage1)
	await _frames(4)
	var boss1 := stage1.boss as SlothColossus
	_check(boss1 != null and boss1.extreme_measures_active, "sloth stage1 propagates rank 1 extreme active")
	_check(is_equal_approx(boss1.phase2_threshold(), 0.75), "sloth extreme phase2 threshold == 0.75")
	boss1.health.apply_damage(boss1.health.max_health * 0.30, Hitbox.BodyPart.BODY, stage1.player)
	_check(boss1.boss_phase == 2, "sloth extreme enters early P2 at 70% HP")
	_check(is_equal_approx(boss1.boss_phase_tempo_scale, SlothColossus.EXTREME_PHASE2_TEMPO), "sloth extreme P2 tempo == 1.32")
	# Trigger slam attack (kind 0) and verify triple-wave extreme combo triggers
	if is_instance_valid(boss1.active_attack):
		boss1.active_attack.cancel()
		boss1.active_attack = null
	boss1.start_attack(0)
	if is_instance_valid(boss1.active_attack):
		boss1.active_attack._release()
	_check(boss1.extreme_combos_triggered >= 1, "sloth extreme slam triggers triple-wave combo")
	_check(boss1.visual.find_child("ExtremeCrownAura", true, false) != null, "sloth extreme mounts ExtremeCrownAura")
	stage1.queue_free()
	await _frames(3)


func _test_fear_wrath_sorrow_gating_and_combos() -> void:
	var arena := _make_dummy_arena()
	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector3(0.0, 0.2, 10.0)
	arena.add_child(player)
	await _frames(2)

	# --- Fear Oculus: inactive at rank 1, active at rank 2 ---
	var fear := FEAR_BOSS_SCENE.instantiate() as FearOculus
	fear.position = Vector3(0.0, 0.0, -8.0)
	arena.add_child(fear)
	fear.setup(player, [])
	fear.apply_extreme_measures(1)
	_check(not fear.extreme_measures_active, "fear inactive at rank 1")
	fear.apply_extreme_measures(2)
	_check(fear.extreme_measures_active, "fear active at rank 2")
	_check(is_equal_approx(fear.phase2_threshold(), 0.75), "fear extreme P2 threshold == 0.75")
	fear.health.apply_damage(fear.health.max_health * 0.30, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	_check(fear.boss_phase == 2, "fear extreme enters early P2 at 70% HP")
	fear._fire_extreme_sniper_fan(Vector3.BACK)
	_check(fear.extreme_salvos >= 1, "fear extreme sniper fan increments extreme_salvos")
	_check(fear.visual.get_node_or_null("ExtremeCrownAura") != null, "fear extreme mounts ExtremeCrownAura")
	fear.queue_free()

	# --- Wrath Spire: inactive at rank 2, active at rank 3 ---
	var wrath := WRATH_BOSS_SCENE.instantiate() as WrathSpire
	wrath.position = Vector3(0.0, 0.0, -8.0)
	arena.add_child(wrath)
	wrath.setup(player, [])
	wrath.apply_extreme_measures(2)
	_check(not wrath.extreme_measures_active, "wrath inactive at rank 2")
	wrath.apply_extreme_measures(3)
	_check(wrath.extreme_measures_active, "wrath active at rank 3")
	wrath.health.apply_damage(wrath.health.max_health * 0.30, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	_check(wrath.boss_phase == 2, "wrath extreme enters early P2 at 70% HP")
	wrath.locked_direction = Vector3.BACK
	wrath._release_extreme_fissure_aftershock()
	_check(wrath.extreme_combos_triggered >= 1, "wrath extreme fissure aftershock increments extreme_combos_triggered")
	_check(wrath.visual.get_node_or_null("ExtremeCrownAura") != null, "wrath extreme mounts ExtremeCrownAura")
	wrath.queue_free()

	# --- Sorrow Monolith: inactive at rank 3, active at rank 4 ---
	var sorrow := SORROW_BOSS_SCENE.instantiate() as SorrowMonolith
	sorrow.position = Vector3(0.0, 0.0, -8.0)
	arena.add_child(sorrow)
	sorrow.setup(player, [])
	sorrow.apply_extreme_measures(3)
	_check(not sorrow.extreme_measures_active, "sorrow inactive at rank 3")
	sorrow.apply_extreme_measures(4)
	_check(sorrow.extreme_measures_active, "sorrow active at rank 4")
	sorrow.health.apply_damage(sorrow.health.max_health * 0.30, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	_check(sorrow.boss_phase == 2, "sorrow extreme enters early P2 at 70% HP")
	sorrow._release_extreme_weeping_ring()
	_check(sorrow.extreme_combos_triggered >= 1, "sorrow extreme weeping ring increments extreme_combos_triggered")
	_check((sorrow.visual as SorrowMonolithVisual).whale.get_node_or_null("ExtremeCrownAura") != null, "sorrow extreme mounts ExtremeCrownAura")
	sorrow.queue_free()

	arena.queue_free()
	await _frames(3)


func _test_pride_rank0_and_rank3_no_p3() -> void:
	for rank in [0, 3]:
		var arena := _make_dummy_arena()
		var player := PLAYER_SCENE.instantiate() as Player
		player.position = Vector3(0.0, 0.2, 8.0)
		arena.add_child(player)
		var boss := FLAWLESS_SCENE.instantiate() as FlawlessDoppelganger
		boss.position = Vector3(0.0, 0.0, -4.0)
		arena.add_child(boss)
		await _frames(2)
		boss.setup(player, [])
		boss.apply_extreme_measures(rank)
		boss.set_combat_active(true)
		var defeated_hits := [0]
		boss.defeated.connect(func() -> void: defeated_hits[0] += 1)
		_check(not boss.is_extreme_p3_enabled(), "pride rank %d disables P3" % rank)
		boss.health.apply_damage(boss.health.max_health * 2.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
		_check(boss.crown_stage == FlawlessDoppelganger.CrownStage.STANDARD, "pride rank %d stays STANDARD on lethal" % rank)
		_check(boss.health.is_dead() and defeated_hits[0] == 1, "pride rank %d dies immediately on lethal" % rank)
		arena.queue_free()
		await _frames(2)


func _test_pride_p3_state_machine_shards_parry_and_echoes() -> void:
	var arena := _make_dummy_arena()
	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector3(0.0, 0.2, 8.0)
	arena.add_child(player)
	var boss := FLAWLESS_SCENE.instantiate() as FlawlessDoppelganger
	boss.position = Vector3(0.0, 0.0, -4.0)
	arena.add_child(boss)
	await _frames(2)
	boss.setup(player, [])
	boss.apply_extreme_measures(4)
	boss.set_combat_active(true)

	var counts := {"awakened": 0, "started": 0, "collapsed": 0, "defeated": 0}
	boss.shattered_crown_awakened.connect(func() -> void: counts["awakened"] += 1)
	boss.shattered_crown_started.connect(func() -> void: counts["started"] += 1)
	boss.crown_collapsed.connect(func() -> void: counts["collapsed"] += 1)
	boss.defeated.connect(func() -> void: counts["defeated"] += 1)

	# Lethal hit 1 triggers P3 awakening instead of dying
	boss.health.apply_damage(boss.health.max_health * 2.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	_check(boss.crown_stage == FlawlessDoppelganger.CrownStage.P3_AWAKENING, "pride rank 4 enters P3_AWAKENING on first lethal")
	_check(counts["awakened"] == 1 and counts["defeated"] == 0, "awakened emitted once, defeated not emitted")
	_check(not boss.health.is_dead() and is_equal_approx(boss.health.health, boss.p3_max_health()), "P3 HP refilled to p3_max_health")

	# Damage during P3_AWAKENING is cancelled
	var hp_during_wake := boss.health.health
	boss.health.apply_damage(500.0, Hitbox.BodyPart.BODY, player)
	_check(is_equal_approx(boss.health.health, hp_during_wake), "damage cancelled during P3_AWAKENING")

	# Finish awakening deterministically
	boss._tick_p3_awakening(FlawlessDoppelganger.P3_AWAKENING_DURATION + 0.1)
	_check(boss.crown_stage == FlawlessDoppelganger.CrownStage.P3_SHATTERED_CROWN, "enters P3_SHATTERED_CROWN after awakening")
	_check(counts["started"] == 1, "shattered_crown_started emitted")
	_check(boss.active_crown_shards() == 3, "3 orbiting CrownPrismShards spawned")
	_check(is_equal_approx(boss.p3_damage_reduction(), 0.60), "3 shards grant 60% refraction aegis DR")
	_check(is_equal_approx(boss.visual.shattered_level, 1.0), "visual shattered_level == 1.0")

	# Normal shot is mitigated by shard DR (60% DR -> 40% dealt)
	boss.phase = FlawlessDoppelganger.Phase.WAIT
	var dealt_aegis := boss.health.apply_damage(100.0, Hitbox.BodyPart.BODY, player, {"tag": &"gun"})
	_check(is_equal_approx(dealt_aegis, 40.0), "refraction aegis mitigates normal shot to 40 pct (got %.2f)" % dealt_aegis)

	# Parried verdict bolt bypasses aegis, deals 1.5x, and shatters 1 shard
	var dealt_parry := boss.health.apply_damage(100.0, Hitbox.BodyPart.BODY, player, {"parried_verdict": true, "tag": &"parried_projectile"})
	_check(dealt_parry >= 149.0, "parried verdict bypasses DR and boosts damage (got %.2f)" % dealt_parry)
	_check(boss.parried_verdicts == 1 and boss.active_crown_shards() == 2, "parried verdict shatters 1 shard (remaining=%d)" % boss.active_crown_shards())

	# Break remaining 2 shards directly via their Health -> triggers Crown Collapse + EXPOSED
	for shard in boss.crown_shards:
		if is_instance_valid(shard) and not shard.broken:
			shard.health.apply_damage(CrownPrismShard.SHARD_HEALTH * 2.0, Hitbox.BodyPart.BODY, player)
	_check(boss.active_crown_shards() == 0, "all 3 shards broken")
	_check(is_equal_approx(boss.p3_damage_reduction(), 0.0), "0 shards -> 0% DR")
	_check(counts["collapsed"] == 1 and boss.crown_collapses == 1, "Crown Collapse triggered once")
	_check(boss.phase == FlawlessDoppelganger.Phase.EXPOSED, "Crown Collapse exposes Pride")

	# Verify Four-Sin Echo rotation (0, 1, 2, 3)
	var seen_echoes: Array[int] = []
	for _k in 4:
		seen_echoes.append(boss.trigger_next_echo())
	_check(seen_echoes == [0, 1, 2, 3], "Four-Sin Echoes rotate deterministically [0,1,2,3]")
	_check(boss.echoes_cast == 4, "echoes_cast == 4")

	# Verify FlawlessBullet reflect() tags parried_verdict
	var verdict_bullet := FlawlessBullet.new()
	verdict_bullet.is_verdict_bolt = true
	arena.add_child(verdict_bullet)
	verdict_bullet.reflect(player, Vector3.ZERO)
	_check(bool(verdict_bullet.boon_context.get("parried_verdict", false)), "reflected verdict bullet marks parried_verdict")
	verdict_bullet.queue_free()

	# Second lethal blow kills Pride cleanly
	boss.health.apply_damage(boss.health.max_health * 2.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	_check(boss.health.is_dead() and counts["defeated"] == 1, "P3 lethal blow kills Pride and emits defeated")
	_check(boss.active_crown_shards() == 0, "all shards cleaned on death")

	arena.queue_free()
	await _frames(3)


func _test_r1_review_regressions() -> void:
	var arena := _make_dummy_arena()
	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector3(0.0, 0.2, 8.0)
	arena.add_child(player)
	var boss := FLAWLESS_SCENE.instantiate() as FlawlessDoppelganger
	boss.position = Vector3(0.0, 0.0, -4.0)
	arena.add_child(boss)
	await _frames(2)
	boss.setup(player, [])
	boss.apply_extreme_measures(0)
	boss.set_combat_active(true)

	# R1 P0: Rank-0 gun hit must not put any top_level mesh inside Model or error during HitReaction
	_check(boss.visual.find_child("PrideEchoBeam", true, false) == null, "R1-P0: echo beam is not inside Model subtree")
	boss.health.apply_damage(50.0, Hitbox.BodyPart.BODY, player, {"tag": &"gun"})
	await _frames(4)
	_check(not boss.health.is_dead(), "R1-P0: rank-0 Pride survives normal gun hit cleanly with HitReaction")

	# R1 P1#4: Lethal gun hit entering P3_AWAKENING must NOT queue _mirror_evade
	boss.apply_extreme_measures(4)
	boss._evade_cooldown = 0.0
	boss._evade_left = 0.0
	boss.phase = FlawlessDoppelganger.Phase.WAIT
	boss.health.apply_damage(boss.health.max_health * 2.0, Hitbox.BodyPart.BODY, player, {"tag": &"gun"})
	_check(boss.crown_stage == FlawlessDoppelganger.CrownStage.P3_AWAKENING, "R1-P1#4: lethal gun hit triggers P3_AWAKENING")
	_check(is_equal_approx(boss._evade_left, 0.0), "R1-P1#4: P3_AWAKENING does not queue mirror evade")

	boss._tick_p3_awakening(FlawlessDoppelganger.P3_AWAKENING_DURATION + 0.1)
	_check(boss.active_crown_shards() == 3, "R1 setup: 3 shards live in P3")

	# R1 P1#2a: Parried verdict bolt hitting Pride while in Phase.GUARD pierces guard & shatters 1 shard
	boss.phase = FlawlessDoppelganger.Phase.GUARD
	var dealt_guard_parry := boss.health.apply_damage(60.0, Hitbox.BodyPart.BODY, player, {"parried_verdict": true, "tag": &"parried_projectile"})
	_check(dealt_guard_parry >= 89.0, "R1-P1#2a: parried verdict pierces GUARD (got %.2f)" % dealt_guard_parry)
	_check(boss.active_crown_shards() == 2, "R1-P1#2a: parried verdict during GUARD shatters 1 shard")

	# R1 P1#2b: Parried verdict bolt hitting a full-HP CrownPrismShard directly shatters it immediately
	var target_shard: CrownPrismShard = null
	for s in boss.crown_shards:
		if is_instance_valid(s) and not s.broken:
			target_shard = s
			break
	_check(target_shard != null, "R1-P1#2b: found live shard for direct parry impact")
	if target_shard != null:
		target_shard.health.apply_damage(55.0, Hitbox.BodyPart.BODY, player, {"parried_verdict": true, "tag": &"parried_projectile"})
		_check(target_shard.broken and boss.active_crown_shards() == 1, "R1-P1#2b: direct parried verdict shatters full-HP shard")

	# R1 P1#3: Fear Echo beam ignores Pride's own aligned CrownPrismShard and still damages player
	var aligned_shard: CrownPrismShard = null
	for s in boss.crown_shards:
		if is_instance_valid(s) and not s.broken:
			aligned_shard = s
			break
	if aligned_shard != null:
		var mid := (boss._muzzle() + (player.global_position + Vector3.UP * 1.05)) * 0.5
		aligned_shard.global_position = mid
		await _physics_frames(2)
		player.health.shield_points = 0.0
		var hp_before := player.health.health
		boss._echo_cursor = FlawlessDoppelganger.EchoKind.FEAR_PRISM_BEAM
		boss.trigger_next_echo()
		_check(player.health.health < hp_before, "R1-P1#3: Fear Echo beam bypasses aligned own shard and hits player")

	arena.queue_free()
	await _frames(3)


func _test_climax_end_to_end_p3_reconciliation_and_bounty() -> void:
	# Set up reconciled profile with Heat 10 (h7=4 -> Heat 10, eligible for Tier 1 pride bounty)
	MetaProgression.reset_profile()
	for r in 4:
		MetaProgression.record_archive(r, true, false)
	MetaProgression.record_archive(-1, false, true)
	MetaProgression.set_edict_rank("h7", 4, false)
	var prev_rand := RunDirector.randomize_realm_order
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(5309, false)
	RunDirector.randomize_realm_order = prev_rand
	_check(RunDirector.extreme_measures_rank() == 4, "RunDirector exposes EM rank 4")
	_check(RunDirector.run_bounty_tier == 1, "RunDirector bounty tier == 1 at Heat 10")

	var corridor := THRESHOLD_SCENE.instantiate()
	corridor.set("edict_snapshot", RunDirector.current_edict_snapshot())
	corridor.set("extreme_measures_rank", RunDirector.extreme_measures_rank())
	add_child(corridor)
	RunDirector.floor_index = 4
	RunDirector.current_stage = corridor
	await _frames(4)

	corridor._start_duel()
	await _frames(3)
	var duel := corridor.encounter as DoppelgangerSpawn
	_check(duel != null and duel.extreme_measures_rank == 4, "DoppelgangerSpawn receives extreme_measures_rank == 4")
	var boss := duel.boss as FlawlessDoppelganger
	_check(boss != null and boss.is_extreme_p3_enabled(), "Climax Pride boss enables P3 at rank 4")

	# Fast-forward spawn intro to COMBAT
	duel.crown.reparent(boss.visual.crown_anchor, true)
	duel.crown.position = Vector3.ZERO
	if is_instance_valid(duel.carrier):
		duel.carrier.queue_free()
		duel.carrier = null
	boss.visual.show()
	boss.visual.set_print_progress(1.0)
	boss.set_combat_active(true)
	duel.phase = DoppelgangerSpawn.Phase.COMBAT
	duel._unlock_player()

	# Lethal hit 1 -> P3 awakening, NO premature ending or bounty claim
	boss.health.apply_damage(boss.health.max_health * 2.0, Hitbox.BodyPart.BODY, corridor.player, {"true_damage": true})
	_check(boss.crown_stage == FlawlessDoppelganger.CrownStage.P3_AWAKENING, "climax Pride enters P3 awakening")
	_check(duel._p3_triggered, "DoppelgangerSpawn tracks _p3_triggered")
	_check(corridor.ending_sequence == null, "ReconciliationSequence does not start before P3 defeated")
	_check(not MetaProgression.bounty_slot_claimed(RunDirector.run_weapon_id, 1, "pride"), "pride bounty not claimed before P3 clear")

	# Finish awakening -> defeat P3
	boss._tick_p3_awakening(FlawlessDoppelganger.P3_AWAKENING_DURATION + 0.1)
	_check(boss.crown_stage == FlawlessDoppelganger.CrownStage.P3_SHATTERED_CROWN, "climax Pride active in P3_SHATTERED_CROWN")
	boss.health.apply_damage(boss.health.max_health * 2.0, Hitbox.BodyPart.BODY, corridor.player, {"true_damage": true})
	_check(duel.phase == DoppelgangerSpawn.Phase.ANNIHILATE, "DoppelgangerSpawn transitions to ANNIHILATE after P3 defeat")

	# Advance ANNIHILATE to completion
	duel.phase_elapsed = 2.3
	duel._physics_process(0.05)
	_check(duel.phase == DoppelgangerSpawn.Phase.COMPLETE, "DoppelgangerSpawn reaches COMPLETE")
	_check(duel.label.text == "王冠碎了……但我还在。", "P3 annihilation uses shattered crown reconciliation line")
	_check(corridor.ending_sequence != null, "ReconciliationSequence spawns after P3 defeat")
	_check(MetaProgression.bounty_slot_claimed(RunDirector.run_weapon_id, 1, "pride"), "M5-1 pride first-clear bounty claimed on P3 clear")
	_check(MetaProgression.reconciled, "MetaProgression remains reconciled")

	RunDirector.current_stage = null
	corridor.queue_free()
	await _frames(3)
