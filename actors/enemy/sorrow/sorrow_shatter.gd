class_name SorrowShatter
extends SlothShatter
## Exclusive Sorrow death shatter: deep-sea tear crystals that fracture outward
## in low-buoyancy mist arcs and vaporize into cold abyssal droplets & fog.
const SORROW_RESERVE_KEY := &"sorrow_prepared_shatter"
static var _hulls: Dictionary = {}
var _base_scales: Array[Vector3] = []
var _shatter_mat: ShaderMaterial
var _mist_plumes: Array[MeshInstance3D] = []
var _mist_base_pos: Array[Vector3] = []
var _retiring := false
var _retire_queue: Array[RigidBody3D] = []
var _lifetime := 1.85

static func prepare_shapes() -> void:
	SlothShatter.prepare_templates()
	if _hulls.size() == SlothShatter._templates.size():
		return
	for i in SlothShatter._templates.size():
		if not _hulls.has(i):
			_hulls[i] = (SlothShatter._templates[i].mesh as Mesh).create_convex_shape()

static func prepare_for(visual: Node3D, source: ShaderMaterial) -> SorrowShatter:
	var existing := visual.get_meta(SORROW_RESERVE_KEY) as SorrowShatter if visual.has_meta(SORROW_RESERVE_KEY) else null
	if is_instance_valid(existing):
		return existing
	var burst := SorrowShatter.new()
	burst.prepare(source)
	visual.set_meta(SORROW_RESERVE_KEY, burst)
	visual.tree_exiting.connect(burst._discard_unused, CONNECT_ONE_SHOT)
	return burst

static func take(visual: Node3D, source: ShaderMaterial) -> SorrowShatter:
	var burst := prepare_for(visual, source)
	visual.remove_meta(SORROW_RESERVE_KEY)
	return burst

func prepare(_source: ShaderMaterial) -> void:
	if not fragments.is_empty():
		return
	prepare_shapes()
	var source_base := Color(0.012, 0.08, 0.26)
	if _source != null:
		var param: Variant = _source.get_shader_parameter("base_color")
		if param is Color:
			source_base = param as Color
	_shatter_mat = EnemyVfxStyle.make_shatter_material(
		3,
		source_base,
		Color(0.10, 0.58, 0.96),
		Color(0.74, 0.96, 1.0),
		0.17
	)
	_material = _shatter_mat
	for i in _templates.size():
		var template: Dictionary = _templates[i]
		var piece := RigidBody3D.new()
		piece.collision_layer = CollisionLayers.NONE
		piece.collision_mask = CollisionLayers.NONE
		piece.freeze = true
		piece.mass = 0.05
		piece.gravity_scale = 0.42
		piece.linear_damp = 1.35
		piece.angular_damp = 1.6
		var mesh := MeshInstance3D.new()
		mesh.mesh = template.mesh
		mesh.material_override = _shatter_mat
		piece.add_child(mesh)
		var shape := CollisionShape3D.new()
		shape.shape = _hulls[i]
		piece.add_child(shape)
		add_child(piece)
		fragments.append({"node": piece, "part": template.part, "released": true})
		_base_scales.append(Vector3.ONE)
	hide()
	set_physics_process(false)

func build(visual: SlothVisual, point: Vector3, direction: Vector3) -> void:
	prepare(visual.crystal_material())
	var surge := EnemyVfxStyle.preset_surge()
	_lifetime = 1.65 * EnemyVfxStyle.debris_scale()
	_shatter_mat.set_shader_parameter("preset_surge", surge)
	_shatter_mat.set_shader_parameter("fracture_age", 0.0)
	impact_point = point
	impact_direction = direction.normalized() if direction.length_squared() > 0.001 else Vector3.FORWARD
	var poses := {}
	var centroid := Vector3.ZERO
	for i in _templates.size():
		var template: Dictionary = _templates[i]
		var bone := visual.skeleton.find_bone(PART_BONE.get(template.part, "Spine"))
		if not poses.has(bone):
			poses[bone] = visual.skeleton.get_bone_global_pose(bone) * visual.skeleton.get_bone_global_rest(bone).affine_inverse() if bone >= 0 else Transform3D.IDENTITY
		var xf: Transform3D = visual.model.global_transform * poses[bone] * (template.transform as Transform3D)
		centroid += xf.origin
		var piece := fragments[i].node as RigidBody3D
		var mesh := piece.get_child(0) as MeshInstance3D
		var shape := piece.get_child(1) as CollisionShape3D
		var sc := xf.basis.get_scale()
		_base_scales[i] = sc
		mesh.scale = sc
		shape.scale = sc
		piece.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
		# Tear crystals burst outward and drift buoyantly upward into cold mist
		var outward := (xf.origin - point).normalized()
		var swirl := Vector3(sin(float(i) * 2.1) * 1.4, 2.2 + 0.7 * cos(float(i) * 1.3), cos(float(i) * 2.1) * 1.4)
		piece.collision_mask = CollisionLayers.WORLD
		piece.freeze = false
		piece.sleeping = false
		piece.linear_velocity = outward * (2.6 + 0.75 * surge) + impact_direction * 1.65 + swirl
		piece.angular_velocity = Vector3(sin(float(i) * 1.4), cos(float(i) * 1.9), 0.6) * 4.2

	centroid /= maxf(float(_templates.size()), 1.0)
	_spawn_vapor_mist(centroid, surge)
	EnemyVfxStyle.attach_death_flash_light(self, Color(0.24, 0.78, 1.0), to_local(centroid), 5.6, 5.4, 0.12)
	started = true
	show()
	set_physics_process(true)

func _spawn_vapor_mist(origin: Vector3, surge: float) -> void:
	var plume_count := 6 if surge < 0.5 else 10
	var drop_m := EnemyVfxStyle.teardrop_mesh(0.11, 0.28)
	var mist_mat := EnemyVfxStyle.make_trail_material(
		0, Color(0.06, 0.48, 0.94), Color(0.72, 0.96, 1.0), 0.42
	)
	for i in plume_count:
		var a := float(i) * TAU / float(plume_count)
		var ring_r := 0.24 + 0.30 * fposmod(float(i) * 0.618, 1.0)
		var pos := origin + Vector3(cos(a) * ring_r, -0.25 + float(i % 3) * 0.22, sin(a) * ring_r)
		var ribbon := MeshInstance3D.new()
		ribbon.mesh = EnemyVfxStyle.crossed_trail_mesh(0.28 if surge < 0.5 else 0.44, 0.68 if surge < 0.5 else 1.05)
		ribbon.material_override = mist_mat
		# Fan outward diagonally like vaporizing ocean spray
		ribbon.rotation = Vector3(-0.62 - float(i % 3) * 0.16, a, 0.0)
		ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ribbon)
		ribbon.global_position = pos
		_mist_plumes.append(ribbon)
		_mist_base_pos.append(pos)
	# Floating abyssal tear droplets suspended in the mist
	var drop_mat := EnemyVfxStyle.make_projectile_material(
		0, Color(0.08, 0.56, 0.98), Color(0.74, 0.96, 1.0), 0.27
	)
	for j in (5 if surge < 0.5 else 9):
		var a2 := float(j) * TAU / 7.0 + 0.3
		var dpos := origin + Vector3(cos(a2) * 0.72, 0.08 + float(j % 3) * 0.34, sin(a2) * 0.72)
		var drop := MeshInstance3D.new()
		drop.mesh = drop_m
		drop.material_override = drop_mat
		drop.rotation = Vector3(PI * 0.42, a2, 0.0)
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(drop)
		drop.global_position = dpos
		_mist_plumes.append(drop)
		_mist_base_pos.append(dpos)

func _physics_process(delta: float) -> void:
	elapsed += delta
	var age := clampf(elapsed / maxf(_lifetime, 0.01), 0.0, 1.0)
	_shatter_mat.set_shader_parameter("fracture_age", age)
	for idx in _mist_plumes.size():
		var plume := _mist_plumes[idx]
		if not is_instance_valid(plume):
			continue
		plume.global_position = _mist_base_pos[idx] + Vector3(0.0, elapsed * (0.85 + float(idx % 3) * 0.28), 0.0)
		var s := clampf(sin(age * PI) * 1.25, 0.01, 1.25)
		plume.scale = Vector3.ONE * s
	if elapsed >= _lifetime:
		if not _retiring:
			_retiring = true
			hide()
			for fragment in fragments:
				var piece := fragment.node as RigidBody3D
				if is_instance_valid(piece):
					piece.freeze = true
					piece.collision_mask = CollisionLayers.NONE
					_retire_queue.append(piece)
		for _i in mini(8, _retire_queue.size()):
			var piece := _retire_queue.pop_back() as RigidBody3D
			if is_instance_valid(piece):
				piece.queue_free()
		if _retire_queue.is_empty():
			queue_free()
