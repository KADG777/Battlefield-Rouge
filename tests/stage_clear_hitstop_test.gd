extends Node
## Comprehensive headless regression test for 3-stage cinematic stage-clear hitstop
## (FREEZE_HOLD -> SLOWMO_DRAG -> SLOWMO_RELEASE -> IDLE), screen-space post-FX
## shader uniforms (desaturate / radial_blur / defocus / chromatic_aberration / vignette),
## audio Master LPF vacuum muffle & unseal sweep, reduced_motion attenuation,
## and ironclad full-path restoration (PauseMenu, Player death, stage queue_free).
##
## Run:  godot --headless --path . res://tests/stage_clear_hitstop_test.tscn

const SLOTH_STAGE := preload("res://maps/realms/sloth_1.tscn")
const SLOTH_BOSS := preload("res://maps/realms/sloth_boss.tscn")

var _ok := 0
var _fail := 0
var _combat_min_fov := 999.0
var _combat_peak_desat := 0.0
var _combat_peak_blur := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	await _test_normal_combat_clear()
	await _test_miniboss_clear()
	await _test_boss_clear_active_and_fallbacks()
	await _test_reduced_motion_protection()
	await _test_safety_exits()

	HitStop.allow_headless = false
	HitStop.restore()
	RealmAudioDirector.force_reset_clear_muffle()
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


func _all_postfx_zeroed(feedback: RoomClearFeedback) -> bool:
	if feedback == null or not is_instance_valid(feedback):
		return true
	if feedback.is_playing() or feedback.visible:
		return false
	if not is_zero_approx(feedback.get_effect_uniform(&"intensity")):
		return false
	for u in RoomClearFeedback.EFFECT_UNIFORMS:
		if not is_zero_approx(feedback.get_effect_uniform(u)):
			return false
	return true


func _audio_muffle_clean() -> bool:
	return not RealmAudioDirector.is_master_muffle_enabled() \
		and is_equal_approx(RealmAudioDirector.master_muffle_cutoff_hz(), RealmAudioDirector.CLEAR_MUFFLE_OPEN_HZ)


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
	print("== 1) Normal combat clear: 3-stage curve, post-FX uniforms, HUD z-order, LPF muffle, FOV & orb")
	HitStop.restore()
	RealmAudioDirector.force_reset_clear_muffle()
	HitStop.allow_headless = true
	RunState.fixture = null
	var stage := await _make_combat_stage(false)
	var base_fov := stage.player._camera.fov
	var feedback := stage.hud.room_clear_feedback
	var hud_root := feedback.get_parent()
	_check(feedback.get_index() < stage.hud.minimap.get_index()
		and feedback.get_index() < stage.hud.crosshair.get_index()
		and hud_root == stage.hud.minimap.get_parent(),
		"RoomClearFeedback mounts behind HUD minimap & crosshair so HUD stays sharp")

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
		and is_equal_approx(HitStop.last_slowmo_duration, RealmStage.CLEAR_HITSTOP_SLOWMO_DURATION)
		and is_equal_approx(HitStop.last_release_duration, RealmStage.CLEAR_HITSTOP_RELEASE_DURATION),
		"HitStop records hold (0.18s) + slowmo (0.45s) + release (0.32s) = 0.95s")
	_check(stage.talent_orb == null and stage.orb_spawn_state == RealmStage.OrbSpawnState.IMPACT_HOLD,
		"TalentOrb stays deferred during FREEZE_HOLD")
	_check(is_instance_valid(feedback) and feedback.pulse_count == 1
		and feedback.last_tier == RoomClearFeedback.Tier.COMBAT,
		"RoomClearFeedback triggers with Tier.COMBAT")
	var audio := stage.get_node_or_null("RealmAudio") as RealmAudioDirector
	_check(audio != null and int(audio.cue_counts.get(&"room_clear_impact", 0)) == 1,
		"RealmAudioDirector plays room_clear_impact")
	_check(audio != null and audio.is_clear_muffle_active()
		and RealmAudioDirector.master_muffle_cutoff_hz() <= 920.0,
		"Master LPF vacuum muffle activates on clear (cutoff=%.1f Hz)" % RealmAudioDirector.master_muffle_cutoff_hz())

	var scale_before_reject := Engine.time_scale
	var rej_kill := not HitStop.request(get_tree(), 0.05, 0.04)
	var rej_heavy := not HitStop.request(get_tree(), 0.075, 0.03)
	var rej_boon := not HitStop.request(get_tree(), 0.04, 0.04)
	_check(rej_kill and rej_heavy and rej_boon
		and is_equal_approx(HitStop.last_requested, RealmStage.CLEAR_HITSTOP_DURATION)
		and is_equal_approx(Engine.time_scale, scale_before_reject),
		"lower-priority kill/heavy/boon requests rejected during FREEZE_HOLD without clobbering state")

	var saw_drag := false
	var saw_release := false
	var drag_rejected_ok := false
	var release_rejected_ok := false
	var drag_scales: Array[float] = []
	var release_scales: Array[float] = []
	var orb_stayed_null_while_active := true
	var min_hold_fov := base_fov
	var peak_desat := 0.0
	var peak_blur := 0.0
	var peak_defocus := 0.0
	var peak_ca := 0.0
	var peak_vig := 0.0
	var min_muffle_hz := RealmAudioDirector.master_muffle_cutoff_hz()
	var deadline := Time.get_ticks_msec() + 5000

	while HitStop.is_active() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		peak_desat = maxf(peak_desat, feedback.get_effect_uniform(&"desaturate"))
		peak_blur = maxf(peak_blur, feedback.get_effect_uniform(&"radial_blur"))
		peak_defocus = maxf(peak_defocus, feedback.get_effect_uniform(&"defocus"))
		peak_ca = maxf(peak_ca, feedback.get_effect_uniform(&"chromatic_aberration"))
		peak_vig = maxf(peak_vig, feedback.get_effect_uniform(&"vignette"))
		min_muffle_hz = minf(min_muffle_hz, RealmAudioDirector.master_muffle_cutoff_hz())
		if HitStop.is_active():
			if stage.talent_orb != null:
				orb_stayed_null_while_active = false
			if HitStop.phase() == HitStop.Phase.FREEZE_HOLD:
				min_hold_fov = minf(min_hold_fov, stage.player.view_camera.fov)
			elif HitStop.phase() == HitStop.Phase.SLOWMO_DRAG:
				min_hold_fov = minf(min_hold_fov, stage.player.view_camera.fov)
				if not saw_drag:
					saw_drag = true
					var drag_scale := Engine.time_scale
					drag_rejected_ok = (not HitStop.request(get_tree(), 0.05, 0.04)) \
						and (not HitStop.request(get_tree(), 0.075, 0.03)) \
						and is_equal_approx(HitStop.last_requested, RealmStage.CLEAR_HITSTOP_DURATION) \
						and is_equal_approx(Engine.time_scale, drag_scale)
				drag_scales.append(Engine.time_scale)
			elif HitStop.phase() == HitStop.Phase.SLOWMO_RELEASE:
				if not saw_release:
					saw_release = true
					var rel_scale := Engine.time_scale
					release_rejected_ok = (not HitStop.request(get_tree(), 0.05, 0.04)) \
						and (not HitStop.request(get_tree(), 0.075, 0.03)) \
						and (not HitStop.request(get_tree(), 0.04, 0.04)) \
						and is_equal_approx(HitStop.last_requested, RealmStage.CLEAR_HITSTOP_DURATION) \
						and is_equal_approx(Engine.time_scale, rel_scale)
				release_scales.append(Engine.time_scale)

	_combat_min_fov = min_hold_fov
	_combat_peak_desat = peak_desat
	_combat_peak_blur = peak_blur
	_check(min_hold_fov < base_fov - 4.5,
		"inward unscaled FOV inhale squeezes view_camera deeply (base=%.2f, min=%.2f)" % [base_fov, min_hold_fov])
	_check(peak_desat >= 0.72 and peak_blur >= 0.58 and peak_defocus >= 0.56
		and peak_ca >= 0.45 and peak_vig >= 0.58,
		"combat post-FX uniforms hit strong peaks (desat=%.2f blur=%.2f defocus=%.2f ca=%.2f vig=%.2f)" % [peak_desat, peak_blur, peak_defocus, peak_ca, peak_vig])
	_check(saw_drag and drag_scales.size() >= 3 and drag_scales[0] < 0.12 and drag_scales[-1] <= 0.25,
		"HitStop transitions into SLOWMO_DRAG ultra-slow window (samples=%d, %.3f -> %.3f)" % [drag_scales.size(), drag_scales[0] if not drag_scales.is_empty() else -1.0, drag_scales[-1] if not drag_scales.is_empty() else -1.0])
	_check(drag_rejected_ok, "lower-priority requests rejected during SLOWMO_DRAG without clobbering state")
	_check(saw_release, "HitStop transitions from SLOWMO_DRAG into SLOWMO_RELEASE")
	_check(release_rejected_ok, "lower-priority requests rejected during SLOWMO_RELEASE without clobbering state")

	var mid_samples: Array[float] = []
	for s in release_scales:
		if s >= 0.22 and s <= 0.98:
			mid_samples.append(s)
	var strictly_rising := mid_samples.size() >= 2
	for i in range(1, mid_samples.size()):
		if mid_samples[i] <= mid_samples[i - 1]:
			strictly_rising = false
			break
	_check(strictly_rising,
		"SLOWMO_RELEASE ramps strictly rising snapback scales in [0.22, 0.98] (count=%d)" % mid_samples.size())
	_check(orb_stayed_null_while_active, "TalentOrb did not spawn prematurely while HitStop was active")
	_check(not HitStop.is_active() and HitStop.phase() == HitStop.Phase.IDLE
		and is_equal_approx(Engine.time_scale, 1.0),
		"HitStop settles to IDLE with Engine.time_scale == 1.0 (%.3f)" % Engine.time_scale)
	_check(is_instance_valid(stage.talent_orb), "TalentOrb spawns once SLOWMO_RELEASE completes")

	# Wait briefly for unscaled tween / LPF / FOV tail to finish settling to exact zero.
	var settle_deadline := Time.get_ticks_msec() + 1800
	while (not _all_postfx_zeroed(feedback) or not _audio_muffle_clean()
			or absf(stage.player.view_camera.fov - base_fov) > 0.05) \
			and Time.get_ticks_msec() < settle_deadline:
		await get_tree().process_frame

	_check(_all_postfx_zeroed(feedback),
		"RoomClearFeedback hides and zeroes all 5 shader uniforms after release")
	_check(_audio_muffle_clean() and min_muffle_hz <= 900.0,
		"Master LPF unseals cleanly back to 20500 Hz and disables (min=%.1f Hz, now=%.1f Hz)" % [min_muffle_hz, RealmAudioDirector.master_muffle_cutoff_hz()])
	_check(absf(stage.player.view_camera.fov - base_fov) <= 0.05,
		"view_camera.fov recovers cleanly to aim FOV (%.2f vs %.2f)" % [stage.player.view_camera.fov, base_fov])

	stage.queue_free()
	await _frames(2)


func _test_miniboss_clear() -> void:
	print("== 2) Mini-boss clear: priority 2, 1.24s 3-stage curve, deeper post-FX/FOV/LPF")
	HitStop.restore()
	RealmAudioDirector.force_reset_clear_muffle()
	HitStop.allow_headless = true
	RunState.fixture = null
	var stage := await _make_combat_stage(true)
	var base_fov := stage.player._camera.fov
	var feedback := stage.hud.room_clear_feedback

	_kill_all_enemies(stage)
	await get_tree().process_frame

	_check(HitStop.is_active() and HitStop.active_priority() == 2,
		"mini-boss clear runs at priority 2")
	_check(is_equal_approx(HitStop.last_requested, RealmStage.MINIBOSS_CLEAR_HITSTOP_DURATION),
		"mini-boss records 1.24s total hitstop duration (%.3f)" % HitStop.last_requested)
	_check(is_equal_approx(Engine.time_scale, RealmStage.MINIBOSS_CLEAR_HITSTOP_SCALE),
		"mini-boss sets hold time_scale to 0.012 (%.4f)" % Engine.time_scale)
	_check(feedback.last_tier == RoomClearFeedback.Tier.MINIBOSS,
		"RoomClearFeedback triggers with Tier.MINIBOSS")
	_check(RealmAudioDirector.is_master_muffle_enabled()
		and RealmAudioDirector.master_muffle_cutoff_hz() <= 760.0,
		"mini-boss drops Master LPF deeper (%.1f Hz)" % RealmAudioDirector.master_muffle_cutoff_hz())

	var min_fov := base_fov
	var peak_desat := 0.0
	var peak_blur := 0.0
	var saw_drag := false
	var saw_release := false
	var deadline := Time.get_ticks_msec() + 5500
	while HitStop.is_active() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		peak_desat = maxf(peak_desat, feedback.get_effect_uniform(&"desaturate"))
		peak_blur = maxf(peak_blur, feedback.get_effect_uniform(&"radial_blur"))
		if HitStop.is_active():
			if HitStop.phase() == HitStop.Phase.FREEZE_HOLD or HitStop.phase() == HitStop.Phase.SLOWMO_DRAG:
				min_fov = minf(min_fov, stage.player.view_camera.fov)
			if HitStop.phase() == HitStop.Phase.SLOWMO_DRAG:
				saw_drag = true
			elif HitStop.phase() == HitStop.Phase.SLOWMO_RELEASE:
				saw_release = true

	_check(min_fov < _combat_min_fov - 1.0,
		"mini-boss FOV inhale is deeper than normal combat (miniboss=%.2f < combat=%.2f)" % [min_fov, _combat_min_fov])
	_check(peak_desat > _combat_peak_desat + 0.04 and peak_blur > _combat_peak_blur + 0.08,
		"mini-boss post-FX peaks exceed normal combat (desat=%.2f>%.2f, blur=%.2f>%.2f)" % [peak_desat, _combat_peak_desat, peak_blur, _combat_peak_blur])
	_check(saw_drag and saw_release and not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0),
		"mini-boss transitions through SLOWMO_DRAG -> SLOWMO_RELEASE and restores time_scale == 1.0")
	_check(is_instance_valid(stage.talent_orb), "mini-boss spawns TalentOrb after hitstop finishes")

	var settle_deadline := Time.get_ticks_msec() + 1800
	while (not _all_postfx_zeroed(feedback) or not _audio_muffle_clean()) \
			and Time.get_ticks_msec() < settle_deadline:
		await get_tree().process_frame
	_check(_all_postfx_zeroed(feedback) and _audio_muffle_clean(),
		"mini-boss clears all shader uniforms and disables Master LPF after finish")

	stage.queue_free()
	await _frames(2)


func _test_boss_clear_active_and_fallbacks() -> void:
	print("== 3) Boss room clear: priority 3, 1.62s curve, deepest post-FX/LPF + headless/fixture fallbacks")
	HitStop.restore()
	RealmAudioDirector.force_reset_clear_muffle()
	HitStop.allow_headless = true
	RunState.fixture = null
	var stage := await _make_boss_stage()
	var defeated_count := [0]
	stage.realm_defeated.connect(func(_s: RealmStage) -> void: defeated_count[0] += 1)
	var feedback := stage.hud.room_clear_feedback

	stage.boss.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, stage.player)
	await get_tree().process_frame

	_check(stage.boss_defeated and defeated_count[0] == 1,
		"boss defeat emits realm_defeated immediately once")
	_check(HitStop.is_active() and HitStop.phase() == HitStop.Phase.FREEZE_HOLD and HitStop.active_priority() == 3,
		"boss clear activates priority 3 FREEZE_HOLD")
	_check(is_equal_approx(HitStop.last_requested, RealmStage.BOSS_CLEAR_HITSTOP_DURATION)
		and is_equal_approx(Engine.time_scale, RealmStage.BOSS_CLEAR_HITSTOP_SCALE),
		"boss clear sets 1.62s total duration and 0.008 hold scale (dur=%.2f, scale=%.4f)" % [HitStop.last_requested, Engine.time_scale])
	_check(feedback.last_tier == RoomClearFeedback.Tier.BOSS,
		"RoomClearFeedback triggers with Tier.BOSS on realm_defeated")
	var audio := stage.get_node_or_null("RealmAudio") as RealmAudioDirector
	_check(audio != null and int(audio.cue_counts.get(&"boss_clear_impact", 0)) == 1,
		"RealmAudioDirector plays boss_clear_impact cue")
	_check(RealmAudioDirector.is_master_muffle_enabled()
		and RealmAudioDirector.master_muffle_cutoff_hz() <= 680.0,
		"boss clear slams Master LPF to abyssal cutoff (%.1f Hz)" % RealmAudioDirector.master_muffle_cutoff_hz())
	_check(stage.shard == null, "PsycheShardPickup is held while Boss HitStop is active")

	var saw_drag := false
	var saw_release := false
	var shard_held_entire_stop := true
	var release_scales: Array[float] = []
	var peak_desat := 0.0
	var peak_blur := 0.0
	var peak_defocus := 0.0
	var peak_ca := 0.0
	var peak_vig := 0.0
	var deadline := Time.get_ticks_msec() + 6500
	while HitStop.is_active() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		peak_desat = maxf(peak_desat, feedback.get_effect_uniform(&"desaturate"))
		peak_blur = maxf(peak_blur, feedback.get_effect_uniform(&"radial_blur"))
		peak_defocus = maxf(peak_defocus, feedback.get_effect_uniform(&"defocus"))
		peak_ca = maxf(peak_ca, feedback.get_effect_uniform(&"chromatic_aberration"))
		peak_vig = maxf(peak_vig, feedback.get_effect_uniform(&"vignette"))
		if HitStop.is_active():
			if stage.shard != null:
				shard_held_entire_stop = false
			if HitStop.phase() == HitStop.Phase.SLOWMO_DRAG:
				saw_drag = true
			elif HitStop.phase() == HitStop.Phase.SLOWMO_RELEASE:
				saw_release = true
				release_scales.append(Engine.time_scale)

	var mid_boss := 0
	var boss_rising := true
	var prev_scale := -1.0
	for s in release_scales:
		if s >= 0.16 and s <= 0.98:
			mid_boss += 1
			if prev_scale >= 0.0 and s <= prev_scale:
				boss_rising = false
			prev_scale = s
	_check(peak_desat >= 0.88 and peak_blur >= 0.90 and peak_defocus >= 0.88
		and peak_ca >= 0.88 and peak_vig >= 0.85,
		"boss post-FX reaches epic peak (desat=%.2f blur=%.2f defocus=%.2f ca=%.2f vig=%.2f)" % [peak_desat, peak_blur, peak_defocus, peak_ca, peak_vig])
	_check(saw_drag and saw_release and mid_boss >= 2 and boss_rising,
		"boss clear runs SLOWMO_DRAG -> strictly rising SLOWMO_RELEASE (samples=%d)" % mid_boss)
	_check(shard_held_entire_stop, "boss shard did not spawn before HitStop finished")
	_check(not HitStop.is_active() and HitStop.phase() == HitStop.Phase.IDLE
		and is_equal_approx(Engine.time_scale, 1.0),
		"boss clear restores Engine.time_scale == 1.0 cleanly")
	_check(is_instance_valid(stage.shard) and stage.shard is PsycheShardPickup,
		"PsycheShardPickup spawns cleanly after Boss HitStop finishes")

	var settle_deadline := Time.get_ticks_msec() + 1800
	while (not _all_postfx_zeroed(feedback) or not _audio_muffle_clean()) \
			and Time.get_ticks_msec() < settle_deadline:
		await get_tree().process_frame
	_check(_all_postfx_zeroed(feedback) and _audio_muffle_clean(),
		"boss clear resets all shader uniforms and Master LPF cleanly")

	stage.queue_free()
	await _frames(2)

	# 3b. Default headless (allow_headless = false): immediate shard, no slowdown, no muffle leak
	HitStop.restore()
	RealmAudioDirector.force_reset_clear_muffle()
	HitStop.allow_headless = false
	RunState.fixture = null
	var stage_hl := await _make_boss_stage()
	stage_hl.boss.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, stage_hl.player)
	await get_tree().process_frame
	_check(not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0)
		and is_instance_valid(stage_hl.shard) and _audio_muffle_clean(),
		"default headless boss defeat spawns shard immediately with time_scale=1.0 and LPF off")
	stage_hl.queue_free()
	await _frames(2)

	# 3c. Fixture mode (allow_headless = true, RunState.fixture set): immediate shard, no slowdown, no muffle leak
	HitStop.restore()
	RealmAudioDirector.force_reset_clear_muffle()
	HitStop.allow_headless = true
	RunState.fixture = RunFixture.by_id("FX-001")
	var stage_fx := await _make_boss_stage()
	stage_fx.boss.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, stage_fx.player)
	await get_tree().process_frame
	_check(not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0)
		and is_instance_valid(stage_fx.shard) and _audio_muffle_clean(),
		"fixture boss defeat spawns shard immediately with time_scale=1.0 and LPF off")
	RunState.fixture = null
	stage_fx.queue_free()
	await _frames(2)


func _test_reduced_motion_protection() -> void:
	print("== 4) reduced_motion protection: dampens radial blur, CA, defocus & FOV while keeping clean desat")
	HitStop.restore()
	RealmAudioDirector.force_reset_clear_muffle()
	HitStop.allow_headless = true
	RunState.fixture = null
	var stage := await _make_combat_stage(false)
	var base_fov := stage.player._camera.fov
	stage.hud.settings.reduced_motion = true
	stage.hud.settings.changed.emit()
	var feedback := stage.hud.room_clear_feedback
	_check(feedback.reduced_motion and stage.player.reduced_motion,
		"GameSettings.reduced_motion propagates to RoomClearFeedback and Player")

	_kill_all_enemies(stage)
	await get_tree().process_frame

	var peak_desat := 0.0
	var peak_blur := 0.0
	var peak_defocus := 0.0
	var peak_ca := 0.0
	var min_fov := base_fov
	for _i in 12:
		await get_tree().process_frame
		peak_desat = maxf(peak_desat, feedback.get_effect_uniform(&"desaturate"))
		peak_blur = maxf(peak_blur, feedback.get_effect_uniform(&"radial_blur"))
		peak_defocus = maxf(peak_defocus, feedback.get_effect_uniform(&"defocus"))
		peak_ca = maxf(peak_ca, feedback.get_effect_uniform(&"chromatic_aberration"))
		min_fov = minf(min_fov, stage.player.view_camera.fov)

	_check(peak_desat >= 0.65,
		"reduced_motion preserves clear desaturation cue (peak=%.2f)" % peak_desat)
	_check(peak_blur <= 0.12 and peak_ca <= 0.12 and peak_defocus <= 0.22,
		"reduced_motion dampens radial blur/CA/defocus (blur=%.2f ca=%.2f defocus=%.2f)" % [peak_blur, peak_ca, peak_defocus])
	_check(base_fov - min_fov <= 2.2,
		"reduced_motion dampens FOV squeeze (drop=%.2f deg)" % (base_fov - min_fov))

	stage.queue_free()
	await _frames(2)
	_check(_audio_muffle_clean() and not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0),
		"reduced_motion stage cleanup leaves zero HitStop or LPF residue")


func _test_safety_exits() -> void:
	print("== 5) Ironclad safety exits (PauseMenu, Player death, queue_free): time_scale, LPF & shader zeroing")
	HitStop.restore()
	RealmAudioDirector.force_reset_clear_muffle()
	HitStop.allow_headless = true
	PauseMenu.allow_headless = true
	RunState.fixture = null

	# 5a. PauseMenu mid-combat-hitstop restores time_scale, zeroes shader, resets LPF, spawns orb
	var s_pause_c := await _make_combat_stage(false)
	_kill_all_enemies(s_pause_c)
	await get_tree().process_frame
	_check(HitStop.is_active() and s_pause_c.talent_orb == null
		and RealmAudioDirector.is_master_muffle_enabled()
		and s_pause_c.hud.room_clear_feedback.is_playing(),
		"pause-combat setup: HitStop, LPF muffle & post-FX active, TalentOrb pending")
	var opened_c := s_pause_c.hud.pause_menu.try_open()
	_check(opened_c and get_tree().paused, "PauseMenu opens mid-combat-hitstop")
	_check(not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0),
		"opening PauseMenu mid-combat-hitstop immediately restores Engine.time_scale == 1.0")
	_check(_all_postfx_zeroed(s_pause_c.hud.room_clear_feedback),
		"opening PauseMenu mid-combat-hitstop immediately cancels and zeroes all shader uniforms")
	_check(_audio_muffle_clean(),
		"opening PauseMenu mid-combat-hitstop immediately disables Master LPF (20500 Hz)")
	_check(is_instance_valid(s_pause_c.talent_orb),
		"opening PauseMenu mid-combat-hitstop still spawns deferred TalentOrb (no softlock)")
	s_pause_c.hud.pause_menu.close()
	get_tree().paused = false
	s_pause_c.queue_free()
	await _ui_frames(2)

	# 5b. PauseMenu mid-boss-hitstop restores time_scale, zeroes shader, resets LPF, spawns shard
	var s_pause_b := await _make_boss_stage()
	s_pause_b.boss.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, s_pause_b.player)
	await get_tree().process_frame
	_check(HitStop.is_active() and s_pause_b.shard == null
		and RealmAudioDirector.is_master_muffle_enabled(),
		"pause-boss setup: HitStop & LPF active and shard pending")
	var opened_b := s_pause_b.hud.pause_menu.try_open()
	_check(opened_b and not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0),
		"opening PauseMenu mid-boss-hitstop immediately restores Engine.time_scale == 1.0")
	_check(_all_postfx_zeroed(s_pause_b.hud.room_clear_feedback) and _audio_muffle_clean(),
		"opening PauseMenu mid-boss-hitstop zeroes shader uniforms and resets Master LPF")
	_check(is_instance_valid(s_pause_b.shard),
		"opening PauseMenu mid-boss-hitstop still spawns deferred PsycheShardPickup (no softlock)")
	s_pause_b.hud.pause_menu.close()
	get_tree().paused = false
	s_pause_b.queue_free()
	await _ui_frames(2)

	# 5c. Player death mid-hitstop restores time_scale, cancels post-FX, resets LPF, no phantom orb
	var s_death := await _make_combat_stage(false)
	_kill_all_enemies(s_death)
	await get_tree().process_frame
	_check(HitStop.is_active() and s_death.hud.room_clear_feedback.is_playing()
		and RealmAudioDirector.is_master_muffle_enabled(),
		"death setup: HitStop, RoomClearFeedback & Master LPF active")
	s_death.player.health.apply_damage(999999.0, Hitbox.BodyPart.BODY, null, {"true_damage": true})
	_check(not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0),
		"player death mid-hitstop immediately restores Engine.time_scale == 1.0")
	_check(_all_postfx_zeroed(s_death.hud.room_clear_feedback),
		"player death mid-hitstop cancels RoomClearFeedback and zeroes uniforms")
	_check(_audio_muffle_clean(),
		"player death mid-hitstop immediately disables Master LPF (20500 Hz)")
	_check(s_death.talent_orb == null,
		"player death mid-hitstop suppresses deferred TalentOrb spawn")
	s_death.queue_free()
	await _ui_frames(2)

	# 5d. Stage queue_free() mid-combat-hitstop and mid-boss-hitstop
	var s_free_c := await _make_combat_stage(false)
	_kill_all_enemies(s_free_c)
	await get_tree().process_frame
	_check(HitStop.is_active() and Engine.time_scale < 0.1 and RealmAudioDirector.is_master_muffle_enabled(),
		"combat teardown setup: HitStop & LPF active")
	s_free_c.queue_free()
	await _ui_frames(2)
	_check(not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0) and _audio_muffle_clean(),
		"stage queue_free() mid-combat-hitstop restores time_scale == 1.0 and resets Master LPF")

	var s_free_b := await _make_boss_stage()
	s_free_b.boss.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, s_free_b.player)
	await get_tree().process_frame
	_check(HitStop.is_active() and Engine.time_scale < 0.1 and RealmAudioDirector.is_master_muffle_enabled(),
		"boss teardown setup: HitStop & LPF active")
	s_free_b.queue_free()
	await _ui_frames(2)
	_check(not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0) and _audio_muffle_clean(),
		"stage queue_free() mid-boss-hitstop restores time_scale == 1.0 and resets Master LPF")
	PauseMenu.allow_headless = false
