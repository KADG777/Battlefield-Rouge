class_name EnemyLocomotionRig
extends RefCounted
## Lightweight, deterministic procedural locomotion helper shared by 4-realm enemy visuals.
## Reads host telemetry via get_parent() without mutating gameplay state, hitboxes, or MeshInstance3D transforms.

var walk_ref_speed := 3.2
var run_ref_speed := 6.0
var run_threshold := 4.8
var stride_freq := 1.85
var max_pitch := 0.22
var max_bank := 0.20
var bob_height := 0.045
var sway_x := 0.022
var twist_y := 0.055
var accel_pitch_gain := 0.018
var speed_pitch_gain := 0.032
var bank_yaw_gain := 0.085
var idle_breath_speed := 1.6
var idle_breath_amp := 0.012
var min_anim_speed := 0.65
var max_anim_speed := 2.35
var hit_recoil_strength := 0.22

var horiz_speed := 0.0
var smooth_speed := 0.0
var move_blend := 0.0
var sprint_blend := 0.0
var gait_phase := 0.0
var breath_time := 0.0
var forward_accel := 0.0
var yaw_rate := 0.0
var pitch_rad := 0.0
var bank_rad := 0.0
var bob_y := 0.0
var sway_lat := 0.0
var yaw_twist := 0.0
var recoil_pitch := 0.0
var anim_speed_scale := 1.0
var on_floor := true

var _initialized := false
var _last_pos := Vector3.ZERO
var _last_yaw := 0.0
var _last_fwd_speed := 0.0
var _was_hit_playing := false


func reset() -> void:
	horiz_speed = 0.0
	smooth_speed = 0.0
	move_blend = 0.0
	sprint_blend = 0.0
	gait_phase = 0.0
	breath_time = 0.0
	forward_accel = 0.0
	yaw_rate = 0.0
	pitch_rad = 0.0
	bank_rad = 0.0
	bob_y = 0.0
	sway_lat = 0.0
	yaw_twist = 0.0
	recoil_pitch = 0.0
	anim_speed_scale = 1.0
	on_floor = true
	_initialized = false
	_last_fwd_speed = 0.0
	_was_hit_playing = false


func trigger_recoil(amount: float) -> void:
	recoil_pitch = clampf(recoil_pitch + amount, -0.35, 0.45)


func step(host: Node3D, raw_delta: float, forced_move_speed := 0.0) -> float:
	var dt := clampf(raw_delta, 0.0, 0.1)
	if host != null and host is Enemy:
		var actor := host as Enemy
		if actor.boon_stunned:
			return 0.0
		dt *= clampf(actor.boon_time_scale, 0.0, 3.0)
	if dt <= 0.00001:
		return 0.0

	breath_time += dt
	var vel := Vector3.ZERO
	var cur_pos := host.global_position if host != null and host.is_inside_tree() else Vector3.ZERO
	var cur_yaw := host.global_rotation.y if host != null and host.is_inside_tree() else 0.0

	if host is CharacterBody3D:
		var body := host as CharacterBody3D
		vel = body.velocity
		on_floor = body.is_on_floor() if body.is_inside_tree() else true
	elif _initialized and host != null and host.is_inside_tree():
		vel = (cur_pos - _last_pos) / dt
		on_floor = true

	var horiz_vel := Vector3(vel.x, 0.0, vel.z)
	var measured_speed := horiz_vel.length()
	if not is_finite(measured_speed):
		measured_speed = 0.0
	horiz_speed = maxf(measured_speed, forced_move_speed)

	var fwd_speed := horiz_speed
	if host != null and host.is_inside_tree() and measured_speed > 0.05:
		var forward := -host.global_basis.z
		forward.y = 0.0
		if forward.length_squared() > 1e-6:
			fwd_speed = horiz_vel.dot(forward.normalized())

	if _initialized:
		var raw_accel := (fwd_speed - _last_fwd_speed) / dt
		forward_accel = lerpf(forward_accel, clampf(raw_accel, -18.0, 18.0), minf(1.0, dt * 8.0))
		var dyaw := wrapf(cur_yaw - _last_yaw, -PI, PI)
		var raw_yaw_rate := dyaw / dt
		yaw_rate = lerpf(yaw_rate, clampf(raw_yaw_rate, -10.0, 10.0), minf(1.0, dt * 10.0))
	else:
		_initialized = true
		forward_accel = 0.0
		yaw_rate = 0.0

	_last_pos = cur_pos
	_last_yaw = cur_yaw
	_last_fwd_speed = fwd_speed

	_poll_hit_recoil(host, dt)

	smooth_speed = lerpf(smooth_speed, horiz_speed, minf(1.0, dt * 11.0))
	var target_move := clampf((smooth_speed - 0.15) / maxf(walk_ref_speed * 0.65, 0.5), 0.0, 1.0)
	move_blend = lerpf(move_blend, target_move, minf(1.0, dt * (12.0 if target_move > move_blend else 8.0)))

	var target_sprint := clampf((smooth_speed - run_threshold * 0.85) / maxf(run_ref_speed - run_threshold * 0.85, 0.8), 0.0, 1.0)
	sprint_blend = lerpf(sprint_blend, target_sprint, minf(1.0, dt * 8.0))

	if horiz_speed > 0.08:
		gait_phase = fposmod(gait_phase + maxf(horiz_speed, 0.6) * dt * stride_freq, TAU * 64.0)

	# Forward lean in Godot (-Z forward): negative X rotation tilts upper body forward.
	var target_pitch := -clampf(
		smooth_speed * speed_pitch_gain + clampf(forward_accel, -8.0, 12.0) * accel_pitch_gain,
		-max_pitch * 0.45,
		max_pitch
	)
	pitch_rad = lerpf(pitch_rad, target_pitch, minf(1.0, dt * 9.0))

	# Turn banking: turning left (yaw_rate > 0) banks left (+Z rotation tilts +Y toward -X).
	var speed_factor := clampf(smooth_speed / maxf(walk_ref_speed, 1.0), 0.0, 1.4)
	var target_bank := clampf(yaw_rate * bank_yaw_gain * speed_factor, -max_bank, max_bank)
	bank_rad = lerpf(bank_rad, target_bank, minf(1.0, dt * 9.0))

	var stride_bob := absf(sin(gait_phase)) * bob_height * move_blend
	var idle_bob := sin(breath_time * idle_breath_speed) * idle_breath_amp * (1.0 - move_blend * 0.7)
	bob_y = maxf(0.0, stride_bob + idle_bob)
	sway_lat = sin(gait_phase) * sway_x * move_blend
	yaw_twist = sin(gait_phase) * twist_y * move_blend

	var ref_spd := lerpf(walk_ref_speed, run_ref_speed, sprint_blend)
	if move_blend > 0.05:
		anim_speed_scale = clampf(smooth_speed / maxf(ref_spd, 0.5), min_anim_speed, max_anim_speed)
	else:
		anim_speed_scale = 1.0

	return dt


func _poll_hit_recoil(host: Node3D, dt: float) -> void:
	recoil_pitch = move_toward(recoil_pitch, 0.0, dt * 1.45)
	if host == null:
		_was_hit_playing = false
		return
	var reaction := host.get_node_or_null("HitReaction")
	var playing := reaction != null and reaction.has_method("is_playing") and bool(reaction.call("is_playing"))
	if playing and not _was_hit_playing:
		trigger_recoil(hit_recoil_strength)
	_was_hit_playing = playing


func should_run() -> bool:
	return smooth_speed >= run_threshold


static func safe_aim_quat(from_dir: Vector3, to_dir: Vector3) -> Quaternion:
	if from_dir.length_squared() < 1e-8 or to_dir.length_squared() < 1e-8:
		return Quaternion.IDENTITY
	var a := from_dir.normalized()
	var b := to_dir.normalized()
	if not a.is_finite() or not b.is_finite():
		return Quaternion.IDENTITY
	var d := clampf(a.dot(b), -1.0, 1.0)
	if d > 0.99999:
		return Quaternion.IDENTITY
	if d < -0.99999:
		var ortho := Vector3.UP if absf(a.y) < 0.9 else Vector3.RIGHT
		var axis := a.cross(ortho).normalized()
		return Quaternion(axis, PI)
	var q := Quaternion(a, b)
	if not q.is_finite() or q.length_squared() < 1e-8:
		return Quaternion.IDENTITY
	return q.normalized()


static func solve_two_bone_ik(
	root_pos: Vector3,
	target_pos: Vector3,
	len_a: float,
	len_b: float,
	pole_dir: Vector3
) -> Vector3:
	var to_target := target_pos - root_pos
	var dist := to_target.length()
	var min_reach := absf(len_a - len_b) + 0.015
	var max_reach := maxf(min_reach, (len_a + len_b) - 0.015)
	if dist < 1e-5:
		var fallback := pole_dir.normalized() if pole_dir.length_squared() > 1e-6 else Vector3.FORWARD
		return root_pos + fallback * len_a
	var dir := to_target / dist
	var reach := clampf(dist, min_reach, max_reach)
	var along := (len_a * len_a - len_b * len_b + reach * reach) / (2.0 * reach)
	var perp_sq := maxf(0.0, len_a * len_a - along * along)
	var bend := pole_dir.slide(dir)
	if bend.length_squared() < 1e-6:
		var ortho := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
		bend = dir.cross(ortho)
	return root_pos + dir * along + bend.normalized() * sqrt(perp_sq)


static func apply_bone_chain(
	skeleton: Skeleton3D,
	points: Dictionary,
	next_map: Dictionary,
	use_override := false
) -> void:
	if skeleton == null:
		return
	var bone_count := skeleton.get_bone_count()
	for index in bone_count:
		var bone_name := skeleton.get_bone_name(index)
		if not points.has(bone_name):
			continue
		var origin_pt: Vector3 = points[bone_name]
		if not origin_pt.is_finite():
			continue
		var rest := skeleton.get_bone_global_rest(index)
		var target_basis := rest.basis
		if next_map.has(bone_name):
			var next_name: String = next_map[bone_name]
			var child_index := skeleton.find_bone(next_name)
			if child_index >= 0 and points.has(next_name):
				var original := skeleton.get_bone_global_rest(child_index).origin - rest.origin
				var desired: Vector3 = points[next_name] - origin_pt
				var q := safe_aim_quat(original, desired)
				target_basis = Basis(q) * rest.basis
		var desired_pose := Transform3D(target_basis, origin_pt)
		if use_override:
			skeleton.set_bone_global_pose_override(index, desired_pose, 1.0, true)
		else:
			var parent_idx := skeleton.get_bone_parent(index)
			var parent_pose := skeleton.get_bone_global_pose(parent_idx) if parent_idx >= 0 else Transform3D.IDENTITY
			var local := parent_pose.affine_inverse() * desired_pose
			if local.origin.is_finite():
				skeleton.set_bone_pose_position(index, local.origin)
			var rot_q := local.basis.orthonormalized().get_rotation_quaternion()
			if rot_q.is_finite():
				skeleton.set_bone_pose_rotation(index, rot_q)
			skeleton.force_update_all_bone_transforms()
	if use_override:
		skeleton.force_update_all_bone_transforms()


static func prepare_looping_library(animation: AnimationPlayer, looping_clips: Array[String]) -> void:
	if animation == null or not animation.has_animation_library(""):
		return
	var library := animation.get_animation_library("")
	if library == null:
		return
	var unique := library.duplicate(true) as AnimationLibrary
	for clip in looping_clips:
		if unique.has_animation(clip):
			unique.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	animation.remove_animation_library("")
	animation.add_animation_library("", unique)
