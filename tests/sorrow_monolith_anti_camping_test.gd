extends Node3D

var checks := 0
var failed := 0
var realm: SorrowRealm
var player: Player
var boss: SorrowMonolith


func _ready() -> void:
	await _run()
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	OS.delay_msec(250)
	await get_tree().process_frame
	print("SORROW ANTI-CAMPING: %d checks, %d failed" % [checks, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _run() -> void:
	realm = SorrowRealm.new()
	realm.name = "Geometry"
	realm.boss_arena = true
	add_child(realm)
	player = preload("res://actors/player/player.tscn").instantiate()
	player.position = Vector3(4.0, 0.05, 8.0)
	add_child(player)
	player.stats.set_modifier(&"test_no_shield", {Stats.MAX_SHIELD: {"mul": 0.0}})
	player.health.max_health = 10000.0
	player.health.health = 10000.0
	realm.set_player(player)

	boss = preload("res://actors/boss/sorrow_monolith/sorrow_monolith.tscn").instantiate()
	boss.arena = realm
	add_child(boss)
	boss.setup(player, [])
	player.boons.register_enemy(boss)
	await _frames(4)

	# 1. Base HP & stats alignment
	_check(
		"base health aligned to 6000 and upgraded movement/reach constants",
		is_equal_approx(SorrowMonolith.BASE_HEALTH, 6000.0)
			and is_equal_approx(boss.health.max_health, 6000.0)
			and is_equal_approx(boss.health.health, 6000.0)
			and SorrowMonolith.SWIM_SPEED >= 4.8
			and SorrowMonolith.SLAP_REACH >= 4.8
			and SorrowMonolith.SLAP_LUNGE >= 5.5
			and SorrowMonolith.BREACH_RADIUS >= 5.0
	)

	# 2. Dive & Breach direct tracking (away from fixed channel nodes) + surface_y ShaderMaterial + 5.2m radius hit
	var off_channel_spot := Vector3(5.5, 0.05, 4.5)
	player.recover_from_fall(off_channel_spot)
	player.velocity = Vector3(6.0, 0.0, 0.0)
	boss.start_submerge()
	await _frames(26)
	var breach_mark := boss._breach_point
	var expected_lead_x := off_channel_spot.x + 6.0 * SorrowMonolith.BREACH_LEAD_TIME
	var breach_sy := BoonVfxStyle.surface_y(self, breach_mark, 0.04)
	var caustic_child := boss.tell.get_node_or_null("BreachCausticRing") as MeshInstance3D if is_instance_valid(boss.tell) else null
	_check(
		"dive breach locks directly onto player XZ with velocity lead away from old waypoints",
		breach_mark != Vector3.INF
			and absf(breach_mark.x - expected_lead_x) < 1.2
			and absf(breach_mark.z - off_channel_spot.z) < 1.2
	)
	_check(
		"breach warning VFX sits >= surface_y with ShaderMaterial and caustic ring",
		is_instance_valid(boss.tell)
			and boss.tell.material_override is ShaderMaterial
			and boss.tell.global_position.y >= breach_sy - 0.005
			and is_instance_valid(caustic_child)
			and caustic_child.material_override is ShaderMaterial
	)
	# Place player 4.5m from breach center (outside old 3.2m, inside new 5.2m) to verify expanded radius
	player.velocity = Vector3.ZERO
	player.recover_from_fall(Vector3(breach_mark.x + 4.5, 0.05, breach_mark.z))
	var hp_before := player.health.health
	await _frames(78)
	var crest_splashes := get_children().filter(func(n: Node): return n is SorrowMonolith.BreachCrestSplash)
	_check(
		"expanded breach radius >= 5.0m hits player at 4.5m and spawns breaking crest ShaderMaterial",
		boss.breaches_released == 1
			and player.health.health == hp_before - SorrowMonolith.BREACH_DAMAGE
			and player.health.last_damage_context.get("tag") == &"sorrow_breach"
			and crest_splashes.size() >= 1
			and (crest_splashes[0].get_node("BreachCrestSplashMesh") as MeshInstance3D).material_override is ShaderMaterial
	)
	await _frames(45)

	# Verify SorrowTide fin-slap shock ring also uses ShaderMaterial + surface_y (zero StandardMaterial3D)
	boss._water_shock(Vector3(0.0, 0.05, 8.0))
	await _frames(2)
	var shocks := get_children().filter(func(n: Node): return n is SorrowTide)
	var shock_ok := shocks.size() >= 1
	if shock_ok:
		var shock := shocks[shocks.size() - 1] as SorrowTide
		var shock_sy := BoonVfxStyle.surface_y(self, shock.global_position, 0.03)
		shock_ok = shock.ring.material_override is ShaderMaterial and shock.ring.global_position.y >= shock_sy - 0.005
	_check("sorrow_tide shock ring uses ShaderMaterial above surface_y (no unshaded StandardMaterial3D)", shock_ok)
	boss._clear_owned()
	await _frames(2)

	# 3. Predictive Tracking Water Pillar Chain-Bursts (Move.RAIN)
	player.health.health = player.health.max_health
	player.recover_from_fall(Vector3(-3.0, 0.05, 9.0))
	var pillars_before := boss.pillars_released
	boss.begin_move(SorrowMonolith.Move.RAIN)
	# Move player steadily right during windup and chain
	player.set_physics_process(false)
	player.velocity = Vector3(5.0, 0.0, 0.0)
	await _frames(68)
	var first_pillars := get_children().filter(func(n: Node): return n is SorrowWaterPillar)
	var p1_ok := first_pillars.size() >= 1
	var p1_pos := Vector3.ZERO
	if p1_ok:
		var pil := first_pillars[0] as SorrowWaterPillar
		p1_pos = pil.global_position
		var pil_sy := BoonVfxStyle.surface_y(self, pil.global_position, 0.04)
		p1_ok = pil.pillar_state == SorrowWaterPillar.PillarState.TELEGRAPH \
			and pil.telegraph_mesh.material_override is ShaderMaterial \
			and pil.pillar_mesh.material_override is ShaderMaterial \
			and pil.base_pool_mesh.material_override is ShaderMaterial \
			and pil.global_position.y >= pil_sy - 0.005 \
			and pil.global_position.x > player.global_position.x + 1.0
	_check("RAIN spawns predictive SorrowWaterPillar ahead of moving player with ShaderMaterial at surface_y", p1_ok)
	# Advance player along trajectory and wait for chain bursts + eruption
	player.global_position = p1_pos
	hp_before = player.health.health
	await _frames(40)
	var p1_erupted := false
	for node in get_children():
		if node is SorrowWaterPillar and (node as SorrowWaterPillar).erupted:
			p1_erupted = true
			break
	_check(
		"water pillar transitions to ERUPTING and damages player inside radius",
		p1_erupted and player.health.health < hp_before
	)
	player.global_position = Vector3(5.0, 0.05, 9.0)
	await _frames(80)
	_check(
		"phase 1 RAIN completes predictive 5-pillar chain",
		boss.pillars_released - pillars_before == SorrowMonolith.PILLAR_COUNT_P1
	)
	player.set_physics_process(true)
	boss._clear_owned()
	await _frames(2)

	# 4. Cross-Arena Low-Altitude Tsunami Wave Wall (grounded hit, jump clear, dash clear)
	boss.set_physics_process(false)
	player.set_physics_process(false)
	player.health.health = player.health.max_health
	player.global_position = Vector3(0.0, 0.05, 10.0)
	var wall_hit := SorrowTsunamiWall.new()
	wall_hit.source = boss
	wall_hit.target = player
	wall_hit.arena = realm
	wall_hit.water_level = boss.raised_water
	wall_hit.travel_dir = Vector3.BACK
	add_child(wall_hit)
	wall_hit.global_position = Vector3(0.0, 0.05, 4.0)
	await _frames(2)
	var wall_sy := BoonVfxStyle.surface_y(self, wall_hit.global_position, 0.03)
	_check(
		"SorrowTsunamiWall spans >= 28m, sits >= surface_y with ShaderMaterial crest and wake",
		wall_hit.wall_width >= 28.0
			and wall_hit.global_position.y >= wall_sy - 0.005
			and wall_hit.crest_mesh_instance.material_override is ShaderMaterial
			and wall_hit.wake_mesh_instance.material_override is ShaderMaterial
	)
	hp_before = player.health.health
	await _frames(35)
	_check(
		"tsunami wall damages grounded non-dashing player",
		wall_hit.hit_player
			and is_equal_approx(player.health.health, hp_before - SorrowTsunamiWall.WALL_DAMAGE)
			and player.health.last_damage_context.get("tag") == &"sorrow_tsunami_wall"
	)
	wall_hit.queue_free()
	await _frames(2)

	# Counterplay A: Real physics Jump input clears the wall even at P2 high-tide water (0.95m)
	player.set_physics_process(true)
	player.health.health = player.health.max_health
	realm.set_water_level(0.95)
	player.recover_from_fall(Vector3(0.0, 0.05, 10.0))
	await _frames(4)
	var wall_jump := SorrowTsunamiWall.new()
	wall_jump.source = boss
	wall_jump.target = player
	wall_jump.arena = realm
	wall_jump.water_level = 0.95
	wall_jump.travel_dir = Vector3.BACK
	add_child(wall_jump)
	wall_jump.global_position = Vector3(0.0, 0.05, 6.2)
	hp_before = player.health.health
	Input.action_press("jump")
	await _frames(1)
	Input.action_release("jump")
	var peak_y := player.global_position.y
	for _jf in 34:
		await _frames(1)
		peak_y = maxf(peak_y, player.global_position.y)
	_check(
		"real physics jump input clears P2 high-tide tsunami wave wall with zero damage (peak_y=%.2f)" % peak_y,
		peak_y >= 0.65 and not wall_jump.hit_player and player.health.health == hp_before
	)
	wall_jump.queue_free()
	realm.set_water_level(boss.raised_water)
	await _frames(2)

	# Counterplay B: Dashing through wave wall avoids all damage
	player.set_physics_process(true)
	player.health.health = player.health.max_health
	player.recover_from_fall(Vector3(0.0, 0.05, 10.0))
	var wall_dash := SorrowTsunamiWall.new()
	wall_dash.source = boss
	wall_dash.target = player
	wall_dash.arena = realm
	wall_dash.water_level = boss.raised_water
	wall_dash.travel_dir = Vector3.BACK
	add_child(wall_dash)
	wall_dash.global_position = Vector3(0.0, 0.05, 7.6)
	hp_before = player.health.health
	var dashed := player.dash.try_dash()
	await _frames(22)
	_check("dashing through tsunami wave wall avoids all damage", dashed and not wall_dash.hit_player and player.health.health == hp_before)
	wall_dash.queue_free()
	boss.set_physics_process(true)
	await _frames(2)

	# 5. Tidal Escort Summons at 66% and 33% HP + P2 shield 900.0 + cap <= 4 + death cleanup
	player.recover_from_fall(Vector3(0.0, 0.05, 10.0))
	# Drop to 65% HP (3900 / 6000) -> triggers 66% threshold (1 Corroder + 1 Mourner)
	boss.health.apply_damage(boss.health.health - 3900.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(3)
	var wave1 := boss.active_tidal_minions()
	var w1_corroders := wave1.filter(func(m: SorrowRealmEnemy): return m.variant == 0).size()
	var w1_mourners := wave1.filter(func(m: SorrowRealmEnemy): return m.variant == 2).size()
	_check(
		"66% HP threshold summons 1 Corroder (0) and 1 Mourner (2)",
		wave1.size() == 2 and w1_corroders == 1 and w1_mourners == 1
	)

	# Drop to 50% HP (3000 / 6000) -> triggers Phase 2 with 900.0 non-regen shield
	boss.health.apply_damage(boss.health.health - 3000.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(2)
	_check(
		"phase 2 grants 900.0 non-regenerating shield (15% of 6000)",
		boss.boss_phase == 2
			and is_equal_approx(boss.health.max_shield, 900.0)
			and is_equal_approx(boss.health.shield_points, 900.0)
			and boss.health.shield_regeneration_rate == 0.0
	)

	# Verify Phase 2 TIDE also sweeps a SorrowTsunamiWall
	var walls_before := boss.tsunami_walls_released
	boss.begin_move(SorrowMonolith.Move.TIDE)
	await _frames(62)
	_check("phase 2 TIDE also unleashes a cross-arena SorrowTsunamiWall", boss.tsunami_walls_released == walls_before + 1)

	# Drop to 30% HP (1800 / 6000) while 2 minions are still alive -> cap keeps alive <= 4
	boss.health.apply_damage(boss.health.health - 1800.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(3)
	var wave2 := boss.active_tidal_minions()
	_check(
		"33% HP threshold summons escorts while enforcing MAX_TIDAL_MINIONS <= 4 cap",
		wave2.size() >= 3 and wave2.size() <= SorrowMonolith.MAX_TIDAL_MINIONS
	)

	# Spawn a pillar and wall right before boss death to verify full teardown
	boss._spawn_water_pillar(Vector3(2.0, 0.05, 8.0))
	boss._spawn_tsunami_wall()
	await _frames(2)
	boss.health.apply_damage(10000.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(5)
	var leftover_pillars := get_children().filter(func(n: Node): return n is SorrowWaterPillar)
	var leftover_walls := get_children().filter(func(n: Node): return n is SorrowTsunamiWall)
	var leftover_minions := get_children().filter(func(n: Node): return n is SorrowRealmEnemy and n != boss)
	_check(
		"boss death cleans up all water pillars, tsunami walls, and tidal minions",
		boss._owned.is_empty()
			and boss.active_tidal_minion_count() == 0
			and leftover_pillars.is_empty()
			and leftover_walls.is_empty()
			and leftover_minions.is_empty()
	)

	# 6. Verify lethal-from-full guard prevents escort summons and phase 2
	var fresh := preload("res://actors/boss/sorrow_monolith/sorrow_monolith.tscn").instantiate() as SorrowMonolith
	fresh.arena = realm
	fresh.position = Vector3(-6.0, 0.0, 0.0)
	add_child(fresh)
	fresh.setup(player, [])
	fresh.set_physics_process(false)
	fresh.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(2)
	_check(
		"lethal-from-full guard suppresses phase 2 and all escort summons",
		fresh.boss_phase == 1 and fresh.minions_summoned == 0 and fresh.active_tidal_minion_count() == 0
	)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _check(label: String, ok: bool) -> void:
	checks += 1
	failed += 0 if ok else 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
