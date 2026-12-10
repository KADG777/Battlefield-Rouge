class_name SorrowMonolith
extends SorrowRealmEnemy
## The song whale breaches, calls the tide and dives through the mirror.
signal realm_defeated(realm_id: int)
signal phase_changed(new_phase: int)
enum Move { RAIN, TIDE, SLAP, CRY, VORTEX }

const BASE_HEALTH := 2475.0
## The flood reads the fight: a 0.14m film at full health, a 0.3m shelf under
## water at half health, the 0.6m shelf before the end, and 1.15m as the
## ceiling the basin geometry can show.
const WATER_FLOOR := 0.14
const WATER_GRIEF := 1.35
const WATER_CREEP := 0.008
const WATER_CAP := 1.15
const WINDUP := 1.1
const ACTIVE := 0.8
const RECOVER_QUICK := 0.9
const RECOVER_PHASE_TWO := 1.15
const SLAP_REACH := 3.3
const SLAP_LUNGE := 3.5
const LUNGE_SPEED := 7.0
const CRY_COOLDOWN := 5.0
const VORTEX_WINDUP := 1.25
const VORTEX_COOLDOWN := 10.0
const VORTEX_COOLDOWN_PHASE_TWO := 7.5
const VORTEX_INITIAL_COOLDOWN := 4.5
const VORTEX_DURATION := 9.0
const VORTEX_RADIUS := SorrowRealm.WHIRLPOOL_RADIUS
const VORTEX_FLANK_DISTANCE := 6.5
const DIVE_TIME := 0.38
const BREACH_WARNING_TIME := 1.15
const BREACH_IMPACT_TIME := 0.14
const BREACH_DURATION := 0.76
const BREACH_RADIUS := 3.2
const BREACH_DAMAGE := 32.0
const BREACH_HEIGHT := 2.4
const BREACH_WARNING := preload("res://actors/boss/sorrow_monolith/breach_warning.gdshader")
const TIDE_CREST_HEIGHT := 1.8
const TIDE_CLEARANCE := 0.66
const TIDE_DAMAGE := 22.0
const UNDERTOW_MOVE := 0.72
const UNDERTOW_PULL := 3.4
const AIM_OFFSET := Vector3.UP * 0.8
const SWIM_SPEED := 3.3
# Ordered along the shore, clear of the four refuge platforms.
const CHANNEL := [Vector2(-13,-8),Vector2(-12,-13),Vector2(-8,-17.9),Vector2(0,-18.4),
	Vector2(8.2,-16.6),Vector2(13.3,-10),Vector2(14.7,-2),Vector2(14.3,6),
	Vector2(12.1,11.3),Vector2(9.8,16.9),Vector2(3.2,19),Vector2(-5.1,18.4),
	Vector2(-11.6,13.7),Vector2(-14.2,6.8),Vector2(-15.1,-1.0)]
var _channel_index := -1
const DORSAL_VENT := Vector3.UP * 2.6

var move_kind := Move.RAIN
var locked_point := Vector3.ZERO
var battle_elapsed := 0.0
var raised_water := WATER_FLOOR
var tears_released := 0
var tides_released := 0
var slaps := 0
var globs_fired := 0
var vortices_released := 0
var breaches_released := 0
var tell: MeshInstance3D
var boss_phase := 1
var submerged := false
var submerge_left := 0.0
var _breach_point := Vector3.INF
var _breach_elapsed := -1.0
var _second_tide_left := -1.0
var _cry_cooldown := 0.0
var _vortex_cooldown := 0.0
var _vortex_points: Array[Vector3] = []
var _extra_tells: Array[MeshInstance3D] = []
var _moves_since_dive := 0
var _cycle_step := 0
var _lunge_left := 0.0
var _undertow_key: StringName

func _enter_tree() -> void:
	variant = 2
	is_boss = true
	super._enter_tree()
func _ready() -> void:
	super._ready()
	health.max_health = BASE_HEALTH
	health.health = BASE_HEALTH
	health.headshot_multiplier = 1.25
	action_left = 1.4
	# The first wail waits: an opening choke would steal the room's opening beat.
	_cry_cooldown = CRY_COOLDOWN
	_vortex_cooldown = VORTEX_INITIAL_COOLDOWN
	_undertow_key = StringName("%s_undertow" % effect_key)
	rotation.y = 1.94
	health.after_damage.connect(_on_phase_damage)
	if extreme_measures_rank > 0:
		apply_extreme_measures(extreme_measures_rank)


const EXTREME_PHASE2_RATIO := 0.75
const EXTREME_PHASE2_TEMPO := 1.32
var extreme_measures_rank := 0
var extreme_measures_active := false
var extreme_combos_triggered := 0
var _extreme_cross_tide_left := -1.0


func phase2_threshold() -> float:
	return EXTREME_PHASE2_RATIO if extreme_measures_active else 0.50


func apply_extreme_measures(rank: int) -> void:
	extreme_measures_rank = clampi(rank, 0, EdictCatalog.max_rank("h7"))
	extreme_measures_active = EdictCatalog.is_boss_extreme_active("sorrow", extreme_measures_rank)
	if is_instance_valid(visual) and visual.has_method("set_extreme_mode"):
		visual.call("set_extreme_mode", extreme_measures_active)
	if extreme_measures_active and is_instance_valid(health) and not health.is_dead() \
			and boss_phase == 1 and health.health <= health.max_health * phase2_threshold():
		_enter_phase_two()


func _on_phase_damage(_context: Dictionary) -> void:
	if boss_phase != 1 or health.is_dead():
		return
	if health.health > health.max_health * phase2_threshold():
		return
	_enter_phase_two()


func _enter_phase_two() -> void:
	if boss_phase >= 2 or health.is_dead():
		return
	boss_phase = 2
	boss_phase_tempo_scale = EXTREME_PHASE2_TEMPO if extreme_measures_active else 1.20
	_vortex_cooldown = minf(_vortex_cooldown, 1.4 if extreme_measures_active else 2.0)
	health.max_shield = roundf(health.max_health * 0.15)
	health.shield_points = health.max_shield
	health.shield_regeneration_rate = 0.0
	health.shield_changed.emit(health.shield_points)
	if is_instance_valid(visual) and visual.has_method("set_extreme_pulse"):
		visual.call("set_extreme_pulse", 1.55 if extreme_measures_active else 1.0)
	phase_changed.emit(2)
func _swim_channel(delta: float) -> void:
	if not is_instance_valid(arena):
		_stop()
		return
	var local := arena.to_local(global_position)
	var here := Vector2(local.x,local.z)
	if _channel_index<0:
		var closest := INF
		for i in CHANNEL.size():
			var start: Vector2 = CHANNEL[i]
			var next := (i+1)%CHANNEL.size()
			var point := Geometry2D.get_closest_point_to_segment(here,start,CHANNEL[next])
			var distance := here.distance_squared_to(point)
			if distance<closest:
				closest = distance
				_channel_index = next
	var waypoint: Vector2 = CHANNEL[_channel_index]
	if here.distance_to(waypoint)<1.35:
		_channel_index = (_channel_index+1)%CHANNEL.size()
		waypoint = CHANNEL[_channel_index]
	var swim_dir := arena.global_basis * Vector3(waypoint.x-here.x,0,waypoint.y-here.y).normalized()
	var speed := SWIM_SPEED*(0.55 if action==1 else 1.0)
	velocity.x = move_toward(velocity.x,swim_dir.x*speed,delta*6.5)
	velocity.z = move_toward(velocity.z,swim_dir.z*speed,delta*6.5)
	_face(swim_dir,delta*0.55)

func _has_live_target() -> bool:
	if not is_instance_valid(target):
		return false
	var hp := target.get_node_or_null("Health") as Health
	return hp == null or not hp.is_dead()

func _physics_process(delta: float) -> void:
	if state == State.DEAD or boon_stunned or boon_time_scale <= 0:
		return
	delta *= boon_time_scale
	var windup := 0.0
	if action == 1 and warnings_enabled:
		var duration := VORTEX_WINDUP if move_kind==Move.VORTEX else WINDUP
		windup = clampf(1.0-action_left/(duration*maxf(0.01,boon_windup_scale)),0,1)
	var figure := visual as SorrowMonolithVisual
	figure.advance_pose(delta,raised_water,windup,move_kind in [Move.CRY,Move.TIDE],move_kind==Move.SLAP,_breach_elapsed)
	if not _has_live_target():
		_stop()
		_clear_tell()
		_clear_undertow()
		_second_tide_left = -1.0
		_extreme_cross_tide_left = -1.0
		if submerged or _breach_elapsed >= 0.0:
			_finish_breach()
		return
	if _second_tide_left > 0.0:
		_second_tide_left -= delta
		if _second_tide_left <= 0.0:
			_second_tide_left = -1.0
			_spawn_tide()
	if _extreme_cross_tide_left > 0.0:
		_extreme_cross_tide_left -= delta
		if _extreme_cross_tide_left <= 0.0:
			_extreme_cross_tide_left = -1.0
			_release_extreme_cross_tide()
	battle_elapsed += delta
	_rise_water()
	_cry_cooldown = maxf(0.0,_cry_cooldown-delta)
	_vortex_cooldown = maxf(0.0,_vortex_cooldown-delta)
	if action == 1 and move_kind == Move.VORTEX:
		_spin_vortex_tells(delta)
	if submerged:
		_tick_ambush(delta)
		return
	if _breach_elapsed >= 0.0:
		_tick_breach(delta)
		return
	if not is_on_floor():
		velocity.y -= gravity*delta
	if _impact_left > 0:
		_impact_left -= delta
		velocity.x = _impact_velocity.x
		velocity.z = _impact_velocity.z
		_impact_velocity = _impact_velocity.move_toward(Vector3.ZERO,IMPACT_DECAY*delta)
		_boon_move_and_slide()
		return
	if move_kind == Move.SLAP and action in [1,2]:
		_stop()
	else:
		_swim_channel(delta)
	action_left -= delta*effective_attack_scale()
	visual.set_cast(1.0 if warnings_enabled and action == 1 else 0.0)
	figure.slam = maxf(0.0,action_left/ACTIVE) if action == 2 and move_kind == Move.SLAP else 0.0
	figure.tail_strike = windup if action == 1 and move_kind == Move.TIDE else 0.0
	if action == 2 and move_kind == Move.TIDE:
		figure.tail_strike = -maxf(0.0,action_left/ACTIVE)*0.85
	if action == 1 and move_kind == Move.TIDE and is_instance_valid(tell):
		tell.global_position = Vector3(global_position.x,raised_water+0.06,global_position.z)
	if move_kind == Move.SLAP:
		if action == 1:
			_face(locked_point-global_position,delta)
		_lunge(delta)
	match action:
		0, 3:
			if action_left <= 0:
				if _moves_since_dive >= 2:
					start_submerge()
				else:
					begin_move(_next_move())
		1:
			if action_left <= 0:
				_release()
				action = 2
				action_left = ACTIVE
		_:
			if action_left <= 0:
				action = 3
				action_left = RECOVER_PHASE_TWO if boss_phase >= 2 else RECOVER_QUICK
				_lunge_left = 0.0
	_undertow()
	_boon_move_and_slide()

## Nothing here divides out the tempo twice: the shared action clock already
## runs on effective_attack_scale(), so the windup only carries the boon layer.
func begin_move(kind: int) -> void:
	if state == State.DEAD or submerged or _breach_elapsed>=0.0 or not _has_live_target():
		return
	move_kind = kind
	_moves_since_dive += 1
	locked_point = target.global_position
	action = 1
	action_left = (VORTEX_WINDUP if kind == Move.VORTEX else WINDUP)*boon_windup_scale
	_lunge_left = SLAP_LUNGE if kind == Move.SLAP else 0.0
	_clear_tell()
	if kind == Move.VORTEX:
		_arm_vortex()
		return
	if warnings_enabled:
		var radius := 4.1
		match kind:
			Move.SLAP:
				radius = SLAP_REACH
			Move.TIDE:
				radius = 2.4
			Move.CRY:
				radius = 5.0
		tell = _build_move_tell_visual(kind, radius)
		get_parent().add_child(tell)
		var center := global_position if kind in [Move.CRY,Move.TIDE] else locked_point
		tell.global_position = Vector3(center.x,raised_water+0.06,center.z)

func _build_move_tell_visual(kind: int, radius: float) -> MeshInstance3D:
	var mark := MeshInstance3D.new()
	mark.name = "AbyssalMoveTell"
	var disc := PlaneMesh.new()
	disc.size = Vector2(radius * 2.0, radius * 2.0)
	mark.mesh = disc
	var tint := Color(0.08, 0.54, 0.92) if kind == Move.CRY else Color(0.12, 0.68, 0.88)
	var mat := EnemyVfxStyle.make_shockwave_material(
		3, tint, Color(0.72, 0.95, 1.0), Color(0.006, 0.016, 0.036), float(kind) * 0.41
	)
	mat.set_shader_parameter("progress", 0.55)
	mark.material_override = mat
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mark

func _vortex_slots_needed() -> int:
	return 2 if boss_phase >= 2 else 1

func _next_move() -> int:
	if _cry_cooldown <= 0.0 and (move_kind == Move.RAIN or move_kind == Move.SLAP):
		_cry_cooldown = CRY_COOLDOWN
		return Move.CRY
	if _vortex_cooldown <= 0.0 and is_instance_valid(arena) and arena.active_whirlpool_count()+_vortex_slots_needed() <= SorrowRealm.WHIRLPOOL_LIMIT:
		_vortex_cooldown = VORTEX_COOLDOWN_PHASE_TWO if boss_phase >= 2 else VORTEX_COOLDOWN
		return Move.VORTEX
	var cycle: Array[int] = [Move.TIDE, Move.SLAP, Move.RAIN]
	var choice := cycle[_cycle_step % cycle.size()]
	_cycle_step = (_cycle_step + 1) % cycle.size()
	return choice

## Marks the funnel centres before they open. Phase two brackets the player
## with a second funnel on the flank nearer the basin middle.
func _arm_vortex() -> void:
	_vortex_points.clear()
	var available := SorrowRealm.WHIRLPOOL_LIMIT-arena.active_whirlpool_count() if is_instance_valid(arena) else _vortex_slots_needed()
	if available <= 0:
		return
	var primary := locked_point
	if is_instance_valid(arena):
		primary = arena.resolve_whirlpool_point(locked_point,VORTEX_RADIUS)
	if primary == Vector3.INF:
		return
	_vortex_points.append(primary)
	if boss_phase >= 2 and available >= 2:
		var flank := _flank_vortex_point(primary)
		if flank != Vector3.INF:
			_vortex_points.append(flank)
	if not warnings_enabled:
		return
	for point in _vortex_points:
		var mark := _vortex_tell()
		get_parent().add_child(mark)
		mark.global_position = Vector3(point.x,raised_water+0.07,point.z)
		if tell == null:
			tell = mark
		else:
			_extra_tells.append(mark)
		if is_instance_valid(arena):
			arena.add_ripple(point,1.3)

func _flank_vortex_point(primary: Vector3) -> Vector3:
	var axis := (locked_point-global_position)*Vector3(1,0,1)
	if axis.length_squared() < 0.0001:
		axis = Vector3.FORWARD
	var side := Vector3(-axis.z,0.0,axis.x).normalized()*VORTEX_FLANK_DISTANCE
	var flank := primary+side
	if absf((primary-side).x) < absf(flank.x):
		flank = primary-side
	if not is_instance_valid(arena):
		return flank
	return arena.resolve_whirlpool_point(flank,VORTEX_RADIUS,[primary])

## Swirling abyssal vortex telegraph with fluid caustic currents and dark core pull.
## Keeps root MeshInstance3D spinning via _spin_vortex_tells for visibility and tests.
func _vortex_tell() -> MeshInstance3D:
	var surge := EnemyVfxStyle.preset_surge()
	var mark := MeshInstance3D.new()
	mark.name = "AbyssalVortexTell"
	var disc := PlaneMesh.new()
	disc.size = Vector2(VORTEX_RADIUS * 2.05, VORTEX_RADIUS * 2.05)
	mark.mesh = disc
	var mat := EnemyVfxStyle.make_shockwave_material(
		3,
		Color(0.10, 0.78, 0.86),
		Color(0.76, 0.98, 1.0),
		Color(0.004, 0.010, 0.026),
		0.17
	)
	mark.material_override = mat
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Sculpted low-profile spiral crest ring above water surface so rotation reads in 3D
	var crest := MeshInstance3D.new()
	crest.name = "VortexSpiralCrest"
	crest.mesh = EnemyVfxStyle.radial_wave_band_mesh(0.68, PI, 48, 4)
	var crest_mat := EnemyVfxStyle.make_shockwave_material(
		1,
		Color(0.10, 0.72, 0.88),
		Color(0.75, 0.96, 1.0),
		Color(0.008, 0.022, 0.048),
		0.52
	)
	crest_mat.set_shader_parameter("wave_radius", VORTEX_RADIUS)
	crest.material_override = crest_mat
	crest.scale = Vector3(VORTEX_RADIUS * 0.96, 0.55 if surge < 0.5 else 0.88, VORTEX_RADIUS * 0.96)
	crest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.add_child(crest)
	return mark

func _tell_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat

func _spin_vortex_tells(delta: float) -> void:
	if is_instance_valid(tell):
		tell.global_position.y = raised_water+0.07
		tell.rotate_y(delta*3.2)
	for mark in _extra_tells:
		if is_instance_valid(mark):
			mark.global_position.y = raised_water+0.07
			mark.rotate_y(delta*3.2)

func _release_vortex() -> void:
	if is_instance_valid(arena):
		for point in _vortex_points:
			if arena.spawn_whirlpool(point,VORTEX_RADIUS,VORTEX_DURATION) != Vector3.INF:
				vortices_released += 1
	_vortex_points.clear()
	if extreme_measures_active and is_instance_valid(target):
		_release_extreme_weeping_ring()

func _release() -> void:
	_clear_tell()
	_clear_undertow()
	if move_kind == Move.RAIN:
		_release_rain()
	elif move_kind == Move.TIDE:
		_spawn_tide()
		if boss_phase >= 2:
			_second_tide_left = 0.55
		if extreme_measures_active:
			_extreme_cross_tide_left = 0.42
	elif move_kind == Move.SLAP:
		_release_slap()
	elif move_kind == Move.VORTEX:
		_release_vortex()
	else:
		_release_cry()


func _release_extreme_cross_tide() -> void:
	if state == State.DEAD or health.is_dead() or not _has_live_target():
		return
	_spawn_tide()
	var origin := global_position + DORSAL_VENT
	var base := (target.global_position + AIM_OFFSET - origin).normalized()
	for angle in [-0.32, -0.12, 0.12, 0.32]:
		var heading := base.rotated(Vector3.UP, angle)
		var bolt := Projectile.spawn(get_parent(), origin + heading * 1.1, heading, self,
			11.0 * realm_damage_scale, 18.0, _hitbox_rids.duplicate(), Color(0.35, 0.62, 0.78))
		_owned.append(weakref(bolt))
	extreme_combos_triggered += 1


func _release_extreme_weeping_ring() -> void:
	var origin := global_position + DORSAL_VENT
	for i in 6:
		var angle := TAU * float(i) / 6.0 + 0.25
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var bolt := Projectile.spawn(get_parent(), origin + dir * 1.4, dir, self,
			12.0 * realm_damage_scale, 16.5, _hitbox_rids.duplicate(), Color(0.42, 0.72, 0.88))
		_owned.append(weakref(bolt))
	extreme_combos_triggered += 1

func _release_rain() -> void:
	for x in range(-2,3):
		for z in range(-2,3):
			_drop_tear(locked_point+Vector3(x*1.65,9,z*1.65))
	if boss_phase >= 2:
		for index in 12:
			var angle := TAU*index/12.0
			_drop_tear(locked_point+Vector3(cos(angle)*4.5,9,sin(angle)*4.5))
	_fire_aimed_globs()
	_pull_into_water()

func _drop_tear(from: Vector3) -> void:
	var bullet := Projectile.spawn(get_parent(),from,Vector3.DOWN,self,8*realm_damage_scale,13,_hitbox_rids.duplicate(),Projectile.realm_tint(&"sorrow"))
	bullet.max_distance = 13
	_owned.append(weakref(bullet))
	tears_released += 1

## The grid punishes standing still; these two bolts aim at where the player
## actually is, so simply walking out of the marked square is not enough.
func _fire_aimed_globs() -> void:
	var aim := target.global_position+AIM_OFFSET
	var origin := global_position+DORSAL_VENT
	var side := (aim-origin)*Vector3(1,0,1)
	side = side.normalized().cross(Vector3.UP)*0.9
	_fire_glob(origin+side,aim-(origin+side))
	_fire_glob(origin-side,aim-(origin-side))

func _fire_glob(from: Vector3, direction: Vector3) -> void:
	var aim := direction.normalized()
	if aim.length_squared() < 0.0001:
		return
	var bolt := SorrowGlob.new()
	bolt.source = self
	bolt.caster_ref = weakref(self)
	bolt.effect_target = target as Player
	bolt.effect_key = effect_key
	bolt.damage = 10*realm_damage_scale
	bolt.speed = 14
	bolt.max_distance = 40
	bolt.exclude = _hitbox_rids.duplicate()
	get_parent().add_child(bolt)
	bolt.global_position = from
	bolt.look_at(from+aim,Vector3.UP if absf(aim.y) < 0.99 else Vector3.FORWARD)
	_owned.append(weakref(bolt))
	Events.projectile_registered.emit(bolt)
	globs_fired += 1

## Shallow water is a hazard, not cover: it slows the swimmer and, when the
## rain is called, hands them back to the marked square.
func _pull_into_water() -> void:
	var player := target as Player
	if player == null or not _is_wet():
		return
	var inward := (locked_point-player.global_position)*Vector3(1,0,1)
	if inward.length_squared() < 0.25:
		return
	player.apply_external_impulse(inward.normalized(),UNDERTOW_PULL,0.3)

func _release_slap() -> void:
	slaps += 1
	var offset := target.global_position-locked_point
	if Vector2(offset.x,offset.z).length() < SLAP_REACH and _line_clear(target.global_position+Vector3.UP):
		var hp := target.get_node("Health") as Health
		var dealt := hp.apply_damage(24*realm_damage_scale,Hitbox.BodyPart.BODY,self,{"tag":&"monolith_slap"})
		if dealt > 0 and target.has_method("apply_external_impulse"):
			target.call("apply_external_impulse",target.global_position-global_position,12.0,0.25)
	_water_shock(locked_point)
	if is_instance_valid(arena):
		arena.add_ripple(locked_point)

## The palm throws a short ring of basin water. Only feet still standing in
## the mirror get clipped, which is what the ruins are for.
func _water_shock(point: Vector3) -> void:
	var ring := SorrowTide.new()
	ring.source = self
	ring.target = target as Player
	ring.water_level = raised_water
	ring.damage = 8*realm_damage_scale
	ring.speed = 26.0
	ring.max_radius = 3.0
	get_parent().add_child(ring)
	ring.global_position = point
	_owned.append(weakref(ring))

func _release_cry() -> void:
	cries += 1
	var pulse := ChokingCry.new()
	pulse.source = self
	pulse.target = target as Player
	pulse.effect_key = effect_key
	get_parent().add_child(pulse)
	pulse.global_position = global_position
	_owned.append(weakref(pulse))
	if boss_phase < 2:
		return
	for index in 3:
		var angle := TAU*index/3.0+rotation.y
		_fire_glob(global_position+DORSAL_VENT,Vector3(cos(angle),-0.05,sin(angle)))

func _spawn_tide() -> void:
	var wave := SorrowTide.new()
	wave.source = self
	wave.target = target as Player
	wave.arena = arena
	wave.water_level = raised_water
	wave.damage = TIDE_DAMAGE*realm_damage_scale
	wave.crest_height = TIDE_CREST_HEIGHT
	wave.clearance = TIDE_CLEARANCE
	wave.max_radius = 70.0
	get_parent().add_child(wave)
	wave.global_position = global_position
	_owned.append(weakref(wave))
	tides_released += 1

## First watch the whale sink, then lock a spot under the player's feet.
func start_submerge() -> void:
	if state == State.DEAD or submerged or _breach_elapsed>=0.0 or not _has_live_target():
		return
	submerged = true
	submerge_left = DIVE_TIME
	_breach_point = Vector3.INF
	_moves_since_dive = 0
	_lunge_left = 0.0
	_stop()
	_clear_tell()
	_clear_undertow()
	action = 0
	(visual as SorrowMonolithVisual).tail_strike = 0.0
	visual.set_cast(0.0)
	visual.set_submerged(true)
	collision_layer = CollisionLayers.NONE
	_set_hitboxes_layer(CollisionLayers.NONE)
	if warnings_enabled and is_instance_valid(arena):
		arena.add_ripple(global_position,1.8)

func _tick_ambush(delta: float) -> void:
	submerge_left -= delta
	if submerge_left > 0.0:
		if is_instance_valid(tell):
			tell.global_position.y = raised_water+0.065
			tell.set_instance_shader_parameter("countdown",submerge_left/BREACH_WARNING_TIME)
		return
	if _breach_point == Vector3.INF:
		_breach_point = _ambush_spot()
		if _breach_point == Vector3.INF:
			_finish_breach()
			return
		submerge_left = BREACH_WARNING_TIME
		if warnings_enabled:
			_show_breach_warning()
		return
	_begin_breach()

func _show_breach_warning() -> void:
	tell = MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE*BREACH_RADIUS*2.0
	tell.mesh = mesh
	var material := ShaderMaterial.new()
	material.shader = BREACH_WARNING
	tell.material_override = material
	tell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(tell)
	tell.global_position = Vector3(_breach_point.x,raised_water+0.065,_breach_point.z)

func _begin_breach() -> void:
	submerged = false
	submerge_left = 0.0
	global_position = _breach_point
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	_channel_index = -1
	visual.set_submerged(false)
	_breach_elapsed = 0.0

func _tick_breach(delta: float) -> void:
	var previous := _breach_elapsed
	_breach_elapsed += delta
	if previous < BREACH_IMPACT_TIME and _breach_elapsed >= BREACH_IMPACT_TIME:
		_release_breach()
	if _breach_elapsed >= BREACH_DURATION:
		_finish_breach()

func _release_breach() -> void:
	_clear_tell()
	_set_hitboxes_layer(CollisionLayers.HITBOXES)
	breaches_released += 1
	if is_instance_valid(arena):
		arena.add_ripple(global_position,2.0)
	var splash := SorrowTide.new()
	splash.source = self
	splash.arena = arena
	splash.water_level = raised_water
	splash.crest_height = 2.25
	splash.speed = 21.0
	splash.max_radius = BREACH_RADIUS+0.5
	splash.damage = 0.0
	get_parent().add_child(splash)
	splash.global_position = global_position
	_owned.append(weakref(splash))
	if get_parent() != null:
		EnemyVfxStyle.spawn_ground_ripple(
			get_parent(), Vector3(global_position.x, raised_water + 0.05, global_position.z),
			BREACH_RADIUS * 1.35, 3,
			Color(0.08, 0.56, 0.96), Color(0.74, 0.96, 1.0), Color(0.006, 0.016, 0.038), 0.72
		)
	var offset := target.global_position-global_position
	var flat := Vector2(offset.x,offset.z)
	if flat.length_squared() > BREACH_RADIUS*BREACH_RADIUS or target.global_position.y > raised_water+BREACH_HEIGHT:
		return
	if not _line_clear(target.global_position+Vector3.UP*0.85):
		return
	var hp := target.get_node("Health") as Health
	var dealt := hp.apply_damage(BREACH_DAMAGE*realm_damage_scale,Hitbox.BodyPart.BODY,self,{"tag":&"sorrow_breach"})
	if dealt > 0 and target is Player:
		var outward := Vector3(flat.x,0.0,flat.y).normalized()
		(target as Player).apply_external_impulse(outward+Vector3.UP*0.34,12.0,0.29)

func _finish_breach() -> void:
	_clear_tell()
	submerged = false
	submerge_left = 0.0
	_breach_point = Vector3.INF
	_breach_elapsed = -1.0
	visual.set_submerged(false)
	collision_layer = CollisionLayers.ENEMIES
	_set_hitboxes_layer(CollisionLayers.HITBOXES)
	action = 3
	action_left = RECOVER_PHASE_TWO if boss_phase>=2 else RECOVER_QUICK

## A player standing on a ruin or shore can only be targeted in nearby water.
func _ambush_spot() -> Vector3:
	var goal := target.global_position
	var heading := global_position-goal
	var start := atan2(heading.z,heading.x)
	for radius: float in [0.0,2.0,3.8,5.5,7.5]:
		var samples := 1 if radius == 0.0 else 12
		for index in samples:
			var angle := start+TAU*index/samples
			var candidate := goal+Vector3(cos(angle),0,sin(angle))*radius
			if is_instance_valid(arena):
				var local := arena.to_local(candidate)
				if not arena.inside_whale_pool(Vector2(local.x,local.z),1.5):
					continue
			var spot := _floor_below(candidate)
			if spot == Vector3.INF or spot.y > raised_water+0.07 or not _navigable(spot) or _capsule_blocked(spot):
				continue
			return spot
	return Vector3.INF

func _floor_below(at: Vector3) -> Vector3:
	var hit := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(at+Vector3.UP*6.0,at+Vector3.DOWN*12.0,CollisionLayers.WORLD))
	if hit.is_empty() or hit.normal.y < 0.7:
		return Vector3.INF
	return hit.position+Vector3.UP*0.05

func _navigable(spot: Vector3) -> bool:
	var map := _agent.get_navigation_map()
	if not map.is_valid():
		return true
	# A room without baked polygons cannot answer, and the floor probe above
	# already proved there is ground: only judge points the mesh covers.
	if not NavigationServer3D.map_get_closest_point_owner(map,spot).is_valid():
		return true
	return NavigationServer3D.map_get_closest_point(map,spot).distance_to(spot) <= 1.5

func _capsule_blocked(spot: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 1.1
	capsule.height = 4.2
	query.shape = capsule
	query.transform = Transform3D(Basis.IDENTITY,spot+Vector3.UP*2.2)
	query.collision_mask = CollisionLayers.WORLD
	return not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

## Runs while the rain is gathering and while a tide is in the water: standing
## in the shallows costs movement speed for as long as the wave is coming.
func _undertow() -> void:
	var active := (action == 1 and (move_kind == Move.RAIN or move_kind == Move.TIDE)) or (action == 2 and move_kind == Move.TIDE)
	var player: Player = target as Player if _has_live_target() else null
	if player == null or not active or not _is_wet():
		_clear_undertow()
		return
	player.set_realm_effect(_undertow_key,{"owner":self,"duration":0.2,"move_multiplier":UNDERTOW_MOVE})

func _clear_undertow() -> void:
	var player: Player = target as Player if is_instance_valid(target) else null
	if player != null:
		player.clear_realm_effect(_undertow_key)

func _is_wet() -> bool:
	return _has_live_target() and target.global_position.y <= raised_water+0.25

## Closes up to 3.5m on the marked square while the arm is coming down, so a
## dodge has to be a real step and not a wiggle.
func _lunge(delta: float) -> void:
	if _lunge_left <= 0.0:
		return
	var toward := (locked_point-global_position)*Vector3(1,0,1)
	if toward.length() < 0.4:
		_lunge_left = 0.0
		return
	var speed := minf(LUNGE_SPEED,_lunge_left/maxf(delta,0.0001))
	var dir := toward.normalized()
	velocity.x = dir.x*speed
	velocity.z = dir.z*speed
	_lunge_left -= speed*delta

func _rise_water() -> void:
	raised_water = clampf(WATER_FLOOR+(1.0-health.health/health.max_health)*WATER_GRIEF+battle_elapsed*WATER_CREEP,WATER_FLOOR,WATER_CAP)
	if is_instance_valid(arena):
		arena.set_water_level(raised_water)

func _on_died(source: Node) -> void:
	if state == State.DEAD:
		return
	_second_tide_left = -1.0
	_extreme_cross_tide_left = -1.0
	submerged = false
	submerge_left = 0.0
	_breach_elapsed = -1.0
	_breach_point = Vector3.INF
	_clear_tell()
	visual.set_submerged(false)
	super._on_died(source)
	if is_instance_valid(arena):
		arena.clear_whirlpools()
		arena.set_deprivation(true)
	realm_defeated.emit(3)
func _clear_tell() -> void:
	if is_instance_valid(tell):
		tell.queue_free()
	tell = null
	for mark in _extra_tells:
		if is_instance_valid(mark):
			mark.queue_free()
	_extra_tells.clear()
func _clear_owned() -> void:
	_clear_undertow()
	super._clear_owned()
func _exit_tree() -> void:
	_second_tide_left = -1.0
	_clear_tell()
	super._exit_tree()

## A mourner's cry only slows the hands. The monolith's own wail replaces that
## entry with the choking version the boss fight is built around.
class ChokingCry extends SorrowCry:
	const DURATION := 2.2
	const RELOAD_MULTIPLIER := 0.55
	const COOLDOWN_MULTIPLIER := 1.6
	var _landed := false

	func _physics_process(delta: float) -> void:
		_landed = hit_player
		super._physics_process(delta)
		if hit_player and not _landed and is_instance_valid(target):
			target.set_realm_effect(effect_key,{"owner":source,"duration":DURATION,"reload_multiplier":RELOAD_MULTIPLIER,"cooldown_multiplier":COOLDOWN_MULTIPLIER,"monochrome":1.0})
