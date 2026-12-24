class_name WrathSpireVisual
extends WrathVisual
## The six porcelain plates, four gun bays and flames share the spinning waist.

const PORCELAIN := preload("res://actors/boss/wrath_spire/spire_surface.gdshader")
const FIRE := preload("res://actors/boss/wrath_spire/spire_flame.gdshader")
const EMBER := preload("res://actors/boss/wrath_spire/spire_ember.gdshader")
const WAIST_HEIGHT := 2.08
const GUN_COUNT := 4
const GUN_RETRACT_SECONDS := 0.18

class GunPod:
	var socket: Node3D
	var hatch: Node3D
	var aim: Node3D
	var barrel: Node3D
	var muzzle: Marker3D
	var flash: MeshInstance3D
	var recoil := 0.0

var speed_factor := 1.0
var molten := 0.0
var deployment := 0.0
var _charge := 0.0
var _spin_speed := 0.0
var _hull: Node3D
var _waist: Node3D
var _crown: Node3D
var _ceramic: ShaderMaterial
var _fire: ShaderMaterial
var _ember_mat: ShaderMaterial
var _iron: StandardMaterial3D
var _edge_iron: StandardMaterial3D
var _muzzle_light: StandardMaterial3D
var _plates: Array[Node3D] = []
var _teeth: Array[Node3D] = []
var _pods: Array[GunPod] = []
var _flame_emitters: Array[GPUParticles3D] = []
var _ember_particles: GPUParticles3D
var _extreme_aura: ExtremeCrownAura
var _extreme_active := false
var _sparks: GPUParticles3D

func _build() -> void:
	if _built:
		return
	kind = 2
	super._build()
	# The hidden crystal rig still supplies the pooled death fragments.
	model.scale = Vector3.ONE * 2.6
	model.hide()
	_outfit.hide()
	if animation != null:
		animation.stop()

	_ceramic = _surface(Color(0.53, 0.11, 0.07), false)
	_iron = _material(Color(0.105, 0.092, 0.096), 0.45, 0.58)
	_edge_iron = _material(Color(0.27, 0.22, 0.20), 0.52, 0.50)
	_muzzle_light = _material(Color(0.16, 0.07, 0.03), 0.35, 0.28)
	_muzzle_light.emission_enabled = true
	_muzzle_light.emission = Color(1.0, 0.42, 0.10)
	_muzzle_light.emission_energy_multiplier = 3.2
	_fire = ShaderMaterial.new()
	_fire.shader = FIRE
	_ember_mat = ShaderMaterial.new()
	_ember_mat.shader = EMBER
	_ember_mat.set_shader_parameter("energy", 3.2)

	var crystal_cut := _profile_mesh(PackedVector2Array([
		Vector2(0.025, -0.50), Vector2(0.74, -0.31), Vector2(1.0, -0.08),
		Vector2(0.78, 0.23), Vector2(0.025, 0.50),
	]), 5)
	_hull = _pivot(self, "SpireHull", Vector3(0, 0.07, 0))
	_build_spindle()
	_build_crown(crystal_cut)
	_waist = _pivot(_hull, "RotatingWaist", Vector3.UP * WAIST_HEIGHT)
	_build_waist(crystal_cut)
	_build_guns()
	_build_fire_vfx()
	_build_sparks()

func _build_spindle() -> void:
	var painted_iron := _surface(Color(0.15, 0.125, 0.122), true)
	var profile := PackedVector2Array([
		Vector2(0.018, 0.04), Vector2(0.47, 0.62), Vector2(0.49, 0.72),
		Vector2(0.73, 0.72), Vector2(0.87, 1.12), Vector2(0.92, 1.17),
		Vector2(1.20, 1.17), Vector2(1.42, 1.75), Vector2(0.018, 1.75),
	])
	_piece(_hull, _profile_mesh(profile, 12), painted_iron, Vector3.ZERO)
	for collar in [Vector3(0.49, 0.65, 0.09), Vector3(0.91, 1.12, 0.11), Vector3(1.37, 1.62, 0.13)]:
		_piece(_hull, _cylinder(collar.x, collar.x - 0.06, collar.z, 12), _edge_iron, Vector3.UP * collar.y)

func _build_crown(crystal_cut: Mesh) -> void:
	_piece(_hull, _cylinder(0.58, 0.92, 0.46, 8), _iron, Vector3.UP * 2.49)
	_piece(_hull, _cylinder(0.65, 0.70, 0.12, 10), _edge_iron, Vector3.UP * 2.66)
	_crown = _pivot(_hull, "BrokenCrown", Vector3.UP * 2.74)
	_piece(_crown, _cylinder(0.69, 0.54, 0.26, 8), _iron, Vector3.ZERO)
	for i in 5:
		var center := i == 0
		var angle := PI * 0.25 + float(i - 1) * PI * 0.5
		var height := 1.12 if center else 0.49 + 0.10 * float(i % 3)
		var radius := 0.37 if center else 0.17
		var outward := Vector3(sin(angle), 0, cos(angle))
		var offset := Vector3.UP * (height * 0.5 + 0.09)
		if not center:
			offset += outward * 0.39
		var crystal := _piece(_crown, crystal_cut, _crystal, offset)
		crystal.scale = Vector3(radius, height, radius)
		crystal.rotation = Vector3(0.22 * outward.z, angle, -0.22 * outward.x)
	for i in 3:
		var height := [1.59, 1.20, 1.32][i] as float
		var shard_profile := PackedVector2Array([
			Vector2(0.03, 0.0), Vector2(0.33, 0.0), Vector2(0.47, 0.32),
			Vector2(0.35, height * 0.60), Vector2(0.022, height), Vector2(0.012, height),
		])
		var shard := _piece(_crown, _profile_mesh(shard_profile, 5), _ceramic,
			Vector3([-0.04, -0.63, 0.58][i], [0.53, 0.34, 0.31][i], [-0.23, 0.21, 0.13][i]))
		shard.rotation = Vector3(-0.12, i * 0.88, [0.17, 0.31, -0.33][i])

func _build_waist(crystal_cut: Mesh) -> void:
	var profile := PackedVector2Array([
		Vector2(1.22, -0.46), Vector2(1.56, -0.46), Vector2(1.82, -0.24),
		Vector2(1.82, 0.09), Vector2(1.60, 0.44), Vector2(1.25, 0.52), Vector2(1.18, 0.08),
	])
	var shell := _profile_mesh(profile, 3, -0.485, 0.97, Vector3(0, -0.38, -1.23))
	var tooth := _cylinder(0.012, 0.24, 0.64, 4)
	_piece(_waist, _cylinder(1.63, 1.55, 0.18, 12), _iron, Vector3.DOWN * 0.38)
	_piece(_waist, _cylinder(1.28, 1.40, 0.86, 12), _iron, Vector3.ZERO)
	for i in 6:
		var socket := _pivot(_waist, "Armor%d" % i)
		socket.rotation.y = i * TAU / 6.0
		var plate := _pivot(socket, "PorcelainHinge", Vector3(0, -0.38, -1.23))
		_piece(plate, shell, _ceramic, Vector3.ZERO)
		_box(plate, Vector3(0, 0.04, -0.45), Vector3(0.38, 0.15, 0.20), _edge_iron)
		_box(plate, Vector3(0, 0.26, -0.57), Vector3(0.30, 0.23, 0.10), _iron)
		for groove in [-0.08, 0.0, 0.08]:
			_box(plate, Vector3(groove, 0.27, -0.625), Vector3(0.027, 0.15, 0.025), _light)
		# Three small iron settings leave most of the porcelain face exposed.
		if i % 2 == 0:
			var setting := _pivot(plate, "CrystalInlay", Vector3(0.29, 0.67, -0.465))
			setting.rotation.x = 0.52
			var bezel := _piece(setting, crystal_cut, _iron, Vector3.ZERO)
			bezel.scale = Vector3(0.176, 0.39, 0.065)
			var inlay := _piece(setting, crystal_cut, _crystal, Vector3(0, 0, -0.042))
			inlay.scale = Vector3(0.138, 0.32, 0.075)
		else:
			# Each outer crystal spur grows from the seam between moving plates.
			var seam := _pivot(plate, "OuterCrystalShards", Vector3(-0.60, 0.45, -0.465))
			seam.rotation = Vector3(0.27, 0.323, 0)
			var spur := _piece(seam, crystal_cut, _crystal, Vector3(0, 0.14, -0.14))
			spur.scale = Vector3(0.125, 0.52, 0.105)
			spur.rotation = Vector3(-0.82, 0.09, -0.27)
			var chip := _piece(seam, crystal_cut, _crystal, Vector3(-0.13, -0.038, -0.013))
			chip.scale = Vector3(0.048, 0.16, 0.035)
			chip.rotation.z = -0.66
		_plates.append(plate)
		var tooth_node := _piece(socket, tooth, _edge_iron, Vector3.ZERO)
		tooth_node.rotation = Vector3(-PI * 0.5, 0, PI * 0.25)
		tooth_node.hide()
		_teeth.append(tooth_node)

func _build_guns() -> void:
	var barrel_mesh := _cylinder(0.132, 0.155, 0.49, 8)
	var muzzle_mesh := _cylinder(0.18, 0.18, 0.13, 8)
	var flash_mesh := _flash_mesh()
	for i in GUN_COUNT:
		var pod := GunPod.new()
		pod.socket = _pivot(_waist, "GunBay%d" % i, Vector3(0, -0.18, 0))
		pod.socket.rotation.y = TAU * (float(i) + 0.5) / float(GUN_COUNT)
		_box(pod.socket, Vector3(0, 0.03, -1.61), Vector3(0.49, 0.40, 0.45), _iron)
		for side in [-1.0, 1.0]:
			_box(pod.socket, Vector3(0.18 * side, -0.13, -1.69), Vector3(0.07, 0.09, 0.38), _edge_iron)
		pod.hatch = _pivot(pod.socket, "Hatch", Vector3(0, 0.25, -1.87))
		_box(pod.hatch, Vector3(0, -0.23, 0), Vector3(0.51, 0.47, 0.12), _ceramic)
		_box(pod.hatch, Vector3(0, -0.43, -0.012), Vector3(0.47, 0.09, 0.13), _edge_iron)
		pod.aim = _pivot(pod.socket, "GunSlide", Vector3(0, 0.03, -1.48))
		pod.barrel = _pivot(pod.aim, "Recoil")
		_box(pod.barrel, Vector3(0, 0, -0.03), Vector3(0.32, 0.31, 0.34), _iron)
		_piece(pod.barrel, barrel_mesh, _edge_iron, Vector3(0, 0, -0.22)).rotation.x = -PI * 0.5
		_piece(pod.barrel, muzzle_mesh, _ceramic, Vector3(0, 0, -0.48)).rotation.x = -PI * 0.5
		var bore := _cylinder(0.093, 0.093, 0.008, 8)
		_piece(pod.barrel, bore, _iron, Vector3(0, 0, -0.549)).rotation.x = -PI * 0.5
		pod.muzzle = Marker3D.new()
		pod.muzzle.name = "Muzzle"
		pod.muzzle.position.z = -0.566
		pod.barrel.add_child(pod.muzzle)
		pod.flash = _piece(pod.muzzle, flash_mesh, _muzzle_light, Vector3.ZERO)
		pod.flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pod.flash.hide()
		pod.aim.hide()
		_pods.append(pod)

func _build_fire_vfx() -> void:
	# Multi-layer GPU fire: 6 waist furnace vent plumes + 1 central crown plume + rising turbulent embers.
	var flame_quad := QuadMesh.new()
	flame_quad.size = Vector2(0.74, 1.12)
	flame_quad.material = _fire

	var flame_scale_curve := Curve.new()
	flame_scale_curve.add_point(Vector2(0.0, 0.48))
	flame_scale_curve.add_point(Vector2(0.28, 1.05))
	flame_scale_curve.add_point(Vector2(0.75, 0.92))
	flame_scale_curve.add_point(Vector2(1.0, 0.36))
	var flame_scale_tex := CurveTexture.new()
	flame_scale_tex.curve = flame_scale_curve

	var vent_proc := ParticleProcessMaterial.new()
	vent_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	vent_proc.emission_box_extents = Vector3(0.14, 0.06, 0.14)
	vent_proc.direction = Vector3(0.0, 1.0, -0.14).normalized()
	vent_proc.spread = 16.0
	vent_proc.initial_velocity_min = 0.85
	vent_proc.initial_velocity_max = 1.65
	vent_proc.gravity = Vector3(0.0, 0.95, 0.0)
	vent_proc.damping_min = 0.45
	vent_proc.damping_max = 0.90
	vent_proc.angle_min = -14.0
	vent_proc.angle_max = 14.0
	vent_proc.scale_min = 0.72
	vent_proc.scale_max = 1.16
	vent_proc.scale_curve = flame_scale_tex
	vent_proc.turbulence_enabled = true
	vent_proc.turbulence_noise_strength = 0.55
	vent_proc.turbulence_noise_scale = 2.6
	vent_proc.turbulence_influence_min = 0.08
	vent_proc.turbulence_influence_max = 0.24

	for i in 6:
		var socket := _waist.get_node_or_null("Armor%d" % i) as Node3D
		if socket == null:
			continue
		var emitter := GPUParticles3D.new()
		emitter.name = "VentFlame%d" % i
		emitter.position = Vector3(-0.23, 0.42, -1.76)
		emitter.amount = 10
		emitter.lifetime = 0.76
		emitter.preprocess = 0.9
		emitter.fixed_fps = 30
		emitter.local_coords = true
		emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		emitter.process_material = vent_proc
		emitter.draw_pass_1 = flame_quad
		emitter.emitting = true
		socket.add_child(emitter)
		_flame_emitters.append(emitter)

	# Subtle furnace core flame rising around the broken crown crystals.
	var crown_proc := vent_proc.duplicate() as ParticleProcessMaterial
	crown_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	crown_proc.emission_ring_axis = Vector3.UP
	crown_proc.emission_ring_height = 0.16
	crown_proc.emission_ring_radius = 0.62
	crown_proc.emission_ring_inner_radius = 0.22
	crown_proc.initial_velocity_min = 0.65
	crown_proc.initial_velocity_max = 1.35
	crown_proc.scale_min = 0.68
	crown_proc.scale_max = 1.08

	var crown_flame := GPUParticles3D.new()
	crown_flame.name = "CrownCoreFlame"
	crown_flame.position = Vector3(0.0, 0.26, 0.0)
	crown_flame.amount = 10
	crown_flame.lifetime = 0.80
	crown_flame.preprocess = 0.9
	crown_flame.fixed_fps = 30
	crown_flame.local_coords = true
	crown_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crown_flame.process_material = crown_proc
	crown_flame.draw_pass_1 = flame_quad
	crown_flame.emitting = true
	_crown.add_child(crown_flame)
	_flame_emitters.append(crown_flame)

	# Additive turbulent rising embers with blackbody color ramp & smooth scale taper.
	var ember_grad := Gradient.new()
	ember_grad.offsets = PackedFloat32Array([0.0, 0.18, 0.56, 0.85, 1.0])
	ember_grad.colors = PackedColorArray([
		Color(1.0, 0.95, 0.78, 0.0),
		Color(1.0, 0.78, 0.34, 1.0),
		Color(1.0, 0.34, 0.06, 0.92),
		Color(0.65, 0.08, 0.02, 0.45),
		Color(0.20, 0.02, 0.01, 0.0),
	])
	var ember_ramp := GradientTexture1D.new()
	ember_ramp.gradient = ember_grad

	var ember_scale_curve := Curve.new()
	ember_scale_curve.add_point(Vector2(0.0, 0.35))
	ember_scale_curve.add_point(Vector2(0.18, 1.0))
	ember_scale_curve.add_point(Vector2(0.75, 0.62))
	ember_scale_curve.add_point(Vector2(1.0, 0.0))
	var ember_scale_tex := CurveTexture.new()
	ember_scale_tex.curve = ember_scale_curve

	var ember_proc := ParticleProcessMaterial.new()
	ember_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	ember_proc.emission_ring_axis = Vector3.UP
	ember_proc.emission_ring_height = 0.46
	ember_proc.emission_ring_radius = 1.88
	ember_proc.emission_ring_inner_radius = 0.95
	ember_proc.direction = Vector3(0.0, 1.0, 0.0)
	ember_proc.spread = 32.0
	ember_proc.initial_velocity_min = 1.45
	ember_proc.initial_velocity_max = 3.25
	ember_proc.gravity = Vector3(0.0, 0.85, 0.0)
	ember_proc.damping_min = 0.55
	ember_proc.damping_max = 1.10
	ember_proc.angle_min = -180.0
	ember_proc.angle_max = 180.0
	ember_proc.scale_min = 0.68
	ember_proc.scale_max = 1.68
	ember_proc.scale_curve = ember_scale_tex
	ember_proc.color_ramp = ember_ramp
	ember_proc.turbulence_enabled = true
	ember_proc.turbulence_noise_strength = 1.85
	ember_proc.turbulence_noise_scale = 2.0
	ember_proc.turbulence_noise_speed_random = 0.65
	ember_proc.turbulence_influence_min = 0.26
	ember_proc.turbulence_influence_max = 0.68

	var ember_quad := QuadMesh.new()
	ember_quad.size = Vector2(0.10, 0.16)
	ember_quad.material = _ember_mat

	_ember_particles = GPUParticles3D.new()
	_ember_particles.name = "TurbulentEmbers"
	_ember_particles.position = Vector3(0.0, 0.48, 0.0)
	_ember_particles.amount = 84
	_ember_particles.lifetime = 1.85
	_ember_particles.preprocess = 1.4
	_ember_particles.fixed_fps = 30
	_ember_particles.local_coords = true
	_ember_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ember_particles.process_material = ember_proc
	_ember_particles.draw_pass_1 = ember_quad
	_ember_particles.emitting = true
	_waist.add_child(_ember_particles)

func _build_sparks() -> void:
	_sparks = GPUParticles3D.new()
	_sparks.name = "SpindleSparks"
	_sparks.position.y = 0.24
	_sparks.amount = 24
	_sparks.lifetime = 0.52
	_sparks.fixed_fps = 30
	_sparks.local_coords = true
	_sparks.emitting = false
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var spark_grad := Gradient.new()
	spark_grad.offsets = PackedFloat32Array([0.0, 0.25, 0.72, 1.0])
	spark_grad.colors = PackedColorArray([
		Color(1.0, 0.92, 0.68, 1.0),
		Color(1.0, 0.56, 0.16, 0.95),
		Color(0.82, 0.14, 0.03, 0.55),
		Color(0.25, 0.03, 0.01, 0.0),
	])
	var spark_ramp := GradientTexture1D.new()
	spark_ramp.gradient = spark_grad

	var spark_scale := Curve.new()
	spark_scale.add_point(Vector2(0.0, 0.85))
	spark_scale.add_point(Vector2(0.45, 0.95))
	spark_scale.add_point(Vector2(1.0, 0.0))
	var spark_scale_tex := CurveTexture.new()
	spark_scale_tex.curve = spark_scale

	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	motion.emission_ring_axis = Vector3.UP
	motion.emission_ring_height = 0.14
	motion.emission_ring_radius = 0.58
	motion.emission_ring_inner_radius = 0.18
	motion.direction = Vector3(0.0, 0.72, 0.68).normalized()
	motion.spread = 46.0
	motion.initial_velocity_min = 1.6
	motion.initial_velocity_max = 3.8
	motion.gravity = Vector3(0.0, -3.2, 0.0)
	motion.damping_min = 0.8
	motion.damping_max = 1.4
	motion.scale_min = 0.48
	motion.scale_max = 1.05
	motion.scale_curve = spark_scale_tex
	motion.color_ramp = spark_ramp
	motion.turbulence_enabled = true
	motion.turbulence_noise_strength = 1.15
	motion.turbulence_noise_scale = 2.8
	motion.turbulence_influence_min = 0.16
	motion.turbulence_influence_max = 0.42
	_sparks.process_material = motion

	var spark_quad := QuadMesh.new()
	spark_quad.size = Vector2(0.09, 0.18)
	spark_quad.material = _ember_mat
	_sparks.draw_pass_1 = spark_quad
	add_child(_sparks)

func configure_preview_particles(preprocess_sec: float, include_spindle_sparks := true) -> void:
	for emitter in _flame_emitters:
		if is_instance_valid(emitter):
			emitter.preprocess = preprocess_sec
			emitter.fixed_fps = 30
			emitter.visible = true
			emitter.emitting = true
			emitter.restart()
	if is_instance_valid(_ember_particles):
		_ember_particles.preprocess = preprocess_sec
		_ember_particles.fixed_fps = 30
		_ember_particles.visible = true
		_ember_particles.emitting = true
		_ember_particles.restart()
	if is_instance_valid(_sparks):
		_sparks.preprocess = preprocess_sec * 0.75
		_sparks.fixed_fps = 30
		_sparks.visible = include_spindle_sparks
		_sparks.emitting = include_spindle_sparks
		if include_spindle_sparks:
			_sparks.restart()

func drive_combat_pose(delta: float, charge: float, rushing: bool, direction: Vector3,
		guns: float, aim_point: Vector3) -> void:
	_charge = move_toward(_charge, charge, 6.5 * delta)
	var spin_goal := 12.0 + 2.0 * speed_factor if rushing else (3.1 if charge > 0.0 else 0.0)
	_spin_speed = move_toward(_spin_speed, spin_goal, 42.0 * delta)
	_waist.rotate_y(_spin_speed * delta)
	var tilt := Vector3.UP
	if rushing:
		tilt += global_basis.inverse() * direction * 0.20
	_hull.quaternion = _hull.quaternion.slerp(Quaternion(Vector3.UP, tilt.normalized()), minf(1.0, 12.0 * delta))
	_crown.position.y = 2.74 - 0.19 * _charge
	_sparks.emitting = rushing
	if rushing:
		var local_direction := global_basis.inverse() * direction
		_sparks.rotation.y = atan2(-local_direction.x, -local_direction.z)

	deployment = maxf(guns, move_toward(deployment, 0.0, delta / GUN_RETRACT_SECONDS))
	var plates_closed := maxf(_charge, deployment * 0.56)
	for i in _plates.size():
		_plates[i].rotation.x = lerpf(-0.24, 0.0, plates_closed)
		_teeth[i].position = Vector3(0, -0.08, lerpf(-1.43, -2.02, _charge))
		_teeth[i].visible = _charge > 0.22

	for pod in _pods:
		pod.hatch.rotation.x = deployment * 1.50
		pod.aim.visible = deployment > 0.12
		pod.aim.position.z = lerpf(-1.28, -1.93, deployment)
		pod.recoil = move_toward(pod.recoil, 0.0, 1.95 * delta)
		pod.barrel.position.z = pod.recoil
		pod.flash.visible = pod.aim.visible and pod.recoil > 0.065
		if deployment > 0.12 and pod.recoil <= 0.015:
			var aim_direction := pod.aim.global_position.direction_to(aim_point)
			if (-pod.socket.global_basis.z).dot(aim_direction) > 0.16:
				_aim_pod(pod, aim_point)
			else:
				pod.aim.rotation = Vector3.ZERO

func aim_volley_gun(aim_direction: Vector3, aim_point: Vector3, shot: int) -> GunPod:
	var first: GunPod
	var second: GunPod
	var best := -INF
	var next := -INF
	for pod in _pods:
		var score := (-pod.socket.global_basis.z).dot(aim_direction)
		if score > best:
			second = first
			next = best
			first = pod
			best = score
		elif score > next:
			second = pod
			next = score
	var selected := second if shot % 2 == 1 and next > 0.16 else first
	_aim_pod(selected, aim_point)
	return selected

func fire_gun(pod: GunPod) -> void:
	pod.recoil = 0.13
	pod.flash.show()

func _aim_pod(pod: GunPod, point: Vector3) -> void:
	var direction := pod.aim.global_position.direction_to(point)
	if direction.is_zero_approx():
		return
	var up := Vector3.UP if absf(direction.y) < 0.97 else Vector3.FORWARD
	pod.aim.look_at(point, up)

func play_motion(_motion: String) -> void:
	pass

func _process(delta: float) -> void:
	if _dead:
		return
	var actor := get_parent() as Enemy
	var time_scale := 1.0
	if actor != null:
		time_scale = 0.0 if actor.boon_stunned else actor.boon_time_scale
	_sparks.speed_scale = time_scale
	if is_instance_valid(_ember_particles):
		_ember_particles.speed_scale = time_scale
	for emitter in _flame_emitters:
		if is_instance_valid(emitter):
			emitter.speed_scale = time_scale
	_time += delta * time_scale
	var heat := clampf(molten + _charge * 0.46, 0.0, 1.0)
	_ceramic.set_shader_parameter("heat", heat)
	_fire.set_shader_parameter("age", _time)
	_fire.set_shader_parameter("heat", heat)
	_fire.set_shader_parameter("curl", minf(_spin_speed / 20.0, 1.0))
	_light.emission_energy_multiplier = 0.38 + heat * 1.75
	_crystal.set_shader_parameter("emission_strength", 0.10 + heat * 0.60)
	_crystal.set_shader_parameter("inner_glow", 0.06 + heat * 0.16)

func die(point := Vector3.INF, direction := Vector3.FORWARD) -> void:
	super.die(point, direction)
	_sparks.emitting = false
	_sparks.hide()
	if is_instance_valid(_ember_particles):
		_ember_particles.emitting = false
		_ember_particles.hide()
	for emitter in _flame_emitters:
		if is_instance_valid(emitter):
			emitter.emitting = false
			emitter.hide()
	_hull.hide()
	if is_instance_valid(_extreme_aura):
		_extreme_aura.hide()


func set_extreme_mode(active: bool) -> void:
	_extreme_active = active
	if active:
		if not is_instance_valid(_extreme_aura):
			_extreme_aura = ExtremeCrownAura.new()
			_extreme_aura.name = "ExtremeCrownAura"
			_extreme_aura.position = Vector3(0.0, 4.15, 0.0)
			_extreme_aura.configure(EdictCatalog.BOSS_SLOT_ACCENTS["wrath"], 2.15, 5, 1.05, 1.15)
			add_child(_extreme_aura)
		_extreme_aura.visible = not _dead
	elif is_instance_valid(_extreme_aura):
		_extreme_aura.visible = false


func set_extreme_pulse(intensity: float) -> void:
	if is_instance_valid(_extreme_aura):
		_extreme_aura.set_pulse(intensity)

func _surface(color: Color, fire_livery: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = PORCELAIN
	material.set_shader_parameter("surface_color", color)
	material.set_shader_parameter("fire_livery", fire_livery)
	return material

func _pivot(parent: Node3D, label: String, offset := Vector3.ZERO) -> Node3D:
	var node := Node3D.new()
	node.name = label
	node.position = offset
	parent.add_child(node)
	return node

func _piece(parent: Node3D, mesh: Mesh, material: Material, offset: Vector3) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	piece.position = offset
	parent.add_child(piece)
	return piece

func _cylinder(top: float, bottom: float, height: float, segments: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	return mesh

func _profile_mesh(profile: PackedVector2Array, segments: int, start := 0.0, sweep := TAU,
		pivot := Vector3.ZERO) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for i in segments:
		var left := start + sweep * float(i) / float(segments)
		var right := start + sweep * float(i + 1) / float(segments)
		for j in profile.size():
			var lower := profile[j]
			var upper := profile[(j + 1) % profile.size()]
			var a := _profile_vertex(lower, left) - pivot
			var b := _profile_vertex(lower, right) - pivot
			var c := _profile_vertex(upper, right) - pivot
			var d := _profile_vertex(upper, left) - pivot
			for vertex in [a, b, c, a, c, d]:
				surface.add_vertex(vertex)
	if sweep < TAU - 0.001:
		for i in range(1, profile.size() - 1):
			for index in [0, i, i + 1]:
				surface.add_vertex(_profile_vertex(profile[index], start) - pivot)
			for index in [0, i + 1, i]:
				surface.add_vertex(_profile_vertex(profile[index], start + sweep) - pivot)
	surface.generate_normals()
	return surface.commit()

func _profile_vertex(point: Vector2, angle: float) -> Vector3:
	return Vector3(sin(angle) * point.x, point.y, -cos(angle) * point.x)

func _flash_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		var a := TAU * float(i) / 12.0
		var b := TAU * float(i + 1) / 12.0
		var r1 := 0.17 if i % 2 == 0 else 0.057
		var r2 := 0.17 if i % 2 == 1 else 0.057
		var edge := Vector3(cos(a) * r1, sin(a) * r1, -0.15)
		var next := Vector3(cos(b) * r2, sin(b) * r2, -0.15)
		for point in [Vector3.ZERO, edge, next, Vector3(0, 0, -0.39), next, edge]:
			surface.add_vertex(point)
	surface.generate_normals()
	return surface.commit()
