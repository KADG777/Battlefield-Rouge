class_name BoonVfxParticles
extends Node3D
## Deterministic single-draw-call ballistic particle burst (water droplets, molten sparks,
## obsidian shards, suspended chrono dust). Never consumes global gameplay randf().

var _multi: MultiMesh
var _count := 0
var _age := 0.0
var _duration := 0.6
var _gravity := 9.8
var _drag := 1.4
var _rise_swirl := 0.0
var _base_scale := 0.08
var _positions: PackedVector3Array = PackedVector3Array()
var _velocities: PackedVector3Array = PackedVector3Array()
var _spins: PackedVector3Array = PackedVector3Array()
var _scales: PackedFloat32Array = PackedFloat32Array()
var _phases: PackedFloat32Array = PackedFloat32Array()
var _mat: StandardMaterial3D


static func spawn_burst(
		parent: Node,
		origin: Vector3,
		count: int,
		duration: float,
		speed_min: float,
		speed_max: float,
		lift_min: float,
		lift_max: float,
		gravity: float,
		base_scale: float,
		albedo: Color,
		emission: Color,
		emission_energy: float,
		seed_val: float,
		radial_offset := 0.2,
		swirl := 0.0,
		elongate := 1.0) -> BoonVfxParticles:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var node := BoonVfxParticles.new()
	node.name = "BoonVfxParticles"
	node._count = maxi(1, count)
	node._duration = maxf(0.08, duration)
	node._gravity = gravity
	node._rise_swirl = swirl
	node._base_scale = base_scale

	var mmi := MultiMeshInstance3D.new()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = node._count

	var shard := BoonVfxStyle.faceted_crystal_mesh(0.32, maxf(1.2, elongate * 1.15), 4, true, 0.30)
	mm.mesh = shard

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.albedo_color = albedo
	mat.emission_enabled = true
	mat.emission = emission
	mat.emission_energy_multiplier = emission_energy * 0.85
	mmi.material_override = mat
	mmi.multimesh = mm
	node._multi = mm
	node._mat = mat
	node.add_child(mmi)

	node._positions.resize(node._count)
	node._velocities.resize(node._count)
	node._spins.resize(node._count)
	node._scales.resize(node._count)
	node._phases.resize(node._count)

	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(seed_val * 7919.0 + origin.x * 131.0 + origin.z * 257.0)) + 17
	for i in node._count:
		var ang := (TAU * float(i) / float(node._count)) + rng.randf_range(-0.18, 0.18)
		var spd := rng.randf_range(speed_min, speed_max)
		var lift := rng.randf_range(lift_min, lift_max)
		var roff := rng.randf_range(radial_offset * 0.35, radial_offset)
		node._positions[i] = Vector3(cos(ang) * roff, rng.randf_range(0.02, 0.22), sin(ang) * roff)
		node._velocities[i] = Vector3(cos(ang) * spd, lift, sin(ang) * spd)
		node._spins[i] = Vector3(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
		node._scales[i] = base_scale * rng.randf_range(0.55, 1.45)
		node._phases[i] = rng.randf_range(0.0, TAU)

	parent.add_child(node)
	node.global_position = origin
	node._sync_instances(0.0)
	return node


func _process(delta: float) -> void:
	_age += delta
	var t := clampf(_age / _duration, 0.0, 1.0)
	for i in _count:
		var v := _velocities[i]
		v.y -= _gravity * delta
		if absf(_rise_swirl) > 0.001:
			var p := _positions[i]
			var tangent := Vector3(-p.z, 0.0, p.x)
			if tangent.length_squared() > 0.0001:
				v += tangent.normalized() * _rise_swirl * delta
		v *= maxf(0.0, 1.0 - _drag * delta)
		_velocities[i] = v
		var next_p := _positions[i] + v * delta
		if next_p.y < 0.015 and _gravity > 0.0:
			next_p.y = 0.015
			_velocities[i].y = absf(_velocities[i].y) * 0.22
			_velocities[i].x *= 0.65
			_velocities[i].z *= 0.65
		_positions[i] = next_p
	_sync_instances(t)
	if _age >= _duration:
		queue_free()


func _sync_instances(t: float) -> void:
	if _multi == null:
		return
	var fade := clampf(1.0 - pow(t, 1.65), 0.0, 1.0)
	if _mat != null:
		_mat.albedo_color.a = fade * 0.92
	var pop := clampf(t * 9.0, 0.25, 1.0)
	for i in _count:
		var vel := _velocities[i]
		var s := _scales[i] * pop * (0.35 + 0.65 * fade)
		var b := Basis.from_euler(_spins[i] * _age + Vector3(_phases[i], _phases[i] * 0.7, 0.0))
		if vel.length_squared() > 0.08:
			var up_dir := vel.normalized()
			var ref_up := Vector3.UP if absf(up_dir.y) < 0.95 else Vector3.RIGHT
			var right := up_dir.cross(ref_up).normalized()
			var fwd := right.cross(up_dir).normalized()
			b = Basis(right, up_dir, fwd)
		var xf := Transform3D(b.scaled(Vector3(s, s * (1.0 + minf(vel.length() * 0.14, 1.6)), s)), _positions[i])
		_multi.set_instance_transform(i, xf)
