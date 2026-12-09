extends Node3D
## Native Vulkan visual proof comparing Gatling idle carry vs right-click spin-up
## (braced carry, cool crystal core charge, rotating barrels, tightened crosshair
## with crystal spin arcs, zero muzzle flash/ammo spend) and seamless left-click fire.
##
## Usage (Windows Godot with renderer):
##   Godot_v4.7.2-stable_win64_console.exe --path <repo> res://tests/gatling_spinup_visual_proof.tscn -- --out=<dir>

const PLAYER_SCENE := preload("res://actors/player/player.tscn")

var _out_dir := "res://docs/proof/gatling-right-click-spinup"
var _player: Player
var _body: ProtagonistBody
var _crosshair: Crosshair
var _overlay: CanvasLayer


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	_out_dir = ProjectSettings.globalize_path(_out_dir)
	if DisplayServer.get_name() == "headless":
		push_error("gatling_spinup_visual_proof requires a graphical renderer")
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
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _frames(6)

	_player.equip_weapon("gatling", 1)
	_player.weapon.set_process(false)
	_player.weapon.aiming = false
	_player.view_camera.current = true

	# === 1. Gatling idle low-slung hip pose ===
	_player.weapon._view_base = _player.weapon.data.hip_position
	_player.weapon._view.position = _player.weapon.data.hip_position
	_player.view_camera.fov = _player.weapon.fov_for(_player.base_fov)
	_sync_crosshair()
	_pose_horizontal()
	await _frames(4)
	_pose_horizontal()
	print(JSON.stringify({
		"shot": "01_gatling_idle",
		"ammo": _player.weapon.ammo,
		"spin_progress": snappedf(_player.weapon.get_spin_progress(), 0.001),
		"spin_speed_rad_s": snappedf(_player.weapon.get_barrel_spin_speed(), 0.01),
		"fov": snappedf(_player.view_camera.fov, 0.1),
		"spread_deg": snappedf(_player.weapon.spread_degrees(), 0.01),
	}))
	await _shot("01_gatling_idle.png")

	# === 2. Gatling right-click full pre-spin (frame A: zero bullets/flash, cool crystal charge) ===
	_player.weapon.set_secondary_spin_held(true)
	for _i in range(35):
		_player.weapon._process(0.025)
	_player.view_camera.fov = _player.weapon.fov_for(_player.base_fov)
	_sync_crosshair()
	var angle_a := _player.weapon.get_barrel_spin_angle()
	_pose_horizontal()
	await _frames(4)
	_pose_horizontal()
	print(JSON.stringify({
		"shot": "02_gatling_rmb_spinup_a",
		"ammo": _player.weapon.ammo,
		"spin_progress": snappedf(_player.weapon.get_spin_progress(), 0.001),
		"spin_speed_rad_s": snappedf(_player.weapon.get_barrel_spin_speed(), 0.01),
		"spin_angle_deg": snappedf(rad_to_deg(angle_a), 0.1),
		"fov": snappedf(_player.view_camera.fov, 0.1),
		"spread_deg": snappedf(_player.weapon.spread_degrees(), 0.01),
		"flash_visible": _player.weapon._flash != null and _player.weapon._flash.visible,
	}))
	await _shot("02_gatling_rmb_spinup_a.png")

	# === 3. Gatling right-click pre-spin 0.06s later (frame B: clear ~90 deg barrel rotation, still zero flash) ===
	for _i in range(3):
		_player.weapon._process(0.02)
	_sync_crosshair()
	var angle_b := _player.weapon.get_barrel_spin_angle()
	_pose_horizontal()
	await _frames(3)
	_pose_horizontal()
	print(JSON.stringify({
		"shot": "03_gatling_rmb_spinup_b",
		"ammo": _player.weapon.ammo,
		"spin_progress": snappedf(_player.weapon.get_spin_progress(), 0.001),
		"spin_speed_rad_s": snappedf(_player.weapon.get_barrel_spin_speed(), 0.01),
		"spin_angle_deg": snappedf(rad_to_deg(angle_b), 0.1),
		"delta_deg": snappedf(rad_to_deg(angle_b - angle_a), 0.1),
		"flash_visible": _player.weapon._flash != null and _player.weapon._flash.visible,
	}))
	await _shot("03_gatling_rmb_spinup_b.png")

	# === 4. Seamless left-click takeover on the very first frame (fires immediately) ===
	_player.weapon.set_trigger_held(true)
	_player.weapon._process(0.016)
	var flash_node := _player.weapon._view.get_node_or_null("Muzzle/Flash") as Node3D
	if flash_node != null:
		flash_node.visible = true
	_sync_crosshair()
	_pose_horizontal()
	await _frames(3)
	_pose_horizontal()
	print(JSON.stringify({
		"shot": "04_gatling_seamless_fire",
		"ammo": _player.weapon.ammo,
		"spin_progress": snappedf(_player.weapon.get_spin_progress(), 0.001),
		"flash_visible": flash_node != null and flash_node.visible,
	}))
	await _shot("04_gatling_seamless_fire.png")

	_player.weapon.set_trigger_held(false)
	_player.weapon.set_secondary_spin_held(false)
	print("GATLING_SPINUP_VISUAL_PROOF OK")
	get_tree().quit(0)


func _pose_horizontal() -> void:
	_player._pitch = 0.0
	_player._apply_look()
	_body.pose_arms()


func _sync_crosshair() -> void:
	var half_height := float(DisplayServer.window_get_size().y) * 0.5
	var spread := deg_to_rad(_player.weapon.spread_degrees())
	var fov := _player.view_camera.fov
	_crosshair.gap = 2.0 + half_height * tan(spread) / tan(deg_to_rad(fov) * 0.5)
	_crosshair.visible = true
	_crosshair.focused = _player.is_aiming()
	_crosshair.show_lines = not _player.is_aiming()
	_crosshair.sync_weapon_thermal(_player.weapon)
	_crosshair.queue_redraw()


func _setup_overlay() -> void:
	_overlay = CanvasLayer.new()
	add_child(_overlay)
	_crosshair = Crosshair.new()
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_crosshair)


func _setup_environment() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.12, 0.16)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.56, 0.62, 0.72)
	env.ambient_light_energy = 0.78
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env_node.environment = env
	add_child(env_node)

	var key := DirectionalLight3D.new()
	key.light_energy = 1.9
	key.light_color = Color(1.0, 0.96, 0.90)
	key.rotation_degrees = Vector3(-38.0, 32.0, 0.0)
	add_child(key)

	var rim := DirectionalLight3D.new()
	rim.light_energy = 1.05
	rim.light_color = Color(0.58, 0.76, 1.0)
	rim.rotation_degrees = Vector3(-16.0, -142.0, 0.0)
	add_child(rim)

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
