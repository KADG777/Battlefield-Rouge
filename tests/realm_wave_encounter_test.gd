extends Node
## Depth wave tables, safe spawn pools, multi-wave scheduling and clear gating.
var checks := 0
var failures := 0

func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed: failures += 1
	print("%s %s" % ["PASS" if passed else "FAIL",label])

func frames(count: int) -> void:
	for index in count: await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_check_tables()
	_check_spawn_pools()
	var first_positions := await _check_wrath_multi_wave()
	await _check_wrath_terrace_pursuit()
	await _check_split_depth_budgets()
	await _check_fear_signatures()
	await _check_sloth_depth_zero()
	await _check_determinism(first_positions)
	await _check_legacy_single_wave()
	OS.delay_msec(250)
	print("REALM WAVE ENCOUNTER: %d checks, %d failed" % [checks,failures])
	get_tree().quit(1 if failures else 0)

func _check_tables() -> void:
	var expected := [[[4],[6]],[[5],[5,4]],[[5,4],[6,5]],[[6,5],[6,5,4]]]
	var sloth_expected := [[[5],[7]],[[6],[5,4]],[[5,4],[6,5]],[[6,5],[6,5,4]]]
	var elites := [[[0],[0]],[[0],[0,1]],[[1,0],[1,1]],[[1,1],[1,1,1]]]
	var table_ok := true
	var elite_ok := true
	var signature_ok := true
	for depth in 4:
		for room in 2:
			for realm in [&"fear",&"wrath",&"sorrow",&"sloth"]:
				var encounter := RealmEncounter.new(depth,room,realm)
				var want: Array = sloth_expected[depth][room] if realm == &"sloth" else expected[depth][room]
				if encounter.wave_count() != want.size():
					table_ok = false
				for wave in encounter.wave_count():
					if encounter.wave_size(wave) != want[wave]:
						table_ok = false
					var slots := encounter.wave_slots(wave)
					if slots.size() != want[wave]:
						table_ok = false
					var marked := 0
					for slot in slots:
						if slot.elite:
							marked += 1
							if slot.type != &"regular": elite_ok = false
					if marked != elites[depth][room][wave] or encounter.elite_count(wave) != elites[depth][room][wave]:
						elite_ok = false
					var last: StringName = slots[-1].type
					if wave == 0 and realm == &"fear" and last != &"fear_reaper": signature_ok = false
					if wave == 0 and realm == &"sloth" and last != &"sloth_mire": signature_ok = false
					if wave == 1 and realm == &"fear" and room == 1 and (last == &"fear_reaper") != (depth >= 2): signature_ok = false
					if wave == 1 and realm == &"sloth" and (last == &"sloth_mire") != (depth >= 2): signature_ok = false
					if realm == &"wrath" and room == 1 and wave == 0 and slots[3].variant != 3: signature_ok = false
	check("wave counts match the depth table for all realms",table_ok)
	check("elite quotas mark only regular trailing slots",elite_ok)
	check("signature reapers, mires and the wrath READER follow the spec",signature_ok)
	check("depth four room two totals fifteen enemies",RealmEncounter.new(3,1,&"wrath").total_enemies() == 15)
	check("depth clamps into the authored range",RealmEncounter.new(9,-2,&"fear").wave_count() == RealmEncounter.new(3,0,&"fear").wave_count())

func _check_spawn_pools() -> void:
	var fear := FearRealm.new()
	var fear_points := fear.spawn_points()
	check("fear exposes eight spawn points",fear_points.size() == 8)
	check("fear keeps the four legacy island points first",fear_points.slice(0,4) == [Vector3(-7,0,8),Vector3(7,0,8),Vector3(-7,0,-8),Vector3(7,0,-8)])
	fear.free()
	var wrath := WrathRealm.new()
	var wrath_points := wrath.spawn_points()
	check("wrath exposes nine spawn points",wrath_points.size() == 9)
	check("wrath keeps the five legacy points first",wrath_points.slice(0,5) == [Vector3(-8,0.1,-6),Vector3(8,0.1,-4),Vector3(0,0.1,-12),Vector3(-11,0.1,-12),Vector3(11,0.1,-14)])
	wrath.free()
	var sorrow := SorrowRealm.new()
	var sorrow_points := sorrow.spawn_points()
	check("sorrow exposes nine spawn points",sorrow_points.size() == 9)
	check("sorrow keeps clear basin anchor points first",sorrow_points.slice(0,5) == [Vector3(-8,0.1,3),Vector3(11.5,0.1,-4),Vector3(0,0.1,-12),Vector3(-11,0.1,-12),Vector3(11,0.1,-14)])
	sorrow.free()
	var sloth := SlothRealm.new()
	check("sloth wave pool covers nine court and terrace points",sloth.wave_spawn_points().size() == 9)
	check("sloth guard positions stay authored for style zero",sloth.guard_positions().size() == 5)
	sloth.chamber_style = 1
	check("sloth guard positions stay authored for style one",sloth.guard_positions().size() == 7)
	sloth.free()

func _make_stage(map: String, depth: int, hp: float, damage: float, tempo: float, campaign_mode := true) -> RealmStage:
	var stage := (load(map) as PackedScene).instantiate() as RealmStage
	stage.campaign = campaign_mode
	stage.hp_multiplier = hp
	stage.difficulty_multiplier = damage
	stage.tempo_multiplier = tempo
	stage.configure_run(depth,[],[],-1,[])
	add_child(stage)
	stage.player.set_physics_process(false)
	stage.player.set_process_unhandled_input(false)
	for actor in stage.enemies:
		actor.set_physics_process(false)
	return stage

func _kill(stage: RealmStage, actor: Enemy) -> void:
	actor.health.apply_damage(100000,Hitbox.BodyPart.BODY,stage.player,{"true_damage":true})

func _check_wrath_multi_wave() -> Array[Vector3]:
	var stage := _make_stage("res://maps/realms/wrath_2.tscn",1,1.35,1.15,1.08)
	await frames(4)
	_check_wrath_ramp_sides(stage)
	_check_wrath_rear_paths(stage)
	var events: Array = []
	stage.wave_spawned.connect(func(s: RealmStage, wave: int, total: int) -> void:
		events.append([wave,total])
		for actor in s.enemies: actor.set_physics_process(false))
	var clears: Array = []
	stage.stage_cleared.connect(func(_s: RealmStage) -> void: clears.append(1))
	check("Wrath room two opts into four front guards with all three ordinary roles",stage.is_split_encounter() and stage.enemies.size() == 4
		and (stage.enemies[0] as WrathRealmEnemy).variant == 0 and (stage.enemies[1] as WrathRealmEnemy).variant == 1 and (stage.enemies[2] as WrathRealmEnemy).variant == 2)
	check("Reader is not created in the front court",stage.enemies.all(func(actor: Enemy) -> bool: return (actor as WrathRealmEnemy).variant != WrathRealmEnemy.Variant.READER))
	check("front reports two total batches and nine remaining",stage.current_wave() == 1 and stage.total_waves() == 2 and stage.has_pending_waves() and stage.remaining_encounter_enemies() == 9)
	check("front guards carry realm vector scaling without elites",stage.enemies.all(func(actor: Enemy) -> bool:
		return is_equal_approx(actor.realm_hp_scale,1.35) and is_equal_approx(actor.realm_damage_scale,1.15) and is_equal_approx(actor.realm_tempo_scale,1.08) and not actor.is_elite))
	var threshold := stage.geometry.find_child("RearThreshold",true,false) as Node3D
	check("split geometry supplies the real Player crossing marker",threshold != null)
	if threshold == null:
		stage.queue_free()
		await frames(4)
		return []
	var start := stage.player.global_position
	stage.player.global_position = threshold.global_position + Vector3(0,0.1,-0.25)
	await physics_frames(3)
	check("Player beyond the threshold cannot wake rear enemies before front clear",stage.current_wave() == 1 and stage.enemies.size() == 4)
	stage.player.global_position = start
	_kill(stage,stage.enemies[0])
	await frames(2)
	check("three front survivors do not trigger rear guards",stage.enemies.size() == 4 and stage.current_wave() == 1)
	_kill(stage,stage.enemies[1])
	await frames(3)
	check("two front survivors still cannot trigger a global reinforcement",stage.enemies.size() == 4 and stage.living_enemies() == 2 and stage.current_wave() == 1)
	_kill(stage,stage.enemies[2])
	_kill(stage,stage.enemies[3])
	await frames(3)
	var shutter := stage.geometry.find_child("KilnShutter",true,false) as StaticBody3D
	var door := shutter.get_child(0) as CollisionShape3D if shutter != null else null
	check("front clear opens the actual connector collision",door != null and door.disabled)
	check("front clear awaits physical crossing without an orb or room-clear signal",stage.living_enemies() == 0 and stage.has_pending_waves() and events.is_empty() and clears.is_empty() and not stage.cleared and not stage.orb_pending())
	await frames(2)
	check("HUD preserves the go-to-rear objective",stage.hud._objective.text == stage.objective_text() and stage.hud._objective.text.contains("前往后场"))
	check("actual Player crossing activates the rear court",await _enter_rear(stage))
	check("rear entry closes the connector after the capsule crossed",door != null and not door.disabled)
	check("rear creates five guards and moves the Reader there",stage.enemies.size() == 9 and stage.living_enemies() == 5 and (stage.enemies[4] as WrathRealmEnemy).variant == WrathRealmEnemy.Variant.READER)
	check("wave_spawned reports one-based indices",events == [[2,2]])
	check("no pending batches remain after rear activation",not stage.has_pending_waves() and stage.remaining_encounter_enemies() == 5)
	var elite := stage.enemies[8]
	check("rear budget elites exactly one regular, preserving the Reader",elite.is_elite and not stage.enemies[4].is_elite and not stage.enemies[5].is_elite and not stage.enemies[6].is_elite and not stage.enemies[7].is_elite)
	check("elite shield tracks the scaled maximum",is_equal_approx(elite.health.max_shield,roundf(elite.health.max_health*0.65)) and elite.health.max_health > stage.enemies[5].health.max_health)
	var origin := stage.player.global_position
	var far_ok := true
	var distinct_ok := true
	var positions: Array[Vector3] = []
	var rear_points: Array[Vector3] = stage.geometry.call("split_spawn_points",1)
	var rear_only := true
	for index in range(4,9):
		var point: Vector3 = stage.enemies[index].global_position
		positions.append(point)
		if not rear_points.has(point): rear_only = false
		if Vector2(point.x-origin.x,point.z-origin.z).length() < 10.0: far_ok = false
		for other in positions.slice(0,-1):
			if point.distance_to(other) < 1.2: distinct_ok = false
	check("reinforcements land at least ten meters from the player",far_ok)
	check("reinforcements never share or stack spawn points",distinct_ok)
	check("rear guards use only the rear court's authored dry points",rear_only)
	check("remaining rear guards block the clear gate",not stage.cleared and clears.is_empty() and not is_instance_valid(stage.talent_orb))
	await frames(2)
	check("HUD preserves rear-court objective and accurate remaining count",stage.hud._objective.text == "清理后场敌人 · 剩余 5")
	check("HUD shows a non-blocking rear-engagement toast",stage.hud._wave_notice.visible and stage.hud._wave_notice.text == "后场守卫接战")
	get_tree().paused = true
	var notice_left := stage.hud._wave_notice_left
	await frames(4)
	check("pause freezes the reinforcement toast",stage.hud._wave_notice_left == notice_left)
	get_tree().paused = false
	for index in range(4,9):
		_kill(stage,stage.enemies[index])
	await frames(3)
	check("clearing both courts opens the connector and drops one orb",stage.cleared and clears.size() == 1 and is_instance_valid(stage.talent_orb) and door.disabled and not stage.exit_ready)
	var orb := stage.talent_orb
	stage._check_clear()
	await physics_frames(3)
	check("repeated crossing/clear cannot duplicate room rewards",clears.size() == 1 and stage.talent_orb == orb and stage.enemies.size() == 9 and events == [[2,2]])
	stage.queue_free()
	await frames(4)
	return positions

func _check_wrath_ramp_sides(stage: RealmStage) -> void:
	# Cast from the flat lower path into the space below each sloping surface.
	var sides := [
		[Vector2(-7.15, -21.83), Vector2(-8.01, -22.62)],
		[Vector2(-11.20, -27.46), Vector2(-10.73, -26.40)],
		[Vector2(-8.52, -39.30), Vector2(-7.63, -40.04)],
		[Vector2(-1.99, -42.81), Vector2(-3.10, -42.46)],
	]
	var ramp_body := stage.geometry.get_node_or_null("CrescentRampCollision")
	var space := stage.get_world_3d().direct_space_state
	for index in sides.size():
		var start: Vector2 = sides[index][0]
		var end: Vector2 = sides[index][1]
		var ray := PhysicsRayQueryParameters3D.create(Vector3(start.x, -0.37, start.y),
			Vector3(end.x, -0.37, end.y), CollisionLayers.WORLD)
		ray.hit_back_faces = false
		var hit := space.intersect_ray(ray)
		check("rear ramp side %d blocks entry underneath the slope" % (index + 1),
			ramp_body != null and hit.get("collider") == ramp_body)
		var support := PhysicsRayQueryParameters3D.create(Vector3(end.x, -0.67, end.y),
			Vector3(end.x, -1.0, end.y), CollisionLayers.WORLD)
		check("rear ramp side %d has a stone foundation below the slope" % (index + 1),
			not space.intersect_ray(support).is_empty())
	var lake_ray := PhysicsRayQueryParameters3D.create(Vector3(9.8, -0.5, -31),
		Vector3(13.8, -0.5, -31), CollisionLayers.WORLD)
	var lake_hit := space.intersect_ray(lake_ray).get("collider") as Node
	check("the far side of the lava lake has a solid retaining wall",
		lake_hit != null and lake_hit.name.begins_with("LakeEndRetainingWall"))

func _check_wrath_rear_paths(stage: RealmStage) -> void:
	var nav_map := stage._region.get_navigation_map()
	var low_walkway := Vector3(-9.0, -0.72, -35.0)
	var goal := NavigationServer3D.map_get_closest_point(nav_map, low_walkway)
	var spawns: Array[Vector3] = stage.geometry.call("split_spawn_points", 1)
	for index in spawns.size():
		var start := NavigationServer3D.map_get_closest_point(nav_map, spawns[index])
		var path := NavigationServer3D.map_get_path(nav_map, start, goal, true)
		check("rear guard spawn %d has a complete route to the lower walkway" % (index + 1),
			start.distance_to(spawns[index]) < 1.0 and goal.distance_to(low_walkway) < 0.6
			and path.size() >= 2 and path[-1].distance_to(goal) < 0.2)

func _check_wrath_terrace_pursuit() -> void:
	var stage := _make_stage("res://maps/realms/wrath_2.tscn", 0, 1.0, 1.0, 1.0, false)
	var front_count := stage.enemies.size()
	stage.wave_spawned.connect(func(room: RealmStage, _wave: int, _total: int) -> void:
		for actor in room.enemies:
			actor.set_physics_process(false))
	for actor in stage.enemies:
		_kill(stage, actor)
	await physics_frames(4)
	var rear_started := await _enter_rear(stage)
	var guard: WrathRealmEnemy
	if rear_started:
		for index in range(front_count, stage.enemies.size()):
			var actor := stage.enemies[index] as WrathRealmEnemy
			if actor != null and actor.variant == WrathRealmEnemy.Variant.AGGRESSOR:
				guard = actor
				break
	var reached_low := false
	if guard != null:
		stage.player.health.invulnerable = true
		stage.player.global_position = Vector3(-9.0, -0.62, -35.0)
		stage.player.velocity = Vector3.ZERO
		stage.player.set_physics_process(true)
		await physics_frames(12)
		var rear_spawns: Array[Vector3] = stage.geometry.call("split_spawn_points", 1)
		guard.global_position = rear_spawns[8]
		guard.velocity = Vector3.ZERO
		guard.set_physics_process(true)
		for frame in 180:
			await get_tree().physics_frame
			if guard.is_on_floor() and absf(guard.position.y - stage.player.position.y) < 0.20:
				reached_low = true
				break
	check("a real rear guard walks off the ninth spawn terrace onto the lower floor", reached_low)
	if guard != null:
		await _check_wrath_lake_exit(stage, guard)
	stage.queue_free()
	await frames(4)

func _check_wrath_lake_exit(stage: RealmStage, guard: WrathRealmEnemy) -> void:
	var player := stage.player
	guard.set_physics_process(false)
	player.health.invulnerable = false
	var starting_hp := player.health.health
	player.global_position = Vector3(3.1, -2.18, -31.0)
	player.velocity = Vector3.ZERO
	await physics_frames(8)
	player.aim_at(Vector3(-10.0, player.eye_position().y, -31.0))
	Input.action_press("move_forward")
	var player_escaped := false
	for _frame in 180:
		await get_tree().physics_frame
		if player.global_position.x < -4.6 and player.global_position.y > -0.81 and player.is_on_floor():
			player_escaped = true
			break
	Input.action_release("move_forward")
	check("the player walks out of the western lava bank without jumping", player_escaped)
	check("the lava still deals damage during the escape", player.health.health < starting_hp)
	player.health.invulnerable = true
	guard.global_position = Vector3(0.0, -2.18, -31.0)
	guard.velocity = Vector3.ZERO
	guard.set_physics_process(true)
	var guard_escaped := false
	for _frame in 240:
		await get_tree().physics_frame
		if guard.global_position.y > -0.81 and guard.is_on_floor():
			guard_escaped = true
			break
	check("a rear guard climbs back onto the dry floor after falling into lava", guard_escaped)

func physics_frames(count: int) -> void:
	for index in count: await get_tree().physics_frame

func _enter_rear(stage: RealmStage) -> bool:
	var threshold := stage.geometry.find_child("RearThreshold",true,false) as Node3D
	if threshold == null:
		return false
	stage.player.global_position = threshold.global_position + Vector3(0,0.1,-0.25)
	stage.player.velocity = Vector3.ZERO
	await physics_frames(3)
	return stage.current_wave() >= 2

func _check_split_depth_budgets() -> void:
	for depth in [0,2,3]:
		var stage := _make_stage("res://maps/realms/wrath_2.tscn",depth,1.0+depth*0.25,1.0+depth*0.1,1.0+depth*0.05,depth != 0)
		stage.wave_spawned.connect(func(s: RealmStage,_wave: int,_total: int) -> void:
			for actor in s.enemies: actor.set_physics_process(false))
		await frames(4)
		var front: int = [3,4,5,6][depth]
		var total: int = [6,9,11,15][depth]
		check("split depth %d keeps its precise opening and total count" % depth,stage.enemies.size() == front and stage.remaining_encounter_enemies() == total and stage.total_waves() == (3 if depth == 3 else 2))
		if depth == 0:
			check("direct standalone Wrath2 uses the same 3+3 split",not stage.campaign and stage.is_split_encounter() and stage.living_enemies() == 3)
		for actor in stage.enemies.duplicate(): _kill(stage,actor)
		await frames(3)
		var waiting := stage.living_enemies() == 0 and not stage.cleared and stage.has_pending_waves()
		var entered := await _enter_rear(stage)
		check("split depth %d gates rear until the actual Player crossing" % depth,waiting and entered)
		if depth == 3:
			check("deepest rear initially fields six of nine guards",stage.living_enemies() == 6 and stage.enemies.size() == 12 and stage.has_pending_waves())
			for index in range(front,front+4): _kill(stage,stage.enemies[index])
			await frames(3)
			check("deepest rear cannot overfill when two guards remain",stage.living_enemies() == 2 and stage.enemies.size() == 12 and stage.current_wave() == 2)
		var guard := 0
		var capped := true
		while not stage.cleared and stage.living_enemies() > 0 and guard < 3:
			for actor in stage.enemies.duplicate():
				if not actor.health.is_dead(): _kill(stage,actor)
			await frames(3)
			if stage.living_enemies() > 6: capped = false
			guard += 1
		check("split depth %d preserves its final total and elite quota" % depth,stage.cleared and stage.enemies.size() == total and stage.enemies.filter(func(actor: Enemy) -> bool: return actor.is_elite).size() == depth)
		check("split depth %d never overlaps more than six guards" % depth,capped)
		var source := RealmEncounter.new(depth,1,&"wrath")
		var expected := {}
		for wave in source.wave_count():
			for slot in source.wave_slots(wave):
				var key := "%d:%s" % [slot.variant,slot.elite]
				expected[key] = int(expected.get(key,0)) + 1
		var actual := {}
		for actor in stage.enemies:
			var key := "%d:%s" % [(actor as WrathRealmEnemy).variant,actor.is_elite]
			actual[key] = int(actual.get(key,0)) + 1
		check("split depth %d preserves every authored variant and elite slot" % depth,actual == expected)
		stage.queue_free()
		await frames(4)

func _check_fear_signatures() -> void:
	var stage := _make_stage("res://maps/realms/fear_2.tscn",2,1.85,1.32,1.18)
	await frames(4)
	check("fear wave one embeds the reaper within six total",stage.enemies.size() == 6 and stage.enemies[5] is FearReaper and stage.remaining_encounter_enemies() == 11)
	# 恐惧的精英现在优先落在凝视者身上（它是唯一会放反向操作的单位），
	# 所以不再固定在尾部那只——这一波只要"精英恰好一只、且不是死神"。
	var fear_elites := 0
	for index in 5:
		if stage.enemies[index].is_elite:
			fear_elites += 1
	check("fear wave one has exactly one elite among the regulars, never the reaper",
		fear_elites == 1 and not (stage.enemies[5] as FearReaper).is_elite)
	for index in 4:
		_kill(stage,stage.enemies[index])
	await frames(3)
	check("fear wave two adds a flank reaper within five total",stage.enemies.size() == 11 and stage.enemies[10] is FearReaper and stage.living_enemies() == 7)
	var reapers := 0
	var elites := 0
	for actor in stage.enemies:
		if actor is FearReaper: reapers += 1
		if actor.is_elite: elites += 1
	check("fear room two fields two reapers and two elites overall",reapers == 2 and elites == 2)
	stage.queue_free()
	await frames(4)

func _check_sloth_depth_zero() -> void:
	var stage := _make_stage("res://maps/realms/sloth_1.tscn",0,1.0,1.0,1.0)
	await frames(4)
	check("depth zero sloth keeps a single wave of five with a mire",stage.enemies.size() == 5 and stage.enemies[4] is SlothMire and stage.total_waves() == 1 and not stage.has_pending_waves())
	check("depth zero fields no elites",not stage.enemies[0].is_elite)
	for actor in stage.enemies.duplicate():
		_kill(stage,actor)
	await frames(3)
	check("single-wave depth zero still clears into the orb",stage.cleared and is_instance_valid(stage.talent_orb))
	stage.queue_free()
	await frames(4)

func _check_determinism(expected: Array[Vector3]) -> void:
	var stage := _make_stage("res://maps/realms/wrath_2.tscn",1,1.35,1.15,1.08)
	await frames(4)
	stage.wave_spawned.connect(func(s: RealmStage, _wave: int, _total: int) -> void:
		for actor in s.enemies: actor.set_physics_process(false))
	for actor in stage.enemies.duplicate(): _kill(stage,actor)
	await frames(3)
	var crossed := await _enter_rear(stage)
	var same := crossed and stage.enemies.size() == 9 and expected.size() == 5
	if same:
		for index in 5:
			if stage.enemies[4+index].global_position.distance_to(expected[index]) > 0.001:
				same = false
	check("rear activation replays every authored spawn identically without RNG",same)
	stage.queue_free()
	await frames(4)
	# The highest budget also exercises deterministic far-point selection for
	# the rear-only supplemental batch, not just the fixed first rear markers.
	var first := await _supplement_positions()
	var second := await _supplement_positions()
	check("rear supplemental selection replays identically without RNG",first.size() == 3 and first == second)

func _supplement_positions() -> Array[Vector3]:
	var stage := _make_stage("res://maps/realms/wrath_2.tscn",3,2.5,1.5,1.25)
	stage.wave_spawned.connect(func(s: RealmStage,_wave: int,_total: int) -> void:
		for actor in s.enemies: actor.set_physics_process(false))
	for actor in stage.enemies.duplicate(): _kill(stage,actor)
	await frames(3)
	await _enter_rear(stage)
	for actor in stage.enemies.duplicate():
		if not actor.health.is_dead(): _kill(stage,actor)
	await frames(3)
	var positions: Array[Vector3] = []
	if stage.enemies.size() == 15:
		for index in range(12,15): positions.append(stage.enemies[index].global_position)
	stage.queue_free()
	await frames(4)
	return positions

func _check_legacy_single_wave() -> void:
	var stage := (load("res://maps/realms/wrath_1.tscn") as PackedScene).instantiate() as RealmStage
	add_child(stage)
	stage.player.set_physics_process(false)
	stage.player.set_process_unhandled_input(false)
	for actor in stage.enemies:
		actor.set_physics_process(false)
	await frames(2)
	check("non-opted standalone Wrath1 keeps its three-guard single wave",not stage.is_split_encounter() and stage.enemies.size() == 3 and stage.total_waves() == 1 and not stage.has_pending_waves() and stage.remaining_encounter_enemies() == 3)
	for actor in stage.enemies.duplicate():
		_kill(stage,actor)
	await frames(3)
	check("standalone rooms clear without wave gating",stage.cleared and is_instance_valid(stage.talent_orb))
	stage.queue_free()
	await frames(4)
