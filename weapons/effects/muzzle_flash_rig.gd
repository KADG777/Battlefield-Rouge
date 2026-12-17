class_name MuzzleFlashRig
extends Node3D
## Reusable volumetric multi-petal muzzle flash, brake jets, gunsmoke wisp,
## and directional spark needles attached under each weapon's Muzzle node.
## Pre-allocates all meshes and ShaderMaterials once (zero per-shot allocations,
## zero global RNG consumption — ADR 0005 safe).

const FLASH_TIME := 0.032
const SMOKE_TIME := 0.21
const SPARK_TIME := 0.15
const MAX_SPARKS := 10

var _weapon_id := "obsidian_pistol"
var _preset_ver := -1
var _flash_left := 0.0
var _smoke_left := 0.0
var _spark_left := 0.0
var _shot_seq := 0
var _continuous := false
var _continuous_heat := 0.0

var _star_root: Node3D
var _star_front: MeshInstance3D
var _star_tilt: MeshInstance3D
var _plume: MeshInstance3D
var _side_jets: Array[MeshInstance3D] = []
var _smoke_card: MeshInstance3D
var _sparks: Array[MeshInstance3D] = []
var _spark_dirs: Array[Vector3] = []
var _spark_speeds: PackedFloat32Array = PackedFloat32Array()

var _star_mat: ShaderMaterial
var _plume_mat: ShaderMaterial
var _smoke_mat: ShaderMaterial
var _spark_mat: ShaderMaterial
var _base_plume_scale := Vector3(0.06, 0.06, 0.24)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_build_rig()
	_apply_profile(0.0)
	_hide_all()


func configure(weapon_id: String) -> void:
	_weapon_id = weapon_id
	_preset_ver = -1
	if _star_mat != null:
		_apply_profile(0.0)


func trigger_shot(weapon_id: String = "", heat: float = 0.0, tint_override := Color(-1, 0, 0, 0)) -> void:
	if _star_mat == null:
		return
	if not weapon_id.is_empty():
		_weapon_id = weapon_id
	_shot_seq += 1
	_apply_profile(heat, tint_override)

	var prof := WeaponVFXStyle.muzzle_profile(_weapon_id)
	var phase := fmod(float(_shot_seq) * 7.37, 60.0)
	_star_mat.set_shader_parameter("mode", 0.0)
	_star_mat.set_shader_parameter("seed_phase", phase)
	_star_front.visible = true
	_star_tilt.visible = true
	_plume_mat.set_shader_parameter("seed_phase", phase + 3.1)
	_smoke_mat.set_shader_parameter("seed_phase", phase * 0.5)

	# Rotate star & plume asymmetrically so rapid fire never looks like a flat sticker
	var rot_z := fmod(float(_shot_seq) * 1.18, TAU)
	_star_root.rotation = Vector3(0.16, -0.20, rot_z)
	_plume.rotation.z = rot_z * 0.7

	# Gatling alternates incandescent gold-amber & electric blue-white per barrel pulse
	if _weapon_id == "gatling" and (_shot_seq % 2 == 0):
		var cool_outer := Color(0.20, 0.68, 1.0)
		var cool_mid := Color(0.68, 0.92, 1.0) if WeaponVFXStyle.is_deadzone_arc() else Color(0.95, 0.84, 0.56)
		_star_mat.set_shader_parameter("outer_color", cool_outer)
		_star_mat.set_shader_parameter("mid_color", cool_mid)
		_plume_mat.set_shader_parameter("outer_color", cool_outer)
		_plume_mat.set_shader_parameter("mid_color", cool_mid)

	_flash_left = FLASH_TIME * (1.20 if _weapon_id == "shotgun" else 1.0)
	_smoke_left = SMOKE_TIME
	_spark_left = SPARK_TIME

	var spark_count := mini(10 if _weapon_id == "gatling" else int(prof["sparks"]), MAX_SPARKS)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x51A7 + _shot_seq * 97
	var cone_spread := 0.58 if _weapon_id == "shotgun" else (0.42 if _weapon_id == "gatling" else 0.28)
	for i in MAX_SPARKS:
		var sp := _sparks[i]
		if i < spark_count:
			var lateral_bias := -0.45 if (_weapon_id == "gatling" and i < 3) else 0.0
			var d := Vector3(
				rng.randf_range(-cone_spread, cone_spread) + lateral_bias,
				rng.randf_range(-cone_spread * 0.7, cone_spread * 0.9),
				-1.0
			).normalized()
			_spark_dirs[i] = d
			_spark_speeds[i] = rng.randf_range(3.2, 7.6) * (1.35 if WeaponVFXStyle.is_deadzone_arc() else 1.0)
			sp.position = d * rng.randf_range(0.08, 0.24)
			var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
			sp.basis = Basis.looking_at(d, up)
			var s_len := rng.randf_range(0.11, 0.26) * (1.28 if WeaponVFXStyle.is_deadzone_arc() else 1.0)
			sp.scale = Vector3(0.015, 0.015, s_len)
			sp.visible = true
		else:
			sp.visible = false

	_update_visuals(1.0, 0.12, 0.18)
	visible = true


## Freezes the muzzle rig at peak flash for deterministic GPU proof screenshots.
func freeze_at_peak(weapon_id: String, heat: float = 0.0) -> void:
	trigger_shot(weapon_id, heat)
	_update_visuals(1.0, 0.30, 0.25)
	set_process(false)


func set_continuous_beam(active: bool, heat: float) -> void:
	_continuous = active
	_continuous_heat = clampf(heat, 0.0, 1.0)
	if _star_mat == null:
		return
	if not active:
		if _flash_left <= 0.0:
			_hide_all()
		return
	if _weapon_id != "laser":
		_weapon_id = "laser"
		_preset_ver = -1
	_apply_profile(_continuous_heat)
	var p := WeaponVFXStyle.params()
	var outer := (p["beam_cold_outer"] as Color).lerp(p["beam_hot_outer"] as Color, _continuous_heat)
	var mid := (p["beam_cold_mid"] as Color).lerp(p["beam_hot_mid"] as Color, _continuous_heat)
	_star_mat.set_shader_parameter("mode", 2.0)
	_star_mat.set_shader_parameter("outer_color", outer)
	_star_mat.set_shader_parameter("mid_color", mid)
	_plume_mat.set_shader_parameter("outer_color", outer)
	_plume_mat.set_shader_parameter("mid_color", mid)
	var scale_boost := lerpf(0.62, 0.86, _continuous_heat)
	_star_root.visible = true
	_star_root.rotation = Vector3.ZERO
	_star_front.visible = true
	_star_tilt.visible = false
	_star_root.scale = Vector3.ONE * scale_boost
	# Hide axial plume during continuous beam so G-B laser lens stays razor-clean (no white blob)
	_plume.visible = false
	_star_mat.set_shader_parameter("intensity", lerpf(0.45, 0.72, _continuous_heat))
	visible = true


func reset_immediate() -> void:
	_flash_left = 0.0
	_smoke_left = 0.0
	_spark_left = 0.0
	_continuous = false
	_hide_all()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if _continuous:
		_star_root.rotation.z += delta * lerpf(5.0, 14.0, _continuous_heat)
		_plume.rotation.z -= delta * lerpf(4.0, 10.0, _continuous_heat)
		return
	if _flash_left <= 0.0 and _smoke_left <= 0.0 and _spark_left <= 0.0:
		if visible:
			_hide_all()
		return

	var flash_ratio := 0.0
	if _flash_left > 0.0:
		_flash_left = maxf(_flash_left - delta, 0.0)
		flash_ratio = _flash_left / FLASH_TIME
	var smoke_prog := 1.0
	if _smoke_left > 0.0:
		_smoke_left = maxf(_smoke_left - delta, 0.0)
		smoke_prog = 1.0 - (_smoke_left / SMOKE_TIME)
	var spark_prog := 1.0
	if _spark_left > 0.0:
		_spark_left = maxf(_spark_left - delta, 0.0)
		spark_prog = 1.0 - (_spark_left / SPARK_TIME)
		for i in MAX_SPARKS:
			if _sparks[i].visible:
				_sparks[i].position += _spark_dirs[i] * (_spark_speeds[i] * delta)
				var s := maxf(1.0 - spark_prog, 0.05)
				_sparks[i].scale.x = 0.014 * s
				_sparks[i].scale.y = 0.014 * s

	_update_visuals(flash_ratio, smoke_prog, spark_prog)
	if _flash_left <= 0.0 and _smoke_left <= 0.0 and _spark_left <= 0.0:
		_hide_all()


func _update_visuals(flash_ratio: float, smoke_prog: float, spark_prog: float) -> void:
	var flash_on := flash_ratio > 0.001
	_star_root.visible = flash_on
	_star_front.visible = flash_on
	if not flash_on:
		_star_tilt.visible = false
	_plume.visible = flash_on
	if flash_on:
		var pulse := pow(clampf(flash_ratio, 0.0, 1.0), 0.65)
		_star_mat.set_shader_parameter("intensity", pulse * 1.15)
		_plume_mat.set_shader_parameter("intensity", pulse * 1.05)
		var pop := lerpf(0.72, 1.06, pulse)
		_star_root.scale = Vector3.ONE * pop
		_plume.scale = Vector3(
			_base_plume_scale.x * pop,
			_base_plume_scale.y * pop,
			_base_plume_scale.z * lerpf(0.65, 1.12, pulse)
		)
	for j in _side_jets:
		j.visible = flash_on and j.get_meta("enabled", false)

	var smoke_on := smoke_prog < 0.99
	_smoke_card.visible = smoke_on
	if smoke_on:
		_smoke_mat.set_shader_parameter("progress", smoke_prog)
		_smoke_card.position = Vector3(0.0, 0.03 + smoke_prog * 0.12, -0.14 - smoke_prog * 0.24)
		var sm_s := lerpf(0.22, 0.56, smoke_prog)
		_smoke_card.scale = Vector3.ONE * sm_s

	if spark_prog >= 0.99:
		for sp in _sparks:
			sp.visible = false


func _hide_all() -> void:
	visible = false
	if _star_root != null:
		_star_root.visible = false
	if _star_front != null:
		_star_front.visible = false
	if _star_tilt != null:
		_star_tilt.visible = false
	if _plume != null:
		_plume.visible = false
	for j in _side_jets:
		j.visible = false
	if _smoke_card != null:
		_smoke_card.visible = false
	for sp in _sparks:
		sp.visible = false


func _build_rig() -> void:
	_star_mat = ShaderMaterial.new()
	_star_mat.shader = WeaponVFXStyle.SH_MUZZLE
	_star_mat.set_shader_parameter("mode", 0.0)

	_plume_mat = ShaderMaterial.new()
	_plume_mat.shader = WeaponVFXStyle.SH_MUZZLE
	_plume_mat.set_shader_parameter("mode", 1.0)

	_smoke_mat = WeaponVFXStyle.make_soot_smoke_material(
		Color(0.022, 0.024, 0.032, 1.0),
		Color(0.105, 0.11, 0.13, 1.0),
		Color(0.92, 0.64, 0.34, 1.0),
		Color(1.0, 0.66, 0.24, 1.0),
		0.40, true, 1.3, 0.28
	)

	_spark_mat = WeaponVFXStyle.make_ballistic_material(
		Color(1.0, 0.78, 0.34), 11.5, 0.0, 0.5, 0.55
	)

	_star_root = Node3D.new()
	_star_root.name = "StarRoot"
	_star_root.position = Vector3(0.0, 0.0, -0.09)
	add_child(_star_root)

	_star_front = MeshInstance3D.new()
	_star_front.mesh = WeaponVFXStyle.unit_quad_mesh()
	_star_front.material_override = _star_mat
	_star_front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_star_root.add_child(_star_front)

	_star_tilt = MeshInstance3D.new()
	_star_tilt.mesh = WeaponVFXStyle.unit_quad_mesh()
	_star_tilt.material_override = _star_mat
	_star_tilt.rotation = Vector3(0.45, 0.55, 0.4)
	_star_tilt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_star_root.add_child(_star_tilt)

	_plume = MeshInstance3D.new()
	_plume.name = "AxialPlume"
	_plume.mesh = WeaponVFXStyle.muzzle_plume_mesh()
	_plume.position = Vector3(0.0, 0.0, -0.05)
	_plume.material_override = _plume_mat
	_plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_plume)

	# Up to 4 angled muzzle-brake side jets (rifle gets 2 horizontal, shotgun gets 4 radial)
	var jet_angles := [
		Vector3(0.0, 1.25, 0.0),
		Vector3(0.0, -1.25, 0.0),
		Vector3(0.75, 0.95, 0.0),
		Vector3(-0.75, -0.95, 0.0),
	]
	for i in 4:
		var jet := MeshInstance3D.new()
		jet.name = "BrakeJet_%d" % i
		jet.mesh = WeaponVFXStyle.muzzle_plume_mesh()
		jet.material_override = _plume_mat
		jet.rotation = jet_angles[i]
		jet.position = Vector3(0.0, 0.0, -0.025)
		jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		jet.visible = false
		add_child(jet)
		_side_jets.append(jet)

	_smoke_card = MeshInstance3D.new()
	_smoke_card.name = "GunsmokeWisp"
	_smoke_card.mesh = WeaponVFXStyle.unit_quad_mesh()
	_smoke_card.material_override = _smoke_mat
	_smoke_card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_smoke_card)

	_spark_dirs.resize(MAX_SPARKS)
	_spark_speeds.resize(MAX_SPARKS)
	for i in MAX_SPARKS:
		var sp := MeshInstance3D.new()
		sp.name = "MuzzleSpark_%d" % i
		sp.mesh = WeaponVFXStyle.cross_streak_mesh()
		sp.material_override = _spark_mat
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.visible = false
		add_child(sp)
		_sparks.append(sp)
		_spark_dirs[i] = Vector3.FORWARD
		_spark_speeds[i] = 4.5


func _apply_profile(heat: float, tint_override := Color(-1, 0, 0, 0)) -> void:
	var ver := WeaponVFXStyle.preset_version()
	var prof := WeaponVFXStyle.muzzle_profile(_weapon_id)
	var outer: Color = prof["outer"]
	var mid: Color = prof["mid"]
	var core: Color = prof["core"]
	if tint_override.r >= 0.0:
		var ramp := WeaponVFXStyle.thermal_ramp_from_tint(tint_override)
		outer = outer.lerp(ramp["outer"], 0.65)
		mid = mid.lerp(ramp["mid"], 0.65)
	if heat > 0.05 and _weapon_id == "gatling":
		outer = outer.lerp(Color(1.0, 0.24, 0.06), heat * 0.55)
		mid = mid.lerp(Color(1.0, 0.72, 0.22), heat * 0.45)

	_star_mat.set_shader_parameter("outer_color", outer)
	_star_mat.set_shader_parameter("mid_color", mid)
	_star_mat.set_shader_parameter("core_color", core)
	_star_mat.set_shader_parameter("hdr_peak", float(prof["hdr"]))
	_star_mat.set_shader_parameter("petal_count", float(prof["petals"]))
	_star_mat.set_shader_parameter("petal_sharpness", float(prof["sharpness"]))
	_star_mat.set_shader_parameter("arc_amount", float(prof["arc"]))

	_plume_mat.set_shader_parameter("outer_color", outer)
	_plume_mat.set_shader_parameter("mid_color", mid)
	_plume_mat.set_shader_parameter("core_color", core)
	_plume_mat.set_shader_parameter("hdr_peak", float(prof["hdr"]) * 0.92)
	_plume_mat.set_shader_parameter("arc_amount", float(prof["arc"]) * 1.15)

	var smoke_a := minf(float(prof["smoke_alpha"]), WeaponVFXStyle.MAX_SOOT_SMOKE_ALPHA)
	_smoke_mat.set_shader_parameter("opacity", smoke_a)
	_smoke_mat.set_shader_parameter("rim_color", mid)
	_smoke_mat.set_shader_parameter("ember_color", outer.lerp(mid, 0.6))
	_smoke_mat.set_shader_parameter("ember_strength", 0.24 if not WeaponVFXStyle.is_deadzone_arc() else 0.36)

	if _preset_ver != ver:
		_preset_ver = ver
		var s_size := float(prof["star_size"])
		_star_front.scale = Vector3(s_size * 1.15, s_size * 0.92, s_size)
		_star_tilt.scale = Vector3(s_size * 0.78, s_size * 0.66, s_size * 0.78)
		var c_rad := float(prof["cone_rad"])
		var c_len := float(prof["cone_len"])
		_plume.mesh = WeaponVFXStyle.muzzle_plume_mesh()
		_base_plume_scale = Vector3(c_rad * 2.1, c_rad * 1.85, c_len)
		_plume.scale = _base_plume_scale
		var jets_n := int(prof["side_jets"])
		for i in _side_jets.size():
			var enabled := i < jets_n
			_side_jets[i].set_meta("enabled", enabled)
			_side_jets[i].scale = Vector3(c_rad * 1.25, c_rad * 1.10, c_len * 0.48)
		_spark_mat.set_shader_parameter("outer_color", outer)
		_spark_mat.set_shader_parameter("mid_color", mid)
		_spark_mat.set_shader_parameter("core_color", core)
		_spark_mat.set_shader_parameter("hdr_peak", float(prof["hdr"]) * 1.1)
		_spark_mat.set_shader_parameter("arc_strength", float(prof["arc"]) * 0.8)
