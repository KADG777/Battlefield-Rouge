extends Node3D

var checks := 0
var failures := 0


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
	print("%s %s" % ["PASS" if passed else "FAIL", label])


func _make_target(pos: Vector3, box_size: Vector3, max_hp: float) -> Dictionary:
	var root := Node3D.new()
	root.position = pos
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
	add_child(root)
	return {"root": root, "health": health, "hitbox": hitbox}


func _make_gatling_data() -> WeaponData:
	var d := WeaponData.new()
	d.weapon_id = "gatling"
	d.display_name = "黑曜加特林"
	d.gunshot_sound = "gun_pistol"
	d.fire_mode = WeaponData.FireMode.AUTO
	d.fire_interval = 0.08
	d.damage = 14.0
	d.magazine_size = 60
	d.reserve_ammo = -1
	d.secondary_mode = WeaponData.SecondaryMode.NONE
	d.spin_up_time = 0.6
	d.spin_down_time = 0.4
	d.spin_move_scale = 0.6
	d.hip_spread = 0.0
	d.spread_per_shot = 0.0
	d.max_spread = 0.0
	return d


func _make_laser_data() -> WeaponData:
	var d := WeaponData.new()
	d.weapon_id = "laser"
	d.display_name = "棱镜光束枪"
	d.gunshot_sound = "gun_pistol"
	d.fire_mode = WeaponData.FireMode.AUTO
	d.secondary_mode = WeaponData.SecondaryMode.NONE
	d.is_beam = true
	d.beam_dps = 60.0
	d.beam_heat_rate = 0.5
	d.beam_cool_rate = 0.5
	d.beam_max_damage_scale = 2.0
	d.beam_tick_interval = 0.1
	d.magazine_size = 60
	d.reserve_ammo = -1
	return d


func _make_weapon(cam: Camera3D, res: WeaponData) -> Weapon:
	var weapon := Weapon.new()
	weapon.data = res
	weapon.camera = cam
	add_child(weapon)
	weapon.set_process(false)
	return weapon


func _ready() -> void:
	seed(20261205)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.6, 0.0)
	add_child(cam)

	var target := _make_target(Vector3(0.0, 1.6, -5.0), Vector3(4.0, 4.0, 1.0), 5000.0)
	var health := target.health as Health
	var hitbox := target.hitbox as Hitbox
	await get_tree().physics_frame
	await get_tree().physics_frame

	# === Part 1: Gatling spin-up & move speed scale ===
	var gatling := _make_weapon(cam, _make_gatling_data())
	check("gatling idle spin_progress is 0 and move scale is 1.0",
		is_equal_approx(gatling.get_spin_progress(), 0.0)
		and not gatling.is_spinning()
		and not gatling.is_spun_up()
		and is_equal_approx(gatling.get_move_speed_scale(), 1.0))
	check("gatling rejects try_fire() before spin-up", not gatling.try_fire() and gatling.ammo == 60)

	var hp_before_spin := health.health
	gatling.set_trigger_held(true)
	gatling._process(0.2)
	var p1 := gatling.get_spin_progress()
	var s1 := gatling.get_move_speed_scale()
	check("gatling ramps spin_progress and reduces move scale at 0.2s",
		gatling.is_spinning()
		and not gatling.is_spun_up()
		and is_equal_approx(p1, 1.0 / 3.0)
		and s1 < 1.0 and s1 > 0.6
		and not gatling.try_fire()
		and gatling.ammo == 60
		and is_equal_approx(health.health, hp_before_spin))

	gatling._process(0.2)
	var p2 := gatling.get_spin_progress()
	var s2 := gatling.get_move_speed_scale()
	check("gatling continues ramping smoothly at 0.4s without firing",
		p2 > p1 and s2 < s1 and not gatling.is_spun_up() and gatling.ammo == 60)

	# Reaching 0.6s completes spin-up and fires first shot
	gatling._process(0.2)
	check("gatling reaches full spin at 0.6s with 0.6 move scale and fires",
		gatling.is_spun_up()
		and is_equal_approx(gatling.get_spin_progress(), 1.0)
		and is_equal_approx(gatling.get_move_speed_scale(), 0.6)
		and gatling.ammo == 59)

	# Continuous full-rate firing (5 more shots over 5 * 0.08s)
	for _i in 5:
		gatling._process(0.08)
	check("gatling fires continuously at full rate and deals real Hitbox damage",
		gatling.ammo == 54 and is_equal_approx(hp_before_spin - health.health, 6.0 * 14.0))

	# Spin-down recovers move speed scale back to 1.0
	gatling.set_trigger_held(false)
	gatling._process(0.2)
	check("gatling spins down halfway at 0.2s",
		is_equal_approx(gatling.get_spin_progress(), 0.5)
		and is_equal_approx(gatling.get_move_speed_scale(), 0.8))
	gatling._process(0.25)
	check("gatling completes spin-down and restores move scale to 1.0",
		is_equal_approx(gatling.get_spin_progress(), 0.0)
		and not gatling.is_spinning()
		and is_equal_approx(gatling.get_move_speed_scale(), 1.0))

	# Gatling Lv.5: spin_up_mul (0.72), damage_mul (1.70), magazine_mul (1.32 -> 80)
	gatling.set_weapon_level(5, true)
	check("gatling Lv.5 boosts magazine capacity to 80", gatling.magazine_capacity() == 80 and gatling.ammo == 80)
	var hp_gatling_lv5 := health.health
	gatling.set_trigger_held(true)
	gatling._process(0.22)
	check("gatling Lv.5 still spinning up at 0.22s", not gatling.is_spun_up() and gatling.ammo == 80)
	gatling._process(0.22) # total 0.44s > 0.6 * 0.72 = 0.432s
	check("gatling Lv.5 finishes spin-up early (0.44s < 0.6s) and fires scaled damage",
		gatling.is_spun_up()
		and gatling.ammo == 79
		and is_equal_approx(hp_gatling_lv5 - health.health, 14.0 * 1.70))
	gatling.deactivate()
	gatling.queue_free()

	# === Part 2: Laser continuous beam & 3D BeamVisual ===
	var laser := _make_weapon(cam, _make_laser_data())
	check("laser try_fire() returns false without spending ammo", not laser.try_fire() and laser.ammo == 60)

	var hp_beam_start := health.health
	laser.set_trigger_held(true)
	laser._process(0.1)
	var beam_vis := laser.get_beam_visual()
	check("holding trigger activates beam, hits target Hitbox, and shows BeamVisual",
		laser.is_beam_active()
		and laser.is_beam_hitting()
		and laser.get_beam_hit_collider() == hitbox
		and beam_vis != null
		and beam_vis.visible
		and laser.get_beam_origin().distance_to(cam.global_position) < 2.0
		and absf(laser.get_beam_end().z - (-4.5)) < 0.05)

	# Low-heat 0.4s window (already ran 0.1s above, run 3 more 0.1s steps -> heat 0.0 -> 0.2)
	for _i in 3:
		laser._process(0.1)
	var low_heat_damage := hp_beam_start - health.health
	var heat_after_low := laser.get_beam_heat()
	check("beam heat ramps smoothly during low-heat window (0.2) and deals continuous DPS",
		is_equal_approx(heat_after_low, 0.2)
		and is_equal_approx(low_heat_damage, 60.0 * 0.4 * lerpf(1.0, 2.0, 0.1)))

	# Ramp heat all the way to 1.0 (1.6s more at heat_rate 0.5)
	for _i in 16:
		laser._process(0.1)
	check("beam heat reaches 1.0 with 2.0x damage scale",
		is_equal_approx(laser.get_beam_heat(), 1.0)
		and is_equal_approx(laser.get_beam_damage_scale(), 2.0))

	# High-heat equal-duration 0.4s window
	var hp_high_start := health.health
	for _i in 4:
		laser._process(0.1)
	var high_heat_damage := hp_high_start - health.health
	check("high-heat beam window deals strictly higher damage (exact 2.0x base = 48.0)",
		high_heat_damage > low_heat_damage * 1.7
		and is_equal_approx(high_heat_damage, 60.0 * 0.4 * 2.0))

	# Releasing trigger stops beam, hides BeamVisual, cools heat
	laser.set_trigger_held(false)
	laser._process(0.2)
	check("releasing trigger deactivates beam, hides BeamVisual, and cools heat",
		not laser.is_beam_active()
		and not laser.is_beam_hitting()
		and not laser.get_beam_visual().visible
		and is_equal_approx(laser.get_beam_heat(), 0.9))
	for _i in 9:
		laser._process(0.2)
	check("beam heat cools all the way to 0.0", is_equal_approx(laser.get_beam_heat(), 0.0))

	# World wall occlusion blocks beam before target
	var wall := StaticBody3D.new()
	wall.collision_layer = CollisionLayers.WORLD
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(6.0, 6.0, 1.0)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	wall.position = Vector3(0.0, 1.6, -2.5)
	add_child(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var hp_behind_wall := health.health
	laser.set_trigger_held(true)
	for _i in 3:
		laser._process(0.1)
	check("world wall blocks beam before target behind wall",
		laser.is_beam_active()
		and laser.is_beam_hitting()
		and laser.get_beam_hit_collider() == wall
		and absf(laser.get_beam_end().z - (-2.0)) < 0.05
		and is_equal_approx(health.health, hp_behind_wall))
	laser.set_trigger_held(false)
	laser._process(0.1)
	wall.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame

	# Laser Lv.1 vs Lv.5: DPS boost (1.34x) and reduced ammo drain via beam_heat_mul (0.75x)
	var laser_lv1 := _make_weapon(cam, _make_laser_data())
	laser_lv1.set_weapon_level(1, true)
	var hp_l1 := health.health
	var ammo_l1_before := laser_lv1.ammo
	laser_lv1.set_trigger_held(true)
	for _i in 10:
		laser_lv1._process(0.1)
	var dmg_l1 := hp_l1 - health.health
	var spent_l1 := ammo_l1_before - laser_lv1.ammo
	laser_lv1.deactivate()
	laser_lv1.queue_free()

	var laser_lv5 := _make_weapon(cam, _make_laser_data())
	laser_lv5.set_weapon_level(5, true)
	check("laser Lv.5 boosts magazine capacity to 72", laser_lv5.magazine_capacity() == 72 and laser_lv5.ammo == 72)
	var hp_l5 := health.health
	var ammo_l5_before := laser_lv5.ammo
	laser_lv5.set_trigger_held(true)
	for _i in 10:
		laser_lv5._process(0.1)
	var dmg_l5 := hp_l5 - health.health
	var spent_l5 := ammo_l5_before - laser_lv5.ammo
	check("laser Lv.5 scales beam DPS by 1.70x*1.18x and reduces ammo drain via beam_heat_mul (0.75)",
		is_equal_approx(dmg_l5, dmg_l1 * 1.70 * 1.18)
		and spent_l1 == 10
		and spent_l5 < spent_l1
		and spent_l5 == 7)

	# deactivate() stops active beam and hides BeamVisual
	check("laser_lv5 still active before deactivate()",
		laser_lv5.is_beam_active() and laser_lv5.get_beam_visual().visible)
	laser_lv5.deactivate()
	check("deactivate() stops beam and hides BeamVisual",
		not laser_lv5.is_beam_active()
		and not laser_lv5.get_beam_visual().visible
		and not laser_lv5.is_processing())

	laser.deactivate()
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	print("BEAM AND SPINUP: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
