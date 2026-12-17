class_name SorrowRealmEnemy
extends Enemy
@export_enum("Corroder","Sunken","Lantern","Mourner") var variant := 0
@export var warnings_enabled := true
@export var realm_damage_scale := 1.0
@export var opening_delay := -1.0
const RELIEF_DURATION := 2.0
const TIDAL_RADIUS := 5.4
const TIDAL_CHARGE := 1.15
const TIDAL_DAMAGE := 20.0
const TIDAL_COOLDOWN := 3.8
const SHEAR_SPEED := 20.0
const SHEAR_DAMAGE := 14.0
const SHEAR_FAN_DEGREES := [-13.0, 0.0, 13.0]
const CORRODER_GLOB_SPEED := 17.5
const CORRODER_RESURFACE_DISTANCE := 4.8
const CORRODER_RESURFACE_FALLBACKS := [4.8, 4.2, 3.2]
const CORRODER_PRE_EMERGE_TIME := 0.40
const CORRODER_RESURFACE_WINDUP := 0.95
const AMBUSH_WARNING_COLOR := Color(0.28, 0.88, 1.0)

var visual: SorrowVisual
var arena: SorrowRealm
var action_left := 1.0
var action := 0 # 0 approach, 1 dive/charge, 2 surface tell, 3 recover
var effect_key: StringName
var _shear_effect_key: StringName
var dives := 0
var glob_count := 0
var cries := 0
var shear_count := 0
var tidal_bursts := 0
var tidal_cooldown := 0.0
var relief_left := 0.0
var lamp_broken := false
var _channel_total := TIDAL_CHARGE
var _corroder_windup_total := CORRODER_RESURFACE_WINDUP
var _corroder_emerge_spot := Vector3.INF
var _pre_emerge_active := false
var _ambush_voice: AudioStreamPlayer3D
var _ambush_pre_vfx: Node3D
var ambush_audio_plays := 0
var ambush_warning_emits := 0
var _tidal_telegraph: Node3D
var _cast_halo: MeshInstance3D
var _owned: Array[WeakRef] = []

func _enter_tree() -> void:
	($Model as SorrowVisual).kind = variant
	collision_layer = CollisionLayers.ENEMIES
	collision_mask = CollisionLayers.WORLD | CollisionLayers.ACTORS

func _ready() -> void:
	enemy_realm = &"sorrow"
	SorrowCry.prepare()
	enable_crystal_feedback(3)
	visual = $Model as SorrowVisual
	if not is_boss:
		_align_hitboxes()
	health.max_health = [110.0,230.0,130.0,130.0][variant]
	health.health = health.max_health
	run_speed = [2.7,1.6,0.7,0.7][variant]
	engage_range = [18.0,9.5,18.0,18.0][variant]
	# Let the original Mourner open first when both casters share a wave.
	if variant == 2 and not is_boss and arena != null and arena.ordinary_layout > 0:
		action_left = 2.4
	if opening_delay >= 0.0:
		action_left = (opening_delay + 1.4) if (variant == 2 and not is_boss and arena != null and arena.ordinary_layout > 0) else opening_delay
		if variant == 1:
			tidal_cooldown = opening_delay
	effect_key = StringName("sorrow_%d" % get_instance_id())
	_shear_effect_key = StringName("sorrow_shear_%d" % get_instance_id())
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	_cache_hitboxes()
	Events.enemy_registered.emit(self)

func setup(value: CharacterBody3D, covers: Array[CoverPoint], board: FiringPositionBoard = null) -> void:
	super.setup(value,covers,board)
	state = State.CHASE

func begin_hunt() -> void:
	if state != State.DEAD:
		state = State.CHASE

func _physics_process(delta: float) -> void:
	if state == State.DEAD or boon_stunned or boon_time_scale <= 0:
		return
	delta *= boon_time_scale
	if not is_on_floor():
		velocity.y -= gravity*delta
	if state == State.FLEE:
		_clear_owned()
		_process_flee(delta)
		_boon_move_and_slide()
		return
	if not is_instance_valid(target):
		_stop()
		_boon_move_and_slide()
		return
	if _impact_left > 0:
		_impact_left -= delta
		velocity.x = _impact_velocity.x
		velocity.z = _impact_velocity.z
		_impact_velocity = _impact_velocity.move_toward(Vector3.ZERO,IMPACT_DECAY*delta)
		_boon_move_and_slide()
		_sync_tidal_telegraph()
		return
	var flat := (target.global_position-global_position)*Vector3(1,0,1)
	var distance := flat.length()
	_face(flat,delta)
	action_left -= delta*effective_attack_scale()
	if variant == 0:
		if action == 2:
			var windup_prog := 1.0 - clampf(action_left / maxf(_corroder_windup_total, 0.05), 0.0, 1.0)
			visual.set_cast(windup_prog if warnings_enabled else 0.0)
			if is_instance_valid(_cast_halo):
				_cast_halo.rotation.y += delta * 4.5
				var pulse_s := 1.0 + 0.22 * windup_prog
				_cast_halo.scale = Vector3(pulse_s, 1.0 + 0.35 * windup_prog, pulse_s)
		else:
			visual.set_cast(1.0 if warnings_enabled and action == 1 else 0.0)
		_corroding(delta, distance, flat)
	elif variant == 1:
		_sunken_step(delta, distance, flat)
	else:
		_mourner_step(delta, distance, flat)
	if variant != 0:
		visual.quiet = relief_left > 0 or lamp_broken
		var progress := 1.0 if variant == 3 else _channel_progress()
		visual.set_cast(progress if warnings_enabled and action == 1 else 0.0)
	_boon_move_and_slide()


func _channel_progress() -> float:
	return 1.0 - clampf(action_left / maxf(_channel_total, 0.05), 0.0, 1.0)


func _sunken_step(delta: float, distance: float, flat: Vector3) -> void:
	relief_left = maxf(0, relief_left - delta)
	if target is Player:
		if relief_left <= 0 and distance < 6.5 and _line_clear(target.global_position+Vector3.UP):
			(target as Player).set_realm_effect(effect_key,{"owner":self,"duration":0.25,"jump_multiplier":0.28,"dash_distance_multiplier":0.35,"move_multiplier":0.72})
		else:
			(target as Player).clear_realm_effect(effect_key)
	if action == 1:
		_stop()
		_sync_tidal_telegraph()
		if is_instance_valid(_tidal_telegraph) and _tidal_telegraph.has_method("set_progress"):
			_tidal_telegraph.call("set_progress", _channel_progress())
		if action_left <= 0.0:
			release_tidal_burst()
			action = 3
			tidal_cooldown = TIDAL_COOLDOWN
			action_left = 0.65
	else:
		tidal_cooldown = maxf(0.0, tidal_cooldown - delta * effective_attack_scale())
		_chase(flat, 3.0)
		if not is_traversing_nav_link() and distance < 9.5 and tidal_cooldown <= 0.0 and _line_clear(target.global_position + Vector3.UP) \
				and _try_acquire_attack_token(&"sorrow_tidal", 2.4):
			action = 1
			_channel_total = TIDAL_CHARGE * effective_windup_scale()
			action_left = _channel_total
			_clear_cast_vfx()
			if warnings_enabled and get_parent() != null:
				_tidal_telegraph = RealmCounterVfx.spawn_tidal_telegraph(
					get_parent(), global_position, TIDAL_RADIUS, _channel_total)
				if _tidal_telegraph != null:
					_owned.append(weakref(_tidal_telegraph))


func _mourner_step(delta: float, distance: float, flat: Vector3) -> void:
	if action == 1:
		_stop()
		if is_instance_valid(_cast_halo):
			_cast_halo.rotate_y(delta * 2.8)
		if action_left <= 0.0:
			_clear_cast_vfx()
			release_cry()
			action = 3
			action_left = 3.4
	else:
		var has_sight := _line_clear(target.global_position + Vector3.UP)
		if not _is_target_in_attack_range(engage_range) or not has_sight:
			_move_with_tactical_query(
				delta,
				run_speed,
				12.0,
				5.0,
				engage_range * 0.94,
				1.35,
				TacticalQuery3D.DEFAULT_MUZZLE_FORWARD,
				1.0
			)
		else:
			_clear_tactical_goal()
			_chase(flat, 13.0)
		if not is_traversing_nav_link() and action_left <= 0.0 and _is_target_in_attack_range(engage_range) and has_sight:
			action = 1
			lamp_broken = false
			_channel_total = 1.05 * effective_windup_scale()
			action_left = _channel_total
			_spawn_mourner_cast_halo()


func _spawn_mourner_cast_halo() -> void:
	_clear_cast_vfx()
	if not warnings_enabled:
		return
	_cast_halo = MeshInstance3D.new()
	_cast_halo.name = "MournerCastHalo"
	_cast_halo.mesh = EnemyVfxStyle.carved_halo_mesh(0.46, 0.70, 0.10, 16)
	_cast_halo.material_override = EnemyVfxStyle.make_status_material(
		0, Color(0.10, 0.64, 1.0), Color(0.80, 0.98, 1.0), 1.35)
	_cast_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cast_halo.position = Vector3(0.0, 1.45 if variant == 3 else 0.78, 0.0)
	add_child(_cast_halo)


func _clear_cast_vfx() -> void:
	if is_instance_valid(_tidal_telegraph):
		if _tidal_telegraph.has_method("cancel"):
			_tidal_telegraph.call("cancel")
		else:
			_tidal_telegraph.queue_free()
	_tidal_telegraph = null
	if is_instance_valid(_cast_halo):
		_cast_halo.queue_free()
	_cast_halo = null
	if is_instance_valid(_ambush_pre_vfx):
		_ambush_pre_vfx.queue_free()
	_ambush_pre_vfx = null


func release_tidal_burst() -> void:
	_clear_cast_vfx()
	_release_attack_token()
	tidal_bursts += 1
	if get_parent() != null:
		RealmCounterVfx.spawn_tidal_eruption(get_parent(), global_position, TIDAL_RADIUS)
	if not is_instance_valid(target):
		return
	var offset := target.global_position - global_position
	var flat_dist := Vector2(offset.x, offset.z).length()
	if flat_dist <= TIDAL_RADIUS and offset.y < 1.15 and _line_clear(target.global_position + Vector3.UP):
		var th: Health = target.get("health") as Health
		if th != null and not th.is_dead():
			th.apply_damage(TIDAL_DAMAGE * realm_damage_scale, Hitbox.BodyPart.BODY, self, {
				"tag": &"sorrow_tidal_burst",
			})
		if target is Player and flat_dist > 0.35:
			var pull_dir := Vector3(-offset.x, 0.0, -offset.z).normalized()
			(target as Player).apply_external_impulse(pull_dir, 8.5, 0.32)
	elif target is Player:
		relief_left = RELIEF_DURATION
		(target as Player).clear_realm_effect(effect_key)


func _sync_tidal_telegraph() -> void:
	if variant != 1 or not is_instance_valid(_tidal_telegraph) or get_parent() == null:
		return
	var y := BoonVfxStyle.surface_y(get_parent(), global_position, 0.04)
	_tidal_telegraph.global_position = Vector3(global_position.x, y, global_position.z)


func is_casting_channel() -> bool:
	return not is_boss and variant != 0 and action == 1


func interrupt_cast_by_fear(_ctx: Dictionary) -> bool:
	if not is_casting_channel():
		return false
	_clear_cast_vfx()
	_release_attack_token()
	lamp_broken = false
	visual.set_cast(0.0)
	visual.quiet = false
	action = 3
	action_left = 2.2
	tidal_cooldown = maxf(tidal_cooldown, 2.4)
	_impact_left = maxf(_impact_left, 0.9)
	counter_interrupt_count += 1
	return true

func _chase(flat: Vector3, stop_distance: float) -> void:
	if flat.length() < stop_distance:
		var new_court := is_instance_valid(arena) and arena.ordinary_layout > 0
		if not new_court or _line_clear(target.global_position+Vector3.UP):
			_stop()
			return
	_move_or_direct(target.global_position, run_speed)

func _corroding(delta: float, _distance: float, flat: Vector3) -> void:
	if action == 0 or action == 3:
		var has_sight := _line_clear(target.global_position + Vector3.UP)
		if not _is_target_in_attack_range(engage_range) or not has_sight:
			_move_with_tactical_query(
				delta,
				run_speed,
				10.0,
				4.5,
				engage_range * 0.92,
				1.25,
				TacticalQuery3D.DEFAULT_MUZZLE_FORWARD,
				1.0
			)
		else:
			_clear_tactical_goal()
			_chase(flat, 6.0)
		if _is_target_in_attack_range(engage_range) and action_left <= 0:
			_clear_tactical_goal()
			start_dive()
	elif action == 1:
		_stop()
		if not _pre_emerge_active and action_left <= CORRODER_PRE_EMERGE_TIME:
			_begin_resurface_telegraph()
		if action_left <= 0:
			resurface()
	elif action == 2:
		_stop()
		if action_left <= 0:
			_clear_cast_vfx()
			spit()
			action = 3
			action_left = 3.1

func start_dive() -> void:
	if is_traversing_nav_link() or state == State.DEAD:
		return
	_clear_ambush_warning()
	_clear_cast_vfx()
	_pre_emerge_active = false
	_corroder_emerge_spot = Vector3.INF
	action = 1
	action_left = 1.1*boon_windup_scale
	visual.set_submerged(true)
	_set_hitboxes_layer(CollisionLayers.NONE)
	_play_ambush_cue(&"corroder_dive", global_position, 1.0, -5.0)
	if is_instance_valid(arena):
		arena.add_ripple(global_position)

func _begin_resurface_telegraph() -> void:
	_pre_emerge_active = true
	if not is_instance_valid(target):
		return
	_corroder_emerge_spot = _find_resurface_spot()
	if _corroder_emerge_spot == Vector3.INF:
		return
	_play_ambush_cue(&"corroder_emerge", _corroder_emerge_spot, 0.86, -5.5)
	if is_instance_valid(arena):
		arena.add_ripple(_corroder_emerge_spot)
	if warnings_enabled and get_parent() != null:
		_spawn_pre_emerge_vfx(_corroder_emerge_spot, maxf(action_left, 0.15))
		var total_warn := maxf(action_left, 0.05) + CORRODER_RESURFACE_WINDUP * effective_windup_scale()
		Events.ambush_warning.emit(self, _corroder_emerge_spot, total_warn + 0.15, AMBUSH_WARNING_COLOR)
		ambush_warning_emits += 1

func _find_resurface_spot() -> Vector3:
	if not is_instance_valid(target):
		return Vector3.INF
	var base_dir := Vector3(target.global_basis.z.x, 0.0, target.global_basis.z.z)
	if base_dir.length_squared() < 0.001:
		base_dir = Vector3.BACK
	else:
		base_dir = base_dir.normalized()
	var space := get_world_3d().direct_space_state
	var nav_map := _agent.get_navigation_map() if _agent != null else RID()
	var check_nav := _is_nav_map_ready(nav_map)
	var query := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.9
	query.shape = capsule
	query.collision_mask = CollisionLayers.WORLD
	var excl: Array[RID] = _hitbox_rids.duplicate()
	excl.append(get_rid())
	query.exclude = excl
	for dist: float in CORRODER_RESURFACE_FALLBACKS:
		for deg: float in [0.0, 45.0, -45.0, 90.0, -90.0, 135.0, -135.0, 180.0]:
			var dir := base_dir.rotated(Vector3.UP, deg_to_rad(deg))
			var candidate := target.global_position + dir * dist
			var ray := PhysicsRayQueryParameters3D.create(
				target.global_position + Vector3.UP,
				candidate + Vector3.UP,
				CollisionLayers.WORLD
			)
			var wall := space.intersect_ray(ray)
			if not wall.is_empty():
				candidate = (wall.position as Vector3) + (wall.normal as Vector3) * 0.65 - Vector3.UP
			var floor_y := _probe_safe_floor_y(candidate, target.global_position.y, 1.5)
			if is_inf(floor_y):
				continue
			candidate.y = floor_y
			if check_nav:
				var nav_pt := NavigationServer3D.map_get_closest_point(nav_map, candidate)
				if Vector2(nav_pt.x - candidate.x, nav_pt.z - candidate.z).length() > 1.5 \
						or absf(nav_pt.y - candidate.y) > 1.2:
					continue
			query.transform = Transform3D(Basis.IDENTITY, candidate + Vector3.UP)
			if space.intersect_shape(query, 1).is_empty():
				return candidate
	return Vector3.INF

func _spawn_pre_emerge_vfx(spot: Vector3, duration: float) -> void:
	_clear_cast_vfx()
	if get_parent() == null:
		return
	_tidal_telegraph = RealmCounterVfx.spawn_tidal_telegraph(
		get_parent(), spot, 2.35, duration + 0.15)
	if _tidal_telegraph != null:
		_owned.append(weakref(_tidal_telegraph))
	var plume := Node3D.new()
	plume.name = "CorroderPreEmergePlume"
	var y := BoonVfxStyle.surface_y(get_parent(), spot, 0.04)
	var ring := MeshInstance3D.new()
	ring.mesh = EnemyVfxStyle.carved_halo_mesh(0.55, 1.18, 0.12, 16)
	ring.material_override = EnemyVfxStyle.make_status_material(
		0, Color(0.14, 0.78, 1.0), Color(0.84, 0.99, 1.0), 1.65)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(0.0, 0.14, 0.0)
	plume.add_child(ring)
	var spire_mesh := CylinderMesh.new()
	spire_mesh.top_radius = 0.08
	spire_mesh.bottom_radius = 0.42
	spire_mesh.height = 1.65
	spire_mesh.radial_segments = 8
	var spire := MeshInstance3D.new()
	spire.mesh = spire_mesh
	spire.material_override = EnemyVfxStyle.make_status_material(
		0, Color(0.18, 0.84, 1.0), Color(0.88, 0.99, 1.0), 1.45)
	spire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spire.position = Vector3(0.0, 0.84, 0.0)
	plume.add_child(spire)
	get_parent().add_child(plume)
	plume.global_position = Vector3(spot.x, y, spot.z)
	_ambush_pre_vfx = plume
	_owned.append(weakref(plume))

func _spawn_corroder_charge_halo() -> void:
	if not warnings_enabled:
		return
	if is_instance_valid(_cast_halo):
		_cast_halo.queue_free()
	_cast_halo = MeshInstance3D.new()
	_cast_halo.name = "CorroderChargeHalo"
	_cast_halo.mesh = EnemyVfxStyle.carved_halo_mesh(0.54, 0.84, 0.12, 16)
	_cast_halo.material_override = EnemyVfxStyle.make_status_material(
		0, Color(0.16, 0.84, 1.0), Color(0.88, 0.99, 1.0), 1.65)
	_cast_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cast_halo.position = Vector3(0.0, 1.15, 0.0)
	add_child(_cast_halo)

func _play_ambush_cue(kind: StringName, world_pos: Vector3, pitch := 1.0, volume_db := -2.0) -> void:
	if not is_inside_tree():
		return
	if not is_instance_valid(_ambush_voice):
		_ambush_voice = AudioStreamPlayer3D.new()
		_ambush_voice.name = "AmbushAudio"
		_ambush_voice.unit_size = 6.5
		_ambush_voice.max_distance = 34.0
		_ambush_voice.max_db = 2.0
		_ambush_voice.attenuation_filter_cutoff_hz = 14000.0
		add_child(_ambush_voice)
	_ambush_voice.top_level = true
	_ambush_voice.global_position = world_pos + Vector3.UP * 0.9
	_ambush_voice.stream = SorrowSoundBank.get_sound(kind)
	_ambush_voice.pitch_scale = pitch
	_ambush_voice.volume_db = volume_db
	_ambush_voice.play()
	ambush_audio_plays += 1

func _clear_ambush_warning() -> void:
	Events.ambush_warning_cleared.emit(self)

func resurface() -> void:
	if not is_instance_valid(target):
		return
	var chosen := Vector3.INF
	if _pre_emerge_active and _corroder_emerge_spot != Vector3.INF:
		var flat_delta := Vector2(_corroder_emerge_spot.x - target.global_position.x, _corroder_emerge_spot.z - target.global_position.z).length()
		if flat_delta <= 6.8:
			chosen = _corroder_emerge_spot
	if chosen == Vector3.INF:
		chosen = _find_resurface_spot()
	if chosen != Vector3.INF:
		global_position = chosen
	_pre_emerge_active = false
	_corroder_emerge_spot = Vector3.INF
	visual.set_submerged(false)
	_set_hitboxes_layer(CollisionLayers.HITBOXES)
	dives += 1
	action = 2
	action_left = CORRODER_RESURFACE_WINDUP * effective_windup_scale()
	_corroder_windup_total = action_left
	_play_ambush_cue(&"corroder_emerge", global_position, 1.12, -1.5)
	if warnings_enabled and get_parent() != null:
		_clear_cast_vfx()
		_tidal_telegraph = RealmCounterVfx.spawn_tidal_telegraph(
			get_parent(), global_position, 2.35, action_left)
		if _tidal_telegraph != null:
			_owned.append(weakref(_tidal_telegraph))
		_spawn_corroder_charge_halo()
		Events.ambush_warning.emit(self, global_position, action_left + 0.12, AMBUSH_WARNING_COLOR)
		ambush_warning_emits += 1
	if is_instance_valid(arena):
		arena.add_ripple(global_position)

func spit() -> void:
	_clear_ambush_warning()
	if not is_instance_valid(target):
		return
	var ambush_bonus := 0.0
	var to_self := (global_position - target.global_position) * Vector3(1.0, 0.0, 1.0)
	var player_forward := (-target.global_basis.z) * Vector3(1.0, 0.0, 1.0)
	if to_self.length_squared() > 0.001 and player_forward.length_squared() > 0.001:
		if to_self.normalized().dot(player_forward.normalized()) < -0.15:
			ambush_bonus = 4.0 * realm_damage_scale
	var bullet := SorrowGlob.new()
	bullet.source = self
	bullet.caster_ref = weakref(self)
	bullet.effect_target = target as Player
	bullet.effect_key = effect_key
	bullet.damage = 22.0 * realm_damage_scale + ambush_bonus
	bullet.speed = CORRODER_GLOB_SPEED
	bullet.max_distance = 22.0
	bullet.exclude = _hitbox_rids.duplicate()
	get_parent().add_child(bullet)
	bullet.global_position = global_position+Vector3.UP*1.1
	bullet.look_at(target.global_position+Vector3.UP)
	_owned.append(weakref(bullet))
	Events.projectile_registered.emit(bullet)
	glob_count += 1

func release_cry() -> void:
	cries += 1
	var pulse := SorrowCry.new()
	pulse.source = self
	pulse.target = target as Player
	pulse.effect_key = effect_key
	pulse.damage = 12.0 * realm_damage_scale
	get_parent().add_child(pulse)
	pulse.global_position = global_position
	_owned.append(weakref(pulse))
	if lamp_broken:
		lamp_broken = false
		return
	if is_instance_valid(target) and get_parent() != null:
		var origin := global_position + Vector3.UP * 1.2
		var aim := (target.global_position + Vector3.UP * 1.05 - origin)
		if aim.length_squared() > 0.001:
			var base_dir := aim.normalized()
			for deg: float in SHEAR_FAN_DEGREES:
				var dir := base_dir.rotated(Vector3.UP, deg_to_rad(deg)).normalized()
				var blade := SorrowWaterShear.new()
				blade.source = self
				blade.caster_ref = weakref(self)
				blade.effect_target = target as Player
				blade.effect_key = _shear_effect_key
				blade.damage = SHEAR_DAMAGE * realm_damage_scale
				blade.speed = SHEAR_SPEED
				blade.max_distance = 22.0
				blade.exclude = _hitbox_rids.duplicate()
				get_parent().add_child(blade)
				blade.global_position = origin
				blade.look_at(origin + dir, Vector3.UP)
				_owned.append(weakref(blade))
				Events.projectile_registered.emit(blade)
				shear_count += 1

func _line_clear(point: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position+Vector3.UP,point,CollisionLayers.WORLD)).is_empty()

func _on_damaged(_amount: float, _part: Hitbox.BodyPart, source: Node) -> void:
	# A crit or mask hit already interrupted the entire channel in before_damage.
	if variant == 2 and is_casting_channel() and source is Player and ($CoreHitbox as Hitbox).resolving_surface_hit:
		lamp_broken = true
		visual.quiet = true

func _on_died(_source: Node) -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	_stop()
	_leave_cover()
	_release_firing_position()
	collision_layer = CollisionLayers.NONE
	_set_hitboxes_layer(CollisionLayers.NONE)
	_clear_owned()
	visual.die(global_position+Vector3.UP,Vector3.BACK)
	Events.enemy_killed.emit(self)

func _clear_owned() -> void:
	_pre_emerge_active = false
	_corroder_emerge_spot = Vector3.INF
	_clear_ambush_warning()
	if is_instance_valid(_ambush_voice) and _ambush_voice.playing:
		_ambush_voice.stop()
	_clear_cast_vfx()
	if is_instance_valid(target) and target is Player:
		(target as Player).clear_realm_effect(effect_key)
		(target as Player).clear_realm_effect(_shear_effect_key)
	for ref in _owned:
		var node := ref.get_ref() as Node
		if is_instance_valid(node):
			node.queue_free()
	_owned.clear()

func _exit_tree() -> void:
	_clear_owned()

func set_boon_animation_scale(_value: float) -> void:
	pass

func _align_hitboxes() -> void:
	var rig := visual.skeleton
	var head := visual.model.to_global(rig.get_bone_global_pose(rig.find_bone("Head")).origin)
	(get_node("HeadHitbox") as Hitbox).position = to_local(head)
	var chest := visual.model.to_global(rig.get_bone_global_pose(rig.find_bone("Chest")).origin)
	var hips := visual.model.to_global(rig.get_bone_global_pose(rig.find_bone("Hips")).origin)
	(get_node("TorsoHitbox") as Hitbox).position = to_local((chest+hips)*0.5)
	var collision := get_node("TorsoHitbox/Shape") as CollisionShape3D
	var shape := collision.shape.duplicate() as CapsuleShape3D
	shape.radius = 0.3
	shape.height = maxf(0.65,hips.distance_to(chest)+0.4)
	collision.shape = shape
	var core := $CoreHitbox as Hitbox
	if variant == 2:
		# The lantern is a separate body target. HEAD would always trigger the full counter.
		core.body_part = Hitbox.BodyPart.BODY
		core.position = visual.model.transform * SorrowVisual.Regalia.LAMP
	else:
		core.position = to_local(chest) + Vector3.FORWARD * 0.25
	if variant == 1:
		# Aiming at the big bell should deal body damage, even above the stooped head.
		var bell := CollisionShape3D.new()
		var dome := CapsuleShape3D.new()
		dome.radius = 0.415
		dome.height = 1.18
		bell.shape = dome
		bell.position = Vector3(0, 1.623, 0.31) - $TorsoHitbox.position
		$TorsoHitbox.add_child(bell)


func _preferred_navigation_layers() -> int:
	if variant == 1:
		return GroundLocomotion3D.NAV_MASK_MELEE
	return GroundLocomotion3D.NAV_MASK_RANGED
