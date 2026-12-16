class_name TacticalQuery3D
extends RefCounted
## Lightweight 3D Environment Query System (EQS) for deterministic tactical
## positioning with layered 3D candidate generation, cheap-to-expensive filtering,
## real muzzle/spawn LOS + wall clearance checks, hysteresis scoring, and a
## per-stage deterministic frame-budgeted query queue.
##
## Architecture contract:
## - Strictly lives in components/; does not depend on actors/ or zone/.
## - Zero global randf() calls and zero cross-run static mutable state (AC-07).

const DEFAULT_MAX_REQUESTS_PER_FRAME := 2
const DEFAULT_MAX_RAYS_PER_REQUEST := 16
const DEFAULT_RING_RATIOS: Array[float] = [0.45, 0.75, 0.95]
const DEFAULT_MUZZLE_FORWARD := 0.60
const DEFAULT_MUZZLE_HEIGHT := 1.40
const DEFAULT_AIM_HEIGHT := 1.00
const DEFAULT_WALL_CLEARANCE_MARGIN := 0.15
const DEFAULT_PATH_DETOUR_RATIO := 1.80
const DEFAULT_PATH_SHORT_FLOOR := 3.0
const DEFAULT_NAV_SNAP_FLAT := 1.85
const DEFAULT_NAV_SNAP_VERTICAL := 1.65
const DEFAULT_END_GAP := 1.25
const DEFAULT_END_HEIGHT := 1.35
const DEFAULT_SPACING := 2.40
const DEFAULT_COVER_NEAR := 1.65
const DEFAULT_VANTAGE_NEAR := 1.65
const DEFAULT_HYSTERESIS_RADIUS := 1.50
const DEFAULT_LOS_LATERAL_OFFSET := 0.12
const VOXEL_XZ := 0.85
const VOXEL_Y := 0.90

var max_requests_per_frame := DEFAULT_MAX_REQUESTS_PER_FRAME
var max_rays_per_request := DEFAULT_MAX_RAYS_PER_REQUEST
## Optional wakeup callback invoked when a request is queued (e.g. RealmStage
## re-enables _physics_process while tactical queries are pending).
var on_enqueued: Callable

var _queue: Array[Dictionary] = []
var _enqueue_seq := 0
var _last_step_frame := -1
var _requests_executed_total := 0
var _last_frame_executed := 0


func _init(p_max_requests_per_frame: int = DEFAULT_MAX_REQUESTS_PER_FRAME,
		p_max_rays_per_request: int = DEFAULT_MAX_RAYS_PER_REQUEST) -> void:
	max_requests_per_frame = clampi(p_max_requests_per_frame, 1, 2)
	max_rays_per_request = clampi(p_max_rays_per_request, 1, DEFAULT_MAX_RAYS_PER_REQUEST)


func clear() -> void:
	_queue.clear()
	_enqueue_seq = 0
	_last_step_frame = -1
	_last_frame_executed = 0


func pending_count() -> int:
	return _queue.size()


func has_pending() -> bool:
	return not _queue.is_empty()


func last_frame_executed() -> int:
	return _last_frame_executed


func total_executed() -> int:
	return _requests_executed_total


## Enqueue or replace an owner's pending tactical query.
## Deterministic ordering: priority ascending, then owner serial ascending, then
## enqueue sequence ascending (never uses object memory address or randf()).
func enqueue(
	owner: Object,
	serial: int,
	request: Dictionary,
	callback: Callable,
	priority: int = 0
) -> void:
	if not is_instance_valid(owner) or not callback.is_valid():
		return
	var owner_id := owner.get_instance_id()
	for i in _queue.size():
		if int(_queue[i]["owner_id"]) == owner_id:
			_queue[i]["owner"] = owner
			_queue[i]["serial"] = serial
			_queue[i]["priority"] = priority
			_queue[i]["request"] = request
			_queue[i]["callback"] = callback
			_sort_queue()
			if on_enqueued.is_valid():
				on_enqueued.call()
			return
	_enqueue_seq += 1
	_queue.append({
		"owner_id": owner_id,
		"owner": owner,
		"serial": serial,
		"priority": priority,
		"seq": _enqueue_seq,
		"request": request,
		"callback": callback,
	})
	_sort_queue()
	if on_enqueued.is_valid():
		on_enqueued.call()


func cancel(owner: Object) -> void:
	if owner == null:
		return
	var owner_id := owner.get_instance_id()
	for i in range(_queue.size() - 1, -1, -1):
		if int(_queue[i]["owner_id"]) == owner_id:
			_queue.remove_at(i)


## Executes up to `max_requests_per_frame` queued tactical queries for the given
## physics frame. Returns the number of queries actually evaluated this frame.
func step_physics_frame(frame_id: int) -> int:
	if _last_step_frame == frame_id:
		return 0
	_last_step_frame = frame_id
	_last_frame_executed = 0
	if _queue.is_empty():
		return 0
	var budget := clampi(max_requests_per_frame, 1, 2)
	var executed := 0
	while executed < budget and not _queue.is_empty():
		var entry: Dictionary = _queue.pop_front()
		var owner: Object = entry.get("owner")
		if not is_instance_valid(owner):
			continue
		if owner is Node and not (owner as Node).is_inside_tree():
			continue
		var cb: Callable = entry["callback"]
		if not cb.is_valid():
			continue
		var req: Dictionary = entry["request"]
		if not req.has("max_rays"):
			req["max_rays"] = max_rays_per_request
		else:
			req["max_rays"] = mini(int(req["max_rays"]), max_rays_per_request)
		var result := evaluate(req)
		executed += 1
		_requests_executed_total += 1
		cb.call(result)
	_last_frame_executed = executed
	return executed


func _sort_queue() -> void:
	# Explicit deterministic insertion sort (avoids any tie-break drift).
	for i in range(1, _queue.size()):
		var cur := _queue[i]
		var j := i - 1
		while j >= 0 and _entry_precedes(cur, _queue[j]):
			_queue[j + 1] = _queue[j]
			j -= 1
		_queue[j + 1] = cur


static func _entry_precedes(a: Dictionary, b: Dictionary) -> bool:
	var pa := int(a["priority"])
	var pb := int(b["priority"])
	if pa != pb:
		return pa < pb
	var sa := int(a["serial"])
	var sb := int(b["serial"])
	if sa != sb:
		return sa < sb
	return int(a["seq"]) < int(b["seq"])


## Synchronously evaluates a single 3D tactical position query.
## Request dictionary keys:
## - space: PhysicsDirectSpaceState3D (required)
## - nav_map: RID (required)
## - self_pos: Vector3 (required)
## - target_pos: Vector3 (required)
## - target_forward: Vector3 (optional, horizontal aim/facing of target for flank score)
## - current_pos: Vector3 (optional, Vector3.INF if none, enables hysteresis)
## - ideal_range: float (default 0.75 * max_range)
## - min_range: float (default 4.0)
## - max_range: float (default 18.0)
## - max_vertical_diff: float (default 6.0)
## - spacing: float (default 2.4, 3D Euclidean spacing)
## - capsule_radius: float (default 0.40)
## - capsule_height: float (default 1.80)
## - muzzle_height: float (default 1.40)
## - muzzle_forward: float (default 0.60)
## - aim_height: float (default 1.00)
## - max_rays: int (clamped to <= 16)
## - path_detour_ratio: float (default 1.8)
## - cover_positions: Array[Vector3] (optional)
## - vantage_positions: Array[Vector3] (optional)
## - occupied_positions: Array[Vector3] (optional)
## - exclude: Array[RID] (optional)
## - require_los: bool (default true)
static func evaluate(request: Dictionary) -> Dictionary:
	var empty_result := {
		"ok": false,
		"position": Vector3.INF,
		"score": -INF,
		"rays_used": 0,
		"candidates_generated": 0,
		"candidates_tested": 0,
	}
	var space: PhysicsDirectSpaceState3D = request.get("space") as PhysicsDirectSpaceState3D
	var nav_map: RID = request.get("nav_map", RID())
	if space == null or not nav_map.is_valid():
		return empty_result
	if NavigationServer3D.map_get_iteration_id(nav_map) == 0 \
			or NavigationServer3D.map_get_regions(nav_map).is_empty():
		return empty_result

	var self_pos: Vector3 = request.get("self_pos", Vector3.ZERO)
	var target_pos: Vector3 = request.get("target_pos", Vector3.ZERO)
	var target_forward: Vector3 = request.get("target_forward", Vector3.ZERO)
	var current_pos: Vector3 = request.get("current_pos", Vector3.INF)
	var min_range := maxf(0.5, float(request.get("min_range", 4.0)))
	var max_range := maxf(min_range + 1.0, float(request.get("max_range", 18.0)))
	var ideal_range := clampf(float(request.get("ideal_range", max_range * 0.72)), min_range, max_range)
	var max_vertical_diff := maxf(0.5, float(request.get("max_vertical_diff", 6.0)))
	var spacing := maxf(0.0, float(request.get("spacing", DEFAULT_SPACING)))
	var capsule_r := maxf(0.15, float(request.get("capsule_radius", 0.40)))
	var capsule_h := maxf(0.80, float(request.get("capsule_height", 1.80)))
	var muzzle_height := float(request.get("muzzle_height", DEFAULT_MUZZLE_HEIGHT))
	var muzzle_forward := maxf(0.0, float(request.get("muzzle_forward", DEFAULT_MUZZLE_FORWARD)))
	var aim_height := float(request.get("aim_height", DEFAULT_AIM_HEIGHT))
	var max_rays := clampi(int(request.get("max_rays", DEFAULT_MAX_RAYS_PER_REQUEST)), 1, DEFAULT_MAX_RAYS_PER_REQUEST)
	var detour_ratio := maxf(1.0, float(request.get("path_detour_ratio", DEFAULT_PATH_DETOUR_RATIO)))
	var require_los := bool(request.get("require_los", true))
	var cover_positions: Array = request.get("cover_positions", [])
	var vantage_positions: Array = request.get("vantage_positions", [])
	var occupied_positions: Array = request.get("occupied_positions", [])
	var blacklist_positions: Array = request.get("blacklist_positions", [])
	var blacklist_radius := maxf(0.5, float(request.get("blacklist_radius", 2.2)))
	var blacklist_radius_sq := blacklist_radius * blacklist_radius
	var nav_layers := int(request.get("navigation_layers", GroundLocomotion3D.NAV_LAYER_GROUND))
	var exclude: Array[RID] = []
	if request.has("exclude"):
		exclude = request["exclude"]

	# --- Stage 1: 3D Multi-layer Generator + NavMesh projection + spatial hash dedup ---
	var candidates := _generate_candidates(
		nav_map,
		self_pos,
		target_pos,
		current_pos,
		min_range,
		max_range,
		cover_positions,
		vantage_positions
	)
	empty_result["candidates_generated"] = candidates.size()
	if candidates.is_empty():
		return empty_result

	# --- Stage 2: Cheap mathematical filters (range, vertical delta, 3D spacing) ---
	var spacing_sq := spacing * spacing
	var filtered: Array[Dictionary] = []
	var target_fwd_flat := Vector3(target_forward.x, 0.0, target_forward.z)
	if target_fwd_flat.length_squared() > 0.0001:
		target_fwd_flat = target_fwd_flat.normalized()
	else:
		var self_to_target := Vector3(target_pos.x - self_pos.x, 0.0, target_pos.z - self_pos.z)
		target_fwd_flat = -self_to_target.normalized() if self_to_target.length_squared() > 0.0001 else Vector3.FORWARD

	for cand: Dictionary in candidates:
		var point: Vector3 = cand["point"]
		var flat_gap := Vector2(point.x - target_pos.x, point.z - target_pos.z).length()
		if flat_gap < min_range or flat_gap > max_range:
			continue
		if absf(point.y - target_pos.y) > max_vertical_diff:
			continue
		if spacing_sq > 0.0 and _is_occupied_3d(point, spacing_sq, occupied_positions):
			continue
		if not blacklist_positions.is_empty() and _is_occupied_3d(point, blacklist_radius_sq, blacklist_positions):
			continue
		# Pre-score cheap heuristics so the 16-ray LOS budget tests the strongest
		# tactical candidates first in strictly deterministic order.
		var straight_dist := point.distance_to(self_pos)
		var range_fit := 1.0 - clampf(absf(flat_gap - ideal_range) / maxf(max_range * 0.65, 1.0), 0.0, 1.0)
		var dist_fit := 1.0 - clampf(straight_dist / maxf(max_range * 1.6, 8.0), 0.0, 1.0)
		var flank_fit := _flank_score(point, target_pos, target_fwd_flat)
		var cover_bonus := 0.85 if bool(cand["is_cover"]) else (0.55 if _is_near_any(point, cover_positions, DEFAULT_COVER_NEAR) else 0.0)
		var vantage_bonus := 0.65 if (bool(cand["is_vantage"]) or _is_near_any(point, vantage_positions, DEFAULT_VANTAGE_NEAR)) else 0.0
		if point.y > target_pos.y + 0.55:
			vantage_bonus = maxf(vantage_bonus, 0.40)
		var hyst_bonus := 0.0
		if current_pos != Vector3.INF and current_pos.distance_to(point) <= DEFAULT_HYSTERESIS_RADIUS:
			hyst_bonus = 0.90
		var ally_spread := _ally_spread_score(point, spacing, occupied_positions)
		cand["flat_gap"] = flat_gap
		cand["straight_dist"] = straight_dist
		cand["range_fit"] = range_fit
		cand["flank_fit"] = flank_fit
		cand["cover_bonus"] = cover_bonus
		cand["vantage_bonus"] = vantage_bonus
		cand["hyst_bonus"] = hyst_bonus
		cand["ally_spread"] = ally_spread
		cand["pre_score"] = range_fit * 2.4 + dist_fit * 1.4 + flank_fit * 0.9 \
			+ cover_bonus + vantage_bonus + hyst_bonus + ally_spread * 1.1
		filtered.append(cand)

	if filtered.is_empty():
		return empty_result

	_sort_candidates_desc(filtered)

	# --- Stage 3: Expensive filters (NavMesh reachability/detour, wall clearance, real muzzle LOS) ---
	var clearance_shape := SphereShape3D.new()
	clearance_shape.radius = capsule_r + DEFAULT_WALL_CLEARANCE_MARGIN
	var clearance_y := maxf(clearance_shape.radius + 0.28, minf(capsule_h * 0.55, 1.15))
	var target_torso := target_pos + Vector3.UP * aim_height

	var best_pos := Vector3.INF
	var best_score := -INF
	var rays_used := 0
	var candidates_tested := 0

	for cand: Dictionary in filtered:
		if require_los and rays_used >= max_rays:
			break
		var point: Vector3 = cand["point"]
		var straight_dist := float(cand["straight_dist"])

		# 3a. NavMesh reachability + detour ratio check.
		var path := GroundLocomotion3D.query_nav_path(nav_map, self_pos, point, true, nav_layers)
		if path.is_empty():
			continue
		var last_pt := path[path.size() - 1]
		if Vector2(last_pt.x - point.x, last_pt.z - point.z).length() > DEFAULT_END_GAP \
				or absf(last_pt.y - point.y) > DEFAULT_END_HEIGHT:
			continue
		var path_len := _path_length(path)
		var max_allowed_path := maxf(straight_dist * detour_ratio, DEFAULT_PATH_SHORT_FLOOR)
		if path_len > max_allowed_path:
			continue

		# 3b. Wall clearance check around candidate stance (capsule_r + 0.15m).
		if not _has_wall_clearance(space, point, clearance_y, clearance_shape, exclude):
			continue

		candidates_tested += 1

		# 3c. Real muzzle/spawn point (with +0.6m forward offset) dual-ray LOS check.
		if require_los:
			var remaining_rays := max_rays - rays_used
			if remaining_rays <= 0:
				break
			var los_res := _check_muzzle_los(
				space,
				point,
				target_torso,
				muzzle_height,
				muzzle_forward,
				exclude,
				remaining_rays
			)
			rays_used += int(los_res["rays"])
			if bool(los_res.get("budget_exhausted", false)):
				break
			if not bool(los_res["clear"]):
				continue

		# --- Stage 4: Full Scorer + Hysteresis ---
		var path_score := 1.0 - clampf(path_len / maxf(max_range * 1.8, 8.0), 0.0, 1.0)
		var score := float(cand["range_fit"]) * 2.4 \
			+ path_score * 1.8 \
			+ float(cand["flank_fit"]) * 0.9 \
			+ float(cand["cover_bonus"]) \
			+ float(cand["vantage_bonus"]) \
			+ float(cand["hyst_bonus"]) \
			+ float(cand["ally_spread"]) * 1.1
		if score > best_score:
			best_score = score
			best_pos = point

	return {
		"ok": best_pos != Vector3.INF,
		"position": best_pos,
		"score": best_score,
		"rays_used": rays_used,
		"candidates_generated": candidates.size(),
		"candidates_tested": candidates_tested,
	}


static func _generate_candidates(
	nav_map: RID,
	self_pos: Vector3,
	target_pos: Vector3,
	current_pos: Vector3,
	min_range: float,
	max_range: float,
	cover_positions: Array,
	vantage_positions: Array
) -> Array[Dictionary]:
	var dedup: Dictionary = {}
	var ordered_keys: Array[Vector3i] = []

	var add_raw := func(raw: Vector3, is_cover: bool, is_vantage: bool, is_current: bool) -> void:
		var snapped := NavigationServer3D.map_get_closest_point(nav_map, raw)
		if Vector2(snapped.x - raw.x, snapped.z - raw.z).length() > DEFAULT_NAV_SNAP_FLAT:
			return
		if absf(snapped.y - raw.y) > DEFAULT_NAV_SNAP_VERTICAL:
			return
		var key := Vector3i(
			int(floor(snapped.x / VOXEL_XZ)),
			int(floor(snapped.y / VOXEL_Y)),
			int(floor(snapped.z / VOXEL_XZ))
		)
		if dedup.has(key):
			var existing: Dictionary = dedup[key]
			existing["is_cover"] = bool(existing["is_cover"]) or is_cover
			existing["is_vantage"] = bool(existing["is_vantage"]) or is_vantage
			existing["is_current"] = bool(existing["is_current"]) or is_current
			return
		dedup[key] = {
			"point": snapped,
			"is_cover": is_cover,
			"is_vantage": is_vantage,
			"is_current": is_current,
			"order": ordered_keys.size(),
		}
		ordered_keys.append(key)

	if current_pos != Vector3.INF:
		add_raw.call(current_pos, false, false, true)

	for pt in cover_positions:
		if pt is Vector3:
			add_raw.call(pt as Vector3, true, false, false)

	for pt in vantage_positions:
		if pt is Vector3:
			add_raw.call(pt as Vector3, false, true, false)

	# 3 altitude bands: target.y, self.y, mid_y (deduplicated when close).
	var layers: Array[float] = [target_pos.y]
	if absf(self_pos.y - target_pos.y) >= 0.40:
		layers.append(self_pos.y)
		var mid_y := (target_pos.y + self_pos.y) * 0.5
		if absf(mid_y - target_pos.y) >= 0.40 and absf(mid_y - self_pos.y) >= 0.40:
			layers.append(mid_y)

	# Dynamic range rings [0.45R, 0.75R, 0.95R] x 12 deterministic directions.
	var radii: Array[float] = []
	for ratio: float in DEFAULT_RING_RATIOS:
		var r := clampf(max_range * ratio, min_range, max_range)
		var dup := false
		for existing_r: float in radii:
			if absf(existing_r - r) < 0.60:
				dup = true
				break
		if not dup:
			radii.append(r)

	for layer_y: float in layers:
		for radius: float in radii:
			for dir: Vector3 in ContextSteering3D.SLOT_DIRS:
				var sample := Vector3(
					target_pos.x + dir.x * radius,
					layer_y,
					target_pos.z + dir.z * radius
				)
				add_raw.call(sample, false, false, false)

	var result: Array[Dictionary] = []
	for key: Vector3i in ordered_keys:
		result.append(dedup[key])
	return result


static func _is_occupied_3d(point: Vector3, spacing_sq: float, occupied_positions: Array) -> bool:
	for occ in occupied_positions:
		if occ is Vector3 and (occ as Vector3).distance_squared_to(point) < spacing_sq:
			return true
	return false


static func _is_near_any(point: Vector3, anchors: Array, max_dist: float) -> bool:
	var max_sq := max_dist * max_dist
	for a in anchors:
		if a is Vector3 and (a as Vector3).distance_squared_to(point) <= max_sq:
			return true
	return false


static func _flank_score(point: Vector3, target_pos: Vector3, target_fwd_flat: Vector3) -> float:
	var from_target := Vector3(point.x - target_pos.x, 0.0, point.z - target_pos.z)
	if from_target.length_squared() <= 0.0001:
		return 0.0
	var dot_val := from_target.normalized().dot(target_fwd_flat)
	# Peak flank around 60-95 degrees off the target's front line (dot ~ 0.0..0.45).
	return 1.0 - clampf(absf(dot_val - 0.15) / 1.15, 0.0, 1.0)


static func _ally_spread_score(point: Vector3, spacing: float, occupied_positions: Array) -> float:
	if occupied_positions.is_empty():
		return 1.0
	var min_dist := INF
	for occ in occupied_positions:
		if occ is Vector3:
			var d := (occ as Vector3).distance_to(point)
			if d < min_dist:
				min_dist = d
	if min_dist == INF:
		return 1.0
	return clampf(min_dist / maxf(spacing * 2.5, 4.0), 0.0, 1.0)


static func _has_wall_clearance(
	space: PhysicsDirectSpaceState3D,
	point: Vector3,
	clearance_y: float,
	shape: SphereShape3D,
	exclude: Array[RID]
) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, Vector3(point.x, point.y + clearance_y, point.z))
	query.collision_mask = CollisionLayers.WORLD | CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.exclude = exclude
	return space.intersect_shape(query, 1).is_empty()


## Checks real muzzle/spawn point (chest + forward * muzzle_forward) against WORLD
## obstruction:
## 1) chest -> muzzle ray (prevents firing into a wall the muzzle pokes into)
## 2) muzzle -> target_torso primary center ray (fast early-out)
## 3) symmetric sphere sweep (r=0.10m) along muzzle -> target_torso (rejects thin
##    pillar edges, door jambs, and low railings on all sides).
## Always respects `max_rays_left` so callers never exceed the 16-ray budget.
static func _check_muzzle_los(
	space: PhysicsDirectSpaceState3D,
	stance_point: Vector3,
	target_torso: Vector3,
	muzzle_height: float,
	muzzle_forward: float,
	exclude: Array[RID],
	max_rays_left: int
) -> Dictionary:
	var chest := stance_point + Vector3.UP * muzzle_height
	var to_target := target_torso - chest
	var flat_dir := Vector3(to_target.x, 0.0, to_target.z)
	var use_muzzle_offset := false
	var muzzle := chest
	if flat_dir.length_squared() > 0.0001 and muzzle_forward > 0.01:
		var forward_dir := flat_dir.normalized()
		var offset_muzzle := chest + forward_dir * muzzle_forward
		if chest.distance_squared_to(target_torso) > chest.distance_squared_to(offset_muzzle):
			use_muzzle_offset = true
			muzzle = offset_muzzle
	var seg := target_torso - muzzle
	var seg_len := seg.length()
	var needs_sweep := seg_len > 0.45
	var needs_muzzle_ray := (not needs_sweep) and use_muzzle_offset
	var needed_rays := (1 if use_muzzle_offset else 0) + 1 + (1 if (needs_sweep or needs_muzzle_ray) else 0)
	if max_rays_left < needed_rays:
		return {"clear": false, "rays": 0, "budget_exhausted": true}

	var rays := 0

	if use_muzzle_offset:
		var barrel_q := PhysicsRayQueryParameters3D.create(chest, muzzle, CollisionLayers.WORLD, exclude)
		rays += 1
		if not space.intersect_ray(barrel_q).is_empty():
			return {"clear": false, "rays": rays, "budget_exhausted": false}

	# Ensure eye/chest origin itself has clear sightline (protects legacy eye-origin shots).
	var eye_q := PhysicsRayQueryParameters3D.create(chest, target_torso, CollisionLayers.WORLD, exclude)
	rays += 1
	if not space.intersect_ray(eye_q).is_empty():
		return {"clear": false, "rays": rays, "budget_exhausted": false}

	# Symmetric sphere sweep from real muzzle (+0.6m forward) to target torso to reject
	# grazed wall/pillar corners and low railings. Fail-closed via `needed_rays` above.
	if needs_sweep:
		var trim := minf(0.18, seg_len * 0.10)
		var sweep_shape := SphereShape3D.new()
		sweep_shape.radius = 0.10
		var sweep_q := PhysicsShapeQueryParameters3D.new()
		sweep_q.shape = sweep_shape
		sweep_q.transform = Transform3D(Basis.IDENTITY, muzzle)
		sweep_q.motion = seg * ((seg_len - trim) / seg_len)
		sweep_q.collision_mask = CollisionLayers.WORLD
		sweep_q.collide_with_bodies = true
		sweep_q.collide_with_areas = false
		sweep_q.exclude = exclude
		rays += 1
		var fractions := space.cast_motion(sweep_q)
		if fractions.size() >= 2 and float(fractions[0]) < 0.99:
			return {"clear": false, "rays": rays, "budget_exhausted": false}
	elif needs_muzzle_ray:
		var muzzle_q := PhysicsRayQueryParameters3D.create(muzzle, target_torso, CollisionLayers.WORLD, exclude)
		rays += 1
		if not space.intersect_ray(muzzle_q).is_empty():
			return {"clear": false, "rays": rays, "budget_exhausted": false}

	return {"clear": true, "rays": rays, "budget_exhausted": false}


static func _path_length(path: PackedVector3Array) -> float:
	if path.size() < 2:
		return 0.0
	var total := 0.0
	for i in range(path.size() - 1):
		total += path[i].distance_to(path[i + 1])
	return total


static func _sort_candidates_desc(items: Array[Dictionary]) -> void:
	for i in range(1, items.size()):
		var cur := items[i]
		var cur_score := float(cur["pre_score"])
		var cur_order := int(cur["order"])
		var j := i - 1
		while j >= 0:
			var prev_score := float(items[j]["pre_score"])
			var prev_order := int(items[j]["order"])
			if prev_score > cur_score or (is_equal_approx(prev_score, cur_score) and prev_order < cur_order):
				break
			items[j + 1] = items[j]
			j -= 1
		items[j + 1] = cur
