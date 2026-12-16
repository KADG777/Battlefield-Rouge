extends Node
## Headless behavioral regression suite for:
## 1) Wrath lava pools & slag channels: AI never voluntarily enters, routes around without rim stalling
## 2) Knockback penetrates lava rims -> instant lava trap kill with player attribution & room clear
## 3) Wrath ramps & platforms: flank/top-to-side/bottom-to-top navigation never stalls on ramp walls/lips
## 4) Targeting & LOS: Wrath Reader moves out from cover to reacquire line of sight; base Enemy pursues past last-known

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
	await _test_wrath1_lava_avoidance_and_trap_kill()
	await _test_wrath2_slag_detour_knockback_and_corners()
	await _test_boss_valley_lava_trap_and_immunity_rules()
	await _test_wrath_ramps_no_stall()
	await _test_targeting_cover_peek_and_last_known()
	get_tree().paused = false
	await _frames(3)
	OS.delay_msec(120)
	print("WRATH LAVA TRAP / NAV / TARGETING: %d checks, %d failed" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _make_stage(scene_path: String) -> RealmStage:
	var stage := load(scene_path).instantiate() as RealmStage
	add_child(stage)
	await _frames(4)
	stage.player.set_physics_process(false)
	stage.player.set_process_unhandled_input(false)
	if is_instance_valid(stage.player.dash):
		stage.player.dash.set_physics_process(false)
	stage.player.stats.set_modifier(&"test_no_shield", {Stats.MAX_SHIELD: {"mul": 0.0}})
	stage.player.health.max_health = 50000.0
	stage.player.health.health = 50000.0
	for enemy in stage.enemies:
		if is_instance_valid(enemy):
			enemy.set_physics_process(false)
	return stage


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _inside_wrath1_pool(pos: Vector3) -> bool:
	for bed: Vector4 in preload("res://environments/wrath/lava_pools.gd").BEDS:
		var offset := (Vector2(pos.x, pos.z) - Vector2(bed.x, bed.y)) / Vector2(bed.z, bed.w)
		if offset.length_squared() <= 0.96:
			return true
	return false


func _test_wrath1_lava_avoidance_and_trap_kill() -> void:
	var stage := await _make_stage("res://maps/realms/wrath_1.tscn")
	var realm := stage.geometry as WrathRealm
	var pools := realm.lava_pools
	var nav_map := stage._region.get_navigation_map()

	# 1a. NavMesh carves all 3 lava pools with margin while preserving 3 basin children.
	var carved := pools != null and pools.get_child_count() == 3
	var carve_details: Array[String] = []
	for bed: Vector4 in pools.beds:
		var center := Vector3(bed.x, 0.0, bed.y)
		var closest := NavigationServer3D.map_get_closest_point(nav_map, center)
		var push_out := _flat_dist(closest, center)
		carve_details.append("(%.2f,%.2f)->push=%.2f y=%.2f" % [bed.x, bed.y, push_out, closest.y])
		if push_out < minf(bed.z, bed.w) * 0.85 or closest.y > 0.8:
			carved = false
	_check("wrath_1 NavMesh carves all three lava pools with safe buffer", carved, "; ".join(carve_details))

	# 1b. Enemy across lava pool detours around without entering lava or stalling on rim.
	var piercer := stage.enemies[0] as WrathRealmEnemy
	var player := stage.player
	if OS.get_environment("WRATH_LAVA_CAPTURE_ONLY") != "1":
		# Pool 0 is at (-6.5, 9.7), radii (2.55, 1.55). Place piercer north and player south.
		piercer.global_position = Vector3(-6.5, 0.05, 6.2)
		piercer.velocity = Vector3.ZERO
		piercer.attack_phase = WrathRealmEnemy.Attack.APPROACH
		piercer.attack_left = 0.0
		player.global_position = Vector3(-6.5, 0.05, 13.6)
		piercer.set_physics_process(true)
		var entered_lava := false
		var start_dist := _flat_dist(piercer.global_position, player.global_position)
		var min_dist := start_dist
		for _i in 240:
			await _frames(1)
			if piercer.health.is_dead() or _inside_wrath1_pool(piercer.global_position):
				entered_lava = true
				break
			var d := _flat_dist(piercer.global_position, player.global_position)
			min_dist = minf(min_dist, d)
			if d < 2.6:
				break
		piercer.set_physics_process(false)
		_check("wrath_1 Piercer detours around lava pool without entering or stalling at rim",
			not entered_lava and not piercer.health.is_dead() and min_dist < start_dist - 2.5,
			"entered=%s dead=%s dist %.2f->%.2f pos=%s" % [
				str(entered_lava), str(piercer.health.is_dead()), start_dist, min_dist, str(piercer.global_position)])

	# 1c. Knockback pushes shielded/intact enemy across the rim into lava -> instant trap kill + player credit.
	var killed_signals: Array[Node] = []
	var on_kill := func(e: Node) -> void:
		killed_signals.append(e)
	Events.enemy_killed.connect(on_kill)

	var victim := stage.enemies[1] as WrathRealmEnemy
	victim.health.max_shield = 120.0
	victim.health.shield_points = 120.0
	victim.global_position = Vector3(-6.5, 0.06, 7.6)
	victim.velocity = Vector3.ZERO
	victim.set_physics_process(true)
	victim.apply_impact(Vector3(0.0, 0.0, 1.0), 16.0, 0.35)
	for _i in 45:
		await _frames(1)
		if victim.health.is_dead():
			break
	var capture_dir := OS.get_environment("WRATH_LAVA_CAPTURE_DIR")
	if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
		var cam := Camera3D.new()
		cam.fov = 62.0
		stage.add_child(cam)
		cam.look_at_from_position(Vector3(-1.8, 3.1, 13.6), Vector3(-6.5, 0.55, 9.2), Vector3.UP)
		cam.current = true
		for _f in 4:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		if img != null:
			img.save_png(capture_dir.path_join("lava_trap_vfx.png"))
			print("CAPTURED %s" % capture_dir.path_join("lava_trap_vfx.png"))
		cam.queue_free()
		if OS.get_environment("WRATH_LAVA_CAPTURE_ONLY") == "1":
			get_tree().quit(0)
			return
	victim.set_physics_process(false)
	Events.enemy_killed.disconnect(on_kill)
	var vfx_found := realm.get_node_or_null("LavaTrapVfx") != null
	_check("wrath_1 knockback penetrates rim into lava for instant player-attributed trap kill",
		victim.health.is_dead()
		and victim.health.last_damage_context.get("tag") == &"lava_trap"
		and victim.health.last_damage_context.get("source") == player
		and killed_signals.has(victim)
		and vfx_found,
		"dead=%s tag=%s src_ok=%s sig=%s vfx=%s pos=%s" % [
			str(victim.health.is_dead()),
			str(victim.health.last_damage_context.get("tag", &"")),
			str(victim.health.last_damage_context.get("source") == player),
			str(killed_signals.has(victim)),
			str(vfx_found),
			str(victim.global_position)])

	# 1d. SpiteStatus knockback does not clobber ENEMY_TERRAIN_BOUNDARY bypass.
	var spite_victim := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	spite_victim.variant = WrathRealmEnemy.Variant.ACCUMULATOR
	spite_victim.use_slag_boundary = true
	spite_victim.position = Vector3(5.0, 0.06, -0.9)
	stage.add_child(spite_victim)
	spite_victim.setup(player, [], stage._firing_board)
	await _frames(2)
	var spite := SpiteStatus.new()
	spite_victim.add_child(spite)
	spite.arm(spite_victim, Vector3(0.0, 0.0, -1.0), 20.0, 0.5, {"source": player, "tag": &"wrath_gun"})
	for _i in 45:
		await _frames(1)
		if spite_victim.health.is_dead():
			break
	spite_victim.set_physics_process(false)
	_check("SpiteStatus knockback pushes enemy into lava trap cleanly without mask clobber",
		spite_victim.health.is_dead()
		and spite_victim.health.last_damage_context.get("tag") == &"lava_trap",
		"dead=%s pos=%s" % [str(spite_victim.health.is_dead()), str(spite_victim.global_position)])
	spite_victim.queue_free()

	# 1e. Cooled lava (Wrath deprivation) no longer kills enemies.
	realm.set_deprivation(true)
	var safe_enemy := stage.enemies[3] as WrathRealmEnemy
	safe_enemy.global_position = Vector3(-6.5, 0.06, 9.7)
	safe_enemy.velocity = Vector3.ZERO
	await _frames(15)
	_check("cooled lava under Wrath deprivation does not trap-kill enemies",
		not safe_enemy.health.is_dead())
	realm.set_deprivation(false)

	# 1f. Aggressor retains ordinary knockback immunity, while fragment impact still knocks into lava trap.
	var agg_scene := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	agg_scene.variant = WrathRealmEnemy.Variant.AGGRESSOR
	agg_scene.use_slag_boundary = true
	agg_scene.position = Vector3(-6.5, 0.06, 7.6)
	stage.add_child(agg_scene)
	agg_scene.setup(player, [], stage._firing_board)
	await _frames(2)
	agg_scene.apply_impact(Vector3(0.0, 0.0, 1.0), 18.0, 0.35)
	await _frames(18)
	var immune_to_ordinary := not agg_scene.health.is_dead() and agg_scene.global_position.z < 8.1
	agg_scene.apply_fragment_impact(Vector3(0.0, 0.0, 1.0), 18.0, 0.40)
	for _i in 45:
		await _frames(1)
		if agg_scene.health.is_dead():
			break
	_check("Aggressor keeps ordinary knockback armor yet dies if fragment-shoved into lava",
		immune_to_ordinary and agg_scene.health.is_dead()
		and agg_scene.health.last_damage_context.get("tag") == &"lava_trap",
		"ordinary_ok=%s dead=%s pos=%s" % [str(immune_to_ordinary), str(agg_scene.health.is_dead()), str(agg_scene.global_position)])
	agg_scene.queue_free()

	stage.queue_free()
	await _frames(4)


func _test_wrath2_slag_detour_knockback_and_corners() -> void:
	var stage := await _make_stage("res://maps/realms/wrath_2.tscn")
	var player := stage.player
	var piercer := stage.enemies[0] as WrathRealmEnemy

	# 2a. Piercer facing player across slag trench detours to dry crossing / bridge instead of rim-stalling.
	piercer.global_position = Vector3(-3.0, 0.06, -3.5)
	piercer.velocity = Vector3.ZERO
	piercer.attack_phase = WrathRealmEnemy.Attack.APPROACH
	piercer.attack_left = 0.0
	player.global_position = Vector3(-3.0, 0.06, -14.5)
	piercer.set_physics_process(true)
	var moved_out_of_rim := false
	var crossed_safely := false
	for _i in 320:
		await _frames(1)
		if piercer.health.is_dead():
			break
		if absf(piercer.global_position.x - (-3.0)) > 4.5:
			moved_out_of_rim = true
		if piercer.global_position.z < -11.2 and piercer.global_position.y >= -0.15:
			crossed_safely = true
			break
	piercer.set_physics_process(false)
	_check("wrath_2 Piercer routes around slag trench toward dry crossing without stalling or diving in",
		not piercer.health.is_dead() and (crossed_safely or moved_out_of_rim),
		"dead=%s crossed=%s detoured=%s pos=%s" % [
			str(piercer.health.is_dead()), str(crossed_safely), str(moved_out_of_rim), str(piercer.global_position)])

	# 2b. Knockback into trench corner (outside inner ellipse, inside rectangular trench) still triggers trap kill.
	var corner_victim := stage.enemies[1] as WrathRealmEnemy
	corner_victim.global_position = Vector3(-10.2, 0.06, -5.2)
	corner_victim.velocity = Vector3.ZERO
	corner_victim.set_physics_process(true)
	corner_victim.apply_impact(Vector3(0.0, 0.0, -1.0), 16.0, 0.35)
	for _i in 45:
		await _frames(1)
		if corner_victim.health.is_dead():
			break
	corner_victim.set_physics_process(false)
	_check("wrath_2 knockback into slag trench corner triggers lava trap kill (no corner softlock)",
		corner_victim.health.is_dead()
		and corner_victim.health.last_damage_context.get("tag") == &"lava_trap",
		"dead=%s pos=%s" % [str(corner_victim.health.is_dead()), str(corner_victim.global_position)])

	# 2c. Killing the final living enemy via lava trap clears the wave cleanly.
	var last_guard: WrathRealmEnemy = null
	for e in stage.enemies:
		if is_instance_valid(e) and not e.health.is_dead() and e is WrathRealmEnemy:
			var we := e as WrathRealmEnemy
			if last_guard == null and we.variant != WrathRealmEnemy.Variant.AGGRESSOR:
				last_guard = we
				continue
			e.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	var living_before := stage.living_enemies()
	last_guard.global_position = Vector3(19.0, 0.06, -5.1)
	last_guard.velocity = Vector3.ZERO
	last_guard.set_physics_process(true)
	last_guard.apply_impact(Vector3(0.0, 0.0, -1.0), 18.0, 0.35)
	for _i in 45:
		await _frames(1)
		if last_guard.health.is_dead():
			break
	await _frames(4)
	_check("lava trap kill on final wave guard decrements living_enemies to zero cleanly",
		living_before == 1 and last_guard.health.is_dead() and stage.living_enemies() == 0,
		"before=%d after=%d" % [living_before, stage.living_enemies()])

	stage.queue_free()
	await _frames(4)


func _test_boss_valley_lava_trap_and_immunity_rules() -> void:
	var stage := await _make_stage("res://maps/realms/wrath_boss.tscn")
	var player := stage.player
	var boss := stage.boss

	# 3a. Summoned ground guard knocked off BossValley combat shelf into lava dies immediately (no stranded softlock).
	var summon := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	summon.variant = WrathRealmEnemy.Variant.PIERCER
	summon.position = Vector3(15.2, 0.06, 0.0)
	stage.add_child(summon)
	summon.setup(player, [], stage._firing_board)
	await _frames(2)
	summon.apply_impact(Vector3(1.0, 0.0, 0.0), 22.0, 0.55)
	for _i in 80:
		await _frames(1)
		if summon.health.is_dead():
			break
	_check("wrath_boss ground enemy knocked into U-shaped lava channel triggers lava trap kill",
		summon.health.is_dead() and summon.health.last_damage_context.get("tag") == &"lava_trap",
		"dead=%s pos=%s" % [str(summon.health.is_dead()), str(summon.global_position)])

	# 3b. Boss & flying enemies are immune to lava trap kill.
	var boss_hp_before := boss.health.health
	var flying := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	flying.variant = WrathRealmEnemy.Variant.PIERCER
	flying.is_flying = true
	flying.position = Vector3(24.0, -2.5, 0.0)
	stage.add_child(flying)
	flying.set_physics_process(false)
	await _frames(12)
	_check("Boss stays alive and flying unit is exempt from lava trap kill",
		not boss.health.is_dead() and is_equal_approx(boss.health.health, boss_hp_before)
		and not flying.health.is_dead())
	flying.queue_free()

	stage.queue_free()
	await _frames(4)


func _test_wrath_ramps_no_stall() -> void:
	var stage := await _make_stage("res://maps/realms/wrath_1.tscn")
	var player := stage.player

	# 4a. Reproduce boss screenshot: enemy on raised TransferRamp top, player beside vertical ramp wall.
	var chaser := stage.enemies[0] as WrathRealmEnemy
	chaser.global_position = Vector3(-13.0, 1.40, 7.0)
	chaser.velocity = Vector3.ZERO
	chaser.attack_phase = WrathRealmEnemy.Attack.APPROACH
	chaser.attack_left = 0.0
	player.global_position = Vector3(-9.2, 0.05, 1.5)
	chaser.set_physics_process(true)
	var descended_and_closed := false
	var start_dist := _flat_dist(chaser.global_position, player.global_position)
	for _i in 460:
		await _frames(1)
		if chaser.global_position.y <= 0.35 and _flat_dist(chaser.global_position, player.global_position) < 3.2:
			descended_and_closed = true
			break
	chaser.set_physics_process(false)
	_check("wrath_1 enemy atop TransferRamp descends via ramp mouth to player beside side wall",
		descended_and_closed,
		"pos=%s start_dist=%.2f end_dist=%.2f" % [
			str(chaser.global_position), start_dist, _flat_dist(chaser.global_position, player.global_position)])

	# 4b. Reverse direction: enemy beside TransferRamp side wall on floor climbs ramp to player on deck.
	chaser.global_position = Vector3(-9.4, 0.06, 7.0)
	chaser.velocity = Vector3.ZERO
	chaser.attack_phase = WrathRealmEnemy.Attack.APPROACH
	player.global_position = Vector3(-13.0, 1.40, 7.0)
	chaser.set_physics_process(true)
	var climbed := false
	for _i in 460:
		await _frames(1)
		if chaser.global_position.y >= 1.10 and _flat_dist(chaser.global_position, player.global_position) < 3.5:
			climbed = true
			break
	chaser.set_physics_process(false)
	_check("wrath_1 floor enemy beside TransferRamp routes to ramp mouth and climbs onto deck",
		climbed, "pos=%s" % [str(chaser.global_position)])

	# 4c. SlagLoadingDeck ramp with TippedSlagSkip: enemy crosses onto deck without snagging.
	chaser.global_position = Vector3(13.35, 0.06, 20.0)
	chaser.velocity = Vector3.ZERO
	chaser.attack_phase = WrathRealmEnemy.Attack.APPROACH
	player.global_position = Vector3(13.35, 0.06, 5.5)
	chaser.set_physics_process(true)
	var crossed_deck := false
	for _i in 420:
		await _frames(1)
		if chaser.global_position.z < 8.5:
			crossed_deck = true
			break
	chaser.set_physics_process(false)
	_check("wrath_1 enemy traverses SlagLoadingDeck past TippedSlagSkip without stalling",
		crossed_deck, "pos=%s" % [str(chaser.global_position)])

	stage.queue_free()
	await _frames(4)


func _test_targeting_cover_peek_and_last_known() -> void:
	var stage := await _make_stage("res://maps/realms/wrath_1.tscn")
	var player := stage.player

	# 5a. Wrath Reader inside 13m behind cover (KilnPillar2 at 3.85, 3.5) actively moves out to gain LOS & wind up.
	var reader := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	reader.variant = WrathRealmEnemy.Variant.READER
	reader.use_slag_boundary = true
	reader.position = Vector3(3.85, 0.06, 0.6)
	stage.add_child(reader)
	reader.setup(player, [], stage._firing_board)
	player.global_position = Vector3(3.85, 0.06, 6.8)
	await _frames(3)
	var blocked_initially := not reader._has_reader_sight()
	var start_pos := reader.global_position
	var acquired_sight := false
	for _i in 220:
		await _frames(1)
		if reader._has_reader_sight() and reader.attack_phase != WrathRealmEnemy.Attack.APPROACH:
			acquired_sight = true
			break
	_check("Wrath Reader within 13m behind cover moves out to acquire LOS instead of idling",
		blocked_initially and acquired_sight and _flat_dist(reader.global_position, start_pos) > 0.8,
		"blocked0=%s acquired=%s moved=%.2f pos=%s" % [
			str(blocked_initially), str(acquired_sight),
			_flat_dist(reader.global_position, start_pos), str(reader.global_position)])
	reader.queue_free()

	# 5b. Base Enemy in RealmStage gets FiringPositionBoard and does not stall at stale _last_known.
	var grunt := preload("res://actors/enemy/enemy.tscn").instantiate() as Enemy
	grunt.position = Vector3(0.0, 0.06, 12.0)
	stage.add_child(grunt)
	grunt.setup(player, [], stage._firing_board)
	grunt.state = Enemy.State.CHASE
	grunt._last_known = Vector3(0.0, 0.06, 11.4)
	player.global_position = Vector3(0.0, 0.06, -2.0)
	await _frames(180)
	_check("Base Enemy refreshes stale last_known and advances past FurnaceCore toward player",
		grunt._firing_board == stage._firing_board
		and _flat_dist(grunt.global_position, Vector3(0.0, 0.06, 12.0)) > 1.5,
		"pos=%s state=%d" % [str(grunt.global_position), grunt.state])
	grunt.queue_free()

	# 5c. P1-1 regression: Re-arming the same SpiteStatus twice on a surviving enemy never leaks ENEMIES mask.
	var reuse_target := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	reuse_target.variant = WrathRealmEnemy.Variant.ACCUMULATOR
	reuse_target.use_slag_boundary = true
	reuse_target.position = Vector3(0.0, 0.06, 15.0)
	stage.add_child(reuse_target)
	reuse_target.setup(player, [], stage._firing_board)
	reuse_target.set_physics_process(false)
	var reused_spite := SpiteStatus.new()
	reuse_target.add_child(reused_spite)
	reused_spite.arm(reuse_target, Vector3.RIGHT, 10.0, 0.2, {"source": player})
	var mask_armed1 := (reuse_target.collision_mask & CollisionLayers.ENEMIES) != 0
	reused_spite.cancel()
	var mask_after1 := (reuse_target.collision_mask & CollisionLayers.ENEMIES) == 0
	reused_spite.arm(reuse_target, Vector3.LEFT, 10.0, 0.2, {"source": player})
	var mask_armed2 := (reuse_target.collision_mask & CollisionLayers.ENEMIES) != 0
	reused_spite.cancel()
	var mask_after2 := (reuse_target.collision_mask & CollisionLayers.ENEMIES) == 0
	_check("SpiteStatus re-arm on same enemy restores ENEMIES mask cleanly every time",
		mask_armed1 and mask_after1 and mask_armed2 and mask_after2,
		"a1=%s c1=%s a2=%s c2=%s" % [str(mask_armed1), str(mask_after1), str(mask_armed2), str(mask_after2)])
	reuse_target.queue_free()

	# 5d. P1-2 regression: Grazing knockback on dry ground during Piercer RUSH immediately restores rim protection.
	var graze_piercer := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	graze_piercer.variant = WrathRealmEnemy.Variant.PIERCER
	graze_piercer.use_slag_boundary = true
	graze_piercer.position = Vector3(-6.5, 0.06, 4.0)
	stage.add_child(graze_piercer)
	graze_piercer.setup(player, [], stage._firing_board)
	player.global_position = Vector3(-6.5, 0.06, 14.0)
	await _frames(2)
	graze_piercer.attack_phase = WrathRealmEnemy.Attack.RUSH
	graze_piercer.attack_left = 1.4
	graze_piercer.locked_direction = Vector3(0.0, 0.0, 1.0)
	# Sideways grazing knockback on dry ground (truncates stagger to 0.08s during RUSH).
	graze_piercer.apply_impact(Vector3.RIGHT, 8.0, 0.25)
	for _i in 45:
		await _frames(1)
		if graze_piercer.health.is_dead():
			break
	_check("Grazing knockback on dry ground does not let rushing Piercer suicide into lava",
		not graze_piercer.health.is_dead() and not _inside_wrath1_pool(graze_piercer.global_position),
		"dead=%s pos=%s phase=%d" % [str(graze_piercer.health.is_dead()), str(graze_piercer.global_position), graze_piercer.attack_phase])
	graze_piercer.queue_free()

	# 5e. P1-3 regression: Reader behind 1.15m waist-high cover fires over it instead of windup-cancel looping.
	var low_wall := StaticBody3D.new()
	low_wall.collision_layer = CollisionLayers.WORLD
	low_wall.collision_mask = CollisionLayers.NONE
	low_wall.position = Vector3(0.0, 0.575, 4.0)
	var lw_col := CollisionShape3D.new()
	var lw_box := BoxShape3D.new()
	lw_box.size = Vector3(6.0, 1.15, 0.4)
	lw_col.shape = lw_box
	low_wall.add_child(lw_col)
	stage.add_child(low_wall)
	var cover_reader := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn").instantiate() as WrathRealmEnemy
	cover_reader.variant = WrathRealmEnemy.Variant.READER
	cover_reader.use_slag_boundary = true
	cover_reader.position = Vector3(0.0, 0.06, 1.5)
	stage.add_child(cover_reader)
	cover_reader.setup(player, [], stage._firing_board)
	player.global_position = Vector3(0.0, 0.06, 6.8)
	await _frames(3)
	var low_blocked := not cover_reader._line_clear(player.global_position + Vector3.UP)
	var multi_clear := cover_reader._has_reader_sight()
	var fired_bolt := false
	for _i in 90:
		await _frames(1)
		if cover_reader.attack_phase == WrathRealmEnemy.Attack.RECOVER:
			fired_bolt = true
			break
	_check("Wrath Reader fires over 1.15m waist-high cover instead of windup-cancel looping",
		low_blocked and multi_clear and fired_bolt,
		"low_blocked=%s multi_clear=%s fired=%s phase=%d" % [
			str(low_blocked), str(multi_clear), str(fired_bolt), cover_reader.attack_phase])
	cover_reader.queue_free()
	low_wall.queue_free()

	stage.queue_free()
	await _frames(4)
