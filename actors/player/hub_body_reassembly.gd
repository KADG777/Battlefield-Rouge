class_name HubBodyReassembly
extends Node3D
## Third-person post-death crystal reassembly in StasisHub, followed by a smooth
## camera transition back into the player's first-person eye view.

signal phase_changed(phase: int)
signal completed

enum Phase { IDLE, SCATTERED, CONVERGE, SOLIDIFY, CAMERA_RETURN, COMPLETE }

const KINTSUGI := preload("res://actors/player/shaders/kintsugi_gold.gdshader")
const REASSEMBLY_ACCENTS: Array[Color] = [
	Color(0.84, 0.68, 0.36, 1.0),
	Color(0.68, 0.78, 0.90, 1.0),
	Color(0.90, 0.76, 0.44, 1.0),
	Color(0.58, 0.72, 0.86, 1.0),
]

const SCATTERED_DURATION := 0.25
const CONVERGE_DURATION := 1.15
const SOLIDIFY_DURATION := 0.30
const CAMERA_RETURN_DURATION := 0.65
const CAMERA_FOV := 62.0
const DUST_SHARD_COUNT := 18

var phase: Phase = Phase.IDLE
var elapsed := 0.0
var visual_time := 0.0
var pieces: Array[MeshInstance3D] = []
var camera: Camera3D

var _player: Player
var _body: ProtagonistBody
var _focus := Vector3.ZERO
var _cam_start_pos := Vector3.ZERO
var _cam_converge_pos := Vector3.ZERO
var _cam_solid_xf := Transform3D.IDENTITY
var _cam_fps_xf := Transform3D.IDENTITY
var _cam_fps_fov := 75.0
var _origins: Array[Transform3D] = []
var _targets: Array[Transform3D] = []
var _piece_rests: Array[Transform3D] = []
var _scales: Array[Vector3] = []
var _staggers: Array[float] = []
var _seam_materials: Array[ShaderMaterial] = []
var _dust_shards: Array[Dictionary] = []
var _lights: Array[OmniLight3D] = []
var _flow_audio: AudioStreamPlayer
var _chime_audio: AudioStreamPlayer
var _head_restored := false
var _camera_override := false
var _camera_override_start := Vector3.ZERO
var _camera_override_converge := Vector3.ZERO
var _camera_start_basis := Basis.IDENTITY
var _camera_has_start_basis := false
var _cam_start_fov := CAMERA_FOV
var _grounded := false
var _ground_y := 0.0
var _ground_rest_transforms: Array[Transform3D] = []


func _init() -> void:
	name = "HubBodyReassembly"
	process_mode = Node.PROCESS_MODE_PAUSABLE


func is_active() -> bool:
	return phase != Phase.IDLE and phase != Phase.COMPLETE


## Continue an existing shot with a full camera handoff: in-combat revival passes
## the death shatter's final camera transform and fov, so the first reassembly
## frame is pixel-identical (same position, aim and fov) and the aim then eases
## onto the body during CONVERGE instead of snapping at the cut.
func set_camera_handoff(start_xf: Transform3D, converge_pos: Vector3, fov: float) -> void:
	_camera_override = true
	_camera_override_start = start_xf.origin
	_camera_override_converge = converge_pos
	_camera_start_basis = start_xf.basis.orthonormalized()
	_camera_has_start_basis = true
	_cam_start_fov = fov if fov > 1.0 else CAMERA_FOV


## Position-only variant kept for callers that only have the shot position.
func set_camera_framing(start_pos: Vector3, converge_pos: Vector3) -> void:
	_camera_override = true
	_camera_override_start = start_pos
	_camera_override_converge = converge_pos
	_camera_has_start_basis = false
	_cam_start_fov = CAMERA_FOV


## Grounded assembly (combat revival): shards rest scattered on the floor around
## the fallen body and are drawn upward into their sockets, reversing the death
## shatter's burst. Without it shards materialise floating mid-air, which is only
## right for an abyss plunge where the body shattered in mid-air.
func set_grounded_assembly(enabled: bool) -> void:
	_grounded = enabled


## Continue the death shatter's debris field: the revive path first replays the
## shatter's rigid-body burst, then hands over each fragment's final resting
## transform (same fragment order). The grounded reassembly starts from exactly
## those floor positions/orientations so the debris doesn't teleport elsewhere,
## and each shard rises into its own socket.
func set_ground_rest_transforms(rest: Array[Transform3D]) -> void:
	_ground_rest_transforms.clear()
	for xf in rest:
		_ground_rest_transforms.append(Transform3D(xf.basis.orthonormalized(), xf.origin))


func begin(target_player: Player) -> bool:
	if phase != Phase.IDLE or not is_instance_valid(target_player) or not target_player.is_inside_tree():
		return false
	_player = target_player
	_body = _player.get_node_or_null("ShadowBody") as ProtagonistBody
	if not is_instance_valid(_body) or not (_body.fracture is BodyFracture):
		return false

	_head_restored = false
	# Sample an upright resting stance: a death shatter pauses the body's
	# speed-driven leg blend, which would otherwise reassemble a mid-run pose.
	_body.settle_to_idle()
	_player.set_cinematic_locked(true)
	if is_instance_valid(_player.weapon):
		_player.weapon.hide()
	if is_instance_valid(_player.melee):
		_player.melee.hide()

	var crown := _player.get_node_or_null("CrownVoiceSystem")
	if is_instance_valid(crown) and crown.has_method("set_cinematic_hidden"):
		crown.call("set_cinematic_hidden", true)

	_body.set_third_person_visible(true)
	var fracture := _body.fracture as BodyFracture
	if is_instance_valid(fracture._skeleton):
		fracture._skeleton.force_update_all_bone_transforms()
	fracture._update_pose()
	_ground_y = _resolve_ground_y()
	_spawn_scattered_shards(fracture)
	_body.hide()

	_focus = _player.global_position + Vector3(0.0, 1.02, 0.0)
	_cam_fps_xf = _fps_view_target_xf()
	_cam_fps_fov = _player.base_fov
	if _camera_override:
		# Capture the handoff position verbatim: the shatter camera was already
		# validated against world geometry, and re-clipping could nudge it.
		_cam_start_pos = _camera_override_start
		_cam_converge_pos = _clip_camera_ray(_focus, _camera_override_converge)
	else:
		var forward := -_player.global_basis.z
		forward.y = 0.0
		forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
		var right := _player.global_basis.x
		right.y = 0.0
		right = right.normalized() if right.length_squared() > 0.0001 else Vector3.RIGHT

		# Frame the protagonist and surrounding StasisHub colonnade/altars from rear-right 3/4 view.
		_cam_start_pos = _clip_camera_ray(
			_focus,
			_focus - forward * 3.05 + right * 1.45 + Vector3(0.0, 0.62, 0.0)
		)
		_cam_converge_pos = _clip_camera_ray(
			_focus,
			_focus - forward * 2.35 + right * 0.98 + Vector3(0.0, 0.48, 0.0)
		)

	camera = Camera3D.new()
	camera.name = "HubReassemblyCamera"
	camera.near = 0.03
	camera.far = 18000.0
	camera.fov = _cam_start_fov
	if _camera_has_start_basis:
		camera.transform = Transform3D(_camera_start_basis, _cam_start_pos)
	else:
		camera.transform = _safe_look_at(_cam_start_pos, _focus)
	add_child(camera)
	camera.make_current()

	_spawn_lights()
	_spawn_dust_shards()

	_flow_audio = AudioStreamPlayer.new()
	_flow_audio.name = "ReassemblyFlowAudio"
	_flow_audio.volume_db = -14.0
	_flow_audio.stream = ClimaxSoundBank.get_sound(&"gold_flow")
	add_child(_flow_audio)
	_flow_audio.play()

	_chime_audio = AudioStreamPlayer.new()
	_chime_audio.name = "ReassemblyChimeAudio"
	_chime_audio.volume_db = -10.5
	_chime_audio.stream = ClimaxSoundBank.get_sound(&"piano", 587.3295)
	add_child(_chime_audio)

	_set_phase(Phase.SCATTERED)
	return true


func _set_phase(value: Phase) -> void:
	phase = value
	elapsed = 0.0
	phase_changed.emit(phase)


func _physics_process(delta: float) -> void:
	if phase == Phase.IDLE or phase == Phase.COMPLETE:
		return
	if not is_instance_valid(_player):
		_finish()
		return
	elapsed += delta
	visual_time += delta

	match phase:
		Phase.SCATTERED:
			var t := clampf(elapsed / SCATTERED_DURATION, 0.0, 1.0)
			_update_scattered_float(t)
			if _camera_has_start_basis:
				camera.global_transform = Transform3D(_camera_start_basis, _cam_start_pos)
			else:
				camera.global_transform = _safe_look_at(_cam_start_pos, _focus)
			if elapsed >= SCATTERED_DURATION:
				_set_phase(Phase.CONVERGE)
		Phase.CONVERGE:
			var t := clampf(elapsed / CONVERGE_DURATION, 0.0, 1.0)
			_update_converge(t)
			var cam_ease := smoothstep(0.0, 1.0, t)
			var cam_pos := _cam_start_pos.lerp(_cam_converge_pos, cam_ease)
			if _camera_has_start_basis:
				# Hold the death shatter's exact aim through the cut, then ease
				# the look direction onto the body as the camera glides closer.
				var aim_pos := _safe_look_at(cam_pos, _focus)
				var cam_basis := _camera_start_basis.slerp(aim_pos.basis, cam_ease)
				camera.global_transform = Transform3D(cam_basis, cam_pos)
			else:
				camera.global_transform = _safe_look_at(cam_pos, _focus)
			if elapsed >= CONVERGE_DURATION:
				_enter_solidify()
		Phase.SOLIDIFY:
			var t := clampf(elapsed / SOLIDIFY_DURATION, 0.0, 1.0)
			var settle_pos := _cam_converge_pos.lerp(_cam_converge_pos + (_focus - _cam_converge_pos).normalized() * 0.20, t)
			_cam_solid_xf = _safe_look_at(settle_pos, _focus)
			camera.global_transform = _cam_solid_xf
			for light in _lights:
				if is_instance_valid(light):
					light.light_energy = lerpf(1.35, 0.0, t)
			if elapsed >= SOLIDIFY_DURATION:
				_cam_fps_xf = _fps_view_target_xf()
				_set_phase(Phase.CAMERA_RETURN)
		Phase.CAMERA_RETURN:
			# Track the live eye target each frame: the head keeps its idle
			# micro-motion, so a target frozen at solidify end would leave a
			# sub-degree/sub-centimetre snap when first-person control returns.
			_cam_fps_xf = _fps_view_target_xf()
			var t := clampf(elapsed / CAMERA_RETURN_DURATION, 0.0, 1.0)
			var ease_t := smoothstep(0.0, 1.0, t)
			var cam_xf := _cam_solid_xf.interpolate_with(_cam_fps_xf, ease_t)
			# Small upward arc so the camera glides cleanly over the shoulder into eye level.
			cam_xf.origin.y += sin(ease_t * PI) * 0.14
			camera.global_transform = cam_xf
			camera.fov = lerpf(_cam_start_fov, _cam_fps_fov, ease_t)
			if t >= 0.78 and not _head_restored:
				_head_restored = true
				if is_instance_valid(_body):
					_body.set_third_person_visible(false)
			if elapsed >= CAMERA_RETURN_DURATION:
				_finish()


func _spawn_scattered_shards(fracture: BodyFracture) -> void:
	var skeleton := fracture._skeleton
	if not is_instance_valid(skeleton):
		return
	var base_y := _player.global_position.y

	for idx in fracture.fragments.size():
		var fragment: Dictionary = fracture.fragments[idx]
		var bone: int = fragment.bone
		var delta_xf := skeleton.get_bone_global_pose(bone) * skeleton.get_bone_global_rest(bone).affine_inverse()
		var world_xf: Transform3D = skeleton.global_transform * delta_xf * (fragment.rest as Transform3D)
		var shard_scale := world_xf.basis.get_scale()
		var target_xf := Transform3D(world_xf.basis.orthonormalized(), world_xf.origin)

		var rel_y := clampf((target_xf.origin.y - base_y) / 1.8, 0.0, 1.0)
		var angle := float(idx) * 2.39996 + rel_y * 1.4
		var origin_xf: Transform3D
		if _grounded:
			if idx < _ground_rest_transforms.size():
				# Continue the death shatter's debris field: reuse where this exact
				# fragment came to rest after the burst.
				var rest_xf := _ground_rest_transforms[idx]
				origin_xf = Transform3D(rest_xf.basis, rest_xf.origin)
			else:
				# Fallback (no handoff): lay each shard on the floor directly
				# outward from the body socket it belongs to.
				origin_xf = _grounded_rest_transform(idx, target_xf, shard_scale, fragment)
		else:
			var radius := 0.88 + float(idx % 6) * 0.22
			var scatter_height := clampf(target_xf.origin.y + 0.16 + sin(float(idx) * 1.3) * 0.42, base_y + 0.22, base_y + 2.30)
			var scatter_origin := Vector3(
				_player.global_position.x + cos(angle) * radius,
				scatter_height,
				_player.global_position.z + sin(angle) * radius
			)
			var scatter_basis := Basis.from_euler(Vector3(
				float(idx) * 1.13,
				float(idx) * 1.79,
				float(idx) * 0.87
			)).orthonormalized()
			origin_xf = Transform3D(scatter_basis, scatter_origin)

		var mesh := MeshInstance3D.new()
		mesh.mesh = fragment.original_mesh
		for shape_idx in mesh.get_blend_shape_count():
			mesh.set_blend_shape_value(shape_idx, (fragment.node as MeshInstance3D).get_blend_shape_value(shape_idx))
		var mat := KintsugiFlow.make_material(REASSEMBLY_ACCENTS[idx % REASSEMBLY_ACCENTS.size()], 0.15)
		mesh.material_override = mat
		mesh.transform = Transform3D(origin_xf.basis.scaled(shard_scale), origin_xf.origin)
		add_child(mesh)
		var rest_xf: Transform3D = fragment.rest
		mat.set_shader_parameter("rest_from_world", rest_xf * mesh.global_transform.affine_inverse())

		pieces.append(mesh)
		_origins.append(origin_xf)
		_targets.append(target_xf)
		_piece_rests.append(rest_xf)
		_scales.append(shard_scale)
		# Feet/legs lock in slightly earlier, torso and head snap cleanly at the climax.
		_staggers.append(rel_y * 0.24)
		_seam_materials.append(mat)


## Rest pose on the floor for a ground revival: each shard lies on the floor
## directly outward from the body socket it belongs to (its own part's azimuth,
## fanned slightly outward), so the converge phase lifts every piece straight
## up into the matching body part — the death shatter played in reverse.
func _grounded_rest_transform(idx: int, target_xf: Transform3D, shard_scale: Vector3, fragment: Dictionary) -> Transform3D:
	var socket := target_xf.origin - _player.global_position
	var socket_h := Vector3(socket.x, 0.0, socket.z)
	var dir_h: Vector3
	if socket_h.length() > 0.07:
		dir_h = socket_h.normalized()
	else:
		# Core pieces sit on the body axis: fan them out evenly around the feet.
		dir_h = Vector3(cos(float(idx) * 2.39996), 0.0, sin(float(idx) * 2.39996))
	# Small deterministic fan so neighbouring shards on the same limb don't
	# stack on one ray, while staying on their socket's side of the player.
	dir_h = dir_h.rotated(Vector3.UP, sin(float(idx) * 1.73) * 0.18).normalized()
	var spread := 0.24 + minf(socket_h.length(), 0.60) * 1.45 + float(idx % 5) * 0.085

	var landing := _player.global_position + dir_h * spread
	var landing_y := _ground_y
	var floor_found := false
	for _attempt in 6:
		var probe_y := _probe_floor_y(landing.x, landing.z, _ground_y)
		if not is_nan(probe_y):
			landing_y = probe_y
			floor_found = true
			break
		spread *= 0.72
		landing = _player.global_position + dir_h * spread
	if not floor_found:
		landing = _player.global_position + dir_h * 0.30
		landing_y = _ground_y

	# Lay the fragment flat using its own socket orientation (toppled onto its
	# side with only a slight tilt) so the shard that rises keeps the same
	# identity and turns upright into its socket.
	var topple := (Basis(Vector3.RIGHT, -PI * 0.5 + sin(float(idx) * 1.73) * 0.16)
		* Basis(Vector3.UP, cos(float(idx) * 1.37) * 0.22))
	var rest_basis := (target_xf.basis.orthonormalized() * topple).orthonormalized()

	# Rest exactly on the floor: find the fragment mesh's lowest corner in the
	# resting orientation.
	var mesh: Mesh = (fragment.node as MeshInstance3D).mesh
	var aabb := mesh.get_aabb() if mesh != null else AABB(Vector3(-0.05, -0.05, -0.05), Vector3(0.1, 0.1, 0.1))
	var lowest := INF
	for corner in 8:
		var local := aabb.position + Vector3(
			aabb.size.x * float(corner & 1),
			aabb.size.y * float((corner >> 1) & 1),
			aabb.size.z * float((corner >> 2) & 1)
		)
		var offset := rest_basis * (local * shard_scale)
		lowest = minf(lowest, offset.y)
	var resting_origin := Vector3(landing.x, landing_y - lowest + 0.004, landing.z)
	return Transform3D(rest_basis, resting_origin)


func _probe_floor_y(x: float, z: float, hint_y: float) -> float:
	var space := get_world_3d().direct_space_state if is_inside_tree() and get_world_3d() != null else null
	if space == null:
		return hint_y
	var query := PhysicsRayQueryParameters3D.create(
		Vector3(x, hint_y + 1.2, z),
		Vector3(x, hint_y - 1.4, z),
		CollisionLayers.WORLD
	)
	if is_instance_valid(_player):
		query.exclude = [_player.get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return NAN
	var hit_pos: Vector3 = hit.position
	return hit_pos.y


func _spawn_lights() -> void:
	var colors := [Color(0.92, 0.78, 0.48), Color(0.66, 0.78, 0.94)]
	for i in colors.size():
		var light := OmniLight3D.new()
		light.name = "ReassemblyLight_%d" % i
		light.light_color = colors[i]
		light.omni_range = 4.2
		light.light_energy = 0.8
		light.position = _focus + Vector3(cos(i * PI) * 1.4, 0.3, sin(i * PI) * 1.4)
		add_child(light)
		_lights.append(light)


func _spawn_dust_shards() -> void:
	var prism := _build_crystal_prism_mesh(0.028, 0.085)
	for i in DUST_SHARD_COUNT:
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.16, 0.19, 0.24, 0.90)
		mat.metallic = 0.40
		mat.roughness = 0.22
		mat.emission_enabled = true
		mat.emission = REASSEMBLY_ACCENTS[i % REASSEMBLY_ACCENTS.size()]
		mat.emission_energy_multiplier = 0.75

		var inst := MeshInstance3D.new()
		inst.mesh = prism
		inst.material_override = mat
		var angle := TAU * float(i) / float(DUST_SHARD_COUNT)
		var radius := 1.55 + float(i % 4) * 0.32
		var height := _player.global_position.y + 0.30 + float(i % 5) * 0.38
		if _grounded:
			radius = 0.52 + float(i % 4) * 0.26
			height = _ground_y + 0.045 + float(i % 5) * 0.03
		inst.position = Vector3(_player.global_position.x + cos(angle) * radius, height, _player.global_position.z + sin(angle) * radius)
		inst.rotation = Vector3(float(i) * 0.6, angle, float(i) * 0.4)
		add_child(inst)
		_dust_shards.append({
			"node": inst,
			"mat": mat,
			"angle": angle,
			"radius": radius,
			"height": height,
		})


func _update_scattered_float(t: float) -> void:
	for idx in pieces.size():
		var origin_xf := _origins[idx]
		if _grounded:
			# Resting on the floor while the gold seams kindle; no mid-air hovering.
			var tremble := sin(visual_time * 9.0 + float(idx) * 1.9) * 0.006 * t
			pieces[idx].global_transform = Transform3D(
				origin_xf.basis.scaled(_scales[idx]),
				origin_xf.origin + Vector3(tremble, 0.0, -tremble)
			)
		else:
			var hover := sin(visual_time * 3.8 + float(idx) * 0.7) * 0.05
			var spin := Basis.from_euler(Vector3(0.0, visual_time * 0.45, 0.0))
			var basis := (origin_xf.basis * spin).orthonormalized().scaled(_scales[idx])
			pieces[idx].global_transform = Transform3D(basis, origin_xf.origin + Vector3(0.0, hover, 0.0))
		_seam_materials[idx].set_shader_parameter("visual_time", visual_time)
		_seam_materials[idx].set_shader_parameter("restored", lerpf(0.15, 0.42, t))
		_seam_materials[idx].set_shader_parameter("rest_from_world", _piece_rests[idx] * pieces[idx].global_transform.affine_inverse())
	_update_dust(0.0)


func _update_converge(t: float) -> void:
	for idx in pieces.size():
		var start_t := _staggers[idx]
		var local_t := clampf((t - start_t) / maxf(1.0 - start_t, 0.001), 0.0, 1.0)
		var ease_t := smoothstep(0.0, 1.0, local_t)
		var origin_xf := _origins[idx]
		var target_xf := _targets[idx]
		var piece_origin := origin_xf.origin.lerp(target_xf.origin, ease_t)
		var swirl_angle := (1.0 - ease_t) * (0.06 if _grounded else 0.48)
		var offset := piece_origin - _focus
		offset = offset.rotated(Vector3.UP, swirl_angle)
		piece_origin = _focus + offset
		piece_origin.y += sin(ease_t * PI) * (0.10 if _grounded else 0.20)
		# Slerp the shard's own orientation from its resting pose to its socket so
		# ground shards visibly roll upright into the body part they belong to.
		var piece_basis := origin_xf.basis.slerp(target_xf.basis, ease_t).orthonormalized()
		pieces[idx].global_transform = Transform3D(piece_basis.scaled(_scales[idx]), piece_origin)
		_seam_materials[idx].set_shader_parameter("visual_time", visual_time * 1.4)
		_seam_materials[idx].set_shader_parameter("restored", lerpf(0.42, 1.0, ease_t))
		_seam_materials[idx].set_shader_parameter("rest_from_world", _piece_rests[idx] * pieces[idx].global_transform.affine_inverse())

	for i in _lights.size():
		var light := _lights[i]
		if not is_instance_valid(light):
			continue
		var angle := visual_time * 2.6 + float(i) * PI
		var radius := lerpf(1.6, 0.35, t)
		light.position = _focus + Vector3(cos(angle) * radius, lerpf(-0.35, 0.45, t), sin(angle) * radius)
		light.light_energy = lerpf(0.8, 1.45, t)

	_update_dust(t)


func _update_dust(progress: float) -> void:
	var ease_p := smoothstep(0.0, 1.0, progress)
	var fade := clampf(1.0 - ease_p * 0.85, 0.0, 1.0)
	for entry in _dust_shards:
		var node := entry.node as MeshInstance3D
		if not is_instance_valid(node):
			continue
		var angle := float(entry.angle) + visual_time * 0.9 + ease_p * 1.35
		var radius := lerpf(float(entry.radius), 0.18, ease_p)
		var y := lerpf(float(entry.height), _focus.y, ease_p)
		node.position = Vector3(_focus.x + cos(angle) * radius, y, _focus.z + sin(angle) * radius)
		node.rotation.y = -angle
		node.scale = Vector3.ONE * lerpf(1.0, 0.18, ease_p)
		var mat := entry.mat as StandardMaterial3D
		if mat != null:
			mat.albedo_color.a = 0.90 * fade
			mat.emission_energy_multiplier = 0.75 * fade


func _enter_solidify() -> void:
	if is_instance_valid(_player) and _player.get_meta("kintsugi_complete", false):
		BodyReassembly.apply_kintsugi(_player)
	if is_instance_valid(_body):
		_body.set_third_person_visible(true)
		_body.show()
	var keep_crown_hidden := is_instance_valid(_player) and bool(_player.get_meta("kintsugi_complete", false))
	var crown := _player.get_node_or_null("CrownVoiceSystem")
	if is_instance_valid(crown) and crown.has_method("set_cinematic_hidden"):
		crown.call("set_cinematic_hidden", keep_crown_hidden)
	for piece in pieces:
		if is_instance_valid(piece):
			piece.hide()
	for entry in _dust_shards:
		var node := entry.node as MeshInstance3D
		if is_instance_valid(node):
			node.hide()

	if is_instance_valid(_chime_audio) and is_inside_tree():
		_chime_audio.play()

	_set_phase(Phase.SOLIDIFY)


func _finish() -> void:
	if phase == Phase.COMPLETE:
		return
	_restore_player_state()
	_cleanup_visuals()
	_set_phase(Phase.COMPLETE)
	completed.emit()


func _restore_player_state() -> void:
	if is_instance_valid(_player) and _player.get_meta("kintsugi_complete", false) and is_instance_valid(_body):
		var fracture := _body.fracture as BodyFracture
		if not (_body.get_node_or_null("KintsugiFlow") is KintsugiFlow) or (fracture != null and fracture.fracture_level != 0):
			BodyReassembly.apply_kintsugi(_player)
	if is_instance_valid(_body):
		_body.set_third_person_visible(false)
		_body.show()
	if is_instance_valid(_player):
		var keep_crown_hidden := bool(_player.get_meta("kintsugi_complete", false))
		var crown := _player.get_node_or_null("CrownVoiceSystem")
		if is_instance_valid(crown) and crown.has_method("set_cinematic_hidden"):
			crown.call("set_cinematic_hidden", keep_crown_hidden)
		if is_instance_valid(_player.view_camera):
			_player.view_camera.fov = _player.base_fov
			_player.view_camera.transform = Transform3D.IDENTITY
			_player.view_camera.make_current()
		if _player.is_weapon_held() and is_instance_valid(_player.weapon):
			_player.weapon.show()
		# The death shatter and this reassembly both hid the melee blade; it is
		# part of the armed first-person view during combat, so bring it back or
		# melee swings stay invisible after a revival.
		if _player.combat_enabled and is_instance_valid(_player.melee):
			_player.melee.show()
		_player.set_cinematic_locked(false)


func _cleanup_visuals() -> void:
	if is_instance_valid(camera):
		camera.queue_free()
		camera = null
	for piece in pieces:
		if is_instance_valid(piece):
			piece.queue_free()
	pieces.clear()
	_piece_rests.clear()
	_seam_materials.clear()
	for entry in _dust_shards:
		var node := entry.node as MeshInstance3D
		if is_instance_valid(node):
			node.queue_free()
	_dust_shards.clear()
	for light in _lights:
		if is_instance_valid(light):
			light.queue_free()
	_lights.clear()


func _exit_tree() -> void:
	if is_instance_valid(_flow_audio):
		_flow_audio.stop()
	if is_instance_valid(_chime_audio):
		_chime_audio.stop()
	if phase != Phase.IDLE and phase != Phase.COMPLETE:
		_restore_player_state()
	_cleanup_visuals()


## Where the first-person view will actually be once _restore_player_state resets
## view_camera to an identity local transform (world = head/parent transform).
## Using this as the camera-return target makes the final handoff frame-identical
## even if the live view camera still carried a tiny residual local offset.
func _fps_view_target_xf() -> Transform3D:
	if is_instance_valid(_player) and is_instance_valid(_player.view_camera):
		var cam_parent := _player.view_camera.get_parent() as Node3D
		if cam_parent != null:
			return cam_parent.global_transform
		return _player.view_camera.global_transform
	return Transform3D.IDENTITY


func _resolve_ground_y() -> float:
	var space := get_world_3d().direct_space_state if is_inside_tree() and get_world_3d() != null else null
	if space != null:
		var origin := _player.global_position + Vector3(0.0, 0.35, 0.0)
		var query := PhysicsRayQueryParameters3D.create(origin, origin + Vector3(0.0, -1.8, 0.0), CollisionLayers.WORLD)
		query.exclude = [_player.get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			return (hit.position as Vector3).y
	return _player.global_position.y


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
			var safe_dist := maxf(origin.distance_to(hit_pos) - 0.28, 0.75)
			result_pos = origin + dir * safe_dist
	if is_instance_valid(_player):
		result_pos.y = maxf(result_pos.y, _player.global_position.y + 0.45)
	return result_pos


func _safe_look_at(origin: Vector3, target: Vector3) -> Transform3D:
	var to_target := target - origin
	if to_target.length_squared() < 0.0001:
		return Transform3D(Basis.IDENTITY, origin)
	var dir := to_target.normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	return Transform3D(Basis.IDENTITY, origin).looking_at(target, up)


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
