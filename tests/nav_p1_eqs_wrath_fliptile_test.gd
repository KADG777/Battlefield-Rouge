extends Node
## P1 Navigation Root-Cause Fix Test Suite:
## 1) TacticalQuery3D: 3D multi-floor spacing (no cross-floor false blocking),
##    real muzzle (+0.6m) LOS wall/pillar rejection, 16-ray cap, per-frame queue
##    budget (1-2 req/frame) & deterministic order, and 4-realm pillar flanking.
## 2) AttackTokenPool: concurrency cap and leak-free release across death, stun,
##    time-stop, and tree-exit paths.
## 3) Wrath 4 variants across FurnaceTerraces slag trench: no blind rush across
##    lava (full-dist check), no Accumulator standoff stall, real bridge crossing,
##    and 0.35s airborne bank-fallback delay on player jump.
## 4) FearFlipTile: same-frame NavigationObstacle3D + ENEMY_TERRAIN_BOUNDARY
##    activation sealing ContextSteering3D danger slot immediately (zero 0.35s
##    rebake gap), plus multi-region NavigationRegion3D split & localized rebake.

const WRATH_ENEMY_SCENE: PackedScene = preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn")
const SLOTH_ENEMY_SCENE: PackedScene = preload("res://actors/enemy/sloth/sloth_realm_enemy.tscn")
const FEAR_ENEMY_SCENE: PackedScene = preload("res://actors/enemy/fear/fear_realm_enemy.tscn")
const SORROW_ENEMY_SCENE: PackedScene = preload("res://actors/enemy/sorrow/sorrow_realm_enemy.tscn")
const PLAYER_SCENE: PackedScene = preload("res://actors/player/player.tscn")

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
	await _test_tactical_query_3d_core()
	await _test_four_realm_pillar_flanking()
	await _test_attack_token_cap_and_leak_free_release()
	await _test_wrath_slag_trench_bridge_crossing_and_airborne_delay()
	await _test_fear_fliptile_instant_avoidance_and_multi_region()
	get_tree().paused = false
	await _frames(3)
	OS.delay_msec(120)
	print("NAV P1 EQS WRATH FLIPTILE: %d checks, %d failed" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _make_box_body(parent: Node, name_str: String, pos: Vector3, sz: Vector3, layer: int = CollisionLayers.WORLD) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name_str
	body.collision_layer = layer
	body.collision_mask = CollisionLayers.NONE
	body.add_to_group("navigation_geometry")
	body.set_meta("walkable_surface", true)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = sz
	col.shape = shape
	body.add_child(col)
	body.position = pos
	parent.add_child(body)
	return body


func _bake_arena_nav(arena: Node3D, nav_group: String) -> Dictionary:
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
	nav.geometry_source_group_name = nav_group
	nav.geometry_collision_mask = CollisionLayers.WORLD | CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	GroundLocomotion3D.apply_standard_nav_mesh_params(nav)
	region.navigation_mesh = nav
	region.set_navigation_map(nav_map)
	arena.add_child(region)
	region.set_navigation_map(nav_map)
	arena.force_update_transform()
	region.force_update_transform()
	region.bake_navigation_mesh(false)
	NavigationServer3D.map_force_update(nav_map)
	return {"map": nav_map, "region": region}


func _free_arena_nav(arena: Node3D, nav_info: Dictionary) -> void:
	var region: NavigationRegion3D = nav_info.get("region") as NavigationRegion3D
	var nav_map: RID = nav_info.get("map", RID())
	if is_instance_valid(region):
		region.set_navigation_map(RID())
	if is_instance_valid(arena):
		arena.queue_free()
	await _frames(2)
	if nav_map.is_valid():
		NavigationServer3D.free_rid(nav_map)


# ==============================================================================
# 1. TacticalQuery3D: 3D spacing, real muzzle LOS, 16-ray cap, deterministic queue
# ==============================================================================
func _test_tactical_query_3d_core() -> void:
	# 1a. FiringPositionBoard 3D spacing: same XZ across floors must NOT collide.
	var board := FiringPositionBoard.new()
	var dummy_a := Node.new()
	var dummy_b := Node.new()
	add_child(dummy_a)
	add_child(dummy_b)
	board.claim(dummy_a, Vector3(0.0, 0.0, 6.0))
	_check(
		"FiringPositionBoard 3D spacing blocks nearby same-floor spot",
		board.is_taken(Vector3(1.2, 0.0, 6.0), 2.5, dummy_b)
	)
	_check(
		"FiringPositionBoard 3D spacing allows stacked upper-floor spot at same XZ",
		not board.is_taken(Vector3(0.0, 3.2, 6.0), 2.5, dummy_b)
	)
	dummy_a.queue_free()
	dummy_b.queue_free()

	# 1b. Two-story arena + thick wall to verify 3D layered generation, real muzzle
	#     (+0.6m forward) wall rejection, and ray budget <= 16.
	var arena := Node3D.new()
	arena.name = "EqsCoreArena"
	add_child(arena)
	var grp := "p1_eqs_core_geo"
	var add_geo := func(n: String, pos: Vector3, sz: Vector3) -> StaticBody3D:
		var b := _make_box_body(arena, n, pos, sz)
		b.remove_from_group("navigation_geometry")
		b.add_to_group(grp)
		return b
	# Ground floor + upper balcony at y = 3.2m connected by wide ramp on east side.
	add_geo.call("GroundFloor", Vector3(0.0, -0.25, 0.0), Vector3(26.0, 0.5, 26.0))
	add_geo.call("UpperBalcony", Vector3(0.0, 3.0, 6.0), Vector3(12.0, 0.4, 6.0))
	# Central pillar blocking direct LOS between (0, 0, 8) and target at (0, 0, -6).
	add_geo.call("CenterWall", Vector3(0.0, 1.5, 0.0), Vector3(4.2, 3.0, 1.2))
	# Thin baffle right in front of a fake vantage spot (muzzle pokes into it!).
	add_geo.call("MuzzleBaffle", Vector3(0.0, 4.4, 4.25), Vector3(2.4, 2.2, 0.35))
	await _frames(3)
	var nav_info := _bake_arena_nav(arena, grp)
	var nav_map: RID = nav_info["map"]
	var space := arena.get_world_3d().direct_space_state

	# Verify direct muzzle check rejects a stance whose +0.6m muzzle pokes into MuzzleBaffle.
	var bad_stance := Vector3(0.0, 3.2, 4.65) # 0.40m behind baffle; +0.60m muzzle hits z=4.25
	var target_torso := Vector3(0.0, 1.0, -6.0)
	var los_bad := TacticalQuery3D._check_muzzle_los(space, bad_stance, target_torso, 1.35, 0.60, [], 16)
	_check(
		"TacticalQuery3D rejects stance whose +0.6m muzzle pokes into wall",
		not bool(los_bad["clear"]),
		"rays=%d" % int(los_bad["rays"])
	)
	# Fail-closed budget test: a clear stance requiring 3 rays (+0.6m barrel + eye + sweep)
	# MUST fail-closed when max_rays_left == 2 instead of skipping muzzle sweep and returning clear=true.
	var clear_stance := Vector3(5.3, 3.2, 4.2)
	var los_budget_2 := TacticalQuery3D._check_muzzle_los(space, clear_stance, target_torso, 1.35, 0.60, [], 2)
	var los_budget_3 := TacticalQuery3D._check_muzzle_los(space, clear_stance, target_torso, 1.35, 0.60, [], 3)
	_check(
		"TacticalQuery3D._check_muzzle_los fails closed when remaining ray budget < required full check (2 vs 3)",
		not bool(los_budget_2["clear"]) and bool(los_budget_2.get("budget_exhausted", false)) and int(los_budget_2["rays"]) == 0 and bool(los_budget_3["clear"]) and int(los_budget_3["rays"]) == 3,
		"b2=%s b3=%s" % [str(los_budget_2), str(los_budget_3)]
	)

	# Verify 3D evaluation on upper balcony is NOT blocked by lower-floor claim at same XZ.
	var upper_req := {
		"space": space,
		"nav_map": nav_map,
		"self_pos": Vector3(3.5, 3.2, 6.0),
		"target_pos": Vector3(0.0, 0.0, -6.0),
		"ideal_range": 12.0,
		"min_range": 5.0,
		"max_range": 16.0,
		"max_vertical_diff": 5.0,
		"spacing": 2.6,
		"occupied_positions": [Vector3(3.5, 0.0, 6.0), Vector3(4.0, 0.0, 6.0), Vector3(-3.5, 0.0, 6.0)],
		"vantage_positions": [Vector3(3.8, 3.2, 5.5)],
		"max_rays": 16,
	}
	var upper_res := TacticalQuery3D.evaluate(upper_req)
	var upper_pos: Vector3 = upper_res["position"]
	_check(
		"TacticalQuery3D selects upper-floor LOS vantage despite ground-floor claims at same XZ",
		bool(upper_res["ok"]) and upper_pos.y > 2.5 and int(upper_res["rays_used"]) <= 16,
		"ok=%s pos=%s rays=%d" % [str(upper_res["ok"]), str(upper_pos), int(upper_res["rays_used"])]
	)

	# Verify ground-floor behind-pillar query picks a flanking LOS spot around CenterWall.
	var flank_req := {
		"space": space,
		"nav_map": nav_map,
		"self_pos": Vector3(0.0, 0.0, 8.0),
		"target_pos": Vector3(0.0, 0.0, -6.0),
		"ideal_range": 10.0,
		"min_range": 4.0,
		"max_range": 15.0,
		"max_rays": 16,
	}
	var flank_res_a := TacticalQuery3D.evaluate(flank_req)
	var flank_res_b := TacticalQuery3D.evaluate(flank_req)
	var flank_pos: Vector3 = flank_res_a["position"]
	var flank_los := TacticalQuery3D._check_muzzle_los(space, flank_pos, Vector3(0.0, 1.0, -6.0), 1.4, 0.6, [], 16)
	_check(
		"TacticalQuery3D flanks around CenterWall to a clear muzzle LOS spot within 16 rays",
		bool(flank_res_a["ok"]) and absf(flank_pos.x) > 1.8 and bool(flank_los["clear"]) and int(flank_res_a["rays_used"]) <= 16,
		"pos=%s rays=%d" % [str(flank_pos), int(flank_res_a["rays_used"])]
	)
	_check(
		"TacticalQuery3D evaluation is bit-deterministic across repeated runs",
		flank_res_a["position"] == flank_res_b["position"] and is_equal_approx(float(flank_res_a["score"]), float(flank_res_b["score"]))
	)

	# 1c. Per-frame queue budget (2 req/frame) and deterministic serial ordering.
	var queue := TacticalQuery3D.new(2, 16)
	var owners: Array[Node] = []
	var order_log: Array[int] = []
	for serial: int in [4, 1, 3, 2, 0]:
		var n := Node.new()
		arena.add_child(n)
		owners.append(n)
		var captured_serial := serial
		queue.enqueue(n, serial, flank_req.duplicate(), func(_res: Dictionary) -> void:
			order_log.append(captured_serial)
		)
	var f1 := queue.step_physics_frame(101)
	var log_after_f1 := order_log.duplicate()
	var f2 := queue.step_physics_frame(102)
	var log_after_f2 := order_log.duplicate()
	var f3 := queue.step_physics_frame(103)
	_check(
		"TacticalQuery3D queue enforces 2 req/frame budget and deterministic serial order",
		f1 == 2 and f2 == 2 and f3 == 1 and log_after_f1 == [0, 1] and log_after_f2 == [0, 1, 2, 3] and order_log == [0, 1, 2, 3, 4],
		"counts=[%d,%d,%d] order=%s" % [f1, f2, f3, str(order_log)]
	)

	await _free_arena_nav(arena, nav_info)


# ==============================================================================
# 2. Four-realm ranged/mid-range enemies flank a pillar using TacticalQuery3D
# ==============================================================================
func _test_four_realm_pillar_flanking() -> void:
	var arena := Node3D.new()
	arena.name = "FourRealmFlankArena"
	add_child(arena)
	var grp := "p1_four_realm_flank_geo"
	var floor_body := _make_box_body(arena, "Floor", Vector3(0.0, -0.25, 0.0), Vector3(28.0, 0.5, 28.0))
	floor_body.remove_from_group("navigation_geometry")
	floor_body.add_to_group(grp)
	var pillar := _make_box_body(arena, "CenterPillar", Vector3(0.0, 1.6, 0.0), Vector3(4.0, 3.2, 1.6))
	pillar.remove_from_group("navigation_geometry")
	pillar.add_to_group(grp)
	await _frames(3)
	var nav_info := _bake_arena_nav(arena, grp)
	var nav_map: RID = nav_info["map"]

	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector3(0.0, 0.1, -6.5)
	arena.add_child(player)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	if is_instance_valid(player.dash):
		player.dash.set_physics_process(false)
	player.health.max_health = 50000.0
	player.health.health = 50000.0

	var query_queue := TacticalQuery3D.new(2, 16)
	var token_pool := AttackTokenPool.new(2)
	var board := FiringPositionBoard.new()

	var specs := [
		{"name": "SlothLaggard", "scene": SLOTH_ENEMY_SCENE, "variant": SlothRealmEnemy.Variant.LAGGARD},
		{"name": "WrathReader", "scene": WRATH_ENEMY_SCENE, "variant": WrathRealmEnemy.Variant.READER},
		{"name": "FearTrembler", "scene": FEAR_ENEMY_SCENE, "variant": FearRealmEnemy.Variant.TREMBLER},
		{"name": "SorrowMourner", "scene": SORROW_ENEMY_SCENE, "variant": 3},
	]
	for idx in specs.size():
		var spec: Dictionary = specs[idx]
		var actor := (spec["scene"] as PackedScene).instantiate() as Enemy
		actor.set("variant", int(spec["variant"]))
		if "opening_delay" in actor:
			actor.set("opening_delay", 99.0) # focus purely on tactical flanking movement
		actor.position = Vector3(0.0, 0.1, 7.5)
		arena.add_child(actor)
		actor.set_steering_serial(idx)
		actor.bind_navigation_map(nav_map)
		actor.set_tactical_context(query_queue, token_pool)
		actor.setup(player, [], board)
		NavigationServer3D.map_force_update(nav_map)

		var got_tactical_goal := false
		var regained_los := false
		var space := arena.get_world_3d().direct_space_state
		var max_ticks := 450 if String(spec["name"]) == "SorrowMourner" else 220
		for _f in max_ticks:
			await get_tree().physics_frame
			query_queue.step_physics_frame(Engine.get_physics_frames())
			if actor.get_tactical_goal() != Vector3.INF:
				got_tactical_goal = true
			var los_ray := PhysicsRayQueryParameters3D.create(
				actor.global_position + Vector3.UP * 1.35,
				player.global_position + Vector3.UP * 1.0,
				CollisionLayers.WORLD
			)
			if space.intersect_ray(los_ray).is_empty():
				regained_los = true
				break
		_check(
			"%s uses TacticalQuery3D behind pillar and flanks into clear LOS" % String(spec["name"]),
			got_tactical_goal and regained_los,
			"goal=%s pos=%s los=%s" % [str(actor.get_tactical_goal()), str(actor.global_position), str(regained_los)]
		)
		actor.queue_free()
		await _frames(2)

	# Verify _move_with_tactical_query pushes all the way inside 0.40m without ping-ponging back
	# to target_pos, and clears stale goal + hysteresis anchor once truly arrived (<= 0.25m) without LOS.
	var peek_actor := WRATH_ENEMY_SCENE.instantiate() as WrathRealmEnemy
	peek_actor.variant = WrathRealmEnemy.Variant.READER
	peek_actor.opening_delay = 99.0
	peek_actor.position = Vector3(2.2, 0.1, 4.0)
	arena.add_child(peek_actor)
	peek_actor.set_physics_process(false)
	peek_actor.set_steering_serial(10)
	peek_actor.bind_navigation_map(nav_map)
	peek_actor.set_tactical_context(query_queue, token_pool)
	peek_actor.setup(player, [], board)
	NavigationServer3D.map_force_update(nav_map)
	await _frames(2)
	var goal_right := Vector3(2.6, 0.1, 4.0) # 0.40m to the +X side (away from player at x=0, z=-6.5)
	peek_actor._tactical_goal = goal_right
	peek_actor.firing_position = goal_right
	board.claim(peek_actor, goal_right)
	peek_actor._tactical_query_cooldown = 1.0
	peek_actor._move_with_tactical_query(1.0 / 60.0, 3.0, 10.0, 4.0, 13.0, 1.30, 0.60, 0.90)
	var peek_vel_x := peek_actor.velocity.x
	var pushed_toward_goal := peek_vel_x > 1.5 and peek_vel_x > absf(peek_actor.velocity.z)
	# Now stand within TACTICAL_ARRIVE_DISTANCE (0.18m <= 0.25m) still without LOS -> must clear stale goal & anchor.
	peek_actor.position = Vector3(2.42, 0.1, 4.0)
	peek_actor._tactical_query_cooldown = 1.0
	peek_actor._move_with_tactical_query(1.0 / 60.0, 3.0, 10.0, 4.0, 13.0, 1.30, 0.60, 0.90)
	var cleared_on_arrival := peek_actor.get_tactical_goal() == Vector3.INF and peek_actor.firing_position == Vector3.INF
	_check(
		"_move_with_tactical_query completes final 0.40m peek without ping-pong and clears stale anchor at <= 0.25m",
		pushed_toward_goal and cleared_on_arrival,
		"peek_vel_x=%.2f goal=%s fp=%s" % [peek_vel_x, str(peek_actor.get_tactical_goal()), str(peek_actor.firing_position)]
	)
	peek_actor.queue_free()
	await _frames(2)

	await _free_arena_nav(arena, nav_info)


# ==============================================================================
# 3. AttackTokenPool concurrency cap + death / stun / time-stop / tree-exit release
# ==============================================================================
func _test_attack_token_cap_and_leak_free_release() -> void:
	var arena := Node3D.new()
	arena.name = "AttackTokenArena"
	add_child(arena)
	_make_box_body(arena, "Floor", Vector3(0.0, -0.25, 0.0), Vector3(20.0, 0.5, 20.0))
	var pool := AttackTokenPool.new(2)
	var enemies: Array[WrathRealmEnemy] = []
	for i in 4:
		var e := WRATH_ENEMY_SCENE.instantiate() as WrathRealmEnemy
		e.variant = WrathRealmEnemy.Variant.PIERCER
		e.position = Vector3(float(i - 2) * 2.0, 0.1, 0.0)
		arena.add_child(e)
		e.set_tactical_context(null, pool)
		e.set_physics_process(false)
		enemies.append(e)
	await _frames(2)

	var a0 := enemies[0]._try_acquire_attack_token(&"wrath_rush", 5.0)
	var a1 := enemies[1]._try_acquire_attack_token(&"wrath_rush", 5.0)
	var a2 := enemies[2]._try_acquire_attack_token(&"wrath_rush", 5.0)
	_check(
		"AttackTokenPool enforces concurrency cap of 2",
		a0 and a1 and not a2 and pool.active_count() == 2,
		"grants=[%s,%s,%s] active=%d" % [str(a0), str(a1), str(a2), pool.active_count()]
	)

	# Path A: Stun immediately releases token.
	enemies[0].boon_stunned = true
	_check(
		"AttackToken released immediately on boon_stunned",
		not pool.has_token(enemies[0]) and pool.active_count() == 1
	)
	var a2_after_stun := enemies[2]._try_acquire_attack_token(&"wrath_rush", 5.0)
	_check("Waiting enemy acquires token freed by stun", a2_after_stun and pool.active_count() == 2)

	# Path B: Time-stop (boon_time_scale <= 0) immediately releases token.
	enemies[1].boon_time_scale = 0.0
	_check(
		"AttackToken released immediately on boon_time_scale <= 0",
		not pool.has_token(enemies[1]) and pool.active_count() == 1
	)
	var a3_after_stop := enemies[3]._try_acquire_attack_token(&"wrath_rush", 5.0)
	_check("Waiting enemy acquires token freed by time-stop", a3_after_stop and pool.active_count() == 2)

	# Path C: Death immediately releases token.
	enemies[2].health.apply_damage(9999.0, Hitbox.BodyPart.BODY, null, {"true_damage": true})
	_check(
		"AttackToken released immediately on enemy death",
		not pool.has_token(enemies[2]) and pool.active_count() == 1
	)

	# Path D: Exiting scene tree immediately releases token.
	arena.remove_child(enemies[3])
	_check(
		"AttackToken released immediately on tree exit (zero leak)",
		pool.active_count() == 0,
		"active=%d" % pool.active_count()
	)
	enemies[3].queue_free()
	arena.queue_free()
	await _frames(2)


# ==============================================================================
# 4. Wrath 4 variants across FurnaceTerraces slag trench + 0.35s airborne delay
# ==============================================================================
func _test_wrath_slag_trench_bridge_crossing_and_airborne_delay() -> void:
	var stage := load("res://maps/realms/wrath_2.tscn").instantiate() as RealmStage
	add_child(stage)
	await _frames(4)
	var player := stage.player
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	if is_instance_valid(player.dash):
		player.dash.set_physics_process(false)
	player.health.max_health = 50000.0
	player.health.health = 50000.0
	# Disable pre-spawned room guards so we test our 4 controlled variants cleanly.
	for e in stage.enemies:
		if is_instance_valid(e):
			e.set_physics_process(false)
			e.visible = false
			e.position = Vector3(0.0, 20.0, 40.0)

	# Place player on the north bank far enough beyond the slag trench (> READER_KITE_MAX=13m
	# even from the mid-bridge) so all 4 variants including ranged READER must cross to z < -10.5.
	var nav_map := stage.get_standard_navigation_map()
	var north_bank := NavigationServer3D.map_get_closest_point(nav_map, Vector3(0.0, 0.0, -24.5))
	player.global_position = north_bank + Vector3.UP * 0.05
	player.velocity = Vector3.ZERO
	await _frames(2)

	# South bank just in front of the slag trench (slag trench spans z ~ [-10.5, -2.5]).
	var south_bank := NavigationServer3D.map_get_closest_point(nav_map, Vector3(0.0, 0.0, 2.0))

	# 4a. Check full-dist _can_rush_toward rejection across slag trench (> 4.8m!) and
	#     Accumulator path_len > 10.0m, then simulate all 4 variants crossing via bridge.
	var variants := [
		{"name": "PIERCER", "v": WrathRealmEnemy.Variant.PIERCER, "x_off": -2.5},
		{"name": "AGGRESSOR", "v": WrathRealmEnemy.Variant.AGGRESSOR, "x_off": -0.8},
		{"name": "ACCUMULATOR", "v": WrathRealmEnemy.Variant.ACCUMULATOR, "x_off": 0.9},
		{"name": "READER", "v": WrathRealmEnemy.Variant.READER, "x_off": 2.6},
	]
	var actors: Array[WrathRealmEnemy] = []
	for idx in variants.size():
		var spec: Dictionary = variants[idx]
		var w := WRATH_ENEMY_SCENE.instantiate() as WrathRealmEnemy
		w.variant = int(spec["v"])
		w.use_slag_boundary = true
		w.opening_delay = 0.0
		var spawn_pt := NavigationServer3D.map_get_closest_point(nav_map, south_bank + Vector3(float(spec["x_off"]), 0.0, 0.0))
		w.position = spawn_pt + Vector3.UP * 0.1
		stage.add_child(w)
		w.set_steering_serial(idx)
		w.bind_navigation_map(nav_map)
		w.set_tactical_context(stage.get_tactical_query_queue(), stage.get_attack_token_pool())
		w.setup(player, [], stage._firing_board)
		actors.append(w)
	NavigationServer3D.map_force_update(nav_map)
	await _frames(2)

	# Assert PIERCER & AGGRESSOR refuse direct rush across the full ~16m slag trench.
	var piercer := actors[0]
	var aggressor := actors[1]
	var accumulator := actors[2]
	_check(
		"Wrath PIERCER _can_rush_toward checks full dist and rejects cross-slag rush",
		not piercer._can_rush_toward(player.global_position),
		"dist=%.2f" % _flat_dist(piercer.global_position, player.global_position)
	)
	_check(
		"Wrath AGGRESSOR _can_rush_toward checks full dist and rejects cross-slag rush",
		not aggressor._can_rush_toward(player.global_position),
		"dist=%.2f" % _flat_dist(aggressor.global_position, player.global_position)
	)
	var acc_path_len := accumulator._nav_path_length_to(player.global_position)
	_check(
		"Wrath ACCUMULATOR sees bridge path length > 10.0m across slag trench (will not stall)",
		acc_path_len > 10.0 and acc_path_len < INF,
		"path_len=%.2f" % acc_path_len
	)

	# Simulate bridge crossing (up to 18s = 1080 ticks at 60Hz; fast in headless).
	# Track that no PIERCER/AGGRESSOR blindly rushes into lava and all 4 cross z < -10.5.
	var crossed: Array[bool] = [false, false, false, false]
	var blind_rush_before_cross := false
	for _tick in 1080:
		await get_tree().physics_frame
		for idx in actors.size():
			var a := actors[idx]
			if not is_instance_valid(a) or a.health.is_dead():
				continue
			if a.global_position.z < -10.5:
				crossed[idx] = true
			elif idx <= 1 and a.attack_phase == WrathRealmEnemy.Attack.RUSH and a.global_position.z > -1.0:
				# Started rushing while still south of the trench with player north of trench.
				if a.locked_direction.z < -0.5 and absf(a.global_position.x) < 12.0:
					blind_rush_before_cross = true
		if crossed[0] and crossed[1] and crossed[2] and crossed[3]:
			break

	_check("Wrath PIERCER/AGGRESSOR never blind-rushed into slag trench", not blind_rush_before_cross)
	for idx in actors.size():
		var a := actors[idx]
		var name_str := String(variants[idx]["name"])
		var alive := is_instance_valid(a) and not a.health.is_dead()
		_check(
			"Wrath %s crosses slag trench via bridge to north bank (z < -10.5)" % name_str,
			alive and crossed[idx],
			"alive=%s pos=%s" % [str(alive), str(a.global_position) if is_instance_valid(a) else "freed"]
		)

	# 4b. Airborne 0.35s fallback delay test on _resolve_nav_goal.
	var probe_enemy := WRATH_ENEMY_SCENE.instantiate() as WrathRealmEnemy
	probe_enemy.variant = WrathRealmEnemy.Variant.PIERCER
	probe_enemy.position = south_bank + Vector3.UP * 0.1
	stage.add_child(probe_enemy)
	probe_enemy.bind_navigation_map(nav_map)
	probe_enemy.setup(player, [], stage._firing_board)
	probe_enemy.set_physics_process(false)
	NavigationServer3D.map_force_update(nav_map)

	# First ground player on north bank so _target_last_grounded_pos records north bank.
	player.set_physics_process(false)
	player.global_position = north_bank + Vector3.UP * 0.05
	player.velocity = Vector3(0.0, -5.0, 0.0)
	player.move_and_slide()
	var grounded_goal := probe_enemy._resolve_nav_goal(player.global_position)
	# Now leap player airborne directly over the middle of the slag trench (off-NavMesh).
	player.global_position = Vector3(0.0, 2.2, -8.5)
	player.velocity = Vector3(0.0, 3.0, -5.0)
	player.move_and_slide() # clears is_on_floor()
	var mid_air_early := probe_enemy._resolve_nav_goal(player.global_position)
	await _frames(8) # ~0.13s < 0.35s
	var mid_air_within := probe_enemy._resolve_nav_goal(player.global_position)
	_check(
		"Airborne player (< 0.35s) does NOT snap nav goal back to near bank (keeps north-bank/predicted goal)",
		not player.is_on_floor() and grounded_goal.z < -10.0 and mid_air_early.z < -9.0 and mid_air_within.z < -9.0,
		"grounded_z=%.2f early_z=%.2f within_z=%.2f" % [grounded_goal.z, mid_air_early.z, mid_air_within.z]
	)
	# Advance past 0.35s (~26 ticks at 60Hz) while stationary over trench -> fallback allowed.
	player.velocity = Vector3.ZERO
	await _frames(26)
	var after_delay := probe_enemy._resolve_nav_goal(player.global_position)
	_check(
		"Airborne player (>= 0.35s) cleanly resolves reachable NavMesh bank goal",
		FiringPositionBoard.is_path_reachable(nav_map, probe_enemy.global_position, after_delay),
		"after_delay=%s" % str(after_delay)
	)

	stage.queue_free()
	await _frames(3)


# ==============================================================================
# 5. FearFlipTile instant avoidance (zero 0.35s gap) + multi-region NavigationRegion3D
# ==============================================================================
func _test_fear_fliptile_instant_avoidance_and_multi_region() -> void:
	for room_path: String in ["res://maps/realms/fear_1.tscn", "res://maps/realms/fear_2.tscn"]:
		var stage := load(room_path).instantiate() as RealmStage
		add_child(stage)
		await _frames(4)
		var regions := stage.get_navigation_regions()
		var nav_map := stage.get_standard_navigation_map()
		var spawn_pt: Vector3 = stage.geometry.call("player_spawn")
		var exit_pt: Vector3 = stage.geometry.call("exit_position")
		var start_nav := NavigationServer3D.map_get_closest_point(nav_map, spawn_pt)
		var end_nav := NavigationServer3D.map_get_closest_point(nav_map, exit_pt)
		var cross_path := GroundLocomotion3D.query_nav_path(nav_map, start_nav, end_nav, true)
		var reaches_exit := not cross_path.is_empty() \
			and _flat_dist(cross_path[cross_path.size() - 1], end_nav) <= 1.5
		_check(
			"%s splits into multiple NavigationRegion3D (>= 3) with seamless cross-region pathing" % room_path.get_file(),
			regions.size() >= 3 and reaches_exit and stage._region.navigation_mesh.get_polygon_count() > 0,
			"regions=%d path_pts=%d end_gap=%.2f" % [
				regions.size(),
				cross_path.size(),
				_flat_dist(cross_path[cross_path.size() - 1], end_nav) if not cross_path.is_empty() else 999.0,
			]
		)

		if room_path.ends_with("fear_1.tscn"):
			var fear_realm := stage.geometry as FearRealm
			var tile: FearFlipTile = fear_realm.tiles[0] # z = 5.0
			var obs := tile.get_nav_obstacle()
			var barrier := tile.get_terrain_barrier()
			_check(
				"FearFlipTile starts with obstacle disabled and barrier layer NONE",
				obs != null and not obs.avoidance_enabled and barrier != null and barrier.collision_layer == CollisionLayers.NONE
			)

			# Place REAL FearRealmEnemy instances (FALLER & TREMBLER) on the solid bridge segment
			# right before tiles[0] (z=5.0, barrier begins at z=6.98):
			# - z = 7.70 tests barrier detection while 0.75m WORLD floor ray still hits solid bridge (z=6.95)
			# - z = 7.35 tests close-edge sealing via real _steer_ground_velocity() & _nav_obstacle_mask()
			var faller := FEAR_ENEMY_SCENE.instantiate() as FearRealmEnemy
			faller.variant = FearRealmEnemy.Variant.FALLER
			faller.opening_delay = 99.0
			faller.position = Vector3(0.0, 0.05, 7.70)
			stage.add_child(faller)
			faller.set_physics_process(false)
			faller.set_steering_serial(0)
			faller.bind_navigation_map(nav_map)
			faller.setup(stage.player, [], stage._firing_board)
			faller._ensure_steering().eval_stride = 4 # long stride to verify same-frame cache break!

			var trembler := FEAR_ENEMY_SCENE.instantiate() as FearRealmEnemy
			trembler.variant = FearRealmEnemy.Variant.TREMBLER
			trembler.opening_delay = 99.0
			trembler.position = Vector3(0.0, 0.05, 7.35)
			stage.add_child(trembler)
			trembler.set_physics_process(false)
			trembler.set_steering_serial(1)
			trembler.bind_navigation_map(nav_map)
			trembler.setup(stage.player, [], stage._firing_board)

			trembler.set_tactical_context(stage.get_tactical_query_queue(), stage.get_attack_token_pool())
			trembler._ensure_steering().eval_stride = 4

			# Place frozen player on the far side of tiles[0] to test pounce/blink blocking.
			stage.player.set_physics_process(false)
			stage.player.global_position = Vector3(0.0, 0.05, 2.5)
			await _frames(2)

			_check(
				"Real FearRealmEnemy enables ENEMY_TERRAIN_BOUNDARY in collision_mask and _nav_obstacle_mask",
				faller.terrain_boundary_enabled and (faller._nav_obstacle_mask() & CollisionLayers.ENEMY_TERRAIN_BOUNDARY) != 0,
				"mask=%d" % faller._nav_obstacle_mask()
			)
			var vel_before := faller._steer_ground_velocity(Vector3(0.0, 0.0, -1.0), 5.0)
			_check(
				"Before flip, real FearRealmEnemy._steer_ground_velocity allows walking across closed FearFlipTile",
				vel_before.normalized().dot(Vector3(0.0, 0.0, -1.0)) > 0.70,
				"vel_before=%s" % str(vel_before)
			)

			# Trigger tile and advance tick-by-tick until the EXACT frame it flips open.
			# Refresh steering right before the flip frame so eval_stride=4 cache is hot on flip frame!
			tile.trigger()
			var opened := false
			for _t in 80:
				await get_tree().physics_frame
				if tile.is_open():
					opened = true
					break
				if tile.elapsed >= tile.warning_time - 0.04:
					faller._steer_ground_velocity(Vector3(0.0, 0.0, -1.0), 5.0)
					trembler._steer_ground_velocity(Vector3(0.0, 0.0, -1.0), 3.4)
			# SAME FRAME assertions (0 frames waited after flip -> zero 0.35s rebake gap!).
			var obs_active_same_frame := obs.avoidance_enabled
			var barrier_active_same_frame := (barrier.collision_layer & CollisionLayers.ENEMY_TERRAIN_BOUNDARY) != 0
			var dirty_count := stage._dirty_nav_regions.size()
			# Both faller (z=7.70, solid bridge under 0.75m ray!) and trembler (z=7.35) have hot eval_stride caches.
			var vel_flip_770 := faller._steer_ground_velocity(Vector3(0.0, 0.0, -1.0), 5.0)
			var forward_danger_770 := faller._steering.last_danger[6]
			var vel_flip_735 := trembler._steer_ground_velocity(Vector3(0.0, 0.0, -1.0), 3.4)
			var forward_danger_735 := trembler._steering.last_danger[6]
			var pounce_blocked := not faller._can_pounce_target()
			var blink_blocked := not trembler.try_blink()
			_check(
				"FearFlipTile activates NavigationObstacle3D and ENEMY_TERRAIN_BOUNDARY on exact flip frame",
				opened and obs_active_same_frame and barrier_active_same_frame,
				"open=%s obs=%s barrier=%d" % [str(opened), str(obs_active_same_frame), barrier.collision_layer]
			)
			_check(
				"Real FearRealmEnemy seals forward slot on flip frame at z=7.70 and z=7.35 (breaks eval_stride cache, blocks pounce & blink)",
				forward_danger_770 >= ContextSteering3D.DANGER_HARD_CUTOFF
					and vel_flip_770.normalized().dot(Vector3(0.0, 0.0, -1.0)) < 0.70
					and forward_danger_735 >= ContextSteering3D.DANGER_HARD_CUTOFF
					and vel_flip_735.normalized().dot(Vector3(0.0, 0.0, -1.0)) < 0.25
					and pounce_blocked and blink_blocked,
				"d770=%.2f v770=%s d735=%.2f v735=%s pounce_blk=%s blink_blk=%s" % [
					forward_danger_770, str(vel_flip_770), forward_danger_735, str(vel_flip_735),
					str(pounce_blocked), str(blink_blocked)
				]
			)
			_check(
				"Localized rebake dirties only overlapping bridge region(s), not entire arena",
				dirty_count >= 1 and dirty_count < regions.size(),
				"dirty=%d total=%d" % [dirty_count, regions.size()]
			)

			# Fast-forward until tile restores and verify hazards deactivate cleanly.
			var restored_ok := false
			for _t in 260:
				await get_tree().physics_frame
				if not tile.is_open() and tile.elapsed < 0.0:
					restored_ok = true
					break
			_check(
				"FearFlipTile deactivates NavigationObstacle3D and barrier upon restore",
				restored_ok and not obs.avoidance_enabled and barrier.collision_layer == CollisionLayers.NONE,
				"restored=%s obs=%s barrier=%d" % [str(restored_ok), str(obs.avoidance_enabled), barrier.collision_layer]
			)
			faller.queue_free()
			trembler.queue_free()

		stage.queue_free()
		await _frames(3)
