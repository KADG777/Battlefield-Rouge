extends Node
## Regression and repro suite for Fear Hound (FearRealmEnemy.Variant.FALLER) terrain trapping,
## ramp/pillar NavMesh bottlenecks, ledge-guard false positives, and pounce stalls across
## fear_1.tscn, fear_2.tscn, and fear_boss.tscn.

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
	await _run_fear_1()
	await _run_fear_2()
	await _run_fear_boss()
	get_tree().paused = false
	await _frames(3)
	OS.delay_msec(150)
	print("FEAR HOUND NAVIGATION: %d checks, %d failed" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _load_stage(scene_path: String) -> RealmStage:
	var stage := load(scene_path).instantiate() as RealmStage
	add_child(stage)
	await _frames(4)
	stage.wave_spawned.connect(func(s: RealmStage, _w: int, _t: int) -> void:
		for enemy in s.enemies:
			if is_instance_valid(enemy) and not enemy.has_meta("test_hound"):
				enemy.set_physics_process(false)
	)
	for enemy in stage.enemies:
		if is_instance_valid(enemy):
			enemy.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.player.set_process_unhandled_input(false)
	stage.player.dash.set_physics_process(false)
	stage.player.stats.set_modifier(&"test_no_shield", {Stats.MAX_SHIELD: {"mul": 0.0}})
	stage.player.health.max_health = 5000.0
	stage.player.health.health = 5000.0
	return stage


func _spawn_hound(stage: RealmStage, pos: Vector3) -> FearRealmEnemy:
	var hound := preload("res://actors/enemy/fear/fear_realm_enemy.tscn").instantiate() as FearRealmEnemy
	hound.variant = FearRealmEnemy.Variant.FALLER
	hound.position = pos
	hound.arena = stage.geometry
	hound.set_meta("test_hound", true)
	stage.add_child(hound)
	hound.setup(stage.player, [])
	hound.set_physics_process(false)
	return hound


func _audit_spawn_points(stage: RealmStage, label: String, points: Array[Vector3]) -> void:
	var nav_map := stage._region.get_navigation_map()
	var space := stage.get_world_3d().direct_space_state
	var bad: Array[String] = []
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.9
	for p in points:
		var floor_q := PhysicsRayQueryParameters3D.create(
			p + Vector3(0.0, 1.2, 0.0), p - Vector3(0.0, 1.0, 0.0), CollisionLayers.WORLD
		)
		var floor_hit := space.intersect_ray(floor_q)
		var floor_ok: bool = not floor_hit.is_empty() and (floor_hit.get("normal", Vector3.ZERO) as Vector3).y >= 0.7
		var closest := NavigationServer3D.map_get_closest_point(nav_map, p)
		var nav_dist := Vector2(closest.x - p.x, closest.z - p.z).length()
		var clear_q := PhysicsShapeQueryParameters3D.new()
		clear_q.shape = capsule
		clear_q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.98, 0.0))
		clear_q.collision_mask = CollisionLayers.WORLD
		var hits := space.intersect_shape(clear_q, 2)
		var blocked := false
		for h in hits:
			var col: Object = h.collider
			if col is Node and (col as Node).has_meta("walkable_surface") and bool((col as Node).get_meta("walkable_surface")):
				continue
			blocked = true
		if not floor_ok or nav_dist > 0.9 or blocked:
			bad.append("%s(floor=%s nav=%.2f blocked=%s)" % [p, floor_ok, nav_dist, blocked])
	_check("%s spawn points have floor, NavMesh, and collider clearance" % label, bad.is_empty(), ", ".join(bad))


func _run_pursuit_case(
	stage: RealmStage,
	label: String,
	start: Vector3,
	goal: Vector3,
	max_ticks: int,
	allow_pounce: bool,
	arrive_dist := 2.35
) -> void:
	var player := stage.player
	player.position = goal
	player.velocity = Vector3.ZERO
	var hound := _spawn_hound(stage, start)
	hound.velocity = Vector3.ZERO
	hound._finish_attack(0.0 if allow_pounce else 999.0)
	hound.set_physics_process(true)
	await _frames(3)
	var min_dist := hound.global_position.distance_to(goal)
	var reached := false
	var fell := false
	var max_stall_ticks := 0
	var stall_ticks := 0
	var last_anchor := hound.global_position
	var samples: Array[String] = []
	for tick in max_ticks:
		await _frames(1)
		var pos := hound.global_position
		if hound.health.is_dead() or pos.y < minf(0.0,minf(start.y,goal.y)) - 0.5:
			fell = true
			break
		var dist := pos.distance_to(goal)
		if dist < min_dist:
			min_dist = dist
		if dist <= arrive_dist and absf(pos.y - goal.y) <= 0.45:
			reached = true
			break
		if pos.distance_to(last_anchor) < 0.22:
			stall_ticks += 1
			if stall_ticks > max_stall_ticks:
				max_stall_ticks = stall_ticks
		else:
			stall_ticks = 0
			last_anchor = pos
		if tick == 60 or tick == 150 or tick == max_ticks - 1:
			samples.append("t%d=(%.2f,%.2f,%.2f)v=%.2f" % [tick, pos.x, pos.y, pos.z, Vector2(hound.velocity.x, hound.velocity.z).length()])
	var end_pos := hound.global_position
	var detail := "start=%s goal=%s end=(%.2f,%.2f,%.2f) min_d=%.2f stall=%dt %s" % [
		start, goal, end_pos.x, end_pos.y, end_pos.z, min_dist, max_stall_ticks, " ".join(samples)
	]
	_check(label, reached and not fell, detail)
	hound.set_physics_process(false)
	hound.queue_free()
	await _frames(2)


func _run_hit_case(stage: RealmStage, label: String, start: Vector3, goal: Vector3, max_ticks: int) -> void:
	var player := stage.player
	player.position = goal
	player.velocity = Vector3.ZERO
	var hp_before := player.health.health
	var hound := _spawn_hound(stage, start)
	hound.velocity = Vector3.ZERO
	hound._finish_attack(0.0)
	hound.set_physics_process(true)
	await _frames(3)
	var hit := false
	var fell := false
	for _tick in max_ticks:
		await _frames(1)
		if hound.health.is_dead() or hound.global_position.y < -0.5:
			fell = true
			break
		if player.health.health < hp_before or hound.pounce_hits > 0:
			hit = true
			break
	var detail := "start=%s goal=%s end=(%.2f,%.2f,%.2f) hits=%d hp_delta=%.1f" % [
		start, goal, hound.global_position.x, hound.global_position.y, hound.global_position.z,
		hound.pounce_hits, hp_before - player.health.health
	]
	_check(label, hit and not fell, detail)
	hound.set_physics_process(false)
	hound.queue_free()
	await _frames(2)


func _run_fear_1() -> void:
	var stage := await _load_stage("res://maps/realms/fear_1.tscn")
	var realm := stage.geometry as FearRealm
	_audit_spawn_points(stage, "fear_1", realm.spawn_points())

	# 1. Around ReliquaryCover on Island toward Entry/Bridge
	await _run_pursuit_case(stage, "fear_1: hound routes around ReliquaryCover from island corner to bridge",
		Vector3(7.0, 0.05, 10.4), Vector3(0.0, 0.05, 9.5), 320, true)
	await _run_pursuit_case(stage, "fear_1: hound routes from bridge past ReliquaryCover to island corner",
		Vector3(0.0, 0.05, 10.5), Vector3(7.8, 0.05, 10.2), 320, true)

	# 2. SideBridge under Balcony/Ramp overhang and Ramp side cut
	await _run_pursuit_case(stage, "fear_1: hound pursues from SideBridge up to Balcony behind Cover",
		Vector3(6.5, 0.05, 0.0), Vector3(9.0, 1.25, 0.0), 360, true)
	await _run_pursuit_case(stage, "fear_1: hound pursues from Island beside Ramp side edge up to Balcony",
		Vector3(6.4, 0.05, 5.5), Vector3(9.2, 1.25, 0.0), 360, true)
	await _run_pursuit_case(stage, "fear_1: hound pursues from Balcony down to SideBridge",
		Vector3(9.0, 1.25, 0.0), Vector3(6.5, 0.05, 0.0), 360, true)

	# 3. Across abyss gap between SideBridge and Main Bridge (pounce must not lock into edge-loop)
	await _run_pursuit_case(stage, "fear_1: hound on SideBridge routes to Bridge player across abyss gap",
		Vector3(7.0, 0.05, 0.0), Vector3(0.0, 0.05, 0.0), 420, true)

	# 4. Rear Island up ExitSlope to Exit landing
	await _run_pursuit_case(stage, "fear_1: hound climbs from rear island up ExitSlope to raised landing",
		Vector3(-7.0, 0.05, -8.0), Vector3(0.0, FearRealm.LANDING_HEIGHT + 0.05, -25.8), 420, true)

	# 5. Close-range occlusion behind ReliquaryCover (flat_dist = 1.90m <= 2.0m): must route around and hit
	await _run_hit_case(stage, "fear_1: hound within 2m behind ReliquaryCover routes around cover to land hit",
		Vector3(6.25, 0.05, 9.5), Vector3(4.35, 0.05, 9.5), 240)

	# 6. Open central FlipTile diagonal approach: rotated vertical slab (AnimatableBody3D) must not
	# let ledge guard slip the hound into the open gap, and hound must resume once restored.
	realm.tiles[1].trigger()
	await _frames(70)
	var edge_hound := _spawn_hound(stage, Vector3(0.52, 0.05, 2.08))
	stage.player.position = Vector3(0.58, 0.05, -2.2)
	edge_hound._finish_attack(0.0)
	edge_hound.set_physics_process(true)
	var edge_fell := false
	for _t in 100:
		await _frames(1)
		if edge_hound.health.is_dead() or edge_hound.global_position.y < -0.3:
			edge_fell = true
			break
	_check("fear_1: diagonal approach against open vertical FlipTile does not drop hound into abyss",
		not edge_fell, "end=%s dead=%s" % [edge_hound.global_position, edge_hound.health.is_dead()])
	edge_hound.set_physics_process(false)
	edge_hound.queue_free()
	await _frames(2)
	await _run_pursuit_case(stage, "fear_1: hound stays safe at open FlipTile and resumes once restored",
		Vector3(0.0, 0.05, 2.5), Vector3(0.0, 0.05, -3.2), 360, true)

	stage.queue_free()
	await _frames(3)


func _run_fear_2() -> void:
	var stage := await _load_stage("res://maps/realms/fear_2.tscn")
	var realm := stage.geometry as FearRealm
	for wave in 3:
		_audit_spawn_points(stage, "fear_2 wave %d" % wave, realm.crossing_points(wave))
	await _run_pursuit_case(stage, "fear_2: hound climbs into organ gallery",
		Vector3(-20,0.05,19),Vector3(-20,FearRealm.ORGAN_HEIGHT+0.05,1),460,true)
	await _run_pursuit_case(stage, "fear_2: hound leaves submerged lunar gallery",
		Vector3(20,FearRealm.MOON_HEIGHT+0.05,2),Vector3(20,0.05,-17.4),460,true)

	# 1. Wave 0 Choir Hall: ChoirScreen and BellGatePier obstacles
	await _run_pursuit_case(stage, "fear_2: hound routes around ChoirScreen in ChoirApron",
		Vector3(-8.5, 0.05, 38.3), Vector3(-2.0, 0.05, 38.3), 300, true)
	await _run_pursuit_case(stage, "fear_2: hound routes past BellGatePier from ChoirApron to HighChoir",
		Vector3(-5.0, 0.05, 36.2), Vector3(-10.0, 1.65, 29.2), 360, true)
	await _run_pursuit_case(stage, "fear_2: hound routes from ChoirCross beside ChoirRamp side up to HighChoir",
		Vector3(-6.0, 0.05, 22.0), Vector3(-10.0, 1.65, 29.2), 360, true)
	await _run_pursuit_case(stage, "fear_2: hound on HighChoir behind ChoirParapet chases ChoirSpine player",
		Vector3(-10.0, 1.65, 29.2), Vector3(0.0, 0.05, 29.2), 450, true)
	await _run_pursuit_case(stage, "fear_2: hound routes past ChoirParapet along ChoirAisle",
		Vector3(10.0, 0.05, 35.5), Vector3(10.0, 0.05, 22.0), 320, true)

	# 2. Wave 1 Broken Crossing: ShortcutPier, permanent break, EastBridge reliquary, WestGalleryRamp
	await _run_pursuit_case(stage, "fear_2: hound near ShortcutPier crosses EastBridge past LowBridgeReliquary",
		Vector3(2.2, 0.05, 8.8), Vector3(9.4, 0.05, -2.5), 420, true)
	await _run_pursuit_case(stage, "fear_2: hound beside ShortcutPier edge routes across FrontCauseway",
		Vector3(3.1, 0.05, 8.2), Vector3(-3.5, 0.05, 8.2), 300, true)
	await _run_pursuit_case(stage, "fear_2: hound on FrontCauseway routes around permanent break to RearCauseway",
		Vector3(0.0, 0.05, 9.2), Vector3(0.0, 0.05, -9.5), 540, true)
	await _run_pursuit_case(stage, "fear_2: hound off-NavMesh on ShortcutLanding escapes and crosses break",
		Vector3(0.0, 0.05, 2.2), Vector3(0.0, 0.05, -2.5), 760, true)
	await _run_hit_case(stage, "fear_2: hound within 2m across permanent break lips routes around to land hit",
		Vector3(0.0, 0.05, 0.98), Vector3(0.0, 0.05, -0.98), 840)
	await _run_pursuit_case(stage, "fear_2: hound beside WestGalleryRamp side climbs to WestGallery behind parapet",
		Vector3(-5.8, 0.05, 5.5), Vector3(FearRealm.WEST_GALLERY_X, FearRealm.WEST_GALLERY_HEIGHT + 0.05, 0.0), 360, true)

	# 3. Wave 2 Bell Court: rear HighChoir ramp/pier + ExitSlope
	await _run_pursuit_case(stage, "fear_2: hound beside rear ChoirRamp/BellGatePier climbs to rear HighChoir",
		Vector3(6.2, 0.05, -16.5), Vector3(11.0, 2.15, -23.4), 380, true)
	await _run_pursuit_case(stage, "fear_2: hound on rear HighChoir chases player at Exit landing",
		Vector3(11.0, 2.15, -23.4), Vector3(0.0, FearRealm.LANDING_HEIGHT + 0.05, -49.5), 540, true)

	stage.queue_free()
	await _frames(3)


func _run_fear_boss() -> void:
	var stage := await _load_stage("res://maps/realms/fear_boss.tscn")
	if is_instance_valid(stage.boss):
		stage.boss.set_physics_process(false)
	await _run_pursuit_case(stage, "fear_boss: escort hound on SideBridge routes onto OculusDais",
		Vector3(-7.0, 0.05, 0.0), Vector3(0.0, 0.05, -8.0), 360, true)
	stage.queue_free()
	await _frames(3)
