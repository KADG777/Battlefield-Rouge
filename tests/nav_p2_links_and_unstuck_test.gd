extends Node
## P2 verification suite:
## 1) Stereo NavigationLink3D dual-navmap binding, cleanup, and standalone fallback.
## 2) Melee (DROP_DOWN + JUMP_UP) vs Ranged (DROP_DOWN only) deterministic parabolic traversal
##    plus mid-arc knockback/stun interruption safety.
## 3) L1-L4 zero-pop unstuck state machine: airborne/edge-snag non-blindspot, false-positive guards,
##    L1 -> L2 (3.0s blacklist + TacticalQuery3D) -> L3 diegetic hop -> L4 strict camera frustum &
##    WORLD occlusion gate (never pop-teleports when unobstructed in player's camera view).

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
	await _test_dual_navmap_link_binding_and_standalone_fallback()
	await _test_melee_vs_ranged_parabolic_links_and_interrupts()
	await _test_real_map_link_traversal()
	await _test_unstuck_airborne_and_false_positive_guards()
	await _test_unstuck_l1_l2_l3_and_l4_visibility_gate()
	await _test_l3_lava_low_wall_safety_and_link_action_guards()
	get_tree().paused = false
	await _frames(3)
	OS.delay_msec(120)
	print("NAV P2 LINKS & UNSTUCK TEST: %d checks, %d failed" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _freeze_player(player: Player) -> void:
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	if is_instance_valid(player.dash):
		player.dash.set_physics_process(false)
	player.stats.set_modifier(&"test_no_shield", {Stats.MAX_SHIELD: {"mul": 0.0}})
	player.health.max_health = 50000.0
	player.health.health = 50000.0


func _make_box_body(parent: Node, box_name: String, pos: Vector3, size: Vector3, walkable := true, layer := CollisionLayers.WORLD) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = pos
	body.collision_layer = layer
	body.collision_mask = CollisionLayers.NONE
	body.set_meta("walkable_surface", walkable)
	body.add_to_group("navigation_geometry")
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)
	return body


func _bake_arena_nav(root: Node3D) -> Dictionary:
	var nav_map := NavigationServer3D.map_create()
	NavigationServer3D.map_set_up(nav_map, Vector3.UP)
	NavigationServer3D.map_set_cell_size(nav_map, GroundLocomotion3D.STANDARD_CELL_SIZE)
	NavigationServer3D.map_set_cell_height(nav_map, GroundLocomotion3D.STANDARD_CELL_HEIGHT)
	NavigationServer3D.map_set_active(nav_map, true)

	var region := NavigationRegion3D.new()
	region.name = "TestNavRegion"
	var nav := NavigationMesh.new()
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nav.geometry_source_group_name = "navigation_geometry"
	nav.geometry_collision_mask = CollisionLayers.WORLD | CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	GroundLocomotion3D.apply_standard_nav_mesh_params(nav)
	region.navigation_mesh = nav
	region.set_navigation_map(nav_map)
	root.add_child(region)
	region.set_navigation_map(nav_map)
	region.force_update_transform()
	region.bake_navigation_mesh(false)
	for node in root.find_children("*", "NavigationLink3D", true, false):
		var link := node as NavigationLink3D
		link.force_update_transform()
		link.set_navigation_map(nav_map)
	NavigationServer3D.map_force_update(nav_map)
	return {"map": nav_map, "region": region}


func _cleanup_arena_nav(root: Node3D, nav_info: Dictionary) -> void:
	for node in root.find_children("*", "NavigationLink3D", true, false):
		(node as NavigationLink3D).set_navigation_map(RID())
	var reg := nav_info.get("region") as NavigationRegion3D
	if is_instance_valid(reg):
		reg.set_navigation_map(RID())
	var nav_map: RID = nav_info.get("map", RID())
	if nav_map.is_valid():
		NavigationServer3D.free_rid(nav_map)


func _test_dual_navmap_link_binding_and_standalone_fallback() -> void:
	var stage := load("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	add_child(stage)
	await _frames(4)
	var std_map := stage.get_standard_navigation_map()
	var links := stage.get_navigation_links()
	var all_bound := not links.is_empty()
	var drop_count := 0
	var jump_count := 0
	for link in links:
		if not is_instance_valid(link) or link.get_navigation_map() != std_map:
			all_bound = false
		if (link.navigation_layers & GroundLocomotion3D.NAV_LAYER_DROP_DOWN) != 0:
			drop_count += 1
		if (link.navigation_layers & GroundLocomotion3D.NAV_LAYER_JUMP_UP) != 0:
			jump_count += 1
	_check("RealmStage binds all geometry NavigationLink3D nodes to standard_map",
		all_bound and drop_count >= 2 and jump_count >= 2,
		"links=%d drop=%d jump=%d" % [links.size(), drop_count, jump_count])
	stage.queue_free()
	await _frames(4)

	# Standalone realm without RealmStage must still instantiate links cleanly on default world map.
	var standalone := SlothRealm.new()
	add_child(standalone)
	await _frames(2)
	var default_map := standalone.get_world_3d().navigation_map
	var standalone_links := standalone.find_children("*", "NavigationLink3D", true, false)
	var standalone_ok := standalone_links.size() >= 4
	for node in standalone_links:
		var l := node as NavigationLink3D
		if l.get_navigation_map() != default_map:
			standalone_ok = false
	_check("Standalone SlothRealm NavigationLink3D falls back to default World3D map",
		standalone_ok, "count=%d" % standalone_links.size())
	standalone.queue_free()
	await _frames(3)


func _test_melee_vs_ranged_parabolic_links_and_interrupts() -> void:
	var root := Node3D.new()
	root.name = "LinkArena"
	add_child(root)

	# Lower floor y=0 (x in [-24, 12], z in [-12, 12]) + elevated ledge y=1.6 (x in [2, 10], z in [-4, 4]).
	_make_box_body(root, "LowFloor", Vector3(-6.0, -0.5, 0.0), Vector3(36.0, 1.0, 24.0), true)
	_make_box_body(root, "HighLedge", Vector3(6.0, 0.8, 0.0), Vector3(8.0, 1.6, 8.0), true)
	GroundLocomotion3D.add_elevation_link_pair(
		root,
		"TestLedge",
		Vector3(3.4, 1.6, 0.0),
		Vector3(0.6, 0.0, 0.0),
		true
	)
	await _frames(2)
	var nav_info := _bake_arena_nav(root)
	var nav_map: RID = nav_info["map"]

	var player := preload("res://actors/player/player.tscn").instantiate() as Player
	player.position = Vector3(6.5, 1.65, 0.0)
	root.add_child(player)
	_freeze_player(player)

	# 1) Melee WrathRealmEnemy (AGGRESSOR) must enable DROP_DOWN + JUMP_UP and jump UP onto ledge.
	var melee := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	melee.variant = WrathRealmEnemy.Variant.AGGRESSOR
	melee.position = Vector3(-4.0, 0.05, 0.0)
	root.add_child(melee)
	melee.bind_navigation_map(nav_map)
	melee.setup(player, [])
	await _frames(2)
	_check("Melee Wrath AGGRESSOR uses NAV_MASK_MELEE (GROUND|DROP_DOWN|JUMP_UP)",
		melee._agent.navigation_layers == GroundLocomotion3D.NAV_MASK_MELEE,
		"mask=%d" % melee._agent.navigation_layers)

	for _tick in 200:
		await _frames(1)
		if melee.global_position.y >= 1.35 and melee.get_nav_unstuck_metrics()["link_traversals"] >= 1:
			break
	var melee_up_metrics := melee.get_nav_unstuck_metrics()
	_check("Melee enemy traverses JUMP_UP NavigationLink3D parabolically onto elevated ledge",
		melee.global_position.y >= 1.35 and int(melee_up_metrics["link_traversals"]) >= 1,
		"pos=%s links=%d" % [melee.global_position, int(melee_up_metrics["link_traversals"])])

	# Move player back to lower floor: melee must traverse DROP_DOWN link back down cleanly.
	player.global_position = Vector3(-5.0, 0.05, 0.0)
	for _tick in 220:
		await _frames(1)
		if melee.global_position.y <= 0.25 and melee.get_nav_unstuck_metrics()["link_traversals"] >= 2:
			break
	var melee_down_metrics := melee.get_nav_unstuck_metrics()
	_check("Melee enemy traverses DROP_DOWN NavigationLink3D cleanly back to lower floor",
		melee.global_position.y <= 0.25 and melee.global_position.y >= -0.20 and int(melee_down_metrics["link_traversals"]) >= 2,
		"pos=%s links=%d" % [melee.global_position, int(melee_down_metrics["link_traversals"])])

	# 2) Interruptibility test: knockback & stun during parabolic link traversal cancel cleanly without floor embed.
	melee.global_position = Vector3(-2.0, 0.05, 0.0)
	player.global_position = Vector3(6.5, 1.65, 0.0)
	var interrupted := false
	for _tick in 180:
		await _frames(1)
		if melee.is_traversing_nav_link():
			melee.apply_fragment_impact(Vector3(-1.0, 0.0, 0.0), 8.0, 0.25)
			interrupted = not melee.is_traversing_nav_link()
			break
	await _frames(45)
	_check("Mid-arc knockback cleanly interrupts parabolic link traversal without sinking",
		interrupted and melee.global_position.y >= -0.15 and melee.is_on_floor(),
		"interrupted=%s pos=%s on_floor=%s" % [interrupted, melee.global_position, melee.is_on_floor()])
	melee.queue_free()
	await _frames(2)

	# 3) Ranged WrathRealmEnemy (READER): DROP_DOWN enabled, JUMP_UP disabled.
	var ranged := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	ranged.variant = WrathRealmEnemy.Variant.READER
	ranged.position = Vector3(-4.0, 0.05, 0.0)
	root.add_child(ranged)
	ranged.bind_navigation_map(nav_map)
	ranged.setup(player, [])
	await _frames(2)
	_check("Ranged Wrath READER enables DROP_DOWN and disables JUMP_UP",
		ranged._agent.navigation_layers == GroundLocomotion3D.NAV_MASK_RANGED
		and (ranged._agent.navigation_layers & GroundLocomotion3D.NAV_LAYER_JUMP_UP) == 0,
		"mask=%d" % ranged._agent.navigation_layers)
	var ranged_up_path := GroundLocomotion3D.query_nav_path(
		nav_map, Vector3(-4.0, 0.0, 0.0), Vector3(6.5, 1.6, 0.0), true, ranged._agent.navigation_layers
	)
	var ranged_reaches_high := not ranged_up_path.is_empty() and ranged_up_path[ranged_up_path.size() - 1].y >= 1.2
	_check("Ranged path query never climbs JUMP_UP-only ledge without ramp",
		not ranged_reaches_high,
		"end=%s" % [ranged_up_path[ranged_up_path.size() - 1] if not ranged_up_path.is_empty() else Vector3.INF])

	# Place ranged enemy ON the ledge and player beyond READER_KITE_MAX (18m) below -> ranged uses DROP_DOWN.
	ranged.global_position = Vector3(5.8, 1.65, 0.0)
	player.global_position = Vector3(-19.5, 0.05, 0.0)
	for _tick in 220:
		await _frames(1)
		if ranged.global_position.y <= 0.25 and ranged.get_nav_unstuck_metrics()["link_traversals"] >= 1:
			break
	_check("Ranged enemy can use DROP_DOWN link when pursuing from elevated ledge",
		ranged.global_position.y <= 0.25 and ranged.get_nav_unstuck_metrics()["link_traversals"] >= 1,
		"pos=%s links=%d" % [ranged.global_position, int(ranged.get_nav_unstuck_metrics()["link_traversals"])])
	ranged.queue_free()
	player.queue_free()
	_cleanup_arena_nav(root, nav_info)
	root.queue_free()
	await _frames(3)


func _test_real_map_link_traversal() -> void:
	var stage := load("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	add_child(stage)
	await _frames(4)
	_freeze_player(stage.player)
	for existing in stage.enemies:
		if is_instance_valid(existing):
			existing.set_physics_process(false)
			existing.visible = false
			existing.global_position = Vector3(0.0, 20.0, 0.0)
	stage.player.global_position = Vector3(-4.0, 0.05, -0.8)

	var pursuer := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	pursuer.variant = WrathRealmEnemy.Variant.AGGRESSOR
	pursuer.position = Vector3(-11.8, SlothRealm.TERRACE_HEIGHT + 0.08, -0.8)
	stage.add_child(pursuer)
	pursuer.bind_navigation_map(stage.get_standard_navigation_map())
	pursuer.setup(stage.player, [])
	await _frames(2)

	for _tick in 200:
		await _frames(1)
		if pursuer.global_position.y <= 0.25 and pursuer.get_nav_unstuck_metrics()["link_traversals"] >= 1:
			break
	var m := pursuer.get_nav_unstuck_metrics()
	_check("Real sloth_1 WestTerrace DROP_DOWN link traversed cleanly by melee pursuer",
		pursuer.global_position.y <= 0.25 and int(m["link_traversals"]) >= 1,
		"pos=%s links=%d" % [pursuer.global_position, int(m["link_traversals"])])
	stage.queue_free()
	await _frames(3)


func _test_unstuck_airborne_and_false_positive_guards() -> void:
	var root := Node3D.new()
	root.name = "UnstuckGuardsArena"
	add_child(root)
	_make_box_body(root, "Floor", Vector3(0.0, -0.5, 0.0), Vector3(24.0, 1.0, 24.0), true)
	# Narrow wedge pit / raised lip that leaves enemy pinned off-floor against a wall.
	_make_box_body(root, "SnagWallN", Vector3(0.0, 1.5, -1.0), Vector3(3.0, 3.0, 0.4), false)
	_make_box_body(root, "SnagWallS", Vector3(0.0, 1.5, 1.0), Vector3(3.0, 3.0, 0.4), false)
	_make_box_body(root, "SnagWallW", Vector3(-1.3, 1.5, 0.0), Vector3(0.4, 3.0, 2.0), false)
	_make_box_body(root, "SnagWallE", Vector3(1.3, 1.5, 0.0), Vector3(0.4, 3.0, 2.0), false)
	# Steep 60-deg wedge inside the box so the capsule is constantly not is_on_floor().
	var wedge := _make_box_body(root, "SteepWedge", Vector3(0.0, 0.35, 0.0), Vector3(2.2, 0.4, 2.2), false)
	wedge.rotation.x = deg_to_rad(62.0)
	await _frames(2)
	var nav_info := _bake_arena_nav(root)
	var nav_map: RID = nav_info["map"]

	var player := preload("res://actors/player/player.tscn").instantiate() as Player
	player.position = Vector3(0.0, 0.05, -8.0)
	root.add_child(player)
	_freeze_player(player)

	var enemy := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	enemy.variant = WrathRealmEnemy.Variant.AGGRESSOR
	enemy.position = Vector3(0.0, 0.65, 0.0)
	root.add_child(enemy)
	enemy.bind_navigation_map(nav_map)
	enemy.setup(player, [])
	await _frames(2)

	# 1) False-positive guard: stunned enemy must NOT accumulate stuck stages.
	enemy.boon_stunned = true
	await _frames(45)
	var stun_m := enemy.get_nav_unstuck_metrics()
	_check("Stunned enemy does not falsely trigger L1-L4 unstuck",
		int(stun_m["l1"]) == 0 and int(stun_m["l2"]) == 0 and int(stun_m["l3"]) == 0 and int(stun_m["l4"]) == 0,
		"metrics=%s" % [stun_m])
	enemy.boon_stunned = false

	# 2) False-positive guard: time-stopped enemy must NOT accumulate stuck stages.
	enemy.boon_time_scale = 0.0
	await _frames(45)
	var ts_m := enemy.get_nav_unstuck_metrics()
	_check("Time-stopped enemy does not falsely trigger L1-L4 unstuck",
		int(ts_m["l1"]) == 0 and int(ts_m["l2"]) == 0,
		"metrics=%s" % [ts_m])
	enemy.boon_time_scale = 1.0

	# 3) Airborne / steep-wedge snag (not is_on_floor()) MUST still trigger L1 -> L2.
	var saw_off_floor := false
	for _tick in 80:
		await _frames(1)
		if not enemy.is_on_floor():
			saw_off_floor = true
	var snag_m := enemy.get_nav_unstuck_metrics()
	_check("Airborne/steep-wedge snag (not is_on_floor) escalates L1/L2 without blind spot",
		saw_off_floor and int(snag_m["l1"]) >= 1 and int(snag_m["l2"]) >= 1,
		"off_floor=%s metrics=%s" % [saw_off_floor, snag_m])

	enemy.queue_free()
	player.queue_free()
	_cleanup_arena_nav(root, nav_info)
	root.queue_free()
	await _frames(3)


func _test_unstuck_l1_l2_l3_and_l4_visibility_gate() -> void:
	var root := Node3D.new()
	root.name = "UnstuckL4Arena"
	add_child(root)
	_make_box_body(root, "Floor", Vector3(0.0, -0.5, 0.0), Vector3(32.0, 1.0, 32.0), true)
	# Sealed 3.2m-tall box around origin so enemy deadlocks through L1 -> L2 -> L3 -> L4.
	_make_box_body(root, "TrapN", Vector3(0.0, 1.6, -1.2), Vector3(2.8, 3.2, 0.35), false)
	_make_box_body(root, "TrapS", Vector3(0.0, 1.6, 1.2), Vector3(2.8, 3.2, 0.35), false)
	_make_box_body(root, "TrapW", Vector3(-1.2, 1.6, 0.0), Vector3(0.35, 3.2, 2.8), false)
	_make_box_body(root, "TrapE", Vector3(1.2, 1.6, 0.0), Vector3(0.35, 3.2, 2.8), false)
	# Roof cap so L3 cannot hop vertically out of the box during the L4 visibility test.
	_make_box_body(root, "TrapRoof", Vector3(0.0, 3.2, 0.0), Vector3(2.8, 0.3, 2.8), false)
	await _frames(2)
	var nav_info := _bake_arena_nav(root)
	var nav_map: RID = nav_info["map"]

	var player := preload("res://actors/player/player.tscn").instantiate() as Player
	player.position = Vector3(0.0, 0.05, 8.0)
	root.add_child(player)
	_freeze_player(player)
	# Open front wall gap ONLY for camera sightline? Actually make TrapS low (0.95m) so camera sees torso/head
	# while keeping a thin upper bar or tall solid walls on 3 sides + transparent-free sightline over 0.7m curb?
	# Even cleaner: place a dedicated Camera3D with direct line-of-sight over a 0.65m sill into the box!
	var trap_s := root.get_node("TrapS") as StaticBody3D
	trap_s.position = Vector3(0.0, 0.55, 1.2)
	((trap_s.get_child(0) as CollisionShape3D).shape as BoxShape3D).size = Vector3(2.8, 1.1, 0.35)
	# Upper beam at y=2.6 keeps L3 arc blocked while leaving y in [1.15, 2.4] completely visible to camera.
	_make_box_body(root, "TrapSUpper", Vector3(0.0, 2.75, 1.2), Vector3(2.8, 0.9, 0.35), false)
	await _frames(2)

	# Point player directly at the boxed enemy at (0, 1.35, 0) from (0, 0.05, 8.0).
	player.set_process(false)
	player.rotation.y = 0.0
	player.view_camera.current = true
	player.view_camera.global_position = Vector3(0.0, 1.6, 8.0)
	player.view_camera.look_at(Vector3(0.0, 1.35, 0.0), Vector3.UP)

	var enemy := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	enemy.variant = WrathRealmEnemy.Variant.AGGRESSOR
	enemy.position = Vector3(0.0, 0.05, 0.0)
	root.add_child(enemy)
	enemy.bind_navigation_map(nav_map)
	enemy.setup(player, [])
	await _frames(2)

	# Case 1: Unobstructed in player's camera frustum -> L1, L2 (blacklist), L3 fire, L4 MUST BE BLOCKED!
	for _tick in 230:
		await _frames(1)
	var vis_m := enemy.get_nav_unstuck_metrics()
	var stayed_in_box := absf(enemy.global_position.x) <= 1.15 and absf(enemy.global_position.z) <= 1.15
	_check("L1 -> L2 (blacklist) -> L3 escalate deterministically while deadlocked",
		int(vis_m["l1"]) >= 1 and int(vis_m["l2"]) >= 1 and int(vis_m["l3"]) >= 1 and enemy.get_nav_blacklist_count() >= 1,
		"metrics=%s blacklist=%d" % [vis_m, enemy.get_nav_blacklist_count()])
	_check("L4 strictly forbidden when enemy is unobstructed inside player camera frustum",
		int(vis_m["l4"]) == 0 and int(vis_m["l4_blocked_visible"]) >= 1 and stayed_in_box,
		"metrics=%s pos=%s" % [vis_m, enemy.global_position])

	# Case 2: Player camera turns 180 degrees away -> L4 MUST execute and safely reset onto outside NavMesh!
	player.rotation.y = PI
	player.view_camera.global_position = Vector3(0.0, 1.6, 8.0)
	player.view_camera.look_at(Vector3(0.0, 1.6, 20.0), Vector3.UP)
	for _tick in 220:
		await _frames(1)
		if int(enemy.get_nav_unstuck_metrics()["l4"]) >= 1:
			break
	var behind_m := enemy.get_nav_unstuck_metrics()
	var escaped_box := absf(enemy.global_position.x) > 1.3 or absf(enemy.global_position.z) > 1.3
	var nav_snap := NavigationServer3D.map_get_closest_point(nav_map, enemy.global_position)
	var on_valid_nav := Vector2(nav_snap.x - enemy.global_position.x, nav_snap.z - enemy.global_position.z).length() <= 0.75
	_check("L4 executes safely when enemy is outside player camera frustum",
		int(behind_m["l4"]) >= 1 and escaped_box and on_valid_nav,
		"metrics=%s pos=%s snap_err=%.2f" % [behind_m, enemy.global_position, Vector2(nav_snap.x - enemy.global_position.x, nav_snap.z - enemy.global_position.z).length()])

	# Case 3: Enemy back in box, player camera faces it directly, BUT a solid WORLD occluder wall blocks sight -> L4 ALLOWED!
	var occluder := _make_box_body(root, "OccluderWall", Vector3(0.0, 1.6, 4.5), Vector3(6.0, 3.6, 0.5), false)
	enemy.global_position = Vector3(0.0, 0.05, 0.0)
	enemy.velocity = Vector3.ZERO
	enemy.reset_nav_unstuck_metrics()
	enemy._reset_nav_stuck_tracker()
	player.rotation.y = 0.0
	player.view_camera.global_position = Vector3(0.0, 1.6, 8.0)
	player.view_camera.look_at(Vector3(0.0, 1.35, 0.0), Vector3.UP)
	await _frames(2)
	for _tick in 300:
		await _frames(1)
		if int(enemy.get_nav_unstuck_metrics()["l4"]) >= 1:
			break
	var occ_m := enemy.get_nav_unstuck_metrics()
	var occ_escaped := absf(enemy.global_position.x) > 1.3 or absf(enemy.global_position.z) > 1.3
	_check("L4 executes safely when enemy is in camera frustum but fully occluded by WORLD wall",
		int(occ_m["l4"]) >= 1 and occ_escaped,
		"metrics=%s pos=%s" % [occ_m, enemy.global_position])

	occluder.queue_free()
	enemy.queue_free()
	player.queue_free()
	_cleanup_arena_nav(root, nav_info)
	root.queue_free()
	await _frames(3)

	# Case 4 (Carbon R1 P1 #1): Narrow 1.1m pillar occludes enemy at origin, while floor ends right
	# behind the box (z = -1.35) so EVERY valid outside NavMesh candidate sits in unobstructed camera
	# view -> L4 MUST refuse to teleport enemy out into open camera sight!
	var narrow_root := Node3D.new()
	narrow_root.name = "NarrowPillarL4Arena"
	add_child(narrow_root)
	# Floor spans x in [-5.5, 5.5], z in [-1.0, 7.0] while camera sits at z=13.0 looking at origin:
	# every valid NavMesh point outside the 1.5m trap box lies inside the camera frustum & unobstructed!
	_make_box_body(narrow_root, "FrontOnlyFloor", Vector3(0.0, -0.5, 3.0), Vector3(11.0, 1.0, 8.0), true)
	_make_box_body(narrow_root, "TrapN", Vector3(0.0, 1.6, -0.85), Vector3(1.9, 3.2, 0.3), false)
	_make_box_body(narrow_root, "TrapW", Vector3(-0.85, 1.6, 0.0), Vector3(0.3, 3.2, 1.9), false)
	_make_box_body(narrow_root, "TrapE", Vector3(0.85, 1.6, 0.0), Vector3(0.3, 3.2, 1.9), false)
	_make_box_body(narrow_root, "TrapS", Vector3(0.0, 0.55, 0.85), Vector3(1.9, 1.1, 0.3), false)
	_make_box_body(narrow_root, "TrapSUpper", Vector3(0.0, 2.75, 0.85), Vector3(1.9, 0.9, 0.3), false)
	_make_box_body(narrow_root, "TrapRoof", Vector3(0.0, 3.2, 0.0), Vector3(1.9, 0.3, 1.9), false)
	# Narrow pillar at z=1.8 hides ONLY the trapped enemy at (0,0,0) from camera at (0,1.6,13.0).
	_make_box_body(narrow_root, "NarrowPillar", Vector3(0.0, 1.6, 1.8), Vector3(1.1, 3.6, 0.35), false)
	await _frames(2)
	var narrow_nav := _bake_arena_nav(narrow_root)
	var narrow_player := preload("res://actors/player/player.tscn").instantiate() as Player
	narrow_player.position = Vector3(0.0, 0.05, 13.0)
	narrow_root.add_child(narrow_player)
	_freeze_player(narrow_player)
	narrow_player.set_process(false)
	narrow_player.rotation.y = 0.0
	narrow_player.view_camera.current = true
	narrow_player.view_camera.global_position = Vector3(0.0, 1.6, 13.0)
	narrow_player.view_camera.look_at(Vector3(0.0, 1.2, 0.0), Vector3.UP)

	var narrow_enemy := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	narrow_enemy.variant = WrathRealmEnemy.Variant.AGGRESSOR
	narrow_enemy.position = Vector3(0.0, 0.05, 0.0)
	narrow_root.add_child(narrow_enemy)
	narrow_enemy.bind_navigation_map(narrow_nav["map"] as RID)
	narrow_enemy.setup(narrow_player, [])
	await _frames(2)
	for _tick in 260:
		await _frames(1)
	var narrow_m := narrow_enemy.get_nav_unstuck_metrics()
	var stayed_occluded := absf(narrow_enemy.global_position.x) <= 1.25 and absf(narrow_enemy.global_position.z) <= 1.25
	_check("L4 refuses to pop enemy from behind narrow pillar into unobstructed camera view",
		int(narrow_m["l4"]) == 0 and int(narrow_m["l4_blocked_visible"]) >= 1 and stayed_occluded,
		"metrics=%s pos=%s" % [narrow_m, narrow_enemy.global_position])

	narrow_enemy.queue_free()
	narrow_player.queue_free()
	_cleanup_arena_nav(narrow_root, narrow_nav)
	narrow_root.queue_free()
	await _frames(3)


func _test_l3_lava_low_wall_safety_and_link_action_guards() -> void:
	# 1) Carbon R1 P1 #2: L3 escape must reject chord across ENEMY_TERRAIN_BOUNDARY/lava gap
	#    AND reject chord blocked by 0.85m low wall, never clearing ENEMY_TERRAIN_BOUNDARY during L3.
	var root := Node3D.new()
	root.name = "L3SafetyArena"
	add_child(root)
	# Two dry banks separated by a 2.6m lava trench (z in [-1.3, 1.3]).
	_make_box_body(root, "SouthBank", Vector3(0.0, -0.5, 5.3), Vector3(10.0, 1.0, 8.0), true)
	_make_box_body(root, "NorthBank", Vector3(0.0, -0.5, -5.3), Vector3(10.0, 1.0, 8.0), true)
	var lava_bed := _make_box_body(root, "LavaGap", Vector3(0.0, -0.8, 0.0), Vector3(10.0, 0.4, 2.6), false)
	lava_bed.set_meta("lava_hazard", true)
	var lava_barrier := _make_box_body(root, "LavaRimBoundary", Vector3(0.0, 1.0, 1.35), Vector3(10.0, 2.5, 0.25), false, CollisionLayers.ENEMY_TERRAIN_BOUNDARY)
	lava_barrier.set_meta("lava_hazard", true)
	# Low 0.85m wall on south bank behind enemy (z = 4.2) blocking backward L3 chord at low height band.
	_make_box_body(root, "LowBarrier", Vector3(0.0, 0.425, 4.2), Vector3(10.0, 0.85, 0.35), false)
	# Side walls so only north (across lava) and south (across 0.85m low wall) exist within 4.2m.
	_make_box_body(root, "SideW", Vector3(-1.3, 1.5, 2.8), Vector3(0.35, 3.0, 3.2), false)
	_make_box_body(root, "SideE", Vector3(1.3, 1.5, 2.8), Vector3(0.35, 3.0, 3.2), false)
	await _frames(2)
	var nav_info := _bake_arena_nav(root)
	var nav_map: RID = nav_info["map"]

	var enemy := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	enemy.variant = WrathRealmEnemy.Variant.AGGRESSOR
	enemy.position = Vector3(0.0, 0.05, 2.4)
	root.add_child(enemy)
	enemy.terrain_boundary_enabled = true
	enemy.collision_mask |= CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	enemy.bind_navigation_map(nav_map)
	enemy.set_physics_process(false)
	await _frames(2)
	var l3_started := enemy._try_l3_diegetic_escape(Vector3(0.0, 0.05, -2.5))
	var boundary_intact := (enemy.collision_mask & CollisionLayers.ENEMY_TERRAIN_BOUNDARY) != 0
	_check("L3 rejects hops across ENEMY_TERRAIN_BOUNDARY/lava gap and 0.85m low barrier",
		not l3_started and not enemy.is_traversing_nav_link() and boundary_intact,
		"started=%s active=%s boundary_mask=%s" % [l3_started, enemy.is_traversing_nav_link(), boundary_intact])
	enemy.queue_free()
	_cleanup_arena_nav(root, nav_info)
	root.queue_free()
	await _frames(3)

	# 2) Carbon R1 P1 #3: Subclass attack/blink/dive guards during link traversal + external teleport cancel.
	var guard_root := Node3D.new()
	guard_root.name = "LinkActionGuardArena"
	add_child(guard_root)
	_make_box_body(guard_root, "GuardFloor", Vector3(0.0, -0.5, 0.0), Vector3(24.0, 1.0, 24.0), true)
	await _frames(2)
	var player := preload("res://actors/player/player.tscn").instantiate() as Player
	player.position = Vector3(0.0, 0.05, 6.0)
	guard_root.add_child(player)
	_freeze_player(player)

	var fear := preload("res://actors/enemy/fear/fear_realm_enemy.tscn").instantiate() as FearRealmEnemy
	fear.variant = FearRealmEnemy.Variant.TREMBLER
	fear.position = Vector3(0.0, 0.05, 0.0)
	guard_root.add_child(fear)
	fear.setup(player, [])
	fear.set_physics_process(false)
	var fear_arc := fear._start_parabolic_traverse(Vector3(2.5, 0.05, 0.0), false, Vector3(2.5, 0.05, 0.0))
	var blink_blocked := not fear.try_blink() and not fear.start_attack()
	# Simulate external teleport > 1.0m mid-arc -> next step must cancel instead of rubber-banding back!
	fear.global_position = Vector3(0.0, 0.05, 4.5)
	fear._boon_move_and_slide()
	var teleport_cancelled := not fear.is_traversing_nav_link() and fear.global_position.z >= 4.0
	_check("Mid-link guards block Fear blink/attack and cancel arc cleanly on external teleport",
		fear_arc and blink_blocked and teleport_cancelled,
		"arc=%s blocked=%s cancelled=%s pos=%s" % [fear_arc, blink_blocked, teleport_cancelled, fear.global_position])
	fear.queue_free()

	var sorrow := preload("res://actors/enemy/sorrow/sorrow_realm_enemy.tscn").instantiate() as SorrowRealmEnemy
	sorrow.variant = 0
	sorrow.position = Vector3(0.0, 0.05, 0.0)
	guard_root.add_child(sorrow)
	sorrow.setup(player, [])
	sorrow.set_physics_process(false)
	var sorrow_arc := sorrow._start_parabolic_traverse(Vector3(2.5, 0.05, 0.0), false, Vector3(2.5, 0.05, 0.0))
	sorrow.start_dive()
	_check("Mid-link guard blocks Sorrow CORRODER airborne start_dive()",
		sorrow_arc and sorrow.action == 0,
		"arc=%s action=%d" % [sorrow_arc, sorrow.action])
	sorrow.queue_free()

	var wrath := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	wrath.variant = WrathRealmEnemy.Variant.AGGRESSOR
	wrath.position = Vector3(0.0, 0.05, 0.0)
	guard_root.add_child(wrath)
	wrath.setup(player, [])
	wrath.set_physics_process(false)
	var wrath_arc := wrath._start_parabolic_traverse(Vector3(2.5, 0.05, 0.0), false, Vector3(2.5, 0.05, 0.0))
	wrath.start_attack()
	_check("Mid-link guard blocks Wrath AGGRESSOR airborne start_attack()",
		wrath_arc and wrath.attack_phase == WrathRealmEnemy.Attack.APPROACH,
		"arc=%s phase=%d" % [wrath_arc, wrath.attack_phase])
	wrath.queue_free()

	player.queue_free()
	guard_root.queue_free()
	await _frames(3)
