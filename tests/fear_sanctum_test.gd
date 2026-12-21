extends Node
var checks := 0
var failures := 0
var output := ""
var finished := 0

func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed: failures += 1
	print("%s %s" % ["PASS" if passed else "FAIL",label])

func frames(count: int) -> void:
	for index in count: await get_tree().physics_frame

func capture(label: String) -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless": return
	await get_tree().create_timer(0.7).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(output)
	check(label+" native capture",get_viewport().get_texture().get_image().save_jpg(output.path_join(label+".jpg"), 0.91) == OK)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = ProjectSettings.globalize_path(arg.trim_prefix("--out="))
	for name in ["fear_1","fear_2","fear_boss"]: await _room(name)
	check("all three production rooms finish",finished == 3)
	OS.delay_msec(250)
	print("FEAR SANCTUM: %d checks, %d failed" % [checks,failures])
	get_tree().quit(1 if failures else 0)

func _room(name: String) -> void:
	var stage := load("res://maps/realms/"+name+".tscn").instantiate() as RealmStage
	add_child(stage)
	var realm := stage.geometry as FearRealm
	var player := stage.player
	player.set_process_unhandled_input(false)
	stage.wave_spawned.connect(_freeze)
	_freeze(stage, 1, stage.total_waves())
	player.health.invulnerable = true
	await frames(5)
	check(name+" the raised exit landing reaches the rear castle wall",
		is_equal_approx(stage.gate.position.y, FearRealm.LANDING_HEIGHT)
		and stage.gate.position.z < -25.0 and realm.has_node("ChancelBackWall"))
	check(name+" uses the authored number of rotating slabs",
		realm.tiles.size() == (2 if realm.broken_crossing else 3))
	var entry := realm.get_node("Entry") as StaticBody3D
	var entry_shape := (entry.get_child(1) as CollisionShape3D).shape as BoxShape3D
	check(name+" the spawn has an eleven metre stable entry platform",
		is_equal_approx(entry_shape.size.z, 11.0) and realm.player_spawn().z > 17.0)
	check(name+" uses the castle lighting and violet depth fog",player.view_camera.environment == realm.sanctum.environment and realm.sanctum.environment.fog_enabled)
	var scenery_bodies := realm.sanctum.scenery.find_children("*","PhysicsBody3D",true,false)
	check(name+" grand scenery contributes no physics or navigation bodies",scenery_bodies.is_empty())
	check(name+" reserves the eclipse well for the boss room",
		realm.sanctum.scenery.has_node("StarlessWell") == stage.boss_room)
	if stage.boss_room:
		_verify_tribunal(realm, player)
	check(name+" bounds static decorative mesh work",realm.sanctum.decor_instances < 220)
	var windows := realm.sanctum.scenery.find_children("Lancet*", "MeshInstance3D", false, false)
	check(name+" has glazed lancets and a rose window built into the castle walls",
		windows.size() == (40 if realm.broken_crossing else 20) and realm.sanctum.scenery.has_node("RoseWindow")
		and realm.sanctum.scenery.has_node("BatchedMasonry"))
	check(name+" the floor and flip slabs share the castle masonry material",
		realm.tiles.all(func(tile: FearFlipTile): return tile.stone_material == realm.sanctum.walk_stone))
	check(name+" six airborne spirits stay outside combat systems",realm.sanctum.ghosts.size() == 6 and realm.sanctum.ghosts.all(func(ghost):return ghost.position.y >= 7 and ghost.find_children("*","CollisionObject3D",true,false).is_empty()))
	var ghost := realm.sanctum.ghosts[0]
	var before := ghost.position
	await frames(86)
	check(name+" spirits patrol through the hall instead of hovering in place",ghost.position.distance_to(before) > 2.5)
	get_tree().paused = true
	before = ghost.position
	await frames(10)
	check(name+" pause freezes spirits",ghost.position.is_equal_approx(before))
	get_tree().paused = false
	var ray := PhysicsRayQueryParameters3D.create(Vector3(15,3,0),Vector3(15,-3,0),CollisionLayers.WORLD)
	check(name+" keeps the abyss outside combat genuinely empty",stage.get_world_3d().direct_space_state.intersect_ray(ray).is_empty())
	player.aim_at(Vector3(0,7.0,-16))
	await capture(name)
	if realm.broken_crossing:
		check("direct crossing entry starts the bell wave", stage.current_wave() == 1
			and stage.total_waves() == 3 and stage.enemies.size() == 5 and stage.enemies[4] is FearReaper)
		player.recover_from_fall(Vector3(-8.35, 1.66, 30.5))
		player.aim_at(Vector3(5, 5.6, 19))
		await capture("fear_2_loft")
		player.recover_from_fall(Vector3(0, 0.08, 14))
		player.aim_at(Vector3(0, 3.2, -10))
		await frames(3)
		await capture("fear_2_crossing")
		if not output.is_empty():
			player.recover_from_fall(Vector3(-8.5, 1.56, 2.6))
			player.aim_at(Vector3(-28, 6.4, 0))
			await capture("organ")
			player.recover_from_fall(Vector3(9.4, 0.08, 3.6))
			player.aim_at(Vector3(27, 1.4, 0))
			await capture("moon")
			player.recover_from_fall(Vector3(-13.0, 0.08, 21.8))
			player.aim_at(Vector3(-22, 4.9, 2))
			await capture("northwest")
			player.recover_from_fall(Vector3(13.2, 0.08, -16.2))
			player.aim_at(Vector3(21, 0.4, -1))
			await capture("southeast")
			player.recover_from_fall(Vector3(-19.0, FearRealm.ORGAN_HEIGHT + 0.06, 5.3))
			player.aim_at(Vector3(-31.6, 6.42, 1))
			await capture("pipes")
			player.recover_from_fall(Vector3(20.0, FearRealm.MOON_HEIGHT + 0.06, 5.8))
			player.aim_at(Vector3(31.6, 2.6, 1))
			await capture("crypt")
		player.recover_from_fall(Vector3(2.1, 0.08, -30.4))
		player.aim_at(Vector3(-1, 5.2, -49.5))
		await frames(3)
		await capture("fear_2_chancel")
	elif not stage.boss_room:
		player.recover_from_fall(Vector3(-3.86,0.08,10.98))
		player.aim_at(Vector3(0,5.8,0))
		await capture("fear_1_iris")
	await _walk_off_entry(name, realm, player)
	await _climb_stairs(name, stage, realm, player)
	if realm.broken_crossing:
		await _verify_choir(stage, realm, player)
		await _verify_broken_crossing(stage, realm, player)
	elif not stage.boss_room:
		# Real body motion along the new ramps, without teleporting onto the balcony.
		for side in [-1,1]:
			player.position = Vector3(side*9,0.1,8.7)
			player.velocity = Vector3.ZERO
			player.rotation.y = 0
			player._pitch = 0
			player._apply_look()
			Input.action_press("move_forward")
			var peak := 0.0
			for tick in 350:
				await get_tree().physics_frame
				peak = maxf(peak,player.position.y)
				if player.position.z < -8: break
			Input.action_release("move_forward")
			print("ROUTE %s side=%d peak=%.3f finish=%s" % [name,side,peak,player.position])
			check(name+" actual Player traverses side %d without jumping" % side,peak > 1.1 and player.position.z < -7 and player.position.y > -1)
		var map := stage._region.get_navigation_map()
		var path := NavigationServer3D.map_get_path(map,Vector3(9,0,8),Vector3(9,1.2,0),true)
		check(name+" AI navigation reaches the upper balcony",path.size() > 1 and Array(path).any(func(point):return point.y > 1))
		check(name+" keeps the compact reliquary layout",realm.chamber_style == 0)
		var ray_to_cover := PhysicsRayQueryParameters3D.create(
			Vector3(5.28, 0.8, 7.0), Vector3(5.28, 0.8, 11.0), CollisionLayers.WORLD)
		var cover := stage.get_world_3d().direct_space_state.intersect_ray(ray_to_cover).get("collider") as Node
		check(name+" a reliquary blocks the actual combat ray", is_instance_valid(cover)
			and cover.name.begins_with("ReliquaryCover") and cover.is_in_group("navigation_geometry"))
	else:
		check("Boss keeps the original combat dais and no balcony obstruction",realm.sanctum.combat.get_child_count() == 0 and is_instance_valid(stage.boss))
		var rose := realm.sanctum.scenery.get_node("RoseWindow") as MeshInstance3D
		var glass := rose.material_override as ShaderMaterial
		check("the moon is occluded during combat", is_zero_approx(glass.get_shader_parameter("reveal")))
		realm.set_deprivation(true)
		await frames(30)
		var part: float = glass.get_shader_parameter("reveal")
		get_tree().paused = true
		await frames(8)
		get_tree().paused = false
		check("pause holds the moving eclipse", part > 0.0 and part < 1.0
			and is_equal_approx(part, glass.get_shader_parameter("reveal")))
		await frames(94)
		check("the full moon appears after deprivation", is_equal_approx(glass.get_shader_parameter("reveal"), 1.0))
		realm.set_deprivation(false)
		await frames(120)
		check("restoring fear restores the eclipse", is_zero_approx(glass.get_shader_parameter("reveal")))
	await _verify_ceiling_enclosure(name, stage, player)
	stage.queue_free()
	await frames(3)
	finished += 1


func _verify_tribunal(realm: FearRealm, player: Player) -> void:
	var hall := realm.sanctum
	var statues := hall.scenery.find_children("JudgeMantle*", "MeshInstance3D", false, false)
	check("two judges flank the stairs outside the playable width",
		statues.size() == 2 and statues[0].position.x * statues[1].position.x < 0
		and statues.all(func(node): return absf(node.position.x) > FearRealm.STAIR_WIDTH * 0.5 + 2.0))
	check("two apparitions stay below the bridges and have no hitboxes",
		hall.abyss_ghosts.size() == 2 and hall.abyss_ghosts.all(func(node):
			return node.position.y < -1.0 and node.find_children("*", "CollisionObject3D", true, false).is_empty()))
	var space := realm.get_world_3d().direct_space_state
	for anchor: Vector3 in FearOculus.BLINK_ANCHORS:
		var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			anchor + Vector3.UP, anchor + Vector3.DOWN, CollisionLayers.WORLD))
		var view := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			player.eye_position(), anchor + Vector3.UP * 5.3, CollisionLayers.WORLD))
		check("blink point %s has solid footing and an unobstructed view from entry" % anchor,
			not ground.is_empty() and ground.collider.get_meta("walkable_surface", false) and view.is_empty())


func _freeze(stage: RealmStage, _wave: int, _total: int) -> void:
	for actor in stage.enemies:
		actor.set_physics_process(false)
		actor.collision_layer = CollisionLayers.NONE


func _verify_choir(stage: RealmStage, realm: FearRealm, player: Player) -> void:
	var map := stage._region.get_navigation_map()
	var physics := stage.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.40
	capsule.height = 1.94
	query.shape = capsule
	query.collision_mask = CollisionLayers.WORLD
	for wave in 3:
		var points := realm.crossing_points(wave)
		if wave == 1:
			for side: float in [-1,1]:
				points.append_array(realm.crossing_points(wave,side*FearRealm.TRANSEPT_LANE))
		for point in points:
			query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * 1.02)
			var path := NavigationServer3D.map_get_path(map, point, realm.player_spawn(), true)
			var floor_hit := physics.intersect_ray(PhysicsRayQueryParameters3D.create(
				point + Vector3.UP * 0.1, point + Vector3.DOWN * 0.18, CollisionLayers.WORLD))
			check("clear and connected choir spawn %s" % point, not floor_hit.is_empty()
				and floor_hit.collider.get_meta("walkable_surface", false) and physics.intersect_shape(query).is_empty()
				and path.size() > 1 and path[0].distance_to(point) < 0.8
				and path[-1].distance_to(realm.player_spawn()) < 0.8)
	for loft: Vector3 in [Vector3(-10, 1.6, 29.2), Vector3(11, 2.1, -23.4)]:
		player.recover_from_fall(Vector3(loft.x, 0.08, loft.z + 10))
		await frames(6)
		player.aim_at(Vector3(loft.x, player.eye_position().y, loft.z - 12))
		Input.action_press("move_forward")
		var peak := 0.0
		for tick in 380:
			await get_tree().physics_frame
			peak = maxf(peak, player.position.y)
			if player.position.z < loft.z - 9.3: break
		Input.action_release("move_forward")
		check("cross raised gallery %s without jumping" % loft, peak > loft.y - 0.1
			and player.position.z < loft.z - 9.2 and player.position.y > -0.1)
	for side: float in [-1,1]:
		var x := side * FearRealm.TRANSEPT_LANE
		var start := 38.0 if side < 0 else 21.8
		var end := -17.5 if side < 0 else -31.5
		var y := FearRealm.ORGAN_HEIGHT if side < 0 else FearRealm.MOON_HEIGHT
		player.recover_from_fall(Vector3(x,0.08,start))
		await frames(6)
		player.aim_at(Vector3(x,player.eye_position().y,end))
		var crossed := false
		var safe := true
		Input.action_press("move_forward")
		for tick in 1100:
			await get_tree().physics_frame
			var pos := player.position
			if absf(pos.x-x) > 0.45 or pos.y < minf(y,0.0)-0.3:
				safe = false
				break
			if absf(pos.z-FearRealm.HALL_CENTER_Z) < 0.35:
				crossed = absf(pos.y-y) < 0.14
			if pos.z <= end: break
		Input.action_release("move_forward")
		check("walk the entire outer route at x=%s across both slopes, end %s" % [x,player.position],
			safe and crossed and player.position.z <= end and absf(player.position.y) < 0.14)
		var cover_z := -1.58 if side < 0 else 1.15
		var ray := PhysicsRayQueryParameters3D.create(Vector3(x,y+1.3,cover_z),
			Vector3(side*29,y+1.3,cover_z),CollisionLayers.WORLD)
		var cover := physics.intersect_ray(ray).get("collider") as Node
		check("wing screen blocks line of sight at x=%s" % x,
			cover != null and cover.name.begins_with("TranseptScreen"))


func _verify_broken_crossing(stage: RealmStage, realm: FearRealm, player: Player) -> void:
	var physics := stage.get_world_3d().direct_space_state
	check("the short central break is an actual gap with stone landing lips",
		physics.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 1, 0),
			Vector3(0, -5, 0), CollisionLayers.WORLD)).is_empty()
		and not physics.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 1, -1),
			Vector3(0, -2, -1), CollisionLayers.WORLD)).is_empty())
	var spirits := realm.sanctum.abyss_ghosts
	check("three airborne spirits populate the opening beneath the bridge",
		spirits.size() == 3 and spirits.all(func(ghost: Node3D) -> bool:
			return ghost.position.y < -2.1 and ghost.find_children("*", "CollisionObject3D", true, false).is_empty()))
	var before := spirits[0].position
	await frames(44)
	check("spirits in the abyss patrol freely", spirits[0].position.distance_to(before) > 0.75)
	for actor in stage.enemies:
		actor.collision_layer = CollisionLayers.NONE
	var nav := stage._region.get_navigation_map()
	var path := NavigationServer3D.map_get_path(nav, Vector3(0, 0, 10.2), Vector3(0, 0, -10.2), true)
	check("the front and rear navigate around the gap and rotating slabs",
		path.size() > 2 and path[-1].z < -9.9
		and Array(path).any(func(point: Vector3) -> bool: return absf(point.x) > 7.0)
		and realm.tiles.all(func(tile: FearFlipTile) -> bool: return not tile.is_in_group("navigation_geometry")))
	for x in [FearRealm.WEST_GALLERY_X, FearRealm.EAST_BRIDGE_X]:
		player.recover_from_fall(Vector3(x, 0.08, 8.30))
		await frames(6)
		player.aim_at(Vector3(x, player.eye_position().y, -13))
		Input.action_press("move_forward")
		var peak := 0.0
		for tick in 270:
			await frames(1)
			peak = maxf(peak, player.position.y)
			if player.position.z < -8.25: break
		Input.action_release("move_forward")
		check("the Player walks crossing x=%.2f without jumping" % x,
			player.position.z < -8 and player.position.y > -0.10
			and (peak > 1.36 if x < 0 else peak < 0.23))
	var cover := physics.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(11.0, 1.24, 2.1),
		Vector3(11.0, 1.24, -2.1), CollisionLayers.WORLD)).get("collider") as Node
	check("the eastern reliquary blocks a real combat ray", is_instance_valid(cover) and cover.name == "LowBridgeReliquary")
	player.recover_from_fall(Vector3(FearRealm.WEST_GALLERY_X, 1.54, 1.32))
	player.aim_at(Vector3(0.5, -1.2, -0.25))
	await capture("02-west-gallery")
	player.recover_from_fall(Vector3(0.0, 0.08, 1.23))
	player.aim_at(Vector3(0.2, -3.5, -0.12))
	await capture("03-ghosts-under-the-break")
	var hp := player.health.health
	player.aim_at(Vector3(0, player.eye_position().y, -4))
	await frames(6)
	Input.action_press("move_forward")
	Input.action_press("jump")
	await frames(2)
	Input.action_release("jump")
	for tick in 58:
		await frames(1)
		if player.position.z < -1.1: break
	Input.action_release("move_forward")
	await frames(38)
	check("one normal jump crosses the short break and lands safely",
		player.position.z < -0.8 and player.position.y > -0.1 and is_equal_approx(player.health.health, hp))
	player.recover_from_fall(Vector3(0, 0.08, 1.65))
	player.aim_at(Vector3(0, player.eye_position().y, -4))
	await frames(14)
	Input.action_press("move_forward")
	for tick in 60:
		await frames(1)
		if player.position.z < 0.34: break
	Input.action_release("move_forward")
	for tick in 180:
		await frames(1)
		if player.health.health < hp: break
	check("walking over the fixed break costs 30 HP and returns the player to solid stone",
		is_equal_approx(player.health.health, hp - 30.0) and player.position.y >= -0.10
		and player.position.z > FearRealm.SHORTCUT_GAP_HALF)
	hp = player.health.health
	player.recover_from_fall(Vector3(1.13, 0.08, 8.3))
	player.aim_at(Vector3(1.13, player.eye_position().y, 4.6))
	await frames(5)
	Input.action_press("move_forward")
	for tick in 85:
		await frames(1)
		if realm.tiles[0].elapsed >= 0.0: break
	Input.action_release("move_forward")
	check("stepping far enough onto the bridge slab starts its warning", realm.tiles[0].warning.visible)
	for tick in 220:
		await frames(1)
		if player.health.health < hp: break
	check("waiting on the slab drops the player and restores them at a cost of 30 HP",
		is_equal_approx(player.health.health, hp - 30.0) and player.position.z >= 6.9)


func _walk_off_entry(name: String, realm: FearRealm, player: Player) -> void:
	player.recover_from_fall(realm.player_spawn() + Vector3.UP * 0.06)
	player.aim_at(Vector3(0, player.eye_position().y, 8))
	await frames(15)
	var hp := player.health.health
	Input.action_press("move_right")
	for tick in 185:
		await get_tree().physics_frame
		if player.health.health < hp:
			break
	Input.action_release("move_right")
	check(name+" a real fall from the entry costs 30 HP and returns to the bridge",
		is_equal_approx(player.health.health, hp - 30.0) and absf(player.position.x) <= 4.5
		and player.position.y > -0.15)


func _climb_stairs(name: String, stage: RealmStage, realm: FearRealm, player: Player) -> void:
	var shift := FearRealm.REAR_EXTENSION if realm.broken_crossing else 0.0
	player.recover_from_fall(Vector3(0, 0.08, -11.5 - shift))
	player.aim_at(Vector3(0, player.eye_position().y, -26.0 - shift))
	await frames(5)
	Input.action_press("move_forward")
	for tick in 340:
		await get_tree().physics_frame
		if player.position.z < -25.5 - shift:
			break
	Input.action_release("move_forward")
	check(name+" Player climbs the eighteen steps to the raised landing without jumping",
		player.position.z < -25.5 - shift and player.position.y > FearRealm.LANDING_HEIGHT - 0.05)
	var stair_ground := stage.get_world_3d().direct_space_state
	var central_stairs := true
	for x: float in [-4.8, 4.8]:
		var center_ray := PhysicsRayQueryParameters3D.create(Vector3(x, 5.5, -18.5 - shift),
			Vector3(x, -2.0, -18.5 - shift), CollisionLayers.WORLD)
		var edge_x := signf(x) * 7.5
		var void_ray := PhysicsRayQueryParameters3D.create(Vector3(edge_x, 5.5, -18.5 - shift),
			Vector3(edge_x, -2.0, -18.5 - shift), CollisionLayers.WORLD)
		central_stairs = central_stairs and stair_ground.intersect_ray(center_ray).get("collider") == realm.get_node("ExitSlope")
		central_stairs = central_stairs and stair_ground.intersect_ray(void_ray).is_empty()
	check(name+" central stairs are physically supported with exposed void on both sides", central_stairs)
	var path := NavigationServer3D.map_get_path(stage._region.get_navigation_map(),
		Vector3(0, 0, -11.5 - shift), realm.exit_position() + Vector3.FORWARD, true)
	check(name+" rear stairs connect the bridge and landing in the AI navigation mesh",
		path.size() > 1 and path[-1].y > FearRealm.LANDING_HEIGHT - 0.22 and path[-1].z < -26.2 - shift)


func _verify_ceiling_enclosure(name: String, stage: RealmStage, player: Player) -> void:
	var physics := stage.get_world_3d().direct_space_state
	var ceiling_sealed := true
	var long_hall := (stage.geometry as FearRealm).broken_crossing
	var front := 29.5 if long_hall else 0.0
	var rear := FearRealm.REAR_EXTENSION if long_hall else 0.0
	for z: float in [22.0 + front, 0.0, -27.0 - rear]:
		for x: float in [-16.0, -8.0, 0.0, 8.0, 16.0]:
			var hit := physics.intersect_ray(PhysicsRayQueryParameters3D.create(
				Vector3(x, 5.0, z), Vector3(x, 26.0, z), CollisionLayers.WORLD))
			var body := hit.get("collider") as Node
			if not is_instance_valid(body) or not body.name.begins_with("NaveVaultCeiling") \
					or body.is_in_group("navigation_geometry"):
				ceiling_sealed = false
				break
	check(name + " vaulted ceiling seals the nave without polluting navigation", ceiling_sealed)
	var front_gable := physics.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(0.0, 21.0, 21.0 + front), Vector3(0.0, 21.0, 26.0 + front), CollisionLayers.WORLD))
	var back_gable := physics.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(0.0, 21.0, -26.0 - rear), Vector3(0.0, 21.0, -31.0 - rear), CollisionLayers.WORLD))
	check(name + " front and rear gable peaks seal up to the vault ridge",
		front_gable.get("collider") != null and front_gable.get("collider").name == "ChancelFrontWall"
		and back_gable.get("collider") != null and back_gable.get("collider").name == "ChancelBackWall")
	player.recover_from_fall(Vector3(0.0, 18.0, -3.0))
	player.apply_external_impulse(Vector3.UP, 28.0, 0.6)
	var highest_y := player.position.y
	for tick in 36:
		await get_tree().physics_frame
		highest_y = maxf(highest_y, player.position.y)
	check(name + " ceiling blocks upward launch so Player stays inside the hall", highest_y < 21.5)
