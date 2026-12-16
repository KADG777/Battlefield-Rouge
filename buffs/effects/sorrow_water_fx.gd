class_name SorrowWaterFx
extends MeshInstance3D
## Organic wet-stone obsidian water puddle & refractive hydro-lance streak.

var remaining := 1.0
var lifetime := 1.0
var _shader_mat: ShaderMaterial
var _is_streak := false
var _seed := 0.0
var _alpha_scale := 1.0


static func pool(parent: Node, origin: Vector3, radius: float, seconds: float,
		alpha_scale := 1.0, ground_normal := Vector3.UP) -> SorrowWaterFx:
	var effect := SorrowWaterFx.new()
	effect.name = "SorrowWaterPool"
	effect.remaining = maxf(0.08, seconds)
	effect.lifetime = effect.remaining
	effect._is_streak = false
	effect._alpha_scale = clampf(alpha_scale, 0.15, 1.2)
	var visual_r := clampf(radius, 0.45, 3.6)
	effect._seed = fmod(absf(origin.x * 4.3 + origin.z * 7.1 + visual_r), 23.0)
	effect.mesh = BoonVfxStyle.ground_quad(visual_r * 1.28)
	parent.add_child(effect)
	var pool_y := BoonVfxStyle.surface_y(parent, origin + Vector3.UP * 0.025, 0.022)
	effect.global_position = Vector3(origin.x, pool_y, origin.z)
	BoonVfxStyle.orient_to_normal(effect, ground_normal)
	return effect


static func streak(parent: Node, origin: Vector3, target: Vector3) -> SorrowWaterFx:
	var effect := SorrowWaterFx.new()
	effect.name = "SorrowWaterStreak"
	effect.remaining = 0.16
	effect.lifetime = 0.16
	effect._is_streak = true
	effect._seed = fmod(absf(origin.x * 5.1 + target.z * 3.7), 19.0)
	var dist := maxf(0.15, origin.distance_to(target))
	effect.mesh = BoonVfxStyle.faceted_crystal_mesh(0.055, dist, 6, false, 0.35)
	parent.add_child(effect)
	effect.global_position = (origin + target) * 0.5
	if origin.distance_squared_to(target) > 0.001:
		effect.look_at(target, Vector3.UP if absf((target - origin).normalized().y) < 0.99 else Vector3.FORWARD)
	return effect


func _ready() -> void:
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	if _is_streak:
		_shader_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_CRYSTAL_PROJ, {
			"time_offset": _seed,
			"obsidian_color": Color(0.015, 0.06, 0.14, 1.0),
			"vein_color": ErosionStatus.CYAN,
			"rim_color": Color(0.84, 0.97, 1.0, 1.0),
			"vein_scale": 6.5,
			"vein_width": 0.36,
			"emission_strength": 2.6 if not is_prism else 3.5,
		})
	else:
		_shader_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_POOL, {
			"fade": 1.0,
			"seed_offset": _seed,
			"pool_deep": Color(0.010, 0.085, 0.18, 1.0),
			"pool_caustic": ErosionStatus.CYAN,
			"intensity": 0.96 if not is_prism else 1.18,
			"alpha_scale": _alpha_scale,
		})
	material_override = _shader_mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(delta: float) -> void:
	remaining -= delta
	var frac := clampf(remaining / maxf(lifetime, 0.01), 0.0, 1.0)
	if _shader_mat != null:
		if _is_streak:
			_shader_mat.set_shader_parameter("dissolve", clampf(1.0 - frac, 0.0, 0.98))
		else:
			var elapsed_frac := 1.0 - frac
			var fade_in := clampf(elapsed_frac * 9.0, 0.0, 1.0)
			var fade_out := clampf(pow(frac, 0.72), 0.0, 1.0)
			_shader_mat.set_shader_parameter("fade", fade_in * fade_out)
	if remaining <= 0.0:
		queue_free()
