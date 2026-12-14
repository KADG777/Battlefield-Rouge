class_name FearRealmEnemy
extends Enemy
## Actual gaze cancellation, collision-checked blink and a warned physical pounce.
enum Variant { WATCHER, TREMBLER, FALLER }
const LOCK_LINE_RANGE := 40.0
const PANIC_DURATION := 1.4
const LOCK_COLOR_IDLE := Color(1.0, 0.06, 0.14)
const LOCK_COLOR_PANIC := Color(1.0, 0.16, 0.72)
@export_enum("Watcher", "Trembler", "Faller") var variant := 0
@export var realm_damage_scale := 1.0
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
var _panic_effect_source: StringName
var _impact_point := Vector3.INF
var _impact_direction := Vector3.FORWARD
var stealth_suppressed_left := 0.0
var _drenched_halo: MeshInstance3D
var _stuck_anchor := Vector3.ZERO
var _stuck_anchor_set := false
var _stuck_time := 0.0
var _stuck_stage := 0
var _unstuck_left := 0.0
var _unstuck_dir := Vector3.ZERO
var _unstuck_sign := 1.0

func _enter_tree() -> void:
	($Model as FearRealmVisual).configure(variant)

func _ready() -> void:
	enemy_realm = &"fear"
	enable_crystal_feedback(1)
	visual = $Model as FearRealmVisual
	collision_layer = CollisionLayers.ENEMIES
	collision_mask = CollisionLayers.WORLD | CollisionLayers.ACTORS
	Events.enemy_registered.emit(self)
	health.max_health = [65.0, 85.0, 115.0][variant]
	health.health = health.max_health
	run_speed = [0.0, 3.4, 4.2][variant]
	wall_min_slide_angle = 0.0
	if variant == Variant.FALLER:
		# Baked path vertices float above actual floor contact. Compare the
		# crawler against the floor, so it can advance beyond the ramp entry.
		_agent.path_height_offset = 0.5
		floor_snap_length = 0.25
		run_speed = 5.0
		attack_cooldown = 0.35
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
	_line_mesh.radial_segments = 5
	_line.mesh = _line_mesh
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = LOCK_COLOR_IDLE
	red.emission_enabled = true
	red.emission = red.albedo_color
	red.emission_energy_multiplier = 2.0
	_line_material = red
	_line.material_override = red
	_panic_effect_source = StringName("fear_watcher_panic_%d" % get_instance_id())
	add_child(_line)
	_line.hide()

func setup(p_target: CharacterBody3D, p_cover_points: Array[CoverPoint], p_firing_board: FiringPositionBoard = null) -> void:
	super.setup(p_target, p_cover_points, p_firing_board)
	_reset_stuck_tracker()
	state = State.CHASE

func begin_hunt() -> void:
	if state != State.DEAD:
		_reset_stuck_tracker()
		state = State.CHASE

func begin_retreat(goal: Vector3, timeout: float) -> void:
	attack_elapsed = -1.0
	_reset_lock_line_visual()
	_line.hide()
	super.begin_retreat(goal, timeout)

func _physics_process(delta: float) -> void:
	if get_tree().paused or state == State.DEAD:
		return
	if boon_time_scale <= 0.0 or boon_stunned:
		if variant == Variant.WATCHER:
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
			_guard_self_ledge(delta)
			_boon_move_and_slide()
		return
	_stop()
	if not is_instance_valid(target) or (target.get_node_or_null("Health") != null and (target.get_node("Health") as Health).is_dead()):
		attack_elapsed = -1.0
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
		_reset_stuck_tracker()
		if variant == Variant.FALLER and attack_elapsed >= 0.0:
			_finish_attack(0.6)
	elif variant != Variant.WATCHER and attack_elapsed < 0.0:
		var flat_dist := Vector2(target.global_position.x - global_position.x, target.global_position.z - global_position.z).length()
		var vertical_gap := absf(target.global_position.y - global_position.y)
		var can_engage_here := flat_dist <= 2.0 and vertical_gap <= 0.9 and has_line_of_sight() \
			and (variant != Variant.FALLER or _can_pounce_target())
		if not can_engage_here:
			if _unstuck_left > 0.0:
				_unstuck_left = maxf(0.0, _unstuck_left - delta)
				velocity.x = _unstuck_dir.x * run_speed
				velocity.z = _unstuck_dir.z * run_speed
				if _unstuck_left <= 0.0:
					_force_nav_repath(_resolve_nav_goal())
			elif _step_off_nav_to_safe_mesh():
				pass
			else:
				var nav_goal := _resolve_nav_goal()
				_move_to(nav_goal, run_speed)
				_update_stuck_recovery(delta)
		else:
			_reset_stuck_tracker()
	attack_cooldown = maxf(0.0, attack_cooldown - delta * effective_attack_scale())
	if not knocked and attack_elapsed < 0.0 and attack_cooldown <= 0.0 and has_line_of_sight():
		start_attack()
	if attack_elapsed >= 0.0:
		advance_attack(delta)
	_guard_self_ledge(delta)
	_boon_move_and_slide()
	if variant == Variant.FALLER and attack_elapsed >= windup():
		_abort_pounce_on_wall_impact()

func has_line_of_sight() -> bool:
	if not is_instance_valid(target):
		return false
	var query := PhysicsRayQueryParameters3D.create(_eye(), _target_point(), CollisionLayers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func is_being_watched() -> bool:
	if not is_instance_valid(target):
		return false
	var camera := target.get_node_or_null("Head/Camera3D") as Camera3D
	if camera == null:
		return false
	var offset := _eye() - camera.global_position
	if offset.length() > 40.0 or offset.length() < 0.01:
		return false
	if (-camera.global_basis.z).dot(offset.normalized()) < cos(deg_to_rad(9.0)):
		return false
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, _eye(), CollisionLayers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func start_attack() -> bool:
	if attack_elapsed >= 0.0 or not is_instance_valid(target) or health.is_dead() or state == State.FLEE:
		return false
	if variant == Variant.FALLER and not _can_pounce_target():
		return false
	attack_elapsed = 0.0
	gaze_progress = 0.0
	_pounce_hit = false
	_unstuck_left = 0.0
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
			CollisionLayers.WORLD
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
		if obj == null or not (obj.collision_layer & CollisionLayers.WORLD):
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
	_reset_lock_line_visual()
	_line.hide()
	visual.set_cast(0.0)
	_reset_stuck_tracker()
	if variant == Variant.FALLER and is_instance_valid(target):
		_force_nav_repath(_resolve_nav_goal())


func _is_nav_map_ready(nav_map: RID) -> bool:
	return nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0


func _resolve_nav_goal() -> Vector3:
	if not is_instance_valid(target):
		return global_position
	var raw := target.global_position
	if _agent == null:
		return raw
	var nav_map := _agent.get_navigation_map()
	if not _is_nav_map_ready(nav_map):
		return raw
	var snapped := NavigationServer3D.map_get_closest_point(nav_map, raw)
	if Vector2(snapped.x - raw.x, snapped.z - raw.z).length() <= 0.85:
		return raw
	# Target stands off-NavMesh (e.g. on an isolated shortcut landing): trace along solid floor
	# from target to find the connected NavMesh entrance instead of snapping across the abyss.
	var best := snapped
	var best_err := INF
	for dir: Vector3 in [Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, -1.0), Vector3(1.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0)]:
		var dist := 1.0
		var ok := true
		while dist <= 6.0:
			var pt := raw + dir * dist
			if not _has_safe_floor_at(pt, raw.y):
				ok = false
				break
			var near := NavigationServer3D.map_get_closest_point(nav_map, pt)
			var err := Vector2(near.x - pt.x, near.z - pt.z).length()
			if err <= 0.85:
				if err < best_err:
					best_err = err
					best = near
				break
			dist += 1.0
		if ok and best_err <= 0.85:
			return best
	return best


func _step_off_nav_to_safe_mesh() -> bool:
	if _agent == null:
		return false
	var nav_map := _agent.get_navigation_map()
	if not _is_nav_map_ready(nav_map):
		return false
	var closest := NavigationServer3D.map_get_closest_point(nav_map, global_position)
	var to_nav := Vector3(closest.x - global_position.x, 0.0, closest.z - global_position.z)
	if to_nav.length() <= 0.85:
		return false
	# Hound stands off-NavMesh (e.g. on an isolated shortcut landing or FlipTile):
	# if target is directly reachable along solid floor, close directly; otherwise walk back
	# onto the main NavMesh along continuous walkable floor instead of steering across an abyss.
	var to_target := Vector3(target.global_position.x - global_position.x, 0.0, target.global_position.z - global_position.z)
	if absf(target.global_position.y - global_position.y) <= 0.9 and to_target.length() > 0.35 and to_target.length() <= 6.5:
		var t_dir := to_target.normalized()
		if _is_walkable_corridor(t_dir, to_target.length() - 0.25):
			velocity.x = t_dir.x * run_speed
			velocity.z = t_dir.z * run_speed
			return true
	var return_dir := _pick_off_nav_return_direction(nav_map)
	if return_dir.length_squared() > 0.01:
		_unstuck_dir = return_dir
		_unstuck_left = 0.45
		velocity.x = return_dir.x * run_speed
		velocity.z = return_dir.z * run_speed
		return true
	_stop()
	return true


func _reset_stuck_tracker() -> void:
	_stuck_anchor = global_position
	_stuck_anchor_set = true
	_stuck_time = 0.0
	_stuck_stage = 0
	_unstuck_left = 0.0


func _update_stuck_recovery(delta: float) -> void:
	if not is_on_floor():
		return
	if not _stuck_anchor_set:
		_stuck_anchor = global_position
		_stuck_anchor_set = true
		return
	if global_position.distance_to(_stuck_anchor) >= 0.35:
		_stuck_anchor = global_position
		_stuck_time = 0.0
		_stuck_stage = 0
		return
	_stuck_time += delta
	if _stuck_time >= 0.50 and _stuck_stage < 1:
		_stuck_stage = 1
		var nav_map := _agent.get_navigation_map()
		if _is_nav_map_ready(nav_map):
			var closest := NavigationServer3D.map_get_closest_point(nav_map, global_position)
			var to_nav := Vector3(closest.x - global_position.x, 0.0, closest.z - global_position.z)
			if to_nav.length() > 0.85:
				var return_dir := _pick_off_nav_return_direction(nav_map)
				if return_dir.length_squared() > 0.01:
					_unstuck_dir = return_dir
					_unstuck_left = 0.65
					return
				# Off-NavMesh behind an open gap (e.g. open FlipTile): wait safely until walkable.
				_stuck_time = 0.0
				_stuck_stage = 0
				return
			# Hound is on NavMesh, finished path at NavMesh edge, and target stands on an off-NavMesh slab.
			if _agent.is_navigation_finished():
				var goal_nav := NavigationServer3D.map_get_closest_point(nav_map, target.global_position)
				var goal_off_nav := Vector2(goal_nav.x - target.global_position.x, goal_nav.z - target.global_position.z).length()
				if goal_off_nav > 0.85 and absf(target.global_position.y - global_position.y) <= 0.9:
					var direct := Vector3(target.global_position.x - global_position.x, 0.0, target.global_position.z - global_position.z)
					if direct.length() > 0.5:
						var d := direct.normalized()
						if _is_walkable_corridor(d, minf(direct.length() - 0.3, 1.8)):
							_unstuck_dir = d
							_unstuck_left = 0.55
							return
		_force_nav_repath(_resolve_nav_goal())
		var tangent := _pick_unstuck_direction()
		if tangent.length_squared() > 0.01:
			_unstuck_dir = tangent
			_unstuck_left = 0.48
			_unstuck_sign = -_unstuck_sign
			return
	if _stuck_time >= 1.50:
		_try_safe_nav_recover()
		_stuck_anchor = global_position
		_stuck_time = 0.0
		_stuck_stage = 0


func _is_walkable_corridor(flat_dir: Vector3, length: float) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var ray := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.45,
		global_position + Vector3.UP * 0.45 + flat_dir * minf(length, 1.4),
		CollisionLayers.WORLD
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


func _pick_unstuck_direction() -> Vector3:
	var base := Vector3(target.global_position.x - global_position.x, 0.0, target.global_position.z - global_position.z)
	if base.length_squared() < 0.001:
		base = Vector3.FORWARD
	else:
		base = base.normalized()
	var space := get_world_3d().direct_space_state
	if space == null:
		return Vector3.ZERO
	var angles := [55.0, -55.0, 95.0, -95.0, 135.0, -135.0]
	for deg: float in angles:
		var cand := base.rotated(Vector3.UP, deg_to_rad(deg * _unstuck_sign))
		var ray := PhysicsRayQueryParameters3D.create(
			global_position + Vector3.UP * 0.5,
			global_position + Vector3.UP * 0.5 + cand * 0.95,
			CollisionLayers.WORLD
		)
		if not space.intersect_ray(ray).is_empty():
			continue
		if _has_safe_floor_at(global_position + cand * 0.5) and _has_safe_floor_at(global_position + cand * 0.9):
			return cand
	return Vector3.ZERO


func _try_safe_nav_recover() -> bool:
	var nav_map := _agent.get_navigation_map()
	if not _is_nav_map_ready(nav_map):
		return false
	var closest := NavigationServer3D.map_get_closest_point(nav_map, global_position)
	var flat_dist := Vector2(closest.x - global_position.x, closest.z - global_position.z).length()
	if flat_dist < 0.12 or flat_dist > 2.2:
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var wall := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.6,
		Vector3(closest.x, global_position.y + 0.6, closest.z),
		CollisionLayers.WORLD
	)
	if not space.intersect_ray(wall).is_empty():
		return false
	var mid := (global_position + Vector3(closest.x, global_position.y, closest.z)) * 0.5
	if not _has_safe_floor_at(mid, global_position.y):
		return false
	var ground := PhysicsRayQueryParameters3D.create(
		Vector3(closest.x, global_position.y + 1.2, closest.z),
		Vector3(closest.x, global_position.y - 1.2, closest.z),
		CollisionLayers.WORLD
	)
	var support := space.intersect_ray(ground)
	if not _is_safe_floor_hit(support, global_position.y, 0.85):
		return false
	var dest := Vector3(closest.x, (support.position as Vector3).y + 0.03, closest.z)
	for offset: Vector3 in [Vector3(0.30, 0, 0), Vector3(-0.30, 0, 0), Vector3(0, 0, 0.30), Vector3(0, 0, -0.30)]:
		if not _has_safe_floor_at(dest + offset, (support.position as Vector3).y):
			return false
	var clearance := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.9
	clearance.shape = capsule
	clearance.transform = Transform3D(Basis.IDENTITY, dest + Vector3.UP * 0.98)
	clearance.collision_mask = CollisionLayers.WORLD | CollisionLayers.ACTORS | CollisionLayers.ENEMIES
	clearance.exclude = _hitbox_rids
	if not space.intersect_shape(clearance, 1).is_empty():
		return false
	global_position = dest
	_force_nav_repath(_resolve_nav_goal())
	return true

func _fire(damage: float, speed: float) -> void:
	if not has_line_of_sight():
		return
	shots_fired += 1
	Projectile.spawn(get_parent(), _eye(), locked_direction, self, damage * realm_damage_scale, speed, _hitbox_rids, Projectile.realm_tint(&"fear"))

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
	if stealth_suppressed_left > 0.0 or not is_instance_valid(target):
		return false
	var toward := target.global_position - global_position
	toward.y = 0.0
	if toward.length() < 2.8:
		return false
	var point := global_position + toward.normalized() * minf(4.0, toward.length() - 2.2)
	var wall := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, point + Vector3.UP, CollisionLayers.WORLD)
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
	clearance.collision_mask = CollisionLayers.WORLD | CollisionLayers.ACTORS | CollisionLayers.ENEMIES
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

func set_boon_animation_scale(_value: float) -> void:
	pass
