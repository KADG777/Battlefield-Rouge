class_name RiftPortalSpawnResolver
extends RefCounted
## Deterministic progressive spatial resolver for floor SubconsciousRiftPortal placement.
##
## Uses an isolated local RandomNumberGenerator seeded from (run_seed, depth, room_index,
## realm, scene_path) — consumes zero global RNG (AC-07 safe).
##
## Combat rooms distribute candidates across three progress bands along player_spawn -> exit:
##   1. exit_plaza      (~55% weight): exit-adjacent side plazas pulled inward away from exit doors
##   2. mid_late_combat (~33% weight): sampled from real combat spawn_points in t in [0.35, 0.90]
##   3. early_start     (~12% weight): early spawn_points and offset start area (never on spawn/orb)
##
## Rest/Shop rooms (when rift_portal_enabled is explicitly true) pick a nearby safe flank away
## from the rest altar, shop pedestals, and exit doors.
##
## Every accepted coordinate passes:
##   - Solid floor raycast (normal.y >= 0.75) and full 8-point perimeter plinth support (r=1.82m, <=0.08m gap)
##   - Zero WORLD/BOUNDARY cylinder overlap (r=1.55m, h=1.8m)
##   - Explicit exclusion of lava_hazard, walkable_surface=false, and FlipTile surfaces
##   - NavMesh proximity + reachability check when the NavigationServer3D map is ready
##   - Safe clearance from exit doors, exit corridor, player_spawn, talent_orb, and rest/shop fixtures

const BAND_EXIT_PLAZA := &"exit_plaza"
const BAND_MID_LATE := &"mid_late_combat"
const BAND_EARLY_START := &"early_start"
const BAND_REST_SHOP := &"rest_shop"
const BAND_FALLBACK := &"fallback"

const WEIGHT_EXIT_PLAZA := 0.55
const WEIGHT_MID_LATE := 0.33
# Remaining 0.12 -> early_start

const PLINTH_RADIUS := 1.82
const PLINTH_SUPPORT_PROBE_RADIUS := 1.98
const CLEARANCE_RADIUS_STRICT := 2.15
const CLEARANCE_RADIUS_RELAXED := 1.85
const CLEARANCE_HEIGHT := 1.8
const CLEARANCE_CENTER_Y := 1.05
const MAX_RIM_GAP := 0.08
const MIN_CENTER_NORMAL_Y := 0.75
const MIN_RIM_NORMAL_Y := 0.70
const MIN_LOCAL_GROUND_Y := -8.0

const NAV_MAX_XZ_DRIFT := 0.95
const NAV_MAX_Y_DRIFT := 0.55
const NAV_PATH_END_TOLERANCE := 1.45

const EXIT_DOOR_CLEARANCE_STRICT := 6.6
const EXIT_DOOR_CLEARANCE_RELAXED := 5.2
const EXIT_CORRIDOR_DEPTH := 5.4
const EXIT_CORRIDOR_HALF_WIDTH := 2.4
const PLAYER_SPAWN_CLEARANCE := 3.8
const FIXTURE_CLEARANCE := 4.6

const TWO_DOOR_OFFSETS := [-4.2, 4.2]
const THREE_DOOR_OFFSETS := [-5.6, 0.0, 5.6]
const MAX_EXIT_DOOR_OFFSETS := [-5.6, -4.2, 0.0, 4.2, 5.6]


static func make_rng(
	run_seed: int,
	depth: int,
	room_index: int,
	realm: int,
	scene_path: String
) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	var path_hash := _fnv1a_hash(scene_path)
	var h := _splitmix(run_seed + 17)
	h = _splitmix(h ^ ((depth + 1) * 7919))
	h = _splitmix(h ^ ((room_index + 1) * 104729))
	h = _splitmix(h ^ ((realm + 1) * 16339))
	h = _splitmix(h ^ path_hash)
	h = _splitmix(h ^ 0x51F7A3C9)
	rng.seed = int(h & 0x7FFFFFFFFFFFFFFF)
	return rng


static func preview_initial_position(context: Dictionary) -> Vector3:
	var rng := make_rng(
		int(context.get("run_seed", 13800)),
		int(context.get("depth", 0)),
		int(context.get("room_index", 0)),
		int(context.get("realm", 0)),
		String(context.get("scene_path", ""))
	)
	var player_spawn: Vector3 = context.get("player_spawn", Vector3(0.0, 0.0, 12.0))
	var exit_anchor: Vector3 = context.get("exit_anchor", Vector3(0.0, 0.0, -20.0))
	if bool(context.get("rest_or_shop", false)):
		var rest_pos: Vector3 = context.get("rest_position", Vector3(0.0, 0.0, -2.0))
		return Vector3(rest_pos.x + 6.4, rest_pos.y, rest_pos.z + 5.2)
	var axis_data := _progression_axis(player_spawn, exit_anchor)
	var axis_dir: Vector3 = axis_data["dir"]
	var side_dir: Vector3 = axis_data["side"]
	var band_order := _pick_band_order(rng)
	match band_order[0]:
		BAND_EXIT_PLAZA:
			return exit_anchor - axis_dir * 9.0 + side_dir * 4.5
		BAND_MID_LATE:
			var spawn_pts: Array[Vector3] = _as_vec3_array(context.get("spawn_points", []))
			var mid_pts := _filter_spawn_points_by_t(spawn_pts, player_spawn, axis_dir, axis_data["len"], 0.35, 0.90)
			if not mid_pts.is_empty():
				return mid_pts[rng.randi() % mid_pts.size()]
			return player_spawn.lerp(exit_anchor, 0.62)
		_:
			return player_spawn + axis_dir * 5.2 + side_dir * 3.4


static func resolve(stage: Node3D, context: Dictionary) -> Dictionary:
	var player_spawn: Vector3 = context.get("player_spawn", Vector3(0.0, 0.0, 12.0))
	var exit_anchor: Vector3 = context.get("exit_anchor", Vector3(0.0, 0.0, -20.0))
	var axis_data := _progression_axis(player_spawn, exit_anchor)
	var axis_dir: Vector3 = axis_data["dir"]
	var side_dir: Vector3 = axis_data["side"]
	var axis_len: float = axis_data["len"]

	if not is_instance_valid(stage) or not stage.is_inside_tree() or stage.get_world_3d() == null:
		return _result(player_spawn, BAND_FALLBACK, 0.0, &"no_world", false)
	var space := stage.get_world_3d().direct_space_state
	if space == null:
		return _result(player_spawn, BAND_FALLBACK, 0.0, &"no_space", false)

	var rng := make_rng(
		int(context.get("run_seed", 13800)),
		int(context.get("depth", 0)),
		int(context.get("room_index", 0)),
		int(context.get("realm", 0)),
		String(context.get("scene_path", ""))
	)
	var nav_map: RID = context.get("nav_map", RID())
	var nav_poly_count := int(context.get("nav_polygon_count", -1))
	var use_nav := _nav_map_ready(nav_map) and (nav_poly_count < 0 or nav_poly_count > 0)
	var nav_refs := _resolve_nav_references(stage, nav_map, use_nav, player_spawn, exit_anchor)
	if use_nav and not bool(nav_refs.get("valid", false)):
		use_nav = false
	var exit_door_positions := _collect_exit_door_positions(exit_anchor, context)
	var fixture_positions := _as_vec3_array(context.get("avoid_positions", []))
	var strict_clearance_shape := CylinderShape3D.new()
	strict_clearance_shape.radius = CLEARANCE_RADIUS_STRICT
	strict_clearance_shape.height = CLEARANCE_HEIGHT
	var relaxed_clearance_shape := CylinderShape3D.new()
	relaxed_clearance_shape.radius = CLEARANCE_RADIUS_RELAXED
	relaxed_clearance_shape.height = CLEARANCE_HEIGHT

	if bool(context.get("rest_or_shop", false)):
		return _resolve_rest_or_shop(
			stage, space, strict_clearance_shape, relaxed_clearance_shape, rng, context,
			player_spawn, exit_anchor, axis_dir, axis_len,
			nav_map, use_nav, nav_refs, exit_door_positions, fixture_positions
		)

	var spawn_pts := _as_vec3_array(context.get("spawn_points", []))
	var band_order := _pick_band_order(rng)
	var band_pools := {
		BAND_EXIT_PLAZA: _build_exit_plaza_candidates(
			exit_anchor, player_spawn, axis_dir, side_dir, axis_len, spawn_pts, rng
		),
		BAND_MID_LATE: _build_mid_late_candidates(
			player_spawn, exit_anchor, axis_dir, side_dir, axis_len, spawn_pts, rng
		),
		BAND_EARLY_START: _build_early_start_candidates(
			player_spawn, axis_dir, side_dir, axis_len, spawn_pts, rng
		),
	}

	# Pass 1: Strict clearance (2.15m wall/pillar buffer so enemies never wedge in chokepoints),
	# full 8-point plinth rim support, NavMesh reachability, zero hazard.
	for band: StringName in band_order:
		var pool: Array[Dictionary] = band_pools[band]
		var found := _probe_candidate_pool(
			stage, space, strict_clearance_shape, pool,
			player_spawn, exit_anchor, axis_dir,
			exit_door_positions, fixture_positions,
			nav_map, use_nav, nav_refs,
			EXIT_DOOR_CLEARANCE_STRICT, true, 1.4
		)
		if not found.is_empty():
			var pos: Vector3 = found["position"]
			return _result(pos, band, _progress_t(pos, player_spawn, axis_dir, axis_len), found["source"], bool(found["nav_verified"]))

	# Pass 2: Relax exit-door distance slightly (still >= 5.2m) and wider step delta,
	# while strictly preserving 1.85m obstacle clearance (>1.82m plinth), full 8-point
	# plinth support, zero lava/FlipTile hazards, and NavMesh reachability.
	for band: StringName in band_order:
		var pool: Array[Dictionary] = band_pools[band]
		var found := _probe_candidate_pool(
			stage, space, relaxed_clearance_shape, pool,
			player_spawn, exit_anchor, axis_dir,
			exit_door_positions, fixture_positions,
			nav_map, use_nav, nav_refs,
			EXIT_DOOR_CLEARANCE_RELAXED, false, 3.4
		)
		if not found.is_empty():
			var pos: Vector3 = found["position"]
			return _result(pos, band, _progress_t(pos, player_spawn, axis_dir, axis_len), found["source"], bool(found["nav_verified"]))

	# Pass 3: Guaranteed safe fallback along progression & NavMesh (still grounded, supported, hazard-free).
	var fallback_pool := _build_fallback_candidates(
		stage, nav_map, use_nav, player_spawn, exit_anchor, axis_dir, side_dir, spawn_pts
	)
	var fb_found := _probe_candidate_pool(
		stage, space, relaxed_clearance_shape, fallback_pool,
		player_spawn, exit_anchor, axis_dir,
		exit_door_positions, fixture_positions,
		nav_map, use_nav, nav_refs,
		4.2, false, 4.0
	)
	if not fb_found.is_empty():
		var pos: Vector3 = fb_found["position"]
		return _result(pos, BAND_FALLBACK, _progress_t(pos, player_spawn, axis_dir, axis_len), fb_found["source"], bool(fb_found["nav_verified"]))

	# Final physical-only fallback near player_spawn (never midair, never lava).
	var last_resort := _probe_candidate_pool(
		stage, space, relaxed_clearance_shape, fallback_pool,
		player_spawn, exit_anchor, axis_dir,
		[], [],
		nav_map, false, nav_refs,
		0.0, false, 6.0
	)
	if not last_resort.is_empty():
		var pos: Vector3 = last_resort["position"]
		return _result(pos, BAND_FALLBACK, _progress_t(pos, player_spawn, axis_dir, axis_len), &"last_resort_grounded", false)

	return _result(player_spawn, BAND_FALLBACK, 0.0, &"spawn_fallback", false)


static func _resolve_rest_or_shop(
	stage: Node3D,
	space: PhysicsDirectSpaceState3D,
	strict_clearance_shape: CylinderShape3D,
	relaxed_clearance_shape: CylinderShape3D,
	rng: RandomNumberGenerator,
	context: Dictionary,
	player_spawn: Vector3,
	exit_anchor: Vector3,
	axis_dir: Vector3,
	axis_len: float,
	nav_map: RID,
	use_nav: bool,
	nav_refs: Dictionary,
	exit_door_positions: Array[Vector3],
	fixture_positions: Array[Vector3]
) -> Dictionary:
	var rest_pos: Vector3 = context.get("rest_position", Vector3(0.0, 0.0, -2.0))
	var pool: Array[Dictionary] = []
	# Rest sanctuary colonnades sit at x = +-8.2; keep flank anchors inside the wide nave
	# (x in +-4.5..5.8) clear of the altar/shop pedestals (z ~ -2..-3), spawn (z=11), and doors (z=-13).
	var offsets := [
		Vector3(4.8, 0.0, 6.8),
		Vector3(-4.8, 0.0, 6.8),
		Vector3(5.2, 0.0, 5.4),
		Vector3(-5.2, 0.0, 5.4),
		Vector3(4.6, 0.0, 8.2),
		Vector3(-4.6, 0.0, 8.2),
		Vector3(5.4, 0.0, 4.2),
		Vector3(-5.4, 0.0, 4.2),
		Vector3(4.8, 0.0, -5.2),
		Vector3(-4.8, 0.0, -5.2),
		Vector3(5.2, 0.0, -4.4),
		Vector3(-5.2, 0.0, -4.4),
	]
	_shuffle_in_place(offsets, rng)
	for off: Vector3 in offsets:
		pool.append({"pos": rest_pos + off, "source": &"rest_shop_flank"})
	var spawn_flanks := [
		Vector3(4.6, 0.0, -4.2),
		Vector3(-4.6, 0.0, -4.2),
		Vector3(5.2, 0.0, -5.6),
		Vector3(-5.2, 0.0, -5.6),
	]
	_shuffle_in_place(spawn_flanks, rng)
	for off: Vector3 in spawn_flanks:
		pool.append({"pos": player_spawn + off, "source": &"rest_shop_entry_flank"})

	for pass_cfg in [
		{"shape": strict_clearance_shape, "door_d": 5.4},
		{"shape": relaxed_clearance_shape, "door_d": 4.4},
	]:
		var found := _probe_candidate_pool(
			stage, space, pass_cfg["shape"], pool,
			player_spawn, exit_anchor, axis_dir,
			exit_door_positions, fixture_positions,
			nav_map, use_nav, nav_refs,
			float(pass_cfg["door_d"]), false, 2.5
		)
		if not found.is_empty():
			var pos: Vector3 = found["position"]
			return _result(pos, BAND_REST_SHOP, _progress_t(pos, player_spawn, axis_dir, axis_len), found["source"], bool(found["nav_verified"]))

	var fallback_pool := _build_fallback_candidates(
		stage, nav_map, use_nav, player_spawn, exit_anchor, axis_dir, Vector3(-axis_dir.z, 0.0, axis_dir.x), []
	)
	var fb := _probe_candidate_pool(
		stage, space, relaxed_clearance_shape, fallback_pool,
		player_spawn, exit_anchor, axis_dir,
		exit_door_positions, fixture_positions,
		nav_map, use_nav, nav_refs,
		3.8, false, 3.5
	)
	if not fb.is_empty():
		var pos: Vector3 = fb["position"]
		return _result(pos, BAND_REST_SHOP, _progress_t(pos, player_spawn, axis_dir, axis_len), fb["source"], bool(fb["nav_verified"]))
	return _result(player_spawn + Vector3(4.5, 0.0, -4.2), BAND_FALLBACK, 0.1, &"rest_shop_fallback", false)


static func _pick_band_order(rng: RandomNumberGenerator) -> Array[StringName]:
	var roll := rng.randf()
	if roll < WEIGHT_EXIT_PLAZA:
		return [BAND_EXIT_PLAZA, BAND_MID_LATE, BAND_EARLY_START]
	if roll < WEIGHT_EXIT_PLAZA + WEIGHT_MID_LATE:
		return [BAND_MID_LATE, BAND_EXIT_PLAZA, BAND_EARLY_START]
	return [BAND_EARLY_START, BAND_MID_LATE, BAND_EXIT_PLAZA]


static func _build_exit_plaza_candidates(
	exit_anchor: Vector3,
	player_spawn: Vector3,
	axis_dir: Vector3,
	side_dir: Vector3,
	axis_len: float,
	spawn_pts: Array[Vector3],
	rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var primary: Array[Dictionary] = []
	var inward := -axis_dir
	# Side-flank plaza anchors pulled back from exit doors so doors & central lane stay clear.
	var flank_rings := [
		Vector2(7.6, 4.6), Vector2(7.6, -4.6),
		Vector2(8.8, 6.2), Vector2(8.8, -6.2),
		Vector2(9.6, 3.8), Vector2(9.6, -3.8),
		Vector2(10.8, 5.4), Vector2(10.8, -5.4),
		Vector2(11.8, 7.6), Vector2(11.8, -7.6),
		Vector2(8.2, 8.2), Vector2(8.2, -8.2),
		Vector2(12.6, 3.4), Vector2(12.6, -3.4),
		Vector2(13.8, 6.0), Vector2(13.8, -6.0),
	]
	_shuffle_in_place(flank_rings, rng)
	for pair: Vector2 in flank_rings:
		var pt := exit_anchor + inward * pair.x + side_dir * pair.y
		primary.append({"pos": pt, "source": &"exit_plaza_flank"})

	# Real late-stage spawn points (t in [0.58, 0.96]) carry accurate platform elevation on tiered/island maps.
	var late_spawns := _filter_spawn_points_by_t(spawn_pts, player_spawn, axis_dir, axis_len, 0.72, 0.96)
	if late_spawns.is_empty():
		late_spawns = _filter_spawn_points_by_t(spawn_pts, player_spawn, axis_dir, axis_len, 0.56, 0.96)
	_shuffle_in_place(late_spawns, rng)
	for sp: Vector3 in late_spawns:
		var micro := [Vector3.ZERO, side_dir * 1.1, -side_dir * 1.1, inward * 1.1, -inward * 1.1, side_dir * 2.2, -side_dir * 2.2]
		_shuffle_in_place(micro, rng)
		for off: Vector3 in micro:
			primary.append({"pos": sp + off, "source": &"exit_plaza_spawn"})

	# Deeper center-offset plazas (still pulled well clear of exit doors).
	var deep_center := [
		Vector2(8.4, 2.0), Vector2(8.4, -2.0),
		Vector2(10.2, 0.0), Vector2(11.6, 2.4), Vector2(11.6, -2.4),
		Vector2(13.0, 0.0), Vector2(15.2, 2.8), Vector2(15.2, -2.8),
	]
	_shuffle_in_place(deep_center, rng)
	for pair: Vector2 in deep_center:
		var pt := exit_anchor + inward * pair.x + side_dir * pair.y
		primary.append({"pos": pt, "source": &"exit_plaza_deep"})
	return primary


static func _build_mid_late_candidates(
	player_spawn: Vector3,
	exit_anchor: Vector3,
	axis_dir: Vector3,
	side_dir: Vector3,
	axis_len: float,
	spawn_pts: Array[Vector3],
	rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	var selected := _filter_spawn_points_by_t(spawn_pts, player_spawn, axis_dir, axis_len, 0.35, 0.90)
	if selected.size() < 2:
		selected = _filter_spawn_points_by_t(spawn_pts, player_spawn, axis_dir, axis_len, 0.22, 0.92)
	_shuffle_in_place(selected, rng)
	var angles := [0.0, PI / 3.0, 2.0 * PI / 3.0, PI, 4.0 * PI / 3.0, 5.0 * PI / 3.0]
	for sp: Vector3 in selected:
		var offsets: Array[Vector3] = [Vector3.ZERO]
		var local_angles := angles.duplicate()
		_shuffle_in_place(local_angles, rng)
		for ang: float in local_angles.slice(0, 4):
			offsets.append(Vector3(cos(ang) * 1.25, 0.0, sin(ang) * 1.25))
		for ang: float in local_angles:
			offsets.append(Vector3(cos(ang) * 2.1, 0.0, sin(ang) * 2.1))
		for ang: float in local_angles.slice(0, 3):
			offsets.append(Vector3(cos(ang) * 3.4, 0.0, sin(ang) * 3.4))
		# Randomize whether the exact spawn point or an offset comes first so repeated seeds
		# on the same anchor spread naturally instead of stacking on one spot.
		if rng.randf() < 0.65 and offsets.size() > 1:
			var first_off := offsets[1]
			offsets[1] = offsets[0]
			offsets[0] = first_off
		for off: Vector3 in offsets:
			var cand := sp + off
			var t := _progress_t(cand, player_spawn, axis_dir, axis_len)
			if t < 0.20 or t > 0.94:
				continue
			pool.append({"pos": cand, "source": &"mid_late_spawn_zone"})

	# Synthetic mid-late anchors if a layout has sparse spawn_points.
	var synth_t := [0.44, 0.56, 0.68, 0.78]
	var synth_sides := [-5.0, 5.0, -2.6, 2.6, 0.0]
	_shuffle_in_place(synth_t, rng)
	_shuffle_in_place(synth_sides, rng)
	for t_val: float in synth_t:
		var base := player_spawn.lerp(exit_anchor, t_val)
		for s_off: float in synth_sides:
			pool.append({"pos": base + side_dir * s_off, "source": &"mid_late_synthetic"})
	return pool


static func _build_early_start_candidates(
	player_spawn: Vector3,
	axis_dir: Vector3,
	side_dir: Vector3,
	axis_len: float,
	spawn_pts: Array[Vector3],
	rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	var early_spawns := _filter_spawn_points_by_t(spawn_pts, player_spawn, axis_dir, axis_len, 0.08, 0.35)
	_shuffle_in_place(early_spawns, rng)
	for sp: Vector3 in early_spawns:
		var micro := [Vector3.ZERO, side_dir * 1.15, -side_dir * 1.15, axis_dir * 1.15, side_dir * 2.2, -side_dir * 2.2]
		_shuffle_in_place(micro, rng)
		for off: Vector3 in micro:
			pool.append({"pos": sp + off, "source": &"early_spawn_zone"})

	# Start-adjacent flanks offset from spawn center and the entry boon orb lane.
	var start_offsets := [
		Vector2(5.4, 3.8), Vector2(5.4, -3.8),
		Vector2(6.6, 5.2), Vector2(6.6, -5.2),
		Vector2(4.8, 5.6), Vector2(4.8, -5.6),
		Vector2(8.2, 3.4), Vector2(8.2, -3.4),
		Vector2(4.2, 2.0), Vector2(4.2, -2.0),
		Vector2(5.8, 2.6), Vector2(5.8, -2.6),
		Vector2(9.6, 4.6), Vector2(9.6, -4.6),
	]
	_shuffle_in_place(start_offsets, rng)
	for pair: Vector2 in start_offsets:
		var pt := player_spawn + axis_dir * pair.x + side_dir * pair.y
		pool.append({"pos": pt, "source": &"early_start_flank"})
	return pool


static func _build_fallback_candidates(
	stage: Node3D,
	nav_map: RID,
	use_nav: bool,
	player_spawn: Vector3,
	exit_anchor: Vector3,
	axis_dir: Vector3,
	side_dir: Vector3,
	spawn_pts: Array[Vector3]
) -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	for sp: Vector3 in spawn_pts:
		pool.append({"pos": sp, "source": &"fallback_spawn_pt"})
	for pair: Vector2 in [
		Vector2(5.2, 3.2), Vector2(5.2, -3.2),
		Vector2(5.2, 0.0), Vector2(4.5, 2.2), Vector2(4.5, -2.2),
		Vector2(4.0, 0.0), Vector2(7.0, 0.0),
	]:
		pool.append({"pos": player_spawn + axis_dir * pair.x + side_dir * pair.y, "source": &"fallback_start"})
	if use_nav:
		for probe: Vector3 in [
			exit_anchor - axis_dir * 8.0,
			player_spawn.lerp(exit_anchor, 0.5),
			player_spawn + axis_dir * 4.5,
		]:
			var snapped_world := NavigationServer3D.map_get_closest_point(nav_map, stage.to_global(probe))
			if snapped_world != Vector3.ZERO or probe.length() < 2.0:
				pool.append({"pos": stage.to_local(snapped_world), "source": &"fallback_nav_snap"})
	return pool


static func _probe_candidate_pool(
	stage: Node3D,
	space: PhysicsDirectSpaceState3D,
	clearance_shape: CylinderShape3D,
	pool: Array[Dictionary],
	player_spawn: Vector3,
	exit_anchor: Vector3,
	axis_dir: Vector3,
	exit_door_positions: Array[Vector3],
	fixture_positions: Array[Vector3],
	nav_map: RID,
	use_nav: bool,
	nav_refs: Dictionary,
	min_exit_door_dist: float,
	enforce_exit_corridor: bool,
	max_step_delta: float
) -> Dictionary:
	for entry: Dictionary in pool:
		var cand: Vector3 = entry["pos"]
		if not _passes_spatial_clearances(
			cand, player_spawn, exit_anchor, axis_dir,
			exit_door_positions, fixture_positions,
			min_exit_door_dist, enforce_exit_corridor
		):
			continue
		var grounded := _probe_single_candidate(
			stage, space, clearance_shape, cand, max_step_delta, nav_map, use_nav, nav_refs
		)
		if grounded.is_empty():
			continue
		var pos: Vector3 = grounded["position"]
		# Re-check spatial clearances with exact resolved floor point.
		if not _passes_spatial_clearances(
			pos, player_spawn, exit_anchor, axis_dir,
			exit_door_positions, fixture_positions,
			min_exit_door_dist, enforce_exit_corridor
		):
			continue
		return {
			"position": pos,
			"source": entry.get("source", &"candidate"),
			"nav_verified": bool(grounded.get("nav_verified", false)),
		}
	return {}


static func _probe_single_candidate(
	stage: Node3D,
	space: PhysicsDirectSpaceState3D,
	clearance_shape: CylinderShape3D,
	cand: Vector3,
	max_step_delta: float,
	nav_map: RID,
	use_nav: bool,
	nav_refs: Dictionary
) -> Dictionary:
	var from := stage.to_global(Vector3(cand.x, cand.y + 3.0, cand.z))
	var to := stage.to_global(Vector3(cand.x, cand.y - 6.0, cand.z))
	var ray := PhysicsRayQueryParameters3D.create(from, to, CollisionLayers.WORLD)
	var hit := space.intersect_ray(ray)
	if hit.is_empty():
		return {}
	if (hit["normal"] as Vector3).y < MIN_CENTER_NORMAL_Y:
		return {}
	if _is_hazard_or_non_walkable(hit.get("collider")):
		return {}
	var local_hit := stage.to_local(hit["position"] as Vector3)
	if local_hit.y < MIN_LOCAL_GROUND_Y:
		return {}
	if absf(local_hit.y - cand.y) > max_step_delta:
		return {}

	# Full 16-point dual-ring plinth perimeter check (exact plinth rim 1.82m + 16cm safety margin 1.98m)
	# so narrow bridge seams, L-shaped cliff corners, lava lips, and FlipTiles can never slip between probes.
	var center_local := Vector3(cand.x, local_hit.y, cand.z)
	var center_world := stage.to_global(center_local)
	for probe_r: float in [PLINTH_RADIUS, PLINTH_SUPPORT_PROBE_RADIUS]:
		for i in 16:
			var ang := float(i) * (TAU / 16.0)
			var rp_world := center_world + Vector3(cos(ang) * probe_r, 0.0, sin(ang) * probe_r)
			var rim_ray := PhysicsRayQueryParameters3D.create(
				rp_world + Vector3(0.0, 1.5, 0.0),
				rp_world + Vector3(0.0, -6.0, 0.0),
				CollisionLayers.WORLD
			)
			var rim_hit := space.intersect_ray(rim_ray)
			if rim_hit.is_empty():
				return {}
			if (rim_hit["normal"] as Vector3).y < MIN_RIM_NORMAL_Y:
				return {}
			if _is_hazard_or_non_walkable(rim_hit.get("collider")):
				return {}
			var rim_local_y := stage.to_local(rim_hit["position"] as Vector3).y
			if absf(rim_local_y - local_hit.y) > MAX_RIM_GAP:
				return {}

	# Cylinder volume clearance against WORLD obstacles and BOUNDARY barriers.
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = clearance_shape
	sq.collision_mask = CollisionLayers.WORLD | CollisionLayers.BOUNDARY
	sq.transform = Transform3D(Basis.IDENTITY, stage.to_global(Vector3(cand.x, local_hit.y + CLEARANCE_CENTER_Y, cand.z)))
	if not space.intersect_shape(sq, 1).is_empty():
		return {}

	var resolved_local := Vector3(cand.x, local_hit.y, cand.z)
	var nav_verified := false
	if use_nav:
		var floor_world := stage.to_global(resolved_local)
		if not _passes_nav_check(nav_map, floor_world, nav_refs):
			return {}
		nav_verified = true

	return {
		"position": resolved_local,
		"nav_verified": nav_verified,
	}


static func _passes_spatial_clearances(
	pt: Vector3,
	player_spawn: Vector3,
	exit_anchor: Vector3,
	axis_dir: Vector3,
	exit_door_positions: Array[Vector3],
	fixture_positions: Array[Vector3],
	min_exit_door_dist: float,
	enforce_exit_corridor: bool
) -> bool:
	if min_exit_door_dist > 0.0:
		for door_pos: Vector3 in exit_door_positions:
			if _flat_dist(pt, door_pos) < min_exit_door_dist:
				return false
	if enforce_exit_corridor:
		var from_exit := pt - exit_anchor
		var inward_proj := -(from_exit.x * axis_dir.x + from_exit.z * axis_dir.z)
		var side_dir := Vector3(-axis_dir.z, 0.0, axis_dir.x)
		var lateral := absf(from_exit.x * side_dir.x + from_exit.z * side_dir.z)
		if inward_proj >= -2.0 and inward_proj <= EXIT_CORRIDOR_DEPTH and lateral <= EXIT_CORRIDOR_HALF_WIDTH:
			return false
	if _flat_dist(pt, player_spawn) < PLAYER_SPAWN_CLEARANCE:
		return false
	for fix_pos: Vector3 in fixture_positions:
		if _flat_dist(pt, fix_pos) < FIXTURE_CLEARANCE:
			return false
	return true


static func _is_hazard_or_non_walkable(collider: Variant) -> bool:
	if collider == null or not (collider is Object):
		return true
	var obj := collider as Object
	if obj.has_meta("lava_hazard") and bool(obj.get_meta("lava_hazard")):
		return true
	if obj.has_meta("walkable_surface") and not bool(obj.get_meta("walkable_surface")):
		return true
	if obj.has_signal("flipped"):
		return true
	var cur: Node = obj as Node
	for _depth in 3:
		if cur == null:
			break
		if cur.has_meta("lava_hazard") and bool(cur.get_meta("lava_hazard")):
			return true
		if cur.has_meta("walkable_surface") and not bool(cur.get_meta("walkable_surface")):
			return true
		if cur.has_signal("flipped"):
			return true
		var lname := cur.name.to_lower()
		if lname.contains("lava") or lname.contains("slag") or lname.contains("abyss") or lname.contains("fliptile"):
			return true
		cur = cur.get_parent()
	return false


static func _nav_map_ready(nav_map: RID) -> bool:
	if not nav_map.is_valid():
		return false
	return NavigationServer3D.map_get_iteration_id(nav_map) > 0


static func _resolve_nav_references(
	stage: Node3D,
	nav_map: RID,
	use_nav: bool,
	player_spawn: Vector3,
	exit_anchor: Vector3
) -> Dictionary:
	if not use_nav:
		return {"valid": false}
	var spawn_world := stage.to_global(player_spawn)
	var exit_world := stage.to_global(exit_anchor)
	var spawn_nav := NavigationServer3D.map_get_closest_point(nav_map, spawn_world)
	var exit_nav := NavigationServer3D.map_get_closest_point(nav_map, exit_world)
	var spawn_ok := _flat_dist(spawn_nav, spawn_world) <= 4.5
	var exit_ok := _flat_dist(exit_nav, exit_world) <= 6.5
	var linked := false
	if spawn_ok and exit_ok:
		var path := NavigationServer3D.map_get_path(nav_map, spawn_nav, exit_nav, true)
		if not path.is_empty() and _flat_dist(path[path.size() - 1], exit_nav) <= 2.2:
			linked = true
	return {
		"valid": spawn_ok or exit_ok,
		"spawn_ok": spawn_ok,
		"exit_ok": exit_ok,
		"spawn_nav": spawn_nav,
		"exit_nav": exit_nav,
		"linked": linked,
	}


static func _passes_nav_check(nav_map: RID, floor_world: Vector3, nav_refs: Dictionary) -> bool:
	var closest := NavigationServer3D.map_get_closest_point(nav_map, floor_world)
	if _flat_dist(closest, floor_world) > NAV_MAX_XZ_DRIFT:
		return false
	if absf(closest.y - floor_world.y) > NAV_MAX_Y_DRIFT:
		return false
	if not bool(nav_refs.get("valid", false)):
		return true
	var spawn_ok := bool(nav_refs.get("spawn_ok", false))
	var exit_ok := bool(nav_refs.get("exit_ok", false))
	var linked := bool(nav_refs.get("linked", false))
	var reach_exit := false
	var reach_spawn := false
	if exit_ok:
		var exit_nav: Vector3 = nav_refs["exit_nav"]
		var path_e := NavigationServer3D.map_get_path(nav_map, exit_nav, closest, true)
		reach_exit = not path_e.is_empty() and _flat_dist(path_e[path_e.size() - 1], closest) <= NAV_PATH_END_TOLERANCE
	if spawn_ok:
		var spawn_nav: Vector3 = nav_refs["spawn_nav"]
		var path_s := NavigationServer3D.map_get_path(nav_map, spawn_nav, closest, true)
		reach_spawn = not path_s.is_empty() and _flat_dist(path_s[path_s.size() - 1], closest) <= NAV_PATH_END_TOLERANCE
	if linked:
		return reach_exit and reach_spawn
	if exit_ok:
		return reach_exit or reach_spawn
	return reach_spawn


static func _collect_exit_door_positions(exit_anchor: Vector3, context: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var explicit := _as_vec3_array(context.get("exit_door_positions", []))
	for p: Vector3 in explicit:
		out.append(p)
	var door_count := int(context.get("exit_door_count", 0))
	var offsets: Array = MAX_EXIT_DOOR_OFFSETS
	if door_count == 1:
		offsets = [0.0]
	elif door_count == 2:
		offsets = TWO_DOOR_OFFSETS
	elif door_count >= 3:
		offsets = THREE_DOOR_OFFSETS
	for dx in offsets:
		var p := Vector3(exit_anchor.x + float(dx), exit_anchor.y, exit_anchor.z)
		var dup := false
		for existing: Vector3 in out:
			if _flat_dist(existing, p) < 0.25:
				dup = true
				break
		if not dup:
			out.append(p)
	return out


static func _progression_axis(start: Vector3, exit_anchor: Vector3) -> Dictionary:
	var flat := Vector3(exit_anchor.x - start.x, 0.0, exit_anchor.z - start.z)
	var length := flat.length()
	var dir := Vector3(0.0, 0.0, -1.0)
	if length >= 1.0:
		dir = flat / length
	else:
		length = 32.0
	var side := Vector3(-dir.z, 0.0, dir.x)
	return {"dir": dir, "side": side, "len": length}


static func _progress_t(pt: Vector3, start: Vector3, axis_dir: Vector3, axis_len: float) -> float:
	if axis_len <= 0.001:
		return 0.0
	return ((pt.x - start.x) * axis_dir.x + (pt.z - start.z) * axis_dir.z) / axis_len


static func _filter_spawn_points_by_t(
	pts: Array[Vector3],
	start: Vector3,
	axis_dir: Vector3,
	axis_len: float,
	min_t: float,
	max_t: float
) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p: Vector3 in pts:
		var t := _progress_t(p, start, axis_dir, axis_len)
		if t >= min_t and t <= max_t:
			out.append(p)
	return out


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _as_vec3_array(raw: Variant) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if raw is Array:
		for item in raw:
			if item is Vector3:
				out.append(item)
	return out


static func _shuffle_in_place(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


static func _fnv1a_hash(text: String) -> int:
	var h: int = 2166136261
	for i in text.length():
		h = (h ^ text.unicode_at(i)) & 0xFFFFFFFF
		h = (h * 16777619) & 0xFFFFFFFF
	return h


static func _splitmix(x: int) -> int:
	var z: int = (x + 0x9E3779B9) & 0xFFFFFFFF
	z = (((z ^ (z >> 15)) & 0xFFFFFFFF) * 0x85EBCA6B) & 0xFFFFFFFF
	z = (((z ^ (z >> 13)) & 0xFFFFFFFF) * 0xC2B2AE35) & 0xFFFFFFFF
	return (z ^ (z >> 16)) & 0xFFFFFFFF


static func _result(
	pos: Vector3,
	band: StringName,
	progress_t: float,
	source: StringName,
	nav_verified: bool
) -> Dictionary:
	return {
		"position": pos,
		"zone_band": band,
		"progress_t": progress_t,
		"source": source,
		"nav_verified": nav_verified,
	}
