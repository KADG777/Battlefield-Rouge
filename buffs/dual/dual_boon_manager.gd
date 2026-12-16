class_name DualBoonManager
extends BoonEffect
## Six pair synergies. Eligibility always comes from currently equipped cores.
## Family effects own statuses; this adapter composes their public services.

const PAIRS := {
	"dual_slumber_magma": [0, 2], "dual_tearful_panic": [1, 3],
	"dual_spiteful_deluge": [2, 3], "dual_frozen_paranoia": [0, 1],
	"dual_suffocating_mire": [0, 3], "dual_hysterical_rampage": [1, 2],
}
const GAZE := &"dual_gaze"
const MIRE := &"dual_mire"
const TEARFUL_SLOW := &"dual_tearful_slow"
const GAZE_PANIC_DWELL := 0.45
const MIRE_TICK_INTERVAL := 0.75
const MIRE_MAX_ZONES := 4
const PANIC_PULL_INTERVAL := 0.50
const DELUGE_TEAR_COOLDOWN := 0.50
const DELUGE_SPLASH_KILL_RADIUS := 4.0
const RAMPAGE_KILL_CHAIN_RADIUS := 6.0
const RAMPAGE_CASCADE_RADIUS := 4.5

var _gazed: Dictionary = {}
var _gaze_dwell: Dictionary = {}
var _latent_before_death: Dictionary = {}
var _mire_nodes: Array[MeshInstance3D] = []
var _mire_zones: Array[Dictionary] = []
var _mire_tick_timers: Dictionary = {}
var _panic_pools: Array[Dictionary] = []
var _pools: Array[Dictionary] = []
var _known: Dictionary = {}
var _deluge_tear_cd := 0.0
static var _scripts: Dictionary = {}


static func install(owner_manager: BoonManager) -> void:
	var callback := apply_privileged_status.bind(owner_manager)
	if not owner_manager.event_dispatched.is_connected(callback):
		owner_manager.event_dispatched.connect(callback)


static func has_pair(owner_manager: BoonManager, first: int, second: int) -> bool:
	var sins: Array[int] = []
	for slot_index in BoonData.CORE_SLOTS:
		if slot_index >= owner_manager.slots.size():
			continue
		var card: BoonData = owner_manager.slots[slot_index].data
		if card != null and card.core and not sins.has(card.sin):
			sins.append(card.sin)
	return sins.has(first) and sins.has(second)


static func family(owner_manager: BoonManager, name: String) -> BoonEffect:
	if not _scripts.has(name):
		var path := "res://buffs/effects/%s_effect.gd" % name
		_scripts[name] = load(path) as Script if ResourceLoader.exists(path) else null
	return owner_manager.effect_for(_scripts[name]) if _scripts[name] != null else null


static func apply_privileged_status(event: StringName, context: Dictionary, owner_manager: BoonManager) -> void:
	if event not in [&"hit_before", &"enemy_damage_before"] or context.get("privileged_applied", false):
		return
	if context.get("source") != owner_manager.player:
		return
	if owner_manager.all_equipped().is_empty():
		return
	var target := context.get("target") as Node3D
	if not is_instance_valid(target) or not owner_manager.is_enemy(target):
		return
	var count := 0
	for item in [["sloth", "has_latency"], ["fear", "has_panic"], ["wrath", "has_spite"], ["sorrow", "erosion_layers"]]:
		var effect := family(owner_manager, item[0])
		if effect != null and bool(effect.call(item[1], target)):
			count += 1
	if count >= 2:
		context.damage *= owner_manager.privileged_status_multiplier()
		context.privileged_applied = true


func setup(owner_manager: BoonManager) -> void:
	super.setup(owner_manager)
	manager.changed.connect(_loadout_changed)
	_loadout_changed()


func _active(id: String) -> bool:
	return manager.has(id) and has_pair(manager, PAIRS[id][0], PAIRS[id][1])


func _parameter(id: String, key: String, fallback: float) -> float:
	return manager.scaled_parameter(id, key, fallback)


func _loadout_changed() -> void:
	for id: String in PAIRS:
		if manager.has(id) and not _known.has(id):
			_known[id] = true
			var pair: Array = PAIRS[id]
			_prismatic_feedback(manager.player.global_position + Vector3.UP, BoonPalette.COLORS[pair[0]], BoonPalette.COLORS[pair[1]])
			var audio := AudioStreamPlayer3D.new()
			audio.stream = ProceduralAudio.generate("clock_perfect")
			audio.pitch_scale = 1.35
			audio.volume_db = -12
			manager.player.add_child(audio)
			audio.play()
			audio.finished.connect(audio.queue_free)


func on_event(event: StringName, context: Dictionary) -> void:
	if int(context.get("proc_depth", 0)) > 3:
		return
	if event == &"wall_slam":
		_wall_synergies(context)
		return
	if event == &"sorrow_tear_spawn_before":
		_on_tear_spawn_before(context)
		return
	if event == &"enemy_damage_before":
		_snapshot_latency(context)
		return
	if context.get("dual_chain", false):
		return
	match event:
		&"hit_after":
			_on_hit_after(context)
		&"sloth_burst":
			if _active("dual_slumber_magma"):
				_slumber_magma(context)
			if _active("dual_suffocating_mire"):
				_spawn_mire_zone(context.get("position", manager.player.global_position))
		&"fear_flaw_broken":
			if _active("dual_tearful_panic"):
				_tearful_panic(context)
			if _active("dual_hysterical_rampage"):
				_hysterical_launch(context)
		&"sorrow_tear_burst":
			if _active("dual_spiteful_deluge"):
				_deluge_tear_burst(context)


func _child_context(context: Dictionary) -> Dictionary:
	var child := context.duplicate()
	for key in ["target", "health", "hitbox", "body_part", "critical", "critical_multiplier",
		"critical_damage_scale", "crit_chance_add", "fear_flaw", "fear_critical", "cancelled",
		"dealt", "killed", "skip_damage_multiplier", "original_damage", "absorbed", "resolved_damage",
		"skip_impact", "damage", "privileged_applied", "direction", "position", "fear_flaw_position",
		"fear_execution", "fear_guaranteed_critical", "harmless_team", "allow_friendly_fire"]:
		child.erase(key)
	child.source = manager.player
	child.kind = &"proc"
	child.body_part = Hitbox.BodyPart.BODY
	child.critical = false
	child.cancelled = false
	child.proc_depth = int(context.get("proc_depth", 0)) + 1
	child.tag = &"dual"
	child.dual_chain = true
	child.damage_scaled = false
	return child


func _snapshot_latency(context: Dictionary) -> void:
	if not _active("dual_suffocating_mire"):
		return
	var target := context.get("target") as Node3D
	if not is_instance_valid(target) or not manager.is_enemy(target):
		return
	var sloth := family(manager, "sloth")
	var id := target.get_instance_id()
	if sloth != null and bool(sloth.call("has_latency", target)):
		_latent_before_death[id] = weakref(target)
	else:
		_latent_before_death.erase(id)


func _on_hit_after(context: Dictionary) -> void:
	if int(context.get("proc_depth", 0)) > 0 or float(context.get("dealt", 0.0)) <= 0.0:
		return
	var target := context.get("target") as Node3D
	if not is_instance_valid(target) or not manager.is_enemy(target):
		return
	# Fear backstab crits (e.g. fear_flash_backstab without physical facets) still trigger Fear duals.
	if bool(context.get("fear_critical", false)) and int(context.get("fear_flaw", -1)) < 0:
		if _active("dual_tearful_panic"):
			_tearful_panic(context)
		if _active("dual_hysterical_rampage"):
			_hysterical_launch(context)
	var health := manager.health_of(target)
	if health == null or health.is_dead():
		return
	var sloth := family(manager, "sloth")
	if _active("dual_slumber_magma") and sloth != null and bool(sloth.call("has_latency", target)):
		var clock = sloth.clocks.get(target.get_instance_id())
		if is_instance_valid(clock) and clock.active:
			clock.add_shot_pressure(_parameter("dual_slumber_magma", "pressure_bonus", 20.0))
			clock.advance(_parameter("dual_slumber_magma", "clock_advance", 0.35))
	if _active("dual_frozen_paranoia") and _gazed.has(target.get_instance_id()):
		var fear := family(manager, "fear")
		if sloth != null:
			if bool(sloth.call("has_latency", target)):
				var clock = sloth.clocks.get(target.get_instance_id())
				if is_instance_valid(clock) and clock.active:
					clock.add_shot_pressure(15.0)
					clock.advance(0.25)
			else:
				sloth.call("apply_latency", target)
		if fear != null and not bool(fear.call("has_panic", target)):
			fear.call("apply_panic", target)
			fear.call("set_flaw_area_multiplier", target, GAZE, _parameter("dual_frozen_paranoia", "flaw_area", 3.0))


func _slumber_magma(context: Dictionary) -> void:
	var sloth := family(manager, "sloth")
	var wrath := family(manager, "wrath")
	if sloth == null or wrath == null:
		return
	var enemies: Array[Node3D] = []
	enemies.assign(sloth.call("latent_enemies"))
	var bursting := context.get("target") as Node3D
	if is_instance_valid(bursting) and not enemies.has(bursting):
		enemies.append(bursting)
	for enemy in enemies:
		var child := _child_context(context)
		child.dual_slumber_slam = true
		wrath.call("knock_toward_wall", enemy, _parameter("dual_slumber_magma", "launch_strength", 3.2), child)
	_prismatic_feedback(context.get("position", manager.player.global_position), BoonPalette.COLORS[0], BoonPalette.COLORS[2])


func _hysterical_launch(context: Dictionary) -> void:
	var wrath := family(manager, "wrath")
	if wrath == null:
		return
	var strength := _parameter("dual_hysterical_rampage", "launch_strength", 3.5)
	var target := context.get("target") as Node3D
	var target_alive := false
	if is_instance_valid(target) and manager.is_enemy(target):
		var target_health := manager.health_of(target)
		target_alive = target_health != null and not target_health.is_dead()
	if target_alive:
		context["skip_impact"] = true
		wrath.call("knock_toward_wall", target, strength, _child_context(context))
		return
	# When the flaw crit outright kills the target, transfer the violent launch
	# to the nearest surviving enemy within 6m so late-game burst builds never stall.
	var center: Vector3 = context.get("position", target.global_position if is_instance_valid(target) else manager.player.global_position)
	var nearest: Node3D = null
	var best_dist := INF
	for candidate in manager.targets_in_radius(center, RAMPAGE_KILL_CHAIN_RADIUS):
		if candidate == target:
			continue
		var d := candidate.global_position.distance_squared_to(center)
		if d < best_dist:
			best_dist = d
			nearest = candidate
	if is_instance_valid(nearest):
		wrath.call("knock_toward_wall", nearest, strength, _child_context(context))
		_prismatic_feedback(center, BoonPalette.COLORS[1], BoonPalette.COLORS[2])


func _deluge_tear_burst(context: Dictionary) -> void:
	var wrath := family(manager, "wrath")
	var center: Vector3 = context.get("position", manager.player.global_position)
	var radius := _parameter("dual_spiteful_deluge", "blast_radius", 5.5)
	var damage := _parameter("dual_spiteful_deluge", "burst_damage", 75.0)
	_radial_spikes(center, radius, damage, context, BoonPalette.COLORS[2], BoonPalette.COLORS[3])
	if wrath != null:
		var strength := _parameter("dual_spiteful_deluge", "launch_strength", 3.2)
		for enemy in manager.targets_in_radius(center, radius):
			var child := _child_context(context)
			child.dual_deluge_launch = true
			wrath.call("knock_toward_wall", enemy, strength, child)


func _on_tear_spawn_before(context: Dictionary) -> void:
	var reason := StringName(context.get("reason", &""))
	var pos: Vector3 = context.get("position", manager.player.global_position)
	if _active("dual_suffocating_mire") and reason in [&"death", &"splash_kill", &"saturation"]:
		var sloth := family(manager, "sloth")
		var enemy := context.get("enemy") as Node
		var has_sloth := (sloth != null and is_instance_valid(enemy) and bool(sloth.call("has_latency", enemy))) \
			or (is_instance_valid(enemy) and _latent_before_death.has(enemy.get_instance_id()))
		if _in_mire(pos) or has_sloth:
			context.count = int(context.get("count", 1)) * 2
		_spawn_mire_zone(pos)
	if _active("dual_spiteful_deluge") and reason == &"splash_kill" and not context.get("dual_chain", false):
		var wrath := family(manager, "wrath")
		if wrath != null:
			var strength := _parameter("dual_spiteful_deluge", "launch_strength", 3.2) * 0.75
			var killed_enemy := context.get("enemy") as Node
			var launched := false
			for enemy in manager.targets_in_radius(pos, DELUGE_SPLASH_KILL_RADIUS):
				if enemy == killed_enemy:
					continue
				var child := _child_context(context)
				child.dual_deluge_launch = true
				wrath.call("knock_toward_wall", enemy, strength, child)
				launched = true
			if launched:
				_prismatic_feedback(pos + Vector3.UP * 0.5, BoonPalette.COLORS[2], BoonPalette.COLORS[3])


func _wall_synergies(context: Dictionary) -> void:
	var wall_impact := bool(context.get("wall_impact", false))
	var has_contact := wall_impact or is_instance_valid(context.get("collider")) or bool(context.get("rupture", false))
	if _active("dual_slumber_magma") and context.get("dual_slumber_slam", false) and has_contact:
		var lava_radius := _parameter("dual_slumber_magma", "lava_radius", 4.5)
		var lava_damage := _parameter("dual_slumber_magma", "lava_damage", 65.0)
		var center: Vector3 = context.get("position", manager.player.global_position)
		_radial_spikes(center, lava_radius, lava_damage, context, BoonPalette.COLORS[0], BoonPalette.COLORS[2])
		var sloth := family(manager, "sloth")
		var slammed_target := context.get("target") as Node
		if sloth != null:
			for enemy in manager.targets_in_radius(center, lava_radius):
				if enemy != slammed_target and not bool(sloth.call("has_latency", enemy)):
					sloth.call("apply_latency", enemy)
	if not wall_impact:
		return
	if _active("dual_spiteful_deluge"):
		var sorrow := family(manager, "sorrow")
		if sorrow != null:
			var center: Vector3 = context.get("position", manager.player.global_position)
			var splash_radius := _parameter("dual_spiteful_deluge", "splash_radius", 4.5)
			var splash_damage := _parameter("dual_spiteful_deluge", "splash_damage", 55.0)
			var stacks := maxi(1, int(round(_parameter("dual_spiteful_deluge", "erosion_stacks", 3.0))))
			_radial_spikes(center, splash_radius, splash_damage, context, BoonPalette.COLORS[2], BoonPalette.COLORS[3])
			for enemy in manager.targets_in_radius(center, splash_radius):
				sorrow.call("add_erosion", enemy, stacks, _child_context(context))
			if _deluge_tear_cd <= 0.0:
				_deluge_tear_cd = DELUGE_TEAR_COOLDOWN
				sorrow.call("spawn_tear", center, 1, {"enemy": context.get("target"), "reason": &"wall_slam", "dual_chain": true})
	if _active("dual_hysterical_rampage") and not context.get("dual_flaw_cascade", false):
		var fear := family(manager, "fear")
		if fear != null:
			var child := _child_context(context)
			child.dual_flaw_cascade = true
			fear.call("detonate_all_flaws", child)
			var cascade_dmg := _parameter("dual_hysterical_rampage", "cascade_damage", 30.0)
			_radial_spikes(context.get("position", manager.player.global_position), RAMPAGE_CASCADE_RADIUS, cascade_dmg, context, BoonPalette.COLORS[1], BoonPalette.COLORS[2])


func _tearful_panic(context: Dictionary) -> void:
	var sorrow := family(manager, "sorrow")
	if sorrow == null:
		return
	var center: Vector3 = context.get("position", manager.player.global_position)
	var radius := _parameter("dual_tearful_panic", "pool_radius", 5.0)
	var pull_speed := _parameter("dual_tearful_panic", "pull_speed", 12.0)
	var duration := _parameter("dual_tearful_panic", "pool_duration", 2.5)
	var damage := _parameter("dual_tearful_panic", "pool_damage", 35.0)
	var stacks := maxi(1, int(round(_parameter("dual_tearful_panic", "erosion_stacks", 5.0))))
	var ground_pos := _ground_point(center)
	context["skip_impact"] = true
	manager.aoe(center, radius, damage, _child_context(context))
	for enemy in manager.targets_in_radius(center, radius):
		sorrow.call("add_erosion", enemy, stacks, _child_context(context))
		_pull_toward(enemy, center, pull_speed, 0.25)
		manager.set_status(enemy, TEARFUL_SLOW, 0.55, 0.6)
	var pool := _disc(radius, BoonPalette.COLORS[1], BoonPalette.COLORS[3])
	pool.global_position = ground_pos + Vector3.UP * 0.03
	_pools.append({"node": pool, "remaining": duration})
	_panic_pools.append({
		"center": ground_pos,
		"radius": radius,
		"pull_speed": pull_speed * 0.65,
		"remaining": duration,
		"tick": 0.0,
	})
	_prismatic_feedback(center, BoonPalette.COLORS[1], BoonPalette.COLORS[3])


func _pull_toward(enemy: Node3D, center: Vector3, max_speed: float, duration: float) -> void:
	var direction := center - (enemy.global_position + Vector3.UP)
	direction.y = 0.0
	if direction.length_squared() > 0.01 and enemy.has_method("apply_impact"):
		enemy.call("apply_impact", direction.normalized(), minf(direction.length() * 4.0, max_speed), duration)


func _ground_point(center: Vector3) -> Vector3:
	var parent := manager.player.get_parent()
	var ground := manager.player.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(center + Vector3.UP * 0.5, center + Vector3.DOWN * 30.0, CollisionLayers.WORLD))
	var base_pos: Vector3 = ground.position if not ground.is_empty() else Vector3(center.x, maxf(0.0, center.y - 0.55), center.z)
	if parent != null:
		base_pos.y = BoonVfxStyle.surface_y(parent, base_pos, 0.0)
	return base_pos


func _spawn_mire_zone(origin: Vector3) -> void:
	var ground_pos := _ground_point(origin)
	var radius := _parameter("dual_suffocating_mire", "pool_radius", 4.2)
	var duration := _parameter("dual_suffocating_mire", "pool_duration", 5.0)
	# Refresh an overlapping zone instead of stacking redundant discs on the same spot.
	for zone: Dictionary in _mire_zones:
		if Vector2(zone.center.x - ground_pos.x, zone.center.z - ground_pos.z).length() < radius * 0.45:
			zone.remaining = maxf(float(zone.remaining), duration)
			zone.radius = maxf(float(zone.radius), radius)
			return
	while _mire_zones.size() >= MIRE_MAX_ZONES:
		_mire_zones.pop_front()
	_mire_zones.append({
		"center": ground_pos,
		"radius": radius,
		"remaining": duration,
	})


func _radial_spikes(center: Vector3, radius: float, damage: float, context: Dictionary,
		col_a: Color = Color("f26464"), col_b: Color = Color("69bfff"), settled_damage := false) -> void:
	var child := _child_context(context)
	child.damage_scaled = settled_damage
	manager.aoe(center, radius, damage, child)
	var parent := manager.player.get_parent()
	if parent == null:
		return
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var seed_val := fmod(absf(center.x * 3.9 + center.z * 5.1), 22.0)
	var ground_pos := _ground_point(center)

	# Low-profile ground-hugging helical ring + runic collapse disc so FPS sightlines stay clear.
	var vortex_root := Node3D.new()
	vortex_root.name = "DualHelicalVortex"
	var pillar := MeshInstance3D.new()
	pillar.mesh = BoonVfxStyle.helical_pillar_mesh(radius * 0.38, radius * 0.86, 1.35, 36)
	var pillar_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_DUAL_VORTEX, {
		"progress": 0.15,
		"fade": 0.78,
		"mode_pillar": 1.0,
		"time_offset": seed_val,
		"color_a": col_a,
		"color_b": col_b,
		"intensity": 0.95 if not is_prism else 1.12,
	})
	pillar.material_override = pillar_mat
	pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vortex_root.add_child(pillar)

	var collapse_disc := MeshInstance3D.new()
	collapse_disc.mesh = BoonVfxStyle.ground_quad(radius * 1.38)
	var disc_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_DUAL_VORTEX, {
		"progress": 0.15,
		"fade": 0.92,
		"mode_pillar": 0.0,
		"time_offset": seed_val + 1.2,
		"color_a": col_a,
		"color_b": col_b,
		"intensity": 1.08 if not is_prism else 1.24,
	})
	collapse_disc.material_override = disc_mat
	collapse_disc.position.y = 0.04
	collapse_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vortex_root.add_child(collapse_disc)

	# 8 low angled obsidian-crystal perimeter shards framing the blast without blocking the crosshair.
	var spire_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_CRYSTAL_PROJ, {
		"time_offset": seed_val,
		"obsidian_color": Color(0.03, 0.008, 0.018, 1.0),
		"vein_color": col_a,
		"rim_color": col_b.lerp(Color.WHITE, 0.45),
		"vein_scale": 5.2,
		"vein_width": 0.32,
		"emission_strength": 2.0 if not is_prism else 2.8,
		"roughness_val": 0.16,
	})
	for i in 8:
		var angle := float(i) * TAU / 8.0
		var spire := MeshInstance3D.new()
		var h := 0.78 if i % 2 == 0 else 0.56
		spire.mesh = BoonVfxStyle.faceted_crystal_mesh(0.14 if i % 2 == 0 else 0.11, h, 5, true, 0.28)
		spire.material_override = spire_mat
		var r_pos := radius * (0.72 if i % 2 == 0 else 0.64)
		spire.position = Vector3(cos(angle) * r_pos, h * 0.34, sin(angle) * r_pos)
		spire.rotation = Vector3(sin(angle) * 0.42, -angle, -cos(angle) * 0.42)
		spire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vortex_root.add_child(spire)

	parent.add_child(vortex_root)
	vortex_root.global_position = ground_pos
	_pools.append({
		"node": vortex_root,
		"remaining": 0.65,
		"duration": 0.65,
		"pillar_mat": pillar_mat,
		"disc_mat": disc_mat,
		"spire_mat": spire_mat,
	})

	BoonVfxParticles.spawn_burst(
		parent, ground_pos + Vector3.UP * 0.28,
		22 if not is_prism else 30, 0.68,
		radius * 0.50, radius * 1.28, 1.2, 3.2, 2.2, 0.058,
		col_b.lerp(Color.WHITE, 0.45), col_a, 2.2 if not is_prism else 3.0,
		seed_val, radius * 0.35, 4.6, 1.6)


func tick(delta: float) -> void:
	_deluge_tear_cd = maxf(0.0, _deluge_tear_cd - delta)
	for id in _latent_before_death.keys():
		var enemy = _latent_before_death[id].get_ref()
		var health := manager.health_of(enemy) if is_instance_valid(enemy) else null
		if not is_instance_valid(enemy) or health == null or health.is_dead():
			_latent_before_death.erase(id)
	_tick_gaze(delta)
	_tick_mire(delta)
	_tick_panic_pools(delta)
	for i in range(_pools.size() - 1, -1, -1):
		var entry: Dictionary = _pools[i]
		entry.remaining = float(entry.remaining) - delta
		if entry.has("duration"):
			var dur := maxf(float(entry.duration), 0.001)
			var v := clampf(1.0 - float(entry.remaining) / dur, 0.0, 1.0)
			var pmat = entry.get("pillar_mat")
			if is_instance_valid(pmat):
				pmat.set_shader_parameter("fade", (1.0 - pow(v, 1.5)) * 0.78)
				pmat.set_shader_parameter("progress", v)
			var dmat = entry.get("disc_mat")
			if is_instance_valid(dmat):
				dmat.set_shader_parameter("fade", (1.0 - pow(v, 1.6)) * 0.92)
			var smat = entry.get("spire_mat")
			if is_instance_valid(smat) and v > 0.45:
				smat.set_shader_parameter("dissolve", clampf((v - 0.45) / 0.55, 0.0, 0.98))
		if float(entry.remaining) <= 0.0:
			if is_instance_valid(entry.node):
				entry.node.queue_free()
			_pools.remove_at(i)


func _tick_gaze(delta: float) -> void:
	var fear := family(manager, "fear")
	var active := _active("dual_frozen_paranoia")
	var next_gazed: Dictionary = {}
	var seen_now: Dictionary = {}
	if active:
		var aiming := bool(manager.player.call("is_aiming")) if manager.player.has_method("is_aiming") else false
		var focused := aiming or manager.player.velocity.length_squared() < 0.01
		var move_scale := _parameter("dual_frozen_paranoia", "ads_move_scale", 0.2) if focused else _parameter("dual_frozen_paranoia", "move_scale", 0.3)
		var flaw_area := _parameter("dual_frozen_paranoia", "flaw_area", 3.0)
		var linger := _parameter("dual_frozen_paranoia", "gaze_linger", 0.6)
		var camera := manager.weapon.camera
		var forward := -camera.global_basis.z
		var cone := deg_to_rad(_parameter("dual_frozen_paranoia", "aim_half_angle_degrees", 12.0))
		for enemy in manager.enemies():
			var target_health := manager.health_of(enemy)
			var point := enemy.global_position + Vector3.UP
			if target_health == null or target_health.is_dead() or not manager.is_enemy(enemy):
				continue
			if forward.angle_to(point - camera.global_position) <= cone and manager.line_clear(camera.global_position, point):
				var id := enemy.get_instance_id()
				seen_now[id] = true
				next_gazed[id] = {"ref": weakref(enemy), "linger": linger, "move_scale": move_scale}
				var dwell := float(_gaze_dwell.get(id, 0.0)) + delta
				_gaze_dwell[id] = dwell
				manager.set_status(enemy, GAZE, 0.15, move_scale)
				if fear != null:
					if dwell >= GAZE_PANIC_DWELL and not bool(fear.call("has_panic", enemy)):
						fear.call("apply_panic", enemy)
					fear.call("set_flaw_area_multiplier", enemy, GAZE, flaw_area)
		for id in _gazed:
			if seen_now.has(id):
				continue
			var entry: Dictionary = _gazed[id]
			var enemy = entry.ref.get_ref()
			var remaining := float(entry.linger) - delta
			var health := manager.health_of(enemy) if is_instance_valid(enemy) else null
			if is_instance_valid(enemy) and health != null and not health.is_dead() and remaining > 0.0:
				next_gazed[id] = {"ref": entry.ref, "linger": remaining, "move_scale": float(entry.move_scale)}
				manager.set_status(enemy, GAZE, 0.15, float(entry.move_scale))
				if fear != null:
					fear.call("set_flaw_area_multiplier", enemy, GAZE, flaw_area)
			elif is_instance_valid(enemy):
				manager.clear_status(enemy, GAZE)
				if fear != null:
					fear.call("set_flaw_area_multiplier", enemy, GAZE, 1.0)
				_gaze_dwell.erase(id)
	else:
		for id in _gazed:
			var enemy = _gazed[id].ref.get_ref()
			if is_instance_valid(enemy):
				manager.clear_status(enemy, GAZE)
				if fear != null:
					fear.call("set_flaw_area_multiplier", enemy, GAZE, 1.0)
		_gaze_dwell.clear()
	for id in _gaze_dwell.keys():
		if not next_gazed.has(id):
			_gaze_dwell.erase(id)
	_gazed = next_gazed


func _regions() -> Array[Dictionary]:
	var regions: Array[Dictionary] = []
	if not _active("dual_suffocating_mire"):
		return regions
	var sloth := family(manager, "sloth")
	var sorrow := family(manager, "sorrow")
	if sloth != null:
		regions.append_array(sloth.call("aura_regions"))
	if sorrow != null:
		regions.append_array(sorrow.call("water_regions"))
	for zone: Dictionary in _mire_zones:
		regions.append({"center": zone.center, "radius": zone.radius, "remaining": zone.remaining})
	return regions


func _inside(point: Vector3, region: Dictionary) -> bool:
	var difference: Vector3 = point - region.center
	return absf(difference.y) <= 2.5 and Vector2(difference.x, difference.z).length_squared() <= float(region.radius) * float(region.radius)


func _in_mire(point: Vector3) -> bool:
	for region in _regions():
		if _inside(point, region) and manager.line_clear(region.center + Vector3.UP * 0.15, point + Vector3.UP * 0.1):
			return true
	return false


func _tick_mire(delta: float) -> void:
	for i in range(_mire_zones.size() - 1, -1, -1):
		_mire_zones[i].remaining = float(_mire_zones[i].remaining) - delta
		if float(_mire_zones[i].remaining) <= 0.0:
			_mire_zones.remove_at(i)
	var regions := _regions()
	_mire_nodes = _mire_nodes.filter(func(node): return is_instance_valid(node))
	while _mire_nodes.size() > regions.size():
		var node := _mire_nodes.pop_back() as MeshInstance3D
		if is_instance_valid(node):
			node.queue_free()
	var parent := manager.player.get_parent()
	for i in regions.size():
		if i >= _mire_nodes.size():
			_mire_nodes.append(_disc(float(regions[i].radius), BoonPalette.COLORS[3], BoonPalette.COLORS[0]))
		var node := _mire_nodes[i]
		var center: Vector3 = regions[i].center
		if parent != null:
			center.y = BoonVfxStyle.surface_y(parent, center, 0.0)
		node.global_position = center + Vector3.UP * 0.025
		var target_r := float(regions[i].radius) * 1.42
		if node.mesh is PlaneMesh:
			(node.mesh as PlaneMesh).size = Vector2(target_r * 2.0, target_r * 2.0)
	if regions.is_empty():
		_mire_tick_timers.clear()
		return
	var sloth := family(manager, "sloth")
	var sorrow := family(manager, "sorrow")
	var attack_scale := _parameter("dual_suffocating_mire", "attack_scale", 0.5)
	var active_ids: Dictionary = {}
	for enemy in manager.enemies():
		if manager.is_enemy(enemy) and _in_mire(enemy.global_position + Vector3.UP):
			var health := manager.health_of(enemy)
			if health == null or health.is_dead():
				continue
			var key := enemy.get_instance_id()
			active_ids[key] = true
			manager.set_status(enemy, MIRE, 0.15, 1.0, 1.0, false, 1.0, false, attack_scale)
			var elapsed := float(_mire_tick_timers.get(key, 0.0)) + delta
			while elapsed >= MIRE_TICK_INTERVAL:
				elapsed -= MIRE_TICK_INTERVAL
				if sorrow != null:
					sorrow.call("add_erosion", enemy, 1, {"proc_depth": 1, "tag": &"dual_mire"})
				if sloth != null and bool(sloth.call("has_latency", enemy)):
					var clock = sloth.clocks.get(key)
					if is_instance_valid(clock) and clock.active:
						clock.add_shot_pressure(12.0)
						clock.advance(0.25)
			_mire_tick_timers[key] = elapsed
	for key in _mire_tick_timers.keys():
		if not active_ids.has(key):
			_mire_tick_timers.erase(key)
	var projectile_scale := _parameter("dual_suffocating_mire", "projectile_scale", 0.05)
	for projectile in manager.projectiles():
		if manager.is_enemy(projectile.get("source")) and _in_mire(projectile.global_position):
			manager.set_projectile_scale(projectile, MIRE, projectile_scale, 0.15)


func _tick_panic_pools(delta: float) -> void:
	if _panic_pools.is_empty():
		return
	if not _active("dual_tearful_panic"):
		_panic_pools.clear()
		for enemy in manager.enemies():
			manager.clear_status(enemy, TEARFUL_SLOW)
		return
	var sorrow := family(manager, "sorrow")
	for i in range(_panic_pools.size() - 1, -1, -1):
		var pool_data: Dictionary = _panic_pools[i]
		pool_data.remaining = float(pool_data.remaining) - delta
		if float(pool_data.remaining) <= 0.0:
			_panic_pools.remove_at(i)
			continue
		var center: Vector3 = pool_data.center
		var radius := float(pool_data.radius)
		var pull_speed := float(pool_data.pull_speed)
		for enemy in manager.targets_in_radius(center, radius):
			manager.set_status(enemy, TEARFUL_SLOW, 0.25, 0.6)
		pool_data.tick = float(pool_data.tick) + delta
		if float(pool_data.tick) >= PANIC_PULL_INTERVAL:
			pool_data.tick -= PANIC_PULL_INTERVAL
			for enemy in manager.targets_in_radius(center, radius):
				_pull_toward(enemy, center, pull_speed, 0.22)
				if sorrow != null:
					sorrow.call("add_erosion", enemy, 1, {"proc_depth": 1, "tag": &"dual_tearful_panic"})


func _disc(radius: float, col_a: Color, col_b: Color) -> MeshInstance3D:
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var node := MeshInstance3D.new()
	node.name = "DualRunicPool"
	node.mesh = BoonVfxStyle.ground_quad(radius * 1.42)
	node.material_override = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_DUAL_VORTEX, {
		"progress": 0.35,
		"fade": 0.88,
		"mode_pillar": 0.0,
		"time_offset": radius * 2.3,
		"color_a": col_a,
		"color_b": col_b,
		"intensity": 1.05 if not is_prism else 1.32,
	})
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	manager.player.get_parent().add_child(node)
	return node


func _prismatic_feedback(position: Vector3, col_a: Color = Color("b79aff"), col_b: Color = Color("69bfff")) -> void:
	var parent := manager.player.get_parent()
	if parent == null:
		return
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	BoonVfxStyle.spawn_volumetric_burst(parent, position, col_a, 0.72, 0.30, true)
	BoonVfxParticles.spawn_burst(
		parent, position, 16 if not is_prism else 22, 0.52,
		1.2, 3.2, 1.2, 3.4, 4.2, 0.052,
		col_a.lerp(Color.WHITE, 0.45), col_b, 2.2 if not is_prism else 3.0,
		position.x + position.z, 0.20, 3.8, 1.8)


func cleanup() -> void:
	if manager.changed.is_connected(_loadout_changed):
		manager.changed.disconnect(_loadout_changed)
	var fear := family(manager, "fear")
	for enemy in manager.enemies():
		manager.clear_status(enemy, GAZE)
		manager.clear_status(enemy, MIRE)
		manager.clear_status(enemy, TEARFUL_SLOW)
		if fear != null:
			fear.call("set_flaw_area_multiplier", enemy, GAZE, 1.0)
	_mire_nodes = _mire_nodes.filter(func(node): return is_instance_valid(node))
	for node in _mire_nodes:
		if is_instance_valid(node):
			node.queue_free()
	for entry in _pools:
		if is_instance_valid(entry.node):
			entry.node.queue_free()
	_mire_nodes.clear()
	_mire_zones.clear()
	_mire_tick_timers.clear()
	_panic_pools.clear()
	_pools.clear()
	_gazed.clear()
	_gaze_dwell.clear()
	_latent_before_death.clear()
	_deluge_tear_cd = 0.0
