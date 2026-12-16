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


## Volumetric Fresnel Shock-Shell + Sparks burst (replaces plastic SphereMesh feedback).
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
	var root := Node3D.new()
	root.name = "BoonVfxBurst"
	var shell := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = maxf(radius, 0.08)
	sphere.height = sphere.radius * 2.0
	sphere.radial_segments = 24
	sphere.rings = 14
	shell.mesh = sphere
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hot := color.lerp(Color(1.0, 0.96, 0.88), 0.72)
	var mat := make_material(SHADER_VOLUMETRIC_BLAST, {
		"progress": 0.0,
		"time_offset": fmod(absf(origin.x * 3.1 + origin.z * 5.7), 20.0),
		"core_color": color,
		"hot_color": hot,
		"refraction_strength": (0.022 if preset == Preset.PHYSICAL_FLUID else 0.032) * clampf(alpha_scale, 0.25, 1.0),
		"intensity": (1.45 if preset == Preset.PHYSICAL_FLUID else 1.85) * intensity_scale,
		"alpha_scale": alpha_scale,
	})
	shell.material_override = mat
	root.add_child(shell)

	# Secondary inner crystalline flash core for snappy impact punch.
	var core := MeshInstance3D.new()
	var core_r := radius * 0.20
	core.mesh = faceted_crystal_mesh(core_r, radius * 0.72, 6, true)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.material_override = make_material(SHADER_CRYSTAL_PROJ, {
		"obsidian_color": Color(0.02, 0.02, 0.03, 1.0),
		"vein_color": color,
		"rim_color": hot,
		"emission_strength": (2.2 if preset == Preset.PHYSICAL_FLUID else 2.9) * intensity_scale,
	})
	root.add_child(core)

	parent.add_child(root)
	root.global_position = origin
	root.scale = Vector3.ONE * 0.24

	var tween := root.create_tween()
	tween.tween_property(root, "scale", Vector3.ONE * 1.28, duration) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_method(func(v: float) -> void:
		if is_instance_valid(mat):
			mat.set_shader_parameter("progress", v)
		if is_instance_valid(core):
			core.scale = Vector3.ONE * maxf(0.01, 1.0 - v * 1.35)
			core.rotation.y = v * 4.5,
		0.0, 1.0, duration)
	tween.tween_callback(root.queue_free)

	if spawn_sparks and radius >= 0.28:
		var spark_count := clampi(int(round(radius * 10.0)), 6, 20)
		if preset == Preset.ETHEREAL_PRISM:
			spark_count = mini(26, spark_count + 5)
		BoonVfxParticles.spawn_burst(
			parent, origin, spark_count, duration * 1.35,
			radius * 2.4, radius * 5.6, radius * 1.2, radius * 3.8,
			9.5, clampf(radius * 0.065, 0.035, 0.09),
			hot, color, 2.2 if preset == Preset.PHYSICAL_FLUID else 3.2,
			origin.x + origin.z + radius, radius * 0.25, 0.0, 1.8)
	return root
