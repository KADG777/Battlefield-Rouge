class_name SlothColossus
extends SlothRealmEnemy
## Colossus keeps the Enemy/Health contract and picks one of five authored
## attacks for the range and health it is actually facing. Its identity is
## inertia: it never chases, but it never stops leaning on the player either.
signal realm_defeated(realm_id: int)
signal phase_changed(new_phase: int)
const BASE_HEALTH := 6000.0
const CLOCK_RAY_ORIGIN := Vector3(0.0, 3.34, -1.17)
const PHASE_SHIELD_RATIO := 0.15
const EXTREME_PHASE2_RATIO := 0.75
const EXTREME_PHASE2_TEMPO := 1.32
const RECOVERY_PHASE1 := 1.25
const COOLDOWN_PHASE1 := 1.15
const RECOVERY_PHASE2 := 1.05
const COOLDOWN_PHASE2 := 0.98
const RECOVERY_EXTREME := 0.90
const COOLDOWN_EXTREME := 0.85
const LONG_RANGE_DISTANCE := 14.0
const LETHARGY_COOLDOWN_PHASE1 := 6.5
const LETHARGY_COOLDOWN_PHASE2 := 5.5
const PYLON_THRESHOLDS := [0.70, 0.35]
const PYLON_WAVE_COUNTS := [2, 3]
const MAX_ACTIVE_PYLONS := 3
const PYLON_DR_PER_UNIT := 0.20
const PYLON_DR_CAP := 0.50
## The amber shell trades offence for 55% mitigation that true damage and the
## blade ignore; bullets still add up until the shell cracks.
const HIBERNATION_MITIGATION := 0.45
const HIBERNATION_SHIELD_RATE := 45.0
const HIBERNATION_BREAK_DAMAGE := 180.0
const STAGGER_TIME := 1.2
const HIBERNATION_COOLDOWN := 8.0
const TURN_SCALE := 2.4
const ATTACK_KINDS := 7
var arena: Node3D
var active_attack: SlothColossusAttack
var attacks_started := 0
var last_attack_kind := -1
var recovery_left := 0.0
var defeated_once := false
var boss_phase := 1
var extreme_measures_rank := 0
var extreme_measures_active := false
var extreme_combos_triggered := 0
var hibernating := false
var hibernation_damage := 0.0
var hibernation_cooldown_left := 0.0
var lethargy_cooldown_left := 0.0
var stagger_left := 0.0
var pylons_spawned := 0
var gravity_wells_spawned := 0
var lethargy_collapses_spawned := 0
var _projectiles: Array[SlothRealmProjectile] = []
var _pools: Array[SlothResinPool] = []
var _gravity_wells: Array[SlothGravityWell] = []
var _lethargy_collapses: Array[SlothLethargyCollapse] = []
var _pylons: Array[SlothShieldPylon] = []
var _pylon_waves_triggered: Array[bool] = [false, false]

func _enter_tree() -> void:
	var visual_node := $Model as SlothRealmVisual
	variant = Variant.RETREATER
	visual_node.configure(variant)

func _ready() -> void:
	super._ready()
	is_boss = true
	health.max_health = BASE_HEALTH
	health.health = health.max_health
	health.headshot_multiplier = 1.5
	run_speed = 0.0
	eye_height = 3.8
	cooldown_left = 1.45
	visual.play_motion("CowerIdle")
	health.before_damage.connect(_before_damage)
	health.after_damage.connect(_on_phase_damage)
	# Warm the resin shader once so the first mortar never hitches.
	SlothResinPool.prepare_shader(self)
	if extreme_measures_rank > 0:
		apply_extreme_measures(extreme_measures_rank)


func phase2_threshold() -> float:
	return EXTREME_PHASE2_RATIO if extreme_measures_active else 0.50


func apply_extreme_measures(rank: int) -> void:
	extreme_measures_rank = clampi(rank, 0, EdictCatalog.max_rank("h7"))
	extreme_measures_active = EdictCatalog.is_boss_extreme_active("sloth", extreme_measures_rank)
	if is_instance_valid(visual) and visual.has_method("set_extreme_mode"):
		visual.call("set_extreme_mode", extreme_measures_active)
	if extreme_measures_active and is_instance_valid(health) and not health.is_dead() \
			and boss_phase == 1 and health.health <= health.max_health * phase2_threshold():
		_enter_phase_two()

func setup(p_target: CharacterBody3D, p_cover_points: Array[CoverPoint],
		p_firing_board: FiringPositionBoard = null) -> void:
	super.setup(p_target,p_cover_points,p_firing_board)
	_face(target.global_position-global_position,1.0)

func _physics_process(delta: float) -> void:
	if state == State.DEAD or not is_instance_valid(target):
		return
	if boon_stunned or boon_time_scale <= 0:
		return
	delta *= boon_time_scale
	if target.has_node("Health") and (target.get_node("Health") as Health).is_dead():
		_cancel_colossus_attack()
		return
	if is_instance_valid(active_attack):
		return
	stagger_left = maxf(0,stagger_left-delta*effective_attack_scale())
	hibernation_cooldown_left = maxf(0,hibernation_cooldown_left-delta*effective_attack_scale())
	lethargy_cooldown_left = maxf(0.0, lethargy_cooldown_left - delta)
	# The titan never walks, but it keeps its shoulders square instead of
	# freezing on the facing it spawned with.
	_face(target.global_position-global_position,delta*TURN_SCALE)
	if stagger_left > 0:
		return
	recovery_left = maxf(0,recovery_left-delta*effective_attack_scale())
	cooldown_left = maxf(0,cooldown_left-delta*effective_attack_scale())
	if cooldown_left <= 0 and recovery_left <= 0:
		start_attack(_choose_next_attack())

## Tactical pick over kinds 0..6. No random source: the order only depends on
## the live distance and health, so a replay keeps the same sequence.
## Beyond LONG_RANGE_DISTANCE (14m), immediately opens with Gravity Anchor Well
## + Predictive Heavy Cannon Burst (kind 5) to eliminate passive long-range camping.
## At normal engagement ranges, kind 6 (Lethargy Snare -> Shift-dodge Collapse)
## enters the rotation naturally whenever its Shift-matched cooldown is ready.
func _choose_next_attack() -> int:
	var offset := target.global_position - global_position
	var distance := Vector2(offset.x, offset.z).length()
	var order: Array[int]
	if distance > LONG_RANGE_DISTANCE:
		order = [5, 6, 1, 3, 0, 2]
	elif health.health <= health.max_health * 0.35:
		order = [4, 6, 3, 0, 1, 2, 5]
	elif distance <= 9.0:
		order = [6, 0, 2, 4, 1, 3, 5]
	else:
		order = [6, 2, 3, 1, 0, 4, 5]
	for kind in order:
		if kind == last_attack_kind:
			continue
		if kind == 4 and hibernation_cooldown_left > 0:
			continue
		if kind == 6 and lethargy_cooldown_left > 0.0:
			continue
		return kind
	return 5 if distance > LONG_RANGE_DISTANCE else 0

func clock_ray_origin() -> Vector3:
	return to_global(CLOCK_RAY_ORIGIN)

func start_attack(kind: int) -> bool:
	if state == State.DEAD or not is_instance_valid(target) or is_instance_valid(active_attack):
		return false
	var value := clampi(kind,0,ATTACK_KINDS-1)
	active_attack = SlothColossusAttack.new()
	active_attack.caster = self
	active_attack.target = target
	active_attack.kind = value
	add_child(active_attack)
	attacks_started += 1
	last_attack_kind = value
	visual.set_cast(1 if warnings_enabled else 0)
	return true

func attack_finished() -> void:
	active_attack = null
	if last_attack_kind == 6:
		lethargy_cooldown_left = LETHARGY_COOLDOWN_PHASE2 if boss_phase >= 2 else LETHARGY_COOLDOWN_PHASE1
	if extreme_measures_active and boss_phase >= 2:
		recovery_left = RECOVERY_EXTREME
		cooldown_left = COOLDOWN_EXTREME
	elif boss_phase >= 2:
		recovery_left = RECOVERY_PHASE2
		cooldown_left = COOLDOWN_PHASE2
	else:
		recovery_left = RECOVERY_PHASE1
		cooldown_left = COOLDOWN_PHASE1
	visual.set_cast(0)

func _on_phase_damage(_context: Dictionary) -> void:
	if health.is_dead():
		return
	_check_pylon_thresholds()
	if boss_phase != 1:
		return
	if health.health > health.max_health * phase2_threshold():
		return
	_enter_phase_two()


func _check_pylon_thresholds() -> void:
	if health.is_dead() or get_parent() == null:
		return
	var ratio := health.health / maxf(health.max_health, 1.0)
	for i in PYLON_THRESHOLDS.size():
		if _pylon_waves_triggered[i]:
			continue
		if ratio <= float(PYLON_THRESHOLDS[i]):
			_pylon_waves_triggered[i] = true
			spawn_shield_pylons(int(PYLON_WAVE_COUNTS[i]))


func active_pylon_count() -> int:
	_prune_owned()
	var alive := 0
	for pylon in _pylons:
		if is_instance_valid(pylon) and not pylon.is_destroyed and not pylon.is_queued_for_deletion():
			alive += 1
	return alive


func pylon_damage_reduction() -> float:
	return minf(PYLON_DR_CAP, float(active_pylon_count()) * PYLON_DR_PER_UNIT)


func spawn_shield_pylons(count: int) -> Array[SlothShieldPylon]:
	_prune_owned()
	var spawned: Array[SlothShieldPylon] = []
	var parent := get_parent_node_3d()
	if parent == null or count <= 0:
		return spawned
	var slots := MAX_ACTIVE_PYLONS - active_pylon_count()
	var to_spawn := mini(count, maxi(slots, 0))
	if to_spawn <= 0:
		return spawned
	var forward := Vector3.BACK
	if is_instance_valid(target):
		var flat := target.global_position - global_position
		flat.y = 0.0
		if flat.length_squared() > 0.04:
			forward = flat.normalized()
	var candidate_angles: Array = [-1.02, 1.02, 2.35, -2.35] if to_spawn == 2 else [-1.08, 1.08, 2.35, -2.35]
	var world := get_world_3d()
	for angle_val in candidate_angles:
		if spawned.size() >= to_spawn:
			break
		var dir := forward.rotated(Vector3.UP, float(angle_val))
		var landing := _resolve_pylon_ground(dir, world)
		if _pylon_overlaps_existing(landing):
			continue
		var pylon := SlothShieldPylon.new()
		pylon.name = "SlothShieldPylon_%d" % (pylons_spawned + 1)
		pylon.owner_boss = self
		pylon.target = target
		pylon.damage_scale = realm_damage_scale
		pylon.hp_scale = minf(maxf(realm_hp_scale, 1.0), 2.2)
		pylon.tempo_scale = effective_attack_scale()
		pylon.warnings_enabled = warnings_enabled
		pylon.position = parent.to_local(landing)
		parent.add_child(pylon)
		pylon.destroyed.connect(_on_pylon_destroyed)
		_pylons.append(pylon)
		spawned.append(pylon)
		pylons_spawned += 1
	return spawned


func _pylon_overlaps_existing(point: Vector3) -> bool:
	for existing in _pylons:
		if not is_instance_valid(existing) or existing.is_destroyed or existing.is_queued_for_deletion():
			continue
		var diff := existing.global_position - point
		if Vector2(diff.x, diff.z).length() < 3.0:
			return true
	return false


func _resolve_pylon_ground(direction: Vector3, world: World3D) -> Vector3:
	for radius: float in [11.5, 8.5, 6.0]:
		var probe := global_position + direction * radius
		if world == null:
			return probe
		var query := PhysicsRayQueryParameters3D.create(
			probe + Vector3.UP * 4.5,
			probe - Vector3.UP * 6.0,
			CollisionLayers.WORLD
		)
		var hit := world.direct_space_state.intersect_ray(query)
		if not hit.is_empty() and (hit.normal as Vector3).y >= 0.72:
			return hit.position
	return global_position + direction * 7.5


func _on_pylon_destroyed(_pylon: SlothShieldPylon) -> void:
	_prune_owned()

func _enter_phase_two() -> void:
	if boss_phase >= 2 or health.is_dead():
		return
	boss_phase = 2
	boss_phase_tempo_scale = EXTREME_PHASE2_TEMPO if extreme_measures_active else 1.20
	health.max_shield = roundf(health.max_health*PHASE_SHIELD_RATIO)
	health.shield_points = health.max_shield
	health.shield_regeneration_rate = 0.0
	health.shield_changed.emit(health.shield_points)
	if is_instance_valid(visual) and visual.has_method("set_extreme_pulse"):
		visual.call("set_extreme_pulse", 1.55 if extreme_measures_active else 1.0)
	phase_changed.emit(2)

## Living shield pylons mitigate incoming ordinary damage (20% each, cap 50%).
## The amber shell additionally cuts offence unless it is true damage or the blade.
func _before_damage(context: Dictionary) -> void:
	if context.get("true_damage", false) or context.get("ignore_crystal_shield", false):
		return
	var pylon_dr := pylon_damage_reduction()
	if pylon_dr > 0.0:
		context["damage"] = float(context.get("damage", 0.0)) * (1.0 - pylon_dr)
	if not hibernating:
		return
	if context.get("kind", &"") == &"blade":
		break_shell()
		return
	var damage := float(context.get("damage", 0.0))
	hibernation_damage += damage
	context["damage"] = damage * HIBERNATION_MITIGATION
	if hibernation_damage >= HIBERNATION_BREAK_DAMAGE:
		break_shell()

func hibernation_shield_cap() -> float:
	return roundf(health.max_health*PHASE_SHIELD_RATIO)

func begin_hibernation() -> void:
	hibernating = true
	hibernation_damage = 0.0
	health.max_shield = maxf(health.max_shield,hibernation_shield_cap())

func end_hibernation() -> void:
	hibernating = false
	hibernation_damage = 0.0

func regen_hibernation_shield(delta: float) -> void:
	if not hibernating:
		return
	var cap := hibernation_shield_cap()
	if health.shield_points >= cap:
		return
	health.max_shield = maxf(health.max_shield,cap)
	health.regenerate_shield(minf(HIBERNATION_SHIELD_RATE*delta,cap-health.shield_points))

## A cracked shell leaves the titan slumped open, with no attack of its own.
func break_shell() -> void:
	if not hibernating:
		return
	hibernating = false
	hibernation_damage = 0.0
	stagger_left = STAGGER_TIME
	hibernation_cooldown_left = HIBERNATION_COOLDOWN
	var channel := active_attack
	active_attack = null
	if is_instance_valid(channel):
		channel.cancel()
	visual.set_cast(0)

func register_projectile(shot: SlothRealmProjectile) -> void:
	_prune_owned()
	_projectiles.append(shot)

## Lobs a warning footprint that hardens into a damaging resin pool. Returns
## null when there is no walkable floor under the marked point.
func spawn_resin_pool(at: Vector3) -> SlothResinPool:
	var query := PhysicsRayQueryParameters3D.create(at+Vector3.UP*0.2,
		at-Vector3.UP*3.5,CollisionLayers.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or (hit.normal as Vector3).y < SlothResinPool.MIN_FLOOR_NORMAL:
		return null
	var pool := SlothResinPool.new()
	pool.name = "ColossusResinPool"
	pool.victim = target as Player
	pool.attacker = self
	pool.damage_scale = realm_damage_scale
	pool.visible = warnings_enabled
	var parent := get_parent_node_3d()
	pool.position = parent.to_local(hit.position)
	parent.add_child(pool)
	_prune_owned()
	_pools.append(pool)
	return pool

func spawn_gravity_well(at: Vector3) -> SlothGravityWell:
	var parent := get_parent_node_3d()
	if parent == null:
		return null
	var landing := at
	var world := get_world_3d()
	if world != null:
		var query := PhysicsRayQueryParameters3D.create(
			at + Vector3.UP * 2.5,
			at - Vector3.UP * 5.0,
			CollisionLayers.WORLD
		)
		var hit := world.direct_space_state.intersect_ray(query)
		if not hit.is_empty() and (hit.normal as Vector3).y >= 0.72:
			landing = hit.position
	var well := SlothGravityWell.new()
	well.name = "ColossusGravityWell_%d" % (gravity_wells_spawned + 1)
	well.caster = self
	well.victim = target
	well.damage_scale = realm_damage_scale
	well.warnings_enabled = warnings_enabled
	well.position = parent.to_local(landing)
	parent.add_child(well)
	_prune_owned()
	_gravity_wells.append(well)
	gravity_wells_spawned += 1
	return well


func spawn_lethargy_collapse(at: Vector3) -> SlothLethargyCollapse:
	var parent := get_parent_node_3d()
	if parent == null:
		return null
	var landing := at
	var world := get_world_3d()
	if world != null:
		var query := PhysicsRayQueryParameters3D.create(
			at + Vector3.UP * 2.5,
			at - Vector3.UP * 5.0,
			CollisionLayers.WORLD
		)
		var hit := world.direct_space_state.intersect_ray(query)
		if not hit.is_empty() and (hit.normal as Vector3).y >= 0.72:
			landing = hit.position
	var collapse := SlothLethargyCollapse.new()
	collapse.name = "ColossusLethargyCollapse_%d" % (lethargy_collapses_spawned + 1)
	collapse.caster = self
	collapse.victim = target
	collapse.damage_scale = realm_damage_scale
	collapse.warnings_enabled = warnings_enabled
	collapse.position = parent.to_local(landing)
	parent.add_child(collapse)
	_prune_owned()
	_lethargy_collapses.append(collapse)
	lethargy_collapses_spawned += 1
	return collapse


func _prune_owned() -> void:
	var shots: Array[SlothRealmProjectile] = []
	for shot in _projectiles:
		if is_instance_valid(shot) and not shot.is_queued_for_deletion():
			shots.append(shot)
	_projectiles = shots
	var pools: Array[SlothResinPool] = []
	for pool in _pools:
		if is_instance_valid(pool) and not pool.is_queued_for_deletion():
			pools.append(pool)
	_pools = pools
	var wells: Array[SlothGravityWell] = []
	for well in _gravity_wells:
		if is_instance_valid(well) and not well.is_queued_for_deletion():
			wells.append(well)
	_gravity_wells = wells
	var collapses: Array[SlothLethargyCollapse] = []
	for collapse in _lethargy_collapses:
		if is_instance_valid(collapse) and not collapse.is_queued_for_deletion():
			collapses.append(collapse)
	_lethargy_collapses = collapses
	var live_pylons: Array[SlothShieldPylon] = []
	for pylon in _pylons:
		if is_instance_valid(pylon) and not pylon.is_destroyed and not pylon.is_queued_for_deletion():
			live_pylons.append(pylon)
	_pylons = live_pylons

func _clear_owned() -> void:
	for shot in _projectiles:
		if is_instance_valid(shot):
			shot.queue_free()
	_projectiles.clear()
	for pool in _pools:
		if is_instance_valid(pool):
			pool.queue_free()
	_pools.clear()
	for well in _gravity_wells:
		if is_instance_valid(well):
			well.queue_free()
	_gravity_wells.clear()
	for collapse in _lethargy_collapses:
		if is_instance_valid(collapse):
			collapse.queue_free()
	_lethargy_collapses.clear()
	for pylon in _pylons:
		if is_instance_valid(pylon):
			pylon.destroy_quietly()
	_pylons.clear()

func _on_damaged(amount: float,part: Hitbox.BodyPart,source: Node) -> void:
	super._on_damaged(amount,part,source)
	retreat_left = 0

func apply_impact(_direction: Vector3,_force: float,_stagger: float) -> void:
	# The grounded titan does not slide; hits still damage its exposed crystal.
	pass

func _on_died(source: Node) -> void:
	if defeated_once:
		return
	defeated_once = true
	_cancel_colossus_attack()
	_clear_owned()
	stagger_left = 0.0
	hibernation_cooldown_left = 0.0
	lethargy_cooldown_left = 0.0
	super._on_died(source)
	if is_instance_valid(arena) and arena.has_method("set_deprivation"):
		arena.call("set_deprivation",true)
	realm_defeated.emit(0)

func _cancel_colossus_attack() -> void:
	if is_instance_valid(active_attack):
		active_attack.cancel()
	active_attack = null

func _exit_tree() -> void:
	_cancel_colossus_attack()
	_clear_owned()
	super._exit_tree()
