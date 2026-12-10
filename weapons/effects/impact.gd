class_name Impact
extends GPUParticles3D
## Layered world/stone impact burst facing along the surface normal:
##   1) Velocity-aligned HDR spark needles (GPUParticles3D),
##   2) Instant incandescent star flash + refracting dust shock-ring,
##   3) Subtle molten surface scorch mark + DebrisBurst chips & dust wisp.
## Frees itself cleanly; keeps headless runs deterministic and leak-free.

static var _impact_seq := 0

var _age := 0.0
var _flash_node: MeshInstance3D
var _flash_mat: ShaderMaterial
var _ring_node: MeshInstance3D
var _ring_mat: ShaderMaterial
var _scorch_node: MeshInstance3D
var _scorch_mat: ShaderMaterial
var _flash_life := 0.11
var _ring_life := 0.24
var _scorch_life := 0.85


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
	if detail:
		DebrisBurst.spawn(parent, impact.global_position, n, flesh)
	impact.finished.connect(impact._on_particles_done)
	# Headless never fires `finished`; timer guarantees cleanup.
	impact.get_tree().create_timer(1.0).timeout.connect(impact.queue_free)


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
	var base_amt := 10 if flesh else 18
	amount = maxi(int(round(float(base_amt) * float(p["spark_count_mul"]))), 6)
	lifetime = 0.36 if flesh else 0.30

	var process := ParticleProcessMaterial.new()
	# Particles fly out along -Z, which look_at() pointed along the surface normal.
	process.direction = Vector3(0, 0, -1)
	process.spread = 46.0 if flesh else 62.0
	process.initial_velocity_min = 1.4 if flesh else 3.2
	process.initial_velocity_max = 3.2 if flesh else (9.5 if is_arc else 7.6)
	process.gravity = Vector3(0, -10.5, 0)
	process.damping_min = 2.0
	process.damping_max = 4.5
	process.scale_min = 0.75
	process.scale_max = 1.55 if is_arc else 1.28
	process.particle_flag_align_y = true
	process.color_ramp = _fade_ramp(1.0)
	process_material = process

	# Velocity-aligned sharp spark needle mesh with HDR ballistic shader (no flat square quads!)
	var spark_mesh := CylinderMesh.new()
	spark_mesh.top_radius = 0.002
	spark_mesh.bottom_radius = 0.011 if not flesh else 0.018
	spark_mesh.height = 0.24 if not flesh else 0.14
	spark_mesh.radial_segments = 4
	spark_mesh.rings = 1
	var spark_tint := Color(0.88, 0.22, 0.18) if flesh else (Color(1.0, 0.64, 0.18) if is_arc else Color(1.0, 0.78, 0.38))
	spark_mesh.material = WeaponVFXStyle.make_ballistic_material(
		spark_tint, float(p["impact_hdr"]) * 1.15, 0.0, 1.0, 0.55,
		"impact_spark_" + ("flesh" if flesh else "stone")
	)
	draw_pass_1 = spark_mesh

	# Layered instantaneous HDR star flash (AgX white-hot core)
	var outer_c := Color(0.75, 0.12, 0.10) if flesh else (Color(1.0, 0.36, 0.08) if is_arc else Color(0.95, 0.55, 0.18))
	var mid_c := Color(1.0, 0.38, 0.25) if flesh else Color(1.0, 0.80, 0.34)
	var core_c := Color(1.0, 0.98, 0.92)
	_flash_mat = WeaponVFXStyle.make_impact_burst_material(
		outer_c, mid_c, core_c, 0.0, float(p["impact_hdr"]) * 1.18, true, seed_phase
	)
	_flash_mat.set_shader_parameter("progress", 0.05)
	_flash_node = MeshInstance3D.new()
	_flash_node.name = "ImpactStarFlash"
	_flash_node.mesh = WeaponVFXStyle.unit_quad_mesh()
	_flash_node.material_override = _flash_mat
	_flash_node.scale = Vector3.ONE * (0.42 if is_arc else 0.34)
	_flash_node.position = Vector3(0.0, 0.0, -0.04)
	_flash_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flash_node)

	# Surface-aligned refracting impact dust/energy shock ring
	_ring_mat = WeaponVFXStyle.make_impact_burst_material(
		Color(0.55, 0.50, 0.44) if not is_arc else Color(1.0, 0.48, 0.16),
		mid_c, core_c, 1.0, float(p["impact_hdr"]) * 0.72, false, seed_phase + 2.3
	)
	_ring_mat.set_shader_parameter("progress", 0.08)
	_ring_mat.set_shader_parameter("ring_thickness", 0.15)
	_ring_node = MeshInstance3D.new()
	_ring_node.name = "ImpactShockRing"
	_ring_node.mesh = WeaponVFXStyle.unit_quad_mesh()
	_ring_node.material_override = _ring_mat
	_ring_node.scale = Vector3.ONE * (0.58 if is_arc else 0.46)
	_ring_node.position = Vector3(0.0, 0.0, -0.015)
	_ring_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_node)

	# Subtle charred ember scorch decal on stone hits
	if not flesh:
		_scorch_mat = ShaderMaterial.new()
		_scorch_mat.shader = WeaponVFXStyle.SH_SCORCH
		_scorch_mat.set_shader_parameter("mode", 0.0)
		_scorch_mat.set_shader_parameter("life_ratio", 0.85)
		_scorch_mat.set_shader_parameter("hdr_peak", 4.5 if is_arc else 3.2)
		_scorch_mat.set_shader_parameter("pulse_phase", seed_phase)
		_scorch_mat.set_shader_parameter("prism_accent", Color(0.95, 0.52, 0.18))
		_scorch_node = MeshInstance3D.new()
		_scorch_node.name = "ImpactScorch"
		_scorch_node.mesh = WeaponVFXStyle.unit_plane_mesh()
		_scorch_node.material_override = _scorch_mat
		_scorch_node.rotation.x = -PI * 0.5
		_scorch_node.scale = Vector3.ONE * 0.24
		_scorch_node.position = Vector3(0.0, 0.0, -0.008)
		_scorch_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_scorch_node)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_age += delta
	if _flash_node != null:
		var ft := clampf(_age / _flash_life, 0.0, 1.0)
		_flash_node.visible = ft < 1.0
		if _flash_node.visible:
			_flash_mat.set_shader_parameter("progress", ft)
			var f_s := lerpf(0.28, 0.52, ft) * (1.22 if WeaponVFXStyle.is_deadzone_arc() else 1.0)
			_flash_node.scale = Vector3.ONE * f_s
	if _ring_node != null:
		var rt := clampf(_age / _ring_life, 0.0, 1.0)
		_ring_node.visible = rt < 1.0
		if _ring_node.visible:
			_ring_mat.set_shader_parameter("progress", rt)
			var r_s := lerpf(0.24, 0.78, pow(rt, 0.7)) * (1.2 if WeaponVFXStyle.is_deadzone_arc() else 1.0)
			_ring_node.scale = Vector3.ONE * r_s
	if _scorch_node != null:
		var st := clampf(_age / _scorch_life, 0.0, 1.0)
		_scorch_node.visible = st < 1.0
		if _scorch_node.visible:
			_scorch_mat.set_shader_parameter("life_ratio", 1.0 - st)
	if _age >= _scorch_life + 0.08:
		queue_free()


static func _fade_ramp(start_alpha: float) -> GradientTexture1D:
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, start_alpha))
	fade.set_color(1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	return ramp
