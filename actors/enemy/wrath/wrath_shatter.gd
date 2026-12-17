class_name WrathShatter
extends SlothShatter
## Real rigid bodies reuse the 56 source shards; meshes/hulls are cached.
## Upgraded with charred volcanic basalt & molten-core cooling shader + ember plumes.
const WRATH_RESERVE_KEY := &"wrath_prepared_shatter"
static var _hulls: Dictionary = {}
var _base_scales: Array[Vector3] = []
var _shatter_mat: ShaderMaterial
var _ember_plumes: Array[MeshInstance3D] = []
var _ember_base_pos: Array[Vector3] = []
var _frozen_for_fade := false
var _retiring := false
var _retire_queue: Array[RigidBody3D] = []
var _fade_start := 1.6
var _retire_at := 1.88

static func prepare_shapes() -> void:
	SlothShatter.prepare_templates()
	if _hulls.size() == SlothShatter._templates.size():
		return
	for i in SlothShatter._templates.size():
		if not _hulls.has(i):
			_hulls[i] = (SlothShatter._templates[i].mesh as Mesh).create_convex_shape()

static func prepare_for(visual: Node3D, source: ShaderMaterial) -> WrathShatter:
	var existing := visual.get_meta(WRATH_RESERVE_KEY) as WrathShatter if visual.has_meta(WRATH_RESERVE_KEY) else null
	if is_instance_valid(existing):
		return existing
	var burst := WrathShatter.new()
	burst.prepare(source)
	visual.set_meta(WRATH_RESERVE_KEY, burst)
	visual.tree_exiting.connect(burst._discard_unused, CONNECT_ONE_SHOT)
	return burst

static func take(visual: Node3D, source: ShaderMaterial) -> WrathShatter:
	var burst := prepare_for(visual, source)
	visual.remove_meta(WRATH_RESERVE_KEY)
	return burst

func prepare(_source: ShaderMaterial) -> void:
	if not fragments.is_empty():
		return
	prepare_shapes()
	_shatter_mat = EnemyVfxStyle.make_shatter_material(
		2,
		Color(0.38, 0.028, 0.025),
		Color(1.0, 0.22, 0.025),
		Color(1.0, 0.86, 0.42),
		0.13
	)
	_material = _shatter_mat
	for i in _templates.size():
		var template: Dictionary = _templates[i]
		var piece := RigidBody3D.new()
		piece.collision_layer = CollisionLayers.NONE
		piece.collision_mask = CollisionLayers.NONE
		piece.freeze = true
		piece.mass = 0.06
		piece.linear_damp = 0.6
		piece.angular_damp = 1.2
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
	_fade_start = 1.6 * EnemyVfxStyle.debris_scale()
	_retire_at = _fade_start + 0.30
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
		piece.collision_mask = CollisionLayers.WORLD
		piece.freeze = false
		piece.sleeping = false
		piece.linear_velocity = (xf.origin - point).normalized() * (3.1 + 0.85 * surge) + impact_direction * 2.4 + Vector3(sin(i * 2.4) * 1.5, 2.9, cos(i * 2.4) * 1.5)
		piece.angular_velocity = Vector3(sin(i), cos(i * 1.7), 0.7) * 5.8

	centroid /= maxf(float(_templates.size()), 1.0)
	_spawn_ember_surge(centroid, surge)
	EnemyVfxStyle.attach_death_flash_light(self, Color(1.0, 0.34, 0.08), to_local(centroid), 6.2, 5.8, 0.13)
	started = true
	show()
	set_physics_process(true)

func _spawn_ember_surge(origin: Vector3, surge: float) -> void:
	var count := 6 if surge < 0.5 else 10
	var flame_mat := EnemyVfxStyle.make_trail_material(
		2, Color(0.98, 0.16, 0.015), Color(1.0, 0.76, 0.24), 0.29
	)
	for i in count:
		var a := float(i) * TAU / float(count)
		var r := 0.22 + 0.35 * fposmod(float(i) * 0.618, 1.0)
		var pos := origin + Vector3(cos(a) * r, -0.20 + float(i % 3) * 0.24, sin(a) * r)
		var tongue := MeshInstance3D.new()
		tongue.mesh = EnemyVfxStyle.crossed_trail_mesh(0.22 if surge < 0.5 else 0.36, 0.65 if surge < 0.5 else 1.05)
		tongue.material_override = flame_mat
		# Radial outward blast tongues rather than vertical sticks
		tongue.rotation = Vector3(-0.55 - float(i % 3) * 0.18, a, 0.0)
		tongue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tongue)
		tongue.global_position = pos
		_ember_plumes.append(tongue)
		_ember_base_pos.append(pos)

func _physics_process(delta: float) -> void:
	elapsed += delta
	var age := clampf(elapsed / maxf(_retire_at, 0.01), 0.0, 1.0)
	_shatter_mat.set_shader_parameter("fracture_age", age)
	for idx in _ember_plumes.size():
		var plume := _ember_plumes[idx]
		if not is_instance_valid(plume):
			continue
		plume.global_position = _ember_base_pos[idx] + Vector3(0.0, elapsed * (1.2 + float(idx % 3) * 0.4), 0.0)
		var s := clampf(sin(minf(elapsed / 0.85, 1.0) * PI), 0.01, 1.0)
		plume.scale = Vector3.ONE * s
		plume.visible = elapsed < 0.9
	if elapsed > _fade_start and elapsed < _retire_at:
		if not _frozen_for_fade:
			_frozen_for_fade = true
			for fragment in fragments:
				var piece := fragment.node as RigidBody3D
				piece.freeze = true
				piece.collision_mask = CollisionLayers.NONE
		var shrink := maxf(0.01, 1.0 - (elapsed - _fade_start) / maxf(_retire_at - _fade_start, 0.05))
		for i in fragments.size():
			var piece := fragments[i].node as RigidBody3D
			(piece.get_child(0) as MeshInstance3D).scale = _base_scales[i] * shrink
	if elapsed >= _retire_at:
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
