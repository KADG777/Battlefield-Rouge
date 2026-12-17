class_name BoonVfxStyle
extends RefCounted
## Dual-Preset Next-Gen Ability & Boon VFX Style Registry + Procedural Mesh & Shader Factory.
##
## Preset B-A (PHYSICAL_FLUID, default): Physical Fluid & Obsidian Refraction
##   - Grounded refractive water/magma/amber, fine Voronoi caustics, obsidian mineral contrast,
##     restrained HDR glints calibrated for Ultra-1 AgX.
## Preset B-B (ETHEREAL_PRISM): Ethereal Mind-Prism Surge
##   - Surreal Mind-Freak spectral prism edge dispersion, arcane rune-wave filaments,
##     high-contrast Hades-inspired layered silhouettes and crystalline cascades.

enum Preset {
	PHYSICAL_FLUID = 0,
	ETHEREAL_PRISM = 1,
}

static var preset: Preset = _initial_preset()
static var _shader_cache: Dictionary = {}
static var _mesh_cache: Dictionary = {}

const SHADER_SORROW_RIPPLE := "res://assets/shaders/vfx_boon_sorrow_ripple.gdshader"
const SHADER_SORROW_CREST := "res://assets/shaders/vfx_boon_sorrow_crest.gdshader"
const SHADER_SORROW_POOL := "res://assets/shaders/vfx_boon_sorrow_pool.gdshader"
const SHADER_CRYSTAL_PROJ := "res://assets/shaders/vfx_boon_crystal_projectile.gdshader"
const SHADER_VOLUMETRIC_BLAST := "res://assets/shaders/vfx_boon_volumetric_blast.gdshader"
const SHADER_SLOTH_STASIS := "res://assets/shaders/vfx_boon_sloth_stasis.gdshader"
const SHADER_DUAL_VORTEX := "res://assets/shaders/vfx_boon_dual_vortex.gdshader"
const SHADER_SHIELD_CRYSTAL := "res://assets/shaders/vfx_boon_shield_crystal.gdshader"
const SHADER_PARTICLE := "res://assets/shaders/vfx_boon_particle.gdshader"
const SHADER_SOOT_SMOKE := "res://assets/shaders/vfx_soot_smoke.gdshader"

const MAX_BLAST_LIGHTS := 4
const BLAST_LIGHT_ENERGY := 9.0
const BLAST_LIGHT_RANGE := 7.5
const BLAST_LIGHT_DURATION := 0.14
const BLAST_SMOKE_CARDS := 4
const BLAST_SMOKE_OPACITY_MAX := 0.46

static var _active_blast_lights := 0


static func _initial_preset() -> Preset:
	var raw := OS.get_environment("BOON_VFX_STYLE").strip_edges().to_lower()
	if raw == "":
		raw = OS.get_environment("MIND_FREAK_BOON_VFX").strip_edges().to_lower()
	if raw in ["bb", "b-b", "style_bb", "prism", "ethereal", "1"]:
		return Preset.ETHEREAL_PRISM
	return Preset.PHYSICAL_FLUID


## Returns a ground VFX Y height that stays cleanly above opaque mirror-water
## planes (e.g. SorrowRealm water_level) so screen-space refraction ripples are
## not depth-occluded beneath the opaque SSR water surface.
static func surface_y(parent: Node, origin: Vector3, clearance := 0.03) -> float:
	var cur := parent
	for _depth in 3:
		if cur == null:
			break
		var geo := cur.get_node_or_null("Geometry")
		if geo != null and "water_level" in geo:
			var deprived := bool(geo.get("deprived")) if "deprived" in geo else false
			if not deprived:
				var wl := float(geo.get("water_level"))
				if origin.y <= wl + 0.30:
					return maxf(origin.y, wl + clearance)
			break
		cur = cur.get_parent()
	return origin.y


## Returns 0.0..1.0 proximity damping based on distance from active first-person camera
## so close-range bursts never blind the crosshair.
static func camera_proximity_factor(parent: Node, point: Vector3, min_dist := 1.4, full_dist := 4.8) -> float:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return 1.0
	var vp := parent.get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam == null:
		var tree := parent.get_tree()
		if tree != null:
			var players := tree.get_nodes_in_group("player")
			if not players.is_empty() and players[0] is Node3D:
				var p_pos := (players[0] as Node3D).global_position + Vector3.UP * 1.55
				return smoothstep(min_dist, full_dist, p_pos.distance_to(point))
		return 1.0
	return smoothstep(min_dist, full_dist, cam.global_position.distance_to(point))


## Aligns a ground-plane VFX node's local +Y axis to a walkable surface normal
## so ripples and puddles sit flush on ramps without clipping or floating.
static func orient_to_normal(node: Node3D, normal: Vector3) -> void:
	if not is_instance_valid(node) or normal.length_squared() < 0.001:
		return
	var up := normal.normalized()
	if up.y < 0.70 or up.is_equal_approx(Vector3.UP):
		return
	var right := Vector3.FORWARD.cross(up)
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT.cross(up)
	right = right.normalized()
	var back := right.cross(up).normalized()
	node.basis = Basis(right, up, back)


static func style_mode() -> float:
	return 1.0 if preset == Preset.ETHEREAL_PRISM else 0.0


static func set_preset(value: Preset) -> void:
	preset = value


static func set_preset_by_name(tag: String) -> void:
	var lower := tag.strip_edges().to_lower()
	if lower in ["bb", "b-b", "style_bb", "prism", "ethereal", "1"]:
		preset = Preset.ETHEREAL_PRISM
	else:
		preset = Preset.PHYSICAL_FLUID


static func shader(path: String) -> Shader:
	if _shader_cache.has(path):
		var cached := _shader_cache[path] as Shader
		if cached != null:
			return cached
	var loaded := load(path) as Shader
	if loaded != null:
		_shader_cache[path] = loaded
	return loaded


static func make_material(shader_path: String, params: Dictionary = {}) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader(shader_path)
	mat.set_shader_parameter("style_mode", style_mode())
	for key in params.keys():
		mat.set_shader_parameter(String(key), params[key])
	return mat


static func ground_quad(radius: float) -> PlaneMesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius * 2.0, radius * 2.0)
	plane.subdivide_width = 4
	plane.subdivide_depth = 4
	return plane


## Curved 3D breaking wave crest ring with UV.x around loop, UV.y = base(0) to crest lip(1).
static func breaking_crest_ring_mesh(radius: float, height: float, segments := 48) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 4
	for i in segments:
		var u0 := float(i) / float(segments)
		var u1 := float(i + 1) / float(segments)
		var a0 := u0 * TAU
		var a1 := u1 * TAU
		for r in rows:
			var v0 := float(r) / float(rows)
			var v1 := float(r + 1) / float(rows)
			# Curling outward profile: leans out as it rises and curls forward at top lip.
			var rad0 := radius * (0.92 + 0.14 * sin(v0 * PI * 0.85) + 0.06 * v0 * v0)
			var rad1 := radius * (0.92 + 0.14 * sin(v1 * PI * 0.85) + 0.06 * v1 * v1)
			var y0 := height * pow(v0, 0.88)
			var y1 := height * pow(v1, 0.88)
			var p00 := Vector3(cos(a0) * rad0, y0, sin(a0) * rad0)
			var p10 := Vector3(cos(a1) * rad0, y0, sin(a1) * rad0)
			var p11 := Vector3(cos(a1) * rad1, y1, sin(a1) * rad1)
			var p01 := Vector3(cos(a0) * rad1, y1, sin(a0) * rad1)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(p10)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(p01)
	st.generate_normals()
	return st.commit()


## Sweeping 3D tidal arc for SorrowPulseSurge: smooth ground sheet + curling crest wall with UVs.
static func tidal_fan_sheet_mesh(half_angle_rad: float, inner_r := 0.18, outer_r := 1.0, segments := 32) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 5
	for i in segments:
		var u0 := float(i) / float(segments)
		var u1 := float(i + 1) / float(segments)
		var a0 := lerpf(-half_angle_rad, half_angle_rad, u0)
		var a1 := lerpf(-half_angle_rad, half_angle_rad, u1)
		for k in rings:
			var v0 := float(k) / float(rings)
			var v1 := float(k + 1) / float(rings)
			var r0 := lerpf(inner_r, outer_r, v0)
			var r1 := lerpf(inner_r, outer_r, v1)
			var y0 := 0.03 + 0.16 * pow(v0, 2.2)
			var y1 := 0.03 + 0.16 * pow(v1, 2.2)
			var p00 := Vector3(sin(a0) * r0, y0, -cos(a0) * r0)
			var p10 := Vector3(sin(a1) * r0, y0, -cos(a1) * r0)
			var p11 := Vector3(sin(a1) * r1, y1, -cos(a1) * r1)
			var p01 := Vector3(sin(a0) * r1, y1, -cos(a0) * r1)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(p10)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(p01)
	st.generate_normals()
	return st.commit()


static func tidal_fan_crest_mesh(half_angle_rad: float, radius := 1.0, height := 0.92, segments := 36) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 5
	for i in segments:
		var u0 := float(i) / float(segments)
		var u1 := float(i + 1) / float(segments)
		var a0 := lerpf(-half_angle_rad, half_angle_rad, u0)
		var a1 := lerpf(-half_angle_rad, half_angle_rad, u1)
		# Natural wave arch: highest in center of fan, tapering gracefully to edges.
		var arch0 := sin(u0 * PI)
		var arch1 := sin(u1 * PI)
		for k in rows:
			var v0 := float(k) / float(rows)
			var v1 := float(k + 1) / float(rows)
			var r0 := radius * (0.94 + 0.12 * sin(v0 * PI * 0.85))
			var r1 := radius * (0.94 + 0.12 * sin(v1 * PI * 0.85))
			var y0 := height * (0.28 + 0.72 * arch0) * pow(v0, 0.82)
			var y1 := height * (0.28 + 0.72 * arch0) * pow(v1, 0.82)
			var y0b := height * (0.28 + 0.72 * arch1) * pow(v0, 0.82)
			var y1b := height * (0.28 + 0.72 * arch1) * pow(v1, 0.82)
			var p00 := Vector3(sin(a0) * r0, y0, -cos(a0) * r0)
			var p10 := Vector3(sin(a1) * r0, y0b, -cos(a1) * r0)
			var p11 := Vector3(sin(a1) * r1, y1b, -cos(a1) * r1)
			var p01 := Vector3(sin(a0) * r1, y1, -cos(a0) * r1)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(p10)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(p01)
	st.generate_normals()
	return st.commit()


## Double-tapered razor-faceted obsidian crystal spear / shard aligned along -Z (forward) or +Y (up).
static func faceted_crystal_mesh(radius: float, length: float, sides := 6, along_y := false, tail_ratio := 0.32) -> ArrayMesh:
	var cache_key := "cry_%d_%.3f_%.3f_%s_%.2f" % [sides, radius, length, str(along_y), tail_ratio]
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var waist_z := length * (0.5 - tail_ratio)
	var tip := Vector3(0.0, length * 0.5, 0.0) if along_y else Vector3(0.0, 0.0, -length * 0.5)
	var tail := Vector3(0.0, -length * 0.5, 0.0) if along_y else Vector3(0.0, 0.0, length * 0.5)
	var ring: Array[Vector3] = []
	for i in sides:
		var ang := TAU * float(i) / float(sides)
		var asym := 1.0 + (0.16 if i % 2 == 0 else -0.10)
		var rx := cos(ang) * radius * asym
		var ry := sin(ang) * radius * (1.0 / asym)
		if along_y:
			ring.append(Vector3(rx, -waist_z, ry))
		else:
			ring.append(Vector3(rx, ry, waist_z))
	for i in sides:
		var a := ring[i]
		var b := ring[(i + 1) % sides]
		# Front facets (crisp flat-shaded crystal planes)
		st.set_uv(Vector2(0.5, 1.0))
		st.add_vertex(tip)
		st.set_uv(Vector2(0.0, 0.35))
		st.add_vertex(a)
		st.set_uv(Vector2(1.0, 0.35))
		st.add_vertex(b)
		# Tail facets
		st.set_uv(Vector2(0.5, 0.0))
		st.add_vertex(tail)
		st.set_uv(Vector2(1.0, 0.35))
		st.add_vertex(b)
		st.set_uv(Vector2(0.0, 0.35))
		st.add_vertex(a)
	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache[cache_key] = mesh
	return mesh


## Flared open helical refraction column for Dual Boon bursts (UV.x = angle, UV.y = height).
static func helical_pillar_mesh(bottom_r: float, top_r: float, height: float, segments := 36) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 8
	for i in segments:
		var u0 := float(i) / float(segments)
		var u1 := float(i + 1) / float(segments)
		var a0 := u0 * TAU
		var a1 := u1 * TAU
		for k in rows:
			var v0 := float(k) / float(rows)
			var v1 := float(k + 1) / float(rows)
			# Hourglass pinch in lower third, flaring into a grand crown at top.
			var pinch0 := 1.0 - 0.22 * sin(v0 * PI)
			var pinch1 := 1.0 - 0.22 * sin(v1 * PI)
			var r0 := lerpf(bottom_r, top_r, pow(v0, 1.35)) * pinch0
			var r1 := lerpf(bottom_r, top_r, pow(v1, 1.35)) * pinch1
			var y0 := height * v0
			var y1 := height * v1
			var p00 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var p10 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
			var p11 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			var p01 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(p10)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(p01)
	st.generate_normals()
	return st.commit()


## Tapered energy wake ribbon behind projectiles (crossed X-planes with smooth alpha fade).
static func build_wake_ribbon(length: float, width: float, col: Color, emission_energy := 2.2) -> Node3D:
	var root := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for plane_i in 2:
		var ang := float(plane_i) * PI * 0.5
		var side := Vector3(cos(ang), sin(ang), 0.0) * width
		var tip := Vector3(0.0, 0.0, length)
		var a := -side
		var b := side
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(a)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(b)
		st.set_uv(Vector2(0.5, 1.0))
		st.add_vertex(tip)
	st.generate_normals()
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = st.commit()
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := make_material(SHADER_SORROW_CREST, {
		"progress": 0.18,
		"is_fan": 1.0,
		"deep_color": Color(col.r * 0.14, col.g * 0.14, col.b * 0.22, 1.0),
		"mid_color": col,
		"crest_silver": col.lerp(Color.WHITE, 0.65),
		"curl_strength": 0.04,
		"intensity": emission_energy * 0.50,
	})
	mesh_inst.material_override = mat
	root.add_child(mesh_inst)
	return root


static func active_blast_light_count() -> int:
	return _active_blast_lights


## Self-contained DOOM Eternal 3-Layer Composite Explosion controller.
## Owns its shadowless OmniLight3D, staggered vfx_soot_smoke cards, fractured char/magma
## inner core, ignition flash, and ground shock ring as direct children so freeing the
## root early or unloading the scene always releases the light concurrency slot to 0.
class BoonVolumetricBlastNode extends Node3D:
	var _duration := 0.34
	var _smoke_duration := 0.42
	var _age := 0.0
	var _radius := 1.0
	var _light: OmniLight3D
	var _has_light_slot := false
	var _light_base_energy := 9.0
	var _flash_core: MeshInstance3D
	var _char_core: MeshInstance3D
	var _char_mat: ShaderMaterial
	var _ring_node: MeshInstance3D
	var _ring_mat: ShaderMaterial
	var _smoke_nodes: Array[MeshInstance3D] = []
	var _smoke_mats: Array[ShaderMaterial] = []
	var _smoke_dirs: Array[Vector3] = []
	var _smoke_delays: Array[float] = []
	var _smoke_scales: Array[float] = []

	func _release_light() -> void:
		if _has_light_slot:
			_has_light_slot = false
			BoonVfxStyle._active_blast_lights = maxi(BoonVfxStyle._active_blast_lights - 1, 0)
		if is_instance_valid(_light):
			_light.light_energy = 0.0
			_light.visible = false
		_light = null

	func _exit_tree() -> void:
		_release_light()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			_release_light()

	func _process(delta: float) -> void:
		_age += delta
		var p_core := clampf(_age / _duration, 0.0, 1.0)

		# Layer 1: T+0..T+1f white-hot HDR ignition core collapses rapidly + 0.14s exp light decay
		if is_instance_valid(_flash_core):
			var flash_t := clampf(_age / 0.068, 0.0, 1.0)
			if flash_t >= 1.0:
				_flash_core.visible = false
			else:
				var fscale := lerpf(0.95, 1.45, flash_t) * pow(1.0 - flash_t, 0.65)
				_flash_core.scale = Vector3.ONE * maxf(0.01, fscale)
				_flash_core.rotation.y += delta * 9.0
		if is_instance_valid(_light):
			if _age >= BoonVfxStyle.BLAST_LIGHT_DURATION:
				_release_light()
			else:
				var decay := exp(-_age / 0.042)
				_light.light_energy = _light_base_energy * decay

		# Layer 2a: Compact inner fractured obsidian-char & magma fissure core
		if is_instance_valid(_char_core) and is_instance_valid(_char_mat):
			_char_mat.set_shader_parameter("progress", p_core)
			var c_scale := lerpf(0.45, 1.04, 1.0 - pow(1.0 - p_core, 2.4))
			_char_core.scale = Vector3.ONE * c_scale
			_char_core.rotation.y += delta * 1.4

		# Layer 2b: 4 staggered expanding vfx_soot_smoke dark obsidian rolling smoke cards
		for i in _smoke_nodes.size():
			var sm := _smoke_nodes[i]
			var smat := _smoke_mats[i]
			if not is_instance_valid(sm) or not is_instance_valid(smat):
				continue
			var local_age := _age - _smoke_delays[i]
			if local_age < 0.0:
				sm.visible = false
				continue
			sm.visible = true
			var sp := clampf(local_age / _smoke_duration, 0.0, 1.0)
			smat.set_shader_parameter("progress", sp)
			var expand := lerpf(0.48, 1.55, 1.0 - pow(1.0 - sp, 2.1))
			sm.scale = Vector3.ONE * (_smoke_scales[i] * expand)
			sm.position = _smoke_dirs[i] * (_radius * (0.14 + 0.56 * sp)) + Vector3.UP * (0.28 * _radius * sp)

		# Layer 3b: Ground etched expanding shock ring
		if is_instance_valid(_ring_node) and is_instance_valid(_ring_mat):
			var rp := clampf(_age / (_duration * 0.92), 0.0, 1.0)
			_ring_mat.set_shader_parameter("progress", rp)
			var r_scale := lerpf(0.35, 1.38, 1.0 - pow(1.0 - rp, 2.3))
			_ring_node.scale = Vector3(r_scale, 1.0, r_scale)

		if _age >= maxf(_duration, _smoke_duration + 0.06):
			queue_free()


## DOOM Eternal 3-Layer Composite Explosion (replaces translucent SphereMesh soap bubble):
##   Layer 1 (T+0..T+1f): White-hot HDR ignition core + shadowless capped OmniLight3D (0.14s exp decay)
##   Layer 2 (T+1..T+16f): 4 staggered vfx_soot_smoke dark obsidian smoke cards + fractured magma/char core
##   Layer 3 (T+0..T+24f): Velocity-stretched thermal BoonVfxParticles sparks + ground etched shock ring
static func spawn_volumetric_burst(
		parent: Node,
		origin: Vector3,
		color: Color,
		radius: float,
		duration := 0.30,
		spawn_sparks := true,
		alpha_scale := 1.0,
		intensity_scale := 1.0) -> Node3D:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var eff_r := maxf(radius, 0.10)
	var eff_dur := maxf(duration, 0.14)
	var root := BoonVolumetricBlastNode.new()
	root.name = "BoonVfxBurst"
	root._duration = eff_dur
	root._smoke_duration = maxf(eff_dur * 1.15, 0.36)
	root._radius = eff_r

	var hot := color.lerp(Color(1.0, 0.97, 0.88), 0.82)
	var mid_warm := color.lerp(Color(1.0, 0.76, 0.22), 0.50) if color.r >= color.b else color.lerp(Color(0.38, 0.92, 1.0), 0.45)
	var seed_val := fmod(absf(origin.x * 3.1 + origin.z * 5.7 + eff_r * 2.3), 24.0)

	# --- Layer 1a: T+0..T+1f white-hot HDR faceted ignition core ---
	var flash_core := MeshInstance3D.new()
	flash_core.name = "BlastIgnitionCore"
	flash_core.mesh = faceted_crystal_mesh(eff_r * 0.26, eff_r * 0.70, 6, true, 0.22)
	flash_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash_core.material_override = make_material(SHADER_CRYSTAL_PROJ, {
		"obsidian_color": hot,
		"vein_color": mid_warm,
		"rim_color": Color(1.0, 0.99, 0.94, 1.0),
		"emission_strength": clampf((3.6 if preset == Preset.PHYSICAL_FLUID else 4.4) * intensity_scale, 2.0, 5.2),
	})
	root.add_child(flash_core)
	root._flash_core = flash_core

	# --- Layer 1b: Child-owned shadowless transient OmniLight3D (strict concurrency cap) ---
	if _active_blast_lights < MAX_BLAST_LIGHTS:
		_active_blast_lights += 1
		root._has_light_slot = true
		var l := OmniLight3D.new()
		l.name = "BlastTransientLight"
		l.shadow_enabled = false
		l.light_color = color.lerp(Color(1.0, 0.58, 0.14), 0.38)
		var size_factor := clampf(eff_r / 1.5, 0.65, 1.10)
		root._light_base_energy = BLAST_LIGHT_ENERGY * size_factor * clampf(intensity_scale, 0.45, 1.25)
		l.light_energy = root._light_base_energy
		l.omni_range = clampf(BLAST_LIGHT_RANGE * size_factor, 4.8, 8.5)
		l.omni_attenuation = 1.55
		root.add_child(l)
		root._light = l

	# --- Layer 2a: Compact fractured obsidian-char & magma fissure inner core ---
	var char_core := MeshInstance3D.new()
	char_core.name = "BlastCharCore"
	var sphere := SphereMesh.new()
	sphere.radius = eff_r * 0.56
	sphere.height = sphere.radius * 2.0
	sphere.radial_segments = 20
	sphere.rings = 12
	char_core.mesh = sphere
	char_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var char_mat := make_material(SHADER_VOLUMETRIC_BLAST, {
		"progress": 0.0,
		"time_offset": seed_val,
		"core_color": color,
		"hot_color": hot,
		"refraction_strength": 0.018 * clampf(alpha_scale, 0.25, 1.0),
		"intensity": (1.55 if preset == Preset.PHYSICAL_FLUID else 1.95) * intensity_scale,
		"alpha_scale": clampf(alpha_scale, 0.2, 1.15),
		"soft_distance": 0.35,
	})
	char_core.material_override = char_mat
	root.add_child(char_core)
	root._char_core = char_core
	root._char_mat = char_mat

	# --- Layer 2b: 4 staggered rolling vfx_soot_smoke obsidian dark-anchor cards (2A <= 0.48) ---
	var smoke_quad := QuadMesh.new()
	smoke_quad.size = Vector2.ONE
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(origin.x * 193.0 + origin.z * 389.0 + eff_r * 97.0)) + 29
	var smoke_opacity := clampf(BLAST_SMOKE_OPACITY_MAX * clampf(alpha_scale, 0.35, 1.0), 0.16, BLAST_SMOKE_OPACITY_MAX)
	for i in BLAST_SMOKE_CARDS:
		var ang := (TAU * float(i) / float(BLAST_SMOKE_CARDS)) + rng.randf_range(-0.32, 0.32)
		var elev := rng.randf_range(-0.14, 0.40)
		var dir := Vector3(cos(ang), elev, sin(ang)).normalized()
		var card := MeshInstance3D.new()
		card.name = "BlastSootSmoke%d" % i
		card.mesh = smoke_quad
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var smat := make_material(SHADER_SOOT_SMOKE, {
			"soot_color": Color(0.010, 0.010, 0.015, 1.0),
			"ash_color": Color(0.062, 0.054, 0.066, 1.0),
			"rim_color": color.lerp(Color(1.0, 0.48, 0.08), 0.45),
			"ember_color": mid_warm,
			"opacity": smoke_opacity,
			"progress": 0.0,
			"seed_phase": seed_val + float(i) * 4.7,
			"noise_scale": rng.randf_range(2.4, 3.5),
			"rim_transmit": 1.35,
			"ember_strength": 1.15,
			"soft_distance": 0.38,
			"billboard": true,
		})
		card.material_override = smat
		var base_sz := eff_r * rng.randf_range(1.28, 1.62)
		card.position = dir * (eff_r * 0.16)
		card.scale = Vector3.ONE * (base_sz * 0.58)
		root.add_child(card)
		root._smoke_nodes.append(card)
		root._smoke_mats.append(smat)
		root._smoke_dirs.append(dir)
		root._smoke_delays.append(0.008 * float(i))
		root._smoke_scales.append(base_sz)

	# --- Layer 3b: Ground-hugging etched shock ring with vfx_depth_soft ---
	var ring := MeshInstance3D.new()
	ring.name = "BlastGroundShockRing"
	ring.mesh = ground_quad(eff_r * 1.45)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring_y := (-origin.y + 0.045) if (origin.y > 0.06 and origin.y <= eff_r * 2.2) else 0.04
	ring.position = Vector3(0.0, ring_y, 0.0)
	var ring_mat := make_material(SHADER_SORROW_RIPPLE, {
		"progress": 0.02,
		"time_offset": seed_val + 2.1,
		"deep_color": Color(0.025, 0.008, 0.008, 1.0),
		"crest_color": color,
		"foam_color": mid_warm.lerp(hot, 0.45),
		"refraction_strength": 0.010,
		"intensity": 1.05 * intensity_scale,
		"alpha_scale": clampf(alpha_scale * 0.88, 0.25, 1.0),
		"soft_distance": 0.035,
		"intersection_width": 0.025,
	})
	ring.material_override = ring_mat
	root.add_child(ring)
	root._ring_node = ring
	root._ring_mat = ring_mat

	parent.add_child(root)
	root.global_position = origin

	# --- Layer 3a: High-speed velocity-stretched thermal sparks (BoonVfxParticles MultiMesh) ---
	if spawn_sparks and eff_r >= 0.24:
		var spark_count := clampi(int(round(eff_r * 13.0)), 10, 26)
		if preset == Preset.ETHEREAL_PRISM:
			spark_count = mini(32, spark_count + 6)
		BoonVfxParticles.spawn_burst(
			parent, origin, spark_count, maxf(eff_dur * 1.35, 0.42),
			eff_r * 2.8, eff_r * 6.0, eff_r * 1.2, eff_r * 3.8,
			10.5, clampf(eff_r * 0.052, 0.032, 0.078),
			mid_warm, color, 2.2 if preset == Preset.PHYSICAL_FLUID else 2.8,
			origin.x + origin.z + eff_r, eff_r * 0.22, 0.0, 1.65)
	return root
