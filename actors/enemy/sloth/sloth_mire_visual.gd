class_name SlothMireVisual
extends SlothRealmVisual
## Uneven shoulders and long resin-encrusted arms separate this silhouette
## from the cloaks, anchors and folded shells.
var _windup := 0.0
var _throw_follow := 0.0
var _abdomen: MeshInstance3D

func _build() -> void:
	if _built:
		return
	super._build()
	if is_instance_valid(pulse):
		pulse.free()
		pulse = null
	_crystal.set_shader_parameter("base_color",Color("5e3a1d"))
	_crystal.set_shader_parameter("rim_color",Color("eab154"))
	_crystal.set_shader_parameter("emission_color",Color("a3561b"))
	_crystal.set_shader_parameter("spec_color",Color("ffd289"))
	var resin := _material(Color("d48b29"),0.30,0.32)
	resin.emission_enabled = true
	resin.emission = Color("eba335")
	resin.emission_energy_multiplier = 0.7
	var right := _follow("RightForeArm","ResinClaws")
	var left := _follow("LeftShoulder","CrookedShoulder")
	for i in 4:
		var barb := _plate(right,Vector3(0.65 + i * 0.052,0.97 - i * 0.19,-0.12),Vector3(0.16,0.32,0.15),resin)
		barb.rotation.z = -0.36 - i * 0.14
	for i in 3:
		var rib := _plate(left,Vector3(-0.38 - i * 0.08,1.47 - i * 0.19,0.15),Vector3(0.21,0.39,0.20),_edge)
		rib.rotation.z = 0.69 + i * 0.20
	_abdomen = _sphere(_outfit,Vector3(0.11,1.15,-0.26),0.24,resin)
	_abdomen.scale = Vector3(0.8,1.3,0.7)
	_apply_pose()

func _configure_locomotion() -> void:
	_locomotion.walk_ref_speed = 2.4
	_locomotion.run_ref_speed = 4.5
	_locomotion.run_threshold = 5.6
	_locomotion.stride_freq = 1.55
	_locomotion.max_pitch = 0.18
	_locomotion.max_bank = 0.16
	_locomotion.bob_height = 0.044
	_locomotion.sway_x = 0.040
	_locomotion.twist_y = 0.075


func set_windup(progress: float) -> void:
	var clamped := clampf(progress, 0.0, 1.0)
	if _windup > 0.45 and clamped <= 0.05:
		_throw_follow = 1.0
		_locomotion.trigger_recoil(-0.20)
	_windup = clamped
	set_cast(clamped)


func _process(delta: float) -> void:
	var actor := get_parent() as Enemy
	var eff_dt := delta
	if actor != null:
		eff_dt = 0.0 if actor.boon_stunned else delta * clampf(actor.boon_time_scale, 0.0, 3.0)
	_throw_follow = maxf(0.0, _throw_follow - eff_dt * 3.0)
	super._process(delta)


func _apply_pose() -> void:
	if skeleton == null:
		return
	var lurch := sin(_locomotion.gait_phase) * _locomotion.move_blend
	var coil := _windup
	var whip := _throw_follow
	_pose_bone("Spine", Vector3(0.72, 1.10, 1.20), Vector3(
		0.27 - coil * 0.22 + whip * 0.34,
		0.22 - coil * 0.36 + whip * 0.48 + lurch * 0.10,
		-0.28 + lurch * 0.12
	))
	_pose_bone("Head", Vector3(0.72, 0.84, 0.78), Vector3(-0.26 + coil * 0.14, -0.33 + coil * 0.22, 0.36 - lurch * 0.08))
	_pose_bone("RightForeArm", Vector3(1.18, 1.55, 0.91), Vector3(
		0.48 - coil * 0.95 + whip * 1.15 + lurch * 0.18,
		-coil * 0.28 + whip * 0.42,
		0.31 - coil * 0.65 + whip * 0.52
	))
	_pose_bone("LeftForeArm", Vector3(0.83, 1.22, 0.82), Vector3(
		-0.45 - coil * 0.24 + whip * 0.26 - lurch * 0.16,
		0.12 + coil * 0.18,
		-0.38 - coil * 0.22
	))
	if is_instance_valid(_abdomen):
		_abdomen.scale = Vector3(0.8, 1.3, 0.7) * (1.0 + coil * 0.28 + sin(_time * 2.6) * 0.04)

func _pose_bone(bone: String, stretch: Vector3, twist: Vector3) -> void:
	var index := skeleton.find_bone(bone)
	if index >= 0:
		skeleton.set_bone_pose_scale(index,stretch)
		skeleton.set_bone_pose_rotation(index,skeleton.get_bone_rest(index).basis.get_rotation_quaternion() * Quaternion.from_euler(twist))
