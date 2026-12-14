extends Node

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const REALM_SCENE := preload("res://maps/realms/fear_1.tscn")
const ZONE_SCENE := preload("res://maps/zone_1.tscn")

var _checks := 0
var _failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_test_pure_state_machine()
	await _test_realm_hud_integration()
	await _test_climax_hud_integration()
	await _test_zone_hud_integration()
	print("LOW HP WARNING: %d checks, %d failed" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_pure_state_machine() -> void:
	print("== pure LowHpState state machine")
	_check("100% HP is NONE", LowHpState.evaluate_tier(100.0, 100.0) == LowHpState.Tier.NONE)
	_check("36% HP is NONE", LowHpState.evaluate_tier(36.0, 100.0) == LowHpState.Tier.NONE)
	_check("35% HP enters WARNING", LowHpState.evaluate_tier(35.0, 100.0) == LowHpState.Tier.WARNING)
	_check("30% HP is WARNING", LowHpState.evaluate_tier(30.0, 100.0) == LowHpState.Tier.WARNING)
	_check("21% HP is WARNING", LowHpState.evaluate_tier(21.0, 100.0) == LowHpState.Tier.WARNING)
	_check("20% HP enters CRITICAL", LowHpState.evaluate_tier(20.0, 100.0) == LowHpState.Tier.CRITICAL)
	_check("15% HP is CRITICAL", LowHpState.evaluate_tier(15.0, 100.0) == LowHpState.Tier.CRITICAL)
	_check("1% HP is CRITICAL", LowHpState.evaluate_tier(1.0, 100.0) == LowHpState.Tier.CRITICAL)
	_check("0 HP is NONE", LowHpState.evaluate_tier(0.0, 100.0, LowHpState.Tier.CRITICAL) == LowHpState.Tier.NONE)
	_check("negative HP is NONE", LowHpState.evaluate_tier(-5.0, 100.0, LowHpState.Tier.CRITICAL) == LowHpState.Tier.NONE)

	# Hysteresis transitions
	_check("24% stays CRITICAL from CRITICAL",
		LowHpState.evaluate_tier(24.0, 100.0, LowHpState.Tier.CRITICAL) == LowHpState.Tier.CRITICAL)
	_check("25% downgrades CRITICAL to WARNING",
		LowHpState.evaluate_tier(25.0, 100.0, LowHpState.Tier.CRITICAL) == LowHpState.Tier.WARNING)
	_check("38% stays WARNING from WARNING",
		LowHpState.evaluate_tier(38.0, 100.0, LowHpState.Tier.WARNING) == LowHpState.Tier.WARNING)
	_check("38% stays WARNING from CRITICAL",
		LowHpState.evaluate_tier(38.0, 100.0, LowHpState.Tier.CRITICAL) == LowHpState.Tier.WARNING)
	_check("39% exits WARNING to NONE",
		LowHpState.evaluate_tier(39.0, 100.0, LowHpState.Tier.WARNING) == LowHpState.Tier.NONE)
	_check("direct normal-to-critical works",
		LowHpState.evaluate_tier(15.0, 100.0, LowHpState.Tier.NONE) == LowHpState.Tier.CRITICAL)

	# Dynamic max_health scaling
	var dyn := LowHpState.new()
	dyn.step(40.0, 100.0, 0.05)
	_check("40/100 starts NONE", dyn.tier == LowHpState.Tier.NONE)
	dyn.step(40.0, 120.0, 0.05)
	_check("max_health increase (40/120 = 33.3%) enters WARNING", dyn.tier == LowHpState.Tier.WARNING)
	dyn.step(40.0, 100.0, 0.05)
	_check("max_health decrease (40/100 = 40%) exits WARNING", dyn.tier == LowHpState.Tier.NONE)

	# Smooth recovery envelope fade to 0
	var rec := LowHpState.new()
	for _i in 6:
		rec.step(15.0, 100.0, 0.016)
	var active_alpha := rec.vignette_alpha
	_check("critical builds sustained vignette alpha (%.2f)" % active_alpha, active_alpha >= 0.36)
	rec.step(50.0, 100.0, 0.016)
	_check("healing above 38% exits tier immediately while smoothly fading envelope",
		rec.tier == LowHpState.Tier.NONE and rec.vignette_alpha > 0.0 and rec.vignette_alpha < active_alpha)
	var prev_alpha := rec.vignette_alpha
	var monotonic := true
	for _i in 30:
		rec.step(50.0, 100.0, 0.016)
		if rec.vignette_alpha > prev_alpha + 0.0001:
			monotonic = false
		prev_alpha = rec.vignette_alpha
	_check("recovery vignette fades monotonically to exact zero", monotonic and rec.vignette_alpha == 0.0 and rec.envelope == 0.0)

	# Death immediate reset
	var dead := LowHpState.new()
	for _i in 6:
		dead.step(10.0, 100.0, 0.016)
	var dead_res := dead.step(0.0, 100.0, 0.016)
	_check("death resets LowHpState immediately",
		dead.tier == LowHpState.Tier.NONE and dead.envelope == 0.0
		and dead.vignette_alpha == 0.0 and dead_res["stop_heartbeat"])

	# Reduced motion lowers pulse oscillation
	var normal_motion := LowHpState.new()
	var reduced := LowHpState.new()
	var norm_min := 1.0
	var norm_max := 0.0
	var red_min := 1.0
	var red_max := 0.0
	for i in 90:
		normal_motion.step(15.0, 100.0, 0.016, false, false)
		reduced.step(15.0, 100.0, 0.016, false, true)
		if i >= 10:
			norm_min = minf(norm_min, normal_motion.vignette_alpha)
			norm_max = maxf(norm_max, normal_motion.vignette_alpha)
			red_min = minf(red_min, reduced.vignette_alpha)
			red_max = maxf(red_max, reduced.vignette_alpha)
	var norm_span := norm_max - norm_min
	var red_span := red_max - red_min
	_check("reduced_motion lowers pulse oscillation span (%.3f < %.3f)" % [red_span, norm_span],
		norm_span > 0.10 and red_span < norm_span * 0.5)

	# Vignette alpha blending
	_check("blend pass-through at low=0",
		is_equal_approx(LowHpState.blend_vignette_alpha(0.45, 0.0, 0.82), 0.45))
	_check("blend pass-through respects max cap at low=0",
		is_equal_approx(LowHpState.blend_vignette_alpha(0.95, 0.0, 0.82), 0.82))
	var blended := LowHpState.blend_vignette_alpha(0.40, 0.30, 0.82)
	_check("blend combines hurt + low_hp smoothly (%.3f)" % blended,
		is_equal_approx(blended, 0.58) and blended > 0.40 and blended <= 0.82)
	_check("blend hard-caps at max_alpha",
		is_equal_approx(LowHpState.blend_vignette_alpha(0.80, 0.50, 0.82), 0.82))


func _test_realm_hud_integration() -> void:
	print("== RealmHUD two-stage low-HP integration")
	var room := REALM_SCENE.instantiate() as RealmStage
	add_child(room)
	var player := room.player
	_freeze_actor(player)
	for enemy in room.enemies:
		enemy.set_physics_process(false)
	var hud := room.hud
	var feedback := hud.combat_feedback
	var hurt := hud.hurt_feedback
	var vitals := hud.vitals
	var max_hp := player.health.max_health
	player.health.shield_points = 0.0
	player.health.health = max_hp
	await _frames(4)
	_check("RealmHUD starts with clear vignette and no low-HP state",
		not feedback.low_hp and not hurt.visible and not vitals.warning and not vitals.critical)

	# Warning stage (~30% HP)
	player.health.health = max_hp * 0.30
	await _seconds(0.06)
	var warn_alpha := hurt.color.a
	var warn_db := feedback.heartbeat.volume_db
	var warn_pitch := feedback.heartbeat.pitch_scale
	var mat := hurt.material as ShaderMaterial
	_check("RealmHUD 30% HP enters WARNING on CombatFeedbackLayer and Vitals",
		feedback.low_hp and not feedback.low_hp_critical
		and vitals.warning and not vitals.critical)
	_check("RealmHUD 30%% HP activates restrained vignette (%.2f in 0.14..0.35)" % warn_alpha,
		hurt.visible and warn_alpha >= 0.14 and warn_alpha <= 0.35
		and float(mat.get_shader_parameter("low_hp_strength")) >= 0.14
		and float(mat.get_shader_parameter("critical_strength")) <= 0.05)
	_check("RealmHUD 30%% HP plays soft heartbeat (%.1f dB <= -11 dB)" % warn_db,
		feedback.heartbeat.playing and warn_db <= -11.0)

	# Critical stage (~15% HP)
	player.health.health = max_hp * 0.15
	await _seconds(0.14)
	var crit_alpha := hurt.color.a
	var crit_db := feedback.heartbeat.volume_db
	var crit_pitch := feedback.heartbeat.pitch_scale
	_check("RealmHUD 15% HP escalates to CRITICAL on CombatFeedbackLayer and Vitals",
		feedback.low_hp and feedback.low_hp_critical and vitals.warning and vitals.critical)
	_check("RealmHUD 15%% HP escalates vignette (%.2f > %.2f) and critical shader blend" % [crit_alpha, warn_alpha],
		hurt.visible and crit_alpha > warn_alpha
		and float(mat.get_shader_parameter("critical_strength")) > 0.5)
	_check("RealmHUD 15%% HP escalates heartbeat loudness and pitch (%.1f > %.1f dB)" % [crit_db, warn_db],
		feedback.heartbeat.playing and crit_db > warn_db and crit_pitch > warn_pitch)

	# Simultaneous hit while in CRITICAL combines smoothly without exceeding MAX_ALPHA
	var pre_hit_alpha := hurt.color.a
	player.health.apply_damage(max_hp * 0.05, Hitbox.BodyPart.BODY, room.enemies[0])
	_check("RealmHUD hit during low-HP blends above low-HP baseline and caps at MAX_ALPHA",
		hurt.visible and hurt.color.a > pre_hit_alpha and hurt.color.a <= RealmHurtFeedback.MAX_ALPHA)

	# Pause freezes alpha and heartbeat stream
	await _frames(2)
	var paused_low := feedback.low_health_alpha
	var paused_vignette := hurt.color.a
	get_tree().paused = true
	await _seconds(0.10)
	_check("RealmHUD pause freezes low_health_alpha, vignette, and heartbeat stream",
		feedback.low_health_alpha == paused_low and hurt.color.a == paused_vignette
		and feedback.heartbeat.stream_paused)
	get_tree().paused = false
	await _frames(2)

	# Reduced motion settings propagation
	hud.settings.reduced_motion = true
	hud.settings.changed.emit()
	_check("RealmHUD propagates reduced_motion to CombatFeedbackLayer and Vitals",
		feedback.reduced_motion and vitals.reduced_motion)
	hud.settings.reduced_motion = false
	hud.settings.changed.emit()

	# Suppression via stage transition silences heartbeat and clears/fades vignette
	room.transitioning = true
	await _frames(2)
	_check("RealmHUD transition suppression stops heartbeat and clears vignette immediately",
		not feedback.low_hp and not feedback.heartbeat.playing and not hurt.visible)
	await _seconds(0.38)
	_check("RealmHUD transition keeps low_health_alpha cleared at 0",
		feedback.low_health_alpha == 0.0)
	room.transitioning = false
	await _seconds(0.06)
	_check("RealmHUD unsuppression restores critical state while still at 10% HP",
		feedback.low_hp and feedback.low_hp_critical and feedback.heartbeat.playing)

	# Healing above 38% exits low HP, stops heartbeat cleanly, and fades vignette to 0
	player.health.health = max_hp * 0.55
	await _frames(2)
	_check("RealmHUD healing >38% exits low HP and stops heartbeat cleanly",
		not feedback.low_hp and not feedback.heartbeat.playing
		and not vitals.warning and not vitals.critical)
	await _seconds(0.45)
	_check("RealmHUD healing fades vignette back to clear",
		not hurt.visible and hurt.color.a <= 0.001 and feedback.low_health_alpha == 0.0)

	# Death clears everything immediately
	player.health.health = max_hp * 0.15
	await _frames(6)
	player.health.apply_damage(max_hp * 2.0, Hitbox.BodyPart.BODY, null, {"true_damage": true})
	vitals.advance(0.016)
	_check("RealmHUD death clears low_hp, vignette, heartbeat, and vitals immediately",
		player.health.is_dead() and not feedback.low_hp and feedback.low_health_alpha == 0.0
		and not feedback.heartbeat.playing and not hurt.visible
		and not vitals.warning and not vitals.critical)

	# Scene exit leaves no active heartbeat audio
	var hb_ref := feedback.heartbeat
	room.queue_free()
	await _frames(3)
	_check("RealmHUD exit frees feedback layer with no active heartbeat", not is_instance_valid(hb_ref))


func _test_climax_hud_integration() -> void:
	print("== ClimaxCombatHUD low-HP & hurt vignette integration")
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	_freeze_actor(player)
	var hud := ClimaxCombatHUD.new()
	hud.setup(player)
	seed(777)
	var expected_rng := randi()
	seed(777)
	add_child(hud)
	_check("ClimaxCombatHUD setup preserves global RNG", randi() == expected_rng)
	_check("ClimaxCombatHUD installs RealmHurtFeedback at index 0 behind chrome",
		is_instance_valid(hud.hurt_feedback) and hud.hurt_feedback.get_index() == 0
		and hud.hurt_feedback.combat_feedback == hud.combat_feedback)

	hud.set_combat_visible(true)
	var max_hp := player.health.max_health
	player.health.shield_points = 0.0
	player.health.health = max_hp * 0.30
	await _seconds(0.06)
	_check("ClimaxCombatHUD 30% HP lights restrained warning vignette and heartbeat",
		hud.combat_feedback.low_hp and not hud.combat_feedback.low_hp_critical
		and hud.hurt_feedback.visible and hud.hurt_feedback.color.a >= 0.14
		and hud.vitals.warning and not hud.vitals.critical)

	player.health.health = max_hp * 0.15
	await _seconds(0.14)
	_check("ClimaxCombatHUD 15% HP escalates to critical vignette and vitals",
		hud.combat_feedback.low_hp_critical and hud.vitals.critical
		and hud.hurt_feedback.visible and hud.hurt_feedback.color.a >= 0.35)

	hud.combat_feedback.set_low_hp_suppressed(true)
	_check("ClimaxCombatHUD set_low_hp_suppressed silences heartbeat immediately",
		not hud.combat_feedback.low_hp and not hud.combat_feedback.heartbeat.playing)
	await _seconds(0.38)
	_check("ClimaxCombatHUD set_low_hp_suppressed fades vignette smoothly to 0",
		hud.combat_feedback.low_health_alpha == 0.0 and not hud.hurt_feedback.visible)
	hud.combat_feedback.set_low_hp_suppressed(false)
	await _seconds(0.06)
	_check("ClimaxCombatHUD unsuppression restores critical feedback",
		hud.combat_feedback.low_hp_critical and hud.combat_feedback.heartbeat.playing)

	hud.settings.reduced_motion = true
	hud.settings.changed.emit()
	_check("ClimaxCombatHUD propagates reduced_motion",
		hud.combat_feedback.reduced_motion and hud.vitals.reduced_motion)

	hud.set_combat_visible(false)
	_check("ClimaxCombatHUD hiding combat silences heartbeat and clears vignette",
		not hud.combat_feedback.low_hp and not hud.combat_feedback.heartbeat.playing
		and not hud.hurt_feedback.visible and hud.hurt_feedback.color.a == 0.0)

	hud.finish()
	hud.queue_free()
	player.queue_free()
	await _frames(2)


func _test_zone_hud_integration() -> void:
	print("== Zone HUD two-stage low-HP integration")
	var zone := ZONE_SCENE.instantiate()
	add_child(zone)
	await _frames(2)
	get_tree().paused = false
	var player := zone.get_node("Player") as Player
	var hud = zone.get_node("HUD")
	_freeze_actor(player)
	for child in zone.get_children():
		if child is Enemy:
			child.set_physics_process(false)
	var max_hp := player.health.max_health
	player.health.shield_points = 0.0
	player.health.health = max_hp * 0.30
	await _seconds(0.06)
	var mat := hud._damage_flash.material as ShaderMaterial
	_check("Zone HUD 30% HP activates warning vignette and vitals",
		hud.low_hp_active() and not hud.combat_feedback.low_hp_critical
		and hud._damage_flash.color.a >= 0.14 and hud._damage_flash.color.a <= 0.35
		and hud._vitals.warning and not hud._vitals.critical
		and float(mat.get_shader_parameter("low_hp_strength")) >= 0.14)

	player.health.health = max_hp * 0.15
	await _seconds(0.14)
	var crit_a: float = hud._damage_flash.color.a
	_check("Zone HUD 15% HP escalates to critical",
		hud.combat_feedback.low_hp_critical and hud._vitals.critical
		and crit_a >= 0.35 and float(mat.get_shader_parameter("critical_strength")) > 0.5)

	player.health.apply_damage(max_hp * 0.05, Hitbox.BodyPart.BODY, null)
	_check("Zone HUD hit during critical blends cleanly <= HURT_FLASH_MAX",
		hud._damage_flash.color.a > crit_a and hud._damage_flash.color.a <= hud.HURT_FLASH_MAX)

	hud.settings.reduced_motion = true
	hud.settings.changed.emit()
	_check("Zone HUD propagates reduced_motion",
		hud.combat_feedback.reduced_motion and hud._vitals.reduced_motion)

	player.health.apply_damage(max_hp * 2.0, Hitbox.BodyPart.BODY, null, {"true_damage": true})
	_check("Zone HUD death clears damage flash, shader params, and heartbeat immediately",
		player.health.is_dead() and hud._damage_flash.color.a == 0.0
		and float(mat.get_shader_parameter("low_hp_strength")) == 0.0
		and float(mat.get_shader_parameter("critical_strength")) == 0.0
		and not hud.combat_feedback.heartbeat.playing)

	zone.queue_free()
	await _frames(2)


func _freeze_actor(player: Player) -> void:
	player.set_physics_process(false)
	player.set_process(false)
	player.dash.set_physics_process(false)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _seconds(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("  [%s] %s" % ["PASS" if ok else "FAIL", label])
