extends Node3D
## Headless verification for:
## 1) Dedicated Depth 0..3 Boss scaling (Sloth/Wrath 8400->27000 HP, Pride exempt at 1.0x)
## 2) Sloth Colossus anti-camp (>18m Gravity Anchor Well + >=40m predictive cannon,
##    70%/35% shootable Shield Pylons with 20%/pylon cap 50% DR, P2 full-arena ring)
## 3) Wrath Spire anti-camp (>13m full-range zigzag flame dash with per-segment re-lock,
##    landing fan barrage, 0.45-0.65s recovery, 65%/30% Piercer summons capped at 4)

const SLOTH_STAGE := preload("res://maps/realms/sloth_boss.tscn")
const WRATH_STAGE := preload("res://maps/realms/wrath_boss.tscn")
const FLAWLESS_SCENE := preload("res://actors/boss/flawless_doppelganger/flawless_doppelganger.tscn")
const SLOTH_BENCH := preload("res://tests/sloth_colossus_bench.tscn")
const PLAYER_SCENE := preload("res://actors/player/player.tscn")

var _checks := 0
var _failed := 0


func _ready() -> void:
	await _run()
	for child in get_children():
		child.queue_free()
	await _frames(3)
	OS.delay_msec(200)
	await get_tree().process_frame
	print("BOSS_DEPTH_SCALING_ANTI_CAMP: %s (%d checks, %d failed)" % [
		"PASS" if _failed == 0 else "FAIL", _checks, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _run() -> void:
	var saved_deprivations := RunDirector.deprivations.duplicate()
	RunDirector.deprivations.clear()

	await _test_depth_scaling_and_pride_exemption()
	await _test_sloth_anti_camp_and_pylons()
	await _test_wrath_anti_camp_and_summons()

	RunDirector.deprivations = saved_deprivations


func _test_depth_scaling_and_pride_exemption() -> void:
	var expected_hp := [8400.0, 13200.0, 19200.0, 27000.0]
	var expected_tempo := [1.15, 1.28, 1.42, 1.55]

	for d in 4:
		var stage := (SLOTH_STAGE if d % 2 == 0 else WRATH_STAGE).instantiate() as RealmStage
		stage.campaign = true
		stage.hp_multiplier = RunDirector.hp_scale(d)
		stage.difficulty_multiplier = RunDirector.damage_scale(d)
		stage.tempo_multiplier = RunDirector.tempo_scale(d, [])
		stage.configure_run(d, [], [], 100.0, [])
		add_child(stage)
		stage.player.set_physics_process(false)
		stage.boss.set_physics_process(false)
		await _frames(3)

		_check("depth %d realm boss HP scales to %.0f (got %.1f)" % [d, expected_hp[d], stage.boss.health.max_health],
			is_equal_approx(stage.boss.health.max_health, expected_hp[d]))
		_check("depth %d realm boss tempo scales to %.2f (got %.2f)" % [d, expected_tempo[d], stage.boss.realm_tempo_scale],
			is_equal_approx(stage.boss.realm_tempo_scale, expected_tempo[d]))
		_check("depth %d realm boss uses dedicated boss damage scale (%.2f)" % [d, stage.boss.realm_damage_scale],
			is_equal_approx(stage.boss.realm_damage_scale, RunDirector.boss_damage_scale(d)))

		if d == 3:
			# Verify Pride (FlawlessDoppelganger) is NEVER multiplied by Depth 3 4.5x!
			var pride := FLAWLESS_SCENE.instantiate() as FlawlessDoppelganger
			pride.position = Vector3(4.0, 0.0, -4.0)
			stage.add_child(pride)
			pride.set_physics_process(false)
			stage._register_actor(pride)
			_check("Pride (FlawlessDoppelganger) keeps 1.0x independent HP on Depth 3 (got %.1f)" % pride.health.max_health,
				is_equal_approx(pride.health.max_health, FlawlessDoppelganger.BASE_HEALTH)
				and is_equal_approx(pride.realm_hp_scale, 1.0))

			# Verify boss escorts still use normal HP_SCALES (2.05x), NOT BOSS_HP_SCALES (4.5x).
			stage._spawn_boss_escorts()
			await _frames(2)
			_check("Depth 3 boss escorts use normal HP_SCALES (2.05x), not boss 4.5x",
				stage.boss_escorts.size() == 2
				and is_equal_approx(stage.boss_escorts[0].realm_hp_scale, RunDirector.HP_SCALES[3]))

		stage.queue_free()
		await _frames(3)

	# Verify Sloth deprivation adds SLOTH_HASTE (+0.12) to boss tempo without double-stacking.
	var hasted_stage := WRATH_STAGE.instantiate() as RealmStage
	hasted_stage.campaign = true
	hasted_stage.hp_multiplier = RunDirector.hp_scale(2)
	hasted_stage.difficulty_multiplier = RunDirector.damage_scale(2)
	hasted_stage.tempo_multiplier = RunDirector.tempo_scale(2, [0])
	hasted_stage.tempo_includes_sloth_haste = true
	hasted_stage.configure_run(2, [0], [], 100.0, [])
	add_child(hasted_stage)
	hasted_stage.player.set_physics_process(false)
	hasted_stage.boss.set_physics_process(false)
	await _frames(3)
	_check("Sloth deprivation folds +0.12 haste cleanly into boss tempo (%.2f)" % hasted_stage.boss.realm_tempo_scale,
		is_equal_approx(hasted_stage.boss.realm_tempo_scale, RunDirector.BOSS_TEMPO_SCALES[2] + RunDirector.SLOTH_HASTE))
	hasted_stage.queue_free()
	await _frames(3)


func _test_sloth_anti_camp_and_pylons() -> void:
	var bench := SLOTH_BENCH.instantiate()
	add_child(bench)
	await _frames(4)
	var boss := bench.colossus as SlothColossus
	boss.set_physics_process(false)
	var player := bench.player as Player
	player.set_physics_process(false)
	player.stats.set_modifier(&"test_no_shield", {Stats.MAX_SHIELD: {"mul": 0.0}})
	player.health.max_health = 500.0
	player.health.health = 500.0

	# 1) Long-range anti-camp (>18m): player parked at 22m must trigger kind 5!
	player.position = Vector3(0.0, 0.0, 22.0)
	await _frames(2)
	var picked := boss._choose_next_attack()
	_check("Sloth selects Gravity Well + Heavy Cannon (kind 5) when player is >18m away (picked=%d)" % picked,
		picked == 5)

	boss.start_attack(5)
	await _frames(55)
	var wells := _find_nodes_of_script(bench, SlothGravityWell)
	var shots := _find_nodes_of_script(bench, SlothRealmProjectile)
	_check("Sloth kind 5 spawns a Gravity Anchor Well beneath distant player",
		wells.size() >= 1 and boss.gravity_wells_spawned >= 1)
	_check("Sloth kind 5 launches predictive heavy cannon bolts with >=40m reach",
		shots.size() >= 1 and shots.all(func(s: SlothRealmProjectile): return s.max_distance >= 40.0))

	# Verify anti-plastic shader material on Gravity Well (no UNSHADED StandardMaterial3D).
	var well := wells[0] as SlothGravityWell
	_check("Gravity Well uses PR #396 ShaderMaterials (no UNSHADED plastic primitives)",
		well._vortex_disc.material_override is ShaderMaterial
		and well._outer_halo.material_override is ShaderMaterial
		and well._filament.material_override is ShaderMaterial)

	# Wait for well pull & collapse detonation to hit player at 22m.
	var hp_before_well := player.health.health
	for _i in 95:
		await get_tree().physics_frame
		if is_instance_valid(well) and well.detonated:
			break
	_check("Gravity Anchor Well collapses and damages camping player at 22m (hp %.0f -> %.0f)" % [hp_before_well, player.health.health],
		player.health.health < hp_before_well)

	if is_instance_valid(boss.active_attack):
		boss.active_attack.cancel()
		boss.active_attack = null
	for s in _find_nodes_of_script(bench, SlothRealmProjectile):
		s.queue_free()
	await _frames(4)

	# 2) 70% HP threshold spawns 2 Shield Pylons -> 40% DR -> shoot & destroy restores full damage.
	boss.health.apply_damage(boss.health.max_health * 0.31, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(3)
	_check("Sloth spawns 2 Shield Pylons at <=70%% HP (active=%d)" % boss.active_pylon_count(),
		boss.active_pylon_count() == 2)
	_check("2 living Shield Pylons grant 40% damage reduction",
		is_equal_approx(boss.pylon_damage_reduction(), 0.40))

	var pylons := _find_nodes_of_script(bench, SlothShieldPylon)
	_check("Shield Pylon visuals use PR #396 ShaderMaterials and visible tether",
		pylons.size() == 2
		and (pylons[0] as SlothShieldPylon)._spire.material_override is ShaderMaterial
		and (pylons[0] as SlothShieldPylon)._tether.material_override is ShaderMaterial
		and (pylons[0] as SlothShieldPylon)._tether.visible)
	var pylon_probe := pylons[0] as SlothShieldPylon
	var los_query := PhysicsRayQueryParameters3D.create(
		pylon_probe.global_position + Vector3(0.0, 1.5, 3.0),
		pylon_probe.global_position + Vector3(0.0, 1.5, 0.0),
		CollisionLayers.WORLD
	)
	_check("Shield Pylon uses ENEMIES layer and never self-occludes WORLD LOS rays for melee/blast",
		pylon_probe.collision_layer == CollisionLayers.ENEMIES
		and bench.get_world_3d().direct_space_state.intersect_ray(los_query).is_empty())

	var hp_before_mit := boss.health.health
	boss.health.apply_damage(100.0, Hitbox.BodyPart.BODY, player)
	_check("Ordinary damage is reduced to 60%% while 2 pylons live (dealt %.1f)" % (hp_before_mit - boss.health.health),
		is_equal_approx(hp_before_mit - boss.health.health, 60.0))

	# Destroy 1 pylon via its Hitbox -> DR drops to 20%.
	var pylon_a := pylons[0] as SlothShieldPylon
	pylon_a.hitbox.apply_hit(pylon_a.health.max_health + 10.0, player)
	await _frames(2)
	_check("Destroying 1 pylon reduces DR from 40% to 20%",
		boss.active_pylon_count() == 1 and is_equal_approx(boss.pylon_damage_reduction(), 0.20))

	# Destroy second pylon -> DR returns to 0%.
	var pylon_b := pylons[1] as SlothShieldPylon
	pylon_b.hitbox.apply_hit(pylon_b.health.max_health + 10.0, player)
	await _frames(2)
	var hp_no_pylon := boss.health.health
	boss.health.apply_damage(100.0, Hitbox.BodyPart.BODY, player)
	_check("Destroying all pylons removes DR completely (dealt %.1f)" % (hp_no_pylon - boss.health.health),
		boss.active_pylon_count() == 0 and is_equal_approx(hp_no_pylon - boss.health.health, 100.0))

	# 3) 35% HP threshold spawns 3 Shield Pylons -> DR capped at 50% (not 60%), emits outward pulse.
	boss.health.apply_damage(boss.health.health - boss.health.max_health * 0.34, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(3)
	_check("Sloth spawns 3 Shield Pylons at <=35%% HP with DR capped at 50%% (active=%d, dr=%.2f)" % [boss.active_pylon_count(), boss.pylon_damage_reduction()],
		boss.active_pylon_count() == 3 and is_equal_approx(boss.pylon_damage_reduction(), 0.50))

	var p35_list := _find_nodes_of_script(bench, SlothShieldPylon)
	var min_pylon_sep := 999.0
	for i in p35_list.size():
		for j in range(i + 1, p35_list.size()):
			var a := (p35_list[i] as Node3D).global_position
			var b := (p35_list[j] as Node3D).global_position
			min_pylon_sep = minf(min_pylon_sep, Vector2(a.x - b.x, a.z - b.z).length())
	_check("All 3 Shield Pylons maintain >=3.0m horizontal spacing without overlap (min=%.2fm)" % min_pylon_sep,
		p35_list.size() == 3 and min_pylon_sep >= 3.0)
	var p35 := p35_list[0] as SlothShieldPylon
	p35.pulse_timer = 0.05
	await _frames(8)
	_check("Shield Pylon periodically emits an outward shockwave pulse", p35.pulses_emitted >= 1)

	# 4) Phase 2 cross-arena low shockwave reaches >18m (tested at 22m from boss).
	player.position = boss.global_position + Vector3(0.0, 0.0, 22.0)
	player.health.health = 500.0
	boss.start_attack(0)
	await _frames(185)
	_check("Phase 2 cross-arena shockwave hits grounded camper at 22m (hp=%.0f)" % player.health.health,
		player.health.health < 500.0)
	if is_instance_valid(boss.active_attack):
		boss.active_attack.cancel()
		boss.active_attack = null

	# Boss death destroys all remaining pylons cleanly.
	boss.health.apply_damage(boss.health.max_health * 5.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(3)
	_check("Sloth death clears all living Shield Pylons immediately",
		boss.active_pylon_count() == 0 and _find_nodes_of_script(bench, SlothShieldPylon).is_empty())

	bench.queue_free()
	await _frames(4)


func _test_wrath_anti_camp_and_summons() -> void:
	var realm := WrathRealm.new()
	realm.boss_arena = true
	add_child(realm)
	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector3(0.0, 0.05, 20.0)
	add_child(player)
	player.set_physics_process(false)
	player.stats.set_modifier(&"test_no_shield", {Stats.MAX_SHIELD: {"mul": 0.0}})
	player.health.max_health = 5000.0
	player.health.health = 5000.0

	var boss := preload("res://actors/boss/wrath_spire/wrath_spire.tscn").instantiate() as WrathSpire
	boss.position = Vector3(0.0, 0.05, 0.0)
	boss.arena = realm
	add_child(boss)
	boss.setup(player, [])
	await _frames(3)

	# 1) Distance > LONG_RANGE_DASH_DIST selects Move.VORTEX when dash cooldown is ready.
	var chosen := boss._select_move(20.0)
	_check("Wrath selects VORTEX flame dash when player is >19m away and off cooldown (chosen=%d)" % chosen,
		chosen == WrathSpire.Move.VORTEX)

	boss.begin_move(WrathSpire.Move.VORTEX)
	var windup_dir := boss.locked_direction
	_check("Wrath initiates VORTEX even at 20m range with straight ground telegraph",
		boss.move_kind == WrathSpire.Move.VORTEX and boss.attack_phase == WrathRealmEnemy.Attack.WINDUP
		and is_instance_valid(boss._dash_tell)
		and boss._dash_tell.global_basis.z.dot(windup_dir) >= 0.999)

	# Move player 90 degrees laterally during windup -> launch must STAY LOCKED to telegraph!
	await _frames(10)
	player.position = Vector3(14.0, 0.05, 0.0)
	var wait := 0
	while boss.attack_phase != WrathRealmEnemy.Attack.RUSH and wait < 90:
		await get_tree().physics_frame
		wait += 1
	_check("Wrath VORTEX launches straight along windup-locked direction without tracking (dir=%s, dashes=%d)" % [boss.locked_direction, boss.vortex_dashes],
		boss.vortex_dashes == 1 and boss.locked_direction.dot(windup_dir) >= 0.999
		and boss.vortex_cooldown_left >= WrathSpire.VORTEX_COOLDOWN_PHASE1 - 0.1)
	_check("Wrath flame dash wake uses PR #396 ShaderMaterial",
		is_instance_valid(boss._dash_wake) and boss._dash_wake.material_override is ShaderMaterial and boss._dash_wake.visible)

	# Move player to opposite side mid-rush -> verify zero mid-dash turning and single straight segment!
	var bullets_before := boss.spawned_bullets
	var min_dir_dot := 1.0
	var min_vel_dot := 1.0
	var rush_ticks := 0
	while boss.attack_phase == WrathRealmEnemy.Attack.RUSH and rush_ticks < 120:
		if rush_ticks == 12:
			player.position = Vector3(-12.0, 0.05, -6.0)
		min_dir_dot = minf(min_dir_dot, boss.locked_direction.dot(windup_dir))
		var hvel := Vector3(boss.velocity.x, 0.0, boss.velocity.z)
		if hvel.length() > 1.0:
			min_vel_dot = minf(min_vel_dot, hvel.normalized().dot(windup_dir))
		await get_tree().physics_frame
		rush_ticks += 1
	_check("Wrath single straight dash keeps locked direction and velocity constant (dir_dot=%.4f, vel_dot=%.4f, dashes=%d)" % [min_dir_dot, min_vel_dot, boss.vortex_dashes],
		boss.vortex_dashes == 1 and min_dir_dot >= 0.999 and min_vel_dot >= 0.999)
	_check("Wrath fires restrained locked-axis cinder fan at dash end (bursts=%d, new_bullets=%d)" % [boss.dash_fan_bursts, boss.spawned_bullets - bullets_before],
		boss.dash_fan_bursts == 1 and boss.spawned_bullets - bullets_before == WrathSpire.DASH_FAN_SPREAD_P1.size())
	_check("Wrath enters tightened P1 recovery directly after single dash (got %.2f)" % boss.attack_left,
		boss.attack_phase == WrathRealmEnemy.Attack.RECOVER and boss.attack_left >= 0.45 and boss.attack_left <= 0.65)
	_check("Wrath does not re-select VORTEX at 20m while on dash cooldown",
		not boss.is_vortex_ready() and boss._select_move(20.0) != WrathSpire.Move.VORTEX)

	# 2) 65% and 30% HP thresholds summon 2 Piercers each (capped at 4), staying on dry shelf near rim.
	boss.set_physics_process(false)
	boss.global_position = Vector3(-13.8, 0.05, 8.0)
	player.global_position = Vector3(-8.0, 0.05, 11.0)
	await _frames(2)
	boss.health.apply_damage(boss.health.max_health * 0.36, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(3)
	_check("Wrath summons 2 Piercers at <=65%% HP (active=%d)" % boss.active_summon_count(),
		boss.active_summon_count() == 2
		and boss._summoned_piercers.all(func(p: WrathRealmEnemy): return p.variant == WrathRealmEnemy.Variant.PIERCER))
	_check("Rim-edge Piercer summons stay on dry combat shelf (never in lava bed)",
		boss._summoned_piercers.all(func(p: WrathRealmEnemy): return absf(p.global_position.y - boss.global_position.y) <= 0.9))

	# Verify VOLLEY sightline anchors at muzzle and extends forward toward player.
	boss.begin_move(WrathSpire.Move.VOLLEY)
	var expected_from := boss.global_position + Vector3.UP * 1.9
	var expected_dir := (player.global_position + Vector3.UP - expected_from).normalized()
	_check("Wrath VOLLEY sightline anchors at muzzle and points forward toward player",
		is_instance_valid(boss._aim_tell)
		and boss._aim_tell.global_position.distance_to(expected_from) < 0.05
		and boss._aim_tell.global_basis.z.dot(expected_dir) > 0.95)
	boss._clear_aim_tell()

	boss.health.apply_damage(boss.health.health - boss.health.max_health * 0.29, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(3)
	_check("Wrath summons 2 more Piercers at <=30%% HP (active=%d, cap=%d)" % [boss.active_summon_count(), WrathSpire.MAX_ACTIVE_SUMMONS],
		boss.active_summon_count() == 4)

	# Extra summon call must respect MAX_ACTIVE_SUMMONS cap.
	var extra := boss.summon_piercers(2)
	_check("Wrath Piercer summon cap prevents unbounded snowball (extra=%d, active=%d)" % [extra.size(), boss.active_summon_count()],
		extra.is_empty() and boss.active_summon_count() == WrathSpire.MAX_ACTIVE_SUMMONS)

	# Boss death clears all living summoned Piercers immediately.
	boss.health.apply_damage(boss.health.max_health * 5.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(3)
	_check("Wrath death immediately clears all summoned Piercers",
		boss.active_summon_count() == 0)

	boss.queue_free()
	player.queue_free()
	realm.queue_free()
	await _frames(4)


func _find_nodes_of_script(root: Node, script_type) -> Array:
	var out: Array = []
	for child in root.get_children():
		if is_instance_of(child, script_type) and not child.is_queued_for_deletion():
			out.append(child)
	return out


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_failed += 1
		push_error("FAIL: " + label)
	print("%s %s" % ["PASS" if passed else "FAIL", label])
