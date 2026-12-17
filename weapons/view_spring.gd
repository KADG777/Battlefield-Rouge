class_name ViewSpring
extends RefCounted
## Two-stage damped spring for the first-person weapon:
##  - Position spring (high stiffness): immediate axial Z shove into hand/shoulder.
##  - Rotation spring (independent lower stiffness / heavier inertia): optional
##    delayed wrist-torque impulse (18-28 ms after ignition) that flips the muzzle
##    upward with inward roll and hangs briefly at the apex before settling.
## Presentation only: never reads or feeds gameplay or global RNG.

const MAX_STACK := 2.2
const SUBSTEP := 1.0 / 240.0
const MAX_ROT_DEGREES := Vector3(32.0, 14.0, 24.0)

var stiffness := 260.0
var damping := 18.0
## Optional independent rotational spring parameters. When <= 0 they mirror
## `stiffness` / `damping` so legacy callers keep identical dynamics.
var rot_stiffness := 0.0
var rot_damping := 0.0

var position := Vector3.ZERO
var rotation := Vector3.ZERO
var _position_velocity := Vector3.ZERO
var _rotation_velocity := Vector3.ZERO
var _pending_torques: Array[Dictionary] = []


## Adds one immediate displacement kick on top of whatever is still ringing.
func kick(position_kick: Vector3, rotation_kick: Vector3) -> void:
	position = _stack(position + position_kick, position_kick)
	rotation = _stack(rotation + rotation_kick, rotation_kick)


## Overwatch-inspired two-stage recoil impulse:
##  - Frame 0: immediate axial Z shove (+ velocity punch) and crisp small lift,
##  - Frame +1/+2 (`torque_delay` s): delayed angular velocity whip onto the
##    heavier rotational spring for dramatic muzzle flip and apex hang.
func kick_two_stage(
	position_kick: Vector3,
	immediate_rot: Vector3,
	delayed_rot_vel: Vector3,
	torque_delay: float,
	pos_vel_kick := Vector3.ZERO
) -> void:
	position = _stack(position + position_kick, position_kick)
	_position_velocity += pos_vel_kick
	rotation = _stack(rotation + immediate_rot, immediate_rot)
	if delayed_rot_vel != Vector3.ZERO:
		if torque_delay <= 0.0001:
			_rotation_velocity += delayed_rot_vel
		else:
			_pending_torques.append({
				"delay": torque_delay,
				"vel": delayed_rot_vel,
			})
			if _pending_torques.size() > 6:
				_pending_torques.pop_front()


func step(delta: float) -> void:
	var remaining := minf(delta, 0.25)
	var rk := rot_stiffness if rot_stiffness > 0.0 else stiffness
	var rc := rot_damping if rot_damping > 0.0 else damping
	while remaining > 0.0:
		var h := minf(remaining, SUBSTEP)
		remaining -= h
		if not _pending_torques.is_empty():
			var idx := 0
			while idx < _pending_torques.size():
				var item: Dictionary = _pending_torques[idx]
				var d := float(item["delay"]) - h
				if d <= 0.0:
					_rotation_velocity += item["vel"] as Vector3
					_pending_torques.remove_at(idx)
				else:
					item["delay"] = d
					idx += 1
		# Semi-implicit Euler: stable for the stiffness range all guns use.
		_position_velocity += (-stiffness * position - damping * _position_velocity) * h
		position += _position_velocity * h
		_rotation_velocity += (-rk * rotation - rc * _rotation_velocity) * h
		rotation = (rotation + _rotation_velocity * h).clamp(-MAX_ROT_DEGREES, MAX_ROT_DEGREES)


func is_at_rest() -> bool:
	return _pending_torques.is_empty() \
		and position.length() < 0.0002 and rotation.length() < 0.01 \
		and _position_velocity.length() < 0.002 and _rotation_velocity.length() < 0.2


func reset() -> void:
	position = Vector3.ZERO
	rotation = Vector3.ZERO
	_position_velocity = Vector3.ZERO
	_rotation_velocity = Vector3.ZERO
	_pending_torques.clear()


func _stack(total: Vector3, one_kick: Vector3) -> Vector3:
	var limit := MAX_STACK * one_kick.abs()
	return total.clamp(-limit, limit) if one_kick != Vector3.ZERO else total
