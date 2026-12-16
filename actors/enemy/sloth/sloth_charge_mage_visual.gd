class_name SlothChargeMageVisual
extends SlothVisual
## The same skinned crystal body as the other Sloth guards. Garments and staff
## are built in its rest pose and follow the appropriate bones.

var head_center: Node3D
var _staff: Node3D
var _staff_rest_pos := Vector3.ZERO
var _release_left := 0.0


func _ready() -> void:
	gold_palette = true
	super._ready()


func _build_outfit() -> void:
	_outfit = Node3D.new()
	_outfit.name = "ChargeMageOutfit"
	add_child(_outfit)
	_cloth.set_shader_parameter("cloth_color", Color("342a1d"))
	_lining.set_shader_parameter("cloth_color", Color("594329"))

	var head := _follow("Head", "HatFollow")
	var crown := skeleton.get_bone_global_rest(skeleton.find_bone("Head")).origin
	head_center = Node3D.new()
	head_center.position = crown + Vector3.UP * 0.09
	head.add_child(head_center)
	var hat := Node3D.new()
	hat.name = "WovenStrawHat"
	hat.position = crown + Vector3(0, 0.157, 0.022)
	hat.rotation = Vector3(0.11, 0.15, -0.13)
	head.add_child(hat)
	_weave_hat(hat)
	_torus(hat, Vector3(0, 0.077, 0), 0.208, 0.022, _dark)
	_torus(hat, Vector3(0, 0.094, 0), 0.220, 0.009, _edge)
	_box(hat, Vector3(0.14, 0.084, -0.171), Vector3(0.060, 0.049, 0.024), _metal).rotation.y = -0.52

	var spine := _follow("Spine", "ShoulderMantle")
	_build_mantle(spine)
	var waist := _follow("Hips", "TiedSash")
	_build_sash(waist)
	for side: float in [-1.0, 1.0]:
		var wrist := _follow("RightForeArm" if side > 0.0 else "LeftForeArm", "Binding")
		var hand_name := "RightHand" if side > 0.0 else "LeftHand"
		var cuff := skeleton.get_bone_global_rest(skeleton.find_bone(hand_name)).origin
		for gap: float in [0.045, 0.084]:
			_torus(wrist, cuff + Vector3(-side * gap, 0.018, 0), 0.071, 0.011, _metal,
				Vector3(0, 0, PI * 0.37))
	_batch_meshes(_outfit)
	_build_mage_staff()


func _weave_hat(hat: Node3D) -> void:
	var wicker := _material(Color.WHITE, 0.0, 0.93)
	wicker.vertex_color_use_as_albedo = true
	var weave := SurfaceTool.new()
	weave.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Profile runs from the underside lip across the brim and up to the crown.
	var profile := [
		Vector2(0.24, 0.010), Vector2(0.46, -0.036), Vector2(0.485, -0.018),
		Vector2(0.465, 0.002), Vector2(0.43, 0.008), Vector2(0.40, 0.024),
		Vector2(0.37, 0.025), Vector2(0.335, 0.044), Vector2(0.30, 0.041),
		Vector2(0.265, 0.063), Vector2(0.232, 0.058), Vector2(0.214, 0.101),
		Vector2(0.182, 0.155), Vector2(0.146, 0.192), Vector2(0.105, 0.207), Vector2(0, 0.212),
	]
	const STRANDS := 48
	for band in profile.size() - 1:
		for index in STRANDS:
			var angle := TAU * index / STRANDS
			var next := angle + TAU / STRANDS
			var dye := Color("d0ac6a").lerp(Color("98713f"),
				0.20 + 0.22 * float((band + index) % 2) + 0.12 * sin(index * 2.4))
			if band <= 2:
				dye = dye.darkened(0.14)
			weave.set_color(dye.srgb_to_linear())
			var a := _hat_point(profile[band], angle, band)
			var b := _hat_point(profile[band], next, band)
			var c := _hat_point(profile[band + 1], next, band + 1)
			var d := _hat_point(profile[band + 1], angle, band + 1)
			if band == profile.size() - 2:
				_triangle(weave, a, b, c, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			else:
				_quad(weave, [a, b, c, d], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])
	_mesh(hat, weave, wicker, "WovenBrimAndCrown")


func _hat_point(section: Vector2, angle: float, band: int) -> Vector3:
	var edge := smoothstep(0.24, 0.48, section.x)
	var radius := section.x * (1.0 + edge * 0.015 * sin(angle * 9.0))
	var height := section.y + edge * (0.018 * sin(angle * 3.0) + 0.012 * cos(angle - 0.5))
	if band > 2 and section.x > 0.0:
		height += 0.005 * sin(angle * 12.0 + float(band) * PI)
	return Vector3(cos(angle) * radius, height, sin(angle) * radius * 0.95)


func _build_mantle(parent: Node3D) -> void:
	# A short folded shoulder cloth drops behind the body and leaves the crystals exposed.
	var top := [Vector3(-0.37, 1.51, -0.08), Vector3(-0.28, 1.53, 0.25),
		Vector3(0, 1.51, 0.29), Vector3(0.31, 1.52, 0.20), Vector3(0.36, 1.50, -0.09)]
	var hem := [Vector3(-0.46, 1.24, -0.14), Vector3(-0.35, 0.94, 0.30),
		Vector3(-0.03, 1.07, 0.37), Vector3(0.38, 1.02, 0.24), Vector3(0.48, 1.32, -0.09)]
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in top.size() - 1:
		var fold: Vector3 = top[i].lerp(hem[i], 0.49) + Vector3.BACK * 0.046
		_triangle(cloth, top[i], top[i + 1], fold, Vector2.ZERO, Vector2.RIGHT, Vector2(0.0, 0.5))
		_triangle(cloth, top[i + 1], hem[i + 1], fold, Vector2.RIGHT, Vector2.ONE, Vector2(0.0, 0.5))
		_triangle(cloth, hem[i + 1], hem[i], fold, Vector2.ONE, Vector2.DOWN, Vector2(0.0, 0.5))
		_line(parent, hem[i], hem[i + 1], 0.013, _edge)
	_mesh(parent, cloth, _cloth, "FoldedMantle")
	for direction: float in [-1.0, 1.0]:
		var clasp := Vector3(direction * 0.29, 1.42, -0.216)
		_line(parent, Vector3(direction * 0.37, 1.52, -0.11), clasp, 0.019, _metal)
		_torus(parent, clasp, 0.047, 0.010, _edge, Vector3(PI * 0.5, 0, 0))
	_line(parent, Vector3(-0.245, 1.415, -0.230), Vector3(0.220, 1.385, -0.230), 0.012, _dark)


func _build_sash(parent: Node3D) -> void:
	var wrap := _torus(parent, Vector3(0, 0.99, 0.0), 0.217, 0.036, _lining, Vector3(0, 0, -0.08))
	wrap.scale.z = 0.74
	for level: float in [0.966, 1.010]:
		_torus(parent, Vector3(0, level, 0), 0.233, 0.008, _edge, Vector3(0, 0, -0.08)).scale.z = 0.73
	var buckle := Vector3(-0.114, 0.987, -0.168)
	_plate(parent, buckle, Vector3(0.12, 0.10, 0.03), _metal)
	var tail := _plate(parent, buckle + Vector3(-0.041, -0.163, -0.018), Vector3(0.081, 0.31, 0.033), _lining)
	tail.rotation.z = -0.25
	_line(parent, tail.position - Vector3(-0.035, 0.125, 0.02),
		tail.position + Vector3(0.021, 0.119, -0.02), 0.009, _edge)
	var front := Vector3(-0.19, 0.974, -0.146)
	var back := Vector3(-0.199, 0.972, 0.113)
	var point := Vector3(-0.32, 0.51, 0.035)
	var hip_fold := Vector3(-0.278, 0.73, -0.11)
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_triangle(cloth, front, back, hip_fold, Vector2.ZERO, Vector2.RIGHT, Vector2(0.15, 0.63))
	_triangle(cloth, back, point, hip_fold, Vector2.RIGHT, Vector2.ONE, Vector2(0.15, 0.63))
	_mesh(parent, cloth, _cloth, "SideSash")
	_line(parent, hip_fold, point, 0.009, _edge)


func _build_mage_staff() -> void:
	var hand := _follow("RightHand", "StaffHand")
	var grip := skeleton.get_bone_global_rest(skeleton.find_bone("RightHand")).origin
	_staff_rest_pos = grip
	_staff = Node3D.new()
	_staff.name = "StaffGrip"
	_staff.position = grip
	hand.add_child(_staff)
	var heel := Vector3(0.24, -grip.y + 0.15, 0.13)
	var fork := Vector3(0.08, 2.03 - grip.y, -0.12)
	_line(_staff, heel, fork, 0.032, _dark)
	for t: float in [0.035, 0.09, 0.65, 0.71, 0.90]:
		_line(_staff, heel.lerp(fork, t), heel.lerp(fork, t + 0.028), 0.047, _metal)
	for side: float in [-1.0, 1.0]:
		_polyline(_staff, PackedVector3Array([fork, fork + Vector3(side * 0.18, 0.08, -0.025),
			fork + Vector3(side * 0.23, 0.22, -0.07), fork + Vector3(side * 0.14, 0.31, -0.082)]), 0.025, _edge)
		_sphere(_staff, fork + Vector3(side * 0.14, 0.31, -0.082), 0.033, _light)
	staff_tip = Node3D.new()
	staff_tip.name = "StaffTip"
	staff_tip.position = fork + Vector3(0, 0.33, -0.08)
	_staff.add_child(staff_tip)
	_batch_meshes(hand)
	_update_bones()
	_pose_staff()


func _configure_locomotion() -> void:
	_locomotion.walk_ref_speed = 2.4
	_locomotion.run_ref_speed = 4.6
	_locomotion.run_threshold = 5.5
	_locomotion.stride_freq = 1.60
	_locomotion.max_pitch = 0.14
	_locomotion.max_bank = 0.14
	_locomotion.bob_height = 0.028
	_locomotion.sway_x = 0.022
	_locomotion.twist_y = 0.04


func play_release() -> void:
	_release_left = 0.38
	_locomotion.trigger_recoil(0.18)
	set_cast(0.0)


func _process(delta: float) -> void:
	var actor := get_parent() as Enemy
	var eff_dt := delta
	if actor != null:
		eff_dt = 0.0 if actor.boon_stunned else delta * clampf(actor.boon_time_scale, 0.0, 3.0)
	super._process(delta)
	if _dead:
		return
	_release_left = maxf(0.0, _release_left - eff_dt)
	_pose_staff()


func _pose_staff() -> void:
	# Palm anchors the grip. Keep the weight of the long staff upright while
	# tapping gently with stride cadence, lifting cleanly upright during charge,
	# and canting back as the shot leaves.
	var stride_tap := sin(_locomotion.gait_phase) * 0.075 * _locomotion.move_blend
	var charge_tremor := sin(_time * 24.0) * 0.016 * _cast * _cast
	var release_ratio := _release_left / 0.38
	var pose := Basis.from_euler(Vector3(
		-0.12 + 0.06 * _cast + stride_tap + charge_tremor,
		0.0,
		-0.14 + 0.08 * _cast + 0.44 * release_ratio
	))
	var lift := _cast * 0.32 - release_ratio * 0.08
	if is_inside_tree():
		_staff.global_basis = global_basis * pose
		var hand_node := _staff.get_parent() as Node3D
		if hand_node != null:
			_staff.global_position = hand_node.global_transform * _staff_rest_pos + global_basis.y * lift
	else:
		_staff.basis = pose
		_staff.position = _staff_rest_pos + Vector3(0.0, lift, 0.0)
