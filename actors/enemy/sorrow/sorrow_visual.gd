class_name SorrowVisual
extends SlothVisual
const Regalia := preload("res://actors/enemy/sorrow/vigil_regalia.gd")
const WADE_NEXT := {
	"Hips": "Spine", "Spine": "Chest", "Chest": "Neck", "Neck": "Head",
	"LeftShoulder": "LeftArm", "LeftArm": "LeftForeArm", "LeftForeArm": "LeftHand",
	"RightShoulder": "RightArm", "RightArm": "RightForeArm", "RightForeArm": "RightHand",
	"LeftUpLeg": "LeftLeg", "LeftLeg": "LeftFoot", "LeftFoot": "LeftToe",
	"RightUpLeg": "RightLeg", "RightLeg": "RightFoot", "RightFoot": "RightToe",
}

var regalia: Regalia
var quiet := false
var submerged := false
var immersion := 0.0
var drops: Node3D
var _drop_nodes: Array[MeshInstance3D] = []
var _drop_lifetime := 1.5
var _emerge_pulse := 0.0
var _was_submerged := false
var _cast_recoil := 0.0


func _build() -> void:
	if _built:
		return
	_built = true
	_auto_locomotion = false
	_crystal = CRYSTAL.duplicate() as ShaderMaterial
	_crystal.set_shader_parameter("base_color", Color(0.015, 0.14, 0.22))
	_crystal.set_shader_parameter("emission_color", Color(0.04, 0.48, 0.72))
	_crystal.set_shader_parameter("rim_color", Color(0.2, 0.7, 0.95))
	_crystal.set_shader_parameter("roughness_value", 0.15)
	_crystal.set_shader_parameter("inner_glow", 0.07)
	model = BODY.instantiate() as Node3D
	add_child(model)
	for child in model.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).material_override = _crystal
	for child in model.find_children("*", "Skeleton3D", true, false):
		skeleton = child as Skeleton3D
		break
	for child in model.find_children("*", "AnimationPlayer", true, false):
		animation = child as AnimationPlayer
		EnemyLocomotionRig.prepare_looping_library(animation, ["idle", "walk", "run"])
		animation.stop()
		animation.process_mode = Node.PROCESS_MODE_DISABLED
		break
	_configure_locomotion()
	_outfit = Node3D.new()
	add_child(_outfit)
	_metal = _material(Color(0.12, 0.28, 0.34), 0.6, 0.22)
	_dark = _material(Color(0.015, 0.05, 0.07), 0.4, 0.18)
	_light = _material(Color(0.16, 0.65, 0.83), 0.3, 0.16)
	_light.emission_enabled = true
	_light.emission = Color(0.08, 0.45, 0.65)
	_light.emission_energy_multiplier = 0.5
	if kind == 0:
		for child in model.find_children("*", "MeshInstance3D", true, false):
			var label := String(child.name).to_lower()
			if "thigh" in label or "shin" in label or "hips" in label:
				child.hide()
		model.position.y = -0.35
		var pool := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.55
		mesh.bottom_radius = 0.9
		mesh.height = 0.12
		mesh.radial_segments = 9
		pool.mesh = mesh
		pool.material_override = _crystal
		pool.position.y = 0.18
		_outfit.add_child(pool)
		var melt := MeshInstance3D.new()
		var taper := CylinderMesh.new()
		taper.top_radius = 0.23
		taper.bottom_radius = 0.64
		taper.height = 0.68
		taper.radial_segments = 7
		melt.mesh = taper
		melt.material_override = _crystal
		melt.position.y = 0.45
		_outfit.add_child(melt)
		_pose_arms(false)
	elif kind == 1:
		_pose_arms(false)
		_place_bone("Head", Vector3(0, 1.21, -0.35))
		_place_bone("Neck", Vector3(0, 1.25, -0.05))
	else:
		_pose_kneeling(0.0, 0.0, true)
		model.position.y = 0.45
		_drops()
	var actor := get_parent() as Enemy
	if kind in [1, 2] and actor != null and not actor.is_boss:
		regalia = Regalia.new()
		_outfit.add_child(regalia)
		regalia.build(kind == 1)
		_outfit.transform = model.transform
	skeleton.force_update_all_bone_transforms()
	_update_bones()
	SorrowShatter.prepare_for(self, _crystal)


func _configure_locomotion() -> void:
	_locomotion.walk_ref_speed = 2.8
	_locomotion.run_ref_speed = 5.2
	_locomotion.run_threshold = 4.6
	_locomotion.stride_freq = 1.85
	_locomotion.max_pitch = 0.22
	_locomotion.max_bank = 0.20
	_locomotion.bob_height = 0.055
	_locomotion.sway_x = 0.036
	_locomotion.twist_y = 0.085


func _place_bone(label: String, point: Vector3) -> void:
	var index := skeleton.find_bone(label)
	if index < 0:
		return
	var xf := skeleton.get_bone_global_rest(index)
	xf.origin = point
	skeleton.set_bone_global_pose_override(index, xf, 1.0, true)


func _segment(label: String, next: String, start: Vector3, end: Vector3) -> void:
	var index := skeleton.find_bone(label)
	var next_index := skeleton.find_bone(next)
	if index < 0 or next_index < 0:
		return
	var rest := skeleton.get_bone_global_rest(index)
	var old := skeleton.get_bone_global_rest(next_index).origin - rest.origin
	var turn := EnemyLocomotionRig.safe_aim_quat(old, end - start)
	skeleton.set_bone_global_pose_override(index, Transform3D(Basis(turn) * rest.basis, start), 1.0, true)


func _pose_arms(covered: bool) -> void:
	for prefix in ["Left", "Right"]:
		var side := -1.0 if prefix == "Left" else 1.0
		var shoulder := Vector3(side * 0.2, 1.22 if covered else 1.56, 0.04)
		var elbow := Vector3(side * 0.36, 1.10 if covered else 0.99, -0.29 if covered else 0.0)
		var hand := Vector3(side * 0.075, 1.42, -0.22) if covered else Vector3(side * 0.39, 0.36, 0)
		_segment(prefix + "Arm", prefix + "ForeArm", shoulder, elbow)
		_segment(prefix + "ForeArm", prefix + "Hand", elbow, hand)
		_place_bone(prefix + "Hand", hand)


func _pose_lurker_dynamic(phase: float, blend: float) -> void:
	# Water-parting upper body with break-water emerge lift and cast arm spread.
	var surge := sin(_emerge_pulse * PI)
	var cast_v := clampf(_cast, 0.0, 1.0)
	var breath := sin(_locomotion.breath_time * 1.8) * 0.025
	var sway_x := sin(phase) * 0.055 * blend
	var twist := sin(phase) * 0.14 * blend
	var chest_pos := Vector3(sway_x * 0.5, 1.41 + surge * 0.12 + breath, -0.02 - blend * 0.08 + surge * 0.06)
	var neck_pos := chest_pos + Vector3(0.0, 0.21, 0.02 - blend * 0.05)
	var head_pos := neck_pos + Vector3(0.0, 0.15, -0.03 - cast_v * 0.04)
	_place_bone("Chest", chest_pos)
	_place_bone("Neck", neck_pos)
	_place_bone("Head", head_pos)
	for i in 2:
		var prefix := "Left" if i == 0 else "Right"
		var side := -1.0 if i == 0 else 1.0
		var stroke := sin(phase + (0.0 if i == 0 else PI)) * blend
		var shoulder := chest_pos + Vector3(side * 0.20, 0.14, 0.04 - side * twist * 0.25)
		var hand := Vector3(
			side * (0.38 + surge * 0.34 + cast_v * 0.26 + blend * 0.08),
			0.44 + surge * 0.88 + cast_v * 0.82 + maxf(0.0, stroke) * 0.22 + _cast_recoil * 0.18,
			-0.06 - stroke * 0.32 - surge * 0.28 - cast_v * 0.34
		)
		var elbow := EnemyLocomotionRig.solve_two_bone_ik(
			shoulder, hand, 0.28, 0.32, Vector3(side * 0.65, -0.15, 0.8)
		)
		_segment(prefix + "Arm", prefix + "ForeArm", shoulder, elbow)
		_segment(prefix + "ForeArm", prefix + "Hand", elbow, hand)
		_place_bone(prefix + "Hand", hand)
	skeleton.force_update_all_bone_transforms()


func _pose_bell_wading(phase: float, blend: float) -> void:
	# Heavy water-wading bipedal gait for kind 1 (Bell Bearer), resting cleanly at t=0.
	var cast_v := clampf(_cast, 0.0, 1.0)
	var breath := sin(_locomotion.breath_time * 1.5) * 0.015 * (1.0 - blend * 0.6)
	var bob := absf(sin(phase)) * 0.065 * blend
	var sway_x := sin(phase) * 0.052 * blend
	var twist := -sin(phase) * 0.14 * blend
	var lean_z := blend * 0.11 + cast_v * 0.06 - _cast_recoil * 0.10

	var hips_pos := Vector3(sway_x, 1.006 + bob - cast_v * 0.04 + breath * 0.5, -0.031 - lean_z * 0.2)
	var spine_pos := hips_pos + Vector3(-sway_x * 0.25, 0.179, -0.011 - lean_z * 0.35)
	var chest_pos := spine_pos + Vector3(0.0, 0.229, 0.027 - lean_z * 0.45)
	var neck_pos := Vector3(sway_x * 0.15, 1.25 + bob * 0.6 + breath, -0.05 - lean_z * 0.4)
	var head_pos := Vector3(sway_x * 0.10, 1.21 + bob * 0.4 + cast_v * 0.08 + breath, -0.35 - lean_z * 0.4)

	var points := {
		"Hips": hips_pos,
		"Spine": spine_pos,
		"Chest": chest_pos,
		"Neck": neck_pos,
		"Head": head_pos,
	}

	var stride_z := 0.31 * blend
	var foot_lift := 0.20 * blend

	for i in 2:
		var side := "Left" if i == 0 else "Right"
		var sign_x := -1.0 if i == 0 else 1.0
		var leg_phase := phase + (0.0 if i == 0 else PI)
		var l_fwd := sin(leg_phase)
		var l_lift := pow(maxf(0.0, cos(leg_phase)), 0.72)

		var upleg_pos := hips_pos + Vector3(sign_x * 0.098, 0.066, 0.028)
		var foot_pos := Vector3(
			sign_x * (0.11 + blend * 0.03),
			maxf(0.06, 0.085 + l_lift * foot_lift),
			-l_fwd * stride_z
		)
		var knee_pos := EnemyLocomotionRig.solve_two_bone_ik(
			upleg_pos, foot_pos, 0.535, 0.455, Vector3(sign_x * 0.22, 0.08, -1.0)
		)
		knee_pos.y = maxf(knee_pos.y, 0.14)
		var toe_pos := foot_pos + Vector3(0.0, -0.065 + l_lift * 0.04, -0.11)
		toe_pos.y = maxf(0.02, toe_pos.y)

		points[side + "UpLeg"] = upleg_pos
		points[side + "Leg"] = knee_pos
		points[side + "Foot"] = foot_pos
		points[side + "Toe"] = toe_pos

		# Keep crystal arms tucked inside rigid VigilRegalia sleeves/gauntlets when robed;
		# unrobed variants swing arms freely and raise them forward on cast.
		var shoulder_pos: Vector3
		var arm_pos: Vector3
		var forearm_pos: Vector3
		var hand_pos: Vector3
		if regalia != null:
			var cuff_lift := smoothstep(0.0, 0.9, cast_v) * 0.19
			shoulder_pos = chest_pos + Vector3(sign_x * 0.06, 0.05, -0.02)
			arm_pos = Vector3(sign_x * 0.34, 1.40, -0.055)
			forearm_pos = Vector3(sign_x * 0.40, 0.95 + cuff_lift * 0.45, -0.11)
			hand_pos = Vector3(sign_x * 0.44, 0.48 + cuff_lift, -0.155)
		else:
			var arm_fwd := -l_fwd
			var sh_z := -sign_x * twist * 0.24
			shoulder_pos = chest_pos + Vector3(sign_x * 0.06, 0.06, -0.02 + sh_z)
			arm_pos = chest_pos + Vector3(sign_x * 0.21, 0.01, 0.02 + sh_z)
			hand_pos = Vector3(
				sign_x * (0.39 + cast_v * 0.14),
				0.36 + bob * 0.5 + cast_v * 0.92 + maxf(0.0, arm_fwd) * 0.16 * blend + _cast_recoil * 0.15,
				-arm_fwd * 0.26 * blend - cast_v * 0.42
			)
			forearm_pos = EnemyLocomotionRig.solve_two_bone_ik(
				arm_pos, hand_pos, 0.27, 0.30, Vector3(sign_x * 0.45, -0.10, 1.0)
			)

		points[side + "Shoulder"] = shoulder_pos
		points[side + "Arm"] = arm_pos
		points[side + "ForeArm"] = forearm_pos
		points[side + "Hand"] = hand_pos

	EnemyLocomotionRig.apply_bone_chain(skeleton, points, WADE_NEXT, true)


func _pose_kneeling(phase: float, blend: float, initial := false) -> void:
	if initial:
		animation.stop()
		skeleton.reset_bone_poses()
		skeleton.clear_bones_global_pose_override()
	var cast_v := clampf(_cast, 0.0, 1.0)
	var drift := sin(phase) * 0.07 * blend
	var trail_z := blend * 0.14
	for label in ["Hips", "Spine", "Chest", "LeftShoulder", "RightShoulder"]:
		var b_idx := skeleton.find_bone(label)
		if b_idx >= 0:
			var rest := skeleton.get_bone_global_rest(b_idx)
			_place_bone(label, rest.origin - Vector3.UP * (0.25 - cast_v * 0.06))
	_place_bone("Neck", Vector3(0, 1.35 + cast_v * 0.06, 0.03 - blend * 0.04))
	_place_bone("Head", Vector3(0, 1.42 + cast_v * 0.08, -0.08 - blend * 0.05))
	for i in 2:
		var prefix := "Left" if i == 0 else "Right"
		var side := -1.0 if i == 0 else 1.0
		var leg_wave := sin(phase + float(i) * PI) * 0.09 * blend
		var shoulder := Vector3(side * 0.19, 1.315 + cast_v * 0.06, 0.04)
		var elbow := Vector3(side * 0.365, 0.953 + cast_v * 0.22, -0.202 - cast_v * 0.12)
		var hand := Regalia.LAMP + Vector3(side * (0.131 + cast_v * 0.08), -0.135 + cast_v * 0.28 + _cast_recoil * 0.12, -cast_v * 0.14)
		if kind == 3:
			elbow = Vector3(side * (0.35 + cast_v * 0.12), 1.15 + cast_v * 0.18, -0.12 - cast_v * 0.10)
			hand = Vector3(side * (0.10 + cast_v * 0.16), 1.39 + cast_v * 0.14, -0.27 - cast_v * 0.12)
		_segment(prefix + "Arm", prefix + "ForeArm", shoulder, elbow)
		_segment(prefix + "ForeArm", prefix + "Hand", elbow, hand)
		_place_bone(prefix + "Hand", hand)
		var hip := Vector3(side * 0.1, 0.82 + cast_v * 0.05, 0)
		var knee := (Vector3(side * 0.18, 0.3, -0.38) if kind == 3 else Vector3(side * 0.115, 0.3, -0.125)) + Vector3(0, leg_wave * 0.4, trail_z * 0.6 + drift * side)
		var foot := Vector3(side * 0.18, 0.1 + leg_wave * 0.6, 0.05 + trail_z + leg_wave)
		_segment(prefix + "UpLeg", prefix + "Leg", hip, knee)
		_segment(prefix + "Leg", prefix + "Foot", knee, foot)
		_place_bone(prefix + "Foot", foot)
	if kind == 3 and initial:
		var hands := _follow("Head", "CoveringHands")
		var head := skeleton.get_bone_global_rest(skeleton.find_bone("Head")).origin
		for side in [-1.0, 1.0]:
			_plate(hands, head + Vector3(side * 0.065, -0.035, -0.17), Vector3(0.14, 0.23, 0.12), _metal)
	skeleton.force_update_all_bone_transforms()


func _drops() -> void:
	drops = Node3D.new()
	drops.position = Vector3(0, 1.86, -0.22)
	add_child(drops)
	configure_drops(8, 1.5)


func configure_drops(count: int, lifetime: float) -> void:
	if drops == null:
		return
	_drop_lifetime = maxf(lifetime, 0.2)
	for child in _drop_nodes:
		if is_instance_valid(child):
			child.queue_free()
	_drop_nodes.clear()
	var mesh := SphereMesh.new()
	mesh.radius = 0.025
	mesh.height = 0.07
	mesh.radial_segments = 5
	mesh.rings = 3
	for i in maxi(count, 1):
		var bead := MeshInstance3D.new()
		bead.mesh = mesh
		bead.material_override = _light
		bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		drops.add_child(bead)
		_drop_nodes.append(bead)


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
	_emerge_pulse = maxf(0.0, _emerge_pulse - dt * 1.35)
	_cast_recoil = maxf(0.0, _cast_recoil - dt * 2.8)
	if kind == 0:
		var prev_immersion := immersion
		immersion = move_toward(immersion, 1.0 if submerged else 0.0, dt * 4.0)
		if prev_immersion > 0.35 and immersion < prev_immersion and not submerged and _emerge_pulse < 0.2:
			_emerge_pulse = 1.0
		var surge_wave := sin(_emerge_pulse * PI)
		var surge_lift := surge_wave * 0.06
		model.position = Vector3(
			_locomotion.sway_lat * 0.7,
			-0.35 - immersion * 1.6 + surge_lift + _locomotion.bob_y * 0.35,
			0.0
		)
		model.rotation = Vector3(
			_locomotion.pitch_rad * 0.9 + _locomotion.recoil_pitch + surge_wave * 0.14,
			_locomotion.yaw_twist * 0.6,
			_locomotion.bank_rad
		)
		model.visible = immersion < 0.85
		_outfit.scale.y = (1.0 - immersion * 0.7) * (1.0 + surge_wave * 0.24)
		_pose_lurker_dynamic(_locomotion.gait_phase, _locomotion.move_blend)
	elif kind == 1:
		model.position = Vector3(0.0, 0.0, 0.0)
		model.rotation = Vector3(
			_locomotion.pitch_rad * 0.75 + _locomotion.recoil_pitch,
			0.0,
			_locomotion.bank_rad + sin(_locomotion.gait_phase) * 0.03 * _locomotion.move_blend
		)
		_outfit.transform = model.transform
		_pose_bell_wading(_locomotion.gait_phase, _locomotion.move_blend)
	else:
		var hover_y := 0.45 + sin(_time * 1.4) * (0.06 if kind == 3 else 0.035) + _cast * 0.14
		model.position = Vector3(_locomotion.sway_lat * 0.6, hover_y, 0.0)
		model.rotation = Vector3(
			_locomotion.pitch_rad + _locomotion.recoil_pitch + _cast * 0.10,
			_locomotion.yaw_twist * 0.5,
			_locomotion.bank_rad
		)
		_outfit.transform = model.transform
		_pose_kneeling(_locomotion.gait_phase, _locomotion.move_blend)
		if drops != null:
			var head_idx := skeleton.find_bone("Head")
			if head_idx >= 0:
				drops.position = model.transform * skeleton.get_bone_global_pose(head_idx).origin + Vector3(0, -0.05, -0.08)
			for i in _drop_nodes.size():
				var cycle := fposmod(_time + float(i) * (_drop_lifetime / float(_drop_nodes.size())), _drop_lifetime)
				var angle := float(i) * 1.618 * TAU
				var spread := 0.06 + 0.08 * (cycle / _drop_lifetime)
				_drop_nodes[i].position = Vector3(cos(angle) * spread, -0.3 * cycle - 0.7 * cycle * cycle, sin(angle) * spread)
	if regalia != null:
		regalia.animate(_time, _cast, quiet)
	_light.emission_energy_multiplier = 0.5 + _cast * 2.0
	_crystal.set_shader_parameter("emission_strength", 0.10 + _cast * 0.4)
	_update_bones()


func set_submerged(value: bool) -> void:
	if _was_submerged and not value:
		_emerge_pulse = 1.0
	_was_submerged = value
	submerged = value


func set_cast(value: float) -> void:
	var clamped := clampf(value, 0.0, 1.0)
	if _cast > 0.55 and clamped <= 0.05:
		_cast_recoil = 1.0
		_locomotion.trigger_recoil(0.16)
	_cast = clamped


func play_motion(motion: String) -> void:
	if _dead:
		return
	_motion = motion
	if motion == "cast":
		_cast_recoil = maxf(_cast_recoil, 0.45)


func die(point := Vector3.INF, direction := Vector3.FORWARD) -> void:
	if _dead:
		return
	_dead = true
	shatter = SorrowShatter.take(self, _crystal)
	get_parent().get_parent().add_child(shatter)
	shatter.build(self, global_position + Vector3.UP if point == Vector3.INF else point, direction)
	model.hide()
	_outfit.hide()
	if drops != null:
		drops.hide()
