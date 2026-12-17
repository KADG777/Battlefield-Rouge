class_name SlothEnemy
extends Enemy
## Crystal Sloth variants keep the Enemy contract used by zones and weapons.
## No soldier skeleton, gun, random spread or last-second homing is involved.

enum Kind { LINGERER, ANCHOR, RECLUSE }
@export_enum("Lingerer", "Anchor", "Recluse") var kind: int = Kind.LINGERER
## A short authored offset keeps the larger opening wave from casting in unison.
@export_range(0.0, 2.0) var opening_delay := 0.25
const ANCHOR_BASTION_RADIUS := 8.5
const ANCHOR_BASTION_REDUCTION := 0.30
const ANCHOR_SELF_BASTION := 0.20

var realm_encounter := false
var realm_damage_scale := 1.0
var warnings_enabled := true
var visual: SlothVisual
var active_attack: SlothAttack
var cooldown_left := 1.3
var _exposed_left := 0.0
var last_hit_point := Vector3.INF
var last_hit_direction := Vector3.ZERO
var cloak_recover_left := 0.0
var _bastion_allies: Dictionary = {}
var _bastion_tethers: Dictionary = {}
var _bastion_hub_ring: MeshInstance3D
var _bastion_pulse_time := 0.0
@export_range(0.0, 1.0) var evade_chance := 0.30
@export_range(0.1, 10.0) var evade_cooldown := 2.5
var evade_cooldown_left := 0.0
var evade_count := 0



func _enter_tree() -> void:
	# Child _ready runs first; choose its outfit before it builds any meshes.
	var model := $Model as SlothVisual
	model.gold_palette = realm_encounter
	model.staff_enabled = realm_encounter and kind == Kind.LINGERER
	model.configure(kind)


func _ready() -> void:
	enemy_realm = &"sloth"
	SlothAttack.prepare_audio()
	Events.enemy_registered.emit(self)
	visual = $Model as SlothVisual
	visual.configure(kind)
	visual.play_motion("CowerIdle" if kind == Kind.RECLUSE else "idle")
	run_speed = [2.8, 2.1, 2.4][kind]
	cooldown_left = opening_delay
	eye_height = 1.65
	min_engage_distance = 4.0
	engage_range = [20.0, 18.0, 6.0][kind]
	_cache_hitboxes()
	health.max_health = [90.0, 140.0, 180.0][kind]
	health.health = health.max_health
	if realm_encounter:
		_agent.path_height_offset = 0.5
		enable_crystal_feedback(0)
	health.headshot_multiplier = 1.5
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	Events.gunshot.connect(_on_gunshot)
	Events.clock_struck.connect(_on_clock_struck)
	# A visible chest aperture rewards aim without making the shell invulnerable.
	set_core_exposed(false)


func setup(p_target: CharacterBody3D, p_cover_points: Array[CoverPoint],
		p_firing_board: FiringPositionBoard = null) -> void:
	super.setup(p_target, p_cover_points, p_firing_board)
	# The director binds targets only after the entry card is committed. Start
	# searching at that combat boundary, rather than waiting to hear a gunshot.
	if state not in [State.DEAD, State.FLEE] and is_instance_valid(target):
		begin_hunt()


func begin_hunt() -> void:
	if is_instance_valid(target) and state != State.DEAD and state != State.FLEE:
		_last_known = target.global_position
		if kind == Kind.LINGERER:
			_start_seek(_last_known)
		else:
			_alert(_last_known)


func begin_retreat(goal: Vector3, timeout: float) -> void:
	_cancel_attack()
	_clear_bastion_aura()
	super.begin_retreat(goal, timeout)


func _physics_process(delta: float) -> void:
	if boon_time_scale <= 0.0 or boon_stunned:
		if state != State.DEAD and state != State.FLEE and kind == Kind.ANCHOR:
			if not is_instance_valid(target) or (target is Player and target.health.is_dead()):
				_clear_bastion_aura()
			else:
				_update_bastion_aura()
		return
	delta *= boon_time_scale
	if state == State.DEAD:
		return
	evade_cooldown_left = maxf(0.0, evade_cooldown_left - delta)
	if not is_on_floor():
		velocity.y -= gravity * delta
	if state == State.FLEE:
		_process_flee(delta)
		if not _departed:
			_boon_move_and_slide()
			visual.play_motion("run")
		return
	if _impact_left > 0.0:
		_impact_left -= delta
		velocity.x = _impact_velocity.x
		velocity.z = _impact_velocity.z
		_impact_velocity = _impact_velocity.move_toward(Vector3.ZERO, IMPACT_DECAY * delta)
		_boon_move_and_slide()
		if kind == Kind.ANCHOR:
			_bastion_pulse_time += delta
			_update_bastion_aura()
		return
	_stop()
	if not is_instance_valid(target) or (target is Player and target.health.is_dead()):
		_cancel_attack()
		_clear_bastion_aura()
		_boon_move_and_slide()
		return
	_sight_timer -= delta
	if _sight_timer <= 0.0:
		_sight_timer = 0.1
		_update_sight()
	if state == State.IDLE and _sees_target:
		_alert(target.global_position)
	if state == State.IDLE:
		_boon_move_and_slide()
		return
	cooldown_left = maxf(0.0, cooldown_left - delta * effective_attack_scale())
	cloak_recover_left = maxf(0.0, cloak_recover_left - delta)
	_seek_retry = maxf(0.0, _seek_retry - delta)
	_exposed_left = maxf(0.0, _exposed_left - delta)
	_face(_target_point() - global_position, delta)
	if kind == Kind.ANCHOR:
		_bastion_pulse_time += delta
		_update_bastion_aura()
	if is_instance_valid(active_attack):
		visual.set_cast(clampf(active_attack.elapsed / active_attack.warning_time(), 0.0, 1.0))
		_boon_move_and_slide()
		return
	visual.set_cast(0.0)
	visual.set_mantle_open(0.0 if cloak_recover_left <= 0.0 else 1.0)
	visual.set_shell_open(1.0 if _exposed_left > 0.0 else 0.0)
	set_core_exposed(_exposed_left > 0.0 or cloak_recover_left > 0.0)
	# A clear shot should not wait for a distant cover marker. Reserve the
	# actual stopping place, retaining the shared 3.5 m separation contract.
	if _sees_target and _is_target_in_attack_range(engage_range) and _can_fight_here():
		if state != State.ENGAGE:
			firing_position = global_position
			if _firing_board != null:
				_firing_board.claim(self, firing_position)
		state = State.ENGAGE
		if cooldown_left <= 0.0 and cloak_recover_left <= 0.0 and _exposed_left <= 0.0:
			cast_attack()
	elif state == State.SEEK and kind == Kind.LINGERER:
		_process_seek(delta)
	elif realm_encounter and kind != Kind.LINGERER:
		# Move into casting range or around cover before trying to hold ground.
		# Last sighted positions can be on the near side of a terrace or wall.
		state = State.CHASE
		_move_to(target.global_position, run_speed)
		_face(velocity, delta)
	else:
		# A deterministic path toward the last observed position also brings a
		# cloaked reinforcement around cover instead of shooting through it.
		state = State.CHASE
		if kind == Kind.LINGERER and _seek_retry <= 0.0:
			_start_seek(_last_known)
		else:
			_move_to(_last_known, run_speed)
	visual.play_motion("walk" if Vector2(velocity.x, velocity.z).length() > 0.2 else
		("CowerIdle" if kind == Kind.RECLUSE and _exposed_left <= 0.0 else "idle"))
	_boon_move_and_slide()


func _can_fight_here() -> bool:
	if not realm_encounter and kind == Kind.LINGERER and _distance_to_target() < min_engage_distance:
		return false
	if kind == Kind.LINGERER and is_instance_valid(target) \
			and not _has_clear_los_to(target.global_position, 1.42, [AIM_HEIGHT]):
		return false
	return _firing_board == null or not _firing_board.is_taken(global_position, seek_spacing, self)


func cast_attack() -> bool:
	if state == State.DEAD or state == State.FLEE or not is_instance_valid(target) \
			or is_instance_valid(active_attack) or cloak_recover_left > 0.0:
		return false
	active_attack = SlothAttack.new()
	active_attack.caster = self
	active_attack.target = target
	active_attack.kind = kind
	# Owned by the caster, while the telegraph uses locked world coordinates.
	add_child(active_attack)
	cooldown_left = [2.3, 3.2, 2.4][kind]
	visual.play_motion("cast" if kind == Kind.LINGERER or (realm_encounter and kind == Kind.ANCHOR) else "EnterCower")
	return true


func attack_finished() -> void:
	active_attack = null
	cloak_recover_left = (0.7 if realm_encounter else 1.0) if kind == Kind.LINGERER else 0.0
	_exposed_left = (1.35 if realm_encounter else 1.6) if kind == Kind.RECLUSE else 0.0
	visual.set_cast(0.0)
	set_core_exposed(_exposed_left > 0.0 or cloak_recover_left > 0.0)


func set_core_exposed(exposed: bool) -> void:
	$CoreHitbox.collision_layer = CollisionLayers.HITBOXES if exposed and kind in [Kind.RECLUSE, Kind.LINGERER] else 0


func apply_impact(direction: Vector3, force: float, stagger: float) -> void:
	if not ordinary_impacts_enabled:
		return
	if is_instance_valid(active_attack) and active_attack.phase == 0:
		_cancel_attack()
		cooldown_left = maxf(cooldown_left, 1.6)
		_exposed_left = 1.6 if kind == Kind.RECLUSE else 0.0
		cloak_recover_left = 1.0 if kind == Kind.LINGERER else 0.0
		set_core_exposed(_exposed_left > 0.0 or cloak_recover_left > 0.0)
	super.apply_impact(direction, force, stagger)


func _cancel_attack() -> void:
	if is_instance_valid(active_attack):
		active_attack.cancel()
	active_attack = null
	if is_instance_valid(visual):
		visual.set_cast(0.0)


func _on_damaged(_amount: float, _part: Hitbox.BodyPart, source: Node) -> void:
	last_hit_point = global_position + Vector3.UP * (1.75 if _part == Hitbox.BodyPart.HEAD else 1.0)
	last_hit_direction = (last_hit_point - source.global_position).normalized() if source is Node3D else Vector3.FORWARD
	for hitbox in _hitboxes:
		if hitbox.resolving_surface_hit:
			last_hit_point = hitbox.surface_point
			last_hit_direction = hitbox.surface_direction
			break
	if state == State.IDLE:
		_alert(source.global_position if source is Node3D else global_position)


func _on_died(_source: Node) -> void:
	_cancel_attack()
	_clear_bastion_aura()
	_leave_cover()
	_release_firing_position()
	state = State.DEAD
	velocity = Vector3.ZERO
	collision_layer = CollisionLayers.NONE
	_set_hitboxes_layer(CollisionLayers.NONE)
	visual.die(last_hit_point, last_hit_direction)
	Events.enemy_killed.emit(self)


func _exit_tree() -> void:
	_cancel_attack()
	_clear_bastion_aura()


func _update_bastion_aura() -> void:
	var in_combat := state in [State.CHASE, State.ENGAGE] or is_instance_valid(active_attack)
	if not in_combat or get_parent() == null:
		_clear_bastion_aura()
		return
	var field_up := is_instance_valid(active_attack) and active_attack.phase == 1
	if field_up and bastion_stripped_left <= 0.0:
		set_bastion_source(self, ANCHOR_SELF_BASTION)
	else:
		clear_bastion_source(self)
	var active_ids: Dictionary = {}
	var anchor_origin := global_position + Vector3.UP * 1.38
	for child in get_parent().get_children():
		if not (child is Enemy) or child == self:
			continue
		var sibling := child as Enemy
		if sibling.enemy_realm != &"sloth" or sibling.state in [State.DEAD, State.FLEE]:
			continue
		if sibling.health != null and sibling.health.is_dead():
			continue
		if sibling.global_position.distance_to(global_position) <= ANCHOR_BASTION_RADIUS:
			var id := sibling.get_instance_id()
			active_ids[id] = true
			_bastion_allies[id] = weakref(sibling)
			sibling.set_bastion_source(self, ANCHOR_BASTION_REDUCTION)
			if sibling.bastion_stripped_left <= 0.0:
				var tether: RealmCounterVfx.BastionTetherFx = _bastion_tethers.get(id)
				if not is_instance_valid(tether):
					tether = RealmCounterVfx.build_bastion_tether()
					tether.name = "BastionTether_%d" % id
					add_child(tether)
					_bastion_tethers[id] = tether
				tether.update_endpoints(anchor_origin, sibling.global_position + Vector3.UP * 1.12,
					_bastion_pulse_time + float(id % 7) * 0.45, 1.0)
			elif _bastion_tethers.has(id):
				var stripped_tether: Node = _bastion_tethers[id]
				if is_instance_valid(stripped_tether):
					stripped_tether.queue_free()
				_bastion_tethers.erase(id)
	for id in _bastion_allies.keys():
		if active_ids.has(id):
			continue
		var wref: WeakRef = _bastion_allies[id]
		var ally := wref.get_ref() as Enemy if wref != null else null
		if is_instance_valid(ally):
			ally.clear_bastion_source(self)
		_bastion_allies.erase(id)
		var old_tether: Node = _bastion_tethers.get(id)
		if is_instance_valid(old_tether):
			old_tether.queue_free()
		_bastion_tethers.erase(id)
	_update_bastion_hub_ring(not _bastion_tethers.is_empty() or (field_up and bastion_stripped_left <= 0.0))


func _update_bastion_hub_ring(show_ring: bool) -> void:
	if show_ring:
		if not is_instance_valid(_bastion_hub_ring):
			_bastion_hub_ring = MeshInstance3D.new()
			_bastion_hub_ring.name = "AnchorBastionCrest"
			_bastion_hub_ring.mesh = EnemyVfxStyle.carved_halo_mesh(0.84, 0.98, 0.055, 24)
			_bastion_hub_ring.material_override = EnemyVfxStyle.make_status_material(
				2, Color(0.96, 0.48, 0.04), Color(1.0, 0.78, 0.18), 1.08)
			_bastion_hub_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_bastion_hub_ring.position = Vector3(0.0, 0.10, 0.0)
			add_child(_bastion_hub_ring)
		_bastion_hub_ring.visible = true
		_bastion_hub_ring.rotation.y = _bastion_pulse_time * 0.85
	elif is_instance_valid(_bastion_hub_ring):
		_bastion_hub_ring.visible = false


func _clear_bastion_aura() -> void:
	clear_bastion_source(self)
	for id in _bastion_allies.keys():
		var wref: WeakRef = _bastion_allies[id]
		var ally := wref.get_ref() as Enemy if wref != null else null
		if is_instance_valid(ally):
			ally.clear_bastion_source(self)
	_bastion_allies.clear()
	for id in _bastion_tethers.keys():
		var tether: Node = _bastion_tethers[id]
		if is_instance_valid(tether):
			tether.queue_free()
	_bastion_tethers.clear()
	if is_instance_valid(_bastion_hub_ring):
		_bastion_hub_ring.visible = false


func bastion_tether_count() -> int:
	return _bastion_tethers.size()


func get_bastion_tethers() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for tether in _bastion_tethers.values():
		if is_instance_valid(tether) and tether is Node3D:
			result.append(tether as Node3D)
	return result


func try_cloak_evade() -> bool:
	if kind != Kind.LINGERER or state in [State.DEAD, State.FLEE] \
			or evade_cooldown_left > 0.0 or evade_chance <= 0.0 \
			or cloak_recover_left > 0.0 or $CoreHitbox.collision_layer != 0:
		return false
	var contact: Hitbox
	for hitbox in _hitboxes:
		if hitbox.resolving_surface_hit and hitbox.surface_can_evade:
			contact = hitbox
			break
	if contact == null or randf() >= evade_chance:
		return false
	evade_count += 1
	evade_cooldown_left = evade_cooldown
	contact.surface_evaded = true
	visual.play_evade(-1.0 if evade_count % 2 == 0 else 1.0)
	if state == State.IDLE:
		_alert(global_position - contact.surface_direction * 6.0)
	return true


func _preferred_navigation_layers() -> int:
	if kind == Kind.ANCHOR:
		return GroundLocomotion3D.NAV_MASK_MELEE
	return GroundLocomotion3D.NAV_MASK_RANGED


func set_boon_animation_scale(value: float) -> void:
	if is_instance_valid(visual) and is_instance_valid(visual.animation):
		visual.animation.speed_scale = value
