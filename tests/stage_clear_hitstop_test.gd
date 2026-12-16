extends Node
## Comprehensive headless regression test for 3-tier stage-clear hitstop
## (FREEZE_HOLD -> SLOWMO_RELEASE -> IDLE), synchronized FOV punch / crystal
## feedback / ceremony audio, and ironclad Engine.time_scale restoration exits.
##
## Run:  godot --headless --path . res://tests/stage_clear_hitstop_test.tscn

const SLOTH_STAGE := preload("res://maps/realms/sloth_1.tscn")
const SLOTH_BOSS := preload("res://maps/realms/sloth_boss.tscn")

var _ok := 0
var _fail := 0
var _combat_min_fov := 999.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	await _test_normal_combat_clear()
	await _test_miniboss_clear()
	await _test_boss_clear_active_and_fallbacks()
	await _test_safety_exits()

	HitStop.allow_headless = false
	HitStop.restore()
	PauseMenu.allow_headless = false
	RunState.fixture = null
	get_tree().paused = false
	print("")
	if _fail == 0:
		print("STAGE CLEAR HITSTOP TEST: ALL PASSED (%d checks, 0 failed)" % _ok)
	else:
		print("STAGE CLEAR HITSTOP TEST: FAILED (%d checks, %d failed)" % [_ok, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_ok += 1
		print("  [ok] ", label)
	else:
		_fail += 1
		print("  [FAIL] ", label)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _ui_frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _make_combat_stage(miniboss := false) -> RealmStage:
	var stage := SLOTH_STAGE.instantiate() as RealmStage
	stage.campaign = false
	stage.skip_entry_reward = true
	stage.is_miniboss = miniboss
	add_child(stage)
	await _frames(3)
	stage.player.set_physics_process(false)
	stage.player.global_position = Vector3(0.0, 0.1, 6.0)
	stage.player.rotation = Vector3.ZERO
	stage.player._pitch = 0.0
	stage.player._apply_look()
	await _ui_frames(2)
	return stage


func _make_boss_stage() -> RealmStage:
	var stage := SLOTH_BOSS.instantiate() as RealmStage
	stage.campaign = true
	stage.difficulty_multiplier = 1.0
	stage.configure_run(1, [1], [], 80, [])
	add_child(stage)
	stage.player.set_physics_process(false)
	if is_instance_valid(stage.boss):
		stage.boss.set_physics_process(false)
	await _frames(4)
	await _ui_frames(2)
	return stage


func _kill_all_enemies(stage: RealmStage) -> void:
	while stage.has_pending_waves():
		for actor in stage.enemies:
			if is_instance_valid(actor):
				actor.queue_free()
		stage.enemies.clear()
		stage._spawn_wave(stage._waves_spawned)
	var last_actor: Enemy = null
	for actor in stage.enemies:
		if is_instance_valid(actor):
			last_actor = actor
	for actor in stage.enemies:
		if is_instance_valid(actor) and actor != last_actor:
			actor.queue_free()
	stage.enemies.clear()
	if is_instance_valid(last_actor):
		stage.enemies.append(last_actor)
		last_actor.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, stage.player)
	else:
		stage._check_clear()


func _test_normal_combat_clear() -> void:
	print("== 1) Normal combat clear: escalation, 2-phase ramp, rejection, FOV punch, audio & deferred orb")
	HitStop.restore()
	HitStop.allow_headless = true
	RunState.fixture = null
	var stage := await _make_combat_stage(false)
	var base_fov := stage.player._camera.fov

	var normal_started := HitStop.request(get_tree(), 0.05, 0.04)
	_check(normal_started and HitStop.is_active() and HitStop.active_priority() == 0,
		"in-flight 50ms kill hitstop activates at priority 0")

	_kill_all_enemies(stage)
	await get_tree().process_frame

	_check(HitStop.is_active() and HitStop.phase() == HitStop.Phase.FREEZE_HOLD,
		"combat clear escalates into FREEZE_HOLD")
	_check(HitStop.active_priority() == 1, "combat clear holds priority 1")
	_check(is_equal_approx(Engine.time_scale, RealmStage.CLEAR_HITSTOP_SCALE),
		"combat clear sets hold time_scale to %.3f (got %.4f)" % [RealmStage.CLEAR_HITSTOP_SCALE, Engine.time_scale])
	_check(is_equal_approx(HitStop.last_requested, RealmStage.CLEAR_HITSTOP_DURATION)
		and is_equal_approx(HitStop.last_hold_duration, RealmStage.CLEAR_HITSTOP_HOLD_DURATION)
		and is_equal_approx(HitStop.last_release_duration, RealmStage.CLEAR_HITSTOP_RELEASE_DURATION),
		"HitStop records hold (0.34s) + release (0.28s) = 0.62s")
	_check(stage.talent_orb == null and stage.orb_spawn_state == RealmStage.OrbSpawnState.IMPACT_HOLD,
		"TalentOrb stays deferred during FREEZE_HOLD")
	_check(is_instance_valid(stage.hud) and is_instance_valid(stage.hud.room_clear_feedback)
		and stage.hud.room_clear_feedback.pulse_count == 1
		and stage.hud.room_clear_feedback.last_tier == RoomClearFeedback.Tier.COMBAT,
		"RoomClearFeedback triggers with Tier.COMBAT")
	var audio := stage.get_node_or_null("RealmAudio") as RealmAudioDirector
	_check(audio != null and int(audio.cue_counts.get(&"room_clear_impact", 0)) == 1,
		"RealmAudioDirector plays room_clear_impact")

	# Verify lower-priority requests are rejected during FREEZE_HOLD without clobbering state.
	var scale_before_reject := Engine.time_scale
	var rej_kill := not HitStop.request(get_tree(), 0.05, 0.04)
	var rej_heavy := not HitStop.request(get_tree(), 0.075, 0.03)
	var rej_boon := not HitStop.request(get_tree(), 0.04, 0.04)
	_check(rej_kill and rej_heavy and rej_boon
		and is_equal_approx(HitStop.last_requested, RealmStage.CLEAR_HITSTOP_DURATION)
		and is_equal_approx(Engine.time_scale, scale_before_reject),
		"lower-priority kill/heavy/boon requests rejected during FREEZE_HOLD without clobbering state")

	var saw_release := false
	var release_rejected_ok := false
	var release_scales: Array[float] = []
	var orb_stayed_null_while_active := true
	var min_hold_fov := base_fov
	var deadline := Time.get_ticks_msec() + 3000

	while HitStop.is_active() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if HitStop.is_active():
			if stage.talent_orb != null:
				orb_stayed_null_while_active = false
			if HitStop.phase() == HitStop.Phase.FREEZE_HOLD:
				min_hold_fov = minf(min_hold_fov, stage.player.view_camera.fov)
			elif HitStop.phase() == HitStop.Phase.SLOWMO_RELEASE:
				if not saw_release:
					saw_release = true
					var rel_scale := Engine.time_scale
					var r1 := not HitStop.request(get_tree(), 0.05, 0.04)
					var r2 := not HitStop.request(get_tree(), 0.075, 0.03)
					var r3 := not HitStop.request(get_tree(), 0.04, 0.04)
					release_rejected_ok = r1 and r2 and r3 \
						and is_equal_approx(HitStop.last_requested, RealmStage.CLEAR_HITSTOP_DURATION) \
						and is_equal_approx(Engine.time_scale, rel_scale)
				release_scales.append(Engine.time_scale)

	_combat_min_fov = min_hold_fov
	_check(min_hold_fov < base_fov - 1.5,
		"inward unscaled FOV punch squeezes view_camera during FREEZE_HOLD (base=%.2f, min=%.2f)" % [base_fov, min_hold_fov])
	_check(saw_release, "HitStop transitions from FREEZE_HOLD into SLOWMO_RELEASE")
	_check(release_rejected_ok, "lower-priority requests rejected during SLOWMO_RELEASE without clobbering state")

	var mid_samples: Array[float] = []
	for s in release_scales:
		if s >= 0.08 and s <= 0.95:
			mid_samples.append(s)
	var strictly_rising := mid_samples.size() >= 2
	for i in range(1, mid_samples.size()):
		if mid_samples[i] <= mid_samples[i - 1]:
			strictly_rising = false
			break
	_check(strictly_rising,
		"SLOWMO_RELEASE ramps strictly rising intermediate scales in [0.08, 0.95] (count=%d)" % mid_samples.size())
	_check(orb_stayed_null_while_active, "TalentOrb did not spawn prematurely while HitStop was active")
	_check(not HitStop.is_active() and HitStop.phase() == HitStop.Phase.IDLE
		and is_equal_approx(Engine.time_scale, 1.0),
		"HitStop settles to IDLE with Engine.time_scale == 1.0 (%.3f)" % Engine.time_scale)
	_check(is_instance_valid(stage.talent_orb), "TalentOrb spawns once SLOWMO_RELEASE completes")

	# Let unscaled FOV punch finish settling and verify recovery to aim FOV.
	var fov_deadline := Time.get_ticks_msec() + 1200
	while absf(stage.player.view_camera.fov - base_fov) > 0.05 and Time.get_ticks_msec() < fov_deadline:
		await get_tree().process_frame
	_check(absf(stage.player.view_camera.fov - base_fov) <= 0.05,
		"view_camera.fov recovers cleanly to aim FOV (%.2f vs %.2f)" % [stage.player.view_camera.fov, base_fov])

	stage.queue_free()
	await _frames(2)


func _test_miniboss_clear() -> void:
	print("== 2) Mini-boss clear: priority 2, deeper hold scale, Tier.MINIBOSS, deeper FOV punch")
	HitStop.restore()
	HitStop.allow_headless = true
	RunState.fixture = null
	var stage := await _make_combat_stage(true)
	var base_fov := stage.player._camera.fov

	_kill_all_enemies(stage)
	await get_tree().process_frame

	_check(HitStop.is_active() and HitStop.active_priority() == 2,
		"mini-boss clear runs at priority 2")
	_check(is_equal_approx(HitStop.last_requested, RealmStage.MINIBOSS_CLEAR_HITSTOP_DURATION),
		"mini-boss records 0.82s total hitstop duration (%.3f)" % HitStop.last_requested)
	_check(is_equal_approx(Engine.time_scale, RealmStage.MINIBOSS_CLEAR_HITSTOP_SCALE),
		"mini-boss sets hold time_scale to 0.014 (%.4f)" % Engine.time_scale)
	_check(stage.hud.room_clear_feedback.last_tier == RoomClearFeedback.Tier.MINIBOSS,
		"RoomClearFeedback triggers with Tier.MINIBOSS")

	var min_fov := base_fov
	var saw_release := false
	var deadline := Time.get_ticks_msec() + 3500
	while HitStop.is_active() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if HitStop.is_active():
			if HitStop.phase() == HitStop.Phase.FREEZE_HOLD:
				min_fov = minf(min_fov, stage.player.view_camera.fov)
			elif HitStop.phase() == HitStop.Phase.SLOWMO_RELEASE:
				saw_release = true

	_check(min_fov < _combat_min_fov - 0.5,
		"mini-boss FOV punch is deeper than normal combat (miniboss=%.2f < combat=%.2f)" % [min_fov, _combat_min_fov])
	_check(saw_release and not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0),
		"mini-boss transitions through SLOWMO_RELEASE and restores time_scale == 1.0")
	_check(is_instance_valid(stage.talent_orb), "mini-boss spawns TalentOrb after hitstop finishes")

	stage.queue_free()
	await _frames(2)


func _test_boss_clear_active_and_fallbacks() -> void:
	print("== 3) Boss room clear: priority 3 hitstop + shard deferral, plus headless/fixture immediate fallbacks")
	# 3a. Active Boss HitStop (allow_headless = true)
	HitStop.restore()
	HitStop.allow_headless = true
	RunState.fixture = null
	var stage := await _make_boss_stage()
	var defeated_count := [0]
	stage.realm_defeated.connect(func(_s: RealmStage) -> void: defeated_count[0] += 1)

	stage.boss.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, stage.player)
	await get_tree().process_frame

	_check(stage.boss_defeated and defeated_count[0] == 1,
		"boss defeat emits realm_defeated immediately once")
	_check(HitStop.is_active() and HitStop.phase() == HitStop.Phase.FREEZE_HOLD and HitStop.active_priority() == 3,
		"boss clear activates priority 3 FREEZE_HOLD")
	_check(is_equal_approx(HitStop.last_requested, RealmStage.BOSS_CLEAR_HITSTOP_DURATION)
		and is_equal_approx(Engine.time_scale, RealmStage.BOSS_CLEAR_HITSTOP_SCALE),
		"boss clear sets 1.14s total duration and 0.010 hold scale (dur=%.2f, scale=%.4f)" % [HitStop.last_requested, Engine.time_scale])
	_check(stage.hud.room_clear_feedback.last_tier == RoomClearFeedback.Tier.BOSS,
		"RoomClearFeedback triggers with Tier.BOSS on realm_defeated")
	var audio := stage.get_node_or_null("RealmAudio") as RealmAudioDirector
	_check(audio != null and int(audio.cue_counts.get(&"boss_clear_impact", 0)) == 1,
		"RealmAudioDirector plays boss_clear_impact cue")
	_check(stage.shard == null, "PsycheShardPickup is held while Boss HitStop is active")

	var saw_release := false
	var shard_held_entire_stop := true
	var release_scales: Array[float] = []
	var deadline := Time.get_ticks_msec() + 4500
	while HitStop.is_active() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if HitStop.is_active():
			if stage.shard != null:
				shard_held_entire_stop = false
			if HitStop.phase() == HitStop.Phase.SLOWMO_RELEASE:
				saw_release = true
				release_scales.append(Engine.time_scale)

	var mid_boss := 0
	var boss_rising := true
	var prev_scale := -1.0
	for s in release_scales:
		if s >= 0.06 and s <= 0.95:
			mid_boss += 1
			if prev_scale >= 0.0 and s <= prev_scale:
				boss_rising = false
			prev_scale = s
	_check(saw_release and mid_boss >= 2 and boss_rising,
		"boss clear ramps strictly rising SLOWMO_RELEASE scales (samples=%d)" % mid_boss)
	_check(shard_held_entire_stop, "boss shard did not spawn before HitStop finished")
	_check(not HitStop.is_active() and HitStop.phase() == HitStop.Phase.IDLE
		and is_equal_approx(Engine.time_scale, 1.0),
		"boss clear restores Engine.time_scale == 1.0 cleanly")
	_check(is_instance_valid(stage.shard) and stage.shard is PsycheShardPickup,
		"PsycheShardPickup spawns cleanly after Boss HitStop finishes")

	stage.queue_free()
	await _frames(2)

	# 3b. Default headless (allow_headless = false): immediate shard, no slowdown
	HitStop.restore()
	HitStop.allow_headless = false
	RunState.fixture = null
	var stage_hl := await _make_boss_stage()
	stage_hl.boss.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, stage_hl.player)
	await get_tree().process_frame
	_check(not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0)
		and is_instance_valid(stage_hl.shard),
		"default headless boss defeat spawns shard immediately without slowing time")
	stage_hl.queue_free()
	await _frames(2)

	# 3c. Fixture mode (allow_headless = true, RunState.fixture set): immediate shard, no slowdown
	HitStop.restore()
	HitStop.allow_headless = true
	RunState.fixture = RunFixture.by_id("FX-001")
	var stage_fx := await _make_boss_stage()
	stage_fx.boss.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, stage_fx.player)
	await get_tree().process_frame
	_check(not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0)
		and is_instance_valid(stage_fx.shard),
		"fixture boss defeat spawns shard immediately without slowing time")
	RunState.fixture = null
	stage_fx.queue_free()
	await _frames(2)


func _test_safety_exits() -> void:
	print("== 4) Ironclad Engine.time_scale == 1.0 safety exits (PauseMenu, Player death, queue_free)")
	HitStop.restore()
	HitStop.allow_headless = true
	PauseMenu.allow_headless = true
	RunState.fixture = null

	# 4a. PauseMenu mid-combat-hitstop restores time_scale AND completes deferred orb spawn
	var s_pause_c := await _make_combat_stage(false)
	_kill_all_enemies(s_pause_c)
	await get_tree().process_frame
	_check(HitStop.is_active() and s_pause_c.talent_orb == null,
		"pause-combat setup: HitStop active and TalentOrb pending")
	var opened_c := s_pause_c.hud.pause_menu.try_open()
	_check(opened_c and get_tree().paused, "PauseMenu opens mid-combat-hitstop")
	_check(not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0),
		"opening PauseMenu mid-combat-hitstop immediately restores Engine.time_scale == 1.0")
	_check(is_instance_valid(s_pause_c.talent_orb),
		"opening PauseMenu mid-combat-hitstop still spawns deferred TalentOrb (no softlock)")
	s_pause_c.hud.pause_menu.close()
	get_tree().paused = false
	s_pause_c.queue_free()
	await _ui_frames(2)

	# 4b. PauseMenu mid-boss-hitstop restores time_scale AND completes deferred shard spawn
	var s_pause_b := await _make_boss_stage()
	s_pause_b.boss.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, s_pause_b.player)
	await get_tree().process_frame
	_check(HitStop.is_active() and s_pause_b.shard == null,
		"pause-boss setup: HitStop active and shard pending")
	var opened_b := s_pause_b.hud.pause_menu.try_open()
	_check(opened_b and not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0),
		"opening PauseMenu mid-boss-hitstop immediately restores Engine.time_scale == 1.0")
	_check(is_instance_valid(s_pause_b.shard),
		"opening PauseMenu mid-boss-hitstop still spawns deferred PsycheShardPickup (no softlock)")
	s_pause_b.hud.pause_menu.close()
	get_tree().paused = false
	s_pause_b.queue_free()
	await _ui_frames(2)

	# 4c. Player death mid-hitstop restores time_scale, cancels RoomClearFeedback, no phantom orb
	var s_death := await _make_combat_stage(false)
	_kill_all_enemies(s_death)
	await get_tree().process_frame
	_check(HitStop.is_active() and s_death.hud.room_clear_feedback.is_playing(),
		"death setup: HitStop and RoomClearFeedback active")
	s_death.player.health.apply_damage(999999.0, Hitbox.BodyPart.BODY, null)
	_check(not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0),
		"player death mid-hitstop immediately restores Engine.time_scale == 1.0")
	_check(not s_death.hud.room_clear_feedback.is_playing(),
		"player death mid-hitstop cancels RoomClearFeedback")
	_check(s_death.talent_orb == null,
		"player death mid-hitstop suppresses deferred TalentOrb spawn")
	s_death.queue_free()
	await _ui_frames(2)

	# 4d. Stage queue_free() mid-combat-hitstop and mid-boss-hitstop
	var s_free_c := await _make_combat_stage(false)
	_kill_all_enemies(s_free_c)
	await get_tree().process_frame
	_check(HitStop.is_active() and Engine.time_scale < 0.1, "combat teardown setup: HitStop active")
	s_free_c.queue_free()
	await _ui_frames(2)
	_check(not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0),
		"stage queue_free() mid-combat-hitstop immediately restores Engine.time_scale == 1.0")

	var s_free_b := await _make_boss_stage()
	s_free_b.boss.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, s_free_b.player)
	await get_tree().process_frame
	_check(HitStop.is_active() and Engine.time_scale < 0.1, "boss teardown setup: HitStop active")
	s_free_b.queue_free()
	await _ui_frames(2)
	_check(not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0),
		"stage queue_free() mid-boss-hitstop immediately restores Engine.time_scale == 1.0")
	PauseMenu.allow_headless = false
