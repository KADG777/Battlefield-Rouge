class_name HitStop
extends RefCounted
## Explicit 4-state hitstop controller:
##   IDLE -> FREEZE_HOLD -> SLOWMO_DRAG (optional) -> SLOWMO_RELEASE -> IDLE.
## Runs on SceneTree.process_frame so scene teardowns never strand Engine.time_scale,
## supports 3-stage cinematic clear pacing (hard freeze -> ultra-slow drag -> snapback),
## and enforces priority escalation so lower-priority kill/boon stops never clobber clear stops.

enum Phase {
	IDLE,
	FREEZE_HOLD,
	SLOWMO_DRAG,
	SLOWMO_RELEASE,
}

## Tests set this to exercise the real thing without a window.
static var allow_headless := false
## The total duration (hold + slowmo + release) the last accepted/headless-refused caller asked for.
static var last_requested := 0.0
static var last_hold_duration := 0.0
static var last_slowmo_duration := 0.0
static var last_release_duration := 0.0

static var _active := false
static var _phase: Phase = Phase.IDLE
static var _saved_scale := 1.0
static var _active_priority := 0
static var _active_total_duration := 0.0
static var _hold_duration := 0.0
static var _hold_scale := 0.04
static var _slowmo_duration := 0.0
static var _slowmo_start_scale := 0.07
static var _slowmo_end_scale := 0.22
static var _release_duration := 0.0
static var _release_start_scale := 0.08
static var _phase_elapsed := 0.0
static var _phase_start_usec := 0
static var _start_frame := 0
static var _tree: SceneTree
static var _callbacks: Array[Callable] = []


## Starts a stop of `duration` real seconds. False when refused (headless,
## already stopping, paused, no tree).
static func request(tree: SceneTree, duration := 0.05, time_scale := 0.04) -> bool:
	return request_priority(tree, duration, time_scale, 0)


## Starts or escalates a stop of `duration` freeze hold + optional `slowmo_duration`
## ultra-slow-mo drag + `release_duration` snapback release at `priority`.
## Higher-priority stops cleanly supersede lower-priority or shorter same-priority
## stops without clobbering `_saved_scale`.
static func request_priority(
	tree: SceneTree,
	duration := 0.05,
	time_scale := 0.04,
	priority := 0,
	on_finished: Callable = Callable(),
	release_duration := 0.0,
	release_start_scale := -1.0,
	slowmo_duration := 0.0,
	slowmo_start_scale := -1.0,
	slowmo_end_scale := -1.0
) -> bool:
	var hold := maxf(duration, 0.0)
	var slowmo := maxf(slowmo_duration, 0.0)
	var release := maxf(release_duration, 0.0)
	var total_duration := hold + slowmo + release
	if _active:
		if priority < _active_priority:
			return false
		if priority == _active_priority and total_duration <= _active_total_duration:
			return false
	if tree == null or tree.paused:
		return false
	last_requested = total_duration
	last_hold_duration = hold
	last_slowmo_duration = slowmo
	last_release_duration = release
	if DisplayServer.get_name() == "headless" and not allow_headless:
		return false
	if not _active:
		_saved_scale = Engine.time_scale
	_active = true
	_phase = Phase.FREEZE_HOLD
	_active_priority = priority
	_active_total_duration = total_duration
	_hold_duration = hold
	_hold_scale = clampf(time_scale, 0.002, 1.0)
	_slowmo_duration = slowmo
	var min_scale := minf(_hold_scale, _saved_scale)
	var max_scale := maxf(_hold_scale, _saved_scale)
	var raw_slowmo_start := slowmo_start_scale if slowmo_start_scale > 0.0 else maxf(_hold_scale * 4.0, 0.06)
	_slowmo_start_scale = clampf(raw_slowmo_start, min_scale, max_scale)
	var raw_slowmo_end := slowmo_end_scale if slowmo_end_scale > 0.0 else maxf(_slowmo_start_scale * 2.8, 0.20)
	_slowmo_end_scale = clampf(raw_slowmo_end, _slowmo_start_scale, max_scale)
	_release_duration = release
	var default_release_start := _slowmo_end_scale if slowmo > 0.001 else maxf(_hold_scale * 3.0, 0.08)
	var raw_release_start := release_start_scale if release_start_scale > 0.0 else default_release_start
	_release_start_scale = clampf(raw_release_start, min_scale, max_scale)
	_start_frame = Engine.get_process_frames()
	_phase_elapsed = 0.0
	_phase_start_usec = Time.get_ticks_usec()
	if on_finished.is_valid():
		_callbacks.append(on_finished)
	Engine.time_scale = _hold_scale
	if _tree != tree and _tree != null and is_instance_valid(_tree):
		if _tree.process_frame.is_connected(HitStop._on_process_frame):
			_tree.process_frame.disconnect(HitStop._on_process_frame)
	_tree = tree
	if not _tree.process_frame.is_connected(HitStop._on_process_frame):
		_tree.process_frame.connect(HitStop._on_process_frame)
	return true


static func _on_process_frame() -> void:
	if not _active:
		_disconnect_tree()
		return
	if _tree == null or not is_instance_valid(_tree):
		restore()
		return
	if _tree.paused:
		restore()
		return
	if (_active_priority > 0 or DisplayServer.get_name() != "headless") \
			and Engine.get_process_frames() <= _start_frame:
		return

	var current_scale := maxf(Engine.time_scale, 0.001)
	var raw_dt := _tree.root.get_process_delta_time() / current_scale if is_instance_valid(_tree.root) else (1.0 / 60.0)
	var clamp_hitches := _active_priority > 0 or _slowmo_duration > 0.001 or _release_duration > 0.001 or DisplayServer.get_name() != "headless"
	var unscaled_dt := clampf(raw_dt, 0.001, 0.05) if clamp_hitches else maxf(raw_dt, 0.001)
	_phase_elapsed += unscaled_dt
	var elapsed := _phase_elapsed
	if DisplayServer.get_name() != "headless":
		var wall_elapsed := float(Time.get_ticks_usec() - _phase_start_usec) / 1000000.0
		elapsed = minf(_phase_elapsed, wall_elapsed)

	if _phase == Phase.FREEZE_HOLD:
		Engine.time_scale = _hold_scale
		if elapsed >= _hold_duration:
			if _slowmo_duration > 0.001:
				_phase = Phase.SLOWMO_DRAG
				_phase_elapsed = 0.0
				_phase_start_usec = Time.get_ticks_usec()
				Engine.time_scale = _slowmo_start_scale
				return
			if _release_duration <= 0.001:
				restore()
				return
			_phase = Phase.SLOWMO_RELEASE
			_phase_elapsed = 0.0
			_phase_start_usec = Time.get_ticks_usec()
			Engine.time_scale = _release_start_scale
		return

	if _phase == Phase.SLOWMO_DRAG:
		var t_drag := clampf(elapsed / maxf(_slowmo_duration, 0.001), 0.0, 1.0)
		var eased_drag := pow(t_drag, 1.35)
		Engine.time_scale = lerpf(_slowmo_start_scale, _slowmo_end_scale, eased_drag)
		if t_drag >= 1.0:
			if _release_duration <= 0.001:
				restore()
				return
			_phase = Phase.SLOWMO_RELEASE
			_release_start_scale = _slowmo_end_scale
			_phase_elapsed = 0.0
			_phase_start_usec = Time.get_ticks_usec()
			Engine.time_scale = _release_start_scale
		return

	if _phase == Phase.SLOWMO_RELEASE:
		var t := clampf(elapsed / maxf(_release_duration, 0.001), 0.0, 1.0)
		var eased := pow(t, 2.0)
		Engine.time_scale = lerpf(_release_start_scale, _saved_scale, eased)
		if t >= 1.0:
			restore()


static func _disconnect_tree() -> void:
	if _tree != null and is_instance_valid(_tree):
		if _tree.process_frame.is_connected(HitStop._on_process_frame):
			_tree.process_frame.disconnect(HitStop._on_process_frame)
	_tree = null


static func is_active() -> bool:
	return _active


static func phase() -> Phase:
	return _phase


static func active_priority() -> int:
	return _active_priority


## Safe to call at any time (also from a scene teardown or pause entry).
static func restore() -> void:
	if not _active:
		_disconnect_tree()
		return
	_disconnect_tree()
	_active = false
	_phase = Phase.IDLE
	_active_priority = 0
	_active_total_duration = 0.0
	_hold_duration = 0.0
	_slowmo_duration = 0.0
	_release_duration = 0.0
	_phase_elapsed = 0.0
	_phase_start_usec = 0
	_start_frame = 0
	Engine.time_scale = _saved_scale
	if _callbacks.is_empty():
		return
	var pending := _callbacks.duplicate()
	_callbacks.clear()
	for cb in pending:
		if cb.is_valid():
			cb.call()
