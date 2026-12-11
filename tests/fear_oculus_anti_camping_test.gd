extends Node3D

var checks := 0
var failures := 0
var arena: Node3D
var player: Player
var boss: FearOculus


func _ready() -> void:
	seed(40419)
	await _run_checks()
	get_tree().paused = false
	for child in get_children():
		_stop_audio(child)
		child.queue_free()
	await get_tree().process_frame
	OS.delay_msec(200)
	await get_tree().process_frame
	print("FEAR OCULUS ANTI-CAMPING: %s (%d checks, %d failures)" % [
		"ALL PASSED" if failures == 0 else "FAIL", checks, failures
	])
	get_tree().quit(0 if failures == 0 else 1)


func _run_checks() -> void:
	arena = Node3D.new()
	arena.name = "AntiCampingArena"
	add_child(arena)
	_add_box(arena, Vector3(0.0, -0.5, 0.0), Vector3(60.0, 1.0, 60.0))

	player = preload("res://actors/player/player.tscn").instantiate() as Player
	player.position = Vector3(0.0, 0.02, 8.0)
	arena.add_child(player)
	player.set_physics_process(false)
	player.dash.set_physics_process(false)
	player.stats.set_modifier(&"test_no_shield", {Stats.MAX_SHIELD: {"mul": 0.0}})
	player.health.max_health = 500.0
	player.health.health = 500.0

	boss = preload("res://actors/boss/fear_oculus/fear_oculus.tscn").instantiate() as FearOculus
	boss.position = Vector3(0.0, 0.0, -8.0)
	arena.add_child(boss)
	boss.setup(player, [])
	boss.set_physics_process(false)
	await _frames(3)

	# 1. HP alignment & P2 shield + anti-plastic CuttingBeam material check
	_check("BASE_HEALTH == 6000.0 and max_health == 6000.0",
		is_equal_approx(FearOculus.BASE_HEALTH, 6000.0) and is_equal_approx(boss.health.max_health, 6000.0))
	_check("cutting beam uses ShaderMaterial (zero unshaded StandardMaterial3D)",
		boss._beam_material is ShaderMaterial and not _has_unshaded_standard_material(boss._beam))
	_check("sniper lock beam uses ShaderMaterial (zero unshaded StandardMaterial3D)",
		boss._sniper_beam_material is ShaderMaterial and not _has_unshaded_standard_material(boss._sniper_beam))

	# 2. SNIPER_LOCK state machine: TRACKING -> LOCKED -> FIRED, tracking + cover occlusion + damage
	_check("start_attack(4) enters SNIPER_LOCK TRACKING",
		boss.start_attack(FearOculus.AttackKind.SNIPER_LOCK)
		and boss.attack_kind == FearOculus.AttackKind.SNIPER_LOCK
		and boss.sniper_state == FearOculus.SniperState.TRACKING)

	boss.advance_attack(0.25)
	var dir_initial: Vector3 = boss._locked_direction
	player.position = Vector3(4.5, 0.02, 8.0)
	boss.advance_attack(0.30)
	var dir_tracked: Vector3 = boss._locked_direction
	_check("TRACKING continuously updates laser direction toward moving player",
		boss.sniper_state == FearOculus.SniperState.TRACKING
		and boss._sniper_beam.visible
		and dir_tracked.dot(dir_initial) < 0.995)

	# Advance into LOCKED phase
	var to_locked := boss.sniper_track_duration() - boss.phase_time + 0.08
	boss.advance_attack(to_locked)
	var dir_at_lock: Vector3 = boss._locked_direction
	player.position = Vector3(-4.5, 0.02, 8.0)
	boss.advance_attack(0.10)
	_check("LOCKED freezes aim direction and intensifies sniper beam shader",
		boss.sniper_state == FearOculus.SniperState.LOCKED
		and boss._locked_direction.is_equal_approx(dir_at_lock)
		and is_equal_approx(float(boss._sniper_beam_material.get_shader_parameter("heat")), 1.0))

	# Move player back onto locked ray line, place cover between boss & player -> blocked!
	player.position = Vector3(4.5, 0.02, 8.0)
	var cover := _add_box(arena, Vector3(2.25, 3.0, 0.0), Vector3(8.0, 8.0, 0.8))
	await _frames(2)
	var hp_before := player.health.health
	var to_fire := boss.windup() - boss.phase_time + 0.02
	boss.advance_attack(to_fire)
	_check("SNIPER_LOCK transitions to FIRED and WORLD cover blocks sniper damage",
		boss.sniper_state == FearOculus.SniperState.FIRED
		and boss.sniper_shots_fired == 1
		and is_equal_approx(player.health.health, hp_before))
	cover.queue_free()
	await _frames(2)

	# Fire exposed SNIPER_LOCK -> deals damage & spawns shader discharge beam
	player.position = Vector3(0.0, 0.02, 8.0)
	hp_before = player.health.health
	boss.start_attack(FearOculus.AttackKind.SNIPER_LOCK)
	boss.advance_attack(boss.sniper_track_duration() + 0.05)
	boss.advance_attack(boss.sniper_lock_duration() + 0.02)
	var discharge := arena.get_node_or_null("SniperDischargeFx")
	_check("exposed SNIPER_LOCK deals damage and spawns shader discharge beam",
		boss.sniper_state == FearOculus.SniperState.FIRED
		and boss.sniper_shots_fired == 2
		and is_equal_approx(hp_before - player.health.health, FearOculus.SNIPER_BEAM_DAMAGE)
		and discharge != null and not _has_unshaded_standard_material(discharge))

	# Verify rotation: GAZE(0) -> SNIPER_LOCK(4) -> BEAM(1) -> RING(2) -> GAZE(0)
	_check("attack rotation order is 0 -> 4 -> 1 -> 2 -> 0",
		boss._next_attack_kind(0) == 4
		and boss._next_attack_kind(4) == 1
		and boss._next_attack_kind(1) == 2
		and boss._next_attack_kind(2) == 0)

	# 3. Anti-corner flank ambush blink + shader ghost + accelerated E-A ring barrage
	player.position = Vector3(0.0, 0.02, 0.0)
	player.rotation = Vector3.ZERO
	boss.global_position = Vector3(0.0, 0.0, -10.0)
	var flank_ok := boss.try_flank_blink()
	var flank_dist := Vector2(boss.global_position.x - player.global_position.x, boss.global_position.z - player.global_position.z).length()
	var fwd := boss._player_forward_xz()
	var to_boss := Vector3(boss.global_position.x - player.global_position.x, 0.0, boss.global_position.z - player.global_position.z).normalized()
	var flank_deg := rad_to_deg(acos(clampf(fwd.dot(to_boss), -1.0, 1.0)))
	var on_anchor := false
	for anchor: Vector3 in FearOculus.BLINK_ANCHORS:
		if Vector2(anchor.x - boss.global_position.x, anchor.z - boss.global_position.z).length() < 0.75:
			on_anchor = true
	_check("try_flank_blink teleports off fixed anchors to 9-12m flank/rear angle",
		flank_ok and not on_anchor
		and flank_dist >= FearOculus.FLANK_BLINK_MIN_DIST - 0.2
		and flank_dist <= FearOculus.FLANK_BLINK_MAX_DIST + 0.2
		and flank_deg >= 74.0 and flank_deg <= 162.0
		and boss.flank_blinks_performed == 1)
	_check("blink afterimage uses ShaderMaterial (zero unshaded StandardMaterial3D)",
		boss.visual.ghosts.size() >= 1 and not _has_unshaded_standard_material(boss.visual.ghosts[0]))

	boss._free_projectiles()
	boss.start_attack(FearOculus.AttackKind.RING)
	boss.advance_attack(boss.windup() + 0.02)
	var sample_proj := boss._projectiles[0].get_ref() as Projectile if not boss._projectiles.is_empty() else null
	var has_ea_bolt := sample_proj != null and sample_proj.get_node_or_null("FearCrystalBolt") != null \
		and sample_proj.get_node_or_null("FearBoltTrail") != null \
		and not _has_unshaded_standard_material(sample_proj)
	_check("accelerated ring barrage fires 24 bolts at >= 24 m/s with E-A shader visuals",
		boss._projectiles.size() == 24
		and sample_proj != null and sample_proj.speed >= 24.0
		and has_ea_bolt)

	# Clear existing ring wisps before threshold checks
	boss._dismiss_wisps()
	await _frames(2)

	# 4. 66% / 33% HP threshold Mirror Clone + Wisp Swarm + P2 shield (900.0)
	boss.health.apply_damage(boss.health.max_health * 0.35, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(2)
	var mirrors_66 := boss.living_mirrors()
	var wisps_66 := boss.living_wisps()
	_check("66% HP threshold spawns 1 targetable Mirror Clone + 4 wisps",
		boss.threshold_waves_triggered == 1
		and mirrors_66.size() == 1
		and wisps_66.size() == 4
		and is_equal_approx(mirrors_66[0].health.max_health, FearOculusMirror.BASE_HEALTH)
		and not _has_unshaded_standard_material(mirrors_66[0]))

	var mirror := mirrors_66[0]
	var mirror_shots := mirror.fire_sync_salvo(player)
	var mirror_ea_ok := mirror_shots.size() == 3 \
		and mirror_shots[0].speed >= 24.0 \
		and mirror_shots[0].get_node_or_null("MirrorCrystalBolt") != null \
		and not _has_unshaded_standard_material(mirror_shots[0])
	_check("Mirror Clone fires 3-shot synchronized crossfire salvo with E-A shader visuals",
		mirror_ea_ok and mirror.salvos_fired == 1)

	# Drop past 50% (P2 shield == 900.0) and 33% (second wave; mirror capped at 1, wisps capped at 6)
	boss.health.apply_damage(boss.health.max_health * 0.16, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	_check("50% HP triggers P2 with 900.0 non-regen shield",
		boss.boss_phase == 2 and is_equal_approx(boss.health.max_shield, 900.0)
		and is_equal_approx(boss.health.shield_points, 900.0)
		and boss.health.shield_regeneration_rate == 0.0)
	boss.health.break_shield()
	boss.health.apply_damage(boss.health.max_health * 0.20, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(2)
	_check("33% HP threshold respects strict caps (MAX_MIRRORS == 1, MAX_WISPS == 6)",
		boss.threshold_waves_triggered == 2
		and boss.living_mirrors().size() == 1
		and boss.living_wisps().size() <= FearOculus.MAX_WISPS
		and boss.living_wisps().size() >= 4)

	# Verify Mirror Clone can be shot and destroyed by player via Hitbox
	var mirror_hitbox := boss.living_mirrors()[0].get_node("MirrorHitbox") as Hitbox
	var mirror_hitbox_layer := mirror_hitbox.collision_layer
	mirror_hitbox.apply_hit(FearOculusMirror.BASE_HEALTH + 50.0, player)
	await _frames(2)
	_check("Mirror Clone is targetable on HITBOXES and destroys cleanly when shot",
		mirror_hitbox_layer == CollisionLayers.HITBOXES
		and boss.living_mirrors().is_empty())

	# Respawn mirror directly to test boss death cleanup of mirrors + wisps + beams + projectiles
	boss._spawn_mirror_clone()
	boss.start_attack(FearOculus.AttackKind.SNIPER_LOCK)
	boss.advance_attack(0.2)
	boss.health.apply_damage(10000.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(2)
	_check("boss death cancels sniper lock and cleans up mirrors, wisps, beams, and projectiles",
		boss.state == Enemy.State.DEAD
		and boss.sniper_state == FearOculus.SniperState.IDLE
		and not boss._beam.visible
		and not boss._sniper_beam.visible
		and boss.living_mirrors().is_empty()
		and boss.living_wisps().is_empty()
		and boss._projectiles.is_empty())


func _has_unshaded_standard_material(root: Node) -> bool:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.visible:
			var mat := mi.material_override
			if mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
				mat = mi.mesh.surface_get_material(0)
			if mat is StandardMaterial3D and (mat as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				return true
	for child in root.get_children():
		if _has_unshaded_standard_material(child):
			return true
	return false


func _add_box(parent: Node, pos: Vector3, sz: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = CollisionLayers.WORLD
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = sz
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)
	return body


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
	print("%s %s" % ["PASS" if passed else "FAIL", label])


func _stop_audio(node: Node) -> void:
	if node is AudioStreamPlayer or node is AudioStreamPlayer3D:
		node.stop()
		node.stream = null
	for child in node.get_children():
		_stop_audio(child)
