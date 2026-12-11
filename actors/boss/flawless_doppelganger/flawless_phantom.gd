class_name FlawlessPhantom
extends Enemy
## High-mobility P2/P3 Mind-Phantom melee afterimage summoned by FlawlessDoppelganger.
## Actively flanks and chases the player into melee range, telegraphs a gold-violet
## lunge windup, slashes + fires a short parryable crescent wave, and briefly recovers.

signal phantom_slain(phantom: FlawlessPhantom)

enum PhantomState { CHASE, WINDUP, LUNGE, RECOVER }

const PHANTOM_SHADER := preload("res://actors/boss/flawless_doppelganger/flawless_phantom.gdshader")
const PHANTOM_HEALTH := 1200.0
const PHANTOM_SPEED := 10.5
const PHANTOM_DASH_SPEED := 24.0
const PHANTOM_SLASH_DAMAGE := 18.0
const PHANTOM_CRESCENT_DAMAGE := 12.0
const PHANTOM_SLASH_RANGE := 2.8
const PHANTOM_ENGAGE_RANGE := 6.6
const WINDUP_DURATION := 0.42
const LUNGE_MAX_TIME := 0.34
const RECOVER_DURATION := 0.55
const CRESCENT_SPEED := 22.0
const CRESCENT_RANGE := 10.5
const SPAWN_MATERIALIZE_TIME := 0.32
const DEATH_DISSOLVE_TIME := 0.38
const FLANK_ANGLE := 0.46
const PHANTOM_TINT := Color(0.84, 0.58, 1.0)
const GOLD_ACCENT := Color(0.98, 0.82, 0.44)
const VIOLET_ACCENT := Color(0.68, 0.36, 1.0)
const DARK_OBSIDIAN := Color(0.04, 0.03, 0.08)

var phantom_state := PhantomState.CHASE
var owner_boss: Node = null
var flank_sign := 1.0
var realm_damage_scale := 1.0
var visual: FlawlessVisual
var phantom_material: ShaderMaterial
var slashes_performed := 0
var lunges_performed := 0

var _state_left := 0.0
var _lunge_dir := Vector3.FORWARD
var _dissolve := 1.0
var _materialize_left := SPAWN_MATERIALIZE_TIME
var _death_dissolve_left := -1.0
var _flank_flip_left := 1.6
var _dash_wake: MeshInstance3D
var _owned_bullets: Array[WeakRef] = []
var _dismissed := false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	is_boss = false
	collision_layer = CollisionLayers.ENEMIES
	collision_mask = CollisionLayers.WORLD | CollisionLayers.ACTORS
	add_to_group("enemy")

	var hp := Health.new()
	hp.name = "Health"
	hp.team = 1
	hp.max_health = PHANTOM_HEALTH
	hp.health = PHANTOM_HEALTH
	hp.headshot_multiplier = 1.5
	add_child(hp)

	var body_col := CollisionShape3D.new()
	body_col.name = "CollisionShape3D"
	body_col.position = Vector3(0.0, 1.08, 0.0)
	var body_cap := CapsuleShape3D.new()
	body_cap.radius = 0.32
	body_cap.height = 2.16
	body_col.shape = body_cap
	add_child(body_col)

	var model_node := FlawlessVisual.new()
	model_node.name = "Model"
	var dummy_anim := AnimationPlayer.new()
	dummy_anim.name = "AnimationPlayer"
	model_node.add_child(dummy_anim)
	add_child(model_node)

	var torso := Hitbox.new()
	torso.name = "TorsoHitbox"
	torso.position = Vector3(0.0, 1.08, 0.04)
	torso.body_part = Hitbox.BodyPart.BODY
	torso.health = hp
	var torso_shape := CollisionShape3D.new()
	var torso_cap := CapsuleShape3D.new()
	torso_cap.radius = 0.34
	torso_cap.height = 1.24
	torso_shape.shape = torso_cap
	torso.add_child(torso_shape)
	add_child(torso)

	var head := Hitbox.new()
	head.name = "HeadHitbox"
	head.position = Vector3(0.0, 1.98, 0.0)
	head.body_part = Hitbox.BodyPart.HEAD
	head.health = hp
	var head_shape := CollisionShape3D.new()
	var head_sphere := SphereShape3D.new()
	head_sphere.radius = 0.24
	head_shape.shape = head_sphere
	head.add_child(head_shape)
	add_child(head)

	var nav := NavigationAgent3D.new()
	nav.name = "Agent"
	nav.path_desired_distance = 0.6
	nav.target_desired_distance = 0.6
	nav.radius = 0.48
	nav.height = 2.16
	add_child(nav)

	var audio := AudioStreamPlayer3D.new()
	audio.name = "GunAudio"
	audio.position = Vector3(0.0, 1.4, 0.0)
	audio.unit_size = 8.0
	audio.max_distance = 35.0
	add_child(audio)


func _ready() -> void:
	visual = $Model as FlawlessVisual
	health.max_health = PHANTOM_HEALTH
	health.health = PHANTOM_HEALTH
	health.headshot_multiplier = 1.5
	run_speed = PHANTOM_SPEED
	health.died.connect(_on_died)

	_hitbox_rids.append(get_rid())
	for box in find_children("*", "Hitbox", true, false):
		var hb := box as Hitbox
		hb.health = health
		hb.collision_layer = CollisionLayers.HITBOXES
		_hitbox_rids.append(hb.get_rid())

	_apply_phantom_visuals()
	_build_dash_wake()
	state = State.CHASE
	phantom_state = PhantomState.CHASE
	_materialize_left = SPAWN_MATERIALIZE_TIME
	_dissolve = 1.0
	if phantom_material != null:
		phantom_material.set_shader_parameter("dissolve", _dissolve)
	EnemyVfxStyle.spawn_ground_ripple(
		get_parent(), global_position, 2.0, 2, VIOLET_ACCENT, GOLD_ACCENT, DARK_OBSIDIAN, 0.45
	)
	Events.enemy_registered.emit(self)


func _apply_phantom_visuals() -> void:
	phantom_material = ShaderMaterial.new()
	phantom_material.shader = PHANTOM_SHADER
	phantom_material.set_shader_parameter("dissolve", 1.0)
	phantom_material.set_shader_parameter("windup_glow", 0.0)
	if not is_instance_valid(visual):
		return
	visual.scale = Vector3.ONE * 0.94
	visual.set_print_progress(1.0)
	if is_instance_valid(visual.guard_shell):
		visual.guard_shell.visible = false
	if is_instance_valid(visual.gun):
		visual.gun.visible = false
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := child as MeshInstance3D
		mesh_inst.material_override = phantom_material
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_dash_wake() -> void:
	var surge := EnemyVfxStyle.preset_surge()
	var t_scale := EnemyVfxStyle.trail_scale()
	_dash_wake = MeshInstance3D.new()
	_dash_wake.name = "PhantomDashWake"
	_dash_wake.mesh = EnemyVfxStyle.crossed_trail_mesh(0.46 * (1.0 + 0.30 * surge), 2.15 * t_scale)
	_dash_wake.material_override = EnemyVfxStyle.make_trail_material(
		2, VIOLET_ACCENT, GOLD_ACCENT, 0.41
	)
	_dash_wake.position = Vector3(0.0, 1.12, 0.55)
	_dash_wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dash_wake.visible = false
	add_child(_dash_wake)


func setup(value: CharacterBody3D, covers: Array[CoverPoint], board: FiringPositionBoard = null) -> void:
	super.setup(value, covers, board)
	state = State.CHASE
	phantom_state = PhantomState.CHASE


func tempo_multiplier() -> float:
	if is_instance_valid(owner_boss) and owner_boss.has_method("tempo_multiplier"):
		return float(owner_boss.call("tempo_multiplier"))
	return 1.0


func get_hitbox_rids() -> Array[RID]:
	return _hitbox_rids


func dismiss() -> void:
	if _dismissed:
		return
	_dismissed = true
	state = State.DEAD
	collision_layer = CollisionLayers.NONE
	for box in find_children("*", "Hitbox", true, false):
		(box as Hitbox).collision_layer = CollisionLayers.NONE
	_clear_bullets()
	if is_instance_valid(_dash_wake):
		_dash_wake.visible = false
	queue_free()


func _physics_process(delta: float) -> void:
	if _death_dissolve_left >= 0.0:
		_death_dissolve_left -= delta
		var p := 1.0 - clampf(_death_dissolve_left / maxf(DEATH_DISSOLVE_TIME, 0.01), 0.0, 1.0)
		_dissolve = p
		if phantom_material != null:
			phantom_material.set_shader_parameter("dissolve", _dissolve)
			phantom_material.set_shader_parameter("windup_glow", 0.0)
		if _death_dissolve_left <= 0.0:
			queue_free()
		return

	if state == State.DEAD or boon_stunned or boon_time_scale <= 0.0:
		return
	delta *= boon_time_scale * tempo_multiplier()

	if _materialize_left > 0.0:
		_materialize_left = maxf(0.0, _materialize_left - delta)
		_dissolve = clampf(_materialize_left / maxf(SPAWN_MATERIALIZE_TIME, 0.01), 0.0, 1.0)
		if phantom_material != null:
			phantom_material.set_shader_parameter("dissolve", _dissolve)

	if not is_on_floor():
		velocity.y -= gravity * delta

	if _impact_left > 0.0:
		_impact_left -= delta
		velocity.x = _impact_velocity.x
		velocity.z = _impact_velocity.z
		_impact_velocity = _impact_velocity.move_toward(Vector3.ZERO, IMPACT_DECAY * delta)
		_move_timed()
		return

	if not is_instance_valid(target):
		_stop()
		_move_timed()
		return

	var flat := (target.global_position - global_position) * Vector3(1.0, 0.0, 1.0)
	var dist := flat.length()
	var to_target := flat / dist if dist > 0.001 else Vector3.FORWARD
	var clock_scale := effective_attack_scale()

	match phantom_state:
		PhantomState.CHASE:
			_set_windup_glow(0.0)
			if is_instance_valid(_dash_wake):
				_dash_wake.visible = false
			_flank_flip_left -= delta
			if _flank_flip_left <= 0.0:
				flank_sign = -flank_sign
				_flank_flip_left = 1.6 + randf() * 0.9
			var move_dir := to_target
			if dist > 4.2:
				move_dir = to_target.rotated(Vector3.UP, flank_sign * FLANK_ANGLE)
			velocity.x = move_dir.x * run_speed
			velocity.z = move_dir.z * run_speed
			_face(flat, delta * 2.2)
			if is_instance_valid(visual):
				visual.play_motion("run")
			if dist <= PHANTOM_ENGAGE_RANGE and _line_clear(target.global_position + Vector3.UP):
				_enter_windup(to_target)
		PhantomState.WINDUP:
			_stop()
			_state_left -= delta * clock_scale
			if _state_left > WINDUP_DURATION * 0.42:
				_lunge_dir = to_target
			_face(_lunge_dir, delta * 3.0)
			var progress := 1.0 - clampf(_state_left / maxf(WINDUP_DURATION * boon_windup_scale, 0.01), 0.0, 1.0)
			_set_windup_glow(0.45 + progress * 1.65)
			if is_instance_valid(visual):
				visual.play_motion("idle")
			if _state_left <= 0.0:
				_enter_lunge(dist)
		PhantomState.LUNGE:
			_state_left -= delta * clock_scale
			velocity.x = _lunge_dir.x * PHANTOM_DASH_SPEED
			velocity.z = _lunge_dir.z * PHANTOM_DASH_SPEED
			_face(_lunge_dir, delta * 4.0)
			_set_windup_glow(1.9)
			if is_instance_valid(_dash_wake):
				_dash_wake.visible = true
			if is_instance_valid(visual):
				visual.play_motion("run")
			if _state_left <= 0.0 or dist <= 1.55:
				_perform_slash()
				_enter_recover()
		PhantomState.RECOVER:
			_stop()
			_set_windup_glow(0.0)
			if is_instance_valid(_dash_wake):
				_dash_wake.visible = false
			_state_left -= delta * clock_scale
			_face(flat, delta * 1.5)
			if is_instance_valid(visual):
				visual.play_motion("idle")
			if _state_left <= 0.0:
				phantom_state = PhantomState.CHASE

	_move_timed()


func _enter_windup(direction: Vector3) -> void:
	phantom_state = PhantomState.WINDUP
	_lunge_dir = direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	_state_left = WINDUP_DURATION * boon_windup_scale
	_stop()


func _enter_lunge(dist: float) -> void:
	phantom_state = PhantomState.LUNGE
	lunges_performed += 1
	var gap := maxf(dist - 1.15, 0.4)
	_state_left = clampf(gap / PHANTOM_DASH_SPEED, 0.10, LUNGE_MAX_TIME) * effective_attack_scale()
	if is_instance_valid(_dash_wake):
		_dash_wake.visible = true
	EnemyVfxStyle.spawn_ground_ripple(
		get_parent(), global_position, 1.85, 2, VIOLET_ACCENT, GOLD_ACCENT, DARK_OBSIDIAN, 0.36
	)


func _perform_slash() -> void:
	slashes_performed += 1
	if is_instance_valid(visual):
		visual.play_motion("punch")
	if is_instance_valid(target):
		var flat := (target.global_position - global_position) * Vector3(1.0, 0.0, 1.0)
		var dist := flat.length()
		var toward := _lunge_dir
		if dist <= PHANTOM_SLASH_RANGE and (dist < 0.05 or flat.normalized().dot(toward) > 0.20) \
				and _line_clear(target.global_position + Vector3.UP):
			var hp := target.get_node_or_null("Health") as Health
			if hp != null and not hp.is_dead():
				var dealt := hp.apply_damage(
					PHANTOM_SLASH_DAMAGE * maxf(0.1, realm_damage_scale),
					Hitbox.BodyPart.BODY,
					self,
					{"tag": &"phantom_slash"}
				)
				if dealt > 0.0 and target.has_method("apply_external_impulse"):
					var push_dir := flat.normalized() if dist > 0.01 else toward
					target.call("apply_external_impulse", push_dir, 5.5, 0.14)

	var wave_dir := Vector3(_lunge_dir.x, 0.0, _lunge_dir.z)
	if wave_dir.length_squared() < 0.0001:
		wave_dir = Vector3.BACK
	_spawn_crescent(wave_dir.normalized())
	EnemyVfxStyle.spawn_ground_ripple(
		get_parent(), global_position + wave_dir.normalized() * 1.1, 2.2, 2,
		GOLD_ACCENT, Color(1.0, 0.96, 0.88), DARK_OBSIDIAN, 0.40
	)


func _spawn_crescent(direction: Vector3) -> FlawlessBullet:
	var parent_node := get_parent()
	if parent_node == null:
		return null
	var bullet := FlawlessBullet.new()
	bullet.source = self
	bullet.damage = PHANTOM_CRESCENT_DAMAGE * maxf(0.1, realm_damage_scale)
	bullet.speed = CRESCENT_SPEED * effective_projectile_speed_scale()
	bullet.set_meta("edict_speed_scaled", true)
	bullet.max_distance = CRESCENT_RANGE
	bullet.tint = PHANTOM_TINT
	bullet.crescent = true
	bullet.exclude = _phantom_projectile_exclusions()
	parent_node.add_child(bullet)
	var origin := global_position + Vector3.UP * 1.35
	bullet.global_position = origin
	bullet.look_at(origin + direction, Vector3.UP if absf(direction.y) < 0.99 else Vector3.FORWARD)
	_owned_bullets.append(weakref(bullet))
	Events.projectile_registered.emit(bullet)
	return bullet


func _phantom_projectile_exclusions() -> Array[RID]:
	var ex: Array[RID] = _hitbox_rids.duplicate()
	if is_instance_valid(owner_boss) and owner_boss.has_method("_projectile_exclusions"):
		var boss_ex: Array = owner_boss.call("_projectile_exclusions")
		for rid in boss_ex:
			if rid is RID and not ex.has(rid):
				ex.append(rid)
	return ex


func _enter_recover() -> void:
	phantom_state = PhantomState.RECOVER
	_state_left = RECOVER_DURATION
	if is_instance_valid(_dash_wake):
		_dash_wake.visible = false
	_set_windup_glow(0.0)


func _set_windup_glow(val: float) -> void:
	if phantom_material != null:
		phantom_material.set_shader_parameter("windup_glow", val)


func _move_timed() -> void:
	var scale := tempo_multiplier()
	var unscaled := velocity
	velocity *= scale
	_boon_move_and_slide()
	if scale > 0.0:
		velocity /= scale
	velocity.y = minf(velocity.y, unscaled.y) if is_on_floor() else velocity.y


func _line_clear(point: Vector3) -> bool:
	var from := global_position + Vector3.UP
	var query := PhysicsRayQueryParameters3D.create(from, point, CollisionLayers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _on_died(_source: Node) -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	_stop()
	collision_layer = CollisionLayers.NONE
	for box in find_children("*", "Hitbox", true, false):
		(box as Hitbox).collision_layer = CollisionLayers.NONE
	if is_instance_valid(_dash_wake):
		_dash_wake.visible = false
	_clear_bullets()
	_death_dissolve_left = DEATH_DISSOLVE_TIME
	EnemyVfxStyle.spawn_ground_ripple(
		get_parent(), global_position, 2.4, 2, VIOLET_ACCENT, GOLD_ACCENT, DARK_OBSIDIAN, 0.48
	)
	Events.enemy_killed.emit(self)
	phantom_slain.emit(self)


func _clear_bullets() -> void:
	for ref in _owned_bullets:
		var bullet := ref.get_ref() as Node
		if is_instance_valid(bullet):
			bullet.queue_free()
	_owned_bullets.clear()


func _exit_tree() -> void:
	_clear_bullets()
