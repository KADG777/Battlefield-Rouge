extends Node3D

var checks := 0
var failed := 0
var player: Player
var boss: FlawlessDoppelganger


func _ready() -> void:
	await _run()
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	OS.delay_msec(250)
	await get_tree().process_frame
	print("FLAWLESS ANTI-CAMPING: %d checks, %d failed" % [checks, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _build_spacious_arena() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = CollisionLayers.WORLD
	floor_body.collision_mask = CollisionLayers.NONE
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(64.0, 1.0, 64.0)
	collision.shape = box
	floor_body.add_child(collision)
	floor_body.position.y = -0.5
	add_child(floor_body)


func _run() -> void:
	seed(4041)
	_build_spacious_arena()
	player = preload("res://actors/player/player.tscn").instantiate()
	player.position = Vector3(0.0, 0.0, 18.0)
	add_child(player)
	player.set_process_unhandled_input(false)
	player.fragments.configure_deprivation([0, 1, 2, 3])
	for realm in 4:
		player.fragments.acquire(realm)
	player.health.max_health = 100000.0
	player.health.health = 100000.0
	player.health.max_shield = 0.0
	player.health.shield_points = 0.0

	boss = preload("res://actors/boss/flawless_doppelganger/flawless_doppelganger.tscn").instantiate()
	boss.position = Vector3.ZERO
	add_child(boss)
	boss.setup(player, [])
	player.boons.register_enemy(boss)
	boss.set_combat_active(true)
	await _frames(3)

	# 1. Endgame HP Alignment (18,000 + 9,900 = 27,900)
	_check("BASE_HEALTH raised to 18000.0",
		is_equal_approx(FlawlessDoppelganger.BASE_HEALTH, 18000.0)
		and is_equal_approx(boss.health.max_health, 18000.0))
	_check("p3_max_health() scales to 9900.0 (27900 total effective HP)",
		is_equal_approx(boss.p3_max_health(), 9900.0)
		and is_equal_approx(boss.health.max_health + boss.p3_max_health(), 27900.0))
	_check("run_speed raised to 8.6 and STRAFE_RANGE tightened to 8.5",
		is_equal_approx(boss.run_speed, 8.6)
		and is_equal_approx(FlawlessDoppelganger.STRAFE_RANGE, 8.5))
	_check("recovery and wait windows compressed (0.52 / 0.16 / 0.36 / 0.10)",
		is_equal_approx(FlawlessDoppelganger.RECOVER_WINDOW, 0.52)
		and is_equal_approx(FlawlessDoppelganger.WAIT_GAP, 0.16)
		and is_equal_approx(FlawlessDoppelganger.HIGH_PRESSURE_RECOVER, 0.36)
		and is_equal_approx(FlawlessDoppelganger.HIGH_PRESSURE_WAIT, 0.10))

	# 2. Long-range (18m) Zigzag Gap-Closer Dash
	boss.position = Vector3.ZERO
	player.position = Vector3(0.0, 0.0, 18.0)
	boss.begin_move(FlawlessDoppelganger.Move.DASH_BLADE)
	var dist_before := boss.position.distance_to(player.position)
	await _frames(90)
	var dist_after := boss.position.distance_to(player.position)
	_check("18m DASH_BLADE executes 2-segment zigzag gap-closer (zigzag=%d)" % boss.zigzag_dashes_performed,
		boss.zigzag_dashes_performed >= 1)
	_check("zigzag lunge rapidly closes 18m gap (%.2fm -> %.2fm)" % [dist_before, dist_after],
		dist_before - dist_after >= 9.0)

	# 3. Long-range (18m) GUARD engagement (breaks old <= 11m cap)
	boss.position = Vector3.ZERO
	player.position = Vector3(0.0, 0.0, 18.0)
	boss.phase = FlawlessDoppelganger.Phase.WAIT
	boss.phase_left = 5.0
	await _frames(2)
	var guard_selected := false
	for cycle_idx in 6:
		boss._cycles = cycle_idx
		boss.move_kind = FlawlessDoppelganger.Move.GUN
		if boss._choose_move() == FlawlessDoppelganger.Move.GUARD:
			guard_selected = true
			break
	_check("GUARD is selectable at 18m (breaking old <= 11m cap)", guard_selected)

	boss.position = Vector3.ZERO
	player.position = Vector3(0.0, 0.0, 18.0)
	boss.phase = FlawlessDoppelganger.Phase.WAIT
	boss.phase_left = 5.0
	boss._evade_cooldown = 3.0
	boss._reactive_guard_cooldown = 0.0
	boss.guard_blocks = 0
	boss.ripostes = 0
	await _frames(2)
	player.weapon._shoot_ray(boss.position + Vector3(0.0, 1.15, 18.0), Vector3.FORWARD)
	_check("long-range gunfire at 18m reactively raises GUARD",
		boss.phase == FlawlessDoppelganger.Phase.GUARD)
	player.weapon._shoot_ray(boss.position + Vector3(0.0, 1.15, 18.0), Vector3.FORWARD)
	_check("second long-range blocked round at 18m fires riposte and chains into DASH_BLADE",
		boss.ripostes == 1 and boss.move_kind == FlawlessDoppelganger.Move.DASH_BLADE)

	# 4. Predictive Burst Suppression (GUN) against laterally moving player at 18m
	boss.position = Vector3.ZERO
	player.position = Vector3(0.0, 0.0, 18.0)
	player.set_physics_process(false)
	player.velocity = Vector3(10.0, 0.0, 0.0)
	boss._clear_bullets()
	boss.predictive_shots_fired = 0
	boss.last_predicted_aim_point = Vector3.ZERO
	boss.begin_move(FlawlessDoppelganger.Move.GUN)
	await _frames(65)
	var led_bullet_found := false
	for ref in boss._owned:
		var b := ref.get_ref() as FlawlessBullet
		if is_instance_valid(b):
			var fwd := -b.global_transform.basis.z
			if fwd.x > 0.08:
				led_bullet_found = true
				break
	_check("GUN burst applies velocity-led predictive aim against lateral strafing (led=%d, aim_x=%.2f)" % [boss.predictive_shots_fired, boss.last_predicted_aim_point.x],
		boss.predictive_shots_fired >= 2 and boss.last_predicted_aim_point.x > player.position.x + 1.5 and led_bullet_found)
	player.velocity = Vector3.ZERO
	player.set_physics_process(true)

	# 5. P2 (< 55% HP) Mind-Phantom summons 1 phantom (capped at 1) with anti-plastic shader
	boss.position = Vector3.ZERO
	player.position = Vector3(0.0, 0.0, 12.0)
	boss.health.health = boss.health.max_health * 0.45
	boss._phantom_cooldown = 0.25
	await _frames(30)
	var p2_live := boss.living_phantoms()
	_check("P2 (< 55%% HP) naturally summons 1 FlawlessPhantom (live=%d)" % p2_live.size(),
		p2_live.size() == 1 and boss.phantoms_spawned >= 1)
	var extra_p2 := boss.spawn_mind_phantom()
	_check("P2 strictly caps living phantoms at 1",
		extra_p2 == null and boss.living_phantoms().size() == 1)

	var p1: FlawlessPhantom = p2_live[0] if p2_live.size() > 0 else null
	var shader_ok := false
	if p1 != null and is_instance_valid(p1.phantom_material) and p1.phantom_material.shader != null:
		shader_ok = p1.phantom_material.shader.resource_path.ends_with("flawless_phantom.gdshader")
	var all_meshes_shader := true
	if p1 != null and is_instance_valid(p1.visual):
		for child in p1.visual.find_children("*", "MeshInstance3D", true, false):
			var mi := child as MeshInstance3D
			if mi.visible and not (mi.material_override is ShaderMaterial):
				all_meshes_shader = false
	_check("Mind-Phantom uses flawless_phantom.gdshader ShaderMaterial and non-boss 1200 HP contract",
		p1 != null and shader_ok and all_meshes_shader and not p1.is_boss
		and is_equal_approx(p1.health.max_health, 1200.0))

	# 6. Phantom actively chases, winds up, lunges and slashes in melee
	if p1 != null:
		p1.position = Vector3(0.0, 0.0, 5.0)
		player.position = Vector3(0.0, 0.0, 11.5)
		await _frames(110)
		_check("Mind-Phantom actively chases and executes melee lunge + slash (lunges=%d, slashes=%d)" % [p1.lunges_performed, p1.slashes_performed],
			p1.lunges_performed >= 1 and p1.slashes_performed >= 1)

		# Slaying phantom triggers respawn cooldown (does not spawn infinitely)
		p1.health.apply_damage(9999.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
		await _frames(30)
		_check("slaying P2 phantom starts 12s respawn cooldown instead of instant respawn",
			boss.living_phantoms().is_empty() and boss._phantom_cooldown > 10.0)

	# 7. P3 Shattered Crown allows up to 2 phantoms (capped at 2) + Anti-plastic Echo Beam
	boss.position = Vector3.ZERO
	player.position = Vector3(0.0, 0.0, 12.0)
	boss.phase = FlawlessDoppelganger.Phase.WAIT
	boss.phase_left = 5.0
	await _frames(2)
	boss.apply_extreme_measures(4)
	boss.health.apply_damage(boss.health.max_health * 2.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	_check("P3 awakening triggers at EM rank 4 with 9900 HP",
		boss.crown_stage == FlawlessDoppelganger.CrownStage.P3_AWAKENING
		and is_equal_approx(boss.health.health, 9900.0))
	boss._tick_p3_awakening(FlawlessDoppelganger.P3_AWAKENING_DURATION + 0.1)
	_check("P3 Shattered Crown becomes active",
		boss.crown_stage == FlawlessDoppelganger.CrownStage.P3_SHATTERED_CROWN)

	# Verify anti-plastic ShaderMaterial on Fear Echo Beam
	boss._echo_cursor = FlawlessDoppelganger.EchoKind.FEAR_PRISM_BEAM
	boss.trigger_next_echo()
	var beam := boss.get_node_or_null("PrideEchoBeam") as MeshInstance3D
	var beam_path := ""
	if beam != null and beam.material_override is ShaderMaterial and (beam.material_override as ShaderMaterial).shader != null:
		beam_path = (beam.material_override as ShaderMaterial).shader.resource_path
	var beam_shader_ok := beam != null and beam_path.ends_with("vfx_weapon_beam.gdshader")
	_check("P3 Fear Echo beam uses ShaderMaterial (vfx_weapon_beam.gdshader) outside Model subtree (beam=%s, path=%s)" % [str(beam != null), beam_path],
		beam_shader_ok and boss.visual.find_child("PrideEchoBeam", true, false) == null)

	var p3_a := boss.spawn_mind_phantom()
	var p3_b := boss.spawn_mind_phantom()
	var p3_c := boss.spawn_mind_phantom()
	_check("P3 Shattered Crown allows 2 phantoms and strictly caps at 2 (live=%d)" % boss.living_phantoms().size(),
		p3_a != null and p3_b != null and p3_c == null and boss.living_phantoms().size() == 2)

	# 8. Main boss death cleans up all phantoms
	boss.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(4)
	_check("main boss death cleans up all living phantoms",
		boss.health.is_dead() and boss.living_phantoms().is_empty()
		and not is_instance_valid(p3_a) and not is_instance_valid(p3_b))


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _check(label: String, ok: bool) -> void:
	checks += 1
	failed += 0 if ok else 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
