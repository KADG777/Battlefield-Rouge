class_name FearRealmVisual
extends SlothVisual
## The same authored body becomes a hovering needle, stalking predator, or bounding hound.
var face_crystal: MeshInstance3D
var ghost_count := 0
var claws: Array[Node3D] = []
var _claw_sides: Array[float] = []
var _crawler_paw_lift := [0.0, 0.0]

const CRAWLER_NEXT := {
	"Hips": "Spine", "Spine": "Chest", "Chest": "Neck", "Neck": "Head",
	"LeftShoulder": "LeftArm", "LeftArm": "LeftForeArm", "LeftForeArm": "LeftHand",
	"RightShoulder": "RightArm", "RightArm": "RightForeArm", "RightForeArm": "RightHand",
	"LeftUpLeg": "LeftLeg", "LeftLeg": "LeftFoot", "LeftFoot": "LeftToe",
	"RightUpLeg": "RightLeg", "RightLeg": "RightFoot", "RightFoot": "RightToe",
}


func _build() -> void:
	if _built:
		return
	_built = true
	_auto_locomotion = false
	# Convex cooking belongs to room loading, never to a killing shot.
	FearShatter.prepare_templates()
	_crystal = CRYSTAL.duplicate() as ShaderMaterial
	_crystal.set_shader_parameter("base_color", Color(0.115, 0.045, 0.23))
	_crystal.set_shader_parameter("rim_color", Color(0.63, 0.38, 0.95))
	_crystal.set_shader_parameter("emission_color", Color(0.35, 0.12, 0.66))
	_crystal.set_shader_parameter("inner_glow", 0.06)
	_crystal.set_shader_parameter("spec_color", Color(0.43, 0.37, 0.62))
	_crystal.set_shader_parameter("emission_strength", 0.16)
	_crystal.set_shader_parameter("rim_strength", 0.28)
	_crystal.set_shader_parameter("roughness_value", 0.32)
	model = BODY.instantiate() as Node3D
	model.name = "FearCrystalBody"
	add_child(model)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = _crystal
	for node in model.find_children("*", "Skeleton3D", true, false):
		skeleton = node as Skeleton3D
		break
	for node in model.find_children("*", "AnimationPlayer", true, false):
		animation = node as AnimationPlayer
		break
	if animation != null and animation.has_animation("idle"):
		animation.play("idle")
		animation.advance(0.0)
		animation.pause()
	_configure_locomotion()
	_outfit = Node3D.new()
	add_child(_outfit)
	var light := _material(Color(0.56, 0.26, 0.9), 0.3, 0.2)
	light.emission_enabled = true
	light.emission = Color(0.55, 0.2, 0.95)
	light.emission_energy_multiplier = 0.45
	match kind:
		0:
			model.position.y = 0.45
			_pose_scale("Head", Vector3(0.3, 0.3, 0.3))
			for limb in ["LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg"]:
				_pose_scale(limb, Vector3(0.52, 1.2, 0.52))
			face_crystal = _plate(_outfit, Vector3(0, 2.18, -0.05), Vector3(0.26, 0.38, 0.26), light)
		1:
			_pose_scale("Spine", Vector3(0.78, 1.06, 0.78))
			_pose_stalker(0.0, 0.0)
		2:
			_pose_crawler(0.0, 0.0)
			for side in ["LeftHand", "RightHand"]:
				var hand := Node3D.new()
				_outfit.add_child(hand)
				hand.set_meta("bone", skeleton.find_bone(side))
				claws.append(hand)
				_claw_sides.append(-1.0 if side == "LeftHand" else 1.0)
				for finger in 3:
					var claw := _plate(hand, Vector3((finger - 1) * 0.065, -0.03, -0.15), Vector3(0.045, 0.08, 0.38), _crystal)
					claw.rotation.x = -0.4
					var hook := _plate(hand, Vector3((finger - 1) * 0.065, -0.07, -0.29), Vector3(0.035, 0.15, 0.10), light)
					hook.rotation.x = -0.55
	skeleton.force_update_all_bone_transforms()
	_sync_claws()
	FearShatter.prepare_for(self, _crystal)


func _configure_locomotion() -> void:
	match kind:
		0:
			_locomotion.walk_ref_speed = 3.2
			_locomotion.stride_freq = 1.4
			_locomotion.max_pitch = 0.30
			_locomotion.max_bank = 0.24
			_locomotion.bob_height = 0.04
			_locomotion.sway_x = 0.02
		1:
			_locomotion.walk_ref_speed = 3.4
			_locomotion.run_ref_speed = 5.6
			_locomotion.stride_freq = 2.0
			_locomotion.max_pitch = 0.26
			_locomotion.max_bank = 0.22
			_locomotion.bob_height = 0.065
			_locomotion.sway_x = 0.035
		2:
			_locomotion.walk_ref_speed = 4.5
			_locomotion.run_ref_speed = 8.0
			_locomotion.stride_freq = 2.05
			_locomotion.max_pitch = 0.24
			_locomotion.max_bank = 0.28
			_locomotion.bob_height = 0.11
			_locomotion.sway_x = 0.035


func _pose_crawler(phase: float, blend: float) -> void:
	# Bounding / gallop quadruped gait driven by horizontal travel phase + 2-bone IK.
	var speed_amp := lerpf(0.82, 1.16, clampf(_locomotion.smooth_speed / 8.0, 0.0, 1.0))
	var crouch := clampf(_cast, 0.0, 1.0)
	var arch := sin(phase - 0.55) * blend
	var bounce := (0.5 - 0.5 * cos(phase * 2.0 - 0.4)) * 0.12 * blend
	var breath := sin(_locomotion.breath_time * 3.1) * 0.022 * (1.0 - blend * 0.65)
	var lat := sin(phase) * 0.025 * blend

	var hips_pos := Vector3(lat * 0.6, 0.70 + bounce * 0.95 + arch * 0.06 - crouch * 0.17 + breath * 0.5, 0.40 - arch * 0.11 + crouch * 0.12)
	var spine_pos := Vector3(lat * 0.3, 0.67 + bounce * 0.85 + arch * 0.11 - crouch * 0.16 + breath, 0.20 - arch * 0.04 + crouch * 0.07)
	var chest_pos := Vector3(-lat * 0.3, 0.63 + bounce * 0.65 + arch * 0.04 - crouch * 0.18 + breath, -0.02 + arch * 0.05 + crouch * 0.04)
	var neck_pos := Vector3(-lat * 0.15, 0.61 + bounce * 0.30 - arch * 0.03 - crouch * 0.15 + breath * 0.6, -0.24 + arch * 0.05 - crouch * 0.03)
	var head_pos := Vector3(0.0, 0.64 + bounce * 0.18 - arch * 0.04 - crouch * 0.13 + breath * 0.4, -0.41 + arch * 0.04 - crouch * 0.05)

	var points := {
		"Hips": hips_pos,
		"Spine": spine_pos,
		"Chest": chest_pos,
		"Neck": neck_pos,
		"Head": head_pos,
	}

	var front_stride_z := 0.35 * speed_amp * blend
	var front_lift_y := 0.25 * blend
	var hind_stride_z := 0.34 * speed_amp * blend
	var hind_lift_y := 0.22 * blend

	for i in 2:
		var side := "Left" if i == 0 else "Right"
		var sign_x := -1.0 if i == 0 else 1.0
		var lead := 0.35 if i == 0 else -0.35

		# Front limb: gallop pair with subtle lead/trail stagger.
		var f_phase := phase + lead
		var f_fwd := sin(f_phase)
		var f_lift := pow(maxf(0.0, cos(f_phase)), 0.72)
		_crawler_paw_lift[i] = f_lift * blend

		var shoulder_pos := chest_pos + Vector3(sign_x * 0.04, 0.01, -0.01)
		var arm_pos := chest_pos + Vector3(sign_x * 0.20, -0.06, -0.02)
		var hand_y := maxf(0.06, 0.08 + f_lift * front_lift_y + crouch * 0.11)
		var hand_z := -0.14 - f_fwd * front_stride_z - crouch * 0.09
		var hand_x := sign_x * (0.31 + crouch * 0.13 - f_fwd * 0.03 * blend)
		var hand_pos := Vector3(hand_x, hand_y, hand_z)
		var forearm_pos := EnemyLocomotionRig.solve_two_bone_ik(
			arm_pos, hand_pos, 0.33, 0.38, Vector3(sign_x * 0.35, 0.15, 1.0)
		)
		forearm_pos.y = maxf(forearm_pos.y, 0.14)

		points[side + "Shoulder"] = shoulder_pos
		points[side + "Arm"] = arm_pos
		points[side + "ForeArm"] = forearm_pos
		points[side + "Hand"] = hand_pos

		# Hind limb: anti-phase to front paws for canine bounding drive.
		var h_phase := phase + PI - lead
		var h_fwd := sin(h_phase)
		var h_lift := pow(maxf(0.0, cos(h_phase)), 0.72)

		var upleg_pos := hips_pos + Vector3(sign_x * 0.12, 0.0, 0.02)
		var foot_y := maxf(0.05, 0.07 + h_lift * hind_lift_y)
		var foot_z := 0.36 - h_fwd * hind_stride_z + crouch * 0.09
		var foot_x := sign_x * (0.30 + crouch * 0.06)
		var foot_pos := Vector3(foot_x, foot_y, foot_z)
		var knee_pos := EnemyLocomotionRig.solve_two_bone_ik(
			upleg_pos, foot_pos, 0.44, 0.44, Vector3(sign_x * 0.35, 0.22, -1.0)
		)
		knee_pos.y = maxf(knee_pos.y, 0.14)
		var toe_pos := foot_pos + Vector3(0.0, -0.05 + h_lift * 0.06, -0.11 + h_lift * 0.04)
		toe_pos.y = maxf(0.02, toe_pos.y)

		points[side + "UpLeg"] = upleg_pos
		points[side + "Leg"] = knee_pos
		points[side + "Foot"] = foot_pos
		points[side + "Toe"] = toe_pos

	EnemyLocomotionRig.apply_bone_chain(skeleton, points, CRAWLER_NEXT, false)


func _pose_stalker(phase: float, blend: float) -> void:
	# Predatory hunched bipedal lope with real leg IK, wide claw counter-swing, and subtle head cant.
	var speed_amp := lerpf(0.85, 1.15, clampf(_locomotion.smooth_speed / 5.5, 0.0, 1.0))
	var cast_v := clampf(_cast, 0.0, 1.0)
	var breath := sin(_locomotion.breath_time * 2.4) * 0.016 * (1.0 - blend * 0.65)
	var bob := absf(sin(phase)) * 0.075 * blend
	var sway_x := sin(phase) * 0.045 * blend
	var hunch := 0.12 + blend * 0.15 + cast_v * 0.11
	var twist := -sin(phase) * 0.12 * blend

	# Subtle creepy head-only twitch detail (never whole-body horizontal shaking).
	var twitch_wave := sin(_locomotion.breath_time * 13.0) * pow(maxf(0.0, sin(_locomotion.breath_time * 2.7)), 6.0)
	var head_cant_x := sin(_locomotion.breath_time * 1.9) * 0.022 + twitch_wave * 0.032

	var hips_pos := Vector3(sway_x, 0.96 + bob - cast_v * 0.06 + breath * 0.5, -0.02)
	var spine_pos := hips_pos + Vector3(-sway_x * 0.25, 0.18, -0.05 - hunch * 0.18)
	var chest_pos := spine_pos + Vector3(0.0, 0.22, -0.04 - hunch * 0.30)
	var neck_pos := chest_pos + Vector3(0.0, 0.20, -0.03 - hunch * 0.22)
	var head_pos := neck_pos + Vector3(head_cant_x, 0.15, -0.04 - hunch * 0.12)

	var points := {
		"Hips": hips_pos,
		"Spine": spine_pos,
		"Chest": chest_pos,
		"Neck": neck_pos,
		"Head": head_pos,
	}

	var stride_z := 0.34 * speed_amp * blend
	var foot_lift_h := 0.18 * blend
	var arm_swing_z := 0.28 * speed_amp * blend

	for i in 2:
		var side := "Left" if i == 0 else "Right"
		var sign_x := -1.0 if i == 0 else 1.0
		var leg_phase := phase + (0.0 if i == 0 else PI)
		var l_fwd := sin(leg_phase)
		var l_lift := pow(maxf(0.0, cos(leg_phase)), 0.75)

		var upleg_pos := hips_pos + Vector3(sign_x * 0.105, -0.02, 0.01)
		var foot_pos := Vector3(
			sign_x * (0.13 + blend * 0.02),
			maxf(0.06, 0.08 + l_lift * foot_lift_h),
			-l_fwd * stride_z
		)
		var knee_pos := EnemyLocomotionRig.solve_two_bone_ik(
			upleg_pos, foot_pos, 0.52, 0.46, Vector3(sign_x * 0.20, 0.06, -1.0)
		)
		knee_pos.y = maxf(knee_pos.y, 0.14)
		var toe_pos := foot_pos + Vector3(0.0, -0.055 + l_lift * 0.04, -0.11)
		toe_pos.y = maxf(0.02, toe_pos.y)

		points[side + "UpLeg"] = upleg_pos
		points[side + "Leg"] = knee_pos
		points[side + "Foot"] = foot_pos
		points[side + "Toe"] = toe_pos

		# Arms counter-swing wide and clawed, spreading higher during cast/blink telegraph.
		var arm_fwd := -l_fwd
		var sh_z := -sign_x * twist * 0.25
		var shoulder_pos := chest_pos + Vector3(sign_x * 0.05, 0.14, sh_z)
		var arm_pos := chest_pos + Vector3(sign_x * 0.21, 0.12, 0.02 + sh_z)
		var hand_pos := Vector3(
			sign_x * (0.34 + cast_v * 0.16 + blend * 0.05),
			1.04 - hunch * 0.15 + cast_v * 0.26 + maxf(0.0, arm_fwd) * 0.14 * blend,
			-0.20 - arm_fwd * arm_swing_z - cast_v * 0.18
		)
		var forearm_pos := EnemyLocomotionRig.solve_two_bone_ik(
			arm_pos, hand_pos, 0.26, 0.29, Vector3(sign_x * 0.45, -0.10, 1.0)
		)

		points[side + "Shoulder"] = shoulder_pos
		points[side + "Arm"] = arm_pos
		points[side + "ForeArm"] = forearm_pos
		points[side + "Hand"] = hand_pos

	EnemyLocomotionRig.apply_bone_chain(skeleton, points, CRAWLER_NEXT, false)


func _pose_watcher(blend: float) -> void:
	var cast_v := clampf(_cast, 0.0, 1.0)
	var drift := sin(_locomotion.breath_time * 1.8) * 0.04
	var trail_z := blend * 0.26
	var head_idx := skeleton.find_bone("Head")
	if head_idx >= 0:
		var rest_q := skeleton.get_bone_rest(head_idx).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(head_idx, rest_q * Quaternion.from_euler(Vector3(cast_v * 0.24, 0.0, drift * 0.5)))
	for i in 2:
		var side := "Left" if i == 0 else "Right"
		var sign_x := -1.0 if i == 0 else 1.0
		var arm_idx := skeleton.find_bone(side + "Arm")
		if arm_idx >= 0:
			var rest_q := skeleton.get_bone_rest(arm_idx).basis.get_rotation_quaternion()
			var spread := Quaternion.from_euler(Vector3(
				-cast_v * 0.55 + blend * 0.28 + drift,
				0.0,
				sign_x * (-0.18 - cast_v * 0.65 - blend * 0.15)
			))
			skeleton.set_bone_pose_rotation(arm_idx, rest_q * spread)
		var leg_idx := skeleton.find_bone(side + "UpLeg")
		if leg_idx >= 0:
			var rest_q := skeleton.get_bone_rest(leg_idx).basis.get_rotation_quaternion()
			var sweep := Quaternion.from_euler(Vector3(trail_z + sin(_locomotion.breath_time * 1.5 + float(i) * PI) * 0.05, 0.0, 0.0))
			skeleton.set_bone_pose_rotation(leg_idx, rest_q * sweep)
	skeleton.force_update_all_bone_transforms()


func _sync_claws() -> void:
	for i in claws.size():
		var hand := claws[i]
		var bone_idx := int(hand.get_meta("bone"))
		if bone_idx < 0:
			continue
		var bone_pose := model.transform * skeleton.get_bone_global_pose(bone_idx)
		hand.position = bone_pose.origin
		var lift: float = _crawler_paw_lift[i] if i < _crawler_paw_lift.size() else 0.0
		var pitch := -0.18 + lift * 0.52 - _cast * 0.28
		var yaw := _claw_sides[i] * (-0.08 - _cast * 0.18) if i < _claw_sides.size() else 0.0
		hand.basis = model.basis * Basis.from_euler(Vector3(pitch, yaw, 0.0))


func _pose_scale(bone_name: String, value: Vector3) -> void:
	var bone := skeleton.find_bone(bone_name)
	if bone >= 0:
		skeleton.set_bone_pose_scale(bone, value)


func _pose_rotation(bone_name: String, value: Vector3) -> void:
	var bone := skeleton.find_bone(bone_name)
	if bone >= 0:
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone) * Quaternion.from_euler(value))


func set_cast(amount: float) -> void:
	_cast = clampf(amount, 0.0, 1.0)
	if _crystal != null:
		_crystal.set_shader_parameter("rim_strength", 0.25 + _cast * 0.6)


func play_motion(motion: String) -> void:
	_motion = motion


func _process(delta: float) -> void:
	if _dead:
		return
	var forced_speed := 0.0
	if _motion == "walk":
		forced_speed = _locomotion.walk_ref_speed
	elif _motion == "run":
		forced_speed = _locomotion.run_ref_speed
	var dt := _locomotion.step(get_parent() as Node3D, delta, forced_speed)
	if dt <= 0.0:
		return
	_time += dt
	match kind:
		0:
			var hover_delta := sin(_locomotion.breath_time * 1.4) * 0.07 + _cast * 0.14
			model.position = Vector3(_locomotion.sway_lat, 0.45 + hover_delta, 0.0)
			model.rotation = Vector3(
				_locomotion.pitch_rad * 1.15 + _locomotion.recoil_pitch + _cast * 0.14,
				sin(_locomotion.breath_time * 0.9) * 0.05,
				_locomotion.bank_rad
			)
			_outfit.position = Vector3(_locomotion.sway_lat, hover_delta, 0.0)
			_outfit.rotation = model.rotation
			_pose_watcher(_locomotion.move_blend)
		1:
			model.position = Vector3.ZERO
			model.rotation = Vector3(
				_locomotion.pitch_rad * 0.85 + _locomotion.recoil_pitch,
				0.0,
				_locomotion.bank_rad
			)
			_pose_stalker(_locomotion.gait_phase, _locomotion.move_blend)
		2:
			model.position = Vector3(_locomotion.sway_lat * 0.5, 0.0, 0.0)
			model.rotation = Vector3(
				_locomotion.pitch_rad * 0.55 + _locomotion.recoil_pitch,
				_locomotion.yaw_twist * 0.5,
				_locomotion.bank_rad
			)
			_pose_crawler(_locomotion.gait_phase, _locomotion.move_blend)
			_sync_claws()


func spawn_ghost() -> void:
	if _dead:
		return
	ghost_count += 1
	var ghost := BODY.instantiate() as Node3D
	get_parent().get_parent().add_child(ghost)
	ghost.global_transform = model.global_transform
	for node in ghost.find_children("*", "AnimationPlayer", true, false):
		(node as AnimationPlayer).pause()
		(node as AnimationPlayer).active = false
	var copy := ghost.find_child("Skeleton3D", true, false) as Skeleton3D
	for bone in skeleton.get_bone_count():
		copy.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone))
		copy.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone))
		copy.set_bone_pose_scale(bone, skeleton.get_bone_pose_scale(bone))
	copy.force_update_all_bone_transforms()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.57, 0.25, 0.95, 0.28)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for child in ghost.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).material_override = material
	var tween := ghost.create_tween()
	tween.tween_property(material, "albedo_color:a", 0.0, 0.5)
	tween.tween_callback(ghost.queue_free)


func die(point := Vector3.INF, direction := Vector3.FORWARD) -> void:
	if _dead:
		return
	_dead = true
	var burst := FearShatter.take(self, _crystal)
	get_parent().get_parent().add_child(burst)
	burst.build(self, global_position + Vector3.UP if point == Vector3.INF else point, direction)
	model.hide()
	_outfit.hide()
