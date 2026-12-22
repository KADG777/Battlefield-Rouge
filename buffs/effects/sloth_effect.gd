class_name SlothEffect
extends BoonEffect
## Sloth clocks never refresh. Pressure is observed from Health, while extra
## pistol pressure is a separate ledger. Bursts cannot feed other clocks.
const GUN := "sloth_gun_pulse"
const BLADE := "sloth_blade_cleave"
const DASH := "sloth_dash_ripple"
const PULSE := "sloth_pulse_amber"
const MY_SIN := BoonData.Sin.SLOTH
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


## 跨心魔叠律时只响应对应目标心魔系的同型核心（该系有任一核心装备即可）；平时要求本系该型核心已装备。
func _core_active(card_id: String, ctx: Dictionary) -> bool:
	if bool(ctx.get("cross_triggered", false)):
		return int(ctx.get("cross_sin", -1)) == int(MY_SIN) and manager.has_sin_core(int(MY_SIN))
	return manager.has(card_id)


func on_event(event: StringName, ctx: Dictionary) -> void:
	var cross := bool(ctx.get("cross_triggered", false))
	if event != &"hit_after" and not cross:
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
			if ctx.get("kind") == &"gun" and _core_active(GUN, ctx):
				if has_latency(victim):
					(clocks[victim.get_instance_id()] as LatencyStatus).add_shot_pressure(parameter(GUN, "repeat_pressure", 25.0))
				else:
					apply_latency(victim, GUN)
			elif ctx.get("kind") == &"blade" and _core_active(BLADE, ctx):
				if has_latency(victim):
					(clocks[victim.get_instance_id()] as LatencyStatus).detonate(parameter(BLADE, "detonation_multiplier", 1.5))
				else:
					apply_latency(victim, BLADE)
			if not cross:
				_traits.on_event(event, ctx)
		&"hit_before":
			if ctx.get("kind") == &"blade" and int(ctx.get("proc_depth", 0)) == 0 and _blade_boost and not cross:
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
			if _core_active(PULSE, ctx):
				ctx["handled"] = true
				ctx["deferred_landing"] = true
				ctx["cooldown"] = parameter(PULSE, "cooldown", 9.0)
				ctx["vfx_node"] = _launch_pulse_orb(ctx.get("origin", manager.player.global_position + Vector3.UP), ctx.get("direction", -manager.player.global_basis.z), cross)
		&"pulse_unequipped":
			if String(ctx.get("card_id", "")) == PULSE:
				_clear_pulse()
		&"cross_dash":
			if bool(ctx.get("cross_triggered", false)) and _core_active(DASH, ctx):
				_spawn_aura(ctx.get("position", manager.player.global_position))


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
			if victim is Enemy:
				(victim as Enemy).notify_sloth_slow_applied(&"sloth_boon", 0.0)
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
		if victim is Enemy:
			(victim as Enemy).notify_sloth_slow_applied(&"sloth_boon", existing.slow_factor)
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
	if victim is Enemy:
		(victim as Enemy).notify_sloth_slow_applied(&"sloth_boon", clock.slow_factor)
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


func _launch_pulse_orb(origin: Vector3, direction: Vector3, cross := false) -> Node3D:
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
		"cross": cross,
	})
	return orb_node


func _build_amber_orb_vfx(origin: Vector3) -> Node3D:
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var seed_val := fmod(absf(origin.x * 3.7 + origin.z * 4.1), 19.0)
	var root := Node3D.new()
	root.name = "SlothAmberOrb"

	# Faceted dark-amber obsidian resin crystal core.
	var core := MeshInstance3D.new()
	core.mesh = BoonVfxStyle.faceted_crystal_mesh(0.24, 0.64, 8, true, 0.48)
	var core_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_CRYSTAL_PROJ, {
		"time_offset": seed_val,
		"obsidian_color": Color(0.06, 0.03, 0.008, 1.0),
		"vein_color": BoonPalette.COLORS[0],
		"rim_color": Color(1.0, 0.95, 0.72, 1.0),
		"vein_scale": 6.2,
		"vein_width": 0.38,
		"emission_strength": 2.6 if not is_prism else 3.5,
		"roughness_val": 0.12,
	})
	core.material_override = core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)

	# Refractive amber stasis aura shell around the flying crystal.
	var aura := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.42
	sphere.height = 0.84
	sphere.radial_segments = 18
	sphere.rings = 10
	aura.mesh = sphere
	aura.material_override = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SLOTH_STASIS, {
		"progress": 0.65,
		"fade": 0.92,
		"mode_dome": 1.0,
		"time_offset": seed_val,
		"amber_deep": Color(0.28, 0.12, 0.015, 1.0),
		"amber_gold": BoonPalette.COLORS[0],
		"glint_color": Color(1.0, 0.94, 0.72, 1.0),
		"intensity": 1.35 if not is_prism else 1.75,
	})
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(aura)

	# 4 delicate orbiting golden astrolabe shard needles.
	for i in 4:
		var ang := float(i) * PI * 0.5
		var needle := MeshInstance3D.new()
		needle.mesh = BoonVfxStyle.faceted_crystal_mesh(0.042, 0.34, 4, false, 0.35)
		needle.material_override = core_mat
		needle.position = Vector3(cos(ang) * 0.36, 0.0, sin(ang) * 0.36)
		needle.rotation = Vector3(0.35 * (1.0 if i % 2 == 0 else -1.0), -ang, 0.25)
		needle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(needle)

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
			_open_pulse_field(impact, bool(orb.get("cross", false)))
		else:
			orb.position = next_pos
			if is_instance_valid(orb.node):
				orb.node.global_position = next_pos
				orb.node.rotate_y(delta * 5.0)
				orb.node.rotate_x(delta * 3.0)


func _open_pulse_field(impact: Vector3, cross := false) -> void:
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
		"cross": cross,
	}
	pulse_fields.append(entry)
	_apply_pulse_field_tick(entry)


func _build_amber_field_vfx(center: Vector3, radius: float) -> Node3D:
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var seed_val := fmod(absf(center.x * 2.7 + center.z * 6.3), 21.0)
	var root := Node3D.new()
	root.name = "SlothAmberField"

	# Refractive amber stasis dome with grazing hexagonal crystal lattice & astrolabe clock band.
	var dome := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 1.85
	sphere.radial_segments = 36
	sphere.rings = 18
	var dome_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SLOTH_STASIS, {
		"progress": 0.5,
		"fade": 1.0,
		"mode_dome": 1.0,
		"time_offset": seed_val,
		"amber_deep": Color(0.28, 0.12, 0.015, 1.0),
		"amber_gold": BoonPalette.COLORS[0],
		"glint_color": Color(1.0, 0.94, 0.74, 1.0),
		"intensity": 1.18 if not is_prism else 1.50,
	})
	dome.mesh = sphere
	dome.material_override = dome_mat
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(dome)

	# Ground-hugging chrono-dial refraction membrane (replaces thick yellow TorusMesh).
	var ring := MeshInstance3D.new()
	ring.mesh = BoonVfxStyle.ground_quad(radius * 1.38)
	var ring_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SLOTH_STASIS, {
		"progress": 0.88,
		"fade": 0.92,
		"mode_dome": 0.0,
		"time_offset": seed_val + 1.4,
		"amber_deep": Color(0.26, 0.11, 0.015, 1.0),
		"amber_gold": BoonPalette.COLORS[0],
		"glint_color": Color(1.0, 0.95, 0.76, 1.0),
		"intensity": 1.25 if not is_prism else 1.58,
	})
	ring.material_override = ring_mat
	ring.position.y = 0.035
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)

	# Low-DrawCall single MultiMesh suspended golden crystal dust motes inside the 3A stasis dome.
	var motes_mmi := MultiMeshInstance3D.new()
	motes_mmi.name = "SlothStasisGoldDust"
	motes_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var mote_count := 18
	mm.instance_count = mote_count
	mm.mesh = BoonVfxStyle.faceted_crystal_mesh(0.022, 0.055, 4, true, 0.20)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(seed_val * 997.0 + radius * 73.0)) + 11
	for i in mote_count:
		var ang := TAU * float(i) / float(mote_count) + rng.randf_range(-0.22, 0.22)
		var dist := radius * sqrt(rng.randf_range(0.08, 0.86))
		var h := rng.randf_range(0.22, maxf(0.55, radius * 0.72))
		var s := rng.randf_range(0.65, 1.35)
		var b := Basis.from_euler(Vector3(rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU), 0.0))
		mm.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * s), Vector3(cos(ang) * dist, h, sin(ang) * dist)))
		mm.set_instance_custom_data(i, Color(0.18, rng.randf_range(0.0, TAU), 0.15, 0.5))
	motes_mmi.multimesh = mm
	motes_mmi.material_override = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_PARTICLE, {
		"char_color": Color(0.10, 0.055, 0.018, 1.0),
		"outer_color": BoonPalette.COLORS[0],
		"mid_color": Color(1.0, 0.82, 0.34, 1.0),
		"core_color": Color(1.0, 0.98, 0.86, 1.0),
		"hdr_peak": 2.8 if not is_prism else 3.5,
		"stretch_scale": 0.35,
		"soft_distance": 0.12,
	})
	root.add_child(motes_mmi)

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
		if victim is Enemy:
			(victim as Enemy).notify_sloth_slow_applied(&"sloth_boon", minf(move_scale, time_scale))
		var key := victim.get_instance_id()
		if not field.touched.has(key):
			field.touched[key] = true
			apply_latency(victim, PULSE)
			manager.dispatch(&"pulse_hit", {
				"target": victim,
				"position": victim.global_position + Vector3.UP,
				"direction": Vector3.ZERO,
				"dealt": 0.0,
				"cross_triggered": bool(field.get("cross", false)),
				"tag": &"sloth_pulse_amber",
			})


func _tick_pulse_fields(delta: float) -> void:
	for index in range(pulse_fields.size() - 1, -1, -1):
		var field: Dictionary = pulse_fields[index]
		field.remaining = float(field.remaining) - delta
		_apply_pulse_field_tick(field)
		if is_instance_valid(field.node):
			var frac := clampf(float(field.remaining) / maxf(float(field.duration), 0.1), 0.0, 1.0)
			field.node.rotate_y(delta * 0.45)
			var fade_val := minf(1.0, frac * 2.2)
			for child in field.node.get_children():
				if child is MeshInstance3D and child.material_override is ShaderMaterial:
					(child.material_override as ShaderMaterial).set_shader_parameter("fade", fade_val)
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
