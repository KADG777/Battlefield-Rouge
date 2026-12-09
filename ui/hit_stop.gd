class_name HitStop
extends RefCounted
## A few frames of near-freeze on a kill, done by dropping Engine.time_scale and
## restoring it from a timer that ignores time scale. Pure game feel, so:
##  - the caller decides whether it is allowed (the HUD refuses under a fixture,
##    which has to replay identically),
##  - it never runs headless unless a test opts in,
##  - the restore timer lives on the SceneTree, not on a scene node, so a scene
##    change in the middle of a stop cannot leave the game slowed down.

## Tests set this to exercise the real thing without a window.
static var allow_headless := false
## The duration the last caller asked for, even when the stop was refused.
## For tests: the headless path never actually slows the game.
static var last_requested := 0.0

static var _active := false
static var _saved_scale := 1.0
static var _generation := 0
static var _active_priority := 0
static var _active_duration := 0.0
static var _end_usec := 0
static var _start_frame := 0
static var _callbacks: Array[Callable] = []


## Starts a stop of `duration` real seconds. False when refused (headless,
## already stopping, no tree).
static func request(tree: SceneTree, duration := 0.05, time_scale := 0.04) -> bool:
	return request_priority(tree, duration, time_scale, 0)


## Starts or escalates a stop of `duration` real seconds at `priority`.
## Higher-priority stops (such as last-enemy room clear) cleanly supersede a
## shorter in-flight kill stop without clobbering `_saved_scale` or allowing
## the earlier timer to restore `Engine.time_scale` prematurely.
static func request_priority(
	tree: SceneTree,
	duration := 0.05,
	time_scale := 0.04,
	priority := 0,
	on_finished: Callable = Callable()
) -> bool:
	last_requested = duration
	if tree == null:
		return false
	if DisplayServer.get_name() == "headless" and not allow_headless:
		return false
	if _active:
		if priority < _active_priority:
			return false
		if priority == _active_priority and duration <= _active_duration:
			return false
	else:
		_saved_scale = Engine.time_scale
	_active = true
	_generation += 1
	_active_priority = priority
	_active_duration = duration
	_start_frame = Engine.get_process_frames()
	_end_usec = Time.get_ticks_usec() + int(round(maxf(duration, 0.0) * 1000000.0))
	if on_finished.is_valid():
		_callbacks.append(on_finished)
	Engine.time_scale = time_scale
	_arm_timer(tree, maxf(duration, 0.001), _generation)
	return true


static func _arm_timer(tree: SceneTree, wait_sec: float, token: int) -> void:
	# process_always, not in physics, ignoring time scale.
	tree.create_timer(wait_sec, true, false, true).timeout.connect(
		func() -> void:
			HitStop._on_timer_done(tree, token)
	)


static func _on_timer_done(tree: SceneTree, token: int) -> void:
	if not _active or token != _generation:
		return
	# Guard against a single heavy creation-frame delta expiring priority / real-display stops in 0 frames.
	if (_active_priority > 0 or DisplayServer.get_name() != "headless") \
			and _start_frame >= 0 and Engine.get_process_frames() <= _start_frame and is_instance_valid(tree):
		_start_frame = -1
		_arm_timer(tree, maxf(_active_duration, 0.001), token)
		return
	# On real displays, ensure the full real wall-clock freeze elapsed even across a hitch.
	if DisplayServer.get_name() != "headless":
		var remaining_sec := float(_end_usec - Time.get_ticks_usec()) / 1000000.0
		if remaining_sec > 0.004 and is_instance_valid(tree):
			_arm_timer(tree, remaining_sec, token)
			return
	restore()


static func is_active() -> bool:
	return _active


## Safe to call at any time (also from a scene teardown).
static func restore() -> void:
	if not _active:
		return
	_active = false
	_generation += 1
	_active_priority = 0
	_active_duration = 0.0
	_end_usec = 0
	_start_frame = 0
	Engine.time_scale = _saved_scale
	if _callbacks.is_empty():
		return
	var pending := _callbacks.duplicate()
	_callbacks.clear()
	for cb in pending:
		if cb.is_valid():
			cb.call()
