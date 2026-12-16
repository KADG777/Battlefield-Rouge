class_name RoomClearFeedback
extends ColorRect
## Full-screen cinematic stage-clear post-processing layer (desaturation, radial motion
## blur, peripheral optical defocus, subtle edge chromatic aberration, obsidian vignette,
## and a restrained octagonal crystal rim).
## Mounts after CrystalBackBufferCopy and BEFORE HUD chrome in RealmHud so it transforms
## the 3D battlefield while keeping HUD text, minimap, and crosshair crisp.
## Runs in unscaled time aligned to HitStop's 3-stage curve (FREEZE_HOLD -> SLOWMO_DRAG -> SLOWMO_RELEASE).

enum Tier {
	COMBAT = 0,
	MINIBOSS = 1,
	BOSS = 2,
}

const PULSE_SHADER := preload("res://ui/shaders/room_clear_pulse.gdshader")
const BASE_PULSE_DURATION := 0.95
const MINIBOSS_PULSE_DURATION := 1.24
const BOSS_PULSE_DURATION := 1.62
const TIER_DEFAULTS := {
	Tier.COMBAT: {
		"duration": BASE_PULSE_DURATION,
		"hold_ratio": 0.19,
		"slowmo_ratio": 0.66,
		"peak": 1.05,
		"desaturate": 0.80,
		"radial_blur": 0.68,
		"defocus": 0.66,
		"chromatic_aberration": 0.56,
		"vignette": 0.68,
	},
	Tier.MINIBOSS: {
		"duration": MINIBOSS_PULSE_DURATION,
		"hold_ratio": 0.19,
		"slowmo_ratio": 0.69,
		"peak": 1.22,
		"desaturate": 0.88,
		"radial_blur": 0.84,
		"defocus": 0.82,
		"chromatic_aberration": 0.78,
		"vignette": 0.82,
	},
	Tier.BOSS: {
		"duration": BOSS_PULSE_DURATION,
		"hold_ratio": 0.20,
		"slowmo_ratio": 0.72,
		"peak": 1.40,
		"desaturate": 0.95,
		"radial_blur": 1.00,
		"defocus": 0.96,
		"chromatic_aberration": 1.00,
		"vignette": 0.94,
	},
}

const EFFECT_UNIFORMS: Array[StringName] = [
	&"desaturate",
	&"radial_blur",
	&"defocus",
	&"chromatic_aberration",
	&"vignette",
]

var pulse_count := 0
var last_accent := Color(0.88, 0.68, 0.36)
var last_tier: Tier = Tier.COMBAT
var last_duration := 0.0
var last_hold_ratio := 0.19
var last_slowmo_ratio := 0.66
var reduced_motion := false:
	set(value):
		reduced_motion = value
		if _playing and _mat != null:
			_apply_progress_envelopes(_current_progress)

var _mat: ShaderMaterial
var _tween: Tween
var _playing := false
var _current_progress := 0.0
var _active_peak := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(1.0, 1.0, 1.0, 1.0)
	_ensure_material()
	_zero_shader_parameters()
	hide()


func _process(_delta: float) -> void:
	if _playing and is_inside_tree() and get_tree().paused:
		cancel()


func _exit_tree() -> void:
	cancel()


func trigger(accent: Color, is_miniboss := false) -> void:
	trigger_tier(accent, Tier.MINIBOSS if is_miniboss else Tier.COMBAT)


func trigger_tier(
	accent: Color,
	tier: int,
	duration := -1.0,
	hold_ratio := -1.0,
	peak_intensity := -1.0,
	slowmo_ratio := -1.0
) -> void:
	var clamped_tier := clampi(tier, Tier.COMBAT, Tier.BOSS)
	var defaults: Dictionary = TIER_DEFAULTS.get(clamped_tier, TIER_DEFAULTS[Tier.COMBAT])
	var resolved_duration := duration if duration > 0.0 else float(defaults["duration"])
	var resolved_hold := clampf(hold_ratio if hold_ratio > 0.0 else float(defaults["hold_ratio"]), 0.10, 0.75)
	var default_slowmo := float(defaults["slowmo_ratio"])
	var resolved_slowmo := clampf(
		slowmo_ratio if slowmo_ratio > 0.0 else maxf(default_slowmo, resolved_hold + 0.12),
		resolved_hold + 0.05,
		0.92
	)
	var resolved_peak := clampf(peak_intensity if peak_intensity > 0.0 else float(defaults["peak"]), 0.0, 1.5)

	pulse_count += 1
	last_accent = accent
	last_tier = clamped_tier as Tier
	last_duration = resolved_duration
	last_hold_ratio = resolved_hold
	last_slowmo_ratio = resolved_slowmo
	_active_peak = resolved_peak
	_ensure_material()
	_sync_aspect()
	if _tween != null:
		_tween.kill()
		_tween = null
	_playing = true
	_current_progress = 0.0
	_mat.set_shader_parameter("accent_color", Vector3(accent.r, accent.g, accent.b))
	_mat.set_shader_parameter("hold_ratio", resolved_hold)
	_mat.set_shader_parameter("slowmo_ratio", resolved_slowmo)
	_mat.set_shader_parameter("tier_level", float(clamped_tier))
	_mat.set_shader_parameter("intensity", resolved_peak)
	# Prime frame-0 punch so even single-frame reads see the impact onset immediately.
	_apply_progress_envelopes(0.04)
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
	hold_ratio_value := -1.0,
	tier_value := 0,
	slowmo_ratio_value := -1.0
) -> void:
	_ensure_material()
	_sync_aspect()
	if _tween != null:
		_tween.kill()
		_tween = null
	var clamped_tier := clampi(tier_value, Tier.COMBAT, Tier.BOSS)
	var defaults: Dictionary = TIER_DEFAULTS.get(clamped_tier, TIER_DEFAULTS[Tier.COMBAT])
	last_accent = accent
	last_tier = clamped_tier as Tier
	last_hold_ratio = clampf(hold_ratio_value if hold_ratio_value > 0.0 else float(defaults["hold_ratio"]), 0.10, 0.75)
	last_slowmo_ratio = clampf(
		slowmo_ratio_value if slowmo_ratio_value > 0.0 else float(defaults["slowmo_ratio"]),
		last_hold_ratio + 0.05,
		0.92
	)
	_active_peak = maxf(intensity_value, 0.0)
	_current_progress = clampf(progress_value, 0.0, 1.0)
	_playing = _active_peak > 0.0 and _current_progress > 0.0 and _current_progress < 1.0
	_mat.set_shader_parameter("accent_color", Vector3(accent.r, accent.g, accent.b))
	_mat.set_shader_parameter("hold_ratio", last_hold_ratio)
	_mat.set_shader_parameter("slowmo_ratio", last_slowmo_ratio)
	_mat.set_shader_parameter("tier_level", float(clamped_tier))
	if _active_peak <= 0.0 or _current_progress <= 0.0 or _current_progress >= 1.0:
		_zero_shader_parameters()
		hide()
		return
	_mat.set_shader_parameter("intensity", _active_peak)
	_apply_progress_envelopes(_current_progress)
	show()


func cancel() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	_playing = false
	_current_progress = 0.0
	_zero_shader_parameters()
	hide()


func is_playing() -> bool:
	return _playing


func get_effect_uniform(param_name: StringName) -> float:
	if _mat == null:
		return 0.0
	var val: Variant = _mat.get_shader_parameter(param_name)
	return float(val) if val != null else 0.0


func _ensure_material() -> void:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = PULSE_SHADER
		material = _mat


func _zero_shader_parameters() -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("progress", 0.0)
	_mat.set_shader_parameter("intensity", 0.0)
	for uniform_name in EFFECT_UNIFORMS:
		_mat.set_shader_parameter(uniform_name, 0.0)


func _sync_aspect() -> void:
	var rect := get_viewport_rect().size
	var ratio := rect.x / maxf(rect.y, 1.0) if rect.y > 0.0 else 1.7778
	_mat.set_shader_parameter("aspect_ratio", ratio)


func _set_progress(value: float) -> void:
	_current_progress = clampf(value, 0.0, 1.0)
	if _mat == null:
		return
	_apply_progress_envelopes(_current_progress)


func _apply_progress_envelopes(p: float) -> void:
	var defaults: Dictionary = TIER_DEFAULTS.get(last_tier, TIER_DEFAULTS[Tier.COMBAT])
	var hr := last_hold_ratio
	var sr := last_slowmo_ratio
	var attack := smoothstep(0.0, 0.04, p) if p > 0.0 else 0.0
	var release_t := clampf((p - sr) / maxf(1.0 - sr, 0.001), 0.0, 1.0)
	var snap_decay := pow(1.0 - release_t, 2.0) if p >= sr else 1.0
	var drag_t := clampf((p - hr) / maxf(sr - hr, 0.001), 0.0, 1.0) if p >= hr else 0.0

	# Envelopes stay taut through FREEZE_HOLD, drift slightly across SLOWMO_DRAG, then snap clean on release.
	var desat_env := attack * lerpf(1.0, 0.90, drag_t) * snap_decay
	var radial_env := attack * lerpf(1.0, 0.64, drag_t) * snap_decay
	var defocus_env := attack * lerpf(1.0, 0.80, drag_t) * snap_decay
	var ca_env := attack * lerpf(1.0, 0.48, drag_t) * snap_decay
	var vig_env := attack * lerpf(1.0, 0.84, drag_t) * snap_decay

	var intensity_scale := clampf(_active_peak / maxf(float(defaults["peak"]), 0.001), 0.0, 1.25)
	var desat_peak := float(defaults["desaturate"]) * (0.90 if reduced_motion else 1.0)
	var radial_peak := float(defaults["radial_blur"]) * (0.12 if reduced_motion else 1.0)
	var defocus_peak := float(defaults["defocus"]) * (0.25 if reduced_motion else 1.0)
	var ca_peak := float(defaults["chromatic_aberration"]) * (0.15 if reduced_motion else 1.0)
	var vig_peak := float(defaults["vignette"]) * (0.70 if reduced_motion else 1.0)

	_mat.set_shader_parameter("progress", p)
	_mat.set_shader_parameter("intensity", _active_peak * snap_decay)
	_mat.set_shader_parameter("desaturate", clampf(desat_peak * desat_env * intensity_scale, 0.0, 1.0))
	_mat.set_shader_parameter("radial_blur", clampf(radial_peak * radial_env * intensity_scale, 0.0, 1.0))
	_mat.set_shader_parameter("defocus", clampf(defocus_peak * defocus_env * intensity_scale, 0.0, 1.0))
	_mat.set_shader_parameter("chromatic_aberration", clampf(ca_peak * ca_env * intensity_scale, 0.0, 1.0))
	_mat.set_shader_parameter("vignette", clampf(vig_peak * vig_env * intensity_scale, 0.0, 1.0))


func _finish() -> void:
	_playing = false
	_current_progress = 0.0
	_zero_shader_parameters()
	hide()
