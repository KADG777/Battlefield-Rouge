extends Node
## P2 CI Gate (Part 1): 12-map static NavMesh clearance audit & NavigationLink3D integrity.
## Traverses all 8 regular realm maps (standard_map) and all 4 boss arenas (boss_map for
## ground bosses, standard_map for flying Fear Oculus), verifying every NavMesh polygon
## centroid & edge midpoint with real enemy/boss capsule rest/intersect queries and floor
## normal checks, plus verifying all stereo NavigationLink3D endpoints and bindings.

const REGULAR_MAPS := [
	"res://maps/realms/sloth_1.tscn",
	"res://maps/realms/sloth_2.tscn",
	"res://maps/realms/fear_1.tscn",
	"res://maps/realms/fear_2.tscn",
	"res://maps/realms/wrath_1.tscn",
	"res://maps/realms/wrath_2.tscn",
	"res://maps/realms/sorrow_1.tscn",
	"res://maps/realms/sorrow_2.tscn",
]

const BOSS_MAPS := [
	{"path": "res://maps/realms/sloth_boss.tscn", "ground_boss": true, "boss_r": 1.60},
	{"path": "res://maps/realms/wrath_boss.tscn", "ground_boss": true, "boss_r": 1.30},
	{"path": "res://maps/realms/sorrow_boss.tscn", "ground_boss": true, "boss_r": 1.18},
	{"path": "res://maps/realms/fear_boss.tscn", "ground_boss": false, "boss_r": 0.36},
]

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


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _run_12_map_static_clearance_audit()
	get_tree().paused = false
	await _frames(3)
	OS.delay_msec(120)
	print("NAV P2 12-MAP CLEARANCE AUDIT: %d checks, %d failed" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _freeze_stage_actors(stage: RealmStage) -> void:
	if is_instance_valid(stage.player):
		stage.player.set_physics_process(false)
		stage.player.set_process(false)
		stage.player.set_process_unhandled_input(false)
		if is_instance_valid(stage.player.dash):
			stage.player.dash.set_physics_process(false)
	for enemy in stage.enemies:
		if is_instance_valid(enemy):
			enemy.set_physics_process(false)
			enemy.set_process(false)
			enemy.visible = false
			enemy.collision_layer = CollisionLayers.NONE
			enemy.global_position = Vector3(0.0, 25.0, 0.0)


func _sample_floor_hit(space: PhysicsDirectSpaceState3D, pt: Vector3, centroid: Vector3, floor_cos: float) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(
		pt + Vector3.UP * 0.95,
		pt - Vector3.UP * 1.15,
		CollisionLayers.WORLD
	)
	var hit := space.intersect_ray(ray)
	if not hit.is_empty():
		var ny: float = (hit["normal"] as Vector3).y
		if ny >= floor_cos and GroundLocomotion3D.is_walkable_collider(hit["collider"]):
			return hit
		# Exact float seam between abutting ramp/floor boxes can hit a vertical end-cap triangle (ny ~ 0);
		# inset slightly (<= 0.08m) toward the polygon's own centroid to probe the interior floor surface.
		if absf(ny) < 0.08:
			var probes: Array[Vector3] = []
			if pt.distance_to(centroid) > 0.02:
				probes.append(pt.move_toward(centroid, minf(0.16, pt.distance_to(centroid) * 0.35)))
			probes.append(pt + Vector3(0.0, 0.0, 0.06))
			probes.append(pt + Vector3(0.0, 0.0, -0.06))
			probes.append(pt + Vector3(0.06, 0.0, 0.0))
			probes.append(pt + Vector3(-0.06, 0.0, 0.0))
			for probe_pt in probes:
				var inset_ray := PhysicsRayQueryParameters3D.create(
					probe_pt + Vector3.UP * 0.95,
					probe_pt - Vector3.UP * 1.15,
					CollisionLayers.WORLD
				)
				var inset_hit := space.intersect_ray(inset_ray)
				if not inset_hit.is_empty() and (inset_hit["normal"] as Vector3).y >= floor_cos \
						and GroundLocomotion3D.is_walkable_collider(inset_hit["collider"]):
					return inset_hit
	return hit


func _audit_nav_regions(
	space: PhysicsDirectSpaceState3D,
	regions: Array[NavigationRegion3D],
	cap_r: float,
	cap_h: float,
	step_h: float,
	max_slope_deg: float,
	floor_max_deg: float
) -> Dictionary:
	var shape := CapsuleShape3D.new()
	shape.radius = cap_r
	shape.height = cap_h
	var floor_cos := cos(deg_to_rad(floor_max_deg))
	var slope_lift := cap_r * tan(deg_to_rad(max_slope_deg)) + 0.08
	var bottom_clearance := maxf(step_h + 0.12, slope_lift)

	var seen: Dictionary = {}
	var total_polys := 0
	var total_samples := 0
	var violations: Array[String] = []

	for reg in regions:
		if not is_instance_valid(reg) or reg.navigation_mesh == null:
			continue
		var nav_mesh := reg.navigation_mesh
		var xform := reg.global_transform
		var verts := nav_mesh.get_vertices()
		var poly_count := nav_mesh.get_polygon_count()
		total_polys += poly_count
		for pi in poly_count:
			var poly := nav_mesh.get_polygon(pi)
			if poly.size() < 3:
				continue
			var centroid := Vector3.ZERO
			var sample_pts: Array[Vector3] = []
			for vi in poly.size():
				var a := xform * verts[poly[vi]]
				var b := xform * verts[poly[(vi + 1) % poly.size()]]
				centroid += a
				sample_pts.append((a + b) * 0.5)
			centroid /= float(poly.size())
			sample_pts.append(centroid)

			for pt in sample_pts:
				var key := Vector3i(roundi(pt.x * 3.0), roundi(pt.y * 2.0), roundi(pt.z * 3.0))
				if seen.has(key):
					continue
				seen[key] = true
				total_samples += 1

				var hit := _sample_floor_hit(space, pt, centroid, floor_cos)
				if hit.is_empty():
					if violations.size() < 20:
						violations.append("no_floor@(%.2f,%.2f,%.2f)" % [pt.x, pt.y, pt.z])
					else:
						violations.append("")
					continue
				var hit_normal: Vector3 = hit["normal"]
				var hit_pos: Vector3 = hit["position"]
				if hit_normal.y < floor_cos or not GroundLocomotion3D.is_walkable_collider(hit["collider"]):
					if violations.size() < 20:
						violations.append("bad_floor@(%.2f,%.2f,%.2f) ny=%.2f" % [pt.x, pt.y, pt.z, hit_normal.y])
					else:
						violations.append("")
					continue

				var query := PhysicsShapeQueryParameters3D.new()
				query.shape = shape
				query.transform = Transform3D(Basis.IDENTITY, Vector3(pt.x, hit_pos.y + bottom_clearance + cap_h * 0.5, pt.z))
				query.collision_mask = CollisionLayers.WORLD | CollisionLayers.ENEMY_TERRAIN_BOUNDARY
				query.collide_with_bodies = true
				query.collide_with_areas = false
				var rest := space.get_rest_info(query)
				if not rest.is_empty():
					var rest_n: Vector3 = rest.get("normal", Vector3.ZERO)
					var rid: RID = rest.get("rid", RID())
					var col_obj := instance_from_id(int(rest.get("collider_id", 0)))
					var bad_col := not GroundLocomotion3D.is_walkable_collider(col_obj)
					var steep_wall := rest_n.y < floor_cos
					if bad_col or steep_wall:
						if violations.size() < 20:
							var cname: String = str((col_obj as Node).name) if col_obj is Node else str(rid)
							violations.append("overlap@(%.2f,%.2f,%.2f) %s ny=%.2f" % [pt.x, hit_pos.y, pt.z, cname, rest_n.y])
						else:
							violations.append("")

	var preview: Array[String] = []
	for v in violations:
		if not v.is_empty() and preview.size() < 5:
			preview.append(v)
	return {
		"polys": total_polys,
		"samples": total_samples,
		"violations": violations.size(),
		"preview": ", ".join(preview),
	}


func _audit_map_nav_links(stage: RealmStage, space: PhysicsDirectSpaceState3D) -> Dictionary:
	var std_map := stage.get_standard_navigation_map()
	var links := stage.get_navigation_links()
	var bad_links: Array[String] = []
	for link in links:
		if not is_instance_valid(link):
			bad_links.append("invalid_link")
			continue
		if link.get_navigation_map() != std_map:
			bad_links.append("%s:wrong_map" % link.name)
			continue
		var g_start := link.to_global(link.start_position)
		var g_end := link.to_global(link.end_position)
		for tag_pt in [["start", g_start], ["end", g_end]]:
			var tag: String = tag_pt[0]
			var pt: Vector3 = tag_pt[1]
			var snap := NavigationServer3D.map_get_closest_point(std_map, pt)
			var snap_err := Vector2(snap.x - pt.x, snap.z - pt.z).length()
			var ray := PhysicsRayQueryParameters3D.create(pt + Vector3.UP * 1.1, pt - Vector3.UP * 1.4, CollisionLayers.WORLD)
			var hit := space.intersect_ray(ray)
			var floor_ok := not hit.is_empty() \
				and (hit["normal"] as Vector3).y >= cos(deg_to_rad(GroundLocomotion3D.FLOOR_MAX_ANGLE_DEG)) \
				and GroundLocomotion3D.is_walkable_collider(hit["collider"])
			if snap_err > 0.75 or absf(snap.y - pt.y) > 0.85 or not floor_ok:
				bad_links.append("%s.%s@(%.1f,%.1f,%.1f) err=%.2f floor=%s" % [
					link.name, tag, pt.x, pt.y, pt.z, snap_err, floor_ok
				])
	return {"count": links.size(), "bad": bad_links}


func _run_12_map_static_clearance_audit() -> void:
	var total_polys_all := 0
	var total_samples_all := 0
	var total_violations_all := 0
	var total_links_all := 0

	for path: String in REGULAR_MAPS:
		var stage := load(path).instantiate() as RealmStage
		add_child(stage)
		await _frames(4)
		_freeze_stage_actors(stage)
		var space := stage.get_world_3d().direct_space_state
		var label := path.get_file()
		var audit := _audit_nav_regions(
			space,
			stage.get_navigation_regions(),
			0.36,
			1.80,
			GroundLocomotion3D.STEP_HEIGHT,
			GroundLocomotion3D.STANDARD_AGENT_MAX_SLOPE,
			GroundLocomotion3D.FLOOR_MAX_ANGLE_DEG
		)
		total_polys_all += int(audit["polys"])
		total_samples_all += int(audit["samples"])
		total_violations_all += int(audit["violations"])
		_check("12-map clearance audit %s (standard_map)" % label,
			int(audit["polys"]) > 0 and int(audit["violations"]) == 0,
			"polys=%d samples=%d violations=%d %s" % [
				int(audit["polys"]), int(audit["samples"]), int(audit["violations"]), str(audit["preview"])
			])
		var link_audit := _audit_map_nav_links(stage, space)
		var bad_links: Array = link_audit["bad"]
		total_links_all += int(link_audit["count"])
		_check("NavigationLink3D audit %s" % label,
			int(link_audit["count"]) >= 2 and bad_links.is_empty(),
			"links=%d bad=%s" % [int(link_audit["count"]), ", ".join(bad_links)])
		stage.queue_free()
		await _frames(3)

	for spec: Dictionary in BOSS_MAPS:
		var path: String = spec["path"]
		var is_ground_boss: bool = spec["ground_boss"]
		var boss_r: float = spec["boss_r"]
		var stage := load(path).instantiate() as RealmStage
		add_child(stage)
		await _frames(4)
		_freeze_stage_actors(stage)
		var space := stage.get_world_3d().direct_space_state
		var label := path.get_file()
		var regions: Array[NavigationRegion3D] = []
		var audit: Dictionary
		if is_ground_boss:
			if is_instance_valid(stage._boss_region):
				regions.append(stage._boss_region)
			audit = _audit_nav_regions(
				space,
				regions,
				boss_r * 0.90,
				2.20,
				GroundLocomotion3D.BOSS_STEP_HEIGHT,
				GroundLocomotion3D.BOSS_AGENT_MAX_SLOPE,
				GroundLocomotion3D.BOSS_FLOOR_MAX_ANGLE_DEG
			)
		else:
			regions = stage.get_navigation_regions()
			audit = _audit_nav_regions(
				space,
				regions,
				0.36,
				1.80,
				GroundLocomotion3D.STEP_HEIGHT,
				GroundLocomotion3D.STANDARD_AGENT_MAX_SLOPE,
				GroundLocomotion3D.FLOOR_MAX_ANGLE_DEG
			)
		total_polys_all += int(audit["polys"])
		total_samples_all += int(audit["samples"])
		total_violations_all += int(audit["violations"])
		_check("12-map clearance audit %s (%s)" % [label, "boss_map" if is_ground_boss else "standard_map"],
			int(audit["polys"]) > 0 and int(audit["violations"]) == 0,
			"polys=%d samples=%d violations=%d %s" % [
				int(audit["polys"]), int(audit["samples"]), int(audit["violations"]), str(audit["preview"])
			])
		stage.queue_free()
		await _frames(3)

	print("AUDIT SUMMARY: 12 maps, %d polygons, %d samples, %d violations, %d links" % [
		total_polys_all, total_samples_all, total_violations_all, total_links_all
	])
