class_name SlothEffect
extends BoonEffect
## Sloth clocks never refresh. Pressure is observed from Health, while extra
## pistol pressure is a separate ledger. Bursts cannot feed other clocks.
const GUN := "sloth_gun_pulse"
const BLADE := "sloth_blade_cleave"
const DASH := "sloth_dash_ripple"
const PULSE := "sloth_pulse_amber"
const STATUS := &"sloth_latency"
const ROOT := &"sloth_ripple_root"
const PULSE_FIELD := &"sloth_pulse_field"
var clocks: Dictionary = {}
var _clock_sources: Dictionary = {}
var auras: Array[Dictionary] = []
var pulse_fields: Array[Dictionary] = []
var _burst_depth := 0
var _waves: Array[Node3D] = []
var _pulse_orbs: Array[Dictionary] = []
var _traits: SlothTraits
var _dash_settling := false
var _still_elapsed := 0.0
var _last_position := Vector3.ZERO
var _attack_ready := false
var _blade_boost := false


func setup(value: BoonManager) -> void:
	super.setup(value)
	_last_position = manager.player.global_position
	_traits = SlothTraits.new()
	_traits.setup(self)


func parameter(id: String, key: String, fallback: float) -> float:
	return manager.scaled_parameter(id, key, fallback)


func on_event(event: StringName, ctx: Dictionary) -> void:
	if event != &"hit_after":
		_traits.on_event(event, ctx)
	match event:
		&"enemy_damage":
			var victim := ctx.get("target") as Node3D
			if _burst_depth == 0 and ctx.get("tag") != &"sloth_burst" and has_latency(victim):
				(clocks[victim.get_instance_id()] as LatencyStatus).record_damage(float(ctx.get("dealt", 0.0)))
		&"enemy_killed":
			var victim := ctx.get("enemy") as Node3D
			if is_instance_valid(victim):
				_remove_clock(victim.get_instance_id())
		&"hit_after":
			if int(ctx.get("proc_depth", 0)) > 0 or float(ctx.get("dealt", 0.0)) <= 0.0:
				return
			var victim := ctx.get("target") as Node3D
			if not manager.is_enemy(victim):
				return
			if ctx.get("kind") == &"gun" and manager.has(GUN):
				if has_latency(victim):
					(clocks[victim.get_instance_id()] as LatencyStatus).add_shot_pressure(parameter(GUN, "repeat_pressure", 25.0))
				else:
					apply_latency(victim, GUN)
			elif ctx.get("kind") == &"blade" and manager.has(BLADE):
				if has_latency(victim):
					(clocks[victim.get_instance_id()] as LatencyStatus).detonate(parameter(BLADE, "detonation_multiplier", 1.5))
				else:
					apply_latency(victim, BLADE)
			_traits.on_event(event, ctx)
		&"hit_before":
			if ctx.get("kind") == &"blade" and int(ctx.get("proc_depth", 0)) == 0 and _blade_boost:
				ctx.damage = float(ctx.damage) * parameter(DASH, "next_attack_multiplier", 1.5)
		&"shoot_before":
			if _attack_ready and manager.has(DASH):
				ctx.damage_multiplier = float(ctx.get("damage_multiplier", 1.0)) * parameter(DASH, "next_attack_multiplier", 1.5)
				_attack_ready = false
		&"blade_started":
			_blade_boost = _attack_ready and manager.has(DASH)
			_attack_ready = false
			if manager.has(BLADE):
				manager.set_modifier(&"sloth_blade_armor", {&"armor": {"add": 1.0}})
		&"blade_finished":
			_blade_boost = false
			manager.remove_modifier(&"sloth_blade_armor")
		&"dash_started":
			_dash_settling = false
			_attack_ready = false
			if manager.has(DASH):
				_spawn_aura(ctx.position)
		&"dash_finished":
			if manager.has(DASH):
				_spawn_aura(ctx.position)
				_dash_settling = true
				_still_elapsed = 0.0
				_last_position = manager.player.global_position
		&"pulse_cast":
			if manager.has(PULSE):
				ctx["handled"] = true
				ctx["deferred_landing"] = true
				ctx["cooldown"] = parameter(PULSE, "cooldown", 9.0)
				ctx["vfx_node"] = _launch_pulse_orb(ctx.get("origin", manager.player.global_position + Vector3.UP), ctx.get("direction", -manager.player.global_basis.z))
		&"pulse_unequipped":
			if String(ctx.get("card_id", "")) == PULSE:
				_clear_pulse()


func tick(delta: float) -> void:
	_traits.tick(delta)
	_waves = _waves.filter(func(wave): return is_instance_valid(wave))
	for key: int in clocks.keys():
		if not clocks.has(key):
			continue
		var clock = clocks.get(key)
		if not is_instance_valid(clock) or not clock.active or not is_instance_valid(clock.target) or not _alive(clock.target):
			_remove_clock(key)
			continue
		var scale := float(clock.target.get("boon_time_scale")) if "boon_time_scale" in clock.target else 1.0
		clock.advance(delta * scale)
	for index in range(auras.size() - 1, -1, -1):
		var aura: Dictionary = auras[index]
		aura.remaining = float(aura.remaining) - delta
		for victim: Node3D in manager.targets_in_radius(aura.origin + Vector3.UP, aura.radius):
			var key := victim.get_instance_id()
			if aura.touched.has(key):
				continue
			aura.touched[key] = true
			manager.set_status(victim, ROOT, parameter(DASH, "root_duration", 1.0), 0.0)
			apply_latency(victim, DASH)
		if float(aura.remaining) <= 0.0:
			auras.remove_at(index)
	if _dash_settling:
		var current := manager.player.global_position
		if current.distance_squared_to(_last_position) > 0.000001 or manager.dash.is_dashing():
			_still_elapsed = 0.0
		else:
			_still_elapsed += delta
		_last_position = current
		if _still_elapsed >= parameter(DASH, "settle_duration", 0.5):
			_dash_settling = false
			_attack_ready = true
	_tick_pulse_orbs(delta)
	_tick_pulse_fields(delta)


func has_latency(victim: Node) -> bool:
	if not is_instance_valid(victim):
		return false
	var clock = clocks.get(victim.get_instance_id())
	return is_instance_valid(clock) and clock.active


func apply_latency(victim: Node3D, card := GUN, deep := false) -> LatencyStatus:
	if not _alive(victim):
		return null
	var key := victim.get_instance_id()
	if has_latency(victim):
		var existing := clocks[key] as LatencyStatus
		if deep:
			existing.deepen()
			manager.set_status(victim, STATUS, 0.0, existing.slow_factor)
		return existing
	var clock := LatencyStatus.new()
	clock.setup(victim, parameter(card, "latency_duration", 1.5), parameter(card, "burst_damage", 60.0), deep)
	clock.offense_scale = manager.stats.get_value.bind(Stats.DAMAGE)
	clocks[key] = clock
	_clock_sources[key] = card
	victim.add_child(clock)
	clock.detonated.connect(_on_detonated)
	_traits.prepare_clock(clock)
	manager.set_status(victim, STATUS, 0.0, clock.slow_factor)
	return clock


func _alive(victim: Node) -> bool:
	if not is_instance_valid(victim) or not manager.is_enemy(victim):
		return false
	var health := manager.health_of(victim)
	return health != null and not health.is_dead()


func _on_detonated(clock: LatencyStatus, origin: Vector3, damage: float) -> void:
	var key := clock.target.get_instance_id()
	_remove_clock(key, false)
	_burst_depth += 1
	manager.dispatch(&"sloth_burst", {"target": clock.target, "position": origin, "damage": damage, "proc_depth": 1, "tag": &"sloth_burst", "damage_scaled": true})
	var radius := _burst_radius()
	var victims := manager.targets_in_radius(origin, radius)
	manager.aoe(origin, radius, damage, {"tag": &"sloth_burst", "proc_depth": 1, "damage_scaled": true})
	_traits.after_burst(origin, damage, radius, victims)
	_burst_depth -= 1
	_waves.append(SlothWave.spawn(manager.player.get_parent(), origin - Vector3.UP * 0.8, _burst_radius()))


func _burst_radius() -> float:
	for id: String in [GUN, BLADE, DASH, PULSE]:
		if manager.has(id):
			return parameter(id, "burst_radius", 3.0) * _traits.radius_multiplier()
	return parameter(SlothTraits.HEAVY, "burst_radius", 3.0) * _traits.radius_multiplier()


func _remove_clock(key: int, cancel := true) -> void:
	var clock = clocks.get(key)
	if is_instance_valid(clock):
		if is_instance_valid(clock.target):
			manager.clear_status(clock.target, STATUS)
		if cancel:
			clock.cancel()
	clocks.erase(key)
	_clock_sources.erase(key)


func _spawn_aura(origin: Vector3) -> void:
	var radius := parameter(DASH, "aura_radius", 2.5)
	var duration := parameter(DASH, "aura_duration", 1.25)
	auras.append({"origin": origin, "radius": radius, "remaining": duration, "touched": {}})
	_waves.append(SlothWave.spawn(manager.player.get_parent(), origin, radius, duration, false))


func cleanup() -> void:
	_clear_pulse()
	_waves = _waves.filter(func(wave): return is_instance_valid(wave))
	_traits.cleanup()
	_traits = null
	for wave: Node3D in _waves:
		if is_instance_valid(wave):
			wave.queue_free()
	_waves.clear()
	for key: int in clocks.keys():
		_remove_clock(key)
	for victim: Node3D in manager.enemies():
		manager.clear_status(victim, ROOT)
	auras.clear()
	_dash_settling = false
	_attack_ready = false
	_blade_boost = false
	manager.remove_modifier(&"sloth_blade_armor")


func latent_enemies() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for key: int in clocks:
		var clock = clocks[key]
		if is_instance_valid(clock) and clock.active and is_instance_valid(clock.target) and _alive(clock.target):
			result.append(clock.target)
	return result


func aura_regions() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for aura: Dictionary in auras:
		result.append({"center": aura.origin, "radius": aura.radius, "remaining": aura.remaining})
	for field: Dictionary in pulse_fields:
		result.append({"center": field.center, "radius": field.radius, "remaining": field.remaining})
	return result


func _launch_pulse_orb(origin: Vector3, direction: Vector3) -> Node3D:
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	var speed := parameter(PULSE, "projectile_speed", 18.0)
	var max_dist := parameter(PULSE, "max_distance", 16.0)
	var orb_node := _build_amber_orb_vfx(origin)
	_pulse_orbs.append({
		"position": origin,
		"direction": dir,
		"speed": speed,
		"traveled": 0.0,
		"max_distance": max_dist,
		"node": orb_node,
	})
	return orb_node


func _build_amber_orb_vfx(origin: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "SlothAmberOrb"
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.24
	sphere.height = 0.48
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(BoonPalette.COLORS[0], 0.92)
	mat.emission_enabled = true
	mat.emission = BoonPalette.COLORS[0]
	mat.emission_energy_multiplier = 2.4
	sphere.material = mat
	core.mesh = sphere
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.28
	torus.outer_radius = 0.36
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(1.0, 0.88, 0.45, 0.78)
	torus.material = ring_mat
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	manager.player.get_parent().add_child(root)
	root.global_position = origin
	return root


func _tick_pulse_orbs(delta: float) -> void:
	if _pulse_orbs.is_empty():
		return
	var space := manager.player.get_world_3d().direct_space_state
	for index in range(_pulse_orbs.size() - 1, -1, -1):
		var orb: Dictionary = _pulse_orbs[index]
		var prev_pos: Vector3 = orb.position
		var step := float(orb.speed) * delta
		var next_pos: Vector3 = prev_pos + (orb.direction as Vector3) * step
		var impact := Vector3.ZERO
		var hit_found := false
		var exclude: Array[RID] = [manager.player.get_rid()]
		for _attempt in 4:
			var query := PhysicsRayQueryParameters3D.create(prev_pos, next_pos, CollisionLayers.WORLD | CollisionLayers.HITBOXES)
			query.collide_with_areas = true
			query.exclude = exclude
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				break
			var collider: Object = hit.get("collider")
			if (collider is Hitbox and collider.get_parent() == manager.player) \
					or (is_instance_valid(collider) and collider.has_meta(&"prism_refractor_tower")):
				exclude.append(hit.rid)
				continue
			impact = hit.position
			hit_found = true
			break
		if not hit_found:
			for enemy: Node3D in manager.enemies():
				if _alive(enemy) and (enemy.global_position + Vector3.UP).distance_to(next_pos) <= 0.95:
					impact = enemy.global_position
					hit_found = true
					break
		orb.traveled = float(orb.traveled) + step
		if hit_found or float(orb.traveled) >= float(orb.max_distance):
			if not hit_found:
				impact = next_pos
			if is_instance_valid(orb.node):
				orb.node.queue_free()
			_pulse_orbs.remove_at(index)
			_open_pulse_field(impact)
		else:
			orb.position = next_pos
			if is_instance_valid(orb.node):
				orb.node.global_position = next_pos
				orb.node.rotate_y(delta * 5.0)
				orb.node.rotate_x(delta * 3.0)


func _open_pulse_field(impact: Vector3) -> void:
	var center := _ground_point(impact)
	manager.notify_pulse_landed(center)
	var radius := parameter(PULSE, "field_radius", 4.5)
	var duration := parameter(PULSE, "field_duration", 4.5)
	var field_node := _build_amber_field_vfx(center, radius)
	_waves.append(SlothWave.spawn(manager.player.get_parent(), center + Vector3.UP * 0.04, radius, minf(duration, 1.4), false))
	var entry := {
		"center": center,
		"radius": radius,
		"remaining": duration,
		"duration": duration,
		"touched": {},
		"node": field_node,
	}
	pulse_fields.append(entry)
	_apply_pulse_field_tick(entry)


func _build_amber_field_vfx(center: Vector3, radius: float) -> Node3D:
	var root := Node3D.new()
	root.name = "SlothAmberField"
	var dome := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 28
	sphere.rings = 14
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(BoonPalette.COLORS[0].r, BoonPalette.COLORS[0].g, BoonPalette.COLORS[0].b, 0.22)
	mat.emission_enabled = true
	mat.emission = BoonPalette.COLORS[0]
	mat.emission_energy_multiplier = 1.2
	sphere.material = mat
	dome.mesh = sphere
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(dome)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.1, radius - 0.14)
	torus.outer_radius = radius
	torus.rings = 28
	torus.ring_segments = 12
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(1.0, 0.86, 0.36, 0.9)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.82, 0.28)
	ring_mat.emission_energy_multiplier = 2.0
	torus.material = ring_mat
	ring.mesh = torus
	ring.position.y = 0.06
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	manager.player.get_parent().add_child(root)
	root.global_position = center
	return root


func _apply_pulse_field_tick(field: Dictionary) -> void:
	var center: Vector3 = field.center
	var radius: float = float(field.radius)
	var time_scale := parameter(PULSE, "time_scale", 0.45)
	var move_scale := parameter(PULSE, "move_scale", 0.45)
	for victim: Node3D in manager.enemies():
		if not _alive(victim):
			continue
		var offset := victim.global_position - center
		var horiz := Vector2(offset.x, offset.z).length()
		if horiz > radius or absf(offset.y) > radius + 1.5:
			continue
		manager.set_status(victim, PULSE_FIELD, 0.2, move_scale, time_scale, false)
		var key := victim.get_instance_id()
		if not field.touched.has(key):
			field.touched[key] = true
			apply_latency(victim, PULSE)


func _tick_pulse_fields(delta: float) -> void:
	for index in range(pulse_fields.size() - 1, -1, -1):
		var field: Dictionary = pulse_fields[index]
		field.remaining = float(field.remaining) - delta
		_apply_pulse_field_tick(field)
		if is_instance_valid(field.node):
			var frac := clampf(float(field.remaining) / maxf(float(field.duration), 0.1), 0.0, 1.0)
			field.node.rotate_y(delta * 0.45)
			if field.node.get_child_count() > 0:
				var dome := field.node.get_child(0) as MeshInstance3D
				if dome != null and dome.mesh is SphereMesh and dome.mesh.material is StandardMaterial3D:
					(dome.mesh.material as StandardMaterial3D).albedo_color.a = 0.22 * minf(1.0, frac * 2.0)
		if float(field.remaining) <= 0.0:
			if is_instance_valid(field.node):
				field.node.queue_free()
			pulse_fields.remove_at(index)


func _ground_point(point: Vector3) -> Vector3:
	var space := manager.player.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 1.2, point - Vector3.UP * 14.0, CollisionLayers.WORLD)
	var hit := space.intersect_ray(query)
	if not hit.is_empty() and (hit.normal as Vector3).y > 0.45:
		return hit.position
	return point


func _clear_pulse() -> void:
	for orb: Dictionary in _pulse_orbs:
		if is_instance_valid(orb.node):
			orb.node.queue_free()
	_pulse_orbs.clear()
	for field: Dictionary in pulse_fields:
		if is_instance_valid(field.node):
			field.node.queue_free()
	pulse_fields.clear()
	for victim: Node3D in manager.enemies():
		manager.clear_status(victim, PULSE_FIELD)
	for key: int in _clock_sources.keys():
		if String(_clock_sources.get(key, "")) == PULSE:
			_remove_clock(key, true)
