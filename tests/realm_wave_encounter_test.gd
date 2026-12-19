extends Node
## Depth wave tables, safe spawn pools, multi-wave scheduling and clear gating.
var checks := 0
var failures := 0
var proof_dir := ""

func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed: failures += 1
	print("%s %s" % ["PASS" if passed else "FAIL",label])

func frames(count: int) -> void:
	for index in count: await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof-dir="):
			proof_dir = arg.trim_prefix("--proof-dir=")
	_check_tables()
	_check_spawn_pools()
	var first_positions := await _check_wrath_multi_wave()
	await _check_fear_signatures()
	await _check_sloth_depth_zero()
	await _check_sloth_counterweight_waves()
	await _check_sorrow_courts()
	await _check_determinism(first_positions)
	await _check_wrath_high_depths()
	await _check_direct_wrath_entry()
	await _check_wrath_terraces()
	await _check_wrath_trench_combat()
	OS.delay_msec(250)
	print("REALM WAVE ENCOUNTER: %d checks, %d failed" % [checks,failures])
	get_tree().quit(1 if failures else 0)

func _check_tables() -> void:
	var expected := [[[5],[5,4,4]],[[4,4],[5,4,4]],[[5,4],[5,5,4]],[[5,5],[5,5,5]]]
	var sloth_expected := [[[5],[4,4,5]],[[5,3],[5,4,5]],[[5,4],[5,4,6]],[[5,4],[6,5,6]]]
	var elites := [[[0],[0,0]],[[0,1],[1,1]],[[1,1],[1,1]],[[1,1],[1,1,1]]]
	var table_ok := true
	var elite_ok := true
	var signature_ok := true
	for depth in 4:
		for room in 2:
			for realm in [&"fear",&"wrath",&"sorrow",&"sloth"]:
				var encounter := RealmEncounter.new(depth,room,realm)
				var want: Array = sloth_expected[depth][room] if realm == &"sloth" else expected[depth][room]
				if realm == &"wrath":
					want = ([[6,6],[8,9],[9,10],[9,11]] if room == 0 else [[6,6,6],[7,7,8],[8,8,10],[10,11,11]])[depth]
				if realm == &"sorrow":
					want = ([[4,4],[4,4],[5,4],[5,5]] if room == 0 else [[4,4,4],[4,4,4],[5,4,4],[5,4,4]])[depth]
				if encounter.wave_count() != want.size():
					table_ok = false
				for wave in mini(encounter.wave_count(),want.size()):
					if encounter.wave_size(wave) != want[wave]:
						table_ok = false
					var slots := encounter.wave_slots(wave)
					if slots.size() != want[wave]:
						table_ok = false
					if realm == &"sorrow":
						for role in 4:
							if slots[role].variant != role:
								table_ok = false
					var marked := 0
					for slot in slots:
						if slot.elite:
							marked += 1
							if slot.type != &"regular": elite_ok = false
					var quotas: Array = elites[depth][1 if realm == &"wrath" else room]
					var quota: int = quotas[wave] if wave < quotas.size() else 0
					if marked != quota or encounter.elite_count(wave) != quota:
						elite_ok = false
					var last: StringName = slots[-1].type
					if wave == 0 and realm == &"fear" and last != &"fear_reaper": signature_ok = false
					if realm == &"sloth":
						var charge_mages := slots.filter(func(slot: Dictionary) -> bool:
							return slot.type == &"sloth_charge_mage").size()
						if charge_mages != (1 if wave == 0 else 0):
							signature_ok = false
						var expects_husk: bool = room == 1 or want[0] >= 5
						if wave == 0 and (last != &"sloth_charge_mage" or (slots[-2].type == &"sloth_mire") != expects_husk):
							signature_ok = false
					if wave == 1 and realm == &"fear" and room == 1 and (last == &"fear_reaper") != (depth >= 2): signature_ok = false
					if wave == 1 and realm == &"sloth" and (last == &"sloth_mire") != (depth >= 2): signature_ok = false
					if realm == &"wrath" and wave == 0 and slots[3].variant != 3: signature_ok = false
	check("wave counts match the depth table for all realms",table_ok)
	check("elite quotas mark only regular trailing slots",elite_ok)
	check("signature reapers, mires and the wrath READER follow the spec",signature_ok)
	check("depth four Wrath room two totals thirty-two enemies",RealmEncounter.new(3,1,&"wrath").total_enemies() == 32)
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

func _make_stage(map: String, depth: int, hp: float, damage: float, tempo: float) -> RealmStage:
	var stage := (load(map) as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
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

func _wait_for_clear_orb(stage: RealmStage) -> void:
	var deadline := get_tree().create_timer(1.0, true, false, true)
	while not stage.orb_pending() and deadline.time_left > 0.0:
		await get_tree().process_frame

func _check_sorrow_courts() -> void:
	for room in [1, 2]:
		var stage := _make_stage("res://maps/realms/sorrow_%d.tscn" % room, 0, 1.0, 1.0, 1.0)
		var court := stage.geometry as SorrowRealm
		stage.wave_spawned.connect(func(s: RealmStage, _wave: int, _total: int) -> void:
			for actor in s.enemies:
				actor.set_physics_process(false))
		await frames(5)
		check("Sorrow %d opens with all four roles" % room,
			stage.living_enemies() == 4 and stage.total_waves() == room + 1)
		var lamp := stage.enemies[2] as SorrowRealmEnemy
		var mourner := stage.enemies[3] as SorrowRealmEnemy
		check("old ranged mourner opens before the lantern and retains the covered face",
			mourner.action_left < lamp.action_left and mourner.visual.regalia == null
			and mourner.visual.find_child("CoveringHands",true,false) != null and lamp.visual.regalia != null)
		if room == 1:
			for actor in stage.enemies:
				_kill(stage, actor)
				var visual := (actor as SorrowRealmEnemy).visual
				check("Sorrow role %d keeps the original crystal shatter" % visual.kind,
					visual.shatter is SorrowShatter and visual.shatter.fragments.size() == 56
					and not visual.model.visible and not visual._outfit.visible)
			await frames(5)
			check("empty court asks for movement without opening a reward",
				stage.awaiting_court_advance() and not stage.orb_pending() and stage.current_wave() == 1)
		for wave in range(1, room + 1):
			var line := court.court_wave_threshold(wave)
			stage.player.position = Vector3(0, 1, line + 0.25)
			for tick in 3: await get_tree().physics_frame
			check("no early court wave", stage.current_wave() == wave)
			stage.player.position.z = line - 0.25
			for tick in 3: await get_tree().physics_frame
			var expected := 4 * (wave + 1) if room == 2 else 4
			check("crossing advances once, retaining survivors", stage.current_wave() == wave + 1
				and stage.living_enemies() == expected and _distinct_spawn_positions(stage.enemies))
			stage.player.position.z = line + 0.5
			await get_tree().physics_frame
			stage.player.position.z = line - 0.5
			await get_tree().physics_frame
			check("recrossing never duplicates a wave", stage.living_enemies() == expected)
		for actor in stage.enemies:
			if not actor.health.is_dead():
				_kill(stage, actor)
		await _wait_for_clear_orb(stage)
		check("the last court wave unlocks the orb", stage.cleared and stage.orb_pending())
		stage.queue_free()
		await frames(5)


func _check_wrath_multi_wave() -> Array[Vector3]:
	var stage := _make_stage("res://maps/realms/wrath_1.tscn",1,1.35,1.15,1.08)
	await frames(4)
	var events: Array = []
	stage.wave_spawned.connect(func(s: RealmStage, wave: int, total: int) -> void:
		events.append([wave,total])
		for actor in s.enemies: actor.set_physics_process(false))
	var clears: Array = []
	stage.stage_cleared.connect(func(_s: RealmStage) -> void: clears.append(1))
	check("wave one spawns eight enemies with the READER mixed in",stage.enemies.size() == 8 and (stage.enemies[3] as WrathRealmEnemy).variant == WrathRealmEnemy.Variant.READER)
	check("wave one reports two total waves and seventeen remaining",stage.current_wave() == 1 and stage.total_waves() == 2 and stage.has_pending_waves() and stage.remaining_encounter_enemies() == 17)
	check("wave one carries realm vector scaling without elites",is_equal_approx(stage.enemies[0].realm_hp_scale,1.35) and is_equal_approx(stage.enemies[0].realm_damage_scale,1.15) and is_equal_approx(stage.enemies[0].realm_tempo_scale,1.08) and not stage.enemies[0].is_elite)
	var kiln := stage.geometry as WrathRealm
	var floor_shape := kiln.get_node("WalkableKiln").get_child(0) as CollisionShape3D
	check("first room inherits the 52 by 64 meter split kiln", (floor_shape.shape as BoxShape3D).size == Vector3(52,1.2,64))
	var entry := stage.player.global_position + Vector3.UP * 1.55
	var rear_hidden := kiln.deep_kiln_spawn_points().all(func(point: Vector3) -> bool:
		return _ray_hit(stage, entry, point + Vector3.UP * 1.35) != null)
	check("the entry has no direct shot to any deep kiln spawn",rear_hidden)
	check("the entry can see a front guard",stage.enemies.any(func(actor: Enemy) -> bool:
		return _ray_hit(stage, entry, actor.global_position + Vector3.UP * 1.35) == null))
	check("above the furnace core both parts share the same open space",
		_ray_hit(stage, Vector3(0,5.5,8), Vector3(0,5.5,-18)) == null)
	var front := stage.enemies[0] as WrathRealmEnemy
	var start := front.global_position
	front.set_physics_process(true)
	for i in 30: await get_tree().physics_frame
	front.set_physics_process(false)
	check("front guard actively approaches before the rear section is reached",front.global_position.distance_to(start) > 0.5
		and stage.enemies.size() == 8)
	await _capture(stage,"01-entrance",Vector3(0,2.0,25.0),Vector3(0,2.5,-8.8))
	await _capture(stage,"02-overview",Vector3(7,57,11),Vector3(0,0,-1))
	await _capture(stage,"04-workyard",Vector3(0,8.4,25.5),Vector3(0,0,3.5),78.0)
	await _capture(stage,"05-transfer-ramp",Vector3(-13.15,2.7,19.5),Vector3(-13.1,1.15,6.2))
	await _capture(stage,"06-slag-deck",Vector3(9.4,2.5,18.4),Vector3(14.0,1.15,12.5))
	for index in 8: _kill(stage,stage.enemies[index])
	await frames(3)
	check("front clearance keeps the reward locked until the deep kiln is cleared",
		stage.current_wave() == 1 and stage.living_enemies() == 0 and not stage.cleared and not stage.exit_ready
		and stage.hud._objective.text == "绕过炉芯进入深炉区")
	var west_open := await _walk_lane(stage, -1.0)
	check("the player capsule can walk the full west lane without a jump",west_open)
	await frames(3)
	check("crossing the west lane threshold triggers nine rear guards",stage.enemies.size() == 17
		and stage.living_enemies() == 9 and stage.current_wave() == 2)
	check("wave_spawned reports one-based indices",events == [[2,2]])
	check("no pending waves remain after the last wave",not stage.has_pending_waves() and stage.remaining_encounter_enemies() == 9)
	var elite := stage.enemies[16]
	check("the wave two quota elites exactly one regular",elite.is_elite
		and stage.enemies.slice(8,16).all(func(actor: Enemy) -> bool: return not actor.is_elite))
	check("elite shield tracks the scaled maximum",is_equal_approx(elite.health.max_shield,roundf(elite.health.max_health*0.65)) and elite.health.max_health > stage.enemies[8].health.max_health)
	var origin := stage.player.global_position
	var far_ok := true
	var distinct_ok := true
	var positions: Array[Vector3] = []
	var rear_only := true
	for index in range(8,17):
		var point: Vector3 = stage.enemies[index].global_position
		positions.append(point)
		rear_only = rear_only and kiln.is_inside_deep_kiln(point)
		if Vector2(point.x-origin.x,point.z-origin.z).length() < 10.0: far_ok = false
		for other in positions.slice(0,-1):
			if point.distance_to(other) < 1.2: distinct_ok = false
	check("reinforcements land at least ten meters from the player",far_ok)
	check("reinforcements never share or stack spawn points",distinct_ok)
	check("all rear reinforcements land behind the divider", rear_only)
	check("pending reinforcements block the clear gate",not stage.cleared and clears.is_empty() and not is_instance_valid(stage.talent_orb))
	var nav := stage._region.get_navigation_map()
	var path := NavigationServer3D.map_get_path(nav, positions[0], Vector3(0,0.1,8), true)
	check("baked navigation detours around the furnace core",path.size() > 2
		and path[-1].distance_to(Vector3(0,0.1,8)) < 1.0
		and Array(path).any(func(point: Vector3) -> bool: return absf(point.x) > 6.8))
	await frames(2)
	check("hud objective shows the wave counter",stage.hud._objective.text == "第 2/2 波 · 剩余 9")
	check("hud shows a non-blocking reinforcement toast",stage.hud._wave_notice.visible and stage.hud._wave_notice.text == "增援抵达 · 第 2/2 波")
	get_tree().paused = true
	var notice_left := stage.hud._wave_notice_left
	await frames(4)
	check("pause freezes the reinforcement toast",stage.hud._wave_notice_left == notice_left)
	get_tree().paused = false
	await _capture(stage,"03-deep-kiln",Vector3(-13.8,2.4,-24.5),Vector3(9,1.4,-23))
	for index in range(8,17):
		_kill(stage,stage.enemies[index])
	await _wait_for_clear_orb(stage)
	check("clearing every wave drops one orb and holds the gate for selection",
		stage.cleared and clears.size() == 1 and stage.orb_pending() and not stage.exit_ready)
	stage.queue_free()
	await frames(4)
	return positions

func _check_fear_signatures() -> void:
	var stage := _make_stage("res://maps/realms/fear_2.tscn",2,1.85,1.32,1.18)
	await frames(4)
	check("fear wave one embeds the reaper within five total",stage.enemies.size() == 5 and stage.enemies[4] is FearReaper and stage.remaining_encounter_enemies() == 14)
	# 恐惧的精英现在优先落在凝视者身上（它是唯一会放反向操作的单位），
	# 所以不再固定在尾部那只——这一波只要"精英恰好一只、且不是死神"。
	var fear_elites := 0
	for index in 4:
		if stage.enemies[index].is_elite:
			fear_elites += 1
	check("fear wave one has exactly one elite among the regulars, never the reaper",
		fear_elites == 1 and not (stage.enemies[4] as FearReaper).is_elite)
	for index in 3:
		_kill(stage,stage.enemies[index])
	await frames(3)
	check("two survivors wait for the crossing",stage.current_wave() == 1)
	stage.player.position = Vector3(0,0.1,18)
	await frames(3)
	check("fear wave two adds a flank reaper within five total",stage.enemies.size() == 10 and stage.enemies[9] is FearReaper and stage.living_enemies() == 7)
	for z in [22,18,-12]:
		stage.player.position = Vector3(0,0.1,z)
		await frames(3)
	check("backtracking and re-entry do not repeat bridge spawns",stage.enemies.size() == 10)
	stage.player.position = Vector3(0,0.1,-14.5)
	await frames(3)
	check("rear crossing triggers the final wave while seven still live",
		stage.current_wave() == 3 and stage.enemies.size() == 14 and not stage.has_pending_waves())
	var reapers := 0
	var elites := 0
	for actor in stage.enemies:
		if actor is FearReaper: reapers += 1
		if actor.is_elite: elites += 1
	check("fear room two fields two reapers and two elites overall",reapers == 2 and elites == 2)
	stage.queue_free()
	await frames(4)
	for side: float in [-1,1]:
		stage = _make_stage("res://maps/realms/fear_2.tscn",2,1.85,1.32,1.18)
		await frames(4)
		var x := side*FearRealm.TRANSEPT_LANE
		stage.player.position = Vector3(x,0.1,18)
		await frames(3)
		var in_wing := stage.current_wave() == 2 and stage.enemies.size() == 10
		for actor in stage.enemies.slice(5):
			in_wing = in_wing and actor.position.x*side >= 16.0 and absf(actor.position.z) < 8.0
		check("five reinforcements follow the chosen outer route at x=%s" % x,in_wing)
		stage.player.position = Vector3(x,0.1,21)
		await frames(3)
		stage.player.position = Vector3(-x,0.1,18)
		await frames(3)
		check("changing sides never doubles the middle wave",stage.enemies.size() == 10)
		stage.player.position = Vector3(-x,0.1,-16)
		await frames(3)
		check("outer return reaches wave three with both earlier waves alive",
			stage.current_wave() == 3 and stage.enemies.size() == 14 and not stage.has_pending_waves())
		stage.queue_free()
		await frames(4)

func _check_sloth_depth_zero() -> void:
	var stage := _make_stage("res://maps/realms/sloth_1.tscn",0,1.0,1.0,1.0)
	await frames(4)
	check("depth zero Sloth opens with three guardians, mire husk, and charge mage",
		stage.enemies.size() == 5 and stage.enemies[3] is SlothMire and stage.enemies[4] is SlothChargeMage
		and stage.total_waves() == 1 and not stage.has_pending_waves())
	check("depth zero fields no elites",not stage.enemies[0].is_elite)
	for actor in stage.enemies.duplicate():
		_kill(stage,actor)
	await _wait_for_clear_orb(stage)
	check("single-wave depth zero still clears into the orb",stage.cleared and is_instance_valid(stage.talent_orb))
	stage.queue_free()
	await frames(4)

func _check_sloth_counterweight_waves() -> void:
	var stage := (load("res://maps/realms/sloth_2.tscn") as PackedScene).instantiate() as RealmStage
	add_child(stage)
	stage.player.set_physics_process(false)
	stage.player.set_process_unhandled_input(false)
	stage.wave_spawned.connect(func(s: RealmStage, _wave: int, _total: int) -> void:
		for actor in s.enemies:
			actor.set_physics_process(false))
	for actor in stage.enemies:
		actor.set_physics_process(false)
	await frames(4)
	check("long court opens with four enemies and nine pending across two lines",
		stage.living_enemies() == 4 and stage.total_waves() == 3
		and stage.enemies[2] is SlothMire and stage.enemies[3] is SlothChargeMage
		and stage.current_wave() == 1 and stage.remaining_encounter_enemies() == 13)
	var yard := stage.geometry as SlothRealm
	var nav := stage._region.get_navigation_map()
	var points := yard.wave_spawn_points() + yard.middle_spawn_points() + yard.rear_spawn_points()
	points.append_array([yard.charge_mage_spawn(), yard.exit_position(),
		Vector3(-21,2.25,23), Vector3(21,2.25,-23), Vector3(21,1.25,21), Vector3(-21,1.25,-21)])
	var clear := true
	for point: Vector3 in points:
		var path := NavigationServer3D.map_get_path(nav, yard.player_spawn(), point, true)
		var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.25, point + Vector3.DOWN * 0.25, CollisionLayers.WORLD)
		if path.is_empty() or path[-1].distance_to(point) > 0.75 or stage.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			print("Unreachable yard position ", point)
			clear = false
	check("front, middle and rear guards, galleries and gate share walkable ground", clear)
	for actor in stage.enemies.slice(0, 2):
		_kill(stage, actor)
	await frames(4)
	check("two survivors no longer release the middle wave before the line",
		stage.current_wave() == 1 and stage.living_enemies() == 2 and not stage.exit_ready)
	for actor in stage.enemies.slice(2):
		_kill(stage, actor)
	await frames(5)
	check("empty forecourt points to the next line without releasing the reward",
		stage.current_wave() == 1 and stage.awaiting_yard_advance() and not stage.exit_ready
		and not stage.orb_pending() and stage.hud._objective.text.contains("配重庭"))
	stage.player.set_physics_process(true)
	check("walking across the west gallery reaches the repair court",
		await _walk_ramp(stage.player, -20.8, 40.0, 7.0, 2.25))
	stage.player.set_physics_process(false)
	await frames(3)
	var arriving := stage.enemies.slice(4)
	check("the west gallery crosses the same line and releases four distinct guards",
		stage.current_wave() == 2 and stage.living_enemies() == 4 and arriving.size() == 4
		and arriving.all(func(enemy: Enemy) -> bool: return yard.middle_spawn_points().has(enemy.position))
		and _distinct_spawn_positions(arriving))
	stage.player.position = Vector3(0, 0.1, 24)
	await frames(3)
	stage.player.position = Vector3(8, 0.1, -15.95)
	await frames(3)
	check("recrossing cannot repeat a wave or open the door",
		stage.current_wave() == 2 and stage.enemies.size() == 8 and not stage.exit_ready and not stage.orb_pending())
	stage.player.position = Vector3(8, 0.1, -16.1)
	await frames(4)
	var rear := stage.enemies.slice(8)
	check("the last line activates the rear court while the middle guards are alive",
		stage.current_wave() == 3 and stage.living_enemies() == 9 and rear.size() == 5
		and rear.all(func(enemy: Enemy) -> bool: return yard.rear_spawn_points().has(enemy.position))
		and _distinct_spawn_positions(rear) and not stage.has_pending_waves())
	stage.player.set_physics_process(true)
	check("the east gallery continues down to the door court",
		await _walk_ramp(stage.player, 20.8, -7.0, -40.0, 2.25))
	stage.player.set_physics_process(false)
	for actor in rear:
		_kill(stage, actor)
	await frames(4)
	check("bypassed guards still block the orb", not stage.cleared and not stage.orb_pending())
	for actor in arriving:
		_kill(stage, actor)
	await _wait_for_clear_orb(stage)
	check("clearing all three groups awards the usual talent orb",
		stage.cleared and stage.orb_pending() and not stage.has_pending_waves())
	stage.queue_free()
	await frames(4)


func _check_determinism(expected: Array[Vector3]) -> void:
	var stage := _make_stage("res://maps/realms/wrath_1.tscn",1,1.35,1.15,1.08)
	await frames(4)
	stage.wave_spawned.connect(func(s: RealmStage, _wave: int, _total: int) -> void:
		for actor in s.enemies: actor.set_physics_process(false))
	await _walk_lane(stage, -1.0)
	await frames(3)
	var same := stage.enemies.size() == 17 and expected.size() == 9
	if same:
		for index in 9:
			if stage.enemies[8+index].global_position.distance_to(expected[index]) > 0.001:
				same = false
	check("reinforcement selection replays identically without RNG",same)
	stage.queue_free()
	await frames(4)

func _check_direct_wrath_entry() -> void:
	var stage := (load("res://maps/realms/wrath_1.tscn") as PackedScene).instantiate() as RealmStage
	add_child(stage)
	stage.player.set_physics_process(false)
	stage.player.set_process_unhandled_input(false)
	for actor in stage.enemies:
		actor.set_physics_process(false)
	await frames(2)
	check("direct Wrath room entry uses the six-plus-six encounter",stage.enemies.size() == 6
		and stage.total_waves() == 2 and stage.remaining_encounter_enemies() == 12)
	stage.wave_spawned.connect(func(s: RealmStage, _wave: int, _total: int) -> void:
		for actor in s.enemies: actor.set_physics_process(false))
	var east_open := await _walk_lane(stage, 1.0)
	await get_tree().physics_frame
	check("the player capsule can walk the east lane with the front guards still alive",east_open
		and stage.enemies.size() == 12 and stage.living_enemies() == 12)
	await _check_deep_kiln_shield_pursuit(stage)
	for actor in stage.enemies.duplicate():
		_kill(stage,actor)
	await _wait_for_clear_orb(stage)
	check("direct entry grants the reward after both groups clear",stage.cleared and is_instance_valid(stage.talent_orb))
	if is_instance_valid(stage.talent_orb):
		stage.talent_orb.set_collision_enabled(false)
	await _check_workyard(stage)
	stage.queue_free()
	await frames(4)


func _check_deep_kiln_shield_pursuit(stage: RealmStage) -> void:
	var shield := stage.enemies[7] as WrathRealmEnemy
	check("the deep wave has a live accumulator", is_instance_valid(shield)
		and shield.variant == WrathRealmEnemy.Variant.ACCUMULATOR)
	if not is_instance_valid(shield):
		return
	for example in [
		[Vector3(-4, 0.1, -16), Vector3(0, 0.1, -22.8), "furnace stack"],
		[Vector3(-8.1, 0.1, -24.6), Vector3(-8, 0.1, -18.35), "deep kiln cover"],
	]:
		var start: Vector3 = example[0]
		stage.player.position = example[1]
		shield.position = start
		shield.velocity = Vector3.ZERO
		shield.attack_left = 0.0
		shield.pressure = 0.0
		await get_tree().physics_frame
		var target := stage.player.global_position + Vector3.UP * 0.4
		check("the %s blocks the accumulator inside its standoff range" % example[2],
			start.distance_to(stage.player.global_position) < 8.0 and not shield._line_clear(target, 0.4))
		shield.set_physics_process(true)
		for tick in 480:
			await get_tree().physics_frame
			if shield._line_clear(target, 0.4):
				break
		shield.set_physics_process(false)
		check("the deep accumulator moves around the %s and regains sight" % example[2],
			shield.position.distance_to(start) > 0.5 and shield._line_clear(target, 0.4))
	var clear_start := Vector3(-4, 0.1, -16)
	stage.player.position = Vector3(-4, 0.1, -22.8)
	shield.position = clear_start
	shield.velocity = Vector3.ZERO
	shield.set_physics_process(true)
	for tick in 30:
		await get_tree().physics_frame
	shield.set_physics_process(false)
	check("a visible nearby player still makes the accumulator hold its ground",
		shield._line_clear(stage.player.global_position + Vector3.UP * 0.4, 0.4)
		and Vector2(shield.position.x - clear_start.x, shield.position.z - clear_start.z).length() < 0.05)


func _check_wrath_high_depths() -> void:
	var depth_three := _make_stage("res://maps/realms/wrath_1.tscn",2,1.35,1.15,1.08)
	await frames(4)
	var kiln := depth_three.geometry as WrathRealm
	var nav := depth_three._region.get_navigation_map()
	var added_points := kiln.spawn_points().slice(6) + kiln.deep_kiln_spawn_points().slice(12)
	check("all six added spawn points sit on walkable floor",
		added_points.size() == 6 and added_points.all(func(point: Vector3) -> bool:
			return (NavigationServer3D.map_get_closest_point(nav, point).distance_to(point) < 0.4
				and _ray_hit(depth_three, point + Vector3.UP, point - Vector3.UP) == kiln.get_node("WalkableKiln"))))
	depth_three.wave_spawned.connect(func(s: RealmStage, _wave: int, _total: int) -> void:
		for actor in s.enemies: actor.set_physics_process(false))
	var east_open := await _walk_lane(depth_three, 1.0)
	await frames(3)
	check("depth three can field the largest wave with front guards still alive",
		east_open and depth_three.current_wave() == 2 and depth_three.living_enemies() == 19
		and _distinct_spawn_positions(depth_three.enemies.slice(9)))
	depth_three.queue_free()
	await frames(4)

	var depth_four := _make_stage("res://maps/realms/wrath_1.tscn",3,1.35,1.15,1.08)
	await frames(4)
	depth_four.wave_spawned.connect(func(s: RealmStage, _wave: int, _total: int) -> void:
		for actor in s.enemies: actor.set_physics_process(false))
	var west_open := await _walk_lane(depth_four, -1.0)
	await frames(3)
	check("depth four of the first room fields two waves and twenty total",
		west_open and depth_four.current_wave() == 2 and depth_four.living_enemies() == 20
		and not depth_four.has_pending_waves() and _distinct_spawn_positions(depth_four.enemies.slice(9)))
	depth_four.queue_free()
	await frames(4)


func _check_wrath_terraces() -> void:
	var stage := _make_stage("res://maps/realms/wrath_2.tscn",3,1.35,1.15,1.08)
	await frames(4)
	var kiln := stage.geometry as WrathRealm
	var nav := stage._region.get_navigation_map()
	var player := stage.player
	var events: Array[int] = []
	stage.wave_spawned.connect(func(s: RealmStage, wave: int, _total: int) -> void:
		events.append(wave)
		for actor in s.enemies:
			actor.set_physics_process(false))
	check("Terraces run three waves with 32 guards on depth four",
		kiln.furnace_terraces and stage.total_waves() == 3 and stage.living_enemies() == 10
		and stage.remaining_encounter_enemies() == 32)
	var route_targets := [Vector3(-14,2.1,-8.0), Vector3(8,0,-8.5), Vector3(7,2.2,-31)]
	var nav_ok := true
	for point: Vector3 in route_targets:
		var path := NavigationServer3D.map_get_path(nav, kiln.player_spawn(), point, true)
		nav_ok = nav_ok and not path.is_empty() and path[-1].distance_to(point) < 0.65
	check("navigation connects the high bridge, dry causeway and raised furnace",nav_ok)
	var spawn_ok := true
	for wave in 3:
		for point: Vector3 in (kiln.spawn_points() if wave == 0 else kiln.encounter_wave_points(wave)):
			var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP*0.4,point - Vector3.UP*0.4,CollisionLayers.WORLD)
			var hit := stage.get_world_3d().direct_space_state.intersect_ray(query)
			var elevation_ok := not hit.is_empty() and absf(hit.position.y - point.y) < 0.17
			if not elevation_ok or NavigationServer3D.map_get_closest_point(nav,point).distance_to(point) > 0.65:
				print("Terrace spawn is blocked or off the navigation mesh: ",point)
				spawn_ok = false
	check("all three spawn pools are supported and navigable",spawn_ok)
	await _capture(stage,"07-terraces-entrance",Vector3(0,2.0,46.4),Vector3(-8.0,5.4,14.0),75.0)
	await _capture(stage,"08-terraces-overview",Vector3(-12,70,41),Vector3(0,0,-5),76.0)
	player.position = Vector3(8,0.1,12.4)
	await frames(4)
	check("the second wave waits for the channel boundary",
		stage.current_wave() == 1 and stage.living_enemies() == 10 and events.is_empty())
	player.position = Vector3(8,0.1,8.3)
	await frames(4)
	check("channel entry spawns eleven guards while all ten front guards are alive",
		events == [2] and stage.living_enemies() == 21 and _distinct_spawn_positions(stage.enemies.slice(10)))
	player.position = Vector3(8,0.1,12.4)
	await frames(4)
	player.position = Vector3(8,0.1,8.3)
	await frames(4)
	check("crossing the channel boundary again cannot duplicate reinforcements",events == [2] and stage.enemies.size() == 21)
	await _capture(stage,"09-slag-channel",Vector3(8,3.0,3.0),Vector3(-6.5,0.45,-10.6),70.0)
	player.set_physics_process(true)
	check("the player can climb and descend the transfer bridge beside a guard",await _walk_ramp(player,-15.1,11.2,-23,2.1))
	await frames(4)
	check("crossing to the throat starts the last wave with both previous waves alive",
		events == [2,3] and stage.living_enemies() == 32
		and _distinct_spawn_positions(stage.enemies.slice(21)))
	var dry_hp := player.health.health
	check("the player can cross the channel on the low causeway without taking damage",
		await _walk_ramp(player,9.2,-3.5,-12.0,0.0) and is_equal_approx(player.health.health,dry_hp))
	player.position = Vector3(-3.0,-0.53,-7.15)
	player.velocity = Vector3.ZERO
	await frames(20)
	check("the recessed slag channel deals twelve damage on contact",
		is_equal_approx(player.health.health,dry_hp-12.0) and player.health.last_damage_context.get("tag") == &"lava")
	kiln.set_deprivation(true)
	await frames(50)
	var terraces := kiln.get_node("FurnaceTerraces")
	var fittings = terraces._fittings
	var pours := terraces.get_node("SlagPours")
	var firebox := terraces.get_node("DeepFirebox") as MeshInstance3D
	var fire := firebox.material_override as ShaderMaterial
	check("the three slag outlets and the deep firebox are purely visual",
		pours.get_child_count() == 6 and pours.find_children("*", "CollisionObject3D", true, false).is_empty()
		and firebox.find_children("*", "CollisionObject3D", true, false).is_empty())
	check("deprivation freezes the pours and extinguishes the recessed firebox",
		not pours.is_processing() and is_zero_approx(fire.get_shader_parameter("heat")))
	check("cooled stacks stop venting ash", not fittings.plumes.visible)
	check("rain of embers and damage stop when the slag cools",is_equal_approx(player.health.health,dry_hp-12.0)
		and not (kiln.get_node("FurnaceTerraces") as Node3D)._sparks[0].emitting)
	kiln.set_deprivation(false)
	check("reignition restores the stack plumes", fittings.plumes.visible)
	check("reignition restarts the pours and furnace",
		pours.is_processing() and is_equal_approx(fire.get_shader_parameter("heat"), 1.0))
	player.set_physics_process(false)
	player.position = Vector3(8,0.1,-22.7)
	await frames(4)
	check("returning to the throat keeps exactly three waves",events == [2,3] and stage.enemies.size() == 32)
	await _capture(stage,"10-furnace-throat",Vector3(15,3.6,-27),Vector3(-1,7.0,-51.0),72.0)
	for actor in stage.enemies.slice(1):
		_kill(stage,actor)
	await frames(4)
	check("a surviving front guard still keeps the reward locked",
		stage.living_enemies() == 1 and not stage.cleared and not stage.orb_pending())
	player.aim_at(player.eye_position() + Vector3.FORWARD * 8.0)
	_kill(stage,stage.enemies[0])
	await _wait_for_clear_orb(stage)
	check("clearing all remaining guards creates a talent reward",stage.cleared and stage.orb_pending() and not stage.has_pending_waves())
	var orb_position := stage.talent_orb.position if stage.orb_pending() else Vector3.ZERO
	check("the reward appears ahead of the player while the gate stays at the far end",
		orb_position.z < player.position.z and orb_position.distance_to(player.position) < 5.0
		and is_equal_approx(stage._exit_anchor.z, -49.5))
	stage.queue_free()
	await frames(4)


func _check_wrath_trench_combat() -> void:
	var stage := _make_stage("res://maps/realms/wrath_2.tscn",2,1.0,1.0,1.0)
	await frames(4)
	var player := stage.player
	var piercer := stage.enemies[0] as WrathRealmEnemy
	var shield := stage.enemies[1] as WrathRealmEnemy
	var runner := stage.enemies[2] as WrathRealmEnemy
	var reader := stage.enemies[3] as WrathRealmEnemy
	player.position = Vector3(-3,0.10,-14.5)
	piercer.position = Vector3(-3,0.05,-4.7)
	piercer.attack_phase = WrathRealmEnemy.Attack.RUSH
	piercer.attack_left = 1.60
	piercer.locked_direction = Vector3.FORWARD
	piercer.set_physics_process(true)
	for tick in 26:
		await get_tree().physics_frame
	piercer.set_physics_process(false)
	check("a live Piercer rush stays on the bank and ends when it reaches the lip",
		piercer.position.z > -6.0 and piercer.position.y > -0.18
		and piercer.attack_phase == WrathRealmEnemy.Attack.RECOVER)

	shield.position = Vector3(19.0,0.06,-5.08)
	shield.apply_impact(Vector3.FORWARD,19.0,0.32)
	shield.set_physics_process(true)
	for tick in 40:
		await get_tree().physics_frame
		if shield.health.is_dead():
			break
	shield.set_physics_process(false)
	check("a real knockback pushes an Accumulator into the slag channel for a lava trap kill",
		shield.health.is_dead()
		and shield.health.last_damage_context.get("tag") == &"lava_trap"
		and shield.health.last_damage_context.get("source") == player)

	reader.position = Vector3(-3,0.05,-5.1)
	seed(773)
	player.position = reader.position + Vector3.RIGHT * (8.0 if randf() < 0.5 else -8.0)
	seed(773)
	reader.elite_affix = &"blink"
	var blinked := reader.try_elite_blink()
	reader.elite_affix = &""
	check("the elite blink rejects the channel and takes the dry side",
		blinked and reader.position.z > -5.0 and reader.position.y > -0.18)

	var victim := stage.enemies[4] as WrathRealmEnemy
	victim.position = Vector3(-3, -0.61, -8.5)
	for tick in 12:
		await get_tree().physics_frame
		if victim.health.is_dead():
			break
	check("an enemy placed in the molten slag channel dies immediately to the lava trap",
		victim.health.is_dead() and victim.health.last_damage_context.get("tag") == &"lava_trap")

	player.position = Vector3(8.4,0.1,-17.5)
	runner.position = Vector3(8.4,0.08,-3.2)
	runner.set_physics_process(true)
	for tick in 185:
		await get_tree().physics_frame
		if runner.position.z < -11.8:
			break
	runner.set_physics_process(false)
	check("a live guard pursues the player across the open dry causeway",
		runner.position.z < -11.8 and runner.position.y >= -0.12)

	# 桥侧斜坡外的守卫应绕行坡口上桥，且不会卡死或高频原地左右抽搐。
	player.position = Vector3(-14.0, 2.1, -5.0)
	runner.position = Vector3(-22.0, 0.08, -15.0)
	runner.velocity = Vector3.ZERO
	runner.attack_phase = WrathRealmEnemy.Attack.APPROACH
	runner.set_physics_process(true)
	var flips := 0
	var last_v := Vector2.ZERO
	for tick in 420:
		await get_tree().physics_frame
		var v := Vector2(runner.velocity.x, runner.velocity.z)
		if v.length() > 0.1 and last_v.length() > 0.1 and v.normalized().dot(last_v.normalized()) < 0.0:
			flips += 1
		last_v = v
		if runner.position.y >= 1.5 and runner.position.distance_to(player.position) < 4.5:
			break
	runner.set_physics_process(false)
	check("a flank guard routes around the bridge ramp onto the raised deck without twitching",
		runner.position.y >= 1.5 and flips == 0)

	stage.queue_free()
	await frames(4)


func _distinct_spawn_positions(actors: Array[Enemy]) -> bool:
	for index in actors.size():
		for other in range(index):
			if actors[index].global_position.distance_to(actors[other].global_position) < 1.2:
				return false
	return true


func _check_workyard(stage: RealmStage) -> void:
	var player := stage.player
	player.set_physics_process(true)
	check("normal movement can cross the west transfer ramp in both directions",
		await _walk_ramp(player, -13.0, 18.5, -3.5, 1.35)
		and await _walk_ramp(player, -13.0, -3.5, 18.5, 1.35))
	check("normal movement can cross the inner edge of the east deck in both directions",
		await _walk_ramp(player, 12.15, 20.5, 6.25, 0.65)
		and await _walk_ramp(player, 12.15, 6.25, 20.5, 0.65))
	player.set_physics_process(false)
	var nav := stage._region.get_navigation_map()
	var west_top := Vector3(-13, 1.35, 7)
	var east_top := Vector3(12.15, 0.65, 14)
	var west_path := NavigationServer3D.map_get_path(nav, Vector3(-13, 0, 18.5), west_top, true)
	var east_path := NavigationServer3D.map_get_path(nav, Vector3(12.15, 0, 20.5), east_top, true)
	check("navigation reaches both raised decks",
		west_path.size() >= 2 and west_path[-1].distance_to(west_top) < 0.50
		and east_path.size() >= 2 and east_path[-1].distance_to(east_top) < 0.50)
	var kiln := stage.geometry as WrathRealm
	var fire := kiln.get_node("KilnWorkyard/BrazierFire") as Node3D
	var lights := fire.get_children().filter(func(node: Node) -> bool: return node is OmniLight3D)
	kiln.set_deprivation(true)
	check("deprivation extinguishes workyard flames and lights", not fire.is_visible_in_tree())
	kiln.set_deprivation(false)
	check("workyard returns with seven fires and five shadowless lights", fire.is_visible_in_tree()
		and lights.size() == 5 and fire.get_child_count() - lights.size() == 14
		and lights.all(func(light: OmniLight3D) -> bool: return not light.shadow_enabled))


func _walk_ramp(player: Player, x: float, start_z: float, end_z: float, height: float) -> bool:
	player.position = Vector3(x, 0.05, start_z)
	player.velocity = Vector3.ZERO
	player.aim_at(Vector3(x, player.eye_position().y, end_z))
	var peak := 0.0
	var direction := signf(end_z - start_z)
	for tick in ceili(absf(end_z-start_z) * 24.0 + 80.0):
		Input.action_press("move_forward")
		await get_tree().physics_frame
		peak = maxf(peak, player.position.y)
		if (player.position.z - end_z) * direction >= 0.0:
			break
	Input.action_release("move_forward")
	var walked := (absf(player.position.z - end_z) < 0.3 and absf(peak - height) < 0.13
		and player.position.y < 0.18 and player.is_on_floor())
	if not walked:
		print("Ramp stopped at %s, end z %.2f, peak %.2f, grounded %s" % [player.position,end_z,peak,player.is_on_floor()])
	return walked


func _walk_lane(stage: RealmStage, side: float) -> bool:
	# The real capsule sweeps each segment against the room's collision geometry.
	for target: Vector3 in [Vector3(side * 17.5, 0.1, 22), Vector3(side * 17.5, 0.1, -14)]:
		while stage.player.position.distance_to(target) > 0.001:
			await get_tree().physics_frame
			var step := stage.player.position.move_toward(target, 0.45) - stage.player.position
			var collision := stage.player.move_and_collide(step)
			if collision != null:
				print("Lane sweep stopped at %s against %s" % [stage.player.position, collision.get_collider()])
				return false
	return true


func _ray_hit(stage: RealmStage, from: Vector3, to: Vector3) -> Object:
	var ray := PhysicsRayQueryParameters3D.create(from, to, CollisionLayers.WORLD)
	return stage.get_world_3d().direct_space_state.intersect_ray(ray).get("collider")


func _capture(stage: RealmStage, label: String, from: Vector3, to: Vector3, fov := 68.0) -> void:
	if proof_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.position = from
	camera.fov = fov
	camera.look_at(to)
	camera.make_current()
	await frames(8)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(proof_dir)
	var result := get_viewport().get_texture().get_image().save_png(proof_dir.path_join(label + ".png"))
	check("capture " + label, result == OK)
	camera.queue_free()
	await frames(2)
