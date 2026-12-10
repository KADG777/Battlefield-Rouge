class_name CrystalBurst
extends Node3D
## Cosmetic GPU debris: bounded emitters, cached 24-vertex faceted crystal shards,
## shader-driven fracture shockwaves, zero gameplay RNG.
const COLORS := [Color("e6a23a"), Color("a777ed"), Color("f14237"), Color("48bddd")]
const BASE_COLORS := [
	Color(0.20, 0.09, 0.015),
	Color(0.03, 0.012, 0.06),
	Color(0.05, 0.015, 0.012),
	Color(0.012, 0.07, 0.14),
]
const RIM_COLORS := [
	Color(1.0, 0.90, 0.52),
	Color(0.90, 0.76, 1.0),
	Color(1.0, 0.86, 0.42),
	Color(0.76, 0.96, 1.0),
]
const MAX_ACTIVE := 48
static var active := 0
static var meshes: Dictionary = {}
static var ring_mesh: PlaneMesh

class EmitterPool extends Node3D:
	var ready_for_use := false
	var warm_frames := 0
	func _process(_delta: float) -> void:
		warm_frames += 1
		if warm_frames < 4:
			return
		for child in get_children():
			if child is GPUParticles3D:
				child.emitting = false
				child.hide()
			else:
				child.queue_free()
		ready_for_use = true
		set_process(false)
var sin_type := 0
var kind: StringName = &"hit"
var particles: GPUParticles3D
var ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var elapsed := 0.0
var duration := 1.6
var _counted := false
var _pool: Node3D

## Godot GPU node constructors draw a global random seed even in fixed-seed mode.
## Allocate BEFORE the room seeds gameplay; all combat spawns only borrow.
static func prepare(parent: Node) -> void:
	if parent.has_meta("crystal_emitter_pool"):
		return
	var pool := EmitterPool.new()
	pool.process_mode = Node.PROCESS_MODE_ALWAYS
	pool.name = "CrystalEmitterPool"
	parent.add_child(pool)
	parent.set_meta("crystal_emitter_pool",pool)
	if ring_mesh == null:
		ring_mesh = PlaneMesh.new()
		ring_mesh.size = Vector2(2.0, 2.0)
	# Four transparent warm draws compile the same render pipeline as real shockrings.
	for sin in 4:
		var warm_ring := MeshInstance3D.new()
		warm_ring.mesh = ring_mesh
		var warm_material := ring_material(sin)
		warm_material.set_shader_parameter("progress", 0.99)
		warm_ring.material_override = warm_material
		pool.add_child(warm_ring)
	for index in MAX_ACTIVE:
		var emitter := GPUParticles3D.new()
		emitter.emitting = false
		emitter.use_fixed_seed = true
		emitter.seed = 0xC1757A1+index
		emitter.amount = 44
		emitter.one_shot = true
		emitter.explosiveness = 1.0
		emitter.lifetime = 2.2
		emitter.visibility_aabb = AABB(Vector3(-7,-5,-7),Vector3(14,12,14))
		emitter.draw_pass_1 = shard_mesh(index%4)
		var process := process_material(index%4)
		process.color = Color(1,1,1,0)
		emitter.process_material = process
		emitter.set_meta("sin_type",index%4)
		pool.add_child(emitter)
		emitter.emitting = true
		emitter.restart()


static func spawn(parent: Node, point: Vector3, sin: int, event: StringName = &"hit", direction := Vector3.UP) -> CrystalBurst:
	if not is_instance_valid(parent) or sin < 0 or sin >= COLORS.size() or active >= MAX_ACTIVE:
		return null
	if not parent.has_meta("crystal_emitter_pool"):
		return null
	var pool := parent.get_meta("crystal_emitter_pool") as EmitterPool
	if not is_instance_valid(pool) or not pool.ready_for_use:
		return null
	var available: GPUParticles3D
	for child in pool.get_children():
		if child is GPUParticles3D and int(child.get_meta("sin_type",-1))==sin:
			available = child
			break
	if available == null:
		return null
	var burst := CrystalBurst.new()
	burst._pool = pool
	burst.particles = available
	pool.remove_child(burst.particles)
	burst.sin_type = sin
	burst.kind = event
	parent.add_child(burst)
	burst.global_position = point
	var material := burst.particles.process_material as ParticleProcessMaterial
	material.direction = -direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	if event == &"wall_slam" and is_instance_valid(burst.ring):
		var normal := direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
		burst.ring.basis = Basis(Quaternion(Vector3.UP,normal))
		burst.ring.position = normal*0.025
	burst.particles.emitting = true
	burst.particles.restart()
	return burst

func _ready() -> void:
	active += 1
	_counted = true
	var surge := EnemyVfxStyle.preset_surge()
	duration = 2.0 if kind == &"wall_slam" else (2.2 if sin_type == 0 else 1.5)
	particles.use_fixed_seed = true
	particles.seed = 0xC1757A1 + sin_type
	particles.name = "CrystalDebris"
	particles.amount_ratio = (14.0/44.0 if surge < 0.5 else 22.0/44.0) if kind == &"hit" else 1.0
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.lifetime = duration
	particles.randomness = 0.35
	particles.visibility_aabb = AABB(Vector3(-7,-5,-7),Vector3(14,12,14))
	var mesh := shard_mesh(sin_type)
	var smat := mesh.surface_get_material(0) as ShaderMaterial
	if smat != null:
		smat.set_shader_parameter("preset_surge", surge)
	particles.draw_pass_1 = mesh
	var process := particles.process_material as ParticleProcessMaterial
	process.color = Color.WHITE
	var size_mult := 1.0 + 0.35 * surge
	process.scale_min = (0.045 if kind == &"hit" else 0.075) * size_mult
	process.scale_max = (0.105 if kind == &"hit" else 0.19) * size_mult
	particles.show()
	add_child(particles)
	if kind != &"hit":
		ring = MeshInstance3D.new()
		ring.name = "FractureShockRing"
		ring.mesh = ring_mesh
		_ring_mat = ring_material(sin_type)
		_ring_mat.set_shader_parameter("preset_surge", surge)
		_ring_mat.set_shader_parameter("progress", 0.0)
		ring.material_override = _ring_mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)

static func ring_material(sin: int) -> ShaderMaterial:
	return EnemyVfxStyle.make_shockwave_material(
		4,
		COLORS[sin],
		RIM_COLORS[sin],
		BASE_COLORS[sin],
		float(sin) * 0.37
	)

static func process_material(sin: int) -> ParticleProcessMaterial:
	var process := ParticleProcessMaterial.new()
	process.spread = 36.0 if sin == 1 else 108.0
	process.initial_velocity_min = 1.0 if sin == 0 else 2.8
	process.initial_velocity_max = [2.6, 8.6, 5.8, 4.2][sin]
	process.gravity = Vector3(0, -0.35 if sin == 0 else (-2.2 if sin == 3 else -6.2), 0)
	process.damping_min = 0.35
	process.damping_max = 1.15
	process.scale_min = 0.07
	process.scale_max = 0.18
	process.angular_velocity_min = -190.0
	process.angular_velocity_max = 190.0
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(0.75, Color(1, 1, 1, 0.85))
	fade.set_color(1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	process.color_ramp = ramp
	return process


## Preserves exact 24-vertex faceted crystal octahedron geometry required by
## crystal_feedback_test while upgrading its surface to PBR cleavage optics.
static func shard_mesh(sin: int) -> ArrayMesh:
	if meshes.has(sin):
		return meshes[sin]
	var width := 0.38 if sin == 1 else (0.52 if sin == 3 else 0.62)
	var height := 1.85 if sin == 1 else (1.35 if sin == 3 else 1.05)
	var vertices := [Vector3(0,height,0),Vector3(width,0,0),Vector3(0,0,width),Vector3(-width,0,0),Vector3(0,0,-width),Vector3(0,-height*0.55,0)]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in [[0,2,1],[0,3,2],[0,4,3],[0,1,4],[5,1,2],[5,2,3],[5,3,4],[5,4,1]]:
		var normal: Vector3 = (vertices[face[1]]-vertices[face[0]]).cross(vertices[face[2]]-vertices[face[0]]).normalized()
		for index in face:
			surface.set_normal(normal)
			surface.add_vertex(vertices[index])
	var mesh := surface.commit()
	var material := EnemyVfxStyle.make_shatter_material(
		sin, BASE_COLORS[sin], COLORS[sin], RIM_COLORS[sin], float(sin) * 0.29
	)
	material.set_shader_parameter("fracture_age", 0.14)
	material.set_shader_parameter("detail_scale", 0.25)
	mesh.surface_set_material(0, material)
	meshes[sin] = mesh
	return mesh

func _process(delta: float) -> void:
	if particles == null:
		return
	elapsed += delta
	if is_instance_valid(ring) and _ring_mat != null:
		var prog := clampf(elapsed / maxf(duration * 0.65, 0.15), 0.0, 1.0)
		var surge := EnemyVfxStyle.preset_surge()
		var base_scale := 1.45 if kind == &"wall_slam" else (1.85 if sin_type == 3 else 2.25)
		ring.scale = Vector3.ONE * (base_scale * (1.0 + 0.32 * surge))
		_ring_mat.set_shader_parameter("progress", prog)
	if elapsed >= duration + 0.1:
		particles.emitting = false
		particles.hide()
		remove_child(particles)
		_pool.add_child(particles)
		particles = null
		set_process(false)
		queue_free()

func _exit_tree() -> void:
	if _counted:
		active -= 1
