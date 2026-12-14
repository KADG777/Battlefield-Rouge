class_name SorrowCry
extends Node3D
## Expanding low abyssal ring aligned with WrathShockwave's jump/dash-dodgeable envelope.
const HIT_HEIGHT := 0.7
const HIT_LOWER_BOUND := -1.8
const OUTER_MARGIN := 0.5
const INNER_MARGIN := 0.8
const WAVE_BLUE := Color(0.06, 0.42, 0.95)

var source: Enemy
var target: Player
var effect_key: StringName
var damage := 0.0
var max_radius := 18.0
var speed := 12.0
var hit_height := HIT_HEIGHT
var effect_duration := 3.0
var reload_multiplier := 0.4
var cooldown_multiplier := 2.0
var radius := 0.0
var hit_player := false
var _resolved_player := false
var ring: MeshInstance3D
var audio: AudioStreamPlayer3D
var _wave_vfx: MeshInstance3D
var _wave_mat: ShaderMaterial
var _mist_vfx: MeshInstance3D
var _mist_mat: ShaderMaterial
static var _ring_mesh: TorusMesh
static var _voice_stream: AudioStreamWAV

static func prepare() -> void:
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.94
		_ring_mesh.outer_radius = 1.0
		_ring_mesh.rings = 48
		_ring_mesh.ring_segments = 4
	if _voice_stream == null:
		_voice_stream = _build_voice()

func _ready() -> void:
	prepare()
	# Preserve `ring` & its StandardMaterial3D contract for realm_balance_test while
	# hiding the legacy flat torus via transparency=1.0 and rendering the 3D fluid wave.
	ring = MeshInstance3D.new()
	ring.mesh = _ring_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = WAVE_BLUE
	mat.emission_enabled = true
	mat.emission = WAVE_BLUE
	mat.emission_energy_multiplier = 0.7
	ring.material_override = mat
	ring.transparency = 1.0
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.5
	add_child(ring)

	var surge := EnemyVfxStyle.preset_surge()
	_wave_vfx = MeshInstance3D.new()
	_wave_vfx.name = "AbyssalCryCurtain"
	_wave_vfx.mesh = EnemyVfxStyle.radial_wave_band_mesh(0.66 if surge < 0.5 else 0.54, PI, 64, 6)
	_wave_mat = EnemyVfxStyle.make_shockwave_material(
		1,
		WAVE_BLUE,
		Color(0.68, 0.94, 1.0),
		Color(0.008, 0.024, 0.055),
		0.33
	)
	_wave_mat.set_shader_parameter("wave_radius", 0.5)
	_wave_vfx.material_override = _wave_mat
	_wave_vfx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wave_vfx.position.y = -0.46
	ring.add_child(_wave_vfx)

	if surge >= 0.5:
		_mist_vfx = MeshInstance3D.new()
		_mist_vfx.name = "CryMistWake"
		_mist_vfx.mesh = EnemyVfxStyle.radial_wave_band_mesh(0.45, PI, 48, 3)
		_mist_mat = EnemyVfxStyle.make_shockwave_material(
			1,
			Color(0.10, 0.58, 0.96),
			Color(0.80, 0.96, 1.0),
			Color(0.006, 0.018, 0.042),
			0.81
		)
		_mist_mat.set_shader_parameter("preset_surge", 0.45)
		_mist_mat.set_shader_parameter("wave_radius", 0.5)
		_mist_vfx.material_override = _mist_mat
		_mist_vfx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mist_vfx.position.y = -0.46
		_mist_vfx.scale = Vector3(0.94, 0.78, 0.94)
		ring.add_child(_mist_vfx)

	audio = AudioStreamPlayer3D.new()
	audio.stream = _voice()
	audio.volume_db = -19
	audio.max_distance = 24
	add_child(audio)
	audio.play()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(source) or source.health.is_dead():
		queue_free()
		return
	if source.boon_stunned:
		return
	delta *= source.boon_time_scale
	if delta <= 0.0:
		return
	radius += delta * speed
	var r_scale := maxf(radius, 0.05)
	ring.scale = Vector3(r_scale, 1.0, r_scale)
	var prog := clampf(radius / maxf(max_radius, 0.01), 0.0, 1.0)
	if _wave_mat != null:
		_wave_mat.set_shader_parameter("wave_radius", r_scale)
		_wave_mat.set_shader_parameter("progress", prog)
	if _mist_mat != null:
		_mist_mat.set_shader_parameter("wave_radius", r_scale * 0.94)
		_mist_mat.set_shader_parameter("progress", prog)
	if is_instance_valid(target) and not _resolved_player:
		var offset := target.global_position - global_position
		var flat := Vector3(offset.x, 0.0, offset.z)
		var distance := flat.length()
		if distance <= radius + OUTER_MARGIN and distance >= radius - speed * delta - INNER_MARGIN \
				and offset.y < hit_height and offset.y > HIT_LOWER_BOUND:
			var ray := PhysicsRayQueryParameters3D.create(
				global_position + Vector3.UP * 0.4,
				target.global_position + Vector3.UP * 0.4,
				CollisionLayers.WORLD
			)
			if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				_resolve_player_contact()
	if radius > max_radius:
		queue_free()

func _is_target_invulnerable() -> bool:
	if not is_instance_valid(target) or not is_instance_valid(target.health):
		return false
	var hp := target.health
	return hp.dash_invulnerable or hp.revival_invulnerable or (hp.invulnerable and not hp.unbuffered)

func _resolve_player_contact() -> void:
	_resolved_player = true
	var hp := target.health if is_instance_valid(target.health) else null
	if hp != null and hp.is_dead():
		return
	if _is_target_invulnerable():
		if damage > 0.0 and hp != null:
			hp.apply_damage(damage, Hitbox.BodyPart.BODY, source, {"tag": &"sorrow_cry"})
		return
	hit_player = true
	target.set_realm_effect(effect_key, {
		"owner": source,
		"duration": effect_duration,
		"reload_multiplier": reload_multiplier,
		"cooldown_multiplier": cooldown_multiplier,
		"monochrome": 1.0,
	})
	if damage > 0.0 and hp != null and not hp.is_dead():
		hp.apply_damage(damage, Hitbox.BodyPart.BODY, source, {"tag": &"sorrow_cry"})

func _voice() -> AudioStreamWAV:
	if _voice_stream == null:
		_voice_stream = _build_voice()
	return _voice_stream

static func _build_voice() -> AudioStreamWAV:
	var data := PackedByteArray()
	var rate := 22050
	data.resize(rate*2)
	for i in rate:
		var t := float(i)/rate
		var value := (sin(TAU*(280*t-40*t*t))+sin(TAU*423*t)*0.35)*sin(PI*t)*0.15
		data.encode_s16(i*2,int(value*32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav

func _exit_tree() -> void:
	if is_instance_valid(audio):
		audio.stop()
		audio.stream = null
