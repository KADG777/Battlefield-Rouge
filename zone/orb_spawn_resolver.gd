class_name OrbSpawnResolver
extends RefCounted
## Deterministic safe spatial resolver for spawning the TalentOrb in front of the
## player after a combat room clear.
##
## Uses zero global RNG (AC-07 safe). Evaluates candidate ground positions in
## strict priority rings:
##   1. Forward sightline (directly in front of the player's facing direction)
##   2. Forward visual fan (±22°, ±42°, ±65°)
##   3. Peripheral / rear safe ring around the player (±90°..180°)
##   4. Navigation mesh nearest reachable point near the player
##   5. Player standing floor / gate fallback (never midair or inside an abyss)

const FORWARD_DISTANCES := [3.4, 2.7, 4.1, 2.1]
const FAN_ANGLES_DEG := [22.0, -22.0, 42.0, -42.0, 65.0, -65.0]
const FAN_DISTANCES := [3.2, 2.5, 4.0, 2.0]
const SURROUND_ANGLES_DEG := [90.0, -90.0, 120.0, -120.0, 150.0, -150.0, 180.0]
const SURROUND_DISTANCES := [2.8, 2.2, 3.6, 1.7]

## Footplate stability offsets: all four cardinal probes must hit solid floor so
## the orb never dangles half-off a cliff or abyss lip.
const FOOTPLATE_OFFSETS := [
	Vector3(0.65, 0.0, 0.0),
	Vector3(-0.65, 0.0, 0.0),
	Vector3(0.0, 0.0, 0.65),
	Vector3(0.0, 0.0, -0.65),
]

const MIN_FLOOR_NORMAL_Y := 0.75
const MIN_FOOTPLATE_NORMAL_Y := 0.70
const MAX_STEP_UP_Y := 0.45
const MAX_STEP_DOWN_Y := 1.0
const PROBE_UP_MARGIN := 1.15
const PROBE_DOWN_MARGIN := 4.5
const PLAYER_FLOOR_UP_MARGIN := 0.85
const PLAYER_FLOOR_MAX_UP := 0.25
const MAX_FLOOR_PIERCE_STEPS := 6
const MAX_FOOTPLATE_STEP_Y := 0.45
const MIN_LOCAL_GROUND_Y := -8.0
const CLEARANCE_RADIUS := 0.68
const CLEARANCE_HEIGHT := 1.85
const CLEARANCE_CENTER_Y := 1.28
const LOS_HEIGHT := 1.1
const NAV_MAX_XZ_DRIFT := 1.15
const NAV_MAX_Y_DRIFT := 0.65
const NAV_PATH_END_TOLERANCE := 1.35

static var _clearance_shape: CapsuleShape3D


static func resolve(
	stage: Node3D,
	player: Node3D,
	nav_map: RID = RID(),
	gate_local: Vector3 = Vector3.ZERO
) -> Dictionary:
	if not is_instance_valid(stage) or stage.get_world_3d() == null:
		return _result(gate_local, gate_local.y, &"gate_fallback", 0.0, 0.0)
	var space := stage.get_world_3d().direct_space_state
	if space == null:
		return _result(gate_local, gate_local.y, &"gate_fallback", 0.0, 0.0)
	if not is_instance_valid(player):
		return _fallback_near_anchor(stage, space, gate_local, Vector3(0.0, 0.0, 1.0), &"gate_fallback")

	var player_world := player.global_position
	var forward := _player_flat_forward(player, stage.to_global(gate_local) - player_world)
	var exclude_rids := _player_exclude_rids(player)
	var player_floor_y := _resolve_player_floor_y(space, player_world, exclude_rids)
	var player_floor_world := Vector3(player_world.x, player_floor_y, player_world.z)
	var use_nav := _nav_map_ready(nav_map)

	# 1. Primary sightline directly in front of the player.
	for dist in FORWARD_DISTANCES:
		var cand := _validate_candidate(
			stage, space, player_floor_world, player_floor_world + forward * dist,
			nav_map, use_nav, exclude_rids, &"forward", dist, 0.0
		)
		if not cand.is_empty():
			return cand

	# 2. Forward visual fan (still naturally in view when a wall/pillar blocks dead-ahead).
	for angle_deg in FAN_ANGLES_DEG:
		var dir := forward.rotated(Vector3.UP, deg_to_rad(angle_deg))
		for dist in FAN_DISTANCES:
			var cand := _validate_candidate(
				stage, space, player_floor_world, player_floor_world + dir * dist,
				nav_map, use_nav, exclude_rids, &"forward_fan", dist, angle_deg
			)
			if not cand.is_empty():
				return cand

	# 3. Peripheral and rear safe ring around the player (cornered / cliff-edge fallback).
	for angle_deg in SURROUND_ANGLES_DEG:
		var dir := forward.rotated(Vector3.UP, deg_to_rad(angle_deg))
		for dist in SURROUND_DISTANCES:
			var cand := _validate_candidate(
				stage, space, player_floor_world, player_floor_world + dir * dist,
				nav_map, use_nav, exclude_rids, &"surround_fallback", dist, angle_deg
			)
			if not cand.is_empty():
				return cand

	# 4. Navigation mesh closest walkable point near the player's front or position.
	if use_nav:
		for probe_world in [
			player_floor_world + forward * 3.0,
			player_floor_world - forward * 2.4,
			player_floor_world,
		]:
			var snapped := NavigationServer3D.map_get_closest_point(nav_map, probe_world)
			if snapped == Vector3.ZERO and probe_world.length() > 4.0:
				continue
			var delta_xz := Vector2(snapped.x - player_floor_world.x, snapped.z - player_floor_world.z)
			if delta_xz.length() < 0.8:
				continue
			var cand := _validate_candidate(
				stage, space, player_floor_world, snapped,
				nav_map, use_nav, exclude_rids, &"nav_fallback",
				delta_xz.length(), _signed_angle_deg(forward, Vector3(delta_xz.x, 0.0, delta_xz.y))
			)
			if not cand.is_empty():
				return cand

	# 5. Relaxed player-adjacent floor check (drop footplate margin for very narrow ledges).
	for angle_deg in [0.0, 45.0, -45.0, 90.0, -90.0, 180.0]:
		var dir := forward.rotated(Vector3.UP, deg_to_rad(angle_deg))
		for dist in [2.2, 1.5]:
			var cand := _validate_candidate(
				stage, space, player_floor_world, player_floor_world + dir * dist,
				nav_map, false, exclude_rids, &"surround_fallback", dist, angle_deg, false
			)
			if not cand.is_empty():
				return cand

	# 6. Ultimate fallback: player's own standing floor or gate anchor.
	var under := _probe_floor(
		space, player_floor_world, exclude_rids,
		PLAYER_FLOOR_UP_MARGIN, PROBE_DOWN_MARGIN, player_floor_y + PLAYER_FLOOR_MAX_UP
	)
	if not under.is_empty():
		var local_under := stage.to_local(under["position"] as Vector3)
		if local_under.y >= MIN_LOCAL_GROUND_Y:
			return _result(local_under, local_under.y, &"player_fallback", 0.0, 0.0)

	return _fallback_near_anchor(stage, space, gate_local, forward, &"gate_fallback")


static func _validate_candidate(
	stage: Node3D,
	space: PhysicsDirectSpaceState3D,
	player_world: Vector3,
	probe_world: Vector3,
	nav_map: RID,
	use_nav: bool,
	exclude_rids: Array[RID],
	source: StringName,
	distance: float,
	angle_deg: float,
	require_footplate := true
) -> Dictionary:
	# 1. Floor hit beneath candidate XZ, piercing past overhead arches/ledges above reachable step-up.
	var floor_hit := _probe_floor(
		space,
		Vector3(probe_world.x, player_world.y, probe_world.z),
		exclude_rids,
		PROBE_UP_MARGIN,
		PROBE_DOWN_MARGIN,
		player_world.y + MAX_STEP_UP_Y
	)
	if floor_hit.is_empty():
		return {}
	if (floor_hit["normal"] as Vector3).y < MIN_FLOOR_NORMAL_Y:
		return {}
	var floor_world: Vector3 = floor_hit["position"]
	var step_dy := floor_world.y - player_world.y
	if step_dy > MAX_STEP_UP_Y or step_dy < -MAX_STEP_DOWN_Y:
		return {}
	var floor_local := stage.to_local(floor_world)
	if floor_local.y < MIN_LOCAL_GROUND_Y:
		return {}

	# 2. Five-point footplate check so the orb never overhangs a chasm or ledge.
	if require_footplate:
		for offset in FOOTPLATE_OFFSETS:
			var edge_hit := _probe_floor(
				space,
				Vector3(floor_world.x + offset.x, floor_world.y, floor_world.z + offset.z),
				exclude_rids,
				0.9,
				1.2,
				floor_world.y + MAX_FOOTPLATE_STEP_Y
			)
			if edge_hit.is_empty():
				return {}
			if (edge_hit["normal"] as Vector3).y < MIN_FOOTPLATE_NORMAL_Y:
				return {}
			var edge_y: float = (edge_hit["position"] as Vector3).y
			if absf(edge_y - floor_world.y) > MAX_FOOTPLATE_STEP_Y:
				return {}

	# 3. Capsule volume clearance against WORLD walls/pillars and BOUNDARY walls.
	if _clearance_shape == null:
		_clearance_shape = CapsuleShape3D.new()
		_clearance_shape.radius = CLEARANCE_RADIUS
		_clearance_shape.height = CLEARANCE_HEIGHT
	var shape_query := PhysicsShapeQueryParameters3D.new()
	shape_query.shape = _clearance_shape
	shape_query.transform = Transform3D(Basis.IDENTITY, floor_world + Vector3.UP * CLEARANCE_CENTER_Y)
	shape_query.collision_mask = CollisionLayers.WORLD | CollisionLayers.BOUNDARY
	shape_query.exclude = exclude_rids
	if not space.intersect_shape(shape_query, 1).is_empty():
		return {}

	# 4. Unobstructed line-of-sight from player chest/eye height to the orb centre.
	var los_from := player_world + Vector3.UP * LOS_HEIGHT
	var los_to := floor_world + Vector3.UP * LOS_HEIGHT
	var los_ray := PhysicsRayQueryParameters3D.create(
		los_from, los_to, CollisionLayers.WORLD | CollisionLayers.BOUNDARY
	)
	los_ray.exclude = exclude_rids
	if not space.intersect_ray(los_ray).is_empty():
		return {}

	# 5. Optional navigation mesh reachability (excludes Wrath lava / disconnected islands).
	if use_nav:
		var closest := NavigationServer3D.map_get_closest_point(nav_map, floor_world)
		var drift_xz := Vector2(closest.x - floor_world.x, closest.z - floor_world.z).length()
		if drift_xz > NAV_MAX_XZ_DRIFT or absf(closest.y - floor_world.y) > NAV_MAX_Y_DRIFT:
			return {}
		var player_nav := NavigationServer3D.map_get_closest_point(nav_map, player_world)
		var path := NavigationServer3D.map_get_path(nav_map, player_nav, closest, true)
		if path.is_empty():
			return {}
		var end_point: Vector3 = path[path.size() - 1]
		var end_drift := Vector2(end_point.x - closest.x, end_point.z - closest.z).length()
		if end_drift > NAV_PATH_END_TOLERANCE:
			return {}

	var actual_xz := Vector2(floor_world.x - player_world.x, floor_world.z - player_world.z).length()
	return _result(floor_local, floor_local.y, source, actual_xz if actual_xz > 0.01 else distance, angle_deg)


static func _resolve_player_floor_y(
	space: PhysicsDirectSpaceState3D,
	player_world: Vector3,
	exclude_rids: Array[RID]
) -> float:
	var hit := _probe_floor(
		space,
		player_world,
		exclude_rids,
		PLAYER_FLOOR_UP_MARGIN,
		PROBE_DOWN_MARGIN,
		player_world.y + PLAYER_FLOOR_MAX_UP
	)
	if hit.is_empty():
		return player_world.y
	return (hit["position"] as Vector3).y


static func _probe_floor(
	space: PhysicsDirectSpaceState3D,
	reference_world: Vector3,
	exclude_rids: Array[RID],
	up_margin := PROBE_UP_MARGIN,
	down_margin := PROBE_DOWN_MARGIN,
	max_hit_y := INF
) -> Dictionary:
	var top_y := reference_world.y + up_margin
	var bot_y := reference_world.y - down_margin
	for _step in MAX_FLOOR_PIERCE_STEPS:
		if top_y <= bot_y + 0.05:
			return {}
		var from := Vector3(reference_world.x, top_y, reference_world.z)
		var to := Vector3(reference_world.x, bot_y, reference_world.z)
		var ray := PhysicsRayQueryParameters3D.create(from, to, CollisionLayers.WORLD)
		ray.exclude = exclude_rids
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			return {}
		var hit_y := (hit["position"] as Vector3).y
		var normal_y := (hit["normal"] as Vector3).y
		if hit_y <= max_hit_y + 0.001 and normal_y >= MIN_FOOTPLATE_NORMAL_Y:
			return hit
		top_y = hit_y - 0.05
	return {}


static func _player_flat_forward(player: Node3D, fallback_dir: Vector3) -> Vector3:
	var raw := Vector3.ZERO
	if player.has_method("facing_direction"):
		raw = player.call("facing_direction")
	else:
		raw = -player.global_basis.z
	raw.y = 0.0
	if raw.length_squared() > 0.0004:
		return raw.normalized()
	var alt := -player.global_basis.z
	alt.y = 0.0
	if alt.length_squared() > 0.0004:
		return alt.normalized()
	var fb := Vector3(fallback_dir.x, 0.0, fallback_dir.z)
	if fb.length_squared() > 0.0004:
		return fb.normalized()
	return Vector3(0.0, 0.0, -1.0)


static func _player_exclude_rids(player: Node3D) -> Array[RID]:
	var rids: Array[RID] = []
	if player is CollisionObject3D:
		rids.append((player as CollisionObject3D).get_rid())
	return rids


static func _nav_map_ready(nav_map: RID) -> bool:
	if not nav_map.is_valid():
		return false
	return NavigationServer3D.map_get_iteration_id(nav_map) > 0


static func _signed_angle_deg(from_dir: Vector3, to_dir: Vector3) -> float:
	if from_dir.length_squared() < 0.0001 or to_dir.length_squared() < 0.0001:
		return 0.0
	return rad_to_deg(from_dir.normalized().signed_angle_to(to_dir.normalized(), Vector3.UP))


static func _fallback_near_anchor(
	stage: Node3D,
	space: PhysicsDirectSpaceState3D,
	anchor_local: Vector3,
	forward_world: Vector3,
	source: StringName
) -> Dictionary:
	var anchor_world := stage.to_global(anchor_local)
	var offset_world := anchor_world + Vector3(0.0, 0.0, 1.95)
	if forward_world.length_squared() > 0.01:
		offset_world = anchor_world + forward_world.normalized() * 1.95
	var hit := _probe_floor(
		space, offset_world, [], PROBE_UP_MARGIN, PROBE_DOWN_MARGIN, anchor_world.y + MAX_STEP_UP_Y
	)
	if not hit.is_empty() and (hit["normal"] as Vector3).y >= MIN_FOOTPLATE_NORMAL_Y:
		var local_pt := stage.to_local(hit["position"] as Vector3)
		if local_pt.y >= anchor_local.y - MAX_STEP_DOWN_Y and local_pt.y >= MIN_LOCAL_GROUND_Y:
			return _result(local_pt, local_pt.y, source, 0.0, 0.0)
	var fallback_pt := anchor_local + Vector3(0.0, 0.0, 1.95)
	return _result(fallback_pt, anchor_local.y, source, 0.0, 0.0)


static func _result(
	position_local: Vector3,
	ground_y: float,
	source: StringName,
	distance: float,
	angle_deg: float
) -> Dictionary:
	return {
		"position": Vector3(position_local.x, ground_y, position_local.z),
		"ground_y": ground_y,
		"source": source,
		"distance": distance,
		"angle_deg": angle_deg,
	}
