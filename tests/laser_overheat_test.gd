extends Node3D

const LASER_RES := preload("res://weapons/laser/laser.tres")

var checks := 0
var failures := 0
var _sandbox: Node3D


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
	print("%s %s" % ["PASS" if passed else "FAIL", label])


func _reset_sandbox() -> Node3D:
	if is_instance_valid(_sandbox):
		remove_child(_sandbox)
		_sandbox.queue_free()
		await get_tree().process_frame
	_sandbox = Node3D.new()
	_sandbox.name = "Sandbox"
	add_child(_sandbox)
	return _sandbox


func _sync_physics() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame


func _make_camera(parent: Node3D, pos := Vector3(0.0, 1.6, 0.0)) -> Camera3D:
	var cam := Camera3D.new()
	cam.position = pos
	parent.add_child(cam)
	cam.current = true
	return cam


func _make_weapon(parent: Node3D, cam: Camera3D, level := 1, hammers: Array[String] = [], aspect_id := "") -> Weapon:
	var w := Weapon.new()
	w.data = LASER_RES.duplicate(true) as WeaponData
	w.camera = cam
	parent.add_child(w)
	w.set_process(false)
	w.set_weapon_level(level, true)
	if not hammers.is_empty():
		w.set_active_hammers(hammers)
	if not aspect_id.is_empty():
		w.set_aspect(aspect_id, 3)
	return w


func _make_target(parent: Node3D, pos: Vector3, box_size := Vector3(1.0, 1.8, 0.8), max_hp := 5000.0) -> Dictionary:
	var root := Node3D.new()
	root.position = pos
	var health := Health.new()
	health.max_health = max_hp
	health.team = 1
	root.add_child(health)
	var hitbox := Hitbox.new()
	hitbox.body_part = Hitbox.BodyPart.BODY
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = box_size
	shape.shape = box
	hitbox.add_child(shape)
	root.add_child(hitbox)
	parent.add_child(root)
	return {"root": root, "health": health, "hitbox": hitbox}


func _ready() -> void:
	await _test_overheat_lockout_and_recovery()
	await _test_burst_cooling_avoids_lockout()
	await _test_h3_heat_lock_exempts_lockout()
	await _test_laser_slumber_builds_before_overheat()
	await _test_lv5_beam_heat_mul_extends_redline_and_keeps_dps()
	await _test_high_heat_micro_sway_and_hit_stability()
	await _test_hud_panels_and_crosshair_thermal_sync()
	await _test_empty_mag_and_overheat_same_tick()
	await _test_deactivate_clears_thermal_state_and_fx()

	print("laser_overheat_test: %d/%d passed" % [checks - failures, checks])
	get_tree().quit(0 if failures == 0 else 1)


func _test_overheat_lockout_and_recovery() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var target := _make_target(sb, Vector3(0.0, 1.6, -5.0))
	var w := _make_weapon(sb, cam, 1)
	await _sync_physics()

	var vent_audio := ProceduralAudio.generate("laser_overheat_vent")
	check("ProceduralAudio generates non-empty laser_overheat_vent WAV",
		vent_audio != null and vent_audio.data.size() > 1000)

	var shake_peaks: Array[float] = []
	w.shake.connect(func(deg: float, _fov: float, _dur: float): shake_peaks.append(deg))

	w.set_trigger_held(true)
	# 2.5s ramp to heat == 1.0 (50 * 0.05s)
	for _i in 50:
		w._process(0.05)
	check("laser reaches full 1.0 heat at 2.5s without premature overheat",
		is_equal_approx(w.get_beam_heat(), 1.0)
		and not w.is_overheated()
		and w.is_beam_active()
		and w.get_beam_overheat_pressure() < 0.1)

	# Dwell 1.0s at redline (< 1.05s dwell): warning pressure rises, still active
	for _i in 20:
		w._process(0.05)
	check("1.0s redline dwell raises warning pressure close to 1.0 without lockout",
		not w.is_overheated()
		and w.is_beam_active()
		and w.get_beam_overheat_pressure() > 0.90
		and w.get_beam_overheat_pressure() < 1.0)

	# Push past 1.05s redline dwell -> triggers forced OVERHEATED lockout
	w._process(0.06)
	var vent_played := w._handling_voice != null and w._handling_voice.stream == vent_audio
	check("holding past 2.5s ramp + 1.05s redline enters OVERHEATED lockout with vent SFX and shake",
		w.is_overheated()
		and not w.is_beam_active()
		and is_equal_approx(w.get_beam_heat(), 1.0)
		and is_equal_approx(w.get_beam_overheat_pressure(), 1.0)
		and is_equal_approx(w.get_overheat_cooldown_fraction(), 1.0)
		and vent_played
		and shake_peaks.size() > 0 and shake_peaks.back() >= 0.25)

	# During lockout: cannot fire/beam, cannot reload, target takes no damage
	var hp_locked: float = (target.health as Health).health
	w.try_reload()
	check("cannot reload while laser is OVERHEATED", not w.is_reloading() and w.is_overheated())

	w._process(0.8) # Halfway through 1.6s lockout
	check("halfway through 1.6s lockout: beam stays off, target undamaged, heat & pressure drain to ~0.5",
		w.is_overheated()
		and not w.is_beam_active()
		and is_equal_approx((target.health as Health).health, hp_locked)
		and absf(w.get_beam_heat() - 0.5) < 0.03
		and absf(w.get_beam_overheat_pressure() - 0.5) < 0.03
		and absf(w.get_overheat_cooldown_fraction() - 0.5) < 0.03)

	# Complete remaining 0.8s lockout -> returns to IDLE, then next frame can beam again
	w.set_trigger_held(false)
	w._process(0.81)
	check("after 1.6s lockout heat drains to 0.0 and returns to IDLE",
		not w.is_overheated()
		and is_equal_approx(w.get_beam_heat(), 0.0)
		and is_equal_approx(w.get_beam_overheat_pressure(), 0.0)
		and is_equal_approx(w.get_overheat_cooldown_fraction(), 0.0))

	w.set_trigger_held(true)
	w._process(0.1)
	check("laser is immediately fireable after overheat recovery",
		w.is_beam_active() and not w.is_overheated() and (target.health as Health).health < hp_locked)


func _test_burst_cooling_avoids_lockout() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var w := _make_weapon(sb, cam, 1)
	await _sync_physics()

	# Hold 2.9s: reaches 1.0 heat at 2.5s and grazes redline for 0.4s
	w.set_trigger_held(true)
	for _i in 29:
		w._process(0.1)
	var pressure_at_graze := w.get_beam_overheat_pressure()
	check("brief redline graze builds pressure without entering lockout",
		not w.is_overheated() and pressure_at_graze > 0.30 and pressure_at_graze < 0.60)

	# Release trigger for 0.35s -> pressure clears rapidly, heat cools cleanly
	w.set_trigger_held(false)
	w._process(0.35)
	check("releasing trigger rapidly clears overheat pressure and cools beam_heat",
		not w.is_overheated()
		and is_equal_approx(w.get_beam_overheat_pressure(), 0.0)
		and w.get_beam_heat() < 0.82 and w.get_beam_heat() > 0.70)

	# Re-engage for another 0.4s burst -> stays below lockout
	w.set_trigger_held(true)
	for _i in 4:
		w._process(0.1)
	check("burst discipline re-engages beam cleanly without lockout",
		w.is_beam_active() and not w.is_overheated())


func _test_h3_heat_lock_exempts_lockout() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var w := _make_weapon(sb, cam, 1, ["laser_heat_lock"])
	await _sync_physics()

	w.beam_heat = 1.0
	w.set_trigger_held(true)
	for _i in 25: # 2.5s continuous hold at 1.0 heat (> 2.0s)
		w._process(0.1)
	check("H3 laser_heat_lock exempts laser from overheat lockout even after >2.0s at 1.0 heat",
		not w.is_overheated()
		and w.is_beam_active()
		and is_equal_approx(w.get_beam_heat(), 1.0)
		and is_equal_approx(w.get_beam_overheat_pressure(), 0.0))


func _test_laser_slumber_builds_before_overheat() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var target := _make_target(sb, Vector3(0.0, 1.6, -5.0))
	var w := _make_weapon(sb, cam, 1, [], "laser_slumber")
	await _sync_physics()

	w.beam_heat = 0.98
	w.set_trigger_held(true)
	# Hold 0.95s at full heat (< 1.05s overheat dwell)
	for _i in 19:
		w._process(0.05)
	var status := (target.root as Node3D).get_node_or_null("CrystalSlumberStatus") as CrystalSlumberStatus
	check("laser_slumber aspect builds crystallization at full heat before overheat lockout triggers",
		not w.is_overheated()
		and w.is_beam_active()
		and status != null
		and status.progress > 0.45)


func _test_lv5_beam_heat_mul_extends_redline_and_keeps_dps() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var target_l1 := _make_target(sb, Vector3(0.0, 1.6, -5.0), Vector3(1.5, 2.0, 1.0), 10000.0)
	var w_l1 := _make_weapon(sb, cam, 1)
	await _sync_physics()

	# Measure Lv.1 0.5s full-heat DPS and redline overheat time
	w_l1.beam_heat = 1.0
	w_l1.set_trigger_held(true)
	var hp_l1_before: float = (target_l1.health as Health).health
	for _i in 10:
		w_l1._process(0.05)
	var dmg_l1 := hp_l1_before - (target_l1.health as Health).health

	# Now measure Lv.5 (beam_heat_mul = 0.75, damage_mul = 1.34)
	sb = await _reset_sandbox()
	cam = _make_camera(sb)
	var target_l5 := _make_target(sb, Vector3(0.0, 1.6, -5.0), Vector3(1.5, 2.0, 1.0), 10000.0)
	var w_l5 := _make_weapon(sb, cam, 5)
	await _sync_physics()

	w_l5.beam_heat = 1.0
	w_l5.set_trigger_held(true)
	var hp_l5_before: float = (target_l5.health as Health).health
	for _i in 10:
		w_l5._process(0.05)
	var dmg_l5 := hp_l5_before - (target_l5.health as Health).health
	check("Lv.5 preserves exact 1.34x beam DPS scaling",
		absf(dmg_l5 / maxf(dmg_l1, 0.001) - 1.34) < 0.02)

	# Continue holding at Lv.5 past 1.30s total redline (0.50s already elapsed + 0.85s = 1.35s)
	for _i in 17:
		w_l5._process(0.05)
	check("Lv.5 beam_heat_mul (0.75) stays active past 1.30s redline (vs 1.05s at Lv.1)",
		not w_l5.is_overheated() and w_l5.is_beam_active() and w_l5.get_beam_overheat_pressure() > 0.90)

	# Push past 1.40s -> now enters OVERHEATED
	for _i in 3:
		w_l5._process(0.05)
	check("Lv.5 still enters OVERHEATED after extended ~1.40s redline dwell",
		w_l5.is_overheated())


func _test_high_heat_micro_sway_and_hit_stability() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var target := _make_target(sb, Vector3(0.0, 1.6, -5.0), Vector3(0.8, 1.6, 0.6), 5000.0)
	var w := _make_weapon(sb, cam, 1)
	await _sync_physics()

	check("laser idle spread_degrees() is exact 0.0", is_equal_approx(w.spread_degrees(), 0.0))

	w.beam_heat = 0.70
	check("laser spread_degrees() stays 0.0 at 0.70 threshold", is_equal_approx(w.spread_degrees(), 0.0))

	w.beam_heat = 1.0
	var spread_full := w.spread_degrees()
	check("laser spread_degrees() > 0.0 at full heat (high-heat micro-sway active)",
		spread_full > 0.45 and spread_full <= 0.60)

	# Hold for 0.8s at full heat across many sway phases -> beam stays on 5m hitbox every tick
	var all_hits := true
	var end_xs: Array[float] = []
	w.set_trigger_held(true)
	for _i in 16:
		w._process(0.05)
		if not w.is_beam_hitting() or w.get_beam_hit_collider() != target.hitbox:
			all_hits = false
		end_xs.append(w.get_beam_end().x)
	var min_x := end_xs[0]
	var max_x := end_xs[0]
	for x in end_xs:
		min_x = minf(min_x, x)
		max_x = maxf(max_x, x)
	check("high-heat micro-sway visibly shifts beam tip deterministically without missing 5m hitbox",
		all_hits and (max_x - min_x) > 0.02 and (max_x - min_x) < 0.20)


func _test_hud_panels_and_crosshair_thermal_sync() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var w := _make_weapon(sb, cam, 1)
	await _sync_physics()

	var ed_panel := EditorialWeaponPanel.new()
	ed_panel.size = Vector2(280.0, 96.0)
	sb.add_child(ed_panel)
	ed_panel.setup(w)

	var leg_panel := WeaponPanel.new()
	leg_panel.size = Vector2(220.0, 96.0)
	sb.add_child(leg_panel)
	leg_panel.setup(w)

	var crosshair := Crosshair.new()
	crosshair.size = Vector2(128.0, 128.0)
	sb.add_child(crosshair)

	# Warning state: beam_heat = 1.0, pressure = 0.6, not overheated
	w.beam_heat = 1.0
	w.beam_overheat_pressure = 0.6
	ed_panel._sync()
	leg_panel.advance(0.0)
	crosshair.sync_weapon_thermal(w)
	check("EditorialWeaponPanel tracks laser thermal warning state",
		ed_panel._thermal_visible
		and is_equal_approx(ed_panel._thermal_frac, 1.0)
		and is_equal_approx(ed_panel._thermal_warning, 0.6)
		and not ed_panel._overheated)
	check("WeaponPanel tracks laser thermal warning state and warning label",
		leg_panel._thermal_visible
		and is_equal_approx(leg_panel._thermal_frac, 1.0)
		and is_equal_approx(leg_panel._thermal_warning, 0.6)
		and leg_panel._name_label.text.contains("高温预警"))
	check("Crosshair syncs laser thermal warning without overheat",
		not crosshair.overheated
		and is_equal_approx(crosshair.overheat_fraction, 0.0)
		and is_equal_approx(crosshair.thermal_warning, 0.6))

	# Overheated state: trigger lockout and verify panels track beam_heat (not gatling overheat_heat == 0.0)
	w._enter_beam_overheat_lockout()
	w._process(0.4) # 0.4s into 1.6s -> 0.75 remaining
	ed_panel._sync()
	leg_panel.advance(0.0)
	crosshair.sync_weapon_thermal(w)
	check("EditorialWeaponPanel tracks laser beam_heat during OVERHEATED (not gatling 0.0)",
		ed_panel._overheated
		and ed_panel._thermal_visible
		and absf(ed_panel._thermal_frac - 0.75) < 0.03)
	check("WeaponPanel tracks laser beam_heat and 过热冷却 label during OVERHEATED",
		leg_panel._overheated
		and leg_panel._thermal_visible
		and absf(leg_panel._thermal_frac - 0.75) < 0.03
		and leg_panel._name_label.text == "过热冷却")
	check("Crosshair syncs laser overheated state and cooldown arc fraction",
		crosshair.overheated
		and absf(crosshair.overheat_fraction - 0.75) < 0.03)


func _test_empty_mag_and_overheat_same_tick() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var w := _make_weapon(sb, cam, 1)
	await _sync_physics()

	# Exact Codex R1 P1#1 repro: 120 Hz, 36 frames fire, 19 frames release, 420 frames fire ->
	# ammo hits 0 on the exact tick beam_overheat_pressure hits 1.0.
	var dt := 1.0 / 120.0
	w.set_trigger_held(true)
	for _i in 36:
		w._process(dt)
	w.set_trigger_held(false)
	for _i in 19:
		w._process(dt)
	w.set_trigger_held(true)
	for _i in 420:
		w._process(dt)
	check("R1 P1#1: same-tick empty mag + full overheat pressure enters OVERHEATED lockout (not reload)",
		w.ammo == 0
		and w.is_overheated()
		and not w.is_reloading()
		and w._handling_voice != null
		and w._handling_voice.stream == ProceduralAudio.generate("laser_overheat_vent"))

	# Step past the 1.6s overheat lockout -> empty magazine automatically starts reassembly reload.
	w.set_trigger_held(false)
	for _i in 17:
		w._process(0.1)
	check("R1 P1#1: finishing overheat lockout with empty mag automatically starts reload",
		not w.is_overheated() and w.is_reloading() and w.ammo == 0)


func _test_deactivate_clears_thermal_state_and_fx() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var laser := _make_weapon(sb, cam, 1)
	await _sync_physics()

	laser._enter_beam_overheat_lockout()
	var laser_light := laser._view.get_node_or_null("BeamThermalFX/ThermalLight") as OmniLight3D
	check("laser thermal light is visible during OVERHEATED before deactivate()",
		laser_light != null and laser_light.visible and is_equal_approx(laser.get_beam_heat(), 1.0))
	laser.deactivate()
	check("R1 P1#2: laser deactivate() clears beam_heat/pressure and hides view thermal light",
		is_equal_approx(laser.get_beam_heat(), 0.0)
		and is_equal_approx(laser.get_beam_overheat_pressure(), 0.0)
		and not laser.is_overheated()
		and laser_light != null and not laser_light.visible)

	var gatling := Weapon.new()
	gatling.data = (preload("res://weapons/gatling/gatling.tres") as WeaponData).duplicate(true)
	gatling.camera = cam
	sb.add_child(gatling)
	await _sync_physics()
	gatling.overheat_heat = 1.0
	gatling._state = Weapon.ActionState.OVERHEATED
	gatling._overheat_left = 1.5
	gatling._sync_view_thermal_state()
	var gatling_light := gatling._view.get_node_or_null("BeamThermalFX/ThermalLight") as OmniLight3D
	check("gatling thermal light is visible during OVERHEATED before deactivate()",
		gatling_light != null and gatling_light.visible and is_equal_approx(gatling.overheat_heat, 1.0))
	gatling.deactivate()
	check("R1 P1#2: gatling deactivate() clears overheat_heat and hides view thermal light",
		is_equal_approx(gatling.overheat_heat, 0.0)
		and not gatling.is_overheated()
		and gatling_light != null and not gatling_light.visible)
