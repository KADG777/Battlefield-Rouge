class_name FlawlessDoppelganger
extends Enemy
signal defeated
signal shell_broken(reason: StringName)
signal shattered_crown_awakened
signal shattered_crown_started
signal crown_shard_broken(remaining: int)
signal crown_collapsed
signal echo_cast(echo_kind: int)
enum Move { GUN, DASH_BLADE, GUARD }
enum Phase { WAIT, WINDUP, FIRING, DASHING, GUARD, RECOVER, EXPOSED }
enum CrownStage { STANDARD, P3_AWAKENING, P3_SHATTERED_CROWN }
enum EchoKind { SLOTH_STASIS, FEAR_PRISM_BEAM, WRATH_FISSURE, SORROW_TIDE_RING }
const BASE_HEALTH := 18000.0
const P3_HEALTH_RATIO := 0.55
const P3_AWAKENING_DURATION := 1.75
const P3_SHARD_COUNT := 3
const P3_SHARD_ORBIT_RADIUS := 2.45
const P3_SHARD_REFORM_COOLDOWN := 14.0
const P3_ECHO_INTERVAL := 4.2
const P3_COLLAPSE_EXPOSE := 2.4
const P3_VERDICT_DAMAGE := 20.0
const P3_VERDICT_SPEED := 22.0
const P3_BEAM_DAMAGE := 22.0
const P3_BEAM_RANGE := 34.0
const GUN_DAMAGE := 14.0
const GUN_BULLET_SPEED := 42.0
const PREDICTIVE_LEAD_MAX := 0.38
const SLASH_DAMAGE := 28.0
const CRESCENT_DAMAGE := 16.0
const RIPOSTE_DAMAGE := 18.0
## Below this fraction the shell drops its readable cadence for the last stand.
const HIGH_PRESSURE := 0.55
const HIGH_PRESSURE_CLOCK := 1.30
const RECOVER_WINDOW := 0.52
const HIGH_PRESSURE_RECOVER := 0.36
const WAIT_GAP := 0.16
const HIGH_PRESSURE_WAIT := 0.10
const FAR_RANGE := 24.0
const GUARD_RANGE := 24.0
const STRAFE_RANGE := 8.5
const CLOSE_PURSUIT_RANGE := 10.5
const CLOSE_RANGE := 4.0
const STRAFE_ANGLE := 1.1
const STRAFE_FLIP := 1.4
const DASH_SPEED := 28.0
const DASH_MAX_TIME := 0.42
const DASH_ZIGZAG_MIN_RANGE := 11.0
const DASH_ZIGZAG_SEGMENT_TIME := 0.16
const DASH_ZIGZAG_ANGLE_DEG := 38.0
const REACTIVE_GUARD_COOLDOWN := 5.0
const MAX_PHANTOMS_P2 := 1
const MAX_PHANTOMS_P3 := 2
const PHANTOM_RESPAWN_COOLDOWN := 12.0
const PHANTOM_INITIAL_DELAY := 0.65
const PHANTOM_P3_STAGGER := 0.85
const BLADE_CLOSE_RANGE := 3.5
const BLADE_STOP_DISTANCE := 1.0
const BLADE_BACKSTEP := 1.2
const BLADE_BACKSTEP_TIME := 0.18
const EVADE_COOLDOWN := 4.5
const EVADE_TIME := 0.20
const EVADE_SPEED := 18.0
const CRESCENT_SPEED := 24.0
const CRESCENT_RANGE := 14.0
const RIPOSTE_SPEED := 38.0
const RIPOSTE_RANGE := 40.0
const GUN_TINT := Color(0.9,0.97,1.0)
const CRESCENT_TINT := Color(0.85,0.96,1.0)
const PLATINUM := Color(0.93,0.97,1.0)
var visual: FlawlessVisual
var realm_damage_scale := 1.0
var extreme_measures_rank := 0
var extreme_measures_active := false
var crown_stage := CrownStage.STANDARD
var p3_awakening_left := 0.0
var crown_shards: Array[CrownPrismShard] = []
var crown_shards_broken := 0
var crown_collapses := 0
var parried_verdicts := 0
var echoes_cast := 0
var last_echo_kind := -1
var _echo_cursor := 0
var _echo_cooldown := 1.4
var _shard_reform_left := -1.0
var _shard_orbit_angle := 0.0
var _beam_visual_left := 0.0
var combat_active := false
var phase := Phase.WAIT
var move_kind := Move.GUN
var phase_left := 0.8
var locked_direction := Vector3.FORWARD
var locked_point := Vector3.ZERO
var resonance_left := 0.0
var resonance_scale := 1.0
var shots := 0
var slashes := 0
var crescents := 0
var ripostes := 0
var wall_breaks := 0
var guard_blocks := 0
var guard_hits_taken := 0
var critical_weak_hits := 0
var zigzag_dashes_performed := 0
var predictive_shots_fired := 0
var last_predicted_aim_point := Vector3.ZERO
var phantoms_spawned := 0
var _burst_left := 0
var _shot_left := 0.0
var _cycles := 0
var _chained := false
var _force_move := false
var _evade_cooldown := 0.0
var _evade_left := 0.0
var _evade_direction := Vector3.ZERO
var _reactive_guard_cooldown := 0.0
var _zigzag_feint_left := 0.0
var _zigzag_feint_dir := Vector3.ZERO
var _zigzag_pending_lunge := false
var _orbit_sign := 1.0
var _orbit_flip_left := 0.0
var _backstep_left := 0.0
var _backstep_direction := Vector3.ZERO
var _fragment_motion := false
var _owned: Array[WeakRef] = []
var _phantoms: Array[FlawlessPhantom] = []
var _phantom_cooldown := PHANTOM_INITIAL_DELAY
func _enter_tree() -> void:
	is_boss = true
	collision_layer = CollisionLayers.ENEMIES
	collision_mask = CollisionLayers.WORLD | CollisionLayers.ACTORS
func _ready() -> void:
	visual = $Model as FlawlessVisual
	health.max_health = BASE_HEALTH
	health.health = BASE_HEALTH
	health.headshot_multiplier = 1.5
	run_speed = 8.6
	health.before_damage.connect(_before_damage)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	health.lethal_guard = Callable(self, "_on_lethal_guard")
	_hitbox_rids.append(get_rid())
	for box in find_children("*","Hitbox",true,false):
		_hitbox_rids.append((box as Hitbox).get_rid())
	set_combat_active(false)
	if extreme_measures_rank > 0:
		apply_extreme_measures(extreme_measures_rank)
	Events.enemy_registered.emit(self)


func apply_extreme_measures(rank: int) -> void:
	extreme_measures_rank = clampi(rank, 0, EdictCatalog.max_rank("h7"))
	extreme_measures_active = EdictCatalog.is_boss_extreme_active("pride", extreme_measures_rank)


func is_extreme_p3_enabled() -> bool:
	return extreme_measures_active


func p3_max_health() -> float:
	return roundf(health.max_health * P3_HEALTH_RATIO)


func active_crown_shards() -> int:
	var count := 0
	for shard in crown_shards:
		if is_instance_valid(shard) and not shard.broken:
			count += 1
	return count


func p3_damage_reduction() -> float:
	if crown_stage != CrownStage.P3_SHATTERED_CROWN:
		return 0.0
	return minf(0.60, float(active_crown_shards()) * 0.25)
func set_combat_active(value: bool) -> void:
	combat_active = value
	for box in find_children("*","Hitbox",true,false):
		(box as Hitbox).collision_layer = CollisionLayers.HITBOXES if value else 0
	if value:
		visual.set_print_progress(1)
func setup(value: CharacterBody3D,covers: Array[CoverPoint],board: FiringPositionBoard = null) -> void:
	super.setup(value,covers,board)
	state = State.CHASE
func tempo_multiplier() -> float:
	return resonance_scale if resonance_left > 0 else 1.0
func receive_slumber_resonance(duration: float,scale_value: float) -> void:
	if state == State.DEAD or not combat_active or crown_stage == CrownStage.P3_AWAKENING:
		return
	resonance_left = maxf(resonance_left,duration)
	resonance_scale = clampf(scale_value,0.05,1.0)
	_expose(1.0,&"slumber")
func apply_impact(_direction: Vector3,_force: float,_stagger: float) -> void:
	pass # Ordinary weapons never push this perfect shell; the shard has its own path.
func apply_fragment_impact(direction: Vector3,force: float,stagger: float) -> void:
	super.apply_fragment_impact(direction,force,stagger)
	_fragment_motion = _impact_left > 0
func _physics_process(delta: float) -> void:
	if not combat_active or state == State.DEAD or boon_stunned or boon_time_scale <= 0:
		return
	delta *= boon_time_scale
	resonance_left = maxf(0,resonance_left-delta)
	delta *= tempo_multiplier()
	if not is_on_floor():
		velocity.y -= gravity*delta
	if not is_instance_valid(target):
		return
	if crown_stage == CrownStage.P3_AWAKENING:
		_tick_p3_awakening(delta)
		return
	if crown_stage == CrownStage.P3_SHATTERED_CROWN:
		_tick_p3_systems(delta)
	_tick_phantoms(delta)
	_evade_cooldown = maxf(0,_evade_cooldown-delta)
	_reactive_guard_cooldown = maxf(0.0, _reactive_guard_cooldown - delta)
	if _impact_left > 0:
		_impact_left -= delta
		velocity.x = _impact_velocity.x
		velocity.z = _impact_velocity.z
		_impact_velocity = _impact_velocity.move_toward(Vector3.ZERO,IMPACT_DECAY*delta)
		_move_timed()
		if _fragment_motion:
			for i in get_slide_collision_count():
				var contact := get_slide_collision(i)
				var wall := contact.get_collider() as CollisionObject3D
				if wall != null and wall.collision_layer & CollisionLayers.WORLD and absf(contact.get_normal().y) < 0.5:
					if wall.has_method("fracture"):
						wall.call("fracture",contact.get_position(),contact.get_normal())
					wall_breaks += 1
					_fragment_motion = false
					_impact_left = 0
					_expose(1.6,&"spite_wall")
					break
		return
	if _evade_left > 0:
		# The phase clock holds so the counterattack starts after the slide.
		_evade_left -= delta
		velocity.x = _evade_direction.x*EVADE_SPEED
		velocity.z = _evade_direction.z*EVADE_SPEED
		visual.play_motion("run")
		if _evade_left <= 0:
			visual.play_motion("Aim" if move_kind == Move.GUN else "idle")
		_move_timed()
		return
	_fragment_motion = false
	var flat := (target.global_position-global_position)*Vector3(1,0,1)
	var clock_scale := boon_attack_scale if phase == Phase.EXPOSED else effective_attack_scale()*(HIGH_PRESSURE_CLOCK if _high_pressure() else 1.0)
	if not (phase == Phase.DASHING and _zigzag_feint_left > 0.0):
		phase_left -= delta*clock_scale
	visual.set_guard(phase == Phase.GUARD)
	if phase != Phase.DASHING:
		_face(flat,delta*2)
	if phase == Phase.WAIT:
		_strafe(flat,delta)
		if phase_left <= 0:
			_chained = false
			var next := move_kind if _force_move else _choose_move()
			_force_move = false
			begin_move(next)
	elif phase == Phase.WINDUP:
		if _backstep_left > 0:
			_backstep_left -= delta
			velocity.x = _backstep_direction.x*run_speed
			velocity.z = _backstep_direction.z*run_speed
			visual.play_motion("run")
		else:
			_stop()
		if phase_left <= 0:
			if move_kind == Move.GUN:
				phase = Phase.FIRING
				_burst_left = 4
				_shot_left = 0
			elif move_kind == Move.DASH_BLADE:
				_begin_dash_lunge()
			else:
				phase = Phase.GUARD
				phase_left = 1.0
				guard_hits_taken = 0
	elif phase == Phase.FIRING:
		_stop()
		_shot_left -= delta
		if _shot_left <= 0 and _burst_left > 0:
			if _burst_left < 4:
				var use_lead := (_burst_left == 3 or _burst_left == 1)
				locked_point = _aim_point(use_lead)
			_fire()
			if _burst_left == 1 and _high_pressure():
				_fire_pair()
			_burst_left -= 1
			_shot_left = 0.13
		if _burst_left == 0:
			if _high_pressure() and not _chained and move_kind == Move.GUN:
				_chained = true
				begin_move(Move.DASH_BLADE)
			else:
				_recover()
	elif phase == Phase.DASHING:
		if _zigzag_feint_left > 0.0:
			_zigzag_feint_left -= delta * clock_scale
			velocity.x = _zigzag_feint_dir.x * DASH_SPEED
			velocity.z = _zigzag_feint_dir.z * DASH_SPEED
			_face(_zigzag_feint_dir, delta * 6.0)
			if _zigzag_feint_left <= 0.0 and _zigzag_pending_lunge:
				_zigzag_pending_lunge = false
				zigzag_dashes_performed += 1
				locked_point = target.global_position + Vector3.UP
				var to_target := (target.global_position - global_position) * Vector3(1.0, 0.0, 1.0)
				locked_direction = to_target.normalized() if to_target.length_squared() > 0.0001 else Vector3.FORWARD
				_face(locked_direction, 1.0)
				phase_left = _dash_time()
				EnemyVfxStyle.spawn_ground_ripple(
					get_parent(), global_position, 2.35, 2,
					Color(0.98, 0.84, 0.46), Color(1.0, 0.98, 0.92), Color(0.06, 0.04, 0.10), 0.42
				)
		else:
			velocity.x = locked_direction.x*DASH_SPEED
			velocity.z = locked_direction.z*DASH_SPEED
			if phase_left <= 0:
				visual.set_dash_trails(false)
				_slash()
				_recover()
	elif phase == Phase.GUARD:
		_stop()
		if phase_left <= 0:
			_recover()
	else:
		_stop()
		if phase_left <= 0:
			_cycles += 1
			phase = Phase.WAIT
			phase_left = HIGH_PRESSURE_WAIT if _high_pressure() else WAIT_GAP
	_move_timed()
func _move_timed() -> void:
	var unscaled := velocity
	velocity *= tempo_multiplier()
	_boon_move_and_slide()
	if tempo_multiplier() > 0:
		velocity /= tempo_multiplier()
	velocity.y = minf(velocity.y,unscaled.y) if is_on_floor() else velocity.y
func _strafe(flat: Vector3,delta: float) -> void:
	_orbit_flip_left -= delta
	if _orbit_flip_left <= 0:
		_orbit_sign = -_orbit_sign
		_orbit_flip_left = STRAFE_FLIP
	var distance := flat.length()
	var direction := flat.normalized() if distance > 0.001 else Vector3.FORWARD
	var has_phantoms := not living_phantoms().is_empty()
	if has_phantoms:
		if distance > CLOSE_PURSUIT_RANGE:
			direction = direction.rotated(Vector3.UP, _orbit_sign * 0.48)
		elif distance > CLOSE_RANGE:
			direction = direction.rotated(Vector3.UP, _orbit_sign * STRAFE_ANGLE)
		else:
			direction = (direction.cross(Vector3.UP) * _orbit_sign - direction).normalized()
	else:
		if distance > STRAFE_RANGE:
			pass
		elif distance > CLOSE_RANGE:
			direction = direction.rotated(Vector3.UP,_orbit_sign*STRAFE_ANGLE)
		else:
			direction = (direction.cross(Vector3.UP)*_orbit_sign-direction).normalized()
	velocity.x = direction.x*run_speed
	velocity.z = direction.z*run_speed
	visual.play_motion("run")
func _choose_move() -> int:
	var dist := global_position.distance_to(target.global_position)
	var has_phantoms := not living_phantoms().is_empty()
	if has_phantoms:
		var pincer_opts: Array[int] = [Move.GUN, Move.GUN, Move.DASH_BLADE]
		if dist <= GUARD_RANGE:
			pincer_opts.append(Move.GUARD)
		return pincer_opts[_cycles % pincer_opts.size()]
	var options: Array[int] = [Move.DASH_BLADE, Move.GUN]
	if dist <= DASH_ZIGZAG_MIN_RANGE:
		options = [Move.GUN, Move.DASH_BLADE]
	if dist <= GUARD_RANGE:
		options.append(Move.GUARD)
	var pick: int = options[_cycles%options.size()]
	if pick == move_kind:
		pick = options[(_cycles+1)%options.size()]
	return pick
func _begin_dash_lunge() -> void:
	phase = Phase.DASHING
	_zigzag_feint_left = 0.0
	_zigzag_pending_lunge = false
	var flat := (target.global_position - global_position) * Vector3(1.0, 0.0, 1.0)
	var flat_dist := flat.length()
	var to_target := flat / flat_dist if flat_dist > 0.001 else locked_direction
	if flat_dist > DASH_ZIGZAG_MIN_RANGE:
		_orbit_sign = -_orbit_sign
		var angle := deg_to_rad(DASH_ZIGZAG_ANGLE_DEG) * _orbit_sign
		var feint := to_target.rotated(Vector3.UP, angle)
		var feint_dist := DASH_SPEED * DASH_ZIGZAG_SEGMENT_TIME
		if not _step_clear(feint, feint_dist):
			feint = to_target.rotated(Vector3.UP, -angle)
			if not _step_clear(feint, feint_dist):
				feint = to_target
		_zigzag_feint_dir = feint.normalized()
		_zigzag_feint_left = DASH_ZIGZAG_SEGMENT_TIME
		_zigzag_pending_lunge = true
		EnemyVfxStyle.spawn_ground_ripple(
			get_parent(), global_position, 2.2, 2,
			Color(0.95, 0.82, 0.48), Color(1.0, 0.98, 0.92), Color(0.06, 0.04, 0.10), 0.42
		)
	else:
		EnemyVfxStyle.spawn_ground_ripple(
			get_parent(), global_position, 1.8, 2,
			Color(0.95, 0.82, 0.48), Color(1.0, 0.98, 0.92), Color(0.06, 0.04, 0.10), 0.34
		)
	phase_left = _dash_time()
	visual.set_dash_trails(true)
	visual.play_motion("run")
func _aim_point(predictive: bool) -> Vector3:
	var target_pos := target.global_position + Vector3.UP
	if not predictive:
		return target_pos
	var target_vel := target.velocity if "velocity" in target else Vector3.ZERO
	var bullet_speed := GUN_BULLET_SPEED * effective_projectile_speed_scale()
	var dist := _muzzle().distance_to(target_pos)
	var lead_time := clampf(dist / maxf(bullet_speed, 1.0), 0.0, PREDICTIVE_LEAD_MAX)
	var led := target_pos + target_vel * lead_time
	if target_vel.length_squared() > 0.06:
		predictive_shots_fired += 1
	last_predicted_aim_point = led
	return led
func _dash_time() -> float:
	var gap := maxf(global_position.distance_to(target.global_position)-BLADE_STOP_DISTANCE,0.3)
	var clock := effective_attack_scale()*(HIGH_PRESSURE_CLOCK if _high_pressure() else 1.0)
	return clampf(gap/DASH_SPEED,0.10,DASH_MAX_TIME)*clock
func begin_move(kind: int) -> void:
	if state == State.DEAD or not combat_active or not is_instance_valid(target):
		return
	move_kind = kind
	locked_point = target.global_position+Vector3.UP
	locked_direction = ((target.global_position-global_position)*Vector3(1,0,1)).normalized()
	_backstep_left = 0
	if kind == Move.DASH_BLADE and global_position.distance_to(target.global_position) < BLADE_CLOSE_RANGE and _step_clear(-locked_direction,BLADE_BACKSTEP):
		_backstep_direction = -locked_direction
		_backstep_left = BLADE_BACKSTEP_TIME
	phase = Phase.WINDUP
	phase_left = (0.55 if kind == Move.DASH_BLADE else 0.45)*boon_windup_scale
	visual.play_motion("Aim" if kind == Move.GUN else "idle")
func _fire() -> void:
	_spawn_round((locked_point-_muzzle()).normalized(),GUN_DAMAGE,GUN_BULLET_SPEED,40,GUN_TINT)
	shots += 1
func _fire_pair() -> void:
	var aim := (locked_point-_muzzle()).normalized()
	for angle in [-0.14,0.14]:
		_spawn_round(aim.rotated(Vector3.UP,angle),GUN_DAMAGE,GUN_BULLET_SPEED,40,GUN_TINT)
		shots += 1
func _riposte() -> void:
	if not combat_active or state == State.DEAD or boon_stunned or not _has_live_target():
		return
	_spawn_round(((target.global_position+Vector3.UP)-_muzzle()).normalized(),RIPOSTE_DAMAGE,RIPOSTE_SPEED,RIPOSTE_RANGE,PLATINUM)
	ripostes += 1
	guard_hits_taken = 0
	_force_move = true
	move_kind = Move.DASH_BLADE
	phase = Phase.WAIT
	phase_left = HIGH_PRESSURE_WAIT if _high_pressure() else WAIT_GAP
	visual.set_guard(false)
func _has_live_target() -> bool:
	if not is_instance_valid(target):
		return false
	var hp := target.get_node_or_null("Health") as Health
	return hp == null or not hp.is_dead()
func _spawn_round(direction: Vector3,damage: float,speed: float,range_limit: float,tint: Color,crescent := false) -> FlawlessBullet:
	var bullet := FlawlessBullet.new()
	bullet.source = self
	bullet.damage = damage * maxf(0.1, realm_damage_scale)
	bullet.speed = speed * effective_projectile_speed_scale()
	bullet.set_meta("edict_speed_scaled", true)
	bullet.max_distance = range_limit
	bullet.tint = tint
	bullet.crescent = crescent
	bullet.exclude = _projectile_exclusions()
	get_parent().add_child(bullet)
	var origin := _muzzle()
	bullet.global_position = origin
	bullet.look_at(origin+direction,Vector3.UP if absf(direction.y) < 0.99 else Vector3.FORWARD)
	_owned.append(weakref(bullet))
	Events.projectile_registered.emit(bullet)
	return bullet
func _muzzle() -> Vector3:
	return global_position+Vector3.UP*1.6
func _slash() -> void:
	slashes += 1
	visual.play_motion("punch")
	var flat := (target.global_position-global_position)*Vector3(1,0,1)
	var toward := ((locked_point-global_position)*Vector3(1,0,1)).normalized()
	if flat.length() < 3.0 and flat.normalized().dot(toward) > 0.35 and _line_clear(target.global_position+Vector3.UP):
		var hp := target.get_node("Health") as Health
		var dealt := hp.apply_damage(SLASH_DAMAGE * maxf(0.1, realm_damage_scale),Hitbox.BodyPart.BODY,self,{"tag":&"aurora_slash"})
		if dealt > 0 and target.has_method("apply_external_impulse"):
			target.call("apply_external_impulse",flat.normalized(),8.0,0.18)
	var direction := Vector3(locked_direction.x,0,locked_direction.z)
	if direction.length_squared() < 0.0001:
		direction = Vector3.BACK
	crescents += 1
	_spawn_round(direction.normalized(),CRESCENT_DAMAGE,CRESCENT_SPEED,CRESCENT_RANGE,CRESCENT_TINT,true)
func _recover() -> void:
	phase = Phase.RECOVER
	phase_left = HIGH_PRESSURE_RECOVER if _high_pressure() else RECOVER_WINDOW
	_zigzag_feint_left = 0.0
	_zigzag_pending_lunge = false
	visual.set_guard(false)
	visual.set_dash_trails(false)
	guard_hits_taken = 0
func _high_pressure() -> bool:
	return crown_stage == CrownStage.P3_SHATTERED_CROWN or health.health + 0.001 < health.max_health*HIGH_PRESSURE
func _expose(duration: float,reason: StringName) -> void:
	phase = Phase.EXPOSED
	phase_left = duration
	_zigzag_feint_left = 0.0
	_zigzag_pending_lunge = false
	visual.set_guard(false)
	visual.set_dash_trails(false)
	guard_hits_taken = 0
	_force_move = false
	shell_broken.emit(reason)
func _projectile_exclusions() -> Array[RID]:
	var ex: Array[RID] = _hitbox_rids.duplicate()
	for shard in crown_shards:
		if is_instance_valid(shard) and not shard.broken and is_instance_valid(shard.hitbox):
			ex.append(shard.hitbox.get_rid())
	for phantom in living_phantoms():
		for rid in phantom.get_hitbox_rids():
			if not ex.has(rid):
				ex.append(rid)
	return ex


func _before_damage(ctx: Dictionary) -> void:
	if not combat_active or crown_stage == CrownStage.P3_AWAKENING:
		ctx.cancelled = true
		return
	var is_parried := crown_stage == CrownStage.P3_SHATTERED_CROWN \
		and (bool(ctx.get("parried_verdict", false)) or bool(ctx.get("parried_pride_bolt", false)))
	if is_parried:
		parried_verdicts += 1
		ctx.damage *= 1.5
		shatter_one_crown_shard(&"parry")
		if phase != Phase.EXPOSED:
			_expose(1.35, &"parried_verdict")
		if phase in [Phase.EXPOSED, Phase.RECOVER] and bool(ctx.get("critical", false)):
			ctx.damage *= 1.5
			critical_weak_hits += 1
		return
	if phase == Phase.GUARD:
		if boon_stunned or state == State.DEAD:
			return
		ctx.cancelled = true
		guard_blocks += 1
		if ctx.get("tag") == &"gun":
			guard_hits_taken += 1
			if guard_hits_taken >= 2 and _has_live_target():
				_riposte()
	else:
		if crown_stage == CrownStage.P3_SHATTERED_CROWN and not bool(ctx.get("true_damage", false)) and phase != Phase.EXPOSED:
			var dr := p3_damage_reduction()
			if dr > 0.0:
				ctx.damage *= (1.0 - dr)
		if phase in [Phase.EXPOSED,Phase.RECOVER] and bool(ctx.get("critical",false)):
			ctx.damage *= 1.5
			critical_weak_hits += 1


func _on_lethal_guard(_ctx: Dictionary) -> float:
	if crown_stage != CrownStage.STANDARD or not is_extreme_p3_enabled() or not combat_active:
		return 0.0
	crown_stage = CrownStage.P3_AWAKENING
	p3_awakening_left = P3_AWAKENING_DURATION
	phase = Phase.WAIT
	phase_left = P3_AWAKENING_DURATION
	_burst_left = 0
	_force_move = false
	_evade_left = 0.0
	_backstep_left = 0.0
	_zigzag_feint_left = 0.0
	_zigzag_pending_lunge = false
	_impact_left = 0.0
	_fragment_motion = false
	_stop()
	_clear_bullets()
	_clear_phantoms()
	visual.set_guard(false)
	visual.set_dash_trails(false)
	visual.set_shattered_crown_mode(true, 0.25)
	visual.play_motion("idle")
	shattered_crown_awakened.emit()
	return p3_max_health()


func _tick_p3_awakening(delta: float) -> void:
	_stop()
	var flat := (target.global_position - global_position) * Vector3(1, 0, 1)
	_face(flat, delta * 3.0)
	p3_awakening_left = maxf(0.0, p3_awakening_left - delta)
	var progress := clampf(1.0 - p3_awakening_left / P3_AWAKENING_DURATION, 0.0, 1.0)
	visual.set_shattered_crown_mode(true, 0.25 + progress * 0.75)
	_move_timed()
	if p3_awakening_left <= 0.0:
		_begin_shattered_crown_phase()


func _begin_shattered_crown_phase() -> void:
	if crown_stage == CrownStage.P3_SHATTERED_CROWN:
		return
	crown_stage = CrownStage.P3_SHATTERED_CROWN
	visual.set_shattered_crown_mode(true, 1.0)
	_spawn_crown_shards(P3_SHARD_COUNT)
	_echo_cooldown = 1.4
	_shard_reform_left = -1.0
	_phantom_cooldown = minf(_phantom_cooldown, PHANTOM_INITIAL_DELAY)
	phase = Phase.WAIT
	phase_left = 0.25
	shattered_crown_started.emit()


func _spawn_crown_shards(count: int) -> void:
	_clear_crown_shards()
	var parent_node := get_parent()
	if parent_node == null:
		return
	for i in count:
		var shard := CrownPrismShard.new()
		shard.name = "CrownPrismShard_%d" % i
		shard.orbit_index = i
		shard.shattered.connect(_on_crown_shard_shattered)
		parent_node.add_child(shard)
		crown_shards.append(shard)
	_update_crown_shards(0.0)


func _update_crown_shards(delta: float) -> void:
	_shard_orbit_angle += delta * 1.15
	var anchor := visual.crown_anchor.global_position if is_instance_valid(visual) and is_instance_valid(visual.crown_anchor) else global_position + Vector3.UP * 2.15
	var live: Array[CrownPrismShard] = []
	for shard in crown_shards:
		if is_instance_valid(shard) and not shard.broken:
			live.append(shard)
	var total := maxi(live.size(), 1)
	for i in live.size():
		var shard := live[i]
		var angle := _shard_orbit_angle + TAU * float(i) / float(total)
		var height := 2.05 + sin(_shard_orbit_angle * 2.0 + float(i) * 1.7) * 0.22
		shard.global_position = global_position + Vector3(cos(angle) * P3_SHARD_ORBIT_RADIUS, height, sin(angle) * P3_SHARD_ORBIT_RADIUS)
		shard.update_tether(anchor)


func _tick_p3_systems(delta: float) -> void:
	_update_crown_shards(delta)
	if _beam_visual_left > 0.0:
		_beam_visual_left -= delta
		if _beam_visual_left <= 0.0 and is_instance_valid(visual):
			visual.set_echo_beam(Vector3.ZERO, Vector3.FORWARD, 0.0, Color.WHITE, false)
	if _shard_reform_left > 0.0:
		_shard_reform_left -= delta
		if _shard_reform_left <= 0.0 and active_crown_shards() == 0:
			_shard_reform_left = -1.0
			_spawn_crown_shards(2)
	if _has_live_target() and phase != Phase.EXPOSED:
		_echo_cooldown -= delta
		if _echo_cooldown <= 0.0 and phase in [Phase.WAIT, Phase.RECOVER]:
			trigger_next_echo()
			_echo_cooldown = P3_ECHO_INTERVAL


func shatter_one_crown_shard(reason: StringName = &"parry") -> bool:
	for shard in crown_shards:
		if is_instance_valid(shard) and not shard.broken:
			shard.shatter(reason)
			return true
	return false


func _on_crown_shard_shattered(_shard: CrownPrismShard, _reason: StringName) -> void:
	crown_shards_broken += 1
	var remaining := active_crown_shards()
	crown_shard_broken.emit(remaining)
	if remaining == 0 and crown_stage == CrownStage.P3_SHATTERED_CROWN and not health.is_dead():
		crown_collapses += 1
		_shard_reform_left = P3_SHARD_REFORM_COOLDOWN
		_expose(P3_COLLAPSE_EXPOSE, &"shattered_crown")
		crown_collapsed.emit()


func trigger_next_echo() -> int:
	if not _has_live_target() or state == State.DEAD:
		return -1
	var kind := _echo_cursor % 4
	_echo_cursor += 1
	last_echo_kind = kind
	echoes_cast += 1
	var aim_pos := target.global_position + Vector3.UP * 1.05
	var origin := _muzzle()
	var to_target := (aim_pos - origin).normalized()
	if to_target.length_squared() < 0.0001:
		to_target = Vector3.FORWARD
	match kind:
		EchoKind.SLOTH_STASIS:
			var tint: Color = EdictCatalog.BOSS_SLOT_ACCENTS["sloth"]
			for i in 8:
				var angle := TAU * float(i) / 8.0
				var dir := Vector3(cos(angle), 0.0, sin(angle))
				_spawn_round(dir, 14.0, 15.0, 26.0, tint, false)
		EchoKind.FEAR_PRISM_BEAM:
			var tint: Color = EdictCatalog.BOSS_SLOT_ACCENTS["fear"]
			var ray := PhysicsRayQueryParameters3D.create(origin, origin + to_target * P3_BEAM_RANGE, CollisionLayers.WORLD | CollisionLayers.HITBOXES | CollisionLayers.DECOY_HITBOXES, _projectile_exclusions())
			var hit := get_world_3d().direct_space_state.intersect_ray(ray)
			var dist := P3_BEAM_RANGE if hit.is_empty() else origin.distance_to(hit.position)
			if is_instance_valid(visual):
				visual.set_echo_beam(origin, to_target, dist, tint.lerp(PLATINUM, 0.35), true)
			_beam_visual_left = 0.55
			if not hit.is_empty() and hit.collider is Hitbox:
				(hit.collider as Hitbox).apply_hit_at(P3_BEAM_DAMAGE * maxf(0.1, realm_damage_scale), self, hit.position, to_target, false, {"tag": &"pride_echo_beam"})
			var verdict := _spawn_round(to_target, P3_VERDICT_DAMAGE, P3_VERDICT_SPEED, 38.0, Color("e8dcc4"), true)
			verdict.is_verdict_bolt = true
		EchoKind.WRATH_FISSURE:
			var tint: Color = EdictCatalog.BOSS_SLOT_ACCENTS["wrath"]
			var flat_dir := Vector3(to_target.x, 0.0, to_target.z).normalized()
			if flat_dir.length_squared() < 0.0001:
				flat_dir = Vector3.BACK
			for angle in [-0.28, 0.0, 0.28]:
				_spawn_round(flat_dir.rotated(Vector3.UP, angle), CRESCENT_DAMAGE * 1.15, CRESCENT_SPEED, 22.0, tint, true)
		EchoKind.SORROW_TIDE_RING:
			var tint: Color = EdictCatalog.BOSS_SLOT_ACCENTS["sorrow"]
			for i in 10:
				var angle := TAU * float(i) / 10.0 + float(_echo_cursor) * 0.2
				var dir := Vector3(cos(angle), 0.0, sin(angle))
				_spawn_round(dir, 13.0, 17.5, 28.0, tint, false)
	echo_cast.emit(kind)
	return kind


func max_phantoms() -> int:
	if crown_stage == CrownStage.P3_SHATTERED_CROWN:
		return MAX_PHANTOMS_P3
	if _high_pressure():
		return MAX_PHANTOMS_P2
	return 0


func living_phantoms() -> Array[FlawlessPhantom]:
	var live: Array[FlawlessPhantom] = []
	for p in _phantoms:
		if is_instance_valid(p) and not p.is_queued_for_deletion() and p.state != State.DEAD \
				and (p.health == null or not p.health.is_dead()):
			live.append(p)
	if live.size() != _phantoms.size():
		_phantoms = live
	return live


func spawn_mind_phantom() -> FlawlessPhantom:
	if state == State.DEAD or not combat_active or not is_instance_valid(target):
		return null
	var parent_node := get_parent()
	if parent_node == null:
		return null
	var cap := max_phantoms()
	if cap <= 0 or living_phantoms().size() >= cap:
		return null
	var side_sign := 1.0 if (phantoms_spawned % 2 == 0) else -1.0
	var to_target := (target.global_position - global_position) * Vector3(1.0, 0.0, 1.0)
	if to_target.length_squared() < 0.0001:
		to_target = Vector3.BACK
	var flank_dir := to_target.normalized().cross(Vector3.UP) * side_sign
	var spawn_pos := global_position
	if _step_clear(flank_dir, 3.2):
		spawn_pos += flank_dir * 3.2
	elif _step_clear(-flank_dir, 3.2):
		spawn_pos -= flank_dir * 3.2
	var phantom := FlawlessPhantom.new()
	phantom.name = "FlawlessPhantom_%d" % phantoms_spawned
	phantom.owner_boss = self
	phantom.flank_sign = side_sign
	phantom.realm_damage_scale = realm_damage_scale
	phantom.position = spawn_pos
	parent_node.add_child(phantom)
	phantom.global_position = spawn_pos
	phantom.setup(target, cover_points, _firing_board)
	phantom.phantom_slain.connect(_on_phantom_slain)
	_phantoms.append(phantom)
	phantoms_spawned += 1
	return phantom


func _tick_phantoms(delta: float) -> void:
	var live := living_phantoms()
	var cap := max_phantoms()
	if cap <= 0:
		_phantom_cooldown = PHANTOM_INITIAL_DELAY
		return
	if live.size() >= cap:
		return
	_phantom_cooldown -= delta
	if _phantom_cooldown <= 0.0:
		var spawned := spawn_mind_phantom()
		if spawned != null:
			if living_phantoms().size() < cap:
				_phantom_cooldown = PHANTOM_P3_STAGGER
			else:
				_phantom_cooldown = PHANTOM_RESPAWN_COOLDOWN


func _on_phantom_slain(phantom: FlawlessPhantom) -> void:
	_phantoms.erase(phantom)
	_phantom_cooldown = maxf(_phantom_cooldown, PHANTOM_RESPAWN_COOLDOWN)


func _clear_phantoms() -> void:
	for p in _phantoms:
		if is_instance_valid(p):
			p.dismiss()
	_phantoms.clear()


func _clear_crown_shards() -> void:
	for shard in crown_shards:
		if is_instance_valid(shard):
			shard.queue_free()
	crown_shards.clear()
func _on_damaged(_amount: float,_part: Hitbox.BodyPart,_source: Node) -> void:
	if health.is_dead() or not combat_active or not is_instance_valid(target) or crown_stage == CrownStage.P3_AWAKENING:
		return
	if phase not in [Phase.WAIT,Phase.WINDUP]:
		return
	var context := health.last_damage_context
	if context.get("tag") != &"gun" or bool(context.get("true_damage",false)):
		return
	if _evade_cooldown <= 0.0:
		_mirror_evade()
		return
	var dist := global_position.distance_to(target.global_position)
	if _reactive_guard_cooldown <= 0.0 and dist > DASH_ZIGZAG_MIN_RANGE and dist <= GUARD_RANGE:
		phase = Phase.GUARD
		phase_left = 0.90
		guard_hits_taken = 1
		_reactive_guard_cooldown = REACTIVE_GUARD_COOLDOWN
		_stop()
		visual.set_guard(true)
		visual.set_dash_trails(false)
func _mirror_evade() -> void:
	var aim := (global_position-target.global_position)*Vector3(1,0,1)
	if aim.length_squared() < 0.0001:
		aim = Vector3.BACK
	var lateral := aim.normalized().cross(Vector3.UP)*_orbit_sign
	if not _step_clear(lateral,EVADE_SPEED*EVADE_TIME):
		lateral = -lateral
		if not _step_clear(lateral,EVADE_SPEED*EVADE_TIME):
			return
	_evade_direction = lateral
	_evade_left = EVADE_TIME
	_evade_cooldown = EVADE_COOLDOWN
	phase_left = 0.05
	_stop()
	visual.play_motion("run")
func _step_clear(direction: Vector3,distance: float) -> bool:
	var from := global_position+Vector3.UP
	return _clear_line(from,from+direction*distance)
func _line_clear(point: Vector3) -> bool:
	return _clear_line(global_position+Vector3.UP,point)
func _clear_line(from: Vector3,to: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,CollisionLayers.WORLD)).is_empty()
func _on_died(_source: Node) -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	_stop()
	collision_layer = 0
	for box in find_children("*","Hitbox",true,false):
		(box as Hitbox).collision_layer = 0
	_clear_bullets()
	_clear_crown_shards()
	_clear_phantoms()
	visual.set_dash_trails(false)
	visual.die(global_position+Vector3.UP,Vector3.UP)
	Events.enemy_killed.emit(self)
	defeated.emit()
func _clear_bullets() -> void:
	for ref in _owned:
		var bullet := ref.get_ref() as Node
		if is_instance_valid(bullet):
			bullet.queue_free()
	_owned.clear()
func _exit_tree() -> void:
	_clear_bullets()
	_clear_crown_shards()
	_clear_phantoms()
func set_boon_animation_scale(value: float) -> void:
	if is_instance_valid(visual) and visual.animation != null:
		visual.animation.speed_scale = value*tempo_multiplier()
