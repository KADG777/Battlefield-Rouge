extends Node3D

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const SORROW_ENEMY_SCENE := preload("res://actors/enemy/sorrow/sorrow_realm_enemy.tscn")
const ENEMY_SCENE := preload("res://actors/enemy/enemy.tscn")

var _failed := 0
var _passed := 0


func _ready() -> void:
	await _run()
	print("SORROW AMBUSH & HURT FEEDBACK: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		_passed += 1
		print("  [ok] %s" % label)
	else:
		_failed += 1
		print("  [FAIL] %s%s" % [label, " (%s)" % detail if detail != "" else ""])


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _wait_hurt_grace(health: Health) -> void:
	var guard := 0
	while health.hurt_invulnerable and guard < 120:
		await get_tree().physics_frame
		guard += 1


func _make_floor() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = CollisionLayers.NONE
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(shape)
	add_child(body)
	return body


func _wav_peak(wav: AudioStreamWAV) -> int:
	var peak := 0
	for i in range(0, wav.data.size() - 1, 2):
		var s := wav.data.decode_s16(i)
		peak = maxi(peak, absi(s))
	return peak


func _run() -> void:
	_make_floor()
	await _frames(2)

	await _test_audio_streams()
	await _test_sorrow_ambush_fairness()
	await _test_elite_blink_telegraph()
	await _test_directional_indicator()
	await _test_hurt_feedback_and_vitals_and_camera()
	await _test_low_hp_alert_audio()


func _test_audio_streams() -> void:
	print("== audio streams")
	for kind in ["player_hurt", "player_hurt_heavy", "low_hp_alert", "elite_blink"]:
		var wav := ProceduralAudio.generate(kind)
		var peak := _wav_peak(wav)
		_check("ProceduralAudio '%s' is audible (peak=%d)" % [kind, peak],
			wav.data.size() > 1000 and peak > 6000)
	for skind: StringName in [&"corroder_dive", &"corroder_emerge"]:
		var swav := SorrowSoundBank.get_sound(skind)
		var speak := _wav_peak(swav)
		_check("SorrowSoundBank '%s' is audible (peak=%d)" % [skind, speak],
			swav.data.size() > 1000 and speak > 4000)


func _test_sorrow_ambush_fairness() -> void:
	print("== sorrow corroder ambush fairness")
	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector3(0.0, 0.1, 0.0)
	player.rotation = Vector3.ZERO
	add_child(player)
	player.set_physics_process(false)

	var corroder := SORROW_ENEMY_SCENE.instantiate() as SorrowRealmEnemy
	corroder.variant = 0
	corroder.position = Vector3(0.0, 0.1, -8.0)
	add_child(corroder)
	corroder.setup(player, [])

	var warnings := {"started": 0, "cleared": 0, "last_pos": Vector3.ZERO}
	var on_warn := func(src: Node3D, pos: Vector3, _dur: float, _col: Color) -> void:
		if src == corroder:
			warnings["started"] = int(warnings["started"]) + 1
			warnings["last_pos"] = pos
	var on_clear := func(src: Node3D) -> void:
		if src == corroder:
			warnings["cleared"] = int(warnings["cleared"]) + 1
	Events.ambush_warning.connect(on_warn)
	Events.ambush_warning_cleared.connect(on_clear)

	await _frames(2)
	corroder.start_dive()
	_check("start_dive plays spatial dive audio", corroder.ambush_audio_plays >= 1)
	var audio_after_dive := corroder.ambush_audio_plays

	# Advance into pre-emerge window (~0.80s -> action_left ~0.30s <= 0.40s)
	await _frames(50)
	_check("pre-emerge telegraph emits ambush warning before resurface",
		int(warnings["started"]) >= 1 and corroder.dives == 0,
		"started=%d dives=%d" % [warnings["started"], corroder.dives])
	_check("pre-emerge telegraph plays surge audio before resurface",
		corroder.ambush_audio_plays > audio_after_dive)

	# Finish dive and resurface
	for _i in 30:
		await get_tree().physics_frame
		if corroder.dives >= 1:
			break
	var dist := Vector2(corroder.global_position.x - player.global_position.x,
		corroder.global_position.z - player.global_position.z).length()
	_check("resurface keeps fair distance >= 4.2m behind player (%.2fm)" % dist,
		corroder.dives == 1 and dist >= 4.2 and corroder.global_position.z > player.global_position.z)
	_check("resurface extends spit windup >= 0.85s (%.2fs)" % corroder.action_left,
		corroder.action == 2 and corroder.action_left >= 0.85)
	_check("resurface spawns luminous charge halo", is_instance_valid(corroder._cast_halo))

	# Spit clears ambush warning
	var cleared_before := int(warnings["cleared"])
	corroder.spit()
	_check("spit clears ambush warning", int(warnings["cleared"]) > cleared_before)

	# Fear deprivation: warnings_enabled = false still plays spatial audio on resurface
	corroder.warnings_enabled = false
	var warn_before := int(warnings["started"])
	var audio_before := corroder.ambush_audio_plays
	corroder.resurface()
	_check("warnings_enabled=false suppresses HUD ambush arc while keeping breach audio",
		int(warnings["started"]) == warn_before and corroder.ambush_audio_plays > audio_before)

	Events.ambush_warning.disconnect(on_warn)
	Events.ambush_warning_cleared.disconnect(on_clear)
	corroder.queue_free()
	player.queue_free()
	await _frames(3)


func _test_elite_blink_telegraph() -> void:
	print("== elite blink telegraph")
	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector3(0.0, 0.1, 0.0)
	player.rotation = Vector3.ZERO
	add_child(player)
	player.set_physics_process(false)

	var elite := ENEMY_SCENE.instantiate() as Enemy
	elite.position = Vector3(0.0, 0.1, 5.0) # behind player
	add_child(elite)
	elite.setup(player, [])
	elite.apply_elite(0.65, 1.0, 1.0, &"blink")
	elite.set_physics_process(false)
	await _frames(2)

	var got_warn := {"count": 0}
	var cb := func(src: Node3D, _p: Vector3, _d: float, _c: Color) -> void:
		if src == elite:
			got_warn["count"] = int(got_warn["count"]) + 1
	Events.ambush_warning.connect(cb)
	var blinked := elite.try_elite_blink()
	_check("blink elite executes lateral blink with spatial audio",
		blinked and elite.get_node_or_null("EliteBlinkAudio") != null)
	_check("off-screen elite blink emits ambush warning", int(got_warn["count"]) >= 1)
	Events.ambush_warning.disconnect(cb)
	elite.queue_free()
	player.queue_free()
	await _frames(3)


func _test_directional_indicator() -> void:
	print("== directional damage & ambush indicator")
	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector3.ZERO
	player.rotation = Vector3.ZERO
	add_child(player)
	player.set_physics_process(false)

	var indicator := DirectionalDamageIndicator.new()
	indicator.size = Vector2(1280, 720)
	add_child(indicator)
	indicator.setup(player)
	await _frames(2)

	# 4 cardinal directions
	var cases := [
		["front", Vector3(0, 0, -6), 0.0],
		["right", Vector3(6, 0, 0), PI * 0.5],
		["left", Vector3(-6, 0, 0), -PI * 0.5],
		["behind", Vector3(0, 0, 6), PI],
	]
	for c in cases:
		indicator.clear()
		var src := Node3D.new()
		add_child(src)
		src.global_position = c[1]
		indicator.add_hit(src, 15.0)
		var ang := indicator.entry_angle(0)
		var expected: float = c[2]
		var err := absf(wrapf(ang - expected, -PI, PI))
		_check("bearing for %s accurate (got %.1f deg)" % [c[0], rad_to_deg(ang)],
			indicator.entry_count() == 1 and err <= deg_to_rad(8.0))
		src.queue_free()

	# Dynamic yaw rotation updates bearing live
	indicator.clear()
	var back_src := Node3D.new()
	add_child(back_src)
	back_src.global_position = Vector3(0, 0, 6)
	indicator.add_hit(back_src, 25.0)
	player.rotation.y = PI # turn around to face +Z
	var turned_ang := indicator.entry_angle(0)
	_check("turning to face behind-attacker moves arc to straight ahead (%.1f deg)" % rad_to_deg(turned_ang),
		absf(turned_ang) <= deg_to_rad(8.0))
	player.rotation.y = 0.0

	# Multi-source concurrent tracking
	indicator.clear()
	var s_left := Node3D.new()
	var s_right := Node3D.new()
	add_child(s_left)
	add_child(s_right)
	s_left.global_position = Vector3(-6, 0, 0)
	s_right.global_position = Vector3(6, 0, 0)
	indicator.add_hit(s_left, 10.0)
	indicator.add_hit(s_right, 28.0)
	indicator.add_hit(back_src, 14.0)
	_check("tracks 3 simultaneous directional damage arcs", indicator.entry_count() == 3)

	# Null source never crashes or mispoints; untargeted pulse works
	indicator.clear()
	indicator.add_hit(null, 15.0)
	_check("null source adds zero directional entries", indicator.entry_count() == 0)
	indicator.add_untargeted_hit(18.0)
	_check("untargeted hit triggers omni pulse without fake bearing",
		indicator.entry_count() == 0 and indicator.omni_pulse_alpha() > 0.35)

	# Off-screen ambush arc shows behind, hides when facing attacker
	indicator.clear()
	indicator.add_ambush_warning(back_src, back_src.global_position, 2.0)
	await _frames(2)
	_check("ambush warning visible when attacker is behind", indicator.visible_ambush_count() == 1)
	player.rotation.y = PI
	await _frames(2)
	_check("ambush warning hides once player turns to face attacker", indicator.visible_ambush_count() == 0)
	player.rotation.y = 0.0
	await _frames(2)
	indicator.clear_ambush_warning(back_src)
	_check("clear_ambush_warning removes entry cleanly", indicator.ambush_count() == 0)

	# Fear deprivation suppresses warnings
	indicator.add_hit(s_left, 15.0)
	indicator.add_ambush_warning(back_src, back_src.global_position, 2.0)
	player.realm_effects.warnings_enabled = false
	await _frames(2)
	_check("warnings_enabled=false clears active arcs & ambush warnings",
		indicator.entry_count() == 0 and indicator.ambush_count() == 0)

	for n in [back_src, s_left, s_right, indicator, player]:
		n.queue_free()
	await _frames(3)


func _test_hurt_feedback_and_vitals_and_camera() -> void:
	print("== hurt vignette, vitals ghost bar, and directional camera kick")
	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector3.ZERO
	player.rotation = Vector3.ZERO
	add_child(player)
	player.set_physics_process(false)

	var hurt := RealmHurtFeedback.new()
	hurt.health = player.health
	add_child(hurt)

	var vitals := Vitals.new()
	vitals.size = Vector2(456, 78)
	add_child(vitals)
	vitals.setup(player)
	await _frames(2)

	var aim_before := (player.get_node("Head/Camera3D") as Camera3D).global_transform
	var left_src := Node3D.new()
	var right_src := Node3D.new()
	var back_src := Node3D.new()
	add_child(left_src)
	add_child(right_src)
	add_child(back_src)
	left_src.global_position = Vector3(-5, 0, 0)
	right_src.global_position = Vector3(5, 0, 0)
	back_src.global_position = Vector3(0, 0, 5)

	# Left hit -> right roll (-Z), strong vignette peak, impact flash, vitals flash + trail
	player.health.apply_damage(18.0, Hitbox.BodyPart.BODY, left_src)
	vitals.advance(0.016)
	var kick_left := player.hurt_kick_euler()
	_check("left hit rolls camera right (-Z) (%.2f deg)" % kick_left.z, kick_left.z < -1.0)
	_check("RealmHurtFeedback peak significantly above old 0.30 baseline (%.2f)" % hurt.color.a,
		hurt.color.a >= 0.65)
	_check("RealmHurtFeedback instant impact_flash fires (%.2f)" % hurt.impact_flash_strength,
		hurt.impact_flash_strength >= 0.60)
	_check("Vitals hurt flash and horizontal shake trigger",
		vitals.hurt_flash >= 0.75 and vitals.delayed_health > vitals.displayed_health)

	# Right hit -> left roll (+Z)
	await _wait_hurt_grace(player.health)
	player.health.apply_damage(18.0, Hitbox.BodyPart.BODY, right_src)
	var kick_right := player.hurt_kick_euler()
	_check("right hit rolls camera left (+Z) (%.2f deg)" % kick_right.z, kick_right.z > 1.0)

	# Backstab hit -> downward pitch (-X)
	await _wait_hurt_grace(player.health)
	player.health.apply_damage(18.0, Hitbox.BodyPart.BODY, back_src)
	var kick_back := player.hurt_kick_euler()
	_check("behind hit jolts pitch forward (-X) (%.2f deg)" % kick_back.x, kick_back.x < -0.5)

	# Settle cleanly back to identity & drain ghost bar
	await get_tree().create_timer(1.05).timeout
	await get_tree().process_frame
	_check("view_camera settles cleanly to identity with zero drift",
		player.view_camera.transform.is_equal_approx(Transform3D.IDENTITY))
	_check("aim camera untouched by directional hurt kick",
		(player.get_node("Head/Camera3D") as Camera3D).global_transform.is_equal_approx(aim_before))
	_check("RealmHurtFeedback fades cleanly back to invisible",
		hurt.color.a <= 0.01 and hurt.impact_flash_strength <= 0.01 and not hurt.visible)
	_check("Vitals ghost trail drains smoothly to current HP",
		is_equal_approx(vitals.delayed_health, vitals.displayed_health) and vitals.hurt_flash <= 0.01)

	# Reduced motion dampens kick and impact flash
	player.reduced_motion = true
	hurt.reduced_motion = true
	player.health.apply_damage(15.0, Hitbox.BodyPart.BODY, left_src)
	_check("reduced_motion dampens camera kick and impact flash",
		absf(player.hurt_kick_euler().z) < 1.5 and hurt.impact_flash_strength < 0.55)

	# Clear / death leaves zero residual
	hurt.clear()
	_check("RealmHurtFeedback clear leaves zero residual",
		hurt.color.a == 0.0 and hurt.impact_flash_strength == 0.0 and not hurt.visible)

	for n in [left_src, right_src, back_src, hurt, vitals, player]:
		n.queue_free()
	await _frames(3)


func _test_low_hp_alert_audio() -> void:
	print("== low-HP threshold alert audio")
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)

	var cfl := CombatFeedbackLayer.new()
	add_child(cfl)
	cfl.setup(player, {"immediate_hurt": true})
	await _frames(2)

	_check("no low-HP alert at full HP", cfl.low_hp_alert_plays == 0)
	player.health.apply_damage(75.0, Hitbox.BodyPart.BODY, null) # drops to 25% <= 30%
	await _frames(3)
	_check("dropping below 30% triggers low-HP crystal alert once", cfl.low_hp_alert_plays == 1)

	await _wait_hurt_grace(player.health)
	player.health.apply_damage(5.0, Hitbox.BodyPart.BODY, null) # still below 30%
	await _frames(3)
	_check("repeated damage below 30% does not spam low-HP alert", cfl.low_hp_alert_plays == 1)

	# Heal above 42% rearm line, expire cooldown and hurt grace, drop again -> triggers second time
	player.health.health = 60.0
	cfl._low_hp_alert_cooldown = 0.0
	await _wait_hurt_grace(player.health)
	await _frames(2)
	player.health.apply_damage(35.0, Hitbox.BodyPart.BODY, null)
	await _frames(3)
	_check("healing above rearm threshold rearms low-HP alert", cfl.low_hp_alert_plays == 2)

	cfl.queue_free()
	player.queue_free()
	await _frames(3)
