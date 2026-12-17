class_name FearRealmEnemy
extends Enemy
## Actual gaze cancellation, collision-checked blink and a warned physical pounce.
enum Variant { WATCHER, TREMBLER, FALLER }
const LOCK_LINE_RANGE := 26.0
const PANIC_DURATION := 1.4
const LOCK_COLOR_IDLE := Color(1.0, 0.06, 0.14)
const LOCK_COLOR_PANIC := Color(1.0, 0.16, 0.72)
const WATCHER_LOCK_META := &"_fear_watcher_lock_slot"
const WATCHER_RELAY_DELAY := 0.6
const WATCHER_QUEUE_RETRY := 0.25
@export_enum("Watcher", "Trembler", "Faller") var variant := 0
@export var realm_damage_scale := 1.0
@export var opening_delay := -1.0
@export var warnings_enabled := true:
	set(value):
		warnings_enabled = value
		if not value and is_instance_valid(_line):
			_line.hide()
		if not value and is_instance_valid(visual):
			visual.set_cast(0.0)
var arena: Node3D
var visual: FearRealmVisual
var attack_elapsed := -1.0
var attack_cooldown := 0.6
var locked_direction := Vector3.FORWARD
var gaze_progress := 0.0
var gaze_interrupts := 0
var shots_fired := 0
var blink_count := 0
var pounce_hits := 0
var panic_inflictions := 0
var _pounce_hit := false
var _elapsed := 0.0
var _line: MeshInstance3D
var _line_mesh: CylinderMesh
var _line_material: StandardMaterial3D
var _line_shader_mat: ShaderMaterial
var _panic_effect_source: StringName
var _impact_point := Vector3.INF
var _impact_direction := Vector3.FORWARD
var stealth_suppressed_left := 0.0
var _drenched_halo: MeshInstance3D

func _enter_tree() -> void:
	($Model as FearRealmVisual).configure(variant)

func _ready() -> void:
	enemy_realm = &"fear"
	enable_crystal_feedback(1)
	visual = $Model as FearRealmVisual
	collision_layer = CollisionLayers.ENEMIES
	collision_mask = CollisionLayers.WORLD | CollisionLayers.ACTORS
	terrain_boundary_enabled = not is_boss and not is_flying
	if terrain_boundary_enabled:
		collision_mask |= CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	Events.enemy_registered.emit(self)
	health.max_health = [65.0, 85.0, 115.0][variant]
	health.health = health.max_health
	run_speed = [0.0, 3.4, 4.2][variant]
	engage_range = [LOCK_LINE_RANGE, 20.0, 7.5][variant]
	wall_min_slide_angle = 0.0
	if variant == Variant.FALLER:
		# Baked path vertices float above actual floor contact. Compare the
		# crawler against the floor, so it can advance beyond the ramp entry.
		_agent.path_height_offset = 0.5
		floor_snap_length = 0.25
		run_speed = 5.0
		attack_cooldown = 0.35
	if opening_delay >= 0.0:
		attack_cooldown = opening_delay
	eye_height = [2.1, 1.6, 0.75][variant]
	$HeadHitbox.position.y = eye_height
	$TorsoHitbox.position.y = [1.35, 0.94, 0.65][variant]
	_cache_hitboxes()
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	_line = MeshInstance3D.new()
	_line_mesh = CylinderMesh.new()
	_line_mesh.top_radius = 0.009
	_line_mesh.bottom_radius = 0.009
	_line_mesh.radial_segments = 8
	_line_mesh.cap_top = false
	_line_mesh.cap_bottom = false
	_line.mesh = _line_mesh
	var red := StandardMaterial3D.new()
	red.albedo_color = LOCK_COLOR_IDLE
	red.emission_enabled = true
	red.emission = red.albedo_color
	red.emission_energy_multiplier = 2.0
	_line_material = red
	_line_shader_mat = WeaponVFXStyle.make_beam_material(0.0)
	_line_shader_mat.set_shader_parameter("soft_distance", 0.06)
	_line_shader_mat.set_shader_parameter("opacity", 0.95)
	_line_shader_mat.set_shader_parameter("hdr_peak", 6.5)
	_line.material_override = _line_shader_mat
	_set_lock_line_visual(false)
	_panic_effect_source = StringName("fear_watcher_panic_%d" % get_instance_id())
	add_child(_line)
	_line.hide()

func setup(p_target: CharacterBody3D, p_cover_points: Array[CoverPoint], p_firing_board: FiringPositionBoard = null) -> void:
	super.setup(p_target, p_cover_points, p_firing_board)
	_reset_nav_stuck_tracker()
	state = State.CHASE

func begin_hunt() -> void:
	if state != State.DEAD:
		_reset_nav_stuck_tracker()
		state = State.CHASE

func begin_retreat(goal: Vector3, timeout: float) -> void:
	attack_elapsed = -1.0
	_release_watcher_lock()
	_reset_lock_line_visual()
	_line.hide()
	super.begin_retreat(goal, timeout)

func _exit_tree() -> void:
	_release_watcher_lock()

func is_locking_player() -> bool:
	return variant == Variant.WATCHER and attack_elapsed >= 0.0 \
		and state != State.DEAD and state != State.FLEE \
		and not health.is_dead() and not boon_stunned and boon_time_scale > 0.0

func _watcher_lock_slot() -> Dictionary:
	var parent := get_parent()
	if not is_instance_valid(parent):
		return {}
	if not parent.has_meta(WATCHER_LOCK_META):
		parent.set_meta(WATCHER_LOCK_META, {
			"holder": null,
			"last_holder_id": 0,
			"relay_ready_at": 0.0,
		})
	return parent.get_meta(WATCHER_LOCK_META) as Dictionary

func _is_watcher_lock_holder_active(holder: FearRealmEnemy) -> bool:
	return is_instance_valid(holder) and holder.is_inside_tree() \
		and holder.get_parent() == get_parent() \
		and holder.is_locking_player()

func _try_acquire_watcher_lock() -> bool:
	if variant != Variant.WATCHER:
		return true
	var slot := _watcher_lock_slot()
	if slot.is_empty():
		return true
	var holder_ref = slot.get("holder")
	var holder: FearRealmEnemy = holder_ref.get_ref() as FearRealmEnemy if holder_ref is WeakRef else null
	if holder == self:
		return true
	if holder != null and _is_watcher_lock_holder_active(holder):
		return false
	if holder != null:
		slot["holder"] = null
	var last_id := int(slot.get("last_holder_id", 0))
	if last_id != 0 and last_id != get_instance_id():
		var now := SimClock.now()
		var ready_at := float(slot.get("relay_ready_at", 0.0))
		if ready_at - now > WATCHER_RELAY_DELAY + 0.05:
			ready_at = 0.0
			slot["relay_ready_at"] = 0.0
		if now < ready_at:
			return false
	slot["holder"] = weakref(self)
	slot["last_holder_id"] = get_instance_id()
	return true

func _owns_watcher_lock() -> bool:
	if variant != Variant.WATCHER:
		return true
	var slot := _watcher_lock_slot()
	if slot.is_empty():
		return true
	var holder_ref = slot.get("holder")
	var holder: FearRealmEnemy = holder_ref.get_ref() as FearRealmEnemy if holder_ref is WeakRef else null
	return holder == self

func _release_watcher_lock() -> void:
	if variant != Variant.WATCHER:
		return
	var parent := get_parent()
	if not is_instance_valid(parent) or not parent.has_meta(WATCHER_LOCK_META):
		return
	var slot := parent.get_meta(WATCHER_LOCK_META) as Dictionary
	var holder_ref = slot.get("holder")
	var holder: FearRealmEnemy = holder_ref.get_ref() as FearRealmEnemy if holder_ref is WeakRef else null
	if holder == self:
		slot["holder"] = null
		slot["last_holder_id"] = get_instance_id()
		slot["relay_ready_at"] = SimClock.now() + WATCHER_RELAY_DELAY

func _physics_process(delta: float) -> void:
	if get_tree().paused or state == State.DEAD:
		return
	if boon_time_scale <= 0.0 or boon_stunned:
		if variant == Variant.WATCHER:
			_release_watcher_lock()
			_reset_lock_line_visual()
			_line.hide()
		return
	delta *= boon_time_scale
	_elapsed += delta
	if stealth_suppressed_left > 0.0:
		stealth_suppressed_left = maxf(0.0, stealth_suppressed_left - delta)
		if is_instance_valid(_drenched_halo):
			_drenched_halo.rotate_y(delta * 2.2)
			if stealth_suppressed_left <= 0.0:
				_drenched_halo.visible = false
	if not is_on_floor():
		velocity.y -= gravity * delta
	if state == State.FLEE:
		_process_flee(delta)
		if not _departed:
			_boon_move_and_slide()
		return
	_stop()
	if not is_instance_valid(target) or (target.get_node_or_null("Health") != null and (target.get_node("Health") as Health).is_dead()):
		attack_elapsed = -1.0
		_release_watcher_lock()
		_release_attack_token()
		_line.hide()
		_boon_move_and_slide()
		return
	_face(target.global_position - global_position, delta)
	var knocked := _impact_left > 0.0
	if knocked:
		_impact_left -= delta
		velocity.x = _impact_velocity.x
		velocity.z = _impact_velocity.z
		_impact_velocity = _impact_velocity.move_toward(Vector3.ZERO, IMPACT_DECAY * delta)
		_reset_nav_stuck_tracker()
		if variant == Variant.FALLER and attack_elapsed >= 0.0:
			_finish_attack(0.6)
	elif variant == Variant.TREMBLER and attack_elapsed < 0.0:
		var flat_dist := _flat_distance_to_target()
		var has_sight := has_line_of_sight()
		if flat_dist > engage_range * 0.94 or not has_sight:
			_move_with_tactical_query(
				delta,
				run_speed,
				11.0,
				4.5,
				engage_range * 0.94,
				eye_height,
				TacticalQuery3D.DEFAULT_MUZZLE_FORWARD,
				AIM_HEIGHT
			)
		else:
			_clear_tactical_goal()
			_reset_nav_stuck_tracker()
	elif variant != Variant.WATCHER and attack_elapsed < 0.0:
		var flat_dist := _flat_distance_to_target()
		var vertical_gap := _vertical_gap_to_target()
		var can_engage_here := flat_dist <= 2.0 and vertical_gap <= 0.9 and has_line_of_sight() \
			and (variant != Variant.FALLER or _can_pounce_target())
		if not can_engage_here:
			_move_or_direct(target.global_position, run_speed)
		else:
			_reset_nav_stuck_tracker()
	attack_cooldown = maxf(0.0, attack_cooldown - delta * effective_attack_scale())
	if not knocked and attack_elapsed < 0.0 and attack_cooldown <= 0.0 and has_line_of_sight():
		if not start_attack() and variant == Variant.WATCHER:
			attack_cooldown = WATCHER_QUEUE_RETRY
	if attack_elapsed >= 0.0:
		advance_attack(delta)
	_boon_move_and_slide()
	if variant == Variant.FALLER and attack_elapsed >= windup():
		_abort_pounce_on_wall_impact()

func has_line_of_sight() -> bool:
	return _has_clear_sight_to_target(engage_range)

func is_being_watched() -> bool:
	if not is_instance_valid(target):
		return false
	var camera := target.get_node_or_null("Head/Camera3D") as Camera3D
	if camera == null:
		return false
	var offset := _eye() - camera.global_position
	if offset.length() > LOCK_LINE_RANGE or offset.length() < 0.01:
		return false
	if (-camera.global_basis.z).dot(offset.normalized()) < cos(deg_to_rad(9.0)):
		return false
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, _eye(), CollisionLayers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func start_attack() -> bool:
	if is_traversing_nav_link() or attack_elapsed >= 0.0 or not is_instance_valid(target) or health.is_dead() or state == State.FLEE:
		return false
	if not _is_target_in_attack_range(engage_range):
		return false
	if variant == Variant.FALLER and not _can_pounce_target():
		return false
	if variant == Variant.FALLER and not _try_acquire_attack_token(&"fear_pounce", 2.4):
		return false
	if variant == Variant.WATCHER and not _try_acquire_watcher_lock():
		return false
	attack_elapsed = 0.0
	gaze_progress = 0.0
	_pounce_hit = false
	_nav_unstuck_left = 0.0
	locked_direction = (_target_point() - _eye()).normalized()
	if variant == Variant.TREMBLER:
		try_blink()
	return true


func _can_pounce_target() -> bool:
	var dist := _distance_to_target()
	if dist > 7.5:
		return false
	var flat_offset := Vector3(target.global_position.x - global_position.x, 0.0, target.global_position.z - global_position.z)
	var flat_dist := flat_offset.length()
	var dy := absf(target.global_position.y - global_position.y)
	if flat_dist < 0.35:
		return dy <= 0.9
	# Do not blindly pounce horizontally at a target perched on a higher/lower terrace.
	if dy > 0.9 and flat_dist < dy * 2.5:
		return false
	var space := get_world_3d().direct_space_state
	if space != null:
		# Check low body clearance so parapets, covers, pillars, and balcony lips keep the hound on NavMesh.
		var body_ray := PhysicsRayQueryParameters3D.create(
			global_position + Vector3.UP * 0.45,
			target.global_position + Vector3.UP * 0.45,
			_nav_obstacle_mask()
		)
		if not space.intersect_ray(body_ray).is_empty():
			return false
	# Verify continuous walkable floor along the pounce corridor (including close-range gaps
	# such as the 1.56m permanent break) so gaps/traps route around via NavMesh.
	var flat_dir := flat_offset / flat_dist
	if flat_dist >= 0.85:
		var mid_y := lerpf(global_position.y, target.global_position.y, 0.5)
		if not _has_safe_floor_at(global_position + flat_dir * (flat_dist * 0.5), mid_y):
			return false
	var max_probe := flat_dist - 0.35
	var probe := 1.0
	while probe <= max_probe:
		var frac := clampf(probe / flat_dist, 0.0, 1.0)
		var expected_y := lerpf(global_position.y, target.global_position.y, frac)
		if not _has_safe_floor_at(global_position + flat_dir * probe, expected_y):
			return false
		probe += 1.1
	return true


func _abort_pounce_on_wall_impact() -> void:
	var flat_locked := Vector3(locked_direction.x, 0.0, locked_direction.z)
	if flat_locked.length_squared() < 0.001:
		return
	flat_locked = flat_locked.normalized()
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var obj := col.get_collider() as CollisionObject3D
		if obj == null or not (obj.collision_layer & _nav_obstacle_mask()):
			continue
		var n := col.get_normal()
		if absf(n.y) >= 0.45:
			continue
		var flat_n := Vector3(n.x, 0.0, n.z)
		if flat_n.length_squared() > 0.001 and flat_n.normalized().dot(flat_locked) < -0.55:
			_finish_attack(0.65)
			return

func advance_attack(delta: float) -> void:
	if get_tree().paused or attack_elapsed < 0.0 or health.is_dead():
		return
	attack_elapsed += delta
	visual.set_cast(0.0 if not warnings_enabled else clampf(attack_elapsed / windup(), 0.0, 1.0))
	match variant:
		Variant.WATCHER:
			if not _owns_watcher_lock() and not _try_acquire_watcher_lock():
				_finish_attack(WATCHER_QUEUE_RETRY)
				return
			# 玩家在免疫窗口里（开局三秒 / 刚被翻过的八秒）时，连锁定射线都不放：
			# 怪照常走攻击时间轴、到点开枪，但不会给玩家画那条红/紫的操控线。
			var suppressed := _target_is_immune()
			_line.visible = warnings_enabled and not suppressed
			# 反向操作只留给精英和 Boss：小怪一律只锁定射击，不翻玩家方向键。
			if not suppressed and _update_lock_line() and is_elite:
				_apply_aim_panic()
			gaze_progress = gaze_progress + delta if is_being_watched() else 0.0
			if gaze_progress >= 0.15:
				gaze_interrupts += 1
				_finish_attack(1.7)
			elif attack_elapsed >= windup():
				_fire(27.0, 55.0)
				_finish_attack(2.2)
		Variant.TREMBLER:
			if attack_elapsed >= windup():
				_fire(13.0, 32.0)
				_finish_attack(1.85)
		Variant.FALLER:
			if attack_elapsed >= windup() and attack_elapsed < windup() + 0.38:
				var pounce_dir := Vector3(locked_direction.x, 0.0, locked_direction.z)
				if pounce_dir.length_squared() > 0.001:
					pounce_dir = pounce_dir.normalized()
				else:
					pounce_dir = locked_direction
				velocity.x = pounce_dir.x * 16.0
				velocity.z = pounce_dir.z * 16.0
				if not _pounce_hit and _distance_to_target() < 1.9 and has_line_of_sight():
					_pounce_hit = true
					pounce_hits += 1
					(target.get_node("Health") as Health).apply_damage(22.0 * realm_damage_scale, Hitbox.BodyPart.BODY, self)
			elif attack_elapsed >= windup() + 0.38:
				if is_instance_valid(arena) and arena.has_method("flip_tile_near"):
					arena.call("flip_tile_near", global_position)
				_finish_attack(1.3)

func windup() -> float:
	return [1.6, 0.55, 0.65][variant] * effective_windup_scale()

func _finish_attack(cooldown: float) -> void:
	attack_elapsed = -1.0
	attack_cooldown = cooldown
	_release_watcher_lock()
	_release_attack_token()
	_reset_lock_line_visual()
	_line.hide()
	visual.set_cast(0.0)
	_reset_nav_stuck_tracker()
	if variant == Variant.FALLER and is_instance_valid(target):
		_force_nav_repath(_resolve_nav_goal(target.global_position))


func _fire(damage: float, speed: float) -> void:
	if not has_line_of_sight():
		return
	shots_fired += 1
	var bolt := Projectile.spawn(get_parent(), _eye(), locked_direction, self, damage * realm_damage_scale, speed, _hitbox_rids, Projectile.realm_tint(&"fear"))
	bolt.max_distance = engage_range + 4.0

func _update_lock_line() -> bool:
	var a := _eye()
	var query := PhysicsRayQueryParameters3D.create(
		a, a + locked_direction * LOCK_LINE_RANGE,
		CollisionLayers.WORLD | CollisionLayers.HITBOXES | CollisionLayers.DECOY_HITBOXES, _hitbox_rids
	)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var b: Vector3 = hit.position if not hit.is_empty() else a + locked_direction * minf(LOCK_LINE_RANGE, a.distance_to(_target_point()))
	var length := a.distance_to(b)
	if length > 0.001:
		_line.global_position = (a + b) * 0.5
		_line_mesh.height = length
		if _line_shader_mat != null:
			_line_shader_mat.set_shader_parameter("beam_length", clampf(length, 0.1, 120.0))
		var up: Vector3 = (b - a) / length
		var right: Vector3 = up.cross(Vector3.FORWARD)
		if right.length_squared() < 0.001:
			right = up.cross(Vector3.RIGHT)
		right = right.normalized()
		_line.global_basis = Basis(right, up, right.cross(up).normalized())
	var hits_target := is_instance_valid(target) and not hit.is_empty() \
		and hit.collider is Hitbox and target.is_ancestor_of(hit.collider)
	_set_lock_line_visual(hits_target)
	return hits_target


func _set_lock_line_visual(panicking: bool) -> void:
	var radius := 0.015 if panicking else 0.009
	_line_mesh.top_radius = radius
	_line_mesh.bottom_radius = radius
	if _line_material != null:
		var tint := LOCK_COLOR_PANIC if panicking else LOCK_COLOR_IDLE
		_line_material.albedo_color = tint
		_line_material.emission = tint
		_line_material.emission_energy_multiplier = 3.6 if panicking else 2.0
		if _line_shader_mat != null:
			var char_c := Color(tint.r * 0.25, tint.g * 0.05, tint.b * 0.08, 1.0)
			var mid_c := tint.lerp(Color(1.0, 0.82, 0.86), 0.45)
			var core_c := Color(1.0, 0.96, 0.98, 1.0) if panicking else tint.lerp(Color(1.0, 0.85, 0.88), 0.65)
			_line_shader_mat.set_shader_parameter("cold_char", char_c)
			_line_shader_mat.set_shader_parameter("cold_outer", tint)
			_line_shader_mat.set_shader_parameter("cold_mid", mid_c)
			_line_shader_mat.set_shader_parameter("hot_char", char_c)
			_line_shader_mat.set_shader_parameter("hot_outer", tint)
			_line_shader_mat.set_shader_parameter("hot_mid", mid_c)
			_line_shader_mat.set_shader_parameter("core_color", core_c)
			_line_shader_mat.set_shader_parameter("heat", 1.0 if panicking else 0.25)
			_line_shader_mat.set_shader_parameter("hdr_peak", 11.0 if panicking else 6.5)


func _reset_lock_line_visual() -> void:
	_set_lock_line_visual(false)


## 玩家现在不能被抓（开局三秒或刚被翻过的八秒）。
func _target_is_immune() -> bool:
	if not is_instance_valid(target) or not (target is Player):
		return false
	var player := target as Player
	return player.realm_effects != null and not player.realm_effects.can_be_panicked()


func _apply_aim_panic() -> void:
	if not is_instance_valid(target) or not target.has_method("set_realm_effect"):
		return
	var target_health := target.get_node_or_null("Health") as Health
	if target_health != null and target_health.is_dead():
		return
	# 玩家刚被翻过（8 秒内置冷却）就不再发起：技能不空放，也不刷状态。
	if target is Player and (target as Player).realm_effects != null \
			and not (target as Player).realm_effects.can_be_panicked():
		return
	var already_active := target is Player and (target as Player).realm_effects != null \
		and (target as Player).realm_effects.has_effect(_panic_effect_source)
	if not already_active:
		panic_inflictions += 1
	target.call("set_realm_effect", _panic_effect_source, {
		"owner": self,
		"duration": PANIC_DURATION,
		"invert_controls": true,
	})

func is_fear_fragile_swarm() -> bool:
	if variant == Variant.TREMBLER or variant == Variant.WATCHER:
		return true
	return health != null and health.max_health > 0.0 and (health.health <= 90.0 or health.health <= health.max_health * 0.45)


func on_sorrow_chain_counter(_source: Node) -> void:
	stealth_suppressed_left = maxf(stealth_suppressed_left, 1.8)
	_impact_left = maxf(_impact_left, 0.45)
	if not is_instance_valid(_drenched_halo):
		_drenched_halo = MeshInstance3D.new()
		_drenched_halo.name = "SorrowDrenchedRim"
		_drenched_halo.mesh = EnemyVfxStyle.carved_halo_mesh(0.36, 0.54, 0.09, 14)
		_drenched_halo.material_override = EnemyVfxStyle.make_status_material(
			0, Color(0.10, 0.68, 1.0), Color(0.78, 0.98, 1.0), 1.3)
		_drenched_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_drenched_halo.position = Vector3(0.0, 1.0, 0.0)
		add_child(_drenched_halo)
	_drenched_halo.visible = true


func try_blink() -> bool:
	if is_traversing_nav_link() or stealth_suppressed_left > 0.0 or not is_instance_valid(target):
		return false
	var toward := target.global_position - global_position
	toward.y = 0.0
	if toward.length() < 2.8:
		return false
	var point := global_position + toward.normalized() * minf(4.0, toward.length() - 2.2)
	var wall := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, point + Vector3.UP, _nav_obstacle_mask())
	if not get_world_3d().direct_space_state.intersect_ray(wall).is_empty():
		return false
	var ground := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 2, point - Vector3.UP * 2, CollisionLayers.WORLD)
	var support := get_world_3d().direct_space_state.intersect_ray(ground)
	if not _is_safe_floor_hit(support, global_position.y, 1.8):
		return false
	for offset: Vector3 in [Vector3(0.30, 0, 0), Vector3(-0.30, 0, 0), Vector3(0, 0, 0.30), Vector3(0, 0, -0.30)]:
		if not _has_safe_floor_at(point + offset, support.position.y):
			return false
	point.y = support.position.y + 0.02
	var clearance := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.9
	clearance.shape = capsule
	clearance.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP)
	clearance.collision_mask = _nav_obstacle_mask() | CollisionLayers.ACTORS | CollisionLayers.ENEMIES
	clearance.exclude = _hitbox_rids
	if not get_world_3d().direct_space_state.intersect_shape(clearance, 1).is_empty():
		return false
	visual.spawn_ghost()
	global_position = point
	blink_count += 1
	return true

func _on_damaged(_amount: float, _part: Hitbox.BodyPart, source: Node) -> void:
	_impact_point = global_position + Vector3.UP
	_impact_direction = (global_position - source.global_position).normalized() if source is Node3D else Vector3.FORWARD
	for box in _hitboxes:
		if box.resolving_surface_hit:
			_impact_point = box.surface_point
			_impact_direction = box.surface_direction
			break
	if variant == Variant.TREMBLER and not health.is_dead() and stealth_suppressed_left <= 0.0:
		visual.spawn_ghost()

func _on_died(_source: Node) -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	attack_elapsed = -1.0
	_release_watcher_lock()
	stealth_suppressed_left = 0.0
	if is_instance_valid(_drenched_halo):
		_drenched_halo.queue_free()
	_drenched_halo = null
	_line.hide()
	velocity = Vector3.ZERO
	collision_layer = CollisionLayers.NONE
	_set_hitboxes_layer(CollisionLayers.NONE)
	visual.die(_impact_point, _impact_direction)
	Events.enemy_killed.emit(self)

func _preferred_navigation_layers() -> int:
	if variant == Variant.FALLER:
		return GroundLocomotion3D.NAV_MASK_MELEE
	return GroundLocomotion3D.NAV_MASK_RANGED


func set_boon_animation_scale(_value: float) -> void:
	pass
