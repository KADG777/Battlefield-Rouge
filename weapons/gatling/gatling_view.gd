class_name GatlingView
extends Node3D
## First-person crystal reassembly reload, firing feedback, and barrel-core
## thermal glow for the rotary crystal gatling. Preserves body materials for
## WeaponAspectVisuals.

const MUZZLE_LIGHT_COLOR := Color(1.0, 0.68, 0.30)
const MUZZLE_LIGHT_ENERGY := 8.6
const MUZZLE_LIGHT_RANGE := 5.0
const MUZZLE_LIGHT_TIME := CrystalReassemblyUtil.MUZZLE_LIGHT_TOTAL_TIME
const FIRE_KICK_TIME := 0.065
const BARREL_KICK_Z := 0.018
const BARREL_AXIS_XY := Vector2(0.0, 0.0)
const DUST_CENTER := Vector3(0.0, -0.068, -0.46)
const DUST_RADIUS := Vector3(0.082, 0.082, 0.22)
const AMMO_PIVOT := Vector3(0.048, -0.146, -0.130)
const THERMAL_POS := Vector3(0.0, -0.068, -0.52)
const SPIN_CHARGE_COLOR := Color(0.36, 0.74, 0.92)
const SPIN_CHARGE_THRESHOLD := 0.04

var reassembly_progress := 1.0
var _pieces: Array[CrystalReassemblyUtil.PieceSpec] = []
var _barrel_piece_names: Dictionary = {}
var _dust: Array[MeshInstance3D] = []
var _muzzle_light: OmniLight3D
var _thermal_fx: Node3D
var _thermal_light: OmniLight3D
var _thermal_core: MeshInstance3D
var _thermal_core_mat: ShaderMaterial

var _fire_kick_left := 0.0
var _muzzle_light_left := 0.0
var _thermal_heat := 0.0
var _thermal_spin := 0.0
var _thermal_overheated := false
var _thermal_pulse_time := 0.0


func _ready() -> void:
	var model := get_node_or_null("Model") as Node3D
	if model != null:
		# The imported rear loop sits inside the opaque drum. Offset the
		# render meshes with the wrist marker, keeping the two joins anchored.
		var shift := ($RightGrip as Marker3D).position.z
		for child in model.find_children("Rear_*", "MeshInstance3D", true, false):
			var piece := child as MeshInstance3D
			var pose := piece.transform
			if piece.name in [&"Rear_Grip_Top_Bridge", &"Rear_Grip_Lower_Strut"]:
				var bounds := pose * piece.get_aabb()
				var stretch := 1.0 + shift / bounds.size.z
				pose = pose.scaled(Vector3(1,1,stretch))
				pose.origin.z += bounds.position.z * (1.0-stretch)
				pose.origin.y += 0.016 if piece.name == &"Rear_Grip_Top_Bridge" else -0.012
			elif piece.name.begins_with("Rear_Trigger_"):
				pose.origin += Vector3(0,0.038,shift-0.019)
			else:
				pose.origin.z += shift
			piece.transform = pose
		for i in range(1, 7):
			var barrel := _find_mesh_variant(model, "Cylinder_%03d" % i, "Cylinder.%03d" % i)
			if barrel == null:
				continue
			var center := barrel.get_aabb().get_center()
			var radial := Vector2(center.x - BARREL_AXIS_XY.x, center.y - BARREL_AXIS_XY.y)
			if radial.length_squared() > 0.000001:
				radial = radial.normalized()
			else:
				var fallback_a := float(i - 1) * TAU / 6.0
				radial = Vector2(cos(fallback_a), sin(fallback_a))
			var offset := Vector3(
				radial.x * 0.032 + 0.012,
				radial.y * 0.032 - 0.008,
				-0.044
			)
			var spec := CrystalReassemblyUtil.PieceSpec.new(
				barrel,
				offset,
				Vector3(0.0, 0.0, 0.28),
				0.0022,
				float(i) * 0.85
			)
			_pieces.append(spec)
			_barrel_piece_names[barrel.name] = true

		_register_clamp(model, "Barrel_Clamp_Front", "", Vector3(0.006, 0.0, -0.072), Vector3(0.0, 0.0, 0.44), 0.5)
		_register_clamp(model, "Barrel_Clamp_Mid", "", Vector3(0.005, 0.0, -0.044), Vector3(0.0, 0.0, -0.38), 1.4)
		_register_clamp(model, "Barrel_Clamp_Rear", "", Vector3(0.004, 0.0, -0.018), Vector3(0.0, 0.0, 0.30), 2.3)
		_register_clamp(model, "Cylinder_007", "Cylinder.007", Vector3(0.006, 0.0, -0.058), Vector3(0.0, 0.0, -0.52), 3.1)

		for fin_i in range(1, 7):
			var fin := model.find_child("Rotor_Fin_%d" % fin_i, true, false) as MeshInstance3D
			if fin == null:
				continue
			var fc := fin.get_aabb().get_center()
			var frad := Vector2(fc.x, fc.y)
			frad = frad.normalized() if frad.length_squared() > 0.000001 else Vector2(1.0, 0.0)
			var fspec := CrystalReassemblyUtil.PieceSpec.new(
				fin,
				Vector3(frad.x * 0.036, frad.y * 0.036, -0.036),
				Vector3(0.0, 0.0, 0.32),
				0.0020,
				float(fin_i) * 0.65 + 1.2
			)
			_pieces.append(fspec)
			_barrel_piece_names[fin.name] = true

		_register_named(model, "Rotary_Core_Spindle", Vector3(0.0, 0.0, -0.026), Vector3(0.0, 0.0, -0.95), 0.0016, 3.8)

		_register_named(model, "Ammo_Feed_Canister", Vector3(0.076, -0.056, -0.015), Vector3(0.06, -0.08, -0.22), 0.0024, 4.4, AMMO_PIVOT)
		_register_named(model, "Ammo_Feed_Trim", Vector3(0.076, -0.056, -0.015), Vector3(0.06, -0.08, -0.22), 0.0024, 4.4, AMMO_PIVOT)
		_register_named(model, "Ammo_Feed_Cell", Vector3(0.091, -0.056, -0.015), Vector3(0.06, -0.10, -0.28), 0.0028, 4.9)

		_register_named(model, "Motor_Vein_Left", Vector3(-0.024, 0.0, 0.0), Vector3(0.0, 0.04, 0.08), 0.0014, 5.4)
		_register_named(model, "Motor_Vein_Right", Vector3(0.032, 0.0, 0.0), Vector3(0.0, -0.04, -0.08), 0.0014, 5.9)
		_register_named(model, "Motor_Gold_Collar", Vector3(0.006, 0.012, -0.014), Vector3(0.0, 0.0, 0.16), 0.0016, 6.4)

	_muzzle_light = CrystalReassemblyUtil.create_muzzle_light(self, MUZZLE_LIGHT_COLOR, MUZZLE_LIGHT_RANGE)
	_dust = CrystalReassemblyUtil.create_dust_ring(
		self,
		8,
		Color(0.020, 0.018, 0.016),
		Color(0.88, 0.54, 0.18)
	)
	_build_thermal_fx()


func _find_mesh_variant(model: Node3D, primary: String, fallback: String) -> MeshInstance3D:
	var node := model.find_child(primary, true, false) as MeshInstance3D
	if node == null and not fallback.is_empty():
		node = model.find_child(fallback, true, false) as MeshInstance3D
	return node


func _register_clamp(
	model: Node3D,
	primary: String,
	fallback: String,
	offset: Vector3,
	rot_rad: Vector3,
	phase: float
) -> void:
	var node := _find_mesh_variant(model, primary, fallback)
	if node == null:
		return
	var spec := CrystalReassemblyUtil.PieceSpec.new(node, offset, rot_rad, 0.0018, phase)
	var c := node.get_aabb().get_center()
	spec.set_parent_pivot(Vector3(BARREL_AXIS_XY.x, BARREL_AXIS_XY.y, c.z))
	_pieces.append(spec)
	_barrel_piece_names[node.name] = true


func _register_named(
	model: Node3D,
	node_name: String,
	offset: Vector3,
	rot_rad: Vector3,
	bob_amp: float,
	phase: float,
	parent_pivot := Vector3.INF
) -> void:
	var node := model.find_child(node_name, true, false) as Node3D
	if node == null:
		return
	var spec := CrystalReassemblyUtil.PieceSpec.new(node, offset, rot_rad, bob_amp, phase)
	if parent_pivot.is_finite():
		spec.set_parent_pivot(parent_pivot)
	_pieces.append(spec)


func _build_thermal_fx() -> void:
	_thermal_fx = Node3D.new()
	_thermal_fx.name = "BeamThermalFX"
	add_child(_thermal_fx)

	_thermal_light = OmniLight3D.new()
	_thermal_light.name = "ThermalLight"
	_thermal_light.position = THERMAL_POS
	_thermal_light.light_color = Color(0.95, 0.48, 0.14)
	_thermal_light.light_energy = 0.0
	_thermal_light.omni_range = 1.5
	_thermal_light.omni_attenuation = 1.4
	_thermal_light.shadow_enabled = false
	_thermal_light.visible = false
	_thermal_fx.add_child(_thermal_light)

	_thermal_core_mat = WeaponVFXStyle.make_beam_material(1.0)
	_thermal_core_mat.set_shader_parameter("beam_length", 1.8)
	_thermal_core_mat.set_shader_parameter("hdr_peak", 6.2)
	_thermal_core_mat.set_shader_parameter("soft_distance", 0.08)

	_thermal_core = MeshInstance3D.new()
	_thermal_core.name = "ThermalCore"
	_thermal_core.mesh = WeaponVFXStyle.beam_cylinder_mesh(12)
	_thermal_core.material_override = _thermal_core_mat
	_thermal_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_thermal_core.position = Vector3(0.0, -0.068, -0.54)
	_thermal_core.rotation.x = PI * 0.5
	_thermal_core.scale = Vector3(0.016, 0.28, 0.016)
	_thermal_core.visible = false
	_thermal_fx.add_child(_thermal_core)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if _fire_kick_left > 0.0:
		_fire_kick_left = maxf(_fire_kick_left - delta, 0.0)
		_apply_pieces()
	if _muzzle_light_left > 0.0:
		_muzzle_light_left = maxf(_muzzle_light_left - delta, 0.0)
		_apply_muzzle_light()
	if _thermal_overheated or _thermal_heat > 0.35 or _thermal_spin > SPIN_CHARGE_THRESHOLD:
		_thermal_pulse_time += delta
		_apply_thermal_visuals()


func kick_fire() -> void:
	_fire_kick_left = FIRE_KICK_TIME
	_muzzle_light_left = MUZZLE_LIGHT_TIME
	_apply_muzzle_light()
	_apply_pieces()


func reset_fire_feedback(keep_muzzle_light := false) -> void:
	_fire_kick_left = 0.0
	if not keep_muzzle_light:
		_muzzle_light_left = 0.0
		_apply_muzzle_light()
	_apply_pieces()


func set_reassembly_progress(progress: float) -> void:
	reassembly_progress = clampf(progress, 0.0, 1.0)
	_apply_pieces()
	CrystalReassemblyUtil.update_dust_ring(_dust, reassembly_progress, DUST_CENTER, DUST_RADIUS)


func set_thermal_state(heat: float, spin: float, overheated: bool) -> void:
	_thermal_heat = clampf(heat, 0.0, 1.0)
	_thermal_spin = clampf(spin, 0.0, 1.0)
	_thermal_overheated = overheated
	if not _thermal_overheated and _thermal_heat <= 0.0001 and _thermal_spin <= SPIN_CHARGE_THRESHOLD:
		_thermal_pulse_time = 0.0
	_apply_thermal_visuals()


func set_barrel_spin(spin_progress: float, _spin_speed: float, spin_angle: float) -> void:
	_thermal_spin = clampf(spin_progress, 0.0, 1.0)
	if _thermal_core != null:
		_thermal_core.rotation.z = wrapf(spin_angle, 0.0, TAU)
	if not _thermal_overheated and _thermal_heat <= 0.0001 and _thermal_spin <= SPIN_CHARGE_THRESHOLD:
		_thermal_pulse_time = 0.0
	_apply_thermal_visuals()


func _apply_muzzle_light() -> void:
	if _muzzle_light == null:
		return
	if _muzzle_light_left <= 0.0:
		_muzzle_light.light_energy = 0.0
		_muzzle_light.visible = false
		return
	var elapsed := MUZZLE_LIGHT_TIME - _muzzle_light_left
	var env := CrystalReassemblyUtil.muzzle_light_envelope(elapsed)
	_muzzle_light.light_energy = MUZZLE_LIGHT_ENERGY * env
	_muzzle_light.visible = env > 0.0001


func _apply_pieces() -> void:
	CrystalReassemblyUtil.apply_pieces(_pieces, reassembly_progress, _extra_piece_offset)


func _extra_piece_offset(spec: CrystalReassemblyUtil.PieceSpec, _bloom: float) -> Vector3:
	if _fire_kick_left <= 0.0 or reassembly_progress < 0.999:
		return Vector3.ZERO
	if _barrel_piece_names.has(spec.node.name):
		var t := _fire_kick_left / FIRE_KICK_TIME
		return Vector3(0.0, 0.0, BARREL_KICK_Z * t * t)
	return Vector3.ZERO


func _apply_thermal_visuals() -> void:
	if _thermal_light == null:
		return
	var heat_active := _thermal_overheated or _thermal_heat > 0.35
	var spin_active := _thermal_spin > SPIN_CHARGE_THRESHOLD
	if not heat_active and not spin_active:
		_thermal_light.visible = false
		_thermal_light.light_energy = 0.0
		if _thermal_core != null:
			_thermal_core.visible = false
			_thermal_core.scale = Vector3.ONE
		return

	if not heat_active:
		var spin_t := clampf((_thermal_spin - SPIN_CHARGE_THRESHOLD) / (1.0 - SPIN_CHARGE_THRESHOLD), 0.0, 1.0)
		var spin_pulse := 0.5 + 0.5 * sin(_thermal_pulse_time * lerpf(5.0, 13.0, spin_t))
		var spin_col := SPIN_CHARGE_COLOR
		_thermal_light.visible = true
		_thermal_light.light_color = spin_col
		_thermal_light.light_energy = (0.18 + 0.64 * spin_t) * (0.90 + 0.10 * spin_pulse)
		if _thermal_core != null and _thermal_core_mat != null:
			_thermal_core.visible = true
			var radial_scale := lerpf(0.014, 0.022, spin_t)
			_thermal_core.scale = Vector3(radial_scale, 0.28, radial_scale)
			_thermal_core_mat.set_shader_parameter("heat", 0.0)
			_thermal_core_mat.set_shader_parameter("opacity", 0.32 + 0.45 * spin_t)
			_thermal_core_mat.set_shader_parameter("hdr_peak", 4.5 + 3.0 * spin_t + 0.8 * spin_pulse)
		return

	var amber := Color(0.92, 0.56, 0.18)
	var crimson := Color(1.0, 0.24, 0.12)
	var heat_t := 1.0 if _thermal_overheated else clampf((_thermal_heat - 0.35) / 0.65, 0.0, 1.0)
	var pulse := 0.5 + 0.5 * sin(_thermal_pulse_time * (14.0 if _thermal_overheated else 8.0))
	var col := amber.lerp(crimson, 0.85 if _thermal_overheated else heat_t * 0.65)

	_thermal_light.visible = true
	_thermal_light.light_color = col
	if _thermal_overheated:
		_thermal_light.light_energy = 1.9 + 0.9 * pulse
	else:
		_thermal_light.light_energy = (0.35 + 1.35 * heat_t) * (0.9 + 0.1 * _thermal_spin)

	if _thermal_core != null and _thermal_core_mat != null:
		_thermal_core.visible = true
		var r_hot := lerpf(0.018, 0.028, heat_t)
		_thermal_core.scale = Vector3(r_hot, 0.30, r_hot)
		_thermal_core_mat.set_shader_parameter("heat", clampf(0.45 + 0.55 * heat_t, 0.0, 1.0))
		_thermal_core_mat.set_shader_parameter("opacity", 0.48 + 0.45 * heat_t)
		_thermal_core_mat.set_shader_parameter("hdr_peak", (5.5 + 4.5 * heat_t + (2.0 * pulse if _thermal_overheated else 0.0)) * float(WeaponVFXStyle.params()["hdr_scale"]))
