class_name EnergyHammerBehaviors
extends RefCounted
## M3-3 Cognitive Reforge Hammer behaviors for the 2 energy/special weapons:
## - Obsidian Gatling (`gatling`): 6 mods (H1-H6, exclusive H2 <-> H3)
## - Prism Laser (`laser`): 6 mods (H1-H6, exclusive H1 <-> H2)
##
## Isolated from pistol/rifle/shotgun paths and external `Weapon.hammer_hook`
## listeners to avoid parallel merge conflicts and preserve test seams.

# --- Gatling Hammer IDs ---
const GATLING_MAGLEV_SPIN := "gatling_maglev_spin"
const GATLING_CRITICAL_MELT := "gatling_critical_melt"
const GATLING_VENT_BLAST := "gatling_vent_blast"
const GATLING_CASING_MINES := "gatling_casing_mines"
const GATLING_TWIN_AP := "gatling_twin_ap"
const GATLING_VAMP_COOL := "gatling_vamp_cool"

# --- Laser Hammer IDs ---
const LASER_TRI_PRISM := "laser_tri_prism"
const LASER_PULSE_CANNON := "laser_pulse_cannon"
const LASER_HEAT_LOCK := "laser_heat_lock"
const LASER_SCORCH_TRAIL := "laser_scorch_trail"
const LASER_MIRROR_BOUNCE := "laser_mirror_bounce"
const LASER_CRITICAL_IMPLODE := "laser_critical_implode"

# --- Gatling Tunables ---
const MAGLEV_MOVE_SCALE := 0.95
const CRITICAL_MELT_THRESHOLD := 0.75
const CRITICAL_MELT_RANGE := 12.0
const CRITICAL_MELT_HALF_ANGLE_DEG := 18.0
const CRITICAL_MELT_DAMAGE_MUL := 1.4
const VENT_BLAST_MIN_HEAT := 0.01
const VENT_BLAST_MIN_DAMAGE := 40.0
const VENT_BLAST_MAX_DAMAGE := 280.0
const VENT_BLAST_RANGE := 48.0
const VENT_BLAST_RADIUS := 5.5
const VENT_BLAST_COOLDOWN := 0.35
const VENT_KNOCK_MIN_FORCE := 10.0
const VENT_KNOCK_MAX_FORCE := 18.0
const VENT_KNOCK_MIN_STAGGER := 0.35
const VENT_KNOCK_MAX_STAGGER := 0.65
const CASING_MINE_SHOT_INTERVAL := 10
const CASING_MINE_MAX_ACTIVE := 12
const TWIN_AP_FIRE_RATE_MUL := 0.55
const TWIN_AP_SPREAD_MUL := 0.5
const TWIN_AP_PER_BARREL_DMG_MUL := 1.1 # 2 barrels x 1.1 = exact 2.2x single-shot damage
const TWIN_AP_MAX_PIERCE := 4
const VAMP_COOL_HEAT_REDUCTION := 0.35
const VAMP_COOL_AMMO_REFILL := 15

# --- Laser Tunables ---
const TRI_PRISM_MAX_TARGETS := 2
const TRI_PRISM_MAX_HOPS := 1
const TRI_PRISM_RANGE := 10.0
const TRI_PRISM_DAMAGE_RATIO := 0.55
const PULSE_CHARGE_TIME := 0.8
const PULSE_RECOVERY_TIME := 0.35
const PULSE_FULL_SCALE_FLOOR := 2.2
const PULSE_BURST_EQUIV_SECONDS := 1.0
const PULSE_AMMO_COST := 8
const PULSE_MAX_PIERCE := 32
const HEAT_LOCK_TARGET_RAMP_TIME := 1.1
const HEAT_LOCK_HOLD_TIME := 2.2
const SCORCH_LIFETIME := 3.0
const SCORCH_SPACING := 0.85
const SCORCH_MAX_ACTIVE := 24
const MIRROR_MAX_BOUNCES := 1
const MIRROR_DAMAGE_MUL := 1.45
const IMPLODE_MIN_SCALE := 1.70
const IMPLODE_DWELL_TIME := 0.8
const IMPLODE_RADIUS := 4.0
const IMPLODE_TRUE_DAMAGE := 140.0
const IMPLODE_HEAT_REDUCTION := 0.30

const CRYSTAL_IMPACT := preload("res://weapons/effects/crystal_impact.gd")

enum PulseState { IDLE, CHARGING, RECOVERING }

var weapon: Weapon

# Gatling runtime state
var _melt_cone_fx: EnergyHammerVfx.CriticalMeltCone
var _melt_fx_left := 0.0
var _vent_cooldown := 0.0
var _mine_shot_counter := 0
var _mine_toss_index := 0
var _active_mines: Array[CrystalCasingMine] = []
var _last_vent_damage := 0.0
var _vent_blast_count := 0
var _vamp_cool_count := 0

# Laser runtime state
var _tri_prism_beams: Array[EnergyHammerVfx.PrismBeamSegment] = []
var _tri_prism_last_targets: Array[Node] = []
var _tri_prism_last_hop_count := 0
var _mirror_beam_fx: EnergyHammerVfx.PrismBeamSegment
var _mirror_bounce_active := false
var _mirror_bounce_origin := Vector3.ZERO
var _mirror_bounce_end := Vector3.ZERO
var _mirror_bounce_count := 0
var _pulse_state := PulseState.IDLE
var _pulse_charge := 0.0
var _pulse_recovery_left := 0.0
var _pulse_lattice_fx: EnergyHammerVfx.PulseChargeLattice
var _pulse_fire_count := 0
var _pulse_last_bounced := false
var _heat_lock_left := 0.0
var _active_scorch_trails: Array[PrismScorchTrail] = []
var _implode_target_id := 0
var _implode_accum := 0.0
var _implode_count := 0


func _init(p_weapon: Weapon) -> void:
	weapon = p_weapon


func _has(id: String) -> bool:
	return weapon != null and weapon.has_hammer(id)


func _owner_team() -> int:
	if weapon != null and weapon.shooter != null and "team" in weapon.shooter:
		return int(weapon.shooter.get("team"))
	return 0


func step_frame(delta: float) -> void:
	if _vent_cooldown > 0.0:
		_vent_cooldown = maxf(_vent_cooldown - delta, 0.0)
	if _melt_fx_left > 0.0:
		_melt_fx_left = maxf(_melt_fx_left - delta, 0.0)
		if _melt_fx_left <= 0.0 and is_instance_valid(_melt_cone_fx):
			_melt_cone_fx.visible = false
	_prune_entities()


func on_hammers_changed() -> void:
	if not _has(GATLING_CRITICAL_MELT):
		_hide_melt_cone()
	if not _has(LASER_TRI_PRISM):
		_hide_tri_prism_beams()
	if not _has(LASER_MIRROR_BOUNCE):
		_hide_mirror_beam()
	if not _has(LASER_PULSE_CANNON):
		_reset_pulse_state()
	if not _has(LASER_HEAT_LOCK):
		_heat_lock_left = 0.0
	if not _has(LASER_CRITICAL_IMPLODE):
		_reset_implode_tracker()


func deactivate() -> void:
	_hide_melt_cone()
	_hide_tri_prism_beams()
	_hide_mirror_beam()
	_reset_pulse_state()
	_reset_implode_tracker()
	_heat_lock_left = 0.0
	_vent_cooldown = 0.0


func cleanup() -> void:
	deactivate()
	if is_instance_valid(_melt_cone_fx):
		_melt_cone_fx.queue_free()
	_melt_cone_fx = null
	for seg in _tri_prism_beams:
		if is_instance_valid(seg):
			seg.queue_free()
	_tri_prism_beams.clear()
	if is_instance_valid(_mirror_beam_fx):
		_mirror_beam_fx.queue_free()
	_mirror_beam_fx = null
	if is_instance_valid(_pulse_lattice_fx):
		_pulse_lattice_fx.queue_free()
	_pulse_lattice_fx = null
	_active_mines.clear()
	_active_scorch_trails.clear()


# ==============================================================================
# GATLING H1-H6
# ==============================================================================

func has_maglev_spin() -> bool:
	return _has(GATLING_MAGLEV_SPIN)


func gatling_move_speed_scale(base_spin_move_scale: float) -> float:
	if _has(GATLING_MAGLEV_SPIN):
		return MAGLEV_MOVE_SCALE
	return base_spin_move_scale


func gatling_fire_rate_multiplier() -> float:
	return TWIN_AP_FIRE_RATE_MUL if _has(GATLING_TWIN_AP) else 1.0


func gatling_spread_multiplier() -> float:
	return TWIN_AP_SPREAD_MUL if _has(GATLING_TWIN_AP) else 1.0


func blocks_overheat_lockout() -> bool:
	return _has(GATLING_CRITICAL_MELT)


func blocks_beam_overheat_lockout() -> bool:
	return _has(LASER_HEAT_LOCK)


func is_critical_melt_active() -> bool:
	return weapon != null and _has(GATLING_CRITICAL_MELT) \
		and weapon.overheat_heat >= CRITICAL_MELT_THRESHOLD - 0.0001


func handle_gatling_primary_override(shot_context: Dictionary, spread_deg: float) -> bool:
	if weapon == null or weapon.data == null or weapon.camera == null:
		return false
	if is_critical_melt_active():
		_fire_critical_melt_cone(shot_context)
		return true
	if _has(GATLING_TWIN_AP):
		_fire_twin_ap_barrels(shot_context, spread_deg)
		return true
	return false


func on_gatling_shot_fired() -> void:
	if not _has(GATLING_CASING_MINES):
		return
	_mine_shot_counter += 1
	while _mine_shot_counter >= CASING_MINE_SHOT_INTERVAL:
		_mine_shot_counter -= CASING_MINE_SHOT_INTERVAL
		_spawn_casing_mine()


func on_energy_kill() -> void:
	if weapon == null or weapon.data == null:
		return
	if not _has(GATLING_VAMP_COOL):
		return
	_vamp_cool_count += 1
	weapon.overheat_heat = maxf(weapon.overheat_heat - VAMP_COOL_HEAT_REDUCTION, 0.0)
	if weapon.is_overheated():
		if weapon.overheat_heat <= Weapon.COOLDOWN_EPSILON:
			weapon._overheat_left = 0.0
			weapon._state = Weapon.ActionState.IDLE
		elif weapon.data.overheat_cooldown_time > 0.0:
			weapon._overheat_left = weapon.overheat_heat * weapon.data.overheat_cooldown_time
	var cap := weapon.magazine_capacity()
	if cap > 0:
		var next_ammo := mini(weapon.ammo + VAMP_COOL_AMMO_REFILL, cap)
		if next_ammo != weapon.ammo:
			weapon.ammo = next_ammo
			weapon.ammo_changed.emit(weapon.ammo, weapon.reserve)


func try_vent_blast() -> bool:
	if weapon == null or weapon.data == null or weapon.camera == null:
		return false
	if weapon.get_tree().paused or not weapon.trigger_enabled or weapon.is_reloading():
		return false
	if not _has(GATLING_VENT_BLAST) or _vent_cooldown > 0.0001:
		return false
	if weapon.overheat_heat < VENT_BLAST_MIN_HEAT:
		return false

	var heat_ratio := clampf(weapon.overheat_heat, 0.0, 1.0)
	var base_damage := lerpf(VENT_BLAST_MIN_DAMAGE, VENT_BLAST_MAX_DAMAGE, heat_ratio)
	var scaled_damage := base_damage * weapon._level_damage_mul() * weapon._stat(Stats.DAMAGE)
	_last_vent_damage = scaled_damage
	_vent_blast_count += 1
	_vent_cooldown = VENT_BLAST_COOLDOWN

	# Immediately vent all heat and exit overheat lockout if active.
	weapon.overheat_heat = 0.0
	weapon._overheat_left = 0.0
	if weapon._state == Weapon.ActionState.OVERHEATED:
		weapon._state = Weapon.ActionState.IDLE

	var ray_origin := weapon.camera.global_position
	var dir := -weapon.camera.global_basis.z
	var muzzle := weapon._muzzle_position(ray_origin)
	var space := weapon.get_world_3d().direct_space_state
	var impact_point := ray_origin + dir * VENT_BLAST_RANGE
	var direct_health_id := 0
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(ray_origin, impact_point, Weapon.SHOOT_MASK)
		if weapon.shooter != null:
			query.exclude = [weapon.shooter.get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			impact_point = hit.position
			if hit.collider is Hitbox:
				var hb := hit.collider as Hitbox
				if hb.health != null:
					direct_health_id = hb.health.get_instance_id()

	var knock_force := lerpf(VENT_KNOCK_MIN_FORCE, VENT_KNOCK_MAX_FORCE, heat_ratio)
	var knock_stagger := lerpf(VENT_KNOCK_MIN_STAGGER, VENT_KNOCK_MAX_STAGGER, heat_ratio)
	var targets := _collect_enemy_hitboxes_in_sphere(impact_point, VENT_BLAST_RADIUS)
	var effects_parent := weapon._effects_parent()
	for hid in targets:
		var raw_hitbox: Variant = targets[hid]
		if not is_instance_valid(raw_hitbox) or not (raw_hitbox is Hitbox):
			continue
		var hitbox := raw_hitbox as Hitbox
		if hitbox.health == null or hitbox.health.is_dead():
			continue
		var target_pos := hitbox.global_position
		var dist := impact_point.distance_to(target_pos)
		var falloff := 1.0 if hid == direct_health_id or dist <= 3.0 \
			else lerpf(1.0, 0.65, clampf((dist - 3.0) / maxf(VENT_BLAST_RADIUS - 3.0, 0.1), 0.0, 1.0))
		var dmg := scaled_damage * falloff
		var push := target_pos - impact_point
		if push.length_squared() < 0.04:
			push = dir
		var push_flat := Vector3(push.x, 0.0, push.z)
		var push_dir := push_flat.normalized() if push_flat.length_squared() > 0.0001 else Vector3(dir.x, 0.0, dir.z).normalized()
		if push_dir.length_squared() < 0.0001:
			push_dir = Vector3.FORWARD

		var ctx := _make_hit_ctx(hitbox, target_pos, push_dir, dmg, &"gatling_vent_blast", 0, false)
		ctx["body_part"] = Hitbox.BodyPart.BODY
		weapon._boon(&"hit_before", ctx)
		weapon._hammer(&"hit_before", ctx)
		var hp_before := hitbox.health.health
		var dealt := 0.0 if ctx.cancelled else hitbox.apply_hit_at(maxf(ctx.damage, 0.0), weapon.shooter, target_pos, push_dir, false, ctx)
		ctx.dealt = minf(dealt, hp_before)
		ctx.killed = hitbox.health != null and hitbox.health.is_dead()
		weapon._boon(&"hit_after", ctx)
		weapon._hammer(&"hit_after", ctx)
		if dealt > 0.0:
			weapon.hit_landed.emit(false, ctx.killed)
			var target_node := hitbox.health.get_parent()
			if target_node != null and target_node.has_method("apply_impact") and not ctx.killed:
				target_node.call("apply_impact", push_dir, knock_force, knock_stagger)
			if ctx.killed:
				on_energy_kill()

	EnergyHammerVfx.spawn_vent_shockwave(effects_parent, muzzle, impact_point, VENT_BLAST_RADIUS, heat_ratio)
	weapon._play_shot(weapon._gunshot)
	weapon._kick_view(1.85)
	weapon.recoil.emit(weapon.data.camera_kick * 3.0, 0.0, weapon.data.recoil_manual)
	weapon.shake.emit(0.45, 0.025, 0.16)
	Events.gunshot.emit(weapon.global_position)
	return true


func _fire_critical_melt_cone(shot_context: Dictionary) -> void:
	var origin: Vector3 = shot_context.origin
	var dir: Vector3 = shot_context.direction.normalized()
	var muzzle := weapon._muzzle_position(origin)
	var space := weapon.get_world_3d().direct_space_state
	var cone_len := CRITICAL_MELT_RANGE
	if space != null:
		var wall_q := PhysicsRayQueryParameters3D.create(origin, origin + dir * CRITICAL_MELT_RANGE, CollisionLayers.WORLD)
		if weapon.shooter != null:
			wall_q.exclude = [weapon.shooter.get_rid()]
		var wall_hit := space.intersect_ray(wall_q)
		if not wall_hit.is_empty():
			cone_len = maxf(origin.distance_to(wall_hit.position), 0.75)

	var base_damage := weapon.data.damage * weapon._level_damage_mul() * weapon._stat(Stats.DAMAGE) \
		* weapon._stat(Stats.PRIMARY_DAMAGE) * float(shot_context.get("damage_multiplier", 1.0)) \
		* CRITICAL_MELT_DAMAGE_MUL
	if _has(GATLING_TWIN_AP):
		base_damage *= TWIN_AP_PER_BARREL_DMG_MUL * 2.0

	var cos_limit := cos(deg_to_rad(CRITICAL_MELT_HALF_ANGLE_DEG))
	var candidates := _collect_enemy_hitboxes_in_sphere(origin + dir * (CRITICAL_MELT_RANGE * 0.5), CRITICAL_MELT_RANGE * 0.65)
	var effects_parent := weapon._effects_parent()
	for hid in candidates:
		var raw_hitbox: Variant = candidates[hid]
		if not is_instance_valid(raw_hitbox) or not (raw_hitbox is Hitbox):
			continue
		var hitbox := raw_hitbox as Hitbox
		if hitbox.health == null or hitbox.health.is_dead():
			continue
		var to_target := hitbox.global_position - origin
		var dist := to_target.length()
		if dist > CRITICAL_MELT_RANGE + 0.6 or dist < 0.001:
			continue
		var target_dir := to_target / dist
		if target_dir.dot(dir) < cos_limit:
			continue
		# Check world occlusion so molten stream does not pass through solid walls.
		if space != null:
			var los_q := PhysicsRayQueryParameters3D.create(origin, hitbox.global_position, CollisionLayers.WORLD)
			if weapon.shooter != null:
				los_q.exclude = [weapon.shooter.get_rid()]
			if not space.intersect_ray(los_q).is_empty():
				continue
		var dmg := base_damage * weapon._falloff(dist)
		var ctx := _make_hit_ctx(hitbox, hitbox.global_position, target_dir, dmg, &"gatling_critical_melt", 0, false)
		ctx["body_part"] = Hitbox.BodyPart.BODY
		weapon._boon(&"hit_before", ctx)
		weapon._hammer(&"hit_before", ctx)
		var hp_before := hitbox.health.health
		var dealt := 0.0 if ctx.cancelled else hitbox.apply_hit_at(maxf(ctx.damage, 0.0), weapon.shooter, hitbox.global_position, target_dir, true, ctx)
		ctx.dealt = minf(dealt, hp_before)
		ctx.killed = hitbox.health != null and hitbox.health.is_dead()
		weapon._boon(&"hit_after", ctx)
		weapon._hammer(&"hit_after", ctx)
		if not ctx.cancelled and dealt > 0.0:
			CRYSTAL_IMPACT.spawn(effects_parent, hitbox.global_position, -target_dir, false)
			weapon.hit_landed.emit(hitbox.body_part == Hitbox.BodyPart.HEAD, ctx.killed)
			if ctx.killed:
				on_energy_kill()

	_ensure_melt_cone_fx()
	if is_instance_valid(_melt_cone_fx):
		_melt_cone_fx.update_cone(muzzle, dir, cone_len, CRITICAL_MELT_HALF_ANGLE_DEG, weapon.overheat_heat, maxf(weapon.data.fire_interval, 0.03))
		_melt_fx_left = maxf(weapon.data.fire_interval * 2.6, 0.22)


func _fire_twin_ap_barrels(shot_context: Dictionary, spread_deg: float) -> void:
	var origin: Vector3 = shot_context.origin
	var forward: Vector3 = shot_context.direction.normalized()
	var right := weapon.camera.global_basis.x
	var muzzle := weapon._muzzle_position(origin)
	var base_dir := weapon._spread_direction(forward, spread_deg)
	var effects_parent := weapon._effects_parent()

	for barrel_idx in 2:
		var side := -1.0 if barrel_idx == 0 else 1.0
		var ray_origin := origin + right * (side * 0.035)
		var visual_muzzle := muzzle + right * (side * 0.11)
		var end_point := _shoot_piercing_ap_ray(ray_origin, base_dir, shot_context)
		EnergyHammerVfx.spawn_twin_ap_lance(effects_parent, visual_muzzle, end_point)


func _shoot_piercing_ap_ray(origin: Vector3, direction: Vector3, shot_context: Dictionary) -> Vector3:
	var space := weapon.get_world_3d().direct_space_state
	var max_end := origin + direction * weapon.data.max_range
	if space == null:
		return max_end
	var exclude_rids: Array[RID] = []
	if weapon.shooter != null:
		exclude_rids.append(weapon.shooter.get_rid())
	var hit_health_ids: Dictionary = {}
	var effects_parent := weapon._effects_parent()
	var final_end := max_end
	var pierced_count := 0

	for _step in TWIN_AP_MAX_PIERCE + 4:
		var query := PhysicsRayQueryParameters3D.create(origin, max_end, Weapon.SHOOT_MASK)
		query.exclude = exclude_rids
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		final_end = hit.position
		var collider: Object = hit.collider
		if not (collider is Hitbox):
			Impact.spawn(effects_parent, hit.position, hit.normal, false, weapon._detail_left > 0)
			weapon._hammer(&"world_hit", {"weapon": weapon, "source": weapon.shooter, "position": hit.position, "normal": hit.normal, "direction": direction})
			break
		var hitbox := collider as Hitbox
		exclude_rids.append(hitbox.get_rid())
		if hitbox.health == null or hitbox.health.is_dead():
			continue
		var hid := hitbox.health.get_instance_id()
		if hit_health_ids.has(hid):
			continue
		hit_health_ids[hid] = true

		var dist := origin.distance_to(hit.position)
		var damage := weapon.data.damage * weapon._level_damage_mul() * weapon._stat(Stats.DAMAGE) \
			* weapon._stat(Stats.PRIMARY_DAMAGE) * weapon._falloff(dist) \
			* float(shot_context.get("damage_multiplier", 1.0)) * TWIN_AP_PER_BARREL_DMG_MUL
		var ctx := _make_hit_ctx(hitbox, hit.position, direction, damage, &"gatling_twin_ap", 0, false)
		weapon._boon(&"hit_before", ctx)
		weapon._hammer(&"hit_before", ctx)
		weapon._apply_fallback_crit(ctx)
		var hp_before := hitbox.health.health
		var dealt := 0.0 if ctx.cancelled else hitbox.apply_hit_at(maxf(ctx.damage, 0.0), weapon.shooter, hit.position, direction, true, ctx)
		ctx.dealt = minf(dealt, hp_before)
		ctx.killed = hitbox.health != null and hitbox.health.is_dead()
		weapon._boon(&"hit_after", ctx)
		weapon._hammer(&"hit_after", ctx)
		if not ctx.cancelled:
			if hitbox.surface_blocked:
				CRYSTAL_IMPACT.spawn_deflect(effects_parent, hit.position, hit.normal)
				weapon.hit_blocked.emit(hit.position, hit.normal)
			elif hitbox.surface_evaded:
				weapon.hit_evaded.emit(hit.position)
			else:
				CRYSTAL_IMPACT.spawn(effects_parent, hit.position, hit.normal, hitbox.body_part == Hitbox.BodyPart.HEAD)
		if dealt > 0.0:
			weapon.hit_landed.emit(hitbox.body_part == Hitbox.BodyPart.HEAD, ctx.killed)
			if ctx.killed:
				on_energy_kill()
		pierced_count += 1
		if pierced_count >= TWIN_AP_MAX_PIERCE:
			break
	return final_end


func _spawn_casing_mine() -> void:
	if weapon == null or weapon.camera == null:
		return
	var parent_node := weapon._effects_parent()
	if parent_node == null:
		return
	_prune_entities()
	while _active_mines.size() >= CASING_MINE_MAX_ACTIVE:
		var oldest: Variant = _active_mines.pop_front()
		if is_instance_valid(oldest) and oldest is Node:
			(oldest as Node).queue_free()

	var forward := -weapon.camera.global_basis.z
	var flat_fwd := Vector3(forward.x, 0.0, forward.z)
	flat_fwd = flat_fwd.normalized() if flat_fwd.length_squared() > 0.001 else Vector3.FORWARD
	var flat_right := Vector3(-flat_fwd.z, 0.0, flat_fwd.x)
	_mine_toss_index += 1
	var lateral := -1.0 if _mine_toss_index % 2 == 0 else 1.0
	var spawn_origin := weapon.camera.global_position - Vector3.UP * 0.55 + flat_fwd * 0.75 + flat_right * (lateral * 0.35)
	var toss_speed := randf_range(3.2, 5.4)
	var toss_vel := flat_fwd * toss_speed + flat_right * (lateral * randf_range(0.7, 1.5)) + Vector3.UP * 2.2
	var scaled_dmg := CrystalCasingMine.BASE_DAMAGE * weapon._level_damage_mul() * weapon._stat(Stats.DAMAGE)

	var mine := CrystalCasingMine.new()
	parent_node.add_child(mine)
	mine.setup(spawn_origin, toss_vel, weapon.shooter, scaled_dmg, weapon.boon_hook, func(_victim: Node) -> void:
		on_energy_kill())
	_active_mines.append(mine)


# ==============================================================================
# LASER H1-H6
# ==============================================================================

func is_pulse_cannon_mode() -> bool:
	return _has(LASER_PULSE_CANNON)


func get_pulse_charge() -> float:
	return _pulse_charge


func effective_beam_heat_rate(base_heat_rate: float) -> float:
	if not _has(LASER_HEAT_LOCK):
		return base_heat_rate
	return maxf(base_heat_rate, 1.0 / HEAT_LOCK_TARGET_RAMP_TIME)


func on_beam_firing() -> void:
	if _has(LASER_HEAT_LOCK):
		_heat_lock_left = HEAT_LOCK_HOLD_TIME


func consume_beam_cool_delta(delta: float) -> float:
	if not _has(LASER_HEAT_LOCK) or _heat_lock_left <= 0.0:
		return delta
	if delta <= _heat_lock_left:
		_heat_lock_left = maxf(_heat_lock_left - delta, 0.0)
		return 0.0
	var remaining_delta := delta - _heat_lock_left
	_heat_lock_left = 0.0
	return remaining_delta


func get_heat_lock_remaining() -> float:
	return _heat_lock_left


func on_beam_stopped() -> void:
	_hide_tri_prism_beams()
	_hide_mirror_beam()
	_reset_implode_tracker()


func step_pulse_cannon(delta: float, can_fire: bool) -> void:
	if weapon == null or weapon.data == null or weapon.camera == null:
		return
	if _pulse_recovery_left > 0.0:
		_pulse_recovery_left = maxf(_pulse_recovery_left - delta, 0.0)
		if _pulse_recovery_left <= Weapon.COOLDOWN_EPSILON:
			_pulse_recovery_left = 0.0
			if _pulse_state == PulseState.RECOVERING:
				_pulse_state = PulseState.IDLE
		_hide_pulse_lattice()
		return

	if not can_fire:
		_pulse_charge = 0.0
		_pulse_state = PulseState.IDLE
		_hide_pulse_lattice()
		return

	_pulse_state = PulseState.CHARGING
	_pulse_charge = minf(_pulse_charge + delta / PULSE_CHARGE_TIME, 1.0)
	var ray_origin := weapon.camera.global_position
	var forward := -weapon.camera.global_basis.z
	var muzzle := weapon._muzzle_position(ray_origin)
	_ensure_pulse_lattice_fx()
	if is_instance_valid(_pulse_lattice_fx):
		_pulse_lattice_fx.update_charge(muzzle, forward, _pulse_charge, delta)

	if _pulse_charge >= 1.0 - 0.0001:
		_release_pulse_mega_beam()


func _release_pulse_mega_beam() -> void:
	_pulse_charge = 0.0
	_pulse_state = PulseState.RECOVERING
	_pulse_recovery_left = PULSE_RECOVERY_TIME
	_hide_pulse_lattice()
	_pulse_fire_count += 1
	_pulse_last_bounced = false

	var ray_origin := weapon.camera.global_position
	var dir := -weapon.camera.global_basis.z
	var muzzle := weapon._muzzle_position(ray_origin)
	var full_scale := maxf(weapon.data.beam_max_damage_scale, PULSE_FULL_SCALE_FLOOR)
	var base_damage := weapon.data.beam_dps * PULSE_BURST_EQUIV_SECONDS * full_scale \
		* weapon._level_damage_mul() * weapon._stat(Stats.DAMAGE) \
		* weapon._stat(Stats.PRIMARY_DAMAGE) * weapon._effective_fire_rate()

	var primary_res := _pierce_mega_beam_segment(ray_origin, dir, weapon.data.max_range, base_damage, false)
	var effects_parent := weapon._effects_parent()
	EnergyHammerVfx.spawn_pulse_mega_beam(effects_parent, muzzle, primary_res.end, false)
	if primary_res.hit_world and _has(LASER_SCORCH_TRAIL):
		_maybe_spawn_scorch_trail(primary_res.end, primary_res.normal, weapon.data.beam_dps)

	# Synergy H2 + H5: strictly 1 mirror bounce off solid wall/pillar (+45% damage).
	if primary_res.hit_world and _has(LASER_MIRROR_BOUNCE):
		var normal: Vector3 = primary_res.normal.normalized()
		if normal.length_squared() > 0.0001:
			var refl_dir := dir.bounce(normal).normalized()
			var bounce_origin: Vector3 = primary_res.end + normal * 0.04
			var refl_res := _pierce_mega_beam_segment(bounce_origin, refl_dir, weapon.data.max_range, base_damage * MIRROR_DAMAGE_MUL, true)
			EnergyHammerVfx.spawn_pulse_mega_beam(effects_parent, primary_res.end, refl_res.end, true)
			if refl_res.hit_world and _has(LASER_SCORCH_TRAIL):
				_maybe_spawn_scorch_trail(refl_res.end, refl_res.normal, weapon.data.beam_dps * MIRROR_DAMAGE_MUL)
			_pulse_last_bounced = true
			_mirror_bounce_origin = primary_res.end
			_mirror_bounce_end = refl_res.end
			_mirror_bounce_count += 1

	weapon._play_shot(weapon._gunshot)
	weapon._kick_view(2.0)
	weapon.recoil.emit(1.4, 0.0, 0.1)
	weapon.shake.emit(0.35, 0.022, 0.16)
	weapon.fired.emit()
	Events.gunshot.emit(weapon.global_position)

	if weapon.data.magazine_size > 0:
		var cost := maxi(1, roundi(float(PULSE_AMMO_COST) * weapon._level_special_mul("beam_heat_mul")))
		weapon.ammo = maxi(weapon.ammo - cost, 0)
		weapon.ammo_changed.emit(weapon.ammo, weapon.reserve)
		if weapon.ammo <= 0 and weapon.reserve != 0:
			weapon.try_reload(true)


func _pierce_mega_beam_segment(origin: Vector3, direction: Vector3, max_dist: float,
		segment_damage: float, reflected: bool) -> Dictionary:
	var space := weapon.get_world_3d().direct_space_state
	var max_end := origin + direction * max_dist
	var result := {"end": max_end, "hit_world": false, "normal": Vector3.UP, "hits": 0}
	if space == null:
		return result
	var exclude_rids: Array[RID] = []
	if weapon.shooter != null:
		exclude_rids.append(weapon.shooter.get_rid())
	var hit_healths: Dictionary = {}
	var effects_parent := weapon._effects_parent()

	for _step in PULSE_MAX_PIERCE + 4:
		var q := PhysicsRayQueryParameters3D.create(origin, max_end, Weapon.SHOOT_MASK)
		q.exclude = exclude_rids
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			break
		result.end = hit.position
		var collider: Object = hit.collider
		if not (collider is Hitbox):
			if is_instance_valid(collider) and (collider as Object).has_meta(&"prism_refractor_tower"):
				weapon._aspect(&"beam_tick", {
					"weapon": weapon,
					"source": weapon.shooter,
					"delta": PULSE_BURST_EQUIV_SECONDS,
					"origin": origin,
					"end": hit.position,
					"direction": direction,
					"hitting": true,
					"collider": collider,
					"heat": 1.0,
					"ramp_scale": PULSE_FULL_SCALE_FLOOR,
					"fx_tick": true,
					"pulse_burst": true,
				})
				CRYSTAL_IMPACT.spawn_deflect(effects_parent, hit.position, hit.normal)
				break
			result.hit_world = true
			result.normal = hit.normal
			CRYSTAL_IMPACT.spawn_deflect(effects_parent, hit.position, hit.normal)
			break
		var hitbox := collider as Hitbox
		exclude_rids.append(hitbox.get_rid())
		if hitbox.health == null or hitbox.health.is_dead():
			continue
		var hid := hitbox.health.get_instance_id()
		if hit_healths.has(hid):
			continue
		hit_healths[hid] = true
		var tag := &"laser_pulse_mirror" if reflected else &"laser_pulse_cannon"
		var ctx := _make_hit_ctx(hitbox, hit.position, direction, segment_damage, tag, 0, true)
		ctx["pulse_burst"] = true
		weapon._boon(&"hit_before", ctx)
		weapon._apply_fallback_crit(ctx)
		var hp_before := hitbox.health.health
		var dealt := 0.0 if ctx.cancelled else hitbox.apply_hit_at(maxf(ctx.damage, 0.0), weapon.shooter, hit.position, direction, false, ctx)
		ctx.dealt = minf(dealt, hp_before)
		ctx.killed = hitbox.health != null and hitbox.health.is_dead()
		weapon._boon(&"hit_after", ctx)
		if not ctx.cancelled:
			weapon._aspect(&"beam_tick", {
				"weapon": weapon,
				"source": weapon.shooter,
				"delta": PULSE_BURST_EQUIV_SECONDS,
				"origin": origin,
				"end": hit.position,
				"direction": direction,
				"hitting": true,
				"collider": hitbox,
				"heat": 1.0,
				"ramp_scale": PULSE_FULL_SCALE_FLOOR,
				"fx_tick": true,
				"pulse_burst": true,
			})
		if not ctx.cancelled and dealt > 0.0:
			CRYSTAL_IMPACT.spawn(effects_parent, hit.position, hit.normal, hitbox.body_part == Hitbox.BodyPart.HEAD)
			weapon.hit_landed.emit(hitbox.body_part == Hitbox.BodyPart.HEAD, ctx.killed)
			result.hits += 1
		if hit_healths.size() >= PULSE_MAX_PIERCE:
			break
	return result


func on_beam_tick(delta: float, _ray_origin: Vector3, dir: Vector3, hit: Dictionary,
		ramp_scale: float, primary_damage: float, fx_tick: bool) -> void:
	if weapon == null or weapon.data == null:
		return
	var hitting := not hit.is_empty()
	var primary_collider: Variant = hit.get("collider") if hitting else null
	var primary_hitbox: Hitbox = primary_collider as Hitbox \
		if is_instance_valid(primary_collider) and primary_collider is Hitbox else null
	var implode_target_health: Health = null
	var implode_point := Vector3.ZERO

	# H1 Tri-Prism chain refraction (strictly 1 hop, max 2 neighbors within 10m).
	if _has(LASER_TRI_PRISM) and primary_hitbox != null and primary_hitbox.health != null and primary_damage > 0.0:
		_step_tri_prism_chain(hit.position, primary_hitbox.health, primary_damage, fx_tick, delta)
	else:
		_hide_tri_prism_beams()

	var hit_world := hitting and is_instance_valid(primary_collider) and primary_hitbox == null

	# H4 Scorch Trail on world floor/wall surfaces.
	if _has(LASER_SCORCH_TRAIL) and hit_world:
		_maybe_spawn_scorch_trail(hit.position, hit.normal, weapon.data.beam_dps)

	# H5 Mirror Bounce off solid walls/pillars (strictly 1 bounce, +45% damage).
	if _has(LASER_MIRROR_BOUNCE) and hit_world:
		var bounce_hit := _step_mirror_bounce(delta, hit.position, hit.normal, dir, ramp_scale, fx_tick)
		if bounce_hit.hitbox != null and bounce_hit.hitbox.health != null:
			implode_target_health = bounce_hit.hitbox.health
			implode_point = bounce_hit.point
	else:
		_hide_mirror_beam()

	if primary_hitbox != null and primary_hitbox.health != null:
		implode_target_health = primary_hitbox.health
		implode_point = hit.position

	# H6 Critical Implode: >=1.8x ramp sustained 0.8s on same target -> 4m 140 true dmg + -30% heat.
	if _has(LASER_CRITICAL_IMPLODE):
		_step_critical_implode(delta, implode_target_health, implode_point, ramp_scale)
	else:
		_reset_implode_tracker()


func _step_tri_prism_chain(primary_pos: Vector3, primary_health: Health, primary_damage: float,
		fx_tick: bool, delta: float) -> void:
	_tri_prism_last_targets.clear()
	_tri_prism_last_hop_count = 0
	var primary_id := primary_health.get_instance_id()
	var candidates := _collect_enemy_hitboxes_in_sphere(primary_pos, TRI_PRISM_RANGE)
	var scored: Array[Dictionary] = []
	var space := weapon.get_world_3d().direct_space_state
	for hid in candidates:
		if hid == primary_id:
			continue
		var raw_hitbox: Variant = candidates[hid]
		if not is_instance_valid(raw_hitbox) or not (raw_hitbox is Hitbox):
			continue
		var hitbox := raw_hitbox as Hitbox
		if hitbox.health == null or hitbox.health.is_dead():
			continue
		var dist := primary_pos.distance_to(hitbox.global_position)
		if dist > TRI_PRISM_RANGE + 0.05:
			continue
		if space != null:
			var los_q := PhysicsRayQueryParameters3D.create(primary_pos, hitbox.global_position, CollisionLayers.WORLD)
			if not space.intersect_ray(los_q).is_empty():
				continue
		scored.append({"hitbox": hitbox, "dist": dist})

	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.dist) < float(b.dist))
	var chain_count := mini(scored.size(), TRI_PRISM_MAX_TARGETS)
	_ensure_tri_prism_beams(TRI_PRISM_MAX_TARGETS)
	var effects_parent := weapon._effects_parent()

	for i in TRI_PRISM_MAX_TARGETS:
		var seg := _tri_prism_beams[i]
		if i >= chain_count:
			seg.visible = false
			continue
		var raw_hitbox: Variant = scored[i].get("hitbox")
		if not is_instance_valid(raw_hitbox) or not (raw_hitbox is Hitbox):
			seg.visible = false
			continue
		var hitbox := raw_hitbox as Hitbox
		if hitbox.health == null or hitbox.health.is_dead():
			seg.visible = false
			continue
		var target_pos := hitbox.global_position
		var chain_dir := (target_pos - primary_pos).normalized()
		var chain_dmg := primary_damage * TRI_PRISM_DAMAGE_RATIO
		# proc_depth=0 allows heart-demon gun cores to proc; hammer_chain_hop=1 enforces strict 1-hop limit.
		var ctx := _make_hit_ctx(hitbox, target_pos, chain_dir, chain_dmg, &"gun", 0, true)
		ctx["hammer_chain_hop"] = TRI_PRISM_MAX_HOPS
		ctx["tri_prism_fork"] = true
		weapon._boon(&"hit_before", ctx)
		weapon._apply_fallback_crit(ctx)
		var hp_before := hitbox.health.health
		var dealt := 0.0 if ctx.cancelled else hitbox.apply_hit_at(maxf(ctx.damage, 0.0), weapon.shooter, target_pos, chain_dir, false, ctx)
		var health_valid := is_instance_valid(hitbox) and is_instance_valid(hitbox.health)
		ctx.dealt = minf(dealt, hp_before)
		ctx.killed = (not health_valid and hp_before > 0.0 and dealt > 0.0) or (health_valid and hitbox.health.is_dead())
		weapon._boon(&"hit_after", ctx)
		if not ctx.cancelled and fx_tick and dealt > 0.0:
			CRYSTAL_IMPACT.spawn(effects_parent, target_pos, -chain_dir, false)
		if dealt > 0.0 and (fx_tick or ctx.killed):
			weapon.hit_landed.emit(false, ctx.killed)
		seg.update_segment(primary_pos, target_pos, weapon.beam_heat, &"tri_prism", delta)
		if is_instance_valid(hitbox) and is_instance_valid(hitbox.health):
			var target_parent: Variant = hitbox.health.get_parent()
			if is_instance_valid(target_parent) and target_parent is Node:
				_tri_prism_last_targets.append(target_parent as Node)
		_tri_prism_last_hop_count = TRI_PRISM_MAX_HOPS


func _step_mirror_bounce(delta: float, wall_pos: Vector3, wall_normal: Vector3,
		incoming_dir: Vector3, ramp_scale: float, fx_tick: bool) -> Dictionary:
	var out := {"hitbox": null, "point": wall_pos}
	var normal := wall_normal.normalized()
	if normal.length_squared() < 0.0001:
		_hide_mirror_beam()
		return out
	# Strictly 1 reflection pass: never calls _step_beam or loops on world hits.
	var refl_dir := incoming_dir.normalized().bounce(normal).normalized()
	var start_pos := wall_pos + normal * 0.03
	var max_end := start_pos + refl_dir * weapon.data.max_range
	var space := weapon.get_world_3d().direct_space_state
	var end_pos := max_end
	var bounce_hit := {}
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(start_pos, max_end, Weapon.SHOOT_MASK)
		if weapon.shooter != null:
			q.exclude = [weapon.shooter.get_rid()]
		bounce_hit = space.intersect_ray(q)
		if not bounce_hit.is_empty():
			end_pos = bounce_hit.position

	_mirror_bounce_active = true
	_mirror_bounce_origin = wall_pos
	_mirror_bounce_end = end_pos
	_mirror_bounce_count = MIRROR_MAX_BOUNCES
	_ensure_mirror_beam_fx()
	if is_instance_valid(_mirror_beam_fx):
		_mirror_beam_fx.update_segment(wall_pos, end_pos, weapon.beam_heat, &"mirror_bounce", delta)

	var effects_parent := weapon._effects_parent()
	if not bounce_hit.is_empty():
		var collider: Object = bounce_hit.collider
		if collider is Hitbox:
			var hitbox := collider as Hitbox
			out.hitbox = hitbox
			out.point = bounce_hit.position
			var dist := start_pos.distance_to(bounce_hit.position)
			var damage := weapon.data.beam_dps * delta * ramp_scale * weapon._level_damage_mul() \
				* weapon._stat(Stats.DAMAGE) * weapon._stat(Stats.PRIMARY_DAMAGE) * weapon._effective_fire_rate() \
				* weapon._falloff(dist) * MIRROR_DAMAGE_MUL
			if damage > 0.0:
				var ctx := _make_hit_ctx(hitbox, bounce_hit.position, refl_dir, damage, &"gun", 0, true)
				ctx["mirror_bounce"] = true
				ctx["mirror_bounce_count"] = MIRROR_MAX_BOUNCES
				weapon._boon(&"hit_before", ctx)
				weapon._apply_fallback_crit(ctx)
				var hp_before := hitbox.health.health if hitbox.health != null else 0.0
				var dealt := 0.0 if ctx.cancelled else hitbox.apply_hit_at(maxf(ctx.damage, 0.0), weapon.shooter, bounce_hit.position, refl_dir, false, ctx)
				ctx.dealt = minf(dealt, hp_before)
				ctx.killed = hitbox.health != null and hitbox.health.is_dead()
				weapon._boon(&"hit_after", ctx)
				if not ctx.cancelled and fx_tick:
					CRYSTAL_IMPACT.spawn(effects_parent, bounce_hit.position, bounce_hit.normal, hitbox.body_part == Hitbox.BodyPart.HEAD)
				if dealt > 0.0 and (fx_tick or ctx.killed):
					weapon.hit_landed.emit(hitbox.body_part == Hitbox.BodyPart.HEAD, ctx.killed)
		elif _has(LASER_SCORCH_TRAIL):
			_maybe_spawn_scorch_trail(bounce_hit.position, bounce_hit.normal, weapon.data.beam_dps * MIRROR_DAMAGE_MUL)
	return out


func _maybe_spawn_scorch_trail(surface_pos: Vector3, surface_normal: Vector3, base_beam_dps: float) -> void:
	if weapon == null:
		return
	var parent_node := weapon._effects_parent()
	if parent_node == null:
		return
	_prune_entities()
	var scorch_dps := base_beam_dps * PrismScorchTrail.DPS_RATIO * weapon._level_damage_mul() \
		* weapon._stat(Stats.DAMAGE) * weapon._stat(Stats.PRIMARY_DAMAGE) * weapon._effective_fire_rate()
	for existing in _active_scorch_trails:
		if is_instance_valid(existing) and existing.global_position.distance_to(surface_pos) < SCORCH_SPACING:
			existing.refresh(scorch_dps, SCORCH_LIFETIME)
			return
	while _active_scorch_trails.size() >= SCORCH_MAX_ACTIVE:
		var oldest: Variant = _active_scorch_trails.pop_front()
		if is_instance_valid(oldest) and oldest is Node:
			(oldest as Node).queue_free()
	var trail := PrismScorchTrail.new()
	parent_node.add_child(trail)
	trail.setup(surface_pos, surface_normal, weapon.shooter, scorch_dps, SCORCH_LIFETIME, weapon.boon_hook, self)
	_active_scorch_trails.append(trail)


func _step_critical_implode(delta: float, target_health: Health, hit_point: Vector3, ramp_scale: float) -> void:
	if target_health == null or target_health.is_dead() or ramp_scale < IMPLODE_MIN_SCALE - 0.0001:
		_reset_implode_tracker()
		return
	var hid := target_health.get_instance_id()
	if hid != _implode_target_id:
		_implode_target_id = hid
		_implode_accum = delta
	else:
		_implode_accum += delta
	if _implode_accum >= IMPLODE_DWELL_TIME - 0.0001:
		_trigger_critical_implosion(hit_point)


func _trigger_critical_implosion(center: Vector3) -> void:
	_implode_accum = 0.0
	_implode_count += 1
	var targets := _collect_enemy_hitboxes_in_sphere(center, IMPLODE_RADIUS)
	for hid in targets:
		var raw_hitbox: Variant = targets[hid]
		if not is_instance_valid(raw_hitbox) or not (raw_hitbox is Hitbox):
			continue
		var hitbox := raw_hitbox as Hitbox
		if hitbox.health == null or hitbox.health.is_dead():
			continue
		var dir := (hitbox.global_position - center)
		dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.UP
		var ctx := _make_hit_ctx(hitbox, hitbox.global_position, dir, IMPLODE_TRUE_DAMAGE, &"laser_critical_implode", 1, true)
		ctx["true_damage"] = true
		var dealt := hitbox.apply_hit_at(IMPLODE_TRUE_DAMAGE, weapon.shooter, hitbox.global_position, dir, false, ctx)
		var killed := hitbox.health != null and hitbox.health.is_dead()
		if dealt > 0.0:
			weapon.hit_landed.emit(false, killed)

	weapon.beam_heat = maxf(weapon.beam_heat - IMPLODE_HEAT_REDUCTION, 0.0)
	weapon.beam_overheat_pressure = 0.0
	EnergyHammerVfx.spawn_prism_implosion(weapon._effects_parent(), center, IMPLODE_RADIUS)
	weapon.shake.emit(0.28, 0.018, 0.14)


# ==============================================================================
# SCORCH COORDINATION & DIAGNOSTIC GETTERS
# ==============================================================================

func claim_scorch_damage_tick(caller: PrismScorchTrail, health_id: int) -> bool:
	_prune_entities()
	for trail in _active_scorch_trails:
		if not is_instance_valid(trail):
			continue
		if trail.contains_health(health_id):
			return trail == caller
	return true


func is_enemy_in_other_scorch(caller: PrismScorchTrail, actor_id: int) -> bool:
	for trail in _active_scorch_trails:
		if is_instance_valid(trail) and trail != caller and trail.has_slowed_enemy(actor_id):
			return true
	return false


func get_active_mines() -> Array[CrystalCasingMine]:
	_prune_entities()
	return _active_mines.duplicate()


func get_active_scorch_trails() -> Array[PrismScorchTrail]:
	_prune_entities()
	return _active_scorch_trails.duplicate()


func is_mirror_bounce_active() -> bool:
	return _mirror_bounce_active


func get_mirror_bounce_origin() -> Vector3:
	return _mirror_bounce_origin


func get_mirror_bounce_end() -> Vector3:
	return _mirror_bounce_end


func get_mirror_bounce_count() -> int:
	return _mirror_bounce_count


func get_tri_prism_target_count() -> int:
	return _tri_prism_last_targets.size()


func get_tri_prism_hop_count() -> int:
	return _tri_prism_last_hop_count


func get_implode_count() -> int:
	return _implode_count


func get_implode_progress() -> float:
	return clampf(_implode_accum / IMPLODE_DWELL_TIME, 0.0, 1.0)


func get_pulse_fire_count() -> int:
	return _pulse_fire_count


func did_last_pulse_bounce() -> bool:
	return _pulse_last_bounced


func get_last_vent_damage() -> float:
	return _last_vent_damage


func get_vamp_cool_count() -> int:
	return _vamp_cool_count


# ==============================================================================
# INTERNAL HELPERS
# ==============================================================================

func _collect_enemy_hitboxes_in_sphere(center: Vector3, radius: float) -> Dictionary:
	var targets: Dictionary = {}
	if weapon == null or weapon.get_world_3d() == null or weapon.get_world_3d().direct_space_state == null:
		return targets
	var shape := SphereShape3D.new()
	shape.radius = maxf(radius, 0.1)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, center)
	params.collision_mask = CollisionLayers.HITBOXES
	var hits := weapon.get_world_3d().direct_space_state.intersect_shape(params, 48)
	var my_team := _owner_team()
	for hit in hits:
		var collider: Object = hit.get("collider")
		if not (collider is Hitbox):
			continue
		var hitbox := collider as Hitbox
		if hitbox.health == null or hitbox.health.is_dead():
			continue
		if hitbox.health.team == my_team:
			continue
		var hid := hitbox.health.get_instance_id()
		if not targets.has(hid):
			targets[hid] = hitbox
	return targets


func _make_hit_ctx(hitbox: Hitbox, pos: Vector3, dir: Vector3, damage: float,
		tag: StringName, proc_depth: int, is_beam: bool) -> Dictionary:
	return {
		"kind": &"gun",
		"tag": tag,
		"proc_depth": proc_depth,
		"source": weapon.shooter,
		"target": hitbox.health.get_parent() if hitbox.health != null else null,
		"health": hitbox.health,
		"hitbox": hitbox,
		"position": pos,
		"direction": dir,
		"damage": damage,
		"base_damage": damage,
		"weakpoint_multiplier": weapon.data.weakpoint_multiplier if weapon != null and weapon.data != null else Health.DEFAULT_HEADSHOT_MULTIPLIER,
		"body_part": hitbox.body_part,
		"critical": false,
		"critical_multiplier": 1.0,
		"cancelled": false,
		"damage_scaled": true,
		"beam": is_beam,
	}


func _ensure_melt_cone_fx() -> void:
	if is_instance_valid(_melt_cone_fx) or weapon == null:
		return
	_melt_cone_fx = EnergyHammerVfx.CriticalMeltCone.new()
	weapon.add_child(_melt_cone_fx)


func _hide_melt_cone() -> void:
	_melt_fx_left = 0.0
	if is_instance_valid(_melt_cone_fx):
		_melt_cone_fx.visible = false


func _ensure_tri_prism_beams(count: int) -> void:
	if weapon == null:
		return
	while _tri_prism_beams.size() < count:
		var seg := EnergyHammerVfx.PrismBeamSegment.new()
		weapon.add_child(seg)
		_tri_prism_beams.append(seg)


func _hide_tri_prism_beams() -> void:
	_tri_prism_last_targets.clear()
	_tri_prism_last_hop_count = 0
	for seg in _tri_prism_beams:
		if is_instance_valid(seg):
			seg.visible = false


func _ensure_mirror_beam_fx() -> void:
	if is_instance_valid(_mirror_beam_fx) or weapon == null:
		return
	_mirror_beam_fx = EnergyHammerVfx.PrismBeamSegment.new()
	weapon.add_child(_mirror_beam_fx)


func _hide_mirror_beam() -> void:
	_mirror_bounce_active = false
	_mirror_bounce_count = 0
	if is_instance_valid(_mirror_beam_fx):
		_mirror_beam_fx.visible = false


func _ensure_pulse_lattice_fx() -> void:
	if is_instance_valid(_pulse_lattice_fx) or weapon == null:
		return
	_pulse_lattice_fx = EnergyHammerVfx.PulseChargeLattice.new()
	weapon.add_child(_pulse_lattice_fx)


func _hide_pulse_lattice() -> void:
	if is_instance_valid(_pulse_lattice_fx):
		_pulse_lattice_fx.visible = false


func _reset_pulse_state() -> void:
	_pulse_state = PulseState.IDLE
	_pulse_charge = 0.0
	_pulse_recovery_left = 0.0
	_hide_pulse_lattice()


func _reset_implode_tracker() -> void:
	_implode_target_id = 0
	_implode_accum = 0.0


func _prune_entities() -> void:
	var kept_mines: Array[CrystalCasingMine] = []
	for m in _active_mines:
		if is_instance_valid(m) and not m.detonated and m.is_inside_tree():
			kept_mines.append(m)
	_active_mines = kept_mines
	var kept_scorch: Array[PrismScorchTrail] = []
	for s in _active_scorch_trails:
		if is_instance_valid(s) and s.is_inside_tree():
			kept_scorch.append(s)
	_active_scorch_trails = kept_scorch
