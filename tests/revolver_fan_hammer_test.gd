extends Node3D

var checks := 0
var failures := 0


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
	print("%s %s" % ["PASS" if passed else "FAIL", label])


func _make_target(pos: Vector3, box_size: Vector3, part: Hitbox.BodyPart, max_hp: float) -> Dictionary:
	var root := Node3D.new()
	root.position = pos
	var health := Health.new()
	health.max_health = max_hp
	health.team = 1
	root.add_child(health)
	var hitbox := Hitbox.new()
	hitbox.body_part = part
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = box_size
	shape.shape = box
	hitbox.add_child(shape)
	root.add_child(hitbox)
	add_child(root)
	return {"root": root, "health": health, "hitbox": hitbox}


func _has_playing_voice(weapon: Weapon, expected_stream: AudioStream) -> bool:
	for voice in weapon._shot_voices:
		if voice.playing and voice.stream == expected_stream:
			return true
	return false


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

	var pistol_data := load("res://weapons/obsidian_pistol/obsidian_pistol.tres") as WeaponData
	check("obsidian_pistol.tres loads as WeaponData", pistol_data != null)
	check("obsidian_pistol.tres has weapon_id obsidian_pistol", pistol_data.weapon_id == "obsidian_pistol")
	check("obsidian_pistol.tres damage is 40.0", is_equal_approx(pistol_data.damage, 40.0))
	check("obsidian_pistol.tres magazine_size is 6", pistol_data.magazine_size == 6)
	check("obsidian_pistol.tres secondary_mode is FAN_HAMMER",
		pistol_data.secondary_mode == WeaponData.SecondaryMode.FAN_HAMMER)
	check("obsidian_pistol.tres ads_move_scale is 1.0", is_equal_approx(pistol_data.ads_move_scale, 1.0))

	var weapon := _make_weapon(cam, pistol_data)
	check("revolver starts with 6 rounds", weapon.ammo == 6 and weapon.magazine_capacity() == 6)

	# ADS disabled checks
	check("can_ads() is false on revolver", not weapon.can_ads())
	weapon.aiming = true
	check("setting aiming = true keeps aiming false", not weapon.aiming)
	check("fov_for(75.0) stays 75.0 without ADS", is_equal_approx(weapon.fov_for(75.0), 75.0))
	check("get_move_speed_scale() stays 1.0 without ADS", is_equal_approx(weapon.get_move_speed_scale(), 1.0))

	# Single-shot body & head hitbox damage
	var body_target := _make_target(Vector3(0.0, 1.6, -5.0), Vector3(6.0, 6.0, 1.0), Hitbox.BodyPart.BODY, 2000.0)
	var body_health := body_target.health as Health
	await get_tree().physics_frame
	await get_tree().physics_frame

	var hp_before := body_health.health
	check("single-shot fire succeeds", weapon.try_fire())
	check("single-shot body hit deals exact 40.0 damage", is_equal_approx(hp_before - body_health.health, 40.0))
	check("single-shot plays gun_pistol audio stream",
		_has_playing_voice(weapon, ProceduralAudio.generate("gun_pistol")))

	(body_target.root as Node3D).queue_free()
	var head_target := _make_target(Vector3(0.0, 1.6, -5.0), Vector3(6.0, 6.0, 1.0), Hitbox.BodyPart.HEAD, 2000.0)
	var head_health := head_target.health as Health
	await get_tree().physics_frame
	await get_tree().physics_frame

	weapon._process(0.2)
	var head_hp_before := head_health.health
	check("headshot single fire succeeds", weapon.try_fire())
	var expected_head := 40.0 * pistol_data.weakpoint_multiplier
	check("single-shot head hit applies weakpoint multiplier (64.0)",
		is_equal_approx(head_hp_before - head_health.health, expected_head))

	(head_target.root as Node3D).queue_free()
	body_target = _make_target(Vector3(0.0, 1.6, -5.0), Vector3(8.0, 8.0, 1.0), Hitbox.BodyPart.BODY, 5000.0)
	body_health = body_target.health as Health
	await get_tree().physics_frame
	await get_tree().physics_frame

	# Full 6-round Fan Hammer
	weapon.set_weapon_level(1, true)
	weapon._process(0.5)

	var counts := {
		"fan_started": 0,
		"fan_finished": 0,
		"reload_started": 0,
		"reload_finished": 0,
		"refilled": 0,
		"shots_fired": 0,
	}
	var pitches: Array[float] = []
	var shake_degrees_list: Array[float] = []
	var fan_spreads: Array[float] = []

	weapon.fan_hammer_started.connect(func(): counts.fan_started += 1)
	weapon.fan_hammer_finished.connect(func(): counts.fan_finished += 1)
	weapon.reload_started.connect(func(_d: float): counts.reload_started += 1)
	weapon.reload_finished.connect(func(): counts.reload_finished += 1)
	weapon.ammo_refilled.connect(func(): counts.refilled += 1)
	weapon.recoil.connect(func(pitch: float, _yaw: float, _manual: float): pitches.append(pitch))
	weapon.shake.connect(func(deg: float, _fov: float, _dur: float): shake_degrees_list.append(deg))
	weapon.fired.connect(func():
		counts.shots_fired += 1
		if weapon.is_fan_hammering():
			fan_spreads.append(weapon.spread_degrees())
	)

	for voice in weapon._shot_voices:
		voice.stop()
	var hp_fan_start := body_health.health
	var view_z_before := weapon._view.position.z
	check("try_fan_hammer() starts full-mag fan", weapon.try_fan_hammer())
	check("fan-hammer shot plays gun_pistol_fan audio stream (not gun_pistol)",
		_has_playing_voice(weapon, ProceduralAudio.generate("gun_pistol_fan"))
		and not _has_playing_voice(weapon, ProceduralAudio.generate("gun_pistol")))
	check("fan_hammer_started emitted once", counts.fan_started == 1)
	check("is_fan_hammering() true after first fan shot", weapon.is_fan_hammering())
	check("first fan shot spends 1 round immediately", weapon.ammo == 5 and counts.shots_fired == 1)
	check("try_fire() blocked mid-fan", not weapon.try_fire())
	weapon.try_reload()
	check("manual try_reload() blocked mid-fan", not weapon.is_reloading())
	check("second try_fan_hammer() blocked mid-fan", not weapon.try_fan_hammer())

	# Step half fan_fire_interval (0.045s): should not fire yet, and viewmodel should show kick displacement
	weapon._process(0.045)
	check("half fan_fire_interval does not fire early", counts.shots_fired == 1 and weapon.ammo == 5)
	check("viewmodel kicked back during fan hammer", weapon._view.position.z > view_z_before + 0.005)

	# Complete remaining 5 shots at fan_fire_interval cadence (0.095s)
	weapon._process(0.05)
	check("2nd fan shot fires at 0.095s", counts.shots_fired == 2 and weapon.ammo == 4)
	for _i in 4:
		weapon._process(0.095)

	check("full 6-round fan empties magazine", counts.shots_fired == 6 and weapon.ammo == 0)
	check("fan_hammer_finished emitted on empty", counts.fan_finished == 1 and not weapon.is_fan_hammering())
	check("fan hammer damage applies fan_damage_scale (6 * 40 * 0.72 = 172.8)",
		is_equal_approx(hp_fan_start - body_health.health, 6.0 * 40.0 * 0.72))

	var pitch_escalates := pitches.size() == 6
	for i in range(1, pitches.size()):
		if pitches[i] <= pitches[i - 1]:
			pitch_escalates = false
	check("camera recoil pitch escalates strictly across all 6 fan shots",
		pitch_escalates and is_equal_approx(pitches[0], 1.6) and is_equal_approx(pitches[5], 1.6 * (1.0 + 0.12 * 5.0)))

	var spread_escalates := fan_spreads.size() >= 5
	for i in range(1, fan_spreads.size()):
		if fan_spreads[i] <= fan_spreads[i - 1]:
			spread_escalates = false
	check("spread escalates strictly across consecutive fan shots", spread_escalates)
	check("shake emitted on all 6 fan shots with 1.15x fan intensity",
		shake_degrees_list.size() == 6 and is_equal_approx(shake_degrees_list[0], pistol_data.shake_degrees * 1.15))

	check("auto reassembly reload triggered at 0 ammo", weapon.is_reloading() and counts.reload_started == 1)
	for _i in 10:
		weapon._process(0.1)
	check("reassembly completes and refills to 6",
		not weapon.is_reloading() and weapon.ammo == 6 and counts.reload_finished == 1 and counts.refilled == 1)

	# Partial 4-round Fan Hammer
	weapon._process(0.5)
	check("partial setup shot 1", weapon.try_fire())
	weapon._process(0.2)
	check("partial setup shot 2", weapon.try_fire())
	weapon._process(0.2)
	check("magazine has 4 rounds before partial fan", weapon.ammo == 4)

	counts.shots_fired = 0
	var hp_partial_start := body_health.health
	var fan_finished_before: int = counts.fan_finished
	var reload_started_before: int = counts.reload_started
	check("partial 4-round try_fan_hammer() starts", weapon.try_fan_hammer())
	for _i in 3:
		weapon._process(0.095)
	check("partial fan empties exactly 4 rounds", counts.shots_fired == 4 and weapon.ammo == 0)
	check("partial fan deals 4 * 40 * 0.72 = 115.2 damage",
		is_equal_approx(hp_partial_start - body_health.health, 4.0 * 40.0 * 0.72))
	check("partial fan finishes and auto-reloads",
		counts.fan_finished == fan_finished_before + 1
		and weapon.is_reloading()
		and counts.reload_started == reload_started_before + 1)
	for _i in 10:
		weapon._process(0.1)
	check("partial fan reload refills to 6", weapon.ammo == 6 and not weapon.is_reloading())

	# Weapon level scaling: Lv.1 vs Lv.3 vs Lv.5
	weapon.set_weapon_level(1, true)
	weapon._process(0.5)
	var hp_lv1 := body_health.health
	weapon.try_fire()
	var dmg_lv1 := hp_lv1 - body_health.health
	weapon._process(0.16)
	var lv1_can_refire_at_160ms := weapon.try_fire()

	weapon.set_weapon_level(3, true)
	var cap_lv3 := weapon.magazine_capacity()
	weapon._process(0.5)
	var hp_lv3 := body_health.health
	weapon.try_fire()
	var dmg_lv3 := hp_lv3 - body_health.health

	weapon.set_weapon_level(5, true)
	var cap_lv5 := weapon.magazine_capacity()
	weapon._process(0.5)
	var hp_lv5 := body_health.health
	weapon.try_fire()
	var dmg_lv5 := hp_lv5 - body_health.health
	weapon._process(0.16)
	var lv5_can_refire_at_160ms := weapon.try_fire()

	check("weapon_level magazine capacity scales 6 -> 7 -> 8 (Lv.1/3/5)",
		cap_lv3 == 7 and cap_lv5 == 8 and weapon.ammo == 6)
	check("weapon_level damage scales Lv.1 (40) -> Lv.3 (52.8) -> Lv.5 (68.0)",
		is_equal_approx(dmg_lv1, 40.0)
		and is_equal_approx(dmg_lv3, 40.0 * 1.32)
		and is_equal_approx(dmg_lv5, 40.0 * 1.70))
	check("weapon_level fire_rate_mul lets Lv.5 refire at 0.16s while Lv.1 rejects",
		not lv1_can_refire_at_160ms and lv5_can_refire_at_160ms)

	# Fan spread tightening via fan_spread_mul (Lv.1 vs Lv.5)
	weapon.set_weapon_level(1, true)
	weapon._process(1.0)
	weapon.try_fan_hammer()
	weapon._process(0.095)
	weapon._process(0.095)
	var lv1_fan_spread := weapon.spread_degrees()
	for _i in 6:
		weapon._process(0.095)
	for _i in 10:
		weapon._process(0.1)

	weapon.set_weapon_level(5, true)
	weapon._process(1.0)
	weapon.try_fan_hammer()
	var lv5_interval := pistol_data.fan_fire_interval / 1.20
	weapon._process(lv5_interval)
	weapon._process(lv5_interval)
	var lv5_fan_spread := weapon.spread_degrees()
	check("Lv.5 fan_spread_mul tightens fan spread vs Lv.1",
		lv5_fan_spread < lv1_fan_spread
		and is_equal_approx(lv1_fan_spread, pistol_data.hip_spread + 3.0 * 1.8 * 1.0)
		and is_equal_approx(lv5_fan_spread, pistol_data.hip_spread + 3.0 * 1.8 * 0.75))

	# Clean finish of Lv.5 fan
	weapon.deactivate()

	# Pause freezes fan hammer; deactivate() cancels mid-fan without spending extra ammo or reloading
	var weapon2 := _make_weapon(cam, pistol_data)
	var w2_counts := {"finished": 0, "reloaded": 0}
	weapon2.fan_hammer_finished.connect(func(): w2_counts.finished += 1)
	weapon2.reload_started.connect(func(_d: float): w2_counts.reloaded += 1)

	check("pause test fan starts", weapon2.try_fan_hammer())
	var ammo_after_first := weapon2.ammo
	get_tree().paused = true
	weapon2._process(0.5)
	var frozen_mid_fan := weapon2.is_fan_hammering() and weapon2.ammo == ammo_after_first
	get_tree().paused = false
	check("pause freezes fan hammer without firing", frozen_mid_fan)

	weapon2.deactivate()
	check("deactivate() cancels fan hammer without extra shots or reload",
		not weapon2.is_fan_hammering()
		and w2_counts.finished == 1
		and weapon2.ammo == ammo_after_first
		and not weapon2.is_reloading()
		and w2_counts.reloaded == 0)

	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	print("REVOLVER FAN HAMMER: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
