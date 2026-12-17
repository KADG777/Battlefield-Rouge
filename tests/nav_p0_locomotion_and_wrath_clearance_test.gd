extends Node
## P0 Navigation, Locomotion & Wrath Clearance Test Suite:
## 1) Dual navmaps (standard_map + ground boss_map), parameter alignment & flying/standalone fallbacks
## 2) Wrath wrath_1 / wrath_2 lava clearance (>= 0.50m) & WestTransferBridge 100% continuity
## 3) GroundLocomotion3D 3-step stair stepping (0.15m / 0.28m), 45 deg ramp, and 0.50m wall rejection
## 4) ContextSteering3D 12-slot capsule-sweep avoidance: 90 deg corner, narrow doorway,
##    head-on two-enemy passing, and lava-rim tangential detour with zero zero-velocity deadlocks.

var checks := 0
var failures := 0


func _check(label: String, passed: bool, detail := "") -> void:
	checks += 1
	if not passed:
		failures += 1
	var suffix := (" [%s]" % detail) if not detail.is_empty() else ""
	print("%s %s%s" % ["PASS" if passed else "FAIL", label, suffix])


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _test_dual_navmaps_and_binding()
	await _test_wrath_clearance_and_west_transfer_bridge()
	await _test_ground_locomotion_steps_slope_and_wall()
	await _test_context_steering_scenarios()
	get_tree().paused = false
	await _frames(3)
	OS.delay_msec(120)
	print("NAV P0 LOCOMOTION & WRATH CLEARANCE: %d checks, %d failed" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _freeze_stage(stage: RealmStage) -> void:
	if is_instance_valid(stage.player):
		stage.player.set_physics_process(false)
		stage.player.set_process_unhandled_input(false)
		if is_instance_valid(stage.player.dash):
			stage.player.dash.set_physics_process(false)
		stage.player.health.max_health = 50000.0
		stage.player.health.health = 50000.0
	for e in stage.enemies:
		if is_instance_valid(e):
			e.set_physics_process(false)


func _test_dual_navmaps_and_binding() -> void:
	# 1a. Ground boss rooms create distinct standard_map and boss_map with aligned parameters.
	var boss_scenes := [
		{"path": "res://maps/realms/sloth_boss.tscn", "min_r": 1.90, "name": "sloth_boss"},
		{"path": "res://maps/realms/wrath_boss.tscn", "min_r": 1.75, "name": "wrath_boss"},
		{"path": "res://maps/realms/sorrow_boss.tscn", "min_r": 1.75, "name": "sorrow_boss"},
	]
	for spec: Dictionary in boss_scenes:
		var stage := load(String(spec["path"])).instantiate() as RealmStage
		add_child(stage)
		await _frames(4)
		_freeze_stage(stage)

		var std_map := stage.get_standard_navigation_map()
		var boss_map := stage.get_boss_navigation_map()
		var std_nav := stage._region.navigation_mesh if is_instance_valid(stage._region) else null
		var boss_nav := stage._boss_region.navigation_mesh if is_instance_valid(stage._boss_region) else null
		var std_ok := std_nav != null \
			and is_equal_approx(std_nav.agent_radius, 0.65) \
			and is_equal_approx(std_nav.cell_size, 0.15) \
			and is_equal_approx(std_nav.cell_height, 0.10) \
			and is_equal_approx(std_nav.agent_max_climb, 0.30) \
			and is_equal_approx(std_nav.agent_max_slope, 40.0) \
			and is_equal_approx(std_nav.edge_max_error, 0.5) \
			and is_equal_approx(std_nav.border_size, 0.65) \
			and std_nav.get_polygon_count() > 0
		var boss_ok := boss_nav != null \
			and boss_map.is_valid() \
			and boss_map != std_map \
			and boss_nav.agent_radius >= float(spec["min_r"]) - 0.01 \
			and is_equal_approx(boss_nav.cell_size, 0.25) \
			and is_equal_approx(boss_nav.cell_height, 0.15) \
			and is_equal_approx(boss_nav.agent_max_climb, 0.35) \
			and is_equal_approx(boss_nav.agent_max_slope, 38.0) \
			and is_equal_approx(boss_nav.edge_max_error, 0.8) \
			and is_equal_approx(boss_nav.border_size, boss_nav.agent_radius) \
			and boss_nav.get_polygon_count() > 0
		var bound_ok := is_instance_valid(stage.boss) \
			and stage.boss._agent != null \
			and stage.boss._agent.get_navigation_map() == boss_map \
			and is_equal_approx(rad_to_deg(stage.boss.floor_max_angle), 46.0)
		_check("%s dual navmaps baked with aligned params and boss bound to boss_map" % String(spec["name"]),
			std_ok and boss_ok and bound_ok,
			"std_ok=%s boss_ok=%s bound=%s boss_r=%.2f polys=%d/%d" % [
				str(std_ok), str(boss_ok), str(bound_ok),
				boss_nav.agent_radius if boss_nav else -1.0,
				std_nav.get_polygon_count() if std_nav else 0,
				boss_nav.get_polygon_count() if boss_nav else 0,
			])

		stage.queue_free()
		await _frames(3)

	# 1b. Pure flying boss (fear_oculus) does not depend on ground boss_map.
	var fear_stage := load("res://maps/realms/fear_boss.tscn").instantiate() as RealmStage
	add_child(fear_stage)
	await _frames(4)
	_freeze_stage(fear_stage)
	var fear_ok := is_instance_valid(fear_stage.boss) \
		and not fear_stage.get_boss_navigation_map().is_valid() \
		and fear_stage.get_navigation_map_for_actor(fear_stage.boss) == RID()
	_check("fear_boss flying boss skips ground boss_map and preserves direct flight",
		fear_ok, "boss_map_valid=%s actor_map_valid=%s" % [
			str(fear_stage.get_boss_navigation_map().is_valid()),
			str(fear_stage.get_navigation_map_for_actor(fear_stage.boss).is_valid()),
		])
	fear_stage.queue_free()
	await _frames(3)

	# 1c. Standalone scene without boss_map smoothly falls back to default world navmap.
	var standalone := Node3D.new()
	add_child(standalone)
	var floor_body := _make_static_box(Vector3(0.0, -0.25, 0.0), Vector3(16.0, 0.5, 16.0), CollisionLayers.WORLD)
	floor_body.add_to_group("navigation_geometry")
	standalone.add_child(floor_body)
	var region := NavigationRegion3D.new()
	var nav := NavigationMesh.new()
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nav.geometry_source_group_name = "navigation_geometry"
	GroundLocomotion3D.apply_standard_nav_mesh_params(nav)
	region.navigation_mesh = nav
	standalone.add_child(region)
	region.bake_navigation_mesh(false)
	var solo_enemy := preload("res://actors/enemy/enemy.tscn").instantiate() as Enemy
	solo_enemy.position = Vector3(0.0, 0.05, 0.0)
	standalone.add_child(solo_enemy)
	solo_enemy.set_physics_process(false)
	await _frames(2)
	var fallback_ok := solo_enemy._agent != null \
		and solo_enemy._agent.get_navigation_map() == region.get_navigation_map() \
		and is_equal_approx(solo_enemy._agent.path_desired_distance, GroundLocomotion3D.PATH_DESIRED_DISTANCE) \
		and solo_enemy._agent.path_search_max_polygons == GroundLocomotion3D.PATH_SEARCH_MAX_POLYGONS \
		and is_equal_approx(rad_to_deg(solo_enemy.floor_max_angle), GroundLocomotion3D.FLOOR_MAX_ANGLE_DEG)
	_check("standalone scene without boss_map falls back cleanly to default standard map", fallback_ok)
	standalone.queue_free()
	await _frames(3)


func _test_wrath_clearance_and_west_transfer_bridge() -> void:
	# 2a. wrath_1 lava pools have >= 0.50m concentric capsule clearance beyond LavaNavBlocker rim.
	var stage1 := load("res://maps/realms/wrath_1.tscn").instantiate() as RealmStage
	add_child(stage1)
	await _frames(4)
	_freeze_stage(stage1)
	var nav_map1 := stage1.get_standard_navigation_map()
	var pools := (stage1.geometry as WrathRealm).lava_pools
	var min_pool_clearance := INF
	var pool_details: Array[String] = []
	for bed: Vector4 in pools.beds:
		var rx := bed.z + preload("res://environments/wrath/lava_pools.gd").NAV_BLOCKER_MARGIN
		var rz := bed.w + preload("res://environments/wrath/lava_pools.gd").NAV_BLOCKER_MARGIN
		var center := Vector3(bed.x, 0.0, bed.y)
		# Sample 8 radial rim points right outside the physics barrier.
		var bed_min := INF
		for k in 8:
			var ang := TAU * float(k) / 8.0
			var rim_pt := Vector3(bed.x + cos(ang) * rx, 0.0, bed.y + sin(ang) * rz)
			var nav_pt := NavigationServer3D.map_get_closest_point(nav_map1, rim_pt)
			# Clearance is radial distance outside the ellipse boundary.
			var clearance := _flat_dist(nav_pt, rim_pt)
			var norm_nav := Vector2((nav_pt.x - center.x) / rx, (nav_pt.z - center.z) / rz).length()
			if norm_nav < 1.0:
				clearance = -clearance
			bed_min = minf(bed_min, clearance)
		min_pool_clearance = minf(min_pool_clearance, bed_min)
		pool_details.append("(%.1f,%.1f)min=%.2fm" % [bed.x, bed.y, bed_min])
	_check("wrath_1 lava pools maintain >= 0.50m NavMesh clearance outside LavaNavBlocker",
		min_pool_clearance >= 0.50, "; ".join(pool_details))
	stage1.queue_free()
	await _frames(3)

	# 2b. wrath_2 slag trenches clearance >= 0.50m AND WestTransferBridge 100% connected.
	var stage2 := load("res://maps/realms/wrath_2.tscn").instantiate() as RealmStage
	add_child(stage2)
	await _frames(4)
	_freeze_stage(stage2)
	var nav_map2 := stage2.get_standard_navigation_map()
	var ft_script := preload("res://environments/wrath/furnace_terraces.gd")
	var near_bank: float = ft_script.NEAR_BANK
	var far_bank: float = ft_script.FAR_BANK
	var min_slag_clearance := INF
	var slag_details: Array[String] = []
	for slot: Vector2 in ft_script.TRENCHES:
		var mid_x := (slot.x + slot.y) * 0.5
		# Check south bank (z = NEAR_BANK) and north bank (z = FAR_BANK) clearance.
		var south_rim := Vector3(mid_x, 0.0, near_bank + 0.04)
		var south_nav := NavigationServer3D.map_get_closest_point(nav_map2, south_rim)
		var south_clear := south_nav.z - near_bank
		var north_rim := Vector3(mid_x, 0.0, far_bank - 0.04)
		var north_nav := NavigationServer3D.map_get_closest_point(nav_map2, north_rim)
		var north_clear := far_bank - north_nav.z
		var slot_min := minf(south_clear, north_clear)
		min_slag_clearance = minf(min_slag_clearance, slot_min)
		slag_details.append("[%.0f..%.0f]:S=%.2f,N=%.2f" % [slot.x, slot.y, south_clear, north_clear])
	_check("wrath_2 slag trenches maintain >= 0.50m NavMesh clearance from SlagGuardBoundary",
		min_slag_clearance >= 0.50, "; ".join(slag_details))

	# Verify WestTransferBridge (x=-14.0, y=2.1 for z in [-15..1], ramps z=10..-22) is 100% continuous.
	var bridge_samples := [
		Vector3(-14.0, 0.25, 9.0),
		Vector3(-14.0, 1.15, 5.0),
		Vector3(-14.0, 2.10, 0.5),
		Vector3(-14.0, 2.10, -4.0),
		Vector3(-14.0, 2.10, -8.5),
		Vector3(-14.0, 2.10, -13.0),
		Vector3(-14.0, 1.50, -17.0),
		Vector3(-14.0, 0.30, -21.0),
	]
	var bridge_pts_ok := true
	var bridge_errs: Array[String] = []
	for pt: Vector3 in bridge_samples:
		var snap := NavigationServer3D.map_get_closest_point(nav_map2, pt)
		var xz_err := _flat_dist(snap, pt)
		var y_err := absf(snap.y - pt.y)
		if xz_err > 0.65 or y_err > 0.45:
			bridge_pts_ok = false
			bridge_errs.append("z=%.1f->%s(xz=%.2f,y=%.2f)" % [pt.z, str(snap), xz_err, y_err])
	var bridge_path := NavigationServer3D.map_get_path(nav_map2, bridge_samples[0], bridge_samples[bridge_samples.size() - 1], true)
	var bridge_elevated_ok := bridge_path.size() >= 2
	var reached_end := bridge_path.size() >= 2 and _flat_dist(bridge_path[bridge_path.size() - 1], bridge_samples[bridge_samples.size() - 1]) <= 0.8
	var max_path_y := -10.0
	var stayed_on_bridge := true
	for p: Vector3 in bridge_path:
		max_path_y = maxf(max_path_y, p.y)
		if p.z < -2.0 and p.z > -14.0:
			if p.y < 1.65 or absf(p.x - (-14.0)) > 3.2:
				stayed_on_bridge = false
	_check("wrath_2 WestTransferBridge NavMesh is 100% continuous with zero SlagNavCarver slicing",
		bridge_pts_ok and bridge_elevated_ok and reached_end and max_path_y >= 1.95 and stayed_on_bridge,
		"pts_ok=%s path_pts=%d end_ok=%s max_y=%.2f on_bridge=%s errs=%s" % [
			str(bridge_pts_ok), bridge_path.size(), str(reached_end), max_path_y,
			str(stayed_on_bridge), ";".join(bridge_errs),
		])

	# Verify a real enemy traverses WestTransferBridge from south approach to north landing without stalling.
	var walker := stage2.enemies[0] as Enemy
	walker.global_position = Vector3(-14.0, 0.15, 9.8)
	walker.velocity = Vector3.ZERO
	stage2.player.global_position = Vector3(-14.0, 0.15, -22.5)
	if walker is WrathRealmEnemy:
		(walker as WrathRealmEnemy).attack_phase = WrathRealmEnemy.Attack.APPROACH
		(walker as WrathRealmEnemy).attack_left = 0.0
	walker.set_physics_process(true)
	var peak_y := 0.0
	var crossed_bridge := false
	for _f in 620:
		await _frames(1)
		if walker.health.is_dead():
			break
		peak_y = maxf(peak_y, walker.global_position.y)
		if walker.global_position.z <= -18.0 and peak_y >= 1.95:
			crossed_bridge = true
			break
	walker.set_physics_process(false)
	_check("wrath_2 enemy traverses WestTransferBridge end-to-end across slag trench",
		crossed_bridge and not walker.health.is_dead(),
		"pos=%s peak_y=%.2f dead=%s" % [str(walker.global_position), peak_y, str(walker.health.is_dead())])

	stage2.queue_free()
	await _frames(3)


func _test_ground_locomotion_steps_slope_and_wall() -> void:
	# 3a. 0.15m vertical step climb.
	var step15 := await _run_step_trial(0.15)
	_check("GroundLocomotion3D smoothly steps up 0.15m vertical ledge",
		bool(step15["climbed"]) and absf(float(step15["end_y"]) - 0.15) <= 0.08,
		"end_pos=%s stepped=%s" % [str(step15["end_pos"]), str(step15["step_count"])])

	# 3b. 0.28m vertical step climb (just under STEP_HEIGHT = 0.30m).
	var step28 := await _run_step_trial(0.28)
	_check("GroundLocomotion3D smoothly steps up 0.28m vertical ledge",
		bool(step28["climbed"]) and absf(float(step28["end_y"]) - 0.28) <= 0.08,
		"end_pos=%s stepped=%s" % [str(step28["end_pos"]), str(step28["step_count"])])

	# 3c. 0.50m tall wall rejected (never climbs, never clips through wall at z=-2.0 with r=0.40m).
	var wall50 := await _run_step_trial(0.50)
	_check("GroundLocomotion3D blocks 0.50m tall wall without clipping or false climbing",
		not bool(wall50["climbed"]) and float(wall50["end_y"]) < 0.10 and float(wall50["end_z"]) > -1.65,
		"end_pos=%s stepped=%s" % [str(wall50["end_pos"]), str(wall50["step_count"])])

	# 3d. 45 deg ramp climbed smoothly (within 48 deg floor_max_angle tolerance band).
	var ramp45 := await _run_ramp_trial(45.0)
	_check("GroundLocomotion3D climbs 45 deg slope cleanly without snagging",
		bool(ramp45["reached_top"]) and float(ramp45["end_y"]) >= 1.35,
		"end_pos=%s" % [str(ramp45["end_pos"])])


func _run_step_trial(ledge_height: float) -> Dictionary:
	var arena := Node3D.new()
	add_child(arena)
	arena.add_child(_make_static_box(Vector3(0.0, -0.25, 0.0), Vector3(12.0, 0.5, 16.0), CollisionLayers.WORLD))
	# Ledge starts at z = -2.0 and extends to z = -6.0.
	arena.add_child(_make_static_box(
		Vector3(0.0, ledge_height * 0.5, -4.0),
		Vector3(6.0, ledge_height, 4.0),
		CollisionLayers.WORLD
	))
	var body := _make_test_body(Vector3(0.0, 0.05, 0.5), 0.40, 1.80)
	arena.add_child(body)
	var loco := GroundLocomotion3D.new()
	GroundLocomotion3D.configure_body(body, false)
	await _frames(2)

	var step_count := 0
	var dt := 1.0 / 60.0
	for _i in 120:
		body.velocity.x = 0.0
		body.velocity.z = -3.8
		if not body.is_on_floor():
			body.velocity.y -= 18.0 * dt
		else:
			body.velocity.y = 0.0
		var info := loco.move_and_step(body, dt, GroundLocomotion3D.STEP_HEIGHT, true)
		if bool(info["stepped"]):
			step_count += 1
		await _frames(1)
		if body.global_position.z < -3.2:
			break
	var end_pos := body.global_position
	arena.queue_free()
	await _frames(2)
	return {
		"climbed": end_pos.z <= -2.6 and end_pos.y >= ledge_height - 0.08,
		"end_y": end_pos.y,
		"end_z": end_pos.z,
		"end_pos": end_pos,
		"step_count": step_count,
	}


func _run_ramp_trial(angle_deg: float) -> Dictionary:
	var arena := Node3D.new()
	add_child(arena)
	arena.add_child(_make_static_box(Vector3(0.0, -0.25, 0.0), Vector3(12.0, 0.5, 16.0), CollisionLayers.WORLD))
	var rise := 1.5
	var run := rise / tan(deg_to_rad(angle_deg))
	var ramp_body := StaticBody3D.new()
	ramp_body.collision_layer = CollisionLayers.WORLD
	ramp_body.collision_mask = CollisionLayers.NONE
	var hull := ConvexPolygonShape3D.new()
	# Ramp rises from z = -1.0 (y = 0) to z = -1.0 - run (y = rise), plus top deck to z = -5.5.
	var z0 := -1.0
	var z1 := z0 - run
	var z2 := z1 - 3.0
	hull.points = PackedVector3Array([
		Vector3(-2.5, 0.0, z0), Vector3(2.5, 0.0, z0),
		Vector3(-2.5, rise, z1), Vector3(2.5, rise, z1),
		Vector3(-2.5, rise, z2), Vector3(2.5, rise, z2),
		Vector3(-2.5, -0.2, z0), Vector3(2.5, -0.2, z0),
		Vector3(-2.5, -0.2, z2), Vector3(2.5, -0.2, z2),
	])
	var col := CollisionShape3D.new()
	col.shape = hull
	ramp_body.add_child(col)
	arena.add_child(ramp_body)

	var body := _make_test_body(Vector3(0.0, 0.05, 0.8), 0.40, 1.80)
	arena.add_child(body)
	var loco := GroundLocomotion3D.new()
	GroundLocomotion3D.configure_body(body, false)
	await _frames(2)

	var dt := 1.0 / 60.0
	for _i in 180:
		body.velocity.x = 0.0
		body.velocity.z = -3.8
		if not body.is_on_floor():
			body.velocity.y -= 18.0 * dt
		else:
			body.velocity.y = 0.0
		loco.move_and_step(body, dt, GroundLocomotion3D.STEP_HEIGHT, true)
		await _frames(1)
		if body.global_position.z <= z1 - 0.8 and body.global_position.y >= rise - 0.15:
			break
	var end_pos := body.global_position
	arena.queue_free()
	await _frames(2)
	return {
		"reached_top": end_pos.z <= z1 - 0.5 and end_pos.y >= rise - 0.15,
		"end_y": end_pos.y,
		"end_pos": end_pos,
	}


func _test_context_steering_scenarios() -> void:
	# 4a. 90-degree convex corner wrap-around without zero-velocity deadlock.
	var corner_res := await _run_steering_corner_trial()
	_check("ContextSteering3D wraps smoothly around 90 deg convex corner with zero deadlock",
		bool(corner_res["passed"]),
		"end_pos=%s zero_ticks=%d" % [str(corner_res["end_pos"]), int(corner_res["zero_ticks"])])

	# 4b. Narrow doorway (1.8m opening) traversal.
	var door_res := await _run_steering_doorway_trial()
	_check("ContextSteering3D threads 1.8m narrow doorway cleanly",
		bool(door_res["passed"]),
		"end_pos=%s" % [str(door_res["end_pos"])])

	# 4c. Head-on two enemies passing each other cleanly.
	var pair_res := await _run_steering_head_on_trial()
	_check("ContextSteering3D resolves head-on two-enemy passing without deadlock",
		bool(pair_res["passed"]),
		"a=%s b=%s" % [str(pair_res["a_pos"]), str(pair_res["b_pos"])])

	# 4d. Lava-rim tangential detour without entering lava or braking to zero.
	var lava_res := await _run_steering_lava_detour_trial()
	_check("ContextSteering3D detours tangentially along lava rim with zero rim deadlock",
		bool(lava_res["passed"]),
		"end_pos=%s entered=%s zero_ticks=%d" % [
			str(lava_res["end_pos"]), str(lava_res["entered"]), int(lava_res["zero_ticks"]),
		])


func _run_steering_corner_trial() -> Dictionary:
	var arena := Node3D.new()
	add_child(arena)
	arena.add_child(_make_static_box(Vector3(0.0, -0.25, 0.0), Vector3(20.0, 0.5, 20.0), CollisionLayers.WORLD))
	# 90-degree pillar right in front of the agent.
	arena.add_child(_make_static_box(Vector3(0.0, 1.25, 0.0), Vector3(2.4, 2.5, 2.4), CollisionLayers.WORLD))
	var body := _make_test_body(Vector3(0.0, 0.05, 3.2), 0.40, 1.80)
	arena.add_child(body)
	var loco := GroundLocomotion3D.new()
	var steer := ContextSteering3D.new(0)
	GroundLocomotion3D.configure_body(body, false)
	await _frames(2)

	var goal := Vector3(0.0, 0.05, -3.4)
	var zero_ticks := 0
	var dt := 1.0 / 60.0
	for _i in 240:
		var to_goal := goal - body.global_position
		to_goal.y = 0.0
		if to_goal.length() <= 0.75:
			break
		var dir := steer.steer(body, to_goal.normalized(), {"check_allies": false})
		if dir.length_squared() < 0.01:
			zero_ticks += 1
		body.velocity.x = dir.x * 3.8
		body.velocity.z = dir.z * 3.8
		body.velocity.y = 0.0 if body.is_on_floor() else (body.velocity.y - 18.0 * dt)
		loco.move_and_step(body, dt, GroundLocomotion3D.STEP_HEIGHT, true)
		await _frames(1)
	var end_pos := body.global_position
	arena.queue_free()
	await _frames(2)
	return {
		"passed": _flat_dist(end_pos, goal) <= 1.1 and zero_ticks == 0,
		"end_pos": end_pos,
		"zero_ticks": zero_ticks,
	}


func _run_steering_doorway_trial() -> Dictionary:
	var arena := Node3D.new()
	add_child(arena)
	arena.add_child(_make_static_box(Vector3(0.0, -0.25, 0.0), Vector3(20.0, 0.5, 20.0), CollisionLayers.WORLD))
	# Two wall halves leaving a 1.8m central doorway (x in [-0.9, +0.9]).
	arena.add_child(_make_static_box(Vector3(-4.9, 1.25, 0.0), Vector3(8.0, 2.5, 0.8), CollisionLayers.WORLD))
	arena.add_child(_make_static_box(Vector3(4.9, 1.25, 0.0), Vector3(8.0, 2.5, 0.8), CollisionLayers.WORLD))
	var body := _make_test_body(Vector3(0.15, 0.05, 3.0), 0.40, 1.80)
	arena.add_child(body)
	var loco := GroundLocomotion3D.new()
	var steer := ContextSteering3D.new(1)
	GroundLocomotion3D.configure_body(body, false)
	await _frames(2)

	var goal := Vector3(0.0, 0.05, -3.0)
	var dt := 1.0 / 60.0
	for _i in 180:
		var to_goal := goal - body.global_position
		to_goal.y = 0.0
		if to_goal.length() <= 0.65:
			break
		var dir := steer.steer(body, to_goal.normalized(), {"check_allies": false})
		body.velocity.x = dir.x * 3.8
		body.velocity.z = dir.z * 3.8
		body.velocity.y = 0.0 if body.is_on_floor() else (body.velocity.y - 18.0 * dt)
		loco.move_and_step(body, dt, GroundLocomotion3D.STEP_HEIGHT, true)
		await _frames(1)
	var end_pos := body.global_position
	arena.queue_free()
	await _frames(2)
	return {
		"passed": end_pos.z <= -2.2,
		"end_pos": end_pos,
	}


func _run_steering_head_on_trial() -> Dictionary:
	var arena := Node3D.new()
	add_child(arena)
	arena.add_child(_make_static_box(Vector3(0.0, -0.25, 0.0), Vector3(16.0, 0.5, 16.0), CollisionLayers.WORLD))
	var body_a := _make_test_body(Vector3(-3.0, 0.05, 0.0), 0.40, 1.80, CollisionLayers.ENEMIES)
	var body_b := _make_test_body(Vector3(3.0, 0.05, 0.0), 0.40, 1.80, CollisionLayers.ENEMIES)
	arena.add_child(body_a)
	arena.add_child(body_b)
	var loco_a := GroundLocomotion3D.new()
	var loco_b := GroundLocomotion3D.new()
	var steer_a := ContextSteering3D.new(0)
	var steer_b := ContextSteering3D.new(1)
	GroundLocomotion3D.configure_body(body_a, false)
	GroundLocomotion3D.configure_body(body_b, false)
	await _frames(2)

	var goal_a := Vector3(3.0, 0.05, 0.0)
	var goal_b := Vector3(-3.0, 0.05, 0.0)
	var dt := 1.0 / 60.0
	for _i in 220:
		var da := goal_a - body_a.global_position
		da.y = 0.0
		var db := goal_b - body_b.global_position
		db.y = 0.0
		if da.length() <= 0.75 and db.length() <= 0.75:
			break
		if da.length() > 0.75:
			var sa := steer_a.steer(body_a, da.normalized(), {"check_allies": true})
			body_a.velocity.x = sa.x * 3.6
			body_a.velocity.z = sa.z * 3.6
		else:
			body_a.velocity.x = 0.0
			body_a.velocity.z = 0.0
		if db.length() > 0.75:
			var sb := steer_b.steer(body_b, db.normalized(), {"check_allies": true})
			body_b.velocity.x = sb.x * 3.6
			body_b.velocity.z = sb.z * 3.6
		else:
			body_b.velocity.x = 0.0
			body_b.velocity.z = 0.0
		body_a.velocity.y = 0.0 if body_a.is_on_floor() else (body_a.velocity.y - 18.0 * dt)
		body_b.velocity.y = 0.0 if body_b.is_on_floor() else (body_b.velocity.y - 18.0 * dt)
		loco_a.move_and_step(body_a, dt, GroundLocomotion3D.STEP_HEIGHT, true)
		loco_b.move_and_step(body_b, dt, GroundLocomotion3D.STEP_HEIGHT, true)
		await _frames(1)
	var a_pos := body_a.global_position
	var b_pos := body_b.global_position
	arena.queue_free()
	await _frames(2)
	return {
		"passed": a_pos.x >= 2.0 and b_pos.x <= -2.0,
		"a_pos": a_pos,
		"b_pos": b_pos,
	}


func _run_steering_lava_detour_trial() -> Dictionary:
	var arena := Node3D.new()
	add_child(arena)
	arena.add_child(_make_static_box(Vector3(0.0, -0.25, 0.0), Vector3(20.0, 0.5, 20.0), CollisionLayers.WORLD))
	# Lava barrier centered at (0, 0) spanning x in [-2.0, +2.0], z in [-1.2, +1.2].
	var lava := _make_static_box(Vector3(0.0, 1.0, 0.0), Vector3(4.0, 2.4, 2.4), CollisionLayers.ENEMY_TERRAIN_BOUNDARY)
	lava.set_meta("walkable_surface", false)
	lava.set_meta("lava_hazard", true)
	arena.add_child(lava)
	var body := _make_test_body(Vector3(0.0, 0.05, 3.0), 0.40, 1.80)
	body.collision_mask = CollisionLayers.WORLD | CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	arena.add_child(body)
	var loco := GroundLocomotion3D.new()
	var steer := ContextSteering3D.new(0)
	GroundLocomotion3D.configure_body(body, false)
	await _frames(2)

	var goal := Vector3(0.0, 0.05, -3.2)
	var entered := false
	var zero_ticks := 0
	var dt := 1.0 / 60.0
	for _i in 260:
		var to_goal := goal - body.global_position
		to_goal.y = 0.0
		if to_goal.length() <= 0.85:
			break
		var dir := steer.steer(body, to_goal.normalized(), {
			"obstacle_mask": CollisionLayers.WORLD | CollisionLayers.ENEMY_TERRAIN_BOUNDARY,
			"check_ledge_and_lava": true,
			"check_allies": false,
		})
		if dir.length_squared() < 0.01:
			zero_ticks += 1
		body.velocity.x = dir.x * 3.8
		body.velocity.z = dir.z * 3.8
		body.velocity.y = 0.0 if body.is_on_floor() else (body.velocity.y - 18.0 * dt)
		loco.move_and_step(body, dt, GroundLocomotion3D.STEP_HEIGHT, true)
		await _frames(1)
		if absf(body.global_position.x) < 1.85 and absf(body.global_position.z) < 1.05:
			entered = true
			break
	var end_pos := body.global_position
	arena.queue_free()
	await _frames(2)
	return {
		"passed": not entered and zero_ticks == 0 and end_pos.z <= -1.6,
		"end_pos": end_pos,
		"entered": entered,
		"zero_ticks": zero_ticks,
	}


func _make_static_box(pos: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = layer
	body.collision_mask = CollisionLayers.NONE
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)
	return body


func _make_test_body(pos: Vector3, radius: float, height: float, layer: int = CollisionLayers.ENEMIES) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.position = pos
	body.collision_layer = layer
	body.collision_mask = CollisionLayers.WORLD
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = height
	col.shape = cap
	col.position = Vector3(0.0, height * 0.5, 0.0)
	body.add_child(col)
	return body
