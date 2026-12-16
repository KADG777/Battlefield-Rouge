extends Node
## Headless verification for 4-realm procedural enemy locomotion & animation upgrades.

var _failures: Array[String] = []
var _passed := 0
var _stage: Node3D


func _ready() -> void:
	_stage = Node3D.new()
	add_child(_stage)
	call_deferred("_run")


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		_passed += 1
		print("  PASS  %s%s" % [label, " (%s)" % detail if not detail.is_empty() else ""])
	else:
		var msg := "%s%s" % [label, " (%s)" % detail if not detail.is_empty() else ""]
		_failures.append(msg)
		push_error("FAIL: " + msg)
		print("  FAIL  " + msg)


func _run() -> void:
	print("== enemy_locomotion_animation_test ==")
	_test_math_guards()
	await _test_fear_hound_gallop()
	await _test_fear_stalker_stride()
	await _test_fear_watcher_reaper_wisp()
	await _test_sorrow_wading_and_emerge()
	await _test_wrath_and_sloth_dynamics()
	if _failures.is_empty():
		print("ALL PASSED (%d checks)" % _passed)
	else:
		print("FAIL (%d failed, %d passed)" % [_failures.size(), _passed])
	get_tree().quit(0 if _failures.is_empty() else 1)


func _test_math_guards() -> void:
	print("-- math & quaternion guards")
	var q_zero := EnemyLocomotionRig.safe_aim_quat(Vector3.ZERO, Vector3.UP)
	_check("safe_aim_quat zero vector returns finite identity", q_zero.is_finite() and q_zero.is_equal_approx(Quaternion.IDENTITY))
	var q_anti := EnemyLocomotionRig.safe_aim_quat(Vector3.UP, Vector3.DOWN)
	_check("safe_aim_quat antiparallel returns finite 180-deg rotation",
		q_anti.is_finite() and (q_anti * Vector3.UP).distance_to(Vector3.DOWN) < 0.01)
	var mid := EnemyLocomotionRig.solve_two_bone_ik(Vector3.ZERO, Vector3(0, 0, -0.5), 0.4, 0.4, Vector3(0, 1, 0))
	_check("solve_two_bone_ik returns finite knee/elbow point", mid.is_finite() and mid.y > 0.1)


func _step_visual(visual: Node, steps: int, dt := 1.0 / 60.0) -> void:
	for _i in steps:
		visual._process(dt)


func _all_bones_finite(skel: Skeleton3D) -> bool:
	for i in skel.get_bone_count():
		var pose := skel.get_bone_global_pose(i)
		if not pose.origin.is_finite() or not pose.basis.is_finite():
			return false
	return true


func _test_fear_hound_gallop() -> void:
	print("-- fear hound (kind == 2) gallop gait")
	var host := CharacterBody3D.new()
	var visual := FearRealmVisual.new()
	visual.configure(2)
	host.add_child(visual)
	_stage.add_child(host)
	await get_tree().process_frame

	host.velocity = Vector3(0.0, 0.0, -8.0)
	var bones := ["LeftHand", "RightHand", "LeftFoot", "RightFoot", "Spine", "Hips", "LeftToe", "RightToe"]
	var min_z := {}
	var max_z := {}
	var min_y := {}
	var max_y := {}
	for b in bones:
		min_z[b] = INF
		max_z[b] = -INF
		min_y[b] = INF
		max_y[b] = -INF

	var all_finite := true
	# 1.5s at 60Hz = 90 steps; sample after brief ramp-in (steps 15..90).
	for step_i in 90:
		visual._process(1.0 / 60.0)
		if not _all_bones_finite(visual.skeleton):
			all_finite = false
		if step_i >= 15:
			for b in bones:
				var idx := visual.skeleton.find_bone(b)
				var p := (visual.model.transform * visual.skeleton.get_bone_global_pose(idx)).origin
				min_z[b] = minf(min_z[b], p.z)
				max_z[b] = maxf(max_z[b], p.z)
				min_y[b] = minf(min_y[b], p.y)
				max_y[b] = maxf(max_y[b], p.y)

	var front_z: float = float(max_z["LeftHand"]) - float(min_z["LeftHand"])
	var hind_z: float = float(max_z["LeftFoot"]) - float(min_z["LeftFoot"])
	var front_y: float = float(max_y["LeftHand"]) - float(min_y["LeftHand"])
	var hind_y: float = float(max_y["LeftFoot"]) - float(min_y["LeftFoot"])
	var spine_y: float = float(max_y["Spine"]) - float(min_y["Spine"])
	var lowest_contact: float = minf(
		minf(float(min_y["LeftHand"]), float(min_y["RightHand"])),
		minf(float(min_y["LeftToe"]), float(min_y["RightToe"]))
	)

	_check("hound front paw Z stride >= 0.25m", front_z >= 0.25, "measured=%.3fm" % front_z)
	_check("hound hind foot Z stride >= 0.25m", hind_z >= 0.25, "measured=%.3fm" % hind_z)
	_check("hound front paw Y lift >= 0.12m", front_y >= 0.12, "measured=%.3fm" % front_y)
	_check("hound hind foot Y lift >= 0.12m", hind_y >= 0.12, "measured=%.3fm" % hind_y)
	_check("hound spine dynamic bounce/arch >= 0.06m", spine_y >= 0.06, "measured=%.3fm" % spine_y)
	_check("hound all bones finite and above ground", all_finite and lowest_contact >= 0.0, "min_y=%.3fm" % lowest_contact)

	# Stop and check smooth crouch windup.
	host.velocity = Vector3.ZERO
	_step_visual(visual, 60)
	var idle_hips_y := visual.skeleton.get_bone_global_pose(visual.skeleton.find_bone("Hips")).origin.y
	visual.set_cast(1.0)
	_step_visual(visual, 10)
	var crouch_hips_y := visual.skeleton.get_bone_global_pose(visual.skeleton.find_bone("Hips")).origin.y
	_check("hound pounce windup crouches hips lower", crouch_hips_y < idle_hips_y - 0.10,
		"idle=%.3f crouch=%.3f" % [idle_hips_y, crouch_hips_y])

	host.queue_free()
	await get_tree().process_frame


func _test_fear_stalker_stride() -> void:
	print("-- fear stalker (kind == 1) jitter removal & real stride")
	var host := CharacterBody3D.new()
	var visual := FearRealmVisual.new()
	visual.configure(1)
	host.add_child(visual)
	_stage.add_child(host)
	await get_tree().process_frame

	host.velocity = Vector3(0.0, 0.0, -4.5)
	var max_abs_x := 0.0
	var foot_min_z := INF
	var foot_max_z := -INF
	var foot_min_y := INF
	var foot_max_y := -INF
	var min_pitch := 0.0
	var all_finite := true

	for step_i in 90:
		visual._process(1.0 / 60.0)
		max_abs_x = maxf(max_abs_x, absf(visual.model.position.x))
		min_pitch = minf(min_pitch, visual.model.rotation.x)
		if not _all_bones_finite(visual.skeleton):
			all_finite = false
		if step_i >= 15:
			var idx := visual.skeleton.find_bone("LeftFoot")
			var p := (visual.model.transform * visual.skeleton.get_bone_global_pose(idx)).origin
			foot_min_z = minf(foot_min_z, p.z)
			foot_max_z = maxf(foot_max_z, p.z)
			foot_min_y = minf(foot_min_y, p.y)
			foot_max_y = maxf(foot_max_y, p.y)

	_check("stalker eliminates high-freq model.position.x jitter", max_abs_x < 0.005, "max_x=%.4fm" % max_abs_x)
	_check("stalker foot Z stride >= 0.25m", (foot_max_z - foot_min_z) >= 0.25, "measured=%.3fm" % (foot_max_z - foot_min_z))
	_check("stalker foot Y lift >= 0.10m", (foot_max_y - foot_min_y) >= 0.10, "measured=%.3fm" % (foot_max_y - foot_min_y))
	_check("stalker leans forward while moving", min_pitch < -0.05, "pitch=%.3frad" % min_pitch)
	_check("stalker bones finite and grounded", all_finite and foot_min_y >= 0.0, "min_y=%.3fm" % foot_min_y)

	host.queue_free()
	await get_tree().process_frame


func _test_fear_watcher_reaper_wisp() -> void:
	print("-- fear watcher, reaper & wisp locomotion")
	# Watcher (kind 0): verify forward glide pitch AND face_crystal stays locked to Head pivot under pitch/bank.
	var w_host := CharacterBody3D.new()
	var watcher := FearRealmVisual.new()
	watcher.configure(0)
	w_host.add_child(watcher)
	_stage.add_child(w_host)
	await get_tree().process_frame
	var head_idx := watcher.skeleton.find_bone("Head")
	var rest_head_w := (watcher.model.global_transform * watcher.skeleton.get_bone_global_pose(head_idx)).origin
	var rest_offset := watcher.face_crystal.global_position - rest_head_w
	for _i in 30:
		w_host.rotation.y += 0.03
		w_host.velocity = -w_host.global_basis.z * 5.0
		watcher._process(1.0 / 60.0)
	var tilted_head_w := (watcher.model.global_transform * watcher.skeleton.get_bone_global_pose(head_idx)).origin
	var expected_crystal := tilted_head_w + watcher.model.global_basis * rest_offset
	var crystal_drift := watcher.face_crystal.global_position.distance_to(expected_crystal)
	_check("watcher pitches forward when gliding", watcher.model.rotation.x < -0.05, "pitch=%.3f" % watcher.model.rotation.x)
	_check("watcher face_crystal stays locked to Head pivot under pitch & bank", crystal_drift < 0.03,
		"drift=%.4fm" % crystal_drift)
	w_host.queue_free()

	# Reaper
	var r_host := CharacterBody3D.new()
	var reaper := FearReaperVisual.new()
	r_host.add_child(reaper)
	_stage.add_child(r_host)
	await get_tree().process_frame
	reaper.play_motion("walk")
	r_host.velocity = Vector3(0.0, 0.0, -2.2)
	_step_visual(reaper, 25)
	var slow_scale := reaper.animation.speed_scale
	r_host.velocity = Vector3(0.0, 0.0, -6.5)
	_step_visual(reaper, 35)
	var fast_clip := reaper.animation.current_animation
	var fast_pitch := reaper.model.rotation.x
	reaper.set_ritual(0.6, true)
	var melee_scythe_z := reaper.scythe.rotation.z
	# Verify repeated per-frame play_motion("idle") during deceleration never ping-pongs/resets clip to 0.
	r_host.velocity = Vector3.ZERO
	reaper.set_ritual(0.0, false)
	var decel_resets := 0
	var prev_pos := reaper.animation.current_animation_position
	var prev_clip := reaper.animation.current_animation
	for _i in 20:
		reaper.play_motion("idle")
		reaper._process(1.0 / 60.0)
		reaper.animation.advance(1.0 / 60.0)
		var cur_clip := reaper.animation.current_animation
		var cur_pos := reaper.animation.current_animation_position
		if cur_clip == prev_clip and cur_pos < prev_pos - 0.01 and prev_pos < reaper.animation.current_animation_length - 0.05:
			decel_resets += 1
		prev_clip = cur_clip
		prev_pos = cur_pos
	_step_visual(reaper, 45)
	_check("reaper switches to sprint/leans forward at 6.5 m/s",
		fast_clip == "run" and fast_pitch < -0.10, "clip=%s pitch=%.3f slow_scale=%.2f" % [fast_clip, fast_pitch, slow_scale])
	_check("reaper raises scythe during melee windup", melee_scythe_z < PI * 0.5 - 0.3, "scythe_z=%.3f" % melee_scythe_z)
	_check("reaper per-frame idle calls during decel do not ping-pong reset animation",
		decel_resets == 0, "resets=%d" % decel_resets)
	_check("reaper returns smoothly to idle when stopped", absf(reaper.model.rotation.x) < 0.05, "rest_pitch=%.3f" % reaper.model.rotation.x)
	r_host.queue_free()

	# Wisp
	var wi_host := CharacterBody3D.new()
	var wisp := FearWispVisual.new()
	wi_host.add_child(wisp)
	_stage.add_child(wi_host)
	await get_tree().process_frame
	wi_host.velocity = Vector3(0.0, 0.0, -6.5)
	for _i in 20:
		wi_host.rotation.y += 0.04
		wisp.advance(1.0 / 60.0, 0.2, false)
	_check("wisp dives forward and banks into turn", wisp.rotation.x < -0.05 and absf(wisp.rotation.z) > 0.03,
		"pitch=%.3f bank=%.3f" % [wisp.rotation.x, wisp.rotation.z])
	wi_host.queue_free()
	await get_tree().process_frame


func _test_sorrow_wading_and_emerge() -> void:
	print("-- sorrow play_motion & wading / emerge")
	# Kind 1 Bell Bearer via play_motion("walk") alone (proves no longer a no-op!)
	var host := CharacterBody3D.new()
	var sorrow := SorrowVisual.new()
	sorrow.configure(1)
	host.add_child(sorrow)
	_stage.add_child(host)
	await get_tree().process_frame

	sorrow.play_motion("walk")
	var foot_min_z := INF
	var foot_max_z := -INF
	var foot_min_y := INF
	var foot_max_y := -INF
	var all_finite := true
	for step_i in 90:
		sorrow._process(1.0 / 60.0)
		if not _all_bones_finite(sorrow.skeleton):
			all_finite = false
		if step_i >= 15:
			var idx := sorrow.skeleton.find_bone("LeftFoot")
			var p := (sorrow.model.transform * sorrow.skeleton.get_bone_global_pose(idx)).origin
			foot_min_z = minf(foot_min_z, p.z)
			foot_max_z = maxf(foot_max_z, p.z)
			foot_min_y = minf(foot_min_y, p.y)
			foot_max_y = maxf(foot_max_y, p.y)

	_check("SorrowVisual.play_motion('walk') drives foot Z stride >= 0.25m",
		(foot_max_z - foot_min_z) >= 0.25, "measured=%.3fm" % (foot_max_z - foot_min_z))
	_check("SorrowVisual.play_motion('walk') drives wading knee/foot Y lift >= 0.10m",
		(foot_max_y - foot_min_y) >= 0.10, "measured=%.3fm" % (foot_max_y - foot_min_y))
	_check("SorrowVisual bones finite and grounded", all_finite and foot_min_y >= 0.0, "min_y=%.3fm" % foot_min_y)
	host.queue_free()

	# Kind 1 Bell Bearer on real SorrowRealmEnemy scene (regalia != null): crystal arms stay tucked inside sleeves.
	var sorrow_scene := preload("res://actors/enemy/sorrow/sorrow_realm_enemy.tscn")
	var reg_host := sorrow_scene.instantiate() as SorrowRealmEnemy
	reg_host.variant = 1
	_stage.add_child(reg_host)
	await get_tree().process_frame
	var reg_sorrow := reg_host.visual
	reg_sorrow.play_motion("walk")
	reg_sorrow.set_cast(1.0)
	_step_visual(reg_sorrow, 35)
	var hand_p := reg_sorrow.skeleton.get_bone_global_pose(reg_sorrow.skeleton.find_bone("LeftHand")).origin
	_check("SorrowVisual with VigilRegalia keeps crystal hands inside sleeve/gauntlet envelope",
		reg_sorrow.regalia != null and hand_p.y <= 0.72 and absf(hand_p.z - (-0.155)) < 0.08,
		"regalia=%s hand=(%.3f,%.3f,%.3f)" % [str(reg_sorrow.regalia != null), hand_p.x, hand_p.y, hand_p.z])
	reg_host.queue_free()

	# Kind 0 Lurker break-water emerge
	var l_host := CharacterBody3D.new()
	var lurker := SorrowVisual.new()
	lurker.configure(0)
	l_host.add_child(lurker)
	_stage.add_child(l_host)
	await get_tree().process_frame
	lurker.set_submerged(true)
	_step_visual(lurker, 30)
	var sub_y := lurker.model.position.y
	lurker.set_submerged(false)
	var peak_hand_y := -INF
	for _i in 25:
		lurker._process(1.0 / 60.0)
		var hy := lurker.skeleton.get_bone_global_pose(lurker.skeleton.find_bone("LeftHand")).origin.y
		peak_hand_y = maxf(peak_hand_y, hy)
	_check("Sorrow lurker emerges upward and lifts arms on break-water",
		lurker.model.position.y > sub_y + 1.0 and peak_hand_y > 0.85,
		"sub_y=%.2f now_y=%.2f peak_hand_y=%.2f" % [sub_y, lurker.model.position.y, peak_hand_y])
	l_host.queue_free()
	await get_tree().process_frame


func _test_wrath_and_sloth_dynamics() -> void:
	print("-- wrath & sloth velocity-matched cadence, banking & idle return")
	# Wrath berserker (kind 2)
	var wr_host := CharacterBody3D.new()
	var wrath := WrathVisual.new()
	wrath.configure(2)
	wr_host.add_child(wrath)
	_stage.add_child(wr_host)
	await get_tree().process_frame
	wrath.play_motion("walk")
	wr_host.velocity = Vector3(0.0, 0.0, -2.5)
	_step_visual(wrath, 25)
	var slow_speed_scale := wrath.animation.speed_scale
	wr_host.velocity = Vector3(0.0, 0.0, -8.5)
	for _i in 35:
		wr_host.rotation.y += 0.035
		wrath._process(1.0 / 60.0)
	var fast_clip := wrath.animation.current_animation
	var fast_speed_scale := wrath.animation.speed_scale
	var fast_bank := wrath.model.rotation.z
	wr_host.velocity = Vector3.ZERO
	var wrath_decel_resets := 0
	var w_prev_pos := wrath.animation.current_animation_position
	var w_prev_clip := wrath.animation.current_animation
	for _i in 20:
		wrath.play_motion("idle")
		wrath._process(1.0 / 60.0)
		wrath.animation.advance(1.0 / 60.0)
		var w_cur_clip := wrath.animation.current_animation
		var w_cur_pos := wrath.animation.current_animation_position
		if w_cur_clip == w_prev_clip and w_cur_pos < w_prev_pos - 0.01 and w_prev_pos < wrath.animation.current_animation_length - 0.05:
			wrath_decel_resets += 1
		w_prev_clip = w_cur_clip
		w_prev_pos = w_cur_pos
	_step_visual(wrath, 45)
	_check("wrath promotes to run & scales cadence at 8.5 m/s",
		fast_clip == "run" and fast_speed_scale > slow_speed_scale,
		"clip=%s slow=%.2f fast=%.2f" % [fast_clip, slow_speed_scale, fast_speed_scale])
	_check("wrath per-frame idle calls during decel do not ping-pong reset animation",
		wrath_decel_resets == 0 and wrath.animation.current_animation == "idle",
		"resets=%d final_clip=%s" % [wrath_decel_resets, wrath.animation.current_animation])
	_check("wrath banks smoothly into turns and settles on stop",
		absf(fast_bank) > 0.05 and absf(wrath.model.rotation.z) < 0.04,
		"turn_bank=%.3f rest_bank=%.3f" % [fast_bank, wrath.model.rotation.z])
	wr_host.queue_free()

	# Sloth Charge Mage + Mire
	var sm_host := CharacterBody3D.new()
	var mage := SlothChargeMageVisual.new()
	sm_host.add_child(mage)
	_stage.add_child(sm_host)
	await get_tree().process_frame
	var rest_tip_y := mage.staff_tip.global_position.y
	mage.set_cast(1.0)
	_step_visual(mage, 15)
	var cast_tip_y := mage.staff_tip.global_position.y
	mage.play_motion("walk")
	sm_host.velocity = Vector3(0.0, 0.0, -4.0)
	_step_visual(mage, 30)
	var mage_speed_scale := mage.animation.speed_scale
	_check("sloth charge mage lifts staff on cast & scales walk cadence",
		cast_tip_y > rest_tip_y + 0.08 and mage_speed_scale > 1.2,
		"tip_dy=%.3f speed_scale=%.2f" % [cast_tip_y - rest_tip_y, mage_speed_scale])
	sm_host.queue_free()

	var mire_host := CharacterBody3D.new()
	var mire := SlothMireVisual.new()
	mire_host.add_child(mire)
	_stage.add_child(mire_host)
	await get_tree().process_frame
	mire.set_windup(1.0)
	_step_visual(mire, 10)
	var windup_rot := mire.skeleton.get_bone_pose_rotation(mire.skeleton.find_bone("RightForeArm"))
	mire.set_windup(0.0)
	_step_visual(mire, 4)
	var throw_rot := mire.skeleton.get_bone_pose_rotation(mire.skeleton.find_bone("RightForeArm"))
	_check("sloth mire whips right forearm on throw release",
		windup_rot.angle_to(throw_rot) > 0.6,
		"delta_rad=%.3f" % windup_rot.angle_to(throw_rot))
	mire_host.queue_free()
	await get_tree().process_frame
