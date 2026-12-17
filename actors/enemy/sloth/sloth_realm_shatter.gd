class_name SlothRealmShatter
extends Node3D
## 56 authored crystal pieces become WORLD-colliding rigid bodies at the current pose.
## Upgraded with translucent amber cleavage fracture & floating golden dust motes.
const RESERVE_KEY := &"sloth_realm_prepared_shatter"
static var _shapes: Dictionary = {}
var pieces: Array[RigidBody3D] = []
var elapsed := 0.0
var started := false
var _material: ShaderMaterial
var _dust_plumes: Array[MeshInstance3D] = []
var _dust_base_pos: Array[Vector3] = []
var _retiring := false
var _retire_queue: Array[RigidBody3D] = []
var _lifetime := 2.4

func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE

static func prepare_shapes() -> void:
	SlothShatter.prepare_templates()
	if _shapes.size() == SlothShatter._templates.size():
		return
	for i in SlothShatter._templates.size():
		if not _shapes.has(i):
			_shapes[i] = (SlothShatter._templates[i].mesh as Mesh).create_convex_shape(false, false)

static func prepare_for(visual: Node3D, source: ShaderMaterial) -> SlothRealmShatter:
	var existing := visual.get_meta(RESERVE_KEY) as SlothRealmShatter if visual.has_meta(RESERVE_KEY) else null
	if is_instance_valid(existing):
		return existing
	var burst := SlothRealmShatter.new()
	burst.prepare(source)
	visual.set_meta(RESERVE_KEY, burst)
	visual.tree_exiting.connect(burst._discard_unused, CONNECT_ONE_SHOT)
	return burst

static func take(visual: Node3D, source: ShaderMaterial) -> SlothRealmShatter:
	var burst := prepare_for(visual, source)
	visual.remove_meta(RESERVE_KEY)
	return burst

func _discard_unused() -> void:
	if not started:
		queue_free()

func prepare(_source: ShaderMaterial) -> void:
	if not pieces.is_empty():
		return
	prepare_shapes()
	_material = EnemyVfxStyle.make_shatter_material(
		0,
		Color(0.24, 0.11, 0.02),
		Color(0.96, 0.56, 0.10),
		Color(1.0, 0.88, 0.48),
		0.09
	)
	for i in SlothShatter._templates.size():
		var template: Dictionary = SlothShatter._templates[i]
		var body := RigidBody3D.new()
		body.mass = 0.06
		body.collision_layer = CollisionLayers.NONE
		body.collision_mask = CollisionLayers.NONE
		body.freeze = true
		body.gravity_scale = 0.7
		body.linear_damp = 0.7
		body.angular_damp = 1.0
		var mesh := MeshInstance3D.new()
		mesh.mesh = template.mesh
		mesh.material_override = _material
		body.add_child(mesh)
		var shape := CollisionShape3D.new()
		shape.shape = _shapes[i]
		body.add_child(shape)
		add_child(body)
		pieces.append(body)
	hide()
	set_physics_process(false)

func build(visual: SlothVisual, point: Vector3, direction: Vector3) -> void:
	prepare(visual.crystal_material())
	var surge := EnemyVfxStyle.preset_surge()
	_lifetime = 2.2 * EnemyVfxStyle.debris_scale()
	_material.set_shader_parameter("preset_surge", surge)
	_material.set_shader_parameter("fracture_age", 0.0)
	var poses := {}
	var centroid := Vector3.ZERO
	var dir := direction.normalized() if direction.length_squared() > 0.001 else Vector3.FORWARD
	for i in SlothShatter._templates.size():
		var template: Dictionary = SlothShatter._templates[i]
		var bone := visual.skeleton.find_bone(SlothShatter.PART_BONE.get(template.part,"Spine"))
		if not poses.has(bone):
			poses[bone] = visual.skeleton.get_bone_global_pose(bone) * visual.skeleton.get_bone_global_rest(bone).affine_inverse() if bone >= 0 else Transform3D.IDENTITY
		var xf: Transform3D = visual.model.global_transform * poses[bone] * (template.transform as Transform3D)
		centroid += xf.origin
		var body := pieces[i]
		var mesh := body.get_child(0) as MeshInstance3D
		var shape := body.get_child(1) as CollisionShape3D
		var sc := xf.basis.get_scale()
		mesh.scale = sc
		shape.scale = sc
		body.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
		body.collision_mask = CollisionLayers.WORLD
		body.freeze = false
		body.sleeping = false
		var scatter := Vector3(sin(i*2.4)*1.1, 0.95, cos(i*2.4)*1.1)
		body.linear_velocity = (xf.origin-point).normalized()*(2.35 + 0.65 * surge) + dir*1.75 + scatter
		body.angular_velocity = Vector3(cos(i),sin(i*2.2),0.7)*3.0

	centroid /= maxf(float(SlothShatter._templates.size()), 1.0)
	_spawn_amber_dust(centroid, surge)
	EnemyVfxStyle.attach_death_flash_light(self, Color(1.0, 0.72, 0.24), to_local(centroid), 5.8, 5.4, 0.13)
	started = true
	show()
	set_physics_process(true)

func _spawn_amber_dust(origin: Vector3, surge: float) -> void:
	var count := 5 if surge < 0.5 else 9
	var silk_mat := EnemyVfxStyle.make_trail_material(
		1, Color(0.92, 0.52, 0.08), Color(1.0, 0.86, 0.42), 0.15
	)
	for i in count:
		var a := float(i) * TAU / float(count)
		var r := 0.22 + 0.34 * fposmod(float(i) * 0.618, 1.0)
		var pos := origin + Vector3(cos(a) * r, -0.15 + float(i % 3) * 0.22, sin(a) * r)
		var mote := MeshInstance3D.new()
		mote.mesh = EnemyVfxStyle.crossed_trail_mesh(0.22 if surge < 0.5 else 0.34, 0.55 if surge < 0.5 else 0.88)
		mote.material_override = silk_mat
		mote.rotation = Vector3(-0.45 - float(i % 3) * 0.15, a, 0.0)
		mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mote)
		mote.global_position = pos
		_dust_plumes.append(mote)
		_dust_base_pos.append(pos)

func _physics_process(delta: float) -> void:
	elapsed += delta
	var age := clampf(elapsed / maxf(_lifetime, 0.01), 0.0, 1.0)
	_material.set_shader_parameter("fracture_age", age)
	for idx in _dust_plumes.size():
		var mote := _dust_plumes[idx]
		if not is_instance_valid(mote):
			continue
		mote.global_position = _dust_base_pos[idx] + Vector3(0.0, elapsed * (0.42 + float(idx % 3) * 0.16), 0.0)
		var s := clampf(sin(minf(elapsed / 1.35, 1.0) * PI), 0.01, 1.0)
		mote.scale = Vector3.ONE * s
		mote.visible = elapsed < 1.4
	if elapsed < _lifetime:
		return
	if not _retiring:
		_retiring = true
		hide()
		for piece in pieces:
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
