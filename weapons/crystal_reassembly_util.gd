class_name CrystalReassemblyUtil
extends RefCounted
## Shared crystal-weapon disassembly/reassembly kinematics, dust shards, muzzle
## lights, and connected-island ArrayMesh splitting. Zero global RNG usage.

const BLOOM_END := 0.36
const FLOAT_END := 0.72


class PieceSpec extends RefCounted:
	var node: Node3D
	var rest: Transform3D
	var offset: Vector3
	var rot_rad: Vector3
	var bob_amp: float
	var phase: float
	var pivot: Vector3 = Vector3.ZERO

	func _init(
		p_node: Node3D,
		p_offset: Vector3,
		p_rot_rad: Vector3 = Vector3.ZERO,
		p_bob_amp: float = 0.0025,
		p_phase: float = 0.0
	) -> void:
		node = p_node
		rest = p_node.transform if p_node != null else Transform3D.IDENTITY
		offset = p_offset
		rot_rad = p_rot_rad
		bob_amp = p_bob_amp
		phase = p_phase
		if p_node is MeshInstance3D:
			var mi := p_node as MeshInstance3D
			if mi.mesh != null:
				pivot = mi.get_aabb().get_center()

	## Pins rotation around a shared parent-space assembly pivot while keeping
	## exact identity rest pose when bloom == 0.
	func set_parent_pivot(parent_pivot: Vector3) -> PieceSpec:
		pivot = rest.affine_inverse() * parent_pivot
		return self


static func bloom_amount(p: float) -> float:
	if p <= 0.0001 or p >= 0.9999:
		return 0.0
	if p > FLOAT_END:
		var snap := (p - FLOAT_END) / (1.0 - FLOAT_END)
		return 1.0 - snap * snap * snap
	return smoothstep(0.0, BLOOM_END, p)


static func snap_impulse(p: float) -> float:
	if p < FLOAT_END or p >= 0.9999:
		return 0.0
	var t := clampf((p - 0.88) / (0.999 - 0.88), 0.0, 1.0)
	if t <= 0.0:
		return 0.0
	return sin(t * PI)


static func apply_pieces(
	specs: Array[PieceSpec],
	progress: float,
	extra_offset_fn: Callable = Callable()
) -> void:
	var at_rest := progress <= 0.0001 or progress >= 0.9999
	var bloom := 0.0 if at_rest else bloom_amount(progress)
	var has_extra := extra_offset_fn.is_valid()
	for spec in specs:
		if spec == null or not is_instance_valid(spec.node):
			continue
		var extra := Vector3.ZERO
		if has_extra:
			extra = extra_offset_fn.call(spec, bloom) as Vector3
		if at_rest and extra.is_zero_approx():
			spec.node.transform = spec.rest
			continue
		var hover := Vector3.ZERO
		if not at_rest and spec.bob_amp > 0.0:
			hover.y = sin(progress * 110.0 + spec.phase) * spec.bob_amp * bloom
		var delta_pos := spec.offset * bloom + hover + extra
		var rot_basis := Basis.from_euler(spec.rot_rad * bloom)
		var target_basis := rot_basis * spec.rest.basis
		var pivot_parent := spec.rest * spec.pivot
		var target_origin := pivot_parent + delta_pos - target_basis * spec.pivot
		spec.node.transform = Transform3D(target_basis, target_origin)


static func create_dust_ring(
	parent: Node3D,
	count: int,
	shard_color: Color,
	emit_color: Color
) -> Array[MeshInstance3D]:
	var container := parent.get_node_or_null("ReassemblyDust") as Node3D
	if container == null:
		container = Node3D.new()
		container.name = "ReassemblyDust"
		parent.add_child(container)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = shard_color
	mat.roughness = 0.42
	mat.metallic = 0.24
	mat.emission_enabled = true
	mat.emission = emit_color
	mat.emission_energy_multiplier = 1.4
	var prism := PrismMesh.new()
	prism.size = Vector3(0.008, 0.014, 0.007)
	var shards: Array[MeshInstance3D] = []
	for i in maxi(count, 0):
		var bit := MeshInstance3D.new()
		bit.name = "Shard_%d" % i
		bit.mesh = prism
		bit.material_override = mat
		bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bit.visible = false
		container.add_child(bit)
		shards.append(bit)
	return shards


static func update_dust_ring(
	shards: Array[MeshInstance3D],
	progress: float,
	center: Vector3,
	radius: Vector3
) -> void:
	var start_p := BLOOM_END * 0.85
	var end_p := FLOAT_END + 0.08
	var show := progress >= start_p and progress < end_p
	var n := shards.size()
	if n == 0:
		return
	if not show:
		for bit in shards:
			if is_instance_valid(bit):
				bit.visible = false
		return
	var span := maxf(end_p - start_p, 0.001)
	for i in n:
		var bit := shards[i]
		if not is_instance_valid(bit):
			continue
		bit.visible = true
		var phase := fposmod((progress - start_p) / span + float(i) / float(n), 1.0)
		var converge := 1.0 - phase
		var angle := float(i) * TAU / float(n) + progress * 4.2
		var off := Vector3(
			cos(angle) * radius.x,
			sin(angle) * radius.y,
			sin(angle * 2.0 + float(i)) * radius.z
		) * converge
		off.x = maxf(off.x, -0.048)
		off.z = minf(off.z, 0.02)
		bit.position = center + off
		bit.rotation = Vector3(angle * 0.7, angle * 1.1, phase * TAU)
		bit.scale = Vector3.ONE * (0.65 + 0.45 * sin(phase * PI))


const MUZZLE_LIGHT_DEFAULT_RANGE := 5.0
const MUZZLE_LIGHT_MIN_RANGE := 4.5
const MUZZLE_LIGHT_MAX_RANGE := 5.5
const MUZZLE_LIGHT_PEAK_HOLD := 0.033
const MUZZLE_LIGHT_DECAY_TAIL := 0.075
const MUZZLE_LIGHT_TOTAL_TIME := MUZZLE_LIGHT_PEAK_HOLD + MUZZLE_LIGHT_DECAY_TAIL


static func create_muzzle_light(view: Node3D, color: Color, range_m: float = MUZZLE_LIGHT_DEFAULT_RANGE) -> OmniLight3D:
	var muzzle := view.get_node_or_null("Muzzle") as Node3D
	if muzzle == null:
		return null
	var light := OmniLight3D.new()
	light.name = "MuzzleLight"
	light.light_color = color
	light.light_energy = 0.0
	light.omni_range = clampf(range_m, MUZZLE_LIGHT_MIN_RANGE, MUZZLE_LIGHT_MAX_RANGE)
	light.omni_attenuation = 1.35
	light.shadow_enabled = false
	light.visible = false
	muzzle.add_child(light)
	return light


## Two-frame high-energy muzzle spike (0..33ms) followed by a 0.075s exponential decay tail.
## Returns normalized energy multiplier in [0.0, 1.0], strictly 0.0 once elapsed >= total time.
static func muzzle_light_envelope(
	elapsed: float,
	peak_hold: float = MUZZLE_LIGHT_PEAK_HOLD,
	decay_tail: float = MUZZLE_LIGHT_DECAY_TAIL
) -> float:
	if elapsed < 0.0:
		return 0.0
	var hold := maxf(peak_hold, 0.001)
	var tail := maxf(decay_tail, 0.001)
	var total := hold + tail
	if elapsed >= total:
		return 0.0
	if elapsed <= hold:
		return lerpf(1.0, 0.86, elapsed / hold)
	var u := clampf((elapsed - hold) / tail, 0.0, 1.0)
	return 0.86 * exp(-4.8 * u) * (1.0 - u)


static func split_mesh_by_islands(source_mesh: ArrayMesh, classifier: Callable) -> Dictionary:
	var result: Dictionary = {}
	if source_mesh == null or source_mesh.get_surface_count() == 0 or not classifier.is_valid():
		return result

	var surface_count := source_mesh.get_surface_count()
	var pos_to_id: Dictionary = {}
	var uf_parent: Array[int] = []
	var surf_arrays: Array[Array] = []
	var surf_mats: Array[Material] = []
	var surf_tris: Array[Array] = []

	for s in surface_count:
		var arrays := source_mesh.surface_get_arrays(s)
		surf_arrays.append(arrays)
		surf_mats.append(source_mesh.surface_get_material(s))
		var tris: Array = []
		surf_tris.append(tris)
		if source_mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if verts.is_empty():
			continue
		var v_ids := PackedInt32Array()
		v_ids.resize(verts.size())
		for i in verts.size():
			var v := verts[i]
			var key := Vector3i(
				roundi(v.x * 10000.0),
				roundi(v.y * 10000.0),
				roundi(v.z * 10000.0)
			)
			var wid: int = pos_to_id.get(key, -1)
			if wid == -1:
				wid = uf_parent.size()
				pos_to_id[key] = wid
				uf_parent.append(wid)
			v_ids[i] = wid

		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var has_idx := not indices.is_empty()
		var tri_verts := indices.size() if has_idx else verts.size()
		for t in range(0, tri_verts - 2, 3):
			var i0 := indices[t] if has_idx else t
			var i1 := indices[t + 1] if has_idx else t + 1
			var i2 := indices[t + 2] if has_idx else t + 2
			_uf_union(uf_parent, v_ids[i0], v_ids[i1])
			_uf_union(uf_parent, v_ids[i1], v_ids[i2])
			tris.append(Vector4i(v_ids[i0], i0, i1, i2))

	var island_min: Dictionary = {}
	var island_max: Dictionary = {}
	for s in surface_count:
		var verts: PackedVector3Array = surf_arrays[s][Mesh.ARRAY_VERTEX]
		for tri in surf_tris[s]:
			var td: Vector4i = tri
			var root := _uf_find(uf_parent, td.x)
			var v0 := verts[td.y]
			var v1 := verts[td.z]
			var v2 := verts[td.w]
			if not island_min.has(root):
				island_min[root] = v0.min(v1).min(v2)
				island_max[root] = v0.max(v1).max(v2)
			else:
				island_min[root] = (island_min[root] as Vector3).min(v0).min(v1).min(v2)
				island_max[root] = (island_max[root] as Vector3).max(v0).max(v1).max(v2)

	var island_cluster: Dictionary = {}
	for root in island_min.keys():
		var mn: Vector3 = island_min[root]
		var mx: Vector3 = island_max[root]
		var centroid := (mn + mx) * 0.5
		island_cluster[root] = StringName(classifier.call(centroid, mn, mx))

	var cluster_surf_tris: Dictionary = {}
	for s in surface_count:
		for tri in surf_tris[s]:
			var td: Vector4i = tri
			var root := _uf_find(uf_parent, td.x)
			var cid: StringName = island_cluster[root]
			if not cluster_surf_tris.has(cid):
				var per_surf: Array[Array] = []
				for _k in surface_count:
					per_surf.append([])
				cluster_surf_tris[cid] = per_surf
			(cluster_surf_tris[cid][s] as Array).append(td)

	for cid in cluster_surf_tris.keys():
		var mesh := ArrayMesh.new()
		var per_surf: Array = cluster_surf_tris[cid]
		for s in surface_count:
			var tris: Array = per_surf[s]
			if tris.is_empty():
				continue
			var src: Array = surf_arrays[s]
			var dst := _rebuild_surface_arrays(src, tris)
			var surf_idx := mesh.get_surface_count()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, dst)
			if surf_mats[s] != null:
				mesh.surface_set_material(surf_idx, surf_mats[s])
		if mesh.get_surface_count() > 0:
			result[cid] = mesh

	return result


static func _rebuild_surface_arrays(src: Array, tris: Array) -> Array:
	var src_verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var has_norm: bool = src[Mesh.ARRAY_NORMAL] != null and not (src[Mesh.ARRAY_NORMAL] as PackedVector3Array).is_empty()
	var has_tan: bool = src[Mesh.ARRAY_TANGENT] != null and not (src[Mesh.ARRAY_TANGENT] as PackedFloat32Array).is_empty()
	var has_col: bool = src[Mesh.ARRAY_COLOR] != null and not (src[Mesh.ARRAY_COLOR] as PackedColorArray).is_empty()
	var has_uv: bool = src[Mesh.ARRAY_TEX_UV] != null and not (src[Mesh.ARRAY_TEX_UV] as PackedVector2Array).is_empty()
	var has_uv2: bool = src[Mesh.ARRAY_TEX_UV2] != null and not (src[Mesh.ARRAY_TEX_UV2] as PackedVector2Array).is_empty()

	var src_norms: PackedVector3Array = src[Mesh.ARRAY_NORMAL] if has_norm else PackedVector3Array()
	var src_tans: PackedFloat32Array = src[Mesh.ARRAY_TANGENT] if has_tan else PackedFloat32Array()
	var src_cols: PackedColorArray = src[Mesh.ARRAY_COLOR] if has_col else PackedColorArray()
	var src_uvs: PackedVector2Array = src[Mesh.ARRAY_TEX_UV] if has_uv else PackedVector2Array()
	var src_uv2s: PackedVector2Array = src[Mesh.ARRAY_TEX_UV2] if has_uv2 else PackedVector2Array()

	var remap: Dictionary = {}
	var dst_verts := PackedVector3Array()
	var dst_norms := PackedVector3Array()
	var dst_tans := PackedFloat32Array()
	var dst_cols := PackedColorArray()
	var dst_uvs := PackedVector2Array()
	var dst_uv2s := PackedVector2Array()
	var dst_indices := PackedInt32Array()
	dst_indices.resize(tris.size() * 3)

	var out_idx := 0
	for tri in tris:
		var td: Vector4i = tri
		var corners: Array[int] = [td.y, td.z, td.w]
		for old_v in corners:
			var new_v: int = remap.get(old_v, -1)
			if new_v == -1:
				new_v = dst_verts.size()
				remap[old_v] = new_v
				dst_verts.append(src_verts[old_v])
				if has_norm:
					dst_norms.append(src_norms[old_v])
				if has_tan:
					var base: int = old_v * 4
					dst_tans.append(src_tans[base])
					dst_tans.append(src_tans[base + 1])
					dst_tans.append(src_tans[base + 2])
					dst_tans.append(src_tans[base + 3])
				if has_col:
					dst_cols.append(src_cols[old_v])
				if has_uv:
					dst_uvs.append(src_uvs[old_v])
				if has_uv2:
					dst_uv2s.append(src_uv2s[old_v])
			dst_indices[out_idx] = new_v
			out_idx += 1

	var dst := []
	dst.resize(Mesh.ARRAY_MAX)
	dst[Mesh.ARRAY_VERTEX] = dst_verts
	if has_norm:
		dst[Mesh.ARRAY_NORMAL] = dst_norms
	if has_tan:
		dst[Mesh.ARRAY_TANGENT] = dst_tans
	if has_col:
		dst[Mesh.ARRAY_COLOR] = dst_cols
	if has_uv:
		dst[Mesh.ARRAY_TEX_UV] = dst_uvs
	if has_uv2:
		dst[Mesh.ARRAY_TEX_UV2] = dst_uv2s
	dst[Mesh.ARRAY_INDEX] = dst_indices
	return dst


static func _uf_find(parent: Array[int], x: int) -> int:
	var root := x
	while parent[root] != root:
		root = parent[root]
	var cur := x
	while cur != root:
		var nxt := parent[cur]
		parent[cur] = root
		cur = nxt
	return root


static func _uf_union(parent: Array[int], a: int, b: int) -> void:
	var ra := _uf_find(parent, a)
	var rb := _uf_find(parent, b)
	if ra != rb:
		parent[ra] = rb
