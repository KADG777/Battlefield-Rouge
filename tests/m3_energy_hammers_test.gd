extends Node3D
## M3-3 comprehensive acceptance suite:
## - All 6 Obsidian Gatling Cognitive Reforge Hammers (H1-H6)
## - All 6 Prism Laser Cognitive Reforge Hammers (H1-H6)
## - Strict anti-recursion checks (H1 Tri-Prism 1-hop max, H5 Mirror Bounce 1-bounce max)
## - Double-hammer legal combinations (Gatling H1+H3, H2+H6; Laser H1+H3, H2+H5)
## - Mutual exclusion guardrails

const GATLING_RES := preload("res://weapons/gatling/gatling.tres")
const LASER_RES := preload("res://weapons/laser/laser.tres")
const ENEMY_SCENE := preload("res://actors/enemy/enemy.tscn")

var checks := 0
var failures := 0
var _sandbox: Node3D


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
	print("%s %s" % ["PASS" if passed else "FAIL", label])


func _reset_sandbox() -> Node3D:
	for child in get_children():
		if child != _sandbox:
			child.queue_free()
	if is_instance_valid(_sandbox):
		_sandbox.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_sandbox = Node3D.new()
	_sandbox.name = "Sandbox"
	add_child(_sandbox)
	return _sandbox


func _make_camera(parent: Node3D, pos := Vector3(0.0, 1.6, 0.0), look_at_pt := Vector3(0.0, 1.6, -10.0)) -> Camera3D:
	var cam := Camera3D.new()
	parent.add_child(cam)
	cam.global_position = pos
	cam.look_at(look_at_pt, Vector3.UP)
	return cam


func _make_weapon(parent: Node3D, cam: Camera3D, res: WeaponData, hammers: Array[String]) -> Weapon:
	var w := Weapon.new()
	w.data = res.duplicate() as WeaponData
	w.data.hip_spread = 0.0
	w.data.ads_spread = 0.0
	w.data.spread_per_shot = 0.0
	w.data.max_spread = 0.0
	w.camera = cam
	parent.add_child(w)
	w.set_process(false)
	w.set_active_hammers(hammers)
	return w


func _make_target(parent: Node3D, pos: Vector3, max_hp := 2000.0, box_size := Vector3(1.6, 2.2, 1.2)) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos
	var health := Health.new()
	health.max_health = max_hp
	health.team = 1
	root.add_child(health)
	var hitbox := Hitbox.new()
	hitbox.body_part = Hitbox.BodyPart.BODY
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = box_size
	shape.shape = box
	hitbox.add_child(shape)
	root.add_child(hitbox)
	return {"root": root, "health": health, "hitbox": hitbox}


func _make_world_box(parent: Node3D, pos: Vector3, size: Vector3, rot_y_deg := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	body.global_position = pos
	body.rotation_degrees.y = rot_y_deg
	return body


func _make_real_enemy(parent: Node3D, pos: Vector3, max_hp := 1200.0) -> Enemy:
	var dummy := CharacterBody3D.new()
	parent.add_child(dummy)
	dummy.global_position = Vector3(0.0, 0.0, 2.0)
	var enemy := ENEMY_SCENE.instantiate() as Enemy
	parent.add_child(enemy)
	enemy.global_position = pos
	enemy.setup(dummy, [])
	if enemy.health != null:
		enemy.health.max_health = max_hp
		enemy.health.health = max_hp
	return enemy


func _sync_physics() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame


func _ready() -> void:
	seed(20261207)
	await _test_gatling_h1_maglev_spin()
	await _test_gatling_h2_critical_melt()
	await _test_gatling_h3_vent_blast()
	await _test_gatling_h4_casing_mines()
	await _test_gatling_h5_twin_ap()
	await _test_gatling_h6_vamp_cool()
	await _test_laser_h1_tri_prism_and_anti_recursion()
	await _test_laser_h2_pulse_cannon()
	await _test_laser_h3_heat_lock()
	await _test_laser_h4_scorch_trail()
	await _test_laser_h5_mirror_bounce_and_anti_recursion()
	await _test_laser_h6_critical_implode()
	await _test_combos_and_mutual_exclusion()

	await _reset_sandbox()
	print("M3-3 ENERGY HAMMERS: %s (%d checks, %d failures)" % [
		"ALL PASSED" if failures == 0 else "FAIL", checks, failures
	])
	get_tree().quit(0 if failures == 0 else 1)


func _test_gatling_h1_maglev_spin() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var target := _make_target(sb, Vector3(0.0, 1.6, -8.0), 1000.0)
	var w := _make_weapon(sb, cam, GATLING_RES, ["gatling_maglev_spin"])
	await _sync_physics()

	check("Gatling H1 is_spun_up() immediately without 0.55s ramp", w.is_spun_up())
	var ammo_before := w.ammo
	var hp_before := (target.health as Health).health
	w.set_trigger_held(true)
	w._process(0.016)
	check("Gatling H1 fires immediately on first trigger tick (zero spin-up delay)",
		w.ammo == ammo_before - 1
		and is_equal_approx(w.get_spin_progress(), 1.0)
		and (target.health as Health).health < hp_before)
	check("Gatling H1 lifts firing move speed scale from 0.62x to 0.95x",
		is_equal_approx(w.get_move_speed_scale(), 0.95))


func _test_gatling_h2_critical_melt() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var near_a := _make_target(sb, Vector3(0.0, 1.6, -5.0), 2000.0)
	var near_b := _make_target(sb, Vector3(0.0, 1.6, -9.5), 2000.0)
	var far_c := _make_target(sb, Vector3(0.0, 1.6, -16.0), 2000.0)
	var w := _make_weapon(sb, cam, GATLING_RES, ["gatling_critical_melt"])
	w.spin_progress = 1.0
	await _sync_physics()

	# Push overheat to 0.995 -> firing must NOT enter OVERHEATED lockout.
	w.overheat_heat = 0.995
	var hp_a := (near_a.health as Health).health
	var hp_b := (near_b.health as Health).health
	var hp_c := (far_c.health as Health).health
	var fired := w.try_fire()
	var dmg_a := hp_a - (near_a.health as Health).health
	var dmg_b := hp_b - (near_b.health as Health).health
	var dmg_c := hp_c - (far_c.health as Health).health
	var expected := GATLING_RES.damage * 1.4
	check("Gatling H2 does not overheat-lock at 100% heat and remains fireable",
		fired and not w.is_overheated() and w.get_energy_hammers().is_critical_melt_active())
	check("Gatling H2 12m molten cone penetrates both 5m and 9.5m enemies at 1.4x damage, stops before 16m",
		is_equal_approx(dmg_a, expected)
		and is_equal_approx(dmg_b, expected)
		and is_equal_approx(dmg_c, 0.0))


func _test_gatling_h3_vent_blast() -> void:
	var sb := await _reset_sandbox()
	_make_world_box(sb, Vector3(0.0, -0.5, -6.0), Vector3(30.0, 1.0, 30.0))
	var cam := _make_camera(sb)
	var enemy := _make_real_enemy(sb, Vector3(0.0, 0.0, -7.0), 1500.0)
	var w := _make_weapon(sb, cam, GATLING_RES, ["gatling_vent_blast"])
	await _sync_physics()

	# Rejects vent at 0 heat.
	w.overheat_heat = 0.0
	check("Gatling H3 rejects vent blast when heat is 0", not w.try_vent_blast())

	# Trigger at 100% heat while OVERHEATED -> clears overheat & deals 280 dmg + knockback.
	w.overheat_heat = 1.0
	w._state = Weapon.ActionState.OVERHEATED
	w._overheat_left = 1.5
	var hp_before := enemy.health.health
	var pos_before := enemy.global_position
	var blasted := w.try_vent_blast()
	for _i in 10:
		await get_tree().physics_frame
	var dmg := hp_before - enemy.health.health
	var pushed_z := pos_before.z - enemy.global_position.z
	check("Gatling H3 clears overheat lockout and resets overheat_heat to 0",
		blasted and is_equal_approx(w.overheat_heat, 0.0) and not w.is_overheated())
	check("Gatling H3 deals 280 max damage at 100% heat and knocks enemy backward",
		is_equal_approx(dmg, 280.0) and pushed_z > 0.35)


func _test_gatling_h4_casing_mines() -> void:
	var sb := await _reset_sandbox()
	_make_world_box(sb, Vector3(0.0, -0.5, -4.0), Vector3(30.0, 1.0, 30.0))
	var cam := _make_camera(sb)
	var w := _make_weapon(sb, cam, GATLING_RES, ["gatling_casing_mines"])
	w.spin_progress = 1.0
	await _sync_physics()

	for _i in 9:
		w._cooldown = 0.0
		w.try_fire()
	check("Gatling H4 spawns 0 mines after 9 shots", w.get_energy_hammers().get_active_mines().is_empty())

	w._cooldown = 0.0
	w.try_fire()
	var mines := w.get_energy_hammers().get_active_mines()
	check("Gatling H4 spawns 1 crystal casing mine on 10th shot", mines.size() == 1)

	var mine := mines[0]
	mine.set_physics_process(false)
	for _i in 8:
		mine.step(0.05)
	var victim := _make_target(sb, mine.global_position + Vector3(0.0, 0.6, 0.0), 500.0)
	var hp_before := (victim.health as Health).health
	await _sync_physics()
	if is_instance_valid(mine) and not mine.detonated:
		mine.step(0.05)
	var dmg := hp_before - (victim.health as Health).health
	check("Gatling H4 mine arms and detonates on enemy contact for exact 55 AoE damage",
		(not is_instance_valid(mine) or mine.detonated) and is_equal_approx(dmg, 55.0))


func _test_gatling_h5_twin_ap() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var front := _make_target(sb, Vector3(0.0, 1.6, -6.0), 2000.0)
	var back := _make_target(sb, Vector3(0.0, 1.6, -12.0), 2000.0)
	_make_world_box(sb, Vector3(0.0, 1.6, -16.0), Vector3(6.0, 6.0, 1.0))
	var behind_wall := _make_target(sb, Vector3(0.0, 1.6, -20.0), 2000.0)

	var base_w := _make_weapon(sb, cam, GATLING_RES, [])
	base_w.data.hip_spread = 2.2
	var twin_w := _make_weapon(sb, cam, GATLING_RES, ["gatling_twin_ap"])
	twin_w.data.hip_spread = 2.2
	check("Gatling H5 halves spread_degrees()",
		is_equal_approx(twin_w.spread_degrees(), base_w.spread_degrees() * 0.5))

	twin_w.data.hip_spread = 0.0
	twin_w.spin_progress = 1.0
	await _sync_physics()

	var hp_front := (front.health as Health).health
	var hp_back := (back.health as Health).health
	var hp_wall := (behind_wall.health as Health).health
	var fired := twin_w.try_fire()
	var dmg_front := hp_front - (front.health as Health).health
	var dmg_back := hp_back - (back.health as Health).health
	var dmg_wall := hp_wall - (behind_wall.health as Health).health
	var expected := GATLING_RES.damage * 2.2
	check("Gatling H5 adjusts fire rate to 0.55x (~0.118s cooldown)",
		fired and is_equal_approx(twin_w._cooldown, GATLING_RES.fire_interval / 0.55))
	check("Gatling H5 twin AP barrels deal exact 2.2x damage, pierce enemies, and stop at world wall",
		is_equal_approx(dmg_front, expected)
		and is_equal_approx(dmg_back, expected)
		and is_equal_approx(dmg_wall, 0.0))


func _test_gatling_h6_vamp_cool() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	_make_target(sb, Vector3(0.0, 1.6, -6.0), 10.0) # Dies in 1 gatling shot (16 dmg)
	var w := _make_weapon(sb, cam, GATLING_RES, ["gatling_vamp_cool"])
	w.spin_progress = 1.0
	w.overheat_heat = 0.60
	w.ammo = 40
	await _sync_physics()

	w.try_fire()
	# Expected heat: 0.60 - 0.35 (kill) + 0.011 (shot) = 0.261; ammo: 40 - 1 + 15 = 54.
	check("Gatling H6 kill reduces overheat by 35% and refills +15 magazine rounds",
		is_equal_approx(w.overheat_heat, 0.261) and w.ammo == 54)


func _test_laser_h1_tri_prism_and_anti_recursion() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var primary := _make_target(sb, Vector3(0.0, 1.6, -8.0), 2000.0)
	var near1 := _make_target(sb, Vector3(4.0, 1.6, -8.0), 2000.0)   # 4m from primary
	var near2 := _make_target(sb, Vector3(-6.0, 1.6, -8.0), 2000.0)  # 6m from primary
	var near3 := _make_target(sb, Vector3(0.0, 1.6, -16.5), 2000.0)  # 8.5m from primary (3rd -> excluded!)
	var hop2 := _make_target(sb, Vector3(8.5, 1.6, -8.0), 2000.0)    # 4.5m from near1, 8.5m from primary -> excluded by 2-target cap & 1-hop limit
	var far_hop2 := _make_target(sb, Vector3(12.5, 1.6, -8.0), 2000.0) # 8.5m from near1, 12.5m from primary -> must NOT chain!

	var w := _make_weapon(sb, cam, LASER_RES, ["laser_tri_prism"])
	var fork_boon := {"hits": 0}
	w.boon_hook = func(ev: StringName, ctx: Dictionary) -> void:
		if ev == &"hit_after" and bool(ctx.get("tri_prism_fork", false)) and int(ctx.get("proc_depth", -1)) == 0:
			fork_boon["hits"] = int(fork_boon["hits"]) + 1
	await _sync_physics()

	w.set_trigger_held(true)
	w._process(0.1)
	var dmg_primary := 2000.0 - (primary.health as Health).health
	var dmg_n1 := 2000.0 - (near1.health as Health).health
	var dmg_n2 := 2000.0 - (near2.health as Health).health
	var dmg_n3 := 2000.0 - (near3.health as Health).health
	var dmg_far := 2000.0 - (far_hop2.health as Health).health
	var dmg_hop2 := 2000.0 - (hop2.health as Health).health
	check("Laser H1 refracts to at most 2 nearest neighbors within 10m at 55% damage each",
		dmg_primary > 0.0
		and is_equal_approx(dmg_n1, dmg_primary * 0.55)
		and is_equal_approx(dmg_n2, dmg_primary * 0.55)
		and is_equal_approx(dmg_n3, 0.0)
		and is_equal_approx(dmg_hop2, 0.0))
	check("Laser H1 strictly caps at 1 hop (zero recursive chaining) and procs heart-demon boons",
		is_equal_approx(dmg_far, 0.0)
		and w.get_energy_hammers().get_tri_prism_hop_count() == 1
		and w.get_energy_hammers().get_tri_prism_target_count() == 2
		and int(fork_boon["hits"]) == 2)


func _test_laser_h2_pulse_cannon() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var t1 := _make_target(sb, Vector3(0.0, 1.6, -7.0), 2000.0)
	var t2 := _make_target(sb, Vector3(0.0, 1.6, -15.0), 2000.0)
	var w := _make_weapon(sb, cam, LASER_RES, ["laser_pulse_cannon"])
	await _sync_physics()

	# Partial charge (0.4s) does NOT fire continuous beam or deal damage.
	w.set_trigger_held(true)
	w._process(0.4)
	check("Laser H2 cancels continuous beam and charges cleanly at 0.4s",
		not w.is_beam_active()
		and is_equal_approx(w.get_energy_hammers().get_pulse_charge(), 0.5)
		and is_equal_approx((t1.health as Health).health, 2000.0))

	# Early release cancels charge cleanly without ammo spend.
	var ammo_before := w.ammo
	w.set_trigger_held(false)
	w._process(0.05)
	check("Laser H2 early release cancels charge without firing or spending ammo",
		is_equal_approx(w.get_energy_hammers().get_pulse_charge(), 0.0)
		and w.ammo == ammo_before)

	# Full 0.8s charge releases piercing 2.2x mega-beam through both targets.
	w.set_trigger_held(true)
	w._process(0.4)
	w._process(0.41)
	var dmg1 := 2000.0 - (t1.health as Health).health
	var dmg2 := 2000.0 - (t2.health as Health).health
	var expected := LASER_RES.beam_dps * 2.2
	check("Laser H2 0.8s charge fires full-arena piercing mega-beam at 2.2x burst damage",
		w.get_energy_hammers().get_pulse_fire_count() == 1
		and is_equal_approx(dmg1, expected)
		and is_equal_approx(dmg2, expected)
		and w.ammo < ammo_before)


func _test_laser_h3_heat_lock() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var w := _make_weapon(sb, cam, LASER_RES, ["laser_heat_lock"])
	await _sync_physics()

	# Ramp time compressed from 2.5s to 1.1s.
	w.set_trigger_held(true)
	w._process(0.55)
	check("Laser H3 reaches 50% heat at 0.55s (1.1s full ramp)", is_equal_approx(w.get_beam_heat(), 0.5))
	w._process(0.55)
	check("Laser H3 hits full 1.0 heat in 1.1s", is_equal_approx(w.get_beam_heat(), 1.0))

	# Release trigger -> holds heat locked for 2.2s, then cools after 2.2s.
	w.set_trigger_held(false)
	w._process(1.0)
	w._process(1.15)
	check("Laser H3 locks beam heat without decay across 2.15s (< 2.2s)",
		is_equal_approx(w.get_beam_heat(), 1.0))
	w._process(0.55) # 0.05s remaining lock + 0.50s cooling -> drops by 0.55 * 0.50 = 0.275
	check("Laser H3 resumes cooling after 2.2s hold expires",
		w.get_beam_heat() < 0.8 and w.get_beam_heat() > 0.65)


func _test_laser_h4_scorch_trail() -> void:
	var sb := await _reset_sandbox()
	_make_world_box(sb, Vector3(0.0, -0.5, -6.0), Vector3(30.0, 1.0, 30.0))
	var cam := _make_camera(sb, Vector3(0.0, 1.6, 0.0), Vector3(0.0, 0.0, -6.0))
	var w := _make_weapon(sb, cam, LASER_RES, ["laser_scorch_trail"])
	await _sync_physics()

	w.set_trigger_held(true)
	w._process(0.1)
	w.set_trigger_held(false)
	w._process(0.05)
	var trails := w.get_energy_hammers().get_active_scorch_trails()
	check("Laser H4 leaves a PrismScorchTrail on world floor", trails.size() == 1)

	var trail := trails[0]
	trail.set_physics_process(false)
	var enemy := _make_real_enemy(sb, Vector3(trail.global_position.x, 0.0, trail.global_position.z), 1000.0)
	# Also spawn a second overlapping trail nearby to prove zero DPS double-dipping.
	var second := PrismScorchTrail.new()
	sb.add_child(second)
	second.setup(trail.global_position + Vector3(0.4, 0.0, 0.0), Vector3.UP, null,
		LASER_RES.beam_dps * 0.45, 3.0, Callable(), w.get_energy_hammers())
	second.set_physics_process(false)
	w.get_energy_hammers()._active_scorch_trails.append(second)
	await _sync_physics()

	var hp_before := enemy.health.health
	for _i in 10:
		trail.step(0.1)
		second.step(0.1)
	var dmg := hp_before - enemy.health.health
	var expected_1s := LASER_RES.beam_dps * 0.45 # 32.4 DPS, NOT 64.8!
	check("Laser H4 scorch deals 45% beam DPS (deduped across overlap) and 25% slow",
		absf(dmg - expected_1s) < 0.2
		and is_equal_approx(enemy.effective_external_slow_scale(), 0.75))

	# Advance remaining 2.1s -> trails expire (3.0s total) and slow clears cleanly.
	for _i in 22:
		if is_instance_valid(trail):
			trail.step(0.1)
		if is_instance_valid(second):
			second.step(0.1)
	await _sync_physics()
	check("Laser H4 scorch expires after 3.0s and clears enemy 25% slow",
		is_equal_approx(enemy.effective_external_slow_scale(), 1.0))


func _test_laser_h5_mirror_bounce_and_anti_recursion() -> void:
	var sb := await _reset_sandbox()
	# Angled mirror wall at z=-8 rotated +45 deg around Y -> normal (+0.707, 0, +0.707) reflects -Z toward +X!
	_make_world_box(sb, Vector3(0.0, 1.6, -8.0), Vector3(6.0, 5.0, 0.5), 45.0)
	var corner_target := _make_target(sb, Vector3(6.0, 1.6, -8.0), 2000.0)
	var cam := _make_camera(sb, Vector3(0.0, 1.6, 0.0), Vector3(0.0, 1.6, -8.0))
	var w := _make_weapon(sb, cam, LASER_RES, ["laser_mirror_bounce"])
	await _sync_physics()

	w.set_trigger_held(true)
	w._process(0.1)
	var dmg_bounce := 2000.0 - (corner_target.health as Health).health
	var mid_heat := (0.0 + w.get_beam_heat()) * 0.5
	var ramp := lerpf(1.0, LASER_RES.beam_max_damage_scale, mid_heat)
	var expected := LASER_RES.beam_dps * 0.1 * ramp * 1.45
	check("Laser H5 accurately mirror-reflects off 45-deg wall and deals +45% damage",
		w.get_energy_hammers().is_mirror_bounce_active()
		and w.get_energy_hammers().get_mirror_bounce_count() == 1
		and absf(dmg_bounce - expected) < 0.15)

	# Facing two parallel walls -> strictly 1 bounce, zero infinite recursion!
	var sb2 := await _reset_sandbox()
	_make_world_box(sb2, Vector3(0.0, 1.6, -6.0), Vector3(8.0, 5.0, 0.5), 0.0)
	_make_world_box(sb2, Vector3(0.0, 1.6, 6.0), Vector3(8.0, 5.0, 0.5), 0.0)
	var cam2 := _make_camera(sb2, Vector3(0.0, 1.6, 0.0), Vector3(0.0, 1.6, -6.0))
	var w2 := _make_weapon(sb2, cam2, LASER_RES, ["laser_mirror_bounce"])
	await _sync_physics()
	w2.set_trigger_held(true)
	w2._process(0.1)
	check("Laser H5 between facing parallel walls strictly terminates after 1 reflection",
		w2.get_energy_hammers().get_mirror_bounce_count() == 1)


func _test_laser_h6_critical_implode() -> void:
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var primary := _make_target(sb, Vector3(0.0, 1.6, -8.0), 2000.0)
	var bystander := _make_target(sb, Vector3(3.0, 1.6, -8.0), 2000.0) # 3m away (<4m radius)
	var outside := _make_target(sb, Vector3(6.5, 1.6, -8.0), 2000.0)   # 6.5m away (>4m radius)
	# Give crystal shields to prove implosion deals TRUE DAMAGE bypassing shields!
	(primary.health as Health).grant_shield(500.0)
	(bystander.health as Health).grant_shield(500.0)

	var w := _make_weapon(sb, cam, LASER_RES, ["laser_critical_implode"])
	await _sync_physics()

	# Start at full ramp (beam_heat = 1.0 -> 2.2x >= 1.8x) and dwell 0.8s.
	w.beam_heat = 1.0
	w.set_trigger_held(true)
	for _i in 7:
		w._process(0.1)
	check("Laser H6 does not trigger before 0.8s dwell (at 0.7s)",
		w.get_energy_hammers().get_implode_count() == 0
		and is_equal_approx((bystander.health as Health).health, 2000.0))

	w._process(0.11)
	var bystander_hp_loss := 2000.0 - (bystander.health as Health).health
	var bystander_shield := (bystander.health as Health).shield_points
	var outside_hp_loss := 2000.0 - (outside.health as Health).health
	check("Laser H6 triggers at 0.8s: 4m 140 true damage bypassing shield + cools 30% heat",
		w.get_energy_hammers().get_implode_count() == 1
		and is_equal_approx(bystander_hp_loss, 140.0)
		and is_equal_approx(bystander_shield, 500.0)
		and is_equal_approx(outside_hp_loss, 0.0)
		and is_equal_approx(w.get_beam_heat(), 0.70))


func _test_combos_and_mutual_exclusion() -> void:
	# 1) Gatling H1 + H3
	var sb := await _reset_sandbox()
	var cam := _make_camera(sb)
	var t := _make_target(sb, Vector3(0.0, 1.6, -6.0), 2000.0)
	var g13 := _make_weapon(sb, cam, GATLING_RES, ["gatling_maglev_spin", "gatling_vent_blast"])
	await _sync_physics()
	g13.set_trigger_held(true)
	g13._process(0.016)
	g13.overheat_heat = 0.8
	var ok_vent := g13.try_vent_blast()
	check("Combo Gatling H1+H3: instant spin + 0.95x move + RMB vent blast",
		g13.has_hammer("gatling_maglev_spin")
		and g13.has_hammer("gatling_vent_blast")
		and is_equal_approx(g13.get_move_speed_scale(), 0.95)
		and ok_vent and is_equal_approx(g13.overheat_heat, 0.0)
		and (t.health as Health).health < 1800.0)

	# 2) Gatling H2 + H6
	sb = await _reset_sandbox()
	cam = _make_camera(sb)
	_make_target(sb, Vector3(0.0, 1.6, -6.0), 15.0)
	var g26 := _make_weapon(sb, cam, GATLING_RES, ["gatling_critical_melt", "gatling_vamp_cool"])
	g26.spin_progress = 1.0
	g26.overheat_heat = 0.90
	g26.ammo = 30
	await _sync_physics()
	g26.try_fire()
	check("Combo Gatling H2+H6: molten cone kill cools -35% heat and refills +15 ammo",
		not g26.is_overheated() and g26.overheat_heat < 0.60 and g26.ammo == 44)

	# 3) Laser H1 + H3
	sb = await _reset_sandbox()
	cam = _make_camera(sb)
	_make_target(sb, Vector3(0.0, 1.6, -8.0), 2000.0)
	var side := _make_target(sb, Vector3(4.0, 1.6, -8.0), 2000.0)
	var l13 := _make_weapon(sb, cam, LASER_RES, ["laser_tri_prism", "laser_heat_lock"])
	await _sync_physics()
	l13.set_trigger_held(true)
	l13._process(0.55)
	l13.set_trigger_held(false)
	l13._process(1.0)
	check("Combo Laser H1+H3: fast 1.1s ramp + 2.2s heat lock + Tri-Prism chain damage",
		is_equal_approx(l13.get_beam_heat(), 0.5)
		and (side.health as Health).health < 2000.0)

	# 4) Laser H2 + H5 (wall-bounced charged pulse sniper!)
	sb = await _reset_sandbox()
	_make_world_box(sb, Vector3(0.0, 1.6, -8.0), Vector3(6.0, 5.0, 0.5), 45.0)
	var corner := _make_target(sb, Vector3(6.0, 1.6, -8.0), 2000.0)
	cam = _make_camera(sb, Vector3(0.0, 1.6, 0.0), Vector3(0.0, 1.6, -8.0))
	var l25 := _make_weapon(sb, cam, LASER_RES, ["laser_pulse_cannon", "laser_mirror_bounce"])
	await _sync_physics()
	l25.set_trigger_held(true)
	l25._process(0.4)
	l25._process(0.41)
	var bounce_pulse_dmg := 2000.0 - (corner.health as Health).health
	var expected_combo := LASER_RES.beam_dps * 2.2 * 1.45
	check("Combo Laser H2+H5: charged pulse mega-beam mirror-bounces once off wall for 2.2x*1.45 damage (no unequipped scorch)",
		l25.get_energy_hammers().did_last_pulse_bounce()
		and l25.get_energy_hammers().get_active_scorch_trails().is_empty()
		and absf(bounce_pulse_dmg - expected_combo) < 0.2)

	# 5) Mutual exclusion sanity check
	var excl_g := _make_weapon(sb, cam, GATLING_RES, ["gatling_critical_melt", "gatling_vent_blast"])
	var excl_l := _make_weapon(sb, cam, LASER_RES, ["laser_tri_prism", "laser_pulse_cannon"])
	check("Mutually exclusive pairs (Gatling H2<->H3, Laser H1<->H2) strictly blocked",
		excl_g.get_active_hammers() == ["gatling_critical_melt"]
		and excl_l.get_active_hammers() == ["laser_tri_prism"])
