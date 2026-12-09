class_name WeaponAspectBehaviors
extends Node
## Runtime behavior controller for M5-2 Weapon Aspects (5 weapons x 3 aspects).
## Attached as a child of Weapon; completely orthogonal to WeaponCatalog Lv1-5
## and M3 Cognitive Reforge Hammers.

signal aspect_changed(aspect_id: String, rank: int)
signal refractor_tower_deployed(tower: WeaponAspectVFX.PrismRefractorTower)
signal tide_curtain_triggered(cleared_projectiles: int, damaged_enemies: int)
signal ember_slam_detonated(position: Vector3, damaged_enemies: int)

const METRONOME_MIN_INTERVAL := 0.16
const METRONOME_MAX_INTERVAL := 0.34
const METRONOME_TIMEOUT := 0.55
const METRONOME_MAX_STACKS := 10

const EMBER_TAIL_ROUNDS := 6
const EMBER_KNOCKBACK_FORCE := 15.5
const EMBER_SLAM_DURATION := 0.48
const EMBER_BLAST_RADIUS := 4.2

const JUDGMENT_LOCK_TIME := 0.35
const JUDGMENT_MARK_DURATION := 4.5

const STASIS_RANGE := 3.0
const STASIS_SLOW_FACTOR := 0.35

const THERMOSTAT_MIN_HEAT := 0.45
const THERMOSTAT_MAX_HEAT := 0.75

const SURGE_SHOT_INTERVAL := 15
const SURGE_RADIUS := 6.0

const TOWER_MAX_DEPLOY_RANGE := 18.0
const TOWER_STANDALONE_COOLDOWN := 8.0
const SLUMBER_FULL_HEAT_THRESHOLD := 0.98
const SPLIT_EYE_FOV_COS := 0.819152 # cos(35 deg)

var weapon: Weapon
var aspect_id: String = ""
var aspect_rank: int = WeaponAspectCatalog.MIN_RANK

# Per-aspect runtime state
var duelist_primed := false
var metronome_stacks := 0
var _metronome_elapsed := -1.0

var _ads_lock_target: WeakRef
var _ads_lock_progress := 0.0
var _judgment_marks: Dictionary = {} # instance_id -> {target, remaining, vfx}

var _tracked_projectiles: Array[WeakRef] = []
var _slowed_projectiles: Dictionary = {} # instance_id -> {proj, remaining, orig_scale}

var surge_shot_counter := 0
var surge_trigger_count := 0

var active_tower: WeaponAspectVFX.PrismRefractorTower
var standalone_pulse_cooldown := 0.0
var _bound_boons: BoonManager

# Lightweight weapon-local thermostat indicator bar (never touches global overlay)
var _thermostat_layer: CanvasLayer
var _thermostat_fill: ColorRect
var _thermostat_needle: ColorRect
var _thermostat_label: Label
var _thermostat_panel: PanelContainer


func bind(owner_weapon: Weapon) -> void:
	weapon = owner_weapon
	if not Events.projectile_registered.is_connected(_on_projectile_registered):
		Events.projectile_registered.connect(_on_projectile_registered)
	sync_boons(weapon.boons if weapon != null else null)


func sync_boons(boons: BoonManager) -> void:
	if is_instance_valid(_bound_boons):
		if _bound_boons.pulse_casted.is_connected(_on_pulse_casted):
			_bound_boons.pulse_casted.disconnect(_on_pulse_casted)
		if _bound_boons.pulse_landed.is_connected(_on_pulse_landed):
			_bound_boons.pulse_landed.disconnect(_on_pulse_landed)
	_bound_boons = boons
	if is_instance_valid(_bound_boons):
		if not _bound_boons.pulse_casted.is_connected(_on_pulse_casted):
			_bound_boons.pulse_casted.connect(_on_pulse_casted)
		if not _bound_boons.pulse_landed.is_connected(_on_pulse_landed):
			_bound_boons.pulse_landed.connect(_on_pulse_landed)


func set_aspect(new_aspect_id: String, new_rank: int = WeaponAspectCatalog.MIN_RANK) -> void:
	var resolved_id := new_aspect_id
	if not WeaponAspectCatalog.is_valid(resolved_id):
		var wid := weapon.data.weapon_id if (weapon != null and weapon.data != null) else WeaponCatalog.DEFAULT_WEAPON_ID
		resolved_id = WeaponAspectCatalog.default_aspect_for_weapon(wid)
	var resolved_rank := WeaponAspectCatalog.MIN_RANK if WeaponAspectCatalog.is_original(resolved_id) \
		else clampi(new_rank, WeaponAspectCatalog.MIN_RANK, WeaponAspectCatalog.MAX_RANK)
	var changed_id := aspect_id != resolved_id
	aspect_id = resolved_id
	aspect_rank = resolved_rank
	if weapon != null and weapon.boons != _bound_boons:
		sync_boons(weapon.boons)
	if changed_id:
		reset_runtime_state()
	_sync_thermostat_overlay()
	aspect_changed.emit(aspect_id, aspect_rank)


func reset_runtime_state() -> void:
	duelist_primed = false
	metronome_stacks = 0
	_metronome_elapsed = -1.0
	_ads_lock_target = null
	_ads_lock_progress = 0.0
	_clear_all_judgment_marks()
	_restore_all_slowed_projectiles()
	surge_shot_counter = 0
	standalone_pulse_cooldown = 0.0
	if is_instance_valid(active_tower):
		active_tower.queue_free()
	active_tower = null


func is_in_thermostat_zone() -> bool:
	if aspect_id != "gatling_thermostat" or weapon == null:
		return false
	if weapon.is_overheated():
		return false
	return weapon.overheat_heat >= THERMOSTAT_MIN_HEAT - 0.0001 and weapon.overheat_heat <= THERMOSTAT_MAX_HEAT + 0.0001


func is_target_judgment_marked(target: Node) -> bool:
	if not is_instance_valid(target):
		return false
	return _judgment_marks.has(target.get_instance_id())


func notify_ability_switched() -> void:
	if aspect_id == "pistol_duelist":
		duelist_primed = true


func can_standalone_pulse_cast() -> bool:
	if aspect_id != "laser_refractor" or weapon == null or not weapon.trigger_enabled:
		return false
	if is_inside_tree() and get_tree().paused:
		return false
	return standalone_pulse_cooldown <= 0.0001


func try_standalone_pulse_cast(origin: Vector3 = Vector3.ZERO, direction: Vector3 = Vector3.ZERO) -> bool:
	if not can_standalone_pulse_cast():
		return false
	var cast_origin := origin
	var cast_dir := direction
	if cast_dir.length_squared() < 0.0001 and weapon != null and weapon.camera != null:
		cast_dir = -weapon.camera.global_basis.z
		if cast_origin == Vector3.ZERO:
			cast_origin = weapon.camera.global_position
	var tower := _deploy_prism_tower(cast_origin, cast_dir)
	if tower == null:
		return false
	var cd_scale := clampf(weapon.stats.get_value(Stats.PULSE_COOLDOWN_SCALE), 0.25, 2.0) if (weapon != null and weapon.stats != null) else 1.0
	standalone_pulse_cooldown = maxf(0.1, TOWER_STANDALONE_COOLDOWN * cd_scale)
	return true


func step_aspect(delta: float) -> void:
	if weapon == null:
		return
	if weapon.boons != _bound_boons:
		sync_boons(weapon.boons)

	if standalone_pulse_cooldown > 0.0:
		standalone_pulse_cooldown = maxf(standalone_pulse_cooldown - delta, 0.0)

	# Rifle Metronome timeout decay
	if aspect_id == "rifle_metronome" and _metronome_elapsed >= 0.0:
		_metronome_elapsed += delta
		if _metronome_elapsed > METRONOME_TIMEOUT:
			metronome_stacks = 0
			_metronome_elapsed = -1.0

	# Shotgun Judgment Hammer ADS calibration lock & mark decay
	if aspect_id == "shotgun_judgment":
		_step_judgment_lock(delta)
	elif not _judgment_marks.is_empty():
		_clear_all_judgment_marks()

	# Shotgun Stasis slowed projectile timer tick
	if not _slowed_projectiles.is_empty():
		_step_slowed_projectiles(delta)

	# Gatling Thermostat diegetic gauge & slim local bar update
	if aspect_id == "gatling_thermostat":
		var in_zone := is_in_thermostat_zone()
		WeaponAspectVisuals.update_thermostat_gauge(weapon._view, weapon.overheat_heat, in_zone, weapon.is_overheated())
		_update_thermostat_overlay(weapon.overheat_heat, in_zone, weapon.is_overheated())
	elif _thermostat_layer != null:
		_thermostat_layer.visible = false


func on_event(event: StringName, context: Dictionary) -> void:
	if weapon == null or aspect_id.is_empty() or WeaponAspectCatalog.is_original(aspect_id):
		return
	match event:
		&"reload_finished":
			if aspect_id == "pistol_duelist":
				duelist_primed = true
		&"fire_before":
			_on_fire_before(context)
		&"fire_after":
			_on_fire_after(context)
		&"fan_shot_before":
			_on_fan_shot_before(context)
		&"hit_before":
			_on_hit_before(context)
		&"hit_after":
			_on_hit_after(context)
		&"beam_tick":
			_on_beam_tick(context)


func get_state_snapshot() -> Dictionary:
	return {
		"aspect_id": aspect_id,
		"aspect_rank": aspect_rank,
		"duelist_primed": duelist_primed,
		"metronome_stacks": metronome_stacks,
		"metronome_elapsed": _metronome_elapsed,
		"judgment_lock_progress": _ads_lock_progress,
		"judgment_marked_count": _judgment_marks.size(),
		"slowed_projectiles_count": _slowed_projectiles.size(),
		"thermostat_in_zone": is_in_thermostat_zone(),
		"surge_shot_counter": surge_shot_counter,
		"surge_trigger_count": surge_trigger_count,
		"active_tower": active_tower if is_instance_valid(active_tower) else null,
		"standalone_pulse_cooldown": standalone_pulse_cooldown,
	}


func _on_fire_before(ctx: Dictionary) -> void:
	match aspect_id:
		"pistol_duelist":
			if duelist_primed:
				duelist_primed = false
				ctx["duelist_crit"] = true
				ctx["duelist_multiplier"] = WeaponAspectCatalog.rank_value("pistol_duelist", aspect_rank)
		"rifle_metronome":
			if not bool(ctx.get("burst_followup", false)):
				if not bool(ctx.get("manual_tap", true)):
					metronome_stacks = 0
				elif _metronome_elapsed < 0.0 or _metronome_elapsed >= METRONOME_TIMEOUT:
					metronome_stacks = 1
				elif _metronome_elapsed >= METRONOME_MIN_INTERVAL and _metronome_elapsed <= METRONOME_MAX_INTERVAL:
					metronome_stacks = mini(metronome_stacks + 1, METRONOME_MAX_STACKS)
				else:
					metronome_stacks = 0
				_metronome_elapsed = 0.0
			if metronome_stacks > 0:
				var per_stack := WeaponAspectCatalog.rank_value("rifle_metronome", aspect_rank)
				ctx["damage_multiplier"] = float(ctx.get("damage_multiplier", 1.0)) * (1.0 + per_stack * float(metronome_stacks))
				ctx["recoil_scale"] = 0.0
				ctx["spread_add_scale"] = 0.0
				ctx["spread_override"] = 0.0
				ctx["metronome_stacks"] = metronome_stacks
		"rifle_ember":
			if weapon.ammo > 0 and weapon.ammo <= EMBER_TAIL_ROUNDS:
				ctx["ember_round"] = true
		"gatling_thermostat":
			if is_in_thermostat_zone():
				ctx["ammo_cost"] = 0
				var bonus := WeaponAspectCatalog.rank_value("gatling_thermostat", aspect_rank)
				var existing_cd := float(ctx.get("cooldown_override", -1.0))
				var base_cd := existing_cd if existing_cd > 0.0 else (weapon.data.fire_interval / weapon._effective_fire_rate())
				ctx["cooldown_override"] = base_cd / (1.0 + bonus)
				ctx["thermostat_active"] = true


func _on_fire_after(ctx: Dictionary) -> void:
	match aspect_id:
		"shotgun_stasis":
			_trigger_shotgun_stasis(ctx)
		"gatling_surge":
			surge_shot_counter += 1
			if surge_shot_counter >= SURGE_SHOT_INTERVAL:
				surge_shot_counter -= SURGE_SHOT_INTERVAL
				_trigger_gatling_surge()


func _on_fan_shot_before(ctx: Dictionary) -> void:
	match aspect_id:
		"pistol_duelist":
			if duelist_primed:
				duelist_primed = false
				ctx["duelist_crit"] = true
				ctx["duelist_multiplier"] = WeaponAspectCatalog.rank_value("pistol_duelist", aspect_rank)
		"pistol_split_eye":
			var origin: Vector3 = ctx.get("origin", weapon.camera.global_position)
			var forward: Vector3 = (ctx.get("direction", -weapon.camera.global_basis.z) as Vector3).normalized()
			var lock_point := _find_split_eye_target_point(origin, forward)
			if lock_point != Vector3.INF:
				ctx["direction"] = (lock_point - origin).normalized()
				ctx["spread_override"] = 0.0
				ctx["split_eye_locked"] = true


func _on_hit_before(ctx: Dictionary) -> void:
	var shot_flags: Dictionary = ctx.get("shot_flags", {})
	match aspect_id:
		"pistol_duelist":
			if bool(shot_flags.get("duelist_crit", false)):
				var mult := float(shot_flags.get("duelist_multiplier", WeaponAspectCatalog.rank_value("pistol_duelist", aspect_rank)))
				var cur_mul := maxf(float(ctx.get("critical_multiplier", 1.0)), 1.0)
				if not bool(ctx.get("critical", false)):
					ctx["critical"] = true
					ctx["critical_multiplier"] = mult
					ctx["damage"] = float(ctx.get("damage", 0.0)) * mult
				elif mult > cur_mul:
					ctx["damage"] = float(ctx.get("damage", 0.0)) / cur_mul * mult
					ctx["critical_multiplier"] = mult
				ctx["duelist_crit_applied"] = true
		"shotgun_judgment":
			var target := ctx.get("target", null) as Node
			if is_target_judgment_marked(target):
				var bonus := WeaponAspectCatalog.rank_value("shotgun_judgment", aspect_rank)
				ctx["ignore_crystal_shield"] = true
				ctx["damage"] = float(ctx.get("damage", 0.0)) * (1.0 + bonus)
				ctx["judgment_marked_hit"] = true


func _on_hit_after(ctx: Dictionary) -> void:
	var shot_flags: Dictionary = ctx.get("shot_flags", {})
	match aspect_id:
		"pistol_split_eye":
			if bool(shot_flags.get("fan_hammer", false)) and not bool(ctx.get("cancelled", false)):
				var dealt := float(ctx.get("dealt", 0.0))
				var health := ctx.get("health", null) as Health
				var resolved := float(health.last_damage_context.get("resolved_damage", dealt)) if health != null else dealt
				if dealt > 0.0 or resolved > 0.0:
					if is_instance_valid(weapon.boons):
						weapon.boons.reduce_pulse_cooldown(WeaponAspectCatalog.rank_value("pistol_split_eye", aspect_rank))
		"rifle_ember":
			if bool(shot_flags.get("ember_round", false)) and not bool(ctx.get("cancelled", false)):
				var target := ctx.get("target", null) as Node
				if target is CharacterBody3D and target.has_method("apply_impact"):
					var hit_dir: Vector3 = (ctx.get("direction", Vector3.FORWARD) as Vector3)
					var base_dmg := maxf(float(ctx.get("base_damage", 24.0)), 1.0)
					_arm_ember_knockback(target as CharacterBody3D, hit_dir, base_dmg)


func _on_beam_tick(ctx: Dictionary) -> void:
	var delta := float(ctx.get("delta", 0.0))
	if delta <= 0.0:
		return
	var collider: Object = ctx.get("collider", null)
	var fx_tick := bool(ctx.get("fx_tick", false))
	match aspect_id:
		"laser_refractor":
			if is_instance_valid(collider) and collider is Object and (collider as Object).has_meta(&"prism_refractor_tower"):
				var tower := (collider as Object).get_meta(&"prism_refractor_tower") as WeaponAspectVFX.PrismRefractorTower
				if is_instance_valid(tower):
					var ramp_scale := float(ctx.get("ramp_scale", 1.0))
					var heat := float(ctx.get("heat", weapon.beam_heat))
					var beam_dps_base := weapon.data.beam_dps * weapon._level_damage_mul() * weapon._stat(Stats.DAMAGE) * weapon._stat(Stats.PRIMARY_DAMAGE) * weapon._effective_fire_rate()
					var split_count := int(round(WeaponAspectCatalog.rank_value("laser_refractor", aspect_rank)))
					tower.notify_beam_hit(delta, beam_dps_base, ramp_scale, heat, weapon.shooter, weapon, split_count, fx_tick)
		"laser_slumber":
			var effective_heat := float(ctx.get("heat", weapon.beam_heat))
			if effective_heat < SLUMBER_FULL_HEAT_THRESHOLD:
				return
			if is_instance_valid(collider) and collider is Hitbox:
				var hb := collider as Hitbox
				if hb.health == null or hb.health.is_dead():
					return
				var enemy := hb.health.get_parent() as Node3D
				if enemy == null or enemy == weapon.shooter:
					return
				var status := enemy.get_node_or_null("CrystalSlumberStatus") as CrystalSlumberStatus
				if status == null:
					status = CrystalSlumberStatus.new()
					status.actor = enemy
					status.health = hb.health
					enemy.add_child(status)
				var rate := WeaponAspectCatalog.rank_value("laser_slumber", aspect_rank)
				status.add_crystallization(rate * delta, weapon.boons)


func _find_split_eye_target_point(origin: Vector3, forward: Vector3) -> Vector3:
	if weapon == null or weapon.get_world_3d() == null:
		return Vector3.INF
	var shooter_team: int = int(weapon.shooter.team) if (is_instance_valid(weapon.shooter) and "team" in weapon.shooter) else 0
	var root := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	var max_dist := weapon.data.max_range if weapon.data != null else 60.0
	var best_point := Vector3.INF
	var best_score := -INF
	var space := weapon.get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	if is_instance_valid(weapon.shooter):
		exclude.append(weapon.shooter.get_rid())

	for node in root.find_children("*", "Health", true, false):
		var h := node as Health
		if h == null or h.is_dead() or h.team == shooter_team:
			continue
		var enemy := h.get_parent() as Node3D
		if enemy == null or enemy == weapon.shooter:
			continue
		var aim_point := _marked_weakpoint_of(enemy, origin)
		if aim_point == Vector3.INF:
			continue
		var to_pt := aim_point - origin
		var dist := to_pt.length()
		if dist < 0.25 or dist > max_dist:
			continue
		var dir := to_pt / dist
		var dot := forward.dot(dir)
		if dot < SPLIT_EYE_FOV_COS:
			continue
		# Check unobstructed world line of sight
		var q := PhysicsRayQueryParameters3D.create(origin, aim_point, CollisionLayers.WORLD, exclude)
		var wall_hit := space.intersect_ray(q)
		if not wall_hit.is_empty():
			continue
		var score := dot * 100.0 - dist * 0.25
		if score > best_score:
			best_score = score
			best_point = aim_point
	return best_point


func _marked_weakpoint_of(enemy: Node3D, from_origin: Vector3) -> Vector3:
	var panic := enemy.get_node_or_null("PanicFlawStatus") as PanicFlawStatus
	if panic != null and panic.is_active():
		var best_facet := Vector3.INF
		var best_d := INF
		for facet in panic.facets:
			if is_instance_valid(facet) and not facet.is_queued_for_deletion():
				var d := from_origin.distance_to(facet.global_position)
				if d < best_d:
					best_d = d
					best_facet = facet.global_position
		if best_facet != Vector3.INF:
			return best_facet
	var has_mark := enemy.get_node_or_null("FearPulseMark") != null \
		or enemy.has_meta(&"fear_marked") or enemy.has_meta(&"weakpoint_marked") \
		or enemy.has_meta("fear_marked") or enemy.has_meta("weakpoint_marked")
	if not has_mark:
		return Vector3.INF
	var head_hb: Hitbox = null
	var body_hb: Hitbox = null
	for child in enemy.find_children("*", "Hitbox", true, false):
		var hb := child as Hitbox
		if hb == null:
			continue
		if hb.body_part == Hitbox.BodyPart.HEAD:
			head_hb = hb
			break
		if body_hb == null:
			body_hb = hb
	if head_hb != null:
		return head_hb.global_position
	if body_hb != null:
		return body_hb.global_position
	return enemy.global_position + Vector3.UP * 1.4


func _arm_ember_knockback(enemy: CharacterBody3D, direction: Vector3, base_damage: float) -> void:
	var spite := enemy.get_node_or_null("AspectEmberSpite") as SpiteStatus
	if spite == null:
		spite = SpiteStatus.new()
		spite.name = "AspectEmberSpite"
		spite.threshold = 4.5
		enemy.add_child(spite)
		spite.slammed.connect(_on_ember_wall_slammed)
	var flat_dir := Vector3(direction.x, 0.0, direction.z)
	if flat_dir.length_squared() < 0.001:
		flat_dir = Vector3.FORWARD
	spite.arm(enemy, flat_dir.normalized(), EMBER_KNOCKBACK_FORCE, EMBER_SLAM_DURATION, {
		"base_damage": base_damage,
		"blast_mul": WeaponAspectCatalog.rank_value("rifle_ember", aspect_rank),
		"source": weapon.shooter,
	})


func _on_ember_wall_slammed(result: Dictionary) -> void:
	var collider := result.get("collider", null) as CollisionObject3D
	if collider == null or (collider.collision_layer & CollisionLayers.WORLD) == 0:
		return
	var pos: Vector3 = result.get("position", Vector3.ZERO)
	var base_dmg := float(result.get("base_damage", 24.0))
	var blast_mul := float(result.get("blast_mul", WeaponAspectCatalog.rank_value("rifle_ember", aspect_rank)))
	var blast_damage := base_dmg * blast_mul
	var source: Node = result.get("source", weapon.shooter if weapon != null else null)
	var shooter_team: int = int(source.team) if (is_instance_valid(source) and "team" in source) else 0
	var parent := weapon._effects_parent() if weapon != null else (get_tree().current_scene if get_tree().current_scene != null else get_tree().root)
	WeaponAspectVFX.spawn_ember_slam_blast(parent, pos, EMBER_BLAST_RADIUS)

	var damaged := 0
	var seen: Dictionary = {}
	var root := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	for node in root.find_children("*", "Health", true, false):
		var h := node as Health
		if h == null or h.is_dead() or h.team == shooter_team:
			continue
		var hid := h.get_instance_id()
		if seen.has(hid):
			continue
		var owner_n := h.get_parent() as Node3D
		if owner_n == null or owner_n == source:
			continue
		if owner_n.global_position.distance_to(pos) > EMBER_BLAST_RADIUS:
			continue
		seen[hid] = true
		var ctx := {
			"kind": &"gun",
			"tag": &"aspect_ember_blast",
			"proc_depth": 1,
			"damage_scaled": true,
			"ember_wall_blast": true,
		}
		var dealt := h.apply_damage(blast_damage, Hitbox.BodyPart.BODY, source, ctx)
		if dealt > 0.0:
			damaged += 1
	ember_slam_detonated.emit(pos, damaged)


func _step_judgment_lock(delta: float) -> void:
	# Decay existing marks
	var to_erase: Array = []
	for tid in _judgment_marks:
		var rec: Dictionary = _judgment_marks[tid]
		var target := rec["target"] as Node
		rec["remaining"] = float(rec["remaining"]) - delta
		var dead := false
		if is_instance_valid(target):
			var h := target.get_node_or_null("Health") as Health
			dead = h != null and h.is_dead()
		if not is_instance_valid(target) or dead or float(rec["remaining"]) <= 0.0:
			var vfx := rec.get("vfx", null) as Node
			if is_instance_valid(vfx):
				vfx.queue_free()
			to_erase.append(tid)
	for tid in to_erase:
		_judgment_marks.erase(tid)

	if not weapon.aiming or weapon.camera == null or weapon.get_world_3d() == null:
		_ads_lock_target = null
		_ads_lock_progress = 0.0
		return

	var origin := weapon.camera.global_position
	var dir := -weapon.camera.global_basis.z
	var max_dist := weapon.data.max_range if weapon.data != null else 40.0
	var exclude: Array[RID] = []
	if is_instance_valid(weapon.shooter):
		exclude.append(weapon.shooter.get_rid())
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_dist, Weapon.SHOOT_MASK, exclude)
	var hit := weapon.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not (hit.collider is Hitbox):
		_ads_lock_target = null
		_ads_lock_progress = 0.0
		return
	var hb := hit.collider as Hitbox
	if hb.health == null or hb.health.is_dead():
		_ads_lock_target = null
		_ads_lock_progress = 0.0
		return
	var shooter_team: int = int(weapon.shooter.team) if (is_instance_valid(weapon.shooter) and "team" in weapon.shooter) else 0
	if hb.health.team == shooter_team:
		_ads_lock_target = null
		_ads_lock_progress = 0.0
		return
	var target := hb.health.get_parent() as Node3D
	if target == null:
		return
	var prev := _ads_lock_target.get_ref() as Node3D if _ads_lock_target != null else null
	if prev != target:
		_ads_lock_target = weakref(target)
		_ads_lock_progress = delta
	else:
		_ads_lock_progress += delta
	if _ads_lock_progress >= JUDGMENT_LOCK_TIME:
		_apply_judgment_mark(target)
		_ads_lock_progress = JUDGMENT_LOCK_TIME


func _apply_judgment_mark(target: Node3D) -> void:
	var tid := target.get_instance_id()
	if _judgment_marks.has(tid):
		(_judgment_marks[tid] as Dictionary)["remaining"] = JUDGMENT_MARK_DURATION
		return
	var vfx := WeaponAspectVFX.CalibrationMarkVFX.new()
	vfx.target = target
	var parent := weapon._effects_parent()
	if is_instance_valid(parent):
		parent.add_child(vfx)
	_judgment_marks[tid] = {"target": target, "remaining": JUDGMENT_MARK_DURATION, "vfx": vfx}


func _clear_all_judgment_marks() -> void:
	for tid in _judgment_marks:
		var vfx := (_judgment_marks[tid] as Dictionary).get("vfx", null) as Node
		if is_instance_valid(vfx):
			vfx.queue_free()
	_judgment_marks.clear()


func _trigger_shotgun_stasis(ctx: Dictionary) -> void:
	var origin: Vector3 = weapon.shooter.global_position + Vector3.UP * 1.1 if is_instance_valid(weapon.shooter) else ctx.get("origin", weapon.global_position)
	var forward: Vector3 = (ctx.get("direction", -weapon.camera.global_basis.z if weapon.camera != null else Vector3.FORWARD) as Vector3).normalized()
	WeaponAspectVFX.spawn_stasis_shockwave(weapon._effects_parent(), origin, forward, STASIS_RANGE)

	var duration := WeaponAspectCatalog.rank_value("shotgun_stasis", aspect_rank)
	var shooter_team: int = int(weapon.shooter.team) if (is_instance_valid(weapon.shooter) and "team" in weapon.shooter) else 0
	var projs := _gather_active_enemy_projectiles(shooter_team)
	for proj in projs:
		var delta_vec := proj.global_position - origin
		var dist := delta_vec.length()
		if dist > STASIS_RANGE:
			continue
		if dist > 1.35 and delta_vec.normalized().dot(forward) < -0.15:
			continue
		if not ("boon_time_scale" in proj):
			continue
		if is_instance_valid(weapon.boons):
			weapon.boons.set_projectile_scale(proj, &"aspect_shotgun_stasis", STASIS_SLOW_FACTOR, duration)
		else:
			var pid := proj.get_instance_id()
			if not _slowed_projectiles.has(pid):
				_slowed_projectiles[pid] = {
					"proj": proj,
					"remaining": duration,
					"orig_scale": float(proj.boon_time_scale),
				}
				proj.boon_time_scale = minf(float(proj.boon_time_scale), STASIS_SLOW_FACTOR)
			else:
				(_slowed_projectiles[pid] as Dictionary)["remaining"] = maxf(float((_slowed_projectiles[pid] as Dictionary)["remaining"]), duration)


func _step_slowed_projectiles(delta: float) -> void:
	var to_erase: Array = []
	for pid in _slowed_projectiles:
		var rec: Dictionary = _slowed_projectiles[pid]
		var proj := rec["proj"] as Node
		rec["remaining"] = float(rec["remaining"]) - delta
		if not is_instance_valid(proj) or proj.is_queued_for_deletion():
			to_erase.append(pid)
		elif float(rec["remaining"]) <= 0.0:
			if "boon_time_scale" in proj:
				proj.boon_time_scale = float(rec["orig_scale"])
			to_erase.append(pid)
	for pid in to_erase:
		_slowed_projectiles.erase(pid)


func _restore_all_slowed_projectiles() -> void:
	for pid in _slowed_projectiles:
		var rec: Dictionary = _slowed_projectiles[pid]
		var proj := rec["proj"] as Node
		if is_instance_valid(proj) and not proj.is_queued_for_deletion() and "boon_time_scale" in proj:
			proj.boon_time_scale = float(rec["orig_scale"])
	_slowed_projectiles.clear()


func _trigger_gatling_surge() -> void:
	var center := weapon.shooter.global_position if is_instance_valid(weapon.shooter) else weapon.global_position
	var shooter_team: int = int(weapon.shooter.team) if (is_instance_valid(weapon.shooter) and "team" in weapon.shooter) else 0
	surge_trigger_count += 1
	WeaponAspectVFX.spawn_tide_curtain(weapon._effects_parent(), center, SURGE_RADIUS)

	var cleared := 0
	for proj in _gather_active_enemy_projectiles(shooter_team):
		if proj.has_meta(&"unclearable") and bool(proj.get_meta(&"unclearable")):
			continue
		if proj.global_position.distance_to(center) <= SURGE_RADIUS:
			proj.queue_free()
			cleared += 1

	var splash_dmg := WeaponAspectCatalog.rank_value("gatling_surge", aspect_rank)
	var damaged := 0
	var seen: Dictionary = {}
	var root := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	for node in root.find_children("*", "Health", true, false):
		var h := node as Health
		if h == null or h.is_dead() or h.team == shooter_team:
			continue
		var hid := h.get_instance_id()
		if seen.has(hid):
			continue
		var owner_n := h.get_parent() as Node3D
		if owner_n == null or owner_n == weapon.shooter:
			continue
		if owner_n.global_position.distance_to(center) > SURGE_RADIUS:
			continue
		seen[hid] = true
		var ctx := {
			"kind": &"gun",
			"tag": &"aspect_tide_curtain",
			"proc_depth": 1,
			"damage_scaled": true,
		}
		var dealt := h.apply_damage(splash_dmg, Hitbox.BodyPart.BODY, weapon.shooter, ctx)
		if dealt > 0.0:
			damaged += 1
	tide_curtain_triggered.emit(cleared, damaged)


func _on_pulse_casted(_card: BoonData, ctx: Dictionary) -> void:
	notify_ability_switched()
	if aspect_id == "laser_refractor":
		if bool(ctx.get("deferred_landing", false)):
			return
		var origin: Vector3 = ctx.get("origin", weapon.camera.global_position if weapon != null and weapon.camera != null else Vector3.ZERO)
		var dir: Vector3 = (ctx.get("direction", -weapon.camera.global_basis.z if weapon != null and weapon.camera != null else Vector3.FORWARD) as Vector3).normalized()
		_deploy_prism_tower(origin, dir)


func _on_pulse_landed(landing_pos: Vector3) -> void:
	if aspect_id == "laser_refractor":
		_deploy_prism_tower_at(landing_pos)


func _deploy_prism_tower_at(landing_pos: Vector3) -> WeaponAspectVFX.PrismRefractorTower:
	if weapon == null or weapon.get_world_3d() == null:
		return null
	var space := weapon.get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	if is_instance_valid(weapon.shooter):
		exclude.append(weapon.shooter.get_rid())
	var resolved := landing_pos
	var down_start := landing_pos + Vector3.UP * 2.5
	var down_end := landing_pos - Vector3.UP * 14.0
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(down_start, down_end, CollisionLayers.WORLD, exclude))
	if not floor_hit.is_empty():
		resolved = floor_hit.position
	elif is_instance_valid(weapon.shooter):
		resolved.y = weapon.shooter.global_position.y
	if is_instance_valid(active_tower):
		active_tower.queue_free()
	var tower := WeaponAspectVFX.PrismRefractorTower.new()
	tower.shooter = weapon.shooter
	var parent := weapon._effects_parent()
	if not is_instance_valid(parent):
		tower.queue_free()
		return null
	parent.add_child(tower)
	tower.global_position = resolved
	active_tower = tower
	refractor_tower_deployed.emit(tower)
	return tower


func _deploy_prism_tower(origin: Vector3, direction: Vector3) -> WeaponAspectVFX.PrismRefractorTower:
	if weapon == null or weapon.get_world_3d() == null:
		return null
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	var space := weapon.get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	if is_instance_valid(weapon.shooter):
		exclude.append(weapon.shooter.get_rid())
	var target_pos := origin + dir * TOWER_MAX_DEPLOY_RANGE
	var forward_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, target_pos, CollisionLayers.WORLD, exclude))
	var landing := target_pos
	if not forward_hit.is_empty():
		landing = (forward_hit.position as Vector3) - dir * 0.65
	else:
		# Place cleanly at a comfortable mid-distance if aiming into open sky/space
		landing = origin + Vector3(dir.x, 0.0, dir.z).normalized() * 7.5
		if Vector3(dir.x, 0.0, dir.z).length_squared() < 0.01:
			landing = origin + dir * 7.5

	# Snap downward to solid WORLD floor so the crystal plinth sits flush
	var down_start := landing + Vector3.UP * 2.5
	var down_end := landing - Vector3.UP * 14.0
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(down_start, down_end, CollisionLayers.WORLD, exclude))
	if not floor_hit.is_empty():
		landing = floor_hit.position
	elif is_instance_valid(weapon.shooter):
		landing.y = weapon.shooter.global_position.y

	if is_instance_valid(active_tower):
		active_tower.queue_free()
	var tower := WeaponAspectVFX.PrismRefractorTower.new()
	tower.shooter = weapon.shooter
	var parent := weapon._effects_parent()
	if not is_instance_valid(parent):
		tower.queue_free()
		return null
	parent.add_child(tower)
	tower.global_position = landing
	active_tower = tower
	refractor_tower_deployed.emit(tower)
	return tower


func _on_projectile_registered(projectile: Node) -> void:
	if is_instance_valid(projectile) and projectile is Node3D:
		_tracked_projectiles.append(weakref(projectile))


func _gather_active_enemy_projectiles(shooter_team: int) -> Array[Node3D]:
	var alive: Array[WeakRef] = []
	var out: Array[Node3D] = []
	var seen: Dictionary = {}
	for wr in _tracked_projectiles:
		var node := wr.get_ref() as Node3D
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		alive.append(wr)
		var nid := node.get_instance_id()
		if seen.has(nid):
			continue
		seen[nid] = true
		if _is_enemy_projectile(node, shooter_team):
			out.append(node)
	_tracked_projectiles = alive
	return out


func _is_enemy_projectile(proj: Node3D, shooter_team: int) -> bool:
	if not is_instance_valid(proj):
		return false
	if "source" in proj and is_instance_valid(proj.source):
		if proj.source == weapon.shooter:
			return false
		if "team" in proj.source and int(proj.source.team) == shooter_team:
			return false
	if "team" in proj and int(proj.team) == shooter_team:
		return false
	return true


func _sync_thermostat_overlay() -> void:
	if aspect_id != "gatling_thermostat":
		if is_instance_valid(_thermostat_layer):
			_thermostat_layer.visible = false
		return
	if not is_instance_valid(_thermostat_layer):
		_build_thermostat_overlay()
	_thermostat_layer.visible = weapon != null and weapon.visible


func _build_thermostat_overlay() -> void:
	_thermostat_layer = CanvasLayer.new()
	_thermostat_layer.name = "GatlingThermostatStrip"
	_thermostat_layer.layer = 15
	add_child(_thermostat_layer)

	var anchor := Control.new()
	anchor.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	anchor.offset_top = -214
	anchor.offset_bottom = -170
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thermostat_layer.add_child(anchor)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.add_child(center)

	_thermostat_panel = PanelContainer.new()
	_thermostat_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.036, 0.041, 0.052, 0.91)
	box.border_color = Color("4c5361")
	box.set_border_width_all(1)
	box.border_width_top = 2
	box.set_corner_radius_all(2)
	box.shadow_color = Color(0.01, 0.012, 0.018, 0.55)
	box.shadow_size = 4
	box.shadow_offset = Vector2(2.0, 3.0)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	_thermostat_panel.add_theme_stylebox_override("panel", box)
	center.add_child(_thermostat_panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thermostat_panel.add_child(col)

	_thermostat_label = Label.new()
	_thermostat_label.text = "恒温芯 · 黄金温区 45%–75%"
	_thermostat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_thermostat_label.add_theme_font_size_override("font_size", 11)
	_thermostat_label.add_theme_color_override("font_color", Color("b6bcc9"))
	col.add_child(_thermostat_label)

	var track := Control.new()
	track.custom_minimum_size = Vector2(220, 10)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(track)

	var track_bg := ColorRect.new()
	track_bg.color = Color("080a0f")
	track_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	track.add_child(track_bg)

	# 45%-75% golden zone inlaid recessed highlight
	var zone := ColorRect.new()
	zone.color = Color(0.61, 0.49, 0.31, 0.55)
	zone.position = Vector2(220.0 * THERMOSTAT_MIN_HEAT, 0.0)
	zone.size = Vector2(220.0 * (THERMOSTAT_MAX_HEAT - THERMOSTAT_MIN_HEAT), 10.0)
	track.add_child(zone)

	_thermostat_fill = ColorRect.new()
	_thermostat_fill.color = Color("5d7e9e")
	_thermostat_fill.position = Vector2(0.0, 2.0)
	_thermostat_fill.size = Vector2(2.0, 6.0)
	track.add_child(_thermostat_fill)

	# 45% and 75% boundary ticks
	for frac in [THERMOSTAT_MIN_HEAT, THERMOSTAT_MAX_HEAT]:
		var tick := ColorRect.new()
		tick.color = Color("e2dfd6")
		tick.position = Vector2(220.0 * frac - 1.0, 0.0)
		tick.size = Vector2(2.0, 10.0)
		track.add_child(tick)

	_thermostat_needle = ColorRect.new()
	_thermostat_needle.color = Color("ecebe6")
	_thermostat_needle.position = Vector2(0.0, -1.0)
	_thermostat_needle.size = Vector2(3.0, 12.0)
	track.add_child(_thermostat_needle)


func _update_thermostat_overlay(heat: float, in_zone: bool, overheated: bool) -> void:
	if not is_instance_valid(_thermostat_layer):
		return
	_thermostat_layer.visible = weapon != null and weapon.visible
	if not _thermostat_layer.visible:
		return
	var clamped := clampf(heat, 0.0, 1.0)
	var pct := int(round(clamped * 100.0))
	if is_instance_valid(_thermostat_fill):
		_thermostat_fill.size.x = maxf(2.0, 220.0 * clamped)
		_thermostat_fill.color = Color("a83c3e") if overheated else (Color("c2a36e") if in_zone else Color("5d7e9e"))
	if is_instance_valid(_thermostat_needle):
		_thermostat_needle.position.x = clampf(220.0 * clamped - 1.5, 0.0, 217.0)
		_thermostat_needle.color = Color("ff6c5c") if overheated else (Color("f5e5bf") if in_zone else Color("ecebe6"))
	if is_instance_valid(_thermostat_label):
		var bonus_pct := int(round(WeaponAspectCatalog.rank_value("gatling_thermostat", aspect_rank) * 100.0))
		if overheated:
			_thermostat_label.text = "恒温芯 · 过热冷却 (%d%%)" % pct
			_thermostat_label.add_theme_color_override("font_color", Color("cc6060"))
		elif in_zone:
			_thermostat_label.text = "恒温芯 · 黄金温区锁定 (%d%%) · 免弹 / 射速 +%d%%" % [pct, bonus_pct]
			_thermostat_label.add_theme_color_override("font_color", Color("e5d09b"))
		else:
			_thermostat_label.text = "恒温芯 · 温控 %d%%（黄金温区 45%–75%）" % pct
			_thermostat_label.add_theme_color_override("font_color", Color("b6bcc9"))
	if is_instance_valid(_thermostat_panel):
		var sb := _thermostat_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null:
			sb.border_color = Color("c2a36e") if in_zone else (Color("a83c3e") if overheated else Color("2a3242"))


func _exit_tree() -> void:
	if Events.projectile_registered.is_connected(_on_projectile_registered):
		Events.projectile_registered.disconnect(_on_projectile_registered)
	if is_instance_valid(_bound_boons):
		if _bound_boons.pulse_casted.is_connected(_on_pulse_casted):
			_bound_boons.pulse_casted.disconnect(_on_pulse_casted)
		if _bound_boons.pulse_landed.is_connected(_on_pulse_landed):
			_bound_boons.pulse_landed.disconnect(_on_pulse_landed)
	_clear_all_judgment_marks()
	_restore_all_slowed_projectiles()
	if is_instance_valid(active_tower):
		active_tower.queue_free()
