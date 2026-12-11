class_name BaseMindPulseVfx
extends Node3D
## Anti-plastic neutral obsidian-crystal annular shockwave for Base Mind Pulse.
## Exclusively reuses BoonVfxStyle shaders (screen-space refraction, Voronoi caustics,
## raised faceted crest ring, crystal shard particles) and lifts above opaque water
## surfaces via BoonVfxStyle.surface_y().

const OBSIDIAN_DEEP := Color(0.032, 0.038, 0.055, 1.0)
const QUARTZ_MID := Color(0.54, 0.62, 0.76, 1.0)
const SILVER_RIM := Color(0.90, 0.94, 1.0, 1.0)
const INNER_SLATE := Color(0.42, 0.49, 0.63, 1.0)

static var _cast_sound: AudioStreamWAV

var radius := 4.5
var lifetime := 0.56
var remaining := 0.56
var play_sound := true

var _ripple_mat: ShaderMaterial
var _crest_mat: ShaderMaterial
var _halo_mat: ShaderMaterial
var _crest_node: MeshInstance3D
var _halo_node: MeshInstance3D
var _audio: AudioStreamPlayer


static func spawn(parent: Node, origin: Vector3, wave_radius := 4.5, with_sound := true) -> BaseMindPulseVfx:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var vfx := BaseMindPulseVfx.new()
	vfx.name = "BaseMindPulseVfx"
	vfx.radius = maxf(0.5, wave_radius)
	vfx.play_sound = with_sound
	parent.add_child(vfx)
	var lifted_y := BoonVfxStyle.surface_y(parent, origin, 0.05)
	vfx.global_position = Vector3(origin.x, lifted_y, origin.z)
	return vfx


func _ready() -> void:
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var seed_val := fmod(absf(global_position.x * 3.1 + global_position.z * 5.7 + radius), 23.0)

	# 1. Ground refractive obsidian-crystal annular ripple (screen-space distortion + caustics).
	var ground := MeshInstance3D.new()
	ground.name = "ObsidianRippleDisc"
	ground.mesh = BoonVfxStyle.ground_quad(radius * 1.46)
	_ripple_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_RIPPLE, {
		"progress": 0.04,
		"time_offset": seed_val,
		"deep_color": OBSIDIAN_DEEP,
		"crest_color": QUARTZ_MID,
		"foam_color": SILVER_RIM,
		"refraction_strength": 0.028 if not is_prism else 0.036,
		"intensity": 1.18 if not is_prism else 1.42,
	})
	ground.material_override = _ripple_mat
	ground.position.y = 0.04
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)

	# 2. Raised 3D faceted crystalline shockwave crest ring (visible at FPS eye level).
	_crest_node = MeshInstance3D.new()
	_crest_node.name = "ObsidianCrystalCrest"
	_crest_node.mesh = BoonVfxStyle.breaking_crest_ring_mesh(radius * 0.92, 0.64, 48)
	_crest_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_CREST, {
		"progress": 0.02,
		"is_fan": 0.0,
		"time_offset": seed_val,
		"deep_color": OBSIDIAN_DEEP,
		"mid_color": QUARTZ_MID,
		"crest_silver": SILVER_RIM,
		"curl_strength": 0.09,
		"intensity": 1.15 if not is_prism else 1.38,
	})
	_crest_node.material_override = _crest_mat
	_crest_node.position.y = 0.04
	_crest_node.scale = Vector3(0.16, 0.45, 0.16)
	_crest_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_crest_node)

	# 3. Inner concentric obsidian caustic ring for crisp cast origin punch.
	_halo_node = MeshInstance3D.new()
	_halo_node.name = "ObsidianCausticHalo"
	_halo_node.mesh = BoonVfxStyle.ground_quad(radius * 0.88)
	_halo_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_DUAL_VORTEX, {
		"progress": 0.05,
		"fade": 0.92,
		"mode_pillar": 0.0,
		"time_offset": seed_val,
		"color_a": INNER_SLATE,
		"color_b": SILVER_RIM,
		"intensity": 1.12 if not is_prism else 1.35,
	})
	_halo_node.material_override = _halo_mat
	_halo_node.position.y = 0.06
	_halo_node.scale = Vector3(0.22, 1.0, 0.22)
	_halo_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo_node)

	# 4. Faceted obsidian-silver crystal slivers bursting along the annular wave front.
	BoonVfxParticles.spawn_burst(
		self, Vector3(0.0, 0.24, 0.0), 18 if not is_prism else 26, lifetime * 0.95,
		radius * 1.15, radius * 2.25, 0.85, 2.15, 7.2, 0.058,
		SILVER_RIM, QUARTZ_MID, 2.0 if not is_prism else 2.8,
		seed_val, radius * 0.22, 0.35, 1.4)

	if play_sound:
		_audio = AudioStreamPlayer.new()
		_audio.stream = _pulse_sound()
		_audio.volume_db = -10.5
		add_child(_audio)
		_audio.play()

	_sync_progress(0.02)


func _process(delta: float) -> void:
	remaining = maxf(0.0, remaining - delta)
	var progress := clampf(1.0 - remaining / maxf(lifetime, 0.01), 0.0, 1.0)
	_sync_progress(progress)
	if remaining <= 0.0:
		queue_free()


func _sync_progress(progress: float) -> void:
	var eased := 1.0 - pow(1.0 - progress, 2.6)
	if _ripple_mat != null:
		_ripple_mat.set_shader_parameter("progress", progress)
	if _crest_mat != null:
		_crest_mat.set_shader_parameter("progress", progress)
	if is_instance_valid(_crest_node):
		var ring_scale := lerpf(0.18, 1.05, eased)
		var height_scale := lerpf(0.55, 1.15, sin(clampf(progress, 0.0, 1.0) * PI))
		_crest_node.scale = Vector3(ring_scale, maxf(0.12, height_scale), ring_scale)
	if _halo_mat != null:
		_halo_mat.set_shader_parameter("progress", progress)
		_halo_mat.set_shader_parameter("fade", smoothstep(0.75, 0.08, progress) * 0.90)
	if is_instance_valid(_halo_node):
		var halo_scale := lerpf(0.24, 1.02, eased)
		_halo_node.scale = Vector3(halo_scale, 1.0, halo_scale)


func _exit_tree() -> void:
	if is_instance_valid(_audio):
		_audio.stop()
		_audio.stream = null


static func _pulse_sound() -> AudioStreamWAV:
	if _cast_sound != null:
		return _cast_sound
	const RATE := 22050
	const SAMPLES := 7938 # ~0.36s crisp crystalline shockwave
	var pcm := PackedByteArray()
	pcm.resize(SAMPLES * 2)
	var phase_low := 0.0
	for i in SAMPLES:
		var t := float(i) / float(RATE)
		# Crisp pitch-dropping sub-bass impact + metallic quartz resonance shimmer.
		var freq_low := lerpf(152.0, 56.0, clampf(t / 0.24, 0.0, 1.0))
		phase_low += TAU * freq_low / float(RATE)
		var sub := sin(phase_low) * exp(-t * 9.5) * 0.62
		var crystal := (sin(TAU * 528.0 * t) * 0.24 + sin(TAU * 1056.0 * t) * 0.14 + sin(TAU * 1584.0 * t) * 0.08) * exp(-t * 14.0)
		var snap := sin(TAU * 2240.0 * t) * exp(-t * 48.0) * 0.20
		var env_in := minf(1.0, t / 0.004)
		var env_out := smoothstep(0.36, 0.30, t)
		var sample := clampf((sub + crystal + snap) * env_in * env_out, -1.0, 1.0)
		pcm.encode_s16(i * 2, int(sample * 24000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	_cast_sound = stream
	return _cast_sound
