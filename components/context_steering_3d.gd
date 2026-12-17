class_name ContextSteering3D
extends RefCounted
## Deterministic 12-slot Context Steering (Andrew Fray) with capsule sweeps for
## static obstacles / terrain boundaries, safe-floor / lava probing, and ally danger.
## Zero global randf() consumption (AC-07 deterministic).

const NUM_SLOTS := 12
const DEFAULT_PROBE_DISTANCE := 0.85
const DEFAULT_LEDGE_PROBE_DISTANCE := 0.75
const DEFAULT_ALLY_RADIUS := 1.35
const DANGER_HARD_CUTOFF := 0.85
const MOMENTUM_WEIGHT := 0.15
const WRAP_MOMENTUM_WEIGHT := 0.48
const HANDEDNESS_BIAS := 0.045
const SMOOTH_BLEND := 0.60

const SLOT_DIRS: Array[Vector3] = [
	Vector3(0.0, 0.0, 1.0),
	Vector3(0.5, 0.0, 0.8660254),
	Vector3(0.8660254, 0.0, 0.5),
	Vector3(1.0, 0.0, 0.0),
	Vector3(0.8660254, 0.0, -0.5),
	Vector3(0.5, 0.0, -0.8660254),
	Vector3(0.0, 0.0, -1.0),
	Vector3(-0.5, 0.0, -0.8660254),
	Vector3(-0.8660254, 0.0, -0.5),
	Vector3(-1.0, 0.0, 0.0),
	Vector3(-0.8660254, 0.0, 0.5),
	Vector3(-0.5, 0.0, 0.8660254),
]

var handedness := 1.0
var slot_phase := 0
var eval_stride := 2
var last_interest := PackedFloat32Array()
var last_danger := PackedFloat32Array()
var last_blocked_all := false

var _prev_dir := Vector3.ZERO
var _cached_dir := Vector3.ZERO
var _last_desired := Vector3.ZERO
var _last_eval_frame := -1000
var _probe_capsule: CapsuleShape3D
var _ally_sphere: SphereShape3D


func _init(serial: int = 0) -> void:
	handedness = 1.0 if (serial % 2 == 0) else -1.0
	slot_phase = absi(serial) % 2
	last_interest.resize(NUM_SLOTS)
	last_danger.resize(NUM_SLOTS)


func reset() -> void:
	_prev_dir = Vector3.ZERO
	_cached_dir = Vector3.ZERO
	_last_desired = Vector3.ZERO
	_last_eval_frame = -1000
	last_blocked_all = false


func steer(body: CharacterBody3D, desired_dir: Vector3, params: Dictionary = {}) -> Vector3:
	if body == null or not body.is_inside_tree():
		return Vector3.ZERO
	var flat_desired := Vector3(desired_dir.x, 0.0, desired_dir.z)
	if flat_desired.length_squared() <= 0.0001:
		last_blocked_all = false
		return Vector3.ZERO
	flat_desired = flat_desired.normalized()

	var frame := Engine.get_physics_frames()
	var force_refresh := bool(params.get("force_refresh", false))
	var stride := maxi(1, int(params.get("eval_stride", eval_stride)))
	var obstacle_mask := int(params.get("obstacle_mask", CollisionLayers.WORLD | CollisionLayers.ENEMY_TERRAIN_BOUNDARY))
	if not force_refresh and _cached_dir.length_squared() > 0.0001 \
			and (frame - _last_eval_frame) < stride \
			and _last_desired.dot(flat_desired) > 0.90 \
			and not body.is_on_wall():
		var cached_world := body.get_world_3d()
		var cached_space := cached_world.direct_space_state if cached_world != null else null
		var check_dynamic_boundary := (obstacle_mask & CollisionLayers.ENEMY_TERRAIN_BOUNDARY) != 0
		if not check_dynamic_boundary or cached_space == null or not _has_immediate_dynamic_boundary(
				cached_space,
				body.global_position,
				_cached_dir,
				float(params.get("probe_distance", DEFAULT_PROBE_DISTANCE)) + 0.45
			):
			return _cached_dir

	_last_eval_frame = frame
	_last_desired = flat_desired
	last_blocked_all = false

	var world := body.get_world_3d()
	if world == null:
		_cached_dir = flat_desired
		return flat_desired
	var space := world.direct_space_state
	if space == null:
		_cached_dir = flat_desired
		return flat_desired

	var capsule_r := float(params.get("capsule_radius", GroundLocomotion3D.extract_body_capsule_radius(body, 0.40)))
	var capsule_h := float(params.get("capsule_height", GroundLocomotion3D.extract_body_capsule_height(body, 1.80)))
	var probe_dist := float(params.get("probe_distance", DEFAULT_PROBE_DISTANCE))
	var ledge_dist := float(params.get("ledge_probe_distance", DEFAULT_LEDGE_PROBE_DISTANCE))
	var check_ledge := bool(params.get("check_ledge_and_lava", true))
	var check_allies := bool(params.get("check_allies", true))
	var ally_radius := float(params.get("ally_radius", DEFAULT_ALLY_RADIUS))
	var step_clear_y := float(params.get("step_clearance_y", GroundLocomotion3D.STEP_HEIGHT + 0.06))
	var wall_avoid: Vector3 = params.get("wall_avoid_normal", Vector3.ZERO)
	var wall_avoid_weight := maxf(0.0, float(params.get("wall_avoid_weight", 0.30)))
	var avoid_points: Array = params.get("avoid_points", [])
	var avoid_radius := maxf(0.5, float(params.get("avoid_radius", 2.4)))
	var exclude: Array[RID] = []
	if params.has("exclude"):
		exclude = params["exclude"]
	else:
		exclude = [body.get_rid()]

	var floor_cos := cos(body.floor_max_angle)
	var floor_normal := body.get_floor_normal() if body.is_on_floor() else Vector3.UP
	var side_bias_dir := Vector3(-flat_desired.z, 0.0, flat_desired.x) * handedness
	var wall_avoid_flat := Vector3(wall_avoid.x, 0.0, wall_avoid.z)
	if wall_avoid_flat.length_squared() > 0.0001:
		wall_avoid_flat = wall_avoid_flat.normalized()

	# 1. Build deterministic base Interest Map (sharp forward peak + tangential floor).
	var primary_slot := 0
	var primary_dot := -2.0
	for i in NUM_SLOTS:
		var dir := SLOT_DIRS[i]
		var dot := dir.dot(flat_desired)
		if dot > primary_dot:
			primary_dot = dot
			primary_slot = i
		var fwd := maxf(0.0, dot)
		var interest := 0.75 * fwd * fwd + 0.25 * clampf((dot + 0.35) / 1.35, 0.0, 1.0)
		var side_dot := dir.dot(side_bias_dir)
		if side_dot > 0.0:
			interest += HANDEDNESS_BIAS * side_dot
		if wall_avoid_flat.length_squared() > 0.0001:
			interest += wall_avoid_weight * maxf(0.0, dir.dot(wall_avoid_flat))
		last_interest[i] = interest
		last_danger[i] = 0.0

	if not avoid_points.is_empty():
		var origin_flat := Vector3(body.global_position.x, 0.0, body.global_position.z)
		for raw_pt in avoid_points:
			if not (raw_pt is Vector3):
				continue
			var pt := raw_pt as Vector3
			if absf(pt.y - body.global_position.y) > 2.4:
				continue
			var to_pt := Vector3(pt.x - origin_flat.x, 0.0, pt.z - origin_flat.z)
			var dist := to_pt.length()
			if dist < 0.05 or dist > avoid_radius:
				continue
			var to_dir := to_pt / dist
			var weight := clampf(1.0 - dist / avoid_radius, 0.15, 0.65)
			for i in NUM_SLOTS:
				var align := SLOT_DIRS[i].dot(to_dir)
				if align > 0.35:
					last_danger[i] = maxf(last_danger[i], weight * align)

	# 2. Populate Danger Map from nearby allies (same floor band, never overrides hard walls).
	if check_allies:
		_sample_ally_danger(space, body, ally_radius, exclude)

	# 3. Populate Danger Map via capsule sweep + safe-floor / lava probe.
	var sweep_r := clampf(capsule_r * 0.88, 0.18, 1.45)
	var sweep_h := maxf(capsule_h - step_clear_y, sweep_r * 2.0 + 0.08)
	if _probe_capsule == null:
		_probe_capsule = CapsuleShape3D.new()
	_probe_capsule.radius = sweep_r
	_probe_capsule.height = sweep_h
	var sweep_center_y := step_clear_y + sweep_h * 0.5
	var origin := body.global_position

	var shape_query := PhysicsShapeQueryParameters3D.new()
	shape_query.shape = _probe_capsule
	shape_query.collision_mask = obstacle_mask
	shape_query.collide_with_bodies = true
	shape_query.collide_with_areas = false
	shape_query.exclude = exclude

	var hard_blocked := PackedByteArray()
	hard_blocked.resize(NUM_SLOTS)

	for i in NUM_SLOTS:
		var slot_dir := SLOT_DIRS[i]
		# Skip strictly rear slots unless all forward/side slots fail later.
		if last_interest[i] <= 0.001:
			continue
		var obs_danger := _probe_slot_obstacle(
			space,
			shape_query,
			origin,
			sweep_center_y,
			slot_dir,
			probe_dist,
			floor_normal,
			floor_cos
		)
		if obs_danger > last_danger[i]:
			last_danger[i] = obs_danger
		if obs_danger >= DANGER_HARD_CUTOFF:
			hard_blocked[i] = 1
		elif check_ledge:
			var ledge_danger := _probe_slot_floor_and_lava(
				space,
				origin,
				slot_dir,
				ledge_dist,
				obstacle_mask,
				floor_cos
			)
			if ledge_danger > last_danger[i]:
				last_danger[i] = ledge_danger
			if ledge_danger >= DANGER_HARD_CUTOFF:
				hard_blocked[i] = 1

	# Mild neighbor bleed (0.08) from hard-blocked slots, never degrading a completely
	# clear primary forward slot so corridor / ramp travel stays straight at full speed.
	for i in NUM_SLOTS:
		if hard_blocked[i] == 1:
			var left_i := (i + NUM_SLOTS - 1) % NUM_SLOTS
			var right_i := (i + 1) % NUM_SLOTS
			if left_i != primary_slot or last_danger[left_i] > 0.0:
				last_danger[left_i] = maxf(last_danger[left_i], 0.08)
			if right_i != primary_slot or last_danger[right_i] > 0.0:
				last_danger[right_i] = maxf(last_danger[right_i], 0.08)

	# Apply directional momentum hysteresis: stronger when front is blocked so the actor
	# commits cleanly around wide 90 deg corners or lava trenches without oscillating.
	var front_blocked := hard_blocked[primary_slot] == 1
	if _prev_dir.length_squared() > 0.0001:
		var mom_w := WRAP_MOMENTUM_WEIGHT if front_blocked else MOMENTUM_WEIGHT
		for i in NUM_SLOTS:
			var align_prev := SLOT_DIRS[i].dot(_prev_dir)
			if align_prev > 0.0:
				last_interest[i] += mom_w * align_prev

	# 4. Select best safe slot and blend with safe neighbors.
	var best_idx := -1
	var best_score := -1.0
	for i in NUM_SLOTS:
		if last_danger[i] >= DANGER_HARD_CUTOFF:
			continue
		var score := last_interest[i] * (1.0 - last_danger[i])
		if score > best_score:
			best_score = score
			best_idx = i

	# Fallback: if all forward/side slots were blocked, inspect remaining rear slots too.
	if best_idx < 0 or best_score <= 0.001:
		for i in NUM_SLOTS:
			if last_interest[i] > 0.001:
				continue
			var slot_dir := SLOT_DIRS[i]
			var obs_d := _probe_slot_obstacle(
				space,
				shape_query,
				origin,
				sweep_center_y,
				slot_dir,
				probe_dist,
				floor_normal,
				floor_cos
			)
			var ledge_d := 0.0
			if obs_d < DANGER_HARD_CUTOFF and check_ledge:
				ledge_d = _probe_slot_floor_and_lava(
					space,
					origin,
					slot_dir,
					ledge_dist,
					obstacle_mask,
					floor_cos
				)
			last_danger[i] = maxf(last_danger[i], maxf(obs_d, ledge_d))
			if last_danger[i] < DANGER_HARD_CUTOFF:
				var rear_score := (0.25 + 0.1 * maxf(0.0, slot_dir.dot(side_bias_dir))) * (1.0 - last_danger[i])
				if _prev_dir.length_squared() > 0.0001:
					rear_score += WRAP_MOMENTUM_WEIGHT * maxf(0.0, slot_dir.dot(_prev_dir)) * (1.0 - last_danger[i])
				if rear_score > best_score:
					best_score = rear_score
					best_idx = i

	if best_idx < 0 or best_score <= 0.001:
		last_blocked_all = true
		_cached_dir = Vector3.ZERO
		return Vector3.ZERO

	var chosen := SLOT_DIRS[best_idx]
	if best_idx == primary_slot and last_danger[primary_slot] <= 0.05:
		# Desired heading itself is unobstructed: follow it directly without 30 deg slot quantization drift.
		chosen = flat_desired
	else:
		chosen = SLOT_DIRS[best_idx] * best_score
		for offset: int in [-1, 1]:
			var ni: int = (best_idx + offset + NUM_SLOTS) % NUM_SLOTS
			if last_danger[ni] >= DANGER_HARD_CUTOFF:
				continue
			var ns := last_interest[ni] * (1.0 - last_danger[ni])
			if ns > best_score * 0.65:
				chosen += SLOT_DIRS[ni] * (ns * 0.40)
		if chosen.length_squared() <= 0.0001:
			chosen = SLOT_DIRS[best_idx]
		else:
			chosen = chosen.normalized()

	# Smooth directional damping unless the chosen slot flips abruptly away from danger
	# or the forward primary slot just became hard-blocked (e.g. FlipTile opening).
	if _prev_dir.length_squared() > 0.0001 and _prev_dir.dot(chosen) > 0.25 \
			and last_danger[primary_slot] < DANGER_HARD_CUTOFF:
		var blended := _prev_dir.lerp(chosen, SMOOTH_BLEND)
		if blended.length_squared() > 0.0001:
			chosen = blended.normalized()

	_prev_dir = chosen
	_cached_dir = chosen
	return chosen


func _sample_ally_danger(
	space: PhysicsDirectSpaceState3D,
	body: CharacterBody3D,
	ally_radius: float,
	exclude: Array[RID]
) -> void:
	if ally_radius <= 0.1:
		return
	if _ally_sphere == null:
		_ally_sphere = SphereShape3D.new()
	_ally_sphere.radius = ally_radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _ally_sphere
	query.transform = Transform3D(Basis.IDENTITY, body.global_position + Vector3.UP * 0.9)
	query.collision_mask = CollisionLayers.ENEMIES
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.exclude = exclude
	var hits := space.intersect_shape(query, 8)
	var origin := body.global_position
	for hit in hits:
		var other := hit.get("collider") as Node3D
		if other == null or other == body:
			continue
		if absf(other.global_position.y - origin.y) > 1.15:
			continue
		var to_other := Vector3(other.global_position.x - origin.x, 0.0, other.global_position.z - origin.z)
		var dist := to_other.length()
		if dist >= ally_radius:
			continue
		var dir_to_other := Vector3(handedness, 0.0, 0.0) if dist < 0.001 else (to_other / dist)
		var proximity := clampf((ally_radius - dist) / ally_radius, 0.0, 1.0)
		for i in NUM_SLOTS:
			var align := SLOT_DIRS[i].dot(dir_to_other)
			if align > 0.15:
				# Cap ally danger at 0.80 (below DANGER_HARD_CUTOFF) so crowd avoidance
				# never pushes an enemy into a hard wall or lava hazard.
				var ally_d := minf(0.80, proximity * align * 0.82)
				if ally_d > last_danger[i]:
					last_danger[i] = ally_d


func _probe_slot_obstacle(
	space: PhysicsDirectSpaceState3D,
	query: PhysicsShapeQueryParameters3D,
	origin: Vector3,
	sweep_center_y: float,
	slot_dir: Vector3,
	probe_dist: float,
	floor_normal: Vector3,
	floor_cos: float
) -> float:
	# Project the probe slightly along the active floor slope when climbing a ramp so
	# walkable ramps are not misread as vertical walls.
	var motion_dir := slot_dir
	if floor_normal.y >= floor_cos and floor_normal.y < 0.999:
		var projected := slot_dir - floor_normal * slot_dir.dot(floor_normal)
		if projected.length_squared() > 0.01 and projected.y > 0.0:
			motion_dir = projected.normalized()
	var motion := motion_dir * probe_dist
	query.transform = Transform3D(Basis.IDENTITY, Vector3(origin.x, origin.y + sweep_center_y, origin.z))
	query.motion = motion
	var fractions := space.cast_motion(query)
	if fractions.size() < 2:
		return 0.0
	var safe_frac := float(fractions[0])
	var unsafe_frac := float(fractions[1])
	if safe_frac >= 0.999:
		return 0.0

	# Inspect what we hit: a walkable ramp surface (normal.y >= floor_cos) is not a wall.
	var rest_query := PhysicsShapeQueryParameters3D.new()
	rest_query.shape = query.shape
	rest_query.collision_mask = query.collision_mask
	rest_query.collide_with_bodies = true
	rest_query.collide_with_areas = false
	rest_query.exclude = query.exclude
	rest_query.transform = Transform3D(
		Basis.IDENTITY,
		query.transform.origin + motion * clampf(unsafe_frac, 0.0, 1.0)
	)
	var rest := space.get_rest_info(rest_query)
	if not rest.is_empty():
		var hit_normal: Vector3 = rest.get("normal", Vector3.ZERO)
		var col_id := int(rest.get("collider_id", 0))
		var collider := instance_from_id(col_id) if col_id != 0 else null
		if not GroundLocomotion3D.is_walkable_collider(collider):
			# Hard barrier (lava rim / ENEMY_TERRAIN_BOUNDARY): block aggressively.
			return 1.0 if safe_frac < 0.72 else clampf(1.0 - safe_frac * 0.4, 0.65, 1.0)
		if hit_normal.y >= floor_cos:
			return 0.0

	if safe_frac < 0.30:
		return 1.0
	return clampf(1.0 - safe_frac, 0.0, 1.0)


func _probe_slot_floor_and_lava(
	space: PhysicsDirectSpaceState3D,
	origin: Vector3,
	slot_dir: Vector3,
	ledge_dist: float,
	obstacle_mask: int,
	floor_cos: float
) -> float:
	var probe_pt := origin + slot_dir * ledge_dist
	var check_boundary := (obstacle_mask & CollisionLayers.ENEMY_TERRAIN_BOUNDARY) != 0
	if check_boundary:
		var rim_ray := PhysicsRayQueryParameters3D.create(
			Vector3(probe_pt.x, origin.y + 1.2, probe_pt.z),
			Vector3(probe_pt.x, origin.y - 0.9, probe_pt.z),
			CollisionLayers.ENEMY_TERRAIN_BOUNDARY
		)
		var rim_hit := space.intersect_ray(rim_ray)
		if not rim_hit.is_empty():
			var h_col: Object = rim_hit.get("collider")
			if h_col is Node and (
				bool((h_col as Node).get_meta("lava_hazard", false))
				or bool((h_col as Node).get_meta("flip_tile_hazard", false))
				or not GroundLocomotion3D.is_walkable_collider(h_col)
			):
				return 1.0

	var floor_ray := PhysicsRayQueryParameters3D.create(
		Vector3(probe_pt.x, origin.y + 0.95, probe_pt.z),
		Vector3(probe_pt.x, origin.y - 1.15, probe_pt.z),
		CollisionLayers.WORLD
	)
	var hit := space.intersect_ray(floor_ray)
	if hit.is_empty():
		return 1.0
	var normal: Vector3 = hit.get("normal", Vector3.ZERO)
	if normal.y < floor_cos:
		return 1.0
	var hit_pos: Vector3 = hit.get("position", origin)
	if absf(hit_pos.y - origin.y) > 0.80:
		return 1.0
	if not GroundLocomotion3D.is_walkable_collider(hit.get("collider")):
		return 1.0
	return 0.0


func _has_immediate_dynamic_boundary(
	space: PhysicsDirectSpaceState3D,
	origin: Vector3,
	dir: Vector3,
	dist: float
) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(
		origin + Vector3.UP * 0.65,
		origin + Vector3.UP * 0.65 + dir * dist,
		CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	)
	if not space.intersect_ray(ray).is_empty():
		return true
	var ahead := origin + dir * dist
	var down_ray := PhysicsRayQueryParameters3D.create(
		Vector3(ahead.x, origin.y + 1.2, ahead.z),
		Vector3(ahead.x, origin.y - 0.9, ahead.z),
		CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	)
	return not space.intersect_ray(down_ray).is_empty()
