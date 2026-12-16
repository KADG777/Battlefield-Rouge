class_name GroundLocomotion3D
extends RefCounted
## Physics-navigation aligned ground locomotion kernel for Jolt CharacterBody3D.
## Single source of truth for NavMesh bake parameters, slope tolerance bands,
## deterministic 3-step capsule stair-stepping, and tangential wall sliding.

## Standard ground enemy NavMesh & locomotion contract (capsule r <= 0.44m).
const STANDARD_CELL_SIZE := 0.15
const STANDARD_CELL_HEIGHT := 0.10
const STANDARD_AGENT_RADIUS := 0.65
const STANDARD_AGENT_HEIGHT := 2.0
const STANDARD_AGENT_MAX_CLIMB := 0.30
const STANDARD_AGENT_MAX_SLOPE := 40.0
const STANDARD_EDGE_MAX_ERROR := 0.5
const STANDARD_BORDER_SIZE := 0.65

## Ground boss NavMesh & locomotion contract (capsule r = 1.18~1.60m).
const BOSS_CELL_SIZE := 0.25
const BOSS_CELL_HEIGHT := 0.15
const BOSS_DEFAULT_AGENT_RADIUS := 1.75
const BOSS_AGENT_RADIUS_MARGIN := 0.35
const BOSS_AGENT_HEIGHT := 2.4
const BOSS_AGENT_MAX_CLIMB := 0.35
const BOSS_AGENT_MAX_SLOPE := 38.0
const BOSS_EDGE_MAX_ERROR := 0.8

## Physics locomotion contract:
## - STEP_HEIGHT matches NavMesh agent_max_climb exactly.
## - FLOOR_MAX_ANGLE_DEG exceeds NavMesh agent_max_slope by an 8 deg tolerance band.
const STEP_HEIGHT := STANDARD_AGENT_MAX_CLIMB
const BOSS_STEP_HEIGHT := BOSS_AGENT_MAX_CLIMB
const FLOOR_MAX_ANGLE_DEG := 48.0
const BOSS_FLOOR_MAX_ANGLE_DEG := 46.0
const FLOOR_SNAP_LENGTH := 0.30
const PATH_DESIRED_DISTANCE := 0.30
const TARGET_DESIRED_DISTANCE := 0.55
const STANDARD_PATH_HEIGHT_OFFSET := STANDARD_CELL_HEIGHT * 2.0
const BOSS_PATH_HEIGHT_OFFSET := BOSS_CELL_HEIGHT * 2.0
const STEP_MIN_FORWARD := 0.08
const STEP_MAX_FORWARD := 0.24
const STEP_DOWN_EXTRA := 0.06
const MOTION_MARGIN := 0.004
## Large high-resolution (cell_size=0.15) maps like sloth_2 exceed 4,000 polygons;
## raise A* search budget so unreachable-target checks never hit Godot's polygon cap error.
const PATH_SEARCH_MAX_POLYGONS := 8192

## Navigation layer masks (bitflags for NavigationRegion3D / NavigationLink3D / NavigationAgent3D).
const NAV_LAYER_GROUND := 1 << 0
const NAV_LAYER_DROP_DOWN := 1 << 1
const NAV_LAYER_JUMP_UP := 1 << 2
const NAV_MASK_GROUND_ONLY := NAV_LAYER_GROUND
const NAV_MASK_RANGED := NAV_LAYER_GROUND | NAV_LAYER_DROP_DOWN
const NAV_MASK_MELEE := NAV_LAYER_GROUND | NAV_LAYER_DROP_DOWN | NAV_LAYER_JUMP_UP

const LINK_DROP_ENTER_COST := 0.25
const LINK_DROP_TRAVEL_COST := 1.05
const LINK_JUMP_ENTER_COST := 0.65
const LINK_JUMP_TRAVEL_COST := 1.25


static func query_nav_path(
	nav_map: RID,
	from: Vector3,
	to: Vector3,
	optimize := true,
	navigation_layers := NAV_LAYER_GROUND
) -> PackedVector3Array:
	if not nav_map.is_valid():
		return PackedVector3Array()
	var params := NavigationPathQueryParameters3D.new()
	params.map = nav_map
	params.start_position = from
	params.target_position = to
	params.navigation_layers = navigation_layers if navigation_layers > 0 else NAV_LAYER_GROUND
	params.path_postprocessing = (
		NavigationPathQueryParameters3D.PATH_POSTPROCESSING_CORRIDORFUNNEL
		if optimize
		else NavigationPathQueryParameters3D.PATH_POSTPROCESSING_EDGECENTERED
	)
	params.path_search_max_polygons = PATH_SEARCH_MAX_POLYGONS
	var result := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(params, result)
	return result.path


static func create_nav_link(
	parent: Node,
	link_name: String,
	start_pos: Vector3,
	end_pos: Vector3,
	link_layer: int,
	enter_cost := LINK_DROP_ENTER_COST,
	travel_cost := LINK_DROP_TRAVEL_COST
) -> NavigationLink3D:
	var link := NavigationLink3D.new()
	link.name = link_name
	link.bidirectional = false
	link.start_position = start_pos
	link.end_position = end_pos
	link.navigation_layers = link_layer
	link.enter_cost = enter_cost
	link.travel_cost = travel_cost
	if parent != null:
		parent.add_child(link)
	return link


static func add_elevation_link_pair(
	parent: Node,
	base_name: String,
	high_pos: Vector3,
	low_pos: Vector3,
	include_jump_up := true
) -> Array[NavigationLink3D]:
	var created: Array[NavigationLink3D] = []
	created.append(create_nav_link(
		parent,
		base_name + "DropLink",
		high_pos,
		low_pos,
		NAV_LAYER_DROP_DOWN,
		LINK_DROP_ENTER_COST,
		LINK_DROP_TRAVEL_COST
	))
	if include_jump_up:
		created.append(create_nav_link(
			parent,
			base_name + "JumpLink",
			low_pos,
			high_pos,
			NAV_LAYER_JUMP_UP,
			LINK_JUMP_ENTER_COST,
			LINK_JUMP_TRAVEL_COST
		))
	return created


## Prevents Recast from baking phantom walkable islands inside wide hollow-shell
## BoxShape3D pillars/decks (w, d >= 2 * agent_radius and h >= agent_height).
## When `keep_top_walkable` is true (elevated decks/galleries), the obstacle stops
## below the top surface so the deck roof stays walkable while its hollow interior is culled.
static func attach_solid_pillar_nav_blocker(
	body: Node3D,
	size: Vector3,
	keep_top_walkable := false,
	center_offset := Vector3.ZERO
) -> void:
	if body == null:
		return
	if size.x < 1.75 or size.z < 1.75 or size.y < 1.95:
		return
	var obs := NavigationObstacle3D.new()
	obs.name = "SolidPillarNavBlocker"
	obs.avoidance_enabled = false
	obs.affect_navigation_mesh = true
	obs.carve_navigation_mesh = false
	if keep_top_walkable:
		obs.height = maxf(size.y - 0.30, 0.5)
	else:
		obs.height = size.y + 0.4
	obs.position = Vector3(center_offset.x, center_offset.y - size.y * 0.5 - 0.1, center_offset.z)
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	obs.vertices = PackedVector3Array([
		Vector3(-hx, 0.0, -hz),
		Vector3(hx, 0.0, -hz),
		Vector3(hx, 0.0, hz),
		Vector3(-hx, 0.0, hz),
	])
	body.add_child(obs)


static func apply_standard_nav_mesh_params(nav: NavigationMesh) -> void:
	if nav == null:
		return
	nav.cell_size = STANDARD_CELL_SIZE
	nav.cell_height = STANDARD_CELL_HEIGHT
	nav.agent_radius = STANDARD_AGENT_RADIUS
	nav.agent_height = STANDARD_AGENT_HEIGHT
	nav.agent_max_climb = STANDARD_AGENT_MAX_CLIMB
	nav.agent_max_slope = STANDARD_AGENT_MAX_SLOPE
	nav.region_min_size = 2.0
	nav.edge_max_error = STANDARD_EDGE_MAX_ERROR
	nav.border_size = STANDARD_BORDER_SIZE
	nav.detail_sample_distance = 4.0
	nav.detail_sample_max_error = 0.5


static func resolve_boss_agent_radius(boss_capsule_radius: float = -1.0) -> float:
	if boss_capsule_radius <= 0.0:
		return BOSS_DEFAULT_AGENT_RADIUS
	return maxf(BOSS_DEFAULT_AGENT_RADIUS, boss_capsule_radius + BOSS_AGENT_RADIUS_MARGIN)


static func apply_boss_nav_mesh_params(nav: NavigationMesh, boss_capsule_radius: float = -1.0) -> void:
	if nav == null:
		return
	var agent_r := resolve_boss_agent_radius(boss_capsule_radius)
	nav.cell_size = BOSS_CELL_SIZE
	nav.cell_height = BOSS_CELL_HEIGHT
	nav.agent_radius = agent_r
	nav.agent_height = BOSS_AGENT_HEIGHT
	nav.agent_max_climb = BOSS_AGENT_MAX_CLIMB
	nav.agent_max_slope = BOSS_AGENT_MAX_SLOPE
	nav.region_min_size = 2.0
	nav.edge_max_error = BOSS_EDGE_MAX_ERROR
	nav.border_size = agent_r
	nav.detail_sample_distance = 4.0
	nav.detail_sample_max_error = 0.5


static func extract_body_capsule_radius(body: Node, fallback := 0.40) -> float:
	if body == null:
		return fallback
	var col := body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col == null:
		for child in body.get_children():
			if child is CollisionShape3D:
				col = child as CollisionShape3D
				break
	if col == null or col.shape == null:
		return fallback
	if col.shape is CapsuleShape3D:
		return (col.shape as CapsuleShape3D).radius
	if col.shape is CylinderShape3D:
		return (col.shape as CylinderShape3D).radius
	if col.shape is SphereShape3D:
		return (col.shape as SphereShape3D).radius
	return fallback


static func extract_body_capsule_height(body: Node, fallback := 1.80) -> float:
	if body == null:
		return fallback
	var col := body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col == null:
		for child in body.get_children():
			if child is CollisionShape3D:
				col = child as CollisionShape3D
				break
	if col == null or col.shape == null:
		return fallback
	if col.shape is CapsuleShape3D:
		return (col.shape as CapsuleShape3D).height
	if col.shape is CylinderShape3D:
		return (col.shape as CylinderShape3D).height
	return fallback


static func configure_body(body: CharacterBody3D, is_boss := false) -> void:
	if body == null:
		return
	var max_deg := BOSS_FLOOR_MAX_ANGLE_DEG if is_boss else FLOOR_MAX_ANGLE_DEG
	body.floor_max_angle = deg_to_rad(max_deg)
	body.wall_min_slide_angle = 0.0
	body.floor_snap_length = maxf(body.floor_snap_length, FLOOR_SNAP_LENGTH)


static func configure_agent(agent: NavigationAgent3D, is_boss := false, navigation_layers := -1) -> void:
	if agent == null:
		return
	agent.path_desired_distance = PATH_DESIRED_DISTANCE
	agent.target_desired_distance = maxf(agent.target_desired_distance, TARGET_DESIRED_DISTANCE)
	# Align waypoint vertical offset to Recast's ~2*cell_height surface lift so waypoints sit
	# flush with actor feet; a stale 0.50m scene offset puts next.y at -0.30m and stalls arrival.
	agent.path_height_offset = BOSS_PATH_HEIGHT_OFFSET if is_boss else STANDARD_PATH_HEIGHT_OFFSET
	agent.path_postprocessing = NavigationPathQueryParameters3D.PATH_POSTPROCESSING_CORRIDORFUNNEL
	agent.path_search_max_polygons = PATH_SEARCH_MAX_POLYGONS
	if is_boss:
		agent.path_desired_distance = maxf(agent.path_desired_distance, 0.45)
		agent.navigation_layers = NAV_MASK_GROUND_ONLY
	elif navigation_layers > 0:
		agent.navigation_layers = navigation_layers


static func is_walkable_collider(collider: Object) -> bool:
	if collider == null:
		return false
	if collider is CollisionObject3D:
		var col_obj := collider as CollisionObject3D
		if (col_obj.collision_layer & CollisionLayers.ENEMY_TERRAIN_BOUNDARY) != 0:
			return false
	if collider is Node:
		var node := collider as Node
		if node.has_meta("lava_hazard") and bool(node.get_meta("lava_hazard")):
			return false
		if node.has_meta("walkable_surface") and not bool(node.get_meta("walkable_surface")):
			return false
	return true


## Executes Jolt-friendly ground movement with deterministic 3-step stair-stepping
## and predictive tangential wall sliding. Returns a small diagnostic dictionary:
## {"stepped": bool, "wall_slid": bool, "step_delta_y": float}.
func move_and_step(
	body: CharacterBody3D,
	delta: float,
	step_height: float = STEP_HEIGHT,
	allow_stair_step: bool = true
) -> Dictionary:
	var result := {
		"stepped": false,
		"wall_slid": false,
		"step_delta_y": 0.0,
	}
	if body == null or not body.is_inside_tree():
		return result

	var pre_xform := body.global_transform
	var pre_vel := body.velocity
	var was_on_floor := body.is_on_floor()
	var desired_flat := Vector3(pre_vel.x, 0.0, pre_vel.z)
	var desired_speed := desired_flat.length()
	var floor_cos := cos(body.floor_max_angle)

	body.move_and_slide()

	if delta <= 0.0 or desired_speed <= 0.05:
		return result

	var desired_dir := desired_flat / desired_speed
	var post_pos := body.global_position
	var post_vel := body.velocity
	var normal_disp := Vector3(post_pos.x - pre_xform.origin.x, 0.0, post_pos.z - pre_xform.origin.z)
	var normal_progress := normal_disp.dot(desired_dir)

	var blocking_wall_normal := Vector3.ZERO
	var worst_alignment := 0.0
	var blocking_is_boundary := false
	for i in body.get_slide_collision_count():
		var col := body.get_slide_collision(i)
		if col == null:
			continue
		var n := col.get_normal()
		if n.y >= floor_cos:
			continue
		var flat_n := Vector3(n.x, 0.0, n.z)
		if flat_n.length_squared() <= 0.0001:
			continue
		flat_n = flat_n.normalized()
		var align := flat_n.dot(desired_dir)
		if align < worst_alignment:
			worst_alignment = align
			blocking_wall_normal = flat_n
			blocking_is_boundary = not is_walkable_collider(col.get_collider())

	if blocking_wall_normal.length_squared() <= 0.0001:
		return result

	var frame_dist := desired_speed * delta
	if allow_stair_step and was_on_floor and not blocking_is_boundary \
			and step_height > 0.02 and normal_progress < frame_dist * 0.85:
		var capsule_r := extract_body_capsule_radius(body, 0.40)
		var probe_fwd := clampf(maxf(frame_dist, capsule_r * 0.55), STEP_MIN_FORWARD, STEP_MAX_FORWARD)
		var step_attempt := _try_three_step_climb(
			body,
			pre_xform,
			desired_dir,
			probe_fwd,
			step_height,
			floor_cos,
			normal_progress
		)
		if bool(step_attempt.get("ok", false)):
			var landed: Vector3 = step_attempt["landed"]
			body.global_position = landed
			body.velocity.x = pre_vel.x
			body.velocity.z = pre_vel.z
			body.velocity.y = maxf(pre_vel.y, 0.0)
			body.apply_floor_snap()
			result["stepped"] = true
			result["step_delta_y"] = landed.y - pre_xform.origin.y
			return result

	# Predictive tangential wall slide: preserve horizontal tangent momentum when
	# glancing off a steep wall instead of losing speed into the wall normal.
	var tangent_vel := desired_flat - blocking_wall_normal * desired_flat.dot(blocking_wall_normal)
	var tangent_len := tangent_vel.length()
	var post_flat_len := Vector3(post_vel.x, 0.0, post_vel.z).length()
	if tangent_len > 0.15 and post_flat_len < tangent_len * 0.80:
		var clamped_tangent := tangent_vel.limit_length(desired_speed)
		body.velocity.x = clamped_tangent.x
		body.velocity.z = clamped_tangent.z
		result["wall_slid"] = true

	return result


func _try_three_step_climb(
	body: CharacterBody3D,
	pre_xform: Transform3D,
	desired_dir: Vector3,
	forward_dist: float,
	step_height: float,
	floor_cos: float,
	normal_progress: float
) -> Dictionary:
	var rid := body.get_rid()
	if not rid.is_valid():
		return {"ok": false}

	# Step 1: Upward capsule sweep (+step_height + small clearance for capsule bottom rounding).
	var up_sweep := step_height + 0.02
	var up_params := PhysicsTestMotionParameters3D.new()
	up_params.from = pre_xform
	up_params.motion = Vector3.UP * up_sweep
	up_params.margin = MOTION_MARGIN
	up_params.recovery_as_collision = false
	var up_res := PhysicsTestMotionResult3D.new()
	var up_hit := PhysicsServer3D.body_test_motion(rid, up_params, up_res)
	var up_travel := up_res.get_travel().y if up_hit else up_sweep
	if up_travel < 0.04:
		return {"ok": false}
	var lifted_xform := pre_xform
	lifted_xform.origin += Vector3.UP * up_travel

	# Step 2: Horizontal capsule sweep along desired direction.
	var fwd_params := PhysicsTestMotionParameters3D.new()
	fwd_params.from = lifted_xform
	fwd_params.motion = desired_dir * forward_dist
	fwd_params.margin = MOTION_MARGIN
	fwd_params.recovery_as_collision = false
	var fwd_res := PhysicsTestMotionResult3D.new()
	var fwd_hit := PhysicsServer3D.body_test_motion(rid, fwd_params, fwd_res)
	if fwd_hit and not is_walkable_collider(fwd_res.get_collider()):
		return {"ok": false}
	var fwd_travel := fwd_res.get_travel() if fwd_hit else (desired_dir * forward_dist)
	var fwd_flat := Vector3(fwd_travel.x, 0.0, fwd_travel.z)
	var fwd_progress := fwd_flat.dot(desired_dir)
	if fwd_progress < 0.03 or fwd_progress <= normal_progress + 0.01:
		return {"ok": false}
	var forward_xform := lifted_xform
	forward_xform.origin += fwd_flat

	# Step 3: Downward capsule sweep (-up_travel - extra) to land on valid walkable ground.
	var down_params := PhysicsTestMotionParameters3D.new()
	down_params.from = forward_xform
	down_params.motion = Vector3.DOWN * (up_travel + STEP_DOWN_EXTRA)
	down_params.margin = MOTION_MARGIN
	down_params.recovery_as_collision = false
	var down_res := PhysicsTestMotionResult3D.new()
	if not PhysicsServer3D.body_test_motion(rid, down_params, down_res):
		return {"ok": false}
	if down_res.get_collision_normal().y < floor_cos:
		return {"ok": false}
	if not is_walkable_collider(down_res.get_collider()):
		return {"ok": false}

	var landed := forward_xform.origin + down_res.get_travel()
	var lift_y := landed.y - pre_xform.origin.y
	if lift_y <= 0.005 or lift_y > step_height + 0.025:
		return {"ok": false}

	return {
		"ok": true,
		"landed": landed,
	}
