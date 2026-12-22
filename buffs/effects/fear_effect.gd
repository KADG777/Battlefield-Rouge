class_name FearEffect
extends BoonEffect
## Fear uses actual body contacts, target-local facets, and the same reflected
## projectile that the blade caught. No status is stored in global groups.

const GUN := "fear_gaze_pierce"
const BLADE := "fear_flash_backstab"
const DASH := "fear_tremor_decoy"
const PULSE := "fear_pulse_shuttle"
const MY_SIN := BoonData.Sin.FEAR
const STATUS_NAME := "PanicFlawStatus"

var _statuses: Dictionary = {}
var _decoys: Array[FearDecoy] = []
var _decoy_targets: Dictionary = {}
var _homing: Array[FearHomingCrystal] = []
var _pulse_shuttles: Array[Dictionary] = []
var _pulse_marks: Dictionary = {}
var _traits: FearTraitsRuntime


func setup(value: BoonManager) -> void:
	super.setup(value)
	_traits = FearTraitsRuntime.new()
	_traits.setup(self)


func tick(delta: float) -> void:
	_traits.tick(delta)
	for i in range(_homing.size() - 1, -1, -1):
		if not is_instance_valid(_homing[i]):
			_homing.remove_at(i)
	for id in _statuses.keys():
		if not is_instance_valid(_statuses[id]):
			_statuses.erase(id)
	_tick_pulse_shuttles(delta)
	_tick_pulse_marks(delta)


## 跨心魔叠律时只响应对应目标心魔系的同型核心（该系有任一核心装备即可）；平时要求本系该型核心已装备。
func _core_active(card_id: String, ctx: Dictionary) -> bool:
	if bool(ctx.get("cross_triggered", false)):
		return int(ctx.get("cross_sin", -1)) == int(MY_SIN) and manager.has_sin_core(int(MY_SIN))
	return manager.has(card_id)


func on_event(event: StringName, context: Dictionary) -> void:
	var cross := bool(context.get("cross_triggered", false))
	if not cross:
		_traits.before_event(event, context)
	match event:
		&"hit_before":
			_before_hit(context)
		&"hit_after":
			_after_hit(context)
		&"dash_started":
			if manager.has(DASH):
				_spawn_decoy(context.get("position", manager.player.global_position))
		&"parry":
			if manager.has(BLADE):
				_home_reflected(context)
		&"clock_struck":
			if manager.has(BLADE):
				manager.feedback(context.get("position", manager.player.global_position), PanicFlawStatus.COLOR, 1.1)
		&"pulse_cast":
			if _core_active(PULSE, context):
				context["handled"] = true
				context["deferred_landing"] = true
				context["cooldown"] = _parameter(PULSE, "cooldown", 7.0)
				context["vfx_node"] = _launch_pulse_shuttle(context.get("origin", manager.player.global_position + Vector3.UP), context.get("direction", -manager.player.global_basis.z), cross)
		&"pulse_unequipped":
			if String(context.get("card_id", "")) == PULSE:
				_clear_pulse()
		&"cross_dash":
			if bool(context.get("cross_triggered", false)) and _core_active(DASH, context):
				_spawn_decoy(context.get("position", manager.player.global_position))
		&"enemy_killed":
			_on_enemy_killed_pulse(context.get("enemy") as Node3D)

	if not cross:
		_traits.on_event(event, context)


func status_for(target: Node3D, create := false) -> PanicFlawStatus:
	if not is_instance_valid(target):
		return null
	var status := target.get_node_or_null(STATUS_NAME) as PanicFlawStatus
	if status == null and create:
		status = PanicFlawStatus.new()
		status.name = STATUS_NAME
		status.actor = target
		status.health = manager.health_of(target)
		target.add_child(status)
		_statuses[target.get_instance_id()] = status
	return status


func apply_panic(target: Node3D, duration := 4.0, permanent := false, count := 1) -> PanicFlawStatus:
	if not manager.is_enemy(target):
		return null
	var status := status_for(target, true)
	status.apply(duration, permanent, count)
	if manager.has(FearTraitsRuntime.EXPOSE):
		status.set_area_modifier(&"fear_exposed", _parameter(FearTraitsRuntime.EXPOSE, "area_multiplier", 1.5))
	return status


func has_panic(target: Node3D) -> bool:
	var status := status_for(target)
	return status != null and status.is_active()


func has_pulse_mark(target: Node) -> bool:
	if not is_instance_valid(target):
		return false
	var entry: Dictionary = _pulse_marks.get(target.get_instance_id(), {})
	return not entry.is_empty() and float(entry.get("remaining", 0.0)) > 0.0


func pulse_mark_crit_bonus(target: Node) -> float:
	if not has_pulse_mark(target):
		return 0.0
	return float(_pulse_marks[target.get_instance_id()].get("bonus", 0.25))


func set_flaw_area_multiplier(target: Node3D, source: StringName, multiplier: float) -> void:
	var status := status_for(target)
	if status != null:
		status.set_area_modifier(source, multiplier)


func _before_hit(context: Dictionary) -> void:
	# Derived attacks may copy a parent context. A facet belongs to this contact,
	# never to the parent hit that caused an explosion or damage-over-time tick.
	var is_detonation: bool = StringName(context.get("tag", &"")) == &"fear_detonation" and bool(context.get("critical", false))
	for key in ["fear_flaw", "fear_flaw_position", "fear_critical", "fear_execution"]:
		context.erase(key)
	if is_detonation:
		context["fear_critical"] = true
	var target := context.get("target") as Node3D
	if not manager.is_enemy(target):
		return
	var status := status_for(target)
	var active := status != null and status.is_active()
	var point: Vector3 = context.get("position", target.global_position + Vector3.UP)
	var direction: Vector3 = context.get("direction", Vector3.ZERO)
	var index := status.contact_index(point, direction, float(context.get("fear_graze", 0.0))) if active else -1
	var hitbox := context.get("hitbox") as Hitbox
	if active and is_instance_valid(hitbox) and hitbox.has_meta("fear_flaw_index"):
		index = int(hitbox.get_meta("fear_flaw_index"))
	var kind: StringName = context.get("kind", &"proc")
	var backstab := _is_backstab(target, context.get("source"))
	var headshot: bool = context.get("body_part", Hitbox.BodyPart.BODY) == Hitbox.BodyPart.HEAD
	var physical_contact := kind in [&"gun", &"blade"] or direction.length_squared() > 0.0001
	var weakpoint := index >= 0 or (physical_contact and (backstab or headshot))
	if has_pulse_mark(target) and weakpoint:
		context["crit_chance_add"] = float(context.get("crit_chance_add", 0.0)) + pulse_mark_crit_bonus(target)
	var critical := active and weakpoint
	critical = critical or (kind == &"blade" and _core_active(BLADE, context) and backstab)
	if not critical:
		return
	var multiplier := 2.6 if kind == &"gun" and _core_active(GUN, context) and index >= 0 else 2.0
	context["damage"] = float(context.get("damage", 0.0)) / maxf(float(context.get("critical_multiplier", 1.0)), 1.0) * multiplier
	context["critical"] = true
	context["critical_multiplier"] = multiplier
	context["body_part"] = Hitbox.BodyPart.BODY
	context["fear_critical"] = true
	context["fear_flaw"] = index
	if index >= 0 and status != null:
		context["fear_flaw_position"] = status.facet_position(index)


func _after_hit(context: Dictionary) -> void:
	if float(context.get("dealt", 0.0)) <= 0.0:
		return
	var target := context.get("target") as Node3D
	if not is_instance_valid(target):
		return
	var status := status_for(target)
	var index := int(context.get("fear_flaw", -1))
	var natural := int(context.get("proc_depth", 0)) == 0
	if bool(context.get("fear_critical", false)):
		var point: Vector3 = context.get("position", target.global_position + Vector3.UP)
		manager.feedback(point, PanicFlawStatus.COLOR, 0.7)
	var fracture_played := false
	if index >= 0 and status != null:
		var point: Vector3 = context.get("fear_flaw_position", status.facet_position(index))
		var broke := status.break_facet(index, context.get("kind") == &"gun" and manager.has(GUN) and not status.health.is_dead())
		if broke or bool(context.get("killed", false)):
			var fracture := context.duplicate()
			fracture["position"] = point
			manager.dispatch(&"fear_flaw_broken", fracture)
			fracture_played = bool(fracture.get("fear_flaw_audio_managed",false))
	if bool(context.get("fear_critical", false)):
		var point: Vector3 = context.get("position", target.global_position + Vector3.UP)
		FearCriticalFeedback.spawn(manager.player.get_parent(), point, float(context.dealt), not fracture_played)
	if natural and context.get("kind") == &"gun" and _core_active(GUN, context) and manager.is_enemy(target):
		apply_panic(target, _parameter(GUN, "panic_duration", 4.0))


func _spawn_decoy(point: Vector3) -> void:
	var decoy := FearDecoy.new()
	decoy.lifetime = _parameter(DASH, "decoy_duration", 2.0)
	decoy.pose_source = manager.player.get_node_or_null("ShadowBody") as Node3D
	manager.player.get_parent().add_child(decoy)
	decoy.global_position = point
	if decoy.pose_source == null:
		decoy.global_basis = manager.player.global_basis
	_decoys.append(decoy)
	decoy.burst.connect(_decoy_burst.bind(decoy))
	for enemy in manager.targets_in_radius(point, _parameter(DASH, "aggro_radius", 16.0)):
		if not "target" in enemy:
			continue
		var id := enemy.get_instance_id()
		if not _decoy_targets.has(id):
			_decoy_targets[id] = {"enemy": weakref(enemy), "target": weakref(enemy.target) if is_instance_valid(enemy.target) else null}
		enemy.target = decoy


func _decoy_burst(point: Vector3, decoy: FearDecoy) -> void:
	_restore_decoy_targets(decoy)
	_decoys.erase(decoy)
	for enemy in manager.targets_in_radius(point, _parameter(DASH, "panic_radius", 6.0)):
		apply_panic(enemy, _parameter(DASH, "panic_duration", 4.0))
	manager.feedback(point + Vector3.UP, PanicFlawStatus.COLOR, _parameter(DASH, "panic_radius", 6.0))
	manager.dispatch(&"fear_decoy_burst", {"position": point + Vector3.UP, "proc_depth": 1, "tag": &"fear_decoy"})


func _restore_decoy_targets(decoy: FearDecoy) -> void:
	for id in _decoy_targets.keys():
		var record: Dictionary = _decoy_targets[id]
		var enemy: Node = record.enemy.get_ref()
		if not is_instance_valid(enemy):
			_decoy_targets.erase(id)
			continue
		if enemy.target == decoy:
			var original: Node = record.target.get_ref() if record.target != null else null
			enemy.target = original if is_instance_valid(original) else manager.player
			_decoy_targets.erase(id)


func _home_reflected(context: Dictionary) -> void:
	var projectile := context.get("projectile") as Projectile
	if projectile == null:
		return
	var target := _nearest_flaw(projectile.global_position)
	var steering := FearHomingCrystal.new()
	steering.target = target
	if target != null:
		steering.target_position = _target_flaw_position.bind(target)
	steering.impact_callback = _detonate_flaws
	projectile.add_child(steering)
	_homing.append(steering)
	projectile.max_distance = 150.0


func _nearest_flaw(point: Vector3) -> Node3D:
	var result: Node3D
	var distance := INF
	for enemy in manager.enemies():
		var status := status_for(enemy)
		if status == null or not status.is_active() or status.facet_count() == 0:
			continue
		var next := point.distance_squared_to(enemy.global_position)
		if next < distance:
			distance = next
			result = enemy
	return result


func _target_flaw_position(target: Node3D) -> Vector3:
	var status := status_for(target)
	if status != null:
		for i in status.facets.size():
			if is_instance_valid(status.facets[i]):
				return status.facet_position(i)
	return target.global_position + Vector3.UP


func _detonate_flaws(victim: Node, _point: Vector3) -> void:
	if manager.is_enemy(victim):
		detonate_all_flaws({"tag": &"fear_parry_detonation", "proc_depth": 1})


func detonate_all_flaws(context: Dictionary = {}) -> void:
	# Snapshot protects iteration from kills removing actors and from a later
	# secondary boon adding facets while this detonation is resolving.
	var pending: Array[Dictionary] = []
	for enemy in manager.enemies():
		var status := status_for(enemy)
		if status != null and status.is_active():
			for i in status.facets.size():
				if is_instance_valid(status.facets[i]):
					pending.append({"target": enemy, "index": i, "point": status.facet_position(i)})
	for entry in pending:
		var target := entry.target as Node3D
		if not manager.is_enemy(target):
			continue
		var hit := context.duplicate()
		hit.merge({"kind": &"proc", "tag": &"fear_detonation", "proc_depth": 1}, false)
		hit.merge({"position": entry.point, "fear_flaw": entry.index, "critical": true, "fear_critical": true, "critical_multiplier": 1.0, "damage_scaled": false}, true)
		manager.apply_damage(target, _parameter(BLADE, "detonation_damage", 35.0), hit)


func _is_backstab(target: Node3D, source: Node) -> bool:
	if not source is Node3D:
		return false
	var toward := (source as Node3D).global_position - target.global_position
	toward.y = 0.0
	return toward.length_squared() > 0.0001 and toward.normalized().dot(target.global_basis.z.normalized()) > 0.5


func _parameter(id: String, key: String, fallback: float) -> float:
	return manager.scaled_parameter(id, key, fallback)


func cleanup() -> void:
	_clear_pulse()
	if _traits != null:
		_traits.cleanup()
		_traits.fear = null
		_traits.manager = null
		_traits = null
	for steering in _homing:
		if is_instance_valid(steering):
			steering.impact_callback = Callable()
			steering.queue_free()
	_homing.clear()
	for decoy in _decoys:
		if is_instance_valid(decoy):
			_restore_decoy_targets(decoy)
			decoy.cancel()
	_decoys.clear()
	_decoy_targets.clear()
	for status in _statuses.values():
		if is_instance_valid(status):
			status.clear()
			status.queue_free()
	_statuses.clear()


func _launch_pulse_shuttle(origin: Vector3, direction: Vector3, cross := false) -> Node3D:
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	var max_range := _parameter(PULSE, "homing_range", 28.0)
	var cone_cos := cos(deg_to_rad(_parameter(PULSE, "homing_cone_deg", 24.0)))
	var target := _pick_shuttle_target(origin, dir, max_range, cone_cos)
	var node := _build_shuttle_vfx(origin, dir)
	_pulse_shuttles.append({
		"position": origin,
		"direction": dir,
		"speed": _parameter(PULSE, "speed", 42.0),
		"traveled": 0.0,
		"max_distance": max_range + 8.0,
		"damage": _parameter(PULSE, "damage", 45.0),
		"mark_duration": _parameter(PULSE, "mark_duration", 6.0),
		"target": weakref(target) if target != null else null,
		"node": node,
		"cross": cross,
	})
	return node


func _pick_shuttle_target(origin: Vector3, direction: Vector3, max_range: float, cone_cos: float) -> Node3D:
	var best: Node3D = null
	var best_score := -INF
	for enemy: Node3D in manager.enemies():
		if not manager.is_enemy(enemy):
			continue
		var h := manager.health_of(enemy)
		if h == null or h.is_dead():
			continue
		var aim_pos := enemy.global_position + Vector3.UP
		var offset := aim_pos - origin
		var dist := offset.length()
		if dist <= 0.01 or dist > max_range:
			continue
		var alignment := (offset / dist).dot(direction)
		if alignment < cone_cos:
			continue
		if not manager.line_clear(origin, aim_pos):
			continue
		var score := alignment * 2.0 - dist / max_range
		if score > best_score:
			best_score = score
			best = enemy
	return best


func _build_shuttle_vfx(origin: Vector3, direction: Vector3) -> Node3D:
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var seed_val := fmod(absf(origin.x * 4.3 + origin.z * 2.9), 20.0)
	var root := Node3D.new()
	root.name = "FearPulseShuttle"

	# Razor-faceted dark-violet obsidian prism lance.
	var spear := MeshInstance3D.new()
	spear.mesh = BoonVfxStyle.faceted_crystal_mesh(0.16, 1.18, 6, false, 0.26)
	var mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_CRYSTAL_PROJ, {
		"time_offset": seed_val,
		"obsidian_color": Color(0.025, 0.008, 0.045, 1.0),
		"vein_color": PanicFlawStatus.COLOR,
		"rim_color": Color(0.92, 0.78, 1.0, 1.0),
		"vein_scale": 6.4,
		"vein_width": 0.34,
		"emission_strength": 2.8 if not is_prism else 3.8,
		"roughness_val": 0.12,
	})
	spear.material_override = mat
	spear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(spear)

	# 3 canted satellite obsidian shards forming a sharp arrowhead collar.
	for i in 3:
		var ang := float(i) * TAU / 3.0 + 0.4
		var wing := MeshInstance3D.new()
		wing.mesh = BoonVfxStyle.faceted_crystal_mesh(0.055, 0.56, 4, false, 0.28)
		wing.material_override = mat
		wing.position = Vector3(cos(ang) * 0.21, sin(ang) * 0.21, 0.18)
		wing.rotation = Vector3(sin(ang) * -0.18, cos(ang) * 0.18, ang)
		wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(wing)

	# Shadow-rift haunting violet wake ribbon (razor-sharp silhouette, zero plastic sphere).
	var wake := BoonVfxStyle.build_wake_ribbon(1.85, 0.30, PanicFlawStatus.COLOR, 2.4 if not is_prism else 3.0)
	wake.position = Vector3(0.0, 0.0, 0.22)
	root.add_child(wake)

	manager.player.get_parent().add_child(root)
	root.global_position = origin
	if direction.length_squared() > 0.0001 and absf(direction.dot(Vector3.UP)) < 0.98:
		root.look_at(origin + direction, Vector3.UP)
	return root


func _tick_pulse_shuttles(delta: float) -> void:
	if _pulse_shuttles.is_empty():
		return
	var space := manager.player.get_world_3d().direct_space_state
	for index in range(_pulse_shuttles.size() - 1, -1, -1):
		var shuttle: Dictionary = _pulse_shuttles[index]
		var target_ref = shuttle.target
		var locked_target: Node3D = target_ref.get_ref() as Node3D if target_ref != null else null
		if is_instance_valid(locked_target):
			var th := manager.health_of(locked_target)
			if th == null or th.is_dead():
				locked_target = null
		if locked_target != null:
			var desired := (locked_target.global_position + Vector3.UP - (shuttle.position as Vector3)).normalized()
			shuttle.direction = (shuttle.direction as Vector3).lerp(desired, minf(1.0, delta * 16.0)).normalized()
		var prev_pos: Vector3 = shuttle.position
		var step := float(shuttle.speed) * delta
		var next_pos: Vector3 = prev_pos + (shuttle.direction as Vector3) * step
		var hit_enemy: Node3D = null
		var hit_point := next_pos
		var hit_world := false
		if locked_target != null and (locked_target.global_position + Vector3.UP).distance_to(next_pos) <= 1.15:
			hit_enemy = locked_target
			hit_point = locked_target.global_position + Vector3.UP
		else:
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
				if collider is Hitbox:
					var owner_node := collider.get_parent() as Node3D
					if owner_node != manager.player and manager.is_enemy(owner_node):
						hit_enemy = owner_node
						hit_point = hit.position
				else:
					hit_world = true
					hit_point = hit.position
				break
		if hit_enemy == null and not hit_world:
			for enemy: Node3D in manager.enemies():
				if not manager.is_enemy(enemy):
					continue
				var eh := manager.health_of(enemy)
				if eh != null and not eh.is_dead() and (enemy.global_position + Vector3.UP).distance_to(next_pos) <= 0.9:
					hit_enemy = enemy
					hit_point = enemy.global_position + Vector3.UP
					break
		shuttle.traveled = float(shuttle.traveled) + step
		if hit_enemy != null:
			_apply_pulse_mark(hit_enemy, float(shuttle.mark_duration))
			apply_panic(hit_enemy, float(shuttle.mark_duration))
			manager.apply_damage(hit_enemy, float(shuttle.damage), {
				"kind": &"pulse",
				"tag": &"fear_pulse",
				"position": hit_point,
				"direction": shuttle.direction,
				"proc_depth": 0,
				"cross_triggered": bool(shuttle.get("cross", false)),
			})
			manager.feedback(hit_point, PanicFlawStatus.COLOR, 0.85)
			manager.notify_pulse_landed(hit_point)
			if is_instance_valid(shuttle.node):
				shuttle.node.queue_free()
			_pulse_shuttles.remove_at(index)
		elif hit_world or float(shuttle.traveled) >= float(shuttle.max_distance):
			manager.feedback(hit_point, PanicFlawStatus.COLOR, 0.45)
			manager.notify_pulse_landed(hit_point)
			if is_instance_valid(shuttle.node):
				shuttle.node.queue_free()
			_pulse_shuttles.remove_at(index)
		else:
			shuttle.position = next_pos
			if is_instance_valid(shuttle.node):
				shuttle.node.global_position = next_pos
				var dir: Vector3 = shuttle.direction
				if dir.length_squared() > 0.0001 and absf(dir.dot(Vector3.UP)) < 0.98:
					shuttle.node.look_at(next_pos + dir, Vector3.UP)


func _apply_pulse_mark(target: Node3D, duration: float) -> void:
	if not is_instance_valid(target):
		return
	var id := target.get_instance_id()
	var existing: Dictionary = _pulse_marks.get(id, {})
	var marker: Node3D = existing.get("marker") as Node3D if not existing.is_empty() else null
	if not is_instance_valid(marker):
		marker = _build_mark_vfx(target)
	_pulse_marks[id] = {
		"enemy": weakref(target),
		"remaining": duration,
		"bonus": _parameter(PULSE, "weakpoint_crit_bonus", 0.25),
		"marker": marker,
	}


func _build_mark_vfx(target: Node3D) -> Node3D:
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var root := Node3D.new()
	root.name = "FearPulseMark"
	var shard_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_CRYSTAL_PROJ, {
		"obsidian_color": Color(0.025, 0.008, 0.048, 1.0),
		"vein_color": PanicFlawStatus.COLOR,
		"rim_color": Color(0.95, 0.82, 1.0, 1.0),
		"vein_scale": 6.0,
		"vein_width": 0.34,
		"emission_strength": 2.6 if not is_prism else 3.6,
		"roughness_val": 0.12,
	})
	# 3 orbiting razor-faceted obsidian eye-crown fangs instead of a flat plastic donut.
	for i in 3:
		var ang := float(i) * TAU / 3.0
		var fang := MeshInstance3D.new()
		fang.mesh = BoonVfxStyle.faceted_crystal_mesh(0.072, 0.36, 5, true, 0.30)
		fang.material_override = shard_mat
		fang.position = Vector3(cos(ang) * 0.34, 0.05, sin(ang) * 0.34)
		fang.rotation = Vector3(sin(ang) * -0.45, -ang, cos(ang) * 0.45)
		fang.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(fang)
	# Fine refractive runic reticle disc hovering beneath the shards.
	var halo := MeshInstance3D.new()
	halo.mesh = BoonVfxStyle.ground_quad(0.46)
	halo.material_override = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_DUAL_VORTEX, {
		"progress": 0.25,
		"fade": 0.92,
		"mode_pillar": 0.0,
		"color_a": PanicFlawStatus.COLOR,
		"color_b": Color(0.92, 0.72, 1.0, 1.0),
		"intensity": 1.35 if not is_prism else 1.75,
	})
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(halo)
	target.add_child(root)
	root.position = Vector3(0.0, 2.38, 0.0)
	return root


func _tick_pulse_marks(delta: float) -> void:
	for id: int in _pulse_marks.keys():
		var entry: Dictionary = _pulse_marks[id]
		var enemy: Node3D = entry.enemy.get_ref() as Node3D if entry.enemy != null else null
		entry.remaining = float(entry.remaining) - delta
		var dead := not is_instance_valid(enemy) or (manager.health_of(enemy) != null and manager.health_of(enemy).is_dead())
		if dead or float(entry.remaining) <= 0.0:
			if is_instance_valid(entry.marker):
				entry.marker.queue_free()
			_pulse_marks.erase(id)
		elif is_instance_valid(entry.marker):
			entry.marker.rotate_y(delta * 3.8)


func _on_enemy_killed_pulse(victim: Node3D) -> void:
	if not is_instance_valid(victim):
		return
	var id := victim.get_instance_id()
	if not _pulse_marks.has(id):
		return
	var entry: Dictionary = _pulse_marks[id]
	if is_instance_valid(entry.marker):
		entry.marker.queue_free()
	_pulse_marks.erase(id)
	if manager.has(PULSE):
		manager.refund_pulse_cooldown(_parameter(PULSE, "kill_cooldown_refund", 0.5))
		manager.feedback(victim.global_position + Vector3.UP, PanicFlawStatus.COLOR, 0.9)


func _clear_pulse() -> void:
	for shuttle: Dictionary in _pulse_shuttles:
		if is_instance_valid(shuttle.node):
			shuttle.node.queue_free()
	_pulse_shuttles.clear()
	for entry: Dictionary in _pulse_marks.values():
		if is_instance_valid(entry.marker):
			entry.marker.queue_free()
	_pulse_marks.clear()
