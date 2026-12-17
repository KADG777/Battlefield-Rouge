extends Node3D
## Contact sheets from the actual player rig. Use -- --out=user://hand-fit
const PLAYER_SCENE := preload("res://actors/player/player.tscn")
var _out_dir := "user://hand-fit"
var _player: Player
var _body: ProtagonistBody
var _inspect: Camera3D
var _failed := false

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	_out_dir = ProjectSettings.globalize_path(_out_dir)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_setup_environment()
	_player = PLAYER_SCENE.instantiate()
	add_child(_player)
	_player.set_physics_process(false)
	_player.set_process_unhandled_input(false)
	_player.weapon.set_process(false)
	_player.melee.set_process(false)
	_body = _player.get_node("ShadowBody")
	_inspect = Camera3D.new()
	_inspect.near = 0.005
	_inspect.fov = 32
	add_child(_inspect)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _frames(5)
	for id in WeaponCatalog.IDS:
		_player.equip_weapon(id,1)
		var w := _player.weapon
		w._view_base = w.data.hip_position
		w._view.position = w._view_base
		_player._pitch = 0
		_player._apply_look()
		await _frames(4)
		_body.pose_arms()
		if "--mesh" in OS.get_cmdline_user_args():
			_dump(id)
			for pitch in range(-80, 81, 1 if "--fine" in OS.get_cmdline_user_args() else 5):
				if pitch == 0:
					continue
				_player._pitch = deg_to_rad(pitch)
				_player._apply_look()
				_body.pose_arms()
				_dump(id+"_pitch_"+str(pitch))
			_player._pitch = 0
			_player._apply_look()
			for p in [0.12,0.24,0.36,0.5,0.8,0.9,0.98]:
				w._view.set_reassembly_progress(p)
				_body.pose_arms()
				_dump(id+"_split_"+str(p))
			w._view.set_reassembly_progress(1.0)
			_body.pose_arms()
		if DisplayServer.get_name() == "headless":
			await _motion(id)
			continue
		var grip := w.grip_transform()
		var center := Vector3(0,0.012,-0.09) if id != "obsidian_pistol" else Vector3(0,0,0)
		var front := Vector3(0,-0.004,-0.166)
		if id == "gatling": front = Vector3(-0.018,0.082,-0.134)
		if id == "rifle": front = Vector3(0,0.025,-0.213)
		if id == "shotgun": front = Vector3(0,0.03,-0.20)
		if id == "obsidian_pistol": front = Vector3(0,-0.012,0)
		var views: Array[Image] = []
		_player.view_camera.make_current()
		views.append(await _frame())
		_inspect.make_current()
		for offset: Vector3 in [Vector3(-0.51,-0.09,0.025),Vector3(0.51,-0.095,-0.14)]:
			_inspect.look_at_from_position(grip*(center+offset),grip*center)
			views.append(await _frame())
		var rear := Vector3(0,0.006,0.084) if id == "gatling" else Vector3(0,-0.016,0)
		var angle := Vector3(0.24,0.035,-0.07) if id == "gatling" else Vector3(0.19,-0.234,-0.095)
		for shot in [[front,angle], [rear,Vector3(0.213,-0.095,0.08)],[front,Vector3(-0.22,0.074,-0.065)]]:
			_inspect.look_at_from_position(grip*(shot[0]+shot[1]),grip*shot[0])
			views.append(await _frame())
		_sheet(id,views)
		await _angles(id, center)
		await _motion(id)
	print("Hand fitting complete")
	get_tree().quit(1 if _failed else 0)

func _angles(id: String, center: Vector3) -> void:
	var views: Array[Image] = []
	for pitch in [-55, -45, 45]:
		_player._pitch = deg_to_rad(pitch)
		_player._apply_look()
		_body.pose_arms()
		_player.view_camera.make_current()
		views.append(await _frame())
		var xf := _player.weapon.grip_transform()
		_inspect.make_current()
		_inspect.look_at_from_position(xf * (center + Vector3(0.55, -0.09, 0.16)),
			xf * center, xf.basis.y.normalized())
		views.append(await _frame())
	_sheet(id + "_pitch", views)
	_player._pitch = 0
	_player._apply_look()
	_body.pose_arms()


func _motion(id: String) -> void:
	var w := _player.weapon
	var views: Array[Image] = []
	var model := w._view as Node3D
	var pivot := Vector3(0,0.012,-0.084) if id != "obsidian_pistol" else Vector3.ZERO
	for pose in ["secondary","spring","split"]:
		match pose:
			"secondary":
				w.aiming = w.can_ads()
				w._view_base = w.data.ads_position if w.aiming else w.data.hip_position+w.data.spin_brace_offset
				_player.view_camera.fov = w.fov_for(75.0)
			"spring":
				w.aiming = false
				w._view_base = w.data.hip_position
				w._spring.kick(Vector3.BACK*w.data.view_kick_back,Vector3.RIGHT*w.data.view_kick_pitch)
			"split":
				w._spring.reset()
				model.set_reassembly_progress(0.5)
		w._apply_view_pose(0.0)
		_body.pose_arms()
		if "--mesh" in OS.get_cmdline_user_args() and pose != "split": _dump(id+"_"+pose)
		if DisplayServer.get_name() != "headless":
			_player.view_camera.make_current()
			views.append(await _frame())
			var xf := model.global_transform
			_inspect.make_current()
			var offset := Vector3(0.53,-0.11,-0.16) if pose != "spring" else Vector3(-0.52,0.09,0.07)
			_inspect.look_at_from_position(xf*(pivot+offset),xf*pivot)
			views.append(await _frame())
		_player.view_camera.fov = 75.0
	model.set_reassembly_progress(1.0)
	_player.view_camera.make_current()
	if not views.is_empty(): _sheet(id+"_motion",views)

func _frame() -> Image:
	await _frames(3)
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()

func _sheet(id: String, shots: Array[Image]) -> void:
	var size := Vector2i(640,360)
	var sheet := Image.create_empty(2*size.x,3*size.y,false,shots[0].get_format())
	for i in shots.size():
		shots[i].resize(size.x,size.y,Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(shots[i],Rect2i(Vector2i.ZERO,size),Vector2i(i%2,floori(i/2.0))*size)
	if sheet.save_jpg(_out_dir.path_join(id+".jpg"),0.95) != OK: _failed = true

func _dump(id: String) -> void:
	var view := _player.weapon._view as Node3D
	var inv := view.global_transform.affine_inverse()
	var file := FileAccess.open(_out_dir.path_join(id+".tsv"),FileAccess.WRITE)
	if file == null:
		_failed = true
		push_error("Could not write hand pose " + id)
		return
	for child in view.get_node("Model").find_children("*","MeshInstance3D",true,false):
		var piece := child as MeshInstance3D
		if not piece.is_visible_in_tree() or not piece.mesh: continue
		var verts := (inv * piece.global_transform) * piece.mesh.get_faces()
		for point in verts:
			file.store_line("%s\t%.4f\t%.4f\t%.4f" % [piece.name,point.x*1000,point.y*1000,point.z*1000])

	var skeleton := _body._skeleton
	for side in ["L","R"]:
		var part := _body.find_child("GEO_m_forearm_"+side,true,false) as MeshInstance3D
		var mesh := part.mesh as ArrayMesh
		var arr := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for i in mesh.get_blend_shape_count():
			if part.get_blend_shape_value(i) > 0.99:
				var points: PackedVector3Array = mesh.surface_get_blend_shape_arrays(0)[i][Mesh.ARRAY_VERTEX]
				for j in vertices.size():
					if mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE: vertices[j] += points[j]
					else: vertices[j] = points[j]
		for i in vertices.size():
			var point := Vector3.ZERO
			for j in 4:
				var bind: int = arr[Mesh.ARRAY_BONES][4*i+j]
				var weight: float = arr[Mesh.ARRAY_WEIGHTS][4*i+j]
				if weight > 0:
					var bone := skeleton.find_bone(part.skin.get_bind_name(bind))
					point += weight * (skeleton.get_bone_global_pose(bone) * part.skin.get_bind_pose(bind) * vertices[i])
			vertices[i] = inv * skeleton.global_transform * point
		for i in indices:
			var p := vertices[i]*1000
			file.store_line("hand%s\t%.4f\t%.4f\t%.4f" % [side,p.x,p.y,p.z])

func _frames(count: int) -> void:
	for i in count: await get_tree().process_frame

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
