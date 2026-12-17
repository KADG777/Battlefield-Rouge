class_name BoonVfxParticles
extends Node3D
## Deterministic single-draw-call velocity-stretched crystalline particle burst
## (water droplets, molten sparks, obsidian shards, suspended chrono dust).
## Driven by vfx_boon_particle.gdshader (thermal shift ramp + noise-etched dissolution)
## on a single MultiMeshInstance3D. Never consumes global gameplay randf().

var _multi: MultiMesh
var _count := 0
var _age := 0.0
var _duration := 0.6
var _gravity := 9.8
var _drag := 1.4
var _rise_swirl := 0.0
var _base_scale := 0.08
var _stretch_bias := 1.0
var _positions: PackedVector3Array = PackedVector3Array()
var _velocities: PackedVector3Array = PackedVector3Array()
var _spins: PackedVector3Array = PackedVector3Array()
var _scales: PackedFloat32Array = PackedFloat32Array()
var _phases: PackedFloat32Array = PackedFloat32Array()
var _mat: ShaderMaterial


static func _derive_thermal_palette(albedo: Color, emission: Color) -> Dictionary:
	var outer := Color(
		clampf(emission.r * 0.98, 0.04, 1.0),
		clampf(emission.g * 0.16, 0.015, 1.0),
		clampf(emission.b * 0.55, 0.015, 1.0),
		1.0
	)
	var mid: Color
	if emission.r > emission.b + 0.12:
		# Warm/fiery or amber burst: bright yellow-gold mid (Hue ~50 deg) -> deep crimson outer (Hue ~4 deg).
		mid = Color(1.0, 0.86, 0.08, 1.0).lerp(albedo, 0.18)
	elif emission.b > emission.r + 0.10:
		# Cool Sorrow/Fear burst: shift toward electric cyan/ice-lavender mid.
		mid = albedo.lerp(Color(0.32, 0.92, 1.0), 0.56)
	else:
		mid = albedo.lerp(Color(1.0, 0.84, 0.30), 0.45)
	var core := mid.lerp(Color(1.0, 0.99, 0.92), 0.78)
	var char_col := Color(
		0.02 + outer.r * 0.08,
		0.010 + outer.g * 0.04,
		0.016 + outer.b * 0.08,
		1.0
	)
	return {
		"char_color": char_col,
		"outer_color": outer,
		"mid_color": mid,
		"core_color": core,
	}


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
	node._stretch_bias = clampf(elongate, 0.35, 3.2)

	var mmi := MultiMeshInstance3D.new()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.instance_count = node._count

	var shard := BoonVfxStyle.faceted_crystal_mesh(0.24, maxf(0.85, minf(elongate * 0.75, 1.45)), 5, true, 0.24)
	mm.mesh = shard

	var palette := _derive_thermal_palette(albedo, emission)
	var mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_PARTICLE, {
		"char_color": palette["char_color"],
		"outer_color": palette["outer_color"],
		"mid_color": palette["mid_color"],
		"core_color": palette["core_color"],
		"hdr_peak": clampf(emission_energy * 0.92, 1.5, 2.85),
		"stretch_scale": clampf(0.42 * elongate, 0.25, 1.25),
		"soft_distance": 0.14,
	})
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
	var fade := clampf(1.0 - pow(t, 1.85), 0.0, 1.0)
	var pop := clampf(t * 10.0, 0.35, 1.0)
	for i in _count:
		var vel := _velocities[i]
		var spd := vel.length()
		var s := _scales[i] * pop * (0.45 + 0.55 * fade)
		var b := Basis.from_euler(_spins[i] * _age + Vector3(_phases[i], _phases[i] * 0.7, 0.0))
		if vel.length_squared() > 0.06:
			var up_dir := vel / spd
			var ref_up := Vector3.UP if absf(up_dir.y) < 0.95 else Vector3.RIGHT
			var right := up_dir.cross(ref_up).normalized()
			var fwd := right.cross(up_dir).normalized()
			b = Basis(right, up_dir, fwd)
		var xf := Transform3D(b.scaled(Vector3.ONE * s), _positions[i])
		_multi.set_instance_transform(i, xf)
		_multi.set_instance_custom_data(i, Color(t, _phases[i], clampf(spd / 5.5, 0.0, 2.4), _stretch_bias))
