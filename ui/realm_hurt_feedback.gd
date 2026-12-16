class_name RealmHurtFeedback
extends ColorRect
## Non-directional HP feedback. Fear's lost warnings must not hide actual harm.
## Natively fuses transient damage hits with sustained two-stage low-HP framing.
const BASE_ALPHA := 0.44
const DAMAGE_SCALE := 2.2
const MAX_ALPHA := 0.88
const FADE_SECONDS := 0.52
const MERGE_SECONDS := 0.06
const IMPACT_FLASH_SECONDS := 0.14
var health: Health
var combat_feedback: CombatFeedbackLayer
var reduced_motion := false
var impact_flash_strength := 0.0
var _left := 0.0
var _peak := 0.0
var _merged_damage := 0.0
var _merge_left := 0.0
var _hurt_alpha := 0.0
var _impact_left := 0.0
var _impact_peak := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(1, 1, 1, 0)
	var tint := ShaderMaterial.new()
	tint.shader = preload("res://ui/damage_vignette.gdshader")
	tint.set_shader_parameter("clear_radius", 0.52)
	tint.set_shader_parameter("edge_radius", 1.02)
	material = tint
	if is_instance_valid(health):
		health.damaged.connect(_on_damage)
		health.died.connect(_on_death)
	hide()

func _exit_tree() -> void:
	clear()

func clear() -> void:
	_left = 0.0
	_merge_left = 0.0
	_peak = 0.0
	_merged_damage = 0.0
	_hurt_alpha = 0.0
	_impact_left = 0.0
	_impact_peak = 0.0
	impact_flash_strength = 0.0
	color.a = 0.0
	visible = false
	_apply_shader_params(0.0, 0.0, 0.0, 0.0)

func _on_damage(amount: float, _part: Hitbox.BodyPart, _source: Node) -> void:
	if amount <= 0.0:
		return
	if _merge_left <= 0.0:
		_merged_damage = 0.0
		_merge_left = MERGE_SECONDS
	_merged_damage += amount
	var max_hp := maxf(health.max_health, 1.0)
	_peak = maxf(_hurt_alpha, clampf(BASE_ALPHA + DAMAGE_SCALE * _merged_damage / max_hp, BASE_ALPHA, MAX_ALPHA))
	_left = FADE_SECONDS
	_hurt_alpha = _peak
	var flash_scale := 0.48 if reduced_motion else 1.0
	_impact_peak = maxf(impact_flash_strength, clampf(0.58 + 1.65 * _merged_damage / max_hp, 0.58, 1.0) * flash_scale)
	_impact_left = IMPACT_FLASH_SECONDS
	impact_flash_strength = _impact_peak
	_sync_vignette()

func _on_death(_source: Node) -> void:
	clear()

func _process(delta: float) -> void:
	_merge_left = maxf(0.0, _merge_left - delta)
	_left = maxf(0.0, _left - delta)
	_hurt_alpha = _peak * pow(_left / FADE_SECONDS, 1.15) if _left > 0.0 else 0.0
	_impact_left = maxf(0.0, _impact_left - delta)
	impact_flash_strength = _impact_peak * pow(_impact_left / IMPACT_FLASH_SECONDS, 1.4) if _impact_left > 0.0 else 0.0
	_sync_vignette()

func _sync_vignette() -> void:
	var low_alpha := combat_feedback.low_health_alpha if is_instance_valid(combat_feedback) else 0.0
	var crit_blend := combat_feedback.low_hp_critical_blend if is_instance_valid(combat_feedback) else 0.0
	var pulse_t := combat_feedback.low_hp_pulse_time if is_instance_valid(combat_feedback) else 0.0
	var combined := LowHpState.blend_vignette_alpha(_hurt_alpha, low_alpha, MAX_ALPHA)
	color.a = combined
	visible = combined > 0.001 or impact_flash_strength > 0.001
	_apply_shader_params(low_alpha, crit_blend, pulse_t, impact_flash_strength)

func _apply_shader_params(low_alpha: float, crit_blend: float, pulse_t: float, impact: float) -> void:
	var mat := material as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter("low_hp_strength", low_alpha)
	mat.set_shader_parameter("critical_strength", crit_blend)
	mat.set_shader_parameter("pulse_time", pulse_t)
	mat.set_shader_parameter("impact_flash", impact)
	mat.set_shader_parameter("reduced_motion", 1.0 if reduced_motion else 0.0)
