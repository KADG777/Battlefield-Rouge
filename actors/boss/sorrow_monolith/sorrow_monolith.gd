class_name SorrowMonolith
extends SorrowRealmEnemy
## The song whale breaches, calls the tide and dives through the mirror.
signal realm_defeated(realm_id: int)
signal phase_changed(new_phase: int)
enum Move { RAIN, TIDE, SLAP, CRY, VORTEX, TSUNAMI_WALL }

const BASE_HEALTH := 6000.0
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
const SLAP_REACH := 4.8
const SLAP_LUNGE := 5.5
const LUNGE_SPEED := 8.8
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
const BREACH_RADIUS := 5.2
const BREACH_DAMAGE := 26.0
const BREACH_HEIGHT := 2.4
const BREACH_LEAD_TIME := 0.25
const BREACH_WARNING := preload("res://actors/boss/sorrow_monolith/breach_warning.gdshader")
const PILLAR_COUNT_P1 := 5
const PILLAR_COUNT_P2 := 7
const PILLAR_STAGGER := 0.30
const PILLAR_LEAD_TIME := 0.40
const ESCORT_SCENE := preload("res://actors/enemy/sorrow/sorrow_realm_enemy.tscn")
const SUMMON_THRESHOLDS: Array[float] = [0.66, 0.33]
const MAX_TIDAL_MINIONS := 4
const TIDE_CREST_HEIGHT := 1.8
const TIDE_CLEARANCE := 0.66
const TIDE_DAMAGE := 18.0
const SLAP_DAMAGE := 20.0
const UNDERTOW_MOVE := 0.72
const UNDERTOW_PULL := 3.4
const AIM_OFFSET := Vector3.UP * 0.8
const SWIM_SPEED := 4.8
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
var pillars_released := 0
var tsunami_walls_released := 0
var minions_summoned := 0
var tell: MeshInstance3D
var boss_phase := 1
var submerged := false
var submerge_left := 0.0
var _breach_point := Vector3.INF
var _breach_elapsed := -1.0
var _breach_caustic_mat: ShaderMaterial
var _second_tide_left := -1.0
var _pillar_chain_left := 0
var _pillar_chain_timer := 0.0
var _summon_thresholds_triggered: Array[float] = []
var _tidal_minions: Array[WeakRef] = []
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
	var figure := visual as SorrowMonolithVisual
	if is_instance_valid(figure) and is_instance_valid(figure.solid_body):
		add_collision_exception_with(figure.solid_body)
	_set_solid_collision(collision_layer != CollisionLayers.NONE)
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
	if health.is_dead():
		return
	var ratio := health.health / maxf(health.max_health, 1.0)
	for threshold in SUMMON_THRESHOLDS:
		if ratio <= threshold and not _summon_thresholds_triggered.has(threshold):
			_summon_thresholds_triggered.append(threshold)
			_summon_tidal_escort(threshold)
	if boss_phase != 1:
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
func _surface_y(pos: Vector3, clearance := 0.04) -> float:
	var base_y := pos.y
	var deprived := is_instance_valid(arena) and arena.deprived
	if not deprived:
		var wl := arena.water_level if is_instance_valid(arena) else raised_water
		base_y = maxf(base_y, wl + clearance)
	var parent := get_parent()
	if parent != null:
		return maxf(BoonVfxStyle.surface_y(parent, Vector3(pos.x, pos.y, pos.z), clearance), base_y)
	return base_y


func _clamp_to_arena_xz(world_pos: Vector3, margin := 1.6) -> Vector3:
	if not is_instance_valid(arena):
		return world_pos
	var local := arena.to_local(world_pos)
	var xz := Vector2(local.x, local.z)
	if arena.boss_arena:
		if not arena.inside_whale_pool(xz, margin):
			var radii := SorrowRealm.WHALE_BASIN.RADII - Vector2.ONE * margin
			var hall_w := SorrowRealm.WHALE_BASIN.HALL_HALF_WIDTH - margin
			var hall_end := SorrowRealm.WHALE_BASIN.HALL_END + margin
			if xz.y < 0.0 and absf(xz.x) <= hall_w and xz.y >= hall_end:
				pass
			elif xz.y < -radii.y * 0.65:
				xz.x = clampf(xz.x, -hall_w, hall_w)
				xz.y = clampf(xz.y, hall_end, 0.0)
			else:
				var scaled := Vector2(xz.x / maxf(radii.x, 1.0), xz.y / maxf(radii.y, 1.0))
				var len_sq := scaled.length_squared()
				if len_sq > 1.0:
					scaled = scaled / sqrt(len_sq)
					xz = Vector2(scaled.x * radii.x, scaled.y * radii.y)
	else:
		xz.x = clampf(xz.x, -19.0 + margin, 19.0 - margin)
		xz.y = clampf(xz.y, -23.0 + margin, 23.0 - margin)
	var clamped_world := arena.to_global(Vector3(xz.x, local.y, xz.y))
	return Vector3(clamped_world.x, world_pos.y, clamped_world.z)


func _predict_player_pos(lead_time: float, margin := 1.6) -> Vector3:
	if not is_instance_valid(target):
		return global_position
	var flat_vel := Vector3(target.velocity.x, 0.0, target.velocity.z)
	var predicted := target.global_position + flat_vel * lead_time
	return _clamp_to_arena_xz(predicted, margin)


func _swim_channel(delta: float) -> void:
	if not _has_live_target():
		_stop()
		return
	var to_player := (target.global_position - global_position) * Vector3(1.0, 0.0, 1.0)
	var dist := to_player.length()
	var dir_to_player := to_player / dist if dist > 0.05 else Vector3.FORWARD
	var flank_sign := 1.0 if fposmod(battle_elapsed, 12.0) < 6.0 else -1.0
	var flank_dir := Vector3(-dir_to_player.z, 0.0, dir_to_player.x) * flank_sign
	var desired_dist := 8.8 if boss_phase >= 2 else 10.2
	var desired_spot := target.global_position - dir_to_player * desired_dist + flank_dir * 4.5
	desired_spot = _clamp_to_arena_xz(desired_spot, 2.0)
	var move_vec := (desired_spot - global_position) * Vector3(1.0, 0.0, 1.0)
	var swim_dir := move_vec.normalized() if move_vec.length_squared() > 0.25 else flank_dir
	var speed := SWIM_SPEED * (0.55 if action == 1 else 1.0)
	velocity.x = move_toward(velocity.x, swim_dir.x * speed, delta * 8.5)
	velocity.z = move_toward(velocity.z, swim_dir.z * speed, delta * 8.5)
	_face(dir_to_player.lerp(swim_dir, 0.35), delta * 0.95)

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
		_pillar_chain_left = 0
		_pillar_chain_timer = 0.0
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
	if _pillar_chain_left > 0:
		_pillar_chain_timer -= delta
		if _pillar_chain_timer <= 0.0:
			_spawn_water_pillar(_predict_player_pos(PILLAR_LEAD_TIME))
			_pillar_chain_left -= 1
			_pillar_chain_timer = PILLAR_STAGGER if _pillar_chain_left > 0 else 0.0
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
	if action == 1 and move_kind in [Move.TIDE, Move.TSUNAMI_WALL] and is_instance_valid(tell):
		tell.global_position = Vector3(global_position.x, _surface_y(global_position, 0.04), global_position.z)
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
	_pillar_chain_left = 0
	_pillar_chain_timer = 0.0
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
			Move.TSUNAMI_WALL:
				radius = 4.6
		tell = _build_move_tell_visual(kind, radius)
		get_parent().add_child(tell)
		var center := global_position if kind in [Move.CRY, Move.TIDE, Move.TSUNAMI_WALL] else locked_point
		tell.global_position = Vector3(center.x, _surface_y(center, 0.04), center.z)

func _build_move_tell_visual(kind: int, radius: float) -> MeshInstance3D:
	var mark := MeshInstance3D.new()
	mark.name = "AbyssalMoveTell"
	if kind == Move.TSUNAMI_WALL:
		var lane := PlaneMesh.new()
		lane.size = Vector2(SorrowTsunamiWall.WALL_WIDTH * 0.72, 3.2)
		lane.subdivide_width = 6
		lane.subdivide_depth = 2
		mark.mesh = lane
		var wave_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_RIPPLE, {
			"progress": 0.42,
			"deep_color": Color(0.012, 0.10, 0.24, 1.0),
			"crest_color": Color(0.22, 0.80, 1.0, 1.0),
			"foam_color": Color(0.90, 0.98, 1.0, 1.0),
			"intensity": 1.35,
		})
		mark.material_override = wave_mat
		var to_target := (locked_point - global_position) * Vector3(1.0, 0.0, 1.0)
		if to_target.length_squared() > 0.01:
			var forward := to_target.normalized()
			var right := forward.cross(Vector3.UP).normalized()
			mark.basis = Basis(right, Vector3.UP, -forward)
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return mark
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
	if boss_phase >= 2:
		cycle = [Move.TIDE, Move.TSUNAMI_WALL, Move.SLAP, Move.RAIN]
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
		mark.global_position = Vector3(point.x, _surface_y(point, 0.04), point.z)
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

func _spin_vortex_tells(delta: float) -> void:
	if is_instance_valid(tell):
		tell.global_position.y = _surface_y(tell.global_position, 0.04)
		tell.rotate_y(delta*3.2)
	for mark in _extra_tells:
		if is_instance_valid(mark):
			mark.global_position.y = _surface_y(mark.global_position, 0.04)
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
			_spawn_tsunami_wall()
		if extreme_measures_active:
			_extreme_cross_tide_left = 0.42
	elif move_kind == Move.TSUNAMI_WALL:
		_spawn_tsunami_wall()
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
	# Predictive tracking water pillar chain-bursts + converging tear clusters on player's path.
	var total_pillars := PILLAR_COUNT_P2 if boss_phase >= 2 else PILLAR_COUNT_P1
	var focus := _predict_player_pos(PILLAR_LEAD_TIME)
	_spawn_water_pillar(focus)
	_pillar_chain_left = maxi(total_pillars - 1, 0)
	_pillar_chain_timer = PILLAR_STAGGER if _pillar_chain_left > 0 else 0.0
	# 25 tracking splash tears arranged in a tight predictive cluster around focus (center tear hits directly).
	_drop_tear(focus + Vector3(0.0, 9.0, 0.0))
	for ring_i in 8:
		var ang := TAU * float(ring_i) / 8.0
		_drop_tear(focus + Vector3(cos(ang) * 1.55, 9.0, sin(ang) * 1.55))
	for outer_i in 16:
		var ang := TAU * float(outer_i) / 16.0
		_drop_tear(focus + Vector3(cos(ang) * 3.10, 9.0, sin(ang) * 3.10))
	if boss_phase >= 2:
		for index in 12:
			var angle := TAU * float(index) / 12.0
			_drop_tear(focus + Vector3(cos(angle) * 4.65, 9.0, sin(angle) * 4.65))
	_fire_aimed_globs()
	_pull_into_water()


func _spawn_water_pillar(spot: Vector3) -> SorrowWaterPillar:
	if get_parent() == null:
		return null
	var clamped := _clamp_to_arena_xz(spot, 1.4)
	var pillar := SorrowWaterPillar.new()
	pillar.source = self
	pillar.target = target as Player
	pillar.arena = arena
	pillar.water_level = raised_water
	pillar.damage_scale = realm_damage_scale
	pillar.warnings_enabled = warnings_enabled
	pillar.exclude_rids = _hitbox_rids.duplicate()
	get_parent().add_child(pillar)
	pillar.global_position = Vector3(clamped.x, _surface_y(clamped, 0.04), clamped.z)
	_owned.append(weakref(pillar))
	pillars_released += 1
	return pillar


func _spawn_tsunami_wall() -> SorrowTsunamiWall:
	if get_parent() == null or not _has_live_target():
		return null
	var to_player := (target.global_position - global_position) * Vector3(1.0, 0.0, 1.0)
	var sweep_dir := to_player.normalized() if to_player.length_squared() > 0.01 else Vector3.BACK
	var spawn_pos := global_position - sweep_dir * 3.5
	var wall := SorrowTsunamiWall.new()
	wall.source = self
	wall.target = target as Player
	wall.arena = arena
	wall.water_level = raised_water
	wall.damage = SorrowTsunamiWall.WALL_DAMAGE * realm_damage_scale
	wall.travel_dir = sweep_dir
	get_parent().add_child(wall)
	wall.global_position = Vector3(spawn_pos.x, _surface_y(spawn_pos, 0.03), spawn_pos.z)
	_owned.append(weakref(wall))
	tsunami_walls_released += 1
	return wall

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
		var dealt := hp.apply_damage(SLAP_DAMAGE*realm_damage_scale,Hitbox.BodyPart.BODY,self,{"tag":&"monolith_slap"})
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
	_set_solid_collision(false)
	_set_hitboxes_layer(CollisionLayers.NONE)
	if warnings_enabled and is_instance_valid(arena):
		arena.add_ripple(global_position,1.8)

func _tick_ambush(delta: float) -> void:
	submerge_left -= delta
	if submerge_left > 0.0:
		if is_instance_valid(tell):
			var frac := clampf(submerge_left / BREACH_WARNING_TIME, 0.0, 1.0)
			tell.global_position.y = _surface_y(_breach_point, 0.04)
			tell.set_instance_shader_parameter("countdown", frac)
			if _breach_caustic_mat != null:
				_breach_caustic_mat.set_shader_parameter("progress", lerpf(0.16, 0.90, frac))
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
	tell.name = "BreachWarningMark"
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE * BREACH_RADIUS * 2.0
	tell.mesh = mesh
	var material := ShaderMaterial.new()
	material.shader = BREACH_WARNING
	tell.material_override = material
	tell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var caustic_ring := MeshInstance3D.new()
	caustic_ring.name = "BreachCausticRing"
	caustic_ring.mesh = BoonVfxStyle.ground_quad(BREACH_RADIUS * 1.18)
	caustic_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_breach_caustic_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_RIPPLE, {
		"progress": 0.90,
		"deep_color": Color(0.014, 0.10, 0.24, 1.0),
		"crest_color": Color(0.28, 0.80, 1.0, 1.0),
		"foam_color": Color(0.92, 0.98, 1.0, 1.0),
		"refraction_strength": 0.026,
		"intensity": 1.25,
	})
	caustic_ring.material_override = _breach_caustic_mat
	caustic_ring.position.y = 0.01
	tell.add_child(caustic_ring)
	get_parent().add_child(tell)
	tell.global_position = Vector3(_breach_point.x, _surface_y(_breach_point, 0.04), _breach_point.z)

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
		var breach_sy := _surface_y(global_position, 0.04)
		_spawn_breach_crest_splash(Vector3(global_position.x, breach_sy, global_position.z))
		EnemyVfxStyle.spawn_ground_ripple(
			get_parent(), Vector3(global_position.x, breach_sy, global_position.z),
			BREACH_RADIUS * 1.35, 3,
			Color(0.08, 0.56, 0.96), Color(0.74, 0.96, 1.0), Color(0.006, 0.016, 0.038), 0.72
		)
	var offset := target.global_position-global_position
	var flat := Vector2(offset.x,offset.z)
	if flat.length_squared() <= BREACH_RADIUS*BREACH_RADIUS and target.global_position.y <= raised_water+BREACH_HEIGHT \
			and _line_clear(target.global_position+Vector3.UP*0.85):
		var hp := target.get_node("Health") as Health
		var dealt := hp.apply_damage(BREACH_DAMAGE*realm_damage_scale,Hitbox.BodyPart.BODY,self,{"tag":&"sorrow_breach"})
		if dealt > 0 and target is Player:
			var outward := Vector3(flat.x,0.0,flat.y).normalized()
			(target as Player).apply_external_impulse(outward+Vector3.UP*0.34,12.0,0.29)
	_set_solid_collision(true)
	_eject_overlapping_player()

func _finish_breach() -> void:
	_clear_tell()
	submerged = false
	submerge_left = 0.0
	_breach_point = Vector3.INF
	_breach_elapsed = -1.0
	visual.set_submerged(false)
	_set_solid_collision(true)
	_set_hitboxes_layer(CollisionLayers.HITBOXES)
	_eject_overlapping_player()
	action = 3
	action_left = RECOVER_PHASE_TWO if boss_phase>=2 else RECOVER_QUICK

func _set_solid_collision(enabled: bool) -> void:
	collision_layer = CollisionLayers.ENEMIES if enabled else CollisionLayers.NONE
	var figure := visual as SorrowMonolithVisual
	if is_instance_valid(figure):
		figure.set_solid_collision(enabled)

func _eject_overlapping_player() -> void:
	if not (target is Player):
		return
	var player := target as Player
	var figure := visual as SorrowMonolithVisual
	if not is_instance_valid(figure) or not is_instance_valid(figure.solid_body):
		return
	var space := get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = CollisionLayers.ENEMIES
	query.transform = Transform3D(Basis.IDENTITY, player.global_position + Vector3.UP * 0.9)
	var overlaps := space.intersect_shape(query, 8)
	var trapped := false
	for hit in overlaps:
		var col: Object = hit.get("collider", null)
		if col == self or col == figure.solid_body:
			trapped = true
			break
	if not trapped:
		return
	var local_pos := to_local(player.global_position)
	var preferred := -1.0 if local_pos.x < 0.0 else 1.0
	query.collision_mask = CollisionLayers.WORLD | CollisionLayers.ENEMIES
	for side: float in [preferred, -preferred]:
		for lateral: float in [2.6, 3.3, 4.0]:
			var candidate := to_global(Vector3(side * lateral, local_pos.y, local_pos.z))
			candidate = _clamp_to_arena_xz(candidate, 1.2)
			var wall_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				player.global_position + Vector3.UP * 0.9,
				candidate + Vector3.UP * 0.9,
				CollisionLayers.WORLD
			))
			if not wall_hit.is_empty():
				continue
			query.transform = Transform3D(Basis.IDENTITY, candidate + Vector3.UP * 0.9)
			if space.intersect_shape(query, 1).is_empty():
				player.global_position = candidate
				player.reset_physics_interpolation()
				return
	var lifted := player.global_position + Vector3.UP * 3.8
	query.transform = Transform3D(Basis.IDENTITY, lifted + Vector3.UP * 0.9)
	if space.intersect_shape(query, 1).is_empty():
		player.global_position = lifted
		player.reset_physics_interpolation()

## Directly locks onto the player's XZ position (with small velocity lead),
## clamped to valid arena bounds so camping corners or dry platforms never breaks targeting.
func _ambush_spot() -> Vector3:
	var goal := _predict_player_pos(BREACH_LEAD_TIME, 1.5)
	var heading := global_position - goal
	var start := atan2(heading.z, heading.x)
	for radius: float in [0.0, 2.0, 3.6, 5.2, 6.8]:
		var samples := 1 if radius == 0.0 else 12
		for index in samples:
			var angle := start + TAU * float(index) / float(samples)
			var candidate := _clamp_to_arena_xz(goal + Vector3(cos(angle), 0.0, sin(angle)) * radius, 1.5)
			var spot := _floor_below(candidate)
			if spot == Vector3.INF or spot.y > raised_water + 0.07 or not _navigable(spot) or _capsule_blocked(spot):
				continue
			return spot
	# Fallback when player camps dry platforms or shore: still lock onto nearest clear floor spot.
	for radius: float in [0.0, 2.0, 3.6, 5.2]:
		var samples := 1 if radius == 0.0 else 8
		for index in samples:
			var angle := start + TAU * float(index) / float(samples)
			var candidate := _clamp_to_arena_xz(goal + Vector3(cos(angle), 0.0, sin(angle)) * radius, 1.5)
			var spot := _floor_below(candidate)
			if spot != Vector3.INF and not _capsule_blocked(spot):
				return spot
	return Vector3(goal.x, maxf(goal.y, 0.05), goal.z)


func _spawn_breach_crest_splash(origin: Vector3) -> void:
	if get_parent() == null:
		return
	var fx := BreachCrestSplash.new()
	fx.source = self
	fx.arena = arena
	fx.water_level = raised_water
	fx.crest_radius = BREACH_RADIUS * 0.92
	fx.crest_height = 2.35
	get_parent().add_child(fx)
	fx.global_position = origin
	_owned.append(weakref(fx))


func active_tidal_minions() -> Array[SorrowRealmEnemy]:
	var alive: Array[SorrowRealmEnemy] = []
	var kept: Array[WeakRef] = []
	for ref in _tidal_minions:
		var minion := ref.get_ref() as SorrowRealmEnemy
		if is_instance_valid(minion) and minion.is_inside_tree() and minion.state != State.DEAD and (minion.health == null or not minion.health.is_dead()):
			alive.append(minion)
			kept.append(ref)
	_tidal_minions = kept
	return alive


func active_tidal_minion_count() -> int:
	return active_tidal_minions().size()


func _summon_tidal_escort(threshold: float) -> void:
	if get_parent() == null or not _has_live_target() or state == State.DEAD or health.is_dead():
		return
	var wave_variants: Array[int] = [0, 2]
	if threshold <= 0.50:
		wave_variants = [0, 0, 2]
	var alive_now := active_tidal_minion_count()
	var slots := MAX_TIDAL_MINIONS - alive_now
	if slots <= 0:
		return
	var to_boss := (global_position - target.global_position) * Vector3(1.0, 0.0, 1.0)
	var base_ang := atan2(to_boss.z, to_boss.x) if to_boss.length_squared() > 0.01 else 0.0
	var flank_offsets: Array[float] = [PI * 0.42, -PI * 0.42, PI * 0.78]
	var spawned := 0
	for i in mini(wave_variants.size(), slots):
		var variant_id: int = wave_variants[i]
		var ang := base_ang + flank_offsets[i % flank_offsets.size()]
		var spawn_pos := _resolve_minion_spawn(ang)
		var minion := ESCORT_SCENE.instantiate() as SorrowRealmEnemy
		if minion == null:
			continue
		minion.variant = variant_id
		minion.arena = arena
		minion.warnings_enabled = warnings_enabled
		minion.position = spawn_pos
		get_parent().add_child(minion)
		minion.global_position = spawn_pos
		minion.apply_realm_scaling(minf(realm_hp_scale, 2.05), realm_damage_scale, realm_tempo_scale)
		minion.setup(target, [])
		_tidal_minions.append(weakref(minion))
		minions_summoned += 1
		spawned += 1
		_spawn_arrival_ripple(spawn_pos)


func _resolve_minion_spawn(angle: float) -> Vector3:
	var anchor := target.global_position if is_instance_valid(target) else global_position
	for dist: float in [7.2, 5.4, 9.2]:
		var candidate := _clamp_to_arena_xz(anchor + Vector3(cos(angle), 0.0, sin(angle)) * dist, 1.8)
		var spot := _floor_below(candidate)
		if spot != Vector3.INF:
			return spot
	var fallback := _clamp_to_arena_xz(anchor + Vector3(cos(angle), 0.0, sin(angle)) * 6.5, 1.8)
	return Vector3(fallback.x, maxf(anchor.y, 0.05), fallback.z)


func _spawn_arrival_ripple(origin: Vector3) -> void:
	if get_parent() == null:
		return
	var fx := ArrivalRippleVfx.new()
	fx.source = self
	fx.arena = arena
	fx.water_level = raised_water
	fx.ripple_radius = 2.4
	get_parent().add_child(fx)
	fx.global_position = Vector3(origin.x, _surface_y(origin, 0.04), origin.z)
	_owned.append(weakref(fx))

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
	_pillar_chain_left = 0
	_pillar_chain_timer = 0.0
	submerged = false
	submerge_left = 0.0
	_breach_elapsed = -1.0
	_breach_point = Vector3.INF
	_clear_tell()
	visual.set_submerged(false)
	_set_solid_collision(false)
	super._on_died(source)
	if is_instance_valid(arena):
		arena.clear_whirlpools()
		arena.set_deprivation(true)
	realm_defeated.emit(3)
func _clear_tell() -> void:
	_breach_caustic_mat = null
	if is_instance_valid(tell):
		tell.queue_free()
	tell = null
	for mark in _extra_tells:
		if is_instance_valid(mark):
			mark.queue_free()
	_extra_tells.clear()
func _clear_owned() -> void:
	_pillar_chain_left = 0
	_pillar_chain_timer = 0.0
	_clear_undertow()
	for ref in _tidal_minions:
		var minion := ref.get_ref() as SorrowRealmEnemy
		if is_instance_valid(minion):
			minion._clear_owned()
			minion.queue_free()
	_tidal_minions.clear()
	super._clear_owned()
func _exit_tree() -> void:
	_second_tide_left = -1.0
	_pillar_chain_left = 0
	_pillar_chain_timer = 0.0
	_clear_tell()
	super._exit_tree()

## A mourner's cry only slows the hands. The monolith's own wail replaces that
## entry with the choking version the boss fight is built around.
class ChokingCry extends SorrowCry:
	const DURATION := 2.2
	const RELOAD_MULTIPLIER := 0.55
	const COOLDOWN_MULTIPLIER := 1.6

	func _init() -> void:
		effect_duration = DURATION
		reload_multiplier = RELOAD_MULTIPLIER
		cooldown_multiplier = COOLDOWN_MULTIPLIER


## 3D breaking crest ring spawned on breach eruption, lifted cleanly above opaque SSR water.
class BreachCrestSplash extends Node3D:
	const DURATION := 0.58
	var source: Enemy
	var arena: SorrowRealm
	var water_level := 0.14
	var crest_radius := 4.8
	var crest_height := 2.35
	var _elapsed := 0.0
	var _mesh_inst: MeshInstance3D
	var _mat: ShaderMaterial

	func _ready() -> void:
		_mesh_inst = MeshInstance3D.new()
		_mesh_inst.name = "BreachCrestSplashMesh"
		_mesh_inst.mesh = BoonVfxStyle.breaking_crest_ring_mesh(crest_radius, crest_height, 48)
		_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_CREST, {
			"progress": 0.08,
			"is_fan": 0.0,
			"deep_color": Color(0.010, 0.09, 0.22, 1.0),
			"mid_color": Color(0.10, 0.60, 0.94, 1.0),
			"crest_silver": Color(0.88, 0.98, 1.0, 1.0),
			"curl_strength": 0.30,
			"intensity": 1.35,
		})
		_mesh_inst.material_override = _mat
		add_child(_mesh_inst)
		_sync_y()

	func _sync_y() -> void:
		var wl := arena.water_level if is_instance_valid(arena) else water_level
		var parent := get_parent()
		var sy := BoonVfxStyle.surface_y(parent, Vector3(global_position.x, global_position.y, global_position.z), 0.04) if parent != null else wl + 0.04
		var deprived := is_instance_valid(arena) and arena.deprived
		global_position.y = sy if deprived else maxf(sy, wl + 0.04)

	func _physics_process(delta: float) -> void:
		if not is_instance_valid(source) or source.health.is_dead():
			queue_free()
			return
		if source.boon_stunned or source.boon_time_scale <= 0.0:
			return
		delta *= source.boon_time_scale
		_elapsed += delta
		_sync_y()
		var t := clampf(_elapsed / DURATION, 0.0, 1.0)
		var sc := lerpf(0.65, 1.25, t)
		_mesh_inst.scale = Vector3(sc, lerpf(0.85, 1.15, sin(t * PI)), sc)
		if _mat != null:
			_mat.set_shader_parameter("progress", lerpf(0.08, 1.0, t))
		if _elapsed >= DURATION:
			queue_free()


## Caustic arrival ripple VFX for summoned tidal escorts, lifted via BoonVfxStyle.surface_y().
class ArrivalRippleVfx extends Node3D:
	const DURATION := 0.65
	var source: Enemy
	var arena: SorrowRealm
	var water_level := 0.14
	var ripple_radius := 2.4
	var _elapsed := 0.0
	var _mesh_inst: MeshInstance3D
	var _mat: ShaderMaterial

	func _ready() -> void:
		_mesh_inst = MeshInstance3D.new()
		_mesh_inst.name = "EscortArrivalRipple"
		_mesh_inst.mesh = BoonVfxStyle.ground_quad(ripple_radius)
		_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_RIPPLE, {
			"progress": 0.12,
			"deep_color": Color(0.012, 0.10, 0.24, 1.0),
			"crest_color": Color(0.22, 0.80, 1.0, 1.0),
			"foam_color": Color(0.88, 0.98, 1.0, 1.0),
			"intensity": 1.30,
		})
		_mesh_inst.material_override = _mat
		add_child(_mesh_inst)

	func _physics_process(delta: float) -> void:
		if not is_instance_valid(source) or source.health.is_dead():
			queue_free()
			return
		if source.boon_stunned or source.boon_time_scale <= 0.0:
			return
		delta *= source.boon_time_scale
		_elapsed += delta
		var t := clampf(_elapsed / DURATION, 0.0, 1.0)
		if _mat != null:
			_mat.set_shader_parameter("progress", lerpf(0.12, 1.0, t))
		if _elapsed >= DURATION:
			queue_free()
