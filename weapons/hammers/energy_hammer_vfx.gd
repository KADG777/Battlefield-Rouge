class_name EnergyHammerVfx
extends RefCounted
## Ultra-1 + Crystal procedural VFX primitives for M3-3 Energy Hammers
## (Obsidian Gatling & Prism Laser). Faceted prisms, obsidian-gold crystal
## collars, and spectral energy veins; never touches simulation RNG.

const OBSIDIAN_DARK := Color(0.045, 0.048, 0.068, 1.0)
const BRUSHED_GOLD := Color(0.84, 0.66, 0.30, 1.0)
const MOLTEN_AMBER := Color(1.0, 0.44, 0.10, 0.88)
const MOLTEN_CORE := Color(1.0, 0.88, 0.56, 0.96)
const PRISM_CYAN := Color(0.32, 0.88, 1.0, 0.86)
const PRISM_VIOLET := Color(0.66, 0.44, 1.0, 0.82)
const PRISM_GOLD := Color(1.0, 0.82, 0.42, 0.92)
const MIRROR_AQUA := Color(0.45, 0.96, 1.0, 0.92)


static func _make_prism_mat(color: Color, emission_color: Color, emission_energy: float,
		additive := true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if additive else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	if not additive:
		mat.metallic = 0.65
		mat.roughness = 0.22
		mat.emission_enabled = true
		mat.emission = emission_color
		mat.emission_energy_multiplier = emission_energy
	return mat


static func _make_obsidian_mat(emission_color: Color, emission_energy := 0.8) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = OBSIDIAN_DARK
	mat.metallic = 0.78
	mat.roughness = 0.24
	mat.emission_enabled = true
	mat.emission = emission_color
	mat.emission_energy_multiplier = emission_energy
	return mat


static func _make_gold_mat(emission_energy := 0.55) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = BRUSHED_GOLD
	mat.metallic = 0.88
	mat.roughness = 0.26
	mat.emission_enabled = true
	mat.emission = Color(0.95, 0.72, 0.30)
	mat.emission_energy_multiplier = emission_energy
	return mat


static func _faceted_beam_mesh(sides: int, top_r: float, bottom_r: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = 1.0
	mesh.radial_segments = sides
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	return mesh


static func _octa_crystal_mesh(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.001
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 4
	mesh.rings = 1
	return mesh


static func _align_y_basis(axis_y: Vector3) -> Basis:
	var y := axis_y.normalized() if axis_y.length_squared() > 0.00001 else Vector3.UP
	var ref := Vector3.UP if absf(y.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


class PrismBeamSegment extends Node3D:
	var _outer: MeshInstance3D
	var _mid: MeshInstance3D
	var _core: MeshInstance3D
	var _veins: Array[MeshInstance3D] = []
	var _origin_node: Node3D
	var _hit_node: Node3D
	var _outer_mat: StandardMaterial3D
	var _mid_mat: StandardMaterial3D
	var _core_mat: StandardMaterial3D
	var _vein_mat: StandardMaterial3D
	var _phase := 0.0

	func _init() -> void:
		top_level = true
		process_mode = Node.PROCESS_MODE_PAUSABLE
		_outer_mat = EnergyHammerVfx._make_prism_mat(PRISM_VIOLET, PRISM_VIOLET, 1.4, true)
		_mid_mat = EnergyHammerVfx._make_prism_mat(PRISM_CYAN, PRISM_CYAN, 1.6, true)
		_core_mat = EnergyHammerVfx._make_prism_mat(Color(1.0, 0.97, 0.90, 0.98), Color.WHITE, 2.0, true)
		_vein_mat = EnergyHammerVfx._make_prism_mat(PRISM_GOLD, PRISM_GOLD, 1.8, true)

		_outer = _add_beam_layer("OuterPrism", 6, _outer_mat)
		_mid = _add_beam_layer("MidPrism", 3, _mid_mat)
		_core = _add_beam_layer("CorePrism", 6, _core_mat)

		for idx in 3:
			var vein := _add_beam_layer("CrystalVein%d" % idx, 3, _vein_mat)
			_veins.append(vein)

		_origin_node = _build_crystal_node("OriginPrismNode", 0.12)
		_hit_node = _build_crystal_node("HitPrismNode", 0.10)
		add_child(_origin_node)
		add_child(_hit_node)
		visible = false

	func _add_beam_layer(node_name: String, sides: int, mat: Material) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.name = node_name
		mi.mesh = EnergyHammerVfx._faceted_beam_mesh(sides, 1.0, 1.0)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		return mi

	func _build_crystal_node(node_name: String, radius: float) -> Node3D:
		var holder := Node3D.new()
		holder.name = node_name
		var upper := MeshInstance3D.new()
		upper.mesh = EnergyHammerVfx._octa_crystal_mesh(radius, radius * 1.45)
		upper.position = Vector3(0.0, radius * 0.72, 0.0)
		upper.material_override = EnergyHammerVfx._make_gold_mat(1.1)
		upper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(upper)

		var lower := MeshInstance3D.new()
		lower.mesh = EnergyHammerVfx._octa_crystal_mesh(radius, radius * 1.45)
		lower.position = Vector3(0.0, -radius * 0.72, 0.0)
		lower.rotation.z = PI
		lower.material_override = EnergyHammerVfx._make_obsidian_mat(PRISM_CYAN, 1.4)
		lower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(lower)

		var halo := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = radius * 1.15
		torus.outer_radius = radius * 1.48
		torus.rings = 6
		torus.ring_segments = 4
		halo.mesh = torus
		halo.material_override = _vein_mat
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(halo)
		return holder

	func update_segment(from: Vector3, to: Vector3, heat: float, variant: StringName, delta := 0.016) -> void:
		var span := to - from
		var raw_len := span.length()
		if raw_len < 0.02:
			visible = false
			return
		_phase += delta * 5.2
		var axis_y := span / raw_len
		var basis := EnergyHammerVfx._align_y_basis(axis_y)
		global_transform = Transform3D(basis, (from + to) * 0.5)

		var is_mirror := variant == &"mirror_bounce"
		var outer_r := lerpf(0.042, 0.072, heat) if is_mirror else lerpf(0.032, 0.056, heat)
		var mid_r := outer_r * 0.62
		var core_r := outer_r * 0.28

		_outer.transform = Transform3D(
			Basis(Vector3.UP, _phase * 0.5).scaled(Vector3(outer_r, raw_len, outer_r)),
			Vector3.ZERO
		)
		_mid.transform = Transform3D(
			Basis(Vector3.UP, -_phase * 0.9).scaled(Vector3(mid_r, raw_len, mid_r)),
			Vector3.ZERO
		)
		_core.transform = Transform3D(
			Basis.from_scale(Vector3(core_r, raw_len, core_r)),
			Vector3.ZERO
		)

		for i in _veins.size():
			var angle := _phase * 1.25 + float(i) * (TAU / 3.0)
			var offset := Vector3(cos(angle) * outer_r * 0.85, 0.0, sin(angle) * outer_r * 0.85)
			var vein_r := outer_r * 0.16
			_veins[i].transform = Transform3D(
				Basis(Vector3.UP, angle).scaled(Vector3(vein_r, raw_len, vein_r)),
				offset
			)

		if is_mirror:
			_outer_mat.albedo_color = PRISM_GOLD.lerp(Color(1.0, 0.58, 0.22, 0.92), heat)
			_mid_mat.albedo_color = MIRROR_AQUA.lerp(PRISM_GOLD, heat * 0.45)
			_vein_mat.albedo_color = Color(1.0, 0.90, 0.52, 0.95)
		else:
			_outer_mat.albedo_color = PRISM_VIOLET.lerp(Color(0.95, 0.42, 0.88, 0.88), heat)
			_mid_mat.albedo_color = PRISM_CYAN.lerp(PRISM_GOLD, heat * 0.55)
			_vein_mat.albedo_color = PRISM_GOLD.lerp(PRISM_CYAN, 0.35)

		_origin_node.position = Vector3(0.0, -raw_len * 0.5, 0.0)
		_origin_node.rotation = Vector3(0.0, _phase * 1.6, 0.0)
		_origin_node.scale = Vector3.ONE * (1.28 if is_mirror else 0.95)
		_hit_node.position = Vector3(0.0, raw_len * 0.5, 0.0)
		_hit_node.rotation = Vector3(0.0, -_phase * 2.0, 0.0)
		_hit_node.scale = Vector3.ONE * lerpf(0.85, 1.35, heat)
		visible = true


class PulseChargeLattice extends Node3D:
	var _outer_ring: MeshInstance3D
	var _inner_ring: MeshInstance3D
	var _core_crystal: MeshInstance3D
	var _ring_mat: StandardMaterial3D
	var _core_mat: StandardMaterial3D
	var _phase := 0.0

	func _init() -> void:
		top_level = true
		process_mode = Node.PROCESS_MODE_PAUSABLE
		_ring_mat = EnergyHammerVfx._make_gold_mat(1.25)
		_core_mat = EnergyHammerVfx._make_prism_mat(PRISM_CYAN, PRISM_CYAN, 2.0, true)

		var outer_torus := TorusMesh.new()
		outer_torus.inner_radius = 0.14
		outer_torus.outer_radius = 0.175
		outer_torus.rings = 6
		outer_torus.ring_segments = 4
		_outer_ring = MeshInstance3D.new()
		_outer_ring.mesh = outer_torus
		_outer_ring.material_override = _ring_mat
		_outer_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_outer_ring)

		var inner_torus := TorusMesh.new()
		inner_torus.inner_radius = 0.08
		inner_torus.outer_radius = 0.11
		inner_torus.rings = 3
		inner_torus.ring_segments = 4
		_inner_ring = MeshInstance3D.new()
		_inner_ring.mesh = inner_torus
		_inner_ring.material_override = _core_mat
		_inner_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_inner_ring)

		_core_crystal = MeshInstance3D.new()
		_core_crystal.mesh = EnergyHammerVfx._octa_crystal_mesh(0.055, 0.14)
		_core_crystal.material_override = EnergyHammerVfx._make_prism_mat(Color(1.0, 0.94, 0.78, 0.96), Color.WHITE, 2.2, true)
		_core_crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_core_crystal)
		visible = false

	func update_charge(muzzle_pos: Vector3, forward: Vector3, ratio: float, delta := 0.016) -> void:
		var clamped := clampf(ratio, 0.0, 1.0)
		if clamped <= 0.001:
			visible = false
			return
		_phase += delta * lerpf(3.0, 12.0, clamped)
		var basis := EnergyHammerVfx._align_y_basis(forward)
		global_transform = Transform3D(basis, muzzle_pos + forward.normalized() * 0.14)
		var outer_scale := lerpf(1.45, 0.58, clamped)
		var inner_scale := lerpf(1.25, 0.75, clamped)
		_outer_ring.transform = Transform3D(Basis(Vector3.UP, _phase).scaled(Vector3.ONE * outer_scale), Vector3.ZERO)
		_inner_ring.transform = Transform3D(Basis(Vector3.UP, -_phase * 1.7).scaled(Vector3.ONE * inner_scale), Vector3.ZERO)
		_core_crystal.transform = Transform3D(
			Basis(Vector3.UP, _phase * 2.2).scaled(Vector3.ONE * lerpf(0.35, 1.55, clamped)),
			Vector3.ZERO
		)
		_core_mat.albedo_color = PRISM_CYAN.lerp(PRISM_GOLD, clamped)
		visible = true


class PulseCannonMegaBeam extends Node3D:
	const LIFETIME := 0.36
	var _age := 0.0
	var _length := 1.0
	var _outer: MeshInstance3D
	var _mid: MeshInstance3D
	var _core: MeshInstance3D
	var _rings: Array[MeshInstance3D] = []
	var _outer_mat: ShaderMaterial
	var _mid_mat: ShaderMaterial
	var _core_mat: ShaderMaterial
	var _ring_mats: Array[ShaderMaterial] = []
	var _reflected := false

	func setup(from: Vector3, to: Vector3, reflected := false) -> void:
		top_level = true
		process_mode = Node.PROCESS_MODE_PAUSABLE
		_reflected = reflected
		var span := to - from
		_length = maxf(span.length(), 0.25)
		var axis_y := span / _length if span.length_squared() > 0.0001 else Vector3.FORWARD
		global_transform = Transform3D(EnergyHammerVfx._align_y_basis(axis_y), (from + to) * 0.5)

		var p := WeaponVFXStyle.params()
		var tint := PRISM_GOLD if reflected else PRISM_CYAN
		_core_mat = WeaponVFXStyle.make_beam_material(0.0, tint)
		_mid_mat = WeaponVFXStyle.make_beam_material(1.0, tint)
		_outer_mat = WeaponVFXStyle.make_beam_material(2.0, tint)
		for m: ShaderMaterial in [_core_mat, _mid_mat, _outer_mat]:
			m.set_shader_parameter("beam_length", _length)
			m.set_shader_parameter("heat", 0.72 if reflected else 0.25)
			m.set_shader_parameter("hdr_peak", float(p["beam_hdr"]) * 1.25)

		_outer = _make_layer(16, _outer_mat)
		_mid = _make_layer(16, _mid_mat)
		_core = _make_layer(12, _core_mat)

		var ramp := WeaponVFXStyle.thermal_ramp_from_tint(tint)
		var ring_count := clampi(int(_length / 3.2), 2, 10)
		for i in ring_count:
			var frac := (float(i) + 0.5) / float(ring_count)
			var rmat := WeaponVFXStyle.make_impact_burst_material(
				ramp["outer"], ramp["mid"], ramp["core"], 1.0,
				float(p["impact_hdr"]) * 1.05, false, float(i) * 2.7
			)
			rmat.set_shader_parameter("progress", 0.22)
			_ring_mats.append(rmat)
			var ring := MeshInstance3D.new()
			ring.mesh = WeaponVFXStyle.unit_quad_mesh()
			ring.rotation.x = -PI * 0.5
			ring.material_override = rmat
			ring.position = Vector3(0.0, lerpf(-_length * 0.48, _length * 0.48, frac), 0.0)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(ring)
			_rings.append(ring)

		_apply_scale(1.0)

	func _make_layer(sides: int, mat: Material) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = WeaponVFXStyle.beam_cylinder_mesh(sides)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		return mi

	func _apply_scale(t: float) -> void:
		var boost := 1.15 if _reflected else 1.0
		var outer_r := 0.22 * boost * t
		var mid_r := 0.115 * boost * t
		var core_r := 0.048 * boost * t
		_outer.transform = Transform3D(Basis.from_scale(Vector3(outer_r, _length, outer_r)), Vector3.ZERO)
		_mid.transform = Transform3D(Basis(Vector3.UP, _age * 7.0).scaled(Vector3(mid_r, _length, mid_r)), Vector3.ZERO)
		_core.transform = Transform3D(Basis.from_scale(Vector3(core_r, _length, core_r)), Vector3.ZERO)
		for i in _rings.size():
			var r_scale := lerpf(0.65, 1.85, 1.0 - t)
			_rings[i].scale = Vector3.ONE * r_scale

	func _process(delta: float) -> void:
		if get_tree().paused:
			return
		_age += delta
		if _age >= LIFETIME:
			queue_free()
			return
		var t := clampf(_age / LIFETIME, 0.0, 1.0)
		var fade := 1.0 - t
		_apply_scale(sqrt(fade))
		_outer_mat.set_shader_parameter("opacity", fade * 0.95)
		_mid_mat.set_shader_parameter("opacity", fade)
		_core_mat.set_shader_parameter("opacity", fade)
		for rmat in _ring_mats:
			rmat.set_shader_parameter("progress", clampf(0.18 + t * 0.82, 0.0, 1.0))


class CriticalMeltCone extends Node3D:
	var _outer_cone: MeshInstance3D
	var _inner_cone: MeshInstance3D
	var _collar: MeshInstance3D
	var _veins: Array[MeshInstance3D] = []
	var _shards: Array[MeshInstance3D] = []
	var _outer_mat: StandardMaterial3D
	var _inner_mat: StandardMaterial3D
	var _vein_mat: StandardMaterial3D
	var _phase := 0.0

	func _init() -> void:
		top_level = true
		process_mode = Node.PROCESS_MODE_PAUSABLE
		_outer_mat = EnergyHammerVfx._make_prism_mat(Color(0.88, 0.18, 0.04, 0.22), MOLTEN_AMBER, 1.2, true)
		_inner_mat = EnergyHammerVfx._make_prism_mat(Color(1.0, 0.48, 0.12, 0.42), MOLTEN_CORE, 1.6, true)
		_vein_mat = EnergyHammerVfx._make_prism_mat(Color(1.0, 0.84, 0.44, 0.72), Color.WHITE, 1.8, true)

		_outer_cone = MeshInstance3D.new()
		_outer_cone.name = "MoltenOuterCone"
		_outer_cone.mesh = EnergyHammerVfx._faceted_beam_mesh(6, 1.0, 0.06)
		_outer_cone.material_override = _outer_mat
		_outer_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_outer_cone)

		_inner_cone = MeshInstance3D.new()
		_inner_cone.name = "MoltenInnerCone"
		_inner_cone.mesh = EnergyHammerVfx._faceted_beam_mesh(6, 0.56, 0.04)
		_inner_cone.material_override = _inner_mat
		_inner_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_inner_cone)

		var collar_mesh := TorusMesh.new()
		collar_mesh.inner_radius = 0.11
		collar_mesh.outer_radius = 0.155
		collar_mesh.rings = 6
		collar_mesh.ring_segments = 4
		_collar = MeshInstance3D.new()
		_collar.name = "ObsidianEmitterCollar"
		_collar.mesh = collar_mesh
		_collar.material_override = EnergyHammerVfx._make_gold_mat(1.3)
		_collar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_collar)

		for idx in 4:
			var vein := MeshInstance3D.new()
			vein.mesh = EnergyHammerVfx._faceted_beam_mesh(3, 0.045, 0.012)
			vein.material_override = _vein_mat
			vein.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(vein)
			_veins.append(vein)

		var shard_mesh := EnergyHammerVfx._octa_crystal_mesh(0.06, 0.24)
		var obsidian_mat := EnergyHammerVfx._make_obsidian_mat(MOLTEN_AMBER, 1.6)
		for idx in 6:
			var shard := MeshInstance3D.new()
			shard.mesh = shard_mesh
			shard.material_override = obsidian_mat if idx % 2 == 0 else _vein_mat
			shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(shard)
			_shards.append(shard)
		visible = false

	func update_cone(muzzle_pos: Vector3, forward: Vector3, length: float, half_angle_deg: float, heat: float, delta := 0.016) -> void:
		var clamped_len := maxf(length, 0.5)
		var end_radius := tan(deg_to_rad(half_angle_deg)) * clamped_len * 0.55
		_phase += delta * 9.5
		var dir := forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
		global_transform = Transform3D(EnergyHammerVfx._align_y_basis(dir), muzzle_pos + dir * (clamped_len * 0.5))

		_outer_cone.transform = Transform3D(
			Basis(Vector3.UP, _phase * 0.35).scaled(Vector3(end_radius, clamped_len, end_radius)),
			Vector3.ZERO
		)
		_inner_cone.transform = Transform3D(
			Basis(Vector3.UP, -_phase * 0.7).scaled(Vector3(end_radius * 0.75, clamped_len * 0.94, end_radius * 0.75)),
			Vector3(0.0, -clamped_len * 0.03, 0.0)
		)
		_collar.position = Vector3(0.0, -clamped_len * 0.48, 0.0)
		_collar.rotation.y = _phase * 1.4

		for i in _veins.size():
			var angle := _phase * 0.65 + float(i) * (TAU / float(_veins.size()))
			var tilt := deg_to_rad(half_angle_deg * 0.34)
			var mid_r := end_radius * 0.22
			var v_basis := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, tilt)
			_veins[i].transform = Transform3D(
				v_basis.scaled(Vector3(end_radius * 0.28, clamped_len * 0.94, end_radius * 0.28)),
				Vector3(sin(angle) * mid_r, 0.0, cos(angle) * mid_r)
			)

		for i in _shards.size():
			var travel := fposmod(_phase * 0.42 + float(i) / float(_shards.size()), 1.0)
			var y_pos := lerpf(-clamped_len * 0.46, clamped_len * 0.46, travel)
			var spiral_r := lerpf(0.08, end_radius * 0.65, travel)
			var angle := float(i) * 1.7 + travel * TAU * 1.5
			_shards[i].position = Vector3(cos(angle) * spiral_r, y_pos, sin(angle) * spiral_r)
			_shards[i].rotation = Vector3(travel * 4.0, angle, 0.4)

		var intensity := clampf((heat - 0.75) / 0.25, 0.2, 1.0)
		_outer_mat.albedo_color = Color(0.86, 0.18 + intensity * 0.10, 0.04, 0.18 + intensity * 0.08)
		_inner_mat.albedo_color = Color(1.0, 0.48 + intensity * 0.14, 0.10, 0.38 + intensity * 0.14)
		visible = true


class VentBlastShockwave extends Node3D:
	const LIFETIME := 0.44
	var _age := 0.0
	var _radius := 5.5
	var _dome: MeshInstance3D
	var _ring: MeshInstance3D
	var _core: MeshInstance3D
	var _shards: Array[MeshInstance3D] = []
	var _shard_dirs: Array[Vector3] = []
	var _dome_mat: ShaderMaterial
	var _ring_mat: ShaderMaterial
	var _core_mat: ShaderMaterial

	func setup(center: Vector3, radius: float, heat_ratio: float) -> void:
		top_level = true
		process_mode = Node.PROCESS_MODE_PAUSABLE
		global_position = center
		_radius = maxf(radius, 1.5)
		var p := WeaponVFXStyle.params()
		var is_arc := WeaponVFXStyle.is_deadzone_arc()

		var outer_c := Color(1.0, 0.28, 0.06) if heat_ratio > 0.45 else Color(0.24, 0.72, 1.0)
		var mid_c := Color(1.0, 0.74, 0.22) if heat_ratio > 0.45 else Color(0.56, 0.92, 1.0)
		var core_c := Color(1.0, 0.98, 0.92)
		var hdr := float(p["impact_hdr"]) * lerpf(0.95, 1.35, heat_ratio)

		# 1. Hollow Fresnel crystalline energy shock dome (replaces 8x4 orange plastic ball!)
		_dome_mat = WeaponVFXStyle.make_impact_burst_material(
			outer_c, mid_c, core_c, 3.0, hdr * 0.85, false, 1.8 + heat_ratio * 7.0
		)
		_dome_mat.set_shader_parameter("progress", 0.14)
		_dome_mat.set_shader_parameter("soft_distance", 0.55)
		_dome = MeshInstance3D.new()
		_dome.mesh = WeaponVFXStyle.energy_dome_mesh()
		_dome.material_override = _dome_mat
		_dome.scale = Vector3.ONE * (_radius * 0.48)
		_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_dome)

		# 2. Ground-aligned refracting chromatic shockwave ring (replaces blocky 8-gon torus!)
		_ring_mat = WeaponVFXStyle.make_impact_burst_material(
			outer_c, mid_c, core_c, 1.0, hdr * 1.1, false, 4.2
		)
		_ring_mat.set_shader_parameter("progress", 0.16)
		_ring_mat.set_shader_parameter("ring_thickness", 0.14)
		_ring = MeshInstance3D.new()
		_ring.mesh = WeaponVFXStyle.unit_quad_mesh()
		_ring.rotation.x = -PI * 0.5
		_ring.scale = Vector3.ONE * (_radius * 1.55)
		_ring.material_override = _ring_mat
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_ring)

		# 3. Instantaneous incandescent star-flash core (replaces solid white cone!)
		_core_mat = WeaponVFXStyle.make_impact_burst_material(
			outer_c, mid_c, core_c, 0.0, hdr * 1.35, true, 8.5
		)
		_core_mat.set_shader_parameter("progress", 0.10)
		_core = MeshInstance3D.new()
		_core.mesh = WeaponVFXStyle.unit_quad_mesh()
		_core.material_override = _core_mat
		_core.scale = Vector3.ONE * (_radius * (0.92 if is_arc else 0.72))
		_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_core)

		# 4. Physical cleaved obsidian shards & spark streaks radiating outward
		var obsidian_mat := WeaponVFXStyle.make_crystal_shard_material(
			outer_c, mid_c, OBSIDIAN_DARK, 1.5, "vent_shard"
		)
		var spark_mat := WeaponVFXStyle.make_ballistic_material(
			mid_c, hdr * 1.15, 0.0, 1.35, 0.62, "vent_spark"
		)
		for i in 12:
			var angle := TAU * float(i) / 12.0
			var elev := 0.22 + 0.32 * float(i % 3)
			var dir := Vector3(cos(angle), elev, sin(angle)).normalized()
			var shard := MeshInstance3D.new()
			if i % 2 == 0:
				shard.mesh = WeaponVFXStyle.obsidian_shard_mesh(i % 3)
				shard.material_override = obsidian_mat
				shard.scale = Vector3(0.18, 0.36, 0.14)
			else:
				shard.mesh = WeaponVFXStyle.cross_streak_mesh()
				shard.material_override = spark_mat
				var u := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
				shard.basis = Basis.looking_at(dir, u)
				shard.scale = Vector3(0.042, 0.042, 0.62)
			shard.position = dir * (_radius * 0.25)
			shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(shard)
			_shards.append(shard)
			_shard_dirs.append(dir)

	func _process(delta: float) -> void:
		if get_tree().paused:
			return
		_age += delta
		if _age >= LIFETIME:
			queue_free()
			return
		var t := clampf(_age / LIFETIME, 0.0, 1.0)
		var ease_out := 1.0 - pow(1.0 - t, 3.0)
		var fade := 1.0 - t
		var cur_r := lerpf(_radius * 0.42, _radius, ease_out)
		_dome.scale = Vector3.ONE * cur_r
		_dome.rotation.y = t * 1.8
		_dome_mat.set_shader_parameter("progress", clampf(0.14 + t * 0.86, 0.0, 1.0))
		_ring.scale = Vector3.ONE * (cur_r * 2.15)
		_ring_mat.set_shader_parameter("progress", clampf(0.16 + t * 0.84, 0.0, 1.0))
		_core.visible = t < 0.55
		if _core.visible:
			_core_mat.set_shader_parameter("progress", clampf(t * 2.0, 0.0, 1.0))
		for i in _shards.size():
			_shards[i].position = _shard_dirs[i] * (_radius * 0.92 * ease_out)
			if i % 2 == 0:
				_shards[i].rotation = Vector3(t * 5.0, float(i), t * 3.0)
				var s := maxf(fade, 0.12)
				_shards[i].scale = Vector3(0.18 * s, 0.36 * s, 0.14 * s)
			else:
				var s := maxf(fade, 0.12)
				_shards[i].scale = Vector3(0.042 * s, 0.042 * s, 0.62 * s)


class PrismImplosionBurst extends Node3D:
	const LIFETIME := 0.46
	var _age := 0.0
	var _radius := 4.0
	var _ring: MeshInstance3D
	var _singularity: MeshInstance3D
	var _shards: Array[MeshInstance3D] = []
	var _dirs: Array[Vector3] = []
	var _ring_mat: ShaderMaterial
	var _sing_mat: ShaderMaterial

	func setup(center: Vector3, radius: float) -> void:
		top_level = true
		process_mode = Node.PROCESS_MODE_PAUSABLE
		global_position = center
		_radius = maxf(radius, 1.5)
		var p := WeaponVFXStyle.params()

		_ring_mat = WeaponVFXStyle.make_impact_burst_material(
			Color(0.56, 0.24, 1.0), PRISM_CYAN, Color(1.0, 0.99, 0.98),
			1.0, float(p["impact_hdr"]) * 1.15, false, 3.3
		)
		_ring_mat.set_shader_parameter("progress", 0.22)
		_ring = MeshInstance3D.new()
		_ring.mesh = WeaponVFXStyle.unit_quad_mesh()
		_ring.rotation.x = -PI * 0.5
		_ring.scale = Vector3.ONE * (_radius * 1.7)
		_ring.material_override = _ring_mat
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_ring)

		_sing_mat = WeaponVFXStyle.make_impact_burst_material(
			Color(0.62, 0.30, 1.0), PRISM_CYAN, Color(1.0, 0.99, 0.98),
			0.0, float(p["impact_hdr"]) * 1.4, true, 7.2
		)
		_sing_mat.set_shader_parameter("progress", 0.10)
		_singularity = MeshInstance3D.new()
		_singularity.mesh = WeaponVFXStyle.unit_quad_mesh()
		_singularity.scale = Vector3.ONE * (_radius * 0.85)
		_singularity.material_override = _sing_mat
		_singularity.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_singularity)

		var obs_mat := WeaponVFXStyle.make_crystal_shard_material(
			PRISM_CYAN, Color(0.72, 0.42, 1.0), OBSIDIAN_DARK, 1.65, "implosion_shard"
		)
		for i in 12:
			var a := TAU * float(i) / 12.0
			var elev := -0.15 + 0.35 * float(i % 4)
			var d := Vector3(cos(a), elev, sin(a)).normalized()
			var shard := MeshInstance3D.new()
			shard.mesh = WeaponVFXStyle.obsidian_shard_mesh(i % 3)
			shard.material_override = obs_mat
			shard.scale = Vector3(0.16, 0.34, 0.14)
			shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(shard)
			_shards.append(shard)
			_dirs.append(d)

	func _process(delta: float) -> void:
		if get_tree().paused:
			return
		_age += delta
		if _age >= LIFETIME:
			queue_free()
			return
		var t := clampf(_age / LIFETIME, 0.0, 1.0)
		var fade := 1.0 - t
		var r_now := lerpf(_radius * 0.85, 0.35, t / 0.22) if t < 0.22 else lerpf(0.35, _radius, (t - 0.22) / 0.78)
		_ring.scale = Vector3.ONE * (r_now * 2.1)
		_ring_mat.set_shader_parameter("progress", clampf(t, 0.05, 1.0))
		_sing_mat.set_shader_parameter("progress", clampf(t * 1.4, 0.0, 1.0))
		for i in _shards.size():
			_shards[i].position = _dirs[i] * r_now
			_shards[i].rotation = Vector3(t * 6.0, float(i), t * 4.0)
			var s := maxf(fade, 0.15)
			_shards[i].scale = Vector3(0.16 * s, 0.34 * s, 0.14 * s)


class HeavyLanceStreak extends Node3D:
	const LIFETIME := 0.16
	var _age := 0.0
	var _outer_mat: ShaderMaterial
	var _core_mat: ShaderMaterial

	func setup(from: Vector3, to: Vector3, outer_color: Color, core_color: Color, radius := 0.032) -> void:
		top_level = true
		process_mode = Node.PROCESS_MODE_PAUSABLE
		var span := to - from
		var length := maxf(span.length(), 0.2)
		var dir := span / length if span.length_squared() > 0.0001 else Vector3.FORWARD
		var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
		global_transform = Transform3D(Basis.looking_at(dir, up), (from + to) * 0.5)
		var p := WeaponVFXStyle.params()

		_outer_mat = WeaponVFXStyle.make_ballistic_material(
			outer_color, float(p["tracer_hdr"]) * 1.35, 0.0, 1.45, 0.65
		)
		_core_mat = WeaponVFXStyle.make_ballistic_material(
			core_color, float(p["tracer_hdr"]) * 1.65, 1.0, 0.85, 0.55
		)

		var outer := MeshInstance3D.new()
		outer.mesh = WeaponVFXStyle.cross_streak_mesh()
		outer.scale = Vector3(radius * 4.5, radius * 4.5, length)
		outer.material_override = _outer_mat
		outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(outer)

		var core := MeshInstance3D.new()
		core.mesh = WeaponVFXStyle.beam_cylinder_mesh(10)
		core.rotation.x = PI * 0.5
		core.scale = Vector3(radius * 0.72, length, radius * 0.72)
		core.material_override = _core_mat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(core)

	func _process(delta: float) -> void:
		if get_tree().paused:
			return
		_age += delta
		if _age >= LIFETIME:
			queue_free()
			return
		var fade := clampf(1.0 - _age / LIFETIME, 0.0, 1.0)
		_outer_mat.set_shader_parameter("alpha_boost", fade * 1.1)
		_core_mat.set_shader_parameter("alpha_boost", fade * 1.2)


static func spawn_pulse_mega_beam(parent: Node, from: Vector3, to: Vector3, reflected := false) -> PulseCannonMegaBeam:
	if parent == null:
		return null
	var beam := PulseCannonMegaBeam.new()
	parent.add_child(beam)
	beam.setup(from, to, reflected)
	return beam


static func spawn_vent_shockwave(parent: Node, origin: Vector3, impact: Vector3, radius: float, heat_ratio: float) -> VentBlastShockwave:
	if parent == null:
		return null
	var lance := HeavyLanceStreak.new()
	parent.add_child(lance)
	lance.setup(origin, impact, MOLTEN_AMBER, MOLTEN_CORE, lerpf(0.055, 0.11, heat_ratio))
	var wave := VentBlastShockwave.new()
	parent.add_child(wave)
	wave.setup(impact, radius, heat_ratio)
	return wave


static func spawn_twin_ap_lance(parent: Node, from: Vector3, to: Vector3) -> HeavyLanceStreak:
	if parent == null:
		return null
	var lance := HeavyLanceStreak.new()
	parent.add_child(lance)
	lance.setup(from, to, BRUSHED_GOLD, MOLTEN_CORE, 0.028)
	return lance


static func spawn_prism_implosion(parent: Node, center: Vector3, radius: float) -> PrismImplosionBurst:
	if parent == null:
		return null
	var burst := PrismImplosionBurst.new()
	parent.add_child(burst)
	burst.setup(center, radius)
	return burst
