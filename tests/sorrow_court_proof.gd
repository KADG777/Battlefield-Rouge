extends Node
## Native captures and traversals of the campaign scenes, using the real player camera.

const ROOMS := [preload("res://maps/realms/sorrow_1.tscn"), preload("res://maps/realms/sorrow_2.tscn")]
const BOSS := preload("res://maps/realms/sorrow_boss.tscn")

var _output := ""
var _baseline := false
var _visual_only := false
var _legacy_ordinary := false
var _only_archive := false
var _checks := 0
var _failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_output = ProjectSettings.globalize_path(arg.trim_prefix("--out="))
		elif arg == "--baseline":
			_baseline = true
		elif arg == "--visual-only":
			_visual_only = true
		elif arg == "--legacy-ordinary":
			_legacy_ordinary = true
		elif arg == "--only-archive":
			_only_archive = true
	if not _output.is_empty():
		DirAccess.make_dir_recursive_absolute(_output)
	for index in ROOMS.size():
		if not _only_archive or index == 1:
			await _room(ROOMS[index], index)
	if not _baseline and not _visual_only:
		var boss := BOSS.instantiate() as RealmStage
		add_child(boss)
		_check("the Song Whale room retains its own basin and boss",
			boss.geometry is SorrowRealm and boss.geometry.boss_arena
			and not boss.geometry.has_node("FloodedCourt") and boss.living_enemies() == 1
			and boss.player.realm_effects.ground_current.is_valid())
		boss.queue_free()
		await _frames(4)
	print("SORROW COURT: %d checks, %d failed" % [_checks, _failures])
	get_tree().quit(1 if _failures else 0)


func _room(scene: PackedScene, index: int) -> void:
	var stage := scene.instantiate() as RealmStage
	if _baseline:
		(stage.get_node("Geometry") as SorrowRealm).chamber_style = 0
	if _legacy_ordinary:
		(stage.get_node("Geometry") as SorrowRealm).ordinary_layout = 0
	add_child(stage)
	var realm := stage.geometry as SorrowRealm
	var player := stage.player
	player.health.invulnerable = true
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	if not _baseline and not _visual_only:
		_check("court opens with four roles before camera moves", stage.living_enemies() == 4)
	stage.wave_spawned.connect(func(s: RealmStage, _wave: int, _total: int) -> void:
		for actor in s.enemies:
			actor.set_physics_process(false)
			if _visual_only:
				actor.hide()
			actor.collision_layer = CollisionLayers.NONE)
	for actor in stage.enemies:
		actor.set_physics_process(false)
	await _frames(10)
	player.aim_at(Vector3(0, 3.8, -24))
	await _capture("room-%d-entry" % (index + 1))
	if _visual_only:
		if index == 0:
			player.position = Vector3(-8,0.1,8)
			player.aim_at(Vector3(-18,2.4,-4))
			await _capture("room-1-votives")
		else:
			stage.hud.hide()
			for actor in stage.enemies:
				actor.hide()
			player.position = Vector3(-22,1.72,25)
			player.aim_at(Vector3(0,4.2,-7))
			await _capture("room-2-west")
			player.position = Vector3(0,0.1,-16)
			player.aim_at(Vector3(0,6,-50))
			await _capture("room-2-sanctuary")
			var overhead := Camera3D.new()
			stage.add_child(overhead)
			overhead.make_current()
			overhead.fov = 66
			overhead.look_at_from_position(Vector3(0,98,35),Vector3(0,0,-6))
			await _capture("room-2-plan")
			overhead.queue_free()
			player.view_camera.make_current()
			player.position = Vector3(-5.5,0.84,2.5)
			player.aim_at(Vector3(4.9,0.6,-5.3))
			await _capture("room-2-crescent")
			player.position = Vector3(12.3,0.1,-3.1)
			player.aim_at(Vector3(-5.0,1.0,-3.6))
			await _capture("room-2-flooded-cut")
			player.position = Vector3(1.9,0.84,5.5)
			player.aim_at(Vector3(6.0,1.55,3.35))
			await _capture("room-2-cover")
			player.position = Vector3(-8.2,0.1,11.85)
			player.aim_at(Vector3(-10.8,1.45,8.55))
			await _capture("room-2-votive-lights")
		stage.queue_free()
		await _frames(5)
		return
	if not _baseline:
		await _frames(36)
		var swirl: Vector4 = realm._whirlpools[0]
		player.position = Vector3(swirl.x + 0.4, 0.38, swirl.y + 3.35)
		player.aim_at(Vector3(swirl.x, realm.water_level - 0.34, swirl.y))
		await _capture("room-%d-whirlpool" % (index + 1))
	if index == 1:
		player.position = Vector3(4, 0.10, 8)
		player.aim_at(Vector3(18, 5.0, -12))
		await _capture("room-2-spillway")
		if not _baseline and not _output.is_empty() and DisplayServer.get_name() != "headless":
			await _capture_cry(stage)
	if not _baseline:
		await _verify(stage, realm, index)
	stage.queue_free()
	await _frames(5)


func _capture_cry(stage: RealmStage) -> void:
	var mourner := stage.enemies[2] as SorrowRealmEnemy
	var previous := mourner.position
	mourner.position = Vector3(0, 0.08, -1.5)
	stage.player.position = Vector3(0, 0.10, 8.8)
	stage.player.aim_at(Vector3(0, 0.1, -1.5))
	mourner.release_cry()
	var pulse := stage.get_children().filter(func(node: Node) -> bool: return node is SorrowCry).front() as SorrowCry
	await _frames(9)
	await _capture("room-2-blue-cry")
	pulse.queue_free()
	mourner.position = previous


func _verify(stage: RealmStage, realm: SorrowRealm, index: int) -> void:
	var room := "Sorrow %d: " % (index + 1)
	var court := realm.get_node_or_null("FloodedCourt") as Node3D
	_check(room + "formal basin has position waves",
		is_instance_valid(court) and stage.total_waves() == index + 2)
	if court == null:
		return
	var masonry := court.find_children("*", "StaticBody3D", false, false)
	var scenery := court.get_node("Masonry") as MeshInstance3D
	_check(room + "only combat stone enters navigation while the overhead bridge stays visual",
		scenery.get_child_count() == 0 and (realm.platforms.size() == 4 if index == 0 else court.has_node("AnnularWalk"))
		and stage._region.navigation_mesh.get_polygon_count() > 0)
	var ray := PhysicsRayQueryParameters3D.create(
		Vector3(-12,0.72,-6.0) if index == 0 else Vector3(10.15,1.25,-7.0),
		Vector3(-6,0.72,-6.0) if index == 0 else Vector3(10.15,1.25,-13.5),
		CollisionLayers.WORLD)
	var hit := stage.get_world_3d().direct_space_state.intersect_ray(ray)
	_check(room + "new masonry blocks weapon rays and supplies collision to navigation",
		masonry.size() >= 10 and hit.get("collider") in masonry
		and masonry.all(func(stone: Node) -> bool: return stone.is_in_group("navigation_geometry")))
	if index == 1:
		_verify_crescent_cover(court)
		_verify_archive_spawns(stage, realm)
	_check(room + "water stays at ankle height with its reflection environment",
		is_equal_approx(realm.water_level, 0.14) and realm.mirror_environment.ssr_enabled
		and stage.player.view_camera.environment == realm.mirror_environment)
	_check(room + "overcast daylight fills the shadowed combat lanes",
		realm.mirror_environment.ambient_light_energy >= 1.5
		and (realm.mirror_environment.sky.sky_material as ShaderMaterial).shader == SorrowRealm.FLOODED_SKY)
	var spillways := court.get_node("Spillways") as Node3D
	var feature := court.get_node("FarewellBell" if index == 0 else "RoseVault") as MeshInstance3D
	var offerings := court.get_node("FloatingLotuses") as MeshInstance3D
	var finish := feature.material_override as ShaderMaterial
	_check(room + "glass and offerings retain their shared custom finish after room lighting",
		finish == offerings.material_override and finish.shader.resource_path.ends_with("memorial_finish.gdshader"))
	realm.set_water_level(0.58)
	_check(room + "floating flowers follow the waterline", is_equal_approx(offerings.position.y, 0.58))
	realm.set_water_level(0.14)
	_check(room + "rain and the three spillways start active", realm.rain.emitting and spillways.visible
		and spillways.get_child_count() == 4)
	await _verify_whirlpools(stage, realm, room)
	var current_time := realm.clock
	realm.set_deprivation(true)
	await _frames(4)
	_check(room + "deprivation dries the court as well as the basin",
		not spillways.visible and not offerings.visible and not realm.rain.emitting and not realm.water.visible
		and is_equal_approx(realm.clock, current_time)
		and is_zero_approx(realm._basin_floor_visual.position.y))
	realm.set_deprivation(false)
	await _frames(4)
	_check(room + "restoring sorrow resumes spillways and rain",
		spillways.visible and offerings.visible and realm.rain.emitting and realm.water.visible)
	# Current trapping and escape were exercised above. Isolate the geometry
	# here so a seeded funnel does not stop a route at an otherwise clear point.
	realm._whirlpool_rng = null
	realm.clear_whirlpools()
	for actor in stage.enemies:
		actor.collision_layer = CollisionLayers.NONE
	var player := stage.player
	player.set_physics_process(true)
	var spawn := realm.player_spawn() + Vector3.UP * 0.06
	if index == 0:
		player.recover_from_fall(spawn)
		var walked := await _walk(player,[Vector3(0,0,7), Vector3(0,0,-14), Vector3(0,0,-18.5)])
		_check(room + "the open central route reaches the departure arch", walked)
		player.recover_from_fall(spawn)
		walked = await _walk(player,[Vector3(-16,0,16), Vector3(-16,0,-3), Vector3(-16,0,-19.7),
			Vector3(0,0,-19.7)])
		_check(room + "the west bank offers an alternate route between the pews and piers", walked)
	else:
		player.recover_from_fall(spawn)
		_check(room + "archive matches the 72 by 108 m terraces with 96.5 m between entry and exit",
			((realm.get_node("BasinFloor").get_child(0) as CollisionShape3D).shape as BoxShape3D).size == Vector3(72,1,108)
			and is_equal_approx(realm.player_spawn().distance_to(realm.exit_position()),96.5)
			and realm.is_over_water(Vector3(32,0.1,-48)) and realm.is_over_water(Vector3(-30,0.1,44))
			and realm.rain.amount == 3060)
		await _frames(20)
		var safe := realm.void_fall.safe_position()
		var hp := player.health.health
		player.health.invulnerable = false
		player.position.y = realm.void_fall.fall_height - 1.0
		await _frames(5)
		player.health.invulnerable = true
		_check(room + "a fall returns to the extended forecourt and costs 30 HP",
			safe.distance_to(spawn) < 0.3 and player.position.distance_to(safe) < 0.3
			and is_equal_approx(hp - player.health.health, 30.0))
		var ramp := await _walk(player,[Vector3(0,0,29),Vector3(0,0,10.8),Vector3(0,0.76,5.3)])
		_check(room + "the entry ramp leads to the raised crescent without a jump",ramp and player.position.y > 0.67)
		var curve := await _walk(player,[Vector3(3.8,0,3.9),Vector3(4.9,0,2.8)])
		_check(room + "players can follow the dry arc above the flooded centre",curve and player.position.y > 0.52)
		player.recover_from_fall(spawn)
		var cut := await _walk(player,[Vector3(16,0,41),Vector3(16,0,25),Vector3(16,0,14.4),Vector3(16,0,-2.8),
			Vector3(0,0,-2.7),Vector3(-12.7,0,-2.7)])
		_check(room + "both open breaks connect through the flooded centre",cut and player.position.y < 0.16)
		var rear := await _walk(player,[Vector3(0,0,-2.7),Vector3(0,0.76,-8.65)])
		_check(room + "the submerged centre links onto the rear crescent by its inner ramp",rear and player.position.y > 0.60)
		var gate := await _walk(player,[Vector3(0,0,-18.5),Vector3(0,0,-33),Vector3(0,0,-49)])
		_check(room + "the rear crescent ramp descends straight to the gate",gate and player.position.y < 0.16)
		for lane in [Vector3(-22,1.6,15),Vector3(22,2.1,-14)]:
			player.recover_from_fall(Vector3(lane.x,0.1,lane.z+23))
			var ascent := await _walk(player,[lane])
			_check(room + "side gallery ramp climbs without jumping",ascent and absf(player.position.y-lane.y)<0.1)
			var descent := await _walk(player,[Vector3(lane.x,0,lane.z-23)])
			_check(room + "side gallery returns to shallow water",descent and player.position.y<0.16)
	_check(room + "real movement adds ripples on the wet floor", realm.movement_ripple_count > 4)
	_check(room + "walking the route triggered all reinforcements", not stage.has_pending_waves())
	player.set_physics_process(false)
	if index == 1:
		await _verify_guard_route(stage)
	await _clear_and_exit(stage, room)

func _verify_archive_spawns(stage: RealmStage, realm: SorrowRealm) -> void:
	var space := stage.get_world_3d().direct_space_state
	var nav := stage._region.get_navigation_map()
	var entry := NavigationServer3D.map_get_closest_point(nav, realm.player_spawn())
	for gallery in [Vector3(-22,1.6,15),Vector3(22,2.1,-14)]:
		var route := NavigationServer3D.map_get_path(nav, entry, gallery, true)
		_check("Sorrow 2: enemies can reach gallery %s from the entry" % gallery,
			not route.is_empty() and route[-1].distance_to(gallery) < 0.6)
	var shape := CapsuleShape3D.new()
	shape.radius = 0.45
	shape.height = 1.94
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = CollisionLayers.WORLD
	# Check every candidate, including those skipped by the current difficulty.
	for wave in stage.total_waves():
		for point in realm.court_wave_points(wave):
			query.transform.origin = point + Vector3.UP * 0.97
			var path := NavigationServer3D.map_get_path(nav, point, entry, true)
			_check("Sorrow 2: wave %d spawn %s is clear and connected to the entry" % [wave+1, point],
				space.intersect_shape(query, 1).is_empty() and not path.is_empty()
				and path[0].distance_to(point) < 0.6 and path[-1].distance_to(entry) < 0.6)


func _verify_crescent_cover(court: Node3D) -> void:
	var space := court.get_world_3d().direct_space_state
	var hits := 0
	var bypasses := 0
	var center := Vector3(0,2.22,-2.5)
	for angle_deg: float in [53.0,126.0,233.0,301.0]:
		var angle := deg_to_rad(angle_deg)
		var radius := Vector3(cos(angle),0,sin(angle))
		var tangent := Vector3(-radius.z,0,radius.x)
		var from := center+radius*6.1
		var to := center+radius*10.1
		var ray := PhysicsRayQueryParameters3D.create(from,to,CollisionLayers.WORLD)
		var struck := space.intersect_ray(ray).get("collider") as Node
		if is_instance_valid(struck) and struck.get_parent()==court:
			hits += 1
		var offset := tangent*1.52
		var side := PhysicsRayQueryParameters3D.create(from+offset,to+offset,CollisionLayers.WORLD)
		if space.intersect_ray(side).is_empty():
			bypasses += 1
	_check("Sorrow 2: four separate screens stop standing-height shots and leave flanking sightlines",
		hits==4 and bypasses==4)

func _verify_guard_route(stage: RealmStage) -> void:
	var mourner := stage.enemies[2] as SorrowRealmEnemy
	var player := stage.player
	player.recover_from_fall(Vector3(-11,0.08,-11.8))
	mourner.position = Vector3(-11,0.08,-5.3)
	mourner.action_left = 100.0
	mourner.collision_layer = CollisionLayers.ENEMIES
	var before := mourner.position
	var mark := player.position+Vector3.UP
	var blocked := not mourner._line_clear(mark)
	mourner.set_physics_process(true)
	for i in 1700:
		await get_tree().physics_frame
		if mourner._line_clear(mark):
			break
	print("Mourner route ",before," -> ",mourner.position," sight restored=",mourner._line_clear(mark))
	_check("Sorrow 2: a real Mourner paths around a memorial stele and regains sight",
		blocked and mourner._line_clear(mark) and mourner.position.distance_to(before) > 1.0)
	mourner.set_physics_process(false)


func _verify_whirlpools(stage: RealmStage, realm: SorrowRealm, room: String) -> void:
	var first: Vector4 = realm._whirlpools[0]
	realm.start_whirlpools(stage.run_seed, stage.room_index)
	_check(room + "the opening center is reproducible from the run seed and room",
		is_equal_approx(first.z, 2.6) and Vector2(first.x, first.y).is_equal_approx(
			Vector2(realm._whirlpools[0].x, realm._whirlpools[0].y)))
	var starts := {}
	for trial in 12:
		realm.start_whirlpools(stage.run_seed + trial, stage.room_index)
		var sample: Vector4 = realm._whirlpools[0]
		starts[Vector2(sample.x, sample.y).round()] = true
	_check(room + "different run seeds pick different open water sites", starts.size() > 4)
	realm.start_whirlpools(stage.run_seed, stage.room_index)
	first = realm._whirlpools[0]
	var clearance := CylinderShape3D.new()
	clearance.radius = SorrowRealm.WHIRLPOOL_RADIUS + SorrowRealm.WHIRLPOOL_JITTER * sqrt(2.0)
	clearance.height = 0.34
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = clearance
	query.collision_mask = CollisionLayers.WORLD
	var clear_sites := true
	for site: Vector2 in realm._ambient_funnel_sites:
		query.transform = Transform3D(Basis.IDENTITY, Vector3(site.x, 0.31, site.y))
		clear_sites = clear_sites and realm.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
	_check(room + "all full-size funnels and their site jitter are clear of ruins", clear_sites)
	_check(room + "the submerged surface has vertices for a deep funnel without moving the walking floor",
		(realm.water.mesh as PlaneMesh).subdivide_width > 80
		and is_equal_approx(realm.water_material.get_shader_parameter("whirlpool_depth"), 0.60)
		and is_equal_approx(realm._basin_floor_visual.position.y, -0.60)
		and is_zero_approx((realm.get_node("BasinFloor") as StaticBody3D).position.y + 0.5))

	var player := stage.player
	var center := Vector3(first.x, 0.08, first.y)
	await _until(realm, first.w + 0.60)
	var pull := realm._ground_current(center + Vector3.RIGHT * 1.4)
	_check(room + "the active inward flow is more than twice the base walking speed",
		pull.x < -2.0 * player.jog_speed and is_zero_approx(pull.w))
	_check(room + "the current only exists in shallow water inside the rim",
		realm._ground_current(Vector3(first.x + 0.8, 1.2, first.y)).is_zero_approx()
		and realm._ground_current(Vector3(first.x + 2.65, 0.0, first.y)).is_zero_approx())

	player.recover_from_fall(center + Vector3.RIGHT * 1.4)
	player.aim_at(center + Vector3.RIGHT * 8 + Vector3.UP * 1.6)
	var standing_eye := player.eye_position().y - player.global_position.y
	player.set_physics_process(true)
	Input.action_press("move_forward")
	await _frames(22)
	_check(room + "walking outward still gets the player caught by the current",
		player.current_trapped and absf(player.position.x - center.x) < SorrowRealm.WHIRLPOOL_CORE_RADIUS)
	var first_eye := player.eye_position().y - player.global_position.y
	var hp := player.health.health
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	await _frames(55)
	Input.action_release("move_forward")
	var sunk_eye := player.eye_position().y - player.global_position.y
	_check(room + "the camera keeps sinking without moving the body below the floor or taking health",
		first_eye - sunk_eye > 0.25 and standing_eye - sunk_eye > 0.40
		and player.position.y > -0.03 and is_equal_approx(player.health.health, hp))
	_check(room + "walking and jumping cannot free a captured player",
		player.current_trapped and absf(player.position.x - center.x) < 0.15 and player.is_on_floor())
	_check(room + "the HUD shows the remappable dash key while trapped",
		stage.hud._exit_hint.visible and stage.hud._exit_hint.text.contains("冲刺脱离漩涡"))
	if room.begins_with("Sorrow 2:"):
		await _capture("room-2-whirlpool-trapped")
	player.aim_at(player.eye_position() + Vector3(0.10, -8.0, 0.0))
	var charges := player.dash.charges()
	Input.action_press("dash")
	await _frames(2)
	Input.action_release("dash")
	await _frames(12)
	_check(room + "one actual Shift input escapes even when looking down",
		player.dash.charges() == charges - 1 and not player.current_trapped
		and Vector2(player.position.x - center.x, player.position.z - center.z).length() > SorrowRealm.WHIRLPOOL_RADIUS)
	await _frames(40)
	_check(room + "the eye returns to normal height once outside",
		absf((player.eye_position().y - player.global_position.y) - standing_eye) < 0.11
		and (not stage.hud._exit_hint.visible or not stage.hud._exit_hint.text.contains("冲刺脱离漩涡")))
	player.set_physics_process(false)

	await _until(realm, first.w + 4.90)
	_check(room + "the first funnel stands alone before five seconds", realm._whirlpools.size() == 1)
	await _until(realm, first.w + 5.06)
	_check(room + "five seconds later both funnels coexist at different centers",
		realm._whirlpools.size() == 2 and realm._whirlpools[0] == first
		and Vector2(realm._whirlpools[1].x - first.x, realm._whirlpools[1].y - first.y).length() > 5.2)
	await _until(realm, first.w + 10.06)
	_check(room + "ten seconds after opening there are three distinct active funnels", realm._whirlpools.size() == 3)
	await _until(realm, first.w + 14.67)
	player.recover_from_fall(center)
	player.set_physics_process(true)
	await _frames(8)
	_check(room + "the core still holds the player shortly before expiry", player.current_trapped)
	await _until(realm, first.w + 14.94)
	_check(room + "the opening funnel lasts until the fifteen second boundary",
		realm._whirlpools.size() == 3 and realm._whirlpools[0] == first)
	await _until(realm, first.w + 15.06)
	_check(room + "at fifteen seconds the first expires and its replacement keeps the active count at three",
		realm._whirlpools.size() == 3 and not realm._whirlpools.has(first)
		and is_equal_approx(realm._whirlpools.back().w, first.w + 15.0))
	_check(room + "an expired whirlpool releases the player even without Shift", not player.current_trapped)
	player.set_physics_process(false)


func _until(realm: SorrowRealm, target_time: float) -> void:
	while realm.clock < target_time:
		await get_tree().physics_frame


func _clear_and_exit(stage: RealmStage, room: String) -> void:
	var player := stage.player
	var exit_signals := [0]
	stage.exit_requested.connect(func(_stage: RealmStage, _door: Dictionary = {}) -> void: exit_signals[0] += 1)
	for actor in stage.enemies:
		actor.health.apply_damage(actor.health.health + 1.0, Hitbox.BodyPart.BODY, null, {"true_damage": true})
	# The room-clear hitstop completes in real time, independently of physics ticks.
	var deadline := get_tree().create_timer(1.0, true, false, true)
	while not stage.orb_pending() and deadline.time_left > 0.0:
		await get_tree().process_frame
	_check(room + "clearing the real encounter opens a talent orb", stage.cleared and stage.orb_pending())
	if not stage.orb_pending():
		return
	player.position = stage.talent_orb.position + Vector3.BACK * 0.6
	player.position.y = 0.06
	player.aim_at(stage.talent_orb.position)
	await _frames(3)
	await _press_f()
	_check(room + "pressing F opens the actual reward picker", is_instance_valid(stage.selection))
	if not is_instance_valid(stage.selection):
		return
	stage.selection._choose(stage.selection._offered[0])
	await _frames(4)
	player.position = stage.gate.position + Vector3.BACK * 1.4
	player.aim_at(stage.gate.position + Vector3.UP)
	await _press_f()
	_check(room + "pressing F at the open gate requests one transition", stage.exit_ready and exit_signals[0] == 1)


func _walk(player: Player, targets: Array[Vector3]) -> bool:
	for goal in targets:
		for tick in 400:
			if Vector2(player.position.x - goal.x, player.position.z - goal.z).length() < 0.60:
				break
			player.aim_at(Vector3(goal.x, player.eye_position().y, goal.z))
			Input.action_press("move_forward")
			if player.current_trapped and player.dash.charges() > 0:
				Input.action_press("dash")
				await _frames(2)
				Input.action_release("dash")
			await get_tree().physics_frame
		Input.action_release("move_forward")
		if Vector2(player.position.x - goal.x, player.position.z - goal.z).length() >= 0.60:
			print("Route stopped at %s before %s" % [player.position, goal])
			return false
	return true


func _press_f() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_F
		key.pressed = pressed
		Input.parse_input_event(key)
		await get_tree().process_frame


func _capture(name_value: String) -> void:
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		return
	await get_tree().create_timer(0.20).timeout
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var error := get_viewport().get_texture().get_image().save_jpg(_output.path_join(name_value + ".jpg"), 0.90)
	_check("native capture " + name_value, error == OK)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_failures += 1
	print("%s %s" % ["PASS" if passed else "FAIL", label])
