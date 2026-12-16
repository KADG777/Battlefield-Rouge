extends Node3D
## Regression tests for:
## 1) Wave 0 safe spawn distance & NavMesh validity across all 4 realms (ordinary + miniboss).
## 2) Fear WATCHER backline placement, staggered opening_delay (zero t < 1.0s laser lock),
##    and concurrent laser lock cap <= 1 with relay after gaze interrupt / death / stun.
## 3) Unified opening_delay enforcement across Fear, Sloth, Wrath, and Sorrow enemies.

const REALM_MAPS := [
	"res://maps/realms/fear_1.tscn",
	"res://maps/realms/fear_2.tscn",
	"res://maps/realms/sloth_1.tscn",
	"res://maps/realms/sloth_2.tscn",
	"res://maps/realms/wrath_1.tscn",
	"res://maps/realms/wrath_2.tscn",
	"res://maps/realms/sorrow_1.tscn",
	"res://maps/realms/sorrow_2.tscn",
]

var checks := 0
var failures := 0


func _ready() -> void:
	await _run_checks()
	get_tree().paused = false
	for child in get_children():
		_stop_audio(child)
		child.queue_free()
	await get_tree().process_frame
	OS.delay_msec(200)
	await get_tree().process_frame
	print("WAVE0 SAFETY & WATCHER CAP: %s (%d checks, %d failures)" % [
		"ALL PASSED" if failures == 0 else "FAIL", checks, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: %s%s" % [label, "" if detail.is_empty() else " (%s)" % detail])
	else:
		print("PASS: %s" % label)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _stop_audio(node: Node) -> void:
	if node is AudioStreamPlayer:
		(node as AudioStreamPlayer).stop()
	elif node is AudioStreamPlayer3D:
		(node as AudioStreamPlayer3D).stop()
	for child in node.get_children():
		_stop_audio(child)


func _run_checks() -> void:
	await _test_all_realms_wave0_safety()
	await _test_fear_entry_no_instant_lock()
	await _test_watcher_concurrent_lock_cap_and_relay()
	await _test_all_four_realms_opening_delay()


func _make_stage(map_path: String, depth: int, miniboss: bool) -> RealmStage:
	var empty_ints: Array[int] = []
	var stage := (load(map_path) as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	stage.is_miniboss = miniboss
	var hp_scales := [1.0, 1.35, 1.85, 2.45]
	var dmg_scales := [1.0, 1.15, 1.32, 1.50]
	var tempo_scales := [1.0, 1.08, 1.18, 1.28]
	stage.hp_multiplier = hp_scales[depth]
	stage.difficulty_multiplier = dmg_scales[depth]
	stage.tempo_multiplier = tempo_scales[depth]
	stage.configure_run(depth, empty_ints, empty_ints, -1.0, [])
	add_child(stage)
	stage.player.set_physics_process(false)
	stage.player.set_process_unhandled_input(false)
	for enemy in stage.enemies:
		enemy.set_physics_process(false)
	return stage


func _test_all_realms_wave0_safety() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.90
	var shape_q := PhysicsShapeQueryParameters3D.new()
	shape_q.shape = capsule
	shape_q.collision_mask = CollisionLayers.WORLD

	for map_path in REALM_MAPS:
		var configs: Array[Dictionary] = [
			{"depth": 0, "miniboss": false, "tag": "depth0"},
			{"depth": 3, "miniboss": false, "tag": "depth3"},
		]
		if map_path.ends_with("_2.tscn"):
			configs.append({"depth": 3, "miniboss": true, "tag": "miniboss"})
		for cfg in configs:
			var stage := _make_stage(map_path, int(cfg["depth"]), bool(cfg["miniboss"]))
			await _frames(2)
			var spawn: Vector3 = stage.geometry.call("player_spawn")
			var space := stage.get_world_3d().direct_space_state
			var nav := stage._region.get_navigation_map()
			var label := "%s [%s]" % [map_path.get_file(), str(cfg["tag"])]

			var min_dist := 999.0
			var nav_ok := true
			var floor_ok := true
			var clear_ok := true
			var spread_ok := true
			var opening_stagger_ok := true
			var prev_delay := -1.0
			var min_watcher_dist := 999.0
			var max_faller_dist := -1.0
			var positions: Array[Vector3] = []

			for enemy in stage.enemies:
				var pos := enemy.position
				positions.append(pos)
				var d := Vector2(pos.x - spawn.x, pos.z - spawn.z).length()
				min_dist = minf(min_dist, d)
				var world_pos := stage.to_global(pos)
				var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
					world_pos + Vector3.UP * 0.35, world_pos + Vector3.DOWN * 0.45, CollisionLayers.WORLD))
				if floor_hit.is_empty():
					floor_ok = false
				shape_q.transform = Transform3D(Basis.IDENTITY, world_pos + Vector3.UP * 1.05)
				if not space.intersect_shape(shape_q, 1).is_empty():
					clear_ok = false
				var closest := NavigationServer3D.map_get_closest_point(nav, world_pos)
				var path := NavigationServer3D.map_get_path(nav, closest, stage.to_global(spawn), true)
				if closest.distance_to(world_pos) > 0.65 or path.size() < 2:
					nav_ok = false
				if not ("opening_delay" in enemy):
					opening_stagger_ok = false
				else:
					var od := float(enemy.get("opening_delay"))
					if od < 1.2 or od <= prev_delay + 0.15:
						opening_stagger_ok = false
					prev_delay = od
				if enemy is FearRealmEnemy:
					var fe := enemy as FearRealmEnemy
					if fe.variant == FearRealmEnemy.Variant.WATCHER:
						min_watcher_dist = minf(min_watcher_dist, d)
					elif fe.variant == FearRealmEnemy.Variant.FALLER:
						max_faller_dist = maxf(max_faller_dist, d)

			for a in positions.size():
				for b in range(a + 1, positions.size()):
					if Vector2(positions[a].x - positions[b].x, positions[a].z - positions[b].z).length() < 1.2:
						spread_ok = false

			_check("%s Wave 0 min distance >= 15.0m" % label,
				not stage.enemies.is_empty() and min_dist >= 15.0,
				"min=%.2fm" % min_dist)
			_check("%s Wave 0 floor/clearance/NavMesh/no-overlap" % label,
				floor_ok and clear_ok and nav_ok and spread_ok,
				"floor=%s clear=%s nav=%s spread=%s" % [floor_ok, clear_ok, nav_ok, spread_ok])
			_check("%s Wave 0 staggered opening_delay wired on all enemies" % label, opening_stagger_ok)
			if max_faller_dist >= 0.0 and min_watcher_dist < 900.0:
				_check("%s Fear WATCHER assigned to backline behind FALLER" % label,
					min_watcher_dist >= max_faller_dist - 0.05,
					"watcher=%.2fm faller=%.2fm" % [min_watcher_dist, max_faller_dist])

			_stop_audio(stage)
			stage.queue_free()
			await _frames(2)


func _test_fear_entry_no_instant_lock() -> void:
	for map_path in ["res://maps/realms/fear_1.tscn", "res://maps/realms/fear_2.tscn"]:
		var stage := _make_stage(map_path, 3, false)
		for enemy in stage.enemies:
			enemy.set_physics_process(true)
		var locked_early := false
		var fired_early := false
		var max_concurrent := 0
		# Run 57 physics frames (~0.95s) at Depth 3 (1.28x tempo) right after entry.
		for _f in 57:
			await get_tree().physics_frame
			var active := 0
			for enemy in stage.enemies:
				if enemy is FearRealmEnemy:
					var fe := enemy as FearRealmEnemy
					if fe.variant == FearRealmEnemy.Variant.WATCHER:
						if fe.is_locking_player():
							active += 1
							locked_early = true
						if fe.shots_fired > 0:
							fired_early = true
			max_concurrent = maxi(max_concurrent, active)
		_check("%s Depth 3 entry t<0.95s has zero WATCHER instant lock or shot" % map_path.get_file(),
			not locked_early and not fired_early and max_concurrent == 0,
			"locked=%s fired=%s max=%d" % [locked_early, fired_early, max_concurrent])
		_stop_audio(stage)
		stage.queue_free()
		await _frames(2)


func _build_flat_arena() -> Dictionary:
	var arena := Node3D.new()
	add_child(arena)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = CollisionLayers.WORLD
	floor_body.collision_mask = CollisionLayers.NONE
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	col.shape = box
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(col)
	arena.add_child(floor_body)

	var player := preload("res://actors/player/player.tscn").instantiate() as Player
	player.position = Vector3(0.0, 0.05, 0.0)
	arena.add_child(player)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	player.dash.set_physics_process(false)
	player.stats.set_modifier(&"test_no_shield", {Stats.MAX_SHIELD: {"mul": 0.0}})
	# Clear entry immunity so lock lines render visibly during the test.
	if player.realm_effects != null:
		player.realm_effects.panic_immunity = 0.0
	player.rotation.y = 0.0
	player._pitch = 0.0
	player._apply_look()
	return {"arena": arena, "player": player}


func _test_watcher_concurrent_lock_cap_and_relay() -> void:
	SimClock.restart()
	var ctx := _build_flat_arena()
	var arena: Node3D = ctx["arena"]
	var player: Player = ctx["player"]

	var watchers: Array[FearRealmEnemy] = []
	var offsets := [Vector3(-6.0, 0.05, -14.0), Vector3(0.0, 0.05, -15.0), Vector3(6.0, 0.05, -14.0)]
	var delays := [0.05, 0.08, 0.12]
	for i in 3:
		var w := preload("res://actors/enemy/fear/fear_realm_enemy.tscn").instantiate() as FearRealmEnemy
		w.variant = FearRealmEnemy.Variant.WATCHER
		w.opening_delay = delays[i]
		w.position = offsets[i]
		arena.add_child(w)
		w.setup(player, [])
		watchers.append(w)

	# Face player AWAY from all watchers (+Z) so gaze doesn't interrupt initially.
	player.rotation.y = PI
	player._pitch = 0.0
	player._apply_look()

	var max_locking := 0
	var max_visible_lines := 0
	var first_holder: FearRealmEnemy = null

	for _f in 60:
		await get_tree().physics_frame
		var locking := 0
		var lines := 0
		for w in watchers:
			if w.is_locking_player():
				locking += 1
				if first_holder == null:
					first_holder = w
			if is_instance_valid(w._line) and w._line.visible:
				lines += 1
		max_locking = maxi(max_locking, locking)
		max_visible_lines = maxi(max_visible_lines, lines)

	_check("3 WATCHERs cap concurrent active locks <= 1 across every physics frame",
		first_holder != null and max_locking == 1 and max_visible_lines <= 1,
		"max_locking=%d max_lines=%d holder=%s" % [max_locking, max_visible_lines, str(first_holder)])

	# Gaze-interrupt first_holder and verify ~0.6s relay delay + handoff to another WATCHER.
	var cam := player.get_node("Head/Camera3D") as Camera3D
	cam.look_at(first_holder.global_position + Vector3.UP * first_holder.eye_height)
	var interrupted := false
	for _f in 30:
		await get_tree().physics_frame
		var locking := 0
		for w in watchers:
			if w.is_locking_player():
				locking += 1
		max_locking = maxi(max_locking, locking)
		if first_holder.gaze_interrupts >= 1:
			interrupted = true
			break
	_check("gaze interrupts active WATCHER cleanly", interrupted and not first_holder.is_locking_player())

	# Turn away again; confirm relay breathing window (~0.45s silent), then another WATCHER takes over.
	cam.rotation = Vector3.ZERO
	player.rotation.y = PI
	player._pitch = 0.0
	player._apply_look()
	var premature_lock := false
	for _f in 25:
		await get_tree().physics_frame
		for w in watchers:
			if w.is_locking_player():
				premature_lock = true
	_check("after gaze interrupt, relay delay prevents instant re-lock (<0.42s)", not premature_lock)

	var second_holder: FearRealmEnemy = null
	for _f in 90:
		await get_tree().physics_frame
		var locking := 0
		for w in watchers:
			if w.is_locking_player():
				locking += 1
				if w != first_holder and second_holder == null:
					second_holder = w
		max_locking = maxi(max_locking, locking)
		if second_holder != null:
			break
	_check("second WATCHER cleanly relays lock after gaze interrupt (no deadlock)",
		second_holder != null and second_holder != first_holder and max_locking <= 1)

	# Kill second_holder mid-lock and confirm third WATCHER can acquire without deadlock.
	second_holder.health.apply_damage(10000.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	var third_holder: FearRealmEnemy = null
	for _f in 120:
		await get_tree().physics_frame
		var locking := 0
		for w in watchers:
			if is_instance_valid(w) and w.is_locking_player():
				locking += 1
				if w != second_holder and third_holder == null:
					third_holder = w
		max_locking = maxi(max_locking, locking)
		if third_holder != null:
			break
	_check("killing locking WATCHER releases token and relays cleanly (no deadlock)",
		third_holder != null and max_locking <= 1)

	# Stun third_holder mid-lock and confirm another surviving WATCHER acquires (stun release).
	third_holder.boon_stunned = true
	var post_stun_holder: FearRealmEnemy = null
	for _f in 120:
		await get_tree().physics_frame
		var locking := 0
		for w in watchers:
			if is_instance_valid(w) and w.is_locking_player():
				locking += 1
				if w != third_holder and post_stun_holder == null:
					post_stun_holder = w
		max_locking = maxi(max_locking, locking)
		if post_stun_holder != null:
			break
	_check("stunning locking WATCHER releases token so another WATCHER can lock",
		post_stun_holder != null and max_locking <= 1)

	_stop_audio(arena)
	arena.queue_free()
	await _frames(2)


func _test_all_four_realms_opening_delay() -> void:
	SimClock.restart()
	var ctx := _build_flat_arena()
	var arena: Node3D = ctx["arena"]
	var player: Player = ctx["player"]
	player.rotation.y = PI
	player._pitch = 0.0
	player._apply_look()

	var delay := 1.2

	var fear_w := preload("res://actors/enemy/fear/fear_realm_enemy.tscn").instantiate() as FearRealmEnemy
	fear_w.variant = FearRealmEnemy.Variant.WATCHER
	fear_w.opening_delay = delay
	fear_w.position = Vector3(-6.0, 0.05, -10.0)
	arena.add_child(fear_w)
	fear_w.setup(player, [])

	var reaper := preload("res://actors/enemy/fear/fear_reaper.tscn").instantiate() as FearReaper
	reaper.opening_delay = delay
	reaper.position = Vector3(6.0, 0.05, -10.0)
	arena.add_child(reaper)
	reaper.setup(player, [])

	var wrath_reader := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	wrath_reader.variant = WrathRealmEnemy.Variant.READER
	wrath_reader.opening_delay = delay
	wrath_reader.position = Vector3(-3.0, 0.05, -9.0)
	arena.add_child(wrath_reader)
	wrath_reader.setup(player, [])

	var wrath_piercer := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	wrath_piercer.variant = WrathRealmEnemy.Variant.PIERCER
	wrath_piercer.opening_delay = delay
	wrath_piercer.position = Vector3(3.0, 0.05, -9.0)
	arena.add_child(wrath_piercer)
	wrath_piercer.setup(player, [])

	var mire := preload("res://actors/enemy/sloth/sloth_mire.tscn").instantiate() as SlothMire
	mire.opening_delay = delay
	mire.position = Vector3(-8.0, 0.05, -8.0)
	arena.add_child(mire)
	mire.setup(player, [])

	var mage := preload("res://actors/enemy/sloth/sloth_charge_mage.tscn").instantiate() as SlothChargeMage
	mage.opening_delay = delay
	mage.position = Vector3(8.0, 0.05, -8.0)
	arena.add_child(mage)
	mage.setup(player, [])

	var sorrow_corroder := preload("res://actors/enemy/sorrow/sorrow_realm_enemy.tscn").instantiate() as SorrowRealmEnemy
	sorrow_corroder.variant = 0
	sorrow_corroder.opening_delay = delay
	sorrow_corroder.position = Vector3(0.0, 0.05, -11.0)
	arena.add_child(sorrow_corroder)
	sorrow_corroder.setup(player, [])

	var sorrow_sunken := preload("res://actors/enemy/sorrow/sorrow_realm_enemy.tscn").instantiate() as SorrowRealmEnemy
	sorrow_sunken.variant = 1
	sorrow_sunken.opening_delay = delay
	sorrow_sunken.position = Vector3(0.0, 0.05, -6.5)
	arena.add_child(sorrow_sunken)
	sorrow_sunken.setup(player, [])

	# Step 48 frames (0.80s < 1.2s): ZERO enemies may start attacking or charging.
	await _frames(48)
	_check("FearRealmEnemy respects opening_delay (silent at 0.8s)", fear_w.attack_elapsed < 0.0 and fear_w.shots_fired == 0)
	_check("FearReaper respects opening_delay (silent at 0.8s)", reaper.attack_elapsed < 0.0 and reaper.summons_cast == 0)
	_check("Wrath READER respects opening_delay (silent at 0.8s)", wrath_reader.attack_phase == WrathRealmEnemy.Attack.APPROACH)
	_check("Wrath PIERCER respects opening_delay (silent at 0.8s)", wrath_piercer.attack_phase == WrathRealmEnemy.Attack.APPROACH)
	_check("SlothMire respects opening_delay (silent at 0.8s)", mire.cast_left <= 0.0 and mire.shots_fired == 0)
	_check("SlothChargeMage respects opening_delay (0 charge at 0.8s)", is_zero_approx(mage.charge_elapsed) and not mage.released)
	_check("SorrowRealmEnemy Corroder respects opening_delay (silent at 0.8s)", sorrow_corroder.action == 0 and sorrow_corroder.glob_count == 0)
	_check("SorrowRealmEnemy Sunken (<9.5m) respects opening_delay via tidal_cooldown (silent at 0.8s)", sorrow_sunken.action == 0 and sorrow_sunken.tidal_bursts == 0)

	# Step another 90 frames (total 2.3s > 1.2s): all enemies engage normally!
	var fear_engaged := false
	var reaper_engaged := false
	var reader_engaged := false
	var piercer_engaged := false
	var mire_engaged := false
	var sorrow_engaged := false
	var sunken_engaged := false
	for _f in 90:
		await get_tree().physics_frame
		if fear_w.attack_elapsed >= 0.0 or fear_w.shots_fired > 0:
			fear_engaged = true
		if reaper.attack_elapsed >= 0.0 or reaper.summons_cast > 0:
			reaper_engaged = true
		if wrath_reader.attack_phase != WrathRealmEnemy.Attack.APPROACH:
			reader_engaged = true
		if wrath_piercer.attack_phase != WrathRealmEnemy.Attack.APPROACH:
			piercer_engaged = true
		if mire.cast_left > 0.0 or mire.shots_fired > 0:
			mire_engaged = true
		if sorrow_corroder.action != 0 or sorrow_corroder.glob_count > 0:
			sorrow_engaged = true
		if sorrow_sunken.action != 0 or sorrow_sunken.tidal_bursts > 0:
			sunken_engaged = true

	_check("all 4 realms enemies engage normally once opening_delay expires",
		fear_engaged and reaper_engaged and reader_engaged and piercer_engaged
		and mire_engaged and mage.charge_elapsed > 0.5 and sorrow_engaged and sunken_engaged,
		"fear=%s reaper=%s reader=%s piercer=%s mire=%s mage=%.2f sorrow=%s sunken=%s" % [
			fear_engaged, reaper_engaged, reader_engaged, piercer_engaged,
			mire_engaged, mage.charge_elapsed, sorrow_engaged, sunken_engaged])

	_stop_audio(arena)
	arena.queue_free()
	await _frames(2)
