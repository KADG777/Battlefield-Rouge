extends Node3D
## Native visual proof comparing single-anchor fallback vs LeftGrip dual-anchor
## on Crystal rifle, plus black-gold pistol backward-compatibility regression.
##
## Usage (with renderer, e.g. Windows Godot):
##   godot --path . res://tests/weapon_left_grip_proof.tscn -- --out=<dir>

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const RIFLE_VIEW := preload("res://weapons/rifle/rifle_view.tscn")
const RIFLE_HIP_OFFSET := Vector3(0.115, -0.155, -0.185)

var _out_dir := "res://docs/proof/weapon_left_grip"
var _player: Player
var _body: ProtagonistBody
var _skeleton: Skeleton3D


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	_out_dir = ProjectSettings.globalize_path(_out_dir)
	if DisplayServer.get_name() == "headless":
		push_error("weapon_left_grip_proof requires a renderer")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out_dir)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	_setup_environment()

	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	_player.set_physics_process(false)
	_player.weapon.set_process(false)
	_player.melee.set_process(false)
	_body = _player.get_node("ShadowBody") as ProtagonistBody
	_skeleton = _body._skeleton as Skeleton3D
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _frames(6)

	# 1) Regression: default obsidian pistol (no LeftGrip).
	_pose_horizontal()
	await _frames(4)
	_pose_horizontal()
	_log_wrist("pistol_default", null)
	await _shot("01_pistol_fp_regression.png")

	# 2) Swap weapon view to rifle_view.tscn; disable all LeftGrip nodes to show old single-anchor behavior.
	var old_view: Node = _player.weapon.get("_view")
	old_view.queue_free()
	var rifle_view := RIFLE_VIEW.instantiate() as Node3D
	_player.weapon.add_child(rifle_view)
	_player.weapon.set("_view", rifle_view)
	rifle_view.position = RIFLE_HIP_OFFSET
	await _frames(3)

	var left_grips := rifle_view.find_children("LeftGrip", "Node3D", true, false)
	var saved_names: Array[StringName] = []
	for node in left_grips:
		saved_names.append(node.name)
		node.name = "LeftGripDisabled"
	_pose_horizontal()
	await _frames(4)
	_pose_horizontal()
	_log_wrist("rifle_before_no_left_grip", null)
	await _shot("02_rifle_before_fp.png")

	var side_cam := Camera3D.new()
	add_child(side_cam)
	side_cam.fov = 44.0
	side_cam.near = 0.02
	var grip := _player.weapon.grip_transform()
	var focus := grip * Vector3(0.0, 0.08, -0.20)
	side_cam.current = true
	side_cam.look_at_from_position(grip * Vector3(-0.52, 0.14, -0.24), focus)
	await _frames(4)
	await _shot("03_rifle_before_side.png")

	# 3) Re-enable LeftGrip (dual-anchor active).
	for i in range(left_grips.size()):
		left_grips[i].name = saved_names[i]
	var top_left_grip := rifle_view.get_node("LeftGrip") as Marker3D
	_player.view_camera.current = true
	_pose_horizontal()
	await _frames(4)
	_pose_horizontal()
	_log_wrist("rifle_after_left_grip", top_left_grip)
	await _shot("04_rifle_after_fp.png")

	grip = _player.weapon.grip_transform()
	focus = grip * Vector3(0.0, 0.08, -0.20)
	side_cam.current = true
	side_cam.look_at_from_position(grip * Vector3(-0.52, 0.14, -0.24), focus)
	await _frames(4)
	await _shot("05_rifle_after_side.png")

	print("WEAPON_LEFT_GRIP_PROOF OK")
	get_tree().quit(0)


func _pose_horizontal() -> void:
	_player._pitch = 0.0
	_player._apply_look()
	_body.pose_arms()


func _log_wrist(label: String, marker: Marker3D) -> void:
	var grip := _player.weapon.grip_transform()
	var anchor := Transform3D(marker.global_basis.orthonormalized(), marker.global_position) if marker != null else Transform3D(grip.basis.orthonormalized(), grip.origin)
	var target := anchor * ProtagonistBody.LEFT_PISTOL_WRIST
	var hand_idx := _skeleton.find_bone("LeftHand")
	var arm_idx := _skeleton.find_bone("LeftArm")
	var actual := _skeleton.to_global(_skeleton.get_bone_global_pose(hand_idx).origin)
	var shoulder := _skeleton.to_global(_skeleton.get_bone_global_pose(arm_idx).origin)
	print(JSON.stringify({
		"shot": label,
		"left_wrist_err_mm": snappedf(actual.distance_to(target) * 1000.0, 0.01),
		"shoulder_to_target_m": snappedf(shoulder.distance_to(target), 0.001),
		"active_left_grip": String(_body.active_left_grip().name) if _body.active_left_grip() != null else "null",
	}))


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(_out_dir.path_join(file))


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.14, 0.16, 0.20)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.75
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42.0, 32.0, 0.0)
	key.light_energy = 1.6
	key.shadow_enabled = true
	add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-18.0, -135.0, 0.0)
	rim.light_color = Color(0.75, 0.88, 1.0)
	rim.light_energy = 0.7
	add_child(rim)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(18.0, 18.0)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.22, 0.24, 0.28)
	floor_mat.roughness = 0.9
	floor_mesh.material_override = floor_mat
	add_child(floor_mesh)
