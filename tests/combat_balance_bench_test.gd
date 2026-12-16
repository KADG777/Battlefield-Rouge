extends Node3D
## Headless combat balance benchmark & contract verification against Deadzone Rogue skeleton.
## Instantiates real Player, Stats, Health, Weapon, BoonManager, BoonOffers, and weapon .tres
## resources to verify all 5 combat balance pillars and print Before vs After telemetry.

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const WEAPON_IDS := ["obsidian_pistol", "laser", "rifle", "shotgun", "gatling"]
const WEAPON_PATHS := {
	"obsidian_pistol": "res://weapons/obsidian_pistol/obsidian_pistol.tres",
	"laser": "res://weapons/laser/laser.tres",
	"rifle": "res://weapons/rifle/rifle.tres",
	"shotgun": "res://weapons/shotgun/shotgun.tres",
	"gatling": "res://weapons/gatling/gatling.tres",
}
const BEFORE_BASELINE := {
	"obsidian_pistol": {"sust_lv1": 248.7, "sust_lv5": 391.2, "wp_lv1": 200.0},
	"laser": {"sust_lv1": 67.4, "sust_lv5": 103.0, "wp_lv1": 180.0},
	"rifle": {"sust_lv1": 178.7, "sust_lv5": 273.5, "wp_lv1": 70.0},
	"shotgun": {"sust_lv1": 193.9, "sust_lv5": 291.7, "wp_lv1": 300.0},
	"gatling": {"sust_lv1": 163.6, "sust_lv5": 257.3, "wp_lv1": 40.0},
}
const BASE_LIGHT_HP := 65.0
const BASE_TRASH_HP := 100.0
const BASE_ELITE_HP := 190.0
const BASE_BOSS_HP := 2200.0

var _checks := 0
var _failures := 0
var _elapsed := 0.0


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed > 60.0:
		push_error("Combat balance bench test timed out")
		get_tree().quit(1)


func _ready() -> void:
	await get_tree().process_frame
	await _run_suite()
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	OS.delay_msec(150)
	await get_tree().process_frame
	print("COMBAT BALANCE BENCH: %d checks, %d failed" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(label: String, passed: bool, detail: String = "") -> void:
	_checks += 1
	if not passed:
		_failures += 1
	var suffix := "" if detail.is_empty() else " | " + detail
	print(("PASS " if passed else "FAIL ") + label + suffix)


func _build_dummy(pos: Vector3, max_hp: float, headshot_mult: float = Health.DEFAULT_HEADSHOT_MULTIPLIER, body_part: Hitbox.BodyPart = Hitbox.BodyPart.BODY) -> Dictionary:
	var root := StaticBody3D.new()
	root.collision_layer = CollisionLayers.NONE
	root.collision_mask = CollisionLayers.NONE
	add_child(root)
	root.global_position = pos

	var health := Health.new()
	health.team = 1
	health.max_health = max_hp
	health.headshot_multiplier = headshot_mult
	root.add_child(health)

	var hb := Hitbox.new()
	hb.health = health
	hb.body_part = body_part
	hb.collision_layer = CollisionLayers.HITBOXES
	hb.collision_mask = CollisionLayers.NONE
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 2.4, 2.4)
	shape.shape = box
	hb.add_child(shape)
	root.add_child(hb)

	return {"root": root, "health": health, "hitbox": hb}


func _load_weapon(id: String) -> WeaponData:
	return load(WEAPON_PATHS[id]) as WeaponData


func _expected_crit_factor(stats: Stats) -> float:
	var chance := clampf(stats.get_value(Stats.CRIT_CHANCE), 0.0, 1.0)
	var mult := maxf(stats.get_value(Stats.CRIT_MULTIPLIER), 1.0)
	return 1.0 + chance * (mult - 1.0)


func _calc_sustained_dps(id: String, level: int, stats: Stats, fan_mode: bool = false) -> float:
	var data := _load_weapon(id)
	var spec := WeaponCatalog.level_spec(id, level)
	var dmg_mul := spec.damage_mul * stats.get_value(Stats.DAMAGE) * stats.get_value(Stats.PRIMARY_DAMAGE)
	var rate_mul := spec.fire_rate_mul * stats.get_value(Stats.FIRE_RATE) * stats.get_value(Stats.PRIMARY_FIRE_RATE)
	var mag := maxi(1, ceili(float(data.magazine_size) * spec.magazine_mul * stats.get_value(Stats.MAGAZINE_SIZE)))
	var reload := data.reload_time_empty / maxf(stats.get_value(Stats.RELOAD_SPEED), 0.1)
	var crit_ev := _expected_crit_factor(stats)

	if data.is_beam:
		# Simulate continuous beam over a full magazine + overheat cycle using real WeaponData curves.
		var tick := maxf(data.beam_tick_interval, 0.02)
		var heat_mul := spec.special_stat_value if spec.special_stat_key == "beam_heat_mul" else 1.0
		var ramp_t := (1.0 / data.beam_heat_rate) if data.beam_heat_rate > 0.0 else data.beam_ramp_time
		var dwell_t := data.beam_overheat_dwell / maxf(heat_mul, 0.1)
		var active_before_overheat := ramp_t + dwell_t
		var active_ammo_time := float(mag) * tick / maxf(heat_mul, 0.1)
		var active_t := minf(active_before_overheat, active_ammo_time)
		var ramp_used := minf(active_t, ramp_t)
		var dwell_used := maxf(active_t - ramp_t, 0.0)
		var avg_ramp_scale := lerpf(1.0, data.beam_max_damage_scale, 0.5 * (ramp_used / maxf(ramp_t, 0.001)))
		var beam_base_dps := data.beam_dps * dmg_mul * rate_mul
		var cycle_dmg := beam_base_dps * (ramp_used * avg_ramp_scale + dwell_used * data.beam_max_damage_scale)
		var downtime := data.beam_overheat_cooldown_time if active_before_overheat <= active_ammo_time else reload
		return (cycle_dmg / maxf(active_t + downtime, 0.001)) * crit_ev

	if fan_mode:
		var shot_dmg := data.damage * data.fan_damage_scale * float(data.pellets) * dmg_mul
		var shot_dt := data.fan_fire_interval / maxf(rate_mul, 0.001)
		var cycle_t := float(mag) * shot_dt + reload
		return (shot_dmg * float(mag) / maxf(cycle_t, 0.001)) * crit_ev

	var shot_dmg := data.damage * float(data.pellets) * dmg_mul
	var shot_dt := data.fire_interval / maxf(rate_mul, 0.001)
	var spin_mul := spec.special_stat_value if spec.special_stat_key == "spin_up_mul" else 1.0
	var spin_up := data.spin_up_time * spin_mul
	var cycle_t := float(mag) * shot_dt + reload + spin_up
	return (shot_dmg * float(mag) / maxf(cycle_t, 0.001)) * crit_ev


func _run_suite() -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	player.global_position = Vector3.ZERO
	player.weapon.camera.global_position = Vector3(0, 1.5, 0)
	player.weapon.camera.look_at(Vector3(0, 1.5, -6), Vector3.UP)
	await get_tree().physics_frame
	await get_tree().physics_frame

	# ------------------------------------------------------------------
	# PILLAR 1: Weapon DPS hierarchy at Lv1 & Lv5 + no Pistol 1-tap on 65 HP
	# ------------------------------------------------------------------
	var dps_lv1: Dictionary = {}
	var dps_lv5: Dictionary = {}
	for id in WEAPON_IDS:
		dps_lv1[id] = _calc_sustained_dps(id, 1, player.stats)
		dps_lv5[id] = _calc_sustained_dps(id, 5, player.stats)
	var fan_lv1 := _calc_sustained_dps("obsidian_pistol", 1, player.stats, true)
	var fan_lv5 := _calc_sustained_dps("obsidian_pistol", 5, player.stats, true)

	_check(
		"P1 Lv1 DPS hierarchy: Pistol < Laser < Rifle < Shotgun CQC < Gatling",
		dps_lv1["obsidian_pistol"] < dps_lv1["laser"]
		and dps_lv1["laser"] < dps_lv1["rifle"]
		and dps_lv1["rifle"] < dps_lv1["shotgun"]
		and dps_lv1["shotgun"] < dps_lv1["gatling"],
		"pistol=%.1f laser=%.1f rifle=%.1f shotgun=%.1f gatling=%.1f" % [
			dps_lv1["obsidian_pistol"], dps_lv1["laser"], dps_lv1["rifle"], dps_lv1["shotgun"], dps_lv1["gatling"]
		]
	)
	_check(
		"P1 Lv5 DPS hierarchy preserved: Pistol < Laser/Rifle < Shotgun CQC < Gatling",
		dps_lv5["obsidian_pistol"] < dps_lv5["laser"]
		and dps_lv5["obsidian_pistol"] < dps_lv5["rifle"]
		and dps_lv5["rifle"] < dps_lv5["shotgun"]
		and dps_lv5["shotgun"] < dps_lv5["gatling"],
		"pistol=%.1f laser=%.1f rifle=%.1f shotgun=%.1f gatling=%.1f" % [
			dps_lv5["obsidian_pistol"], dps_lv5["laser"], dps_lv5["rifle"], dps_lv5["shotgun"], dps_lv5["gatling"]
		]
	)
	_check(
		"P1 Pistol Fan sustained DPS stays below Heavy Primaries (Rifle/Shotgun/Gatling)",
		fan_lv1 < dps_lv1["rifle"] and fan_lv1 < dps_lv1["shotgun"] and fan_lv1 < dps_lv1["gatling"]
		and fan_lv5 < dps_lv5["rifle"] and fan_lv5 < dps_lv5["shotgun"] and fan_lv5 < dps_lv5["gatling"],
		"fan_lv1=%.1f fan_lv5=%.1f" % [fan_lv1, fan_lv5]
	)

	# Live raycast check: Pistol Lv1 0-boon non-crit weakpoint < 65 HP
	player.stats.set_modifier(&"bench_no_crit", {Stats.CRIT_CHANCE: {"add": -1.0}})
	player.equip_weapon("obsidian_pistol", 1)
	var head_dummy := _build_dummy(Vector3(0, 1.5, -5.0), BASE_LIGHT_HP, Health.DEFAULT_HEADSHOT_MULTIPLIER, Hitbox.BodyPart.HEAD)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var light_before: float = head_dummy.health.health
	player.weapon.try_fire()
	var pistol_wp_dealt: float = light_before - head_dummy.health.health
	_check(
		"P1 Pistol Lv1 0-boon weakpoint shot < 65 HP lowest Depth-0 trash (no 1-tap)",
		is_equal_approx(pistol_wp_dealt, 64.0) and pistol_wp_dealt < BASE_LIGHT_HP and not head_dummy.health.is_dead(),
		"dealt=%.2f hp_left=%.2f" % [pistol_wp_dealt, head_dummy.health.health]
	)
	head_dummy.root.queue_free()
	player.stats.remove_modifier(&"bench_no_crit")
	await get_tree().physics_frame

	# ------------------------------------------------------------------
	# PILLAR 2: Armor DR curve + Persistent 50-point regenerating shield
	# ------------------------------------------------------------------
	var dr0 := Stats.armor_damage_reduction(0.0)
	var dr1 := Stats.armor_damage_reduction(1.0)
	var dr4 := Stats.armor_damage_reduction(4.0)
	var dr100 := Stats.armor_damage_reduction(100.0)
	_check(
		"P2 Armor DR formula: 0->0%, 1->20%, 4->50%, 100->75% cap",
		is_equal_approx(dr0, 0.0) and is_equal_approx(dr1, 0.20)
		and is_equal_approx(dr4, 0.50) and is_equal_approx(dr100, 0.75),
		"dr=[%.2f, %.2f, %.2f, %.2f]" % [dr0, dr1, dr4, dr100]
	)
	var ehp_base := Stats.effective_health(100.0, 0.0, 0.0)
	var ehp_a1 := Stats.effective_health(100.0, 0.0, 1.0)
	var ehp_a4 := Stats.effective_health(100.0, 0.0, 4.0)
	var ehp_boon_sh := Stats.effective_health(100.0, 35.0, 4.0)
	_check(
		"P2 Player EHP helper (no 50 base shield): armor 0->100, 1->125, 4->200, +35 boon shield->270",
		is_equal_approx(ehp_base, 100.0) and is_equal_approx(ehp_a1, 125.0)
		and is_equal_approx(ehp_a4, 200.0) and is_equal_approx(ehp_boon_sh, 270.0),
		"ehp=[%.1f, %.1f, %.1f, %.1f]" % [ehp_base, ehp_a1, ehp_a4, ehp_boon_sh]
	)

	_check(
		"P2 Player starts with zero passive base shield and zero auto-regen (1A)",
		is_zero_approx(player.health.max_shield)
		and is_zero_approx(player.health.shield_points)
		and is_zero_approx(player.health.shield_regeneration_rate)
		and is_zero_approx(player.health.shield_regeneration_delay),
		"shield=%.1f/%.1f rate=%.1f delay=%.1f" % [
			player.health.shield_points, player.health.max_shield,
			player.health.shield_regeneration_rate, player.health.shield_regeneration_delay
		]
	)

	# Without base shield, incoming damage hits HP directly and never auto-regenerates shield
	var hp_start := player.health.health
	player.health.apply_damage(30.0, Hitbox.BodyPart.BODY, null)
	_check(
		"P2 Incoming 30 damage hits HP directly with no base shield buffer",
		is_zero_approx(player.health.shield_points) and is_equal_approx(player.health.health, hp_start - 30.0),
		"shield=%.1f hp=%.1f" % [player.health.shield_points, player.health.health]
	)

	player.health._physics_process(5.0)
	_check(
		"P2 No passive shield regeneration occurs after 5.0s out of combat",
		is_zero_approx(player.health.shield_points) and is_zero_approx(player.health.max_shield),
		"shield=%.1f" % player.health.shield_points
	)

	# Armor DR reduces incoming HP damage directly, and independent boon shield absorbs after armor DR
	player.health.health = player.health.max_health
	player.stats.set_modifier(&"bench_armor", {Stats.ARMOR: {"add": 4.0}})
	var hp_before_armor := player.health.health
	player.health.apply_damage(40.0, Hitbox.BodyPart.BODY, null)
	_check(
		"P2 Armor=4 reduces 40 damage by 50% to 20 on HP directly",
		is_equal_approx(hp_before_armor - player.health.health, 20.0)
		and is_equal_approx(float(player.health.last_damage_context.get("armor_reduction", 0.0)), 0.50),
		"hp_lost=%.1f dr=%.2f" % [hp_before_armor - player.health.health, float(player.health.last_damage_context.get("armor_reduction", 0.0))]
	)
	player.health.clear_hurt_grace()
	player.boons.grant_shield(35.0)
	var hp_with_boon_sh := player.health.health
	player.health.apply_damage(40.0, Hitbox.BodyPart.BODY, null)
	_check(
		"P2 Independent boon shield absorbs post-armor damage (40 -> 20 absorbed, 15 left)",
		is_equal_approx(player.health.health, hp_with_boon_sh)
		and is_equal_approx(player.boons.shield_amount, 15.0),
		"hp=%.1f boon_shield=%.1f" % [player.health.health, player.boons.shield_amount]
	)
	player.boons.shield_amount = 0.0
	player.boons.shield_peak = 0.0
	_check(
		"P2 Flinch immunity contract preserved: Stats.ARMOR > 0 when armored",
		player.stats.get_value(Stats.ARMOR) > 0.0
	)
	player.stats.remove_modifier(&"bench_armor")
	_check(
		"P2 Flinch immunity clears when armor removed: Stats.ARMOR == 0",
		is_equal_approx(player.stats.get_value(Stats.ARMOR), 0.0)
	)

	# Bypassed by true_damage and unbuffered (using independent boon shield)
	player.boons.grant_shield(35.0)
	var hp_pre_true := player.health.health
	var sh_pre_true := player.boons.shield_amount
	player.health.apply_true_damage(12.0, null)
	_check(
		"P2 true_damage bypasses independent boon shield",
		is_equal_approx(player.health.health, hp_pre_true - 12.0) and is_equal_approx(player.boons.shield_amount, sh_pre_true),
		"hp=%.1f boon_shield=%.1f" % [player.health.health, player.boons.shield_amount]
	)
	player.health.clear_hurt_grace()
	player.health.unbuffered = true
	var hp_pre_unbuf := player.health.health
	var sh_pre_unbuf := player.boons.shield_amount
	player.health.apply_damage(10.0, Hitbox.BodyPart.BODY, null)
	_check(
		"P2 unbuffered bypasses independent boon shield",
		is_equal_approx(player.health.health, hp_pre_unbuf - 10.0) and is_equal_approx(player.boons.shield_amount, sh_pre_unbuf),
		"hp=%.1f boon_shield=%.1f" % [player.health.health, player.boons.shield_amount]
	)
	player.health.unbuffered = false
	player.boons.shield_amount = 0.0
	player.boons.shield_peak = 0.0
	player.health.health = player.health.max_health

	# ------------------------------------------------------------------
	# PILLAR 3: Base crit (5%, 1.35x), per-weapon weakpoint multipliers,
	#           Boss weakpoint resistance, additive-within-stat vs multiplicative vectors
	# ------------------------------------------------------------------
	_check(
		"P3 Base crit stats are 5% chance and 1.35x multiplier",
		is_equal_approx(player.stats.get_value(Stats.CRIT_CHANCE), 0.05)
		and is_equal_approx(player.stats.get_value(Stats.CRIT_MULTIPLIER), 1.35)
	)

	# Additive within same stat vs multiplicative across orthogonal vectors
	player.stats.set_modifier(&"bench_dmg_a", {Stats.DAMAGE: {"mul": 1.50}})
	player.stats.set_modifier(&"bench_dmg_b", {Stats.DAMAGE: {"mul": 1.50}})
	player.stats.set_modifier(&"bench_prim", {Stats.PRIMARY_DAMAGE: {"mul": 1.25}})
	player.stats.set_modifier(&"bench_red_a", {Stats.DAMAGE_TAKEN: {"mul": 0.80}})
	player.stats.set_modifier(&"bench_red_b", {Stats.DAMAGE_TAKEN: {"mul": 0.75}})
	var same_stat_val := player.stats.get_value(Stats.DAMAGE)
	var prim_val := player.stats.get_value(Stats.PRIMARY_DAMAGE)
	var red_val := player.stats.get_value(Stats.DAMAGE_TAKEN)
	var combined := Stats.combine_damage_vectors(40.0, same_stat_val * prim_val, 1.60, 1.35, 1.15)
	_check(
		"P3 Additive-within-stat (+50% + +50% = 2.0x) and multiplicative reductions (0.8 * 0.75 = 0.6)",
		is_equal_approx(same_stat_val, 2.0) and is_equal_approx(red_val, 0.60)
		and is_equal_approx(combined, 40.0 * 2.0 * 1.25 * 1.60 * 1.35 * 1.15),
		"dmg=%.2f red=%.2f combined=%.2f" % [same_stat_val, red_val, combined]
	)
	player.stats.remove_modifier(&"bench_dmg_a")
	player.stats.remove_modifier(&"bench_dmg_b")
	player.stats.remove_modifier(&"bench_prim")
	player.stats.remove_modifier(&"bench_red_a")
	player.stats.remove_modifier(&"bench_red_b")

	# Statistical crit test over 400 seeded shots (standalone Weapon fallback RNG) + deterministic guaranteed crit
	var crit_dummy := _build_dummy(Vector3(0, 1.5, -5.0), 100000.0, Health.DEFAULT_HEADSHOT_MULTIPLIER, Hitbox.BodyPart.BODY)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var saved_boon_hook := player.weapon.boon_hook
	player.weapon.boon_hook = Callable()
	player.equip_weapon("obsidian_pistol", 1)
	player.weapon._crit_rng.seed = 20261209
	var crits := 0
	var crit_ratio_ok := true
	for i in 400:
		player.weapon.ammo = player.weapon.magazine_capacity()
		player.weapon._cooldown = 0.0
		var b_hp: float = crit_dummy.health.health
		player.weapon.try_fire()
		var d: float = b_hp - crit_dummy.health.health
		if is_equal_approx(d, 40.0 * 1.35):
			crits += 1
		elif not is_equal_approx(d, 40.0):
			crit_ratio_ok = false
	_check(
		"P3 Base 5% crit (1.35x) verified statistically over 400 seeded shots",
		crit_ratio_ok and crits >= 10 and crits <= 35,
		"crits=%d/400 (%.2f%%)" % [crits, float(crits) * 0.25]
	)
	player.stats.set_modifier(&"bench_force_crit", {Stats.CRIT_CHANCE: {"add": 1.0}})
	player.weapon.ammo = player.weapon.magazine_capacity()
	player.weapon._cooldown = 0.0
	var pre_guar: float = crit_dummy.health.health
	player.weapon.try_fire()
	var guar_dealt: float = pre_guar - crit_dummy.health.health
	_check(
		"P3 Guaranteed crit deals exact 1.35x damage",
		is_equal_approx(guar_dealt, 54.0),
		"dealt=%.2f" % guar_dealt
	)
	player.stats.remove_modifier(&"bench_force_crit")
	player.weapon.boon_hook = saved_boon_hook
	crit_dummy.root.queue_free()
	await get_tree().physics_frame

	# Differentiated per-weapon weakpoint multipliers + Boss weakpoint resistance (1.25/1.5)
	var expected_wp := {
		"obsidian_pistol": 1.60,
		"rifle": 1.50,
		"laser": 1.40,
		"shotgun": 1.30,
		"gatling": 1.25,
	}
	var wp_all_ok := true
	var wp_details: Array[String] = []
	player.stats.set_modifier(&"bench_no_crit", {Stats.CRIT_CHANCE: {"add": -1.0}})
	var std_head := _build_dummy(Vector3(0, 1.5, -5.0), 10000.0, Health.DEFAULT_HEADSHOT_MULTIPLIER, Hitbox.BodyPart.HEAD)
	await get_tree().physics_frame
	await get_tree().physics_frame
	for id in WEAPON_IDS:
		var wdata := _load_weapon(id)
		var exp_m: float = expected_wp[id]
		if not is_equal_approx(wdata.weakpoint_multiplier, exp_m):
			wp_all_ok = false
		player.equip_weapon(id, 1)
		player.weapon.ammo = player.weapon.magazine_capacity()
		player.weapon._cooldown = 0.0
		if wdata.spin_up_time > 0.0:
			player.weapon.spin_progress = 1.0
		var b_hp: float = std_head.health.health
		if wdata.is_beam:
			player.weapon._step_beam(0.1)
			var dealt_b: float = b_hp - std_head.health.health
			var expect_b := wdata.beam_dps * 0.1 * lerpf(1.0, wdata.beam_max_damage_scale, 0.5 * wdata.beam_heat_rate * 0.1) * exp_m
			if absf(dealt_b - expect_b) > 0.2:
				wp_all_ok = false
			wp_details.append("%s=%.2fx(%.1f)" % [id, wdata.weakpoint_multiplier, dealt_b])
		else:
			player.weapon.try_fire()
			var dealt_s: float = b_hp - std_head.health.health
			var expect_s := wdata.damage * float(wdata.pellets) * exp_m
			if id == "shotgun":
				# Shotgun has hip_spread = 5.4 deg, so isolate exact single-pellet weakpoint ratio via Health directly.
				var direct_d: float = (std_head.health as Health).apply_damage(wdata.damage, Hitbox.BodyPart.HEAD, player, {"weakpoint_multiplier": wdata.weakpoint_multiplier})
				if not is_equal_approx(direct_d, wdata.damage * exp_m):
					wp_all_ok = false
				wp_details.append("%s=%.2fx(%.1f)" % [id, wdata.weakpoint_multiplier, direct_d])
			else:
				if not is_equal_approx(dealt_s, expect_s):
					wp_all_ok = false
				wp_details.append("%s=%.2fx(%.1f)" % [id, wdata.weakpoint_multiplier, dealt_s])
	_check("P3 Per-weapon weakpoint multipliers (1.60/1.50/1.40/1.30/1.25) live", wp_all_ok, ", ".join(wp_details))
	std_head.root.queue_free()

	# Boss weakpoint resistance (1.25 / 1.5 scale)
	var boss_head := _build_dummy(Vector3(0, 1.5, -5.0), 10000.0, 1.25, Hitbox.BodyPart.HEAD)
	await get_tree().physics_frame
	await get_tree().physics_frame
	player.equip_weapon("obsidian_pistol", 1)
	player.weapon.ammo = player.weapon.magazine_capacity()
	player.weapon._cooldown = 0.0
	var b_boss_hp: float = boss_head.health.health
	player.weapon.try_fire()
	var boss_wp_dealt: float = b_boss_hp - boss_head.health.health
	var expected_boss_wp := 40.0 * (1.60 * (1.25 / 1.5))
	_check(
		"P3 Boss weakpoint resistance scales weapon weakpoint by 1.25/1.5",
		is_equal_approx(boss_wp_dealt, expected_boss_wp) and boss_wp_dealt < 64.0,
		"boss_dealt=%.2f expected=%.2f" % [boss_wp_dealt, expected_boss_wp]
	)
	boss_head.root.queue_free()
	player.stats.remove_modifier(&"bench_no_crit")

	# Regression P1-1: pistol_duelist guaranteed crit + 100% base crit must not double-crit
	var duelist_target := _build_dummy(Vector3(0, 1.5, -5.0), 10000.0, Health.DEFAULT_HEADSHOT_MULTIPLIER, Hitbox.BodyPart.BODY)
	await get_tree().physics_frame
	await get_tree().physics_frame
	player.equip_weapon("obsidian_pistol", 1, "pistol_duelist", 1)
	player.weapon.ammo = player.weapon.magazine_capacity()
	player.weapon._cooldown = 0.0
	player.weapon._aspect(&"reload_finished", {"weapon": player.weapon})
	player.stats.set_modifier(&"bench_force_crit", {Stats.CRIT_CHANCE: {"add": 1.0}})
	var d_before: float = duelist_target.health.health
	player.weapon.try_fire()
	var d_dealt: float = d_before - duelist_target.health.health
	_check(
		"P3 Regression: pistol_duelist + 100% base crit upgrades idempotently without double-crit",
		is_equal_approx(d_dealt, 40.0 * 1.4),
		"dealt=%.2f expected=%.2f" % [d_dealt, 40.0 * 1.4]
	)
	player.stats.remove_modifier(&"bench_force_crit")
	duelist_target.root.queue_free()

	# Regression P1-2: EnergyHammerBehaviors._make_hit_ctx carries weapon weakpoint_multiplier
	player.equip_weapon("gatling", 1)
	player.weapon.set_active_hammers(["gatling_twin_ap"])
	var ehb := player.weapon.get_energy_hammers()
	var gat_head := _build_dummy(Vector3(0, 1.5, -5.0), 10000.0, Health.DEFAULT_HEADSHOT_MULTIPLIER, Hitbox.BodyPart.HEAD)
	await get_tree().physics_frame
	var h_ctx: Dictionary = ehb._make_hit_ctx(gat_head.hitbox, Vector3.ZERO, Vector3.FORWARD, 22.0, &"gatling_twin_ap", 0, false)
	_check(
		"P3 Regression: EnergyHammer _make_hit_ctx preserves weapon weakpoint_multiplier (1.25)",
		is_equal_approx(float(h_ctx.get("weakpoint_multiplier", 0.0)), 1.25),
		"wp=%.2f" % float(h_ctx.get("weakpoint_multiplier", 0.0))
	)
	player.weapon.clear_hammers()
	gat_head.root.queue_free()
	await get_tree().physics_frame

	# ------------------------------------------------------------------
	# PILLAR 4: Boon rarity scaling (1.00 / 1.25 / 1.55 / 1.90, Pride exempt)
	#           + Weapon Lv1->5 (1.70x dmg) vs Depth 0->3 (1.00 -> 2.15x HP) TTK bounds
	# ------------------------------------------------------------------
	var probe := BoonData.new()
	probe.id = "bench_probe"
	probe.sin = BoonData.Sin.WRATH
	probe.rarity = BoonData.Rarity.COMMON
	probe.stat_modifiers = {Stats.DAMAGE: {"mul": 1.20}}
	probe.parameters = {"damage": 100.0}

	var r_common := BoonOffers.with_rarity(probe, BoonData.Rarity.COMMON)
	var r_rare := BoonOffers.with_rarity(probe, BoonData.Rarity.RARE)
	var r_epic := BoonOffers.with_rarity(probe, BoonData.Rarity.EPIC)
	var r_leg := BoonOffers.with_rarity(probe, BoonData.Rarity.LEGENDARY)

	var m_c := float(player.boons.scaled_stat_modifiers(r_common, 1)[Stats.DAMAGE]["mul"])
	var m_r := float(player.boons.scaled_stat_modifiers(r_rare, 1)[Stats.DAMAGE]["mul"])
	var m_e := float(player.boons.scaled_stat_modifiers(r_epic, 1)[Stats.DAMAGE]["mul"])
	var m_l := float(player.boons.scaled_stat_modifiers(r_leg, 1)[Stats.DAMAGE]["mul"])

	var p_c := player.boons._scale_param_value(r_common, "damage", 100.0, 1)
	var p_r := player.boons._scale_param_value(r_rare, "damage", 100.0, 1)
	var p_e := player.boons._scale_param_value(r_epic, "damage", 100.0, 1)
	var p_l := player.boons._scale_param_value(r_leg, "damage", 100.0, 1)

	_check(
		"P4 Boon rarity tier scaling (COMMON 1.00 < RARE 1.25 < EPIC 1.55 < LEGENDARY 1.90)",
		is_equal_approx(m_c, 1.20) and is_equal_approx(m_r, 1.25)
		and is_equal_approx(m_e, 1.31) and is_equal_approx(m_l, 1.38)
		and is_equal_approx(p_c, 100.0) and is_equal_approx(p_r, 125.0)
		and is_equal_approx(p_e, 155.0) and is_equal_approx(p_l, 190.0),
		"stat_mul=[%.2f, %.2f, %.2f, %.2f] param=[%.0f, %.0f, %.0f, %.0f]" % [m_c, m_r, m_e, m_l, p_c, p_r, p_e, p_l]
	)

	var pride_probe := BoonData.new()
	pride_probe.id = "bench_pride"
	pride_probe.sin = BoonData.Sin.PRIDE
	pride_probe.rarity = BoonData.Rarity.EPIC
	pride_probe.stat_modifiers = {Stats.DAMAGE: {"mul": 1.20}}
	_check(
		"P4 Pride boons exempt from rarity double-dip",
		is_equal_approx(player.boons.rarity_multiplier(pride_probe), 1.0)
		and is_equal_approx(float(player.boons.scaled_stat_modifiers(pride_probe, 1)[Stats.DAMAGE]["mul"]), 1.20)
	)

	# Depth 0..3 HP/DMG/TEMPO curves & Weapon Lv1->5 scaling (2A)
	var hp_scales := [RunDirector.hp_scale(0), RunDirector.hp_scale(1), RunDirector.hp_scale(2), RunDirector.hp_scale(3)]
	var dmg_scales := [RunDirector.damage_scale(0), RunDirector.damage_scale(1), RunDirector.damage_scale(2), RunDirector.damage_scale(3)]
	var tempo_scales := [RunDirector.tempo_scale(0, []), RunDirector.tempo_scale(1, []), RunDirector.tempo_scale(2, []), RunDirector.tempo_scale(3, [])]
	var lv5_pistol := WeaponCatalog.level_spec("obsidian_pistol", 5)
	_check(
		"P4 Depth 0->3 2A scales HP[1.20..2.05] DMG[1.25..2.05] TEMPO[1.12..1.52] & Weapon Lv5 = 1.70",
		is_equal_approx(hp_scales[0], 1.20) and is_equal_approx(hp_scales[1], 1.48)
		and is_equal_approx(hp_scales[2], 1.78) and is_equal_approx(hp_scales[3], 2.05)
		and is_equal_approx(dmg_scales[0], 1.25) and is_equal_approx(dmg_scales[3], 2.05)
		and is_equal_approx(tempo_scales[0], 1.12) and is_equal_approx(tempo_scales[3], 1.52)
		and is_equal_approx(lv5_pistol.damage_mul, 1.70),
		"hp=%s dmg=%s tempo=%s" % [str(hp_scales), str(dmg_scales), str(tempo_scales)]
	)

	# Late-game TTK bounds: Depth-3 trash (215 HP) with Lv5 0-boon weapon must not be a bullet sponge (< 1.2s)
	var d3_trash_hp := BASE_TRASH_HP * RunDirector.hp_scale(3)
	var d3_pistol_ttk: float = d3_trash_hp / float(dps_lv5["obsidian_pistol"])
	# Synergy build vs Depth-3 Boss (4730 HP): +100% DAMAGE, +35% PRIMARY_DAMAGE, +30% CRIT_CHANCE, +0.40 CRIT_MUL -> no 1-shot!
	player.stats.set_modifier(&"bench_syn_1", {Stats.DAMAGE: {"mul": 1.50}})
	player.stats.set_modifier(&"bench_syn_2", {Stats.DAMAGE: {"mul": 1.50}})
	player.stats.set_modifier(&"bench_syn_3", {Stats.PRIMARY_DAMAGE: {"mul": 1.35}, Stats.CRIT_CHANCE: {"add": 0.30}, Stats.CRIT_MULTIPLIER: {"add": 0.40}})
	var syn_rifle_dps := _calc_sustained_dps("rifle", 5, player.stats)
	var d3_boss_hp := BASE_BOSS_HP * RunDirector.hp_scale(3)
	var syn_boss_ttk := d3_boss_hp / syn_rifle_dps
	var shotgun_data := _load_weapon("shotgun")
	var max_single_shot := shotgun_data.damage * float(shotgun_data.pellets) * 1.70 * player.stats.get_value(Stats.DAMAGE) * player.stats.get_value(Stats.PRIMARY_DAMAGE) * (1.30 * 1.25 / 1.5) * player.stats.get_value(Stats.CRIT_MULTIPLIER)
	_check(
		"P4 Depth-3 TTK bounds: Lv5 0-boon trash TTK <= 1.2s, synergy Boss TTK >= 2.0s & no 1-shot",
		d3_pistol_ttk <= 1.20 and syn_boss_ttk >= 2.0 and max_single_shot < d3_boss_hp * 0.5,
		"d3_pistol_trash_ttk=%.2fs syn_rifle_boss_ttk=%.2fs max_shot=%.0f/%.0f" % [
			d3_pistol_ttk, syn_boss_ttk, max_single_shot, d3_boss_hp
		]
	)
	player.stats.remove_modifier(&"bench_syn_1")
	player.stats.remove_modifier(&"bench_syn_2")
	player.stats.remove_modifier(&"bench_syn_3")

	# ------------------------------------------------------------------
	# STRUCTURED COMPARISON TABLE (Before Baseline vs Live Measured After)
	# ------------------------------------------------------------------
	print("")
	print("=== COMBAT BALANCE BENCHMARK: BEFORE vs AFTER (5 WEAPONS x DEPTH 0..3) ===")
	print("Weapon            | Lv1 DPS (Bef->Aft) | Lv5 DPS (Bef->Aft) | WP Mult | D0 Trash(120) | D1 Trash(148) | D2 Trash(178) | D3 Trash(205) | D3 Boss(4510, Lv5)")
	print("------------------+--------------------+--------------------+---------+---------------+---------------+---------------+---------------+-------------------")
	for id in WEAPON_IDS:
		var wdata := _load_weapon(id)
		var bef: Dictionary = BEFORE_BASELINE[id]
		var l1: float = dps_lv1[id]
		var l5: float = dps_lv5[id]
		var ttk_d0 := (BASE_TRASH_HP * RunDirector.hp_scale(0)) / l1
		var ttk_d1 := (BASE_TRASH_HP * RunDirector.hp_scale(1)) / _calc_sustained_dps(id, 2, player.stats)
		var ttk_d2 := (BASE_TRASH_HP * RunDirector.hp_scale(2)) / _calc_sustained_dps(id, 3, player.stats)
		var ttk_d3 := (BASE_TRASH_HP * RunDirector.hp_scale(3)) / l5
		var ttk_boss_d3 := (BASE_BOSS_HP * RunDirector.hp_scale(3)) / l5
		print("%-17s | %6.1f -> %6.1f   | %6.1f -> %6.1f   |  x%.2f  |     %5.2fs    |     %5.2fs    |     %5.2fs    |     %5.2fs    |      %6.2fs" % [
			id, float(bef["sust_lv1"]), l1, float(bef["sust_lv5"]), l5,
			wdata.weakpoint_multiplier, ttk_d0, ttk_d1, ttk_d2, ttk_d3, ttk_boss_d3
		])
	print("%-17s |    N/A -> %6.1f   |    N/A -> %6.1f   |  x1.60  |     %5.2fs    |     %5.2fs    |     %5.2fs    |     %5.2fs    |      %6.2fs" % [
		"pistol_fan_mode", fan_lv1, fan_lv5,
		(BASE_TRASH_HP * RunDirector.hp_scale(0)) / fan_lv1,
		(BASE_TRASH_HP * RunDirector.hp_scale(1)) / _calc_sustained_dps("obsidian_pistol", 2, player.stats, true),
		(BASE_TRASH_HP * RunDirector.hp_scale(2)) / _calc_sustained_dps("obsidian_pistol", 3, player.stats, true),
		(BASE_TRASH_HP * RunDirector.hp_scale(3)) / fan_lv5,
		(BASE_BOSS_HP * RunDirector.hp_scale(3)) / fan_lv5
	])
	print("")
	print("=== PLAYER DEFENSIVE EHP (HP=100, No 50 Base Shield, Optional +35 Boon Shield, Armor DR) ===")
	print("Armor | DR    | Bare EHP (HP=100) | With +35 Boon Shield EHP")
	print("------+-------+-------------------+-------------------------")
	for a in [0.0, 1.0, 2.0, 4.0, 8.0, 12.0]:
		var dr := Stats.armor_damage_reduction(a)
		var ehp_bare := Stats.effective_health(100.0, 0.0, a)
		var ehp_sh := Stats.effective_health(100.0, 35.0, a)
		print(" %4.1f | %4.1f%% |       %6.1f      |         %6.1f" % [a, dr * 100.0, ehp_bare, ehp_sh])
	print("==========================================================================")
	print("")
