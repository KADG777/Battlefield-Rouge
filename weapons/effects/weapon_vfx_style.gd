class_name WeaponVFXStyle
extends RefCounted
## Central shader library, procedural mesh cache, and dual style preset registry
## for the Mind Freak next-gen gunplay VFX pipeline.
##
## Two selectable bold presets (G-A active by default):
##   - G-A (OBSIDIAN_PRISM): Restrained high-contrast incandescent core + deep
##     obsidian/cool-cyan/burnished-gold refraction rims, crisp shards, clean
##     FPS crosshair readability aligned with Ultra-1 monumental aesthetics.
##   - G-B (DEADZONE_ARC): Kinetic Deadzone Rogue x DOOM energy overdrive —
##     hotter HDR tails, dense crackling electric arc filaments, bolder
##     multi-petal muzzle stars, and explosive crit spark showers.

enum Preset {
	OBSIDIAN_PRISM = 0, ## G-A (Recommended default)
	DEADZONE_ARC = 1,   ## G-B (High-energy kinetic arc)
}

const SH_BALLISTIC := preload("res://assets/shaders/vfx_weapon_ballistic.gdshader")
const SH_MUZZLE := preload("res://assets/shaders/vfx_weapon_muzzle.gdshader")
const SH_BEAM := preload("res://assets/shaders/vfx_weapon_beam.gdshader")
const SH_BEAM_SHEATH := preload("res://assets/shaders/vfx_weapon_beam_sheath.gdshader")
const SH_HEAT := preload("res://assets/shaders/vfx_weapon_heat_shimmer.gdshader")
const SH_IMPACT := preload("res://assets/shaders/vfx_weapon_impact_burst.gdshader")
const SH_CRYSTAL := preload("res://assets/shaders/vfx_weapon_crystal_shard.gdshader")
const SH_SLASH := preload("res://assets/shaders/vfx_weapon_slash.gdshader")
const SH_SCORCH := preload("res://assets/shaders/vfx_weapon_scorch.gdshader")
const SH_SOOT_SMOKE := preload("res://assets/shaders/vfx_soot_smoke.gdshader")
const MAX_SOOT_SMOKE_ALPHA := 0.48

static var active_preset: Preset = _initial_preset()
static var _preset_version: int = 1


static func _initial_preset() -> Preset:
	var key := OS.get_environment("GUNPLAY_VFX_STYLE").strip_edges().to_lower()
	if key == "":
		key = OS.get_environment("MIND_FREAK_GUNPLAY_VFX").strip_edges().to_lower()
	if key in ["gb", "g-b", "deadzone", "deadzone_arc", "arc", "b", "1"]:
		return Preset.DEADZONE_ARC
	return Preset.OBSIDIAN_PRISM

static var _mesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}


static func set_preset(p: Preset) -> void:
	if active_preset == p:
		return
	active_preset = p
	_preset_version += 1
	_mat_cache.clear()


static func set_preset_by_name(name: String) -> void:
	var key := name.strip_edges().to_lower()
	match key:
		"gb", "g-b", "deadzone", "deadzone_arc", "arc", "b":
			set_preset(Preset.DEADZONE_ARC)
		_:
			set_preset(Preset.OBSIDIAN_PRISM)


static func preset_version() -> int:
	return _preset_version


static func is_deadzone_arc() -> bool:
	return active_preset == Preset.DEADZONE_ARC


static func preset_code() -> String:
	return "G-B" if active_preset == Preset.DEADZONE_ARC else "G-A"


static func params() -> Dictionary:
	if active_preset == Preset.DEADZONE_ARC:
		return {
			"code": "G-B",
			"hdr_scale": 1.24,
			"arc_scale": 2.15,
			"muzzle_scale": 1.24,
			"tracer_width_scale": 1.28,
			"tracer_hdr": 10.6,
			"projectile_hdr": 10.8,
			"beam_hdr": 13.5,
			"impact_hdr": 10.2,
			"crit_hdr_mul": 1.48,
			"slash_hdr": 11.5,
			"spark_count_mul": 1.5,
			"dispersion": 0.068,
			"obsidian_rim_energy": 3.4,
			"obsidian_vein_energy": 5.2,
			"beam_cold_outer": Color(0.14, 0.28, 1.0),
			"beam_cold_mid": Color(0.24, 0.94, 1.0),
			"beam_hot_outer": Color(0.98, 0.12, 0.02),
			"beam_hot_mid": Color(1.0, 0.78, 0.14),
			"slash_outer": Color(0.42, 0.28, 1.0),
			"slash_mid": Color(0.22, 0.95, 1.0),
			"slash_disp": Color(1.0, 0.42, 0.12),
		}
	return {
		"code": "G-A",
		"hdr_scale": 0.96,
		"arc_scale": 0.52,
		"muzzle_scale": 0.94,
		"tracer_width_scale": 0.96,
		"tracer_hdr": 7.8,
		"projectile_hdr": 8.0,
		"beam_hdr": 13.2,
		"impact_hdr": 9.6,
		"crit_hdr_mul": 1.32,
		"slash_hdr": 8.6,
		"spark_count_mul": 1.0,
		"dispersion": 0.036,
		"obsidian_rim_energy": 2.1,
		"obsidian_vein_energy": 3.4,
		"beam_cold_outer": Color(0.06, 0.28, 1.0),
		"beam_cold_mid": Color(0.32, 0.96, 1.0),
		"beam_hot_outer": Color(0.95, 0.12, 0.01),
		"beam_hot_mid": Color(1.0, 0.95, 0.20),
		"slash_outer": Color(0.20, 0.48, 0.90),
		"slash_mid": Color(0.48, 0.88, 1.0),
		"slash_disp": Color(0.86, 0.68, 0.34),
	}


## Derives an AgX-calibrated 3-stop thermal palette (outer rim, energetic mid, incandescent core)
## from any gameplay/realm tint color so no shader ever renders flat SDR plastic.
static func thermal_ramp_from_tint(tint: Color) -> Dictionary:
	var h := tint.h
	var s := maxf(tint.s, 0.50)
	var char_col := Color.from_hsv(fposmod(h - 0.095, 1.0), minf(s * 1.18, 1.0), 0.18)
	var outer := Color.from_hsv(fposmod(h - 0.068, 1.0), minf(s * 1.15, 1.0), 0.92)
	var mid := Color.from_hsv(fposmod(h + 0.015, 1.0), minf(s * 0.90, 1.0), 1.0)
	var core := mid.lerp(Color(1.0, 0.985, 0.95), 0.80)
	return {
		"char": char_col,
		"outer": outer,
		"mid": mid,
		"core": core,
	}


## Weapon-specific muzzle flash signatures (distinct shapes & color temperatures for all 5 guns).
static func muzzle_profile(weapon_id: String) -> Dictionary:
	var p := params()
	var s := float(p["muzzle_scale"])
	var arc := float(p["arc_scale"])
	match weapon_id:
		"obsidian_pistol":
			return {
				"char": Color(0.06, 0.015, 0.16),
				"outer": Color(0.44, 0.16, 1.0),
				"mid": Color(0.68, 0.84, 1.0) if not is_deadzone_arc() else Color(0.92, 0.46, 1.0),
				"core": Color(1.0, 0.98, 0.94),
				"petals": 4.0,
				"sharpness": 4.6,
				"star_size": 0.145 * s,
				"cone_len": 0.28 * s,
				"cone_rad": 0.055 * s,
				"side_jets": 0,
				"hdr": 9.4 * float(p["hdr_scale"]),
				"arc": 0.72 * arc,
				"smoke_alpha": 0.36,
				"smoke_time": 0.22,
				"sparks": int(round(6 * float(p["spark_count_mul"]))),
				"light_color": Color(0.62, 0.70, 1.0),
				"light_energy": 8.4,
				"light_range": 4.8,
			}
		"rifle":
			return {
				"char": Color(0.015, 0.05, 0.18),
				"outer": Color(0.10, 0.40, 1.0),
				"mid": Color(0.54, 0.95, 1.0),
				"core": Color(1.0, 0.99, 0.96),
				"petals": 4.0,
				"sharpness": 4.8,
				"star_size": 0.17 * s,
				"cone_len": 0.40 * s,
				"cone_rad": 0.068 * s,
				"side_jets": 2,
				"hdr": 10.2 * float(p["hdr_scale"]),
				"arc": 1.18 * arc,
				"smoke_alpha": 0.32,
				"smoke_time": 0.22,
				"sparks": int(round(8 * float(p["spark_count_mul"]))),
				"light_color": Color(0.56, 0.88, 1.0),
				"light_energy": 8.8,
				"light_range": 5.0,
			}
		"shotgun":
			return {
				"char": Color(0.32, 0.012, 0.004),
				"outer": Color(0.95, 0.12, 0.01),
				"mid": Color(1.0, 0.96, 0.20),
				"core": Color(1.0, 0.99, 0.78),
				"petals": 6.0,
				"sharpness": 3.2,
				"star_size": 0.25 * s,
				"cone_len": 0.50 * s,
				"cone_rad": 0.104 * s,
				"side_jets": 4,
				"hdr": 13.8 * float(p["hdr_scale"]),
				"arc": 0.88 * arc,
				"smoke_alpha": 0.44,
				"smoke_time": 0.26,
				"sparks": int(round(10 * float(p["spark_count_mul"]))),
				"light_color": Color(1.0, 0.84, 0.58),
				"light_energy": 10.5,
				"light_range": 5.5,
			}
		"gatling":
			return {
				"char": Color(0.18, 0.015, 0.010),
				"outer": Color(0.14, 0.46, 1.0) if is_deadzone_arc() else Color(0.98, 0.18, 0.025),
				"mid": Color(1.0, 0.80, 0.20),
				"core": Color(1.0, 0.98, 0.90),
				"petals": 5.0,
				"sharpness": 4.0,
				"star_size": 0.19 * s,
				"cone_len": 0.42 * s,
				"cone_rad": 0.076 * s,
				"side_jets": 2,
				"hdr": 10.4 * float(p["hdr_scale"]),
				"arc": 1.25 * arc,
				"smoke_alpha": 0.34,
				"smoke_time": 0.20,
				"sparks": int(round(9 * float(p["spark_count_mul"]))),
				"light_color": Color(1.0, 0.72, 0.30),
				"light_energy": 8.6,
				"light_range": 5.0,
			}
		"laser":
			return {
				"char": Color(0.015, 0.045, 0.16),
				"outer": Color(0.08, 0.36, 1.0),
				"mid": Color(0.42, 0.94, 1.0),
				"core": Color(1.0, 0.99, 0.96),
				"petals": 6.0,
				"sharpness": 4.4,
				"star_size": 0.070 * s,
				"cone_len": 0.12 * s,
				"cone_rad": 0.024 * s,
				"side_jets": 0,
				"hdr": 8.2 * float(p["hdr_scale"]),
				"arc": 1.10 * arc,
				"smoke_alpha": 0.0,
				"smoke_time": 0.0,
				"sparks": 0,
				"light_color": Color(0.36, 0.86, 1.0),
				"light_energy": 7.6,
				"light_range": 4.6,
			}
		_:
			return muzzle_profile("obsidian_pistol")


# ---------------------------------------------------------------------------
# Procedural Shared Geometry (built once, reused across all pooled/active VFX)
# ---------------------------------------------------------------------------

## Crossed 3-fin tapered volumetric streak along -Z (UV.y = 0 at head z=-0.5 -> 1 at tail z=+0.5).
## Gives full 3D volume from every camera angle with zero boxy silhouettes.
static func cross_streak_mesh() -> ArrayMesh:
	if _mesh_cache.has("cross_streak"):
		return _mesh_cache["cross_streak"] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var planes := 3
	for p in planes:
		var ang := float(p) * PI / float(planes)
		var right := Vector3(cos(ang), sin(ang), 0.0)
		var norm := Vector3(-sin(ang), cos(ang), 0.0)
		var segs := 6
		for s in segs:
			var t0 := float(s) / float(segs)
			var t1 := float(s + 1) / float(segs)
			var z0 := lerpf(-0.5, 0.5, t0)
			var z1 := lerpf(-0.5, 0.5, t1)
			# Taper sharp at tip and flare slightly then dissolve toward tail
			var w0 := 0.5 * (0.35 + 0.65 * sin(minf(t0 * 2.8, 1.0) * PI * 0.5)) * (1.0 - t0 * 0.25)
			var w1 := 0.5 * (0.35 + 0.65 * sin(minf(t1 * 2.8, 1.0) * PI * 0.5)) * (1.0 - t1 * 0.25)
			var a := -right * w0 + Vector3(0.0, 0.0, z0)
			var b := right * w0 + Vector3(0.0, 0.0, z0)
			var c := right * w1 + Vector3(0.0, 0.0, z1)
			var d := -right * w1 + Vector3(0.0, 0.0, z1)
			_quad(st, a, b, c, d, norm, Vector2(0.0, t0), Vector2(1.0, t0), Vector2(1.0, t1), Vector2(0.0, t1))
	var mesh := st.commit()
	_mesh_cache["cross_streak"] = mesh
	return mesh


## Axial flame plume mesh along -Z (UV.y = 0 at bore z=0 -> 1 at tip z=-1.0), 3 asymmetric intersecting cards.
static func muzzle_plume_mesh() -> ArrayMesh:
	if _mesh_cache.has("muzzle_plume"):
		return _mesh_cache["muzzle_plume"] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var angles := [0.12, 1.08, 2.24]
	var widths := [0.54, 0.42, 0.34]
	var lengths := [1.0, 0.84, 0.72]
	for p in 3:
		var ang: float = angles[p]
		var w: float = widths[p]
		var l: float = lengths[p]
		var right := Vector3(cos(ang), sin(ang), 0.0)
		var norm := Vector3(-sin(ang), cos(ang), 0.0)
		var a := -right * w + Vector3(0.0, 0.0, 0.0)
		var b := right * w + Vector3(0.0, 0.0, 0.0)
		var c := right * w + Vector3(0.0, 0.0, -l)
		var d := -right * w + Vector3(0.0, 0.0, -l)
		_quad(st, a, b, c, d, norm, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0))
	var mesh := st.commit()
	_mesh_cache["muzzle_plume"] = mesh
	return mesh


## Sharp faceted crystal warhead pointing along -Z (tip at z=-0.5, base at z=+0.5).
static func crystal_warhead_mesh() -> ArrayMesh:
	if _mesh_cache.has("crystal_warhead"):
		return _mesh_cache["crystal_warhead"] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 6
	var tip := Vector3(0.0, 0.0, -0.5)
	var tail := Vector3(0.0, 0.0, 0.5)
	var ring: Array[Vector3] = []
	for i in sides:
		var a := float(i) * TAU / float(sides)
		var r := 0.50 if (i % 2 == 0) else 0.36
		ring.append(Vector3(cos(a) * r, sin(a) * r, -0.08))
	for i in sides:
		var n := (i + 1) % sides
		_tri_flat(st, tip, ring[n], ring[i])
		_tri_flat(st, tail, ring[i], ring[n])
	var mesh := st.commit()
	_mesh_cache["crystal_warhead"] = mesh
	return mesh


## Asymmetric cleaved obsidian crystal shard mesh (3 sharp irregular variants for debris/shatter).
static func obsidian_shard_mesh(variant: int = 0) -> ArrayMesh:
	var key := "obsidian_shard_%d" % (variant % 3)
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v := variant % 3
	var top := Vector3(0.08 * float(v - 1), 0.55, 0.05)
	var bot := Vector3(-0.06 * float(v - 1), -0.45, -0.04)
	var ring: Array[Vector3]
	if v == 0:
		ring = [
			Vector3(0.32, 0.06, 0.10),
			Vector3(-0.04, 0.12, 0.24),
			Vector3(-0.30, -0.05, 0.04),
			Vector3(0.04, -0.10, -0.22),
		]
	elif v == 1:
		ring = [
			Vector3(0.24, 0.14, 0.14),
			Vector3(-0.18, 0.05, 0.26),
			Vector3(-0.28, -0.08, -0.10),
			Vector3(0.14, -0.04, -0.24),
		]
	else:
		ring = [
			Vector3(0.36, 0.02, 0.06),
			Vector3(0.02, 0.16, 0.20),
			Vector3(-0.26, 0.04, 0.12),
			Vector3(-0.16, -0.12, -0.18),
			Vector3(0.18, -0.08, -0.18),
		]
	var count := ring.size()
	for i in count:
		var n := (i + 1) % count
		_tri_flat(st, top, ring[n], ring[i])
		_tri_flat(st, bot, ring[i], ring[n])
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


## Open cylinder with smooth radial UVs for beams & volumetric wakes (height 1 along Y, radius 1).
static func beam_cylinder_mesh(sides: int = 16) -> CylinderMesh:
	var key := "beam_cyl_%d" % sides
	if _mesh_cache.has(key):
		return _mesh_cache[key] as CylinderMesh
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = sides
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	_mesh_cache[key] = cyl
	return cyl


## Unit quad on XY plane (for billboards, flashes, shockwave rings).
static func unit_quad_mesh() -> QuadMesh:
	if _mesh_cache.has("unit_quad"):
		return _mesh_cache["unit_quad"] as QuadMesh
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_mesh_cache["unit_quad"] = q
	return q


## Unit horizontal ground plane (XZ plane, facing +Y, for scorch patches and mine radar rings).
static func unit_plane_mesh() -> PlaneMesh:
	if _mesh_cache.has("unit_plane"):
		return _mesh_cache["unit_plane"] as PlaneMesh
	var pl := PlaneMesh.new()
	pl.size = Vector2.ONE
	_mesh_cache["unit_plane"] = pl
	return pl


## Smooth geodesic/high-seg sphere for Fresnel energy domes (no polygonal 8x4 plastic edges!).
static func energy_dome_mesh() -> SphereMesh:
	if _mesh_cache.has("energy_dome"):
		return _mesh_cache["energy_dome"] as SphereMesh
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 24
	sp.rings = 14
	_mesh_cache["energy_dome"] = sp
	return sp


# ---------------------------------------------------------------------------
# ShaderMaterial Factories (cached where immutable, or cheap param-tweaked copies)
# ---------------------------------------------------------------------------

static func make_ballistic_material(
	tint: Color,
	hdr_peak: float = -1.0,
	radial_mode: float = 0.0,
	arc_mul: float = 1.0,
	tail_dissolve: float = 0.72,
	cached_key: String = ""
) -> ShaderMaterial:
	var p := params()
	var full_key := ""
	if not cached_key.is_empty():
		full_key = "bal_%d_%s_%s" % [_preset_version, cached_key, tint.to_html(true)]
		if _mat_cache.has(full_key):
			return _mat_cache[full_key] as ShaderMaterial
	var ramp := thermal_ramp_from_tint(tint)
	var mat := ShaderMaterial.new()
	mat.shader = SH_BALLISTIC
	mat.set_shader_parameter("char_color", ramp["char"])
	mat.set_shader_parameter("outer_color", ramp["outer"])
	mat.set_shader_parameter("mid_color", ramp["mid"])
	mat.set_shader_parameter("core_color", ramp["core"])
	mat.set_shader_parameter("hdr_peak", hdr_peak if hdr_peak > 0.0 else float(p["tracer_hdr"]))
	mat.set_shader_parameter("scroll_speed", 11.5 if is_deadzone_arc() else 8.8)
	mat.set_shader_parameter("noise_scale", 5.5)
	mat.set_shader_parameter("tail_dissolve", tail_dissolve)
	mat.set_shader_parameter("arc_strength", float(p["arc_scale"]) * arc_mul)
	mat.set_shader_parameter("fresnel_power", 1.55)
	mat.set_shader_parameter("alpha_boost", 1.08 if is_deadzone_arc() else 0.96)
	mat.set_shader_parameter("radial_mode", radial_mode)
	mat.set_shader_parameter("soft_distance", 0.22)
	if not full_key.is_empty():
		_mat_cache[full_key] = mat
	return mat


static func make_crystal_shard_material(
	rim_color: Color,
	vein_color: Color,
	base_color := Color(0.032, 0.038, 0.058, 1.0),
	energy_mul := 1.0,
	cached_key: String = ""
) -> ShaderMaterial:
	var p := params()
	var full_key := ""
	if not cached_key.is_empty():
		full_key = "crys_%d_%s" % [_preset_version, cached_key]
		if _mat_cache.has(full_key):
			return _mat_cache[full_key] as ShaderMaterial
	var mat := ShaderMaterial.new()
	mat.shader = SH_CRYSTAL
	mat.set_shader_parameter("base_color", base_color)
	mat.set_shader_parameter("rim_color", rim_color)
	mat.set_shader_parameter("vein_color", vein_color)
	mat.set_shader_parameter("roughness_val", 0.14)
	mat.set_shader_parameter("metallic_val", 0.46)
	mat.set_shader_parameter("rim_energy", float(p["obsidian_rim_energy"]) * energy_mul)
	mat.set_shader_parameter("rim_power", 3.0)
	mat.set_shader_parameter("vein_energy", float(p["obsidian_vein_energy"]) * energy_mul)
	mat.set_shader_parameter("vein_scale", 3.8)
	mat.set_shader_parameter("vein_width", 0.052)
	mat.set_shader_parameter("pulse_speed", 3.6)
	mat.set_shader_parameter("pulse_amount", 0.32)
	if not full_key.is_empty():
		_mat_cache[full_key] = mat
	return mat


static func make_impact_burst_material(
	outer_col: Color,
	mid_col: Color,
	core_col: Color,
	burst_mode: float,
	hdr_peak: float = -1.0,
	billboard_on: bool = false,
	seed_phase: float = 0.0
) -> ShaderMaterial:
	var p := params()
	var mat := ShaderMaterial.new()
	mat.shader = SH_IMPACT
	var char_c := Color.from_hsv(fposmod(outer_col.h - 0.04, 1.0), minf(maxf(outer_col.s, 0.55) * 1.12, 1.0), 0.16)
	mat.set_shader_parameter("char_color", char_c)
	mat.set_shader_parameter("outer_color", outer_col)
	mat.set_shader_parameter("mid_color", mid_col)
	mat.set_shader_parameter("core_color", core_col)
	mat.set_shader_parameter("hdr_peak", hdr_peak if hdr_peak > 0.0 else float(p["impact_hdr"]))
	mat.set_shader_parameter("burst_mode", burst_mode)
	mat.set_shader_parameter("progress", 0.18)
	mat.set_shader_parameter("ring_thickness", 0.13)
	mat.set_shader_parameter("noise_strength", 0.85)
	mat.set_shader_parameter("dispersion", float(p["dispersion"]))
	mat.set_shader_parameter("seed_phase", seed_phase)
	mat.set_shader_parameter("opacity", 1.0)
	mat.set_shader_parameter("soft_distance", 0.30)
	mat.set_shader_parameter("billboard", billboard_on)
	return mat


static func make_soot_smoke_material(
	soot_col: Color = Color(0.024, 0.026, 0.034, 1.0),
	ash_col: Color = Color(0.11, 0.115, 0.135, 1.0),
	rim_col: Color = Color(0.92, 0.62, 0.34, 1.0),
	ember_col: Color = Color(1.0, 0.66, 0.24, 1.0),
	smoke_opacity: float = 0.42,
	billboard_on: bool = true,
	seed_phase: float = 0.0,
	soft_dist: float = 0.32
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SH_SOOT_SMOKE
	mat.set_shader_parameter("soot_color", soot_col)
	mat.set_shader_parameter("ash_color", ash_col)
	mat.set_shader_parameter("rim_color", rim_col)
	mat.set_shader_parameter("ember_color", ember_col)
	mat.set_shader_parameter("opacity", clampf(smoke_opacity, 0.0, MAX_SOOT_SMOKE_ALPHA))
	mat.set_shader_parameter("progress", 0.08)
	mat.set_shader_parameter("seed_phase", seed_phase)
	mat.set_shader_parameter("noise_scale", 3.2)
	mat.set_shader_parameter("rim_transmit", 1.35)
	mat.set_shader_parameter("ember_strength", 0.24 if not is_deadzone_arc() else 0.36)
	mat.set_shader_parameter("soft_distance", soft_dist)
	mat.set_shader_parameter("billboard", billboard_on)
	return mat


static func make_beam_material(layer_mode: float, cold_override: Color = Color(-1, 0, 0, 0)) -> ShaderMaterial:
	var p := params()
	var mat := ShaderMaterial.new()
	mat.shader = SH_BEAM
	var cold_out: Color = p["beam_cold_outer"]
	var cold_mid: Color = p["beam_cold_mid"]
	if cold_override.r >= 0.0:
		var ramp := thermal_ramp_from_tint(cold_override)
		cold_out = ramp["outer"]
		cold_mid = ramp["mid"]
	mat.set_shader_parameter("cold_outer", cold_out)
	mat.set_shader_parameter("cold_mid", cold_mid)
	mat.set_shader_parameter("hot_outer", p["beam_hot_outer"])
	mat.set_shader_parameter("hot_mid", p["beam_hot_mid"])
	mat.set_shader_parameter("core_color", Color(1.0, 0.99, 0.96))
	mat.set_shader_parameter("layer_mode", layer_mode)
	var peak := float(p["beam_hdr"])
	if layer_mode < 0.5:
		peak *= 1.38
	elif layer_mode > 1.5:
		peak *= 0.94
	mat.set_shader_parameter("hdr_peak", peak)
	mat.set_shader_parameter("arc_intensity", float(p["arc_scale"]) * 1.15)
	mat.set_shader_parameter("opacity", 1.0)
	mat.set_shader_parameter("soft_distance", 0.28)
	return mat


static func make_beam_sheath_material(soft_dist: float = 0.28) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SH_BEAM_SHEATH
	mat.set_shader_parameter("cold_absorb", Color(0.012, 0.036, 0.14, 1.0))
	mat.set_shader_parameter("hot_absorb", Color(0.14, 0.018, 0.008, 1.0))
	mat.set_shader_parameter("refraction_strength", 0.0085)
	mat.set_shader_parameter("absorb_opacity", 0.40)
	mat.set_shader_parameter("soft_distance", soft_dist)
	return mat


static func make_slash_material(
	outer_override := Color(-1, 0, 0, 0),
	mid_override := Color(-1, 0, 0, 0)
) -> ShaderMaterial:
	var p := params()
	var mat := ShaderMaterial.new()
	mat.shader = SH_SLASH
	mat.set_shader_parameter("outer_color", outer_override if outer_override.r >= 0.0 else p["slash_outer"])
	mat.set_shader_parameter("mid_color", mid_override if mid_override.r >= 0.0 else p["slash_mid"])
	mat.set_shader_parameter("core_color", Color(1.0, 0.99, 0.97))
	mat.set_shader_parameter("dispersion_color", p["slash_disp"])
	mat.set_shader_parameter("hdr_peak", float(p["slash_hdr"]))
	mat.set_shader_parameter("fade_alpha", 1.0)
	mat.set_shader_parameter("erode_amount", 0.66)
	mat.set_shader_parameter("arc_amount", float(p["arc_scale"]) * 1.15)
	mat.set_shader_parameter("soft_distance", 0.18)
	return mat


static func _quad(
	st: SurfaceTool,
	a: Vector3, b: Vector3, c: Vector3, d: Vector3,
	normal: Vector3,
	uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2
) -> void:
	st.set_normal(normal)
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_uv(uvb)
	st.add_vertex(b)
	st.set_normal(normal)
	st.set_uv(uvc)
	st.add_vertex(c)

	st.set_normal(normal)
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_uv(uvc)
	st.add_vertex(c)
	st.set_normal(normal)
	st.set_uv(uvd)
	st.add_vertex(d)


static func _tri_flat(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()
	st.set_normal(n)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(b)
	st.set_normal(n)
	st.set_uv(Vector2(0.5, 1.0))
	st.add_vertex(c)
