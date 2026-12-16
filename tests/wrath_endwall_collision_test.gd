extends Node3D
## Headless regression tests for Wrath realm end-wall solid collision,
## anti-clipping, hollow-box NavMesh hygiene, and spawn-point clearance.

const WRATH_1 := preload("res://maps/realms/wrath_1.tscn")
const WRATH_2 := preload("res://maps/realms/wrath_2.tscn")
const WRATH_BOSS := preload("res://maps/realms/wrath_boss.tscn")

var checks := 0
var failed := 0


func _ready() -> void:
	await _run()
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	OS.delay_msec(150)
	await get_tree().process_frame
	print("WRATH ENDWALL COLLISION: %d checks, %d failed" % [checks, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		failed += 1
		var suffix := (" (" + detail + ")") if not detail.is_empty() else ""
		print("  FAIL: %s%s" % [label, suffix])


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _load_stage(scene: PackedScene) -> RealmStage:
	var stage := scene.instantiate() as RealmStage
	add_child(stage)
	if is_instance_valid(stage.player):
		stage.player.set_physics_process(false)
		stage.player.set_process_unhandled_input(false)
	for enemy in stage.enemies:
		enemy.set_physics_process(false)
	await _frames(6)
	return stage


func _unload_stage(stage: RealmStage) -> void:
	stage.queue_free()
	for _i in 3:
		await get_tree().process_frame


func _count_nav_polys_inside_world(stage: RealmStage) -> Dictionary:
	var region := stage.get_node_or_null("NavigationRegion") as NavigationRegion3D
	if not is_instance_valid(region) or region.navigation_mesh == null:
		return {"count": -1, "bodies": []}
	var nav := region.navigation_mesh
	var verts := nav.get_vertices()
	var space := get_world_3d().direct_space_state
	var inside := 0
	var names: Array[String] = []
	for p_idx in nav.get_polygon_count():
		var poly := nav.get_polygon(p_idx)
		var center := Vector3.ZERO
		for vi in poly:
			center += verts[vi]
		center /= float(poly.size())
		var pq := PhysicsPointQueryParameters3D.new()
		pq.position = center + Vector3.UP * 0.5
		pq.collision_mask = CollisionLayers.WORLD
		var hits := space.intersect_point(pq, 2)
		if not hits.is_empty():
			inside += 1
			var nm := str(hits[0]["collider"].name)
			if not names.has(nm):
				names.append(nm)
	return {"count": inside, "bodies": names}


func _check_spawn_points_safe(
	label: String,
	stage: RealmStage,
	points: Array[Vector3],
	max_abs_x: float,
	min_z: float,
	max_z: float
) -> void:
	var space := get_world_3d().direct_space_state
	var nav_map := get_world_3d().navigation_map
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.8
	var bad_points: Array[String] = []
	for p in points:
		if absf(p.x) > max_abs_x or p.z < min_z or p.z > max_z:
			bad_points.append("oob:%s" % str(p))
			continue
		var cq := PhysicsShapeQueryParameters3D.new()
		cq.shape = cap
		cq.transform = Transform3D(Basis.IDENTITY, stage.to_global(p) + Vector3.UP * 0.95)
		cq.collision_mask = CollisionLayers.WORLD
		var hits := space.intersect_shape(cq, 4)
		if not hits.is_empty():
			bad_points.append("overlap:%s->%s" % [str(p), str(hits[0]["collider"].name)])
			continue
		var nav_pt := NavigationServer3D.map_get_closest_point(nav_map, stage.to_global(p))
		var flat_d := Vector2(nav_pt.x - p.x, nav_pt.z - p.z).length()
		var dy := absf(nav_pt.y - p.y)
		if flat_d > 0.55 or dy > 0.85:
			bad_points.append("offnav:%s(d=%.2f,dy=%.2f,nav=%s)" % [str(p), flat_d, dy, str(nav_pt)])
	_check(label, bad_points.is_empty(), ", ".join(bad_points))


func _run() -> void:
	await _verify_wrath_2()
	await _verify_wrath_1()
	await _verify_wrath_boss()


func _verify_wrath_2() -> void:
	var stage := await _load_stage(WRATH_2)
	var space := get_world_3d().direct_space_state
	var nav_map := get_world_3d().navigation_map

	# 1. North end wall visual-to-collider alignment across the full furnace face,
	# flanking bronze pipes, and outer ClosingEndWall at chest and head height.
	var front_misses: Array[String] = []
	for y in [1.0, 1.8]:
		for x in [-13.0, -10.1, -7.2, -6.15, -4.3, -2.0, 0.0, 2.0, 4.3, 6.15, 7.2, 10.1, 13.0]:
			var ray := PhysicsRayQueryParameters3D.create(
				Vector3(x, y, -47.0), Vector3(x, y, -56.0), CollisionLayers.WORLD
			)
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or (hit["position"] as Vector3).z < -51.55:
				var hit_z: float = (hit["position"] as Vector3).z if not hit.is_empty() else -999.0
				front_misses.append("x=%.2f,y=%.1f->z=%.2f" % [x, y, hit_z])
		for x in [-15.2, -14.2, -13.4, 13.4, 14.2, 15.2]:
			var ray := PhysicsRayQueryParameters3D.create(
				Vector3(x, y, -47.0), Vector3(x, y, -56.0), CollisionLayers.WORLD
			)
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or (hit["position"] as Vector3).z < -53.10:
				var hit_z: float = (hit["position"] as Vector3).z if not hit.is_empty() else -999.0
				front_misses.append("pipe x=%.2f,y=%.1f->z=%.2f" % [x, y, hit_z])
		for x in [-34.0, -25.0, -18.0, 18.0, 25.0, 34.0]:
			var ray := PhysicsRayQueryParameters3D.create(
				Vector3(x, y, -47.0), Vector3(x, y, -56.0), CollisionLayers.WORLD
			)
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or (hit["position"] as Vector3).z < -53.25:
				var hit_z: float = (hit["position"] as Vector3).z if not hit.is_empty() else -999.0
				front_misses.append("outer x=%.1f,y=%.1f->z=%.2f" % [x, y, hit_z])
	_check("wrath_2 north end wall rays hit visual front face with no gaps", front_misses.is_empty(), ", ".join(front_misses))

	# 2. Outside-in raycasts confirm two-sided solid blocking (no one-way pass-through).
	var back_misses: Array[String] = []
	for x in [-30.0, -14.2, -10.1, -6.15, -4.3, 0.0, 4.3, 6.15, 10.1, 14.2, 30.0]:
		var north_back := PhysicsRayQueryParameters3D.create(
			Vector3(x, 1.1, -58.0), Vector3(x, 1.1, -48.0), CollisionLayers.WORLD
		)
		if space.intersect_ray(north_back).is_empty():
			back_misses.append("north_out_in x=%.1f" % x)
		var south_back := PhysicsRayQueryParameters3D.create(
			Vector3(x, 1.1, 56.0), Vector3(x, 1.1, 48.0), CollisionLayers.WORLD
		)
		if space.intersect_ray(south_back).is_empty():
			back_misses.append("south_out_in x=%.1f" % x)
	_check("wrath_2 north and south end walls block outside-in rays", back_misses.is_empty(), ", ".join(back_misses))

	# 3. Solid interior occupancy check: no hollow cavities inside piers, jamb backings, or shoulders.
	var cavity_leaks: Array[String] = []
	var sphere := SphereShape3D.new()
	sphere.radius = 0.15
	for pt: Vector3 in [
		Vector3(-10.1, 1.0, -52.4), Vector3(10.1, 1.0, -52.4),
		Vector3(-10.1, 1.0, -53.8), Vector3(10.1, 1.0, -53.8),
		Vector3(-6.15, 1.0, -52.4), Vector3(6.15, 1.0, -52.4),
		Vector3(-4.3, 1.0, -52.92), Vector3(4.3, 1.0, -52.92),
		Vector3(0.0, 1.0, -52.4),
		Vector3(-27.7, 0.9, 38.6),
	]:
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = sphere
		sq.transform = Transform3D(Basis.IDENTITY, pt)
		sq.collision_mask = CollisionLayers.WORLD
		if space.intersect_shape(sq, 1).is_empty():
			cavity_leaks.append(str(pt))
	_check("wrath_2 furnace piers, jamb backings, bulkhead and ingot drums are solid WORLD volumes",
		cavity_leaks.is_empty(), ", ".join(cavity_leaks))

	# 4. Live CharacterBody3D move_and_slide tests for both WrathRealmEnemy and Player.
	var guard := stage.enemies[0] as CharacterBody3D
	var enemy_clips: Array[String] = []
	for test_x in [-10.1, -6.15, -4.3, 0.0, 4.3, 6.15, 10.1]:
		guard.global_position = Vector3(test_x, 0.1, -48.5)
		guard.velocity = Vector3(0, 0, -9.0)
		for _s in 60:
			guard.move_and_slide()
		var min_allowed_z := -50.35 + 0.25 if absf(test_x) >= 3.3 and absf(test_x) <= 5.3 else -51.55 + 0.25
		if guard.global_position.z < min_allowed_z:
			enemy_clips.append("x=%.2f->z=%.2f(<%.2f)" % [test_x, guard.global_position.z, min_allowed_z])
	_check("wrath_2 live enemy move_and_slide cannot penetrate north end wall", enemy_clips.is_empty(), ", ".join(enemy_clips))

	var player_clips: Array[String] = []
	for test_x in [-10.1, -6.15, 0.0, 6.15, 10.1]:
		stage.player.global_position = Vector3(test_x, 0.1, -48.5)
		stage.player.velocity = Vector3(0, 0, -9.0)
		for _s in 60:
			stage.player.move_and_slide()
		if stage.player.global_position.z < -51.30:
			player_clips.append("x=%.2f->z=%.2f" % [test_x, stage.player.global_position.z])
	_check("wrath_2 live player move_and_slide cannot penetrate north end wall", player_clips.is_empty(), ", ".join(player_clips))

	# Enemy cannot walk through IngotDrumStack at (-27.7, 38.6).
	guard.global_position = Vector3(-27.7, 0.1, 41.2)
	guard.velocity = Vector3(0, 0, -6.0)
	for _s in 45:
		guard.move_and_slide()
	_check("wrath_2 ingot drum stack blocks enemy movement", guard.global_position.z > 39.4,
		"ended at z=%.2f" % guard.global_position.z)

	# 5. NavMesh hygiene: zero polygons inside WORLD colliders and none inside the furnace monolith.
	var nav_inside := _count_nav_polys_inside_world(stage)
	_check("wrath_2 NavMesh has zero hollow-box polygons inside WORLD colliders",
		int(nav_inside["count"]) == 0,
		"inside=%d bodies=%s" % [int(nav_inside["count"]), str(nav_inside["bodies"])])

	var bad_pier_nav: Array[String] = []
	for x in [-12.0, -10.1, -8.0, -6.15, -4.3, 0.0, 4.3, 6.15, 8.0, 10.1, 12.0]:
		var probe := Vector3(x, 0.1, -52.2)
		var closest := NavigationServer3D.map_get_closest_point(nav_map, probe)
		if closest.z < -51.45 and absf(closest.x - x) < 1.2:
			bad_pier_nav.append("x=%.1f->nav=%s" % [x, str(closest)])
	_check("wrath_2 NavMesh does not extend inside the north furnace monolith",
		bad_pier_nav.is_empty(), ", ".join(bad_pier_nav))

	# 6. All three wave spawn pools stay clear of walls/obstacles and on valid NavMesh.
	for wave in 3:
		var pts: Array[Vector3] = stage.geometry.call("encounter_wave_points", wave)
		_check_spawn_points_safe("wrath_2 wave %d spawn points clear of walls and on NavMesh" % wave,
			stage, pts, 34.0, -50.0, 52.0)

	# 7. Pathfinding connectivity across the entire arena and off elevated decks stays intact.
	var spawn_to_exit := NavigationServer3D.map_get_path(
		nav_map, Vector3(0.0, 0.1, 47.0), Vector3(0.0, 0.1, -48.5), true
	)
	_check("wrath_2 NavMesh connects player spawn to exit approach",
		spawn_to_exit.size() >= 2 and spawn_to_exit[-1].distance_to(Vector3(0.0, 0.1, -48.5)) < 1.2,
		"pts=%d end=%s" % [spawn_to_exit.size(), str(spawn_to_exit[-1]) if not spawn_to_exit.is_empty() else "empty"])
	var deck_disconnects: Array[String] = []
	for deck_pt: Vector3 in [
		Vector3(-14.0, 2.18, -10.0),
		Vector3(32.0, 2.53, -4.0),
		Vector3(11.0, 2.28, -33.0),
		Vector3(3.0, 2.28, -31.0),
	]:
		var deck_path := NavigationServer3D.map_get_path(nav_map, deck_pt, Vector3(0.0, 0.1, -48.5), true)
		if deck_path.size() < 2 or deck_path[-1].distance_to(Vector3(0.0, 0.1, -48.5)) >= 1.5:
			deck_disconnects.append(str(deck_pt))
	_check("wrath_2 elevated decks remain connected to exit approach on NavMesh",
		deck_disconnects.is_empty(), ", ".join(deck_disconnects))

	await _unload_stage(stage)


func _verify_wrath_1() -> void:
	var stage := await _load_stage(WRATH_1)
	var space := get_world_3d().direct_space_state
	var misses: Array[String] = []
	for x in [-20.0, -10.0, 0.0, 10.0, 20.0]:
		var r_in := PhysicsRayQueryParameters3D.create(Vector3(x, 1.1, -25.0), Vector3(x, 1.1, -35.0), CollisionLayers.WORLD)
		var r_out := PhysicsRayQueryParameters3D.create(Vector3(x, 1.1, -35.0), Vector3(x, 1.1, -25.0), CollisionLayers.WORLD)
		if space.intersect_ray(r_in).is_empty() or space.intersect_ray(r_out).is_empty():
			misses.append("x=%.1f" % x)
	_check("wrath_1 north end wall blocks rays from both sides", misses.is_empty(), ", ".join(misses))

	var nav_inside := _count_nav_polys_inside_world(stage)
	_check("wrath_1 NavMesh has zero hollow-box polygons inside WORLD colliders",
		int(nav_inside["count"]) == 0,
		"inside=%d bodies=%s" % [int(nav_inside["count"]), str(nav_inside["bodies"])])

	var all_pts: Array[Vector3] = []
	all_pts.append_array(stage.geometry.call("spawn_points"))
	all_pts.append_array(stage.geometry.call("deep_kiln_spawn_points"))
	_check_spawn_points_safe("wrath_1 all spawn points clear of walls and on NavMesh",
		stage, all_pts, 24.5, -30.5, 30.5)

	await _unload_stage(stage)


func _verify_wrath_boss() -> void:
	var stage := await _load_stage(WRATH_BOSS)
	var nav_inside := _count_nav_polys_inside_world(stage)
	_check("wrath_boss NavMesh has zero hollow-box polygons inside WORLD colliders",
		int(nav_inside["count"]) == 0,
		"inside=%d bodies=%s" % [int(nav_inside["count"]), str(nav_inside["bodies"])])
	await _unload_stage(stage)
