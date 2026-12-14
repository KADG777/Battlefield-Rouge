class_name LowHpState
extends RefCounted
## Single source of truth for the two-stage low-HP state machine (WARNING / CRITICAL),
## hysteresis, smooth envelope fade, breathing pulse, heartbeat scheduling, and
## screen-like vignette alpha blending. UI-only, holds no gameplay state, uses no RNG.

enum Tier { NONE = 0, WARNING = 1, CRITICAL = 2 }

const WARNING_ENTER := 0.35
const WARNING_EXIT := 0.38
const CRITICAL_ENTER := 0.20
const CRITICAL_EXIT := 0.24
const _EPS := 0.00001

const ENVELOPE_ENTER_FLOOR := 0.85
const ENVELOPE_RISE_RATE := 4.5
const ENVELOPE_FALL_RATE := 3.2
const CRITICAL_RISE_RATE := 8.0
const CRITICAL_FALL_RATE := 4.5

var tier: Tier = Tier.NONE
var envelope: float = 0.0
var critical_blend: float = 0.0
var pulse_phase: float = 0.0
var pulse_time: float = 0.0
var vignette_alpha: float = 0.0
var heartbeat_left: float = 0.0
var heartbeat_volume_db: float = -16.0
var heartbeat_pitch: float = 0.94

var _last_target_alpha: float = 0.0


static func evaluate_tier(current_hp: float, max_hp: float, previous_tier: Tier = Tier.NONE) -> Tier:
	if current_hp <= 0.0 or max_hp <= 0.0:
		return Tier.NONE
	var fraction := current_hp / maxf(max_hp, 1.0)
	if fraction <= CRITICAL_ENTER + _EPS:
		return Tier.CRITICAL
	if previous_tier == Tier.CRITICAL and fraction <= CRITICAL_EXIT + _EPS:
		return Tier.CRITICAL
	if fraction <= WARNING_ENTER + _EPS:
		return Tier.WARNING
	if previous_tier != Tier.NONE and fraction <= WARNING_EXIT + _EPS:
		return Tier.WARNING
	return Tier.NONE


static func blend_vignette_alpha(hurt_alpha: float, low_hp_alpha: float, max_alpha: float) -> float:
	var h := clampf(hurt_alpha, 0.0, 1.0)
	var l := clampf(low_hp_alpha, 0.0, 1.0)
	return clampf(1.0 - (1.0 - h) * (1.0 - l), 0.0, max_alpha)


func reset() -> void:
	tier = Tier.NONE
	envelope = 0.0
	critical_blend = 0.0
	pulse_phase = 0.0
	pulse_time = 0.0
	vignette_alpha = 0.0
	heartbeat_left = 0.0
	heartbeat_volume_db = -16.0
	heartbeat_pitch = 0.94
	_last_target_alpha = 0.0


func step(current_hp: float, max_hp: float, delta: float, suppressed := false, reduced_motion := false) -> Dictionary:
	if current_hp <= 0.0 or max_hp <= 0.0:
		reset()
		return {
			"trigger_heartbeat": false,
			"stop_heartbeat": true,
			"heartbeat_db": -40.0,
			"heartbeat_pitch": 1.0,
		}

	var dt := maxf(delta, 0.0)
	var prev_tier := tier
	var next_tier := Tier.NONE if suppressed else evaluate_tier(current_hp, max_hp, tier)
	tier = next_tier
	var active := tier != Tier.NONE

	if active:
		envelope = move_toward(maxf(envelope, ENVELOPE_ENTER_FLOOR), 1.0, dt * ENVELOPE_RISE_RATE)
		if tier == Tier.CRITICAL:
			critical_blend = move_toward(critical_blend, 1.0, dt * CRITICAL_RISE_RATE)
		else:
			critical_blend = move_toward(critical_blend, 0.0, dt * CRITICAL_FALL_RATE)

		var fraction := clampf(current_hp / maxf(max_hp, 1.0), 0.0, 1.0)
		var breath_hz := 0.72
		var base_alpha := 0.18
		var amp_alpha := 0.06
		var hb_hz := 0.80

		if tier == Tier.WARNING:
			var warn_t := clampf((WARNING_ENTER - fraction) / maxf(WARNING_ENTER - CRITICAL_ENTER, 0.01), 0.0, 1.0)
			breath_hz = 0.32 if reduced_motion else lerpf(0.68, 0.88, warn_t)
			base_alpha = lerpf(0.18, 0.24, warn_t)
			amp_alpha = 0.025 if reduced_motion else lerpf(0.06, 0.09, warn_t)
			hb_hz = lerpf(0.75, 0.92, warn_t)
			heartbeat_volume_db = lerpf(-16.0, -12.0, warn_t)
			heartbeat_pitch = lerpf(0.92, 0.97, warn_t)
		else:
			var crit_t := clampf((CRITICAL_ENTER - fraction) / maxf(CRITICAL_ENTER, 0.01), 0.0, 1.0)
			breath_hz = 0.42 if reduced_motion else lerpf(1.05, 1.38, crit_t)
			base_alpha = lerpf(0.36, 0.42, crit_t)
			amp_alpha = 0.04 if reduced_motion else lerpf(0.13, 0.15, crit_t)
			hb_hz = lerpf(1.05, 1.45, crit_t)
			heartbeat_volume_db = lerpf(-10.5, -7.5, crit_t)
			heartbeat_pitch = lerpf(1.00, 1.08, crit_t)

		pulse_phase += TAU * breath_hz * dt
		pulse_time += dt * (0.35 if reduced_motion else 1.0)
		var wave := 0.5 + 0.5 * sin(pulse_phase)
		_last_target_alpha = base_alpha + amp_alpha * wave
		vignette_alpha = _last_target_alpha * envelope

		if prev_tier == Tier.WARNING and tier == Tier.CRITICAL:
			heartbeat_left = minf(heartbeat_left, 0.12)
		heartbeat_left -= dt
		var trigger_heartbeat := false
		if heartbeat_left <= 0.0:
			trigger_heartbeat = true
			heartbeat_left = 1.0 / hb_hz
		return {
			"trigger_heartbeat": trigger_heartbeat,
			"stop_heartbeat": false,
			"heartbeat_db": heartbeat_volume_db,
			"heartbeat_pitch": heartbeat_pitch,
		}

	# Inactive (healed > 38% or suppressed): smooth vignette decay and crisp fade-out of heartbeat.
	heartbeat_left = 0.0
	envelope = move_toward(envelope, 0.0, dt * ENVELOPE_FALL_RATE)
	critical_blend = move_toward(critical_blend, 0.0, dt * CRITICAL_FALL_RATE)
	if envelope <= 0.001:
		envelope = 0.0
		critical_blend = 0.0
		vignette_alpha = 0.0
		_last_target_alpha = 0.0
		pulse_phase = 0.0
	else:
		vignette_alpha = _last_target_alpha * envelope

	return {
		"trigger_heartbeat": false,
		"stop_heartbeat": true,
		"heartbeat_db": -40.0,
		"heartbeat_pitch": heartbeat_pitch,
	}
