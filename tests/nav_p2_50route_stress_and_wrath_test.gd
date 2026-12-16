extends Node
## P2 CI Gate (Part 2):
## 1) 50-route fixed-seed cross-map navigation stress test across all 8 regular realm maps
##    covering NavigationLink3D drops/jumps, pillar wrapping, ramp climbing/descending,
##    doorway/bridge crossing, dual-enemy head-on passing, and seeded NavMesh patrol routes.
##    Hard CI thresholds: stuck_rate == 0%, L3/L4 fallback rate < 1%, path efficiency <= 1.25.
## 2) Ranged 2.0s real-muzzle LOS acquisition benchmark across all 4 realms' ranged archetypes.
## 3) Wrath 4-variant cross-trench bridge crossing assertion: all 4 Wrath variants placed directly
##    south of the 3 molten slag trenches with player on north bank (z < -12) must cross z <= -11
##    via bridges with cumulative lava-edge stall < 0.50s.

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
	await _run_50_route_stress_and_wrath_crossing()
	await _run_ranged_2s_los_benchmark()
	get_tree().paused = false
	await _frames(3)
	OS.delay_msec(120)
	print("NAV P2 50-ROUTE STRESS & WRATH GATE: %d checks, %d failed" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _freeze_stage_actors(stage: RealmStage) -> void:
	if is_instance_valid(stage.player):
		stage.player.set_physics_process(false)
		stage.player.set_process(false)
		stage.player.set_process_unhandled_input(false)
		if is_instance_valid(stage.player.dash):
			stage.player.dash.set_physics_process(false)
		stage.player.stats.set_modifier(&"test_no_shield", {Stats.MAX_SHIELD: {"mul": 0.0}})
		stage.player.health.max_health = 50000.0
		stage.player.health.health = 50000.0
	for enemy in stage.enemies:
		if is_instance_valid(enemy):
			enemy.set_physics_process(false)
			enemy.set_process(false)
			enemy.visible = false
			enemy.collision_layer = CollisionLayers.NONE
			enemy.global_position = Vector3(0.0, 25.0, 0.0)


func _collect_walkable_centroids(stage: RealmStage) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	var seen: Dictionary = {}
	for reg in stage.get_navigation_regions():
		if not is_instance_valid(reg) or reg.navigation_mesh == null:
			continue
		var nav_mesh := reg.navigation_mesh
		var xform := reg.global_transform
		var verts := nav_mesh.get_vertices()
		for pi in nav_mesh.get_polygon_count():
			var poly := nav_mesh.get_polygon(pi)
			if poly.size() < 3:
				continue
			var c := Vector3.ZERO
			for vi in poly.size():
				c += xform * verts[poly[vi]]
			c /= float(poly.size())
			var key := Vector3i(roundi(c.x * 0.5), roundi(c.y), roundi(c.z * 0.5))
			if seen.has(key):
				continue
			seen[key] = true
			pts.append(c)
	return pts


func _curated_routes_for_map(label: String) -> Array[Dictionary]:
	match label:
		"sloth_1.tscn":
			return [
				{"kind": "link_drop", "start": Vector3(-12.2, 1.30, -0.8), "goal": Vector3(-4.0, 0.05, -0.8), "melee": true},
				{"kind": "link_jump", "start": Vector3(4.5, 0.05, 0.0), "goal": Vector3(12.2, 1.30, 0.0), "melee": true},
				{"kind": "pillar_wrap", "start": Vector3(-8.5, 0.05, 11.0), "goal": Vector3(7.5, 0.05, -9.0), "melee": false},
			]
		"sloth_2.tscn":
			return [
				{"kind": "link_drop", "start": Vector3(-22.0, 2.30, 22.0), "goal": Vector3(-13.5, 0.05, 22.0), "melee": true},
				{"kind": "dual_cross", "start": Vector3(-5.0, 0.05, 24.0), "goal": Vector3(5.0, 0.05, 10.0), "melee": true},
			]
		"fear_1.tscn":
			return [
				{"kind": "ramp", "start": Vector3(0.0, 0.05, -10.5), "goal": Vector3(0.0, 2.95, -25.8), "melee": false},
				{"kind": "bridge", "start": Vector3(-7.0, 0.05, 8.0), "goal": Vector3(-7.0, 0.05, -8.0), "melee": true},
			]
		"fear_2.tscn":
			return [
				{"kind": "link_drop", "start": Vector3(-8.9, 1.55, 0.0), "goal": Vector3(-5.8, 0.05, 6.8), "melee": true},
				{"kind": "ramp", "start": Vector3(9.8, 0.05, 8.0), "goal": Vector3(9.8, 0.05, -8.0), "melee": false},
			]
		"wrath_1.tscn":
			return [
				{"kind": "link_drop", "start": Vector3(-12.5, 1.40, 7.0), "goal": Vector3(-5.5, 0.05, 7.0), "melee": true},
				{"kind": "link_jump", "start": Vector3(6.5, 0.05, 13.0), "goal": Vector3(13.2, 0.70, 13.0), "melee": true},
			]
		"wrath_2.tscn":
			return [
				{"kind": "link_drop", "start": Vector3(-13.8, 2.15, -1.5), "goal": Vector3(-6.0, 0.05, -1.5), "melee": true},
				{"kind": "bridge", "start": Vector3(-3.0, 0.05, -3.5), "goal": Vector3(-3.0, 0.05, -15.5), "melee": true},
				{"kind": "dual_cross", "start": Vector3(-14.0, 2.15, 0.0), "goal": Vector3(-14.0, 2.15, -14.0), "melee": true},
			]
		"sorrow_1.tscn":
			return [
				{"kind": "link_jump", "start": Vector3(-2.5, 0.05, 6.0), "goal": Vector3(-7.0, 0.65, 6.0), "melee": true},
				{"kind": "pillar_wrap", "start": Vector3(-10.0, 0.05, 12.0), "goal": Vector3(10.0, 0.05, -10.0), "melee": false},
			]
		"sorrow_2.tscn":
			return [
				{"kind": "link_drop", "start": Vector3(-21.5, 1.65, 15.0), "goal": Vector3(-14.0, 0.05, 15.0), "melee": true},
				{"kind": "doorway", "start": Vector3(0.0, 0.05, 24.0), "goal": Vector3(0.0, 0.05, 12.0), "melee": false},
			]
		_:
			return []


func _run_map_route_batch(stage: RealmStage, nav_map: RID, routes: Array[Dictionary], serial_base: int) -> Array[Dictionary]:
	# Run isolated single-actor routes concurrently in one physics batch (setting collision_layer=NONE
	# so unrelated probe routes do not collide with each other), and run dual_cross routes with real
	# ENEMIES collision enabled in a short dedicated batch.
	var results: Array[Dictionary] = []
	var solo_routes: Array[Dictionary] = []
	var dual_routes: Array[Dictionary] = []
	for r in routes:
		if str(r.get("kind", "")) == "dual_cross":
			dual_routes.append(r)
		else:
			solo_routes.append(r)

	if not solo_routes.is_empty():
		var batch := await _execute_batch(stage, nav_map, solo_routes, false, serial_base)
		results.append_array(batch)
	for di in dual_routes.size():
		var d_batch := await _execute_batch(stage, nav_map, [dual_routes[di]], true, serial_base + 50 + di * 2)
		results.append_array(d_batch)
	return results


func _execute_batch(
	stage: RealmStage,
	nav_map: RID,
	routes: Array[Dictionary],
	is_dual: bool,
	serial_base: int
) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var partners: Array[WrathRealmEnemy] = []
	var partner_goals: Array[Vector3] = []
	var max_ticks := 240

	for i in routes.size():
		var r: Dictionary = routes[i]
		var start: Vector3 = r["start"]
		var goal: Vector3 = r["goal"]
		var use_melee: bool = bool(r.get("melee", true))
		var runner := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
		runner.variant = WrathRealmEnemy.Variant.AGGRESSOR if use_melee else WrathRealmEnemy.Variant.READER
		runner.position = start
		stage.add_child(runner)
		runner.bind_navigation_map(nav_map)
		runner.set_steering_serial(serial_base + i)
		runner.setup(stage.player, [])
		runner.set_physics_process(false)
		if not is_dual:
			runner.collision_layer = CollisionLayers.NONE
		var opt_path := GroundLocomotion3D.query_nav_path(nav_map, start, goal, true, runner._active_navigation_layers())
		var opt_len := FiringPositionBoard.path_length(opt_path)
		if opt_len < 1.0:
			opt_len = start.distance_to(goal)
		var speed := maxf(runner.run_speed, 4.4)
		var need_ticks := clampi(int(ceilf((opt_len / speed) * 2.2 + 2.8) * 60.0), 180, 480)
		max_ticks = maxi(max_ticks, need_ticks)
		entries.append({
			"kind": str(r.get("kind", "")),
			"runner": runner,
			"start": start,
			"goal": goal,
			"speed": speed,
			"opt_len": opt_len,
			"prev_pos": runner.global_position,
			"traveled": 0.0,
			"reached": false,
			"fell": false,
		})
		if is_dual:
			var partner := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
			partner.variant = WrathRealmEnemy.Variant.AGGRESSOR
			partner.position = goal
			stage.add_child(partner)
			partner.bind_navigation_map(nav_map)
			partner.set_steering_serial(serial_base + i + 1)
			partner.setup(stage.player, [])
			partner.set_physics_process(false)
			partners.append(partner)
			partner_goals.append(start)

	await _frames(1)

	for _tick in max_ticks:
		var any_active := false
		for e: Dictionary in entries:
			if bool(e["reached"]) or bool(e["fell"]):
				continue
			any_active = true
			var runner: WrathRealmEnemy = e["runner"]
			if not runner.is_on_floor() and not runner.is_traversing_nav_link():
				runner.velocity.y -= runner.gravity * (1.0 / 60.0)
			runner._move_to(e["goal"] as Vector3, float(e["speed"]))
			runner._boon_move_and_slide()
		for pi in partners.size():
			var partner := partners[pi]
			if not partner.is_on_floor() and not partner.is_traversing_nav_link():
				partner.velocity.y -= partner.gravity * (1.0 / 60.0)
			partner._move_to(partner_goals[pi], 4.4)
			partner._boon_move_and_slide()
		if not any_active:
			break
		await _frames(1)
		for e: Dictionary in entries:
			if bool(e["reached"]) or bool(e["fell"]):
				continue
			var runner: WrathRealmEnemy = e["runner"]
			var cur := runner.global_position
			if cur.y < -2.6:
				e["fell"] = true
				continue
			e["traveled"] = float(e["traveled"]) + cur.distance_to(e["prev_pos"] as Vector3)
			e["prev_pos"] = cur
			var goal: Vector3 = e["goal"]
			if Vector2(cur.x - goal.x, cur.z - goal.z).length() <= 1.35 and absf(cur.y - goal.y) <= 1.2:
				e["reached"] = true

	var out: Array[Dictionary] = []
	for e: Dictionary in entries:
		var runner: WrathRealmEnemy = e["runner"]
		var m := runner.get_nav_unstuck_metrics()
		var expected_travel := maxf(float(e["opt_len"]) - 1.35, 1.0)
		var eff := float(e["traveled"]) / expected_travel
		out.append({
			"kind": str(e["kind"]),
			"reached": bool(e["reached"]) and not bool(e["fell"]),
			"eff": eff,
			"l3_l4": int(m["l3"]) > 0 or int(m["l4"]) > 0,
			"links": int(m["link_traversals"]),
			"opt_len": float(e["opt_len"]),
			"traveled": float(e["traveled"]),
			"end": runner.global_position,
			"goal": e["goal"],
		})
		runner.queue_free()
	for partner in partners:
		partner.queue_free()
	await _frames(1)
	return out


func _run_50_route_stress_and_wrath_crossing() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261216
	var total_routes := 0
	var stuck_count := 0
	var l3_l4_count := 0
	var total_links := 0
	var eff_sum := 0.0
	var failed_routes: Array[String] = []
	var l3_routes: Array[String] = []

	var quotas := [6, 6, 6, 6, 6, 7, 6, 7]
	for mi in REGULAR_MAPS.size():
		var path: String = REGULAR_MAPS[mi]
		var label := path.get_file()
		var quota: int = quotas[mi]
		var stage := load(path).instantiate() as RealmStage
		add_child(stage)
		await _frames(4)
		_freeze_stage_actors(stage)
		var std_map := stage.get_standard_navigation_map()

		var routes := _curated_routes_for_map(label)
		var centroids := _collect_walkable_centroids(stage)
		var attempts := 0
		while routes.size() < quota and centroids.size() >= 2 and attempts < 240:
			attempts += 1
			var a := centroids[rng.randi_range(0, centroids.size() - 1)]
			var b := centroids[rng.randi_range(0, centroids.size() - 1)]
			var straight := a.distance_to(b)
			if straight < 7.0 or straight > 24.0:
				continue
			var use_melee := (routes.size() % 2 == 0)
			var mask := GroundLocomotion3D.NAV_MASK_MELEE if use_melee else GroundLocomotion3D.NAV_MASK_RANGED
			var p := GroundLocomotion3D.query_nav_path(std_map, a, b, true, mask)
			if p.size() < 2:
				continue
			var last_p := p[p.size() - 1]
			if Vector2(last_p.x - b.x, last_p.z - b.z).length() > 1.0 or absf(last_p.y - b.y) > 1.0:
				continue
			var plen := FiringPositionBoard.path_length(p)
			if plen < 7.0 or plen > 30.0:
				continue
			routes.append({"kind": "seeded", "start": a + Vector3.UP * 0.05, "goal": b + Vector3.UP * 0.05, "melee": use_melee})

		var batch_res := await _run_map_route_batch(stage, std_map, routes.slice(0, quota), mi * 20 + 1)
		for ri in batch_res.size():
			var res: Dictionary = batch_res[ri]
			total_routes += 1
			if not bool(res["reached"]):
				stuck_count += 1
				failed_routes.append("%s#%d(%s end=%s goal=%s)" % [label, ri, str(res["kind"]), str(res["end"]), str(res["goal"])])
			if bool(res["l3_l4"]):
				l3_l4_count += 1
				l3_routes.append("%s#%d(%s)" % [label, ri, str(res["kind"])])
			total_links += int(res["links"])
			eff_sum += float(res["eff"])

		# Reuse already-baked wrath_2.tscn for the 4-variant cross-trench bridge assertion!
		if label == "wrath_2.tscn":
			await _run_wrath_4_variant_trench_crossing_on_stage(stage)

		stage.queue_free()
		await _frames(3)

	var stuck_rate := float(stuck_count) / maxf(float(total_routes), 1.0)
	var l3_l4_rate := float(l3_l4_count) / maxf(float(total_routes), 1.0)
	var mean_eff := eff_sum / maxf(float(total_routes), 1.0)
	print("50-ROUTE STRESS METRICS: routes=%d stuck=%d (%.2f%%) l3_l4=%d (%.2f%%) mean_eff=%.3f links=%d" % [
		total_routes, stuck_count, stuck_rate * 100.0, l3_l4_count, l3_l4_rate * 100.0, mean_eff, total_links
	])
	_check("50-route stress executed exactly 50 routes across 8 maps",
		total_routes == 50, "routes=%d" % total_routes)
	_check("50-route stress stuck rate == 0.0%",
		stuck_count == 0, "stuck=%d failed=[%s]" % [stuck_count, ", ".join(failed_routes)])
	_check("50-route stress L3/L4 fallback rate < 1.0%",
		l3_l4_rate < 0.01, "l3_l4=%d (%.2f%%) [%s]" % [l3_l4_count, l3_l4_rate * 100.0, ", ".join(l3_routes)])
	_check("50-route stress mean path efficiency <= 1.25",
		mean_eff <= 1.25, "mean_eff=%.3f" % mean_eff)
	_check("50-route stress exercised real-map NavigationLink3D traversals (>= 4)",
		total_links >= 4, "links=%d" % total_links)


func _run_wrath_4_variant_trench_crossing_on_stage(stage: RealmStage) -> void:
	# Place player on north bank (z < -12) behind FurnaceDivider so even ranged READER must cross via bridge.
	stage.player.global_position = Vector3(-1.9, 0.05, -24.5)
	var std_map := stage.get_standard_navigation_map()

	var test_specs := [
		{"name": "PIERCER", "variant": WrathRealmEnemy.Variant.PIERCER, "start": Vector3(-23.0, 0.05, -4.2)},
		{"name": "ACCUMULATOR", "variant": WrathRealmEnemy.Variant.ACCUMULATOR, "start": Vector3(-3.0, 0.05, -4.2)},
		{"name": "AGGRESSOR", "variant": WrathRealmEnemy.Variant.AGGRESSOR, "start": Vector3(20.0, 0.05, -4.2)},
		{"name": "READER", "variant": WrathRealmEnemy.Variant.READER, "start": Vector3(-5.5, 0.05, -4.2)},
	]
	var runners: Array[Dictionary] = []
	for i in test_specs.size():
		var spec: Dictionary = test_specs[i]
		var actor := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
		actor.variant = int(spec["variant"])
		actor.position = spec["start"] as Vector3
		stage.add_child(actor)
		actor.bind_navigation_map(std_map)
		actor.set_steering_serial(i + 1)
		actor.set_tactical_context(stage.get_tactical_query_queue(), stage.get_attack_token_pool(), [])
		actor.setup(stage.player, [])
		runners.append({
			"name": spec["name"],
			"actor": actor,
			"crossed": false,
			"fell": false,
			"rim_stall_s": 0.0,
			"prev_pos": actor.global_position,
			"cross_s": -1.0,
		})
	await _frames(2)

	var dt := 1.0 / 60.0
	for tick in 720:
		await _frames(1)
		var all_crossed := true
		for entry: Dictionary in runners:
			var actor: WrathRealmEnemy = entry["actor"]
			if not is_instance_valid(actor) or actor.health.is_dead() or actor.global_position.y < -0.25:
				entry["fell"] = true
				continue
			var pos := actor.global_position
			var prev: Vector3 = entry["prev_pos"]
			var step_xz := Vector2(pos.x - prev.x, pos.z - prev.z).length()
			entry["prev_pos"] = pos
			if pos.z <= -11.0:
				if not bool(entry["crossed"]):
					entry["crossed"] = true
					entry["cross_s"] = float(tick + 1) * dt
			else:
				all_crossed = false
				if pos.z >= -6.5 and pos.z <= -3.5 and step_xz < 0.015:
					entry["rim_stall_s"] = float(entry["rim_stall_s"]) + dt
		if all_crossed:
			break

	for entry: Dictionary in runners:
		var crossed: bool = entry["crossed"]
		var fell: bool = entry["fell"]
		var stall_s: float = entry["rim_stall_s"]
		var cross_s: float = entry["cross_s"]
		var actor: WrathRealmEnemy = entry["actor"]
		_check("Wrath %s crosses z=-11 via bridge with lava-rim stall < 0.50s" % str(entry["name"]),
			crossed and not fell and stall_s < 0.50,
			"crossed=%s fell=%s cross_s=%.2fs rim_stall=%.2fs end=%s" % [
				crossed, fell, cross_s, stall_s, actor.global_position
			])
		actor.queue_free()
	await _frames(2)


func _run_ranged_2s_los_benchmark() -> void:
	var root := Node3D.new()
	root.name = "RangedLosBench"
	add_child(root)

	var floor_body := StaticBody3D.new()
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	floor_body.collision_layer = CollisionLayers.WORLD
	floor_body.collision_mask = CollisionLayers.NONE
	floor_body.set_meta("walkable_surface", true)
	floor_body.add_to_group("navigation_geometry")
	var fcol := CollisionShape3D.new()
	var fshape := BoxShape3D.new()
	fshape.size = Vector3(36.0, 1.0, 36.0)
	fcol.shape = fshape
	floor_body.add_child(fcol)
	root.add_child(floor_body)

	var pillar := StaticBody3D.new()
	pillar.position = Vector3(0.0, 2.0, 0.0)
	pillar.collision_layer = CollisionLayers.WORLD
	pillar.collision_mask = CollisionLayers.NONE
	pillar.set_meta("walkable_surface", false)
	pillar.add_to_group("navigation_geometry")
	var pcol := CollisionShape3D.new()
	var pshape := BoxShape3D.new()
	pshape.size = Vector3(2.8, 4.0, 2.8)
	pcol.shape = pshape
	pillar.add_child(pcol)
	root.add_child(pillar)
	await _frames(2)

	var nav_map := NavigationServer3D.map_create()
	NavigationServer3D.map_set_up(nav_map, Vector3.UP)
	NavigationServer3D.map_set_cell_size(nav_map, GroundLocomotion3D.STANDARD_CELL_SIZE)
	NavigationServer3D.map_set_cell_height(nav_map, GroundLocomotion3D.STANDARD_CELL_HEIGHT)
	NavigationServer3D.map_set_active(nav_map, true)
	var reg := NavigationRegion3D.new()
	var nav := NavigationMesh.new()
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nav.geometry_source_group_name = "navigation_geometry"
	nav.geometry_collision_mask = CollisionLayers.WORLD
	GroundLocomotion3D.apply_standard_nav_mesh_params(nav)
	reg.navigation_mesh = nav
	reg.set_navigation_map(nav_map)
	root.add_child(reg)
	reg.set_navigation_map(nav_map)
	reg.force_update_transform()
	reg.bake_navigation_mesh(false)
	NavigationServer3D.map_force_update(nav_map)

	var player := preload("res://actors/player/player.tscn").instantiate() as Player
	player.position = Vector3(0.0, 0.05, 6.5)
	root.add_child(player)
	player.set_physics_process(false)
	player.set_process(false)
	player.set_process_unhandled_input(false)
	player.health.max_health = 50000.0
	player.health.health = 50000.0

	var specs := [
		{"name": "Sloth_LAGGARD", "scene": "res://actors/enemy/sloth/sloth_realm_enemy.tscn", "variant": 0},
		{"name": "Wrath_READER", "scene": "res://actors/enemy/wrath/wrath_realm_enemy.tscn", "variant": WrathRealmEnemy.Variant.READER},
		{"name": "Fear_TREMBLER", "scene": "res://actors/enemy/fear/fear_realm_enemy.tscn", "variant": FearRealmEnemy.Variant.TREMBLER},
		{"name": "Sorrow_CORRODER", "scene": "res://actors/enemy/sorrow/sorrow_realm_enemy.tscn", "variant": 0},
	]
	var acquired := 0
	var space := root.get_world_3d().direct_space_state
	for spec: Dictionary in specs:
		var enemy := load(spec["scene"]).instantiate() as Enemy
		enemy.set("variant", int(spec["variant"]))
		enemy.position = Vector3(0.0, 0.05, -6.5)
		root.add_child(enemy)
		enemy.bind_navigation_map(nav_map)
		enemy.setup(player, [])
		var got_los := false
		for _t in 120:
			await _frames(1)
			var to_p := Vector3(player.global_position.x - enemy.global_position.x, 0.0, player.global_position.z - enemy.global_position.z)
			var fwd := to_p.normalized() if to_p.length_squared() > 0.01 else Vector3.FORWARD
			var muzzle := enemy.global_position + Vector3.UP * enemy.eye_height + fwd * TacticalQuery3D.DEFAULT_MUZZLE_FORWARD
			var torso := player.global_position + Vector3.UP * Enemy.AIM_HEIGHT
			var ray := PhysicsRayQueryParameters3D.create(muzzle, torso, CollisionLayers.WORLD)
			if space.intersect_ray(ray).is_empty():
				got_los = true
				break
		if got_los:
			acquired += 1
		enemy.queue_free()
		await _frames(2)

	var los_rate := float(acquired) / float(specs.size())
	_check("Ranged 2.0s real-muzzle LOS acquisition rate >= 75% across all 4 realms",
		los_rate >= 0.75, "acquired=%d/%d (%.0f%%)" % [acquired, specs.size(), los_rate * 100.0])

	player.queue_free()
	reg.set_navigation_map(RID())
	NavigationServer3D.free_rid(nav_map)
	root.queue_free()
	await _frames(3)
