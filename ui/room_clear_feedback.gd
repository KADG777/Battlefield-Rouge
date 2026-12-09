class_name RoomClearFeedback
extends ColorRect
## Full-screen Hades-style room-clear crystal impact feedback.
## Runs in unscaled time (ignore_time_scale = true) so the faceted octagonal
## shockwave and obsidian edge vignette progress cleanly across the HitStop hold,
## while still pausing cleanly if the user opens the pause menu.

const PULSE_SHADER := preload("res://ui/shaders/room_clear_pulse.gdshader")
const BASE_PULSE_DURATION := 0.56
const MINIBOSS_PULSE_DURATION := 0.68

var pulse_count := 0
var last_accent := Color(0.88, 0.68, 0.36)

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
	material = _mat
	hide()


func trigger(accent: Color, is_miniboss := false) -> void:
	pulse_count += 1
	last_accent = accent
	_ensure_material()
	_sync_aspect()
	if _tween != null:
		_tween.kill()
		_tween = null
	_playing = true
	var peak := 1.18 if is_miniboss else 0.96
	var duration := MINIBOSS_PULSE_DURATION if is_miniboss else BASE_PULSE_DURATION
	_mat.set_shader_parameter("accent_color", Vector3(accent.r, accent.g, accent.b))
	_mat.set_shader_parameter("progress", 0.0)
	_mat.set_shader_parameter("intensity", peak)
	show()
	_tween = create_tween()
	_tween.set_ignore_time_scale(true)
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_tween.tween_method(_set_progress, 0.0, 1.0, duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(_finish)


## Deterministic preview hook for native visual proof tests.
func set_preview_state(progress_value: float, accent: Color, intensity_value := 1.0) -> void:
	_ensure_material()
	_sync_aspect()
	if _tween != null:
		_tween.kill()
		_tween = null
	last_accent = accent
	_playing = intensity_value > 0.0 and progress_value > 0.0 and progress_value < 1.0
	_mat.set_shader_parameter("accent_color", Vector3(accent.r, accent.g, accent.b))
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
