extends Node3D
## Native Vulkan visual proof for Gatling low-slung carry pose / scale / barrel spin
## and Rifle compact scale / unobstructed ADS sightline, plus 5-weapon size lineup.
##
## Usage (Windows Godot with renderer):
##   Godot_v4.7.2-stable_win64_console.exe --path <repo> res://tests/gatling_rifle_visual_proof.tscn -- --out=<dir>

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const VIEW_SCENES := [
	{"id": "obsidian_pistol", "path": "res://weapons/obsidian_pistol/obsidian_pistol_view.tscn"},
	{"id": "rifle", "path": "res://weapons/rifle/rifle_view.tscn"},
	{"id": "laser", "path": "res://weapons/laser/laser_view.tscn"},
	{"id": "shotgun", "path": "res://weapons/shotgun/shotgun_view.tscn"},
	{"id": "gatling", "path": "res://weapons/gatling/gatling_view.tscn"},
]

var _out_dir := "res://docs/proof/gatling_rifle_fixes"
var _player: Player
var _body: ProtagonistBody
var _skeleton: Skeleton3D
var _crosshair: Crosshair
var _overlay: CanvasLayer


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	_out_dir = ProjectSettings.globalize_path(_out_dir)
	if DisplayServer.get_name() == "headless":
		push_error("gatling_rifle_visual_proof requires a graphical renderer")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out_dir)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	_setup_environment()
	_setup_overlay()

	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	_player.set_physics_process(false)
	_player.weapon.set_process(false)
	_player.melee.set_process(false)
	_body = _player.get_node("ShadowBody") as ProtagonistBody
	_skeleton = _body._skeleton as Skeleton3D
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _frames(6)

	# === 1. Gatling first-person low-slung carry pose ===
	_player.equip_weapon("gatling", 1)
	_player.weapon.set_process(false)
	_player.weapon.aiming = false
	_player.weapon._view_base = _player.weapon.data.hip_position
	_player.weapon._view.position = _player.weapon.data.hip_position
	_player.view_camera.fov = 75.0
	_player.view_camera.current = true
	_set_crosshair(true, false)
	_pose_horizontal()
	await _frames(4)
	_pose_horizontal()
	_log_arm_metrics("gatling_fp_hip")
	await _shot("01_gatling_fp_hip.png")

	# === 2. Gatling third-person side-front pose inspection (hands/elbows/handle check) ===
	var side_cam := Camera3D.new()
	add_child(side_cam)
	side_cam.fov = 44.0
	side_cam.near = 0.02
	var grip := _player.weapon.grip_transform()
	var focus := grip * Vector3(0.0, -0.04, -0.26)
	_set_crosshair(false, false)
	side_cam.current = true
	side_cam.look_at_from_position(grip * Vector3(-0.78, 0.14, -0.44), focus)
	await _frames(4)
	await _shot("02_gatling_side_pose.png")

	# === 3 & 4. Gatling firing barrel rotation (two frames with muzzle flash) ===
	_player.view_camera.current = true
	_set_crosshair(true, false)
	_player.weapon.set_trigger_held(true)
	# Spin up completely to 1.0 and step into active rotation
	for _i in range(40):
		_player.weapon._process(0.02)
	var angle_a := _player.weapon.get_barrel_spin_angle()
	var speed_a := _player.weapon.get_barrel_spin_speed()
	var flash_node := _player.weapon._view.get_node_or_null("Muzzle/Flash") as Node3D
	if flash_node != null:
		flash_node.visible = true
	_pose_horizontal()
	await _frames(3)
	_pose_horizontal()
	print(JSON.stringify({
		"shot": "03_gatling_spin_fire_a",
		"spin_progress": snappedf(_player.weapon.get_spin_progress(), 0.001),
		"spin_speed_rad_s": snappedf(speed_a, 0.01),
		"spin_angle_deg": snappedf(rad_to_deg(angle_a), 0.1),
	}))
	await _shot("03_gatling_spin_fire_a.png")

	# Advance 0.06s (~90 deg rotation) for clear visual rotation comparison
	for _i in range(3):
		_player.weapon._process(0.02)
	var angle_b := _player.weapon.get_barrel_spin_angle()
	var speed_b := _player.weapon.get_barrel_spin_speed()
	if flash_node != null:
		flash_node.visible = true
		flash_node.rotation.z += 0.65
	_pose_horizontal()
	await _frames(3)
	_pose_horizontal()
	print(JSON.stringify({
		"shot": "04_gatling_spin_fire_b",
		"spin_progress": snappedf(_player.weapon.get_spin_progress(), 0.001),
		"spin_speed_rad_s": snappedf(speed_b, 0.01),
		"spin_angle_deg": snappedf(rad_to_deg(angle_b), 0.1),
		"delta_deg": snappedf(rad_to_deg(angle_b - angle_a), 0.1),
	}))
	await _shot("04_gatling_spin_fire_b.png")
	if flash_node != null:
		flash_node.visible = false
	_player.weapon.set_trigger_held(false)

	# === 5. Rifle first-person hip fire pose ===
	_player.equip_weapon("rifle", 1)
	_player.weapon.set_process(false)
	_player.weapon.aiming = false
	_player.weapon._view_base = _player.weapon.data.hip_position
	_player.weapon._view.position = _player.weapon.data.hip_position
	_player.view_camera.fov = 75.0
	_player.view_camera.current = true
	_set_crosshair(true, false)
	_pose_horizontal()
	await _frames(4)
	_pose_horizontal()
	_log_arm_metrics("rifle_fp_hip")
	await _shot("05_rifle_fp_hip.png")

	# === 6. Rifle first-person ADS with live crosshair overlay ===
	_player.weapon.aiming = true
	_player.weapon._view_base = _player.weapon.data.ads_position
	_player.weapon._view.position = _player.weapon.data.ads_position
	_player.view_camera.fov = _player.weapon.data.ads_fov
	_set_crosshair(true, true)
	_pose_horizontal()
	await _frames(4)
	_pose_horizontal()
	_log_rifle_ads_clearance()
	await _shot("06_rifle_fp_ads_crosshair.png")

	# === 7. Five-weapon uniform-scale side-by-side lineup ===
	_player.visible = false
	for prop_name in ["TargetBoard", "TargetBull", "ProofFloor"]:
		var prop := get_node_or_null(prop_name) as Node3D
		if prop != null:
			prop.visible = false
	_set_crosshair(false, false)
	var lineup := Node3D.new()
	lineup.name = "ArsenalLineup"
	lineup.position = Vector3(0.0, 2.0, -4.0)
	add_child(lineup)

	# Place all 5 weapons in profile view (pointing +X right) stacked on clean shelves
	# at identical distance from an orthographic-like telephoto camera so sizes compare 1:1.
	var positions := [
		Vector3(-0.78, 0.34, 0.0),   # obsidian_pistol (top-left)
		Vector3(-0.18, 0.34, 0.0),   # rifle (top-mid)
		Vector3(0.56, 0.34, 0.0),    # laser (top-right)
		Vector3(-0.46, -0.18, 0.0),  # shotgun (bottom-left)
		Vector3(0.46, -0.18, 0.0),   # gatling (bottom-right)
	]
	for i in range(VIEW_SCENES.size()):
		var entry: Dictionary = VIEW_SCENES[i]
		var packed := load(str(entry["path"])) as PackedScene
		var inst := packed.instantiate() as Node3D
		# Rotate +90 deg Y so weapon forward (-Z) points to camera-right (+X) for true side profile
		inst.rotation = Vector3(0.0, PI * 0.5, 0.0)
		inst.position = positions[i]
		lineup.add_child(inst)
		# Center each weapon AABB cleanly around its slot position for fair visual alignment
		var aabb := _compute_local_aabb(inst)
		var center_offset := inst.basis * aabb.get_center()
		inst.position -= center_offset
		print(JSON.stringify({
			"lineup_weapon": entry["id"],
			"size_mm": [
				snappedf(aabb.size.x * 1000.0, 0.1),
				snappedf(aabb.size.y * 1000.0, 0.1),
				snappedf(aabb.size.z * 1000.0, 0.1),
			],
		}))

	var lineup_cam := Camera3D.new()
	add_child(lineup_cam)
	lineup_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	lineup_cam.size = 1.15
	lineup_cam.near = 0.05
	lineup_cam.far = 20.0
	var center := lineup.global_position + Vector3(0.0, 0.06, 0.0)
	lineup_cam.look_at_from_position(center + Vector3(0.0, 0.0, 2.2), center)
	lineup_cam.current = true
	await _frames(4)
	await _shot("07_arsenal_size_lineup.png")

	print("GATLING_RIFLE_VISUAL_PROOF OK")
	get_tree().quit(0)


func _compute_local_aabb(root: Node3D) -> AABB:
	var has_box := false
	var acc := AABB()
	var inv_root := root.global_transform.affine_inverse()
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or not mi.visible or mi.mesh == null:
			continue
		var rel := inv_root * mi.global_transform
		var local_box := mi.mesh.get_aabb()
		for corner_idx in range(8):
			var pt := rel * local_box.get_endpoint(corner_idx)
			if not has_box:
				acc = AABB(pt, Vector3.ZERO)
				has_box = true
			else:
				acc = acc.expand(pt)
	return acc


func _pose_horizontal() -> void:
	_player._pitch = 0.0
	_player._apply_look()
	_body.pose_arms()


func _log_arm_metrics(label: String) -> void:
	var grip := _player.weapon.grip_transform()
	var lg := _body.active_left_grip()
	var rg := _body.active_right_grip()
	var l_anchor := Transform3D(lg.global_basis.orthonormalized(), lg.global_position) if lg != null else Transform3D(grip.basis.orthonormalized(), grip.origin)
	var r_anchor := Transform3D(rg.global_basis.orthonormalized(), rg.global_position) if rg != null else Transform3D(grip.basis.orthonormalized(), grip.origin)
	var l_target := l_anchor * ProtagonistBody.LEFT_PISTOL_WRIST
	var r_target := r_anchor * ProtagonistBody.RIGHT_PISTOL_WRIST
	var l_hand := _skeleton.to_global(_skeleton.get_bone_global_pose(_skeleton.find_bone("LeftHand")).origin)
	var r_hand := _skeleton.to_global(_skeleton.get_bone_global_pose(_skeleton.find_bone("RightHand")).origin)
	print(JSON.stringify({
		"shot": label,
		"left_wrist_err_mm": snappedf(l_hand.distance_to(l_target) * 1000.0, 0.01),
		"right_wrist_err_mm": snappedf(r_hand.distance_to(r_target) * 1000.0, 0.01),
		"active_left_grip": String(lg.name) if lg != null else "null",
		"active_right_grip": String(rg.name) if rg != null else "null",
	}))


func _log_rifle_ads_clearance() -> void:
	var cam := _player.view_camera
	var inv_cam := cam.global_transform.affine_inverse()
	var max_y_cam := -999.0
	var center_band_max_y := -999.0
	for node in _player.weapon._view.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or not mi.visible or mi.mesh == null:
			continue
		var xf := inv_cam * mi.global_transform
		var box := mi.mesh.get_aabb()
		for i in range(8):
			var p := xf * box.get_endpoint(i)
			max_y_cam = maxf(max_y_cam, p.y)
			if absf(p.x) < 0.03:
				center_band_max_y = maxf(center_band_max_y, p.y)
	print(JSON.stringify({
		"shot": "06_rifle_fp_ads_crosshair",
		"max_y_in_cam_mm": snappedf(max_y_cam * 1000.0, 0.1),
		"center_band_max_y_mm": snappedf(center_band_max_y * 1000.0, 0.1),
		"clears_crosshair_center": max_y_cam < -0.01,
	}))


func _setup_overlay() -> void:
	_overlay = CanvasLayer.new()
	add_child(_overlay)
	_crosshair = Crosshair.new()
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_crosshair)


func _set_crosshair(visible_flag: bool, focused_flag: bool) -> void:
	_crosshair.visible = visible_flag
	_crosshair.focused = focused_flag
	_crosshair.show_lines = not focused_flag
	_crosshair.gap = 8.0 if not focused_flag else 2.0
	_crosshair.queue_redraw()


func _setup_environment() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.13, 0.17)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.60, 0.65, 0.74)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env_node.environment = env
	add_child(env_node)

	var key := DirectionalLight3D.new()
	key.light_energy = 2.0
	key.light_color = Color(1.0, 0.96, 0.90)
	key.rotation_degrees = Vector3(-38.0, 32.0, 0.0)
	add_child(key)

	var rim := DirectionalLight3D.new()
	rim.light_energy = 1.05
	rim.light_color = Color(0.58, 0.76, 1.0)
	rim.rotation_degrees = Vector3(-16.0, -142.0, 0.0)
	add_child(rim)

	# Distant neutral reference target wall at z=-12 with center bullseye ring so ADS alignment is obvious.
	var target_board := MeshInstance3D.new()
	target_board.name = "TargetBoard"
	var board_mesh := BoxMesh.new()
	board_mesh.size = Vector3(4.0, 2.5, 0.1)
	target_board.mesh = board_mesh
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.18, 0.20, 0.24)
	bmat.roughness = 0.88
	target_board.material_override = bmat
	target_board.position = Vector3(0.0, 1.55, -10.0)
	add_child(target_board)

	var bull := MeshInstance3D.new()
	bull.name = "TargetBull"
	var bull_mesh := CylinderMesh.new()
	bull_mesh.top_radius = 0.18
	bull_mesh.bottom_radius = 0.18
	bull_mesh.height = 0.04
	bull.mesh = bull_mesh
	bull.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	var bull_mat := StandardMaterial3D.new()
	bull_mat.albedo_color = Color(0.85, 0.35, 0.25)
	bull_mat.emission_enabled = true
	bull_mat.emission = Color(0.85, 0.30, 0.20)
	bull_mat.emission_energy_multiplier = 0.6
	bull.material_override = bull_mat
	bull.position = Vector3(0.0, 1.55, -9.93)
	add_child(bull)

	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "ProofFloor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(20.0, 20.0)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.13, 0.14, 0.17)
	floor_mat.roughness = 0.92
	floor_mesh.material_override = floor_mat
	add_child(floor_mesh)


func _frames(count: int) -> void:
	for _i in range(count):
		await get_tree().process_frame


func _shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(_out_dir.path_join(filename))
	if err != OK:
		push_error("Failed saving %s: %d" % [filename, err])
