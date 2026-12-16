class_name RoomClearFeedback
extends ColorRect
## Full-screen Hades-style room-clear crystal impact feedback.
## Runs in linear unscaled time (ignore_time_scale = true) so shader hold_ratio
## aligns 1:1 with HitStop FREEZE_HOLD -> SLOWMO_RELEASE transitions across
## Normal Combat, Mini-boss, and Realm Boss clears.

enum Tier {
	COMBAT = 0,
	MINIBOSS = 1,
	BOSS = 2,
}

const PULSE_SHADER := preload("res://ui/shaders/room_clear_pulse.gdshader")
const BASE_PULSE_DURATION := 0.82
const MINIBOSS_PULSE_DURATION := 1.05
const BOSS_PULSE_DURATION := 1.42
const TIER_DEFAULTS := {
	Tier.COMBAT: {"duration": BASE_PULSE_DURATION, "hold_ratio": 0.42, "peak": 1.08},
	Tier.MINIBOSS: {"duration": MINIBOSS_PULSE_DURATION, "hold_ratio": 0.44, "peak": 1.28},
	Tier.BOSS: {"duration": BOSS_PULSE_DURATION, "hold_ratio": 0.45, "peak": 1.45},
}

var pulse_count := 0
var last_accent := Color(0.88, 0.68, 0.36)
var last_tier: Tier = Tier.COMBAT
var last_duration := 0.0
var last_hold_ratio := 0.0

var _mat: ShaderMaterial
var _tween: Tween
var _playing := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(1.0, 1.0, 1.0, 1.0)
	_mat = ShaderMaterial.new()
	_mat.shader = PULSE_SHADER
	_mat.set_shader_parameter("progress", 0.0)
	_mat.set_shader_parameter("intensity", 0.0)
	_mat.set_shader_parameter("hold_ratio", 0.42)
	_mat.set_shader_parameter("tier_level", 0.0)
	material = _mat
	hide()


func trigger(accent: Color, is_miniboss := false) -> void:
	trigger_tier(accent, Tier.MINIBOSS if is_miniboss else Tier.COMBAT)


func trigger_tier(
	accent: Color,
	tier: int,
	duration := -1.0,
	hold_ratio := -1.0,
	peak_intensity := -1.0
) -> void:
	var clamped_tier := clampi(tier, Tier.COMBAT, Tier.BOSS)
	var defaults: Dictionary = TIER_DEFAULTS.get(clamped_tier, TIER_DEFAULTS[Tier.COMBAT])
	var resolved_duration := duration if duration > 0.0 else float(defaults["duration"])
	var resolved_hold := clampf(hold_ratio if hold_ratio > 0.0 else float(defaults["hold_ratio"]), 0.15, 0.75)
	var resolved_peak := clampf(peak_intensity if peak_intensity > 0.0 else float(defaults["peak"]), 0.0, 1.5)

	pulse_count += 1
	last_accent = accent
	last_tier = clamped_tier as Tier
	last_duration = resolved_duration
	last_hold_ratio = resolved_hold
	_ensure_material()
	_sync_aspect()
	if _tween != null:
		_tween.kill()
		_tween = null
	_playing = true
	_mat.set_shader_parameter("accent_color", Vector3(accent.r, accent.g, accent.b))
	_mat.set_shader_parameter("hold_ratio", resolved_hold)
	_mat.set_shader_parameter("tier_level", float(clamped_tier))
	_mat.set_shader_parameter("progress", 0.0)
	_mat.set_shader_parameter("intensity", resolved_peak)
	show()
	_tween = create_tween()
	_tween.set_ignore_time_scale(true)
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_tween.tween_method(_set_progress, 0.0, 1.0, resolved_duration) \
		.set_trans(Tween.TRANS_LINEAR)
	_tween.tween_callback(_finish)


## Deterministic preview hook for native visual proof tests.
func set_preview_state(
	progress_value: float,
	accent: Color,
	intensity_value := 1.0,
	hold_ratio_value := 0.42,
	tier_value := 0
) -> void:
	_ensure_material()
	_sync_aspect()
	if _tween != null:
		_tween.kill()
		_tween = null
	var clamped_tier := clampi(tier_value, Tier.COMBAT, Tier.BOSS)
	last_accent = accent
	last_tier = clamped_tier as Tier
	last_hold_ratio = clampf(hold_ratio_value, 0.15, 0.75)
	_playing = intensity_value > 0.0 and progress_value > 0.0 and progress_value < 1.0
	_mat.set_shader_parameter("accent_color", Vector3(accent.r, accent.g, accent.b))
	_mat.set_shader_parameter("hold_ratio", last_hold_ratio)
	_mat.set_shader_parameter("tier_level", float(clamped_tier))
	_mat.set_shader_parameter("progress", clampf(progress_value, 0.0, 1.0))
	_mat.set_shader_parameter("intensity", maxf(intensity_value, 0.0))
	visible = intensity_value > 0.0


func cancel() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	_playing = false
	if _mat != null:
		_mat.set_shader_parameter("progress", 0.0)
		_mat.set_shader_parameter("intensity", 0.0)
	hide()


func is_playing() -> bool:
	return _playing


func _ensure_material() -> void:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = PULSE_SHADER
		material = _mat


func _sync_aspect() -> void:
	var rect := get_viewport_rect().size
	var ratio := rect.x / maxf(rect.y, 1.0) if rect.y > 0.0 else 1.7778
	_mat.set_shader_parameter("aspect_ratio", ratio)


func _set_progress(value: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter("progress", value)


func _finish() -> void:
	_playing = false
	if _mat != null:
		_mat.set_shader_parameter("intensity", 0.0)
		_mat.set_shader_parameter("progress", 0.0)
	hide()
