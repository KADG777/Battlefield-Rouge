class_name FearOculus
extends Enemy
signal defeated
signal phase_changed(new_phase: int)

enum AttackKind {
	GAZE = 0,
	BEAM = 1,
	RING = 2,
	SUMMON = 3,
	SNIPER_LOCK = 4,
}

enum SniperState {
	IDLE = 0,
	TRACKING = 1,
	LOCKED = 2,
	FIRED = 3,
}

const BASE_HEALTH := 6000.0
const EXTREME_PHASE2_RATIO := 0.75
const EXTREME_PHASE2_TEMPO := 1.32
## Dais and island centres: the eye folds between them, never over the void.
const BLINK_ANCHORS := [
	Vector3(0, 0, -8), Vector3(-7, 0, -8), Vector3(7, 0, -8),
	Vector3(-7, 0, 8), Vector3(7, 0, 8),
]
const WISP := preload("res://actors/enemy/fear/fear_wisp.tscn")
const BEAM_SHADER: Shader = preload("res://assets/shaders/vfx_weapon_beam.gdshader")
const MAX_WISPS := 6
const RING_WISP_CAP := 2
const MAX_MIRRORS := 1
const MIRROR_THRESHOLDS := [0.66, 0.33]
const THRESHOLD_WISP_COUNTS := [4, 5]
const BLINK_MIN_PLAYER_GAP := 6.0
const BLINK_MIN_MOVE := 4.0
const FLANK_BLINK_MIN_DIST := 9.0
const FLANK_BLINK_MAX_DIST := 12.0
const FLANK_ANGLE_MIN_DEG := 75.0
const FLANK_ANGLE_MAX_DEG := 160.0
const GAZE_SWEEP_DEG := 65.0
const GAZE_TICK := 0.20
const GAZE_DAMAGE := 11.0
## cos(25 deg): the cone inside which the player is meeting the pupil.
const GAZE_LOCK_DOT := 0.9063
const GAZE_PARALYSIS_TIME := 0.6
const GAZE_PARALYSIS_MOVE := 0.62
const BEAM_DAMAGE := 22.0
const BEAM_RANGE := 42.0
const BEAM_ACTIVE_TIME := 1.2
const BEAM_PANIC_DURATION := 1.4
const BEAM_COLOR_DEFAULT := Color(0.6, 0.12, 1.0, 0.7)
const BEAM_COLOR_PANIC := Color(1.0, 0.14, 0.68, 0.92)
const BEAM_EMISSION_DEFAULT := Color(0.5, 0.1, 1.0)
const BEAM_EMISSION_PANIC := Color(1.0, 0.12, 0.62)
const RING_ACTIVE_TIME := 1.5
const RING_WINDUP := 0.95
const SNIPER_TRACK_TIME := 0.95
const SNIPER_LOCK_TIME := 0.30
const SNIPER_ACTIVE_TIME := 0.28
const SNIPER_BEAM_RANGE := 52.0
const SNIPER_BEAM_DAMAGE := 30.0
const SNIPER_DISCHARGE_DURATION := 0.28
const SNIPER_SPEED := 34.0
const SNIPER_DAMAGE := 16.0
const RING_SPEED := 24.5
const RING_DAMAGE := 12.0
const BRIDGE_INTERVAL := 6.0


## ShaderMaterial subclass retaining an albedo_color property for legacy panic-tint inspection
## while rendering exclusively through vfx_weapon_beam.gdshader (zero unshaded StandardMaterial3D).
class BeamShaderMaterial extends ShaderMaterial:
	var albedo_color: Color = BEAM_COLOR_DEFAULT


## Self-contained pause-safe fading discharge beam using vfx_weapon_beam.gdshader.
class SniperDischargeFx extends Node3D:
	var duration := SNIPER_DISCHARGE_DURATION
	var _elapsed := 0.0
	var _core_mat: ShaderMaterial
	var _sheath_mat: ShaderMaterial

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE

	func configure(origin: Vector3, direction: Vector3, length: float) -> void:
		var safe_len := maxf(length, 0.25)
		var core := MeshInstance3D.new()
		core.name = "DischargeCore"
		var core_mesh := CylinderMesh.new()
		core_mesh.radial_segments = 12
		core_mesh.top_radius = 0.085
		core_mesh.bottom_radius = 0.085
		core_mesh.height = safe_len
		core.mesh = core_mesh
		_core_mat = _make_sniper_beam_mat(0.0, 1.0, 16.0, safe_len, 1.25)
		core.material_override = _core_mat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(core)

		var sheath := MeshInstance3D.new()
		sheath.name = "DischargeSheath"
		var sheath_mesh := CylinderMesh.new()
		sheath_mesh.radial_segments = 14
		sheath_mesh.top_radius = 0.20
		sheath_mesh.bottom_radius = 0.20
		sheath_mesh.height = safe_len
		sheath.mesh = sheath_mesh
		_sheath_mat = _make_sniper_beam_mat(1.0, 1.0, 14.0, safe_len, 0.95)
		sheath.material_override = _sheath_mat
		sheath.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sheath)

		global_position = origin + direction * safe_len * 0.5
		var right := direction.cross(Vector3.FORWARD)
		if right.length_squared() < 0.001:
			right = direction.cross(Vector3.RIGHT)
		right = right.normalized()
		global_basis = Basis(right, direction, right.cross(direction).normalized())

	static func _make_sniper_beam_mat(layer_mode: float, heat_val: float, peak: float, length: float, op: float) -> ShaderMaterial:
		var mat := ShaderMaterial.new()
		mat.shader = BEAM_SHADER
		mat.set_shader_parameter("cold_outer", Color(0.86, 0.08, 0.16, 1.0))
		mat.set_shader_parameter("cold_mid", Color(1.0, 0.26, 0.24, 1.0))
		mat.set_shader_parameter("hot_outer", Color(1.0, 0.10, 0.06, 1.0))
		mat.set_shader_parameter("hot_mid", Color(1.0, 0.72, 0.20, 1.0))
		mat.set_shader_parameter("core_color", Color(1.0, 0.97, 0.90, 1.0))
		mat.set_shader_parameter("layer_mode", layer_mode)
		mat.set_shader_parameter("heat", heat_val)
		mat.set_shader_parameter("hdr_peak", peak)
		mat.set_shader_parameter("beam_length", maxf(length, 0.2))
		mat.set_shader_parameter("arc_intensity", 1.35)
		mat.set_shader_parameter("opacity", op)
		return mat

	func _physics_process(delta: float) -> void:
		if get_tree().paused:
			return
		_elapsed += delta
		var remain := clampf(1.0 - _elapsed / maxf(duration, 0.01), 0.0, 1.0)
		if _core_mat != null:
			_core_mat.set_shader_parameter("opacity", 1.25 * remain)
		if _sheath_mat != null:
			_sheath_mat.set_shader_parameter("opacity", 0.95 * remain * remain)
		if _elapsed >= duration:
			queue_free()


@export var realm_damage_scale := 1.0
@export var warnings_enabled := true:
	set(value):
		warnings_enabled = value
		if not value and is_instance_valid(_alarm):
			_alarm.stop()
		if not value and is_instance_valid(_beam) and phase == 0:
			_beam.hide()
		if not value and is_instance_valid(_sniper_beam) and phase == 0:
			_sniper_beam.hide()
var arena: Node3D
var visual: FearOculusVisual
var phase := 0 # 0 windup, 1 active, 2 exposed recovery
var phase_time := 0.0
var attack_kind: int = AttackKind.GAZE
var sniper_state: SniperState = SniperState.IDLE
var attack_count := 0
## Live-play teleport switch. Unit tests drive advance_attack() by hand and
## keep their fixed coordinates: only try_blink(), try_flank_blink(), or a live cycle moves the eye.
var blink_enabled := true
var blink_count := 0
var flank_blinks_performed := 0
var sniper_shots_fired := 0
var threshold_waves_triggered := 0
var gaze_punishments := 0
var beam_panic_inflictions := 0
var boss_phase := 1
var extreme_measures_rank := 0
var extreme_measures_active := false
var extreme_salvos := 0
var _live_combat := false
var _blink_on_cycle := true
var _bridge_timer := BRIDGE_INTERVAL
var _damage_tick := 0.0
var _locked_direction := Vector3.FORWARD
var _last_player_pos := Vector3.INF
var _beam_panic_source: StringName
var _beam: MeshInstance3D
var _beam_mesh: CylinderMesh
var _beam_material: BeamShaderMaterial
var _beam_sheath: MeshInstance3D
var _beam_sheath_mesh: CylinderMesh
var _beam_sheath_material: ShaderMaterial
var _sniper_beam: MeshInstance3D
var _sniper_beam_mesh: CylinderMesh
var _sniper_beam_material: ShaderMaterial
var _sniper_sheath: MeshInstance3D
var _sniper_sheath_mesh: CylinderMesh
var _sniper_sheath_material: ShaderMaterial
var _projectiles: Array[WeakRef] = []
var _wisps: Array[WeakRef] = []
var _stock: Array[FearWisp] = []
var _mirrors: Array[WeakRef] = []
var _discharge_fx: Array[WeakRef] = []
var _threshold_triggered: Array[bool] = [false, false]
var _alarm: AudioStreamPlayer3D
var _started := false
var _second_ring_left := -1.0
var _third_ring_left := -1.0


func _ready() -> void:
	enable_crystal_feedback(1)
	is_boss = true
	collision_layer = CollisionLayers.ENEMIES
	collision_mask = CollisionLayers.WORLD
	visual = $Model as FearOculusVisual
	health.max_health = BASE_HEALTH
	health.health = health.max_health
	health.headshot_multiplier = 1.5
	health.before_damage.connect(_before_damage)
	health.died.connect(_on_died)
	health.after_damage.connect(_on_phase_damage)
	_hitbox_rids.append(get_rid())
	for node in find_children("*", "Hitbox", true, false):
		_hitbox_rids.append((node as Hitbox).get_rid())

	_setup_beam_nodes()
	_setup_sniper_beam_nodes()

	_beam_panic_source = StringName("oculus_beam_panic_%d" % get_instance_id())
	_alarm = AudioStreamPlayer3D.new()
	_alarm.stream = ProceduralAudio.generate("enemy_shot")
	_alarm.pitch_scale = 0.55
	_alarm.volume_db = -5
	add_child(_alarm)
	FearWisp.prepare_visuals()
	for index in RING_WISP_CAP:
		_reserve_wisp()
	Events.enemy_registered.emit(self)
	if extreme_measures_rank > 0:
		apply_extreme_measures(extreme_measures_rank)


func _setup_beam_nodes() -> void:
	_beam = MeshInstance3D.new()
	_beam.name = "CuttingBeam"
	_beam_mesh = CylinderMesh.new()
	_beam_mesh.radial_segments = 12
	_beam.mesh = _beam_mesh
	_beam_material = BeamShaderMaterial.new()
	_beam_material.shader = BEAM_SHADER
	_beam_material.set_shader_parameter("layer_mode", 0.0)
	_beam_material.set_shader_parameter("core_color", Color(1.0, 0.94, 1.0, 1.0))
	_beam_material.set_shader_parameter("arc_intensity", 1.15)
	_beam_material.set_shader_parameter("opacity", 0.92)
	_beam.material_override = _beam_material
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_beam_sheath = MeshInstance3D.new()
	_beam_sheath.name = "CuttingBeamSheath"
	_beam_sheath_mesh = CylinderMesh.new()
	_beam_sheath_mesh.radial_segments = 14
	_beam_sheath.mesh = _beam_sheath_mesh
	_beam_sheath_material = ShaderMaterial.new()
	_beam_sheath_material.shader = BEAM_SHADER
	_beam_sheath_material.set_shader_parameter("layer_mode", 1.0)
	_beam_sheath_material.set_shader_parameter("core_color", Color(0.95, 0.80, 1.0, 1.0))
	_beam_sheath_material.set_shader_parameter("arc_intensity", 1.0)
	_beam_sheath_material.set_shader_parameter("opacity", 0.65)
	_beam_sheath.material_override = _beam_sheath_material
	_beam_sheath.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.add_child(_beam_sheath)

	_set_beam_panic_visual(false)
	add_child(_beam)
	_beam.hide()


func _setup_sniper_beam_nodes() -> void:
	_sniper_beam = MeshInstance3D.new()
	_sniper_beam.name = "SniperLockBeam"
	_sniper_beam_mesh = CylinderMesh.new()
	_sniper_beam_mesh.radial_segments = 12
	_sniper_beam.mesh = _sniper_beam_mesh
	_sniper_beam_material = SniperDischargeFx._make_sniper_beam_mat(0.0, 0.35, 7.0, 24.0, 0.9)
	_sniper_beam.material_override = _sniper_beam_material
	_sniper_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_sniper_sheath = MeshInstance3D.new()
	_sniper_sheath.name = "SniperLockSheath"
	_sniper_sheath_mesh = CylinderMesh.new()
	_sniper_sheath_mesh.radial_segments = 14
	_sniper_sheath.mesh = _sniper_sheath_mesh
	_sniper_sheath_material = SniperDischargeFx._make_sniper_beam_mat(1.0, 0.35, 6.0, 24.0, 0.6)
	_sniper_sheath.material_override = _sniper_sheath_material
	_sniper_sheath.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sniper_beam.add_child(_sniper_sheath)

	add_child(_sniper_beam)
	_sniper_beam.hide()


func phase2_threshold() -> float:
	return EXTREME_PHASE2_RATIO if extreme_measures_active else 0.50


func apply_extreme_measures(rank: int) -> void:
	extreme_measures_rank = clampi(rank, 0, EdictCatalog.max_rank("h7"))
	extreme_measures_active = EdictCatalog.is_boss_extreme_active("fear", extreme_measures_rank)
	if is_instance_valid(visual) and visual.has_method("set_extreme_mode"):
		visual.call("set_extreme_mode", extreme_measures_active)
	if extreme_measures_active and is_instance_valid(health) and not health.is_dead() \
			and boss_phase == 1 and health.health <= health.max_health * phase2_threshold():
		_enter_phase_two()


func _process(_delta: float) -> void:
	if state == State.DEAD or health.is_dead():
		return
	if _stock.size() + living_wisps().size() < RING_WISP_CAP:
		_reserve_wisp()


func setup(p_target: CharacterBody3D, p_cover_points: Array[CoverPoint], p_firing_board: FiringPositionBoard = null) -> void:
	super.setup(p_target, p_cover_points, p_firing_board)
	state = State.ENGAGE
	if is_instance_valid(target):
		_last_player_pos = target.global_position
	start_attack(AttackKind.GAZE)


func start_attack(kind: int) -> bool:
	if health.is_dead() or not is_instance_valid(target):
		return false
	if kind == AttackKind.SUMMON:
		return _summon_wisps(RING_WISP_CAP)
	if kind == AttackKind.SNIPER_LOCK:
		attack_kind = AttackKind.SNIPER_LOCK
		sniper_state = SniperState.TRACKING
	else:
		attack_kind = posmod(kind, 3)
		sniper_state = SniperState.IDLE
	phase = 0
	phase_time = 0.0
	_damage_tick = 0.0
	_started = true
	_locked_direction = _direction_to_target_chest()
	_set_beam_panic_visual(false)
	if is_instance_valid(_beam):
		_beam.hide()
	if is_instance_valid(_sniper_beam):
		_sniper_beam.hide()
	if warnings_enabled:
		_alarm.play()
	return true


func _next_attack_kind(current: int) -> int:
	match current:
		AttackKind.GAZE:
			return AttackKind.SNIPER_LOCK
		AttackKind.SNIPER_LOCK:
			return AttackKind.BEAM
		AttackKind.BEAM:
			return AttackKind.RING
		_:
			return AttackKind.GAZE


func _direction_to_target_chest() -> Vector3:
	if not is_instance_valid(target):
		return _locked_direction
	var delta_vec := target.global_position + Vector3.UP * 1.1 - eye_position()
	if delta_vec.length_squared() < 0.0001:
		return Vector3.FORWARD
	return delta_vec.normalized()


func _physics_process(delta: float) -> void:
	if get_tree().paused or not _started or health.is_dead():
		return
	if boon_stunned or boon_time_scale <= 0.0:
		if phase == 0 and attack_kind == AttackKind.BEAM:
			_set_beam_panic_visual(false)
			_beam.hide()
		elif phase == 0 and attack_kind == AttackKind.SNIPER_LOCK:
			_sniper_beam.hide()
		return
	if not is_instance_valid(target) or (target.get_node("Health") as Health).is_dead():
		_beam.hide()
		_sniper_beam.hide()
		return
	_live_combat = true
	var scaled := delta * boon_time_scale
	_bridge_timer -= scaled
	if _bridge_timer <= 0.0:
		_bridge_timer = BRIDGE_INTERVAL * (0.75 if extreme_measures_active and boss_phase >= 2 else 1.0)
		flip_bridge_near_player()
	advance_attack(scaled)


func advance_attack(delta: float) -> void:
	if get_tree().paused or health.is_dead() or not is_instance_valid(target):
		return
	if _second_ring_left > 0.0:
		_second_ring_left -= delta
		if _second_ring_left <= 0.0:
			_second_ring_left = -1.0
			_release_offset_ring()
	if _third_ring_left > 0.0:
		_third_ring_left -= delta
		if _third_ring_left <= 0.0:
			_third_ring_left = -1.0
			_release_extreme_counter_ring()
	phase_time += delta
	visual.charge = minf(1.0, phase_time / maxf(windup(), 0.01)) if phase == 0 and warnings_enabled else 0.1
	_face_target(delta)
	match phase:
		0:
			if attack_kind == AttackKind.SNIPER_LOCK:
				_advance_sniper_windup()
			else:
				_sniper_beam.hide()
				if phase_time < windup() - 0.4:
					_locked_direction = _direction_to_target_chest()
				_beam.visible = warnings_enabled and attack_kind != AttackKind.RING
				if attack_kind == AttackKind.BEAM:
					_aim_beam_and_check_panic(_locked_direction)
				else:
					_set_beam_panic_visual(false)
					set_beam(_locked_direction, 2.0, 34.0)
				if phase_time >= windup():
					phase = 1
					phase_time = 0.0
					attack_count += 1
					_set_beam_panic_visual(false)
					if attack_kind == AttackKind.RING:
						release_ring()
						if _live_combat:
							_trigger_mirror_sync_salvo()
					else:
						_trigger_mirror_sync_salvo()
		1:
			if attack_kind == AttackKind.SNIPER_LOCK:
				_beam.hide()
				_sniper_beam.hide()
				if phase_time >= active_duration():
					phase = 2
					phase_time = 0.0
			else:
				_set_beam_panic_visual(false)
				_damage_tick -= delta
				var sweep_half := GAZE_SWEEP_DEG if attack_kind == AttackKind.GAZE else 22.0
				var sweep := deg_to_rad(lerpf(-sweep_half, sweep_half, phase_time / active_duration()))
				var direction := Quaternion(Vector3.UP, sweep) * _locked_direction
				_beam.visible = attack_kind != AttackKind.RING
				set_beam(direction, 7.4 if attack_kind == AttackKind.GAZE else 0.2, 38.0)
				if attack_kind != AttackKind.RING and _damage_tick <= 0:
					_damage_tick = GAZE_TICK if attack_kind == AttackKind.GAZE else 0.28
					if attack_kind == AttackKind.GAZE:
						scan_damage(direction)
					else:
						beam_damage(direction)
				if phase_time >= active_duration():
					if attack_kind == AttackKind.BEAM and extreme_measures_active:
						_fire_extreme_sniper_fan(direction)
					elif attack_kind == AttackKind.BEAM and boss_phase >= 2:
						_fire_sniper(direction)
					phase = 2
					phase_time = 0.0
					_beam.hide()
		2:
			visual.charge = 0.85
			var recovery := 0.85 if (extreme_measures_active and boss_phase >= 2) else (1.05 if boss_phase >= 2 else 1.2)
			if phase_time >= recovery / maxf(effective_attack_scale(), 0.1):
				var next_kind := _next_attack_kind(attack_kind)
				if _live_combat and blink_enabled and _blink_on_cycle and attack_count >= 1:
					var player_camped := _last_player_pos != Vector3.INF \
						and target.global_position.distance_to(_last_player_pos) < 2.5
					if player_camped or next_kind == AttackKind.SNIPER_LOCK or next_kind == AttackKind.RING:
						try_flank_blink()
					else:
						try_blink()
					_last_player_pos = target.global_position
				start_attack(next_kind)


func _advance_sniper_windup() -> void:
	_beam.hide()
	_set_beam_panic_visual(false)
	var track_dur := sniper_track_duration()
	if phase_time < track_dur:
		sniper_state = SniperState.TRACKING
		_locked_direction = _direction_to_target_chest()
		_update_sniper_beam(_locked_direction, false)
	elif phase_time < windup():
		sniper_state = SniperState.LOCKED
		_update_sniper_beam(_locked_direction, true)
	else:
		phase = 1
		phase_time = 0.0
		attack_count += 1
		sniper_state = SniperState.FIRED
		_sniper_beam.hide()
		_fire_sniper_lock_beam()


func _update_sniper_beam(direction: Vector3, locked: bool) -> void:
	var origin := eye_position()
	var ray := PhysicsRayQueryParameters3D.create(
		origin, origin + direction * SNIPER_BEAM_RANGE, CollisionLayers.WORLD
	)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var dist := SNIPER_BEAM_RANGE if hit.is_empty() else maxf(0.2, origin.distance_to(hit.position))
	_sniper_beam.visible = warnings_enabled

	var pulse := 0.012 * sin(phase_time * 36.0) if locked else 0.0
	var core_r := (0.044 + pulse) if locked else 0.022
	var sheath_r := (0.098 + pulse * 1.8) if locked else 0.052

	_sniper_beam_mesh.top_radius = core_r
	_sniper_beam_mesh.bottom_radius = core_r
	_sniper_beam_mesh.height = dist
	_sniper_sheath_mesh.top_radius = sheath_r
	_sniper_sheath_mesh.bottom_radius = sheath_r
	_sniper_sheath_mesh.height = dist

	var heat_val := 1.0 if locked else 0.35
	var peak := 15.0 if locked else 7.0
	var op := 1.15 if locked else 0.88
	_sniper_beam_material.set_shader_parameter("heat", heat_val)
	_sniper_beam_material.set_shader_parameter("hdr_peak", peak)
	_sniper_beam_material.set_shader_parameter("beam_length", dist)
	_sniper_beam_material.set_shader_parameter("opacity", op)
	_sniper_sheath_material.set_shader_parameter("heat", heat_val)
	_sniper_sheath_material.set_shader_parameter("hdr_peak", peak * 0.85)
	_sniper_sheath_material.set_shader_parameter("beam_length", dist)
	_sniper_sheath_material.set_shader_parameter("opacity", 0.82 if locked else 0.55)

	_orient_cylinder(_sniper_beam, origin, direction, dist)


func _fire_sniper_lock_beam() -> void:
	sniper_shots_fired += 1
	var origin := eye_position()
	var end_point := origin + _locked_direction * SNIPER_BEAM_RANGE
	var space := get_world_3d().direct_space_state

	var world_hit := space.intersect_ray(
		PhysicsRayQueryParameters3D.create(origin, end_point, CollisionLayers.WORLD)
	)
	var max_dist := SNIPER_BEAM_RANGE if world_hit.is_empty() else origin.distance_to(world_hit.position)
	var impact_point: Vector3 = world_hit.position if not world_hit.is_empty() else end_point

	var exclude_rids: Array[RID] = _hitbox_rids.duplicate()
	for mirror in living_mirrors():
		exclude_rids.append(mirror.get_rid())
		for box in mirror.find_children("*", "Hitbox", true, false):
			exclude_rids.append((box as Hitbox).get_rid())
	for wisp in living_wisps():
		exclude_rids.append(wisp.get_rid())
		for box in wisp.find_children("*", "Hitbox", true, false):
			exclude_rids.append((box as Hitbox).get_rid())

	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		origin, origin + _locked_direction * max_dist,
		CollisionLayers.WORLD | CollisionLayers.HITBOXES | CollisionLayers.DECOY_HITBOXES,
		exclude_rids
	))
	var dealt := false
	if not hit.is_empty() and hit.collider is Hitbox:
		(hit.collider as Hitbox).apply_hit_at(
			SNIPER_BEAM_DAMAGE * realm_damage_scale, self, hit.position,
			_locked_direction, false, {"tag": &"oculus_sniper_lock"}
		)
		impact_point = hit.position
		dealt = true
	elif is_instance_valid(target):
		var chest := target.global_position + Vector3.UP * 1.1
		var ray_end := origin + _locked_direction * max_dist
		var closest := Geometry3D.get_closest_point_to_segment(chest, origin, ray_end)
		if closest.distance_to(chest) <= 0.65:
			var los := space.intersect_ray(
				PhysicsRayQueryParameters3D.create(origin, chest, CollisionLayers.WORLD)
			)
			if los.is_empty():
				var hp := target.get_node_or_null("Health") as Health
				if hp != null and not hp.is_dead():
					hp.apply_damage(
						SNIPER_BEAM_DAMAGE * realm_damage_scale, Hitbox.BodyPart.BODY,
						self, {"tag": &"oculus_sniper_lock"}
					)
					impact_point = chest
					dealt = true

	if is_instance_valid(get_parent()):
		var fx := SniperDischargeFx.new()
		fx.name = "SniperDischargeFx"
		get_parent().add_child(fx)
		fx.configure(origin, _locked_direction, max_dist)
		_discharge_fx.append(weakref(fx))

		var ripple_point := impact_point
		var down_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			impact_point + Vector3.UP * 0.5, impact_point - Vector3.UP * 8.0, CollisionLayers.WORLD
		))
		if not down_hit.is_empty():
			ripple_point = down_hit.position
		elif dealt and is_instance_valid(target):
			ripple_point = Vector3(impact_point.x, target.global_position.y, impact_point.z)
		EnemyVfxStyle.spawn_ground_ripple(
			get_parent(), ripple_point, 1.9, 1,
			Color(1.0, 0.14, 0.22), Color(1.0, 0.78, 0.32), Color(0.06, 0.01, 0.03), 0.45
		)

	_trigger_mirror_sync_salvo()


func sniper_track_duration() -> float:
	return SNIPER_TRACK_TIME * effective_windup_scale()


func sniper_lock_duration() -> float:
	return SNIPER_LOCK_TIME


func windup() -> float:
	if attack_kind == AttackKind.SNIPER_LOCK:
		return sniper_track_duration() + sniper_lock_duration()
	return [1.4, 1.25, RING_WINDUP][posmod(attack_kind, 3)] * effective_windup_scale()


func active_duration() -> float:
	if attack_kind == AttackKind.SNIPER_LOCK:
		return SNIPER_ACTIVE_TIME
	return BEAM_ACTIVE_TIME if attack_kind == AttackKind.BEAM else RING_ACTIVE_TIME


func eye_position() -> Vector3:
	return global_position + Vector3.UP * 5.3


func _face_target(delta: float) -> void:
	if not is_instance_valid(visual):
		return
	var offset := target.global_position - global_position
	offset.y = 0.0
	if offset.length_squared() < 0.0001:
		return
	visual.rotation.y = lerp_angle(visual.rotation.y, atan2(offset.x, offset.z), minf(delta * 3.0, 1.0))


func scan_damage(direction: Vector3) -> void:
	var offset := target.global_position + Vector3.UP - eye_position()
	if offset.length() > 38 or direction.dot(offset.normalized()) < cos(deg_to_rad(11)):
		return
	var ray := PhysicsRayQueryParameters3D.create(eye_position(), target.global_position + Vector3.UP, CollisionLayers.WORLD)
	if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		(target.get_node("Health") as Health).apply_damage(GAZE_DAMAGE * realm_damage_scale, Hitbox.BodyPart.BODY, self, {"tag": &"oculus_gaze"})
		_punish_gaze()


func _punish_gaze() -> void:
	var camera := target.get_node_or_null("Head/Camera3D") as Camera3D
	if camera == null:
		return
	var offset := eye_position() - camera.global_position
	if offset.length() < 0.01 or offset.length() > 45.0:
		return
	if (-camera.global_basis.z).dot(offset.normalized()) < GAZE_LOCK_DOT:
		return
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, eye_position(), CollisionLayers.WORLD)
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return
	if target.has_method("set_realm_effect"):
		target.call("set_realm_effect", &"oculus_gaze", {"owner": self, "duration": GAZE_PARALYSIS_TIME, "move_multiplier": GAZE_PARALYSIS_MOVE})
		gaze_punishments += 1


func beam_damage(direction: Vector3) -> void:
	var ray := PhysicsRayQueryParameters3D.create(eye_position(), eye_position() + direction * BEAM_RANGE, CollisionLayers.WORLD | CollisionLayers.HITBOXES | CollisionLayers.DECOY_HITBOXES, _hitbox_rids)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		set_beam(direction, 0.2, eye_position().distance_to(hit.position))
		if hit.collider is Hitbox:
			(hit.collider as Hitbox).apply_hit_at(BEAM_DAMAGE * realm_damage_scale, self, hit.position, direction, false, {"tag": &"oculus_beam"})


func _aim_beam_and_check_panic(direction: Vector3) -> void:
	var origin := eye_position()
	var ray := PhysicsRayQueryParameters3D.create(
		origin, origin + direction * BEAM_RANGE,
		CollisionLayers.WORLD | CollisionLayers.HITBOXES | CollisionLayers.DECOY_HITBOXES, _hitbox_rids
	)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var distance := 34.0 if hit.is_empty() else origin.distance_to(hit.position)
	var hits_target := is_instance_valid(target) and not hit.is_empty() \
		and hit.collider is Hitbox and target.is_ancestor_of(hit.collider)
	set_beam(direction, 0.042 if hits_target else 0.025, distance)
	_set_beam_panic_visual(hits_target)
	if hits_target:
		_apply_beam_aim_panic()


func _apply_beam_aim_panic() -> void:
	if not is_instance_valid(target) or not target.has_method("set_realm_effect"):
		return
	var target_health := target.get_node_or_null("Health") as Health
	if target_health != null and target_health.is_dead():
		return
	var already_active := target is Player and (target as Player).realm_effects != null \
		and (target as Player).realm_effects.has_effect(_beam_panic_source)
	if not already_active:
		beam_panic_inflictions += 1
	target.call("set_realm_effect", _beam_panic_source, {
		"owner": self,
		"duration": BEAM_PANIC_DURATION,
		"invert_controls": true,
	})


func _set_beam_panic_visual(panicking: bool) -> void:
	if _beam_material == null:
		return
	_beam_material.albedo_color = BEAM_COLOR_PANIC if panicking else BEAM_COLOR_DEFAULT
	var outer := Color(1.0, 0.12, 0.62, 1.0) if panicking else Color(0.54, 0.14, 0.98, 1.0)
	var mid := Color(1.0, 0.45, 0.78, 1.0) if panicking else Color(0.80, 0.42, 1.0, 1.0)
	var heat_val := 0.85 if panicking else 0.18
	var peak := 12.5 if panicking else 8.0
	for mat in [_beam_material, _beam_sheath_material]:
		if mat == null:
			continue
		mat.set_shader_parameter("cold_outer", Color(0.54, 0.14, 0.98, 1.0))
		mat.set_shader_parameter("cold_mid", Color(0.80, 0.42, 1.0, 1.0))
		mat.set_shader_parameter("hot_outer", outer)
		mat.set_shader_parameter("hot_mid", mid)
		mat.set_shader_parameter("heat", heat_val)
		mat.set_shader_parameter("hdr_peak", peak)


func _style_fear_projectile(bullet: Projectile, is_sniper: bool, seed_index: int) -> void:
	var core_tint := Color(0.95, 0.34, 1.0) if is_sniper else Color(0.76, 0.24, 1.0)
	var rim_tint := Color(1.0, 0.78, 1.0) if is_sniper else Color(0.96, 0.56, 1.0)
	EnemyVfxStyle.strip_plastic_projectile_visuals(bullet, core_tint, 1.35 if is_sniper else 1.15, 2.6 if is_sniper else 2.2)
	var surge := EnemyVfxStyle.preset_surge()
	var t_scale := EnemyVfxStyle.trail_scale()
	var t_off := fmod(float(seed_index) * 0.17, 1.0)

	var bolt := MeshInstance3D.new()
	bolt.name = "FearCrystalBolt"
	var rad := (0.11 if is_sniper else 0.088) * (1.0 + 0.16 * surge)
	bolt.mesh = EnemyVfxStyle.crystal_bolt_mesh(rad, 0.46 if is_sniper else 0.36, 0.48 if is_sniper else 0.42, 6)
	bolt.material_override = EnemyVfxStyle.make_projectile_material(1, core_tint, rim_tint, t_off)
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bullet.add_child(bolt)

	var trail := MeshInstance3D.new()
	trail.name = "FearBoltTrail"
	trail.mesh = EnemyVfxStyle.crossed_trail_mesh((0.24 if is_sniper else 0.19) * (1.0 + 0.3 * surge), (1.35 if is_sniper else 1.05) * t_scale)
	trail.material_override = EnemyVfxStyle.make_trail_material(1, core_tint, Color(1.0, 0.88, 1.0), t_off + 0.23)
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.position.z = 0.06
	bullet.add_child(trail)


func release_ring() -> void:
	for index in 24:
		var angle := TAU * index / 24.0
		var direction := Vector3(sin(angle), 0, cos(angle))
		var bullet := Projectile.spawn(get_parent(), global_position + Vector3.UP * 1.1 + direction * 1.0,
			direction, self, RING_DAMAGE * realm_damage_scale, RING_SPEED, _hitbox_rids, Color(0.6, 0.2, 0.95))
		_style_fear_projectile(bullet, false, index)
		_projectiles.append(weakref(bullet))
	if extreme_measures_active:
		_second_ring_left = 0.28
		_third_ring_left = 0.56
	elif boss_phase >= 2:
		_second_ring_left = 0.35
	_summon_wisps(RING_WISP_CAP)
	flip_bridge_near_player()


func _release_offset_ring() -> void:
	for index in 12:
		var angle := TAU * (float(index) + 0.5) / 12.0
		var direction := Vector3(sin(angle), 0, cos(angle))
		var bullet := Projectile.spawn(get_parent(), global_position + Vector3.UP * 1.1 + direction * 1.0,
			direction, self, RING_DAMAGE * realm_damage_scale, RING_SPEED, _hitbox_rids, Color(0.6, 0.2, 0.95))
		_style_fear_projectile(bullet, false, index + 24)
		_projectiles.append(weakref(bullet))


func _release_extreme_counter_ring() -> void:
	for index in 8:
		var angle := TAU * float(index) / 8.0 + 0.2
		var direction := Vector3(sin(angle), 0, cos(angle))
		var bullet := Projectile.spawn(get_parent(), global_position + Vector3.UP * 1.1 + direction * 1.0,
			direction, self, RING_DAMAGE * realm_damage_scale, RING_SPEED * 1.18, _hitbox_rids, Color(0.84, 0.72, 1.0))
		_style_fear_projectile(bullet, true, index + 36)
		_projectiles.append(weakref(bullet))
	extreme_salvos += 1


func _fire_extreme_sniper_fan(fallback_direction: Vector3) -> void:
	var direction := fallback_direction
	if is_instance_valid(target):
		var hp := target.get_node_or_null("Health") as Health
		if hp == null or not hp.is_dead():
			direction = _direction_to_target_chest()
	var offsets := [-0.22, 0.0, 0.22]
	for i in offsets.size():
		var heading := direction.rotated(Vector3.UP, offsets[i])
		var bullet := Projectile.spawn(get_parent(), eye_position() + heading * 1.0, heading, self,
			SNIPER_DAMAGE * realm_damage_scale, SNIPER_SPEED * 1.08, _hitbox_rids, Color(0.82, 0.64, 1.0))
		_style_fear_projectile(bullet, true, i)
		_projectiles.append(weakref(bullet))
	extreme_salvos += 1


func _fire_sniper(fallback_direction: Vector3) -> void:
	var direction := fallback_direction
	if is_instance_valid(target):
		var hp := target.get_node_or_null("Health") as Health
		if hp == null or not hp.is_dead():
			direction = _direction_to_target_chest()
	var bullet := Projectile.spawn(get_parent(), eye_position() + direction * 1.0, direction, self,
		SNIPER_DAMAGE * realm_damage_scale, SNIPER_SPEED, _hitbox_rids, Color(0.66, 0.32, 1.0))
	_style_fear_projectile(bullet, true, 0)
	_projectiles.append(weakref(bullet))


func _summon_wisps(desired_total: int = RING_WISP_CAP) -> bool:
	if health.is_dead() or not is_instance_valid(target):
		return false
	var live := living_wisps()
	_wisps.clear()
	for wisp in live:
		_wisps.append(weakref(wisp))
	var cap := mini(desired_total, MAX_WISPS)
	var missing := maxi(0, cap - live.size())
	return _spawn_wisp_batch(missing, false) > 0


func _summon_wisps_wave(wave_count: int) -> int:
	if health.is_dead() or not is_instance_valid(target):
		return 0
	var live := living_wisps()
	_wisps.clear()
	for wisp in live:
		_wisps.append(weakref(wisp))
	var slots := mini(wave_count, maxi(0, MAX_WISPS - live.size()))
	return _spawn_wisp_batch(slots, true)


func _spawn_wisp_batch(count: int, aggressive: bool) -> int:
	var released := 0
	var space := get_world_3d().direct_space_state
	for slot in count:
		var point := _find_wisp_spawn_point(slot, count, space)
		if point == Vector3.INF:
			continue
		if _stock.is_empty():
			_reserve_wisp()
		var wisp := _stock.pop_back() as FearWisp
		wisp.activate(point, self, target)
		if aggressive:
			wisp.command_rally(1.25, 2.4, 3.2)
		_wisps.append(weakref(wisp))
		released += 1
	return released


func _find_wisp_spawn_point(slot: int, total: int, space: PhysicsDirectSpaceState3D) -> Vector3:
	var candidates: Array[Vector3] = []
	var primary_offset := Vector3((slot - (total - 1) * 0.5) * 1.2, 1.6, 1.1)
	candidates.append(global_transform * primary_offset)
	var arc_angle := TAU * float(slot) / float(maxi(total, 1))
	candidates.append(global_position + Vector3(cos(arc_angle) * 2.2, 2.2, sin(arc_angle) * 2.2))
	candidates.append(global_position + Vector3(cos(arc_angle + 0.6) * 2.8, 3.0, sin(arc_angle + 0.6) * 2.8))

	var sphere := SphereShape3D.new()
	sphere.radius = 0.45
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.collision_mask = CollisionLayers.WORLD
	for point in candidates:
		query.transform.origin = point
		if space.intersect_shape(query, 1).is_empty():
			return point
	return Vector3.INF


func _reserve_wisp() -> void:
	var wisp := WISP.instantiate() as FearWisp
	wisp.dormant = true
	wisp.summoner = weakref(self)
	get_parent().add_child(wisp)
	_stock.append(wisp)


func living_wisps() -> Array[FearWisp]:
	var result: Array[FearWisp] = []
	for reference in _wisps:
		var wisp := reference.get_ref() as FearWisp
		if is_instance_valid(wisp) and not wisp.is_queued_for_deletion() and not wisp.health.is_dead():
			result.append(wisp)
	return result


func living_mirrors() -> Array[FearOculusMirror]:
	var result: Array[FearOculusMirror] = []
	for reference in _mirrors:
		var mirror := reference.get_ref() as FearOculusMirror
		if is_instance_valid(mirror) and not mirror.is_queued_for_deletion() and not mirror.health.is_dead():
			result.append(mirror)
	return result


func _spawn_mirror_clone() -> FearOculusMirror:
	if health.is_dead() or not is_instance_valid(target) or not is_instance_valid(get_parent()):
		return null
	var live := living_mirrors()
	_mirrors.clear()
	for m in live:
		_mirrors.append(weakref(m))
	if live.size() >= MAX_MIRRORS:
		return live[0]

	var spawn_pos := _pick_mirror_spawn_point()
	var mirror := FearOculusMirror.new()
	mirror.name = "FearOculusMirror_%d" % threshold_waves_triggered
	mirror.position = spawn_pos
	get_parent().add_child(mirror)
	mirror.global_position = spawn_pos
	mirror.setup_mirror(self, target, realm_hp_scale, realm_damage_scale)
	_mirrors.append(weakref(mirror))
	return mirror


func _pick_mirror_spawn_point() -> Vector3:
	var player_pos := target.global_position
	var to_boss := global_position - player_pos
	to_boss.y = 0.0
	if to_boss.length_squared() < 0.01:
		to_boss = Vector3.FORWARD
	else:
		to_boss = to_boss.normalized()

	var opposite := -to_boss
	var angle_offsets := [0.0, 28.0, -28.0, 55.0, -55.0, 85.0, -85.0, 115.0, -115.0]
	var distances := [10.5, 9.2, 12.2]
	for deg in angle_offsets:
		var dir := opposite.rotated(Vector3.UP, deg_to_rad(deg)).normalized()
		for dist in distances:
			var candidate := Vector3(player_pos.x + dir.x * dist, player_pos.y, player_pos.z + dir.z * dist)
			var supported := _supported_flank_point(candidate, 5.5, 14.0)
			if supported != Vector3.INF and supported.distance_to(global_position) >= 4.0:
				return supported

	var best_anchor := Vector3.INF
	var best_boss_dist := -1.0
	for anchor in BLINK_ANCHORS:
		var pt := _supported_anchor(anchor)
		if pt == Vector3.INF:
			continue
		var d := pt.distance_to(global_position)
		if d > best_boss_dist:
			best_boss_dist = d
			best_anchor = pt
	if best_anchor != Vector3.INF:
		return best_anchor
	return global_position + Vector3(6.0, 0.0, 0.0)


func _trigger_mirror_sync_salvo() -> void:
	if health.is_dead() or not is_instance_valid(target):
		return
	for mirror in living_mirrors():
		mirror.fire_sync_salvo(target)


func try_blink() -> bool:
	if not blink_enabled or health.is_dead() or not _started or not is_instance_valid(target):
		return false
	var point := _blink_target()
	if point == Vector3.INF:
		return false
	if is_instance_valid(visual):
		visual.spawn_ghost()
	global_position = point
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	_locked_direction = _direction_to_target_chest()
	_beam.hide()
	_sniper_beam.hide()
	blink_count += 1
	return true


func try_flank_blink() -> bool:
	if not blink_enabled or health.is_dead() or not is_instance_valid(target):
		return false
	var point := _flank_blink_target()
	if point == Vector3.INF:
		point = _blink_target()
	if point == Vector3.INF:
		return false
	if is_instance_valid(visual):
		visual.spawn_ghost()
	global_position = point
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	_locked_direction = _direction_to_target_chest()
	_beam.hide()
	_sniper_beam.hide()
	if is_instance_valid(get_parent()):
		EnemyVfxStyle.spawn_ground_ripple(
			get_parent(), point, 2.4, 1,
			Color(0.62, 0.18, 0.98), Color(1.0, 0.65, 1.0), Color(0.04, 0.01, 0.08), 0.5
		)
	blink_count += 1
	flank_blinks_performed += 1
	return true


func _player_forward_xz() -> Vector3:
	var fwd := Vector3.ZERO
	var cam := target.get_node_or_null("Head/Camera3D") as Camera3D
	if cam != null:
		fwd = -cam.global_basis.z
	else:
		fwd = -target.global_basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		fwd = global_position - target.global_position
		fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		return Vector3.FORWARD
	return fwd.normalized()


func _flank_blink_target() -> Vector3:
	var player_pos := target.global_position
	var fwd := _player_forward_xz()
	var base_angles := [100.0, -100.0, 130.0, -130.0, 82.0, -82.0, 152.0, -152.0, 115.0, -115.0, 142.0, -142.0, 76.0, -76.0, 159.0, -159.0]
	var side_flip := -1.0 if randf() < 0.5 else 1.0
	var jitter := (randf() - 0.5) * 10.0
	var preferred_dist := lerpf(FLANK_BLINK_MIN_DIST, FLANK_BLINK_MAX_DIST, randf())
	var dists := [preferred_dist, 10.5, FLANK_BLINK_MIN_DIST + 0.35, FLANK_BLINK_MAX_DIST - 0.35]

	var fallback_on_anchor := Vector3.INF
	for raw_deg in base_angles:
		var sign_dir := signf(raw_deg) * side_flip
		var mag := clampf(absf(raw_deg) + jitter, FLANK_ANGLE_MIN_DEG, FLANK_ANGLE_MAX_DEG)
		var dir := fwd.rotated(Vector3.UP, deg_to_rad(sign_dir * mag)).normalized()
		for dist in dists:
			var candidate := Vector3(player_pos.x + dir.x * dist, player_pos.y, player_pos.z + dir.z * dist)
			var supported := _supported_flank_point(candidate, FLANK_BLINK_MIN_DIST - 0.15, FLANK_BLINK_MAX_DIST + 0.15)
			if supported == Vector3.INF:
				continue
			if supported.distance_to(global_position) < BLINK_MIN_MOVE:
				continue
			if not _is_near_fixed_anchor(supported):
				return supported
			if fallback_on_anchor == Vector3.INF:
				fallback_on_anchor = supported
	return fallback_on_anchor


func _is_near_fixed_anchor(point: Vector3) -> bool:
	for anchor: Vector3 in BLINK_ANCHORS:
		if Vector2(anchor.x - point.x, anchor.z - point.z).length() < 0.85:
			return true
	return false


func _supported_flank_point(candidate: Vector3, min_gap: float, max_gap: float) -> Vector3:
	var gap := Vector2(candidate.x - target.global_position.x, candidate.z - target.global_position.z).length()
	if gap < maxf(min_gap, BLINK_MIN_PLAYER_GAP) or gap > max_gap:
		return Vector3.INF
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(
		candidate + Vector3.UP * 3.0, candidate - Vector3.UP * 3.0, CollisionLayers.WORLD
	)
	var support := space.intersect_ray(ray)
	if support.is_empty() or support.normal.y < 0.7:
		return Vector3.INF
	var point: Vector3 = support.position + Vector3.UP * 0.02
	var sphere := SphereShape3D.new()
	sphere.radius = 1.1
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform.origin = point + Vector3.UP * 2.4
	query.collision_mask = CollisionLayers.WORLD
	if not space.intersect_shape(query, 1).is_empty():
		return Vector3.INF
	return point


func _blink_target() -> Vector3:
	var best := Vector3.INF
	var best_gap := -1.0
	for anchor in BLINK_ANCHORS:
		if anchor.distance_to(global_position) < BLINK_MIN_MOVE:
			continue
		var gap := Vector2(anchor.x - target.global_position.x, anchor.z - target.global_position.z).length()
		if gap < BLINK_MIN_PLAYER_GAP or gap <= best_gap:
			continue
		var point := _supported_anchor(anchor)
		if point == Vector3.INF:
			continue
		best = point
		best_gap = gap
	return best


func _supported_anchor(anchor: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(anchor + Vector3.UP * 2.0, anchor - Vector3.UP * 2.0, CollisionLayers.WORLD)
	var support := get_world_3d().direct_space_state.intersect_ray(ray)
	if support.is_empty() or support.normal.y < 0.7:
		return Vector3.INF
	return support.position + Vector3.UP * 0.02


func flip_bridge_near_player() -> bool:
	if health.is_dead() or not is_instance_valid(target) or not is_instance_valid(arena):
		return false
	if not arena.has_method("flip_tile_near"):
		return false
	return bool(arena.call("flip_tile_near", target.global_position))


func _on_phase_damage(_context: Dictionary) -> void:
	if health.is_dead():
		return
	_check_threshold_waves()
	if boss_phase != 1:
		return
	if health.health > health.max_health * phase2_threshold():
		return
	_enter_phase_two()


func _check_threshold_waves() -> void:
	if health.is_dead() or health.max_health <= 0.0:
		return
	var ratio := health.health / health.max_health
	for i in MIRROR_THRESHOLDS.size():
		if not _threshold_triggered[i] and ratio <= float(MIRROR_THRESHOLDS[i]):
			_threshold_triggered[i] = true
			threshold_waves_triggered += 1
			_spawn_mirror_clone()
			_summon_wisps_wave(int(THRESHOLD_WISP_COUNTS[i]))


func _enter_phase_two() -> void:
	if boss_phase >= 2 or health.is_dead():
		return
	boss_phase = 2
	boss_phase_tempo_scale = EXTREME_PHASE2_TEMPO if extreme_measures_active else 1.20
	health.max_shield = roundf(health.max_health * 0.15)
	health.shield_points = health.max_shield
	health.shield_regeneration_rate = 0.0
	health.shield_changed.emit(health.shield_points)
	if is_instance_valid(visual) and visual.has_method("set_extreme_pulse"):
		visual.call("set_extreme_pulse", 1.55 if extreme_measures_active else 1.0)
	phase_changed.emit(2)


func _orient_cylinder(mesh_node: MeshInstance3D, origin: Vector3, direction: Vector3, distance: float) -> void:
	mesh_node.global_position = origin + direction * distance * 0.5
	var right := direction.cross(Vector3.FORWARD)
	if right.length_squared() < 0.001:
		right = direction.cross(Vector3.RIGHT)
	right = right.normalized()
	mesh_node.global_basis = Basis(right, direction, right.cross(direction).normalized())


func set_beam(direction: Vector3, radius: float, distance: float) -> void:
	var safe_dist := maxf(distance, 0.2)
	var bottom_r := 0.04 if attack_kind == AttackKind.GAZE else radius
	_beam_mesh.top_radius = radius
	_beam_mesh.bottom_radius = bottom_r
	_beam_mesh.height = safe_dist
	if _beam_sheath_mesh != null:
		_beam_sheath_mesh.top_radius = radius * 1.45
		_beam_sheath_mesh.bottom_radius = maxf(bottom_r * 1.45, 0.06)
		_beam_sheath_mesh.height = safe_dist
	if _beam_material != null:
		_beam_material.set_shader_parameter("beam_length", safe_dist)
	if _beam_sheath_material != null:
		_beam_sheath_material.set_shader_parameter("beam_length", safe_dist)
	_orient_cylinder(_beam, eye_position(), direction, safe_dist)


func _before_damage(context: Dictionary) -> void:
	# The open pupil rewards the recovery window without making a build unwinnable.
	if phase != 2 and not context.get("true_damage", false):
		context.damage *= 0.4


func _on_died(_source: Node) -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	_started = false
	_live_combat = false
	sniper_state = SniperState.IDLE
	_second_ring_left = -1.0
	_third_ring_left = -1.0
	_beam.hide()
	_sniper_beam.hide()
	_alarm.stop()
	collision_layer = 0
	for box in find_children("*", "Hitbox", true, false):
		(box as Hitbox).collision_layer = 0
	_free_projectiles()
	_free_discharge_fx()
	_dismiss_mirrors()
	_dismiss_wisps()
	_free_stock()
	if is_instance_valid(visual):
		visual.clear_ghosts()
	visual.shatter()
	if is_instance_valid(arena) and arena.has_method("set_deprivation"):
		arena.call("set_deprivation", true)
	Events.enemy_killed.emit(self)
	defeated.emit()


func _exit_tree() -> void:
	_free_projectiles()
	_free_discharge_fx()
	_dismiss_mirrors()
	_dismiss_wisps()
	_free_stock()
	if is_instance_valid(visual):
		visual.clear_ghosts()
	if is_instance_valid(_alarm):
		_alarm.stop()
		_alarm.stream = null


func _free_projectiles() -> void:
	for item in _projectiles:
		var bullet := item.get_ref() as Projectile
		if is_instance_valid(bullet):
			bullet.queue_free()
	_projectiles.clear()


func _free_discharge_fx() -> void:
	for item in _discharge_fx:
		var fx := item.get_ref() as Node
		if is_instance_valid(fx):
			fx.queue_free()
	_discharge_fx.clear()


func _dismiss_mirrors() -> void:
	for mirror in living_mirrors():
		mirror.dismiss()
	_mirrors.clear()


func _dismiss_wisps() -> void:
	for wisp in living_wisps():
		wisp.dismiss()
	_wisps.clear()


func _free_stock() -> void:
	for wisp in _stock:
		if is_instance_valid(wisp):
			wisp.queue_free()
	_stock.clear()


func set_boon_animation_scale(_value: float) -> void:
	pass
