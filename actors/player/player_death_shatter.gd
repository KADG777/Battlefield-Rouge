class_name PlayerDeathShatter
extends Node3D
## Third-person camera pullback and 56-shard crystal shatter on player death.
## Pure presentation and camera controller; emits lifecycle signals only.

signal phase_changed(phase: int)
signal fade_requested
signal completed

enum Phase { IDLE, PULLBACK, SHATTER, AFTERMATH, COMPLETE }

const KINTSUGI := preload("res://actors/player/shaders/kintsugi_gold.gdshader")
const SHATTER_ACCENTS: Array[Color] = [
	Color(0.54, 0.76, 0.94, 1.0),
	Color(0.88, 0.25, 0.24, 1.0),
	Color(0.72, 0.80, 0.92, 1.0),
	Color(0.78, 0.28, 0.34, 1.0),
]
const ABYSS_SHATTER_ACCENTS: Array[Color] = [
	Color(0.64, 0.34, 0.98, 1.0),
	Color(0.86, 0.90, 1.0, 1.0),
	Color(0.42, 0.24, 0.82, 1.0),
	Color(0.78, 0.56, 1.0, 1.0),
]

const PULLBACK_DURATION := 0.38
const SHATTER_DURATION := 1.05
const AFTERMATH_DURATION := 0.42
const ABYSS_PULLBACK_DURATION := 0.54
const ABYSS_SHATTER_DURATION := 1.10
const ABYSS_AFTERMATH_DURATION := 0.46
const ABYSS_PLUNGE_GRAVITY := 9.2
const ABYSS_PLUNGE_MIN_DOWN_SPEED := 5.2
const ABYSS_PLUNGE_MAX_DOWN_SPEED := 9.0
const ABYSS_MAX_HORIZ_SPEED := 3.8
const ABYSS_CAM_BACK_DIST := 2.65
const ABYSS_CAM_HEIGHT := 2.35
const ABYSS_CAM_FOV_START := 75.0
const ABYSS_CAM_FOV_TARGET := 83.5
const ABYSS_CAM_FOV_REDUCED := 79.0
const ABYSS_AUDIO_RATE := 22050
const HITSTOP_DURATION := 0.055
const HITSTOP_SCALE := 0.08
const CAMERA_FOV := 62.0
const MICRO_SHARD_COUNT := 24

static var _abyss_audio_cache: Dictionary = {}

var phase: Phase = Phase.IDLE
var elapsed := 0.0
var visual_time := 0.0
var pieces: Array[RigidBody3D] = []
var camera: Camera3D

var _player: Player
var _cause: StringName = &"combat"
var _reduced_motion := false
var _focus := Vector3.ZERO
var _camera_start := Transform3D.IDENTITY
var _camera_start_fov := 75.0
var _camera_start_target := Vector3.ZERO
var _camera_pullback := Vector3.ZERO
var _camera_drift := Vector3.ZERO
var _abyss_velocity := Vector3.ZERO
var _abyss_cam_start := Vector3.ZERO
var _abyss_cam_anchor := Vector3.ZERO
var _abyss_cam_drift := Vector3.ZERO
var _abyss_shatter_origin := Vector3.ZERO
var _abyss_track_y := 0.0
var _abyss_body: ProtagonistBody
var _abyss_body_rest_xf := Transform3D.IDENTITY
var _abyss_body_materials: Array[ShaderMaterial] = []
var _seam_materials: Array[ShaderMaterial] = []
var _piece_meshes: Array[MeshInstance3D] = []
var _piece_rests: Array[Transform3D] = []
var _micro_shards: Array[Dictionary] = []
var _flash_light: OmniLight3D
var _stress_light: OmniLight3D
var _abyss_rim_light: OmniLight3D
var _shatter_audio: AudioStreamPlayer
var _wind_audio: AudioStreamPlayer
var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _shake_left := 0.0
var _shake_total := 0.36
var _shake_amp := 0.0
var _hitstop_active := false
var _hitstop_left := 0.0
var _saved_time_scale := 1.0
var _fade_emitted := false


func _init() -> void:
	name = "PlayerDeathShatter"
	process_mode = Node.PROCESS_MODE_ALWAYS


func is_active() -> bool:
	return phase != Phase.IDLE and phase != Phase.COMPLETE


func is_abyss_fall() -> bool:
	return _cause == &"abyss"


func begin(target_player: Player, death_cause: StringName = &"combat") -> bool:
	if phase != Phase.IDLE or not is_instance_valid(target_player) or not target_player.is_inside_tree():
		return false
	_player = target_player
	_cause = death_cause
	_reduced_motion = _detect_reduced_motion()
	_fade_emitted = false
	var initial_fall_vel := _player.velocity
	if _player.has_meta(&"abyss_fall_velocity"):
		initial_fall_vel = _player.get_meta(&"abyss_fall_velocity") as Vector3
		_player.remove_meta(&"abyss_fall_velocity")
	_player.set_cinematic_locked(true)
	if is_instance_valid(_player.weapon):
		_player.weapon.hide()
	if is_instance_valid(_player.melee):
		_player.melee.hide()

	var body := _player.get_node_or_null("ShadowBody") as ProtagonistBody
	if is_instance_valid(body):
		body.set_process(false)
		body.set_third_person_visible(true)
		body.show()
		if body.fracture is BodyFracture:
			var body_fracture := body.fracture as BodyFracture
			body_fracture.set_fracture_level(maxi(body_fracture.fracture_level, 3))
			body_fracture._update_pose()

	_focus = _player.global_position + Vector3(0.0, 1.04, 0.0)
	_camera_start = _player.view_camera.global_transform
	_camera_start_fov = _player.view_camera.fov
	_camera_start_target = _camera_start.origin - _camera_start.basis.z * 3.0

	camera = Camera3D.new()
	camera.name = "DeathShatterCamera"
	camera.near = 0.04
	camera.far = 18000.0
	if is_instance_valid(_player.view_camera) and _player.view_camera.environment != null:
		camera.environment = _player.view_camera.environment

	_stress_light = OmniLight3D.new()
	_stress_light.name = "DeathStressLight"
	_stress_light.position = _focus

	_shatter_audio = AudioStreamPlayer.new()
	_shatter_audio.name = "DeathShatterAudio"
	_shatter_audio.volume_db = -3.0

	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "DeathFadeOverlay"
	_fade_layer.layer = 95
	_fade_rect = ColorRect.new()
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade_rect)

	if is_abyss_fall():
		_setup_abyss_presentation(body, initial_fall_vel)
	else:
		_camera_pullback = _resolve_third_person_position(_focus, 2.75, 0.44)
		_camera_drift = _resolve_drift_position(_focus, _camera_pullback)
		camera.fov = _camera_start_fov
		camera.transform = _camera_start
		_stress_light.light_color = Color(0.84, 0.28, 0.30)
		_stress_light.omni_range = 3.2
		_stress_light.light_energy = 0.2
		_fade_rect.color = Color(0.02, 0.025, 0.035, 0.0)
		# Prewarm deterministic shatter audio so impact frame never stalls.
		ClimaxSoundBank.get_sound(&"shatter")

	add_child(camera)
	camera.make_current()
	add_child(_stress_light)
	add_child(_shatter_audio)
	add_child(_fade_layer)

	_set_phase(Phase.PULLBACK)
	return true


func _set_phase(value: Phase) -> void:
	phase = value
	elapsed = 0.0
	phase_changed.emit(phase)


func _process(delta: float) -> void:
	if not _hitstop_active:
		return
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	_hitstop_left -= real_delta
	if _hitstop_left <= 0.0:
		_restore_hitstop()


func _physics_process(delta: float) -> void:
	if phase == Phase.IDLE or phase == Phase.COMPLETE:
		return
	if not is_instance_valid(_player):
		_finish()
		return
	elapsed += delta
	visual_time += delta
	_update_seam_materials()
	_update_micro_shards(delta)

	if is_abyss_fall():
		_step_abyss_physics(delta)
		return

	match phase:
		Phase.PULLBACK:
			var t := clampf(elapsed / PULLBACK_DURATION, 0.0, 1.0)
			var ease_t := 1.0 - pow(1.0 - t, 3.0)
			var cam_pos := _camera_start.origin.lerp(_camera_pullback, ease_t)
			var look_target := _camera_start_target.lerp(_focus, smoothstep(0.0, 0.72, t))
			camera.global_transform = _safe_look_at(cam_pos, look_target)
			camera.fov = lerpf(_camera_start_fov, CAMERA_FOV, ease_t)
			if is_instance_valid(_stress_light):
				_stress_light.light_energy = lerpf(0.25, 2.2, ease_t)
			if elapsed >= PULLBACK_DURATION:
				_trigger_shatter()
		Phase.SHATTER:
			var t := clampf(elapsed / SHATTER_DURATION, 0.0, 1.0)
			var ease_t := 1.0 - pow(1.0 - t, 2.0)
			var cam_pos := _camera_pullback.lerp(_camera_drift, ease_t)
			var cam_xf := _safe_look_at(cam_pos, _focus - Vector3(0.0, 0.14 * ease_t, 0.0))
			cam_xf = _apply_camera_shake(cam_xf, delta)
			camera.global_transform = cam_xf
			camera.fov = CAMERA_FOV + (2.4 * maxf(0.0, 1.0 - t * 4.0))
			if is_instance_valid(_flash_light):
				_flash_light.light_energy = 4.2 * exp(-elapsed * 7.5)
			if elapsed >= SHATTER_DURATION:
				_set_phase(Phase.AFTERMATH)
				if not _fade_emitted:
					_fade_emitted = true
					fade_requested.emit()
		Phase.AFTERMATH:
			var t := clampf(elapsed / AFTERMATH_DURATION, 0.0, 1.0)
			var fade_alpha := smoothstep(0.0, 1.0, t)
			if is_instance_valid(_fade_rect):
				_fade_rect.color.a = fade_alpha
			var cam_pos := _camera_drift + (_camera_drift - _focus).normalized() * (0.18 * t)
			cam_pos.y = maxf(cam_pos.y, _player.global_position.y + 0.35)
			camera.global_transform = _safe_look_at(cam_pos, _focus - Vector3(0.0, 0.18, 0.0))
			if elapsed >= AFTERMATH_DURATION:
				_finish()


func _trigger_shatter() -> void:
	if is_instance_valid(_stress_light):
		_stress_light.queue_free()
		_stress_light = null
	if is_abyss_fall():
		_abyss_shatter_origin = _focus
		_abyss_track_y = _focus.y

	var body := _player.get_node_or_null("ShadowBody") as ProtagonistBody
	if is_instance_valid(body) and body.fracture is BodyFracture:
		var fracture := body.fracture as BodyFracture
		fracture._update_pose()
		_spawn_body_shards(fracture)
		body.hide()
	elif is_instance_valid(body):
		body.hide()

	var crown := _player.get_node_or_null("CrownVoiceSystem")
	if is_instance_valid(crown) and crown.has_method("set_cinematic_hidden"):
		crown.call("set_cinematic_hidden", true)

	_spawn_micro_shards()

	_flash_light = OmniLight3D.new()
	_flash_light.name = "DeathFlashLight"
	if is_abyss_fall():
		_flash_light.light_color = Color(0.84, 0.70, 1.0)
		_flash_light.omni_range = 14.0
		_flash_light.light_energy = 7.5
	else:
		_flash_light.light_color = Color(0.92, 0.80, 0.82)
		_flash_light.omni_range = 7.5
		_flash_light.light_energy = 4.6
	_flash_light.position = _focus
	add_child(_flash_light)

	if is_instance_valid(_shatter_audio) and is_inside_tree():
		if is_abyss_fall():
			_shatter_audio.volume_db = -2.0
			_shatter_audio.stream = _get_abyss_sound(&"abyss_shatter")
		else:
			_shatter_audio.stream = ClimaxSoundBank.get_sound(&"shatter")
		_shatter_audio.play()

	_shake_total = 0.36
	_shake_left = _shake_total
	if is_abyss_fall():
		_shake_amp = 0.0 if _reduced_motion else 1.8
	else:
		_shake_amp = 0.0 if _reduced_motion else 2.6
	_begin_hitstop()
	_set_phase(Phase.SHATTER)


func _spawn_body_shards(fracture: BodyFracture) -> void:
	var skeleton := fracture._skeleton
	if not is_instance_valid(skeleton):
		return
	var player_back := _player.global_basis.z
	player_back.y = 0.0
	if player_back.length_squared() > 0.0001:
		player_back = player_back.normalized()
	else:
		player_back = Vector3.BACK

	for idx in fracture.fragments.size():
		var fragment: Dictionary = fracture.fragments[idx]
		var bone: int = fragment.bone
		var delta_xf := skeleton.get_bone_global_pose(bone) * skeleton.get_bone_global_rest(bone).affine_inverse()
		var world_xf: Transform3D = skeleton.global_transform * delta_xf * (fragment.rest as Transform3D)
		var shard_scale := world_xf.basis.get_scale()
		var ortho_xf := Transform3D(world_xf.basis.orthonormalized(), world_xf.origin)

		var rigid := RigidBody3D.new()
		rigid.mass = 0.14
		rigid.collision_layer = CollisionLayers.NONE
		rigid.collision_mask = CollisionLayers.WORLD
		if is_abyss_fall():
			rigid.gravity_scale = 0.62
			rigid.linear_damp = 0.28
			rigid.angular_damp = 0.40
		else:
			rigid.linear_damp = 0.55
			rigid.angular_damp = 0.9
		rigid.transform = ortho_xf

		var mesh := MeshInstance3D.new()
		mesh.mesh = fragment.original_mesh
		for shape_idx in mesh.get_blend_shape_count():
			mesh.set_blend_shape_value(shape_idx, (fragment.node as MeshInstance3D).get_blend_shape_value(shape_idx))
		var mat := ShaderMaterial.new()
		mat.shader = KINTSUGI
		if is_abyss_fall():
			var pale_crystal := (idx % 3) != 0
			mat.set_shader_parameter("base_color",
				Color(0.84, 0.86, 0.96, 1.0) if pale_crystal else Color(0.14, 0.12, 0.24, 1.0))
			mat.set_shader_parameter("emission_color", Color(0.68, 0.42, 1.0, 1.0))
			mat.set_shader_parameter("rim_color", Color(0.92, 0.86, 1.0, 1.0))
			mat.set_shader_parameter("accent", ABYSS_SHATTER_ACCENTS[idx % ABYSS_SHATTER_ACCENTS.size()])
		else:
			mat.set_shader_parameter("base_color", Color(0.14, 0.17, 0.23, 1.0))
			mat.set_shader_parameter("emission_color", Color(0.24, 0.32, 0.42, 1.0))
			mat.set_shader_parameter("rim_color", Color(0.84, 0.92, 1.0, 1.0))
			mat.set_shader_parameter("accent", SHATTER_ACCENTS[idx % SHATTER_ACCENTS.size()])
		mat.set_shader_parameter("restored", 0.95)
		mat.set_shader_parameter("visual_time", 0.0)
		mat.set_shader_parameter("reduced_motion", _reduced_motion)
		mesh.material_override = mat
		mesh.scale = shard_scale
		rigid.add_child(mesh)

		var collision := CollisionShape3D.new()
		collision.shape = (fragment.original_mesh as Mesh).create_convex_shape()
		collision.scale = shard_scale
		rigid.add_child(collision)

		add_child(rigid)
		var rest_xf: Transform3D = fragment.rest
		mat.set_shader_parameter("rest_from_world", rest_xf * mesh.global_transform.affine_inverse())

		var radial := ortho_xf.origin - _focus
		if radial.length_squared() < 0.0004:
			radial = Vector3(sin(idx * 2.399), 0.3, cos(idx * 2.399))
		radial = radial.normalized()
		var swirl := Vector3(sin(idx * 1.91), 0.0, cos(idx * 1.91))
		if is_abyss_fall():
			var horiz := Vector3(radial.x, 0.0, radial.z)
			if horiz.length_squared() < 0.001:
				horiz = Vector3(cos(idx * 2.399), 0.0, sin(idx * 2.399))
			horiz = horiz.normalized()
			var tangent := Vector3(-horiz.z, 0.0, horiz.x)
			var burst_speed := 3.2 + float(idx % 7) * 0.45
			var spiral_speed := (1.2 if _reduced_motion else 2.5) + float(idx % 4) * 0.35
			var plunge_y := minf(_abyss_velocity.y * 0.36, -2.8) + float(idx % 5) * 0.38 - 0.65
			var lateral := horiz * burst_speed + tangent * spiral_speed + Vector3(_abyss_velocity.x, 0.0, _abyss_velocity.z) * 0.30
			rigid.linear_velocity = Vector3(lateral.x, plunge_y, lateral.z)
		else:
			var speed := 3.1 + float(idx % 7) * 0.42
			var lift := 1.6 + float(idx % 5) * 0.48
			var impulse_dir := (radial * 0.72 + swirl * 0.24 + player_back * 0.22).normalized()
			rigid.linear_velocity = Vector3(impulse_dir.x * speed, lift + maxf(radial.y, -0.2) * 1.4, impulse_dir.z * speed)
		var spin_scale := 0.55 if _reduced_motion else 1.0
		rigid.angular_velocity = Vector3(
			cos(idx * 1.7 + 0.3),
			sin(idx * 2.3 + 0.7),
			cos(idx * 3.1 - 0.4)
		) * ((4.6 + float(idx % 4) * 1.4) * spin_scale)

		pieces.append(rigid)
		_piece_meshes.append(mesh)
		_piece_rests.append(rest_xf)
		_seam_materials.append(mat)


func _spawn_micro_shards() -> void:
	var shard_mesh := _build_crystal_prism_mesh(0.024 if is_abyss_fall() else 0.022, 0.082 if is_abyss_fall() else 0.072)
	var accents := ABYSS_SHATTER_ACCENTS if is_abyss_fall() else SHATTER_ACCENTS
	for i in MICRO_SHARD_COUNT:
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.76, 0.74, 0.94, 0.94) if (is_abyss_fall() and (i % 2) == 0) else Color(0.06, 0.08, 0.11, 0.94)
		mat.metallic = 0.72
		mat.roughness = 0.12
		mat.emission_enabled = true
		var accent: Color = accents[i % accents.size()]
		mat.emission = accent
		var base_emission := 1.45 if is_abyss_fall() else 0.28
		mat.emission_energy_multiplier = base_emission

		var inst := MeshInstance3D.new()
		inst.mesh = shard_mesh
		inst.material_override = mat
		var angle := TAU * float(i) / float(MICRO_SHARD_COUNT) + float(i % 3) * 0.21
		var elev := -0.45 + float(i % 5) * 0.24
		var start_pos := _focus + Vector3(cos(angle) * 0.20, elev, sin(angle) * 0.20)
		inst.position = start_pos
		inst.rotation = Vector3(float(i) * 0.7, angle, float(i) * 0.4)
		var base_scale := (0.95 if is_abyss_fall() else 0.55) + float(i % 4) * 0.28
		inst.scale = Vector3.ONE * base_scale
		add_child(inst)

		var vel: Vector3
		if is_abyss_fall():
			var speed := 3.4 + float(i % 6) * 0.58
			var tang := Vector3(-sin(angle), 0.0, cos(angle)) * (1.2 if _reduced_motion else 2.6)
			var down_y := minf(_abyss_velocity.y * 0.34, -2.6) + float(i % 5) * 0.35 - 0.5
			vel = Vector3(cos(angle) * speed + tang.x, down_y, sin(angle) * speed + tang.z)
		else:
			var speed := 3.6 + float(i % 6) * 0.62
			vel = Vector3(cos(angle) * speed, 1.8 + float(i % 5) * 0.48, sin(angle) * speed)
		var spin := Vector3(5.2 + float(i % 3) * 2.1, -6.4 + float(i % 4) * 1.8, 4.1)
		_micro_shards.append({
			"node": inst,
			"mat": mat,
			"vel": vel,
			"spin": spin,
			"base_scale": base_scale,
			"base_emission": base_emission,
		})


func _update_seam_materials() -> void:
	var seam_strength := 0.95
	var shatter_dur := ABYSS_SHATTER_DURATION if is_abyss_fall() else SHATTER_DURATION
	var aftermath_dur := ABYSS_AFTERMATH_DURATION if is_abyss_fall() else AFTERMATH_DURATION
	if phase == Phase.SHATTER:
		seam_strength = lerpf(0.95, 0.38, clampf(elapsed / shatter_dur, 0.0, 1.0))
	elif phase == Phase.AFTERMATH:
		seam_strength = lerpf(0.38, 0.14, clampf(elapsed / aftermath_dur, 0.0, 1.0))
	for idx in _seam_materials.size():
		var mat := _seam_materials[idx]
		mat.set_shader_parameter("visual_time", visual_time * 1.6)
		mat.set_shader_parameter("restored", seam_strength)
		if idx < _piece_meshes.size() and is_instance_valid(_piece_meshes[idx]):
			mat.set_shader_parameter("rest_from_world", _piece_rests[idx] * _piece_meshes[idx].global_transform.affine_inverse())


func _update_micro_shards(delta: float) -> void:
	if _micro_shards.is_empty():
		return
	var shatter_dur := ABYSS_SHATTER_DURATION if is_abyss_fall() else SHATTER_DURATION
	var aftermath_dur := ABYSS_AFTERMATH_DURATION if is_abyss_fall() else AFTERMATH_DURATION
	var fade := 1.0
	if phase == Phase.SHATTER:
		fade = clampf(1.0 - elapsed / (shatter_dur + aftermath_dur), 0.0, 1.0)
	elif phase == Phase.AFTERMATH:
		fade = clampf(0.26 * (1.0 - elapsed / aftermath_dur), 0.0, 1.0)
	var gravity := 7.2 if is_abyss_fall() else 9.8
	var drag := 0.35 if is_abyss_fall() else 0.7
	for entry in _micro_shards:
		var node := entry.node as MeshInstance3D
		if not is_instance_valid(node):
			continue
		var vel: Vector3 = entry.vel
		vel.y -= gravity * delta
		if is_abyss_fall():
			var offset := Vector3(node.position.x - _abyss_shatter_origin.x, 0.0, node.position.z - _abyss_shatter_origin.z)
			if offset.length_squared() > 0.01:
				var tang := Vector3(-offset.z, 0.0, offset.x).normalized()
				vel += tang * ((1.2 if _reduced_motion else 2.6) * delta)
		vel *= maxf(0.0, 1.0 - drag * delta)
		entry.vel = vel
		node.position += vel * delta
		node.rotation += (entry.spin as Vector3) * delta
		node.scale = Vector3.ONE * (float(entry.base_scale) * lerpf(0.25, 1.0, fade))
		var mat := entry.mat as StandardMaterial3D
		if mat != null:
			mat.albedo_color.a = 0.94 * fade
			mat.emission_energy_multiplier = float(entry.get("base_emission", 0.28)) * fade


func _resolve_third_person_position(focus: Vector3, distance: float, height_offset: float) -> Vector3:
	var forward := -_player.global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	else:
		forward = forward.normalized()
	var right := _player.global_basis.x
	right.y = 0.0
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	else:
		right = right.normalized()

	var candidates: Array[Vector3] = [
		focus + (forward * 0.86 + right * 0.51).normalized() * distance + Vector3(0.0, height_offset, 0.0),
		focus + (forward * 0.86 - right * 0.51).normalized() * distance + Vector3(0.0, height_offset, 0.0),
		focus + forward * distance + Vector3(0.0, height_offset + 0.12, 0.0),
		focus + (-forward * 0.82 + right * 0.57).normalized() * distance + Vector3(0.0, height_offset + 0.18, 0.0),
		focus + (-forward * 0.82 - right * 0.57).normalized() * distance + Vector3(0.0, height_offset + 0.18, 0.0),
		focus + Vector3(0.0, distance * 0.85, 0.45),
	]

	var best_pos := candidates[0]
	var best_dist := -1.0
	for candidate in candidates:
		var safe := _clip_camera_ray(focus, candidate)
		var dist := focus.distance_to(safe)
		if dist >= 1.55:
			return safe
		if dist > best_dist:
			best_dist = dist
			best_pos = safe
	return best_pos


func _resolve_drift_position(focus: Vector3, start_pos: Vector3) -> Vector3:
	var offset := start_pos - focus
	if offset.length_squared() < 0.01:
		offset = Vector3(0.0, 0.45, 2.2)
	var rotated := offset.rotated(Vector3.UP, deg_to_rad(10.0))
	var target := focus + rotated.normalized() * (offset.length() + 0.55) + Vector3(0.0, 0.16, 0.0)
	return _clip_camera_ray(focus, target)


func _clip_camera_ray(origin: Vector3, desired: Vector3) -> Vector3:
	var result_pos := desired
	var space := get_world_3d().direct_space_state if is_inside_tree() and get_world_3d() != null else null
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(origin, desired, CollisionLayers.WORLD)
		if is_instance_valid(_player):
			query.exclude = [_player.get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var hit_pos: Vector3 = hit.position
			var dir := (desired - origin).normalized()
			var safe_dist := maxf(origin.distance_to(hit_pos) - 0.30, 0.55)
			result_pos = origin + dir * safe_dist
	if is_instance_valid(_player):
		result_pos.y = maxf(result_pos.y, _player.global_position.y + 0.35)
	return result_pos


func _safe_look_at(origin: Vector3, target: Vector3) -> Transform3D:
	var to_target := target - origin
	if to_target.length_squared() < 0.0001:
		return Transform3D(Basis.IDENTITY, origin)
	var dir := to_target.normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	return Transform3D(Basis.IDENTITY, origin).looking_at(target, up)


func _apply_camera_shake(base_xf: Transform3D, delta: float) -> Transform3D:
	if _shake_left <= 0.0:
		return base_xf
	_shake_left = maxf(_shake_left - delta, 0.0)
	var ratio := _shake_left / maxf(_shake_total, 0.001)
	var amp := _shake_amp * ratio * ratio
	var rot := Basis.from_euler(Vector3(
		deg_to_rad(sin(visual_time * 68.0) * amp),
		deg_to_rad(sin(visual_time * 53.0 + 1.1) * amp * 0.7),
		deg_to_rad(cos(visual_time * 41.0 + 2.3) * amp * 0.85)
	))
	return Transform3D(base_xf.basis * rot, base_xf.origin)


func _begin_hitstop() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_saved_time_scale = Engine.time_scale
	_hitstop_active = true
	_hitstop_left = HITSTOP_DURATION
	Engine.time_scale = HITSTOP_SCALE


func _restore_hitstop() -> void:
	if not _hitstop_active:
		return
	_hitstop_active = false
	_hitstop_left = 0.0
	Engine.time_scale = _saved_time_scale if _saved_time_scale > 0.0 else 1.0


func _finish() -> void:
	_restore_hitstop()
	if phase == Phase.COMPLETE:
		return
	_set_phase(Phase.COMPLETE)
	completed.emit()


func _exit_tree() -> void:
	_restore_hitstop()
	if is_instance_valid(_shatter_audio):
		_shatter_audio.stop()
	if is_instance_valid(_wind_audio):
		_wind_audio.stop()
	for piece in pieces:
		if is_instance_valid(piece):
			piece.queue_free()
	pieces.clear()
	_piece_meshes.clear()
	_piece_rests.clear()
	_seam_materials.clear()
	_abyss_body_materials.clear()
	_micro_shards.clear()


func _detect_reduced_motion() -> bool:
	if not is_instance_valid(_player):
		return false
	if _player.reduced_motion:
		return true
	var crown := _player.get_node_or_null("CrownVoiceSystem")
	return is_instance_valid(crown) and "reduced_motion" in crown and bool(crown.get("reduced_motion"))


func _setup_abyss_presentation(body: ProtagonistBody, initial_vel: Vector3) -> void:
	var horiz := Vector3(initial_vel.x, 0.0, initial_vel.z)
	if horiz.length() > ABYSS_MAX_HORIZ_SPEED:
		horiz = horiz.normalized() * ABYSS_MAX_HORIZ_SPEED
	var down_y := clampf(initial_vel.y, -ABYSS_PLUNGE_MAX_DOWN_SPEED, -ABYSS_PLUNGE_MIN_DOWN_SPEED)
	_abyss_velocity = Vector3(horiz.x, down_y, horiz.z)
	_abyss_shatter_origin = _focus
	_abyss_track_y = _focus.y
	_abyss_body = body
	_abyss_body_materials.clear()
	if is_instance_valid(body):
		_abyss_body_rest_xf = body.transform
		if body.fracture is BodyFracture:
			var fracture := body.fracture as BodyFracture
			for mat in fracture.fracture_materials:
				if mat != null:
					_abyss_body_materials.append(mat)
			_apply_abyss_body_glow(0.0)

	_resolve_abyss_camera_positions()
	_camera_start_fov = maxf(_camera_start_fov, ABYSS_CAM_FOV_START)
	camera.fov = _camera_start_fov
	camera.transform = _safe_look_at(_abyss_cam_start, _focus)

	_stress_light.light_color = Color(0.62, 0.32, 0.98)
	_stress_light.omni_range = 5.5
	_stress_light.light_energy = 0.65

	_abyss_rim_light = OmniLight3D.new()
	_abyss_rim_light.name = "DeathAbyssRimLight"
	_abyss_rim_light.light_color = Color(0.86, 0.82, 1.0)
	_abyss_rim_light.omni_range = 12.0
	_abyss_rim_light.light_energy = 2.8
	_abyss_rim_light.position = _focus + (_abyss_cam_start - _focus).normalized() * 2.2 + Vector3.UP * 1.1
	add_child(_abyss_rim_light)

	_fade_rect.color = Color(0.024, 0.014, 0.044, 0.0)

	# Prewarm both abyss sounds so plunge start and mid-air shatter never stall.
	var wind_stream := _get_abyss_sound(&"abyss_wind")
	_get_abyss_sound(&"abyss_shatter")
	_wind_audio = AudioStreamPlayer.new()
	_wind_audio.name = "DeathAbyssWindAudio"
	_wind_audio.volume_db = -5.5
	_wind_audio.stream = wind_stream
	add_child(_wind_audio)
	if is_inside_tree():
		_wind_audio.play()


func _step_abyss_physics(delta: float) -> void:
	match phase:
		Phase.PULLBACK:
			var t := clampf(elapsed / ABYSS_PULLBACK_DURATION, 0.0, 1.0)
			var ease_t := 1.0 - pow(1.0 - t, 3.0)
			_step_abyss_player_plunge(delta, t)
			# Camera lingers high above while partially trailing the plunge (~45%)
			# so vertigo grows without shrinking the protagonist to a distant speck.
			var drop := minf(_focus.y - _abyss_shatter_origin.y, 0.0)
			var cam_pos := _abyss_cam_start.lerp(_abyss_cam_anchor, ease_t) + Vector3(0.0, drop * 0.42, 0.0)
			cam_pos.y = maxf(cam_pos.y, _focus.y + 1.85)
			camera.global_transform = _safe_look_at(cam_pos, _focus)
			var fov_target := ABYSS_CAM_FOV_REDUCED if _reduced_motion else ABYSS_CAM_FOV_TARGET
			camera.fov = lerpf(_camera_start_fov, fov_target, ease_t)
			if is_instance_valid(_stress_light):
				_stress_light.position = _focus
				_stress_light.light_energy = lerpf(1.1, 4.6, t * t)
			if is_instance_valid(_abyss_rim_light):
				_abyss_rim_light.position = _focus + (cam_pos - _focus).normalized() * 2.1 + Vector3.UP * 0.9
			if elapsed >= ABYSS_PULLBACK_DURATION:
				_abyss_cam_anchor = cam_pos
				_abyss_cam_drift = _clip_abyss_camera_ray(_abyss_cam_anchor, _abyss_cam_anchor + Vector3(0.0, -3.4, 0.0))
				_trigger_shatter()
		Phase.SHATTER:
			var t := clampf(elapsed / ABYSS_SHATTER_DURATION, 0.0, 1.0)
			var ease_t := 1.0 - pow(1.0 - t, 2.0)
			_apply_abyss_shard_swirl(delta)
			_update_abyss_shard_track(delta)
			var cam_pos := _abyss_cam_anchor.lerp(_abyss_cam_drift, ease_t)
			var look_target := Vector3(_abyss_shatter_origin.x, _abyss_track_y, _abyss_shatter_origin.z)
			var cam_xf := _safe_look_at(cam_pos, look_target)
			cam_xf = _apply_camera_shake(cam_xf, delta)
			camera.global_transform = cam_xf
			var fov_base := ABYSS_CAM_FOV_REDUCED if _reduced_motion else ABYSS_CAM_FOV_TARGET
			var fov_punch := 0.0 if _reduced_motion else 1.8 * exp(-elapsed * 5.5)
			camera.fov = fov_base + fov_punch
			if is_instance_valid(_flash_light):
				_flash_light.light_energy = 7.5 * exp(-elapsed * 4.2)
			if is_instance_valid(_abyss_rim_light):
				_abyss_rim_light.position = look_target + Vector3(0.0, 2.4, 0.0)
				_abyss_rim_light.light_energy = lerpf(3.4, 1.4, t)
			if elapsed >= ABYSS_SHATTER_DURATION:
				_set_phase(Phase.AFTERMATH)
				if not _fade_emitted:
					_fade_emitted = true
					fade_requested.emit()
		Phase.AFTERMATH:
			var t := clampf(elapsed / ABYSS_AFTERMATH_DURATION, 0.0, 1.0)
			_apply_abyss_shard_swirl(delta)
			_update_abyss_shard_track(delta)
			var fade_alpha := smoothstep(0.0, 1.0, t)
			if is_instance_valid(_fade_rect):
				_fade_rect.color.a = fade_alpha
			var cam_pos := _abyss_cam_drift + Vector3(0.0, -1.2 * t, 0.0)
			var look_target := Vector3(_abyss_shatter_origin.x, _abyss_track_y, _abyss_shatter_origin.z)
			camera.global_transform = _safe_look_at(cam_pos, look_target)
			var fov_base := ABYSS_CAM_FOV_REDUCED if _reduced_motion else ABYSS_CAM_FOV_TARGET
			camera.fov = fov_base + (0.5 if _reduced_motion else 2.0) * t
			if is_instance_valid(_abyss_rim_light):
				_abyss_rim_light.position = look_target + Vector3(0.0, 2.2, 0.0)
				_abyss_rim_light.light_energy = 1.4 * (1.0 - t)
			if elapsed >= ABYSS_AFTERMATH_DURATION:
				_finish()


func _step_abyss_player_plunge(delta: float, progress: float) -> void:
	_abyss_velocity.y -= ABYSS_PLUNGE_GRAVITY * delta
	_abyss_velocity.x = move_toward(_abyss_velocity.x, 0.0, 3.0 * delta)
	_abyss_velocity.z = move_toward(_abyss_velocity.z, 0.0, 3.0 * delta)

	var horiz_step := Vector3(_abyss_velocity.x, 0.0, _abyss_velocity.z) * delta
	if horiz_step.length_squared() > 0.00001:
		var space := get_world_3d().direct_space_state if is_inside_tree() and get_world_3d() != null else null
		if space != null:
			var probe_origin := _player.global_position + Vector3(0.0, 1.0, 0.0)
			var probe_end := probe_origin + horiz_step.normalized() * (horiz_step.length() + 0.5)
			var query := PhysicsRayQueryParameters3D.create(probe_origin, probe_end, CollisionLayers.WORLD)
			query.exclude = [_player.get_rid()]
			if not space.intersect_ray(query).is_empty():
				_abyss_velocity.x = 0.0
				_abyss_velocity.z = 0.0
				horiz_step = Vector3.ZERO

	_player.global_position += Vector3(horiz_step.x, _abyss_velocity.y * delta, horiz_step.z)
	_focus = _player.global_position + Vector3(0.0, 1.04, 0.0)

	if is_instance_valid(_abyss_body):
		var tumble_t := smoothstep(0.0, 1.0, progress)
		var pitch := deg_to_rad(18.0 if _reduced_motion else 54.0) * tumble_t
		var yaw := 0.0 if _reduced_motion else deg_to_rad(26.0) * tumble_t
		var roll := 0.0 if _reduced_motion else deg_to_rad(18.0) * sin(tumble_t * PI * 0.85)
		var pivot := Vector3(0.0, 1.04, 0.0)
		var rot := Basis.from_euler(Vector3(pitch, yaw, roll))
		_abyss_body.transform = Transform3D(Basis.IDENTITY, pivot) * Transform3D(rot, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pivot) * _abyss_body_rest_xf
		if _abyss_body.fracture is BodyFracture:
			(_abyss_body.fracture as BodyFracture)._update_pose()
	_apply_abyss_body_glow(progress)


func _apply_abyss_body_glow(progress: float) -> void:
	if _abyss_body_materials.is_empty():
		return
	var flare := progress * progress
	var glow_col := Color(0.58, 0.28, 0.96, 1.0)
	var rim_col := Color(0.80, 0.62, 1.0, 1.0)
	for mat in _abyss_body_materials:
		mat.set_shader_parameter("emission_color", glow_col)
		mat.set_shader_parameter("emission_strength", lerpf(0.45, 2.2, flare))
		mat.set_shader_parameter("rim_color", rim_col)
		mat.set_shader_parameter("rim_strength", lerpf(0.9, 2.4, flare))
		mat.set_shader_parameter("inner_glow", lerpf(0.25, 1.15, flare))


func _apply_abyss_shard_swirl(delta: float) -> void:
	var swirl_accel := 1.4 if _reduced_motion else 3.2
	for piece in pieces:
		if not is_instance_valid(piece):
			continue
		var offset := Vector3(piece.global_position.x - _abyss_shatter_origin.x, 0.0, piece.global_position.z - _abyss_shatter_origin.z)
		if offset.length_squared() > 0.02:
			var tang := Vector3(-offset.z, 0.0, offset.x).normalized()
			piece.linear_velocity += tang * (swirl_accel * delta)


func _update_abyss_shard_track(delta: float) -> void:
	var sum_y := 0.0
	var count := 0
	for piece in pieces:
		if is_instance_valid(piece):
			sum_y += piece.global_position.y
			count += 1
	var target_y := (sum_y / float(count)) if count > 0 else (_abyss_track_y - 6.0 * delta)
	_abyss_track_y = lerpf(_abyss_track_y, minf(_abyss_track_y, target_y), minf(delta * 5.0, 1.0))


func _resolve_abyss_camera_positions() -> void:
	var back := _player.global_basis.z
	back.y = 0.0
	back = back.normalized() if back.length_squared() > 0.0001 else Vector3.BACK
	var right := _player.global_basis.x
	right.y = 0.0
	right = right.normalized() if right.length_squared() > 0.0001 else Vector3.RIGHT

	var dirs: Array[Vector3] = [
		(back * 0.82 + right * 0.57).normalized(),
		(back * 0.82 - right * 0.57).normalized(),
		(-back * 0.82 + right * 0.57).normalized(),
		(-back * 0.82 - right * 0.57).normalized(),
		back,
		-back,
		right,
		-right,
	]

	var best_anchor := _focus + Vector3(0.0, ABYSS_CAM_HEIGHT, 1.4)
	var best_score := -1.0
	var chosen_dir := dirs[0]
	for dir in dirs:
		var desired := _focus + dir * ABYSS_CAM_BACK_DIST + Vector3.UP * ABYSS_CAM_HEIGHT
		var safe := _clip_abyss_camera_ray(_focus, desired)
		var height_gain := safe.y - _focus.y
		var dist := _focus.distance_to(safe)
		var score := dist + (2.0 if height_gain >= 1.9 else 0.0)
		if height_gain >= 1.75 and dist >= 2.6:
			best_anchor = safe
			chosen_dir = dir
			break
		if score > best_score:
			best_score = score
			best_anchor = safe
			chosen_dir = dir

	best_anchor.y = maxf(best_anchor.y, _focus.y + 1.85)
	_abyss_cam_anchor = best_anchor
	var start_desired := _focus + chosen_dir * 1.45 + Vector3.UP * 1.85
	_abyss_cam_start = _clip_abyss_camera_ray(_focus, start_desired)
	_abyss_cam_start.y = maxf(_abyss_cam_start.y, _focus.y + 1.75)

	var drift_desired := _abyss_cam_anchor + chosen_dir * 0.65 + Vector3.DOWN * 1.35
	_abyss_cam_drift = _clip_abyss_camera_ray(_abyss_cam_anchor, drift_desired)


func _clip_abyss_camera_ray(origin: Vector3, desired: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state if is_inside_tree() and get_world_3d() != null else null
	if space == null:
		return desired
	var query := PhysicsRayQueryParameters3D.create(origin, desired, CollisionLayers.WORLD)
	if is_instance_valid(_player):
		query.exclude = [_player.get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return desired
	var hit_pos: Vector3 = hit.position
	var dir := (desired - origin).normalized()
	var safe_dist := maxf(origin.distance_to(hit_pos) - 0.45, 0.85)
	return origin + dir * safe_dist


static func _get_abyss_sound(kind: StringName) -> AudioStreamWAV:
	if _abyss_audio_cache.has(kind):
		return _abyss_audio_cache[kind] as AudioStreamWAV
	var duration := 2.15 if kind == &"abyss_wind" else 2.05
	var count := int(duration * ABYSS_AUDIO_RATE)
	var data := PackedByteArray()
	data.resize(count * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40771 if kind == &"abyss_wind" else 40779
	var lp := PackedFloat32Array([0.0, 0.0])
	var bp := PackedFloat32Array([0.0, 0.0])
	var echo_delays := PackedFloat32Array([0.0, 0.17, 0.36, 0.58])
	var echo_gains := PackedFloat32Array([1.0, 0.44, 0.22, 0.10])
	var echo_damps := PackedFloat32Array([13.0, 9.5, 7.5, 6.0])
	for i in count:
		var t := float(i) / float(ABYSS_AUDIO_RATE)
		for channel in 2:
			var noise := rng.randf_range(-1.0, 1.0)
			var value := 0.0
			if kind == &"abyss_wind":
				# Rushing chasm wind: descending bandpass howl + low pressure sub-rumble.
				var alpha_lp := lerpf(0.055, 0.018, clampf(t / duration, 0.0, 1.0))
				lp[channel] += (noise - lp[channel]) * alpha_lp
				var high: float = noise - lp[channel]
				bp[channel] += (high - bp[channel]) * 0.09
				var sweep_hz := lerpf(460.0, 145.0, clampf(t / 1.45, 0.0, 1.0))
				var ch_detune := 1.0 + (0.018 if channel == 1 else -0.018)
				var howl := sin(TAU * sweep_hz * ch_detune * t + lp[channel] * 2.4) * 0.16
				var sub := sin(TAU * lerpf(64.0, 34.0, t / duration) * t + float(channel) * 0.45) * 0.24
				var wind_env := minf(t / 0.14, 1.0) * exp(-maxf(t - 0.55, 0.0) * 1.45)
				value = (lp[channel] * 0.62 + bp[channel] * 0.34 + howl + sub) * wind_env
			else:
				# Hollow cavernous mid-air crystal shatter with three damped canyon echo taps.
				lp[channel] += (noise - lp[channel]) * 0.04
				value = sin(TAU * (62.0 * t - 10.0 * t * t)) * exp(-t * 4.2) * 0.38
				value += noise * exp(-t * 14.0) * 0.22 + lp[channel] * exp(-t * 2.6) * 0.44
				for echo_idx in 4:
					var delay: float = echo_delays[echo_idx] + float(channel) * (0.008 * float(echo_idx + 1))
					var gain: float = echo_gains[echo_idx]
					var damp: float = echo_damps[echo_idx]
					var age: float = t - delay
					if age >= 0.0:
						for shard in 7:
							var s_age: float = age - 0.011 * float(shard)
							if s_age >= 0.0:
								var freq := (1320.0 + float(shard) * 683.0 + float(channel) * 29.0) * (1.0 - 0.08 * float(echo_idx))
								value += sin(TAU * freq * s_age) * exp(-s_age * damp) * (0.042 * gain)
			var env := minf(t / 0.004, 1.0) * minf((duration - t) / 0.14, 1.0)
			data.encode_s16(i * 4 + channel * 2, int(clampf(value * env, -0.92, 0.92) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = ABYSS_AUDIO_RATE
	stream.stereo = true
	stream.data = data
	_abyss_audio_cache[kind] = stream
	return stream


func _build_crystal_prism_mesh(radius: float, half_height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var top := Vector3(0.0, half_height, 0.0)
	var bot := Vector3(0.0, -half_height, 0.0)
	var sides := 4
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var p0 := Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1 := Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		for v: Vector3 in [top, p1, p0, bot, p0, p1]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()
