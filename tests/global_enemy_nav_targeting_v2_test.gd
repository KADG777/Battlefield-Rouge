extends Node
## Cross-realm headless regression suite for Route 1 V2:
## 1) Unified NavMesh bake baseline + group obstacle pursuit across all 8 realm maps
## 2) Strict ranged engagement range caps (no 34m blind sniping) + advance-into-range firing
## 3) Reachability checks, unreachable elevated perch handling, wall/ledge guards,
##    elevated Sorrow resurface, and dynamic FearFlipTile NavMesh rebaking.

const EIGHT_MAPS := [
	"res://maps/realms/sloth_1.tscn",
	"res://maps/realms/sloth_2.tscn",
	"res://maps/realms/wrath_1.tscn",
	"res://maps/realms/wrath_2.tscn",
	"res://maps/realms/fear_1.tscn",
	"res://maps/realms/fear_2.tscn",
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
	await _run_eight_realm_maps()
	await _run_ranged_caps_and_advance()
	await _run_reachability_perch_and_guards()
	await _run_dynamic_flip_tile_rebake()
	get_tree().paused = false
	await _frames(3)
	OS.delay_msec(150)
	print("GLOBAL ENEMY NAV & TARGETING V2: %d checks, %d failed" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _freeze_player(player: Player) -> void:
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	if is_instance_valid(player.dash):
		player.dash.set_physics_process(false)
	player.stats.set_modifier(&"test_no_shield", {Stats.MAX_SHIELD: {"mul": 0.0}})
	player.health.max_health = 50000.0
	player.health.health = 50000.0


func _run_eight_realm_maps() -> void:
	for path: String in EIGHT_MAPS:
		var stage := load(path).instantiate() as RealmStage
		add_child(stage)
		await _frames(4)
		var label := path.get_file()
		var nav_mesh := stage._region.navigation_mesh if is_instance_valid(stage._region) else null
		var nav_map := stage._region.get_navigation_map() if is_instance_valid(stage._region) else RID()
		var nav_ok := nav_mesh != null \
			and is_equal_approx(nav_mesh.agent_radius, GroundLocomotion3D.STANDARD_AGENT_RADIUS) \
			and is_equal_approx(nav_mesh.cell_size, GroundLocomotion3D.STANDARD_CELL_SIZE) \
			and is_equal_approx(nav_mesh.cell_height, GroundLocomotion3D.STANDARD_CELL_HEIGHT) \
			and is_equal_approx(nav_mesh.agent_max_climb, GroundLocomotion3D.STANDARD_AGENT_MAX_CLIMB) \
			and is_equal_approx(nav_mesh.agent_max_slope, GroundLocomotion3D.STANDARD_AGENT_MAX_SLOPE) \
			and nav_mesh.region_min_size >= 2.0 \
			and nav_map.is_valid() \
			and NavigationServer3D.map_get_iteration_id(nav_map) > 0
		var nav_links := stage.get_navigation_links()
		var links_bound := nav_links.size() >= 2
		for link in nav_links:
			if not is_instance_valid(link) or link.get_navigation_map() != nav_map:
				links_bound = false
		_check("%s NavMesh bake baseline unified and active" % label, nav_ok and links_bound,
			"r=%.2f cell=%.2f/%.2f climb=%.2f slope=%.1f min_reg=%.1f iter=%d links=%d" % [
				nav_mesh.agent_radius if nav_mesh else -1.0,
				nav_mesh.cell_size if nav_mesh else -1.0,
				nav_mesh.cell_height if nav_mesh else -1.0,
				nav_mesh.agent_max_climb if nav_mesh else -1.0,
				nav_mesh.agent_max_slope if nav_mesh else -1.0,
				nav_mesh.region_min_size if nav_mesh else -1.0,
				NavigationServer3D.map_get_iteration_id(nav_map) if nav_map.is_valid() else 0,
				nav_links.size(),
			])
		_freeze_player(stage.player)
		# Keep wave 0 active as a real multi-enemy group pursuing the player.
		var tracked: Array[Dictionary] = []
		for actor in stage.enemies:
			if not is_instance_valid(actor) or actor.health.is_dead():
				continue
			if actor.run_speed <= 0.1:
				continue
			tracked.append({
				"actor": actor,
				"start": actor.global_position,
				"start_dist": _flat_dist(actor.global_position, stage.player.global_position),
				"min_dist": _flat_dist(actor.global_position, stage.player.global_position),
				"max_travel": 0.0,
				"fell": false,
			})
		for _tick in 220:
			await _frames(1)
			for entry: Dictionary in tracked:
				var actor: Enemy = entry["actor"]
				if not is_instance_valid(actor) or actor.health.is_dead() or actor.global_position.y < -1.0:
					entry["fell"] = true
					continue
				var pos := actor.global_position
				var dist := _flat_dist(pos, stage.player.global_position)
				entry["min_dist"] = minf(float(entry["min_dist"]), dist)
				entry["max_travel"] = maxf(float(entry["max_travel"]), _flat_dist(pos, entry["start"]))
		var bad: Array[String] = []
		for entry: Dictionary in tracked:
			var actor: Enemy = entry["actor"]
			var fell: bool = entry["fell"]
			var start_d: float = entry["start_dist"]
			var min_d: float = entry["min_dist"]
			var travel: float = entry["max_travel"]
			var reach_goal := maxf(actor.engage_range + 1.0, 4.0) if is_instance_valid(actor) else 4.0
			var progressed := min_d <= reach_goal or (start_d - min_d) >= 1.2 or travel >= 1.8
			if fell or not progressed:
				var scr := actor.get_script() as Script if is_instance_valid(actor) else null
				var nm: String = String(scr.get_global_name()) if scr != null else "Enemy"
				bad.append("%s(fell=%s start=%.1f min=%.1f travel=%.1f)" % [nm, fell, start_d, min_d, travel])
		_check("%s group pursuit: %d mobile enemies advance with zero falls/stalls" % [label, tracked.size()],
			not tracked.is_empty() and bad.is_empty(), ", ".join(bad))
		stage.queue_free()
		await _frames(3)


func _build_flat_arena(half_x := 14.0, half_z := 24.0) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = CollisionLayers.WORLD
	floor_body.collision_mask = CollisionLayers.NONE
	floor_body.add_to_group("navigation_geometry")
	floor_body.set_meta("walkable_surface", true)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(half_x * 2.0, 0.4, half_z * 2.0)
	col.shape = box
	col.position = Vector3(0.0, -0.2, 0.0)
	floor_body.add_child(col)
	root.add_child(floor_body)

	var region := NavigationRegion3D.new()
	var nav := NavigationMesh.new()
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nav.geometry_source_group_name = "navigation_geometry"
	nav.agent_radius = 0.5
	nav.agent_height = 2.0
	nav.agent_max_climb = 0.50
	nav.agent_max_slope = 46.0
	nav.cell_size = 0.25
	nav.cell_height = 0.25
	nav.region_min_size = 2.0
	region.navigation_mesh = nav
	root.add_child(region)
	region.bake_navigation_mesh(false)

	var player := preload("res://actors/player/player.tscn").instantiate() as Player
	player.position = Vector3(0.0, 0.05, -17.0)
	root.add_child(player)
	_freeze_player(player)
	await _frames(3)
	return {"root": root, "region": region, "player": player}


func _run_ranged_caps_and_advance() -> void:
	var arena := await _build_flat_arena(14.0, 24.0)
	var root: Node3D = arena["root"]
	var player: Player = arena["player"]

	# 1) SlothChargeMage: 34m no charge + advances; 14m charges & launches
	player.position = Vector3(0.0, 0.05, -17.0)
	var mage := preload("res://actors/enemy/sloth/sloth_charge_mage.tscn").instantiate() as SlothChargeMage
	mage.position = Vector3(0.0, 0.05, 17.0)
	root.add_child(mage)
	mage.setup(player, [])
	await _frames(90)
	var mage_far_dist := _flat_dist(mage.global_position, player.global_position)
	_check("SlothChargeMage at 34m does not charge/fire and advances toward player",
		is_zero_approx(mage.charge_elapsed) and not mage.released and mage_far_dist < 32.0,
		"charge=%.2f rel=%s dist=%.2f" % [mage.charge_elapsed, mage.released, mage_far_dist])
	player.position = mage.global_position + Vector3(0.0, 0.0, -14.0)
	await _frames(90)
	_check("SlothChargeMage inside 20m stops and charges normally",
		mage.charge_elapsed > 1.0 and not mage.released,
		"charge=%.2f" % mage.charge_elapsed)
	mage.queue_free()
	await _frames(2)

	# 2) SlothEnemy (Lingerer): 34m no cast + advances; 14m casts
	player.position = Vector3(0.0, 0.05, -17.0)
	var lingerer := preload("res://actors/enemy/sloth/sloth_enemy.tscn").instantiate() as SlothEnemy
	lingerer.kind = SlothEnemy.Kind.LINGERER
	lingerer.realm_encounter = true
	lingerer.position = Vector3(0.0, 0.05, 17.0)
	root.add_child(lingerer)
	lingerer.setup(player, [])
	lingerer.cooldown_left = 0.0
	await _frames(75)
	var ling_dist := _flat_dist(lingerer.global_position, player.global_position)
	_check("SlothEnemy Lingerer at 34m does not cast and advances",
		not is_instance_valid(lingerer.active_attack) and ling_dist < 32.0,
		"dist=%.2f" % ling_dist)
	player.position = lingerer.global_position + Vector3(0.0, 0.0, -14.0)
	await _frames(45)
	_check("SlothEnemy Lingerer casts once inside 20m",
		is_instance_valid(lingerer.active_attack) or lingerer.cooldown_left > 0.5)
	lingerer.queue_free()
	await _frames(2)

	# 3) SlothRealmEnemy (Laggard): 34m no volley + advances; 14m fires
	player.position = Vector3(0.0, 0.05, -17.0)
	var laggard := preload("res://actors/enemy/sloth/sloth_realm_enemy.tscn").instantiate() as SlothRealmEnemy
	laggard.variant = SlothRealmEnemy.Variant.LAGGARD
	laggard.opening_delay = 0.0
	laggard.position = Vector3(0.0, 0.05, 17.0)
	root.add_child(laggard)
	laggard.setup(player, [])
	await _frames(75)
	var lag_dist := _flat_dist(laggard.global_position, player.global_position)
	_check("SlothRealmEnemy Laggard at 34m does not fire and advances",
		laggard.shots_fired == 0 and laggard.cast_left <= 0.0 and lag_dist < 32.5,
		"shots=%d cast=%.2f dist=%.2f" % [laggard.shots_fired, laggard.cast_left, lag_dist])
	player.position = laggard.global_position + Vector3(0.0, 0.0, -14.0)
	await _frames(30)
	_check("SlothRealmEnemy Laggard starts volley inside 20m",
		laggard.cast_left > 0.0 or laggard.shots_fired > 0)
	laggard.queue_free()
	await _frames(2)

	# 4) SlothRealmEnemy (Retreater) near ledge edge: safe retreat without falling or sniping at 30m
	player.position = Vector3(0.0, 0.05, -7.0)
	var retreater := preload("res://actors/enemy/sloth/sloth_realm_enemy.tscn").instantiate() as SlothRealmEnemy
	retreater.variant = SlothRealmEnemy.Variant.RETREATER
	retreater.opening_delay = 0.0
	retreater.position = Vector3(0.0, 0.05, 23.1)
	root.add_child(retreater)
	retreater.setup(player, [])
	retreater.retreat_left = 1.2
	retreater.cooldown_left = 0.0
	await _frames(75)
	_check("SlothRealmEnemy Retreater near edge stays on platform and refuses 30m retaliation",
		retreater.global_position.y > -0.3 and retreater.shots_fired == 0,
		"pos=%s shots=%d" % [retreater.global_position, retreater.shots_fired])
	retreater.queue_free()
	await _frames(2)

	# 5) SlothMire: 34m no cast + advances; 14m casts
	player.position = Vector3(0.0, 0.05, -17.0)
	var mire := preload("res://actors/enemy/sloth/sloth_mire.tscn").instantiate() as SlothMire
	mire.position = Vector3(0.0, 0.05, 17.0)
	root.add_child(mire)
	mire.setup(player, [])
	mire.cooldown_left = 0.0
	await _frames(75)
	var mire_dist := _flat_dist(mire.global_position, player.global_position)
	_check("SlothMire at 34m does not cast and advances",
		mire.cast_left <= 0.0 and mire.shots_fired == 0 and mire_dist < 32.0,
		"dist=%.2f" % mire_dist)
	player.position = mire.global_position + Vector3(0.0, 0.0, -14.0)
	await _frames(30)
	_check("SlothMire starts casting inside 18m", mire.cast_left > 0.0 or mire.shots_fired > 0)
	mire.queue_free()
	await _frames(2)

	# 6) FearRealmEnemy TREMBLER: 34m no LOS/shot + advances; 15m fires
	player.position = Vector3(0.0, 0.05, -17.0)
	var trembler := preload("res://actors/enemy/fear/fear_realm_enemy.tscn").instantiate() as FearRealmEnemy
	trembler.variant = FearRealmEnemy.Variant.TREMBLER
	trembler.position = Vector3(0.0, 0.05, 17.0)
	root.add_child(trembler)
	trembler.setup(player, [])
	trembler.attack_cooldown = 0.0
	await _frames(75)
	var trem_dist := _flat_dist(trembler.global_position, player.global_position)
	_check("Fear TREMBLER at 34m refuses fire and advances",
		not trembler.has_line_of_sight() and trembler.shots_fired == 0 and trem_dist < 31.0,
		"shots=%d dist=%.2f" % [trembler.shots_fired, trem_dist])
	player.position = trembler.global_position + Vector3(0.0, 0.0, -15.0)
	await _frames(60)
	_check("Fear TREMBLER fires once inside 20m", trembler.shots_fired > 0 or trembler.attack_elapsed >= 0.0)
	trembler.queue_free()
	await _frames(2)

	# 7) FearRealmEnemy WATCHER: 34m strictly silent; 20m locks on
	player.position = Vector3(0.0, 0.05, -17.0)
	var watcher := preload("res://actors/enemy/fear/fear_realm_enemy.tscn").instantiate() as FearRealmEnemy
	watcher.variant = FearRealmEnemy.Variant.WATCHER
	watcher.position = Vector3(0.0, 0.05, 17.0)
	root.add_child(watcher)
	watcher.setup(player, [])
	watcher.attack_cooldown = 0.0
	await _frames(45)
	_check("Fear WATCHER at 34m strictly refuses lock/fire",
		not watcher.has_line_of_sight() and not watcher.start_attack() and watcher.shots_fired == 0)
	player.position = Vector3(0.0, 0.05, -3.0) # 20m away
	await _frames(20)
	_check("Fear WATCHER inside 26m acquires LOS and starts lock",
		watcher.has_line_of_sight() and watcher.attack_elapsed >= 0.0)
	watcher.queue_free()
	await _frames(2)

	# 8) FearReaper: 34m no summon + advances; 15m summons
	player.position = Vector3(0.0, 0.05, -17.0)
	var reaper := preload("res://actors/enemy/fear/fear_reaper.tscn").instantiate() as FearReaper
	reaper.position = Vector3(0.0, 0.05, 17.0)
	root.add_child(reaper)
	reaper.setup(player, [])
	reaper.attack_cooldown = 0.0
	await _frames(75)
	var reap_dist := _flat_dist(reaper.global_position, player.global_position)
	_check("FearReaper at 34m refuses summon and advances",
		reaper.summons_cast == 0 and reaper.attack_elapsed < 0.0 and reap_dist < 32.0,
		"dist=%.2f" % reap_dist)
	player.position = reaper.global_position + Vector3(0.0, 0.0, -15.0)
	await _frames(30)
	_check("FearReaper begins summon inside 20m", reaper.attack_elapsed >= 0.0 or reaper.summons_cast > 0)
	reaper.queue_free()
	await _frames(2)

	# 9) WrathRealmEnemy READER: 34m advances without firing; 11m winds up/fires
	player.position = Vector3(0.0, 0.05, -17.0)
	var reader := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	reader.variant = WrathRealmEnemy.Variant.READER
	reader.position = Vector3(0.0, 0.05, 17.0)
	root.add_child(reader)
	reader.setup(player, [])
	await _frames(75)
	var read_dist := _flat_dist(reader.global_position, player.global_position)
	_check("Wrath READER at 34m stays in APPROACH and advances",
		reader.attack_phase == WrathRealmEnemy.Attack.APPROACH and read_dist < 31.5,
		"phase=%d dist=%.2f" % [reader.attack_phase, read_dist])
	player.position = reader.global_position + Vector3(0.0, 0.0, -10.5)
	await _frames(20)
	_check("Wrath READER opens fire inside 13m",
		reader.attack_phase == WrathRealmEnemy.Attack.WINDUP or reader.attack_phase == WrathRealmEnemy.Attack.RECOVER)
	reader.queue_free()
	await _frames(2)

	# 10) SorrowRealmEnemy MOURNER: 34m advances without crying; 14m cries
	player.position = Vector3(0.0, 0.05, -17.0)
	var mourner := preload("res://actors/enemy/sorrow/sorrow_realm_enemy.tscn").instantiate() as SorrowRealmEnemy
	mourner.variant = 2
	mourner.position = Vector3(0.0, 0.05, 17.0)
	root.add_child(mourner)
	mourner.setup(player, [])
	mourner.action_left = 0.0
	await _frames(75)
	var mourn_dist := _flat_dist(mourner.global_position, player.global_position)
	_check("Sorrow MOURNER at 34m refuses cry/shear and advances",
		mourner.cries == 0 and mourner.shear_count == 0 and mourner.action == 0 and mourn_dist < 33.4,
		"dist=%.2f" % mourn_dist)
	player.position = mourner.global_position + Vector3(0.0, 0.0, -14.0)
	await _frames(20)
	_check("Sorrow MOURNER begins channel inside 18m", mourner.action == 1 or mourner.cries > 0)
	mourner.queue_free()
	await _frames(2)

	root.queue_free()
	await _frames(3)


func _run_reachability_perch_and_guards() -> void:
	var arena := await _build_flat_arena(12.0, 12.0)
	var root: Node3D = arena["root"]
	var region: NavigationRegion3D = arena["region"]
	var player: Player = arena["player"]

	# Disconnected elevated perch at y=5.5 (unreachable from ground NavMesh)
	var perch := StaticBody3D.new()
	perch.collision_layer = CollisionLayers.WORLD
	perch.collision_mask = CollisionLayers.NONE
	perch.add_to_group("navigation_geometry")
	perch.set_meta("walkable_surface", true)
	var pcol := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(4.0, 0.4, 4.0)
	pcol.shape = pbox
	pcol.position = Vector3(0.0, 5.3, -6.0)
	perch.add_child(pcol)
	root.add_child(perch)

	# Elevated terrace at y=2.0 for Sorrow resurface verification
	var terrace := StaticBody3D.new()
	terrace.collision_layer = CollisionLayers.WORLD
	terrace.collision_mask = CollisionLayers.NONE
	terrace.add_to_group("navigation_geometry")
	terrace.set_meta("walkable_surface", true)
	var tcol := CollisionShape3D.new()
	var tbox := BoxShape3D.new()
	tbox.size = Vector3(8.0, 0.4, 8.0)
	tcol.shape = tbox
	tcol.position = Vector3(0.0, 1.8, 6.0)
	terrace.add_child(tcol)
	root.add_child(terrace)

	# Wall obstacle for Aggressor rush wall-stop test
	var wall := StaticBody3D.new()
	wall.collision_layer = CollisionLayers.WORLD
	wall.collision_mask = CollisionLayers.NONE
	var wcol := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(6.0, 3.0, 0.6)
	wcol.shape = wbox
	wcol.position = Vector3(-7.0, 1.5, 0.0)
	wall.add_child(wcol)
	root.add_child(wall)

	region.bake_navigation_mesh(false)
	await _frames(3)
	var nav_map := region.get_navigation_map()

	_check("FiringPositionBoard.is_path_reachable accepts connected ground point",
		FiringPositionBoard.is_path_reachable(nav_map, Vector3(0.0, 0.05, 2.0), Vector3(4.0, 0.05, -2.0)))
	_check("FiringPositionBoard.is_path_reachable rejects disconnected elevated perch",
		not FiringPositionBoard.is_path_reachable(nav_map, Vector3(0.0, 0.05, 2.0), Vector3(0.0, 5.55, -6.0)))

	# Unreachable elevated perch: ground enemy approaches closest NavMesh vantage and holds cleanly
	player.position = Vector3(0.0, 5.55, -6.0)
	var hound := preload("res://actors/enemy/fear/fear_realm_enemy.tscn").instantiate() as FearRealmEnemy
	hound.variant = FearRealmEnemy.Variant.FALLER
	hound.position = Vector3(0.0, 0.05, 2.0)
	root.add_child(hound)
	hound.setup(player, [])
	await _frames(150)
	_check("Unreachable high perch: enemy moves toward perch and holds safely without falling",
		hound.global_position.y > -0.3 and hound.global_position.z < -2.0 and not hound.health.is_dead(),
		"pos=%s" % hound.global_position)
	hound.queue_free()
	await _frames(2)

	# Wrath AGGRESSOR wall stop during RUSH
	player.position = Vector3(-7.0, 0.05, -3.5)
	var aggressor := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	aggressor.variant = WrathRealmEnemy.Variant.AGGRESSOR
	aggressor.position = Vector3(-7.0, 0.05, 1.8)
	root.add_child(aggressor)
	aggressor.setup(player, [])
	aggressor.attack_phase = WrathRealmEnemy.Attack.RUSH
	aggressor.attack_left = 0.8
	aggressor.locked_direction = Vector3(0.0, 0.0, -1.0)
	await _frames(25)
	_check("Wrath AGGRESSOR stops RUSH cleanly upon colliding with WORLD wall",
		aggressor.attack_phase == WrathRealmEnemy.Attack.RECOVER,
		"phase=%d pos=%s" % [aggressor.attack_phase, aggressor.global_position])
	aggressor.queue_free()
	await _frames(2)

	# Sorrow CORRODER resurface on elevated terrace (y=2.0)
	player.position = Vector3(0.0, 2.05, 5.0)
	player.rotation.y = 0.0
	var corroder := preload("res://actors/enemy/sorrow/sorrow_realm_enemy.tscn").instantiate() as SorrowRealmEnemy
	corroder.variant = 0
	corroder.position = Vector3(0.0, 0.05, 0.0)
	root.add_child(corroder)
	corroder.setup(player, [])
	corroder.start_dive()
	corroder.resurface()
	_check("Sorrow CORRODER resurfaces at elevated terrace floor instead of y=0",
		corroder.global_position.y > 1.7 and corroder.global_position.y < 2.4,
		"pos=%s" % corroder.global_position)
	corroder.queue_free()
	await _frames(2)

	root.queue_free()
	await _frames(3)


func _run_dynamic_flip_tile_rebake() -> void:
	var stage := load("res://maps/realms/fear_1.tscn").instantiate() as RealmStage
	add_child(stage)
	await _frames(4)
	_freeze_player(stage.player)
	for enemy in stage.enemies:
		if is_instance_valid(enemy):
			enemy.set_physics_process(false)
	var realm := stage.geometry as FearRealm
	var tile := realm.tiles[1]
	_check("FearFlipTile starts in navigation_geometry group", tile.is_in_group("navigation_geometry"))
	tile.trigger()
	# Advance past warning_time (0.85s = 51 frames) + rebake cooldown (0.35s)
	await _frames(85)
	_check("FearFlipTile leaves navigation_geometry while flipped open",
		not tile.is_in_group("navigation_geometry") and not bool(tile.get_meta("walkable_surface")))
	# Wait for tile to restore (open_time 2.4s + close 0.55s = ~180 frames)
	await _frames(195)
	_check("FearFlipTile rejoins navigation_geometry once restored",
		tile.is_in_group("navigation_geometry") and bool(tile.get_meta("walkable_surface")))
	stage.queue_free()
	await _frames(3)

	# P0 #2 regression: fear_2 broken-crossing FlipTiles intentionally start excluded from navigation_geometry
	# and must remain excluded after flipping and restoring.
	var stage2 := load("res://maps/realms/fear_2.tscn").instantiate() as RealmStage
	add_child(stage2)
	await _frames(4)
	_freeze_player(stage2.player)
	for enemy in stage2.enemies:
		if is_instance_valid(enemy):
			enemy.set_physics_process(false)
	var realm2 := stage2.geometry as FearRealm
	var tile2 := realm2.tiles[0]
	_check("fear_2 broken-crossing FlipTile starts excluded from navigation_geometry",
		not tile2.is_in_group("navigation_geometry"))
	tile2.trigger()
	await _frames(85)
	await _frames(195)
	_check("fear_2 broken-crossing FlipTile stays excluded from navigation_geometry after restore",
		not tile2.is_in_group("navigation_geometry") and bool(tile2.get_meta("walkable_surface")))
	stage2.queue_free()
	await _frames(3)

	# P0 #1 regression: flying and boss Enemy subclasses must still run shared NOTIFICATION_READY hooks.
	var wisp := preload("res://actors/enemy/fear/fear_wisp.tscn").instantiate() as FearWisp
	wisp.dormant = true
	wisp.set_realm_tempo(1.30)
	wisp.apply_edict_haste(1.20)
	add_child(wisp)
	await _frames(2)
	_check("Flying Enemy subclass still initializes CounterStatusDriver, tempo, and edict haste",
		is_instance_valid(wisp._counter_driver)
		and is_instance_valid(wisp._affix_driver)
		and wisp.health.before_damage.is_connected(wisp._on_counter_before_damage)
		and wisp.run_speed > FearWisp.SPEED * 1.3,
		"driver=%s affix=%s connected=%s speed=%.2f" % [
			is_instance_valid(wisp._counter_driver),
			is_instance_valid(wisp._affix_driver),
			wisp.health.before_damage.is_connected(wisp._on_counter_before_damage),
			wisp.run_speed,
		])
	wisp.queue_free()
	await _frames(2)


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
