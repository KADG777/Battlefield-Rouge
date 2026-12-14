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
@export var sight_range := 45.0
## Where it looks and shoots from, above its feet. A taller body raises this.
@export var eye_height := 1.55
@export var sight_fov_deg := 120.0
@export var hearing_range := 35.0

@export_category("Combat")
@export var engage_range := 25.0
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
@onready var _anim: AnimationPlayer = $Model/AnimationPlayer
@onready var _audio: AudioStreamPlayer3D = $GunAudio


var boon_movement_scale := 1.0
var _external_slow_sources: Dictionary = {}
var boon_time_scale := 1.0
var boon_stunned := false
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
		_ensure_counter_driver()
		if not is_equal_approx(realm_tempo_scale, 1.0):
			set_realm_tempo(realm_tempo_scale)
		if not is_equal_approx(edict_haste_scale, 1.0):
			apply_edict_haste(edict_haste_scale)
		if _elite_pending:
			_elite_pending = false
			_finalize_elite()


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


func setup(p_target: CharacterBody3D, p_cover_points: Array[CoverPoint],
		p_firing_board: FiringPositionBoard = null) -> void:
	target = p_target
	cover_points = p_cover_points
	_firing_board = p_firing_board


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
		_impact_left -= delta
		velocity.x = _impact_velocity.x
		velocity.z = _impact_velocity.z
		_impact_velocity = _impact_velocity.move_toward(Vector3.ZERO, IMPACT_DECAY * delta)
		_boon_move_and_slide()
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
			if _sees_target and _distance_to_target() <= engage_range:
				_enter_engage()
			elif _agent.is_navigation_finished() and not _sees_target and _seek_retry <= 0.0:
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
	var distance := _distance_to_target()
	if distance > engage_range * 1.2:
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
	var side := global_basis.x * _strafe_dir * strafe_speed
	velocity.x = side.x
	velocity.z = side.z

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


func _update_sight() -> void:
	var to_target := _target_point() - _eye()
	_sees_target = false
	if to_target.length() > sight_range:
		return
	# Before the first alert the enemy only sees inside its view cone.
	if state == State.IDLE:
		var forward := -global_basis.z
		if forward.angle_to(Vector3(to_target.x, 0.0, to_target.z)) > deg_to_rad(sight_fov_deg * 0.5):
			return
	var query := PhysicsRayQueryParameters3D.create(_eye(), _target_point(), CollisionLayers.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	_sees_target = hit.is_empty()
	if _sees_target:
		_last_known = target.global_position


func _alert(position: Vector3) -> void:
	_last_known = position
	_react_left = reaction_time
	_release_firing_position()
	state = State.CHASE


func _enter_engage() -> void:
	state = State.ENGAGE
	_sight_lost = 0.0
	_react_left = maxf(_react_left, reaction_time * 0.5)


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


## Candidates: the zone's cover points, then a fixed-direction ring around the
## target. No random numbers, so the same battlefield picks the same spot.
func _find_firing_position() -> bool:
	var map := get_world_3d().navigation_map
	# Authored scenes and tests may alert an actor before the first server sync.
	# Retry through the existing CHASE/seek cadence once the map is available.
	if not map.is_valid() or NavigationServer3D.map_get_iteration_id(map) == 0:
		return false
	var aim := _seek_center + Vector3.UP * AIM_HEIGHT
	var best := Vector3.INF
	var best_score := INF
	var rays := 0
	for candidate in _candidate_positions():
		if rays >= seek_max_rays:
			break
		var point := NavigationServer3D.map_get_closest_point(map, candidate)
		if point.distance_to(candidate) > seek_nav_snap:
			continue
		var player_gap := Vector2(point.x - _seek_center.x, point.z - _seek_center.z).length()
		if player_gap < seek_min_player_distance or player_gap > seek_max_player_distance:
			continue
		if _firing_board != null and _firing_board.is_taken(point, seek_spacing, self):
			continue
		var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * eye_height, aim, CollisionLayers.WORLD)
		rays += 1
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			continue
		var score := Vector2(point.x - global_position.x, point.z - global_position.z).length()
		if _cover_near(point):
			score -= seek_cover_bonus
		if score < best_score:
			best = point
			best_score = score
	if best == Vector3.INF:
		return false
	_seek_goal = best
	firing_position = best
	if _firing_board != null:
		_firing_board.claim(self, best)
	return true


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
	projectile.max_distance = sight_range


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
		global_position = Vector3(dest.x, floor_hit.position.y + 0.05, dest.z)
		return true
	return false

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
		var inner_ring := MeshInstance3D.new()
		inner_ring.name = "MinibossInnerCrown"
		inner_ring.mesh = EnemyVfxStyle.carved_halo_mesh(0.22, 0.32, 0.075, 12)
		inner_ring.material_override = EnemyVfxStyle.make_status_material(
			2, Color(0.28, 0.86, 1.0), Color(0.84, 0.98, 1.0), 1.0
		)
		inner_ring.rotation_degrees = Vector3(26.0, 0.0, 18.0)
		inner_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.add_child(inner_ring)

		var aura := OmniLight3D.new()
		aura.name = "MinibossAura"
		aura.light_color = Color("ffbe4f")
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
		var acol := Color("8b6ce0") if elite_affix == &"blink" else (Color("c94848") if elite_affix == &"split_shot" else Color("4bc2d4"))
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
	var scale_value := boon_time_scale * boon_movement_scale * effective_external_slow_scale()
	if is_equal_approx(scale_value, 1.0):
		move_and_slide()
		return
	velocity *= scale_value
	move_and_slide()
	if scale_value > 0.00001:
		velocity /= scale_value

func _set_nav_target(position: Vector3) -> void:
	_nav_target_initialized = true
	if _agent.target_position.is_equal_approx(position):
		_agent.target_position = position + Vector3(0.0, -1000.0, 0.0)
	_agent.target_position = position


func _force_nav_repath(position: Vector3) -> void:
	if _agent == null:
		return
	_set_nav_target(position)


func _move_to(position: Vector3, speed: float) -> void:
	var path_empty := _agent.get_current_navigation_path().is_empty()
	var needs_repath := not _nav_target_initialized \
		or _agent.target_position.distance_to(position) > 0.5 \
		or (path_empty and global_position.distance_to(position) > maxf(_agent.target_desired_distance, 0.6))
	if needs_repath:
		_set_nav_target(position)
	if _agent.is_navigation_finished():
		_stop()
		return
	var step_dist := maxf(speed * get_physics_process_delta_time(), 0.05)
	var flat := _resolve_horizontal_nav_offset(position, step_dist)
	if flat.length() <= 0.005:
		_stop()
		return
	flat = flat.normalized() * speed
	velocity.x = flat.x
	velocity.z = flat.z


func _resolve_horizontal_nav_offset(target_pos: Vector3, step_dist: float) -> Vector3:
	var next_point := _agent.get_next_path_position()
	var flat := Vector3(next_point.x - global_position.x, 0.0, next_point.z - global_position.z)
	if flat.length() > step_dist:
		return flat
	# NavMesh waypoints sit above/below feet (cell_height), so NavigationAgent3D can stall on
	# a vertical offset while XZ distance collapses below one frame's step and flips 180 deg.
	var path := _agent.get_current_navigation_path()
	var idx := _agent.get_current_navigation_path_index()
	for i in range(maxi(idx + 1, 0), path.size()):
		var candidate := Vector3(path[i].x - global_position.x, 0.0, path[i].z - global_position.z)
		if candidate.length() > step_dist:
			return candidate
	var to_target := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
	if to_target.length() > step_dist and absf(target_pos.y - global_position.y) < 1.5:
		return to_target
	return Vector3.ZERO


func _stop() -> void:
	velocity.x = 0.0
	velocity.z = 0.0


func _is_safe_floor_hit(hit: Dictionary, reference_y: float, max_step := 0.75) -> bool:
	if hit.is_empty() or hit.normal.y < 0.7:
		return false
	if absf(hit.position.y - reference_y) > max_step:
		return false
	var collider: Object = hit.collider
	if collider is Node and (collider as Node).has_meta("walkable_surface") \
			and not bool((collider as Node).get_meta("walkable_surface")):
		return false
	return true


func _has_safe_floor_at(point: Vector3, reference_y := INF) -> bool:
	if not is_inside_tree():
		return true
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var ref_y := global_position.y if is_inf(reference_y) else reference_y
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
				origin, origin + flat_dir * reach, CollisionLayers.WORLD
			)
			var wall_hit := space.intersect_ray(wall_ray)
			# A static wall/pillar/cover blocks the capsule from falling past it; only verify floor
			# up to the wall so obstacles are never misread as abyss drops. Exclude AnimatableBody3D
			# (which inherits StaticBody3D, e.g. rotated open flip traps) so hazards stay guarded.
			if not wall_hit.is_empty() and wall_hit.collider is StaticBody3D and not (wall_hit.collider is AnimatableBody3D):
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


## Prevents self-driven ground movement from walking or lunging into abyss drops.
## External hit knockback (_impact_left > 0) intentionally bypasses this guard so
## impacts (e.g. Wrath bullets) can still knock enemies off ledges.
func _guard_self_ledge(delta: float) -> void:
	if _impact_left > 0.0:
		return
	if not is_on_floor() and not (velocity.y <= 0.5 and _has_safe_floor_at(global_position)):
		return
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	if speed < 0.01:
		return
	var reach := clampf(speed * delta * 3.0, 0.55, 1.15)
	if _can_step_safely(flat / speed, reach):
		return
	var x_reach := clampf(absf(velocity.x) * delta * 3.0, 0.55, 1.15)
	var z_reach := clampf(absf(velocity.z) * delta * 3.0, 0.55, 1.15)
	var x_ok := absf(velocity.x) > 0.01 and _can_step_safely(Vector3(signf(velocity.x), 0.0, 0.0), x_reach)
	var z_ok := absf(velocity.z) > 0.01 and _can_step_safely(Vector3(0.0, 0.0, signf(velocity.z)), z_reach)
	var slide_speed := minf(speed, maxf(run_speed, 3.0))
	if x_ok and z_ok:
		if absf(velocity.z) >= absf(velocity.x):
			velocity.x = 0.0
			if absf(velocity.z) > 0.15:
				velocity.z = signf(velocity.z) * maxf(absf(velocity.z), slide_speed)
		else:
			velocity.z = 0.0
			if absf(velocity.x) > 0.15:
				velocity.x = signf(velocity.x) * maxf(absf(velocity.x), slide_speed)
	elif x_ok:
		velocity.z = 0.0
		if absf(velocity.x) > 0.15:
			velocity.x = signf(velocity.x) * maxf(absf(velocity.x), slide_speed)
	elif z_ok:
		velocity.x = 0.0
		if absf(velocity.z) > 0.15:
			velocity.z = signf(velocity.z) * maxf(absf(velocity.z), slide_speed)
	else:
		velocity.x = 0.0
		velocity.z = 0.0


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
