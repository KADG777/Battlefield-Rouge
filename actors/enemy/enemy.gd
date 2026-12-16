class_name Enemy
extends CharacterBody3D
## Soldier AI, simplified from origin/sheji/characters/bots/bot.gd.
## Idles until it sees or hears the player or is shot, then looks for a firing
## position with a clear shot, fights in short bursts and falls back to cover
## when hurt. The zone director calls setup() with the target, cover points and
## the zone's firing position board; the enemy never looks them up.

## SEEK is after FLEE so the older state numbers stay put.
enum State { IDLE, CHASE, ENGAGE, COVER, DEAD, FLEE, SEEK }

const AIM_HEIGHT := 1.3

## The zone director reports it as the zone's boss, and the HUD shows its health bar.
@export var is_boss := false
## Presentation identity; -1 keeps historical graybox/fixture enemies unchanged.
@export_range(-1, 3) var sin_type := -1
var crystal_bursts := 0

@export_category("Perception")
@export var sight_range := 32.0
## Where it looks and shoots from, above its feet. A taller body raises this.
@export var eye_height := 1.55
@export var sight_fov_deg := 120.0
@export var hearing_range := 35.0

@export_category("Combat")
@export var engage_range := 20.0
@export var max_attack_vertical_diff := 6.0
@export var reaction_time := 0.7
@export var burst_size := 3
@export var burst_interval := 0.14
@export var burst_pause := 1.4
## Cone half-angle of each shot. At 20 m, 3.0 deg spreads the shots over a
## circle about 2 m across.
@export var accuracy_deg := 3.0
## Enemy bullets are slow, visible projectiles so the player can dodge them.
## Shots aim at where the player is now, with no lead.
@export var projectile_speed := 22.0
## Spread multiplier when the target moves faster than 3 m/s.
@export var moving_target_penalty := 1.6
@export var damage_min := 6.0
@export var damage_max := 9.0
## Closer than this the enemy backs off to a firing position instead of firing.
@export var min_engage_distance := 6.0

@export_category("Firing position")
## Minimum seconds between two position searches, so a failed search cannot
## run every frame.
@export var seek_interval := 0.5
## How long the target may stay out of sight before the enemy repositions.
@export var seek_lost_sight_delay := 0.5
@export var seek_min_player_distance := 8.0
@export var seek_max_player_distance := 20.0
## Ring samples around the player: this many fixed directions, at these radii.
@export var seek_ring_directions := 12
@export var seek_ring_radii := PackedFloat32Array([8.0, 20.0])
## Upper bound on line-of-sight rays per search.
@export var seek_max_rays := 32
## A candidate farther than this from the navigation mesh is not reachable.
@export var seek_nav_snap := 1.5
## Close enough to the picked spot to start fighting from it.
@export var seek_arrive_distance := 0.6
## Walking to a spot for this long without arriving falls back to chasing.
@export var seek_timeout := 8.0
## Another enemy's reserved spot this close counts as taken.
@export var seek_spacing := 3.5
## Score discount for standing next to cover. Lower score wins.
@export var seek_cover_bonus := 6.0
## Cover this close to a candidate counts as cover for it.
@export var seek_cover_near := 2.0

@export_category("Movement")
@export var run_speed := 3.6
@export var strafe_speed := 1.8
@export var turn_speed := 8.0
@export var gravity := 18.0
@export var is_flying := false
@export var ledge_guard_enabled := true
@export var ground_floor_max_angle_deg := GroundLocomotion3D.FLOOR_MAX_ANGLE_DEG
@export var ground_floor_snap_length := GroundLocomotion3D.FLOOR_SNAP_LENGTH

@export_category("Cover")
@export var cover_search_radius := 18.0
## Cover closer than this to the player is ignored.
@export var cover_min_player_distance := 6.0
@export var cover_time := 2.4
@export var cover_cooldown := 6.0
@export_range(0.0, 1.0) var cover_chance := 0.6

@export_category("Model")
## Which of the model's hand-held meshes to show.
@export var held_weapon := "AK"
## Replaces the default character model when set. The kit's characters share
## one skeleton and one set of animations, so the hitboxes on its bones carry over.
@export var model_scene: PackedScene

## Read by Health to ignore friendly fire.
var team := 1
var state := State.IDLE
var target: CharacterBody3D
var cover_points: Array[CoverPoint] = []
## Spot this enemy picked and reserved, Vector3.INF when it has none.
var firing_position := Vector3.INF

var _last_known := Vector3.ZERO
var _sees_target := false
var _sight_timer := 0.0
var _react_left := 0.0
var _shots_left := 0
var _shot_timer := 0.0
var _cover: CoverPoint
var _cover_left := 0.0
var _cover_ready_at := 0.0
var _strafe_dir := 1.0
var _strafe_left := 0.0
var _hitboxes: Array[Hitbox] = []
var _hitbox_rids: Array[RID] = []
var _gunshot: AudioStreamWAV
var _firing_board: FiringPositionBoard
var _seek_center := Vector3.ZERO
var _seek_goal := Vector3.ZERO
var _seek_elapsed := 0.0
var _seek_retry := 0.0
var _sight_lost := 0.0
## Knockback from a melee hit. Overrides the AI's own steering while it lasts.
var _impact_velocity := Vector3.ZERO
var _impact_left := 0.0
var ordinary_impacts_enabled := true
## Rear spawn the shockwave sent this enemy toward. Arrival removes it
## without a kill. FLEE is after DEAD so older state numbers stay put.
var _flee_goal := Vector3.ZERO
var _flee_left := 0.0
var _departed := false

## Close enough to a rear spawn to count as having left the zone.
const FLEE_ARRIVE := 1.25

## Removed from the scene without Events.enemy_killed. The zone director listens.
signal departed

## How fast a shove bleeds off, in m/s².
const IMPACT_DECAY := 22.0
## Enemy fire uses the softened player rifle sound, quieter than the player's own.
const ENEMY_GUNSHOT_DB := -5.0
## Bosses share the hit feedback at a composed third of the regular flinch.
const BOSS_FLINCH_SCALE := 0.30

@onready var health: Health = $Health
@onready var _agent: NavigationAgent3D = $Agent
var _nav_target_initialized := false
var _nav_stuck_anchor := Vector3.ZERO
var _nav_stuck_anchor_set := false
var _nav_stuck_time := 0.0
var _nav_stuck_stage := 0
var _nav_unstuck_left := 0.0
var _nav_unstuck_dir := Vector3.ZERO
var _nav_unstuck_sign := 1.0
var _nav_last_move_frame := -10
var _steering_serial := -1
var _locomotion: GroundLocomotion3D
var _steering: ContextSteering3D
var _steered_frame := -10
var _nav_recover_capsule: CapsuleShape3D
var _boundary_probe_capsule: CapsuleShape3D
var _off_nav_goal_cache := Vector3.ZERO
var _off_nav_raw_cache := Vector3.INF
var _off_nav_cache_frame := -20
var _target_last_grounded_pos := Vector3.INF
var _target_airborne_started_at := -1.0
const AIRBORNE_BANK_FALLBACK_DELAY := 0.35
const TACTICAL_ARRIVE_DISTANCE := 0.25
const STANDALONE_ATTACK_TOKEN_META := &"_standalone_attack_token_pool"
var _tactical_queries: TacticalQuery3D
var _attack_tokens: AttackTokenPool
var _vantage_points: Array[Node3D] = []
var _tactical_goal := Vector3.INF
var _tactical_query_pending := false
var _tactical_query_cooldown := 0.0
var _tactical_goal_age := 0.0
var _tactical_last_target := Vector3.INF
var _tactical_local_eval_frame := -10
## When true, self-driven movement collides with ENEMY_TERRAIN_BOUNDARY (lava/ramp curbs),
## while external knockback temporarily clears that mask so players can score trap kills.
var terrain_boundary_enabled := false
var _knockback_boundary_grace := 0.0
var _has_engaged_once := false
## Short proximity alert radius so alerted or close-quarters enemies do not stay blind
## when the player flanks just behind them.
@export var proximity_alert_range := 7.5
@onready var _anim: AnimationPlayer = $Model/AnimationPlayer
@onready var _audio: AudioStreamPlayer3D = $GunAudio


var boon_movement_scale := 1.0
var _external_slow_sources: Dictionary = {}
var boon_time_scale := 1.0:
	set(value):
		boon_time_scale = value
		if value <= 0.0:
			_release_attack_token()
			_cancel_tactical_query()
var boon_stunned := false:
	set(value):
		boon_stunned = value
		if value:
			_release_attack_token()
			_cancel_tactical_query()
var boon_windup_scale := 1.0
var boon_attack_scale := 1.0

## Depth scaling injected by the room. It lives beside the boon status layer on
## purpose: refreshing or clearing a boon status must never wipe it.
var realm_hp_scale := 1.0
var realm_tempo_scale := 1.0
## Lazy base snapshots taken on the first realm call. Every later call
## recomputes from these, which keeps repeated scaling idempotent.
var _base_run_speed := -1.0
var _base_max_health := -1.0

## Additive tempo layers beside the boon status and realm depth axes. Boon
## refreshes and set_realm_tempo() never write them.
class EliteAffixDriver extends Node:
	var host: Enemy

	func _enter_tree() -> void:
		if not Events.projectile_registered.is_connected(_on_projectile_registered):
			Events.projectile_registered.connect(_on_projectile_registered)

	func _exit_tree() -> void:
		if Events.projectile_registered.is_connected(_on_projectile_registered):
			Events.projectile_registered.disconnect(_on_projectile_registered)

	func _physics_process(delta: float) -> void:
		if not is_instance_valid(host):
			return
		if host.elite_affix == &"blink" and host.state != Enemy.State.IDLE \
				and host.state != Enemy.State.DEAD and host.state != Enemy.State.FLEE \
				and not host.boon_stunned and host.boon_time_scale > 0.0:
			host._tick_elite_blink(delta * host.boon_time_scale)

	func _on_projectile_registered(projectile: Node) -> void:
		if not is_instance_valid(host) or not is_instance_valid(projectile):
			return
		if not ("source" in projectile) or projectile.get("source") != host:
			return
		host._handle_registered_projectile(projectile)


var is_elite := false
var is_miniboss_elite := false
var miniboss_title := ""
var elite_affix: StringName = &""
var edict_haste_scale := 1.0
var elite_tempo_scale := 1.0
var boss_phase_tempo_scale := 1.0
var _elite_shield_ratio := 0.65
var _elite_hp_bonus := 1.25
var _elite_tempo_bonus := 1.10
var _elite_model_scale := ELITE_MODEL_SCALE
var _elite_pending := false
var _elite_visual_scaled := false
var _elite_halo: MeshInstance3D
var _affix_driver: EliteAffixDriver
var _blink_cooldown := 0.0

const ELITE_SHIELD_REGEN_DELAY := 5.5
const ELITE_SHIELD_REGEN_FRACTION := 0.10
const ELITE_REGEN_AFFIX_DELAY := 2.5
const ELITE_REGEN_AFFIX_FRACTION := 0.20
const ELITE_BLINK_INTERVAL := 5.0
const ELITE_BLINK_DISTANCE := 3.2
const ELITE_SPLIT_ANGLE_DEG := 14.0
const ELITE_SPLIT_DAMAGE_MULT := 0.65
const ELITE_HALO_SPIN := 1.6
const ELITE_MODEL_SCALE := 1.12
const MINIBOSS_ELITE_MULTIPLIER := 1.6
const MINIBOSS_MODEL_SCALE := 1.28
const MINIBOSS_TEMPO_BONUS := 1.15

class CounterStatusDriver extends Node:
	var host: Enemy

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE

	func _physics_process(delta: float) -> void:
		if not is_instance_valid(host):
			return
		host._tick_counter_status(delta)


var enemy_realm: StringName = &""
var counter_vulnerable_left := 0.0
var counter_vulnerable_bonus := 0.0
var bastion_armor_reduction := 0.0
var _bastion_sources: Dictionary = {} # instance_id -> {ref: WeakRef, reduction: float}
var bastion_stripped_left := 0.0
var bastion_break_bonus := 0.0
var _sloth_interrupt_cooldown := 0.0
var counter_interrupt_count := 0
var counter_trigger_log: Array[Dictionary] = []
var _bastion_halo: MeshInstance3D
var _counter_driver: CounterStatusDriver


func _notification(what: int) -> void:
	if what == NOTIFICATION_READY:
		ensure_hit_reaction()
		_apply_ground_nav_defaults()
		_ensure_counter_driver()
		_bind_tactical_death_cleanup()
		if not is_equal_approx(realm_tempo_scale, 1.0):
			set_realm_tempo(realm_tempo_scale)
		if not is_equal_approx(edict_haste_scale, 1.0):
			apply_edict_haste(edict_haste_scale)
		if _elite_pending:
			_elite_pending = false
			_finalize_elite()
	elif what == NOTIFICATION_EXIT_TREE:
		_release_firing_position()
		_release_attack_token()
		_cancel_tactical_query()


func _ensure_locomotion() -> GroundLocomotion3D:
	if _locomotion == null:
		_locomotion = GroundLocomotion3D.new()
	return _locomotion


func _ensure_steering() -> ContextSteering3D:
	if _steering == null:
		var serial := _steering_serial if _steering_serial >= 0 else (get_index() if is_inside_tree() else 0)
		_steering = ContextSteering3D.new(serial)
		_nav_unstuck_sign = _steering.handedness
	return _steering


func set_steering_serial(serial: int) -> void:
	_steering_serial = serial
	if _steering == null:
		_steering = ContextSteering3D.new(serial)
	else:
		_steering.handedness = 1.0 if (serial % 2 == 0) else -1.0
		_steering.slot_phase = absi(serial) % 2
	_nav_unstuck_sign = _steering.handedness


func bind_navigation_map(nav_map: RID) -> void:
	if is_flying or not nav_map.is_valid():
		return
	var nav_agent := _agent if _agent != null else get_node_or_null("Agent") as NavigationAgent3D
	if nav_agent != null:
		_agent = nav_agent
		_agent.set_navigation_map(nav_map)


func _apply_ground_nav_defaults() -> void:
	if is_flying:
		return
	GroundLocomotion3D.configure_body(self, is_boss)
	if not is_boss:
		floor_max_angle = deg_to_rad(maxf(ground_floor_max_angle_deg, GroundLocomotion3D.FLOOR_MAX_ANGLE_DEG))
		floor_snap_length = maxf(floor_snap_length, ground_floor_snap_length)
	_ensure_locomotion()
	_ensure_steering()
	var nav_agent := _agent if _agent != null else get_node_or_null("Agent") as NavigationAgent3D
	if nav_agent != null:
		_agent = nav_agent
		GroundLocomotion3D.configure_agent(nav_agent, is_boss)


## Every actor that has not authored its own HitReaction gets the shared one, so
## the four realms and their bosses react to hits without editing each scene.
## Death is left out: realm actors keep their authored crystal shatter instead
## of the legacy chunk burst. Idempotent, so the registration path may call it too.
func ensure_hit_reaction() -> HitReaction:
	var existing := get_node_or_null("HitReaction") as HitReaction
	if existing != null:
		return existing
	var reaction := HitReaction.new()
	reaction.name = "HitReaction"
	reaction.death_effects_enabled = false
	if is_boss:
		reaction.flinch_scale = BOSS_FLINCH_SCALE
	add_child(reaction)
	return reaction

func _ready() -> void:
	Events.enemy_registered.emit(self)
	if model_scene != null:
		_swap_model()
	for anim in ["Idle", "Run_Gun", "Walk_Shoot", "Idle_Shoot", "Duck"]:
		_anim.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
	for mesh in $Model/CharacterArmature/Skeleton3D/Index1_R.get_children():
		mesh.visible = mesh.name == held_weapon
	_cache_hitboxes()
	_gunshot = ProceduralAudio.generate("enemy_shot")
	_audio.stream = _gunshot
	_audio.volume_db = ENEMY_GUNSHOT_DB
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	Events.gunshot.connect(_on_gunshot)
	Events.clock_struck.connect(_on_clock_struck)
	_anim.play("Idle")


func _swap_model() -> void:
	var old: Node3D = $Model
	old.name = "OldModel"
	var model: Node3D = model_scene.instantiate()
	model.name = "Model"
	model.transform = old.transform
	add_child(model)
	move_child(model, old.get_index())
	var skeleton := model.get_node("CharacterArmature/Skeleton3D")
	for child in old.get_node("CharacterArmature/Skeleton3D").get_children():
		if child is BoneAttachment3D:
			child.reparent(skeleton, false)
	old.free()
	_anim = model.get_node("AnimationPlayer")


func set_tactical_context(
	p_queries: TacticalQuery3D,
	p_tokens: AttackTokenPool,
	p_vantages: Array[Node3D] = []
) -> void:
	if _tactical_queries != null and _tactical_queries != p_queries:
		_tactical_queries.cancel(self)
	if _attack_tokens != null and _attack_tokens != p_tokens:
		_attack_tokens.release(self)
	_tactical_queries = p_queries
	_attack_tokens = p_tokens
	_vantage_points = p_vantages
	_tactical_query_pending = false
	_bind_tactical_death_cleanup()


func _bind_tactical_death_cleanup() -> void:
	var hp := health if health != null else get_node_or_null("Health") as Health
	if hp != null and not hp.died.is_connected(_on_tactical_lifecycle_died):
		hp.died.connect(_on_tactical_lifecycle_died)


func _on_tactical_lifecycle_died(_source: Node) -> void:
	_release_firing_position()
	_release_attack_token()
	_cancel_tactical_query()
	_tactical_goal = Vector3.INF


func _get_attack_token_pool() -> AttackTokenPool:
	if _attack_tokens != null:
		return _attack_tokens
	var parent := get_parent()
	if not is_instance_valid(parent):
		return null
	if parent.has_meta(STANDALONE_ATTACK_TOKEN_META):
		var existing = parent.get_meta(STANDALONE_ATTACK_TOKEN_META)
		if existing is AttackTokenPool:
			return existing as AttackTokenPool
	var pool := AttackTokenPool.new()
	parent.set_meta(STANDALONE_ATTACK_TOKEN_META, pool)
	return pool


func _try_acquire_attack_token(
	channel: StringName = &"melee_rush",
	max_duration: float = 3.2
) -> bool:
	if state == State.DEAD or state == State.FLEE or boon_stunned or boon_time_scale <= 0.0:
		return false
	var pool := _get_attack_token_pool()
	if pool == null:
		return true
	return pool.try_acquire(self, channel, max_duration)


func _release_attack_token() -> void:
	if _attack_tokens != null:
		_attack_tokens.release(self)
	var parent := get_parent()
	if is_instance_valid(parent) and parent.has_meta(STANDALONE_ATTACK_TOKEN_META):
		var pool = parent.get_meta(STANDALONE_ATTACK_TOKEN_META)
		if pool is AttackTokenPool:
			(pool as AttackTokenPool).release(self)


func has_attack_token() -> bool:
	var pool := _get_attack_token_pool()
	return pool != null and pool.has_token(self)


func _cancel_tactical_query() -> void:
	_tactical_query_pending = false
	if _tactical_queries != null:
		_tactical_queries.cancel(self)


func _clear_tactical_goal() -> void:
	_cancel_tactical_query()
	_tactical_goal = Vector3.INF
	_tactical_goal_age = 0.0


func get_tactical_goal() -> Vector3:
	return _tactical_goal


func setup(p_target: CharacterBody3D, p_cover_points: Array[CoverPoint],
		p_firing_board: FiringPositionBoard = null) -> void:
	target = p_target
	cover_points = p_cover_points
	_firing_board = p_firing_board
	_target_last_grounded_pos = Vector3.INF
	_target_airborne_started_at = -1.0
	_clear_tactical_goal()
	_bind_tactical_death_cleanup()


## A reinforcement that spawns in already knows where the player is (issue
## #40): skip the idle watch and look for a firing position at once.
func begin_hunt() -> void:
	if state == State.DEAD or state == State.FLEE or target == null:
		return
	_last_known = target.global_position
	_start_seek(_last_known)


## Stop attacking and run to `goal` along the navmesh. Reaching it, or running
## out of `timeout`, removes the body. Neither the shockwave nor the removal
## deals damage or emits Events.enemy_killed. A later bullet can still kill.
func begin_retreat(goal: Vector3, timeout: float) -> void:
	if state == State.DEAD or state == State.FLEE:
		return
	_leave_cover()
	_release_firing_position()
	_release_attack_token()
	_clear_tactical_goal()
	_impact_left = 0.0
	_impact_velocity = Vector3.ZERO
	_shots_left = 0
	_flee_goal = goal
	_flee_left = timeout
	state = State.FLEE


## Shoved by a melee hit. While the stagger lasts the body keeps the shoved
## velocity instead of its own, so a heavy swing moves it rather than being
## walked off.
func apply_impact(direction: Vector3, force: float, stagger: float) -> void:
	if not ordinary_impacts_enabled:
		return
	apply_fragment_impact(direction, force, stagger)
	if enemy_realm == &"sloth" and force >= 6.0 and bastion_armor_reduction > 0.0:
		strip_bastion_armor(null, false)


func set_ordinary_impacts_enabled(enabled: bool) -> void:
	if ordinary_impacts_enabled and not enabled:
		_impact_left = 0.0
		_impact_velocity = Vector3.ZERO
	ordinary_impacts_enabled = enabled


## Independent shard counterforce survives the ordinary weapon deprivation.
func apply_fragment_impact(direction: Vector3, force: float, stagger: float) -> void:
	if state == State.DEAD or state == State.FLEE:
		return
	_impact_velocity = Vector3(direction.x, 0.0, direction.z).normalized() * force
	_impact_left = maxf(_impact_left, stagger)
	_knockback_boundary_grace = maxf(_knockback_boundary_grace, maxf(stagger, 0.15) + 0.35)
	if not is_boss and not is_flying:
		collision_mask &= ~CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	_reset_nav_stuck_tracker()


func is_knockback_bypassing_terrain_boundary() -> bool:
	return _impact_left > 0.0 or _knockback_boundary_grace > 0.0


func _nav_obstacle_mask() -> int:
	return CollisionLayers.WORLD | (collision_mask & CollisionLayers.ENEMY_TERRAIN_BOUNDARY)


func _sync_terrain_boundary_mask(delta: float) -> void:
	if is_boss or is_flying:
		return
	if _impact_left > 0.0:
		collision_mask &= ~CollisionLayers.ENEMY_TERRAIN_BOUNDARY
		_knockback_boundary_grace = maxf(_knockback_boundary_grace, 0.35)
		return
	if _knockback_boundary_grace > 0.0:
		var overlapping := _is_overlapping_terrain_boundary()
		if is_on_floor() and not overlapping and _has_safe_floor_at(global_position):
			_knockback_boundary_grace = 0.0
		else:
			if is_on_floor():
				_knockback_boundary_grace = maxf(0.0, _knockback_boundary_grace - delta)
			else:
				_knockback_boundary_grace = maxf(_knockback_boundary_grace - delta * 0.25, 0.12)
			collision_mask &= ~CollisionLayers.ENEMY_TERRAIN_BOUNDARY
			return
	if not terrain_boundary_enabled:
		return
	if (collision_mask & CollisionLayers.ENEMY_TERRAIN_BOUNDARY) != 0:
		return
	if not _is_overlapping_terrain_boundary():
		collision_mask |= CollisionLayers.ENEMY_TERRAIN_BOUNDARY


func _is_overlapping_terrain_boundary() -> bool:
	if not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	if _boundary_probe_capsule == null:
		_boundary_probe_capsule = CapsuleShape3D.new()
		_boundary_probe_capsule.radius = 0.36
		_boundary_probe_capsule.height = 1.85
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _boundary_probe_capsule
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * 0.95)
	query.collision_mask = CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	return not space.intersect_shape(query, 1).is_empty()


func _physics_process(delta: float) -> void:
	if boon_time_scale <= 0.0 or boon_stunned:
		return
	delta *= boon_time_scale
	if state == State.DEAD:
		return
	if not is_on_floor():
		velocity.y -= gravity * delta
	if state == State.FLEE:
		_process_flee(delta)
		if _departed:
			return
		_boon_move_and_slide()
		_update_animation()
		return
	if _impact_left > 0.0:
		velocity.x = _impact_velocity.x
		velocity.z = _impact_velocity.z
		_impact_velocity = _impact_velocity.move_toward(Vector3.ZERO, IMPACT_DECAY * delta)
		_boon_move_and_slide()
		_impact_left = maxf(0.0, _impact_left - delta)
		return
	if target == null:
		_boon_move_and_slide()
		return

	_seek_retry = maxf(_seek_retry - delta, 0.0)
	_sight_timer -= delta
	if _sight_timer <= 0.0:
		_sight_timer = 0.1
		_update_sight()

	match state:
		State.IDLE:
			_stop()
			if _sees_target:
				_alert(_target_point())
		State.CHASE:
			_move_to(_last_known, run_speed)
			if _sees_target and _is_target_in_attack_range(engage_range):
				_enter_engage()
			elif not _sees_target and _flat_distance_to_point(_last_known) <= 1.25:
				_last_known = target.global_position
				if _seek_retry <= 0.0:
					_start_seek(_last_known)
			elif _agent.is_navigation_finished() and not _sees_target and _seek_retry <= 0.0:
				_last_known = target.global_position
				_start_seek(_last_known)
			_face(_agent.get_next_path_position() - global_position, delta)
		State.SEEK:
			_process_seek(delta)
		State.ENGAGE:
			_process_engage(delta)
		State.COVER:
			_process_cover(delta)

	_boon_move_and_slide()
	_update_animation()


func _process_flee(delta: float) -> void:
	_flee_left -= delta
	var flat := Vector2(global_position.x - _flee_goal.x, global_position.z - _flee_goal.z).length()
	if flat <= FLEE_ARRIVE or _flee_left <= 0.0:
		_stop()
		_depart()
		return
	_move_to(_flee_goal, run_speed)
	_face(_agent.get_next_path_position() - global_position, delta)


func _depart() -> void:
	if _departed:
		return
	_departed = true
	departed.emit()
	queue_free()


func _process_seek(delta: float) -> void:
	_seek_elapsed += delta
	var flat := Vector2(global_position.x - _seek_goal.x, global_position.z - _seek_goal.z).length()
	if flat <= seek_arrive_distance:
		_stop()
		_face(_seek_center - global_position, delta)
		if _sees_target:
			_enter_engage()
			return
		_sight_lost += delta
		if _sight_lost >= seek_lost_sight_delay and _seek_retry <= 0.0:
			_start_seek(_last_known)
		return
	if _seek_elapsed >= seek_timeout:
		_alert(target.global_position)
		return
	_move_to(_seek_goal, run_speed)
	_face(_agent.get_next_path_position() - global_position, delta)


func _process_engage(delta: float) -> void:
	var sees := _sees_target
	if sees:
		_sight_lost = 0.0
	else:
		_sight_lost += delta
	var distance := _flat_distance_to_target()
	if distance > engage_range * 1.15 or _vertical_gap_to_target() > max_attack_vertical_diff:
		_release_firing_position()
		state = State.CHASE
		return
	# A rifle should not be fired from arm's length: back off to a firing spot.
	if distance < min_engage_distance:
		_start_seek(_last_known)
		return
	if not sees and _sight_lost >= seek_lost_sight_delay:
		_start_seek(_last_known)
		return
	var aim := _target_point() if sees else _last_known + Vector3.UP * AIM_HEIGHT
	_face(aim - global_position, delta)

	# Short sidesteps between pauses, so the enemy is not a fixed target.
	_strafe_left -= delta
	if _strafe_left <= 0.0:
		_strafe_dir = [-1.0, 0.0, 1.0].pick_random()
		_strafe_left = randf_range(0.8, 1.6)
	if is_zero_approx(_strafe_dir):
		velocity.x = 0.0
		velocity.z = 0.0
	else:
		var side_vec := _steer_ground_velocity(global_basis.x * _strafe_dir, strafe_speed)
		velocity.x = side_vec.x
		velocity.z = side_vec.z

	# Aiming delay is a windup: realm haste shortens it once and the attack
	# component keeps its legacy slowdown factor. At 1.0x this is byte-identical
	# to the old boon_attack_scale / boon_windup_scale step.
	_react_left -= delta * boon_attack_scale / effective_windup_scale()
	if _react_left > 0.0 or not sees:
		return
	# Burst cadence is a cooldown: realm haste shortens it once. Only the first
	# shot of a burst also waits out its boon-extended windup, so the realm
	# tempo never squares into a double compression.
	_shot_timer -= delta * effective_attack_scale() / (boon_windup_scale if _shots_left <= 0 else 1.0)
	if _shot_timer > 0.0:
		return
	if _shots_left <= 0:
		_shots_left = burst_size
	_fire_shot()
	_shots_left -= 1
	_shot_timer = burst_interval if _shots_left > 0 else burst_pause * randf_range(0.8, 1.3)


func _process_cover(delta: float) -> void:
	if global_position.distance_to(_cover.global_position) > 0.6:
		_move_to(_cover.global_position, run_speed)
		_face(_agent.get_next_path_position() - global_position, delta)
		return
	_stop()
	_face(target.global_position - global_position, delta)
	_cover_left -= delta
	if _cover_left <= 0.0:
		_leave_cover()
		if _sees_target:
			_enter_engage()
		else:
			_alert(_last_known)


func _has_clear_los_to(target_pos: Vector3, origin_height := 1.45, target_heights: Array[float] = [1.3, 0.9, 1.65]) -> bool:
	if not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var origin := global_position + Vector3.UP * origin_height
	for h: float in target_heights:
		var goal := Vector3(target_pos.x, target_pos.y + h, target_pos.z)
		var query := PhysicsRayQueryParameters3D.create(origin, goal, CollisionLayers.WORLD)
		if space.intersect_ray(query).is_empty():
			return true
	return false


func _flat_distance_to_point(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func _update_sight() -> void:
	var to_target := _target_point() - _eye()
	_sees_target = false
	var flat_dist := Vector2(to_target.x, to_target.z).length()
	if flat_dist > sight_range or absf(to_target.y) > max_attack_vertical_diff * 1.5:
		return
	# Before the first alert the enemy uses its view cone, except within close proximity.
	if state == State.IDLE and flat_dist > proximity_alert_range:
		var forward := -global_basis.z
		if forward.angle_to(Vector3(to_target.x, 0.0, to_target.z)) > deg_to_rad(sight_fov_deg * 0.5):
			return
	_sees_target = _has_clear_los_to(target.global_position, _eye().y - global_position.y)
	if _sees_target:
		_last_known = target.global_position


func _alert(position: Vector3) -> void:
	_last_known = position
	_react_left = reaction_time * (0.45 if _has_engaged_once else 1.0)
	_release_firing_position()
	state = State.CHASE


func _enter_engage() -> void:
	state = State.ENGAGE
	_sight_lost = 0.0
	var react_scale := 0.30 if _has_engaged_once else 0.50
	_react_left = maxf(_react_left, reaction_time * react_scale)
	_has_engaged_once = true


## Pick a reachable spot with a clear shot at `center` and reserve it.
## Returns false and falls back to chasing when no candidate passes.
func _start_seek(center: Vector3) -> bool:
	if state == State.DEAD or state == State.FLEE or target == null:
		return false
	_leave_cover()
	_release_firing_position()
	_seek_center = center
	_seek_goal = center
	_seek_elapsed = 0.0
	_sight_lost = 0.0
	_seek_retry = seek_interval
	if not _find_firing_position():
		_alert(target.global_position)
		return false
	state = State.SEEK
	return true


## 3D lightweight EQS tactical firing position query:
## layered 3D candidate generation + 3D FiringPositionBoard spacing + real muzzle
## (0.6m forward) LOS & wall clearance + path detour ratio + hysteresis scoring.
## Zero random numbers, so the same battlefield picks the same spot (AC-07).
func _find_firing_position() -> bool:
	var map := _resolve_query_nav_map()
	# Authored scenes and tests may alert an actor before the first server sync.
	# Retry through the existing CHASE/seek cadence once the map is available.
	if not _is_nav_map_ready(map):
		return false
	var req := _build_tactical_query_request(
		_seek_center,
		clampf(engage_range * 0.72, seek_min_player_distance, seek_max_player_distance),
		seek_min_player_distance,
		seek_max_player_distance,
		eye_height,
		TacticalQuery3D.DEFAULT_MUZZLE_FORWARD,
		AIM_HEIGHT,
		mini(seek_max_rays, TacticalQuery3D.DEFAULT_MAX_RAYS_PER_REQUEST)
	)
	var result := TacticalQuery3D.evaluate(req)
	if not bool(result.get("ok", false)):
		return false
	var best: Vector3 = result["position"]
	_seek_goal = best
	firing_position = best
	if _firing_board != null:
		_firing_board.claim(self, best)
	return true


func _resolve_query_nav_map() -> RID:
	var map: RID = _agent.get_navigation_map() if _agent != null else RID()
	if not map.is_valid() and is_inside_tree():
		var world := get_world_3d()
		if world != null:
			map = world.navigation_map
	return map


func _build_tactical_query_request(
	target_pos: Vector3,
	ideal_range: float,
	min_range: float,
	max_range: float,
	muzzle_height: float,
	muzzle_forward: float,
	aim_height: float,
	max_rays: int = TacticalQuery3D.DEFAULT_MAX_RAYS_PER_REQUEST
) -> Dictionary:
	var cover_pos: Array[Vector3] = []
	for cover in cover_points:
		if is_instance_valid(cover):
			cover_pos.append(cover.global_position)
	var vantage_pos: Array[Vector3] = []
	for vp in _vantage_points:
		if is_instance_valid(vp):
			vantage_pos.append(vp.global_position)
	var occupied: Array[Vector3] = _firing_board.get_claimed_positions(self) if _firing_board != null else []
	var target_fwd := Vector3.ZERO
	if is_instance_valid(target):
		target_fwd = -target.global_basis.z
	var cap_r := GroundLocomotion3D.extract_body_capsule_radius(self, 0.40)
	var cap_h := GroundLocomotion3D.extract_body_capsule_height(self, 1.80)
	return {
		"space": get_world_3d().direct_space_state if (is_inside_tree() and get_world_3d() != null) else null,
		"nav_map": _resolve_query_nav_map(),
		"self_pos": global_position,
		"target_pos": target_pos,
		"target_forward": target_fwd,
		"current_pos": firing_position if firing_position != Vector3.INF else _tactical_goal,
		"ideal_range": ideal_range,
		"min_range": min_range,
		"max_range": max_range,
		"max_vertical_diff": max_attack_vertical_diff,
		"spacing": seek_spacing,
		"capsule_radius": cap_r,
		"capsule_height": cap_h,
		"muzzle_height": muzzle_height if muzzle_height > 0.0 else eye_height,
		"muzzle_forward": muzzle_forward,
		"aim_height": aim_height,
		"max_rays": clampi(max_rays, 1, TacticalQuery3D.DEFAULT_MAX_RAYS_PER_REQUEST),
		"cover_positions": cover_pos,
		"vantage_positions": vantage_pos,
		"occupied_positions": occupied,
		"exclude": _hitbox_rids,
		"require_los": true,
	}


func _on_tactical_query_resolved(result: Dictionary) -> void:
	_tactical_query_pending = false
	if state == State.DEAD or state == State.FLEE or boon_stunned or boon_time_scale <= 0.0:
		return
	if bool(result.get("ok", false)):
		var best: Vector3 = result["position"]
		_tactical_goal = best
		_tactical_goal_age = 0.0
		firing_position = best
		if _firing_board != null:
			_firing_board.claim(self, best)
	else:
		_tactical_goal = Vector3.INF


## Shared ranged/mid-range tactical repositioning helper used by realm enemies
## when out of range or lacking clear LOS. Uses the stage/director frame-budgeted
## TacticalQuery3D queue when present, or a deterministic local per-frame fallback
## in standalone scenes.
func _move_with_tactical_query(
	delta: float,
	speed: float,
	ideal_range: float,
	min_range: float,
	max_range: float,
	muzzle_height: float = -1.0,
	muzzle_forward: float = TacticalQuery3D.DEFAULT_MUZZLE_FORWARD,
	aim_height: float = AIM_HEIGHT,
	priority: int = 0
) -> void:
	if not is_instance_valid(target):
		_stop()
		return
	_tactical_query_cooldown = maxf(0.0, _tactical_query_cooldown - delta)
	_tactical_goal_age += delta

	var target_pos := target.global_position
	# If we truly arrived at the tactical spot yet are still in this helper (no LOS),
	# drop the stale goal and hysteresis anchor immediately instead of ping-ponging
	# back toward target_pos around a wide arrival radius.
	if _tactical_goal != Vector3.INF and _flat_distance_to_point(_tactical_goal) <= TACTICAL_ARRIVE_DISTANCE:
		_tactical_goal = Vector3.INF
		_tactical_goal_age = 0.0
		_tactical_query_cooldown = 0.0
		_release_firing_position()

	var goal_stale := _tactical_goal == Vector3.INF \
		or _tactical_goal_age >= 2.2 \
		or (_tactical_last_target != Vector3.INF and _tactical_last_target.distance_to(target_pos) >= 3.5)

	var map := _resolve_query_nav_map()
	if goal_stale and _tactical_query_cooldown <= 0.0 and not _tactical_query_pending and _is_nav_map_ready(map):
		_tactical_last_target = target_pos
		_tactical_query_cooldown = 0.45
		var req := _build_tactical_query_request(
			target_pos,
			ideal_range,
			min_range,
			max_range,
			muzzle_height,
			muzzle_forward,
			aim_height,
			TacticalQuery3D.DEFAULT_MAX_RAYS_PER_REQUEST
		)
		if _tactical_queries != null:
			_tactical_query_pending = true
			var serial := _steering_serial if _steering_serial >= 0 else 0
			_tactical_queries.enqueue(self, serial, req, _on_tactical_query_resolved, priority)
		else:
			var frame := Engine.get_physics_frames()
			if frame != _tactical_local_eval_frame:
				_tactical_local_eval_frame = frame
				_on_tactical_query_resolved(TacticalQuery3D.evaluate(req))

	if _tactical_goal != Vector3.INF:
		var flat_to_goal := Vector3(_tactical_goal.x - global_position.x, 0.0, _tactical_goal.z - global_position.z)
		var goal_dist := flat_to_goal.length()
		if goal_dist > TACTICAL_ARRIVE_DISTANCE:
			if goal_dist <= 0.75 and absf(_tactical_goal.y - global_position.y) <= 0.85:
				# Inside NavigationAgent3D.target_desired_distance (0.55m), finish the
				# final peek step via ContextSteering3D so the agent does not stall short
				# of the actual LOS spot.
				var move_vec := _steer_ground_velocity(flat_to_goal / goal_dist, speed)
				velocity.x = move_vec.x
				velocity.z = move_vec.z
			else:
				_move_or_direct(_tactical_goal, speed)
			return
	_move_or_direct(target_pos, speed)


func _nav_path_length_to(goal: Vector3, max_end_gap := 1.45, max_end_height := 1.55) -> float:
	var nav_map := _resolve_query_nav_map()
	if not _is_nav_map_ready(nav_map):
		return Vector2(goal.x - global_position.x, goal.z - global_position.z).length()
	var resolved := _resolve_nav_goal(goal)
	var path := FiringPositionBoard.reachable_path(nav_map, global_position, resolved, max_end_gap, max_end_height)
	if path.is_empty():
		return INF
	return FiringPositionBoard.path_length(path)


func _candidate_positions() -> Array[Vector3]:
	var points: Array[Vector3] = []
	for cover in cover_points:
		if is_instance_valid(cover):
			points.append(cover.global_position)
	var directions := maxi(seek_ring_directions, 1)
	for radius in seek_ring_radii:
		for index in directions:
			var angle := TAU * float(index) / float(directions)
			points.append(_seek_center + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))
	return points


func _cover_near(point: Vector3) -> bool:
	for cover in cover_points:
		if not is_instance_valid(cover):
			continue
		if Vector2(cover.global_position.x - point.x, cover.global_position.z - point.z).length() <= seek_cover_near:
			return true
	return false


func _release_firing_position() -> void:
	if _firing_board != null:
		_firing_board.release(self)
	firing_position = Vector3.INF


func _fire_shot() -> void:
	var origin := _eye()
	var direction := (_target_point() - origin).normalized()
	var spread := accuracy_deg
	if Vector2(target.velocity.x, target.velocity.z).length() > 3.0:
		spread *= moving_target_penalty
	direction = _random_in_cone(direction, deg_to_rad(spread))

	_audio.pitch_scale = randf_range(0.95, 1.05)
	_audio.play()
	Events.gunshot.emit(global_position)

	var projectile := Projectile.spawn(get_parent(), origin + direction * 0.6, direction, self,
		randf_range(damage_min, damage_max), projectile_speed, _hitbox_rids)
	projectile.max_distance = engage_range * 1.25


func _try_take_cover() -> bool:
	var best: CoverPoint
	var best_distance := cover_search_radius
	for point in cover_points:
		if point.occupant != null and point.occupant != self:
			continue
		var distance := global_position.distance_to(point.global_position)
		if distance >= best_distance:
			continue
		if point.global_position.distance_to(target.global_position) < cover_min_player_distance:
			continue
		if not _is_hidden_at(point.global_position):
			continue
		best = point
		best_distance = distance
	if best == null:
		return false
	_release_firing_position()
	_cover = best
	_cover.occupant = self
	_cover_left = cover_time
	state = State.COVER
	return true


## Whether a crouching enemy at `point` is out of the target's sight.
func _is_hidden_at(point: Vector3) -> bool:
	var from := point + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(from, _target_point(), CollisionLayers.WORLD)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _leave_cover() -> void:
	if _cover != null and _cover.occupant == self:
		_cover.occupant = null
	_cover = null
	_cover_ready_at = SimClock.now() + cover_cooldown


func _on_damaged(_amount: float, _part: Hitbox.BodyPart, source: Node) -> void:
	if state == State.DEAD or state == State.FLEE:
		return
	if state == State.IDLE:
		_alert(source.global_position if source is Node3D else _target_point())
		return
	var cover_ready := SimClock.now() >= _cover_ready_at
	if state != State.COVER and cover_ready and randf() < cover_chance:
		_try_take_cover()


func _on_gunshot(position: Vector3) -> void:
	if state == State.IDLE and global_position.distance_to(position) <= hearing_range:
		_alert(position)


## Clock strikes at the capture point is a noise like a gunshot (issue #40).
func _on_clock_struck(position: Vector3) -> void:
	if state == State.IDLE and global_position.distance_to(position) <= hearing_range:
		_alert(position)


func _cache_hitboxes() -> void:
	_hitboxes.clear()
	_hitbox_rids.clear()
	_hitbox_rids.append(get_rid())
	for child in find_children("*", "Hitbox", true, false):
		var hitbox := child as Hitbox
		if hitbox != null:
			_hitboxes.append(hitbox)
			_hitbox_rids.append(hitbox.get_rid())


func _set_hitboxes_layer(layer: int) -> void:
	for hitbox in _hitboxes:
		hitbox.collision_layer = layer


func _on_died(_source: Node) -> void:
	_leave_cover()
	_release_firing_position()
	state = State.DEAD
	velocity = Vector3.ZERO
	collision_layer = CollisionLayers.NONE
	_set_hitboxes_layer(CollisionLayers.NONE)
	if is_instance_valid(_elite_halo):
		_elite_halo.queue_free()
	_elite_halo = null
	_bastion_sources.clear()
	bastion_armor_reduction = 0.0
	if is_instance_valid(_bastion_halo):
		_bastion_halo.queue_free()
	_bastion_halo = null
	_anim.play("Death")
	Events.enemy_killed.emit(self)


func set_boon_animation_scale(value: float) -> void:
	if is_instance_valid(_anim):
		_anim.speed_scale = value

## Combined attack cadence: boon status, realm depth tempo, additive
## elite/boss-phase layers, and M5-1 Edict h4 haste multiply orthogonally.
func effective_attack_scale() -> float:
	return boon_attack_scale * realm_tempo_scale * elite_tempo_scale * boss_phase_tempo_scale * edict_haste_scale

## Combined windup: boon extends it, every tempo layer shortens it. One
## division, so a hastened room never compresses a windup twice.
func effective_windup_scale() -> float:
	return boon_windup_scale / (realm_tempo_scale * elite_tempo_scale * boss_phase_tempo_scale * edict_haste_scale)


## Multiplier consumed by Projectile.spawn for Edict h4 projectile speed boost.
func effective_projectile_speed_scale() -> float:
	return edict_haste_scale


## Idempotent Edict h4 haste hook (+15% / +30% move speed, cadence, and projectile speed).
func apply_edict_haste(scale: float) -> void:
	edict_haste_scale = clampf(scale, 0.25, 3.0)
	if is_node_ready():
		_refresh_tempo_speed()
		_ensure_affix_driver()


func _ensure_affix_driver() -> void:
	var needed := elite_affix == &"blink" or elite_affix == &"split_shot" or not is_equal_approx(edict_haste_scale, 1.0)
	if not needed or is_instance_valid(_affix_driver):
		return
	var driver := EliteAffixDriver.new()
	driver.name = "EliteAffixDriver"
	driver.host = self
	add_child(driver)
	_affix_driver = driver


## Unified handler for every projectile emitted by this enemy or any realm subclass
## (Projectile, SorrowGlob, SlothRealmProjectile, WrathRicochet, FlawlessBullet, etc.).
func _handle_registered_projectile(projectile: Node) -> void:
	if not is_instance_valid(projectile):
		return
	if not bool(projectile.get_meta("edict_speed_scaled", false)) and not is_equal_approx(edict_haste_scale, 1.0):
		var scaled_any := false
		if "speed" in projectile:
			projectile.set("speed", float(projectile.get("speed")) * edict_haste_scale)
			scaled_any = true
		if "flight_time" in projectile and float(projectile.get("flight_time")) > 0.0:
			projectile.set("flight_time", maxf(0.05, float(projectile.get("flight_time")) / edict_haste_scale))
			scaled_any = true
		if scaled_any:
			projectile.set_meta("edict_speed_scaled", true)
	if elite_affix != &"split_shot" or state == State.DEAD or not is_inside_tree():
		return
	if bool(projectile.get_meta("elite_split_child", false)):
		return
	if not (projectile is Node3D) or not ("speed" in projectile) or not ("damage" in projectile):
		return
	var parent_node := projectile.get_parent() if projectile.get_parent() != null else get_parent()
	if parent_node == null:
		return
	var p3d := projectile as Node3D
	var from := p3d.global_position
	var direction := (-p3d.global_transform.basis.z).normalized()
	if direction.length_squared() < 0.0001:
		return
	var split_dmg := float(projectile.get("damage")) * ELITE_SPLIT_DAMAGE_MULT
	var split_speed := float(projectile.get("speed"))
	var split_exclude: Array[RID] = _hitbox_rids.duplicate()
	if "exclude" in projectile and projectile.get("exclude") is Array:
		split_exclude = (projectile.get("exclude") as Array[RID]).duplicate()
	var split_tint: Color = projectile.get("tint") if "tint" in projectile else Color(1.0, 0.55, 0.2)
	var split_max_dist: float = float(projectile.get("max_distance")) if "max_distance" in projectile else sight_range
	var split_ctx := {"elite_split_child": true, "skip_edict_speed_scale": true}
	for sign_dir in [-1.0, 1.0]:
		var rotated := direction.rotated(Vector3.UP, deg_to_rad(ELITE_SPLIT_ANGLE_DEG * sign_dir)).normalized()
		var child_proj := Projectile.spawn(parent_node, from, rotated, self, split_dmg, split_speed, split_exclude, split_tint, split_ctx)
		child_proj.max_distance = split_max_dist


func _tick_elite_blink(delta: float) -> void:
	_blink_cooldown -= delta
	if _blink_cooldown > 0.0 or target == null or not is_inside_tree():
		return
	_blink_cooldown = ELITE_BLINK_INTERVAL
	try_elite_blink()


## Deterministic short lateral blink for Edict h6 rank-2 elites (`&"blink"`).
## Checks world collision along the blink ray and floor support so the enemy never clips walls or voids.
func try_elite_blink() -> bool:
	if elite_affix != &"blink" or state == State.DEAD or target == null or not is_inside_tree():
		return false
	var to_target := target.global_position - global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.04:
		return false
	var side := Vector3(-to_target.z, 0.0, to_target.x).normalized()
	if randf() < 0.5:
		side = -side
	var space := get_world_3d().direct_space_state
	var wall_mask := CollisionLayers.WORLD | CollisionLayers.BOUNDARY \
		| (collision_mask & CollisionLayers.ENEMY_TERRAIN_BOUNDARY)
	for dir_try: Vector3 in [side, -side]:
		var dest: Vector3 = global_position + dir_try * ELITE_BLINK_DISTANCE
		var wall_q := PhysicsRayQueryParameters3D.create(
			global_position + Vector3.UP * 1.0,
			dest + Vector3.UP * 1.0,
			wall_mask
		)
		if not space.intersect_ray(wall_q).is_empty():
			continue
		var floor_q := PhysicsRayQueryParameters3D.create(
			dest + Vector3.UP * 1.4,
			dest + Vector3.DOWN * 2.0,
			CollisionLayers.WORLD
		)
		var floor_hit := space.intersect_ray(floor_q)
		if not _is_safe_floor_hit(floor_hit, dest.y, 1.8):
			continue
		var origin_pos := global_position
		global_position = Vector3(dest.x, floor_hit.position.y + 0.05, dest.z)
		_emit_elite_blink_feedback(origin_pos, global_position)
		return true
	return false


func _emit_elite_blink_feedback(origin_pos: Vector3, dest_pos: Vector3) -> void:
	if not is_inside_tree():
		return
	var voice := get_node_or_null("EliteBlinkAudio") as AudioStreamPlayer3D
	if voice == null:
		voice = AudioStreamPlayer3D.new()
		voice.name = "EliteBlinkAudio"
		voice.unit_size = 5.5
		voice.max_distance = 28.0
		voice.attenuation_filter_cutoff_hz = 14000.0
		add_child(voice)
	voice.top_level = true
	voice.global_position = dest_pos + Vector3.UP * 1.0
	voice.stream = ProceduralAudio.generate("elite_blink")
	voice.volume_db = -3.5
	voice.play()
	if get_parent() != null:
		for pos: Vector3 in [origin_pos, dest_pos]:
			var ring := MeshInstance3D.new()
			ring.mesh = EnemyVfxStyle.carved_halo_mesh(0.42, 0.78, 0.10, 12)
			ring.material_override = EnemyVfxStyle.make_status_material(
				0, Color(0.55, 0.42, 0.96), Color(0.86, 0.82, 1.0), 1.45)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			get_parent().add_child(ring)
			ring.global_position = pos + Vector3.UP * 0.95
			var tw := ring.create_tween()
			tw.set_parallel(true)
			tw.tween_property(ring, "scale", Vector3(1.8, 0.35, 1.8), 0.28).set_ease(Tween.EASE_OUT)
			tw.tween_property(ring, "rotation:y", PI * 0.85, 0.28)
			tw.chain().tween_callback(ring.queue_free)
	if is_instance_valid(target):
		var to_self := (dest_pos - target.global_position) * Vector3(1.0, 0.0, 1.0)
		var player_fwd := (-target.global_basis.z) * Vector3(1.0, 0.0, 1.0)
		if to_self.length_squared() > 0.01 and player_fwd.length_squared() > 0.01:
			if to_self.normalized().dot(player_fwd.normalized()) < 0.35:
				Events.ambush_warning.emit(self, dest_pos, 0.75, Color(0.62, 0.48, 0.96))

## Idempotent. Only regular patrol/chase speed follows tempo at half strength;
## a standing actor stays at 0.0 and lunge/knockback impulses are untouched.
func set_realm_tempo(value: float) -> void:
	realm_tempo_scale = maxf(value,0.25)
	if not is_node_ready():
		return
	_refresh_tempo_speed()

## Idempotent realm entry point used by RealmStage when it registers an actor.
## Health follows the scaled maximum while keeping the current health ratio.
func apply_realm_scaling(hp_scale: float, damage_scale: float, tempo_scale: float) -> void:
	_snapshot_max_health()
	realm_hp_scale = maxf(hp_scale,0.01)
	if health != null and _base_max_health > 0.0:
		var ratio := clampf(health.health / health.max_health,0.0,1.0)
		health.max_health = _base_max_health * realm_hp_scale
		health.health = clampf(health.max_health * ratio,0.0,health.max_health)
		if is_elite:
			_sync_elite_shield(health, health.shield_points / maxf(health.max_shield,0.001))
	if "realm_damage_scale" in self:
		set("realm_damage_scale",maxf(damage_scale,0.0))
	set_realm_tempo(tempo_scale)

## Reinforced shielded elite for M2-2 miniboss trial rooms: 1.6x HP & shield
## relative to ordinary shielded elites (2.0x base HP, 0.65 shield ratio),
## larger silhouette, and twin gold-crimson crown halo.
func apply_miniboss_elite(title: String = "", multiplier := MINIBOSS_ELITE_MULTIPLIER, tempo_bonus := MINIBOSS_TEMPO_BONUS) -> void:
	if not title.is_empty():
		miniboss_title = title
	elif miniboss_title.is_empty():
		miniboss_title = "精英试炼守卫"
	if is_miniboss_elite:
		if is_node_ready() and not _elite_pending:
			_ensure_elite_halo()
		return
	is_miniboss_elite = true
	_elite_model_scale = MINIBOSS_MODEL_SCALE
	apply_elite(0.65, 1.25 * maxf(multiplier, 1.0), tempo_bonus)


## Idempotent elite promotion. The hp bonus folds into the base snapshot, so
## calling this before or after apply_realm_scaling() lands on the same
## max_health == _base_max_health * realm_hp_scale, and the crystal shield
## always tracks that scaled maximum.
func apply_elite(shield_ratio := 0.65, hp_bonus := 1.25, tempo_bonus := 1.10, affix: StringName = &"") -> void:
	if affix != &"" and EdictCatalog.ELITE_AFFIXES.has(affix):
		elite_affix = affix
		if elite_affix == &"blink" and _blink_cooldown <= 0.0:
			_blink_cooldown = ELITE_BLINK_INTERVAL * 0.6
	if is_elite:
		if is_node_ready() and not _elite_pending:
			if health != null:
				_sync_elite_shield(health, health.shield_points / maxf(health.max_shield, 0.001))
			_ensure_elite_halo()
			_ensure_affix_driver()
		return
	_elite_shield_ratio = clampf(shield_ratio,0.0,1.0)
	_elite_hp_bonus = maxf(hp_bonus,1.0)
	_elite_tempo_bonus = maxf(tempo_bonus,1.0)
	elite_tempo_scale = _elite_tempo_bonus
	is_elite = true
	if not is_node_ready():
		_elite_pending = true
		return
	_finalize_elite()

func _finalize_elite() -> void:
	var hp := health if health != null else get_node_or_null("Health") as Health
	if hp == null:
		return
	var ratio := clampf(hp.health / maxf(hp.max_health,0.001),0.0,1.0)
	if _base_max_health < 0.0:
		_base_max_health = hp.max_health
	_base_max_health *= _elite_hp_bonus
	hp.max_health = _base_max_health * realm_hp_scale
	hp.health = clampf(hp.max_health * ratio,0.0,hp.max_health)
	_sync_elite_shield(hp, 1.0)
	_refresh_tempo_speed()
	_ensure_elite_halo()
	_ensure_affix_driver()
	var model := get_node_or_null("Model") as Node3D
	if model != null and not _elite_visual_scaled:
		_elite_visual_scaled = true
		model.scale *= _elite_model_scale

func _sync_elite_shield(hp: Health, fill_fraction: float) -> void:
	hp.max_shield = roundf(hp.max_health * _elite_shield_ratio)
	hp.shield_points = hp.max_shield * clampf(fill_fraction,0.0,1.0)
	var is_regen := elite_affix == &"regen_shield"
	hp.shield_regeneration_delay = ELITE_REGEN_AFFIX_DELAY if is_regen else ELITE_SHIELD_REGEN_DELAY
	hp.shield_regeneration_rate = hp.max_shield * (ELITE_REGEN_AFFIX_FRACTION if is_regen else ELITE_SHIELD_REGEN_FRACTION)

## Patrol speed follows realm and elite tempo at half strength, multiplied by
## M5-1 Edict h4 haste; the boss phase clock never touches it.
func _refresh_tempo_speed() -> void:
	_snapshot_run_speed()
	if is_zero_approx(_base_run_speed):
		run_speed = 0.0
	else:
		var tempo := realm_tempo_scale * elite_tempo_scale
		run_speed = _base_run_speed * (1.0 + (tempo - 1.0) * 0.5) * edict_haste_scale

func _ensure_elite_halo() -> void:
	if is_instance_valid(_elite_halo):
		return
	var halo := EliteHalo.new()
	halo.name = "EliteHalo"
	halo.host = self
	halo.mesh = EnemyVfxStyle.carved_halo_mesh(
		0.40 if is_miniboss_elite else 0.28,
		0.56 if is_miniboss_elite else 0.41,
		0.095 if is_miniboss_elite else 0.072,
		16
	)
	halo.material_override = EnemyVfxStyle.make_status_material(
		2,
		Color(0.98, 0.70, 0.22) if is_miniboss_elite else Color(0.95, 0.78, 0.34),
		Color(1.0, 0.94, 0.76),
		1.0 if is_miniboss_elite else 0.85
	)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.position = Vector3(0.0, eye_height + (0.78 if is_miniboss_elite else 0.55), 0.0)
	if is_miniboss_elite:
		var crown_palette := _miniboss_crown_palette()
		var inner_ring := MeshInstance3D.new()
		inner_ring.name = "MinibossInnerCrown"
		inner_ring.mesh = EnemyVfxStyle.carved_halo_mesh(0.22, 0.32, 0.075, 12)
		inner_ring.material_override = EnemyVfxStyle.make_status_material(
			2, crown_palette["primary"], crown_palette["core"], 1.0
		)
		inner_ring.rotation_degrees = Vector3(26.0, 0.0, 18.0)
		inner_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.add_child(inner_ring)

		var aura := OmniLight3D.new()
		aura.name = "MinibossAura"
		aura.light_color = crown_palette["light"]
		aura.light_energy = 1.6
		aura.omni_range = 6.5
		halo.add_child(aura)
	if elite_affix != &"":
		var affix_ring := MeshInstance3D.new()
		affix_ring.name = "EliteAffixRing"
		var amesh := TorusMesh.new()
		amesh.inner_radius = 0.44
		amesh.outer_radius = 0.50
		amesh.rings = 6
		amesh.ring_segments = 16
		affix_ring.mesh = amesh
		var amat := StandardMaterial3D.new()
		amat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		amat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var regen_color := Color("e8a634") if enemy_realm == &"sloth" else Color("4bc2d4")
		var acol := Color("8b6ce0") if elite_affix == &"blink" else (Color("c94848") if elite_affix == &"split_shot" else regen_color)
		amat.albedo_color = Color(acol.r, acol.g, acol.b, 0.88)
		amat.emission_enabled = true
		amat.emission = acol
		amat.emission_energy_multiplier = 1.8
		affix_ring.material_override = amat
		affix_ring.rotation_degrees = Vector3(18.0, 0.0, -22.0)
		affix_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.add_child(affix_ring)
	add_child(halo)
	_elite_halo = halo

func _miniboss_crown_palette() -> Dictionary:
	match enemy_realm:
		&"sloth":
			return {
				"primary": Color(1.0, 0.72, 0.18),
				"core": Color(1.0, 0.95, 0.72),
				"light": Color("ffbe4f"),
			}
		&"wrath":
			return {
				"primary": Color(1.0, 0.28, 0.08),
				"core": Color(1.0, 0.86, 0.44),
				"light": Color("ff5e2b"),
			}
		&"fear":
			return {
				"primary": Color(0.74, 0.30, 1.0),
				"core": Color(0.96, 0.86, 1.0),
				"light": Color("b86eff"),
			}
		&"sorrow":
			return {
				"primary": Color(0.18, 0.74, 1.0),
				"core": Color(0.84, 0.98, 1.0),
				"light": Color("4dc8ff"),
			}
		_:
			return {
				"primary": Color(0.98, 0.72, 0.22),
				"core": Color(1.0, 0.94, 0.74),
				"light": Color("ffbe4f"),
			}

func _snapshot_run_speed() -> void:
	if _base_run_speed < 0.0:
		_base_run_speed = run_speed

func _snapshot_max_health() -> void:
	if _base_max_health < 0.0 and health != null:
		_base_max_health = health.max_health

func set_external_slow(source: StringName, scale: float) -> void:
	var clamped := clampf(scale, 0.05, 1.0)
	if clamped >= 0.9999:
		_external_slow_sources.erase(source)
	else:
		_external_slow_sources[source] = clamped
		if clamped < 0.85:
			notify_sloth_slow_applied(source, clamped)


func clear_external_slow(source: StringName) -> void:
	_external_slow_sources.erase(source)


func effective_external_slow_scale() -> float:
	var scale := 1.0
	for value in _external_slow_sources.values():
		scale = minf(scale, float(value))
	return scale


func _boon_move_and_slide() -> void:
	var delta := get_physics_process_delta_time()
	_sync_terrain_boundary_mask(delta)
	var bypassing_boundary := is_knockback_bypassing_terrain_boundary()
	if ledge_guard_enabled and not is_boss and not is_flying and not bypassing_boundary:
		var frame := Engine.get_physics_frames()
		if _steered_frame != frame and (is_on_floor() or (velocity.y <= 0.5 and _has_safe_floor_at(global_position))):
			var flat := Vector3(velocity.x, 0.0, velocity.z)
			var flat_speed := flat.length()
			if flat_speed > 0.05:
				var reach := clampf(flat_speed * delta * 3.0, 0.55, 1.05)
				var flat_dir := flat / flat_speed
				if not _can_step_safely(flat_dir, reach):
					if is_charging_attack():
						# Active rushes/charges must stop at hazardous lips so the charge
						# state terminates cleanly instead of surfing sideways at rush speed.
						velocity.x = 0.0
						velocity.z = 0.0
					else:
						var safe_vec := _steer_ground_velocity(flat_dir, flat_speed, {
							"force_refresh": true,
							"check_allies": false,
						})
						velocity.x = safe_vec.x
						velocity.z = safe_vec.z
	var scale_value := boon_time_scale * boon_movement_scale * effective_external_slow_scale()
	var use_ground_step := not is_flying and not bypassing_boundary
	var step_h := GroundLocomotion3D.BOSS_STEP_HEIGHT if is_boss else GroundLocomotion3D.STEP_HEIGHT
	if is_equal_approx(scale_value, 1.0):
		if use_ground_step:
			_ensure_locomotion().move_and_step(self, delta, step_h, true)
		else:
			move_and_slide()
		return
	velocity *= scale_value
	if use_ground_step:
		_ensure_locomotion().move_and_step(self, delta, step_h, true)
	else:
		move_and_slide()
	if scale_value > 0.00001:
		velocity /= scale_value


func _is_nav_map_ready(nav_map: RID) -> bool:
	return nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0 \
		and not NavigationServer3D.map_get_regions(nav_map).is_empty()


func _set_nav_target(position: Vector3) -> void:
	_nav_target_initialized = true
	if _agent.target_position.is_equal_approx(position):
		_agent.target_position = position + Vector3(0.0, -1000.0, 0.0)
	_agent.target_position = position


func _force_nav_repath(position: Vector3) -> void:
	if _agent == null:
		return
	_set_nav_target(position)


func _reset_nav_stuck_tracker() -> void:
	_nav_stuck_anchor = global_position
	_nav_stuck_anchor_set = true
	_nav_stuck_time = 0.0
	_nav_stuck_stage = 0
	_nav_unstuck_left = 0.0


func _track_target_grounding(nav_map: RID) -> void:
	if not is_instance_valid(target):
		_target_airborne_started_at = -1.0
		return
	if target.is_on_floor():
		_target_airborne_started_at = -1.0
		var snapped := NavigationServer3D.map_get_closest_point(nav_map, target.global_position)
		if Vector2(snapped.x - target.global_position.x, snapped.z - target.global_position.z).length() <= 1.05 \
				and absf(snapped.y - target.global_position.y) <= 1.35:
			_target_last_grounded_pos = snapped
	elif _target_airborne_started_at < 0.0:
		_target_airborne_started_at = SimClock.now()


func _resolve_nav_goal(raw: Vector3) -> Vector3:
	if _agent == null:
		return raw
	var nav_map := _agent.get_navigation_map()
	if not _is_nav_map_ready(nav_map):
		return raw
	_track_target_grounding(nav_map)
	var snapped := NavigationServer3D.map_get_closest_point(nav_map, raw)
	if Vector2(snapped.x - raw.x, snapped.z - raw.z).length() <= 0.85 \
			and absf(snapped.y - raw.y) <= 1.25:
		return raw
	# When the player briefly leaps across a lava trench / gap (< 0.35s airborne),
	# do not snap back to the near bank immediately: prefer predicted landing point
	# along horizontal velocity or the player's last grounded NavMesh side.
	if is_instance_valid(target) and not target.is_on_floor() \
			and Vector2(raw.x - target.global_position.x, raw.z - target.global_position.z).length() <= 1.25:
		var airborne_elapsed := (SimClock.now() - _target_airborne_started_at) if _target_airborne_started_at >= 0.0 else 0.0
		if airborne_elapsed >= 0.0 and airborne_elapsed < AIRBORNE_BANK_FALLBACK_DELAY:
			var vel_flat := Vector3(target.velocity.x, 0.0, target.velocity.z)
			if vel_flat.length() >= 1.2:
				var vel_dir := vel_flat.normalized()
				for look_t: float in [0.35, 0.65, 1.0]:
					var pred := Vector3(raw.x + vel_flat.x * look_t, raw.y, raw.z + vel_flat.z * look_t)
					var pred_nav := NavigationServer3D.map_get_closest_point(nav_map, pred)
					var forward_progress := Vector3(pred_nav.x - raw.x, 0.0, pred_nav.z - raw.z).dot(vel_dir)
					if forward_progress > 0.50 \
							and Vector2(pred_nav.x - pred.x, pred_nav.z - pred.z).length() <= 1.40 \
							and absf(pred_nav.y - pred.y) <= 2.4 \
							and _is_nav_point_reachable(nav_map, pred_nav):
						return pred_nav
			if _target_last_grounded_pos != Vector3.INF:
				var last_nav := NavigationServer3D.map_get_closest_point(nav_map, _target_last_grounded_pos)
				if _is_nav_point_reachable(nav_map, last_nav):
					return last_nav
	var frame := Engine.get_physics_frames()
	if _off_nav_raw_cache != Vector3.INF and frame - _off_nav_cache_frame < 6 \
			and _off_nav_raw_cache.distance_squared_to(raw) <= 0.5625:
		return _off_nav_goal_cache
	# Target stands off-NavMesh (e.g. an isolated shortcut landing or inside lava):
	# first trace along solid floor from target for a connected NavMesh entrance.
	var dirs: Array[Vector3] = [
		Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, -1.0),
		Vector3(1.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0),
		Vector3(1.0, 0.0, 1.0).normalized(), Vector3(-1.0, 0.0, 1.0).normalized(),
		Vector3(1.0, 0.0, -1.0).normalized(), Vector3(-1.0, 0.0, -1.0).normalized(),
	]
	var best := snapped
	var best_err := INF
	for dir: Vector3 in dirs:
		var dist := 1.0
		var ok := true
		while dist <= 8.0:
			var pt := raw + dir * dist
			if not _has_safe_floor_at(pt, raw.y):
				ok = false
				break
			var near := NavigationServer3D.map_get_closest_point(nav_map, pt)
			var err := Vector2(near.x - pt.x, near.z - pt.z).length()
			if err <= 0.85:
				if err < best_err and _is_nav_point_reachable(nav_map, near):
					best_err = err
					best = near
				break
			dist += 1.0
		if ok and best_err <= 0.85:
			_off_nav_raw_cache = raw
			_off_nav_goal_cache = best
			_off_nav_cache_frame = frame
			return best
	# Target is in a non-walkable hazard (such as lava) or airborne above a trench:
	# pick the closest bank point on the NavMesh that is actually reachable from here.
	var best_bank := snapped
	var best_bank_score := INF
	var candidates: Array[Vector3] = [snapped]
	for radius: float in [2.5, 4.5, 6.5]:
		for dir: Vector3 in dirs:
			var probe := Vector3(raw.x, global_position.y, raw.z) + dir * radius
			var near := NavigationServer3D.map_get_closest_point(nav_map, probe)
			candidates.append(near)
	for cand: Vector3 in candidates:
		if not _is_nav_point_reachable(nav_map, cand):
			continue
		var score := Vector2(cand.x - raw.x, cand.z - raw.z).length()
		if score < best_bank_score:
			best_bank_score = score
			best_bank = cand
	_off_nav_raw_cache = raw
	_off_nav_goal_cache = best_bank
	_off_nav_cache_frame = frame
	return best_bank


func _is_nav_point_reachable(nav_map: RID, point: Vector3) -> bool:
	var path := GroundLocomotion3D.query_nav_path(nav_map, global_position, point, true)
	if path.is_empty():
		return false
	var last := path[path.size() - 1]
	return Vector2(last.x - point.x, last.z - point.z).length() <= 1.25 \
		and absf(last.y - point.y) <= 1.35


func _is_holding_at_unreachable_perch(nav_map: RID, raw_goal: Vector3, nav_goal: Vector3) -> bool:
	if not _is_nav_map_ready(nav_map):
		return false
	var goal_off_nav := Vector2(nav_goal.x - raw_goal.x, nav_goal.z - raw_goal.z).length()
	# Target stands inside a lava hazard / void while enemy already holds the closest safe bank.
	if goal_off_nav > 0.95 and not _has_safe_floor_at(raw_goal, raw_goal.y):
		if Vector2(nav_goal.x - global_position.x, nav_goal.z - global_position.z).length() <= 1.05:
			return true
	if absf(raw_goal.y - global_position.y) <= 1.6:
		return false
	var path := GroundLocomotion3D.query_nav_path(nav_map, global_position, nav_goal, true)
	if path.is_empty():
		return false
	var path_end := path[path.size() - 1]
	var end_to_raw_flat := Vector2(path_end.x - raw_goal.x, path_end.z - raw_goal.z).length()
	var end_to_raw_y := absf(path_end.y - raw_goal.y)
	if end_to_raw_flat <= 1.8 and end_to_raw_y <= 1.4:
		return false
	var self_to_end := Vector2(path_end.x - global_position.x, path_end.z - global_position.z).length()
	return self_to_end <= 1.15


func _steering_exclude_rids() -> Array[RID]:
	var excl: Array[RID] = _hitbox_rids.duplicate()
	var self_rid := get_rid()
	if self_rid.is_valid():
		excl.append(self_rid)
	return excl


func _steer_ground_velocity(desired_dir: Vector3, speed: float, extra_params: Dictionary = {}) -> Vector3:
	var flat_dir := Vector3(desired_dir.x, 0.0, desired_dir.z)
	if speed <= 0.01 or flat_dir.length_squared() <= 0.0001:
		return Vector3.ZERO
	flat_dir = flat_dir.normalized()
	if is_boss or is_flying or is_knockback_bypassing_terrain_boundary() or not is_inside_tree():
		return flat_dir * speed
	var params := {
		"obstacle_mask": _nav_obstacle_mask(),
		"check_ledge_and_lava": ledge_guard_enabled,
		"check_allies": true,
		"exclude": _steering_exclude_rids(),
	}
	for k in extra_params:
		params[k] = extra_params[k]
	var steered := _ensure_steering().steer(self, flat_dir, params)
	_steered_frame = Engine.get_physics_frames()
	if steered.length_squared() <= 0.0001:
		return Vector3.ZERO
	return steered * speed


func _step_off_nav_to_safe_mesh(raw_goal: Vector3, speed: float) -> bool:
	if is_boss or is_flying or _agent == null:
		return false
	var nav_map := _agent.get_navigation_map()
	if not _is_nav_map_ready(nav_map):
		return false
	var closest := NavigationServer3D.map_get_closest_point(nav_map, global_position)
	var to_nav := Vector3(closest.x - global_position.x, 0.0, closest.z - global_position.z)
	if to_nav.length() <= 0.85:
		return false
	# Actor stands off-NavMesh (e.g. isolated shortcut landing or FlipTile):
	# close directly along verified walkable floor if reachable; else walk back onto NavMesh.
	var to_target := Vector3(raw_goal.x - global_position.x, 0.0, raw_goal.z - global_position.z)
	if absf(raw_goal.y - global_position.y) <= 0.9 and to_target.length() > 0.35 and to_target.length() <= 6.5:
		var t_dir := to_target.normalized()
		if _is_walkable_corridor(t_dir, to_target.length() - 0.25):
			velocity.x = t_dir.x * speed
			velocity.z = t_dir.z * speed
			return true
	var return_dir := _pick_off_nav_return_direction(nav_map)
	if return_dir.length_squared() > 0.01:
		_nav_unstuck_dir = return_dir
		_nav_unstuck_left = 0.45
		velocity.x = return_dir.x * speed
		velocity.z = return_dir.z * speed
		return true
	_stop()
	return true


func _move_to(position: Vector3, speed: float) -> void:
	var delta := get_physics_process_delta_time()
	var frame := Engine.get_physics_frames()
	if frame - _nav_last_move_frame > 2:
		_reset_nav_stuck_tracker()
	_nav_last_move_frame = frame
	var nav_goal := _resolve_nav_goal(position)
	if _nav_unstuck_left > 0.0:
		_nav_unstuck_left = maxf(0.0, _nav_unstuck_left - delta)
		var move_vec := _steer_ground_velocity(_nav_unstuck_dir, speed)
		velocity.x = move_vec.x
		velocity.z = move_vec.z
		if _nav_unstuck_left <= 0.0:
			_force_nav_repath(nav_goal)
		return
	if _step_off_nav_to_safe_mesh(position, speed):
		return
	var path_empty := _agent.get_current_navigation_path().is_empty()
	var needs_repath := not _nav_target_initialized \
		or _agent.target_position.distance_to(nav_goal) > 0.5 \
		or (path_empty and global_position.distance_to(nav_goal) > maxf(_agent.target_desired_distance, 0.6))
	if needs_repath:
		_set_nav_target(nav_goal)
	var nav_map := _agent.get_navigation_map()
	if _is_holding_at_unreachable_perch(nav_map, position, nav_goal):
		_stop()
		_reset_nav_stuck_tracker()
		return
	if _agent.is_navigation_finished():
		_stop()
		var goal_gap := Vector2(position.x - global_position.x, position.z - global_position.z).length()
		if goal_gap > maxf(_agent.target_desired_distance, 0.9) and absf(position.y - global_position.y) <= 1.5:
			_update_nav_stuck_watchdog(delta, position, nav_goal, speed)
		return
	var step_dist := maxf(speed * delta, 0.05)
	var flat := _resolve_horizontal_nav_offset(nav_goal, step_dist)
	if flat.length() <= 0.005:
		_stop()
		var goal_gap := Vector2(position.x - global_position.x, position.z - global_position.z).length()
		if goal_gap > maxf(_agent.target_desired_distance, 0.9) and absf(position.y - global_position.y) <= 1.5:
			_update_nav_stuck_watchdog(delta, position, nav_goal, speed)
		return
	var move_vec := _steer_ground_velocity(flat.normalized(), speed)
	velocity.x = move_vec.x
	velocity.z = move_vec.z
	_update_nav_stuck_watchdog(delta, position, nav_goal, speed)


func _move_or_direct(position: Vector3, speed: float) -> void:
	if _agent != null and _is_nav_map_ready(_agent.get_navigation_map()):
		_move_to(position, speed)
		return
	var flat := Vector3(position.x - global_position.x, 0.0, position.z - global_position.z)
	if flat.length_squared() < 0.0001:
		_stop()
		return
	var move_vec := _steer_ground_velocity(flat.normalized(), speed)
	velocity.x = move_vec.x
	velocity.z = move_vec.z


func _update_nav_stuck_watchdog(delta: float, raw_goal: Vector3, nav_goal: Vector3, speed: float) -> void:
	if is_boss or is_flying or not is_on_floor() or speed <= 0.15:
		return
	if not _nav_stuck_anchor_set:
		_nav_stuck_anchor = global_position
		_nav_stuck_anchor_set = true
		return
	if global_position.distance_to(_nav_stuck_anchor) >= 0.35:
		_nav_stuck_anchor = global_position
		_nav_stuck_time = 0.0
		_nav_stuck_stage = 0
		return
	_nav_stuck_time += delta
	if _nav_stuck_time >= 0.45 and _nav_stuck_stage < 1:
		_nav_stuck_stage = 1
		var nav_map := _agent.get_navigation_map()
		if _is_nav_map_ready(nav_map):
			var closest := NavigationServer3D.map_get_closest_point(nav_map, global_position)
			var to_nav := Vector3(closest.x - global_position.x, 0.0, closest.z - global_position.z)
			if to_nav.length() > 0.85:
				var return_dir := _pick_off_nav_return_direction(nav_map)
				if return_dir.length_squared() > 0.01:
					_nav_unstuck_dir = return_dir
					_nav_unstuck_left = 0.65
					return
				# Off-NavMesh behind an open gap (e.g. open FlipTile): wait safely until walkable.
				_nav_stuck_time = 0.0
				_nav_stuck_stage = 0
				return
			# On NavMesh at edge while target stands on a connected off-NavMesh slab.
			if _agent.is_navigation_finished():
				var goal_nav := NavigationServer3D.map_get_closest_point(nav_map, raw_goal)
				var goal_off_nav := Vector2(goal_nav.x - raw_goal.x, goal_nav.z - raw_goal.z).length()
				if goal_off_nav > 0.85 and absf(raw_goal.y - global_position.y) <= 0.9:
					var direct := Vector3(raw_goal.x - global_position.x, 0.0, raw_goal.z - global_position.z)
					if direct.length() > 0.5:
						var d := direct.normalized()
						if _is_walkable_corridor(d, minf(direct.length() - 0.3, 1.8)):
							_nav_unstuck_dir = d
							_nav_unstuck_left = 0.55
							return
		_force_nav_repath(nav_goal)
		var tangent := _pick_unstuck_direction(nav_goal)
		if tangent.length_squared() > 0.01:
			_nav_unstuck_dir = tangent
			_nav_unstuck_left = 0.46
			_nav_unstuck_sign = -_nav_unstuck_sign
			return
	if _nav_stuck_time >= 1.05 and _nav_stuck_stage < 2:
		_nav_stuck_stage = 2
		_force_nav_repath(nav_goal)
		var alt := _pick_unstuck_direction(nav_goal)
		if alt.length_squared() > 0.01:
			_nav_unstuck_dir = alt
			_nav_unstuck_left = 0.42
			_nav_unstuck_sign = -_nav_unstuck_sign
			return
	if _nav_stuck_time >= 1.55:
		_try_safe_nav_recover(nav_goal)
		_nav_stuck_anchor = global_position
		_nav_stuck_time = 0.0
		_nav_stuck_stage = 0


func _is_walkable_corridor(flat_dir: Vector3, length: float) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var ray := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.45,
		global_position + Vector3.UP * 0.45 + flat_dir * minf(length, 1.4),
		_nav_obstacle_mask()
	)
	if not space.intersect_ray(ray).is_empty():
		return false
	var step := 0.5
	while step <= length:
		if not _has_safe_floor_at(global_position + flat_dir * step):
			return false
		step += 0.6
	return _has_safe_floor_at(global_position + flat_dir * length)


func _pick_off_nav_return_direction(nav_map: RID) -> Vector3:
	var best_dir := Vector3.ZERO
	var best_score := INF
	var dirs: Array[Vector3] = [
		Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, -1.0),
		Vector3(1.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0),
		Vector3(1.0, 0.0, 1.0).normalized(), Vector3(-1.0, 0.0, 1.0).normalized(),
		Vector3(1.0, 0.0, -1.0).normalized(), Vector3(-1.0, 0.0, -1.0).normalized(),
	]
	for dir in dirs:
		if not _is_walkable_corridor(dir, 1.4):
			continue
		var side := Vector3(-dir.z, 0.0, dir.x)
		var centered := _has_safe_floor_at(global_position + dir * 0.9 + side * 0.35) \
			and _has_safe_floor_at(global_position + dir * 0.9 - side * 0.35)
		# March along continuous walkable floor so we only score NavMesh points actually reachable
		# on foot, never Euclidean-closer islands across an abyss.
		var furthest := global_position + dir * 1.4
		var step := 2.0
		while step <= 6.8:
			var pt := global_position + dir * step
			if not _has_safe_floor_at(pt):
				break
			furthest = pt
			var snap := NavigationServer3D.map_get_closest_point(nav_map, pt)
			if Vector2(snap.x - pt.x, snap.z - pt.z).length() <= 0.85:
				break
			step += 0.6
		var nav_pt := NavigationServer3D.map_get_closest_point(nav_map, furthest)
		var score := Vector2(nav_pt.x - furthest.x, nav_pt.z - furthest.z).length() + (0.0 if centered else 0.75)
		if score < best_score:
			best_score = score
			best_dir = dir
	return best_dir


func _pick_unstuck_direction(goal_pos: Vector3) -> Vector3:
	# Use capsule-swept ContextSteering3D instead of zero-width rays so escape
	# routes always clear the actor's real collision footprint and avoid lava/ledges.
	var base := Vector3.ZERO
	if _agent != null:
		var nav_map := _agent.get_navigation_map()
		if _is_nav_map_ready(nav_map):
			var path := GroundLocomotion3D.query_nav_path(nav_map, global_position, goal_pos, true)
			for i in range(1, path.size()):
				var step_flat := Vector3(path[i].x - global_position.x, 0.0, path[i].z - global_position.z)
				if step_flat.length() >= 0.35:
					base = step_flat.normalized()
					break
	if base.length_squared() < 0.001:
		base = Vector3(goal_pos.x - global_position.x, 0.0, goal_pos.z - global_position.z)
		if base.length_squared() < 0.001:
			base = Vector3.FORWARD
		else:
			base = base.normalized()
	var wall_avoid := Vector3.ZERO
	if is_on_wall():
		wall_avoid = get_wall_normal()
	var steering := _ensure_steering()
	steering.handedness = _nav_unstuck_sign
	return steering.steer(self, base, {
		"obstacle_mask": _nav_obstacle_mask(),
		"check_ledge_and_lava": ledge_guard_enabled,
		"check_allies": true,
		"exclude": _steering_exclude_rids(),
		"wall_avoid_normal": wall_avoid,
		"force_refresh": true,
	})


func _try_safe_nav_recover(nav_goal: Vector3) -> bool:
	var nav_map := _agent.get_navigation_map()
	if not _is_nav_map_ready(nav_map):
		return false
	var target_pt := NavigationServer3D.map_get_closest_point(nav_map, global_position)
	var flat_dist := Vector2(target_pt.x - global_position.x, target_pt.z - global_position.z).length()
	# If already on the NavMesh but physically snagged on a ramp lip or corner, advance
	# along the active NavMesh path by a short verified step.
	if flat_dist < 0.12:
		var path := GroundLocomotion3D.query_nav_path(nav_map, global_position, nav_goal, true)
		var found := false
		for i in range(1, path.size()):
			var d := Vector2(path[i].x - global_position.x, path[i].z - global_position.z).length()
			if d >= 0.45 and d <= 2.1:
				target_pt = path[i]
				flat_dist = d
				found = true
				break
			elif d > 2.1:
				var seg := Vector3(path[i].x - global_position.x, 0.0, path[i].z - global_position.z).normalized()
				target_pt = NavigationServer3D.map_get_closest_point(nav_map, global_position + seg * 1.1)
				flat_dist = Vector2(target_pt.x - global_position.x, target_pt.z - global_position.z).length()
				found = flat_dist >= 0.25 and flat_dist <= 2.2
				break
		if not found:
			return false
	if flat_dist < 0.12 or flat_dist > 2.4:
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var wall := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.6,
		Vector3(target_pt.x, global_position.y + 0.6, target_pt.z),
		_nav_obstacle_mask()
	)
	if not space.intersect_ray(wall).is_empty():
		return false
	var mid := (global_position + Vector3(target_pt.x, global_position.y, target_pt.z)) * 0.5
	if not _has_safe_floor_at(mid, global_position.y):
		return false
	var ground := PhysicsRayQueryParameters3D.create(
		Vector3(target_pt.x, global_position.y + 1.2, target_pt.z),
		Vector3(target_pt.x, global_position.y - 1.2, target_pt.z),
		CollisionLayers.WORLD
	)
	var support := space.intersect_ray(ground)
	if not _is_safe_floor_hit(support, global_position.y, 0.85):
		return false
	var dest := Vector3(target_pt.x, (support.position as Vector3).y + 0.03, target_pt.z)
	for offset: Vector3 in [Vector3(0.30, 0, 0), Vector3(-0.30, 0, 0), Vector3(0, 0, 0.30), Vector3(0, 0, -0.30)]:
		if not _has_safe_floor_at(dest + offset, (support.position as Vector3).y):
			return false
	if _nav_recover_capsule == null:
		_nav_recover_capsule = CapsuleShape3D.new()
		_nav_recover_capsule.radius = 0.36
		_nav_recover_capsule.height = 1.9
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = _nav_recover_capsule
	clearance.transform = Transform3D(Basis.IDENTITY, dest + Vector3.UP * 0.98)
	clearance.collision_mask = _nav_obstacle_mask() | CollisionLayers.ACTORS | CollisionLayers.ENEMIES
	var excl: Array[RID] = _hitbox_rids.duplicate()
	excl.append(get_rid())
	clearance.exclude = excl
	if not space.intersect_shape(clearance, 1).is_empty():
		return false
	global_position = dest
	_force_nav_repath(nav_goal)
	return true


func _safe_retreat_step(away_flat: Vector3, speed: float) -> bool:
	var flat := Vector3(away_flat.x, 0.0, away_flat.z)
	if flat.length_squared() < 0.0001:
		_stop()
		return false
	var base := flat.normalized()
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	var obs_mask := _nav_obstacle_mask()
	for deg: float in [0.0, 35.0, -35.0, 70.0, -70.0]:
		var dir := base.rotated(Vector3.UP, deg_to_rad(deg))
		if space != null:
			var wall_ray := PhysicsRayQueryParameters3D.create(
				global_position + Vector3.UP * 0.5,
				global_position + Vector3.UP * 0.5 + dir * 0.85,
				obs_mask
			)
			if not space.intersect_ray(wall_ray).is_empty():
				continue
		if not _can_step_safely(dir, 0.85):
			continue
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		return true
	_stop()
	return false


func _has_horizontal_wall_collision(exclude_node: Object = null) -> bool:
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var collider := col.get_collider()
		if collider == null or collider == exclude_node:
			continue
		if absf(col.get_normal().y) >= 0.5:
			continue
		var obj := collider as CollisionObject3D
		if obj != null and (obj.collision_layer & (CollisionLayers.WORLD | CollisionLayers.ENEMY_TERRAIN_BOUNDARY)):
			return true
	return false


func _probe_safe_floor_y(point: Vector3, reference_y: float, max_step := 1.5) -> float:
	if not is_inside_tree():
		return reference_y
	var space := get_world_3d().direct_space_state
	if space == null:
		return reference_y
	var ray := PhysicsRayQueryParameters3D.create(
		Vector3(point.x, reference_y + 1.4, point.z),
		Vector3(point.x, reference_y - maxf(max_step + 0.6, 1.8), point.z),
		CollisionLayers.WORLD
	)
	var hit := space.intersect_ray(ray)
	if not _is_safe_floor_hit(hit, reference_y, max_step):
		return INF
	return (hit.position as Vector3).y


func _resolve_horizontal_nav_offset(target_pos: Vector3, step_dist: float) -> Vector3:
	# Trigger NavigationAgent3D path calculation/update before inspecting path points.
	var next_point := _agent.get_next_path_position()
	var path := _agent.get_current_navigation_path()
	if path.size() >= 2:
		# Godot's NavigationAgent3D checks 3D Euclidean distance to waypoints. On elevated
		# pedestals backed by a y=0 proxy floor (vertical gap > path_desired_distance),
		# current_navigation_path_index stays pinned at 0 (path[0] behind the actor).
		# Always advance past path[0] and any intermediate waypoint already passed in XZ.
		var reach_xz := maxf(step_dist, _agent.path_desired_distance)
		var i := maxi(_agent.get_current_navigation_path_index(), 1)
		while i < path.size():
			var wp_flat := Vector3(path[i].x - global_position.x, 0.0, path[i].z - global_position.z)
			var wp_dist := wp_flat.length()
			if i + 1 < path.size():
				if wp_dist <= reach_xz:
					i += 1
					continue
				var seg := Vector3(path[i + 1].x - path[i].x, 0.0, path[i + 1].z - path[i].z)
				if seg.length_squared() > 0.0001 and wp_flat.dot(seg) <= 0.0 and wp_dist <= 1.25:
					i += 1
					continue
			if wp_dist > step_dist:
				return wp_flat
			i += 1
	else:
		var flat := Vector3(next_point.x - global_position.x, 0.0, next_point.z - global_position.z)
		if flat.length() > step_dist:
			return flat
	var to_target := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
	var to_len := to_target.length()
	if to_len > step_dist and to_len <= 1.65 and absf(target_pos.y - global_position.y) < 0.65 \
			and _is_walkable_corridor(to_target / to_len, to_len):
		return to_target
	return Vector3.ZERO


func _stop() -> void:
	velocity.x = 0.0
	velocity.z = 0.0


func _is_safe_floor_hit(hit: Dictionary, reference_y: float, max_step := 0.75) -> bool:
	if hit.is_empty() or hit.normal.y < 0.68:
		return false
	if absf(hit.position.y - reference_y) > max_step:
		return false
	var collider: Object = hit.collider
	if collider is Node:
		var node := collider as Node
		if node.has_meta("walkable_surface") and not bool(node.get_meta("walkable_surface")):
			return false
		if node.has_meta("lava_hazard") and bool(node.get_meta("lava_hazard")):
			return false
	return true


func _has_safe_floor_at(point: Vector3, reference_y := INF) -> bool:
	if not is_inside_tree():
		return true
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var ref_y := global_position.y if is_inf(reference_y) else reference_y
	if terrain_boundary_enabled and not is_knockback_bypassing_terrain_boundary():
		var hazard_ray := PhysicsRayQueryParameters3D.create(
			Vector3(point.x, ref_y + 1.2, point.z),
			Vector3(point.x, ref_y - 0.9, point.z),
			CollisionLayers.ENEMY_TERRAIN_BOUNDARY
		)
		var hazard_hit := space.intersect_ray(hazard_ray)
		if not hazard_hit.is_empty():
			var h_col: Object = hazard_hit.collider
			if h_col is Node and bool((h_col as Node).get_meta("lava_hazard", false)):
				return false
	var ray := PhysicsRayQueryParameters3D.create(
		Vector3(point.x, ref_y + 0.9, point.z),
		Vector3(point.x, ref_y - 1.1, point.z),
		CollisionLayers.WORLD
	)
	return _is_safe_floor_hit(space.intersect_ray(ray), ref_y)


func _can_step_safely(flat_dir: Vector3, reach: float) -> bool:
	if is_inside_tree():
		var space := get_world_3d().direct_space_state
		if space != null:
			var origin := global_position + Vector3.UP * 0.45
			var wall_ray := PhysicsRayQueryParameters3D.create(
				origin, origin + flat_dir * reach, _nav_obstacle_mask()
			)
			var wall_hit := space.intersect_ray(wall_ray)
			if not wall_hit.is_empty():
				var col_obj := wall_hit.collider as CollisionObject3D
				if col_obj != null and (col_obj.collision_layer & CollisionLayers.ENEMY_TERRAIN_BOUNDARY) != 0:
					return false
				# A static wall/pillar/cover blocks the capsule from falling past it; only verify floor
				# up to the wall so obstacles are never misread as abyss drops. Exclude AnimatableBody3D
				# (which inherits StaticBody3D, e.g. rotated open flip traps) so hazards stay guarded.
				if wall_hit.collider is StaticBody3D and not (wall_hit.collider is AnimatableBody3D):
					var hit_pos: Vector3 = wall_hit.position
					var hit_dist := Vector2(hit_pos.x - global_position.x, hit_pos.z - global_position.z).length()
					if hit_dist <= 0.40:
						return true
					return _has_safe_floor_at(global_position + flat_dir * (hit_dist - 0.15))
	if not _has_safe_floor_at(global_position + flat_dir * reach):
		return false
	if reach > 0.6 and not _has_safe_floor_at(global_position + flat_dir * (reach * 0.5)):
		return false
	return true


func _face(direction: Vector3, delta: float) -> void:
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	var yaw := atan2(-direction.x, -direction.z)
	rotation.y = lerp_angle(rotation.y, yaw, minf(turn_speed * delta, 1.0))


func _update_animation() -> void:
	var moving := Vector2(velocity.x, velocity.z).length() > 0.3
	var anim := "Idle"
	match state:
		State.CHASE, State.SEEK:
			anim = "Run_Gun" if moving else "Idle"
		State.ENGAGE:
			anim = "Walk_Shoot" if moving else "Idle_Shoot"
		State.COVER:
			anim = "Run_Gun" if moving else "Duck"
		State.FLEE:
			anim = "Run_Gun" if moving else "Idle"
	if _anim.current_animation != anim:
		_anim.play(anim, 0.15)


func _eye() -> Vector3:
	return global_position + Vector3.UP * eye_height


func _target_point() -> Vector3:
	return target.global_position + Vector3.UP * AIM_HEIGHT


func _distance_to_target() -> float:
	return global_position.distance_to(target.global_position)


func _flat_distance_to_target() -> float:
	if not is_instance_valid(target):
		return INF
	return Vector2(target.global_position.x - global_position.x, target.global_position.z - global_position.z).length()


func _vertical_gap_to_target() -> float:
	if not is_instance_valid(target):
		return INF
	return absf(target.global_position.y - global_position.y)


func _is_target_in_attack_range(max_range: float = -1.0, max_height_diff: float = -1.0) -> bool:
	if not is_instance_valid(target):
		return false
	var limit := engage_range if max_range < 0.0 else max_range
	var v_limit := max_attack_vertical_diff if max_height_diff < 0.0 else max_height_diff
	return _flat_distance_to_target() <= limit and _vertical_gap_to_target() <= v_limit


func _has_clear_sight_to_target(max_range: float = -1.0, max_height_diff: float = -1.0) -> bool:
	if not is_instance_valid(target):
		return false
	if max_range >= 0.0 and not _is_target_in_attack_range(max_range, max_height_diff):
		return false
	var query := PhysicsRayQueryParameters3D.create(_eye(), _target_point(), CollisionLayers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


static func _random_in_cone(direction: Vector3, half_angle: float) -> Vector3:
	var side := direction.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = direction.cross(Vector3.RIGHT)
	side = side.normalized()
	var tilted := direction.rotated(side, randf() * half_angle)
	return tilted.rotated(direction, randf() * TAU).normalized()


func enable_crystal_feedback(value: int) -> void:
	sin_type = value
	if not health.after_damage.is_connected(_crystal_damage):
		health.after_damage.connect(_crystal_damage)

func _crystal_damage(context: Dictionary) -> void:
	if float(context.get("dealt",0.0)) <= 0.0:
		return
	var killed: bool = context.get("killed",false)
	var point: Vector3 = global_position + Vector3.UP * eye_height * 0.6 if killed else context.get("position",global_position+Vector3.UP)
	if CrystalBurst.spawn(get_parent(),point,sin_type,&"death" if killed else &"hit",context.get("direction",Vector3.UP)) != null:
		crystal_bursts += 1


func _ensure_counter_driver() -> void:
	if not is_instance_valid(_counter_driver):
		var existing := get_node_or_null("CounterStatusDriver") as CounterStatusDriver
		if existing != null:
			_counter_driver = existing
		else:
			_counter_driver = CounterStatusDriver.new()
			_counter_driver.name = "CounterStatusDriver"
			_counter_driver.host = self
			add_child(_counter_driver)
	var h: Health = health if health != null else get_node_or_null("Health") as Health
	if h != null and not h.before_damage.is_connected(_on_counter_before_damage):
		h.before_damage.connect(_on_counter_before_damage)


func _tick_counter_status(delta: float) -> void:
	var h: Health = health if health != null else get_node_or_null("Health") as Health
	if state == State.DEAD or state == State.FLEE or (h != null and h.is_dead()):
		if not _bastion_sources.is_empty() or bastion_armor_reduction > 0.0:
			_bastion_sources.clear()
			bastion_armor_reduction = 0.0
		if is_instance_valid(_bastion_halo):
			_bastion_halo.visible = false
		return

	var step := delta * maxf(boon_time_scale, 0.0)
	if counter_vulnerable_left > 0.0:
		counter_vulnerable_left = maxf(0.0, counter_vulnerable_left - step)
		if counter_vulnerable_left <= 0.0:
			counter_vulnerable_bonus = 0.0
	if bastion_stripped_left > 0.0:
		bastion_stripped_left = maxf(0.0, bastion_stripped_left - step)
		if bastion_stripped_left <= 0.0:
			bastion_break_bonus = 0.0
			_recompute_bastion_armor()
	if _sloth_interrupt_cooldown > 0.0:
		_sloth_interrupt_cooldown = maxf(0.0, _sloth_interrupt_cooldown - step)

	var pruned := false
	for id in _bastion_sources.keys():
		var entry: Dictionary = _bastion_sources[id]
		var wref: WeakRef = entry.get("ref")
		var src: Object = wref.get_ref() as Object if wref != null else null
		if src == null or not is_instance_valid(src):
			_bastion_sources.erase(id)
			pruned = true
		elif src is Enemy:
			var se := src as Enemy
			var sh: Health = se.health if se.health != null else se.get_node_or_null("Health") as Health
			if se.state == State.DEAD or se.state == State.FLEE or (sh != null and sh.is_dead()):
				_bastion_sources.erase(id)
				pruned = true
	if pruned:
		_recompute_bastion_armor()

	_update_bastion_halo(step)


func _update_bastion_halo(step: float) -> void:
	var active := bastion_armor_reduction > 0.0 and bastion_stripped_left <= 0.0
	if active:
		if not is_instance_valid(_bastion_halo):
			_bastion_halo = RealmCounterVfx.build_bastion_halo()
			add_child(_bastion_halo)
		_bastion_halo.visible = true
		if not boon_stunned and step > 0.0:
			_bastion_halo.rotate_y(step * 1.4)
			var mat := _bastion_halo.material_override as ShaderMaterial
			if mat != null:
				var cur_age: Variant = mat.get_shader_parameter("age")
				mat.set_shader_parameter("age", (float(cur_age) if cur_age != null else 0.0) + step)
	elif is_instance_valid(_bastion_halo):
		_bastion_halo.visible = false


func _on_counter_before_damage(ctx: Dictionary) -> void:
	if bool(ctx.get("cancelled", false)):
		return
	var is_true_dmg := bool(ctx.get("true_damage", false))
	if bastion_armor_reduction > 0.0 and bastion_stripped_left <= 0.0 and not is_true_dmg:
		ctx.damage = float(ctx.damage) * (1.0 - bastion_armor_reduction)
		ctx["bastion_mitigated"] = true
	if counter_vulnerable_left > 0.0 and counter_vulnerable_bonus > 0.0:
		ctx.damage = float(ctx.damage) * (1.0 + counter_vulnerable_bonus)
		ctx["counter_vulnerable_applied"] = true
	if bastion_stripped_left > 0.0 and bastion_break_bonus > 0.0 and ctx.get("tag", &"") != &"wrath_bastion_break":
		ctx.damage = float(ctx.damage) * (1.0 + bastion_break_bonus)
		ctx["bastion_break_applied"] = true
	if enemy_realm == &"sorrow" and is_casting_channel() and not is_true_dmg:
		var is_crit_or_weakpoint := bool(ctx.get("critical", false)) \
			or bool(ctx.get("fear_critical", false)) \
			or int(ctx.get("fear_flaw", -1)) >= 0 \
			or int(ctx.get("body_part", Hitbox.BodyPart.BODY)) == Hitbox.BodyPart.HEAD
		if is_crit_or_weakpoint and not bool(ctx.get("fear_counter_applied", false)):
			if interrupt_cast_by_fear(ctx):
				ctx.damage = float(ctx.damage) * 1.35
				ctx["counter_trigger"] = &"fear_counters_sorrow"
				ctx["fear_counter_applied"] = true
				counter_trigger_log.append({
					"counter": &"fear_counters_sorrow",
					"source": ctx.get("source"),
					"bonus": 0.35,
				})
				RealmCounterVfx.spawn_counter_burst(get_parent(), global_position, &"fear_vs_sorrow", "破招打断 +35%")


func is_charging_attack() -> bool:
	return false


func is_casting_channel() -> bool:
	return false


func is_fear_fragile_swarm() -> bool:
	return false


func apply_counter_vulnerability(duration: float, bonus: float, tag: StringName = &"") -> void:
	if duration <= 0.0 or bonus <= 0.0:
		return
	counter_vulnerable_left = maxf(counter_vulnerable_left, duration)
	counter_vulnerable_bonus = maxf(counter_vulnerable_bonus, bonus)
	if tag != &"":
		counter_trigger_log.append({"counter": tag, "bonus": bonus, "duration": duration})


func set_bastion_source(source: Object, reduction: float) -> void:
	if is_boss or source == null or not is_instance_valid(source):
		return
	var clamped := clampf(reduction, 0.0, 0.75)
	var id := source.get_instance_id()
	if clamped <= 0.0:
		_bastion_sources.erase(id)
	else:
		_bastion_sources[id] = {"ref": weakref(source), "reduction": clamped}
	_recompute_bastion_armor()


func clear_bastion_source(source: Object) -> void:
	if source == null:
		return
	var id := source.get_instance_id()
	if _bastion_sources.erase(id):
		_recompute_bastion_armor()


func _recompute_bastion_armor() -> void:
	if bastion_stripped_left > 0.0:
		bastion_armor_reduction = 0.0
		return
	var best := 0.0
	for entry in _bastion_sources.values():
		best = maxf(best, float(entry.get("reduction", 0.0)))
	bastion_armor_reduction = best


func strip_bastion_armor(attacker: Node, wall_slammed := false) -> bool:
	if is_boss or bastion_stripped_left > 0.0 or bastion_armor_reduction <= 0.0:
		return false
	_bastion_sources.clear()
	bastion_armor_reduction = 0.0
	bastion_stripped_left = 3.5
	bastion_break_bonus = 0.25
	if is_instance_valid(_bastion_halo):
		_bastion_halo.visible = false
	var bonus_damage := 24.0 if wall_slammed else 18.0
	counter_trigger_log.append({
		"counter": &"wrath_counters_sloth",
		"attacker": attacker,
		"wall_slammed": wall_slammed,
		"bonus_damage": bonus_damage,
	})
	var h: Health = health if health != null else get_node_or_null("Health") as Health
	if h != null and not h.is_dead():
		h.apply_damage(bonus_damage, Hitbox.BodyPart.BODY, attacker, {
			"tag": &"wrath_bastion_break",
			"true_damage": true,
			"proc_depth": 2,
		})
	RealmCounterVfx.spawn_counter_burst(get_parent(), global_position, &"wrath_vs_sloth", "破阵剥甲 +25%")
	return true


func notify_sloth_slow_applied(source_tag: StringName, slow_scale: float) -> bool:
	if is_boss or enemy_realm != &"wrath" or not is_charging_attack() or _sloth_interrupt_cooldown > 0.0:
		return false
	_sloth_interrupt_cooldown = 0.6
	return interrupt_charge_by_sloth(source_tag, slow_scale)


func interrupt_charge_by_sloth(_source_tag: StringName, _slow_scale: float) -> bool:
	return false


func interrupt_cast_by_fear(_ctx: Dictionary) -> bool:
	return false


func on_sorrow_chain_counter(_source: Node) -> void:
	pass


## Presentation-only crystal ring. Realm subclasses own their death callbacks,
## so the halo also retires itself once the host is dead.
class EliteHalo extends MeshInstance3D:
	var host: Enemy

	func _process(delta: float) -> void:
		if not is_instance_valid(host) or host.health.is_dead():
			queue_free()
			return
		if host.boon_stunned or host.boon_time_scale <= 0.0:
			return
		rotate_y(delta * host.boon_time_scale * ELITE_HALO_SPIN)
