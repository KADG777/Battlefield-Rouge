class_name BallisticHammerVfx
extends RefCounted
## Ultra-1 + Crystal anti-plastic VFX factory for M3-2 ballistic reforge hammers.
## Every effect uses sharp faceted octahedron/prism geometry and angular shards;
## zero spheres, zero smooth plastic blobs, and zero global RNG consumption (ADR 0005).

const OBSIDIAN_COLOR := Color(0.03, 0.04, 0.07, 1.0)
const RAIL_CYAN := Color(0.36, 0.92, 1.0, 0.96)
const GOLD_AMBER := Color(1.0, 0.78, 0.28, 0.96)
const CRIMSON_SLUG := Color(1.0, 0.34, 0.22, 0.96)
const VIOLET_SHARD := Color(0.74, 0.42, 1.0, 0.95)
const MAX_ACTIVE_EFFECTS := 48

static var _octahedron_mesh: ArrayMesh
static var _diamond_rod_mesh: ArrayMesh
static var _shard_prism_mesh: PrismMesh
static var _obsidian_mat: ShaderMaterial
static var _obsidian_preset_ver := -1
static var _emissive_mats: Dictionary = {}
static var _active_count := 0
static var _fx_seq := 0


static func _ensure_shared() -> void:
	if _octahedron_mesh == null:
		_octahedron_mesh = _build_faceted_octahedron(0.5, 1.0)
	if _diamond_rod_mesh == null:
		_diamond_rod_mesh = _build_diamond_rod()
	if _shard_prism_mesh == null:
		_shard_prism_mesh = PrismMesh.new()
		_shard_prism_mesh.size = Vector3(0.08, 0.22, 0.05)
	var ver := WeaponVFXStyle.preset_version()
	if _obsidian_mat == null or _obsidian_preset_ver != ver:
		_obsidian_preset_ver = ver
		_obsidian_mat = WeaponVFXStyle.make_crystal_shard_material(
			Color(0.32, 0.80, 1.0),
			Color(1.0, 0.72, 0.24),
			OBSIDIAN_COLOR,
			1.25,
			"ballistic_obsidian"
		)


static func _emissive_material(color: Color, additive := false, energy := 2.6) -> StandardMaterial3D:
	var key := "%s_%s_%.1f" % [color.to_html(true), str(additive), energy]
	if not _emissive_mats.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.metallic = 0.2
		mat.roughness = 0.15
		mat.emission_enabled = true
		mat.emission = Color(color.r, color.g, color.b)
		mat.emission_energy_multiplier = energy
		if additive:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			mat.metallic = 0.28
			mat.roughness = 0.22
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		elif color.a < 0.99:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_emissive_mats[key] = mat
	return _emissive_mats[key]


## Flat-shaded faceted octahedron (8 sharp triangles, hard per-face normals).
static func _build_faceted_octahedron(radius: float, half_height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0.0, half_height, 0.0)
	var bot := Vector3(0.0, -half_height, 0.0)
	var ring: Array[Vector3] = [
		Vector3(radius, 0.0, 0.0),
		Vector3(0.0, 0.0, radius),
		Vector3(-radius, 0.0, 0.0),
		Vector3(0.0, 0.0, -radius),
	]
	for i in 4:
		var a := ring[i]
		var b := ring[(i + 1) % 4]
		_push_tri(st, top, b, a)
		_push_tri(st, bot, a, b)
	return st.commit()


## Elongated 4-sided diamond prism along -Z..+Z (length 1.0, sharp chamfered edges).
static func _build_diamond_rod() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := 0.5
	var z0 := -0.5
	var z1 := 0.5
	var front: Array[Vector3] = [
		Vector3(r, 0.0, z0),
		Vector3(0.0, r, z0),
		Vector3(-r, 0.0, z0),
		Vector3(0.0, -r, z0),
	]
	var back: Array[Vector3] = [
		Vector3(r, 0.0, z1),
		Vector3(0.0, r, z1),
		Vector3(-r, 0.0, z1),
		Vector3(0.0, -r, z1),
	]
	var tip_f := Vector3(0.0, 0.0, z0 - 0.06)
	var tip_b := Vector3(0.0, 0.0, z1 + 0.06)
	for i in 4:
		var n := (i + 1) % 4
		_push_tri(st, front[i], front[n], back[n])
		_push_tri(st, front[i], back[n], back[i])
		_push_tri(st, tip_f, front[n], front[i])
		_push_tri(st, tip_b, back[i], back[n])
	return st.commit()


static func _push_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)


static func _safe_basis(dir: Vector3) -> Basis:
	var d := dir.normalized() if dir.length_squared() > 0.00001 else Vector3.FORWARD
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	return Basis.looking_at(d, up)


static func _spawn_light(parent: Node, pos: Vector3, color: Color, energy: float, range_m: float, duration: float) -> void:
	var light := _TransientLight.new(color, energy, range_m, duration)
	parent.add_child(light)
	light.global_position = pos


## Use the moving streak alone. The pointed caps of a full-length crystal
## rod extend past both endpoints and can cross the camera on long shots.
static func spawn_fan_tracer(parent: Node, from: Vector3, to: Vector3) -> void:
	if parent == null or _active_count >= MAX_ACTIVE_EFFECTS:
		return
	var tracer := Tracer.spawn(parent, from, to, GOLD_AMBER, Tracer.Style.PELLET)
	if tracer != null:
		tracer.process_mode = Node.PROCESS_MODE_PAUSABLE
		_active_count += 1
		tracer.tree_exiting.connect(_release_fan_tracer, CONNECT_ONE_SHOT)


static func _release_fan_tracer() -> void:
	_active_count -= 1


## Persistent-fade diamond crystal bolt (echo rounds, ricochet, overpen shrapnel).
static func spawn_crystal_bolt(
	parent: Node,
	from: Vector3,
	to: Vector3,
	color: Color = GOLD_AMBER,
	width: float = 0.045,
	lifetime: float = 0.22
) -> Node3D:
	if parent == null or _active_count >= MAX_ACTIVE_EFFECTS:
		return null
	var span := to - from
	var length := span.length()
	if length < 0.08:
		return null
	_ensure_shared()
	var dir := span / length
	var lead := minf(0.45, length * 0.25)
	var start := from + dir * lead
	var clamped_len := minf(maxf(length - lead, 0.08), 140.0)
	var node := _CrystalBoltFx.new()
	node.lifetime = lifetime
	node.base_scale = Vector3(width, width, clamped_len)
	parent.add_child(node)
	node.global_transform = Transform3D(_safe_basis(dir), start + dir * (clamped_len * 0.5))

	var p := WeaponVFXStyle.params()
	var core := MeshInstance3D.new()
	core.mesh = WeaponVFXStyle.cross_streak_mesh()
	core.material_override = WeaponVFXStyle.make_ballistic_material(
		color, float(p["tracer_hdr"]) * 1.25, 0.0, 1.25, 0.72, "hammer_bolt"
	)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.scale = Vector3(width * 2.4, width * 2.4, clamped_len)
	node.add_child(core)
	node.core_mesh = core
	node.base_scale = core.scale

	var shell := MeshInstance3D.new()
	shell.mesh = _diamond_rod_mesh
	shell.material_override = _obsidian_mat
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.rotation.z = PI * 0.25
	shell.scale = Vector3(width * 0.45, width * 0.45, clamped_len * 0.45)
	node.add_child(shell)
	node.shell_mesh = shell
	return node


## High-energy piercing rail spike (Pistol H3 Rail Hammer, Shotgun H1 Rail Slug, Rifle H2 Sniper Core).
static func spawn_rail_spike(
	parent: Node,
	from: Vector3,
	to: Vector3,
	accent: Color = RAIL_CYAN,
	width: float = 0.095,
	lifetime: float = 0.42
) -> Node3D:
	if parent == null or _active_count >= MAX_ACTIVE_EFFECTS:
		return null
	var span := to - from
	var length := span.length()
	if length < 0.15:
		return null
	_ensure_shared()
	var dir := span / length
	var lead := minf(0.60, length * 0.2)
	var start := from + dir * lead
	var clamped_len := minf(maxf(length - lead, 0.15), 160.0)
	var basis := _safe_basis(dir)

	var fx := _RailSpikeFx.new()
	fx.lifetime = lifetime
	parent.add_child(fx)
	fx.global_transform = Transform3D(basis, start)

	var p := WeaponVFXStyle.params()
	var ramp := WeaponVFXStyle.thermal_ramp_from_tint(accent)
	# Volumetric HDR piercing rail beam with crackling kinetic arcs
	var core_w := width * 2.2 * float(p["tracer_width_scale"])
	var core := MeshInstance3D.new()
	core.mesh = WeaponVFXStyle.cross_streak_mesh()
	core.material_override = WeaponVFXStyle.make_ballistic_material(
		accent, float(p["beam_hdr"]) * 1.15, 0.0, 1.65, 0.55, "rail_spike_core"
	)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.position = Vector3(0.0, 0.0, -clamped_len * 0.5)
	core.scale = Vector3(core_w, core_w, clamped_len)
	fx.add_child(core)
	fx.core_mesh = core
	fx.core_base_scale = core.scale

	# Helical prismatic plasma sheath around the rail shot
	var outer := MeshInstance3D.new()
	outer.mesh = WeaponVFXStyle.beam_cylinder_mesh(12)
	var sheath_mat := WeaponVFXStyle.make_beam_material(1.0, accent)
	sheath_mat.set_shader_parameter("beam_length", clamped_len)
	sheath_mat.set_shader_parameter("heat", 0.28 if accent == RAIL_CYAN else 0.72)
	outer.material_override = sheath_mat
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outer.position = Vector3(0.0, 0.0, -clamped_len * 0.5)
	outer.rotation.x = PI * 0.5
	outer.scale = Vector3(width * 0.95, clamped_len, width * 0.95)
	fx.add_child(outer)
	fx.outer_mesh = outer
	fx.outer_base_scale = outer.scale

	# Sonic refracting prism rings spaced along the piercing trajectory
	var ring_count := clampi(int(clamped_len / 2.6), 3, 7)
	for r in ring_count:
		var t := (float(r) + 0.5) / float(ring_count)
		var ring_root := Node3D.new()
		ring_root.position = Vector3(0.0, 0.0, -clamped_len * t)
		fx.add_child(ring_root)
		var sonic := MeshInstance3D.new()
		sonic.mesh = WeaponVFXStyle.unit_quad_mesh()
		var s_mat := WeaponVFXStyle.make_impact_burst_material(
			ramp["outer"], ramp["mid"], ramp["core"], 1.0,
			float(p["impact_hdr"]) * 0.9, false, float(r) * 3.1
		)
		s_mat.set_shader_parameter("progress", 0.22 + t * 0.22)
		s_mat.set_shader_parameter("ring_thickness", 0.14)
		sonic.material_override = s_mat
		sonic.scale = Vector3.ONE * (width * 6.5)
		sonic.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_root.add_child(sonic)
		fx.chevron_rings.append(ring_root)

	_spawn_light(parent, from + dir * minf(1.2, clamped_len * 0.5), accent, 4.5, 4.5, 0.14)
	_spawn_light(parent, from + dir * clamped_len, accent, 5.2, 5.5, 0.18)
	return fx


## Curved angular obsidian-gold crystal deflect arc (Pistol H4 Deflect Reload).
static func spawn_deflect_arc(
	parent: Node,
	origin: Vector3,
	forward: Vector3,
	lifetime: float = 0.35,
	parried := false
) -> Node3D:
	if parent == null or _active_count >= MAX_ACTIVE_EFFECTS:
		return null
	_ensure_shared()
	var fx := _DeflectArcFx.new()
	fx.lifetime = lifetime
	parent.add_child(fx)
	var dir := forward.normalized() if forward.length_squared() > 0.001 else Vector3.FORWARD
	fx.global_transform = Transform3D(_safe_basis(dir), origin + dir * 0.85)

	var segments := 9
	var arc_span := deg_to_rad(110.0)
	var radius := 0.85 if not parried else 1.15
	var accent := GOLD_AMBER if parried else RAIL_CYAN
	var edge_mat := _emissive_material(accent, true, 3.6 if parried else 2.5)
	for i in segments:
		var frac := float(i) / float(segments - 1) - 0.5
		var angle := frac * arc_span
		var blade := MeshInstance3D.new()
		blade.mesh = _octahedron_mesh
		blade.material_override = edge_mat if i % 2 == 0 else _obsidian_mat
		blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		blade.position = Vector3(sin(angle) * radius, absf(frac) * -0.14, -cos(angle) * radius + radius)
		blade.rotation = Vector3(0.2, -angle, frac * 0.7)
		blade.scale = Vector3(0.08, 0.42 if not parried else 0.56, 0.05)
		fx.add_child(blade)
		fx.blades.append(blade)

	_spawn_light(parent, origin + dir * 1.1, accent, 4.0 if parried else 2.4, 3.8, minf(lifetime, 0.22))
	return fx


## Sharp radiating crystal cluster detonation (Rifle H5 Grenade & Shotgun H6 Delayed Detonate).
static func spawn_crystal_detonation(
	parent: Node,
	center: Vector3,
	radius: float = 3.5,
	accent: Color = GOLD_AMBER,
	heavy := false
) -> Node3D:
	if parent == null or _active_count >= MAX_ACTIVE_EFFECTS:
		return null
	_ensure_shared()
	var fx := _CrystalDetonationFx.new()
	fx.lifetime = 0.58 if heavy else 0.44
	fx.max_radius = maxf(radius, 1.0)
	parent.add_child(fx)
	fx.global_position = center

	_fx_seq += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xC4757A1 + _fx_seq * 97

	var p := WeaponVFXStyle.params()
	var ramp := WeaponVFXStyle.thermal_ramp_from_tint(accent)
	var shard_count := 18 if heavy else 12
	var glow_shard_mat := WeaponVFXStyle.make_crystal_shard_material(
		ramp["outer"], ramp["mid"], OBSIDIAN_COLOR, 1.8 if heavy else 1.4,
		"det_shard_" + accent.to_html(false)
	)
	var spark_mat := WeaponVFXStyle.make_ballistic_material(
		accent, float(p["impact_hdr"]) * 1.25, 0.0, 1.4, 0.62, "det_spark"
	)
	for i in shard_count:
		var theta := rng.randf() * TAU
		var elev := rng.randf_range(-0.25, 0.85)
		var dir := Vector3(cos(theta) * cos(elev), sin(elev), sin(theta) * cos(elev)).normalized()
		var shard := MeshInstance3D.new()
		if i % 3 == 2:
			shard.mesh = WeaponVFXStyle.cross_streak_mesh()
			shard.material_override = spark_mat
			var s_len := rng.randf_range(0.32, 0.68) * (1.25 if heavy else 1.0)
			shard.scale = Vector3(0.036, 0.036, s_len)
		else:
			shard.mesh = WeaponVFXStyle.obsidian_shard_mesh(i % 3)
			shard.material_override = _obsidian_mat if (i % 3 == 0) else glow_shard_mat
			var s := rng.randf_range(0.14, 0.30) * (1.2 if heavy else 1.0)
			shard.scale = Vector3(s * 0.65, s * 1.45, s * 0.62)
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shard.basis = _safe_basis(dir)
		fx.add_child(shard)
		fx.shards.append(shard)
		fx.shard_dirs.append(dir)
		fx.shard_speeds.append(rng.randf_range(radius * 2.0, radius * 3.6))
		fx.shard_spins.append(Vector3(rng.randf_range(-10.0, 10.0), rng.randf_range(-10.0, 10.0), rng.randf_range(-10.0, 10.0)))

	# Shader-driven refracting prismatic shockwave ring (replaces blocky 8-rod ring!)
	var ring_root := Node3D.new()
	fx.add_child(ring_root)
	fx.ring_root = ring_root
	var ring_mat := WeaponVFXStyle.make_impact_burst_material(
		ramp["outer"], ramp["mid"], ramp["core"], 1.0,
		float(p["impact_hdr"]) * (1.25 if heavy else 1.0), false, fmod(float(_fx_seq) * 2.9, 48.0)
	)
	ring_mat.set_shader_parameter("progress", 0.14)
	ring_mat.set_shader_parameter("ring_thickness", 0.14)
	fx.ring_mat = ring_mat
	var ring_quad := MeshInstance3D.new()
	ring_quad.mesh = WeaponVFXStyle.unit_quad_mesh()
	ring_quad.rotation.x = -PI * 0.5
	ring_quad.scale = Vector3.ONE * (radius * 1.9)
	ring_quad.material_override = ring_mat
	ring_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_root.add_child(ring_quad)

	# Central HDR star-burst flash + hollow Fresnel shock shell
	var core_mat := WeaponVFXStyle.make_impact_burst_material(
		ramp["outer"], ramp["mid"], ramp["core"], 0.0,
		float(p["impact_hdr"]) * (1.45 if heavy else 1.15), true, fmod(float(_fx_seq) * 5.3, 48.0)
	)
	core_mat.set_shader_parameter("progress", 0.08)
	fx.core_mat = core_mat
	var core := MeshInstance3D.new()
	core.mesh = WeaponVFXStyle.unit_quad_mesh()
	core.material_override = core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.scale = Vector3.ONE * (radius * 1.05 if heavy else radius * 0.78)
	fx.add_child(core)
	fx.core_crystal = core

	_spawn_light(parent, center, accent, 8.0 if heavy else 5.5, radius * 2.4, 0.24)
	return fx


## Angular shock chevron ring for Shotgun H4 Recoil Leap / H3 Double Barrel blast.
static func spawn_recoil_shockwave(parent: Node, origin: Vector3, direction: Vector3, accent: Color = GOLD_AMBER) -> Node3D:
	if parent == null or _active_count >= MAX_ACTIVE_EFFECTS:
		return null
	_ensure_shared()
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	var fx := _ShockChevronFx.new()
	fx.lifetime = 0.24
	parent.add_child(fx)
	fx.global_transform = Transform3D(_safe_basis(dir), origin - dir * 0.75)
	var mat := _emissive_material(accent, true, 3.0)
	for i in 8:
		var ang := float(i) * TAU / 8.0
		var seg := MeshInstance3D.new()
		seg.mesh = _octahedron_mesh
		seg.material_override = mat if i % 2 == 0 else _obsidian_mat
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		seg.position = Vector3(cos(ang) * 0.16, sin(ang) * 0.16, 0.0)
		seg.rotation = Vector3(0.0, 0.0, ang)
		seg.scale = Vector3(0.035, 0.12, 0.035)
		fx.add_child(seg)
	return fx


## Protruding faceted crystal needle lodged in an enemy during Shotgun H6 0.6s fuse.
static func spawn_embedded_shard(target: Node3D, world_point: Vector3, direction: Vector3, is_slug := false) -> Node3D:
	if not is_instance_valid(target):
		return null
	_ensure_shared()
	var node := MeshInstance3D.new()
	node.mesh = _octahedron_mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = CRIMSON_SLUG if is_slug else VIOLET_SHARD
	mat.metallic = 0.4
	mat.roughness = 0.16
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 2.4
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	target.add_child(node)
	node.global_position = world_point
	node.global_basis = _safe_basis(direction)
	var s := 0.24 if is_slug else 0.12
	node.scale = Vector3(s * 0.65, s * 0.65, s * 2.2)
	return node


## Builds the spinning crystal-cluster mesh root for Rifle H5 micro crystal grenade.
static func build_grenade_cluster_mesh() -> Node3D:
	_ensure_shared()
	var root := Node3D.new()
	var core := MeshInstance3D.new()
	core.mesh = _octahedron_mesh
	core.material_override = _emissive_material(RAIL_CYAN, false, 3.4)
	core.scale = Vector3(0.16, 0.24, 0.16)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)

	var gold_mat := _emissive_material(GOLD_AMBER, false, 2.8)
	var offsets: Array[Vector3] = [
		Vector3(0.11, 0.05, 0.0),
		Vector3(-0.11, -0.05, 0.0),
		Vector3(0.0, 0.06, 0.11),
		Vector3(0.0, -0.06, -0.11),
	]
	for i in offsets.size():
		var spike := MeshInstance3D.new()
		spike.mesh = _octahedron_mesh
		spike.material_override = _obsidian_mat if i % 2 == 0 else gold_mat
		spike.position = offsets[i]
		spike.rotation = Vector3(0.6 * float(i), 1.1 * float(i), 0.5)
		spike.scale = Vector3(0.09, 0.19, 0.09)
		spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(spike)
	return root


class _TransientLight extends OmniLight3D:
	var _left := 0.15
	var _total := 0.15
	var _peak := 4.0

	func _init(color: Color, energy: float, range_m: float, duration: float) -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE
		light_color = color
		light_energy = energy
		omni_range = range_m
		shadow_enabled = false
		_left = maxf(duration, 0.02)
		_total = _left
		_peak = energy

	func _process(delta: float) -> void:
		if get_tree().paused:
			return
		_left = maxf(_left - delta, 0.0)
		if _left <= 0.0:
			queue_free()
			return
		light_energy = _peak * (_left / _total)


class _CrystalBoltFx extends Node3D:
	var lifetime := 0.22
	var base_scale := Vector3.ONE
	var core_mesh: MeshInstance3D
	var shell_mesh: MeshInstance3D
	var _age := 0.0

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE
		BallisticHammerVfx._active_count += 1

	func _exit_tree() -> void:
		BallisticHammerVfx._active_count = maxi(BallisticHammerVfx._active_count - 1, 0)

	func _process(delta: float) -> void:
		if get_tree().paused:
			return
		_age += delta
		var t := clampf(_age / maxf(lifetime, 0.01), 0.0, 1.0)
		if t >= 1.0:
			queue_free()
			return
		var w := maxf(1.0 - t, 0.08)
		if is_instance_valid(core_mesh):
			core_mesh.scale = Vector3(base_scale.x * w, base_scale.y * w, base_scale.z)
		if is_instance_valid(shell_mesh):
			shell_mesh.scale = Vector3(base_scale.x * 0.55 * w, base_scale.y * 0.55 * w, base_scale.z)


class _RailSpikeFx extends Node3D:
	var lifetime := 0.42
	var core_mesh: MeshInstance3D
	var outer_mesh: MeshInstance3D
	var core_base_scale := Vector3.ONE
	var outer_base_scale := Vector3.ONE
	var chevron_rings: Array[Node3D] = []
	var _age := 0.0

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE
		BallisticHammerVfx._active_count += 1

	func _exit_tree() -> void:
		BallisticHammerVfx._active_count = maxi(BallisticHammerVfx._active_count - 1, 0)

	func _process(delta: float) -> void:
		if get_tree().paused:
			return
		_age += delta
		var t := clampf(_age / maxf(lifetime, 0.01), 0.0, 1.0)
		if t >= 1.0:
			queue_free()
			return
		var fade := 1.0 - t * t
		if is_instance_valid(core_mesh):
			core_mesh.scale = Vector3(core_base_scale.x * fade, core_base_scale.y * fade, core_base_scale.z)
		if is_instance_valid(outer_mesh):
			outer_mesh.scale = Vector3(outer_base_scale.x * (1.0 + t * 0.6) * fade, outer_base_scale.y * fade, outer_base_scale.z)
		for i in chevron_rings.size():
			var ring := chevron_rings[i]
			if is_instance_valid(ring):
				var expand := 1.0 + t * 2.8
				ring.scale = Vector3(expand, expand, maxf(1.0 - t * 0.7, 0.1))
				ring.rotation.z += delta * (3.5 if i % 2 == 0 else -3.5)


class _DeflectArcFx extends Node3D:
	var lifetime := 0.35
	var blades: Array[MeshInstance3D] = []
	var _age := 0.0

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE
		BallisticHammerVfx._active_count += 1

	func _exit_tree() -> void:
		BallisticHammerVfx._active_count = maxi(BallisticHammerVfx._active_count - 1, 0)

	func _process(delta: float) -> void:
		if get_tree().paused:
			return
		_age += delta
		var t := clampf(_age / maxf(lifetime, 0.01), 0.0, 1.0)
		if t >= 1.0:
			queue_free()
			return
		var s := 1.0 + t * 0.25
		scale = Vector3(s, maxf(1.0 - t * 0.55, 0.15), s)


class _CrystalDetonationFx extends Node3D:
	var lifetime := 0.48
	var max_radius := 3.5
	var shards: Array[MeshInstance3D] = []
	var shard_dirs: Array[Vector3] = []
	var shard_speeds: Array[float] = []
	var shard_spins: Array[Vector3] = []
	var ring_root: Node3D
	var core_crystal: MeshInstance3D
	var ring_mat: ShaderMaterial
	var core_mat: ShaderMaterial
	var _age := 0.0

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE
		BallisticHammerVfx._active_count += 1

	func _exit_tree() -> void:
		BallisticHammerVfx._active_count = maxi(BallisticHammerVfx._active_count - 1, 0)

	func _process(delta: float) -> void:
		if get_tree().paused:
			return
		_age += delta
		var t := clampf(_age / maxf(lifetime, 0.01), 0.0, 1.0)
		if t >= 1.0:
			queue_free()
			return
		if ring_mat != null:
			ring_mat.set_shader_parameter("progress", clampf(0.14 + t * 0.86, 0.0, 1.0))
		if is_instance_valid(ring_root):
			var r_scale := lerpf(0.65, 1.35, 1.0 - pow(1.0 - t, 2.5))
			ring_root.scale = Vector3(r_scale, 1.0, r_scale)
		if core_mat != null:
			core_mat.set_shader_parameter("progress", clampf(t * 2.2, 0.0, 1.0))
		if is_instance_valid(core_crystal):
			core_crystal.visible = t < 0.55
		for i in shards.size():
			var shard := shards[i]
			if not is_instance_valid(shard):
				continue
			shard.position += shard_dirs[i] * shard_speeds[i] * delta * (1.0 - t * 0.65)
			shard.position.y -= 4.2 * delta * t
			shard.rotation += shard_spins[i] * delta
			var shrink := maxf(1.0 - t * 0.85, 0.06)
			shard.scale *= pow(shrink, delta * 3.0)


class _ShockChevronFx extends Node3D:
	var lifetime := 0.28
	var _age := 0.0

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE
		BallisticHammerVfx._active_count += 1

	func _exit_tree() -> void:
		BallisticHammerVfx._active_count = maxi(BallisticHammerVfx._active_count - 1, 0)

	func _process(delta: float) -> void:
		if get_tree().paused:
			return
		_age += delta
		var t := clampf(_age / maxf(lifetime, 0.01), 0.0, 1.0)
		if t >= 1.0:
			queue_free()
			return
		var expand := 1.0 + t * 2.2
		scale = Vector3(expand, expand, maxf(1.0 - t, 0.1))
		rotation.z += delta * 4.5
