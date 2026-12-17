class_name EnemyVfxStyle
extends RefCounted
## Central visual preset & procedural mesh/shader factory for Enemy & Boss VFX.
## Provides two switchable presets without touching gameplay, AI, collision, or RNG:
##   - E-A (TACTICAL_OBSIDIAN, default): restrained dark PBR + razor-clear HDR threat cores
##     for 0.1s readability in high-density FPS barrages.
##   - E-B (CINEMATIC_SURGE): lush volumetric mist/ash wakes, taller lava ridges, denser
##     persistent crystal debris, and dramatic boss presence.

enum Preset {
	TACTICAL_OBSIDIAN = 0,
	CINEMATIC_SURGE = 1,
}

const SHADER_PROJECTILE := preload("res://assets/shaders/vfx_enemy_projectile.gdshader")
const SHADER_TRAIL := preload("res://assets/shaders/vfx_enemy_trail.gdshader")
const SHADER_SHOCKWAVE := preload("res://assets/shaders/vfx_enemy_shockwave.gdshader")
const SHADER_SHATTER := preload("res://assets/shaders/vfx_enemy_shatter.gdshader")
const SHADER_STATUS := preload("res://assets/shaders/vfx_enemy_status.gdshader")
const SHADER_BASTION_HALO := preload("res://assets/shaders/vfx_enemy_bastion_halo.gdshader")

static var active_preset: Preset = _initial_preset()
static var _mesh_cache: Dictionary = {}

const MAX_DEATH_FLASH_LIGHTS := 4
const DEATH_FLASH_ENERGY := 5.8
const DEATH_FLASH_RANGE := 5.4
const DEATH_FLASH_DURATION := 0.12
static var _active_death_lights := 0


static func active_death_light_count() -> int:
	return _active_death_lights


## Self-contained shadowless death shatter burst OmniLight3D.
## Strictly owned as a child of the shatter node, concurrency-capped,
## decays exponentially, and always releases its slot in _exit_tree().
class EnemyDeathFlashLight extends OmniLight3D:
	var _age := 0.0
	var _duration := 0.12
	var _base_energy := 5.8
	var _has_slot := false

	func _release_slot() -> void:
		if _has_slot:
			_has_slot = false
			EnemyVfxStyle._active_death_lights = maxi(EnemyVfxStyle._active_death_lights - 1, 0)
		light_energy = 0.0
		visible = false

	func _exit_tree() -> void:
		_release_slot()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			_release_slot()

	func _process(delta: float) -> void:
		_age += delta
		if _age >= _duration:
			_release_slot()
			queue_free()
			return
		var decay := exp(-_age / maxf(_duration * 0.32, 0.015))
		light_energy = _base_energy * decay


static func attach_death_flash_light(
		owner_node: Node3D,
		color: Color,
		local_offset := Vector3(0.0, 1.0, 0.0),
		energy := DEATH_FLASH_ENERGY,
		light_range := DEATH_FLASH_RANGE,
		duration := DEATH_FLASH_DURATION) -> OmniLight3D:
	if not is_instance_valid(owner_node) or not owner_node.is_inside_tree():
		return null
	if _active_death_lights >= MAX_DEATH_FLASH_LIGHTS:
		return null
	_active_death_lights += 1
	var l := EnemyDeathFlashLight.new()
	l.name = "EnemyDeathFlashLight"
	l._has_slot = true
	l._duration = maxf(duration, 0.04)
	l._base_energy = energy * (1.20 if active_preset == Preset.CINEMATIC_SURGE else 1.0)
	l.shadow_enabled = false
	l.light_color = color
	l.light_energy = l._base_energy
	l.omni_range = light_range
	l.omni_attenuation = 1.4
	l.position = local_offset
	owner_node.add_child(l)
	return l


static func _initial_preset() -> Preset:
	var env_val := OS.get_environment("MIND_FREAK_ENEMY_VFX").strip_edges().to_lower()
	if env_val == "":
		env_val = OS.get_environment("ENEMY_VFX_STYLE").strip_edges().to_lower()
	if env_val in ["eb", "e-b", "cinematic", "surge", "1"]:
		return Preset.CINEMATIC_SURGE
	return Preset.TACTICAL_OBSIDIAN


static func set_preset(preset: Preset) -> void:
	active_preset = preset


static func set_preset_by_name(tag: String) -> void:
	var lower := tag.strip_edges().to_lower()
	if lower in ["eb", "e-b", "cinematic", "surge", "1"]:
		active_preset = Preset.CINEMATIC_SURGE
	elif lower in ["ea", "e-a", "tactical", "obsidian", "0"]:
		active_preset = Preset.TACTICAL_OBSIDIAN


static func preset_surge() -> float:
	return 1.0 if active_preset == Preset.CINEMATIC_SURGE else 0.0


static func trail_scale() -> float:
	return 1.55 if active_preset == Preset.CINEMATIC_SURGE else 1.0


static func debris_scale() -> float:
	return 1.50 if active_preset == Preset.CINEMATIC_SURGE else 1.0


## Hides the unshaded plastic capsule and blurry radial billboard created by
## Projectile._ready() without editing weapons/projectile.gd. Retunes OmniLight3D.
static func strip_plastic_projectile_visuals(proj: Node3D, light_color: Color, light_energy := 1.15, light_range := 2.2) -> void:
	for child in proj.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).visible = false
		elif child is Sprite3D:
			(child as Sprite3D).visible = false
		elif child is OmniLight3D:
			var light := child as OmniLight3D
			light.light_color = light_color
			light.light_energy = light_energy * (1.35 if active_preset == Preset.CINEMATIC_SURGE else 1.0)
			light.omni_range = light_range * (1.28 if active_preset == Preset.CINEMATIC_SURGE else 1.0)


static func make_projectile_material(realm_mode: int, core_tint: Color, rim_tint: Color, time_offset := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_PROJECTILE
	mat.set_shader_parameter("realm_mode", realm_mode)
	mat.set_shader_parameter("preset_surge", preset_surge())
	mat.set_shader_parameter("core_tint", core_tint)
	mat.set_shader_parameter("rim_tint", rim_tint)
	mat.set_shader_parameter("time_offset", time_offset)
	return mat


static func make_trail_material(trail_mode: int, primary_color: Color, core_color: Color, time_offset := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_TRAIL
	mat.set_shader_parameter("trail_mode", trail_mode)
	mat.set_shader_parameter("preset_surge", preset_surge())
	mat.set_shader_parameter("primary_color", primary_color)
	mat.set_shader_parameter("core_color", core_color)
	mat.set_shader_parameter("time_offset", time_offset)
	return mat


static func make_shockwave_material(wave_mode: int, primary_color: Color, core_color: Color, dark_color: Color, time_offset := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_SHOCKWAVE
	mat.set_shader_parameter("wave_mode", wave_mode)
	mat.set_shader_parameter("preset_surge", preset_surge())
	mat.set_shader_parameter("primary_color", primary_color)
	mat.set_shader_parameter("core_color", core_color)
	mat.set_shader_parameter("dark_color", dark_color)
	mat.set_shader_parameter("time_offset", time_offset)
	return mat


static func make_shatter_material(realm_mode: int, base_color: Color, core_color: Color, rim_color: Color, time_offset := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_SHATTER
	mat.set_shader_parameter("realm_mode", realm_mode)
	mat.set_shader_parameter("preset_surge", preset_surge())
	mat.set_shader_parameter("fracture_age", 0.0)
	mat.set_shader_parameter("base_color", base_color)
	mat.set_shader_parameter("core_color", core_color)
	mat.set_shader_parameter("rim_color", rim_color)
	mat.set_shader_parameter("time_offset", time_offset)
	return mat


static func make_status_material(status_mode: int, primary_color: Color, rim_color: Color, intensity := 1.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_STATUS
	mat.set_shader_parameter("status_mode", status_mode)
	mat.set_shader_parameter("preset_surge", preset_surge())
	mat.set_shader_parameter("primary_color", primary_color)
	mat.set_shader_parameter("rim_color", rim_color)
	mat.set_shader_parameter("intensity", intensity)
	return mat


static func make_bastion_halo_material(
		accent_color := Color(0.95, 0.72, 0.22, 1.0),
		rim_highlight := Color(1.0, 0.94, 0.68, 1.0),
		realm_id := 0,
		hdr_peak := 5.4) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_BASTION_HALO
	mat.set_shader_parameter("active_amount", 0.92)
	mat.set_shader_parameter("charged_amount", 0.72)
	mat.set_shader_parameter("raised_amount", 0.85)
	mat.set_shader_parameter("impact_amount", 0.0)
	mat.set_shader_parameter("age", 0.0)
	mat.set_shader_parameter("realm_id", realm_id)
	mat.set_shader_parameter("obsidian_color", Color(0.038, 0.028, 0.022, 1.0))
	mat.set_shader_parameter("accent_color", accent_color)
	mat.set_shader_parameter("rim_highlight", rim_highlight)
	mat.set_shader_parameter("hdr_peak", hdr_peak)
	mat.set_shader_parameter("soft_distance", 0.16)
	mat.set_shader_parameter("intersection_width", 0.14)
	return mat


## Organic teardrop mesh pointing along -Z (flight direction) with smooth normals & UVs.
static func teardrop_mesh(radius := 0.14, length := 0.48) -> ArrayMesh:
	var key := "teardrop_%.3f_%.3f" % [radius, length]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 14
	var segs := 18
	for r in rings:
		var t0 := float(r) / float(rings)
		var t1 := float(r + 1) / float(rings)
		var z0 := lerpf(-length * 0.42, length * 0.58, t0)
		var z1 := lerpf(-length * 0.42, length * 0.58, t1)
		var rad0 := radius * sin(pow(t0, 0.62) * PI) * (1.0 - t0 * 0.22)
		var rad1 := radius * sin(pow(t1, 0.62) * PI) * (1.0 - t1 * 0.22)
		for s in segs:
			var a0 := float(s) / float(segs) * TAU
			var a1 := float(s + 1) / float(segs) * TAU
			var p00 := Vector3(cos(a0) * rad0, sin(a0) * rad0, z0)
			var p10 := Vector3(cos(a1) * rad0, sin(a1) * rad0, z0)
			var p01 := Vector3(cos(a0) * rad1, sin(a0) * rad1, z1)
			var p11 := Vector3(cos(a1) * rad1, sin(a1) * rad1, z1)
			var u0 := float(s) / float(segs)
			var u1 := float(s + 1) / float(segs)
			st.set_uv(Vector2(u0, t0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, t0)); st.add_vertex(p10)
			st.set_uv(Vector2(u1, t1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, t0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, t1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, t1)); st.add_vertex(p01)
	st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


## Faceted obsidian-volcanic crystal lance pointing along -Z.
static func crystal_bolt_mesh(radius := 0.10, front_len := 0.34, back_len := 0.42, sides := 6) -> ArrayMesh:
	var key := "bolt_%.3f_%.3f_%.3f_%d" % [radius, front_len, back_len, sides]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nose := Vector3(0.0, 0.0, -front_len)
	var tail := Vector3(0.0, 0.0, back_len)
	var ring: Array[Vector3] = []
	for i in sides:
		var a := float(i) / float(sides) * TAU
		var asym := 1.0 + 0.16 * sin(float(i) * 2.0)
		ring.append(Vector3(cos(a) * radius * asym, sin(a) * radius * (2.0 - asym), -front_len * 0.12))
	for i in sides:
		var p0 := ring[i]
		var p1 := ring[(i + 1) % sides]
		var u0 := float(i) / float(sides)
		var u1 := float(i + 1) / float(sides)
		# Front facet
		st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(nose)
		st.set_uv(Vector2(u1, 0.45)); st.add_vertex(p1)
		st.set_uv(Vector2(u0, 0.45)); st.add_vertex(p0)
		# Back facet
		st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(tail)
		st.set_uv(Vector2(u0, 0.45)); st.add_vertex(p0)
		st.set_uv(Vector2(u1, 0.45)); st.add_vertex(p1)
	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


## 3-plane star-cross-section ribbon mesh (0/60/120 deg) extending along +Z
## (behind a projectile flying toward -Z). Eliminates grazing-angle cardboard cross seams.
static func crossed_trail_mesh(width := 0.24, length := 1.15) -> ArrayMesh:
	var key := "trail3_%.3f_%.3f" % [width, length]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var segs := 6
	for plane_idx in 3:
		var angle := float(plane_idx) * PI / 3.0
		var side := Vector3(cos(angle) * hw, sin(angle) * hw, 0.0)
		for s in segs:
			var u0 := float(s) / float(segs)
			var u1 := float(s + 1) / float(segs)
			var z0 := u0 * length
			var z1 := u1 * length
			var w0 := lerpf(1.0, 0.28, u0)
			var w1 := lerpf(1.0, 0.28, u1)
			var a := Vector3(0.0, 0.0, z0) - side * w0
			var b := Vector3(0.0, 0.0, z0) + side * w0
			var c := Vector3(0.0, 0.0, z1) + side * w1
			var d := Vector3(0.0, 0.0, z1) - side * w1
			st.set_uv(Vector2(u0, 0.0)); st.add_vertex(a)
			st.set_uv(Vector2(u0, 1.0)); st.add_vertex(b)
			st.set_uv(Vector2(u1, 1.0)); st.add_vertex(c)
			st.set_uv(Vector2(u0, 0.0)); st.add_vertex(a)
			st.set_uv(Vector2(u1, 1.0)); st.add_vertex(c)
			st.set_uv(Vector2(u1, 0.0)); st.add_vertex(d)
	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


## Sculpted 3D crescent blade wave mesh (curved volumetric arc, not flat cardboard).
static func crescent_blade_mesh(inner_r := 0.26, outer_r := 0.68, half_angle := 0.96, segs := 18) -> ArrayMesh:
	var key := "crescent_%.3f_%.3f_%.3f_%d" % [inner_r, outer_r, half_angle, segs]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 4
	for i in segs:
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := lerpf(-half_angle, half_angle, u0)
		var a1 := lerpf(-half_angle, half_angle, u1)
		for r in rings:
			var v0 := float(r) / float(rings)
			var v1 := float(r + 1) / float(rings)
			var r0 := lerpf(inner_r, outer_r, v0)
			var r1 := lerpf(inner_r, outer_r, v1)
			# Swept forward along -Z at the leading blade edge (v -> 1)
			var z0 := lerpf(0.26, -0.22, v0) + (1.0 - cos(a0)) * 0.14
			var z1 := lerpf(0.26, -0.22, v1) + (1.0 - cos(a0)) * 0.14
			var z0b := lerpf(0.26, -0.22, v0) + (1.0 - cos(a1)) * 0.14
			var z1b := lerpf(0.26, -0.22, v1) + (1.0 - cos(a1)) * 0.14
			var p00 := Vector3(sin(a0) * r0, cos(a0) * r0 * 0.72 - 0.18, z0)
			var p01 := Vector3(sin(a0) * r1, cos(a0) * r1 * 0.72 - 0.18, z1)
			var p10 := Vector3(sin(a1) * r0, cos(a1) * r0 * 0.72 - 0.18, z0b)
			var p11 := Vector3(sin(a1) * r1, cos(a1) * r1 * 0.72 - 0.18, z1b)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


## Radial 3D shockwave band mesh (full 360 deg or directional fan).
## Vertex shader lifts UV.y [0..1] into a jagged volcanic ridge or abyssal water curtain.
static func radial_wave_band_mesh(inner_ratio := 0.72, half_angle := PI, arc_segs := 64, radial_segs := 5) -> ArrayMesh:
	var key := "waveband_%.3f_%.3f_%d_%d" % [inner_ratio, half_angle, arc_segs, radial_segs]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in arc_segs:
		var u0 := float(i) / float(arc_segs)
		var u1 := float(i + 1) / float(arc_segs)
		var a0 := lerpf(-half_angle, half_angle, u0)
		var a1 := lerpf(-half_angle, half_angle, u1)
		var dir0 := Vector3(sin(a0), 0.0, -cos(a0))
		var dir1 := Vector3(sin(a1), 0.0, -cos(a1))
		for r in radial_segs:
			var v0 := float(r) / float(radial_segs)
			var v1 := float(r + 1) / float(radial_segs)
			var rad0 := lerpf(inner_ratio, 1.0, v0)
			var rad1 := lerpf(inner_ratio, 1.0, v1)
			var p00 := dir0 * rad0
			var p01 := dir0 * rad1
			var p10 := dir1 * rad0
			var p11 := dir1 * rad1
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


## Asymmetric fractured volcanic crystal spike for SpireEruption & status growths.
static func crystal_spire_mesh(base_radius := 0.24, height := 2.2, sides := 5) -> ArrayMesh:
	var key := "spire_%.3f_%.3f_%d" % [base_radius, height, sides]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_ring: Array[Vector3] = []
	var mid_ring: Array[Vector3] = []
	var tip := Vector3(base_radius * 0.12, height, -base_radius * 0.08)
	for i in sides:
		var a := float(i) / float(sides) * TAU
		var jitter := 0.84 + 0.30 * absf(sin(float(i) * 1.9 + 0.5))
		base_ring.append(Vector3(cos(a) * base_radius * jitter, 0.0, sin(a) * base_radius * jitter))
		mid_ring.append(Vector3(cos(a + 0.14) * base_radius * jitter * 0.62, height * 0.56, sin(a + 0.14) * base_radius * jitter * 0.62))
	for i in sides:
		var n := (i + 1) % sides
		var u0 := float(i) / float(sides)
		var u1 := float(i + 1) / float(sides)
		# Lower facet
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(base_ring[i])
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(base_ring[n])
		st.set_uv(Vector2(u1, 0.56)); st.add_vertex(mid_ring[n])
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(base_ring[i])
		st.set_uv(Vector2(u1, 0.56)); st.add_vertex(mid_ring[n])
		st.set_uv(Vector2(u0, 0.56)); st.add_vertex(mid_ring[i])
		# Upper facet to jagged tip
		st.set_uv(Vector2(u0, 0.56)); st.add_vertex(mid_ring[i])
		st.set_uv(Vector2(u1, 0.56)); st.add_vertex(mid_ring[n])
		st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(tip)
	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


## Faceted hexagonal obsidian crown halo ring (replaces plastic TorusMesh on EliteHalo).
static func carved_halo_mesh(inner_r := 0.34, outer_r := 0.48, thickness := 0.085, segs := 16) -> ArrayMesh:
	var key := "halo_%.3f_%.3f_%.3f_%d" % [inner_r, outer_r, thickness, segs]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mid_r := (inner_r + outer_r) * 0.5
	var ht := thickness * 0.5
	for i in segs:
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		var spike0 := 1.0 + (0.28 if i % 2 == 0 else -0.05)
		var spike1 := 1.0 + (0.28 if (i + 1) % 2 == 0 else -0.05)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var in0 := d0 * inner_r
		var in1 := d1 * inner_r
		var out0 := d0 * (outer_r * spike0)
		var out1 := d1 * (outer_r * spike1)
		var top0 := d0 * mid_r + Vector3(0.0, ht * spike0, 0.0)
		var top1 := d1 * mid_r + Vector3(0.0, ht * spike1, 0.0)
		var bot0 := d0 * mid_r - Vector3(0.0, ht * 0.7, 0.0)
		var bot1 := d1 * mid_r - Vector3(0.0, ht * 0.7, 0.0)
		for quad in [[in0, top0, top1, in1], [top0, out0, out1, top1], [out0, bot0, bot1, out1], [bot0, in0, in1, bot1]]:
			st.add_vertex(quad[0]); st.add_vertex(quad[1]); st.add_vertex(quad[2])
			st.add_vertex(quad[0]); st.add_vertex(quad[2]); st.add_vertex(quad[3])
	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


## Quick one-shot ground caustic splash / mist / ember burst that frees itself.
## Uses deterministic shader noise only (never calls global randf()).
static func spawn_ground_ripple(parent: Node, point: Vector3, radius: float, wave_mode: int,
		primary_color: Color, core_color: Color, dark_color: Color, duration := 0.55) -> void:
	if not is_instance_valid(parent):
		return
	var fx := GroundRippleFx.new()
	fx.radius = radius * (1.28 if active_preset == Preset.CINEMATIC_SURGE else 1.0)
	fx.duration = duration * (1.3 if active_preset == Preset.CINEMATIC_SURGE else 1.0)
	fx.wave_mode = wave_mode
	fx.primary_color = primary_color
	fx.core_color = core_color
	fx.dark_color = dark_color
	parent.add_child(fx)
	fx.global_position = point + Vector3(0.0, 0.04, 0.0)


class GroundRippleFx extends MeshInstance3D:
	var radius := 1.4
	var duration := 0.55
	var wave_mode := 4
	var primary_color := Color(0.96, 0.68, 0.18)
	var core_color := Color(1.0, 0.92, 0.68)
	var dark_color := Color(0.05, 0.03, 0.01)
	var _elapsed := 0.0
	var _mat: ShaderMaterial

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE

	func _ready() -> void:
		var plane := PlaneMesh.new()
		plane.size = Vector2(radius * 2.0, radius * 2.0)
		mesh = plane
		_mat = EnemyVfxStyle.make_shockwave_material(wave_mode, primary_color, core_color, dark_color, 0.35)
		_mat.set_shader_parameter("progress", 0.0)
		material_override = _mat
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	func _process(delta: float) -> void:
		_elapsed += delta
		var p := clampf(_elapsed / maxf(duration, 0.01), 0.0, 1.0)
		_mat.set_shader_parameter("progress", p)
		if _elapsed >= duration:
			queue_free()
