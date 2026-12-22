extends Node
## M3-2 comprehensive acceptance suite:
## Independently tests all 18 ballistic Cognitive Reforge Hammers
## (obsidian_pistol H1-H6, rifle H1-H6, shotgun H1-H6), mutual exclusions,
## and classic 2-hammer combos with real Jolt physics, Hitboxes, Health, and Projectiles.

const PLAYER_SCENE := preload("res://actors/player/player.tscn")

var checks := 0
var failures := 0


class TargetDummy extends CharacterBody3D:
	var health: Health
	var body_hitbox: Hitbox
	var head_hitbox: Hitbox
	var impact_count := 0
	var last_impact_force := 0.0
	var last_impact_stagger := 0.0
	var last_impact_dir := Vector3.ZERO

	func _init() -> void:
		collision_layer = CollisionLayers.ENEMIES
		collision_mask = CollisionLayers.WORLD

	func setup_dummy(max_hp: float, shield_hp := 0.0, team_id := 1) -> void:
		health = Health.new()
		health.name = "Health"
		health.max_health = max_hp
		health.health = max_hp
		health.max_shield = shield_hp
		health.shield_points = shield_hp
		health.team = team_id
		add_child(health)

		body_hitbox = Hitbox.new()
		body_hitbox.name = "BodyHitbox"
		body_hitbox.body_part = Hitbox.BodyPart.BODY
		body_hitbox.position = Vector3(0.0, 1.0, 0.0)
		var bshape := CollisionShape3D.new()
		var bbox := BoxShape3D.new()
		bbox.size = Vector3(0.9, 1.4, 0.9)
		bshape.shape = bbox
		body_hitbox.add_child(bshape)
		add_child(body_hitbox)

		head_hitbox = Hitbox.new()
		head_hitbox.name = "HeadHitbox"
		head_hitbox.body_part = Hitbox.BodyPart.HEAD
		head_hitbox.position = Vector3(0.0, 2.05, 0.0)
		var hshape := CollisionShape3D.new()
		var hbox := BoxShape3D.new()
		hbox.size = Vector3(0.65, 0.65, 0.65)
		hshape.shape = hbox
		head_hitbox.add_child(hshape)
		add_child(head_hitbox)

	func apply_impact(direction: Vector3, force: float, stagger: float) -> void:
		impact_count += 1
		last_impact_dir = direction
		last_impact_force = force
		last_impact_stagger = stagger


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if ok:
		print("PASS %s" % label)
	else:
		failures += 1
		print("FAIL %s%s" % [label, (" :: " + detail) if not detail.is_empty() else ""])


func step_frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _make_arena() -> Dictionary:
	var root := Node3D.new()
	root.name = "TestArena"
	add_child(root)

	# Ground floor.
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = CollisionLayers.WORLD
	var fcol := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(120.0, 1.0, 120.0)
	fcol.shape = fbox
	floor_body.add_child(fcol)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	root.add_child(floor_body)

	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector3(0.0, 0.05, 0.0)
	root.add_child(player)
	player.set_physics_process(false)
	player.set_process_input(false)
	player.weapon.trigger_enabled = true
	return {"root": root, "player": player}


func _spawn_dummy(arena_root: Node3D, pos: Vector3, hp := 1000.0, shield_hp := 0.0) -> TargetDummy:
	var d := TargetDummy.new()
	arena_root.add_child(d)
	d.global_position = pos
	d.setup_dummy(hp, shield_hp, 1)
	return d


func _spawn_wall(arena_root: Node3D, pos: Vector3, size := Vector3(10.0, 6.0, 0.6)) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = CollisionLayers.WORLD
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	wall.add_child(col)
	arena_root.add_child(wall)
	wall.global_position = pos
	return wall


func _cleanup_arena(arena: Dictionary) -> void:
	var root := arena["root"] as Node
	if is_instance_valid(root):
		root.queue_free()


func _ready() -> void:
	seed(20261207)
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	get_tree().current_scene = null

	# Pistol H1-H6
	await _test_pistol_h1_finale_six()
	await _test_pistol_h2_wild_fan()
	await _test_pistol_h3_rail_hammer()
	await _test_pistol_h4_deflect_reload()
	await _test_pistol_h5_ricochet_trick()
	await _test_pistol_h6_exec_refund()

	# Rifle H1-H6
	await _test_rifle_h1_resonant_burst()
	await _test_rifle_h2_sniper_core()
	await _test_rifle_h3_zero_suppression()
	await _test_rifle_h4_dash_recharge()
	await _test_rifle_h5_crystal_grenade()
	await _test_rifle_h6_shatter_overpen()

	# Shotgun H1-H6
	await _test_shotgun_h1_rail_slug()
	await _test_shotgun_h2_wide_fan()
	await _test_shotgun_h3_double_barrel()
	await _test_shotgun_h4_recoil_leap()
	await _test_shotgun_h5_blade_synergy()
	await _test_shotgun_h6_delayed_detonate()
	await _test_shotgun_h6_delayed_detonate_freed_target()

	# Mutual exclusions & 2-hammer combos
	await _test_exclusions_and_combos()
	await _test_wrath_scatter()
	await _test_shotgun_fan_motion()

	print("M3 BALLISTIC HAMMERS: %s (%d checks, %d failures)" % [
		"ALL PASSED" if failures == 0 else "FAIL", checks, failures
	])
	get_tree().quit(0 if failures == 0 else 1)


# ==============================================================================
# PISTOL H1 - H6
# ==============================================================================
func _test_pistol_h1_finale_six() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("obsidian_pistol", 1)
	player.set_active_hammers(["pistol_finale_six"])

	# 3 enemies in a line (pierce 2 = hits all 3) + 2 flankers for echo bolts.
	var e1 := _spawn_dummy(root, Vector3(0.0, 0.0, -8.0), 1000.0)
	var e2 := _spawn_dummy(root, Vector3(0.0, 0.0, -11.0), 1000.0)
	var e3 := _spawn_dummy(root, Vector3(0.0, 0.0, -14.0), 1000.0)
	var flank_l := _spawn_dummy(root, Vector3(-2.1, 0.0, -10.0), 1000.0)
	var flank_r := _spawn_dummy(root, Vector3(2.1, 0.0, -10.0), 1000.0)
	await step_frames(3)

	player.aim_at(e1.body_hitbox.global_position)
	player.weapon.ammo = 1
	player.weapon._cooldown = 0.0
	var fired := player.weapon.try_fire()
	await step_frames(2)

	var dmg1 := 1000.0 - e1.health.health
	var dmg2 := 1000.0 - e2.health.health
	var dmg3 := 1000.0 - e3.health.health
	var bh := player.weapon.ballistic_hammers
	check("Pistol H1 Finale Six: last round crits (>=80 dmg), pierces 2 enemies (hits 3), fires 3 echo bolts",
		fired and dmg1 >= 79.0 and dmg2 >= 79.0 and dmg3 >= 79.0
		and int(bh.telemetry["finale_echo_bolts"]) == 3
		and (flank_l.health.health < 1000.0 or flank_r.health.health < 1000.0),
		"dmg1=%.1f dmg2=%.1f dmg3=%.1f echoes=%d flankL=%.1f flankR=%.1f" % [
			dmg1, dmg2, dmg3, int(bh.telemetry["finale_echo_bolts"]), flank_l.health.health, flank_r.health.health
		])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_pistol_h2_wild_fan() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("obsidian_pistol", 1)
	player.set_active_hammers(["pistol_wild_fan"])
	var e := _spawn_dummy(root, Vector3(0.0, 0.0, -2.6), 2000.0)
	await step_frames(3)

	player.stats.set_modifier(&"test_no_crit", {Stats.CRIT_CHANCE: {"add": -1.0}})
	player.aim_at(e.body_hitbox.global_position)
	player.weapon.ammo = 6
	player.weapon._cooldown = 0.0
	var started := player.weapon.try_fan_hammer()
	var first_cd := player.weapon._cooldown
	var first_dmg := 2000.0 - e.health.health
	# Advance 0.20s — 6 shots at 0.03s = 0.15s should empty full mag.
	for _i in 15:
		player.weapon._process(0.016)
	var total_dmg := 2000.0 - e.health.health
	check("Pistol H2 Wild Fan: 0.03s rapid dump and removes fan_damage_scale penalty (full 40 dmg/shot)",
		started and absf(first_cd - 0.03) <= 0.005 and first_dmg >= 39.0 and total_dmg >= 200.0,
		"first_cd=%.4f first_dmg=%.1f total_dmg=%.1f ammo=%d" % [first_cd, first_dmg, total_dmg, player.weapon.ammo])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_pistol_h3_rail_hammer() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("obsidian_pistol", 1)
	player.set_active_hammers(["pistol_rail_hammer"])

	# Shielded elite + 3 enemies lined up behind it.
	var elite := _spawn_dummy(root, Vector3(0.0, 0.0, -9.0), 1000.0, 350.0)
	var e2 := _spawn_dummy(root, Vector3(0.0, 0.0, -12.0), 1000.0)
	var e3 := _spawn_dummy(root, Vector3(0.0, 0.0, -15.0), 1000.0)
	var e4 := _spawn_dummy(root, Vector3(0.0, 0.0, -18.0), 1000.0)
	await step_frames(3)

	player.aim_at(elite.body_hitbox.global_position)
	var fan_blocked := not player.weapon.try_fan_hammer()
	var bh := player.weapon.ballistic_hammers
	var ammo_before := player.weapon.ammo
	var began := bh.begin_rail_charge()
	var fired_early := bh.step_rail_charge(0.30)
	var fired_full := bh.step_rail_charge(0.36)
	await step_frames(2)

	var elite_hp_dmg := 1000.0 - elite.health.health
	var e4_dmg := 1000.0 - e4.health.health
	check("Pistol H3 Rail Hammer: replaces fan, 0.65s charge, -3 ammo, 3.4x (~136) piercing all 4 + shatters elite shield",
		fan_blocked and began and not fired_early and fired_full
		and (ammo_before - player.weapon.ammo) == 3
		and elite.health.shield_points <= 0.01
		and elite_hp_dmg >= 135.0
		and e2.health.health < 870.0 and e3.health.health < 870.0 and e4_dmg >= 135.0,
		"fan_blk=%s ammo_spent=%d shield=%.1f elite_dmg=%.1f e4_dmg=%.1f" % [
			str(fan_blocked), ammo_before - player.weapon.ammo, elite.health.shield_points, elite_hp_dmg, e4_dmg
		])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_pistol_h4_deflect_reload() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("obsidian_pistol", 1)
	player.set_active_hammers(["pistol_deflect_reload"])
	var enemy := _spawn_dummy(root, Vector3(0.0, 0.0, -10.0), 1000.0)
	await step_frames(3)

	player.aim_at(enemy.body_hitbox.global_position)
	player.weapon.ammo = 2
	player.weapon.try_reload()
	await step_frames(1)

	# Fire an enemy projectile straight into the frontal deflect arc during the first 0.35s.
	var proj := Projectile.new()
	proj.source = enemy
	proj.speed = 26.0
	proj.damage = 25.0
	root.add_child(proj)
	var eye := player.eye_position()
	var fwd := player.view_forward()
	proj.global_position = eye + fwd * 3.2
	proj.look_at(eye, Vector3.UP)
	await step_frames(8)

	var parried := proj.reflected if is_instance_valid(proj) else (int(player.weapon.ballistic_hammers.telemetry["deflect_parries"]) > 0)
	var instant_full := (not player.weapon.is_reloading()) and player.weapon.ammo == player.weapon.magazine_capacity()
	var empowered := player.weapon.ballistic_hammers.has_deflect_empower_buff()

	# Next shot must deal +80% (40 * 1.8 = 72).
	player.stats.set_modifier(&"test_no_crit", {Stats.CRIT_CHANCE: {"add": -1.0}})
	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	await step_frames(2)
	var next_dmg := 1000.0 - enemy.health.health
	check("Pistol H4 Deflect Reload: 0.35s reload deflects enemy bolt, instant full mag, next shot +80% (72 dmg)",
		parried and instant_full and empowered and next_dmg >= 71.0 and not player.weapon.ballistic_hammers.has_deflect_empower_buff(),
		"parried=%s full=%s emp=%s next_dmg=%.1f ammo=%d" % [
			str(parried), str(instant_full), str(empowered), next_dmg, player.weapon.ammo
		])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_pistol_h5_ricochet_trick() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("obsidian_pistol", 1)
	player.set_active_hammers(["pistol_ricochet_trick"])

	var e1 := _spawn_dummy(root, Vector3(0.0, 0.0, -8.0), 1000.0)
	var e2 := _spawn_dummy(root, Vector3(4.5, 0.0, -9.0), 1000.0)
	var wall := _spawn_wall(root, Vector3(-11.0, 2.0, -8.0))
	var e3 := _spawn_dummy(root, Vector3(-11.0, 0.0, -5.0), 1000.0)
	await step_frames(3)

	# 1) Enemy-to-enemy ricochet (85% of 40 = 34).
	player.stats.set_modifier(&"test_no_crit", {Stats.CRIT_CHANCE: {"add": -1.0}})
	player.aim_at(e1.body_hitbox.global_position)
	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	await step_frames(2)
	var ricochet_dmg_base := 1000.0 - e2.health.health

	# 2) Wall-to-enemy ricochet (within 12m).
	player.aim_at(wall.global_position)
	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	await step_frames(2)
	var wall_ricochet_dmg := 1000.0 - e3.health.health

	# 3) Multiplicative stacking with Wrath gun boon (0.85 * 1.6 = 1.36x -> ~108.8).
	var wrath_gun := load("res://buffs/resources/wrath/wrath_gun_cannon.tres") as BoonData
	player.boons.equip(wrath_gun)
	var e2_hp_before := e2.health.health
	player.weapon.ballistic_hammers._trigger_pistol_ricochet(e1.body_hitbox.global_position, 80.0, e1, false)
	var wrath_stacked_dmg := e2_hp_before - e2.health.health

	check("Pistol H5 Ricochet Trick: enemy & wall bounce (85% = 34) and multiplies with Wrath (1.36x = 108.8)",
		absf(ricochet_dmg_base - 34.0) <= 1.5
		and absf(wall_ricochet_dmg - 34.0) <= 1.5
		and absf(wrath_stacked_dmg - 108.8) <= 2.0,
		"base=%.1f wall=%.1f wrath_stacked=%.1f" % [ricochet_dmg_base, wall_ricochet_dmg, wrath_stacked_dmg])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_pistol_h6_exec_refund() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("obsidian_pistol", 1)
	player.set_active_hammers(["pistol_exec_refund"])

	var low_enemy := _spawn_dummy(root, Vector3(0.0, 0.0, -8.0), 60.0)
	await step_frames(3)

	player.aim_at(low_enemy.head_hitbox.global_position)
	player.weapon.ammo = 2
	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	await step_frames(2)

	# Started with 2 -> spent 1 -> headshot kill refunds +2 -> 3 ammo, cooldown reset to 0.
	check("Pistol H6 Exec Refund: weakpoint kill immediately refunds +2 ammo (2->3) and resets fire cooldown",
		low_enemy.health.is_dead() and player.weapon.ammo == 3 and player.weapon._cooldown <= 0.0001,
		"dead=%s ammo=%d cd=%.4f" % [str(low_enemy.health.is_dead()), player.weapon.ammo, player.weapon._cooldown])
	_cleanup_arena(arena)
	await step_frames(2)


# ==============================================================================
# RIFLE H1 - H6
# ==============================================================================
func _test_rifle_h1_resonant_burst() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("rifle", 1)
	player.set_active_hammers(["rifle_resonant_burst"])

	var e1 := _spawn_dummy(root, Vector3(0.0, 0.0, -10.0), 1000.0)
	var e2 := _spawn_dummy(root, Vector3(0.0, 0.0, -13.0), 1000.0)
	await step_frames(3)

	player.aim_at(e1.body_hitbox.global_position)
	var recoil_events := 0
	player.weapon.recoil.connect(func(_p: float, _y: float, _m: float) -> void: recoil_events += 1)
	var ammo_before := player.weapon.ammo
	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	# Step 0.24s so shots 2 and 3 fire automatically at 0.09s cadence.
	for _i in 16:
		player.weapon._process(0.016)
	await step_frames(2)

	var dmg1 := 1000.0 - e1.health.health
	var dmg2 := 1000.0 - e2.health.health
	# 2 normal shots (~28 each = 56) + 3rd resonant crit (28 * 2.4 = 67.2) = ~123.2 on e1, and e2 pierced by 3rd shot (~67.2)!
	check("Rifle H1 Resonant Burst: 0.09s zero-recoil 3-round burst, 3rd round crits (2.4x) and pierces to rear enemy",
		(ammo_before - player.weapon.ammo) == 3
		and recoil_events == 0
		and dmg1 >= 120.0
		and dmg2 >= 65.0
		and int(player.weapon.ballistic_hammers.telemetry["burst_finishers"]) == 1,
		"spent=%d recoil=%d dmg1=%.1f dmg2=%.1f" % [ammo_before - player.weapon.ammo, recoil_events, dmg1, dmg2])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_rifle_h2_sniper_core() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("rifle", 1)
	player.set_active_hammers(["rifle_sniper_core"])

	var e1 := _spawn_dummy(root, Vector3(0.0, 0.0, -10.0), 1000.0)
	var e2 := _spawn_dummy(root, Vector3(0.0, 0.0, -13.0), 1000.0)
	var e3 := _spawn_dummy(root, Vector3(0.0, 0.0, -16.0), 1000.0)
	await step_frames(3)
	player.aim_at(e1.body_hitbox.global_position)

	# 1) Hip-fire: normal full-auto (1 ammo, ~28 dmg, no pierce, ~0.105s cd).
	player.weapon.aiming = false
	var ammo_hip := player.weapon.ammo
	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	var hip_cd := player.weapon._cooldown
	var hip_spent := ammo_hip - player.weapon.ammo
	var hip_e2_untouched := e2.health.health == 1000.0

	# 2) ADS: 0.28s marksman, 2 ammo, 2.8x (~78.4) piercing all 3 enemies.
	player.weapon.aiming = true
	var e1_before := e1.health.health
	var ammo_ads := player.weapon.ammo
	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	var ads_cd := player.weapon._cooldown
	var ads_spent := ammo_ads - player.weapon.ammo
	var ads_dmg1 := e1_before - e1.health.health
	var ads_dmg3 := 1000.0 - e3.health.health

	check("Rifle H2 Sniper Core: hip normal auto; ADS 0.28s, -2 ammo, 2.8x (78.4) pierces entire enemy line",
		hip_spent == 1 and absf(hip_cd - 0.105) <= 0.01 and hip_e2_untouched
		and ads_spent == 2 and absf(ads_cd - 0.28) <= 0.01
		and ads_dmg1 >= 76.0 and ads_dmg3 >= 76.0,
		"hip=(%d,%.3f,e2=%s) ads=(%d,%.3f,d1=%.1f,d3=%.1f)" % [
			hip_spent, hip_cd, str(hip_e2_untouched), ads_spent, ads_cd, ads_dmg1, ads_dmg3
		])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_rifle_h3_zero_suppression() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("rifle", 1)
	player.set_active_hammers(["rifle_zero_suppression"])

	var e := _spawn_dummy(root, Vector3(0.0, 0.0, -9.0), 3000.0)
	await step_frames(3)
	player.aim_at(e.body_hitbox.global_position)
	player.weapon.aiming = true

	var base_cd := player.weapon.data.fire_interval
	# Fire 5 hits to enter resonance flow.
	for _i in 5:
		player.weapon._cooldown = 0.0
		player.weapon.try_fire()
	var ammo_at_5 := player.weapon.ammo
	var entered_flow := player.weapon.ballistic_hammers.is_in_suppression_flow()

	# Fire 6 more hits on the same target: ammo must stay constant and cooldown must speed up to 1.45x.
	var last_cd := base_cd
	for _i in 6:
		player.weapon._cooldown = 0.0
		player.weapon.try_fire()
		last_cd = player.weapon._cooldown
	var ammo_at_11 := player.weapon.ammo
	var expected_fast_cd := base_cd / 1.45

	# Miss into sky -> streak resets.
	player.aim_at(Vector3(0.0, 30.0, -5.0))
	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	var reset_on_miss := not player.weapon.ballistic_hammers.is_in_suppression_flow()

	check("Rifle H3 Zero Suppression: 5 hits enter flow, subsequent hits free ammo + ramp to 1.45x fire rate, miss resets",
		entered_flow and ammo_at_5 == 25 and ammo_at_11 == 25
		and absf(last_cd - expected_fast_cd) <= 0.005 and reset_on_miss,
		"flow=%s ammo5=%d ammo11=%d last_cd=%.4f exp_cd=%.4f reset=%s" % [
			str(entered_flow), ammo_at_5, ammo_at_11, last_cd, expected_fast_cd, str(reset_on_miss)
		])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_rifle_h4_dash_recharge() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("rifle", 1)
	player.set_active_hammers(["rifle_dash_recharge"])

	var e := _spawn_dummy(root, Vector3(0.0, 0.0, -12.0), 1000.0)
	await step_frames(3)

	player.weapon.ammo = 10
	player.weapon.ballistic_hammers.on_dash_started()
	var refilled_ammo := player.weapon.ammo
	var spread_after_dash := player.weapon.spread_degrees()

	# Aim 4° off-center horizontally; light homing (up to 6.5°) must steer onto enemy!
	var off_target := e.body_hitbox.global_position + Vector3(0.85, 0.0, 0.0)
	player.aim_at(off_target)
	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	await step_frames(2)
	var homing_hit := e.health.health < 1000.0
	var shots_left := player.weapon.ballistic_hammers.get_dash_rifle_shots_left()

	check("Rifle H4 Dash Recharge: dash refills 40% mag (10->22), zero spread, 6 shots with light homing correction",
		refilled_ammo == 22 and spread_after_dash <= 0.0001 and homing_hit and shots_left == 5,
		"ammo=%d spread=%.4f homing_hit=%s shots_left=%d" % [refilled_ammo, spread_after_dash, str(homing_hit), shots_left])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_rifle_h5_crystal_grenade() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("rifle", 1)
	player.set_active_hammers(["rifle_crystal_grenade"])

	var center_enemy := _spawn_dummy(root, Vector3(0.0, 0.0, -10.0), 2000.0)
	var nearby_enemy := _spawn_dummy(root, Vector3(2.5, 0.0, -10.0), 1000.0)
	await step_frames(3)
	player.aim_at(center_enemy.body_hitbox.global_position)
	player.weapon.aiming = true

	# Fire 8 shots; 8th launches crystal grenade.
	for _i in 8:
		player.weapon._cooldown = 0.0
		player.weapon.try_fire()
	var launched := int(player.weapon.ballistic_hammers.telemetry["grenades_launched"])
	await step_frames(24)

	var detonated := int(player.weapon.ballistic_hammers.telemetry["grenade_detonations"])
	var nearby_dmg := 1000.0 - nearby_enemy.health.health
	check("Rifle H5 Crystal Grenade: 8th shot launches micro crystal grenade, 3.5m AoE blast + strong stagger",
		launched == 1 and detonated == 1 and nearby_dmg >= 65.0 and nearby_enemy.last_impact_stagger >= 0.45,
		"launched=%d det=%d nearby_dmg=%.1f stagger=%.2f" % [launched, detonated, nearby_dmg, nearby_enemy.last_impact_stagger])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_rifle_h6_shatter_overpen() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("rifle", 1)
	player.set_active_hammers(["rifle_shatter_overpen"])

	var front := _spawn_dummy(root, Vector3(0.0, 0.0, -9.0), 1000.0)
	var rear_c := _spawn_dummy(root, Vector3(0.0, 0.0, -14.0), 1000.0)
	var rear_l := _spawn_dummy(root, Vector3(-1.3, 0.0, -14.0), 1000.0)
	var rear_r := _spawn_dummy(root, Vector3(1.3, 0.0, -14.0), 1000.0)
	await step_frames(3)
	player.aim_at(front.body_hitbox.global_position)

	player.weapon.aiming = true
	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	await step_frames(2)

	var rear_hits := int(rear_c.health.health < 1000.0) + int(rear_l.health.health < 1000.0) + int(rear_r.health.health < 1000.0)
	var bolts := int(player.weapon.ballistic_hammers.telemetry["overpen_shrapnel_bolts"])
	var expected_shrapnel := 28.0 * 0.45
	check("Rifle H6 Shatter Overpen: ADS hit sprays 3 x 45% crystal shrapnel hitting rear enemies",
		bolts == 3 and rear_hits >= 2 and absf((1000.0 - rear_c.health.health) - expected_shrapnel) <= 2.0,
		"bolts=%d rear_hits=%d rear_c_dmg=%.1f" % [bolts, rear_hits, 1000.0 - rear_c.health.health])
	_cleanup_arena(arena)
	await step_frames(2)


# ==============================================================================
# SHOTGUN H1 - H6
# ==============================================================================
func _test_wrath_scatter() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	player.equip_weapon("shotgun", 1)
	player.stats.set_modifier(&"test_no_crit", {Stats.CRIT_CHANCE: {"add": -1.0}})
	var target := _spawn_dummy(arena["root"], Vector3(0, 0, -4))
	await step_frames(3)
	player.aim_at(target.body_hitbox.global_position)
	var baseline: Array[Vector3] = []
	player.boons.event_dispatched.connect(func(event: StringName, ctx: Dictionary):
		if event == &"hit_before":
			baseline.append(ctx.direction))
	seed(488)
	player.weapon.try_fire()
	check("Stock shotgun hits on eight paths", baseline.size() == 8, str(baseline))
	_cleanup_arena(arena)
	await step_frames(2)

	await _check_wrath_shot([], false, 8, baseline)
	await _check_wrath_shot(["shotgun_double_barrel"], true, 16)
	await _check_wrath_shot(["shotgun_wide_fan"], false, 14)
	await _check_wrath_shot(["shotgun_wide_fan", "shotgun_double_barrel"], true, 28)
	await _check_wrath_shot(["shotgun_rail_slug"], false, 1)
	await _check_wrath_shot(["shotgun_rail_slug", "shotgun_double_barrel"], true, 2)
	await _test_wrath_ricochets()


func _check_wrath_shot(hammers: Array[String], secondary: bool, expected: int, baseline: Array[Vector3] = []) -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("shotgun", 1)
	player.set_active_hammers(hammers)
	player.stats.set_modifier(&"test_no_crit", {Stats.CRIT_CHANCE: {"add": -1.0}})
	player.boons.equip(preload("res://buffs/resources/wrath/wrath_gun_cannon.tres"))
	var target := _spawn_dummy(root, Vector3(0, 0, -4))
	await step_frames(3)
	player.aim_at(target.body_hitbox.global_position)
	var gun := player.weapon
	var before := gun.ammo
	var shots: Array[Dictionary] = []
	player.boons.event_dispatched.connect(func(event: StringName, ctx: Dictionary):
		if event == &"shoot_fired":
			shots.append(ctx))
	seed(488)
	var fired := gun.ballistic_hammers.try_double_barrel() if secondary else gun.try_fire()
	var bullets := root.get_children().filter(func(node): return node is WrathProjectile)
	var directions := {}
	for bullet: WrathProjectile in bullets:
		directions[bullet.global_basis.z] = true
	var label := "Wrath shotgun %s" % str(hammers)
	check(label + " emits %d distinct crystal paths (got %d)" % [expected, bullets.size()],
		bullets.size() == expected and directions.size() == expected)
	if "shotgun_wide_fan" in hammers:
		# Wrath emits on shoot_fired, after the recoil signal adjusts the muzzle.
		var muzzle := gun._muzzle.global_position
		check(label + " starts every replacement crystal at the same muzzle",
			bullets.size() == expected and bullets.all(func(b): return b.global_position.is_equal_approx(muzzle)))
	check(label + " spends ammo once, respects cooldown and has no instant hit",
		fired and before - gun.ammo == (2 if secondary else 1) and not gun.try_fire()
		and shots.size() == 1 and target.health.health == 1000.0)
	if hammers.is_empty():
		# A crystal starts at the muzzle but must aim at the stock ray's endpoint.
		var matched := 0
		if shots.size() == 1:
			for i in mini(baseline.size(), bullets.size()):
				var crystal := bullets[i] as WrathProjectile
				var aim_point: Vector3 = shots[0].origin + baseline[i] * crystal.max_distance
				if (-crystal.global_basis.z).is_equal_approx(crystal.global_position.direction_to(aim_point)):
					matched += 1
		check("Wrath preserves all eight stock scatter directions for the same seed", matched == 8, str(matched))
		check("Wrath keeps the stock firing interval", is_equal_approx(gun._cooldown, gun.data.fire_interval))
		await step_frames(6)
		check("Wrath lands eight hits with 20 damage each and 2.5x knockback",
			target.impact_count == 8 and is_equal_approx(target.health.health, 840.0)
			and is_equal_approx(target.last_impact_force, WrathBoons.BASE_FORCE * 2.5),
			"hits=%d hp=%.1f force=%.1f" % [target.impact_count, target.health.health, target.last_impact_force])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_wrath_ricochets() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("shotgun", 1)
	player.boons.equip(preload("res://buffs/resources/wrath/wrath_gun_cannon.tres"))
	_spawn_wall(root, Vector3(0, 1, -6))
	await step_frames(3)
	player.aim_at(Vector3(0, 1.5, -6))
	seed(488)
	player.weapon.try_fire()
	await step_frames(5)
	var bounced := root.get_children().filter(func(node):
		return node is WrathProjectile and node.ricochets_left == 0 and is_equal_approx(node.damage, 32.0))
	check("All eight Wrath pellets ricochet once and gain 1.6x damage", bounced.size() == 8, str(bounced.size()))
	_cleanup_arena(arena)
	await step_frames(2)


func _test_shotgun_h1_rail_slug() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("shotgun", 1)
	player.set_active_hammers(["shotgun_rail_slug"])

	# Place 3 enemies at 19m, 21m, 23m: doubled falloff_start=20m so 19m gets full 1.35x*120 = 162!
	var e1 := _spawn_dummy(root, Vector3(0.0, 0.0, -19.0), 1000.0)
	var e2 := _spawn_dummy(root, Vector3(0.0, 0.0, -21.0), 1000.0)
	var e3 := _spawn_dummy(root, Vector3(0.0, 0.0, -23.0), 1000.0)
	await step_frames(3)
	player.aim_at(e1.body_hitbox.global_position)

	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	await step_frames(2)

	var d1 := 1000.0 - e1.health.health
	var d2 := 1000.0 - e2.health.health
	var d3 := 1000.0 - e3.health.health
	var base_shotgun := load("res://weapons/shotgun/shotgun.tres") as WeaponData
	var expected_slug := base_shotgun.damage * float(base_shotgun.pellets) * 1.35
	check("Shotgun H1 Rail Slug: 1.35x total dmg (%.1f) at 2x range, pierces 2 enemies (hits 3), strong knockback" % expected_slug,
		absf(d1 - expected_slug) <= 2.0 and d2 >= expected_slug * 0.90 and d3 >= expected_slug * 0.80 and e1.last_impact_force >= 12.0,
		"d1=%.1f d2=%.1f d3=%.1f kb=%.1f" % [d1, d2, d3, e1.last_impact_force])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_shotgun_h2_wide_fan() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("shotgun", 1)
	player.set_active_hammers(["shotgun_wide_fan"])

	# Horizontal line of targets spanning ±1.2m at 10m (~±6.8° within 16° horizontal curtain).
	var left_e := _spawn_dummy(root, Vector3(-1.2, 0.0, -10.0), 1000.0)
	var mid_e := _spawn_dummy(root, Vector3(0.0, 0.0, -10.0), 1000.0)
	var right_e := _spawn_dummy(root, Vector3(1.2, 0.0, -10.0), 1000.0)
	await step_frames(3)
	player.aim_at(mid_e.body_hitbox.global_position)

	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	await step_frames(2)

	var pellets := int(player.weapon.ballistic_hammers.telemetry["wide_fan_pellets_last"])
	check("Shotgun H2 Wide Fan: 14 pellets in 16°x2° horizontal curtain hit left, center, and right targets",
		pellets == 14 and left_e.health.health < 1000.0 and mid_e.health.health < 1000.0 and right_e.health.health < 1000.0,
		"pellets=%d L=%.1f M=%.1f R=%.1f" % [pellets, left_e.health.health, mid_e.health.health, right_e.health.health])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_shotgun_fan_motion() -> void:
	# Let the previous combo release its share of the hammer effect budget.
	await get_tree().create_timer(0.6).timeout
	var arena := _make_arena()
	var player := arena["player"] as Player
	_spawn_wall(arena["root"], Vector3(0, 2, -15.3))
	player.equip_weapon("shotgun", 1)
	player.set_active_hammers(["shotgun_wide_fan", "shotgun_double_barrel"])
	var w := player.weapon
	var effects := w._effects_parent()
	for count in [14, 28]:
		player._visual_kick = Vector2.ZERO
		player.aim_at(Vector3(0, 2, -15))
		await step_frames(3)
		var muzzle := w._muzzle.global_position
		var first := effects.get_child_count()
		w._cooldown = 0.0
		if count == 14:
			w.try_fire()
		else:
			w.ballistic_hammers.try_double_barrel()
		var seen := 0
		var aligned := true
		var detached := true
		var clipped := true
		player.position.x += 0.25
		for child in effects.get_children().slice(first):
			if not child is Tracer:
				continue
			seen += 1
			# Measure the actual visible mesh, including its local transform.
			var streak := child.get_node("VolumetricStreak") as MeshInstance3D
			var bounds := streak.mesh.get_aabb()
			var tail := Vector3(0, 0, bounds.end.z)
			var tip := Vector3(0, 0, bounds.position.z)
			var axis := (streak.to_global(tip) - muzzle).normalized()
			aligned = aligned and streak.to_global(tail).distance_to(muzzle) < 0.0001 and axis.z < -0.95
			child._process(1.0 / 60.0)
			var offset := streak.to_global(tail) - muzzle
			detached = detached and offset.dot(axis) > 0.0 and offset.cross(axis).length() < 0.0001
			# Advance until the tip would be 1 m past the wall without clipping.
			child._process((child._distance + 1.0 - child._travelled) / Tracer.SPEED)
			clipped = clipped and absf(streak.to_global(tip).z + 15.0) < 0.001
			child._process(0.1)
			clipped = clipped and child.is_queued_for_deletion()
		check("Wide Fan x%d: all tails start at the muzzle" % count, seen == count and aligned, "seen=%d" % seen)
		check("Wide Fan x%d: paths stay in world space when strafing" % count, seen == count and detached)
		check("Wide Fan x%d: tips stop on the wall and expire" % count, seen == count and clipped)
		await step_frames(2)

	var start := w._muzzle.global_position
	var backwards := {"style": &"wide_fan", "from": start, "to": start + w.camera.global_basis.z, "handled": false}
	var before := effects.get_child_count()
	w.ballistic_hammers.on_event(&"spawn_tracer", backwards)
	check("Wide Fan: a hit behind the muzzle draws no backwards streak or fallback",
		backwards.handled and effects.get_child_count() == before)
	_cleanup_arena(arena)
	await step_frames(2)


func _test_shotgun_h3_double_barrel() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("shotgun", 1)
	player.set_active_hammers(["shotgun_double_barrel"])

	var e := _spawn_dummy(root, Vector3(0.0, 0.0, -3.5), 1000.0)
	await step_frames(3)
	player.aim_at(e.body_hitbox.global_position)

	var ads_blocked := not player.weapon.can_ads()
	var ammo_before := player.weapon.ammo
	player.weapon._cooldown = 0.0
	var fired := player.weapon.ballistic_hammers.try_double_barrel()
	await step_frames(2)

	var dmg := 1000.0 - e.health.health
	var slide_applied := player._external_impulse_left > 0.0
	check("Shotgun H3 Double Barrel: disables ADS, consumes 2 shells, dumps 16 pellets (~240 dmg) + recoil slide",
		ads_blocked and fired and (ammo_before - player.weapon.ammo) == 2 and dmg >= 180.0 and slide_applied,
		"ads_blk=%s spent=%d dmg=%.1f slide=%s" % [str(ads_blocked), ammo_before - player.weapon.ammo, dmg, str(slide_applied)])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_shotgun_h4_recoil_leap() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("shotgun", 1)
	player.set_active_hammers(["shotgun_recoil_leap"])

	var e := _spawn_dummy(root, Vector3(0.0, 0.0, -3.2), 1000.0)
	await step_frames(3)
	player.aim_at(e.body_hitbox.global_position)

	# 1) Airborne shot: strong recoil leap (velocity.y > 5), normal 1 ammo cost, +35% damage!
	player.weapon.airborne = true
	player.velocity = Vector3.ZERO
	var ammo_before := player.weapon.ammo
	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	var air_ammo_spent := ammo_before - player.weapon.ammo
	var air_vy := player.velocity.y
	var air_dmg := 1000.0 - e.health.health

	# 2) Ground shot within 1s after dash: normal 1 ammo cost, +35% damage!
	player.weapon.airborne = false
	player.weapon.ballistic_hammers.on_dash_started()
	var hp_mid := e.health.health
	var ammo_dash := player.weapon.ammo
	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	var dash_ammo_spent := ammo_dash - player.weapon.ammo
	var dash_dmg := hp_mid - e.health.health

	check("Shotgun H4 Recoil Leap: airborne leap (vy>=7) + normal ammo & +35% dmg in air or within 1s after dash",
		air_ammo_spent == 1 and air_vy >= 7.0 and air_dmg >= 130.0
		and dash_ammo_spent == 1 and dash_dmg >= 130.0,
		"air=(spent=%d,vy=%.1f,dmg=%.1f) dash=(spent=%d,dmg=%.1f)" % [
			air_ammo_spent, air_vy, air_dmg, dash_ammo_spent, dash_dmg
		])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_shotgun_h5_blade_synergy() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("shotgun", 1)
	player.set_active_hammers(["shotgun_blade_synergy"])

	var shielded := _spawn_dummy(root, Vector3(0.0, 0.0, -3.0), 1000.0, 400.0)
	await step_frames(3)
	player.aim_at(shielded.body_hitbox.global_position)

	player.weapon.ammo = 2
	player.weapon.ballistic_hammers.on_blade_hit()
	var reloaded_ammo := player.weapon.ammo
	var has_buff := player.weapon.ballistic_hammers.has_blade_synergy_buff()

	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	var shield_lost := 400.0 - shielded.health.shield_points
	# Base close shot ~120 dmg -> with +100% shield break bonus (2x) strips ~240 shield!
	check("Shotgun H5 Blade Synergy: blade hit loads +3 shells (2->5) and next shot deals +100% shield damage",
		reloaded_ammo == 5 and has_buff and shield_lost >= 190.0
		and not player.weapon.ballistic_hammers.has_blade_synergy_buff(),
		"ammo=%d buff=%s shield_lost=%.1f" % [reloaded_ammo, str(has_buff), shield_lost])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_shotgun_h6_delayed_detonate() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("shotgun", 1)
	player.set_active_hammers(["shotgun_delayed_detonate"])

	var target := _spawn_dummy(root, Vector3(0.0, 0.0, -3.0), 2000.0)
	var bystander := _spawn_dummy(root, Vector3(2.8, 0.0, -3.0), 1000.0)
	await step_frames(3)
	player.aim_at(target.body_hitbox.global_position)

	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	var hp_after_hit := target.health.health
	var pending := player.weapon.ballistic_hammers.get_pending_delayed_count()
	# Step 0.65s so delayed detonation triggers!
	for _i in 44:
		player.weapon._process(0.016)
	await step_frames(2)

	var blast_dmg_target := hp_after_hit - target.health.health
	var blast_dmg_bystander := 1000.0 - bystander.health.health
	var heavy_dets := int(player.weapon.ballistic_hammers.telemetry["delayed_heavy_detonations"])
	check("Shotgun H6 Delayed Detonate: 0.6s secondary blast (+35%/pellet AoE) and >=6 pellets trigger heavy stagger",
		pending == 1 and blast_dmg_target >= 30.0 and blast_dmg_bystander >= 30.0
		and heavy_dets == 1 and target.last_impact_stagger >= 0.5,
		"pending=%d blast_t=%.1f blast_b=%.1f heavy=%d stagger=%.2f" % [
			pending, blast_dmg_target, blast_dmg_bystander, heavy_dets, target.last_impact_stagger
		])
	_cleanup_arena(arena)
	await step_frames(2)


func _test_shotgun_h6_delayed_detonate_freed_target() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D
	player.equip_weapon("shotgun", 1)
	player.set_active_hammers(["shotgun_delayed_detonate"])

	# Case 1: target freed immediately via free() before fuse ticks.
	var target_sync := _spawn_dummy(root, Vector3(0.0, 0.0, -3.0), 2000.0)
	var bystander_sync := _spawn_dummy(root, Vector3(2.4, 0.0, -3.0), 1000.0)
	await step_frames(3)
	player.aim_at(target_sync.body_hitbox.global_position)

	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	var pending_before_free := player.weapon.ballistic_hammers.get_pending_delayed_count()
	target_sync.free()
	for _i in 44:
		player.weapon._process(0.016)
	await step_frames(2)

	var pending_after_sync := player.weapon.ballistic_hammers.get_pending_delayed_count()
	var dets_after_sync := int(player.weapon.ballistic_hammers.telemetry["delayed_detonations"])
	var bystander_sync_dmg := 1000.0 - bystander_sync.health.health
	check("Shotgun H6 Delayed Detonate (freed via free()): detonates at last_pos and clears cluster",
		pending_before_free == 1 and pending_after_sync == 0 and dets_after_sync == 1 and bystander_sync_dmg >= 30.0,
		"before=%d after=%d dets=%d bystander_dmg=%.1f" % [
			pending_before_free, pending_after_sync, dets_after_sync, bystander_sync_dmg
		])

	# Case 2: target freed via queue_free() during fuse window.
	var target_queued := _spawn_dummy(root, Vector3(0.0, 0.0, -3.5), 2000.0)
	var bystander_queued := _spawn_dummy(root, Vector3(-2.4, 0.0, -3.5), 1000.0)
	await step_frames(3)
	player.aim_at(target_queued.body_hitbox.global_position)

	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	var pending_before_qfree := player.weapon.ballistic_hammers.get_pending_delayed_count()
	target_queued.queue_free()
	await step_frames(2)
	for _i in 44:
		player.weapon._process(0.016)
	await step_frames(2)

	var pending_after_qfree := player.weapon.ballistic_hammers.get_pending_delayed_count()
	var dets_after_qfree := int(player.weapon.ballistic_hammers.telemetry["delayed_detonations"])
	var bystander_qfree_dmg := 1000.0 - bystander_queued.health.health
	check("Shotgun H6 Delayed Detonate (freed via queue_free()): detonates at last_pos and clears cluster",
		pending_before_qfree == 1 and pending_after_qfree == 0 and dets_after_qfree == 2 and bystander_qfree_dmg >= 30.0,
		"before=%d after=%d dets=%d bystander_dmg=%.1f" % [
			pending_before_qfree, pending_after_qfree, dets_after_qfree, bystander_qfree_dmg
		])

	# Case 3: freed ctx["target"] / ctx["health"] passed into hit_before / hit_after hooks.
	var dead_node := Node3D.new()
	var dead_health := Health.new()
	dead_node.free()
	dead_health.free()
	var hb_ctx := {
		"proc_depth": 0,
		"shot_flags": {"rail_hammer": true, "blade_synergy_shield": true},
		"health": dead_health,
	}
	player.weapon.ballistic_hammers.on_event(&"hit_before", hb_ctx)
	player.weapon.ballistic_hammers.on_event(&"hit_after", {
		"proc_depth": 0,
		"shot_flags": {},
		"target": dead_node,
	})
	check("BallisticHammerBehaviors hit_before/hit_after ignore freed target/health safely",
		float(hb_ctx.get("shield_multiplier", 1.0)) > 1.0
		and player.weapon.ballistic_hammers.get_pending_delayed_count() == 0,
		"shield_mul=%.2f pending=%d" % [
			float(hb_ctx.get("shield_multiplier", 1.0)),
			player.weapon.ballistic_hammers.get_pending_delayed_count()
		])

	# Case 4: AoE detonation stays safe if an earlier splash hit frees a sibling target mid-loop.
	var chain_a := _spawn_dummy(root, Vector3(0.0, 0.0, -4.0), 2000.0)
	var chain_b := _spawn_dummy(root, Vector3(1.5, 0.0, -4.0), 2000.0)
	await step_frames(3)
	player.aim_at(chain_a.body_hitbox.global_position)
	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	var prev_boon_hook := player.weapon.boon_hook
	var hook_state := {"freed": false, "a": chain_a, "b": chain_b}
	player.weapon.boon_hook = func(event: StringName, ctx: Dictionary) -> void:
		if event == &"hit_after" and ctx.get("tag") == &"hammer_delayed_detonate" and not bool(hook_state["freed"]):
			hook_state["freed"] = true
			var b_ref: Variant = hook_state["b"]
			var a_ref: Variant = hook_state["a"]
			if is_instance_valid(b_ref) and ctx.get("target") != b_ref:
				(b_ref as Node).free()
				hook_state["b"] = null
			elif is_instance_valid(a_ref) and ctx.get("target") != a_ref:
				(a_ref as Node).free()
				hook_state["a"] = null
	for _i in 44:
		player.weapon._process(0.016)
	player.weapon.boon_hook = prev_boon_hook
	await step_frames(2)
	check("Shotgun H6 AoE detonation survives mid-loop sibling free without type/cast errors",
		bool(hook_state["freed"]) and player.weapon.ballistic_hammers.get_pending_delayed_count() == 0
		and int(player.weapon.ballistic_hammers.telemetry["delayed_detonations"]) == 3,
		"freed=%s pending=%d dets=%d" % [
			str(hook_state["freed"]),
			player.weapon.ballistic_hammers.get_pending_delayed_count(),
			int(player.weapon.ballistic_hammers.telemetry["delayed_detonations"])
		])

	# Case 5: Laser on_beam_tick ignores freed hit collider without misclassifying it as world geometry.
	player.equip_weapon("laser", 1)
	player.set_active_hammers(["laser_scorch_trail", "laser_mirror_bounce"])
	var freed_hitbox := Hitbox.new()
	freed_hitbox.free()
	player.weapon.get_energy_hammers().on_beam_tick(
		0.016,
		Vector3.ZERO,
		Vector3.FORWARD,
		{"collider": freed_hitbox, "position": Vector3(0.0, 1.0, -5.0), "normal": Vector3.UP},
		1.0,
		10.0,
		true
	)
	check("EnergyHammerBehaviors on_beam_tick ignores freed collider and does not spawn world scorch/bounce",
		player.weapon.get_energy_hammers().get_active_scorch_trails().is_empty()
		and not player.weapon.get_energy_hammers().is_mirror_bounce_active())

	_cleanup_arena(arena)
	await step_frames(2)


# ==============================================================================
# EXCLUSIONS & 2-HAMMER COMBO REGRESSIONS
# ==============================================================================
func _test_exclusions_and_combos() -> void:
	var arena := _make_arena()
	var player := arena["player"] as Player
	var root := arena["root"] as Node3D

	# 1) Mutual exclusion enforcement on all 3 ballistic weapons.
	player.equip_weapon("obsidian_pistol", 1)
	player.set_active_hammers(["pistol_wild_fan", "pistol_rail_hammer"])
	var p_excl := player.get_active_hammers() == ["pistol_wild_fan"]

	player.equip_weapon("rifle", 1)
	player.set_active_hammers(["rifle_resonant_burst", "rifle_sniper_core"])
	var r_excl := player.get_active_hammers() == ["rifle_resonant_burst"]

	player.equip_weapon("shotgun", 1)
	player.set_active_hammers(["shotgun_rail_slug", "shotgun_wide_fan"])
	var s_excl := player.get_active_hammers() == ["shotgun_rail_slug"]
	check("All 3 ballistic mutually exclusive pairs strictly enforced",
		p_excl and r_excl and s_excl,
		"p=%s r=%s s=%s" % [str(p_excl), str(r_excl), str(s_excl)])

	# 2) Combo: Pistol H1 + H2 (rapid 0.03s fan dump ending in Finale Six crit + 3 echoes).
	player.equip_weapon("obsidian_pistol", 1)
	player.set_active_hammers(["pistol_finale_six", "pistol_wild_fan"])
	var e_p1 := _spawn_dummy(root, Vector3(0.0, 0.0, -2.5), 2000.0)
	var e_p2 := _spawn_dummy(root, Vector3(0.0, 0.0, -4.0), 2000.0)
	await step_frames(2)
	player.aim_at(e_p1.body_hitbox.global_position)
	player.weapon.ammo = 6
	player.weapon._cooldown = 0.0
	player.weapon.try_fan_hammer()
	for _i in 16:
		player.weapon._process(0.016)
	var p_combo_ok := int(player.weapon.ballistic_hammers.telemetry["finale_six_triggers"]) == 1 \
		and int(player.weapon.ballistic_hammers.telemetry["finale_echo_bolts"]) == 3 \
		and e_p2.health.health < 2000.0
	check("Combo Pistol H1+H2 (Finale Six + Wild Fan): rapid fan empty triggers Finale Six pierce + 3 echoes",
		p_combo_ok,
		"triggers=%d echoes=%d e2_hp=%.1f" % [
			int(player.weapon.ballistic_hammers.telemetry["finale_six_triggers"]),
			int(player.weapon.ballistic_hammers.telemetry["finale_echo_bolts"]),
			e_p2.health.health
		])
	e_p1.queue_free()
	e_p2.queue_free()

	# 3) Combo: Shotgun H3 + H5 (Blade Synergy + Double Barrel).
	player.equip_weapon("shotgun", 1)
	player.set_active_hammers(["shotgun_double_barrel", "shotgun_blade_synergy"])
	player._visual_kick = Vector2.ZERO
	player._kick_left = 0.0
	var e_sh := _spawn_dummy(root, Vector3(0.0, 0.0, -3.0), 2000.0, 600.0)
	await step_frames(2)
	player.aim_at(e_sh.body_hitbox.global_position)
	player.weapon.ammo = 1
	player.weapon.ballistic_hammers.on_blade_parry()
	var after_parry := player.weapon.ammo
	player.weapon._cooldown = 0.0
	player.weapon.ballistic_hammers.try_double_barrel()
	var sh_stripped := 600.0 - e_sh.health.shield_points
	check("Combo Shotgun H3+H5 (Double Barrel + Blade Synergy): parry refills 1->4, double barrel shatters shield",
		after_parry == 4 and player.weapon.ammo == 2 and sh_stripped >= 500.0,
		"after_parry=%d ammo=%d shield_stripped=%.1f" % [after_parry, player.weapon.ammo, sh_stripped])
	e_sh.queue_free()

	# 4) Combo: Shotgun H1 + H6 (Rail Slug direct hit triggers heavy 0.6s delayed detonation + stagger).
	player.equip_weapon("shotgun", 1)
	player.set_active_hammers(["shotgun_rail_slug", "shotgun_delayed_detonate"])
	player._visual_kick = Vector2.ZERO
	player._kick_left = 0.0
	var e_sl := _spawn_dummy(root, Vector3(0.0, 0.0, -10.0), 2000.0)
	await step_frames(2)
	player.aim_at(e_sl.body_hitbox.global_position)
	player.weapon._cooldown = 0.0
	player.weapon.try_fire()
	var hp_after_slug := e_sl.health.health
	for _i in 44:
		player.weapon._process(0.016)
	var slug_det_dmg := hp_after_slug - e_sl.health.health
	check("Combo Shotgun H1+H6 (Rail Slug + Delayed Detonate): single slug triggers heavy delayed blast + stagger",
		slug_det_dmg >= 55.0 and int(player.weapon.ballistic_hammers.telemetry["delayed_heavy_detonations"]) == 1
		and e_sl.last_impact_stagger >= 0.5,
		"det_dmg=%.1f heavy=%d stagger=%.2f" % [
			slug_det_dmg, int(player.weapon.ballistic_hammers.telemetry["delayed_heavy_detonations"]), e_sl.last_impact_stagger
		])
	e_sl.queue_free()

	# 5) Combo: Shotgun H2 + H3 (28-pellet wide fan curtain) & H1 + H3 (twin slugs).
	player.equip_weapon("shotgun", 1)
	player.set_active_hammers(["shotgun_wide_fan", "shotgun_double_barrel"])
	player.weapon.complete_reload()
	player.weapon.ammo = player.weapon.magazine_capacity()
	player.weapon._cooldown = 0.0
	player.weapon.ballistic_hammers.try_double_barrel()
	var wide_28 := int(player.weapon.ballistic_hammers.telemetry["wide_fan_pellets_last"]) == 28

	player.equip_weapon("shotgun", 1)
	player.set_active_hammers(["shotgun_rail_slug", "shotgun_double_barrel"])
	player.weapon.complete_reload()
	player.weapon.ammo = player.weapon.magazine_capacity()
	player._visual_kick = Vector2.ZERO
	player._kick_left = 0.0
	var e_twin := _spawn_dummy(root, Vector3(0.0, 0.0, -8.0), 2000.0)
	await step_frames(2)
	player.aim_at(e_twin.body_hitbox.global_position)
	player.weapon._cooldown = 0.0
	player.weapon.ballistic_hammers.try_double_barrel()
	var twin_dmg := 2000.0 - e_twin.health.health
	check("Combos Shotgun H2+H3 (28-pellet curtain) & H1+H3 (twin 1.35x slugs ~324 dmg)",
		wide_28 and twin_dmg >= 320.0,
		"wide_28=%s twin_dmg=%.1f" % [str(wide_28), twin_dmg])
	e_twin.queue_free()

	# 6) Combo: Rifle H2 + H6 (ADS Sniper Core + Shatter Overpen).
	player.equip_weapon("rifle", 1)
	player.set_active_hammers(["rifle_sniper_core", "rifle_shatter_overpen"])
	player._visual_kick = Vector2.ZERO
	player._kick_left = 0.0
	var rf1 := _spawn_dummy(root, Vector3(0.0, 0.0, -9.0), 1000.0)
	var rf2 := _spawn_dummy(root, Vector3(0.0, 0.0, -14.0), 1000.0)
	await step_frames(2)
	player.aim_at(rf1.body_hitbox.global_position)
	player.weapon.aiming = true
	player.weapon._cooldown = 0.0
	var rf_fired := player.weapon.try_fire()
	var r_combo_ok := rf_fired and (1000.0 - rf1.health.health) >= 76.0 \
		and (1000.0 - rf2.health.health) >= 100.0 \
		and int(player.weapon.ballistic_hammers.telemetry["overpen_shrapnel_bolts"]) == 3
	check("Combo Rifle H2+H6 (Sniper Core + Shatter Overpen): ADS pierces + erupts 3 shrapnel onto rear",
		r_combo_ok,
		"fired=%s ammo=%d state=%d rf1_dmg=%.1f rf2_dmg=%.1f shrapnel=%d" % [
			str(rf_fired), player.weapon.ammo, int(player.weapon._state),
			1000.0 - rf1.health.health, 1000.0 - rf2.health.health,
			int(player.weapon.ballistic_hammers.telemetry["overpen_shrapnel_bolts"])
		])
	rf1.queue_free()
	rf2.queue_free()

	# 7) Async Wrath Projectile isolation: firing Finale Six (shot B) while non-finale Wrath shot A
	#    is still in flight must NOT leak finale_six crit onto shot A.
	player.equip_weapon("obsidian_pistol", 1)
	player.set_active_hammers(["pistol_finale_six"])
	player._visual_kick = Vector2.ZERO
	player._kick_left = 0.0
	var wrath_gun := load("res://buffs/resources/wrath/wrath_gun_cannon.tres") as BoonData
	player.boons.equip(wrath_gun)
	var target_a := _spawn_dummy(root, Vector3(0.0, 0.0, -25.0), 1000.0)
	var target_b := _spawn_dummy(root, Vector3(6.0, 0.0, -25.0), 1000.0)
	await step_frames(2)
	player.stats.set_modifier(&"test_no_crit", {Stats.CRIT_CHANCE: {"add": -1.0}})
	player.weapon.ammo = 2
	player.aim_at(target_a.body_hitbox.global_position)
	player.weapon._cooldown = 0.0
	player.weapon.try_fire() # Shot A (ammo 2 -> 1, non-finale, in flight ~0.28s)
	await step_frames(11)    # ~0.18s elapsed: A still in flight!
	player._visual_kick = Vector2.ZERO
	player._kick_left = 0.0
	player.aim_at(target_b.body_hitbox.global_position)
	player.weapon._cooldown = 0.0
	player.weapon.try_fire() # Shot B (ammo 1 -> 0, Finale Six!)
	await step_frames(28)    # Both projectiles land.
	var dmg_a := 1000.0 - target_a.health.health
	var dmg_b := 1000.0 - target_b.health.health
	check("Async Wrath Projectile isolation: non-finale shot A stays non-crit (~40) while finale shot B crits (>=80)",
		dmg_a >= 35.0 and dmg_a <= 50.0 and dmg_b >= 79.0,
		"dmg_a=%.1f dmg_b=%.1f" % [dmg_a, dmg_b])

	_cleanup_arena(arena)
	await step_frames(2)
