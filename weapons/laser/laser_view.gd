class_name LaserView
extends Node3D
## First-person crystal reassembly reload and thermal/overheat vent feedback
## for the resonant laser weapon. Preserves body materials for WeaponAspectVisuals.

const MUZZLE_LIGHT_COLOR := Color(0.32, 0.84, 1.0)
const MUZZLE_LIGHT_ENERGY := 7.6
const MUZZLE_LIGHT_RANGE := 4.6
const MUZZLE_LIGHT_TIME := CrystalReassemblyUtil.MUZZLE_LIGHT_TOTAL_TIME
const FIRE_KICK_TIME := 0.075
const FIRE_KICK_Z := 0.014
const PRISM_SPIN_IDLE_RAD_S := 1.6
const PRISM_SPIN_MAX_RAD_S := 24.0
const TIP_SQUEEZE_X := 0.009
const DUST_CENTER := Vector3(0.01, 0.078, -0.31)
const DUST_RADIUS := Vector3(0.055, 0.052, 0.12)
const THERMAL_LIGHT_POS := Vector3(0.0, 0.083, -0.31)
const VENT_FLARE_X := 0.018
const VENT_FLARE_Y := 0.003

const PIECE_TABLE := [
	["Suspended_Prism", Vector3(0.0, 0.028, -0.022), Vector3(0.12, 0.22, 1.35), 0.003],
	["Focusing_Lens", Vector3(0.004, 0.006, -0.064), Vector3(0.0, 0.0, -0.45), 0.002],
	["Left_Focusing_Tip", Vector3(-0.032, 0.014, -0.052), Vector3(0.06, 0.14, 0.22), 0.0022],
	["Right_Focusing_Tip", Vector3(0.054, 0.018, -0.052), Vector3(0.06, -0.14, -0.22), 0.0022],
	["Left_Prism_Brace", Vector3(-0.038, 0.012, -0.018), Vector3(0.04, 0.08, 0.18), 0.002],
	["Right_Prism_Brace", Vector3(0.064, 0.016, -0.018), Vector3(0.04, -0.08, -0.18), 0.002],
	["Left_Conduit", Vector3(-0.042, -0.016, -0.015), Vector3(-0.05, 0.06, 0.14), 0.002],
	["Right_Conduit", Vector3(0.068, -0.014, -0.015), Vector3(-0.05, -0.06, -0.14), 0.002],
	["Housing_Top_Spine", Vector3(0.010, 0.034, -0.010), Vector3(-0.06, 0.0, -0.05), 0.0018],
	["Reservoir_Band", Vector3(0.008, 0.015, -0.025), Vector3(0.0, 0.0, 0.10), 0.0018],
	["Left_Housing_Vein", Vector3(-0.024, 0.004, -0.004), Vector3(0.0, 0.04, 0.08), 0.0015],
	["Right_Housing_Vein", Vector3(0.036, 0.006, -0.004), Vector3(0.0, -0.04, -0.08), 0.0015],
]

var reassembly_progress := 1.0
var _pieces: Array[CrystalReassemblyUtil.PieceSpec] = []
var _dust: Array[MeshInstance3D] = []
var _muzzle_light: OmniLight3D
var _thermal_fx: Node3D
var _thermal_light: OmniLight3D
var _vent_plumes: Array[MeshInstance3D] = []
var _vent_plume_mat: ShaderMaterial
var _plume_sides: PackedFloat32Array = PackedFloat32Array()
var _plume_z: PackedFloat32Array = PackedFloat32Array()

var _fire_kick_left := 0.0
var _muzzle_light_left := 0.0
var _thermal_heat := 0.0
var _thermal_pressure := 0.0
var _thermal_overheated := false
var _thermal_pulse_time := 0.0
var _prism_spin_angle := 0.0
var _prism_node: Node3D
var _prism_rest_basis := Basis.IDENTITY


func _ready() -> void:
	var model := get_node_or_null("Model") as Node3D
	if model != null:
		for i in PIECE_TABLE.size():
			var row: Array = PIECE_TABLE[i]
			var node := model.find_child(row[0] as String, true, false) as Node3D
			if node == null:
				continue
			var spec := CrystalReassemblyUtil.PieceSpec.new(
				node,
				row[1] as Vector3,
				row[2] as Vector3,
				float(row[3]),
				float(i) * 0.72
			)
			_pieces.append(spec)
			if row[0] == "Suspended_Prism":
				_prism_node = node
				_prism_rest_basis = node.transform.basis
	_muzzle_light = CrystalReassemblyUtil.create_muzzle_light(self, MUZZLE_LIGHT_COLOR, MUZZLE_LIGHT_RANGE)
	_dust = CrystalReassemblyUtil.create_dust_ring(
		self,
		8,
		Color(0.018, 0.026, 0.034),
		Color(0.24, 0.78, 0.94)
	)
	_build_thermal_fx()


func _build_thermal_fx() -> void:
	_thermal_fx = Node3D.new()
	_thermal_fx.name = "BeamThermalFX"
	add_child(_thermal_fx)

	_thermal_light = OmniLight3D.new()
	_thermal_light.name = "ThermalLight"
	_thermal_light.position = THERMAL_LIGHT_POS
	_thermal_light.light_color = Color(0.26, 0.80, 0.96)
	_thermal_light.light_energy = 0.0
	_thermal_light.omni_range = 1.65
	_thermal_light.omni_attenuation = 1.4
	_thermal_light.shadow_enabled = false
	_thermal_light.visible = false
	_thermal_fx.add_child(_thermal_light)

	_vent_plume_mat = ShaderMaterial.new()
	_vent_plume_mat.shader = WeaponVFXStyle.SH_HEAT
	_vent_plume_mat.set_shader_parameter("tint_color", Color(1.0, 0.44, 0.14, 1.0))
	_vent_plume_mat.set_shader_parameter("core_color", Color(1.0, 0.94, 0.78, 1.0))
	_vent_plume_mat.set_shader_parameter("distortion_strength", 0.014)
	_vent_plume_mat.set_shader_parameter("heat_intensity", 1.0)
	_vent_plume_mat.set_shader_parameter("plume_speed", 5.2)
	_vent_plume_mat.set_shader_parameter("glow_amount", 2.8)

	var plume_mesh := WeaponVFXStyle.muzzle_plume_mesh()
	var z_slots := [-0.25, -0.325, -0.40]
	var idx := 0
	for side in [-1.0, 1.0]:
		for z_pos in z_slots:
			var plume := MeshInstance3D.new()
			plume.name = "VentPlume_%d" % idx
			plume.mesh = plume_mesh
			plume.material_override = _vent_plume_mat
			plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			plume.position = Vector3(side * 0.052, 0.084, z_pos)
			# Point -Z outward-upward along the vent nozzle axis
			var vent_dir := Vector3(side * 0.88, 0.48, -0.10).normalized()
			plume.basis = Basis.looking_at(vent_dir, Vector3.UP)
			plume.visible = false
			_thermal_fx.add_child(plume)
			_vent_plumes.append(plume)
			_plume_sides.append(side)
			_plume_z.append(z_pos)
			idx += 1


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	var pieces_dirty := false
	if _fire_kick_left > 0.0:
		_fire_kick_left = maxf(_fire_kick_left - delta, 0.0)
		pieces_dirty = true
	if _muzzle_light_left > 0.0:
		_muzzle_light_left = maxf(_muzzle_light_left - delta, 0.0)
		_apply_muzzle_light()
	if _thermal_overheated or _thermal_pressure > 0.25 or _thermal_heat > 0.02:
		_thermal_pulse_time += delta
		_apply_thermal_visuals()
		pieces_dirty = true
	if _prism_node != null and reassembly_progress >= 0.999 and (_thermal_heat > 0.01 or _thermal_overheated):
		var spin_rate := lerpf(PRISM_SPIN_IDLE_RAD_S, PRISM_SPIN_MAX_RAD_S, _thermal_heat) * (1.35 if _thermal_overheated else 1.0)
		_prism_spin_angle = wrapf(_prism_spin_angle + spin_rate * delta, 0.0, TAU)
		pieces_dirty = true
	if pieces_dirty:
		_apply_pieces()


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


func set_thermal_state(heat: float, pressure: float, overheated: bool) -> void:
	_thermal_heat = clampf(heat, 0.0, 1.0)
	_thermal_pressure = clampf(pressure, 0.0, 1.0)
	_thermal_overheated = overheated
	if not _thermal_overheated and _thermal_heat <= 0.0001 and _thermal_pressure <= 0.0001:
		_thermal_pulse_time = 0.0
	_apply_thermal_visuals()
	_apply_pieces()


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
	if _prism_node != null and reassembly_progress >= 0.999 and (_thermal_heat > 0.01 or _thermal_overheated):
		_prism_node.transform.basis = _prism_rest_basis * Basis(Vector3.FORWARD, _prism_spin_angle)


func _extra_piece_offset(spec: CrystalReassemblyUtil.PieceSpec, _bloom: float) -> Vector3:
	if reassembly_progress < 0.999:
		return Vector3.ZERO
	var off := Vector3.ZERO
	var n := spec.node.name
	if _fire_kick_left > 0.0 and n == "Focusing_Lens":
		var t := _fire_kick_left / FIRE_KICK_TIME
		off.z += FIRE_KICK_Z * t * t
	if _thermal_heat > 0.02:
		var sq := TIP_SQUEEZE_X * _thermal_heat
		if n == "Left_Focusing_Tip":
			off.x += sq
		elif n == "Right_Focusing_Tip":
			off.x -= sq
		elif n == "Suspended_Prism":
			off.y += sin(_thermal_pulse_time * 38.0) * 0.0025 * _thermal_heat
	var vent_t := _radiator_vent_amount()
	if vent_t > 0.0:
		if n == "Left_Prism_Brace" or n == "Left_Conduit":
			off += Vector3(-VENT_FLARE_X * vent_t, VENT_FLARE_Y * vent_t, 0.0)
		elif n == "Right_Prism_Brace" or n == "Right_Conduit":
			off += Vector3(VENT_FLARE_X * vent_t, VENT_FLARE_Y * vent_t, 0.0)
	return off


func _radiator_vent_amount() -> float:
	if _thermal_overheated:
		return 1.0
	if _thermal_pressure > 0.30:
		return clampf((_thermal_pressure - 0.30) / 0.70, 0.0, 1.0)
	return 0.0


func _apply_thermal_visuals() -> void:
	if _thermal_light == null:
		return
	var cyan := Color(0.26, 0.80, 0.96)
	var amber := Color(0.98, 0.54, 0.16)
	var crimson := Color(1.0, 0.24, 0.14)
	if _thermal_overheated:
		var pulse := 0.5 + 0.5 * sin(_thermal_pulse_time * 16.0)
		_thermal_light.visible = true
		_thermal_light.light_color = crimson.lerp(amber, 0.28 * pulse)
		_thermal_light.light_energy = 2.4 + 1.0 * pulse
	elif _thermal_heat > 0.02 or _thermal_pressure > 0.02:
		_thermal_light.visible = true
		var warm_t := clampf((_thermal_heat - 0.70) / 0.30, 0.0, 1.0)
		var col := cyan.lerp(amber, warm_t).lerp(crimson, _thermal_pressure * 0.65)
		_thermal_light.light_color = col
		var low_energy := 0.25 + 0.85 * clampf(_thermal_heat / 0.70, 0.0, 1.0)
		_thermal_light.light_energy = low_energy + 1.15 * warm_t + 0.75 * _thermal_pressure
	else:
		_thermal_light.visible = false
		_thermal_light.light_energy = 0.0

	var show_plumes := _thermal_overheated or _thermal_pressure > 0.25
	var plume_strength := 1.0 if _thermal_overheated else clampf((_thermal_pressure - 0.25) / 0.75, 0.0, 1.0)
	if _vent_plume_mat != null:
		var p_col := amber.lerp(crimson, 0.72 if _thermal_overheated else plume_strength * 0.55)
		_vent_plume_mat.set_shader_parameter("tint_color", p_col)
		_vent_plume_mat.set_shader_parameter("heat_intensity", 0.55 + 0.85 * plume_strength)
		_vent_plume_mat.set_shader_parameter("distortion_strength", 0.008 + 0.014 * plume_strength)
		_vent_plume_mat.set_shader_parameter("glow_amount", (2.2 + 2.8 * plume_strength) * float(WeaponVFXStyle.params()["hdr_scale"]))

	for i in _vent_plumes.size():
		var plume := _vent_plumes[i]
		plume.visible = show_plumes
		if not show_plumes:
			continue
		var side := _plume_sides[i]
		var phase := fposmod(_thermal_pulse_time * 3.8 + float(i) * 0.29, 1.0)
		var reach := (0.006 + 0.008 * phase) * (0.65 + 0.35 * plume_strength)
		if side < 0.0:
			reach = minf(reach, 0.016)
		var lift := (0.004 + 0.008 * phase) * (0.65 + 0.35 * plume_strength)
		plume.position = Vector3(side * (0.052 + reach), 0.084 + lift, _plume_z[i])
		var width := 0.026 + 0.018 * plume_strength
		var length := (0.055 + 0.065 * plume_strength) * (0.85 + 0.25 * sin(phase * PI))
		plume.scale = Vector3(width, width, length)
