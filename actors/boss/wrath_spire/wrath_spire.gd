class_name WrathSpire
extends WrathRealmEnemy
## Relentless pressure: it closes distance, retaliates on every hit and turns
## charges into wall-slam shrapnel. Each attack keeps a locked telegraph,
## active period and a gun/blade punish window.
signal realm_defeated(realm_id: int)
signal phase_changed(new_phase: int)
enum Move { VORTEX, FISSURE, SHRAPNEL, VOLLEY, ERUPTION, RAGE_BURST }

const PIERCER_SCENE := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn")
const BASE_HEALTH := 6000.0
const BASE_RUN_SPEED := 5.6
const PHASE2_RUN_SPEED := 7.0
const EXTREME_PHASE2_RATIO := 0.75
const EXTREME_PHASE2_TEMPO := 1.32
const EXTREME_PHASE2_RUN_SPEED := 7.8
const APPROACH_DELAY := 0.25
const RECOVER_PHASE1 := 0.62
const RECOVER_PHASE2 := 0.50
const RECOVER_EXTREME := 0.45
const LONG_RANGE_DASH_DIST := 19.0
const RAGE_MAX := 100.0
const RAGE_PER_DAMAGE := 0.42
const RAGE_WAVE_RADIUS := 22.0
const RAGE_WAVE_SPEED := 18.0
const RAGE_WAVE_DAMAGE := 14.0
const RAGE_SHARDS := 8
const RAGE_WINDUP := 0.65
const RAGE_BURST_HOLD := 0.45
const VORTEX_RANGE := 60.0
const VORTEX_WINDUP := 0.75
const VORTEX_SPEED := 18.0
const VORTEX_SPEED_PHASE2 := 21.0
const VORTEX_SPEED_EXTREME := 22.5
const VORTEX_DASH_TIME := 0.85
const VORTEX_COOLDOWN_PHASE1 := 7.5
const VORTEX_COOLDOWN_PHASE2 := 6.0
const VORTEX_COOLDOWN_EXTREME := 5.0
const VORTEX_TELEGRAPH_WIDTH := 2.4
const DASH_TRAIL_INTERVAL := 0.18
const DASH_FAN_SPREAD_P1 := [-0.24, 0.0, 0.24]
const DASH_FAN_SPREAD_P2 := [-0.36, -0.18, 0.0, 0.18, 0.36]
const DASH_FAN_SPEED := 23.5
const DASH_FAN_DAMAGE := 10.0
const SUMMON_THRESHOLDS := [0.65, 0.30]
const SUMMON_COUNT_PER_WAVE := 2
const MAX_ACTIVE_SUMMONS := 4
const VOLLEY_TRACK_BLEND := 0.55
const VOLLEY_DEPLOY_SECONDS := 0.20
const VOLLEY_WAVE_SECONDS := 0.28
const VOLLEY_ROUND_SECONDS := 0.05
const VOLLEY_WAVES := 3
const VOLLEY_SPREAD := [-0.32, -0.16, 0.0, 0.16, 0.32]
const VOLLEY_HEIGHT := Vector3.UP * 1.9
const WALL_SHARD_SPREAD := [-0.45, -0.27, -0.09, 0.09, 0.27, 0.45]
const NEAR_MOVES: Array[int] = [Move.VORTEX, Move.SHRAPNEL, Move.ERUPTION]
const FAR_MOVES: Array[int] = [Move.VORTEX, Move.VOLLEY, Move.FISSURE, Move.ERUPTION]

var arena: Node3D
var move_kind := Move.VOLLEY
var phase_elapsed := 0.0
var cycle_count := 0
var spawned_waves := 0
var spawned_bullets := 0
var _pulse_left := 0.0
var _burst_done := false
var _owned_bullets: Array[WeakRef] = []
var spawned_eruptions := 0
var _volley_round := 0
var _locked_range := 1.0
var _locked_aim := Vector3.FORWARD
var _aim_tell: MeshInstance3D
var _dash_tell: Node3D
var _rage_tell: MeshInstance3D
var _dash_wake: MeshInstance3D
var _dash_trail_left := 0.0
var _rage_primed := false
var boss_phase := 1
var extreme_measures_rank := 0
var extreme_measures_active := false
var extreme_combos_triggered := 0
var _fissure_aftershock_left := -1.0
var rage := 0.0
var rage_bursts := 0
var wall_slams := 0
var vortex_dashes := 0
var vortex_cooldown_left := 0.0
var dash_fan_bursts := 0
var piercers_summoned := 0
var _last_completed_move := -1
var _wall_burst_ready := false
var _move_cursor := 0
var _summon_waves_triggered: Array[bool] = [false, false]
var _summoned_piercers: Array[WrathRealmEnemy] = []

func _enter_tree() -> void:
	variant = Variant.AGGRESSOR
	is_boss = true
	super._enter_tree()
	collision_mask |= CollisionLayers.WRATH_BOSS_BOUNDARY

func _ready() -> void:
	super._ready()
	health.max_health = BASE_HEALTH
	health.health = health.max_health
	health.headshot_multiplier = 1.3
	attack_phase = Attack.APPROACH
	attack_left = APPROACH_DELAY
	_audio.stream = ProceduralAudio.generate("enemy_shot")
	_audio.volume_db = -13.0
	_audio.max_polyphony = 3
	_base_run_speed = BASE_RUN_SPEED
	_refresh_tempo_speed()
	health.after_damage.connect(_on_phase_damage)
	health.after_damage.connect(_on_rage_damage)
	_build_dash_wake()
	if extreme_measures_rank > 0:
		apply_extreme_measures(extreme_measures_rank)


func _build_dash_wake() -> void:
	_dash_wake = MeshInstance3D.new()
	_dash_wake.name = "FlameDashWake"
	_dash_wake.mesh = EnemyVfxStyle.crossed_trail_mesh(0.88, 3.2)
	_dash_wake.material_override = EnemyVfxStyle.make_trail_material(
		2,
		Color(1.0, 0.22, 0.03),
		Color(1.0, 0.90, 0.46),
		0.17
	)
	_dash_wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dash_wake.position = Vector3(0.0, 1.35, 0.95)
	_dash_wake.visible = false
	add_child(_dash_wake)


func phase2_threshold() -> float:
	return EXTREME_PHASE2_RATIO if extreme_measures_active else 0.50


func apply_extreme_measures(rank: int) -> void:
	extreme_measures_rank = clampi(rank, 0, EdictCatalog.max_rank("h7"))
	extreme_measures_active = EdictCatalog.is_boss_extreme_active("wrath", extreme_measures_rank)
	if is_instance_valid(visual) and visual.has_method("set_extreme_mode"):
		visual.call("set_extreme_mode", extreme_measures_active)
	if extreme_measures_active and is_instance_valid(health) and not health.is_dead() \
			and boss_phase == 1 and health.health <= health.max_health * phase2_threshold():
		_enter_phase_two()


func _on_phase_damage(_context: Dictionary) -> void:
	if health.is_dead():
		return
	_check_summon_thresholds()
	if boss_phase != 1:
		return
	if health.health > health.max_health * phase2_threshold():
		return
	_enter_phase_two()


func _check_summon_thresholds() -> void:
	if health.is_dead() or get_parent() == null or not _has_live_target():
		return
	var ratio := health.health / maxf(health.max_health, 1.0)
	for i in SUMMON_THRESHOLDS.size():
		if _summon_waves_triggered[i]:
			continue
		if ratio <= float(SUMMON_THRESHOLDS[i]):
			_summon_waves_triggered[i] = true
			summon_piercers(SUMMON_COUNT_PER_WAVE)


func active_summon_count() -> int:
	_prune_summons()
	return _summoned_piercers.size()


func _prune_summons() -> void:
	var live: Array[WrathRealmEnemy] = []
	for actor in _summoned_piercers:
		if is_instance_valid(actor) and not actor.is_queued_for_deletion() and not actor.health.is_dead():
			live.append(actor)
	_summoned_piercers = live


func summon_piercers(count: int) -> Array[WrathRealmEnemy]:
	_prune_summons()
	var spawned: Array[WrathRealmEnemy] = []
	var parent := get_parent_node_3d()
	if parent == null or count <= 0:
		return spawned
	var slots := MAX_ACTIVE_SUMMONS - _summoned_piercers.size()
	var to_spawn := mini(count, maxi(slots, 0))
	if to_spawn <= 0:
		return spawned
	var forward := Vector3.BACK
	if _has_live_target():
		var flat := (target.global_position - global_position) * Vector3(1, 0, 1)
		if flat.length_squared() > 0.04:
			forward = flat.normalized()
	var side := forward.cross(Vector3.UP).normalized()
	var world := get_world_3d()
	for i in to_spawn:
		var flank_sign := 1.0 if i % 2 == 0 else -1.0
		var landing := _resolve_summon_ground(side * flank_sign * 5.2 + forward * 1.6, world)
		var piercer := PIERCER_SCENE.instantiate() as WrathRealmEnemy
		piercer.name = "WrathSummonPiercer_%d" % (piercers_summoned + 1)
		piercer.variant = WrathRealmEnemy.Variant.PIERCER
		if "arena" in piercer:
			piercer.set("arena", arena)
		piercer.warnings_enabled = warnings_enabled
		piercer.position = parent.to_local(landing)
		parent.add_child(piercer)
		piercer.apply_realm_scaling(
			minf(maxf(realm_hp_scale, 1.0), 2.05),
			realm_damage_scale,
			realm_tempo_scale
		)
		if _has_live_target():
			piercer.setup(target, [])
		var fx_y := BoonVfxStyle.surface_y(parent, landing, 0.05)
		EnemyVfxStyle.spawn_ground_ripple(
			parent, Vector3(landing.x, fx_y, landing.z), 2.8, 4,
			Color(1.0, 0.24, 0.03), Color(1.0, 0.90, 0.44), Color(0.05, 0.015, 0.01), 0.48
		)
		_summoned_piercers.append(piercer)
		spawned.append(piercer)
		piercers_summoned += 1
	return spawned


func _resolve_summon_ground(offset: Vector3, world: World3D) -> Vector3:
	var space := world.direct_space_state if world != null else null
	var rim_mask := CollisionLayers.WORLD | CollisionLayers.WRATH_BOSS_BOUNDARY
	var candidates: Array[Vector3] = [offset, -offset]
	for cand in candidates:
		for mult: float in [1.0, 0.65, 0.35]:
			var probe := global_position + cand * mult
			if space == null:
				return probe + Vector3.UP * 0.08
			var los := PhysicsRayQueryParameters3D.create(
				global_position + Vector3.UP * 1.0,
				probe + Vector3.UP * 1.0,
				rim_mask,
				[get_rid()]
			)
			if not space.intersect_ray(los).is_empty():
				continue
			var query := PhysicsRayQueryParameters3D.create(
				probe + Vector3.UP * 2.5,
				probe - Vector3.UP * 2.0,
				CollisionLayers.WORLD
			)
			var hit := space.intersect_ray(query)
			if not hit.is_empty() and (hit.normal as Vector3).y >= 0.72 \
					and absf((hit.position as Vector3).y - global_position.y) <= 0.9:
				return hit.position + Vector3.UP * 0.08
	return global_position + Vector3.UP * 0.12


func _clear_summons(play_death_fx := true) -> void:
	for actor in _summoned_piercers:
		if is_instance_valid(actor) and not actor.is_queued_for_deletion():
			if play_death_fx and not actor.health.is_dead():
				actor.health.apply_damage(
					actor.health.max_health + actor.health.shield_points + 1.0,
					Hitbox.BodyPart.BODY,
					self,
					{"true_damage": true, "allow_friendly_fire": true}
				)
			actor.queue_free()
	_summoned_piercers.clear()


func _enter_phase_two() -> void:
	if boss_phase >= 2 or health.is_dead():
		return
	boss_phase = 2
	boss_phase_tempo_scale = EXTREME_PHASE2_TEMPO if extreme_measures_active else 1.20
	health.max_shield = roundf(health.max_health * 0.15)
	health.shield_points = health.max_shield
	health.shield_regeneration_rate = 0.0
	health.shield_changed.emit(health.shield_points)
	_base_run_speed = EXTREME_PHASE2_RUN_SPEED if extreme_measures_active else PHASE2_RUN_SPEED
	_refresh_tempo_speed()
	if is_instance_valid(visual) and visual.has_method("set_extreme_pulse"):
		visual.call("set_extreme_pulse", 1.6 if extreme_measures_active else 1.0)
	phase_changed.emit(2)

func _on_rage_damage(context: Dictionary) -> void:
	if state == State.DEAD or health.is_dead():
		return
	if not (context.get("source") is Player):
		return
	var taken := float(context.get("resolved_damage", 0.0))
	if taken <= 0.0:
		return
	rage = minf(RAGE_MAX, rage + taken * RAGE_PER_DAMAGE)

func _physics_process(delta: float) -> void:
	if state == State.DEAD or boon_time_scale <= 0 or boon_stunned:
		return
	delta *= boon_time_scale
	if not is_on_floor():
		velocity.y -= gravity * delta
	var model := visual as WrathSpireVisual
	if not _has_live_target():
		model.drive_combat_pose(delta, 0.0, false, Vector3.ZERO, 0.0, Vector3.ZERO)
		_stop()
		_clear_bullets()
		_boon_move_and_slide()
		return
	if _impact_left > 0:
		_impact_left -= delta
		velocity.x = _impact_velocity.x
		velocity.z = _impact_velocity.z
		_impact_velocity = _impact_velocity.move_toward(Vector3.ZERO, IMPACT_DECAY * delta)
		_boon_move_and_slide()
		return
	var flat := (target.global_position - global_position) * Vector3(1, 0, 1)
	var attack_delta := delta * effective_attack_scale()
	phase_elapsed += attack_delta
	attack_left -= attack_delta
	_pulse_left -= delta
	if vortex_cooldown_left > 0.0 and not (move_kind == Move.VORTEX and (attack_phase == Attack.WINDUP or attack_phase == Attack.RUSH)):
		vortex_cooldown_left = maxf(0.0, vortex_cooldown_left - delta)
	if _fissure_aftershock_left > 0.0:
		_fissure_aftershock_left -= attack_delta
		if _fissure_aftershock_left <= 0.0:
			_fissure_aftershock_left = -1.0
			_release_extreme_fissure_aftershock()
	var missing := 1.0 - clampf(health.health / maxf(health.max_health, 1.0), 0.0, 1.0)
	model.speed_factor = 1.0 + rage / RAGE_MAX * 2.4 + missing * 2.0 + (6.0 if attack_phase == Attack.RUSH else 0.0)
	model.molten = clampf(rage / RAGE_MAX * 0.65 + missing * 0.55, 0.0, 1.0)
	model.telegraph = 1.0 if warnings_enabled and attack_phase == Attack.WINDUP else 0.0
	if is_instance_valid(_aim_tell):
		_aim_tell.visible = warnings_enabled and attack_phase == Attack.WINDUP
	if is_instance_valid(_dash_tell):
		_dash_tell.visible = warnings_enabled and move_kind == Move.VORTEX and attack_phase == Attack.WINDUP
	if is_instance_valid(_rage_tell):
		_rage_tell.visible = warnings_enabled and _rage_primed and attack_phase == Attack.WINDUP
	if attack_phase == Attack.APPROACH:
		_pursue_target(delta, flat)
		if rage >= RAGE_MAX:
			_prime_rage_burst()
		elif attack_left <= 0:
			if flat.length() > LONG_RANGE_DASH_DIST and is_vortex_ready() and _last_completed_move != Move.VORTEX:
				begin_move(Move.VORTEX)
			else:
				if move_kind == Move.VORTEX and not is_vortex_ready():
					move_kind = _select_move(flat.length())
				begin_move(move_kind)
	elif attack_phase == Attack.WINDUP:
		_stop()
		if attack_left <= 0:
			attack_phase = Attack.RUSH
			phase_elapsed = 0
			_burst_done = false
			_clear_aim_tell()
			if _rage_primed:
				_rage_primed = false
				_release_rage_burst()
			if move_kind == Move.VORTEX:
				_start_vortex_dash()
			elif move_kind == Move.RAGE_BURST:
				attack_left = RAGE_BURST_HOLD
			else:
				attack_left = 0.8
				if move_kind == Move.FISSURE:
					var offsets := [-0.64,-0.32,0.0,0.32,0.64] if boss_phase >= 2 else [-0.42,0.0,0.42]
					for offset in offsets:
						var wave := WrathShockwave.new()
						wave.source = self
						wave.target = target
						wave.max_radius = 27
						wave.half_angle = 0.24
						wave.direction = locked_direction.rotated(Vector3.UP, offset)
						wave.damage = 15 * realm_damage_scale
						wave.speed = 24
						get_parent().add_child(wave)
						wave.global_position = global_position
						spawned_waves += 1
					if extreme_measures_active:
						_fissure_aftershock_left = 0.38
				elif move_kind == Move.SHRAPNEL:
					_fire_radial(0.0)
	elif attack_phase == Attack.RUSH:
		if move_kind == Move.VORTEX:
			var dash_speed := _vortex_dash_speed()
			velocity.x = locked_direction.x * dash_speed
			velocity.z = locked_direction.z * dash_speed
			_dash_trail_left -= delta
			if _dash_trail_left <= 0.0:
				_dash_trail_left = DASH_TRAIL_INTERVAL
				_spawn_dash_ripple(2.1, 0.34)
			if flat.length() < 3.3 and _pulse_left <= 0 and _line_clear(target.global_position + Vector3.UP):
				_pulse_left = 0.45
				var hp := target.get_node_or_null("Health") as Health
				if hp != null:
					hp.apply_damage(13 * realm_damage_scale, Hitbox.BodyPart.BODY, self, {"tag": &"spire_vortex"})
				if target.has_method("apply_external_impulse"):
					var push_dir := flat.normalized() if flat.length_squared() > 0.0001 else locked_direction
					target.call("apply_external_impulse", push_dir, 9.0, 0.2)
			if attack_left <= 0:
				if extreme_measures_active and boss_phase >= 2:
					_spawn_extreme_dash_eruption()
				if _wall_burst_ready:
					_fire_dash_fan_barrage()
				_enter_recover()
		else:
			_stop()
			if move_kind == Move.SHRAPNEL and phase_elapsed >= 0.35 and not _burst_done:
				_burst_done = true
				_fire_radial(PI / 12.0)
			if attack_left <= 0:
				if move_kind == Move.VOLLEY:
					_fire_due_volley_rounds(model)
				_enter_recover()
	else:
		_stop()
		if attack_left <= 0:
			cycle_count += 1
			if rage >= RAGE_MAX:
				_prime_rage_burst()
			else:
				move_kind = _select_move(flat.length())
				attack_phase = Attack.APPROACH
				attack_left = APPROACH_DELAY
	_boon_move_and_slide()
	var vortex := move_kind == Move.VORTEX
	var rushing := attack_phase == Attack.RUSH
	var winding := attack_phase == Attack.WINDUP
	var charge := 0.0
	if vortex and (winding or rushing):
		charge = 1.0 if rushing else smoothstep(0.0, 0.40, 0.40 - attack_left)
	var guns := 0.0
	if move_kind == Move.VOLLEY and (winding or rushing):
		guns = 1.0 if rushing else smoothstep(0.0, VOLLEY_DEPLOY_SECONDS, VOLLEY_DEPLOY_SECONDS - attack_left)
	model.drive_combat_pose(delta, charge, vortex and rushing, locked_direction, guns, _volley_aim_point())
	if is_instance_valid(_dash_wake):
		_dash_wake.visible = vortex and rushing
	if vortex and rushing:
		_check_wall_slam()
	elif move_kind == Move.VOLLEY and rushing:
		_fire_due_volley_rounds(model)

func _pursue_target(delta: float, flat: Vector3) -> void:
	_face(flat, delta)
	_move_to(target.global_position, run_speed)
	if Vector2(velocity.x, velocity.z).length_squared() < 0.01 and flat.length() > 0.75:
		var direction := flat.normalized()
		velocity.x = direction.x * run_speed
		velocity.z = direction.z * run_speed
	visual.play_motion("walk")

func is_vortex_ready() -> bool:
	return vortex_cooldown_left <= 0.0


func _vortex_cooldown_duration() -> float:
	if extreme_measures_active and boss_phase >= 2:
		return VORTEX_COOLDOWN_EXTREME
	if boss_phase >= 2:
		return VORTEX_COOLDOWN_PHASE2
	return VORTEX_COOLDOWN_PHASE1


func _vortex_dash_speed() -> float:
	if extreme_measures_active and boss_phase >= 2:
		return VORTEX_SPEED_EXTREME
	if boss_phase >= 2:
		return VORTEX_SPEED_PHASE2
	return VORTEX_SPEED


func _horizontal_locked_direction() -> Vector3:
	var flat_dir := Vector3(locked_direction.x, 0.0, locked_direction.z)
	return flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else Vector3.BACK


## Single straight-line charge along the direction locked at windup. Never turns
## or re-locks mid-dash so lateral strafing / dashing cleanly evades the lane.
func _start_vortex_dash() -> void:
	locked_direction = _horizontal_locked_direction()
	_face(locked_direction, 1.0)
	vortex_dashes += 1
	vortex_cooldown_left = _vortex_cooldown_duration()
	if extreme_measures_active and boss_phase >= 2:
		_spawn_extreme_dash_eruption()
	_dash_trail_left = 0.0
	_spawn_dash_ripple(3.0, 0.42)
	attack_left = VORTEX_DASH_TIME
	_wall_burst_ready = true


func _spawn_dash_ripple(radius: float, duration: float) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var fx_y := BoonVfxStyle.surface_y(parent, global_position, 0.05)
	EnemyVfxStyle.spawn_ground_ripple(
		parent,
		Vector3(global_position.x, fx_y, global_position.z),
		radius,
		4,
		Color(1.0, 0.24, 0.03),
		Color(1.0, 0.90, 0.46),
		Color(0.05, 0.015, 0.01),
		duration
	)


## Restrained momentum cinder fan released strictly along the locked charge axis
## at dash completion when the charge did not already slam a wall.
func _fire_dash_fan_barrage() -> void:
	if get_parent() == null:
		return
	var base_dir := _horizontal_locked_direction()
	var spread: Array = DASH_FAN_SPREAD_P2 if boss_phase >= 2 else DASH_FAN_SPREAD_P1
	var origin_base := global_position + Vector3.UP * 1.45
	for angle_val in spread:
		var direction := base_dir.rotated(Vector3.UP, float(angle_val))
		var bullet := WrathRicochet.launch(
			get_parent(),
			origin_base + direction * 1.25,
			direction,
			self,
			DASH_FAN_DAMAGE * realm_damage_scale,
			DASH_FAN_SPEED
		)
		_owned_bullets.append(weakref(bullet))
		spawned_bullets += 1
	dash_fan_bursts += 1
	_spawn_dash_ripple(3.4, 0.45)


func _spawn_extreme_dash_eruption() -> void:
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 3.0, global_position - Vector3.UP * 5.0, CollisionLayers.WORLD)
	var ground := get_world_3d().direct_space_state.intersect_ray(ray)
	if ground.is_empty() or ground.normal.y < 0.7:
		return
	var eruption := SpireEruption.new()
	eruption.source = self
	eruption.target = target
	eruption.damage = 16.0 * realm_damage_scale
	eruption.warning_seconds = 0.72
	get_parent().add_child(eruption)
	eruption.global_position = ground.position
	_owned_bullets.append(weakref(eruption))
	spawned_eruptions += 1
	extreme_combos_triggered += 1


func _release_extreme_fissure_aftershock() -> void:
	if state == State.DEAD or health.is_dead() or not _has_live_target():
		return
	for offset in [-0.48, -0.16, 0.16, 0.48]:
		var wave := WrathShockwave.new()
		wave.source = self
		wave.target = target
		wave.max_radius = 27
		wave.half_angle = 0.22
		wave.direction = locked_direction.rotated(Vector3.UP, offset)
		wave.damage = 14.0 * realm_damage_scale
		wave.speed = 26.5
		get_parent().add_child(wave)
		wave.global_position = global_position
		spawned_waves += 1
	extreme_combos_triggered += 1

func _enter_recover() -> void:
	_last_completed_move = move_kind
	attack_phase = Attack.RECOVER
	if extreme_measures_active and boss_phase >= 2:
		attack_left = RECOVER_EXTREME
	elif boss_phase >= 2:
		attack_left = RECOVER_PHASE2
	else:
		attack_left = RECOVER_PHASE1
	_wall_burst_ready = false
	if is_instance_valid(_dash_wake):
		_dash_wake.visible = false

func _select_move(distance: float) -> int:
	if distance > LONG_RANGE_DASH_DIST and is_vortex_ready() and move_kind != Move.VORTEX and _last_completed_move != Move.VORTEX:
		return Move.VORTEX
	var moves: Array[int] = NEAR_MOVES if distance <= 11.0 else FAR_MOVES
	for offset in moves.size():
		var index := (_move_cursor + offset) % moves.size()
		var candidate: int = moves[index]
		if candidate == Move.VORTEX and (not is_vortex_ready() or _last_completed_move == Move.VORTEX):
			continue
		if candidate != move_kind:
			_move_cursor = (index + 1) % moves.size()
			return candidate
	for candidate in moves:
		if candidate != Move.VORTEX or (is_vortex_ready() and _last_completed_move != Move.VORTEX):
			return candidate
	return Move.VOLLEY

func begin_move(kind: int) -> void:
	if not _has_live_target() or state == State.DEAD:
		return
	move_kind = kind
	var flat := (target.global_position - global_position) * Vector3(1, 0, 1)
	if flat.length_squared() > 0.0001:
		locked_direction = flat.normalized()
	elif locked_direction.length_squared() <= 0.0001:
		locked_direction = Vector3.BACK
	var aim_offset := target.global_position + Vector3.UP - (global_position + VOLLEY_HEIGHT)
	_locked_aim = aim_offset.normalized() if aim_offset.length_squared() > 0.0001 else locked_direction
	_locked_range = maxf(aim_offset.length(), 3.2)
	attack_phase = Attack.WINDUP
	if move_kind == Move.VORTEX:
		attack_left = VORTEX_WINDUP * boon_windup_scale
	elif move_kind == Move.ERUPTION:
		attack_left = 0.95 * boon_windup_scale
	elif move_kind == Move.RAGE_BURST:
		attack_left = RAGE_WINDUP * boon_windup_scale
	else:
		attack_left = 1.05 * boon_windup_scale
	phase_elapsed = 0
	_volley_round = 0
	_wall_burst_ready = false
	_clear_aim_tell()
	if move_kind == Move.VOLLEY:
		_face(locked_direction, 1.0)
		if warnings_enabled:
			_show_aim_tell()
	elif move_kind == Move.VORTEX:
		_face(locked_direction, 1.0)
		if warnings_enabled:
			_show_dash_tell()
	elif move_kind == Move.ERUPTION:
		_spawn_eruptions()

func _has_live_target() -> bool:
	if not is_instance_valid(target):
		return false
	var hp := target.get_node_or_null("Health") as Health
	return hp == null or not hp.is_dead()

func _fire_due_volley_rounds(model: WrathSpireVisual) -> void:
	var spread_count := VOLLEY_SPREAD.size()
	while _volley_round < VOLLEY_WAVES * spread_count:
		@warning_ignore("integer_division")
		var wave := _volley_round / spread_count
		var round_in_wave := _volley_round % spread_count
		if phase_elapsed < wave * VOLLEY_WAVE_SECONDS + round_in_wave * VOLLEY_ROUND_SECONDS:
			return
		if wave > 0 and round_in_wave == 0:
			var offset := target.global_position + Vector3.UP - (global_position + VOLLEY_HEIGHT)
			_locked_aim = _locked_aim.slerp(offset.normalized(), VOLLEY_TRACK_BLEND).normalized()
			_locked_range = maxf(offset.length(), 3.2)
		var point := _volley_aim_point(VOLLEY_SPREAD[round_in_wave])
		var pod := model.aim_volley_gun(_locked_aim, point, _volley_round)
		_volley_round += 1
		var muzzle := pod.muzzle.global_position
		var direction := -pod.muzzle.global_basis.z
		model.fire_gun(pod)
		_audio.global_position = muzzle
		_audio.play()
		# A long barrel beside a pillar must not place the bullet behind cover.
		var bore := PhysicsRayQueryParameters3D.create(global_position + VOLLEY_HEIGHT, muzzle, CollisionLayers.WORLD)
		bore.hit_from_inside = true
		if not get_world_3d().direct_space_state.intersect_ray(bore).is_empty():
			continue
		var bullet := WrathRicochet.launch(get_parent(), muzzle, direction, self, 10.0 * realm_damage_scale, 24.0)
		_owned_bullets.append(weakref(bullet))
		spawned_bullets += 1

func _volley_aim_point(angle := 0.0) -> Vector3:
	return global_position + VOLLEY_HEIGHT + _locked_aim.rotated(Vector3.UP, angle) * _locked_range

func _spawn_eruptions() -> void:
	var center := target.global_position
	if center.distance_to(global_position) > 40.0:
		return
	var side := locked_direction.cross(Vector3.UP).normalized()
	var offsets := [-6.0,-3.0,0.0,3.0,6.0] if boss_phase >= 2 else [-4.5,0.0,4.5]
	for offset in offsets:
		var point: Vector3 = center+side*offset
		if not _line_clear(point+Vector3.UP):
			continue
		var ray := PhysicsRayQueryParameters3D.create(point+Vector3.UP*4,point-Vector3.UP*6,CollisionLayers.WORLD)
		var ground := get_world_3d().direct_space_state.intersect_ray(ray)
		if ground.is_empty() or ground.normal.y < 0.8:
			continue
		var eruption := SpireEruption.new()
		eruption.source = self
		eruption.target = target
		eruption.damage = 18.0*realm_damage_scale
		eruption.warning_seconds = attack_left
		get_parent().add_child(eruption)
		eruption.global_position = ground.position
		_owned_bullets.append(weakref(eruption))
		spawned_eruptions += 1

func _show_aim_tell() -> void:
	_aim_tell = MeshInstance3D.new()
	_aim_tell.name = "VolleyAimSightline"
	var from := global_position + Vector3.UP * 1.9
	var to := target.global_position + Vector3.UP
	var span := maxf(from.distance_to(to), 0.5)
	_aim_tell.mesh = EnemyVfxStyle.crossed_trail_mesh(0.11, span)
	_aim_tell.material_override = EnemyVfxStyle.make_trail_material(
		2,
		Color(1.0, 0.20, 0.03),
		Color(1.0, 0.90, 0.44),
		0.27
	)
	_aim_tell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(_aim_tell)
	var dir := (to - from).normalized()
	var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	# crossed_trail_mesh spans z = 0..+span; look_at(from - dir) aligns +Z from boss to target.
	_aim_tell.global_position = from
	_aim_tell.look_at(from - dir, up)

func _show_dash_tell() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var dir := _horizontal_locked_direction()
	var max_span := _vortex_dash_speed() * VORTEX_DASH_TIME
	var span := max_span
	var world := get_world_3d()
	if world != null:
		var ray_from := global_position + Vector3.UP * 1.1
		var ray := PhysicsRayQueryParameters3D.create(
			ray_from,
			ray_from + dir * max_span,
			CollisionLayers.WORLD | CollisionLayers.WRATH_BOSS_BOUNDARY,
			[get_rid()]
		)
		var hit := world.direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			span = clampf(ray_from.distance_to(hit.position as Vector3) - 0.55, 2.5, max_span)
	_dash_tell = Node3D.new()
	_dash_tell.name = "VortexDashTelegraph"
	parent.add_child(_dash_tell)
	var floor_y := BoonVfxStyle.surface_y(parent, global_position, 0.08)
	var origin := Vector3(global_position.x, floor_y, global_position.z)
	_dash_tell.global_position = origin
	_dash_tell.look_at(origin - dir, Vector3.UP)

	var lane := MeshInstance3D.new()
	lane.name = "DashLaneFloor"
	lane.mesh = _build_dash_lane_mesh(VORTEX_TELEGRAPH_WIDTH, span)
	lane.material_override = EnemyVfxStyle.make_trail_material(
		2,
		Color(1.0, 0.22, 0.03),
		Color(1.0, 0.92, 0.48),
		0.12
	)
	lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dash_tell.add_child(lane)

	var half_w := VORTEX_TELEGRAPH_WIDTH * 0.5
	var rail_mesh := EnemyVfxStyle.crossed_trail_mesh(0.24, span)
	for side_sign: float in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		rail.name = "DashRailLeft" if side_sign < 0.0 else "DashRailRight"
		rail.mesh = rail_mesh
		rail.material_override = EnemyVfxStyle.make_trail_material(
			4,
			Color(1.0, 0.28, 0.04),
			Color(1.0, 0.94, 0.52),
			0.31 if side_sign < 0.0 else 0.63
		)
		rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rail.position = Vector3(side_sign * half_w, 0.14, 0.0)
		_dash_tell.add_child(rail)

	var spine := MeshInstance3D.new()
	spine.name = "DashCenterBeam"
	spine.mesh = EnemyVfxStyle.crossed_trail_mesh(0.22, span)
	spine.material_override = EnemyVfxStyle.make_trail_material(
		4,
		Color(1.0, 0.20, 0.03),
		Color(1.0, 0.95, 0.56),
		0.05
	)
	spine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spine.position = Vector3(0.0, 1.08, 0.0)
	_dash_tell.add_child(spine)
	_dash_tell.visible = warnings_enabled


func _build_dash_lane_mesh(width: float, length: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var segs := 8
	for s in segs:
		var t0 := float(s) / float(segs)
		var t1 := float(s + 1) / float(segs)
		var u0 := lerpf(0.08, 0.86, t0)
		var u1 := lerpf(0.08, 0.86, t1)
		var z0 := t0 * length
		var z1 := t1 * length
		var a := Vector3(-hw, 0.0, z0)
		var b := Vector3(hw, 0.0, z0)
		var c := Vector3(hw, 0.0, z1)
		var d := Vector3(-hw, 0.0, z1)
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(a)
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(b)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(c)
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(a)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(c)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(d)
	st.generate_normals()
	return st.commit()


func _clear_aim_tell() -> void:
	if is_instance_valid(_aim_tell): _aim_tell.queue_free()
	_aim_tell = null
	if is_instance_valid(_dash_tell): _dash_tell.queue_free()
	_dash_tell = null
	if is_instance_valid(_rage_tell): _rage_tell.queue_free()
	_rage_tell = null

func _show_rage_tell() -> void:
	if is_instance_valid(_rage_tell):
		_rage_tell.queue_free()
	_rage_tell = MeshInstance3D.new()
	_rage_tell.name = "RageTelegraphRing"
	_rage_tell.mesh = EnemyVfxStyle.radial_wave_band_mesh(0.74, PI, 48, 4)
	var mat := EnemyVfxStyle.make_shockwave_material(
		0,
		Color(1.0, 0.22, 0.03),
		Color(1.0, 0.90, 0.45),
		Color(0.05, 0.015, 0.01),
		0.11
	)
	mat.set_shader_parameter("wave_radius", 0.45)
	_rage_tell.material_override = mat
	_rage_tell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rage_tell)
	var floor_y := BoonVfxStyle.surface_y(self, global_position, 0.06) - global_position.y
	_rage_tell.position = Vector3(0.0, floor_y, 0.0)
	_rage_tell.scale = Vector3(3.1, 1.0, 3.1)
	_rage_tell.visible = warnings_enabled

func _prime_rage_burst() -> void:
	if not _has_live_target() or state == State.DEAD:
		return
	rage = 0.0
	_rage_primed = true
	begin_move(Move.VORTEX if is_vortex_ready() else Move.RAGE_BURST)
	attack_left = RAGE_WINDUP * boon_windup_scale
	if warnings_enabled:
		_show_rage_tell()

func _fire_radial(offset: float) -> void:
	for i in 12:
		var angle := i * TAU / 12.0 + offset
		var bullet := WrathRicochet.launch(get_parent(), global_position + Vector3.UP * 1.4 + Vector3(sin(angle), 0, cos(angle)) * 1.5, Vector3(sin(angle), 0, cos(angle)), self, 9.0 * realm_damage_scale, 21.0)
		_owned_bullets.append(weakref(bullet))
		spawned_bullets += 1

func _fire_rage_radial() -> void:
	for i in RAGE_SHARDS:
		var angle := i * TAU / float(RAGE_SHARDS)
		var direction := Vector3(sin(angle), 0, cos(angle))
		var bullet := WrathRicochet.launch(get_parent(), global_position + Vector3.UP * 1.4 + direction * 1.6, direction, self, 10.0 * realm_damage_scale, 21.0)
		_owned_bullets.append(weakref(bullet))
		spawned_bullets += 1

func _release_rage_burst() -> void:
	if not _has_live_target() or state == State.DEAD:
		return
	rage = 0.0
	rage_bursts += 1
	var wave := WrathShockwave.new()
	wave.source = self
	wave.target = target
	wave.max_radius = RAGE_WAVE_RADIUS
	wave.speed = RAGE_WAVE_SPEED
	wave.damage = RAGE_WAVE_DAMAGE * realm_damage_scale
	get_parent().add_child(wave)
	wave.global_position = global_position
	spawned_waves += 1
	_fire_rage_radial()

func _check_wall_slam() -> void:
	if not _wall_burst_ready:
		return
	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		var object := collision.get_collider() as CollisionObject3D
		if object == null or not (object.collision_layer & CollisionLayers.WORLD):
			continue
		var normal := collision.get_normal()
		if absf(normal.y) >= 0.5:
			continue
		_slam_wall(collision.get_position(), normal)
		return

func _slam_wall(point: Vector3, normal: Vector3) -> void:
	_wall_burst_ready = false
	wall_slams += 1
	var outward := Vector3(normal.x, 0.0, normal.z).normalized()
	if outward.is_zero_approx():
		outward = -locked_direction
	for angle: float in WALL_SHARD_SPREAD:
		var direction := outward.rotated(Vector3.UP, angle)
		var bullet := WrathRicochet.launch(get_parent(), point + normal*0.5 + Vector3.UP*0.9, direction, self, 10.0*realm_damage_scale, 19.0)
		_owned_bullets.append(weakref(bullet))
		spawned_bullets += 1

func _on_died(source: Node) -> void:
	if state == State.DEAD:
		return
	super._on_died(source)
	_clear_bullets()
	_clear_summons()
	if is_instance_valid(_dash_wake):
		_dash_wake.visible = false
	_audio.stop()
	rage = 0.0
	_rage_primed = false
	vortex_cooldown_left = 0.0
	_last_completed_move = -1
	_wall_burst_ready = false
	_fissure_aftershock_left = -1.0
	if is_instance_valid(arena) and arena.has_method("set_deprivation"):
		arena.call("set_deprivation", true)
	realm_defeated.emit(2)

func _clear_bullets() -> void:
	_clear_aim_tell()
	for reference in _owned_bullets:
		var bullet := reference.get_ref() as Node
		if is_instance_valid(bullet):
			bullet.queue_free()
	_owned_bullets.clear()

func _exit_tree() -> void:
	_clear_bullets()
	_clear_summons(false)
