class_name BallisticHammerBehaviors
extends Node
## Runtime state machine & strategy behaviors for M3-2: the 18 Cognitive Reforge Hammers
## across the 3 ballistic weapons (obsidian_pistol, rifle, shotgun).
## Kept isolated from Weapon's Gatling/Laser branches to avoid conflicts with M3-3.

const VFX := preload("res://weapons/hammers/ballistic_hammer_vfx.gd")

const PISTOL_FINALE_SIX := "pistol_finale_six"
const PISTOL_WILD_FAN := "pistol_wild_fan"
const PISTOL_RAIL_HAMMER := "pistol_rail_hammer"
const PISTOL_DEFLECT_RELOAD := "pistol_deflect_reload"
const PISTOL_RICOCHET_TRICK := "pistol_ricochet_trick"
const PISTOL_EXEC_REFUND := "pistol_exec_refund"

const RIFLE_RESONANT_BURST := "rifle_resonant_burst"
const RIFLE_SNIPER_CORE := "rifle_sniper_core"
const RIFLE_ZERO_SUPPRESSION := "rifle_zero_suppression"
const RIFLE_DASH_RECHARGE := "rifle_dash_recharge"
const RIFLE_CRYSTAL_GRENADE := "rifle_crystal_grenade"
const RIFLE_SHATTER_OVERPEN := "rifle_shatter_overpen"

const SHOTGUN_RAIL_SLUG := "shotgun_rail_slug"
const SHOTGUN_WIDE_FAN := "shotgun_wide_fan"
const SHOTGUN_DOUBLE_BARREL := "shotgun_double_barrel"
const SHOTGUN_RECOIL_LEAP := "shotgun_recoil_leap"
const SHOTGUN_BLADE_SYNERGY := "shotgun_blade_synergy"
const SHOTGUN_DELAYED_DETONATE := "shotgun_delayed_detonate"

const RAIL_CHARGE_TIME := 0.65
const RAIL_AMMO_COST := 3
const RAIL_DAMAGE_MUL := 3.4

const DEFLECT_RELOAD_WINDOW := 0.35
const DEFLECT_EMPOWER_MUL := 1.8

const RICOCHET_RANGE := 12.0
const RICOCHET_DAMAGE_MUL := 0.85
const WRATH_RICOCHET_MUL := 1.6

const FINALE_ECHO_ANGLES_DEG := [-12.0, 0.0, 12.0]
const FINALE_ECHO_DAMAGE_MUL := 0.55

const BURST_INTERVAL := 0.09
const BURST_RECOVERY := 0.24
const BURST_FINISHER_CRIT_MUL := 2.4

const SNIPER_ADS_INTERVAL := 0.28
const SNIPER_ADS_AMMO_COST := 2
const SNIPER_ADS_DAMAGE_MUL := 2.8

const SUPPRESSION_THRESHOLD := 5
const SUPPRESSION_MAX_RATE_MUL := 1.45

const DASH_RIFLE_REFILL := 0.4
const DASH_RIFLE_DURATION := 1.2
const DASH_RIFLE_SHOTS := 6
const DASH_RIFLE_HOMING_DEG := 6.5

const GRENADE_EVERY_N_SHOTS := 8
const GRENADE_BLAST_RADIUS := 3.5
const GRENADE_DAMAGE_MUL := 2.5

const OVERPEN_SHRAPNEL_ANGLES_DEG := [-14.0, 0.0, 14.0]
const OVERPEN_SHRAPNEL_DAMAGE_MUL := 0.45
const OVERPEN_SHRAPNEL_RANGE := 24.0

const SLUG_TOTAL_DAMAGE_MUL := 1.35
const SLUG_RANGE_MUL := 2.0
const SLUG_PIERCE_COUNT := 2

const WIDE_FAN_PELLETS := 14
const WIDE_FAN_YAW_DEG := 16.0
const WIDE_FAN_PITCH_DEG := 2.0

const RECOIL_LEAP_DASH_WINDOW := 1.0
const RECOIL_LEAP_DAMAGE_MUL := 1.35

const BLADE_SYNERGY_RELOAD_SHELLS := 3
const BLADE_SYNERGY_SHIELD_MUL := 2.0

const DELAYED_FUSE_TIME := 0.6
const DELAYED_PELLET_DAMAGE_MUL := 0.35
const DELAYED_HEAVY_PELLETS := 6
const DELAYED_RADIUS_NORMAL := 2.6
const DELAYED_RADIUS_HEAVY := 4.2

var weapon: Weapon

# --- Pistol H3: Rail Hammer charge state ---
var _rail_charging := false
var _rail_charge_time := 0.0
var _pending_rail_shot := false
var _rail_charge_vfx: Node3D

# --- Pistol H4: Deflect Reload state ---
var _deflect_window_left := 0.0
var _deflect_empowered_shots := 0
var _deflect_area: _DeflectParryArea

# --- Rifle H1: Resonant 3-round Burst state ---
var _burst_remaining := 0
var _burst_timer := 0.0
var _burst_shot_index := 0
var _firing_burst_followup := false

# --- Rifle H3: Zero Suppression state ---
var _suppression_target_id := 0
var _suppression_streak := 0
var _shot_hit_any_enemy := false
var _shot_spent_ammo := 1

# --- Rifle H4: Dash Recharge state ---
var _dash_rifle_timer := 0.0
var _dash_rifle_shots_left := 0

# --- Rifle H5: Crystal Grenade counter ---
var _rifle_shot_counter := 0

# --- Shotgun H3: Double Barrel state ---
var _pending_double_barrel := false

# --- Shotgun H4: Recoil Leap dash timer ---
var _dash_shotgun_timer := 0.0

# --- Shotgun H5: Blade Synergy next-shot shield buff ---
var _blade_synergy_shield_buff := false

# --- Shotgun H6: Delayed Detonation embedded clusters ---
var _embedded_clusters: Dictionary = {}

# --- Diagnostic counters for deterministic tests ---
var telemetry: Dictionary = {
	"finale_six_triggers": 0,
	"finale_echo_bolts": 0,
	"rail_shots_fired": 0,
	"rail_shields_shattered": 0,
	"deflect_parries": 0,
	"ricochet_hits": 0,
	"exec_refunds": 0,
	"burst_finishers": 0,
	"sniper_shots": 0,
	"suppression_free_shots": 0,
	"dash_recharges": 0,
	"grenades_launched": 0,
	"grenade_detonations": 0,
	"overpen_shrapnel_bolts": 0,
	"slug_shots": 0,
	"wide_fan_pellets_last": 0,
	"double_barrel_shots": 0,
	"recoil_leaps": 0,
	"blade_synergy_reloads": 0,
	"delayed_detonations": 0,
	"delayed_heavy_detonations": 0,
}


func bind(owner_weapon: Weapon) -> void:
	weapon = owner_weapon
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_ensure_deflect_area()


func _exit_tree() -> void:
	_clear_embedded_clusters()
	_clear_rail_charge_vfx()


func reset_state() -> void:
	_rail_charging = false
	_rail_charge_time = 0.0
	_pending_rail_shot = false
	_clear_rail_charge_vfx()
	_deflect_window_left = 0.0
	_deflect_empowered_shots = 0
	_set_deflect_area_active(false)
	_burst_remaining = 0
	_burst_timer = 0.0
	_burst_shot_index = 0
	_firing_burst_followup = false
	_suppression_target_id = 0
	_suppression_streak = 0
	_shot_hit_any_enemy = false
	_dash_rifle_timer = 0.0
	_dash_rifle_shots_left = 0
	_rifle_shot_counter = 0
	_pending_double_barrel = false
	_dash_shotgun_timer = 0.0
	_blade_synergy_shield_buff = false
	_clear_embedded_clusters()


func has(id: String) -> bool:
	return is_instance_valid(weapon) and weapon.has_hammer(id)


func blocks_ads() -> bool:
	return has(SHOTGUN_DOUBLE_BARREL)


func blocks_fan_hammer() -> bool:
	return has(PISTOL_RAIL_HAMMER)


func is_rail_charging() -> bool:
	return _rail_charging


func get_rail_charge_progress() -> float:
	return clampf(_rail_charge_time / RAIL_CHARGE_TIME, 0.0, 1.0)


func is_in_suppression_flow() -> bool:
	return has(RIFLE_ZERO_SUPPRESSION) and _suppression_streak >= SUPPRESSION_THRESHOLD


func get_suppression_streak() -> int:
	return _suppression_streak


func get_suppression_rate_multiplier() -> float:
	if not is_in_suppression_flow():
		return 1.0
	var flow_stacks := maxi(_suppression_streak - SUPPRESSION_THRESHOLD, 0)
	return minf(1.0 + 0.09 * float(flow_stacks), SUPPRESSION_MAX_RATE_MUL)


func get_dash_rifle_shots_left() -> int:
	return _dash_rifle_shots_left if _dash_rifle_timer > 0.0 else 0


func has_blade_synergy_buff() -> bool:
	return _blade_synergy_shield_buff


func has_deflect_empower_buff() -> bool:
	return _deflect_empowered_shots > 0


func get_pending_delayed_count() -> int:
	return _embedded_clusters.size()


## External player event hooks (wired by Player or tests).
func on_dash_started() -> void:
	if not is_instance_valid(weapon) or weapon.data == null:
		return
	if has(RIFLE_DASH_RECHARGE):
		var added := weapon.refill_magazine_fraction(DASH_RIFLE_REFILL)
		_dash_rifle_timer = DASH_RIFLE_DURATION
		_dash_rifle_shots_left = DASH_RIFLE_SHOTS
		telemetry["dash_recharges"] = int(telemetry["dash_recharges"]) + 1
		if added > 0:
			_spawn_muzzle_glint(VFX.RAIL_CYAN)
	if has(SHOTGUN_RECOIL_LEAP):
		_dash_shotgun_timer = RECOIL_LEAP_DASH_WINDOW


func on_blade_hit() -> void:
	_trigger_blade_synergy()


func on_blade_parry() -> void:
	_trigger_blade_synergy()


func _trigger_blade_synergy() -> void:
	if not has(SHOTGUN_BLADE_SYNERGY) or not is_instance_valid(weapon) or weapon.data == null:
		return
	if weapon.is_reloading():
		weapon._reload_left = 0.0
		weapon._state = Weapon.ActionState.IDLE
		weapon._update_reassembly(1.0)
	var cap := weapon.magazine_capacity()
	var room := maxi(cap - weapon.ammo, 0)
	var add := mini(BLADE_SYNERGY_RELOAD_SHELLS, room)
	if weapon.reserve >= 0:
		add = mini(add, weapon.reserve)
		weapon.reserve -= add
	weapon.ammo += add
	weapon.ammo_changed.emit(weapon.ammo, weapon.reserve)
	_blade_synergy_shield_buff = true
	telemetry["blade_synergy_reloads"] = int(telemetry["blade_synergy_reloads"]) + 1
	_spawn_muzzle_glint(VFX.GOLD_AMBER)


## Programmatic API for Pistol H3 Rail Hammer (also driven by RMB in secondary_input).
func begin_rail_charge() -> bool:
	if not has(PISTOL_RAIL_HAMMER) or not is_instance_valid(weapon) or weapon.data == null:
		return false
	if weapon.is_reloading() or weapon.is_overheated() or not weapon.trigger_enabled:
		return false
	if weapon.ammo < RAIL_AMMO_COST:
		if weapon.reserve != 0:
			weapon.try_reload()
		return false
	_rail_charging = true
	_rail_charge_time = 0.0
	return true


func cancel_rail_charge() -> void:
	_rail_charging = false
	_rail_charge_time = 0.0
	_clear_rail_charge_vfx()


func step_rail_charge(delta: float) -> bool:
	if not _rail_charging:
		return false
	if not has(PISTOL_RAIL_HAMMER) or not is_instance_valid(weapon) \
			or weapon.is_reloading() or not weapon.trigger_enabled or weapon.ammo < RAIL_AMMO_COST:
		cancel_rail_charge()
		return false
	_rail_charge_time += maxf(delta, 0.0)
	_update_rail_charge_vfx()
	if _rail_charge_time >= RAIL_CHARGE_TIME - 0.0001:
		return _fire_charged_rail_shot()
	return false


func _fire_charged_rail_shot() -> bool:
	cancel_rail_charge()
	if not is_instance_valid(weapon) or weapon.ammo < RAIL_AMMO_COST:
		return false
	weapon._cooldown = 0.0
	_pending_rail_shot = true
	var fired_ok := weapon.try_fire()
	_pending_rail_shot = false
	return fired_ok


## Programmatic API for Shotgun H3 Double Barrel (also driven by RMB in secondary_input).
func try_double_barrel() -> bool:
	if not has(SHOTGUN_DOUBLE_BARREL) or not is_instance_valid(weapon) or weapon.data == null:
		return false
	if weapon.is_reloading() or weapon.is_overheated() or not weapon.trigger_enabled:
		return false
	if weapon._cooldown > Weapon.COOLDOWN_EPSILON:
		return false
	if weapon.ammo <= 0:
		if weapon.reserve != 0:
			weapon.try_reload()
		return false
	_pending_double_barrel = true
	var fired_ok := weapon.try_fire()
	_pending_double_barrel = false
	return fired_ok


## Central strategy dispatcher called by Weapon._hammer().
func on_event(event: StringName, ctx: Dictionary) -> void:
	if not is_instance_valid(weapon) or weapon.data == null:
		return
	match event:
		&"process":
			_on_process(float(ctx.get("delta", 0.0)))
		&"secondary_input":
			_on_secondary_input(ctx)
		&"query_spread":
			_on_query_spread(ctx)
		&"fire_before":
			_on_fire_before(ctx)
		&"fire_after":
			_on_fire_after(ctx)
		&"fan_shot_before":
			_on_fan_shot_before(ctx)
		&"fan_shot_after":
			_on_fan_shot_after(ctx)
		&"reload_started":
			_on_reload_started(ctx)
		&"reload_finished":
			_on_reload_finished(ctx)
		&"hit_before":
			_on_hit_before(ctx)
		&"hit_after":
			_on_hit_after(ctx)
		&"world_hit":
			_on_world_hit(ctx)
		&"spawn_tracer":
			_on_spawn_tracer(ctx)
		&"deactivate":
			reset_state()


func _on_process(delta: float) -> void:
	if delta <= 0.0:
		return
	if _dash_rifle_timer > 0.0:
		_dash_rifle_timer = maxf(_dash_rifle_timer - delta, 0.0)
		if _dash_rifle_timer <= 0.0:
			_dash_rifle_shots_left = 0
	if _dash_shotgun_timer > 0.0:
		_dash_shotgun_timer = maxf(_dash_shotgun_timer - delta, 0.0)

	# Pistol H4 deflect window countdown.
	if _deflect_window_left > 0.0:
		_deflect_window_left = maxf(_deflect_window_left - delta, 0.0)
		_sync_deflect_area_transform()
		if _deflect_window_left <= 0.0 or not weapon.is_reloading():
			_deflect_window_left = 0.0
			_set_deflect_area_active(false)

	# Rifle H1 3-round burst cadence stepper.
	if _burst_remaining > 0:
		if not has(RIFLE_RESONANT_BURST) or weapon.is_reloading() or not weapon.trigger_enabled or weapon.ammo <= 0:
			_burst_remaining = 0
			_burst_shot_index = 0
		else:
			_burst_timer -= delta
			while _burst_remaining > 0 and _burst_timer <= Weapon.COOLDOWN_EPSILON and weapon.ammo > 0:
				_burst_remaining -= 1
				_burst_shot_index += 1
				weapon._cooldown = 0.0
				_firing_burst_followup = true
				var ok := weapon.try_fire()
				_firing_burst_followup = false
				if not ok:
					_burst_remaining = 0
					break
				if _burst_remaining > 0:
					_burst_timer += BURST_INTERVAL
				else:
					_burst_shot_index = 0

	# Shotgun H6 embedded shrapnel delayed detonations.
	_tick_embedded_clusters(delta)


func _on_secondary_input(ctx: Dictionary) -> void:
	var delta := float(ctx.get("delta", 0.0))
	var captured := bool(ctx.get("captured", false))
	var aim_pressed := bool(ctx.get("aim_pressed", false))
	var aim_just_pressed := bool(ctx.get("aim_just_pressed", false))

	if has(PISTOL_RAIL_HAMMER):
		ctx["handled"] = true
		if _rail_charging:
			if not captured or not aim_pressed:
				cancel_rail_charge()
			else:
				step_rail_charge(delta)
		elif captured and aim_just_pressed:
			begin_rail_charge()
		return

	if has(SHOTGUN_DOUBLE_BARREL):
		ctx["handled"] = true
		if captured and aim_just_pressed:
			try_double_barrel()


func _on_query_spread(ctx: Dictionary) -> void:
	if _pending_rail_shot and has(PISTOL_RAIL_HAMMER):
		ctx["spread"] = 0.0
		return
	if has(RIFLE_DASH_RECHARGE) and _dash_rifle_timer > 0.0 and _dash_rifle_shots_left > 0:
		ctx["spread"] = 0.0
		return
	if has(RIFLE_RESONANT_BURST):
		ctx["spread"] = minf(float(ctx.get("spread", 0.0)), 0.12)
		return
	if has(SHOTGUN_RAIL_SLUG):
		ctx["spread"] = 0.0


func _on_fire_before(ctx: Dictionary) -> void:
	_shot_hit_any_enemy = false
	ctx["was_ads"] = weapon.aiming and weapon.can_ads()

	# --- Pistol H4 next-shot +80% empower ---
	if _deflect_empowered_shots > 0 and has(PISTOL_DEFLECT_RELOAD):
		_deflect_empowered_shots -= 1
		ctx["damage_multiplier"] = float(ctx.get("damage_multiplier", 1.0)) * DEFLECT_EMPOWER_MUL
		ctx["deflect_empowered"] = true
		if StringName(ctx.get("tracer_style", &"")) == &"":
			ctx["tracer_style"] = &"deflect_empowered"

	# --- Pistol H3 Rail Hammer ---
	if _pending_rail_shot and has(PISTOL_RAIL_HAMMER):
		ctx["rail_hammer"] = true
		ctx["ammo_cost"] = RAIL_AMMO_COST
		ctx["damage_multiplier"] = float(ctx.get("damage_multiplier", 1.0)) * RAIL_DAMAGE_MUL
		ctx["pierce_count"] = -1
		ctx["spread_override"] = 0.0
		ctx["tracer_style"] = &"rail_spike"
		telemetry["rail_shots_fired"] = int(telemetry["rail_shots_fired"]) + 1

	# --- Pistol H1 Finale Six (last round / mag-emptying shot) ---
	var planned_cost := maxi(int(ctx.get("ammo_cost", 1)), 0)
	if has(PISTOL_FINALE_SIX) and planned_cost > 0 and weapon.ammo <= planned_cost:
		_mark_finale_six(ctx)

	# --- Rifle H1 Resonant 3-Round Burst ---
	if has(RIFLE_RESONANT_BURST):
		if _firing_burst_followup:
			ctx["burst_followup"] = true
		else:
			_burst_shot_index = 1
			_burst_remaining = mini(2, maxi(weapon.ammo - 1, 0))
			_burst_timer = BURST_INTERVAL
		ctx["recoil_scale"] = 0.0
		ctx["spread_add_scale"] = 0.0
		if _burst_shot_index >= 3:
			ctx["resonant_third"] = true
			ctx["pierce_count"] = maxi(int(ctx.get("pierce_count", 0)), 2)
			ctx["cooldown_override"] = maxf(BURST_RECOVERY / weapon._effective_fire_rate(), 0.05)
			ctx["tracer_style"] = &"resonant_finisher"
			telemetry["burst_finishers"] = int(telemetry["burst_finishers"]) + 1
		else:
			ctx["cooldown_override"] = BURST_INTERVAL if _burst_remaining > 0 else maxf(BURST_RECOVERY / weapon._effective_fire_rate(), 0.05)

	# --- Rifle H2 Sniper Core (ADS only) ---
	if has(RIFLE_SNIPER_CORE) and weapon.aiming and weapon.can_ads():
		ctx["sniper_core"] = true
		ctx["ammo_cost"] = mini(SNIPER_ADS_AMMO_COST, weapon.ammo)
		ctx["cooldown_override"] = maxf(SNIPER_ADS_INTERVAL / weapon._effective_fire_rate(), 0.05)
		ctx["damage_multiplier"] = float(ctx.get("damage_multiplier", 1.0)) * SNIPER_ADS_DAMAGE_MUL
		ctx["pierce_count"] = -1
		ctx["tracer_style"] = &"sniper_core"
		telemetry["sniper_shots"] = int(telemetry["sniper_shots"]) + 1

	# --- Rifle H4 Dash Recharge zero-spread + light homing ---
	if has(RIFLE_DASH_RECHARGE) and _dash_rifle_timer > 0.0 and _dash_rifle_shots_left > 0:
		_dash_rifle_shots_left -= 1
		ctx["spread_override"] = 0.0
		ctx["spread_add_scale"] = 0.0
		ctx["dash_homing"] = true
		var steered := _apply_light_homing(ctx.origin as Vector3, ctx.direction as Vector3)
		ctx["direction"] = steered

	# --- Shotgun H3 Double Barrel ---
	var is_double := _pending_double_barrel and has(SHOTGUN_DOUBLE_BARREL)
	if is_double:
		var use_two := weapon.ammo >= 2
		ctx["double_barrel"] = true
		ctx["double_barrel_full"] = use_two
		ctx["ammo_cost"] = 2 if weapon.ammo >= 2 else 1
		ctx["double_barrel_shield_mul"] = 2.0
		telemetry["double_barrel_shots"] = int(telemetry["double_barrel_shots"]) + 1

	# --- Shotgun H1 Rail Slug (1 slug, or 2 slugs with H3) ---
	if has(SHOTGUN_RAIL_SLUG):
		var base_pellets := float(maxi(weapon.data.pellets, 1))
		ctx["is_rail_slug"] = true
		ctx["damage_multiplier"] = float(ctx.get("damage_multiplier", 1.0)) * base_pellets * SLUG_TOTAL_DAMAGE_MUL
		ctx["range_multiplier"] = SLUG_RANGE_MUL
		ctx["pierce_count"] = SLUG_PIERCE_COUNT
		ctx["spread_override"] = 0.0
		ctx["tracer_style"] = &"rail_slug"
		if is_double and bool(ctx.get("double_barrel_full", false)):
			var slug_dirs := _build_twin_slug_directions(ctx.direction as Vector3)
			ctx["pellets_override"] = 2
			ctx["pellet_directions"] = slug_dirs
			ctx["tracers_override"] = 2
		else:
			ctx["pellets_override"] = 1
			ctx["tracers_override"] = 1
		telemetry["slug_shots"] = int(telemetry["slug_shots"]) + 1
	# --- Shotgun H2 Wide Fan (14 horizontal curtain, or 28 with H3) ---
	elif has(SHOTGUN_WIDE_FAN):
		var fan_count := WIDE_FAN_PELLETS * (2 if (is_double and bool(ctx.get("double_barrel_full", false))) else 1)
		ctx["pellets_override"] = fan_count
		ctx["pellet_directions"] = _build_wide_fan_directions(ctx.direction as Vector3, fan_count)
		ctx["tracers_override"] = fan_count
		ctx["tracer_style"] = &"wide_fan"
		telemetry["wide_fan_pellets_last"] = fan_count
	# --- Shotgun H3 Double Barrel stock pellets (16) ---
	elif is_double and bool(ctx.get("double_barrel_full", false)):
		var count := maxi(weapon.data.pellets, 1) * 2
		ctx["pellets_override"] = count
		ctx["tracers_override"] = mini(count, 12)

	# --- Shotgun H4 Recoil Leap (airborne or within 1s after dash -> +35% dmg) ---
	if has(SHOTGUN_RECOIL_LEAP):
		var boosted := weapon.airborne or _dash_shotgun_timer > 0.0
		if boosted:
			ctx["damage_multiplier"] = float(ctx.get("damage_multiplier", 1.0)) * RECOIL_LEAP_DAMAGE_MUL
			ctx["recoil_leap_boosted"] = true

	# --- Shotgun H5 Blade Synergy next-shot +100% shield break ---
	if has(SHOTGUN_BLADE_SYNERGY) and _blade_synergy_shield_buff:
		_blade_synergy_shield_buff = false
		ctx["blade_synergy_shield"] = true

	_shot_spent_ammo = maxi(int(ctx.get("ammo_cost", 1)), 0)


func _on_fan_shot_before(ctx: Dictionary) -> void:
	_shot_hit_any_enemy = false
	# Pistol H4 next-shot +80% empower applies to fan shots too.
	if _deflect_empowered_shots > 0 and has(PISTOL_DEFLECT_RELOAD):
		_deflect_empowered_shots -= 1
		ctx["damage_multiplier"] = float(ctx.get("damage_multiplier", 1.0)) * DEFLECT_EMPOWER_MUL
		ctx["deflect_empowered"] = true
	# Pistol H2 Wild Fan: 0.03s rapid dump and remove 0.85x fan damage penalty.
	if has(PISTOL_WILD_FAN):
		var scale_penalty := maxf(weapon.data.fan_damage_scale, 0.001)
		ctx["damage_multiplier"] = float(ctx.get("damage_multiplier", 1.0)) / scale_penalty
		ctx["cooldown_override"] = maxf(0.03 / weapon._effective_fire_rate(), 0.01)
		ctx["tracer_style"] = &"wild_fan"
	# Pistol H1 Finale Six triggers on fan-hammer emptying too.
	if has(PISTOL_FINALE_SIX) and weapon.ammo == 1:
		_mark_finale_six(ctx)
	_shot_spent_ammo = maxi(int(ctx.get("ammo_cost", 1)), 0)


func _mark_finale_six(ctx: Dictionary) -> void:
	ctx["finale_six"] = true
	var cur_pierce := int(ctx.get("pierce_count", 0))
	if cur_pierce >= 0:
		ctx["pierce_count"] = maxi(cur_pierce, 2)
	ctx["tracer_style"] = &"finale_six"
	telemetry["finale_six_triggers"] = int(telemetry["finale_six_triggers"]) + 1


func _on_fire_after(ctx: Dictionary) -> void:
	# Pistol H1 Finale Six: fire 3 fanned crystal echo rounds.
	if bool(ctx.get("finale_six", false)):
		_fire_finale_echo_salvo(ctx)

	# Rifle H3 Zero Suppression: a synchronous hitscan miss resets resonance streak.
	# Async projectile replacements (e.g. Wrath) settle on impact instead of fire_after.
	if has(RIFLE_ZERO_SUPPRESSION) and not bool(ctx.get("cancel_primary", false)) and not _shot_hit_any_enemy:
		_suppression_streak = 0
		_suppression_target_id = 0

	# Rifle H5 Crystal Grenade: every 8th shot launches a micro crystal cluster grenade.
	if has(RIFLE_CRYSTAL_GRENADE):
		_rifle_shot_counter += 1
		if _rifle_shot_counter % GRENADE_EVERY_N_SHOTS == 0:
			_launch_crystal_grenade(ctx)

	# Shotgun H4 airborne recoil leap impulse (takes priority over H3 ground slide when airborne).
	if has(SHOTGUN_RECOIL_LEAP) and weapon.airborne:
		_apply_recoil_leap(ctx.direction as Vector3)
	elif bool(ctx.get("double_barrel", false)):
		_apply_double_barrel_slide(ctx.direction as Vector3)


func _on_fan_shot_after(ctx: Dictionary) -> void:
	if bool(ctx.get("finale_six", false)):
		_fire_finale_echo_salvo(ctx)


func _on_reload_started(_ctx: Dictionary) -> void:
	cancel_rail_charge()
	_burst_remaining = 0
	_burst_shot_index = 0
	_suppression_streak = 0
	_suppression_target_id = 0
	if has(PISTOL_DEFLECT_RELOAD):
		_deflect_window_left = DEFLECT_RELOAD_WINDOW
		_ensure_deflect_area()
		_sync_deflect_area_transform()
		_set_deflect_area_active(true)
		var origin := weapon.camera.global_position if is_instance_valid(weapon.camera) else weapon.global_position
		var forward := -weapon.camera.global_basis.z if is_instance_valid(weapon.camera) else -weapon.global_basis.z
		VFX.spawn_deflect_arc(weapon._effects_parent(), origin, forward, DEFLECT_RELOAD_WINDOW, false)


func _on_reload_finished(_ctx: Dictionary) -> void:
	_deflect_window_left = 0.0
	_set_deflect_area_active(false)


func _on_hit_before(ctx: Dictionary) -> void:
	if int(ctx.get("proc_depth", 0)) != 0:
		return
	var shot: Dictionary = ctx.get("shot_flags", weapon._shot_context)

	# Pistol H1 Finale Six: guaranteed crit on final round.
	if bool(shot.get("finale_six", false)):
		_apply_guaranteed_crit(ctx, maxf(weapon._stat(Stats.CRIT_MULTIPLIER), 2.0))

	# Pistol H3 Rail Hammer: directly shatter elite crystal shields before damage applies.
	if bool(shot.get("rail_hammer", false)):
		var raw_health: Variant = ctx.get("health")
		if is_instance_valid(raw_health) and raw_health is Health:
			var health := raw_health as Health
			if health.shield_points > 0.0:
				health.break_shield()
				ctx["shield_broken"] = true
				telemetry["rail_shields_shattered"] = int(telemetry["rail_shields_shattered"]) + 1
				VFX.spawn_crystal_detonation(weapon._effects_parent(), ctx.get("position", Vector3.ZERO), 1.9, VFX.RAIL_CYAN, false)

	# Rifle H1 3rd resonant burst shot: guaranteed high-multiplier weakpoint pierce.
	if bool(shot.get("resonant_third", false)):
		_apply_guaranteed_crit(ctx, maxf(weapon._stat(Stats.CRIT_MULTIPLIER), BURST_FINISHER_CRIT_MUL))

	# Shotgun H5 Blade Synergy (+100% shield damage) & H3 close-range shield bonus.
	var shield_mul := maxf(float(ctx.get("shield_multiplier", 1.0)), 1.0)
	if bool(shot.get("blade_synergy_shield", false)):
		shield_mul *= BLADE_SYNERGY_SHIELD_MUL
	if bool(shot.get("double_barrel", false)):
		shield_mul *= float(shot.get("double_barrel_shield_mul", 1.0))
	if shield_mul > 1.0:
		ctx["shield_multiplier"] = shield_mul


func _on_hit_after(ctx: Dictionary) -> void:
	var proc_depth := int(ctx.get("proc_depth", 0))
	var shot: Dictionary = ctx.get("shot_flags", weapon._shot_context)

	# Pistol H6 Exec Refund: weakpoint or critical kill immediately refunds 2 rounds & resets cooldown.
	if has(PISTOL_EXEC_REFUND) and bool(ctx.get("killed", false)):
		var is_weakpoint := int(ctx.get("body_part", Hitbox.BodyPart.BODY)) == Hitbox.BodyPart.HEAD
		var is_crit := bool(ctx.get("critical", false))
		if is_weakpoint or is_crit:
			var cap := weapon.magazine_capacity()
			weapon.ammo = mini(weapon.ammo + 2, cap)
			weapon._cooldown = 0.0
			weapon.ammo_changed.emit(weapon.ammo, weapon.reserve)
			telemetry["exec_refunds"] = int(telemetry["exec_refunds"]) + 1
			_spawn_muzzle_glint(VFX.GOLD_AMBER)

	if proc_depth != 0:
		return

	var raw_target: Variant = ctx.get("target")
	if is_instance_valid(raw_target) and raw_target is Node:
		var target := raw_target as Node
		# Pistol H5 Ricochet Trick: bounce from hit enemy to another enemy within 12m.
		if has(PISTOL_RICOCHET_TRICK):
			_trigger_pistol_ricochet(
				ctx.get("position", Vector3.ZERO),
				float(ctx.get("base_damage", ctx.get("damage", weapon.data.damage))),
				target,
				bool(ctx.get("wrath_ricochet_applied", false))
			)

		# Rifle H3 Zero Suppression: 5 consecutive hits on same target -> free ammo + up to 1.45x fire rate.
		var is_async_proj := bool(shot.get("async_projectile", false))
		var already_counted := bool(shot.get("_suppression_counted", false)) if is_async_proj else _shot_hit_any_enemy
		if has(RIFLE_ZERO_SUPPRESSION) and not already_counted:
			if is_async_proj:
				shot["_suppression_counted"] = true
			else:
				_shot_hit_any_enemy = true
			var tid := target.get_instance_id()
			if tid == _suppression_target_id:
				_suppression_streak += 1
			else:
				_suppression_target_id = tid
				_suppression_streak = 1
			if _suppression_streak > SUPPRESSION_THRESHOLD:
				var spent_ammo := maxi(int(shot.get("ammo_cost", _shot_spent_ammo)), 0)
				if spent_ammo > 0:
					weapon.ammo = mini(weapon.ammo + spent_ammo, weapon.magazine_capacity())
					weapon.ammo_changed.emit(weapon.ammo, weapon.reserve)
					telemetry["suppression_free_shots"] = int(telemetry["suppression_free_shots"]) + 1
				var flow_stacks := _suppression_streak - SUPPRESSION_THRESHOLD
				var rate_mul := minf(1.0 + 0.09 * float(flow_stacks), SUPPRESSION_MAX_RATE_MUL)
				weapon._cooldown = weapon._cooldown / rate_mul

		# Rifle H6 Shatter Overpen: ADS hit erupts 3 x 45% shrapnel behind the 1st target.
		var shot_was_ads := bool(shot.get("was_ads", weapon.aiming and weapon.can_ads()))
		if has(RIFLE_SHATTER_OVERPEN) and shot_was_ads \
				and not bool(shot.get("_overpen_spawned", false)):
			shot["_overpen_spawned"] = true
			_fire_overpen_shrapnel(ctx, target)

		# Shotgun H1 Rail Slug: strong knockback on hit enemies.
		if has(SHOTGUN_RAIL_SLUG) and bool(shot.get("is_rail_slug", false)):
			if target.has_method("apply_impact"):
				var dir: Vector3 = ctx.get("direction", Vector3.FORWARD)
				var flat := Vector3(dir.x, 0.0, dir.z)
				if flat.length_squared() < 0.0001:
					flat = Vector3.FORWARD
				target.apply_impact(flat.normalized(), 14.0, 0.35)

		# Shotgun H6 Delayed Detonate: embed pellet/slug charge for 0.6s secondary blast.
		if has(SHOTGUN_DELAYED_DETONATE):
			_embed_delayed_charge(ctx, target, bool(shot.get("is_rail_slug", false)))


func _on_world_hit(ctx: Dictionary) -> void:
	if has(PISTOL_RICOCHET_TRICK):
		var base_dmg := weapon.data.damage * weapon._level_damage_mul() * weapon._stat(Stats.DAMAGE) \
			* weapon._stat(Stats.PRIMARY_DAMAGE) * float(weapon._shot_context.get("damage_multiplier", 1.0))
		var hit_pos: Vector3 = ctx.get("position", Vector3.ZERO)
		var normal: Vector3 = ctx.get("normal", Vector3.UP)
		var bounce_origin := hit_pos + (normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP) * 0.12
		_trigger_pistol_ricochet(bounce_origin, base_dmg, null, false)


func _on_spawn_tracer(ctx: Dictionary) -> void:
	var style := StringName(ctx.get("style", &""))
	if style == &"":
		return
	var parent := weapon._effects_parent()
	var from_pos: Vector3 = ctx.get("from", Vector3.ZERO)
	var to_pos: Vector3 = ctx.get("to", Vector3.ZERO)
	match style:
		&"rail_spike":
			VFX.spawn_rail_spike(parent, from_pos, to_pos, VFX.RAIL_CYAN, 0.11, 0.44)
			ctx["handled"] = true
		&"rail_slug":
			VFX.spawn_rail_spike(parent, from_pos, to_pos, VFX.CRIMSON_SLUG, 0.095, 0.36)
			ctx["handled"] = true
		&"sniper_core":
			VFX.spawn_rail_spike(parent, from_pos, to_pos, VFX.GOLD_AMBER, 0.075, 0.34)
			ctx["handled"] = true
		&"finale_six":
			VFX.spawn_crystal_bolt(parent, from_pos, to_pos, VFX.GOLD_AMBER, 0.07, 0.30)
			ctx["handled"] = true
		&"resonant_finisher":
			VFX.spawn_crystal_bolt(parent, from_pos, to_pos, VFX.RAIL_CYAN, 0.062, 0.26)
			ctx["handled"] = true
		&"wide_fan":
			# A point-blank hit can be behind the view model's muzzle.
			# Consume the effect even then so the fallback cannot draw backwards.
			if not is_instance_valid(weapon.camera) or (to_pos - from_pos).dot(-weapon.camera.global_basis.z) > 0.0:
				VFX.spawn_fan_tracer(parent, from_pos, to_pos)
			ctx["handled"] = true
		&"wild_fan", &"deflect_empowered":
			VFX.spawn_crystal_bolt(parent, from_pos, to_pos, VFX.GOLD_AMBER, 0.052, 0.22)
			ctx["handled"] = true


func _apply_guaranteed_crit(ctx: Dictionary, target_multiplier: float) -> void:
	var cur_mul := maxf(float(ctx.get("critical_multiplier", 1.0)), 1.0)
	if not bool(ctx.get("critical", false)):
		ctx["critical"] = true
		ctx["critical_multiplier"] = target_multiplier
		ctx["damage"] = float(ctx.get("damage", 0.0)) * target_multiplier
	elif target_multiplier > cur_mul:
		ctx["damage"] = float(ctx.get("damage", 0.0)) / cur_mul * target_multiplier
		ctx["critical_multiplier"] = target_multiplier


## Pistol H1: 3 fanned crystal echo rounds at -12°, 0°, +12°.
func _fire_finale_echo_salvo(shot: Dictionary) -> void:
	var origin: Vector3 = shot.get("origin", weapon.global_position)
	var base_dir: Vector3 = (shot.get("direction", Vector3.FORWARD) as Vector3).normalized()
	var up := weapon.camera.global_basis.y if is_instance_valid(weapon.camera) else Vector3.UP
	var muzzle := weapon._muzzle_position(origin)
	var base_dmg := weapon.data.damage * weapon._level_damage_mul() * weapon._stat(Stats.DAMAGE) \
		* weapon._stat(Stats.PRIMARY_DAMAGE) * float(shot.get("damage_multiplier", 1.0)) * FINALE_ECHO_DAMAGE_MUL
	var crit_mul := maxf(weapon._stat(Stats.CRIT_MULTIPLIER), 2.0)
	var space := weapon.get_world_3d().direct_space_state
	var effects_parent := weapon._effects_parent()

	for deg in FINALE_ECHO_ANGLES_DEG:
		var dir := base_dir.rotated(up, deg_to_rad(float(deg))).normalized()
		var end_pos := origin + dir * minf(weapon.data.max_range, 90.0)
		var query := PhysicsRayQueryParameters3D.create(origin, end_pos, Weapon.SHOOT_MASK)
		if weapon.shooter != null:
			query.exclude = [weapon.shooter.get_rid()]
		var hit := space.intersect_ray(query)
		var visual_end := end_pos
		if not hit.is_empty():
			visual_end = hit.position
			if hit.collider is Hitbox:
				var hb := hit.collider as Hitbox
				var dist := origin.distance_to(hit.position)
				var dmg := base_dmg * weapon._falloff(dist) * crit_mul
				var ectx := {
					"kind": &"gun",
					"tag": &"hammer_echo",
					"proc_depth": 1,
					"source": weapon.shooter,
					"target": hb.health.get_parent(),
					"health": hb.health,
					"hitbox": hb,
					"position": hit.position,
					"direction": dir,
					"damage": dmg,
					"base_damage": base_dmg * weapon._falloff(dist),
					"body_part": hb.body_part,
					"critical": true,
					"critical_multiplier": crit_mul,
					"cancelled": false,
					"damage_scaled": true,
				}
				weapon._boon(&"hit_before", ectx)
				var hp_before := hb.health.health
				var dealt := 0.0 if ectx.cancelled else hb.apply_hit_at(maxf(ectx.damage, 0.0), weapon.shooter, hit.position, dir, true, ectx)
				ectx.dealt = minf(dealt, hp_before)
				ectx.killed = hb.health.is_dead()
				weapon._boon(&"hit_after", ectx)
				weapon._hammer(&"hit_after", ectx)
				if not ectx.cancelled:
					Weapon.CRYSTAL_IMPACT.spawn(effects_parent, hit.position, hit.normal, true)
		VFX.spawn_crystal_bolt(effects_parent, muzzle, visual_end, VFX.GOLD_AMBER, 0.044, 0.28)
		telemetry["finale_echo_bolts"] = int(telemetry["finale_echo_bolts"]) + 1


## Pistol H5: Auto-ricochet to nearest other living enemy within 12m (85% dmg, stacks multiplicatively with Wrath).
func _trigger_pistol_ricochet(from_pos: Vector3, base_damage: float, exclude_target: Node, wrath_already_applied: bool) -> void:
	var candidate := _find_ricochet_target(from_pos, RICOCHET_RANGE, exclude_target)
	if candidate == null:
		return
	var hb := _find_body_hitbox(candidate)
	var health := _health_of(candidate)
	if health == null or health.is_dead():
		return
	var target_pos := hb.global_position if hb != null else candidate.global_position + Vector3.UP
	var dir := (target_pos - from_pos).normalized()
	var dmg := base_damage * RICOCHET_DAMAGE_MUL
	var has_wrath_gun := is_instance_valid(weapon.boons) and weapon.boons.has("wrath_gun_cannon")
	if has_wrath_gun and not wrath_already_applied:
		dmg *= WRATH_RICOCHET_MUL
	var wrath_stacked := has_wrath_gun or wrath_already_applied
	var rctx := {
		"kind": &"gun",
		"tag": &"ricochet",
		"ricochet": true,
		"proc_depth": 1,
		"source": weapon.shooter,
		"target": candidate,
		"health": health,
		"hitbox": hb,
		"position": target_pos,
		"direction": dir,
		"damage": dmg,
		"base_damage": dmg,
		"body_part": hb.body_part if hb != null else Hitbox.BodyPart.BODY,
		"critical": false,
		"critical_multiplier": 1.0,
		"cancelled": false,
		"damage_scaled": true,
		"wrath_ricochet_stacked": wrath_stacked,
	}
	weapon._boon(&"hit_before", rctx)
	var hp_before := health.health
	var dealt := 0.0
	if not rctx.cancelled:
		if hb != null:
			dealt = hb.apply_hit_at(maxf(rctx.damage, 0.0), weapon.shooter, target_pos, dir, false, rctx)
		else:
			dealt = health.apply_damage(maxf(rctx.damage, 0.0), rctx.body_part, weapon.shooter, rctx)
	rctx.dealt = minf(dealt, hp_before)
	rctx.killed = health.is_dead()
	weapon._boon(&"hit_after", rctx)
	weapon._hammer(&"hit_after", rctx)
	var parent := weapon._effects_parent()
	VFX.spawn_crystal_bolt(parent, from_pos, target_pos, VFX.CRIMSON_SLUG if wrath_stacked else VFX.GOLD_AMBER, 0.05, 0.25)
	Weapon.CRYSTAL_IMPACT.spawn(parent, target_pos, -dir, false)
	telemetry["ricochet_hits"] = int(telemetry["ricochet_hits"]) + 1


## Rifle H4: Deterministic slight aim-assist homing within 6.5° cone (no global RNG).
func _apply_light_homing(origin: Vector3, direction: Vector3) -> Vector3:
	var forward := direction.normalized()
	var max_angle := deg_to_rad(DASH_RIFLE_HOMING_DEG)
	var best_dir := forward
	var best_angle := max_angle
	var enemies := _collect_enemies_in_radius(origin, 60.0)
	for enemy in enemies:
		var hb := _find_body_hitbox(enemy)
		var point := hb.global_position if hb != null else enemy.global_position + Vector3.UP
		var to := point - origin
		var dist := to.length()
		if dist < 0.5 or dist > 60.0:
			continue
		var dir := to / dist
		var ang := forward.angle_to(dir)
		if ang < best_angle and _line_clear(origin, point):
			best_angle = ang
			best_dir = dir
	return best_dir


## Rifle H5: Micro crystal cluster grenade every 8th shot.
func _launch_crystal_grenade(shot: Dictionary) -> void:
	var origin: Vector3 = shot.get("origin", weapon.global_position)
	var dir: Vector3 = (shot.get("direction", Vector3.FORWARD) as Vector3).normalized()
	var muzzle := weapon._muzzle_position(origin)
	var parent := weapon._effects_parent()
	var dmg := weapon.data.damage * weapon._level_damage_mul() * weapon._stat(Stats.DAMAGE) \
		* weapon._stat(Stats.PRIMARY_DAMAGE) * GRENADE_DAMAGE_MUL
	var grenade := _CrystalClusterGrenade.new()
	grenade.behaviors = self
	grenade.weapon = weapon
	grenade.source = weapon.shooter
	grenade.blast_damage = dmg
	grenade.blast_radius = GRENADE_BLAST_RADIUS
	grenade.velocity = dir * 46.0 + Vector3.UP * 2.2
	parent.add_child(grenade)
	grenade.global_position = muzzle
	telemetry["grenades_launched"] = int(telemetry["grenades_launched"]) + 1


## Rifle H6: 3 x 45% fanned shrapnel rays behind first ADS-struck target.
func _fire_overpen_shrapnel(ctx: Dictionary, first_target: Node) -> void:
	var hit_pos: Vector3 = ctx.get("position", Vector3.ZERO)
	var base_dir: Vector3 = (ctx.get("direction", Vector3.FORWARD) as Vector3).normalized()
	var base_dmg := float(ctx.get("base_damage", ctx.get("damage", weapon.data.damage))) * OVERPEN_SHRAPNEL_DAMAGE_MUL
	var up := Vector3.UP if absf(base_dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var start_pos := hit_pos + base_dir * 0.16
	var exclude: Array[RID] = _collect_body_rids(first_target)
	if weapon.shooter != null:
		exclude.append(weapon.shooter.get_rid())
	var space := weapon.get_world_3d().direct_space_state
	var parent := weapon._effects_parent()

	for deg in OVERPEN_SHRAPNEL_ANGLES_DEG:
		var dir := base_dir.rotated(up, deg_to_rad(float(deg))).normalized()
		var end_pos := start_pos + dir * OVERPEN_SHRAPNEL_RANGE
		var query := PhysicsRayQueryParameters3D.create(start_pos, end_pos, Weapon.SHOOT_MASK, exclude)
		var hit := space.intersect_ray(query)
		var visual_end := end_pos
		if not hit.is_empty():
			visual_end = hit.position
			if hit.collider is Hitbox:
				var hb := hit.collider as Hitbox
				var sctx := {
					"kind": &"gun",
					"tag": &"hammer_shrapnel",
					"proc_depth": 1,
					"source": weapon.shooter,
					"target": hb.health.get_parent(),
					"health": hb.health,
					"hitbox": hb,
					"position": hit.position,
					"direction": dir,
					"damage": base_dmg,
					"base_damage": base_dmg,
					"body_part": hb.body_part,
					"critical": false,
					"critical_multiplier": 1.0,
					"cancelled": false,
					"damage_scaled": true,
				}
				weapon._boon(&"hit_before", sctx)
				var hp_before := hb.health.health
				var dealt := 0.0 if sctx.cancelled else hb.apply_hit_at(maxf(sctx.damage, 0.0), weapon.shooter, hit.position, dir, false, sctx)
				sctx.dealt = minf(dealt, hp_before)
				sctx.killed = hb.health.is_dead()
				weapon._boon(&"hit_after", sctx)
				if not sctx.cancelled:
					Weapon.CRYSTAL_IMPACT.spawn(parent, hit.position, hit.normal, false)
		VFX.spawn_crystal_bolt(parent, start_pos, visual_end, VFX.RAIL_CYAN, 0.042, 0.25)
		telemetry["overpen_shrapnel_bolts"] = int(telemetry["overpen_shrapnel_bolts"]) + 1


## Shotgun H1 + H3 twin slug spread (±0.45° horizontal).
func _build_twin_slug_directions(direction: Vector3) -> Array[Vector3]:
	var up := weapon.camera.global_basis.y if is_instance_valid(weapon.camera) else Vector3.UP
	var base := direction.normalized()
	return [
		base.rotated(up, deg_to_rad(-0.45)).normalized(),
		base.rotated(up, deg_to_rad(0.45)).normalized(),
	]


## Shotgun H2 horizontal 16° x vertical 2° wide fan curtain.
func _build_wide_fan_directions(direction: Vector3, count: int) -> Array[Vector3]:
	var dirs: Array[Vector3] = []
	var basis := weapon.camera.global_basis if is_instance_valid(weapon.camera) else Basis.looking_at(direction.normalized(), Vector3.UP)
	var base := direction.normalized()
	var half_yaw := deg_to_rad(WIDE_FAN_YAW_DEG * 0.5)
	var half_pitch := deg_to_rad(WIDE_FAN_PITCH_DEG * 0.5)
	for i in count:
		var frac := (float(i) / float(maxi(count - 1, 1))) * 2.0 - 1.0
		var yaw := frac * half_yaw
		var pitch := randf_range(-half_pitch, half_pitch)
		dirs.append(base.rotated(basis.y, yaw).rotated(basis.x, pitch).normalized())
	return dirs


## Shotgun H3 subtle backward recoil slide on double-barrel fire.
func _apply_double_barrel_slide(shot_dir: Vector3) -> void:
	if not is_instance_valid(weapon.shooter):
		return
	var back := Vector3(-shot_dir.x, 0.0, -shot_dir.z)
	if back.length_squared() > 0.0001 and weapon.shooter.has_method("apply_external_impulse"):
		weapon.shooter.apply_external_impulse(back.normalized(), 7.5, 0.14)
	VFX.spawn_recoil_shockwave(weapon._effects_parent(), weapon._muzzle_position(weapon.global_position), -shot_dir, VFX.GOLD_AMBER)


## Shotgun H4 airborne recoil leap impulse (mid-air hover / back-jump).
func _apply_recoil_leap(shot_dir: Vector3) -> void:
	if not is_instance_valid(weapon.shooter):
		return
	var leap := (-shot_dir).normalized()
	leap.y = clampf(maxf(leap.y + 0.45, 0.38), 0.38, 0.92)
	leap = leap.normalized()
	if weapon.shooter.has_method("apply_external_impulse"):
		weapon.shooter.apply_external_impulse(leap, 12.5, 0.22)
	if weapon.shooter is CharacterBody3D:
		var body := weapon.shooter as CharacterBody3D
		body.velocity.y = maxf(body.velocity.y, 7.2)
	VFX.spawn_recoil_shockwave(weapon._effects_parent(), weapon._muzzle_position(weapon.global_position), -shot_dir, VFX.RAIL_CYAN)
	telemetry["recoil_leaps"] = int(telemetry["recoil_leaps"]) + 1


## Shotgun H6 Delayed Detonate: embed pellet / slug charge on hit target.
func _embed_delayed_charge(ctx: Dictionary, target: Node, is_slug: bool) -> void:
	var tid := target.get_instance_id()
	var dmg_add := float(ctx.get("base_damage", ctx.get("damage", weapon.data.damage))) * DELAYED_PELLET_DAMAGE_MUL
	var hit_pos: Vector3 = ctx.get("position", target.global_position + Vector3.UP if target is Node3D else Vector3.ZERO)
	var dir: Vector3 = ctx.get("direction", Vector3.FORWARD)
	var entry: Dictionary
	if _embedded_clusters.has(tid):
		entry = _embedded_clusters[tid]
		entry["pellets"] = int(entry["pellets"]) + 1
		entry["is_slug"] = bool(entry["is_slug"]) or is_slug
		entry["damage_pool"] = float(entry["damage_pool"]) + dmg_add
		entry["last_pos"] = hit_pos
	else:
		entry = {
			"target": target,
			"last_pos": hit_pos,
			"timer": DELAYED_FUSE_TIME,
			"pellets": 1,
			"is_slug": is_slug,
			"damage_pool": dmg_add,
			"shards": [],
		}
		_embedded_clusters[tid] = entry
	var shards: Array = entry["shards"]
	if target is Node3D and shards.size() < 6:
		var shard := VFX.spawn_embedded_shard(target as Node3D, hit_pos, dir, is_slug)
		if shard != null:
			shards.append(shard)


func _tick_embedded_clusters(delta: float) -> void:
	if _embedded_clusters.is_empty():
		return
	var ready_ids: Array = []
	for tid in _embedded_clusters.keys():
		var entry: Dictionary = _embedded_clusters[tid]
		var raw_target: Variant = entry.get("target")
		if is_instance_valid(raw_target) and raw_target is Node3D:
			entry["last_pos"] = (raw_target as Node3D).global_position + Vector3.UP
		elif raw_target != null:
			entry["target"] = null
		entry["timer"] = float(entry["timer"]) - delta
		if float(entry["timer"]) <= 0.0:
			ready_ids.append(tid)
	for tid in ready_ids:
		if not _embedded_clusters.has(tid):
			continue
		var entry: Dictionary = _embedded_clusters[tid]
		_embedded_clusters.erase(tid)
		_detonate_embedded_cluster(entry)


func _detonate_embedded_cluster(entry: Dictionary) -> void:
	for shard in entry["shards"]:
		if is_instance_valid(shard):
			shard.queue_free()
	var center: Vector3 = entry["last_pos"]
	var heavy := int(entry["pellets"]) >= DELAYED_HEAVY_PELLETS or bool(entry["is_slug"])
	var radius := DELAYED_RADIUS_HEAVY if heavy else DELAYED_RADIUS_NORMAL
	var blast_dmg := float(entry["damage_pool"])
	_apply_aoe_crystal_blast(
		center,
		radius,
		blast_dmg,
		&"hammer_delayed_detonate",
		12.0 if heavy else 0.0,
		0.65 if heavy else 0.0,
		VFX.CRIMSON_SLUG if heavy else VFX.VIOLET_SHARD,
		heavy
	)
	telemetry["delayed_detonations"] = int(telemetry["delayed_detonations"]) + 1
	if heavy:
		telemetry["delayed_heavy_detonations"] = int(telemetry["delayed_heavy_detonations"]) + 1


func _clear_embedded_clusters() -> void:
	for tid in _embedded_clusters.keys():
		var entry: Dictionary = _embedded_clusters[tid]
		for shard in entry["shards"]:
			if is_instance_valid(shard):
				shard.queue_free()
	_embedded_clusters.clear()


## Shared AoE crystal detonation solver (used by Rifle H5 Grenade and Shotgun H6 Delayed Detonate).
func _apply_aoe_crystal_blast(
	center: Vector3,
	radius: float,
	amount: float,
	tag: StringName,
	impact_force: float,
	impact_stagger: float,
	vfx_color: Color,
	heavy: bool
) -> int:
	if not is_instance_valid(weapon):
		return 0
	var parent := weapon._effects_parent()
	VFX.spawn_crystal_detonation(parent, center, radius, vfx_color, heavy)
	var hit_count := 0
	var seen_healths: Dictionary = {}
	for enemy in _collect_enemies_in_radius(center, radius + 1.5):
		if not is_instance_valid(enemy):
			continue
		var health := _health_of(enemy)
		if health == null or health.is_dead() or seen_healths.has(health.get_instance_id()):
			continue
		var hb := _find_body_hitbox(enemy)
		var pt := hb.global_position if hb != null else enemy.global_position + Vector3.UP
		if pt.distance_to(center) > radius:
			continue
		seen_healths[health.get_instance_id()] = true
		var push := pt - center
		push.y = 0.0
		push = push.normalized() if push.length_squared() > 0.0001 else Vector3.FORWARD
		var bctx := {
			"kind": &"proc",
			"tag": tag,
			"splash": true,
			"proc_depth": 1,
			"source": weapon.shooter,
			"target": enemy,
			"health": health,
			"hitbox": hb,
			"position": pt,
			"direction": push,
			"damage": amount,
			"base_damage": amount,
			"body_part": hb.body_part if hb != null else Hitbox.BodyPart.BODY,
			"critical": false,
			"critical_multiplier": 1.0,
			"cancelled": false,
			"damage_scaled": true,
		}
		weapon._boon(&"hit_before", bctx)
		var hp_before := health.health
		var dealt := 0.0
		if not bctx.cancelled:
			if hb != null:
				dealt = hb.apply_hit_at(maxf(bctx.damage, 0.0), weapon.shooter, pt, push, false, bctx)
			else:
				dealt = health.apply_damage(maxf(bctx.damage, 0.0), bctx.body_part, weapon.shooter, bctx)
		bctx.dealt = minf(dealt, hp_before)
		bctx.killed = not is_instance_valid(health) or health.is_dead()
		weapon._boon(&"hit_after", bctx)
		if impact_stagger > 0.0 and is_instance_valid(enemy) and is_instance_valid(health) \
				and enemy.has_method("apply_impact") and not health.is_dead():
			enemy.apply_impact(push, impact_force, impact_stagger)
		hit_count += 1
	return hit_count


# --- Pistol H4 Deflect Parry Area ---
func _ensure_deflect_area() -> void:
	if is_instance_valid(_deflect_area):
		return
	_deflect_area = _DeflectParryArea.new()
	_deflect_area.behaviors = self
	add_child(_deflect_area)
	_set_deflect_area_active(false)


func _set_deflect_area_active(active: bool) -> void:
	if not is_instance_valid(_deflect_area):
		return
	_deflect_area.collision_layer = CollisionLayers.PARRY if active else 0
	_deflect_area.monitorable = active


func _sync_deflect_area_transform() -> void:
	if not is_instance_valid(_deflect_area) or not is_instance_valid(weapon):
		return
	if is_instance_valid(weapon.camera):
		_deflect_area.global_position = weapon.camera.global_position
	elif is_instance_valid(weapon.shooter):
		_deflect_area.global_position = weapon.shooter.global_position + Vector3.UP * 1.4
	else:
		_deflect_area.global_position = weapon.global_position


func try_deflect_projectile(projectile: Projectile, point: Vector3) -> bool:
	if not has(PISTOL_DEFLECT_RELOAD) or not is_instance_valid(weapon) or weapon.get_tree().paused:
		return false
	if _deflect_window_left <= 0.0 or not weapon.is_reloading() or projectile == null or projectile.reflected:
		return false
	if weapon.shooter == null:
		return false
	var my_team := _shooter_team()
	if is_instance_valid(projectile.source) and _node_team(projectile.source) == my_team:
		return false
	var eye := weapon.camera.global_position if is_instance_valid(weapon.camera) else weapon.global_position
	var forward := -weapon.camera.global_basis.z if is_instance_valid(weapon.camera) else -weapon.global_basis.z
	var to := point - eye
	if to.length_squared() < 0.0001 or forward.angle_to(to) > deg_to_rad(75.0):
		return false
	if not _line_clear(eye, point):
		return false
	projectile.reflect(weapon.shooter, point)
	projectile.boon_hook = weapon.boon_hook
	_deflect_window_left = 0.0
	_set_deflect_area_active(false)
	weapon.complete_reload()
	_deflect_empowered_shots = 1
	telemetry["deflect_parries"] = int(telemetry["deflect_parries"]) + 1
	VFX.spawn_deflect_arc(weapon._effects_parent(), eye, forward, 0.28, true)
	Weapon.CRYSTAL_IMPACT.spawn_deflect(weapon._effects_parent(), point, -forward)
	return true


# --- Pistol H3 Rail Charge Muzzle VFX ---
func _update_rail_charge_vfx() -> void:
	if not is_instance_valid(weapon):
		return
	var prog := get_rail_charge_progress()
	if not is_instance_valid(_rail_charge_vfx):
		VFX._ensure_shared()
		_rail_charge_vfx = Node3D.new()
		var core := MeshInstance3D.new()
		core.mesh = VFX._octahedron_mesh
		core.material_override = VFX._emissive_material(VFX.RAIL_CYAN, true, 3.6)
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rail_charge_vfx.add_child(core)
		weapon._effects_parent().add_child(_rail_charge_vfx)
	var muzzle := weapon._muzzle_position(weapon.global_position)
	_rail_charge_vfx.global_position = muzzle
	var s := lerpf(0.05, 0.22, prog)
	_rail_charge_vfx.scale = Vector3(s, s * 1.4, s)
	_rail_charge_vfx.rotation += Vector3(0.0, 0.22, 0.18)


func _clear_rail_charge_vfx() -> void:
	if is_instance_valid(_rail_charge_vfx):
		_rail_charge_vfx.queue_free()
	_rail_charge_vfx = null


func _spawn_muzzle_glint(color: Color) -> void:
	if not is_instance_valid(weapon) or not weapon.is_inside_tree():
		return
	var muzzle := weapon._muzzle_position(weapon.global_position)
	var forward := -weapon.camera.global_basis.z if is_instance_valid(weapon.camera) else Vector3.FORWARD
	VFX.spawn_recoil_shockwave(weapon._effects_parent(), muzzle, forward, color)


# --- World & Enemy Query Helpers (no RunState coupling) ---
func _shooter_team() -> int:
	if is_instance_valid(weapon) and is_instance_valid(weapon.shooter):
		return _node_team(weapon.shooter)
	return 0


func _node_team(raw_node: Variant) -> int:
	if not is_instance_valid(raw_node) or not (raw_node is Node):
		return 0
	var node := raw_node as Node
	var h := _health_of(node)
	if h != null:
		return h.team
	if "team" in node:
		return int(node.get("team"))
	return 0


func _health_of(raw_node: Variant) -> Health:
	if not is_instance_valid(raw_node) or not (raw_node is Node):
		return null
	var node := raw_node as Node
	if node is Health:
		return node as Health
	if node is Hitbox:
		return (node as Hitbox).health
	return node.get_node_or_null("Health") as Health


func _find_body_hitbox(raw_node: Variant) -> Hitbox:
	if not is_instance_valid(raw_node) or not (raw_node is Node):
		return null
	var node := raw_node as Node
	if node is Hitbox:
		return node as Hitbox
	var boxes := node.find_children("*", "Hitbox", true, false)
	for box in boxes:
		if (box as Hitbox).body_part == Hitbox.BodyPart.BODY:
			return box as Hitbox
	return boxes[0] as Hitbox if not boxes.is_empty() else null


func _collect_body_rids(raw_node: Variant) -> Array[RID]:
	var rids: Array[RID] = []
	if not is_instance_valid(raw_node) or not (raw_node is Node):
		return rids
	var node := raw_node as Node
	if node is CollisionObject3D:
		rids.append((node as CollisionObject3D).get_rid())
	for child in node.find_children("*", "CollisionObject3D", true, false):
		rids.append((child as CollisionObject3D).get_rid())
	return rids


func _collect_enemies_in_radius(center: Vector3, radius: float) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var seen: Dictionary = {}
	var my_team := _shooter_team()
	if is_instance_valid(weapon) and is_instance_valid(weapon.boons):
		for e in weapon.boons.enemies():
			var h := _health_of(e)
			if h != null and not h.is_dead() and h.team != my_team and not seen.has(e.get_instance_id()):
				if e.global_position.distance_to(center) <= radius + 2.5:
					seen[e.get_instance_id()] = true
					result.append(e)
	if is_instance_valid(weapon) and weapon.is_inside_tree():
		var sphere := SphereShape3D.new()
		sphere.radius = maxf(radius, 0.25)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = sphere
		q.transform = Transform3D(Basis.IDENTITY, center)
		q.collision_mask = CollisionLayers.HITBOXES
		q.collide_with_bodies = true
		q.collide_with_areas = false
		if weapon.shooter != null:
			q.exclude = [weapon.shooter.get_rid()]
		var hits := weapon.get_world_3d().direct_space_state.intersect_shape(q, 64)
		for hit in hits:
			var col: Object = hit.get("collider")
			if col is Hitbox:
				var hb := col as Hitbox
				if hb.health == null or hb.health.is_dead() or hb.health.team == my_team:
					continue
				var owner_node := hb.health.get_parent() as Node3D
				if owner_node == null or owner_node == weapon.shooter or seen.has(owner_node.get_instance_id()):
					continue
				seen[owner_node.get_instance_id()] = true
				result.append(owner_node)
	return result


func _find_ricochet_target(origin: Vector3, max_dist: float, exclude_target: Node) -> Node3D:
	var best: Node3D = null
	var best_dist := max_dist + 0.001
	var exclude_id := exclude_target.get_instance_id() if is_instance_valid(exclude_target) else 0
	for enemy in _collect_enemies_in_radius(origin, max_dist + 1.5):
		if enemy.get_instance_id() == exclude_id:
			continue
		var hb := _find_body_hitbox(enemy)
		var pt := hb.global_position if hb != null else enemy.global_position + Vector3.UP
		var d := origin.distance_to(pt)
		if d < best_dist and _line_clear(origin + Vector3.UP * 0.05, pt):
			best_dist = d
			best = enemy
	return best


func _line_clear(from: Vector3, to: Vector3) -> bool:
	if not is_instance_valid(weapon) or not weapon.is_inside_tree():
		return false
	if from.distance_squared_to(to) < 0.0001:
		return true
	var query := PhysicsRayQueryParameters3D.create(from, to, CollisionLayers.WORLD)
	return weapon.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


class _DeflectParryArea extends Area3D:
	var behaviors: BallisticHammerBehaviors

	func _ready() -> void:
		collision_layer = 0
		collision_mask = 0
		monitoring = false
		monitorable = false
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 2.6
		shape.shape = sphere
		add_child(shape)

	func try_parry(projectile: Projectile, point: Vector3) -> bool:
		return is_instance_valid(behaviors) and behaviors.try_deflect_projectile(projectile, point)


class _CrystalClusterGrenade extends Node3D:
	const GRAVITY := 8.5
	const MAX_LIFETIME := 2.2

	var behaviors: BallisticHammerBehaviors
	var weapon: Weapon
	var source: Node
	var blast_damage := 70.0
	var blast_radius := 3.5
	var velocity := Vector3.ZERO
	var _age := 0.0
	var _mesh_root: Node3D
	var _exclude: Array[RID] = []

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE
		_mesh_root = VFX.build_grenade_cluster_mesh()
		add_child(_mesh_root)
		if is_instance_valid(source) and source is CollisionObject3D:
			_exclude.append((source as CollisionObject3D).get_rid())
		if is_instance_valid(source):
			for child in source.find_children("*", "CollisionObject3D", true, false):
				_exclude.append((child as CollisionObject3D).get_rid())

	func _physics_process(delta: float) -> void:
		if get_tree().paused:
			return
		_age += delta
		velocity.y -= GRAVITY * delta
		var from := global_position
		var to := from + velocity * delta
		var query := PhysicsRayQueryParameters3D.create(from, to, Weapon.SHOOT_MASK, _exclude)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			_detonate(hit.position)
			return
		global_position = to
		if is_instance_valid(_mesh_root):
			_mesh_root.rotation += Vector3(7.0, 9.5, 5.5) * delta
		if _age >= MAX_LIFETIME:
			_detonate(global_position)

	func _detonate(center: Vector3) -> void:
		if is_instance_valid(behaviors):
			behaviors._apply_aoe_crystal_blast(
				center,
				blast_radius,
				blast_damage,
				&"hammer_crystal_grenade",
				10.0,
				0.55,
				VFX.RAIL_CYAN,
				true
			)
			behaviors.telemetry["grenade_detonations"] = int(behaviors.telemetry["grenade_detonations"]) + 1
		queue_free()
