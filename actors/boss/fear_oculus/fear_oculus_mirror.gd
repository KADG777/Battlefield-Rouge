class_name FearOculusMirror
extends Enemy
## Targetable spectral crossfire mirror spawned by FearOculus at HP thresholds.
## Never counts toward room clear or boss defeat; dismissed when destroyed or when the Oculus dies.

const BASE_HEALTH := 550.0
const EYE_HEIGHT := 3.6
const SALVO_SPEED := 24.0
const SALVO_DAMAGE := 12.0
const SALVO_SPREAD_DEG := 11.0
const SYNC_PULSE_INTERVAL := 2.4
const CRYSTAL_SHADER: ShaderMaterial = preload("res://assets/materials/red_crystal_material_shader.tres")

var summoner: WeakRef
var realm_damage_scale := 1.0
var salvos_fired := 0

var _rings: Array[Node3D] = []
var _eye_core: MeshInstance3D
var _projectiles: Array[WeakRef] = []
var _pulse_timer := SYNC_PULSE_INTERVAL
var _elapsed := 0.0
var _mirror_hitbox: Hitbox


func _init() -> void:
	is_boss = false
	team = 1
	sin_type = 1
	enemy_realm = &"fear"
	add_to_group("enemy")

	var hp := Health.new()
	hp.name = "Health"
	add_child(hp)

	var nav := NavigationAgent3D.new()
	nav.name = "Agent"
	add_child(nav)

	var model_root := Node3D.new()
	model_root.name = "Model"
	var anim := AnimationPlayer.new()
	anim.name = "AnimationPlayer"
	model_root.add_child(anim)
	add_child(model_root)

	var audio := AudioStreamPlayer3D.new()
	audio.name = "GunAudio"
	add_child(audio)

	var body_col := CollisionShape3D.new()
	body_col.name = "CollisionShape3D"
	var body_shape := CapsuleShape3D.new()
	body_shape.radius = 0.9
	body_shape.height = 4.8
	body_col.shape = body_shape
	body_col.position = Vector3(0.0, 2.8, 0.0)
	add_child(body_col)

	_mirror_hitbox = Hitbox.new()
	_mirror_hitbox.name = "MirrorHitbox"
	_mirror_hitbox.body_part = Hitbox.BodyPart.BODY
	_mirror_hitbox.default_layer = CollisionLayers.HITBOXES
	_mirror_hitbox.position = Vector3(0.0, EYE_HEIGHT, 0.0)
	var hit_col := CollisionShape3D.new()
	hit_col.name = "Shape"
	var hit_shape := SphereShape3D.new()
	hit_shape.radius = 1.35
	hit_col.shape = hit_shape
	_mirror_hitbox.add_child(hit_col)
	add_child(_mirror_hitbox)


func _ready() -> void:
	enable_crystal_feedback(1)
	is_boss = false
	collision_layer = CollisionLayers.ENEMIES
	collision_mask = CollisionLayers.WORLD
	health.max_health = BASE_HEALTH * realm_hp_scale
	health.health = health.max_health
	health.died.connect(_on_died)
	_hitbox_rids.clear()
	_hitbox_rids.append(get_rid())
	for node in find_children("*", "Hitbox", true, false):
		_hitbox_rids.append((node as Hitbox).get_rid())
	_build_visuals()
	if is_instance_valid(get_parent()):
		EnemyVfxStyle.spawn_ground_ripple(
			get_parent(), global_position, 2.2, 1,
			Color(0.92, 0.14, 0.30), Color(1.0, 0.65, 0.45), Color(0.05, 0.01, 0.04), 0.55
		)
	Events.enemy_registered.emit(self)


func setup_mirror(owner_boss: Enemy, p_target: CharacterBody3D, hp_scale := 1.0, dmg_scale := 1.0) -> void:
	summoner = weakref(owner_boss)
	realm_hp_scale = maxf(hp_scale, 0.1)
	realm_damage_scale = maxf(dmg_scale, 0.1)
	if is_instance_valid(health):
		health.max_health = BASE_HEALTH * realm_hp_scale
		health.health = health.max_health
	setup(p_target, [])
	state = State.ENGAGE
	_pulse_timer = SYNC_PULSE_INTERVAL


func setup(p_target: CharacterBody3D, p_cover_points: Array[CoverPoint], p_firing_board: FiringPositionBoard = null) -> void:
	super.setup(p_target, p_cover_points, p_firing_board)
	state = State.ENGAGE


func eye_position() -> Vector3:
	return global_position + Vector3.UP * EYE_HEIGHT


func _build_visuals() -> void:
	var model_root := get_node_or_null("Model") as Node3D
	if model_root == null:
		return

	var outer_ring_mat := EnemyVfxStyle.make_status_material(
		2, Color(0.92, 0.14, 0.28, 1.0), Color(0.76, 0.32, 1.0, 1.0), 1.0
	)
	var inner_ring_mat := EnemyVfxStyle.make_status_material(
		0, Color(0.72, 0.12, 0.96, 1.0), Color(1.0, 0.36, 0.48, 1.0), 1.0
	)
	var crystal_mat := CRYSTAL_SHADER.duplicate() as ShaderMaterial
	crystal_mat.set_shader_parameter("base_color", Color(0.08, 0.02, 0.12))
	crystal_mat.set_shader_parameter("rim_color", Color(0.96, 0.22, 0.42))
	crystal_mat.set_shader_parameter("emission_color", Color(0.85, 0.12, 0.34))
	crystal_mat.set_shader_parameter("inner_glow", 0.22)
	crystal_mat.set_shader_parameter("emission_strength", 0.65)
	crystal_mat.set_shader_parameter("rim_strength", 0.72)

	var ring_configs := [
		{"inner": 1.15, "outer": 1.52, "thick": 0.16, "mat": outer_ring_mat, "spikes": 6},
		{"inner": 0.68, "outer": 0.96, "thick": 0.13, "mat": inner_ring_mat, "spikes": 4},
	]
	for idx in ring_configs.size():
		var cfg: Dictionary = ring_configs[idx]
		var ring_pivot := Node3D.new()
		ring_pivot.name = "MirrorRing_%d" % idx
		ring_pivot.position = Vector3(0.0, EYE_HEIGHT, 0.0)
		ring_pivot.rotation.x = PI * 0.5
		model_root.add_child(ring_pivot)

		var halo := MeshInstance3D.new()
		halo.name = "CarvedHalo"
		halo.mesh = EnemyVfxStyle.carved_halo_mesh(
			float(cfg["inner"]), float(cfg["outer"]), float(cfg["thick"]), 18
		)
		halo.material_override = cfg["mat"]
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_pivot.add_child(halo)

		var spike_count := int(cfg["spikes"])
		for s in spike_count:
			var angle := TAU * float(s) / float(spike_count)
			var spike := MeshInstance3D.new()
			spike.name = "CrystalShard_%d" % s
			spike.mesh = EnemyVfxStyle.crystal_spire_mesh(0.11, 0.56, 5)
			spike.material_override = crystal_mat
			spike.position = Vector3(cos(angle), 0.0, sin(angle)) * float(cfg["outer"])
			spike.rotation = Vector3(0.0, -angle, -PI * 0.5)
			spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring_pivot.add_child(spike)

		_rings.append(ring_pivot)

	_eye_core = MeshInstance3D.new()
	_eye_core.name = "MirrorIrisCore"
	_eye_core.position = Vector3(0.0, EYE_HEIGHT, 0.0)
	_eye_core.mesh = EnemyVfxStyle.crystal_bolt_mesh(0.36, 0.62, 0.62, 6)
	_eye_core.material_override = EnemyVfxStyle.make_status_material(
		1, Color(0.98, 0.16, 0.30, 1.0), Color(1.0, 0.74, 0.42, 1.0), 1.0
	)
	_eye_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model_root.add_child(_eye_core)


func _owner_alive() -> bool:
	if summoner == null:
		return true
	var boss := summoner.get_ref() as Enemy
	return is_instance_valid(boss) and not boss.is_queued_for_deletion() and not boss.health.is_dead()


func _target_alive(p_target: Node3D) -> bool:
	if not is_instance_valid(p_target):
		return false
	var hp := p_target.get_node_or_null("Health") as Health
	return hp == null or not hp.is_dead()


func _physics_process(delta: float) -> void:
	if get_tree().paused or state == State.DEAD or health.is_dead():
		return
	if not _owner_alive():
		dismiss()
		return
	if boon_stunned or boon_time_scale <= 0.0:
		return
	var scaled := delta * boon_time_scale
	_elapsed += scaled
	for idx in _rings.size():
		var dir := 1.0 if idx % 2 == 0 else -1.0
		_rings[idx].rotation.y = _elapsed * (0.95 + idx * 0.45) * dir
	if is_instance_valid(_eye_core):
		_eye_core.rotation.z = -_elapsed * 1.4
		_eye_core.position.y = EYE_HEIGHT + sin(_elapsed * 3.1) * 0.12

	if not _target_alive(target):
		return
	var offset := target.global_position - global_position
	offset.y = 0.0
	if offset.length_squared() > 0.0001:
		var model_root := get_node_or_null("Model") as Node3D
		if is_instance_valid(model_root):
			model_root.rotation.y = lerp_angle(model_root.rotation.y, atan2(offset.x, offset.z), minf(scaled * 4.5, 1.0))

	_pulse_timer -= scaled * effective_attack_scale()
	if _pulse_timer <= 0.0:
		fire_sync_salvo(target)


func fire_sync_salvo(p_target: Node3D = null) -> Array[Projectile]:
	var fired: Array[Projectile] = []
	if get_tree().paused or state == State.DEAD or health.is_dead():
		return fired
	var aim_target: Node3D = p_target if is_instance_valid(p_target) else target
	if not _target_alive(aim_target) or not is_instance_valid(get_parent()):
		return fired

	var origin := eye_position()
	var base_dir := (aim_target.global_position + Vector3.UP * 1.1 - origin).normalized()
	var spread_rad := deg_to_rad(SALVO_SPREAD_DEG)
	var exclude_rids: Array[RID] = _hitbox_rids.duplicate()
	var owner_boss := summoner.get_ref() as Enemy if summoner != null else null
	if is_instance_valid(owner_boss):
		exclude_rids.append(owner_boss.get_rid())
		for box in owner_boss.find_children("*", "Hitbox", true, false):
			exclude_rids.append((box as Hitbox).get_rid())

	var offsets := [-spread_rad, 0.0, spread_rad]
	for i in offsets.size():
		var heading := base_dir.rotated(Vector3.UP, offsets[i]).normalized()
		var bullet := Projectile.spawn(
			get_parent(), origin + heading * 0.9, heading, self,
			SALVO_DAMAGE * realm_damage_scale, SALVO_SPEED, exclude_rids,
			Color(0.96, 0.18, 0.36), {"tag": &"oculus_mirror_salvo"}
		)
		_dress_mirror_projectile(bullet, float(i) * 0.23)
		_projectiles.append(weakref(bullet))
		fired.append(bullet)

	salvos_fired += 1
	_pulse_timer = SYNC_PULSE_INTERVAL
	return fired


func _dress_mirror_projectile(bullet: Projectile, time_offset: float) -> void:
	var core_tint := Color(1.0, 0.22, 0.36)
	var rim_tint := Color(0.86, 0.38, 1.0)
	EnemyVfxStyle.strip_plastic_projectile_visuals(bullet, core_tint, 1.35, 2.6)
	var surge := EnemyVfxStyle.preset_surge()
	var t_scale := EnemyVfxStyle.trail_scale()

	var bolt := MeshInstance3D.new()
	bolt.name = "MirrorCrystalBolt"
	bolt.mesh = EnemyVfxStyle.crystal_bolt_mesh(0.095 * (1.0 + 0.16 * surge), 0.42, 0.46, 6)
	bolt.material_override = EnemyVfxStyle.make_projectile_material(1, core_tint, rim_tint, time_offset)
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bullet.add_child(bolt)

	var trail := MeshInstance3D.new()
	trail.name = "MirrorBoltTrail"
	trail.mesh = EnemyVfxStyle.crossed_trail_mesh(0.20 * (1.0 + 0.3 * surge), 1.15 * t_scale)
	trail.material_override = EnemyVfxStyle.make_trail_material(1, core_tint, Color(1.0, 0.86, 0.92), time_offset + 0.19)
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.position.z = 0.08
	bullet.add_child(trail)


func _on_died(_source: Node) -> void:
	if is_instance_valid(get_parent()):
		EnemyVfxStyle.spawn_ground_ripple(
			get_parent(), global_position, 2.0, 1,
			Color(0.95, 0.16, 0.34), Color(1.0, 0.72, 0.86), Color(0.04, 0.01, 0.05), 0.45
		)
	dismiss()


func dismiss() -> void:
	if state == State.DEAD and is_queued_for_deletion():
		return
	state = State.DEAD
	collision_layer = CollisionLayers.NONE
	for box in find_children("*", "Hitbox", true, false):
		(box as Hitbox).collision_layer = CollisionLayers.NONE
	_free_projectiles()
	set_physics_process(false)
	hide()
	queue_free()


func _exit_tree() -> void:
	_free_projectiles()


func _free_projectiles() -> void:
	for item in _projectiles:
		var bullet := item.get_ref() as Projectile
		if is_instance_valid(bullet):
			bullet.queue_free()
	_projectiles.clear()


func begin_retreat(_goal: Vector3, _timeout: float) -> void:
	dismiss()


func set_boon_animation_scale(_value: float) -> void:
	pass
