class_name WrathRealmEnemy
extends Enemy
enum Variant { PIERCER, ACCUMULATOR, AGGRESSOR, READER }
enum Attack { APPROACH, WINDUP, RUSH, RELEASE, RECOVER }
const READER_WALK_SPEED := 3.0
## 撕纸后是远程型：不需要追杀速度，只要走位到射击距离。
const READER_COMBAT_SPEED := 4.5
## 射击距离区间：远了会靠近，进了区间就站定开火（不再后退）。

const READER_KITE_MAX := 13.0
const READER_FIRE_MAX := 18.0


const READER_SHOT_DAMAGE := 8.0
const READER_SHOT_SPEED := 32.0
const READER_SHOT_WINDUP := 0.5
## 报纸完好时是手枪点射；报纸碎了掏出突击步枪打 5 连发再冷却。
const READER_SHOT_WINDUP_TORN := 0.30
const READER_SHOT_INTERVAL := 0.70
## 5 连发的节奏：每发间隔 0.12 秒，打空一轮后冷却 1.1 秒。
const READER_BURST_COUNT := 5
const READER_BURST_INTERVAL := 0.12
const READER_BURST_COOLDOWN := 1.10
const READER_RECOVERY := 0.90
## 穿刺者"疯狗化"：撞墙不再自毁，而是吃一记硬直、叠加一层狂怒，然后立刻再扑。
## 每层狂怒让它更快、前摇更短，最多叠三层；冲刺前段会小幅度咬向玩家。
const FRENZY_MAX := 3
const FRENZY_WINDUP := 0.88
const FRENZY_SPEED := 1.5
const FRENZY_CHASE := 0.45
const FRENZY_STAGGER := 0.75
## 受伤叠层的节流：连射与多段伤害不会瞬间喂满。
const FRENZY_HIT_COOLDOWN := 0.45
const HOMING_RATE := 2.2
const HOMING_WINDOW := 0.35
## 蓄压者：压力不只来自被盾挡下的子弹，打头也会喂它，而且放着不管它自己也会涨。
## 满 100 释放冲击波；每秒自涨 5，等于站着不动约 20 秒才放一次。
const PRESSURE_REGEN := 5.0
const HEAD_PRESSURE_RATIO := 0.6
## 蓄压者释放的冲击波参数（Boss 的地裂仍用 WrathShockwave 的默认值）。
## 半径回到上游的 18 米，只把伤害从 16 收到 13、速度从 15 收到 13。
const ACCUMULATOR_WAVE_DAMAGE := 13.0
const ACCUMULATOR_WAVE_RADIUS := 18.0
const ACCUMULATOR_WAVE_SPEED := 13.0
@export_enum("Piercer", "Accumulator", "Aggressor", "Reader") var variant := 0
@export var warnings_enabled := true
@export var realm_damage_scale := 1.0
@export var opening_delay := 0.0
var shield_standoff_requires_sight := false
var use_slag_boundary := false
var visual: WrathVisual
var attack_phase := Attack.APPROACH
var attack_left := 0.0
var pressure := 0.0
var blocked_shots := 0
var emitted_shards := 0
var wall_detonations := 0
var wave_releases := 0
var locked_direction := Vector3.FORWARD
var _contact_hit := false
var paper_torn := false
## 穿刺者撞墙后的狂怒层数（0..FRENZY_MAX），其它变体恒为 0。
var frenzy := 0
var _rush_elapsed := 0.0
## 本轮 5 连发还剩几发。
var _burst_left := 0
var _frenzy_hit_left := 0.0
var charge_damage_damp_left := 0.0
var charge_damage_damp_scale := 1.0
var sloth_brakes := 0

func _enter_tree() -> void:
	($Model as WrathVisual).kind = variant
	collision_layer = CollisionLayers.ENEMIES
	collision_mask = CollisionLayers.WORLD | CollisionLayers.ACTORS
	terrain_boundary_enabled = use_slag_boundary and not is_boss and not is_flying
	if terrain_boundary_enabled:
		collision_mask |= CollisionLayers.ENEMY_TERRAIN_BOUNDARY

func _ready() -> void:
	enemy_realm = &"wrath"
	enable_crystal_feedback(2)
	visual = $Model as WrathVisual
	# 血量：穿刺者降到 90（躯干 3 枪、爆头 2 枪），其余沿用上游基准。
	health.max_health = [90.0, 220.0, 160.0, 90.0][variant]
	health.health = health.max_health
	run_speed = [3.2, 1.6, 5.0, READER_WALK_SPEED][variant]
	engage_range = [16.0, 8.0, 4.5, READER_KITE_MAX][variant]
	attack_left = maxf(0.0, opening_delay)
	wall_min_slide_angle = 0.0
	health.before_damage.connect(_before_damage)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	_cache_hitboxes()
	Events.enemy_registered.emit(self)

func setup(p_target: CharacterBody3D, p_cover_points: Array[CoverPoint], p_firing_board: FiringPositionBoard = null) -> void:
	super.setup(p_target, p_cover_points, p_firing_board)
	state = State.CHASE

func begin_hunt() -> void:
	if state != State.DEAD:
		state = State.CHASE

func _physics_process(delta: float) -> void:
	if state == State.DEAD or boon_stunned or boon_time_scale <= 0:
		return
	delta *= boon_time_scale
	if not is_on_floor():
		velocity.y -= gravity * delta
	if state == State.FLEE:
		_process_flee(delta)
		_boon_move_and_slide()
		return
	if not is_instance_valid(target):
		_stop()
		_boon_move_and_slide()
		return
	if _impact_left > 0:
		velocity.x = _impact_velocity.x
		velocity.z = _impact_velocity.z
		_impact_velocity = _impact_velocity.move_toward(Vector3.ZERO, IMPACT_DECAY * delta)
		_boon_move_and_slide()
		_impact_left = maxf(0.0, _impact_left - delta)
		return
	var offset := target.global_position - global_position
	var flat := Vector3(offset.x, 0, offset.z)
	var distance := flat.length()
	if variant == Variant.READER:
		_process_reader(delta, flat)
		_boon_move_and_slide()
		return
	if variant == Variant.ACCUMULATOR:
		_tick_pressure(delta)
	if _frenzy_hit_left > 0.0:
		_frenzy_hit_left = maxf(_frenzy_hit_left - delta, 0.0)
	if charge_damage_damp_left > 0.0:
		charge_damage_damp_left = maxf(0.0, charge_damage_damp_left - delta)
		if charge_damage_damp_left <= 0.0:
			charge_damage_damp_scale = 1.0
	if is_charging_attack() and _sloth_interrupt_cooldown <= 0.0:
		var slow_eff := minf(boon_movement_scale, effective_external_slow_scale())
		if slow_eff < 0.85 or has_node("LatencyStatus"):
			notify_sloth_slow_applied(&"sloth_slow_zone", slow_eff)
	if attack_phase != Attack.RUSH:
		_face(flat, delta)
	var pressure_visual := pressure / 100.0
	if variant == Variant.PIERCER:
		pressure_visual = maxf(pressure_visual, float(frenzy) / float(FRENZY_MAX))
	visual.pressure = pressure_visual
	# 冲刺时也亮起来，读起来像红着眼睛撞过来。
	visual.set_cast(1.0 if warnings_enabled and attack_phase in [Attack.WINDUP, Attack.RUSH] else 0.0)
	attack_left -= delta * effective_attack_scale()
	var was_rushing := attack_phase == Attack.RUSH
	if attack_phase == Attack.APPROACH:
		_pursue(flat, chase_speed())
		if variant == Variant.ACCUMULATOR:
			# The divided kiln has deep cover inside the normal standoff range.
			# Require both sightline and an actual NavMesh path <= 10m so the
			# Accumulator crosses bridges instead of stalling across a lava trench.
			if distance < 8.0 and (not shield_standoff_requires_sight
					or _line_clear(target.global_position + Vector3.UP * 0.4, 0.4)) \
					and _nav_path_length_to(target.global_position) <= 10.0:
				_stop()
			if pressure >= 100.0:
				start_attack()
		elif distance < (16.0 if variant == Variant.PIERCER else 4.5) and attack_left <= 0 \
				and _line_clear(target.global_position + Vector3.UP) \
				and _can_rush_toward(target.global_position) \
				and _try_acquire_attack_token(&"wrath_rush", 3.0):
			start_attack()
	elif attack_phase == Attack.WINDUP:
		_stop()
		if variant == Variant.AGGRESSOR and flat.length_squared() > 0.01:
			locked_direction = flat.normalized()
		if attack_left <= 0:
			attack_phase = Attack.RUSH if variant != Variant.ACCUMULATOR else Attack.RELEASE
			attack_left = 1.6 if variant == Variant.PIERCER else 0.42
			_rush_elapsed = 0.0
			if variant == Variant.ACCUMULATOR:
				release_wave()
	elif attack_phase == Attack.RUSH:
		_rush_elapsed += delta
		var speed_value := 14.0
		if variant == Variant.PIERCER:
			# 疯狗咬人：冲刺前段小幅追踪，之后方向锁死，留一个能躲的窗口。
			_steer_rush_direction(delta, flat, HOMING_WINDOW)
			speed_value = 23.0 + frenzy * FRENZY_SPEED
		elif variant == Variant.AGGRESSOR:
			_steer_rush_direction(delta, flat, 0.18)
		velocity.x = locked_direction.x * speed_value
		velocity.z = locked_direction.z * speed_value
		_try_rush_contact_hit(offset, distance, false)
	else:
		_stop()
		if attack_left <= 0:
			# 穿刺者冲完要多缓一拍才允许再起手，给玩家留出拉开距离的时间。
			attack_phase = Attack.APPROACH
			attack_left = 1.8 if variant == Variant.PIERCER else 0.8
	_boon_move_and_slide()
	if attack_phase == Attack.RUSH:
		var hit_player_body := false
		for i in get_slide_collision_count():
			if get_slide_collision(i).get_collider() == target:
				hit_player_body = true
				break
		var post_offset := target.global_position - global_position
		var post_distance := Vector3(post_offset.x, 0.0, post_offset.z).length()
		_try_rush_contact_hit(post_offset, post_distance, hit_player_body)
		if variant == Variant.PIERCER or use_slag_boundary:
			for i in get_slide_collision_count():
				var collision := get_slide_collision(i)
				var object := collision.get_collider() as CollisionObject3D
				if object == null or absf(collision.get_normal().y) >= 0.5:
					continue
				if object.collision_layer & CollisionLayers.ENEMY_TERRAIN_BOUNDARY:
					_stop()
					_release_attack_token()
					attack_phase = Attack.RECOVER
					attack_left = 1.0
					break
				if variant == Variant.PIERCER and object.collision_layer & CollisionLayers.WORLD:
					detonate_at_wall(collision.get_position(), collision.get_normal())
					break
		elif variant == Variant.AGGRESSOR and _has_horizontal_wall_collision(target):
			_stop()
			_release_attack_token()
			attack_phase = Attack.RECOVER
			attack_left = 0.65
		if was_rushing and attack_phase == Attack.RUSH and _rush_elapsed > 0.0 \
				and get_slide_collision_count() == 0 \
				and Vector2(velocity.x, velocity.z).length() < 1.0 \
				and not is_knockback_bypassing_terrain_boundary():
			_stop()
			_release_attack_token()
			attack_phase = Attack.RECOVER
			attack_left = 1.0 if variant == Variant.PIERCER else 0.65
		if attack_phase == Attack.RUSH and attack_left <= 0:
			_release_attack_token()
			attack_phase = Attack.RECOVER
			attack_left = 1.0


func _steer_rush_direction(delta: float, flat: Vector3, window: float) -> void:
	if _rush_elapsed <= window and flat.length_squared() > 0.01:
		var to_target := flat.normalized()
		var turn := locked_direction.signed_angle_to(to_target, Vector3.UP)
		locked_direction = locked_direction.rotated(Vector3.UP,
			clampf(turn, -HOMING_RATE * delta, HOMING_RATE * delta))


func _try_rush_contact_hit(offset: Vector3, distance: float, hit_player_body: bool) -> void:
	if _contact_hit or not is_instance_valid(target):
		return
	if absf(offset.y) >= 2.0 or (distance >= 1.3 and not hit_player_body):
		return
	_contact_hit = true
	var hp := target.get_node_or_null("Health") as Health
	if hp != null:
		var damp := charge_damage_damp_scale if charge_damage_damp_left > 0.0 else 1.0
		hp.apply_damage((22.0 if variant == Variant.PIERCER else 13.0) * realm_damage_scale * damp, Hitbox.BodyPart.BODY, self, {"tag": &"wrath_contact"})
	if target.has_method("apply_external_impulse"):
		target.call("apply_external_impulse", locked_direction, 8.0, 0.18)

func _pursue(_flat: Vector3, speed: float) -> void:
	_move_or_direct(target.global_position, speed)
	visual.play_motion("walk")


## Verifies that the FULL rush corridor toward `goal` is clear of lava boundaries,
## lava hazards, hazardous drops, and ramp/cover walls so Piercers/Aggressors route
## around via NavMesh bridges instead of blindly charging into or across lava trenches.
func _can_rush_toward(goal: Vector3) -> bool:
	if not is_inside_tree():
		return true
	var delta_vec := goal - global_position
	if absf(delta_vec.y) > 1.8:
		return false
	var flat := Vector3(delta_vec.x, 0.0, delta_vec.z)
	var dist := flat.length()
	if dist < 0.4:
		return true
	var dir := flat / dist
	var check_len := dist
	var space := get_world_3d().direct_space_state
	if space != null:
		var side := Vector3(-dir.z, 0.0, dir.x) * 0.35
		var rush_mask := CollisionLayers.WORLD | CollisionLayers.ENEMY_TERRAIN_BOUNDARY
		for lateral: Vector3 in [Vector3.ZERO, side, -side]:
			var ray := PhysicsRayQueryParameters3D.create(
				global_position + Vector3.UP * 0.5 + lateral,
				global_position + Vector3.UP * 0.5 + lateral + dir * check_len,
				rush_mask,
				_hitbox_rids
			)
			ray.collide_with_areas = true
			var hit := space.intersect_ray(ray)
			if not hit.is_empty():
				var col_obj := hit.collider as CollisionObject3D
				if col_obj != null and (col_obj.collision_layer & CollisionLayers.ENEMY_TERRAIN_BOUNDARY) != 0:
					return false
				if _is_lava_or_unwalkable(hit.collider):
					return false
				if lateral == Vector3.ZERO and col_obj is PhysicsBody3D:
					var hit_pos: Vector3 = hit.position
					var hit_normal: Vector3 = hit.get("normal", Vector3.ZERO)
					if hit_normal.y < cos(floor_max_angle) \
							and Vector2(hit_pos.x - global_position.x, hit_pos.z - global_position.z).length() < dist - 0.5:
						return false
	var step := 0.70
	var last_checked := 0.0
	while step <= check_len:
		if not _is_rush_floor_safe(space, global_position + dir * step):
			return false
		last_checked = step
		step += 0.75
	var end_probe := maxf(0.5, check_len - 0.35)
	if end_probe > last_checked + 0.15:
		if not _is_rush_floor_safe(space, global_position + dir * end_probe):
			return false
	return true


func _is_lava_or_unwalkable(obj: Object) -> bool:
	if obj == null or not (obj is Node):
		return false
	var node := obj as Node
	if bool(node.get_meta("lava_hazard", false)):
		return true
	if node.has_meta("walkable_surface") and not bool(node.get_meta("walkable_surface")):
		return true
	return false


func _is_rush_floor_safe(space: PhysicsDirectSpaceState3D, probe_pt: Vector3) -> bool:
	if space != null:
		var rim_ray := PhysicsRayQueryParameters3D.create(
			Vector3(probe_pt.x, global_position.y + 1.2, probe_pt.z),
			Vector3(probe_pt.x, global_position.y - 1.4, probe_pt.z),
			CollisionLayers.ENEMY_TERRAIN_BOUNDARY | CollisionLayers.WORLD,
			_hitbox_rids
		)
		rim_ray.collide_with_areas = true
		var rim_hit := space.intersect_ray(rim_ray)
		if not rim_hit.is_empty():
			var h_obj := rim_hit.collider as CollisionObject3D
			if h_obj != null and (h_obj.collision_layer & CollisionLayers.ENEMY_TERRAIN_BOUNDARY) != 0:
				return false
			if _is_lava_or_unwalkable(rim_hit.collider):
				return false
	return _has_safe_floor_at(probe_pt)


## 追击速度：穿刺者每层狂怒再快一点，其它变体保持原速。
func chase_speed() -> float:
	return run_speed + (frenzy * FRENZY_CHASE if variant == Variant.PIERCER else 0.0)


func is_charging_attack() -> bool:
	return not is_boss and (variant == Variant.PIERCER or variant == Variant.AGGRESSOR) \
		and (attack_phase == Attack.RUSH or attack_phase == Attack.WINDUP)


func interrupt_charge_by_sloth(_source_tag: StringName, _slow_scale: float) -> bool:
	if not is_charging_attack():
		return false
	_release_attack_token()
	attack_phase = Attack.RECOVER
	attack_left = 1.35
	velocity.x = 0.0
	velocity.z = 0.0
	frenzy = 0
	_rush_elapsed = 0.0
	_contact_hit = false
	charge_damage_damp_left = 2.8
	charge_damage_damp_scale = 0.50
	apply_counter_vulnerability(3.5, 0.30, &"sloth_counters_wrath")
	sloth_brakes += 1
	counter_interrupt_count += 1
	RealmCounterVfx.spawn_counter_burst(get_parent(), global_position, &"sloth_vs_wrath", "克制刹停 +30%易伤")
	return true

func _process_reader(delta: float, flat: Vector3) -> void:
	attack_left -= delta * effective_attack_scale()
	var distance := flat.length()
	if attack_phase == Attack.RECOVER:
		_stop()
		visual.play_motion("idle")
		if attack_left > 0.0:
			return
		# 连发中：不再走前摇，直接补下一发；打完一轮进冷却。
		if paper_torn and _burst_left > 0:
			if distance > READER_FIRE_MAX or not _has_reader_sight():
				_burst_left = 0
				attack_phase = Attack.APPROACH
				return
			_fire_reader_bolt()
			_burst_left -= 1
			attack_left = READER_BURST_INTERVAL if _burst_left > 0 else READER_BURST_COOLDOWN
			return
		attack_phase = Attack.APPROACH
		return
	if attack_phase == Attack.WINDUP:
		_stop()
		_face(flat, delta)
		visual.set_cast(1.0 if warnings_enabled else 0.0)
		if attack_left <= 0.0:
			visual.set_cast(0.0)
			if distance > READER_FIRE_MAX or not _has_reader_sight():
				attack_phase = Attack.APPROACH
				return
			_fire_reader_bolt()
			attack_phase = Attack.RECOVER
			if paper_torn:
				_burst_left = READER_BURST_COUNT - 1
				attack_left = READER_BURST_INTERVAL
			else:
				attack_left = READER_SHOT_INTERVAL
		return
	_face(flat, delta)
	var has_sight := _has_reader_sight()
	# 报纸完好时它也一手拿枪，只是打得慢；撕碎后节奏翻倍。
	# 超过射程或被掩体/斜坡挡住视线时请求 3D EQS 战术射角/切入位，不再无脑直线逼近。
	if distance > READER_KITE_MAX or not has_sight:
		_move_with_tactical_query(
			delta,
			run_speed,
			READER_KITE_MAX * 0.75,
			4.0,
			READER_KITE_MAX * 0.95,
			1.30,
			TacticalQuery3D.DEFAULT_MUZZLE_FORWARD,
			0.90
		)
		visual.play_motion("walk")
		return
	# 不再后退：进了射程且视线通畅就站定开火，玩家压上来它也不会跑。
	_clear_tactical_goal()
	_stop()
	visual.play_motion("idle")
	if is_traversing_nav_link() or attack_left > 0.0:
		return
	attack_phase = Attack.WINDUP
	attack_left = (READER_SHOT_WINDUP_TORN if paper_torn else READER_SHOT_WINDUP) * boon_windup_scale


func _has_reader_sight() -> bool:
	if not is_instance_valid(target):
		return false
	if _line_clear(target.global_position + Vector3.UP):
		return true
	return _has_clear_los_to(target.global_position, 1.35, [1.35, 0.85, 1.65])


## 从枪管末端打一发直线弹丸；玩家能看清来向，也留出了左右横移的空间。
func _fire_reader_bolt() -> void:
	if not is_instance_valid(target):
		return
	var chest := global_position + Vector3.UP * 1.3
	var space := get_world_3d().direct_space_state
	var origin := visual.muzzle_position() if is_instance_valid(visual) else global_position + Vector3.UP * 1.15
	var default_aim := target.global_position + Vector3.UP * 0.9
	if chest.distance_squared_to(default_aim) <= chest.distance_squared_to(origin):
		origin = chest
	else:
		var wall_hit := space.intersect_ray(
			PhysicsRayQueryParameters3D.create(chest, origin, CollisionLayers.WORLD))
		if not wall_hit.is_empty():
			origin = (wall_hit["position"] as Vector3) + (wall_hit["normal"] as Vector3) * 0.08
	var aim := default_aim
	for aim_h: float in [0.9, 1.35, 1.65]:
		var candidate := target.global_position + Vector3.UP * aim_h
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, candidate, CollisionLayers.WORLD)).is_empty():
			aim = candidate
			break
	var direction := (aim - origin).normalized()
	var bolt := Projectile.spawn(get_parent(), origin, direction, self,
		READER_SHOT_DAMAGE * realm_damage_scale, READER_SHOT_SPEED,
		_hitbox_rids, Projectile.realm_tint(&"wrath"))
	bolt.max_distance = 24.0

func start_attack() -> void:
	if is_traversing_nav_link() or not is_instance_valid(target) or state == State.DEAD:
		return
	if variant == Variant.READER and (not paper_torn or attack_phase != Attack.APPROACH):
		return
	locked_direction = (target.global_position - global_position) * Vector3(1, 0, 1)
	locked_direction = locked_direction.normalized()
	if variant == Variant.READER:
		# 远程型不走通用起手流程：_process_reader 自己管前摇与开火。
		return
	attack_phase = Attack.WINDUP
	var windup := 0.75 if variant != Variant.AGGRESSOR else 0.4
	if variant == Variant.PIERCER:
		windup *= pow(FRENZY_WINDUP, frenzy)
	attack_left = windup * boon_windup_scale
	_rush_elapsed = 0.0
	_contact_hit = false

func release_wave() -> void:
	var wave := WrathShockwave.new()
	wave.source = self
	wave.target = target
	# 蓄压者的波只削弱伤害（16 → 11）与速度（15 → 13），半径保持 18 米。
	wave.damage = ACCUMULATOR_WAVE_DAMAGE * realm_damage_scale
	wave.max_radius = ACCUMULATOR_WAVE_RADIUS
	wave.speed = ACCUMULATOR_WAVE_SPEED
	get_parent().add_child(wave)
	wave.global_position = global_position
	pressure = 0.0
	wave_releases += 1
	attack_phase = Attack.RECOVER
	attack_left = 1.8

## 撞墙不再自爆：碎片照样炸开，但它只会被撞懵一下、更愤怒，然后立刻再扑。
func detonate_at_wall(point: Vector3, normal: Vector3) -> void:
	if state == State.DEAD:
		return
	wall_detonations += 1
	for i in 8:
		var angle := TAU * i / 8.0
		var direction := Vector3(sin(angle), 0.08, cos(angle)).normalized()
		WrathRicochet.launch(get_parent(), point + normal * 0.5 + Vector3.UP * 0.8, direction, self, 10.0 * realm_damage_scale)
		emitted_shards += 1
	frenzy = mini(FRENZY_MAX, frenzy + 1)
	_rush_elapsed = 0.0
	_impact_left = 0.0
	_impact_velocity = Vector3.ZERO
	_contact_hit = false
	# 比正常冲刺后的 1.0 秒恢复略短，读起来是"撞完缓一口气又来"。
	_release_attack_token()
	attack_phase = Attack.RECOVER
	attack_left = FRENZY_STAGGER
	visual.pressure = float(frenzy) / float(FRENZY_MAX)

## 蓄压者主动蓄能：只要不在放波/收招，压力自己就往上走，放着不管也会放波。
func _tick_pressure(delta: float) -> void:
	if attack_phase in [Attack.RELEASE, Attack.RECOVER]:
		return
	# 开场缓冲与收招后的间隔都记在 attack_left 上，那段时间不涨。
	if attack_left > 0.0 or pressure >= 100.0:
		return
	pressure = minf(100.0, pressure + PRESSURE_REGEN * delta)
	visual.pressure = pressure / 100.0
	if pressure >= 100.0 and attack_phase == Attack.APPROACH:
		start_attack()


func _before_damage(ctx: Dictionary) -> void:
	if variant == Variant.READER and not paper_torn and not ctx.cancelled and float(ctx.damage) > 0.0 and ctx.source is Player:
		paper_torn = true
		ctx.cancelled = not ctx.get("true_damage", false)
		_base_run_speed = READER_COMBAT_SPEED
		set_realm_tempo(realm_tempo_scale)
		visual.tear_paper()
		return
	if variant != Variant.ACCUMULATOR or attack_phase in [Attack.RELEASE, Attack.RECOVER]:
		return
	if ctx.get("ignore_crystal_shield", false):
		return
	# 六片瓷盾只护胸腹：正面打头照样算命中，瞄头是躲开盾牌的正解。
	# 但打头也会喂它压力——头部伤害照常结算，同时按比例充能。
	if ctx.get("body_part", Hitbox.BodyPart.BODY) == Hitbox.BodyPart.HEAD:
		pressure = minf(100.0, pressure + maxf(float(ctx.damage), 0.0) * HEAD_PRESSURE_RATIO)
		visual.pressure = pressure / 100.0
		if pressure >= 100.0 and attack_phase == Attack.APPROACH:
			start_attack()
		return
	if ctx.get("kind", &"") != &"gun" and ctx.get("tag", &"") not in [&"projectile", &"wrath_projectile"]:
		return
	var incoming: Vector3 = ctx.get("direction", Vector3.ZERO)
	if incoming.length_squared() < 0.01:
		return
	if (-incoming.normalized()).dot(-global_basis.z) < 0.5:
		return
	ctx.cancelled = true
	ctx["blocked_by_shield"] = true
	pressure = minf(100.0, pressure + float(ctx.damage))
	blocked_shots += 1
	visual.pressure = pressure / 100.0

func _on_damaged(_amount: float, _part: Hitbox.BodyPart, source: Node) -> void:
	if is_instance_valid(source) and source is Node3D and target == null:
		_last_known = source.global_position
	# 挨打也让它更疯：穿刺者每 0.45 秒最多因受伤叠一层，避免连射/多段
	# 伤害瞬间喂满。撞墙仍走 detonate_at_wall 的独立一份。
	if variant == Variant.PIERCER and _frenzy_hit_left <= 0.0 and frenzy < FRENZY_MAX:
		_frenzy_hit_left = FRENZY_HIT_COOLDOWN
		frenzy += 1

func _on_died(_source: Node) -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	_stop()
	_leave_cover()
	_release_firing_position()
	collision_layer = CollisionLayers.NONE
	_set_hitboxes_layer(CollisionLayers.NONE)
	visual.die(global_position + Vector3.UP, locked_direction)
	Events.enemy_killed.emit(self)

func apply_impact(direction: Vector3, force: float, stagger: float) -> void:
	if variant == Variant.AGGRESSOR:
		return
	# 冲刺中的穿刺者咬着不放：只被轻微推开，不会被打断这次冲锋。
	if variant == Variant.PIERCER and attack_phase == Attack.RUSH:
		super.apply_impact(direction, force * 0.35, minf(stagger, 0.08))
		return
	super.apply_impact(direction, force, stagger)

func set_boon_animation_scale(value: float) -> void:
	if is_instance_valid(visual) and visual.animation != null:
		visual.animation.speed_scale = value

func _preferred_navigation_layers() -> int:
	if variant == Variant.READER:
		return GroundLocomotion3D.NAV_MASK_RANGED
	return GroundLocomotion3D.NAV_MASK_MELEE


func _is_in_intentional_action_hold() -> bool:
	return attack_phase != Attack.APPROACH


func _line_clear(point: Vector3, origin_height := 1.0) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * origin_height, point, CollisionLayers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
