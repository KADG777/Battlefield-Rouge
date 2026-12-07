class_name WrathBoons
extends BoonEffect
## Actual body impulses and swept projectiles implement the spatial Wrath kit.
const COLOR := Color(0.95, 0.16, 0.1)
const GUN := "wrath_gun_cannon"
const BLADE := "wrath_blade_sweep"
const DASH := "wrath_dash_ram"
const PULSE := "wrath_pulse_shrapnel"
const BASE_FORCE := 8.0
const SLAM_DAMAGE := 60.0
const SLAM_RADIUS := 3.0
var _spite: Dictionary = {}
var _dash_active := false
var _dash_previous := Vector3.ZERO
var _dash_hits: Dictionary = {}
var _pulse_bombs: Array[Dictionary] = []
var _pulse_embers: Array[Node3D] = []
var _pulse_vfx: Array[Dictionary] = []
var traits: WrathTraits
var _slam_fallback: AudioStreamPlayer3D

func setup(value: BoonManager) -> void:
	super.setup(value)
	traits = WrathTraits.new(self)

func on_event(event: StringName, ctx: Dictionary) -> void:
	traits.on_event(event, ctx)
	match event:
		&"shoot_before":
			if manager.has(GUN):
				ctx.cancel_primary = true
		&"shoot_fired":
			if manager.has(GUN):
				WrathProjectile.launch(manager, ctx)
		&"hit_after":
			if float(ctx.get("dealt", 0.0)) <= 0.0 or int(ctx.get("proc_depth", 0)) != 0:
				return
			if (ctx.kind == &"gun" and manager.has(GUN)) or (ctx.kind == &"blade" and manager.has(BLADE)):
				if ctx.kind == &"blade":
					ctx.skip_impact = true
				var source_boon := GUN if ctx.kind == &"gun" else BLADE
				var knock_ctx := ctx.duplicate()
				knock_ctx["source_boon"] = source_boon
				var strength := _parameter(GUN, "knock_strength", 2.5) if ctx.kind == &"gun" else _parameter(BLADE, "knock_strength", 3.0)
				knock(ctx.target, ctx.direction, strength, knock_ctx)
		&"blade_struck":
			if manager.has(BLADE):
				_sweep_feedback(ctx.position, ctx.direction)
		&"dash_started":
			if manager.has(DASH):
				_dash_active = true
				_dash_previous = ctx.position
				_dash_hits.clear()
				manager.set_modifier(&"wrath_dash_armor", {Stats.ARMOR: {"add": 1.0}}, ctx.duration)
		&"dash_finished":
			if _dash_active:
				_dash_collision(ctx.position)
				_dash_active = false
				manager.remove_modifier(&"wrath_dash_armor")
		&"pulse_cast":
			if manager.has(PULSE):
				ctx["handled"] = true
				ctx["deferred_landing"] = true
				ctx["cooldown"] = _parameter(PULSE, "cooldown", 8.0)
				ctx["vfx_node"] = _launch_pulse_bomb(ctx.get("origin", manager.player.global_position + Vector3.UP), ctx.get("direction", -manager.player.global_basis.z))
		&"pulse_unequipped":
			if String(ctx.get("card_id", "")) == PULSE:
				_clear_pulse()

func tick(delta: float) -> void:
	traits.tick(delta)
	if _dash_active:
		_dash_collision(manager.player.global_position)
	for id in _spite.keys():
		if not is_instance_valid(_spite[id]):
			_spite.erase(id)
		else:
			_spite[id].legendary = manager.has(WrathTraits.LEGENDARY)
	_tick_pulse_bombs(delta)
	_tick_pulse_vfx(delta)
	_pulse_embers = _pulse_embers.filter(func(node): return is_instance_valid(node))

func has_spite(enemy: Node) -> bool:
	return is_instance_valid(enemy) and _spite.has(enemy.get_instance_id()) and is_instance_valid(_spite[enemy.get_instance_id()]) and _spite[enemy.get_instance_id()].is_active()

func knock(enemy: Node, direction: Vector3, strength: float, context: Dictionary = {}) -> void:
	if not enemy is CharacterBody3D or not enemy.has_method("apply_impact") or not manager.is_enemy(enemy):
		return
	var health := manager.health_of(enemy)
	if health == null or health.is_dead() or int(context.get("proc_depth", 0)) >= 4:
		return
	var id := enemy.get_instance_id()
	var status: SpiteStatus
	if _spite.has(id) and is_instance_valid(_spite[id]):
		status = _spite[id]
	else:
		status = SpiteStatus.new()
		status.name = "SpiteStatus"
		enemy.add_child(status)
		status.slammed.connect(_wall_slam)
		_spite[id] = status
	var force := BASE_FORCE * maxf(strength, 1.0)
	if "is_boss" in enemy and enemy.is_boss:
		force *= traits.elite_force_scale()
	var ctx := context.duplicate()
	ctx.proc_depth = int(context.get("proc_depth", 0)) + 1
	status.legendary = manager.has(WrathTraits.LEGENDARY)
	status.arm(enemy, direction, force, 0.9, ctx)
	manager.feedback(enemy.global_position + Vector3.UP, COLOR, 0.3)

## Used by dual boons: find the nearest reachable horizontal wall, excluding
## floors/ceilings. Without one, push away from the player using a real impulse.
func knock_toward_wall(enemy: Node, strength: float, context: Dictionary = {}) -> void:
	if not enemy is Node3D:
		return
	var origin: Vector3 = enemy.global_position + Vector3.UP
	var best := INF
	var direction := Vector3.ZERO
	var space: PhysicsDirectSpaceState3D = enemy.get_world_3d().direct_space_state
	for index in 16:
		var ray := Vector3(sin(index * TAU / 16.0), 0.0, cos(index * TAU / 16.0))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + ray * 14.0, CollisionLayers.WORLD))
		if not hit.is_empty() and absf(hit.normal.y) < 0.5:
			var distance: float = origin.distance_to(hit.position)
			if distance < best:
				best = distance
				direction = ray
	if direction == Vector3.ZERO:
		direction = context.get("direction", enemy.global_position - manager.player.global_position)
		direction.y = 0.0
		if direction.length_squared() < 0.001:
			direction = Vector3.FORWARD
	knock(enemy, direction.normalized(), strength, context)

func _wall_slam(ctx: Dictionary) -> void:
	var enemy: Node3D = ctx.target
	if not is_instance_valid(enemy):
		return
	var source_boon := String(ctx.get("source_boon", ""))
	if source_boon.is_empty():
		var kind_name := StringName(ctx.get("kind", &""))
		if kind_name == &"gun":
			source_boon = GUN
		elif kind_name == &"blade":
			source_boon = BLADE
		elif kind_name == &"dash":
			source_boon = DASH
	var base_slam := _parameter(source_boon, "slam_damage", SLAM_DAMAGE) if not source_boon.is_empty() else SLAM_DAMAGE
	var damage := base_slam * traits.damage_multiplier()
	var depth := int(ctx.get("proc_depth", 1))
	var point: Vector3 = ctx.position
	var origin := enemy.global_position + Vector3.UP
	ctx.damage = damage
	ctx.proc_depth = depth
	traits.before_slam(ctx)
	# The target itself receives a full body hit; nearby unique Health owners
	# are resolved through the same wall-aware query as other boons.
	manager.apply_damage(enemy, damage, {"tag": &"wrath_slam", "proc_depth": depth})
	for other in manager.targets_in_radius(origin, SLAM_RADIUS):
		if other != enemy:
			var pair := traits.full_pair_damage(ctx, other)
			manager.apply_damage(other, damage if pair else damage * 0.5, {"tag": &"wrath_slam", "proc_depth": depth})
			if pair and not manager.health_of(other).is_dead():
				manager.set_status(other, &"wrath_chain", 0.8, 1.0, 1.0, true)
	if not manager.health_of(enemy).is_dead():
		manager.set_status(enemy, &"wrath_slam", 0.8, 1.0, 1.0, true)
	# A blade knock into a real wall produces its distinct second eruption.
	if ctx.get("kind", &"") == &"blade" and not ctx.get("rupture", false):
		manager.aoe(origin, 3.6, _parameter(BLADE, "blast_damage", 30.0), {"tag": &"wrath_blade_blast", "proc_depth": depth + 1})
	manager.feedback(origin, COLOR, 1.0)
	for index in 3:
		var offset := Vector3(cos(index * TAU / 3.0), 0.5, sin(index * TAU / 3.0))
		manager.feedback(point + offset * 0.5, COLOR.lightened(0.15), 0.12)
	var collider: Node = ctx.get("collider")
	var wall_impact: bool = is_instance_valid(collider) and collider is CollisionObject3D and (collider.collision_layer & CollisionLayers.WORLD) != 0
	ctx.merge({"damage": damage, "proc_depth": depth, "wall_broken": false, "wall_impact": wall_impact}, true)
	traits.after_slam(ctx)
	manager.dispatch(&"wall_slam", ctx)
	# Event consumers mark this same context only after effects have finished.
	_play_slam_fallback.call_deferred(ctx)

func _dash_collision(position: Vector3) -> void:
	var from := _dash_previous + Vector3.UP
	var to := position + Vector3.UP
	var length := from.distance_to(to)
	for enemy in manager.targets_in_radius((from + to) * 0.5, length * 0.5 + 1.5):
		var id := enemy.get_instance_id()
		if _dash_hits.has(id):
			continue
		var point := enemy.global_position + Vector3.UP
		var near := Geometry3D.get_closest_point_to_segment(point, from, to)
		if point.distance_to(near) <= 1.3:
			_dash_hits[id] = true
			knock_toward_wall(enemy, _parameter(DASH, "knock_strength", 3.0), {"kind": &"dash", "source_boon": DASH, "proc_depth": 0, "direction": to - from})
	_dash_previous = position

func _sweep_feedback(origin: Vector3, forward: Vector3) -> void:
	for index in 7:
		var direction := forward.rotated(Vector3.UP, lerpf(-0.9, 0.9, index / 6.0))
		manager.feedback(origin + direction * 1.1, COLOR, 0.09)

func _play_slam_fallback(ctx: Dictionary) -> void:
	if bool(ctx.get("wrath_wall_audio_managed", false)) or not is_instance_valid(manager):
		return
	if not manager.is_inside_tree() or manager.is_queued_for_deletion() or manager.get_tree().paused:
		return
	if not is_instance_valid(manager.player) or manager.player.is_queued_for_deletion() or not manager.player.is_inside_tree():
		return
	if not is_instance_valid(manager.health) or manager.health.is_dead() or manager.effect_for(get_script()) != self:
		return
	# Legacy combat benches have no RealmAudioDirector. Keep one bounded voice.
	if not is_instance_valid(_slam_fallback):
		_slam_fallback = AudioStreamPlayer3D.new()
		_slam_fallback.name = "WrathWallFallback"
		_slam_fallback.process_mode = Node.PROCESS_MODE_PAUSABLE
		_slam_fallback.stream = ProceduralAudio.generate("clock_break")
		_slam_fallback.volume_db = -8.0
		manager.player.get_parent().add_child(_slam_fallback)
	_slam_fallback.global_position = ctx.position
	_slam_fallback.play()

func cleanup() -> void:
	_clear_pulse()
	if is_instance_valid(_slam_fallback):
		_slam_fallback.stop()
		_slam_fallback.queue_free()
	if traits != null:
		traits.cleanup()
	_dash_active = false
	manager.remove_modifier(&"wrath_dash_armor")
	for status in _spite.values():
		if is_instance_valid(status):
			status.cancel()
			status.queue_free()
	_spite.clear()


func _parameter(id: String, key: String, fallback: float) -> float:
	return manager.scaled_parameter(id, key, fallback)


func _launch_pulse_bomb(origin: Vector3, direction: Vector3) -> Node3D:
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	var launch_speed := _parameter(PULSE, "launch_speed", 17.0)
	var launch_up := _parameter(PULSE, "launch_up", 4.2)
	var velocity := dir * launch_speed + Vector3.UP * launch_up
	var node := _build_pulse_bomb_vfx(origin)
	_pulse_bombs.append({
		"position": origin,
		"velocity": velocity,
		"gravity": _parameter(PULSE, "gravity", 16.0),
		"remaining": 2.2,
		"damage": _parameter(PULSE, "damage", 70.0),
		"blast_radius": _parameter(PULSE, "blast_radius", 5.0),
		"shield_multiplier": _parameter(PULSE, "shield_multiplier", 1.5),
		"knock_strength": _parameter(PULSE, "knock_strength", 3.5),
		"ember_count": int(_parameter(PULSE, "ember_count", 4.0)),
		"node": node,
	})
	return node


func _build_pulse_bomb_vfx(origin: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "WrathPulseShrapnel"
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.45, 0.14, 1.0)
	mat.emission_enabled = true
	mat.emission = COLOR
	mat.emission_energy_multiplier = 3.0
	sphere.material = mat
	core.mesh = sphere
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	for i in 4:
		var fin := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(0.14, 0.34, 0.14)
		var fmat := StandardMaterial3D.new()
		fmat.albedo_color = Color(0.14, 0.03, 0.02)
		fmat.emission_enabled = true
		fmat.emission = Color(1.0, 0.32, 0.08)
		fmat.emission_energy_multiplier = 2.0
		prism.material = fmat
		fin.mesh = prism
		var angle := float(i) * PI * 0.5
		fin.position = Vector3(cos(angle) * 0.24, 0.0, sin(angle) * 0.24)
		fin.rotation = Vector3(0.3, angle, 0.5)
		fin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(fin)
	manager.player.get_parent().add_child(root)
	root.global_position = origin
	return root


func _tick_pulse_bombs(delta: float) -> void:
	if _pulse_bombs.is_empty():
		return
	var space := manager.player.get_world_3d().direct_space_state
	for index in range(_pulse_bombs.size() - 1, -1, -1):
		var bomb: Dictionary = _pulse_bombs[index]
		var prev_pos: Vector3 = bomb.position
		var vel: Vector3 = bomb.velocity
		vel.y -= float(bomb.gravity) * delta
		bomb.velocity = vel
		var next_pos: Vector3 = prev_pos + vel * delta
		bomb.remaining = float(bomb.remaining) - delta
		var impact := next_pos
		var exploded := false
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
			exploded = true
			break
		if not exploded:
			for enemy: Node3D in manager.enemies():
				if not manager.is_enemy(enemy):
					continue
				var eh := manager.health_of(enemy)
				if eh != null and not eh.is_dead() and (enemy.global_position + Vector3.UP).distance_to(next_pos) <= 0.95:
					impact = enemy.global_position + Vector3.UP * 0.5
					exploded = true
					break
		if exploded or float(bomb.remaining) <= 0.0:
			if is_instance_valid(bomb.node):
				bomb.node.queue_free()
			_pulse_bombs.remove_at(index)
			_detonate_pulse_bomb(bomb, impact)
		else:
			bomb.position = next_pos
			if is_instance_valid(bomb.node):
				bomb.node.global_position = next_pos
				bomb.node.rotate_x(delta * 7.5)
				bomb.node.rotate_y(delta * 5.2)


func _detonate_pulse_bomb(bomb: Dictionary, impact: Vector3) -> void:
	manager.notify_pulse_landed(impact)
	var radius := float(bomb.blast_radius)
	var damage := float(bomb.damage)
	var shield_mult := float(bomb.shield_multiplier)
	var knock_strength := float(bomb.knock_strength)
	var blast_origin := impact + Vector3.UP * 0.35
	for victim: Node3D in manager.enemies():
		if not manager.is_enemy(victim):
			continue
		var h := manager.health_of(victim)
		if h == null or h.is_dead():
			continue
		var target_pos := victim.global_position + Vector3.UP
		var dist := target_pos.distance_to(blast_origin)
		if dist > radius:
			continue
		if dist > 1.2 and not manager.line_clear(blast_origin, target_pos):
			continue
		var outward := victim.global_position - impact
		outward.y = 0.0
		if outward.length_squared() < 0.001:
			outward = -manager.player.global_basis.z
			outward.y = 0.0
		outward = outward.normalized() if outward.length_squared() > 0.001 else Vector3.FORWARD
		var ctx := {
			"kind": &"pulse",
			"tag": &"wrath_pulse",
			"shield_multiplier": shield_mult,
			"position": target_pos,
			"direction": outward,
			"proc_depth": 0,
		}
		manager.apply_damage(victim, damage, ctx)
		if not h.is_dead():
			knock(victim, outward, knock_strength, ctx)
	var count := maxi(1, int(bomb.ember_count))
	var space := manager.player.get_world_3d().direct_space_state
	for i in count:
		var angle := float(i) * TAU / float(count) + 0.35
		var probe := impact + Vector3(cos(angle) * 1.85, 0.8, sin(angle) * 1.85)
		var ghit := space.intersect_ray(PhysicsRayQueryParameters3D.create(probe, probe - Vector3.UP * 8.0, CollisionLayers.WORLD))
		var ember_pos: Vector3 = ghit.position if not ghit.is_empty() else (impact + Vector3(cos(angle) * 1.85, 0.0, sin(angle) * 1.85))
		_pulse_embers.append(WrathEmbers.create(manager, ember_pos, Vector3.UP, 1))
	_spawn_pulse_blast_vfx(impact, radius)
	manager.feedback(blast_origin, COLOR, 1.35)


func _spawn_pulse_blast_vfx(center: Vector3, radius: float) -> void:
	var root := Node3D.new()
	root.name = "WrathPulseBlast"
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(1.0, 0.36, 0.1, 0.92)
	rmat.emission_enabled = true
	rmat.emission = COLOR
	rmat.emission_energy_multiplier = 3.2
	torus.material = rmat
	ring.mesh = torus
	ring.position.y = 0.15
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var flash := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	smat.albedo_color = Color(1.0, 0.42, 0.12, 0.42)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.3, 0.08)
	smat.emission_energy_multiplier = 2.6
	sphere.material = smat
	flash.mesh = sphere
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flash)
	manager.player.get_parent().add_child(root)
	root.global_position = center
	root.scale = Vector3.ONE * 0.35
	_pulse_vfx.append({"node": root, "elapsed": 0.0, "duration": 0.42, "radius": radius, "rmat": rmat, "smat": smat})


func _tick_pulse_vfx(delta: float) -> void:
	for index in range(_pulse_vfx.size() - 1, -1, -1):
		var item: Dictionary = _pulse_vfx[index]
		item.elapsed = float(item.elapsed) + delta
		var t := clampf(float(item.elapsed) / float(item.duration), 0.0, 1.0)
		if is_instance_valid(item.node):
			var s := lerpf(0.4, float(item.radius), 1.0 - pow(1.0 - t, 2.0))
			(item.node as Node3D).scale = Vector3(s, maxf(0.4, s * 0.45), s)
			(item.rmat as StandardMaterial3D).albedo_color.a = 0.92 * (1.0 - t)
			(item.smat as StandardMaterial3D).albedo_color.a = 0.42 * (1.0 - t)
		if t >= 1.0:
			if is_instance_valid(item.node):
				(item.node as Node3D).queue_free()
			_pulse_vfx.remove_at(index)


func _clear_pulse() -> void:
	for bomb: Dictionary in _pulse_bombs:
		if is_instance_valid(bomb.node):
			bomb.node.queue_free()
	_pulse_bombs.clear()
	for ember: Node3D in _pulse_embers:
		if is_instance_valid(ember):
			ember.queue_free()
	_pulse_embers.clear()
	for item: Dictionary in _pulse_vfx:
		if is_instance_valid(item.node):
			(item.node as Node3D).queue_free()
	_pulse_vfx.clear()
