extends Node3D
## Behavioral test for Gatling right-click (secondary) spin-up state machine:
## - Right-click accelerates and sustains barrel spin without firing, spending ammo,
##   showing muzzle flash, or building overheat heat.
## - Shared spin_progress enables immediate zero-delay fire when left-click joins.
## - Releasing left-click while keeping right-click stops bullets and holds full spin.
## - Releasing both smoothly coasts down to a full stop.
## - Verifies bracing clearance, wrist IK, crystal charge glow, motor audio loop,
##   crosshair spin indicator, and non-regression for other weapons' secondary modes.

const PLAYER_SCENE := preload("res://actors/player/player.tscn")

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if ok:
		print("PASS %s%s" % [label, " (%s)" % detail if not detail.is_empty() else ""])
	else:
		_failures += 1
		printerr("FAIL %s%s" % [label, " (%s)" % detail if not detail.is_empty() else ""])


func _build_target(pos: Vector3) -> Dictionary:
	var root := Node3D.new()
	root.position = pos
	add_child(root)

	var health := Health.new()
	health.max_health = 500.0
	health.team = 1
	root.add_child(health)

	var hitbox := Hitbox.new()
	hitbox.body_part = Hitbox.BodyPart.BODY
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 2.2, 0.8)
	shape.shape = box
	hitbox.add_child(shape)
	root.add_child(hitbox)

	return {"root": root, "health": health, "hitbox": hitbox}


func _ready() -> void:
	var target := _build_target(Vector3(0.0, 1.5, -10.0))
	var target_health := target["health"] as Health

	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	player.weapon.set_process(false)
	player.melee.set_process(false)
	await get_tree().physics_frame
	await get_tree().process_frame

	var body := player.get_node("ShadowBody") as ProtagonistBody
	var skeleton := body._skeleton as Skeleton3D
	var crosshair := Crosshair.new()
	add_child(crosshair)

	# === 1. Archetype secondary_mode contracts (zero regression for other weapons) ===
	var pistol_data := load("res://weapons/obsidian_pistol/obsidian_pistol.tres") as WeaponData
	var rifle_data := load("res://weapons/rifle/rifle.tres") as WeaponData
	var shotgun_data := load("res://weapons/shotgun/shotgun.tres") as WeaponData
	var laser_data := load("res://weapons/laser/laser.tres") as WeaponData
	var gatling_data := load("res://weapons/gatling/gatling.tres") as WeaponData
	_check("gatling uses SPIN_UP while other weapons keep FAN_HAMMER / ADS",
		gatling_data.secondary_mode == WeaponData.SecondaryMode.SPIN_UP
		and pistol_data.secondary_mode == WeaponData.SecondaryMode.FAN_HAMMER
		and rifle_data.secondary_mode == WeaponData.SecondaryMode.ADS
		and shotgun_data.secondary_mode == WeaponData.SecondaryMode.ADS
		and laser_data.secondary_mode == WeaponData.SecondaryMode.ADS)

	var spin_wav := ProceduralAudio.generate("gatling_spin_loop")
	_check("gatling_spin_loop procedural audio is a looping non-empty WAV",
		spin_wav != null
		and spin_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD
		and spin_wav.get_length() >= 0.35)

	# Equip gatling and aim directly at the target dummy
	player.equip_weapon("gatling", 1)
	player.weapon.set_process(false)
	player._pitch = 0.0
	player._apply_look()
	await get_tree().physics_frame
	await get_tree().process_frame

	var weapon := player.weapon
	var cluster := weapon.get_barrel_cluster()
	var thermal_light := weapon._view.find_child("ThermalLight", true, false) as OmniLight3D
	var thermal_core := weapon._view.find_child("ThermalCore", true, false) as MeshInstance3D

	var counts := {"fired": 0, "gunshot": 0}
	weapon.fired.connect(func() -> void: counts["fired"] = int(counts["fired"]) + 1)
	var on_gunshot := func(_pos: Vector3) -> void: counts["gunshot"] = int(counts["gunshot"]) + 1
	Events.gunshot.connect(on_gunshot)

	var idle_ammo := weapon.ammo
	var idle_spread := weapon.spread_degrees()
	var idle_fov := weapon.fov_for(player.base_fov)
	_check("gatling starts idle with spin_progress=0, can_secondary_spin_up=true, can_ads=false",
		weapon.can_secondary_spin_up()
		and not weapon.can_ads()
		and is_zero_approx(weapon.get_spin_progress())
		and is_zero_approx(weapon.get_barrel_spin_speed())
		and not weapon.is_secondary_spinning()
		and not weapon.is_spin_audio_playing()
		and thermal_light != null and not thermal_light.visible
		and thermal_core != null and not thermal_core.visible)

	# === 2. Right-click spin-up: accelerates & holds max RPM without firing ===
	weapon.set_secondary_spin_held(true)
	weapon._process(0.18)
	var mid_progress := weapon.get_spin_progress()
	var mid_speed := weapon.get_barrel_spin_speed()
	var mid_angle := weapon.get_barrel_spin_angle()
	_check("right-click ramps barrel spin smoothly without spending ammo",
		weapon.is_secondary_spinning()
		and not weapon.aiming
		and mid_progress > 0.25 and mid_progress < 0.50
		and mid_speed > 0.0 and mid_angle > 0.0
		and weapon.ammo == idle_ammo
		and int(counts["fired"]) == 0
		and int(counts["gunshot"]) == 0
		and is_equal_approx(target_health.health, 500.0),
		"p=%.2f w=%.2f" % [mid_progress, mid_speed])

	# Finish spin-up and hold right-click well past spin_up_time (0.55s)
	for _i in range(25):
		weapon._process(0.04)
	var held_angle_a := weapon.get_barrel_spin_angle()
	var held_rot_a := cluster.rotation.z
	weapon._process(0.05)
	var held_angle_b := weapon.get_barrel_spin_angle()
	var held_rot_b := cluster.rotation.z

	var flash_visible := weapon._flash != null and weapon._flash.visible
	_check("sustained right-click holds full RPM while emitting zero bullets/flash/heat",
		weapon.is_spun_up()
		and weapon.is_secondary_spinning()
		and is_equal_approx(weapon.get_barrel_spin_speed(), Weapon.MAX_BARREL_SPIN_RAD_S)
		and held_angle_b > held_angle_a + 0.8
		and not is_equal_approx(held_rot_a, held_rot_b)
		and weapon.ammo == idle_ammo
		and int(counts["fired"]) == 0
		and int(counts["gunshot"]) == 0
		and is_zero_approx(weapon.overheat_heat)
		and not flash_visible
		and is_equal_approx(target_health.health, 500.0),
		"w=%.2f ammo=%d/%d" % [weapon.get_barrel_spin_speed(), weapon.ammo, idle_ammo])

	# Feel, visual crystal charge, audio, crosshair, bracing sightline clearance
	var braced_spread := weapon.spread_degrees()
	var braced_fov := weapon.fov_for(player.base_fov)
	crosshair.sync_weapon_thermal(weapon)
	_check("right-click pre-spin tightens spread, subtly braces FOV, slows move, and lights cool crystal core",
		braced_spread < idle_spread * 0.85
		and braced_fov < idle_fov - 2.0 and braced_fov > 68.0
		and weapon.get_move_speed_scale() < 0.70
		and thermal_light.visible and thermal_light.light_color.b > thermal_light.light_color.r
		and thermal_core.visible
		and weapon.is_spin_audio_playing()
		and is_equal_approx(crosshair.spin_charge, 1.0)
		and crosshair.spin_ready
		and not crosshair.focused,
		"spread=%.2f->%.2f fov=%.1f->%.1f" % [idle_spread, braced_spread, idle_fov, braced_fov])

	# Verify braced hip pose keeps viewmodel strictly below center crosshair & wrist IK converged
	body.pose_arms()
	await get_tree().process_frame
	body.pose_arms()
	var inv_cam := player.view_camera.global_transform.affine_inverse()
	var max_y_cam := -999.0
	for node in weapon._view.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or not mi.visible or mi.mesh == null or mi.name == "Flash":
			continue
		var xf := inv_cam * mi.global_transform
		var box := mi.mesh.get_aabb()
		for k in range(8):
			max_y_cam = maxf(max_y_cam, (xf * box.get_endpoint(k)).y)
	var lg := body.active_left_grip()
	var rg := body.active_right_grip()
	var l_hand := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("LeftHand")).origin)
	var r_hand := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("RightHand")).origin)
	var l_err_mm := l_hand.distance_to(Transform3D(lg.global_basis.orthonormalized(), lg.global_position) * ProtagonistBody.LEFT_PISTOL_WRIST) * 1000.0
	var r_err_mm := r_hand.distance_to(Transform3D(rg.global_basis.orthonormalized(), rg.global_position) * ProtagonistBody.RIGHT_PISTOL_WRIST) * 1000.0
	_check("braced right-click carry pose stays below crosshair and preserves wrist IK (< 8mm)",
		max_y_cam < -0.015 and l_err_mm < 8.0 and r_err_mm < 8.0,
		"max_y=%.1fmm L=%.2fmm R=%.2fmm" % [max_y_cam * 1000.0, l_err_mm, r_err_mm])

	# === 3. Seamless left-click fire takeover from pre-spun state ===
	weapon.set_trigger_held(true)
	weapon._process(0.016)
	_check("pressing left-click while pre-spun fires immediately on the very first frame",
		int(counts["fired"]) == 1
		and int(counts["gunshot"]) == 1
		and weapon.ammo == idle_ammo - 1
		and target_health.health < 500.0
		and weapon.overheat_heat > 0.0,
		"fired=%d ammo=%d hp=%.1f" % [int(counts["fired"]), weapon.ammo, target_health.health])

	# Sustain fire a few rounds
	for _i in range(8):
		weapon._process(0.04)
	var ammo_after_burst := weapon.ammo
	var fired_after_burst := int(counts["fired"])
	var heat_after_burst := weapon.overheat_heat
	var hp_after_burst := target_health.health
	_check("sustained dual-held fire consumes ammo and damages target",
		fired_after_burst >= 4 and ammo_after_burst <= idle_ammo - 4 and hp_after_burst < 450.0,
		"fired=%d ammo=%d heat=%.3f" % [fired_after_burst, ammo_after_burst, heat_after_burst])

	# === 4. Release left-click while keeping right-click: stop bullets, stay spun up ===
	weapon.set_trigger_held(false)
	var angle_before_hold := weapon.get_barrel_spin_angle()
	for _i in range(10):
		weapon._process(0.04)
	var angle_after_hold := weapon.get_barrel_spin_angle()
	_check("releasing left-click while holding right-click stops firing, cools heat, and holds full spin",
		int(counts["fired"]) == fired_after_burst
		and weapon.ammo == ammo_after_burst
		and is_equal_approx(target_health.health, hp_after_burst)
		and weapon.overheat_heat < heat_after_burst
		and weapon.is_spun_up()
		and is_equal_approx(weapon.get_barrel_spin_speed(), Weapon.MAX_BARREL_SPIN_RAD_S)
		and angle_after_hold > angle_before_hold + 5.0,
		"heat=%.3f->%.3f d_angle=%.2f" % [heat_after_burst, weapon.overheat_heat, angle_after_hold - angle_before_hold])

	# Re-pressing left-click fires immediately again with zero re-spin delay
	weapon.set_trigger_held(true)
	weapon._process(0.016)
	_check("re-pressing left-click from held right-click resumes firing immediately",
		int(counts["fired"]) == fired_after_burst + 1 and weapon.ammo == ammo_after_burst - 1)

	# === 5. Release both buttons: smooth inertial coast-down to full stop ===
	weapon.set_trigger_held(false)
	weapon.set_secondary_spin_held(false)
	var angle_release := weapon.get_barrel_spin_angle()
	weapon._process(0.15)
	var speed_coast := weapon.get_barrel_spin_speed()
	var angle_coast := weapon.get_barrel_spin_angle()
	_check("releasing both buttons decelerates smoothly while coasting forward",
		not weapon.is_secondary_spinning()
		and speed_coast > 0.0 and speed_coast < Weapon.MAX_BARREL_SPIN_RAD_S
		and angle_coast > angle_release,
		"w_coast=%.2f" % speed_coast)

	for _i in range(25):
		weapon._process(0.04)
	var angle_stop_a := weapon.get_barrel_spin_angle()
	weapon._process(0.05)
	var angle_stop_b := weapon.get_barrel_spin_angle()
	crosshair.sync_weapon_thermal(weapon)
	_check("full spin-down stops barrels, hides crystal glow, mutes motor audio, and restores FOV/move",
		is_zero_approx(weapon.get_spin_progress())
		and is_zero_approx(weapon.get_barrel_spin_speed())
		and is_equal_approx(angle_stop_a, angle_stop_b)
		and not thermal_light.visible
		and not thermal_core.visible
		and not weapon.is_spin_audio_playing()
		and is_equal_approx(weapon.fov_for(player.base_fov), player.base_fov)
		and is_equal_approx(weapon.get_move_speed_scale(), 1.0)
		and is_zero_approx(crosshair.spin_charge))

	# === 6. Partial pre-spin handoff + dash/reload/overheat guards + weapon switch ===
	var fired_before_partial := int(counts["fired"])
	weapon.set_secondary_spin_held(true)
	weapon._process(0.25) # ~55.6% pre-spun (0.25 / 0.45)
	var partial_p := weapon.get_spin_progress()
	weapon.set_secondary_spin_held(false)
	weapon.set_trigger_held(true)
	weapon._process(0.25) # finishes remaining ~44.4% and fires immediately
	_check("partial right-click pre-spin carries momentum directly into left-click fire",
		partial_p > 0.45 and partial_p < 0.65 and int(counts["fired"]) > fired_before_partial,
		"partial_p=%.2f fired_delta=%d" % [partial_p, int(counts["fired"]) - fired_before_partial])
	weapon.set_trigger_held(false)
	for _i in range(25):
		weapon._process(0.04)

	# Dash block stops right-click spin-up cleanly
	weapon.set_secondary_spin_held(true)
	weapon._process(0.25)
	var p_before_dash := weapon.get_spin_progress()
	weapon.set_secondary_spin_blocked(true)
	weapon._process(0.20)
	var p_during_dash := weapon.get_spin_progress()
	weapon.set_secondary_spin_blocked(false)
	weapon._process(0.25)
	var p_after_dash := weapon.get_spin_progress()
	_check("dash blocking pauses secondary spin-up and resumes cleanly afterwards",
		p_during_dash < p_before_dash and p_after_dash > p_during_dash,
		"%.2f -> %.2f -> %.2f" % [p_before_dash, p_during_dash, p_after_dash])

	# Reloading overrides secondary spin-up and spins barrels down
	weapon.try_reload()
	weapon._process(0.15)
	_check("reloading overrides right-click pre-spin and decays spin_progress",
		weapon.is_reloading() and not weapon.is_secondary_spinning() and weapon.get_spin_progress() < p_after_dash)
	weapon.complete_reload()

	# Overheat lockout blocks right-click pre-spin and spins barrels down
	weapon.set_secondary_spin_held(true)
	for _i in range(20):
		weapon._process(0.04)
	weapon.overheat_heat = 0.995
	weapon.set_trigger_held(true)
	weapon._process(0.02)
	weapon.set_trigger_held(false)
	var was_overheated := weapon.is_overheated()
	weapon._process(0.20)
	_check("overheat lockout blocks right-click pre-spin and decays spin_progress",
		was_overheated
		and weapon.is_overheated()
		and not weapon.is_secondary_spinning()
		and weapon.get_spin_progress() < 0.70,
		"p=%.2f" % weapon.get_spin_progress())

	# Switching to rifle clears spin audio and restores normal ADS behavior
	player.equip_weapon("rifle", 1)
	player.weapon.set_process(false)
	player.weapon.aiming = true
	_check("switching from gatling to rifle mutes spin audio and keeps rifle ADS intact",
		not player.weapon.can_secondary_spin_up()
		and player.weapon.can_ads()
		and player.weapon.aiming
		and is_equal_approx(player.weapon.fov_for(player.base_fov), rifle_data.ads_fov)
		and not player.weapon.is_spin_audio_playing())

	Events.gunshot.disconnect(on_gunshot)
	crosshair.queue_free()
	(target["root"] as Node3D).queue_free()
	player.queue_free()
	await get_tree().process_frame
	print("GATLING_SPINUP_SECONDARY_TEST: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)
