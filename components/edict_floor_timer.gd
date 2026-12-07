class_name EdictFloorTimer
extends RefCounted
## Deterministic per-floor countdown timer for M5-1 Edict h3 (Tight Deadline).
## Driven exclusively by SimClock.now() deltas or explicit test advances — never wall-clock.
## Pauses in shop/rest/rift/cleared states; when expired, emits 5.0 true damage per second.

signal overtime_tick(damage: float)

var enabled := false
var limit_seconds := 0.0
var remaining_seconds := 0.0
var overtime_dps := EdictCatalog.OVERTIME_DPS
var overtime_seconds := 0.0
var paused := false

var _last_sim_now := -1.0
var _overtime_accum := 0.0


func configure(limit_sec: float, carry_remaining: float = -1.0, dps: float = EdictCatalog.OVERTIME_DPS) -> void:
	limit_seconds = maxf(0.0, limit_sec)
	overtime_dps = maxf(0.0, dps)
	enabled = limit_seconds > 0.0
	if not enabled:
		remaining_seconds = 0.0
		overtime_seconds = 0.0
		_overtime_accum = 0.0
		_last_sim_now = -1.0
		return
	remaining_seconds = clampf(carry_remaining, 0.0, limit_seconds) if carry_remaining >= 0.0 else limit_seconds
	overtime_seconds = 0.0
	_overtime_accum = 0.0
	_last_sim_now = -1.0


func is_overtime() -> bool:
	return enabled and remaining_seconds <= 0.0


func set_paused(value: bool, sim_now: float = -1.0) -> void:
	paused = value
	if sim_now >= 0.0:
		_last_sim_now = sim_now


## Syncs against a monotonic SimClock reading (seconds) and returns true damage due this step.
func step_sim_clock(sim_now: float) -> float:
	if not enabled:
		return 0.0
	if _last_sim_now < 0.0 or sim_now < _last_sim_now:
		_last_sim_now = sim_now
		return 0.0
	var dt := sim_now - _last_sim_now
	_last_sim_now = sim_now
	return advance(dt)


## Advances by deterministic delta seconds (useful for unit tests and fixed-step hooks).
## Returns total true damage triggered during this advance (multiples of overtime_dps per 1.0s).
func advance(dt: float) -> float:
	if not enabled or paused or dt <= 0.0:
		return 0.0
	var step := dt
	if remaining_seconds > 0.0:
		if step <= remaining_seconds:
			remaining_seconds -= step
			return 0.0
		step -= remaining_seconds
		remaining_seconds = 0.0
	if step <= 0.0:
		return 0.0
	overtime_seconds += step
	_overtime_accum += step
	var total_damage := 0.0
	while _overtime_accum >= 1.0 - 0.000001:
		_overtime_accum = maxf(0.0, _overtime_accum - 1.0)
		if overtime_dps > 0.0:
			total_damage += overtime_dps
			overtime_tick.emit(overtime_dps)
	return total_damage
