class_name ExtremeCrownAura
extends Node3D
## Ultra-1 x Crystal orbiting obsidian-prism crown/halo shared by Extreme Measures
## realm bosses. Uses faceted crystal bipyramids and matte obsidian rings (never
## smooth plastic spheres).

const OBSIDIAN_COLOR := Color(0.055, 0.062, 0.082, 1.0)
const PLATINUM_COLOR := Color(0.86, 0.88, 0.92, 1.0)

var accent_color := Color("c2b8a3")
var orbit_radius := 2.4
var shard_count := 4
var shard_scale := 1.0
var spin_speed := 0.85
var pulse_intensity := 1.0

var _ring_node: Node3D
var _outer_ring: Node3D
var _shards: Array[Node3D] = []
var _core_mat: StandardMaterial3D
var _obsidian_mat: StandardMaterial3D
var _time := 0.0
var _built := false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func configure(p_accent: Color, p_radius: float = 2.4, p_shards: int = 4,
		p_scale: float = 1.0, p_spin: float = 0.85) -> void:
	accent_color = p_accent
	orbit_radius = maxf(0.5, p_radius)
	shard_count = clampi(p_shards, 3, 8)
	shard_scale = maxf(0.25, p_scale)
	spin_speed = p_spin
	if _built:
		_rebuild()


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_shards.clear()
	_built = true

	_obsidian_mat = StandardMaterial3D.new()
	_obsidian_mat.albedo_color = OBSIDIAN_COLOR
	_obsidian_mat.metallic = 0.28
	_obsidian_mat.roughness = 0.62
	_obsidian_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_obsidian_mat.rim_enabled = true
	_obsidian_mat.rim = 0.55
	_obsidian_mat.rim_tint = 0.72

	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = accent_color.lerp(PLATINUM_COLOR, 0.25)
	_core_mat.metallic = 0.62
	_core_mat.roughness = 0.14
	_core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_core_mat.emission_enabled = true
	_core_mat.emission = accent_color
	_core_mat.emission_energy_multiplier = 2.6

	_ring_node = Node3D.new()
	add_child(_ring_node)

	var inner_halo := MeshInstance3D.new()
	inner_halo.mesh = _faceted_ring_mesh(orbit_radius * 0.78, 0.055 * shard_scale, 12)
	inner_halo.material_override = _obsidian_mat
	inner_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_node.add_child(inner_halo)

	_outer_ring = Node3D.new()
	add_child(_outer_ring)
	var accent_halo := MeshInstance3D.new()
	accent_halo.mesh = _faceted_ring_mesh(orbit_radius * 0.84, 0.022 * shard_scale, 12)
	accent_halo.material_override = _core_mat
	accent_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outer_ring.add_child(accent_halo)

	var obsidian_prism := _bipyramid_mesh(0.22 * shard_scale, 0.68 * shard_scale)
	var crystal_prism := _bipyramid_mesh(0.14 * shard_scale, 0.82 * shard_scale)

	for i in shard_count:
		var holder := Node3D.new()
		var angle := TAU * float(i) / float(shard_count)
		holder.position = Vector3(cos(angle) * orbit_radius, 0.0, sin(angle) * orbit_radius)
		holder.rotation = Vector3(0.22, -angle, 0.16)

		var shell := MeshInstance3D.new()
		shell.mesh = obsidian_prism
		shell.material_override = _obsidian_mat
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(shell)

		var core := MeshInstance3D.new()
		core.mesh = crystal_prism
		core.material_override = _core_mat
		core.position = Vector3(0.0, 0.06 * shard_scale, 0.0)
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(core)

		_ring_node.add_child(holder)
		_shards.append(holder)


func set_pulse(intensity: float) -> void:
	pulse_intensity = clampf(intensity, 0.5, 3.0)


func _process(delta: float) -> void:
	if not visible or not _built:
		return
	_time += delta
	if is_instance_valid(_ring_node):
		_ring_node.rotation.y += delta * spin_speed * pulse_intensity
	if is_instance_valid(_outer_ring):
		_outer_ring.rotation.y -= delta * spin_speed * 0.65
		_outer_ring.rotation.x = sin(_time * 1.3) * 0.14
	for i in _shards.size():
		var holder := _shards[i]
		if is_instance_valid(holder):
			holder.position.y = sin(_time * 2.4 + float(i) * 1.4) * 0.18 * shard_scale
			holder.rotation.y += delta * 1.15
	if _core_mat != null:
		_core_mat.emission_energy_multiplier = (1.7 + 0.55 * sin(_time * 3.2)) * pulse_intensity


static func _bipyramid_mesh(radius: float, height: float) -> ArrayMesh:
	var half_h := height * 0.5
	var top := Vector3(0.0, half_h, 0.0)
	var bottom := Vector3(0.0, -half_h, 0.0)
	var eq: Array[Vector3] = [
		Vector3(radius, 0.0, 0.0),
		Vector3(0.0, 0.0, radius),
		Vector3(-radius, 0.0, 0.0),
		Vector3(0.0, 0.0, -radius),
	]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	for i in 4:
		var a: Vector3 = eq[i]
		var b: Vector3 = eq[(i + 1) % 4]
		_push_tri(verts, norms, top, a, b)
		_push_tri(verts, norms, bottom, b, a)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _faceted_ring_mesh(radius: float, thickness: float, segments: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var half_t := thickness * 0.5
	var r_in := maxf(0.1, radius - half_t)
	var r_out := radius + half_t
	for i in segments:
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var p0_in_t := Vector3(c0 * r_in, half_t, s0 * r_in)
		var p0_out_t := Vector3(c0 * r_out, half_t, s0 * r_out)
		var p1_in_t := Vector3(c1 * r_in, half_t, s1 * r_in)
		var p1_out_t := Vector3(c1 * r_out, half_t, s1 * r_out)
		var p0_in_b := Vector3(c0 * r_in, -half_t, s0 * r_in)
		var p0_out_b := Vector3(c0 * r_out, -half_t, s0 * r_out)
		var p1_in_b := Vector3(c1 * r_in, -half_t, s1 * r_in)
		var p1_out_b := Vector3(c1 * r_out, -half_t, s1 * r_out)
		# Top face
		_push_tri(verts, norms, p0_in_t, p1_out_t, p0_out_t)
		_push_tri(verts, norms, p0_in_t, p1_in_t, p1_out_t)
		# Bottom face
		_push_tri(verts, norms, p0_in_b, p0_out_b, p1_out_b)
		_push_tri(verts, norms, p0_in_b, p1_out_b, p1_in_b)
		# Outer wall
		_push_tri(verts, norms, p0_out_b, p0_out_t, p1_out_t)
		_push_tri(verts, norms, p0_out_b, p1_out_t, p1_out_b)
		# Inner wall
		_push_tri(verts, norms, p0_in_b, p1_in_t, p0_in_t)
		_push_tri(verts, norms, p0_in_b, p1_in_b, p1_in_t)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _push_tri(verts: PackedVector3Array, norms: PackedVector3Array,
		a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()
	verts.append(a)
	verts.append(b)
	verts.append(c)
	norms.append(n)
	norms.append(n)
	norms.append(n)
