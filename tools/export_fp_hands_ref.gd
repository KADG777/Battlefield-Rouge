extends Node3D
## Exports the production first-person hands, shoulder reach, and camera frustum
## in the weapon grip local frame (+Y up, -Z forward, origin at right grip centre)
## for Blender weapon authoring.
##
## Headless usage:
##   godot --headless --path . res://tools/export_fp_hands_ref.tscn -- [--out=<dir>]

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const HANDS_GLB := preload("res://assets/models/characters/protagonist_hands.glb")
const DEFAULT_OUT_DIR := "res://tools/crystal_weapons_ref"
const FRUSTUM_ASPECT := 16.0 / 9.0
const FRUSTUM_NEAR := 0.08
const FRUSTUM_FAR := 0.88
const WIRE_RADIUS := 0.0014


func _ready() -> void:
	var out_dir := DEFAULT_OUT_DIR
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	var out_abs := ProjectSettings.globalize_path(out_dir)
	var err := DirAccess.make_dir_recursive_absolute(out_abs)
	if err != OK:
		push_error("Failed to create output directory %s (err=%d)" % [out_abs, err])
		get_tree().quit(1)
		return

	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	player.weapon.set_process(false)
	player.melee.set_process(false)
	var body := player.get_node("ShadowBody") as ProtagonistBody
	var skeleton := body._skeleton as Skeleton3D
	await get_tree().process_frame

	player._pitch = 0.0
	player._apply_look()
	body.pose_arms()

	var grip := player.weapon.grip_transform()
	var grip_inv := grip.affine_inverse()
	var skel_world := skeleton.global_transform
	var cam_in_grip := grip_inv * player.view_camera.global_transform

	var right_hand_idx := skeleton.find_bone("RightHand")
	var left_hand_idx := skeleton.find_bone("LeftHand")
	var right_arm_idx := skeleton.find_bone("RightArm")
	var right_forearm_idx := skeleton.find_bone("RightForeArm")
	var left_arm_idx := skeleton.find_bone("LeftArm")
	var left_forearm_idx := skeleton.find_bone("LeftForeArm")

	var right_hand_in_grip := grip_inv * skel_world * skeleton.get_bone_global_pose(right_hand_idx)
	var left_hand_in_grip := grip_inv * skel_world * skeleton.get_bone_global_pose(left_hand_idx)
	var right_shoulder_in_grip := grip_inv * skel_world * skeleton.get_bone_global_pose(right_arm_idx)
	var left_shoulder_in_grip := grip_inv * skel_world * skeleton.get_bone_global_pose(left_arm_idx)
	var right_elbow_in_grip := grip_inv * skel_world * skeleton.get_bone_global_pose(right_forearm_idx)
	var left_elbow_in_grip := grip_inv * skel_world * skeleton.get_bone_global_pose(left_forearm_idx)

	var left_upper_len := left_shoulder_in_grip.origin.distance_to(left_elbow_in_grip.origin)
	var left_lower_len := left_elbow_in_grip.origin.distance_to(left_hand_in_grip.origin)
	var right_upper_len := right_shoulder_in_grip.origin.distance_to(right_elbow_in_grip.origin)
	var right_lower_len := right_elbow_in_grip.origin.distance_to(right_hand_in_grip.origin)

	var hip_fov := player.view_camera.fov
	var hip_near := player.view_camera.near
	var ads_fov := player.weapon.data.ads_fov if player.weapon.data != null else 58.0

	# Measure ADS camera offset in grip space too.
	player.weapon.aiming = true
	for _i in range(60):
		player.weapon._process(1.0 / 60.0)
	body.pose_arms()
	var ads_grip := player.weapon.grip_transform()
	var ads_cam_in_grip := ads_grip.affine_inverse() * player.view_camera.global_transform

	# Build clean export scene in weapon-grip local coordinates.
	var export_root := Node3D.new()
	export_root.name = "FPHandsRef"

	var hands_scene := HANDS_GLB.instantiate()
	var right_mesh := (hands_scene.find_child("RightGrip", true, false) as MeshInstance3D).mesh
	var left_mesh := (hands_scene.find_child("LeftGrip", true, false) as MeshInstance3D).mesh

	var hand_mat := StandardMaterial3D.new()
	hand_mat.albedo_color = Color(0.76, 0.84, 0.92, 0.72)
	hand_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hand_mat.roughness = 0.65

	var right_grip_ref := Node3D.new()
	right_grip_ref.name = "RightGripRef"
	export_root.add_child(right_grip_ref)

	var right_hand_ref := MeshInstance3D.new()
	right_hand_ref.name = "RightHandRef"
	right_hand_ref.mesh = right_mesh.duplicate()
	right_hand_ref.material_override = hand_mat
	right_hand_ref.transform = right_hand_in_grip
	right_grip_ref.add_child(right_hand_ref)

	var left_grip_ref := Node3D.new()
	left_grip_ref.name = "LeftGripRef"
	export_root.add_child(left_grip_ref)

	var left_hand_ref := MeshInstance3D.new()
	left_hand_ref.name = "LeftHandRef"
	left_hand_ref.mesh = left_mesh.duplicate()
	left_hand_ref.material_override = hand_mat
	left_hand_ref.transform = left_hand_in_grip
	left_grip_ref.add_child(left_hand_ref)

	var camera_ref := Node3D.new()
	camera_ref.name = "CameraRef"
	camera_ref.transform = cam_in_grip
	export_root.add_child(camera_ref)

	var frustum_ref := MeshInstance3D.new()
	frustum_ref.name = "CameraFrustumRef"
	frustum_ref.mesh = _build_frustum_mesh(hip_fov, FRUSTUM_ASPECT, FRUSTUM_NEAR, FRUSTUM_FAR)
	var frustum_mat := StandardMaterial3D.new()
	frustum_mat.albedo_color = Color(0.25, 0.85, 1.0, 0.85)
	frustum_mat.roughness = 0.4
	frustum_ref.material_override = frustum_mat
	camera_ref.add_child(frustum_ref)

	var ads_cam_ref := Node3D.new()
	ads_cam_ref.name = "AdsCameraRef"
	ads_cam_ref.transform = ads_cam_in_grip
	export_root.add_child(ads_cam_ref)

	var right_shoulder_ref := Node3D.new()
	right_shoulder_ref.name = "RightShoulderRef"
	right_shoulder_ref.transform = Transform3D(Basis.IDENTITY, right_shoulder_in_grip.origin)
	export_root.add_child(right_shoulder_ref)

	var left_shoulder_ref := Node3D.new()
	left_shoulder_ref.name = "LeftShoulderRef"
	left_shoulder_ref.transform = Transform3D(Basis.IDENTITY, left_shoulder_in_grip.origin)
	export_root.add_child(left_shoulder_ref)

	var right_elbow_ref := Node3D.new()
	right_elbow_ref.name = "RightElbowRef"
	right_elbow_ref.transform = Transform3D(Basis.IDENTITY, right_elbow_in_grip.origin)
	export_root.add_child(right_elbow_ref)

	var left_elbow_ref := Node3D.new()
	left_elbow_ref.name = "LeftElbowRef"
	left_elbow_ref.transform = Transform3D(Basis.IDENTITY, left_elbow_in_grip.origin)
	export_root.add_child(left_elbow_ref)

	var glb_path := out_abs.path_join("fp_hands_ref.glb")
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	err = doc.append_from_scene(export_root, state)
	if err != OK:
		push_error("GLTFDocument.append_from_scene failed (err=%d)" % err)
		hands_scene.free()
		export_root.free()
		get_tree().quit(1)
		return
	err = doc.write_to_filesystem(state, glb_path)
	if err != OK:
		push_error("GLTFDocument.write_to_filesystem failed for %s (err=%d)" % [glb_path, err])
		hands_scene.free()
		export_root.free()
		get_tree().quit(1)
		return

	var gdignore := FileAccess.open(out_abs.path_join(".gdignore"), FileAccess.WRITE)
	if gdignore != null:
		gdignore.close()

	var metadata := {
		"coordinate_frame": "godot_weapon_grip_local (+X right, +Y up, -Z forward, metres)",
		"camera_fov_deg": hip_fov,
		"camera_ads_fov_deg": ads_fov,
		"camera_near_m": hip_near,
		"frustum_aspect": FRUSTUM_ASPECT,
		"camera_in_grip": _serialize_transform(cam_in_grip),
		"ads_camera_in_grip": _serialize_transform(ads_cam_in_grip),
		"right_hand_in_grip": _serialize_transform(right_hand_in_grip),
		"left_hand_in_grip": _serialize_transform(left_hand_in_grip),
		"right_pistol_wrist_m": _vec3_array(ProtagonistBody.RIGHT_PISTOL_WRIST),
		"left_pistol_wrist_m": _vec3_array(ProtagonistBody.LEFT_PISTOL_WRIST),
		"right_shoulder_in_grip_m": _vec3_array(right_shoulder_in_grip.origin),
		"left_shoulder_in_grip_m": _vec3_array(left_shoulder_in_grip.origin),
		"left_arm_reach_m": left_upper_len + left_lower_len,
		"left_upper_arm_m": left_upper_len,
		"left_forearm_m": left_lower_len,
		"right_arm_reach_m": right_upper_len + right_lower_len,
		"right_upper_arm_m": right_upper_len,
		"right_forearm_m": right_lower_len,
	}
	var json_file := FileAccess.open(out_abs.path_join("fp_hands_ref.json"), FileAccess.WRITE)
	if json_file == null:
		push_error("Failed to write fp_hands_ref.json")
		hands_scene.free()
		export_root.free()
		get_tree().quit(1)
		return
	json_file.store_string(JSON.stringify(metadata, "  ") + "\n")
	json_file.close()

	hands_scene.free()
	export_root.free()
	print("EXPORT_FP_HANDS_REF OK")
	print(JSON.stringify({
		"camera_origin_godot_m": _vec3_array(cam_in_grip.origin),
		"left_shoulder_godot_m": _vec3_array(left_shoulder_in_grip.origin),
		"left_arm_reach_m": left_upper_len + left_lower_len,
		"right_arm_reach_m": right_upper_len + right_lower_len,
		"left_hand_origin_godot_m": _vec3_array(left_hand_in_grip.origin),
		"right_hand_origin_godot_m": _vec3_array(right_hand_in_grip.origin),
	}))
	get_tree().quit(0)


func _vec3_array(v: Vector3) -> Array[float]:
	return [snappedf(v.x, 0.000001), snappedf(v.y, 0.000001), snappedf(v.z, 0.000001)]


func _serialize_transform(t: Transform3D) -> Dictionary:
	return {
		"origin": _vec3_array(t.origin),
		"basis_x": _vec3_array(t.basis.x),
		"basis_y": _vec3_array(t.basis.y),
		"basis_z": _vec3_array(t.basis.z),
	}


func _build_frustum_mesh(fov_deg: float, aspect: float, near_d: float, far_d: float) -> ArrayMesh:
	var half_tan := tan(deg_to_rad(fov_deg * 0.5))
	var nh := near_d * half_tan
	var nw := nh * aspect
	var fh := far_d * half_tan
	var fw := fh * aspect

	var n_tl := Vector3(-nw, nh, -near_d)
	var n_tr := Vector3(nw, nh, -near_d)
	var n_br := Vector3(nw, -nh, -near_d)
	var n_bl := Vector3(-nw, -nh, -near_d)

	var f_tl := Vector3(-fw, fh, -far_d)
	var f_tr := Vector3(fw, fh, -far_d)
	var f_br := Vector3(fw, -fh, -far_d)
	var f_bl := Vector3(-fw, -fh, -far_d)

	var segments: Array = [
		# Near plane rectangle
		[n_tl, n_tr], [n_tr, n_br], [n_br, n_bl], [n_bl, n_tl],
		# Far plane rectangle
		[f_tl, f_tr], [f_tr, f_br], [f_br, f_bl], [f_bl, f_tl],
		# Pyramid edges from eye origin through near to far
		[Vector3.ZERO, f_tl], [Vector3.ZERO, f_tr], [Vector3.ZERO, f_br], [Vector3.ZERO, f_bl],
		# Forward aim sightline and tiny reticle cross on the far plane
		[Vector3(0.0, 0.0, -near_d), Vector3(0.0, 0.0, -far_d)],
		[Vector3(-0.025, 0.0, -far_d), Vector3(0.025, 0.0, -far_d)],
		[Vector3(0.0, -0.025, -far_d), Vector3(0.0, 0.025, -far_d)],
	]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for seg in segments:
		_add_strut(st, seg[0] as Vector3, seg[1] as Vector3, WIRE_RADIUS)
	st.generate_normals()
	return st.commit()


func _add_strut(st: SurfaceTool, a: Vector3, b: Vector3, radius: float) -> void:
	var axis := b - a
	var length := axis.length()
	if length < 0.0001:
		return
	var dir := axis / length
	var ref_up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var u := dir.cross(ref_up).normalized() * radius
	var v := dir.cross(u).normalized() * radius
	var ring_a := [a + u, a + v, a - u, a - v]
	var ring_b := [b + u, b + v, b - u, b - v]
	for i in range(4):
		var j := (i + 1) % 4
		var a0 := ring_a[i] as Vector3
		var a1 := ring_a[j] as Vector3
		var b0 := ring_b[i] as Vector3
		var b1 := ring_b[j] as Vector3
		st.add_vertex(a0)
		st.add_vertex(b0)
		st.add_vertex(b1)
		st.add_vertex(a0)
		st.add_vertex(b1)
		st.add_vertex(a1)
