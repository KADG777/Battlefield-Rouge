class_name SlothWave
extends Node3D
## Continuous refractive amber time-lag membrane with astrolabe clock ticks & suspended crystal dust.
## Replaces the 24 segmented boxes while preserving spawn(), lifetime, radius and expanding APIs.

var radius := 3.0
var lifetime := 0.45
var remaining := 0.45
var expanding := true
var _mat: ShaderMaterial
var _disc: MeshInstance3D


static func spawn(parent: Node, origin: Vector3, size: float, seconds := 0.45, grow := true) -> SlothWave:
	var wave := SlothWave.new()
	wave.name = "SlothTimeWave"
	wave.radius = size
	wave.lifetime = maxf(0.05, seconds)
	wave.remaining = wave.lifetime
	wave.expanding = grow
	parent.add_child(wave)
	wave.global_position = origin
	return wave


func _ready() -> void:
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var seed_val := fmod(absf(global_position.x * 3.3 + global_position.z * 5.9 + radius), 21.0)
	_disc = MeshInstance3D.new()
	_disc.mesh = BoonVfxStyle.ground_quad(radius * 1.44)
	_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SLOTH_STASIS, {
		"progress": 0.05 if expanding else 0.88,
		"fade": 1.0,
		"mode_dome": 0.0,
		"time_offset": seed_val,
		"amber_deep": Color(0.26, 0.11, 0.015, 1.0),
		"amber_gold": BoonPalette.COLORS[0],
		"glint_color": Color(1.0, 0.94, 0.72, 1.0),
		"intensity": 1.22 if not is_prism else 1.55,
	})
	_disc.material_override = _mat
	_disc.position.y = 0.03
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_disc)

	# Slow-motion suspended golden crystal dust cloud hovering above the wave plane.
	BoonVfxParticles.spawn_burst(
		self, Vector3(0.0, 0.12, 0.0), 16 if not is_prism else 24, lifetime * 1.1,
		radius * 0.32, radius * 0.85, 0.35, 1.15, 0.35, 0.044,
		Color(1.0, 0.93, 0.68, 0.90), BoonPalette.COLORS[0], 2.2 if not is_prism else 3.2,
		seed_val, radius * 0.25, 0.65, 1.2)
	_update_ring()


func _process(delta: float) -> void:
	remaining = maxf(0.0, remaining - delta)
	_update_ring()
	if remaining <= 0.0:
		queue_free()


func _update_ring() -> void:
	if _mat == null:
		return
	var progress := clampf(1.0 - remaining / maxf(lifetime, 0.01), 0.0, 1.0)
	var wave_p := progress if expanding else 0.86 + 0.04 * sin(progress * TAU * 1.5)
	var fade := smoothstep(1.0, 0.55, progress) * smoothstep(0.0, 0.08, progress) if expanding \
		else clampf(remaining / minf(0.45, lifetime * 0.35), 0.0, 1.0)
	_mat.set_shader_parameter("progress", wave_p)
	_mat.set_shader_parameter("fade", fade)
