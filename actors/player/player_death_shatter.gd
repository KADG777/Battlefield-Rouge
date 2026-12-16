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

const PULLBACK_DURATION := 0.38
const SHATTER_DURATION := 1.05
const AFTERMATH_DURATION := 0.42
const HITSTOP_DURATION := 0.055
const HITSTOP_SCALE := 0.08
const CAMERA_FOV := 62.0
const MICRO_SHARD_COUNT := 24

var phase: Phase = Phase.IDLE
var elapsed := 0.0
var visual_time := 0.0
var pieces: Array[RigidBody3D] = []
var camera: Camera3D

var _player: Player
var _cause: StringName = &"combat"
var _focus := Vector3.ZERO
var _camera_start := Transform3D.IDENTITY
var _camera_start_fov := 75.0
var _camera_start_target := Vector3.ZERO
var _camera_pullback := Vector3.ZERO
var _camera_drift := Vector3.ZERO
var _seam_materials: Array[ShaderMaterial] = []
var _micro_shards: Array[Dictionary] = []
var _flash_light: OmniLight3D
var _stress_light: OmniLight3D
var _shatter_audio: AudioStreamPlayer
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


func begin(target_player: Player, death_cause: StringName = &"combat") -> bool:
	if phase != Phase.IDLE or not is_instance_valid(target_player) or not target_player.is_inside_tree():
		return false
	_player = target_player
	_cause = death_cause
	_fade_emitted = false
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
	_camera_pullback = _resolve_third_person_position(_focus, 2.75, 0.44)
	_camera_drift = _resolve_drift_position(_focus, _camera_pullback)

	camera = Camera3D.new()
	camera.name = "DeathShatterCamera"
	camera.near = 0.04
	camera.far = 18000.0
	camera.fov = _camera_start_fov
	camera.transform = _camera_start
	add_child(camera)
	camera.make_current()

	_stress_light = OmniLight3D.new()
	_stress_light.name = "DeathStressLight"
	_stress_light.light_color = Color(0.84, 0.28, 0.30)
	_stress_light.omni_range = 3.2
	_stress_light.light_energy = 0.2
	_stress_light.position = _focus
	add_child(_stress_light)

	_shatter_audio = AudioStreamPlayer.new()
	_shatter_audio.name = "DeathShatterAudio"
	_shatter_audio.volume_db = -3.0
	add_child(_shatter_audio)
	# Prewarm deterministic shatter audio so impact frame never stalls.
	ClimaxSoundBank.get_sound(&"shatter")

	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "DeathFadeOverlay"
	_fade_layer.layer = 95
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.02, 0.025, 0.035, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade_rect)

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
	_flash_light.light_color = Color(0.92, 0.80, 0.82)
	_flash_light.omni_range = 7.5
	_flash_light.light_energy = 4.6
	_flash_light.position = _focus
	add_child(_flash_light)

	if is_instance_valid(_shatter_audio) and is_inside_tree():
		_shatter_audio.stream = ClimaxSoundBank.get_sound(&"shatter")
		_shatter_audio.play()

	_shake_total = 0.36
	_shake_left = _shake_total
	_shake_amp = 2.6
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
		rigid.linear_damp = 0.55
		rigid.angular_damp = 0.9
		rigid.transform = ortho_xf

		var mesh := MeshInstance3D.new()
		mesh.mesh = (fragment.node as MeshInstance3D).mesh
		for shape_idx in mesh.get_blend_shape_count():
			mesh.set_blend_shape_value(shape_idx, (fragment.node as MeshInstance3D).get_blend_shape_value(shape_idx))
		var mat := ShaderMaterial.new()
		mat.shader = KINTSUGI
		mat.set_shader_parameter("base_color", Color(0.14, 0.17, 0.23, 1.0))
		mat.set_shader_parameter("emission_color", Color(0.24, 0.32, 0.42, 1.0))
		mat.set_shader_parameter("rim_color", Color(0.84, 0.92, 1.0, 1.0))
		mat.set_shader_parameter("accent", SHATTER_ACCENTS[idx % SHATTER_ACCENTS.size()])
		mat.set_shader_parameter("seam_width", 0.0028)
		mat.set_shader_parameter("restored", 0.95)
		mat.set_shader_parameter("visual_time", 0.0)
		mesh.material_override = mat
		mesh.scale = shard_scale
		rigid.add_child(mesh)

		var collision := CollisionShape3D.new()
		collision.shape = (fragment.original_mesh as Mesh).create_convex_shape()
		collision.scale = shard_scale
		rigid.add_child(collision)

		add_child(rigid)

		var radial := ortho_xf.origin - _focus
		if radial.length_squared() < 0.0004:
			radial = Vector3(sin(idx * 2.399), 0.3, cos(idx * 2.399))
		radial = radial.normalized()
		var swirl := Vector3(sin(idx * 1.91), 0.0, cos(idx * 1.91))
		var speed := 3.1 + float(idx % 7) * 0.42
		var lift := 1.6 + float(idx % 5) * 0.48
		if _cause == &"abyss":
			lift += 1.2
		var impulse_dir := (radial * 0.72 + swirl * 0.24 + player_back * 0.22).normalized()
		rigid.linear_velocity = Vector3(impulse_dir.x * speed, lift + maxf(radial.y, -0.2) * 1.4, impulse_dir.z * speed)
		rigid.angular_velocity = Vector3(
			cos(idx * 1.7 + 0.3),
			sin(idx * 2.3 + 0.7),
			cos(idx * 3.1 - 0.4)
		) * (4.6 + float(idx % 4) * 1.4)

		pieces.append(rigid)
		_seam_materials.append(mat)


func _spawn_micro_shards() -> void:
	var shard_mesh := _build_crystal_prism_mesh(0.022, 0.072)
	for i in MICRO_SHARD_COUNT:
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.06, 0.08, 0.11, 0.94)
		mat.metallic = 0.72
		mat.roughness = 0.12
		mat.emission_enabled = true
		var accent: Color = SHATTER_ACCENTS[i % SHATTER_ACCENTS.size()]
		mat.emission = accent
		mat.emission_energy_multiplier = 0.28

		var inst := MeshInstance3D.new()
		inst.mesh = shard_mesh
		inst.material_override = mat
		var angle := TAU * float(i) / float(MICRO_SHARD_COUNT) + float(i % 3) * 0.21
		var elev := -0.45 + float(i % 5) * 0.24
		var start_pos := _focus + Vector3(cos(angle) * 0.20, elev, sin(angle) * 0.20)
		inst.position = start_pos
		inst.rotation = Vector3(float(i) * 0.7, angle, float(i) * 0.4)
		var base_scale := 0.55 + float(i % 4) * 0.22
		inst.scale = Vector3.ONE * base_scale
		add_child(inst)

		var speed := 3.6 + float(i % 6) * 0.62
		var vel := Vector3(cos(angle) * speed, 1.8 + float(i % 5) * 0.48, sin(angle) * speed)
		var spin := Vector3(5.2 + float(i % 3) * 2.1, -6.4 + float(i % 4) * 1.8, 4.1)
		_micro_shards.append({
			"node": inst,
			"mat": mat,
			"vel": vel,
			"spin": spin,
			"base_scale": base_scale,
		})


func _update_seam_materials() -> void:
	var seam_strength := 0.95
	if phase == Phase.SHATTER:
		seam_strength = lerpf(0.95, 0.38, clampf(elapsed / SHATTER_DURATION, 0.0, 1.0))
	elif phase == Phase.AFTERMATH:
		seam_strength = lerpf(0.38, 0.14, clampf(elapsed / AFTERMATH_DURATION, 0.0, 1.0))
	for mat in _seam_materials:
		mat.set_shader_parameter("visual_time", visual_time * 1.6)
		mat.set_shader_parameter("restored", seam_strength)


func _update_micro_shards(delta: float) -> void:
	if _micro_shards.is_empty():
		return
	var fade := 1.0
	if phase == Phase.SHATTER:
		fade = clampf(1.0 - elapsed / (SHATTER_DURATION + AFTERMATH_DURATION), 0.0, 1.0)
	elif phase == Phase.AFTERMATH:
		fade = clampf(0.26 * (1.0 - elapsed / AFTERMATH_DURATION), 0.0, 1.0)
	for entry in _micro_shards:
		var node := entry.node as MeshInstance3D
		if not is_instance_valid(node):
			continue
		var vel: Vector3 = entry.vel
		vel.y -= 9.8 * delta
		vel *= maxf(0.0, 1.0 - 0.7 * delta)
		entry.vel = vel
		node.position += vel * delta
		node.rotation += (entry.spin as Vector3) * delta
		node.scale = Vector3.ONE * (float(entry.base_scale) * lerpf(0.25, 1.0, fade))
		var mat := entry.mat as StandardMaterial3D
		if mat != null:
			mat.albedo_color.a = 0.94 * fade
			mat.emission_energy_multiplier = 0.28 * fade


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
	for piece in pieces:
		if is_instance_valid(piece):
			piece.queue_free()
	pieces.clear()
	_seam_materials.clear()
	_micro_shards.clear()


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
