class_name Impact
extends GPUParticles3D
## 4-layer world/stone impact burst facing along the surface normal:
##   1) T+0..T+1f sharp incandescent star flash + rate-limited/pooled short-range OmniLight3D,
##   2) vfx_soot_smoke dark obsidian dust/soot wisp (opacity <= 0.48, never blurs crosshair),
##   3) Velocity-stretched sharp thermal-cooling sparks (GPUParticles3D + vfx_thermal_shift_ramp),
##   4) Blackened soot-charcoal basalt scorch mark (SH_SCORCH Mode 0, depth-clipped & cooling).
## Frees itself cleanly; keeps headless runs deterministic and leak-free.

const MAX_IMPACT_LIGHTS := 4
const IMPACT_LIGHT_RANGE := 2.6
const IMPACT_LIGHT_ENERGY := 4.2
const IMPACT_LIGHT_TIME := 0.055
const SOOT_OPACITY_STONE := 0.42
const SOOT_OPACITY_FLESH := 0.34

static var _impact_seq := 0
static var _active_lights := 0

var _age := 0.0
var _flash_node: MeshInstance3D
var _flash_mat: ShaderMaterial
var _soot_node: MeshInstance3D
var _soot_mat: ShaderMaterial
var _ring_node: MeshInstance3D
var _ring_mat: ShaderMaterial
var _scorch_node: MeshInstance3D
var _scorch_mat: ShaderMaterial
var _impact_light: OmniLight3D
var _has_light_slot := false
var _flash_life := 0.045
var _soot_life := 0.28
var _ring_life := 0.20
var _scorch_life := 0.90


static func spawn(parent: Node, point: Vector3, normal: Vector3, flesh: bool, detail := true) -> void:
	if parent == null:
		return
	var impact := Impact.new()
	impact._setup(flesh)
	parent.add_child(impact)
	impact.global_position = point + normal * 0.025
	var n := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	if absf(n.dot(Vector3.UP)) < 0.99:
		impact.look_at(point + n, Vector3.UP)
	else:
		impact.look_at(point + n, Vector3.FORWARD)
	impact.emitting = true
	if _active_lights < MAX_IMPACT_LIGHTS:
		_active_lights += 1
		impact._has_light_slot = true
		var l := OmniLight3D.new()
		l.name = "ImpactTransientLight"
		l.position = Vector3(0.0, 0.0, -0.08)
		l.light_color = Color(0.96, 0.30, 0.16) if flesh else Color(1.0, 0.68, 0.24)
		l.light_energy = IMPACT_LIGHT_ENERGY * (0.72 if flesh else 1.0)
		l.omni_range = IMPACT_LIGHT_RANGE
		l.omni_attenuation = 1.45
		l.shadow_enabled = false
		l.visible = true
		impact.add_child(l)
		impact._impact_light = l
	if detail:
		DebrisBurst.spawn(parent, impact.global_position, n, flesh)
	impact.finished.connect(impact._on_particles_done)
	# Headless never fires `finished`; timer guarantees cleanup.
	impact.get_tree().create_timer(1.05).timeout.connect(impact.queue_free)


func _release_light() -> void:
	if _has_light_slot:
		_has_light_slot = false
		_active_lights = maxi(_active_lights - 1, 0)
	if is_instance_valid(_impact_light):
		_impact_light.light_energy = 0.0
		_impact_light.visible = false
	_impact_light = null


func _exit_tree() -> void:
	_release_light()


func _on_particles_done() -> void:
	if _age >= _scorch_life:
		queue_free()


func _setup(flesh: bool) -> void:
	_impact_seq += 1
	var p := WeaponVFXStyle.params()
	var is_arc := WeaponVFXStyle.is_deadzone_arc()
	var seed_phase := fmod(float(_impact_seq) * 5.71, 50.0)

	one_shot = true
	explosiveness = 1.0
	use_fixed_seed = true
	seed = 0x1A4C + _impact_seq * 31
	var base_amt := 10 if flesh else 20
	amount = maxi(int(round(float(base_amt) * float(p["spark_count_mul"]))), 6)
	lifetime = 0.36 if flesh else 0.30

	var process := ParticleProcessMaterial.new()
	# Particles fly out along -Z, which look_at() pointed along the surface normal.
	process.direction = Vector3(0, 0, -1)
	process.spread = 46.0 if flesh else 62.0
	process.initial_velocity_min = 1.4 if flesh else 3.6
	process.initial_velocity_max = 3.2 if flesh else (10.5 if is_arc else 8.4)
	process.gravity = Vector3(0, -11.0, 0)
	process.damping_min = 1.8
	process.damping_max = 4.2
	process.scale_min = 0.78
	process.scale_max = 1.55 if is_arc else 1.32
	process.particle_flag_align_y = true
	process.color_ramp = _thermal_spark_ramp(flesh)
	process_material = process

	# Layer 3: Velocity-aligned sharp spark needle mesh with vfx_thermal_shift_ramp ballistic shader
	var spark_mesh := CylinderMesh.new()
	spark_mesh.top_radius = 0.0018
	spark_mesh.bottom_radius = 0.009 if not flesh else 0.016
	spark_mesh.height = 0.28 if not flesh else 0.14
	spark_mesh.radial_segments = 4
	spark_mesh.rings = 1
	var spark_tint := Color(0.88, 0.22, 0.18) if flesh else (Color(1.0, 0.68, 0.14) if is_arc else Color(1.0, 0.78, 0.26))
	var spark_mat := WeaponVFXStyle.make_ballistic_material(
		spark_tint, float(p["impact_hdr"]) * 1.24, 0.0, 1.0, 0.52,
		"impact_spark_p1_" + ("flesh" if flesh else "stone")
	)
	spark_mat.set_shader_parameter("char_color", Color(0.26, 0.008, 0.018))
	spark_mat.set_shader_parameter("outer_color", Color(0.98, 0.05, 0.03) if not flesh else Color(0.85, 0.08, 0.06))
	spark_mat.set_shader_parameter("mid_color", Color(1.0, 0.90, 0.24) if not flesh else Color(1.0, 0.42, 0.22))
	spark_mesh.material = spark_mat
	draw_pass_1 = spark_mesh

	# Layer 1: T+0..T+1f crisp anisotropic HDR star flash (AgX white-hot core -> molten thermal ramp)
	var outer_c := Color(0.85, 0.09, 0.06) if flesh else Color(0.98, 0.05, 0.03)
	var mid_c := Color(1.0, 0.44, 0.22) if flesh else Color(1.0, 0.90, 0.24)
	var core_c := Color(1.0, 0.99, 0.94)
	_flash_mat = WeaponVFXStyle.make_impact_burst_material(
		outer_c, mid_c, core_c, 0.0, float(p["impact_hdr"]) * 1.40, true, seed_phase
	)
	_flash_mat.set_shader_parameter("char_color", Color(0.26, 0.008, 0.018))
	_flash_mat.set_shader_parameter("progress", 0.04)
	_flash_node = MeshInstance3D.new()
	_flash_node.name = "ImpactStarFlash"
	_flash_node.mesh = WeaponVFXStyle.unit_quad_mesh()
	_flash_node.material_override = _flash_mat
	_flash_node.scale = Vector3.ONE * (0.44 if is_arc else 0.36)
	_flash_node.position = Vector3(0.0, 0.0, -0.04)
	_flash_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flash_node)

	# Layer 2: Dark obsidian soot/dust wisp anchor (blend_mix, opacity strictly <= 0.48)
	var soot_op := minf(SOOT_OPACITY_FLESH if flesh else SOOT_OPACITY_STONE, WeaponVFXStyle.MAX_SOOT_SMOKE_ALPHA)
	_soot_mat = WeaponVFXStyle.make_soot_smoke_material(
		Color(0.022, 0.020, 0.026, 1.0),
		Color(0.11, 0.105, 0.12, 1.0),
		mid_c,
		outer_c,
		soot_op, true, seed_phase + 5.1, 0.28
	)
	_soot_mat.set_shader_parameter("progress", 0.06)
	_soot_node = MeshInstance3D.new()
	_soot_node.name = "ImpactSootPuff"
	_soot_node.mesh = WeaponVFXStyle.unit_quad_mesh()
	_soot_node.material_override = _soot_mat
	_soot_node.scale = Vector3.ONE * 0.28
	_soot_node.position = Vector3(0.0, 0.0, -0.06)
	_soot_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_soot_node)

	# Surface-aligned refracting impact dust/energy shock ring
	_ring_mat = WeaponVFXStyle.make_impact_burst_material(
		Color(0.95, 0.18, 0.04),
		mid_c, core_c, 1.0, float(p["impact_hdr"]) * 0.70, false, seed_phase + 2.3
	)
	_ring_mat.set_shader_parameter("char_color", Color(0.18, 0.018, 0.012))
	_ring_mat.set_shader_parameter("progress", 0.08)
	_ring_mat.set_shader_parameter("ring_thickness", 0.11)
	_ring_node = MeshInstance3D.new()
	_ring_node.name = "ImpactShockRing"
	_ring_node.mesh = WeaponVFXStyle.unit_quad_mesh()
	_ring_node.material_override = _ring_mat
	_ring_node.scale = Vector3.ONE * (0.52 if is_arc else 0.42)
	_ring_node.position = Vector3(0.0, 0.0, -0.015)
	_ring_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_node)

	# Layer 4: Blackened soot-charcoal ember scorch decal on stone hits (SH_SCORCH Mode 0, strictly warm)
	if not flesh:
		_scorch_mat = ShaderMaterial.new()
		_scorch_mat.shader = WeaponVFXStyle.SH_SCORCH
		_scorch_mat.set_shader_parameter("mode", 0.0)
		_scorch_mat.set_shader_parameter("life_ratio", 0.96)
		_scorch_mat.set_shader_parameter("hdr_peak", 6.2 if is_arc else 4.8)
		_scorch_mat.set_shader_parameter("pulse_phase", seed_phase)
		_scorch_mat.set_shader_parameter("prism_accent", Color(0.95, 0.52, 0.18))
		_scorch_node = MeshInstance3D.new()
		_scorch_node.name = "ImpactScorch"
		_scorch_node.mesh = WeaponVFXStyle.unit_plane_mesh()
		_scorch_node.material_override = _scorch_mat
		_scorch_node.rotation.x = -PI * 0.5
		_scorch_node.scale = Vector3.ONE * 0.36
		_scorch_node.position = Vector3(0.0, 0.0, -0.008)
		_scorch_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_scorch_node)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_age += delta
	if _impact_light != null:
		if _age >= IMPACT_LIGHT_TIME:
			_release_light()
		elif is_instance_valid(_impact_light):
			var u := clampf(_age / IMPACT_LIGHT_TIME, 0.0, 1.0)
			_impact_light.light_energy = IMPACT_LIGHT_ENERGY * exp(-4.2 * u) * (1.0 - u)
	if _flash_node != null:
		var ft := clampf(_age / _flash_life, 0.0, 1.0)
		_flash_node.visible = ft < 1.0
		if _flash_node.visible:
			_flash_mat.set_shader_parameter("progress", ft)
			var f_s := lerpf(0.30, 0.48, ft) * (1.20 if WeaponVFXStyle.is_deadzone_arc() else 1.0)
			_flash_node.scale = Vector3.ONE * f_s
	if _soot_node != null:
		var dt := clampf(_age / _soot_life, 0.0, 1.0)
		_soot_node.visible = dt < 1.0
		if _soot_node.visible:
			_soot_mat.set_shader_parameter("progress", clampf(0.06 + dt * 0.94, 0.0, 1.0))
			_soot_node.position = Vector3(0.0, 0.03 * dt, -0.06 - 0.18 * dt)
			_soot_node.scale = Vector3.ONE * lerpf(0.24, 0.64, pow(dt, 0.72))
	if _ring_node != null:
		var rt := clampf(_age / _ring_life, 0.0, 1.0)
		_ring_node.visible = rt < 1.0
		if _ring_node.visible:
			_ring_mat.set_shader_parameter("progress", rt)
			var r_s := lerpf(0.24, 0.74, pow(rt, 0.7)) * (1.18 if WeaponVFXStyle.is_deadzone_arc() else 1.0)
			_ring_node.scale = Vector3.ONE * r_s
	if _scorch_node != null:
		var st := clampf(_age / _scorch_life, 0.0, 1.0)
		_scorch_node.visible = st < 1.0
		if _scorch_node.visible:
			_scorch_mat.set_shader_parameter("life_ratio", 1.0 - st)
	if _age >= _scorch_life + 0.08:
		queue_free()


static func _thermal_spark_ramp(flesh: bool) -> GradientTexture1D:
	var grad := Gradient.new()
	if flesh:
		grad.set_color(0, Color(1.0, 0.86, 0.78, 1.0))
		grad.add_point(0.45, Color(0.98, 0.34, 0.18, 0.9))
		grad.set_color(1, Color(0.45, 0.06, 0.04, 0.0))
	else:
		# White-hot -> bright gold -> molten orange -> deep char crimson cooling along spark flight
		grad.set_color(0, Color(1.0, 0.99, 0.92, 1.0))
		grad.add_point(0.28, Color(1.0, 0.82, 0.28, 0.96))
		grad.add_point(0.68, Color(1.0, 0.28, 0.06, 0.68))
		grad.set_color(1, Color(0.32, 0.04, 0.02, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	return ramp
