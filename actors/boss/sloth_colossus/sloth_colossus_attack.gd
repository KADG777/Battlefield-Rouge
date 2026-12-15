class_name SlothColossusAttack
extends Node3D
## One pausable clock drives seven authored attacks. Kind 3 drops resin pools on
## the ground the player is actually standing on; kind 4 trades offence for an
## amber shell; kind 5 punishes long-range camping (>14m) with a Gravity Anchor
## Well beneath the player plus a predictive heavy cannon burst across the arena;
## kind 6 applies a heavy Lethargy slow and drops a Shift-dodgeable collapse seal.
const WARNING_TIMES := [0.90, 1.05, 1.20, 0.95, 0.40, 0.78, 0.65]
const WAVE_DAMAGE := 22.0
const WAVE_SPEED := 12.5
const WAVE_SECOND_SPEED := 16.5
const WAVE_SECOND_DELAY := 0.68
const WAVE_THIRD_SPEED := 19.5
const WAVE_THIRD_DELAY := 1.25
const WAVE_MAX_RADIUS := 24.0
const WAVE_MAX_RADIUS_PHASE2 := 44.0
const WAVE_DURATION := 1.95
const WAVE_DURATION_PHASE2 := 2.65
const RAY_SWEEP := 0.80
const RAY_RATE := 2.2
const RAY_DURATION := 2.6
const RAY_STASIS_TIME := 0.8
const RESIN_FALL := 0.75
const RESIN_FLANK := 3.6
const HIBERNATION_TIME := 2.6
const HIBERNATION_FIELD_RADIUS := 9.0
const HIBERNATION_MOVE := 0.65
const CANNON_SPEED := 27.0
const CANNON_MAX_DISTANCE := 58.0
const CANNON_INTERVAL := 0.28
const CANNON_DAMAGE := 16.0
const CANNON_ROUNDS_PHASE1 := 3
const CANNON_ROUNDS_PHASE2 := 4
const LETHARGY_FOLLOW_THROUGH := 0.22
var caster: SlothColossus
var target: CharacterBody3D
var kind := 0
var elapsed := 0.0
var phase := 0
var hit_count := 0
var cancelled := false
var _center := Vector3.ZERO
var _aim := Vector3.FORWARD
var _ring_mat: ShaderMaterial
var _ring: MeshInstance3D
var _beam: MeshInstance3D
var _audio: AudioStreamPlayer3D
var _waves: Array[Dictionary] = []
var _wave_queue: Array[Dictionary] = []
var _ray_damage_left := 0.0
var _ray_splinter_fired := false
var _resin_left := -1.0
var _pending_pools: Array[SlothResinPool] = []
var _field: SlothTimeField
var _channel_left := 0.0
var _channel_active := false
var _effect_source := StringName()
var _cannon_shots_left := 0
var _cannon_next_at := 0.0
var _cannon_fired := 0
var _lethargy_collapse: SlothLethargyCollapse
var _lethargy_after_detonate := -1.0

func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE

func warning_time() -> float:
	return float(WARNING_TIMES[clampi(kind,0,WARNING_TIMES.size()-1)])*caster.boon_windup_scale

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_center = caster.global_position
	var aim_origin := caster.clock_ray_origin() if kind == 2 else caster._eye()
	_aim = (target.global_position + Vector3.UP - aim_origin).normalized()
	_ring_mat = EnemyVfxStyle.make_shockwave_material(
		0,
		Color(1.0, 0.64, 0.14),
		Color(1.0, 0.92, 0.56),
		Color(0.05, 0.03, 0.01),
		0.15
	)
	_ring_mat.set_shader_parameter("wave_radius", 0.35)
	_ring = MeshInstance3D.new()
	_ring.name = "ColossusTelegraphRing"
	_ring.mesh = EnemyVfxStyle.radial_wave_band_mesh(0.72, PI, 56, 5)
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring_y := BoonVfxStyle.surface_y(self, _center, 0.06)
	_ring.position = Vector3(_center.x, ring_y, _center.z)
	_ring.scale = Vector3(1.2, 1.0, 1.2)
	add_child(_ring)
	if kind == 2:
		var beam_mat := EnemyVfxStyle.make_trail_material(
			1,
			Color(1.0, 0.62, 0.14),
			Color(1.0, 0.94, 0.62),
			0.21
		)
		_beam = SlothRealm.line(self, aim_origin, aim_origin + _aim * 36.0, 0.075, beam_mat)
		_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_audio = AudioStreamPlayer3D.new()
	_audio.stream = SlothAttack._tone(false)
	_audio.position = _center
	_audio.unit_size = 15
	_audio.volume_db = -8
	add_child(_audio)
	if caster.warnings_enabled:
		_audio.play()

func _physics_process(delta: float) -> void:
	if cancelled:
		return
	if not is_instance_valid(caster) or caster.state==Enemy.State.DEAD \
			or not is_instance_valid(target) or (target.get_node("Health") as Health).is_dead():
		cancel()
		return
	if caster.boon_time_scale<=0 or caster.boon_stunned:
		return
	delta *= caster.boon_time_scale*caster.effective_attack_scale()
	elapsed += delta
	if phase == 0:
		if not caster.warnings_enabled:
			_audio.stop()
		_ring.visible = caster.warnings_enabled
		if is_instance_valid(_beam):
			_beam.visible = caster.warnings_enabled
		if elapsed < warning_time():
			var r_scale := 1.2 + elapsed / maxf(warning_time(), 0.01) * 1.1
			_ring.scale = Vector3(r_scale, 1.0, r_scale)
			if is_instance_valid(_ring_mat):
				_ring_mat.set_shader_parameter("wave_radius", clampf(elapsed / maxf(warning_time(), 0.01), 0.1, 0.95))
			return
		_release()
	var active := elapsed-warning_time()
	match kind:
		0:
			_update_waves(active,delta)
		1:
			var r_barrage := 2.0 + active * 1.2
			_ring.scale = Vector3(r_barrage, 1.0, r_barrage)
			if active>=0.45:
				finish()
		2:
			_ray_damage_left = maxf(0,_ray_damage_left-delta)
			var rate_mult := 2.4 if (caster.extreme_measures_active and caster.boss_phase >= 2) else (2.0 if caster.boss_phase >= 2 else 1.0)
			var rate := RAY_RATE * rate_mult
			var direction := _aim.rotated(Vector3.UP,sin(active*rate)*RAY_SWEEP)
			_update_ray(direction)
			if caster.extreme_measures_active and caster.boss_phase >= 2 and not _ray_splinter_fired and active >= RAY_DURATION * 0.48:
				_ray_splinter_fired = true
				_fire_extreme_ray_splinters()
			if active>=RAY_DURATION:
				finish()
		3:
			_update_resin(delta)
		4:
			_update_hibernation(delta)
		5:
			_update_gravity_cannon(active)
		6:
			_update_lethargy_collapse(delta)

func _release() -> void:
	phase = 1
	_ring.hide()
	if is_instance_valid(_beam):
		_beam.show()
	_audio.stop()
	_audio.stream = SlothAttack._tone(true)
	_audio.play()
	match kind:
		0:
			_spawn_wave(WAVE_SPEED, _wave_max_radius())
			if caster.boss_phase >= 2:
				_wave_queue.append({
					"delay": WAVE_SECOND_DELAY,
					"speed": WAVE_SECOND_SPEED,
					"max_radius": WAVE_MAX_RADIUS_PHASE2,
					"drop_resin": caster.extreme_measures_active,
				})
			if caster.extreme_measures_active:
				_wave_queue.append({
					"delay": WAVE_THIRD_DELAY,
					"speed": WAVE_THIRD_SPEED,
					"max_radius": WAVE_MAX_RADIUS_PHASE2,
					"drop_resin": false,
				})
				caster.extreme_combos_triggered += 1
		1:
			_barrage()
		3:
			_launch_resin()
		4:
			_begin_hibernation()
		5:
			_launch_gravity_cannon()
		6:
			_launch_lethargy_collapse()


func _wave_max_radius() -> float:
	return WAVE_MAX_RADIUS_PHASE2 if caster.boss_phase >= 2 else WAVE_MAX_RADIUS


## Kind 0: every wave is its own front using PR #396 shader shockwave bands;
## phase 2 escalates to a full-arena low jumpable/dashable shockwave ring.
func _spawn_wave(speed: float, max_radius := WAVE_MAX_RADIUS) -> void:
	var ring := MeshInstance3D.new()
	ring.name = "ColossusShockwaveRing"
	ring.mesh = EnemyVfxStyle.radial_wave_band_mesh(0.76, PI, 64, 5)
	var mat := EnemyVfxStyle.make_shockwave_material(
		0,
		Color(1.0, 0.64, 0.14),
		Color(1.0, 0.94, 0.58),
		Color(0.05, 0.03, 0.01),
		0.17 * float(_waves.size() + 1)
	)
	mat.set_shader_parameter("wave_radius", 0.15)
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring_y := BoonVfxStyle.surface_y(self, _center, 0.07)
	ring.position = Vector3(_center.x, ring_y, _center.z)
	ring.scale = Vector3(0.4, 1.0, 0.4)
	ring.visible = caster.warnings_enabled
	add_child(ring)
	_waves.append({
		"radius": 0.0,
		"speed": speed,
		"max_radius": max_radius,
		"hit": false,
		"ring": ring,
		"mat": mat,
	})

func _update_waves(active: float, delta: float) -> void:
	while not _wave_queue.is_empty() and active >= float(_wave_queue[0]["delay"]):
		var item: Dictionary = _wave_queue.pop_front()
		_spawn_wave(float(item["speed"]), float(item.get("max_radius", _wave_max_radius())))
		if bool(item.get("drop_resin", false)) and is_instance_valid(target):
			caster.spawn_resin_pool(target.global_position)
	for index in range(_waves.size() - 1, -1, -1):
		var wave: Dictionary = _waves[index]
		var previous: float = wave["radius"]
		wave["radius"] = previous + float(wave["speed"]) * delta
		var radius: float = wave["radius"]
		var max_r := float(wave.get("max_radius", WAVE_MAX_RADIUS))
		var ring: MeshInstance3D = wave["ring"]
		var mat: ShaderMaterial = wave.get("mat") as ShaderMaterial
		if is_instance_valid(ring):
			ring.scale = Vector3(maxf(radius, 0.1), 1.0, maxf(radius, 0.1))
		if is_instance_valid(mat):
			mat.set_shader_parameter("wave_radius", clampf(radius / maxf(max_r, 1.0), 0.0, 1.0))
		_test_wave(wave, previous)
		if radius >= max_r:
			if is_instance_valid(ring):
				ring.queue_free()
			_waves.remove_at(index)
	var base_cap := WAVE_DURATION_PHASE2 if caster.boss_phase >= 2 else WAVE_DURATION
	var wait_cap := base_cap + (0.45 if caster.extreme_measures_active else 0.0)
	if active >= wait_cap:
		finish()


func _fire_extreme_ray_splinters() -> void:
	if not is_instance_valid(target):
		return
	var origin := caster.clock_ray_origin()
	var base_dir := (target.global_position + Vector3.UP - origin).normalized()
	for angle in [-0.24, 0.0, 0.24]:
		var heading := base_dir.rotated(Vector3.UP, angle)
		caster.register_projectile(SlothRealmProjectile.launch(
			caster.get_parent(), origin, heading, caster,
			13.0 * caster.realm_damage_scale, 0.35, null
		))
	caster.extreme_combos_triggered += 1

func _test_wave(wave: Dictionary,previous: float) -> void:
	if bool(wave["hit"]):
		return
	var offset := target.global_position-_center
	var distance := Vector2(offset.x,offset.z).length()
	var radius: float = wave["radius"]
	var max_r := float(wave.get("max_radius", WAVE_MAX_RADIUS))
	if distance<previous-0.6 or distance>radius+0.6 or distance>max_r:
		return
	if offset.y>0.35 or offset.y< -0.5:
		return
	if not caster.clear_path(_center+Vector3.UP*0.6,target.global_position+Vector3.UP*0.6):
		return
	wave["hit"] = true
	var dealt := (target.get_node("Health") as Health).apply_damage(WAVE_DAMAGE*caster.realm_damage_scale,Hitbox.BodyPart.BODY,caster,{"tag":&"colossus_slam"})
	if dealt>0:
		hit_count += 1
		if target.has_method("apply_external_impulse"):
			target.call("apply_external_impulse",offset.normalized(),7.0,0.22)

## Kind 1: the phase 2 middle pair homes, so slow strafing no longer clears the
## whole fan by walking sideways.
func _barrage() -> void:
	var phase_two := caster.boss_phase>=2
	var count := 9 if phase_two else 7
	var middle := int(count*0.5)
	var from := caster._eye()+Vector3.UP*0.8
	var point := target.global_position+Vector3.UP
	for i in count:
		var spacing := 0.45 if phase_two else 0.5
		var origin := from+Vector3((i-middle)*spacing,absf(i-middle)*0.12,0)
		var fan := 0.10 if phase_two else 0.065
		var heading := (point-origin).normalized().rotated(Vector3.UP,(i-middle)*fan)
		var homing: Node3D = target if phase_two and (i==3 or i==4) else null
		var waiting := (0.65 if phase_two else 0.9)+i*(0.08 if phase_two else 0.10)
		var shot := SlothRealmProjectile.launch(caster.get_parent(),origin,
			heading,caster,12*caster.realm_damage_scale,waiting,homing)
		shot.max_distance = 56.0
		caster.register_projectile(shot)


## Kind 5: Anti-camp Gravity Anchor Well beneath the player + predictive heavy
## cannon burst reaching >= 40m across the entire arena.
func _launch_gravity_cannon() -> void:
	if not is_instance_valid(target):
		finish()
		return
	caster.spawn_gravity_well(target.global_position)
	if caster.boss_phase >= 2:
		var vel := target.velocity if target is CharacterBody3D else Vector3.ZERO
		var lead_flat := Vector3(vel.x, 0.0, vel.z)
		var second_pos: Vector3
		if lead_flat.length_squared() > 1.0:
			second_pos = target.global_position + lead_flat.normalized() * 4.2
		else:
			var side := (target.global_position - _center).cross(Vector3.UP)
			side.y = 0.0
			side = side.normalized() if side.length_squared() > 0.01 else Vector3.RIGHT
			second_pos = target.global_position + side * 4.2
		caster.spawn_gravity_well(second_pos)
	_cannon_shots_left = CANNON_ROUNDS_PHASE2 if caster.boss_phase >= 2 else CANNON_ROUNDS_PHASE1
	_cannon_next_at = 0.0
	_cannon_fired = 0


func _update_gravity_cannon(active: float) -> void:
	while _cannon_shots_left > 0 and active >= _cannon_next_at:
		_fire_predictive_cannon(_cannon_fired)
		_cannon_fired += 1
		_cannon_shots_left -= 1
		_cannon_next_at += CANNON_INTERVAL
	if _cannon_shots_left <= 0 and active >= _cannon_next_at + 0.18:
		finish()


## Kind 6: Snaps a heavy Lethargy slow onto the player and drops a calibrated
## collapse seal directly over them. Walking under the slow cannot escape; a
## single Shift dash breaks Lethargy and clears the blast radius cleanly.
func _launch_lethargy_collapse() -> void:
	if not is_instance_valid(target):
		finish()
		return
	var parent := caster.get_parent()
	if parent != null and caster.warnings_enabled:
		EnemyVfxStyle.spawn_ground_ripple(
			parent, _center, 7.5, 4,
			Color(0.98, 0.58, 0.14), Color(1.0, 0.92, 0.58), Color(0.05, 0.03, 0.01), 0.42
		)
	_lethargy_collapse = caster.spawn_lethargy_collapse(target.global_position)
	_lethargy_after_detonate = -1.0
	if not is_instance_valid(_lethargy_collapse):
		finish()


func _update_lethargy_collapse(delta: float) -> void:
	if not is_instance_valid(_lethargy_collapse) or _lethargy_collapse.is_queued_for_deletion():
		finish()
		return
	if _lethargy_collapse.detonated:
		if _lethargy_collapse.hit_player and hit_count == 0:
			hit_count = 1
		if _lethargy_after_detonate < 0.0:
			_lethargy_after_detonate = 0.0
		else:
			_lethargy_after_detonate += delta
		if _lethargy_after_detonate >= LETHARGY_FOLLOW_THROUGH:
			finish()


func _fire_predictive_cannon(shot_index: int) -> void:
	if not is_instance_valid(target) or not is_instance_valid(caster):
		return
	var origin := caster.clock_ray_origin() + Vector3.UP * 0.45
	var target_pos := target.global_position + Vector3.UP * 1.0
	var dist := origin.distance_to(target_pos)
	var target_vel := target.velocity if target is CharacterBody3D else Vector3.ZERO
	var lead_t := clampf(dist / CANNON_SPEED, 0.0, 0.80) * 0.65
	var predicted := target_pos + Vector3(target_vel.x, 0.0, target_vel.z) * lead_t
	var fan_yaw := 0.0
	if shot_index % 3 == 1:
		fan_yaw = 0.045
	elif shot_index % 3 == 2:
		fan_yaw = -0.045
	var heading := (predicted - origin).normalized().rotated(Vector3.UP, fan_yaw)
	var homing: Node3D = target if (shot_index % 2 == 0) else null
	var shot := SlothRealmProjectile.launch(
		caster.get_parent(),
		origin,
		heading,
		caster,
		CANNON_DAMAGE * caster.realm_damage_scale,
		0.14,
		homing
	)
	shot.speed = CANNON_SPEED
	shot.max_distance = CANNON_MAX_DISTANCE
	shot.homing_time = 0.85
	shot.scale = Vector3.ONE * 1.25
	caster.register_projectile(shot)

func _update_ray(direction: Vector3) -> void:
	var from := caster.clock_ray_origin()
	var end := from+direction*30
	var hit := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from,end,CollisionLayers.WORLD|CollisionLayers.HITBOXES|CollisionLayers.DECOY_HITBOXES,caster._hitbox_rids))
	if not hit.is_empty():
		end = hit.position
	var axis := (end-from).normalized()
	(_beam.mesh as CylinderMesh).height = from.distance_to(end)
	_beam.position = (from+end)*0.5
	var side := axis.cross(Vector3.FORWARD)
	if side.length_squared()<0.001:
		side = axis.cross(Vector3.RIGHT)
	side = side.normalized()
	_beam.basis = Basis(side,axis,side.cross(axis).normalized())
	if not hit.is_empty() and hit.collider is Hitbox and (hit.collider as Hitbox).health.get_parent()==target \
			and _ray_damage_left<=0:
		var dealt: float = (hit.collider as Hitbox).apply_hit_at(10*caster.realm_damage_scale,caster,end,direction)
		_ray_damage_left = 0.45
		if dealt>0:
			hit_count += 1
			if target.has_method("set_realm_effect"):
				target.call("set_realm_effect",StringName("colossus_ray_%d"%get_instance_id()),{"duration":RAY_STASIS_TIME,"move_multiplier":0.45,"dash_distance_multiplier":0.65})

## Kind 3: marks where the player stands plus the flanks it would strafe into;
## walking out of the footprint is the whole counterplay.
func _launch_resin() -> void:
	var flat := target.global_position-_center
	flat.y = 0.0
	var side := flat.normalized().cross(Vector3.UP).normalized()
	if side.length_squared()<0.001:
		side = Vector3.RIGHT
	var points: Array[Vector3] = [target.global_position]
	var extra := 2 if caster.boss_phase>=2 else 1
	for i in extra:
		var flank_sign := 1.0 if i%2==0 else -1.0
		points.append(target.global_position+side*RESIN_FLANK*flank_sign)
	for point in points:
		var pool := caster.spawn_resin_pool(point)
		if is_instance_valid(pool):
			_pending_pools.append(pool)
	_resin_left = RESIN_FALL

func _update_resin(delta: float) -> void:
	_resin_left -= delta
	if _resin_left>0.0:
		return
	for pool in _pending_pools:
		if is_instance_valid(pool) and not pool.is_queued_for_deletion():
			pool.land()
	_pending_pools.clear()
	_resin_left = -1.0
	finish()

## Kind 4: the shell cuts ordinary damage, trickles shield back and holds the
## player in a stasis dial until true damage, the blade or 180 points crack it.
func _begin_hibernation() -> void:
	_channel_active = true
	_channel_left = HIBERNATION_TIME
	caster.begin_hibernation()
	_effect_source = StringName("colossus_hibernation_%d"%get_instance_id())
	_field = SlothTimeField.new()
	_field.reach = HIBERNATION_FIELD_RADIUS
	_field.position = _center
	add_child(_field)
	_field.visible = caster.warnings_enabled
	_sync_hibernation_field()

func _sync_hibernation_field() -> void:
	if not is_instance_valid(target):
		return
	var inside := is_instance_valid(caster) and caster.global_position.distance_to(target.global_position)<=HIBERNATION_FIELD_RADIUS
	if inside:
		if target.has_method("set_realm_effect"):
			target.call("set_realm_effect",_effect_source,{"dash_blocked":true,"move_multiplier":HIBERNATION_MOVE})
	elif target.has_method("clear_realm_effect") and _effect_source!=StringName():
		target.call("clear_realm_effect",_effect_source)

func _update_hibernation(delta: float) -> void:
	if not caster.hibernating:
		finish()
		return
	_channel_left = maxf(0.0,_channel_left-delta)
	caster.regen_hibernation_shield(delta)
	_sync_hibernation_field()
	if is_instance_valid(_field):
		_field.show_charge(1.0-_channel_left/HIBERNATION_TIME)
	if caster.hibernation_damage>=SlothColossus.HIBERNATION_BREAK_DAMAGE:
		caster.break_shell()
		return
	if _channel_left<=0.0:
		finish()

func _release_channel() -> void:
	if not _channel_active:
		return
	_channel_active = false
	if is_instance_valid(caster):
		caster.end_hibernation()
	if is_instance_valid(target) and target.has_method("clear_realm_effect") and _effect_source!=StringName():
		target.call("clear_realm_effect",_effect_source)

func finish() -> void:
	if is_instance_valid(caster):
		caster.attack_finished()
	cancel()

func cancel() -> void:
	if cancelled:
		return
	cancelled = true
	_release_channel()
	if is_instance_valid(_lethargy_collapse) and not _lethargy_collapse.detonated:
		_lethargy_collapse.queue_free()
	_lethargy_collapse = null
	for pool in _pending_pools:
		if is_instance_valid(pool):
			pool.queue_free()
	_pending_pools.clear()
	if is_instance_valid(_audio):
		_audio.stop()
		_audio.stream = null
	queue_free()

func _exit_tree() -> void:
	_release_channel()
	if is_instance_valid(_audio):
		_audio.stop()
		_audio.stream = null
