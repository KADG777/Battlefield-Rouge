class_name PrismScorchTrail
extends Node3D
## High-temperature crystalline prism scorch strip left on floors/walls by
## Laser H4 (`laser_scorch_trail`). Lasts 3.0s, deals 45% beam DPS (deduped
## across overlapping segments) and slows enemies by 25% (move scale 0.75).

const DEFAULT_LIFETIME := 3.0
const DPS_RATIO := 0.45
const SLOW_SCALE := 0.75
const SLOW_SOURCE := &"laser_scorch_trail"
const ZONE_RADIUS := 1.45
const DAMAGE_TICK := 0.1
const LAYER_STEP_Y := 0.0008
const LAYER_SLOTS := 16

static var _layer_seq := 0

var owner_actor: Node
var owner_team := 0
var dps := 32.4
var lifetime := DEFAULT_LIFETIME
var remaining := DEFAULT_LIFETIME
var surface_normal := Vector3.UP
var boon_hook: Callable
var _tick_accum := 0.0
var _slowed_enemies: Dictionary = {} # instance_id -> WeakRef
var _inside_health_ids: Dictionary = {} # health instance_id -> true
var _scorch_mat: ShaderMaterial
var _heat_mat: ShaderMaterial
var _crystal_mat: ShaderMaterial
var _sliver_nodes: Array[MeshInstance3D] = []
var _ember_nodes: Array[MeshInstance3D] = []
var _ember_phases: PackedFloat32Array = PackedFloat32Array()
var _phase := 0.0
var _dedup_owner: RefCounted


func setup(p_pos: Vector3, p_normal: Vector3, p_owner: Node, p_dps: float,
		p_lifetime := DEFAULT_LIFETIME, p_boon_hook: Callable = Callable(),
		p_dedup_owner: RefCounted = null) -> void:
	top_level = true
	process_mode = Node.PROCESS_MODE_PAUSABLE
	surface_normal = p_normal.normalized() if p_normal.length_squared() > 0.0001 else Vector3.UP
	owner_actor = p_owner
	owner_team = int(p_owner.get("team")) if p_owner != null and "team" in p_owner else 0
	dps = maxf(p_dps, 0.0)
	lifetime = maxf(p_lifetime, 0.1)
	remaining = lifetime
	boon_hook = p_boon_hook
	_dedup_owner = p_dedup_owner

	var basis := EnergyHammerVfx._align_y_basis(surface_normal)
	global_transform = Transform3D(basis, p_pos + surface_normal * 0.025)
	_build_visual()


func refresh(new_dps: float, new_lifetime := DEFAULT_LIFETIME) -> void:
	dps = maxf(dps, new_dps)
	lifetime = maxf(new_lifetime, 0.1)
	remaining = lifetime


func _build_visual() -> void:
	var p := WeaponVFXStyle.params()
	var is_arc := WeaponVFXStyle.is_deadzone_arc()

	# 1. Seamless world-space molten basalt-lava scorch decal (no violet/cyan rim ring)
	_layer_seq = (_layer_seq + 1) % LAYER_SLOTS
	var layer_offset := float(_layer_seq) * LAYER_STEP_Y

	_scorch_mat = ShaderMaterial.new()
	_scorch_mat.shader = WeaponVFXStyle.SH_SCORCH
	_scorch_mat.set_shader_parameter("mode", 0.0)
	_scorch_mat.set_shader_parameter("char_color", Color(0.042, 0.018, 0.014, 1.0))
	_scorch_mat.set_shader_parameter("outer_ember", Color(0.98, 0.16, 0.03, 1.0) if is_arc else Color(0.92, 0.14, 0.03, 1.0))
	_scorch_mat.set_shader_parameter("mid_ember", Color(1.0, 0.48, 0.08, 1.0))
	_scorch_mat.set_shader_parameter("core_ember", Color(1.0, 0.94, 0.74, 1.0))
	_scorch_mat.set_shader_parameter("prism_accent", Color(0.95, 0.22, 0.05, 1.0))
	_scorch_mat.set_shader_parameter("hdr_peak", 6.8 * float(p["hdr_scale"]))
	_scorch_mat.set_shader_parameter("life_ratio", 1.0)
	_scorch_mat.set_shader_parameter("pulse_phase", fmod(global_position.x * 3.7 + global_position.z * 5.1, 40.0))

	var slab := MeshInstance3D.new()
	slab.name = "ScorchSlab"
	slab.mesh = WeaponVFXStyle.unit_plane_mesh()
	slab.scale = Vector3(ZONE_RADIUS * 2.05, 1.0, ZONE_RADIUS * 2.05)
	slab.position = Vector3(0.0, 0.015 + layer_offset, 0.0)
	slab.material_override = _scorch_mat
	slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(slab)

	# 2. Rising refractive heat-shimmer veil above molten fissures
	_heat_mat = ShaderMaterial.new()
	_heat_mat.shader = WeaponVFXStyle.SH_HEAT
	_heat_mat.set_shader_parameter("tint_color", Color(1.0, 0.36, 0.09))
	_heat_mat.set_shader_parameter("core_color", Color(1.0, 0.84, 0.46))
	_heat_mat.set_shader_parameter("distortion_strength", 0.012)
	_heat_mat.set_shader_parameter("heat_intensity", 0.78)
	_heat_mat.set_shader_parameter("plume_speed", 3.4)
	_heat_mat.set_shader_parameter("glow_amount", 1.65 * float(p["hdr_scale"]))

	var heat_plume := MeshInstance3D.new()
	heat_plume.name = "ScorchHeatWave"
	heat_plume.mesh = WeaponVFXStyle.muzzle_plume_mesh()
	heat_plume.rotation.x = PI * 0.5
	heat_plume.position = Vector3(0.0, 0.02 + layer_offset, 0.0)
	heat_plume.scale = Vector3(ZONE_RADIUS * 1.05, ZONE_RADIUS * 1.05, 0.78)
	heat_plume.material_override = _heat_mat
	heat_plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(heat_plume)

	# 3. Charred obsidian splinters with molten ember rim and amber fissures
	_crystal_mat = WeaponVFXStyle.make_crystal_shard_material(
		Color(0.96, 0.28, 0.06),
		Color(1.0, 0.64, 0.16),
		Color(0.045, 0.020, 0.016, 1.0),
		1.25,
		"scorch_crystal"
	)
	var angle_seed := fmod(absf(global_position.x * 1.93 + global_position.z * 2.71), TAU)
	for i in 4:
		var angle := TAU * float(i) / 4.0 + 0.45 + angle_seed
		var sliver := MeshInstance3D.new()
		sliver.mesh = WeaponVFXStyle.obsidian_shard_mesh(i % 3)
		sliver.position = Vector3(cos(angle) * ZONE_RADIUS * 0.48, 0.11, sin(angle) * ZONE_RADIUS * 0.48)
		sliver.rotation = Vector3(0.24 * sin(angle), angle, -0.24 * cos(angle))
		sliver.scale = Vector3(0.14, 0.26, 0.12)
		sliver.material_override = _crystal_mat
		sliver.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sliver)
		_sliver_nodes.append(sliver)

	# 4. Rising glowing ember sparks drifting off the molten floor
	var ember_mat := WeaponVFXStyle.make_ballistic_material(
		Color(1.0, 0.56, 0.14), float(p["impact_hdr"]) * 0.9, 0.0, 0.6, 0.55, "scorch_ember"
	)
	for k in 5:
		var ang := TAU * float(k) / 5.0 + 0.2
		var em := MeshInstance3D.new()
		em.mesh = WeaponVFXStyle.cross_streak_mesh()
		em.material_override = ember_mat
		em.rotation.x = PI * 0.5
		em.scale = Vector3(0.022, 0.022, 0.16)
		em.position = Vector3(cos(ang) * ZONE_RADIUS * 0.36, 0.12 + float(k) * 0.09, sin(ang) * ZONE_RADIUS * 0.36)
		em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(em)
		_ember_nodes.append(em)
		_ember_phases.append(float(k) * 0.21)


func _exit_tree() -> void:
	_release_all_slows()


func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return
	step(delta)


func step(delta: float) -> void:
	if not is_inside_tree():
		return
	remaining = maxf(remaining - delta, 0.0)
	if remaining <= 0.0001:
		_release_all_slows()
		queue_free()
		return
	_phase += delta * 4.5
	var life_ratio := clampf(remaining / maxf(lifetime, 0.1), 0.0, 1.0)
	if _scorch_mat != null:
		_scorch_mat.set_shader_parameter("life_ratio", life_ratio)
	if _heat_mat != null:
		_heat_mat.set_shader_parameter("heat_intensity", 0.78 * life_ratio)
	var sliver_vis := clampf(life_ratio / 0.30, 0.0, 1.0)
	for sliver in _sliver_nodes:
		sliver.scale = Vector3(0.14, 0.26, 0.12) * sliver_vis
		sliver.position.y = 0.11 * sliver_vis
	for k in _ember_nodes.size():
		var ph := fposmod(_ember_phases[k] + _phase * 0.18, 1.0)
		var em := _ember_nodes[k]
		em.position.y = 0.06 + ph * 0.72
		var sc := sin(ph * PI) * life_ratio
		em.scale = Vector3(0.022 * sc, 0.022 * sc, 0.18 * maxf(sc, 0.05))

	var inside := _query_targets()
	_inside_health_ids.clear()
	for hid in inside:
		_inside_health_ids[hid] = true
	_sync_slows(inside)

	_tick_accum += delta
	while _tick_accum >= DAMAGE_TICK - 0.0001:
		_tick_accum -= DAMAGE_TICK
		_apply_tick_damage(inside, DAMAGE_TICK)


func _query_targets() -> Dictionary:
	var targets: Dictionary = {}
	var world := get_world_3d()
	if world == null or world.direct_space_state == null:
		return targets
	var shape := SphereShape3D.new()
	shape.radius = ZONE_RADIUS
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, global_position + surface_normal * 0.85)
	params.collision_mask = CollisionLayers.HITBOXES
	var hits := world.direct_space_state.intersect_shape(params, 24)
	for hit in hits:
		var collider: Object = hit.get("collider")
		if not (collider is Hitbox):
			continue
		var hitbox := collider as Hitbox
		if hitbox.health == null or hitbox.health.is_dead():
			continue
		if hitbox.health.team == owner_team:
			continue
		var hid := hitbox.health.get_instance_id()
		if not targets.has(hid):
			targets[hid] = hitbox
	return targets


func _sync_slows(inside: Dictionary) -> void:
	var active_ids: Dictionary = {}
	for hid in inside:
		var raw_hitbox: Variant = inside[hid]
		if not is_instance_valid(raw_hitbox) or not (raw_hitbox is Hitbox):
			continue
		var hitbox := raw_hitbox as Hitbox
		if hitbox.health == null:
			continue
		var actor := hitbox.health.get_parent()
		if actor != null and actor.has_method("set_external_slow"):
			var aid := actor.get_instance_id()
			active_ids[aid] = true
			actor.call("set_external_slow", SLOW_SOURCE, SLOW_SCALE)
			_slowed_enemies[aid] = weakref(actor)

	var to_remove: Array = []
	for aid in _slowed_enemies.keys():
		if not active_ids.has(aid):
			var actor_ref = (_slowed_enemies[aid] as WeakRef).get_ref()
			if is_instance_valid(actor_ref) and actor_ref.has_method("clear_external_slow"):
				if _dedup_owner == null or not _dedup_owner.has_method("is_enemy_in_other_scorch") \
						or not bool(_dedup_owner.call("is_enemy_in_other_scorch", self, aid)):
					actor_ref.call("clear_external_slow", SLOW_SOURCE)
			to_remove.append(aid)
	for aid in to_remove:
		_slowed_enemies.erase(aid)


func has_slowed_enemy(actor_id: int) -> bool:
	return _slowed_enemies.has(actor_id)


func contains_health(health_id: int) -> bool:
	return _inside_health_ids.has(health_id)


func _release_all_slows() -> void:
	_inside_health_ids.clear()
	for aid in _slowed_enemies.keys():
		var actor_ref = (_slowed_enemies[aid] as WeakRef).get_ref()
		if is_instance_valid(actor_ref) and actor_ref.has_method("clear_external_slow"):
			if _dedup_owner == null or not _dedup_owner.has_method("is_enemy_in_other_scorch") \
					or not bool(_dedup_owner.call("is_enemy_in_other_scorch", self, aid)):
				actor_ref.call("clear_external_slow", SLOW_SOURCE)
	_slowed_enemies.clear()


func _apply_tick_damage(inside: Dictionary, dt: float) -> void:
	var tick_dmg := dps * dt
	if tick_dmg <= 0.0:
		return
	var src: Node = owner_actor if is_instance_valid(owner_actor) else null
	for hid in inside:
		if _dedup_owner != null and _dedup_owner.has_method("claim_scorch_damage_tick"):
			if not bool(_dedup_owner.call("claim_scorch_damage_tick", self, hid)):
				continue
		var raw_hitbox: Variant = inside[hid]
		if not is_instance_valid(raw_hitbox) or not (raw_hitbox is Hitbox):
			continue
		var hitbox := raw_hitbox as Hitbox
		if hitbox.health == null or hitbox.health.is_dead():
			continue
		var target_node := hitbox.health.get_parent()
		var hit_pos := hitbox.global_position
		var ctx := {
			"kind": &"gun",
			"tag": &"laser_scorch_trail",
			"proc_depth": 1,
			"source": src,
			"target": target_node,
			"health": hitbox.health,
			"hitbox": hitbox,
			"position": hit_pos,
			"direction": surface_normal,
			"damage": tick_dmg,
			"base_damage": tick_dmg,
			"body_part": Hitbox.BodyPart.BODY,
			"critical": false,
			"critical_multiplier": 1.0,
			"cancelled": false,
			"damage_scaled": true,
			"beam": true,
		}
		if boon_hook.is_valid():
			boon_hook.call(&"hit_before", ctx)
		var hp_before := hitbox.health.health
		var dealt := 0.0 if ctx.cancelled else hitbox.apply_hit_at(maxf(ctx.damage, 0.0), src, hit_pos, surface_normal, false, ctx)
		var health_valid := is_instance_valid(hitbox) and is_instance_valid(hitbox.health)
		ctx.dealt = minf(dealt, hp_before)
		ctx.killed = (not health_valid and hp_before > 0.0 and dealt > 0.0) or (health_valid and hitbox.health.is_dead())
		if boon_hook.is_valid():
			boon_hook.call(&"hit_after", ctx)
