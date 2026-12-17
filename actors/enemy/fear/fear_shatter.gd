class_name FearShatter
extends Node3D
## All 56 authored shard meshes, frozen to the live 24-bone pose, then rigid physics.
## Upgraded with mirror-obsidian cleavage optics & void-violet rift dissolve plumes.
var pieces: Array[RigidBody3D] = []
var elapsed := 0.0
static var _collision_shapes: Array[Shape3D] = []
var started := false
var _material: ShaderMaterial
var _rift_plumes: Array[MeshInstance3D] = []
var _rift_base_pos: Array[Vector3] = []
var _retiring := false
var _lifetime := 2.4
const RESERVE_KEY := &"fear_prepared_shatter"

static func prepare_for(visual: Node3D, source: ShaderMaterial) -> FearShatter:
	var existing := visual.get_meta(RESERVE_KEY) as FearShatter if visual.has_meta(RESERVE_KEY) else null
	if is_instance_valid(existing): return existing
	var burst := FearShatter.new()
	burst.prepare(source)
	visual.set_meta(RESERVE_KEY,burst)
	visual.tree_exiting.connect(burst._discard_unused,CONNECT_ONE_SHOT)
	return burst

static func take(visual: Node3D, source: ShaderMaterial) -> FearShatter:
	var burst := prepare_for(visual,source)
	visual.remove_meta(RESERVE_KEY)
	return burst

func _discard_unused() -> void:
	if not started: queue_free()

static func prepare_templates() -> void:
	if not _collision_shapes.is_empty():
		return
	SlothShatter.prepare_templates()
	for entry in SlothShatter._templates:
		_collision_shapes.append((entry.mesh as Mesh).create_convex_shape(true, true))

func prepare(_source: ShaderMaterial) -> void:
	if not pieces.is_empty(): return
	prepare_templates()
	_material = EnemyVfxStyle.make_shatter_material(
		1,
		Color(0.03, 0.012, 0.06),
		Color(0.62, 0.24, 0.96),
		Color(0.88, 0.72, 1.0),
		0.41
	)
	var physics := PhysicsMaterial.new()
	physics.bounce = 0.25
	for entry in SlothShatter._templates:
		var piece := RigidBody3D.new()
		piece.collision_layer = CollisionLayers.NONE
		piece.collision_mask = CollisionLayers.NONE
		piece.freeze = true
		piece.mass = 0.07
		piece.continuous_cd = true
		piece.physics_material_override = physics
		var mesh := MeshInstance3D.new()
		mesh.mesh = entry.mesh
		mesh.material_override = _material
		piece.add_child(mesh)
		var collision := CollisionShape3D.new()
		collision.shape = _collision_shapes[pieces.size()]
		piece.add_child(collision)
		add_child(piece)
		pieces.append(piece)
	hide()
	set_physics_process(false)

func release(_source: ShaderMaterial, _flash := true) -> void:
	var surge := EnemyVfxStyle.preset_surge()
	_lifetime = 2.1 * EnemyVfxStyle.debris_scale()
	_material.set_shader_parameter("preset_surge", surge)
	_material.set_shader_parameter("fracture_age", 0.0)
	started = true
	show()
	set_physics_process(true)
	for piece in pieces:
		piece.collision_mask = CollisionLayers.WORLD
		piece.freeze = false
		piece.sleeping = false

func build(visual: SlothVisual, point: Vector3, direction: Vector3) -> void:
	prepare(visual.crystal_material())
	var surge := EnemyVfxStyle.preset_surge()
	var poses := {}
	var centroid := Vector3.ZERO
	for index in SlothShatter._templates.size():
		var entry: Dictionary = SlothShatter._templates[index]
		var bone := visual.skeleton.find_bone(SlothShatter.PART_BONE.get(entry.part,"Spine"))
		if not poses.has(bone):
			poses[bone] = visual.skeleton.get_bone_global_pose(bone)*visual.skeleton.get_bone_global_rest(bone).affine_inverse() if bone >= 0 else Transform3D.IDENTITY
		var xf: Transform3D = visual.model.global_transform*poses[bone]*(entry.transform as Transform3D)
		centroid += xf.origin
		var piece := pieces[index]
		piece.global_transform = xf
		piece.collision_mask = CollisionLayers.WORLD
		piece.freeze = false
		piece.sleeping = false
		var scatter := Vector3(sin(index * 2.4) * 1.4, 1.1 + cos(index) * 0.4, cos(index * 2.4) * 1.4)
		piece.linear_velocity = (xf.origin - point).normalized() * (3.2 + 0.85 * surge) + direction.normalized() * 2.0 + scatter
		piece.angular_velocity = Vector3(cos(index), sin(index * 2.2), 0.7) * 5.2
	centroid /= maxf(float(SlothShatter._templates.size()), 1.0)
	_spawn_void_rifts(centroid, surge)
	EnemyVfxStyle.attach_death_flash_light(self, Color(0.66, 0.32, 1.0), to_local(centroid), 5.6, 5.4, 0.12)
	release(visual.crystal_material())

func _spawn_void_rifts(origin: Vector3, surge: float) -> void:
	var count := 5 if surge < 0.5 else 9
	var rift_mat := EnemyVfxStyle.make_trail_material(
		0, Color(0.52, 0.14, 0.92), Color(0.88, 0.72, 1.0), 0.67
	)
	for i in count:
		var a := float(i) * TAU / float(count)
		var r := 0.24 + 0.34 * fposmod(float(i) * 0.618, 1.0)
		var pos := origin + Vector3(cos(a) * r, -0.18 + float(i % 3) * 0.25, sin(a) * r)
		var wisp := MeshInstance3D.new()
		wisp.mesh = EnemyVfxStyle.crossed_trail_mesh(0.24 if surge < 0.5 else 0.38, 0.68 if surge < 0.5 else 1.05)
		wisp.material_override = rift_mat
		# Jagged outward mirror-rift streaks radiating away from impact
		wisp.rotation = Vector3(-0.48 - float(i % 3) * 0.20, a, 0.0)
		wisp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wisp)
		wisp.global_position = pos
		_rift_plumes.append(wisp)
		_rift_base_pos.append(pos)

func _physics_process(delta: float) -> void:
	elapsed += delta
	var age := clampf(elapsed / maxf(_lifetime, 0.01), 0.0, 1.0)
	_material.set_shader_parameter("fracture_age", age)
	for idx in _rift_plumes.size():
		var wisp := _rift_plumes[idx]
		if not is_instance_valid(wisp):
			continue
		wisp.global_position = _rift_base_pos[idx] + Vector3(0.0, elapsed * (0.7 + float(idx % 3) * 0.25), 0.0)
		var s := clampf(sin(minf(elapsed / 1.05, 1.0) * PI), 0.01, 1.0)
		wisp.scale = Vector3.ONE * s
		wisp.visible = elapsed < 1.1
	if elapsed < _lifetime: return
	if not _retiring:
		_retiring = true
		hide()
		for piece in pieces:
			piece.freeze = true
			piece.collision_mask = CollisionLayers.NONE
	# Spread destruction too: several simultaneous kills must not free 280
	# rigid bodies in a single combat frame.
	for index in mini(8,pieces.size()):
		var piece := pieces.pop_back() as RigidBody3D
		piece.queue_free()
	if pieces.is_empty(): queue_free()
