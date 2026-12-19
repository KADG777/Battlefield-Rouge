class_name WrathBoons
extends BoonEffect
## Actual body impulses and swept projectiles implement the spatial Wrath kit.
const COLOR := Color(0.95, 0.16, 0.1)
const GUN := "wrath_gun_cannon"
const BLADE := "wrath_blade_sweep"
const DASH := "wrath_dash_ram"
const PULSE := "wrath_pulse_shrapnel"
const MY_SIN := BoonData.Sin.WRATH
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

## 跨心魔叠律时只响应对应目标心魔系的同型核心（该系有任一核心装备即可）；平时要求本系该型核心已装备。
func _core_active(card_id: String, ctx: Dictionary) -> bool:
	if bool(ctx.get("cross_triggered", false)):
		return int(ctx.get("cross_sin", -1)) == int(MY_SIN) and manager.has_sin_core(int(MY_SIN))
	return manager.has(card_id)


func on_event(event: StringName, ctx: Dictionary) -> void:
	var cross := bool(ctx.get("cross_triggered", false))
	if not cross:
		traits.on_event(event, ctx)
	match event:
		&"shoot_before":
			if manager.has(GUN):
				ctx.cancel_primary = true
		&"shoot_fired":
			if manager.has(GUN):
				var directions: Array = ctx.get("pellet_directions", [])
				if directions.is_empty():
					WrathProjectile.launch(manager, ctx)
				else:
					# Keep the original shot direction intact for subsequent effects.
					var pellet := ctx.duplicate()
					for direction in directions:
						pellet.direction = direction
						WrathProjectile.launch(manager, pellet)
		&"hit_after":
			if float(ctx.get("dealt", 0.0)) <= 0.0 or int(ctx.get("proc_depth", 0)) != 0:
				return
			if (ctx.kind == &"gun" and _core_active(GUN, ctx)) or (ctx.kind == &"blade" and _core_active(BLADE, ctx)):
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
			if _core_active(PULSE, ctx):
				ctx["handled"] = true
				ctx["deferred_landing"] = true
				ctx["cooldown"] = _parameter(PULSE, "cooldown", 8.0)
				ctx["vfx_node"] = _launch_pulse_bomb(ctx.get("origin", manager.player.global_position + Vector3.UP), ctx.get("direction", -manager.player.global_basis.z), cross)
		&"pulse_unequipped":
			if String(ctx.get("card_id", "")) == PULSE:
				_clear_pulse()
		&"cross_dash":
			if bool(ctx.get("cross_triggered", false)) and _core_active(DASH, ctx):
				var ram_origin: Vector3 = ctx.get("position", manager.player.global_position if is_instance_valid(manager.player) else Vector3.ZERO)
				var ram_direction: Vector3 = ctx.get("direction", Vector3.FORWARD)
				for ram_victim in manager.targets_in_radius(ram_origin + Vector3.UP, _parameter(DASH, "cross_radius", 2.6)):
					if not manager.is_enemy(ram_victim):
						continue
					knock_toward_wall(ram_victim, _parameter(DASH, "knock_strength", 3.0), {
						"kind": &"dash", "source_boon": DASH, "proc_depth": 0, "direction": ram_direction,
					})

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
	if enemy is Enemy and (enemy as Enemy).enemy_realm == &"sloth" \
			and (strength >= 4.0 or force >= 4.0) and (enemy as Enemy).bastion_armor_reduction > 0.0:
		(enemy as Enemy).strip_bastion_armor(manager.player, false)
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
	if enemy is Enemy and (enemy as Enemy).enemy_realm == &"sloth":
		(enemy as Enemy).strip_bastion_armor(manager.player, true)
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


func _launch_pulse_bomb(origin: Vector3, direction: Vector3, cross := false) -> Node3D:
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
		"cross": cross,
	})
	return node


func _build_pulse_bomb_vfx(origin: Vector3) -> Node3D:
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var root := Node3D.new()
	root.name = "WrathPulseShrapnel"
	var seed_val := fmod(absf(origin.x * 3.1 + origin.z * 5.7), 18.0)

	# Cracked volcanic obsidian magma geode core (faceted icosa-crystal, never a smooth ball).
	var core := MeshInstance3D.new()
	core.mesh = BoonVfxStyle.faceted_crystal_mesh(0.27, 0.58, 7, true, 0.48)
	var core_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_CRYSTAL_PROJ, {
		"time_offset": seed_val,
		"obsidian_color": Color(0.032, 0.010, 0.008, 1.0),
		"vein_color": Color(1.0, 0.28, 0.04, 1.0),
		"rim_color": Color(1.0, 0.84, 0.38, 1.0),
		"vein_scale": 6.8,
		"vein_width": 0.40,
		"emission_strength": 2.8 if not is_prism else 3.2,
		"roughness_val": 0.22,
	})
	core.material_override = core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)

	# 6 jagged volcanic obsidian shrapnel plates orbiting the molten core.
	var fin_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_CRYSTAL_PROJ, {
		"time_offset": seed_val + 2.1,
		"obsidian_color": Color(0.022, 0.007, 0.006, 1.0),
		"vein_color": COLOR,
		"rim_color": Color(1.0, 0.68, 0.22, 1.0),
		"vein_scale": 5.2,
		"vein_width": 0.28,
		"emission_strength": 2.2 if not is_prism else 2.8,
		"roughness_val": 0.18,
	})
	for i in 6:
		var fin := MeshInstance3D.new()
		fin.mesh = BoonVfxStyle.faceted_crystal_mesh(0.095, 0.54, 5, true, 0.34)
		fin.material_override = fin_mat
		var angle := float(i) * TAU / 6.0
		var tilt_y := 0.12 if i % 2 == 0 else -0.12
		fin.position = Vector3(cos(angle) * 0.30, tilt_y, sin(angle) * 0.30)
		fin.rotation = Vector3(0.55 * (1.0 if i % 2 == 0 else -1.0), angle, 0.72)
		fin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(fin)

	# Fiery magma wake trail behind the flying volcanic bomb.
	var wake := BoonVfxStyle.build_wake_ribbon(1.15, 0.28, Color(1.0, 0.32, 0.06), 2.2 if not is_prism else 2.6)
	wake.position = Vector3(0.0, 0.0, 0.22)
	root.add_child(wake)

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
			"cross_triggered": bool(bomb.get("cross", false)),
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
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var seed_val := fmod(absf(center.x * 4.1 + center.z * 2.7), 20.0)
	var root := Node3D.new()
	root.name = "WrathPulseBlast"

	# Ground-hugging magma shockwave & scorch caustic ripple disc.
	var shock := MeshInstance3D.new()
	shock.mesh = BoonVfxStyle.ground_quad(1.56)
	var rmat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_RIPPLE, {
		"progress": 0.0,
		"time_offset": seed_val,
		"deep_color": Color(0.16, 0.02, 0.01, 1.0),
		"crest_color": Color(1.0, 0.30, 0.06, 1.0),
		"foam_color": Color(1.0, 0.88, 0.45, 1.0),
		"refraction_strength": 0.028 if not is_prism else 0.036,
		"intensity": 1.22 if not is_prism else 1.28,
	})
	shock.material_override = rmat
	shock.position.y = 0.04
	shock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shock)

	# Eroding volumetric magma plasma blast dome with heat-haze distortion.
	var flash := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.88
	sphere.height = 1.55
	sphere.radial_segments = 28
	sphere.rings = 16
	var smat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_VOLUMETRIC_BLAST, {
		"progress": 0.0,
		"time_offset": seed_val + 1.5,
		"core_color": Color(1.0, 0.22, 0.04, 1.0),
		"hot_color": Color(1.0, 0.84, 0.36, 1.0),
		"refraction_strength": 0.028 if not is_prism else 0.036,
		"intensity": 1.38 if not is_prism else 1.48,
	})
	flash.mesh = sphere
	flash.material_override = smat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flash)

	manager.player.get_parent().add_child(root)
	root.global_position = center
	root.scale = Vector3(radius, radius * 0.58, radius)
	_pulse_vfx.append({"node": root, "elapsed": 0.0, "duration": 0.48, "radius": radius, "rmat": rmat, "smat": smat, "flash": flash})

	# Rising molten slag shards & incandescent ember rain.
	BoonVfxParticles.spawn_burst(
		manager.player.get_parent(), center + Vector3.UP * 0.22,
		26 if not is_prism else 36, 0.78,
		radius * 0.85, radius * 2.45, 2.6, 6.2, 6.8, 0.072,
		Color(1.0, 0.82, 0.34, 0.95), COLOR, 2.8 if not is_prism else 3.8,
		seed_val, radius * 0.22, 1.4, 2.2)


func _tick_pulse_vfx(delta: float) -> void:
	for index in range(_pulse_vfx.size() - 1, -1, -1):
		var item: Dictionary = _pulse_vfx[index]
		item.elapsed = float(item.elapsed) + delta
		var t := clampf(float(item.elapsed) / float(item.duration), 0.0, 1.0)
		if is_instance_valid(item.node):
			var rmat := item.rmat as ShaderMaterial
			if rmat != null:
				rmat.set_shader_parameter("progress", t)
			var smat := item.smat as ShaderMaterial
			if smat != null:
				smat.set_shader_parameter("progress", t)
			var flash := item.get("flash") as Node3D
			if is_instance_valid(flash):
				var dome_s := lerpf(0.26, 1.04, 1.0 - pow(1.0 - t, 2.2))
				flash.scale = Vector3(dome_s, dome_s * 0.78, dome_s)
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
