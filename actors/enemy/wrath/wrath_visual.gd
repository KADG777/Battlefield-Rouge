class_name WrathVisual
extends SlothVisual
## Authored faceted additions follow the existing 24-bone crystal body.
const GUARD_GEAR := preload("res://actors/enemy/wrath/wrath_guard_gear.gd")
const GRIP := preload("res://actors/enemy/wrath/wrath_guard_grip.gd")
var pressure := 0.0
var telegraph := 0.0
var _shield_seams: Array[StandardMaterial3D] = []
var _last_shield_pressure := -1.0
var _pages: Array[Node3D] = []
var _tear_age := -1.0
var _grip: GRIP
var _base_pitch := 0.0
var _prev_telegraph := 0.0

func _build() -> void:
	if _built:
		return
	_built = true
	_auto_locomotion = false
	_crystal = CRYSTAL.duplicate() as ShaderMaterial
	_crystal.set_shader_parameter("base_color", Color(0.36, 0.025, 0.035))
	_crystal.set_shader_parameter("emission_color", Color(1.0, 0.055, 0.015))
	_crystal.set_shader_parameter("rim_color", Color(0.92, 0.18, 0.08))
	_crystal.set_shader_parameter("roughness_value", 0.26)
	_crystal.set_shader_parameter("inner_glow", 0.06)
	model = BODY.instantiate() as Node3D
	add_child(model)
	for child in model.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).material_override = _crystal
	for child in model.find_children("*", "Skeleton3D", true, false):
		skeleton = child as Skeleton3D
		break
	for child in model.find_children("*", "AnimationPlayer", true, false):
		animation = child as AnimationPlayer
		break
	if animation != null:
		EnemyLocomotionRig.prepare_looping_library(animation, ["idle", "walk", "run"])
	_configure_locomotion()
	_outfit = Node3D.new()
	_outfit.name = "FracturedSilhouette"
	add_child(_outfit)
	_metal = _material(Color(0.86, 0.82, 0.78), 0.35, 0.26)
	_dark = _material(Color(0.10, 0.015, 0.025), 0.4, 0.26)
	_light = _material(Color(1.0, 0.075, 0.015), 0.25, 0.25)
	_light.emission_enabled = true
	_light.emission = Color(1.0, 0.035, 0.008)
	_light.emission_energy_multiplier = 1.2
	var actor := get_parent() as WrathRealmEnemy
	var guard := actor != null and not actor.is_boss
	if guard and kind != WrathRealmEnemy.Variant.READER:
		_build_guard_clothes()
	if kind == 0:
		var shoulder := _follow("Spine", "HeadArmLance")
		_build_lance(shoulder)
		_base_pitch = -0.16
		model.rotation.x = _base_pitch
	elif kind == 1:
		_build_pressure_shield()
		_base_pitch = 0.0
		model.scale = Vector3(1.25, 0.88, 1.15)
	elif kind == WrathRealmEnemy.Variant.READER:
		_base_pitch = 0.0
		_build_reader()
	else:
		for bone_prefix in ["Left", "Right"]:
			var saw := _follow(bone_prefix + "ForeArm", "SerratedArm")
			var forearm := skeleton.get_bone_global_rest(skeleton.find_bone(bone_prefix + "ForeArm")).origin
			var hand := skeleton.get_bone_global_rest(skeleton.find_bone(bone_prefix + "Hand")).origin
			var blade := Node3D.new()
			saw.add_child(blade)
			blade.position = forearm.lerp(hand, 0.6)
			if guard:
				_build_rip_saw(blade, (hand - forearm).normalized())
				continue
			blade.quaternion = Quaternion(Vector3.RIGHT, (hand - forearm).normalized())
			_plate(blade, Vector3.ZERO, Vector3(0.70, 0.19, 0.24), _dark)
			for i in 6:
				_spike(blade, Vector3(-0.3 + i * 0.12, 0, -0.08), Vector3(-0.27 + i * 0.12, 0, -0.42), 0.10)
		_base_pitch = -0.18
		model.rotation.x = _base_pitch
		model.scale = Vector3(1.05, 1.12, 1.0)
	_outfit.transform = model.transform
	play_motion("idle")
	if animation != null:
		animation.advance(0)
	_update_bones()
	_update_sidearm()
	WrathShatter.prepare_for(self, _crystal)

func _equip(parent: Node3D, mesh: Mesh, label: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	parent.add_child(part)
	return part

func _build_guard_clothes() -> void:
	var shoulders := _follow("Chest", "KilnMantle")
	var belt := _follow("Hips", "SplitApron")
	_equip(shoulders, GUARD_GEAR.garment(kind, true), "LayeredHide")
	_equip(belt, GUARD_GEAR.garment(kind, false), "LeatherPanels")
	var hide := _material(Color("563831"), 0.03, 0.83)
	var copper := _material(Color("b5835a"), 0.48, 0.54)
	var band := _torus(belt, Vector3(0, 1.06, 0.0), 0.23, 0.033, hide)
	band.scale.z = 0.76
	_plate(belt, Vector3(0.03, 1.065, -0.196), Vector3(0.105, 0.087, 0.042), copper)
	var sash := _plate(shoulders, Vector3(0.025, 1.37, -0.161), Vector3(0.088, 0.49, 0.049), hide)
	sash.rotation.z = -0.65
	if kind == 2:
		var cross_strap := _plate(shoulders, Vector3(-0.02, 1.37, -0.183), Vector3(0.084, 0.48, 0.046), hide)
		cross_strap.rotation.z = 0.65
	elif kind == 1:
		var collar := _torus(shoulders, Vector3(0, 1.61, 0.015), 0.196, 0.043, copper)
		collar.scale.z = 0.78
	# One shoulder carries the lance yoke. The shield bearer wears two shorter caps.
	if kind != 2:
		for prefix in (["Left"] if kind == 0 else ["Left", "Right"]):
			var pivot := _follow(prefix + "Arm", "CeramicPauldron" + prefix)
			var joint := skeleton.get_bone_global_rest(skeleton.find_bone(prefix + "Arm")).origin
			var rim := _plate(pivot, joint, Vector3(0.35, 0.25, 0.34), hide)
			rim.rotation.z = -0.19 if prefix == "Left" else 0.19
			_plate(pivot, joint + Vector3.UP * 0.041, Vector3(0.33, 0.21, 0.35), _metal)

func _build_lance(shoulder: Node3D) -> void:
	var stock := _material(Color("665045"), 0.29, 0.66)
	var shaft := Node3D.new()
	shaft.name = "BarbedKilnLance"
	shaft.rotation.y = PI * 0.5
	shaft.position = Vector3(-0.34, 1.65, -1.07)
	shoulder.add_child(shaft)
	_line(shaft, Vector3(-1.32, 0, 0), Vector3(0.10, 0, 0), 0.065, stock)
	for offset: float in [-1.13, -0.86, -0.31, -0.15]:
		_line(shaft, Vector3(offset - 0.045, 0, 0), Vector3(offset + 0.045, 0, 0), 0.083, _metal)
	_equip(shaft, GUARD_GEAR.blade(false), "BarbedSteel")
	_line(shaft, Vector3(-0.14, 0.027, 0.072), Vector3(0.63, 0.027, 0.072), 0.017, _light)
	_line(shaft, Vector3(-0.14, 0.027, -0.072), Vector3(0.63, 0.027, -0.072), 0.017, _light)
	_plate(shoulder, Vector3(-0.30, 1.62, -0.01), Vector3(0.38, 0.22, 0.37), stock)
	for side: float in [-1.0, 1.0]:
		_spike(shoulder, Vector3(side * 0.24, 1.60, 0.13), Vector3(side * 0.46, 1.81, 0.36), 0.083)

func _build_rip_saw(mount: Node3D, axis: Vector3) -> void:
	var edge := Vector3.FORWARD.slide(axis).normalized()
	mount.basis = Basis(axis, edge, axis.cross(edge))
	_equip(mount, GUARD_GEAR.blade(true), "ForgedSaw")
	_plate(mount, Vector3(-0.08, -0.01, 0), Vector3(0.40, 0.22, 0.24), _dark)
	for x: float in [-0.19, 0.04]:
		var cuff := _torus(mount, Vector3(x, -0.03, 0), 0.106, 0.021, _metal)
		cuff.rotation.z = PI * 0.5
	for sign_z: float in [-1.0, 1.0]:
		_line(mount, Vector3(0.02, 0.025, sign_z * 0.062),
			Vector3(0.32, 0.025, sign_z * 0.062), 0.012, _light)

func _build_pressure_shield() -> void:
	var shield := _follow("Spine", "PressureShield")
	_grip = GRIP.new()
	_grip.anchor = "Spine"
	_grip.left = Vector3(-0.27, 1.14, -0.05)
	_grip.right = Vector3(0.27, 1.14, -0.05)
	skeleton.add_child(_grip)
	var glaze := _material(Color("e9d8c8"), 0.08, 0.48)
	var fired := _material(Color("b0998c"), 0.10, 0.67)
	var binding := _material(Color("584041"), 0.52, 0.57)
	_plate(shield, Vector3(0, 0.99, -0.33), Vector3(1.22, 1.02, 0.29), _dark)
	# A raised regulator and vented spine connect the six plates. The charge
	# seams remain visible on each side, and the grips sit behind the shield.
	_plate(shield, Vector3(0, 0.99, -0.52), Vector3(0.18, 0.94, 0.13), binding)
	_torus(shield, Vector3(0, 1.025, -0.61), 0.126, 0.022, fired, Vector3(PI * 0.5, 0, 0))
	_plate(shield, Vector3(0, 1.025, -0.61), Vector3(0.17, 0.17, 0.067), binding)
	for y: float in [0.72, 0.80, 1.25, 1.33]:
		_plate(shield, Vector3(0, y, -0.591), Vector3(0.117, 0.026, 0.02), fired)
	for side in [-1.0, 1.0]:
		var foot := Vector3(side * 0.27, 0.94, -0.19)
		_polyline(shield, PackedVector3Array([foot, foot + Vector3(0, 0.03, 0.14),
			foot + Vector3(0, 0.30, 0.14), foot + Vector3(0, 0.34, 0)]), 0.031, binding)
		var strut := _plate(shield, Vector3(side * 0.27, 1.02, -0.16), Vector3(0.14, 0.78, 0.20), binding)
		strut.rotation.z = side * 0.18
		var collar := _plate(shield, Vector3(side * 0.5, 1.39, -0.29), Vector3(0.29, 0.39, 0.24), fired)
		collar.rotation.z = side * -0.29

	for row in 3:
		var seam := _material(Color("432628"), 0.02, 0.49)
		seam.emission_enabled = true
		seam.emission = Color("ff6b25")
		seam.emission_energy_multiplier = 0.0
		_shield_seams.append(seam)
		for side in [-1.0, 1.0]:
			var tile := Node3D.new()
			tile.position = Vector3(side * (0.28 + 0.035 * (row % 2)), 0.63 + row * 0.31 + side * 0.028, -0.46 + 0.016 * row)
			tile.rotation = Vector3(-0.06 + 0.065 * row, side * 0.24, -side * (0.08 + row * 0.018))
			shield.add_child(tile)
			var width: float = [0.49, 0.57, 0.51][row]
			_plate(tile, Vector3(0, 0, 0.050), Vector3(width + 0.035, 0.35, 0.23), fired)
			_plate(tile, Vector3.ZERO, Vector3(width, 0.315, 0.19), glaze)
			var split := Vector3(side * 0.024, 0.011, -0.124)
			var shoulder := Vector3(side * -0.12, 0.034, -0.093)
			_line(tile, Vector3(side * -0.18, 0.112, -0.064), shoulder, 0.009, seam)
			_line(tile, shoulder, split, 0.009, seam)
			_line(tile, split, Vector3(side * 0.118, -0.118, -0.078), 0.009, seam)
			_line(tile, split, Vector3(side * 0.139, 0.105, -0.070), 0.006, seam)

func _build_reader() -> void:
	var chest := _follow("Chest", "FoldedGazette")
	for side: float in [-1.0, 1.0]:
		var lapel := _plate(chest, Vector3(side * 0.11, 1.47, -0.126), Vector3(0.093, 0.29, 0.045), _dark)
		lapel.rotation.z = -side * 0.42
	var tie := _plate(chest, Vector3(0, 1.45, -0.16), Vector3(0.082, 0.32, 0.038), _dark)
	tie.rotation.z = 0.13
	# 左手报纸，右手侧枪：报纸完好时它照样开枪，只是慢；报纸碎了射速翻倍。
	var page := _equip(chest, GUARD_GEAR.newspaper(-1), "GazetteLeft")
	page.position = Vector3(0, 1.40, -0.30)
	_pages.append(page)
	var title := Label3D.new()
	title.text = "熔城晚报"
	title.font_size = 42
	title.pixel_size = 0.00145
	title.outline_size = 0
	title.modulate = Color("403231")
	title.rotation.y = PI
	title.position = Vector3(-0.177, 0.155, -0.007)
	page.add_child(title)
	_build_reader_sidearm()
	_grip = GRIP.new()
	skeleton.add_child(_grip)


## 右手那把侧枪：报纸完好时是手枪，报纸碎了换成突击步枪。
## 两把都套同一套水晶材质，和小怪的身体保持一致。
const READER_PISTOL := preload("res://assets/models/wrath_guns/Pistol_1.obj")
const READER_RIFLE := preload("res://assets/models/wrath_guns/AssaultRifle2_1.obj")
## OBJ 原始尺寸约 1.8 / 5.2 米，缩到真实枪械大小。
const GUN_SCALE := 0.16
## 枪用身体水晶外壳的双面副本（OBJ 法线不统一，单面会被整块剔除）。

var _gun_material: Material
## 握把在模型局部坐标里的位置（实测）：手枪是那块 DarkWood 面组的中心，
## AK 没有独立握把面组，按包围盒的后下方比例取。
## 手心落点要再往握把下方压一点，否则看上去像握着枪身。
const PISTOL_GRIP := Vector3(-1.65, -0.62, 0.0)
const RIFLE_GRIP := Vector3(-1.95, -1.02, 0.95)

var _sidearm_pistol: MeshInstance3D
var _sidearm_rifle: MeshInstance3D

var _gun_pivots: Array[Node3D] = []
var _gun_bone := -1

func _build_reader_sidearm() -> void:
	# 挂到 chest（和报纸同一坐标系），位置每帧跟手骨姿态走。
	var chest := _follow("Chest", "ReaderSidearm")
	if skeleton != null:
		_gun_bone = skeleton.find_bone("RightHand")
	_sidearm_pistol = _mount_gun(chest, READER_PISTOL, PISTOL_GRIP)
	_sidearm_rifle = _mount_gun(chest, READER_RIFLE, RIFLE_GRIP)
	_sidearm_rifle.visible = false
	_update_sidearm()


## 手骨原点是腕关节，掌心比它偏上一点，这里补位移让握把落到手上。
const GUN_ANCHOR_NUDGE := Vector3(0.02, 0.19, -0.02)

func _update_sidearm() -> void:
	if skeleton == null or _gun_bone < 0:
		return
	var anchor := skeleton.get_bone_global_pose(_gun_bone).origin + GUN_ANCHOR_NUDGE
	for pivot in _gun_pivots:
		pivot.position = anchor


func _mount_gun(parent: Node3D, mesh: Mesh, grip: Vector3) -> MeshInstance3D:
	var pivot := Node3D.new()
	pivot.name = "GunPivot"
	# 模型枪管沿 +X：绕 Y +90° 指向角色前方（-Z）。
	pivot.rotation = Vector3(0, PI * 0.5, 0)
	parent.add_child(pivot)
	_gun_pivots.append(pivot)
	var inst := MeshInstance3D.new()
	inst.mesh = _outward_mesh(mesh)
	inst.material_override = _crystal
	inst.scale = Vector3.ONE * GUN_SCALE
	# 把握把平移到枢轴原点，这样枪就是被"握住"而不是穿过手心。
	inst.position = -grip * GUN_SCALE
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(inst)
	return inst


## 这批 OBJ 的三角形绕序和顶点法线互相矛盾，单面水晶 shader 会把 AK 整块剔掉。
## 这里逐三角形比对"面法线 × 顶点法线"，方向相反的翻转绕序，一次性修好再缓存。
static var _outward_cache := {}

func _outward_mesh(mesh: Mesh) -> Mesh:
	var source := mesh as ArrayMesh
	if source == null:
		return mesh
	var key := source.resource_path
	if _outward_cache.has(key):
		return _outward_cache[key]
	var out := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if indices.is_empty():
			for i in verts.size():
				indices.append(i)
		var flipped := 0
		for tri in int(indices.size() / 3):
			var i0 := indices[tri * 3]
			var i1 := indices[tri * 3 + 1]
			var i2 := indices[tri * 3 + 2]
			var face := (verts[i1] - verts[i0]).cross(verts[i2] - verts[i0])
			var average := normals[i0] + normals[i1] + normals[i2]
			if face.dot(average) < 0.0:
				indices[tri * 3 + 1] = i2
				indices[tri * 3 + 2] = i1
				flipped += 1
		arrays[Mesh.ARRAY_INDEX] = indices
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, source.surface_get_material(surface))
		if flipped > 0:
			print("[gun] %s surface %d: flipped %d/%d triangles outward" % [
				key.get_file(), surface, flipped, int(indices.size() / 3)])
	_outward_cache[key] = out
	return out


## 枪用水晶 shader 的独立副本：小怪压在同一份材质上，身体的 emission 会
## 被 _process 每帧改写，枪要留一份自己的、更暗的辉光。
var _gun_crystal: ShaderMaterial

func gun_crystal() -> ShaderMaterial:
	if _gun_crystal == null:
		_gun_crystal = _crystal.duplicate() as ShaderMaterial
		# 枪的面片比身体小，同样的辉光会糊成白色，整体压暗后再给一点内部光。
		_gun_crystal.set_shader_parameter("base_color", Color(0.22, 0.015, 0.02))
		_gun_crystal.set_shader_parameter("emission_color", Color(0.28, 0.02, 0.008))
		_gun_crystal.set_shader_parameter("rim_color", Color(0.55, 0.10, 0.05))
		_gun_crystal.set_shader_parameter("emission_strength", 0.04)
		_gun_crystal.set_shader_parameter("inner_glow", 0.02)
	return _gun_crystal


## 当前那把枪的枪口世界坐标：从握把（枢轴原点）沿枪管方向推到模型末端。
func muzzle_position() -> Vector3:
	var gun: MeshInstance3D = null
	if is_instance_valid(_sidearm_rifle) and _sidearm_rifle.visible:
		gun = _sidearm_rifle
	elif is_instance_valid(_sidearm_pistol):
		gun = _sidearm_pistol
	if gun == null or gun.mesh == null:
		return global_position + Vector3.UP * 1.15
	var grip_x := RIFLE_GRIP.x if gun == _sidearm_rifle else PISTOL_GRIP.x
	var aabb := gun.mesh.get_aabb()
	var reach := ((aabb.position.x + aabb.size.x) - grip_x) * GUN_SCALE
	# 用角色的前向而不是枪自身的 basis：枪是挂在胸口姿态节点上的，
	# 继承了一点上身前倾，按 basis 推会把枪口算到膝盖高度去。
	return gun.global_position + (-global_basis.z).normalized() * reach


func gun_material() -> Material:
	if _gun_material == null:
		# 小怪同款水晶观感：暗红底 + 强边缘光 + 清漆高光 + 半透。
		# 必须双面（这批 OBJ 法线不统一），所以用水晶 shader 会过曝，改用可调材质。
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.28, 0.02, 0.03, 0.94)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.metallic = 0.70
		mat.roughness = 0.12
		mat.rim_enabled = true
		mat.rim = 1.2
		mat.rim_tint = 0.7
		mat.clearcoat_enabled = true
		mat.clearcoat = 1.0
		mat.clearcoat_roughness = 0.08
		mat.emission_enabled = true
		mat.emission = Color(0.85, 0.10, 0.03)
		mat.emission_energy_multiplier = 0.35
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_gun_material = mat
	return _gun_material

func tear_paper() -> void:
	if _tear_age < 0.0:
		_tear_age = 0.0
	# 报纸一碎就把手枪换成突击步枪。
	if is_instance_valid(_sidearm_pistol):
		_sidearm_pistol.visible = false
	if is_instance_valid(_sidearm_rifle):
		_sidearm_rifle.visible = true

func _update_reader(delta: float, actor: WrathRealmEnemy) -> void:
	if _tear_age < 0.0:
		return
	if _tear_age < 0.60:
		_tear_age = minf(0.60, _tear_age + delta)
		for i in _pages.size():
			var side := -1.0 if i == 0 else 1.0
			var t := _tear_age
			_pages[i].position = Vector3(side * 0.87 * t, 1.40 + 0.48*t - 2.9*t*t, -0.30 - 0.42*t)
			_pages[i].rotation = Vector3(t * 2.5, side * t * 2.9, side * t * 1.7)
			_pages[i].visible = t < 0.60
	_grip.left = Vector3(-0.22, 1.44, -0.28)
	_grip.right = Vector3(0.27, 1.43, -0.22)
	if actor.attack_phase == WrathRealmEnemy.Attack.RUSH:
		_grip.right = Vector3(0.12, 1.43, -0.53)
	elif _tear_age < 0.48:
		var fling := sin(PI * _tear_age / 0.48)
		_grip.left.x -= 0.21 * fling
		_grip.right.x += 0.21 * fling

func _update_shield_pressure() -> void:
	if _shield_seams.is_empty() or is_equal_approx(_last_shield_pressure, pressure):
		return
	_last_shield_pressure = pressure
	for row in _shield_seams.size():
		var level := smoothstep(0.04, 0.90, pressure * _shield_seams.size() - row)
		_shield_seams[row].albedo_color = Color("432628").lerp(Color("ff922f"), level)
		_shield_seams[row].emission_energy_multiplier = level * 2.35

func _spike(parent: Node3D, start: Vector3, end: Vector3, radius: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = radius
	mesh.height = start.distance_to(end)
	mesh.radial_segments = 4
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _light
	parent.add_child(node)
	node.position = (start + end) * 0.5
	node.quaternion = Quaternion(Vector3.UP, (end - start).normalized())

func _configure_locomotion() -> void:
	match kind:
		0:
			_locomotion.walk_ref_speed = 3.5
			_locomotion.run_ref_speed = 6.2
			_locomotion.run_threshold = 4.4
			_locomotion.stride_freq = 1.95
			_locomotion.max_pitch = 0.24
			_locomotion.max_bank = 0.24
			_locomotion.bob_height = 0.055
			_locomotion.sway_x = 0.026
			_locomotion.twist_y = 0.085
		1:
			# Shield bearer keeps heavy stomping cadence rather than light sprint.
			_locomotion.walk_ref_speed = 2.8
			_locomotion.run_ref_speed = 5.4
			_locomotion.run_threshold = 7.5
			_locomotion.stride_freq = 1.65
			_locomotion.max_pitch = 0.15
			_locomotion.max_bank = 0.12
			_locomotion.bob_height = 0.042
			_locomotion.sway_x = 0.036
			_locomotion.twist_y = 0.05
		WrathRealmEnemy.Variant.READER:
			_locomotion.walk_ref_speed = 3.0
			_locomotion.run_ref_speed = 7.2
			_locomotion.run_threshold = 4.6
			_locomotion.stride_freq = 2.05
			_locomotion.max_pitch = 0.28
			_locomotion.max_bank = 0.26
			_locomotion.bob_height = 0.058
			_locomotion.sway_x = 0.030
			_locomotion.twist_y = 0.085
		_:
			_locomotion.walk_ref_speed = 3.6
			_locomotion.run_ref_speed = 6.5
			_locomotion.run_threshold = 4.2
			_locomotion.stride_freq = 2.1
			_locomotion.max_pitch = 0.26
			_locomotion.max_bank = 0.28
			_locomotion.bob_height = 0.068
			_locomotion.sway_x = 0.032
			_locomotion.twist_y = 0.10


func play_motion(motion: String) -> void:
	if animation == null or _dead:
		return
	_motion = motion
	if motion == "idle" and _locomotion.move_blend > 0.12 and animation.current_animation in ["walk", "run"]:
		return
	var clip := "idle"
	if motion == "run":
		clip = "run" if animation.has_animation("run") else "walk"
	elif motion == "walk":
		clip = "run" if (_locomotion.should_run() and animation.has_animation("run")) else "walk"
	if animation.has_animation(clip) and animation.current_animation != clip:
		animation.play(clip, 0.15)


func _process(delta: float) -> void:
	if _dead:
		return
	var actor := get_parent() as Enemy
	var time_scale := 1.0
	var stunned := false
	if actor != null:
		time_scale = clampf(actor.boon_time_scale, 0.0, 3.0)
		stunned = actor.boon_stunned
	var dt := _locomotion.step(get_parent() as Node3D, delta)
	_time += dt
	if animation != null:
		if stunned:
			animation.speed_scale = 0.0
		else:
			var stopped_body := get_parent() is CharacterBody3D and _locomotion.move_blend < 0.12 and _locomotion.horiz_speed <= 0.08
			if _motion in ["walk", "run"] and not stopped_body:
				var want := "run" if (_locomotion.should_run() and animation.has_animation("run")) else "walk"
				if animation.has_animation(want) and animation.current_animation != want:
					animation.play(want, 0.14)
				animation.speed_scale = _locomotion.anim_speed_scale * time_scale
			elif _motion == "idle" and _locomotion.move_blend > 0.35:
				if animation.current_animation not in ["walk", "run"]:
					var want := "run" if (_locomotion.should_run() and animation.has_animation("run")) else "walk"
					if animation.has_animation(want):
						animation.play(want, 0.14)
				animation.speed_scale = _locomotion.anim_speed_scale * time_scale
			elif _motion == "idle" and _locomotion.move_blend >= 0.12 and animation.current_animation in ["walk", "run"]:
				animation.speed_scale = _locomotion.anim_speed_scale * time_scale
			else:
				if animation.has_animation("idle") and animation.current_animation != "idle" and _locomotion.move_blend < 0.12:
					animation.play("idle", 0.16)
				animation.speed_scale = time_scale
	var stomp_roll := sin(_locomotion.gait_phase) * (0.048 if kind == 1 else 0.025) * _locomotion.move_blend
	var attack_hunch := -telegraph * (0.14 if kind == 2 else 0.09)
	model.position = Vector3(_locomotion.sway_lat, _locomotion.bob_y, 0.0)
	model.rotation = Vector3(
		_base_pitch + _locomotion.pitch_rad + _locomotion.recoil_pitch + attack_hunch,
		_locomotion.yaw_twist,
		_locomotion.bank_rad + stomp_roll
	)
	_outfit.transform = model.transform
	_update_bones()
	_update_sidearm()
	_light.emission_energy_multiplier = 0.8 + pressure * 3.0 + (0.9 if _tear_age >= 0.0 else 0.0) + telegraph * (1.0 + sin(_time * 16.0))
	# 报纸碎了之后整体更红更亮：自发光与那盏内部光一起抬上去。
	var torn_boost := 0.70 if _tear_age >= 0.0 else 0.0
	_crystal.set_shader_parameter("emission_strength", 0.10 + pressure * 0.6 + torn_boost)
	if not _pages.is_empty():
		_update_reader(dt, actor as WrathRealmEnemy)
	_update_shield_pressure()


func set_cast(amount: float) -> void:
	var clamped := clampf(amount, 0.0, 1.0)
	if _prev_telegraph > 0.50 and clamped <= 0.05:
		_locomotion.trigger_recoil(0.22)
	_prev_telegraph = clamped
	telegraph = clamped

func die(point := Vector3.INF, direction := Vector3.FORWARD) -> void:
	if _dead:
		return
	_dead = true
	if animation != null:
		animation.stop()
	shatter = WrathShatter.take(self, _crystal)
	get_parent().get_parent().add_child(shatter)
	shatter.build(self, global_position + Vector3.UP if point == Vector3.INF else point, direction)
	model.hide()
	_outfit.hide()
