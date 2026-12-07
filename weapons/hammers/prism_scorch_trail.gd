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
var _vein_mat: StandardMaterial3D
var _base_mat: StandardMaterial3D
var _crystal_mat: StandardMaterial3D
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
	# Faceted dark volcanic obsidian hexagonal prism scorch slab
	_base_mat = EnergyHammerVfx._make_obsidian_mat(Color(0.28, 0.14, 0.46), 0.22)
	_base_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_base_mat.albedo_color = Color(0.032, 0.034, 0.052, 0.92)

	var slab_mesh := CylinderMesh.new()
	slab_mesh.top_radius = ZONE_RADIUS * 0.72
	slab_mesh.bottom_radius = ZONE_RADIUS * 0.84
	slab_mesh.height = 0.035
	slab_mesh.radial_segments = 6
	slab_mesh.rings = 1
	var slab := MeshInstance3D.new()
	slab.name = "ScorchSlab"
	slab.mesh = slab_mesh
	slab.material_override = _base_mat
	slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(slab)

	# Crisp crystalline gold-amber prism fissures inlaid in the obsidian slab
	_vein_mat = EnergyHammerVfx._make_prism_mat(Color(0.95, 0.64, 0.24, 0.62), EnergyHammerVfx.PRISM_GOLD, 1.3, true)
	var vein_mesh := BoxMesh.new()
	vein_mesh.size = Vector3(0.028, 0.042, ZONE_RADIUS * 1.38)
	for i in 3:
		var vein := MeshInstance3D.new()
		vein.mesh = vein_mesh
		vein.position = Vector3(0.0, 0.022, 0.0)
		vein.rotation.y = float(i) * (PI / 3.0) + 0.25
		vein.material_override = _vein_mat
		vein.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(vein)

	# Delicate iridescent cyan-violet prism boundary hex seam
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = ZONE_RADIUS * 0.81
	ring_mesh.outer_radius = ZONE_RADIUS * 0.855
	ring_mesh.rings = 6
	ring_mesh.ring_segments = 4
	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh
	ring.position = Vector3(0.0, 0.02, 0.0)
	ring.scale = Vector3(1.0, 0.25, 1.0)
	ring.material_override = EnergyHammerVfx._make_prism_mat(Color(0.32, 0.82, 0.98, 0.56), EnergyHammerVfx.PRISM_CYAN, 1.1, true)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)

	# Tiny rising prism crystal slivers along the scorch perimeter
	_crystal_mat = EnergyHammerVfx._make_prism_mat(Color(0.58, 0.36, 0.96, 0.64), EnergyHammerVfx.PRISM_CYAN, 1.2, true)
	var sliver_mesh := EnergyHammerVfx._octa_crystal_mesh(0.055, 0.26)
	for i in 5:
		var angle := TAU * float(i) / 5.0 + 0.3
		var sliver := MeshInstance3D.new()
		sliver.mesh = sliver_mesh
		sliver.position = Vector3(cos(angle) * ZONE_RADIUS * 0.52, 0.13, sin(angle) * ZONE_RADIUS * 0.52)
		sliver.rotation = Vector3(0.18 * sin(angle), angle, -0.18 * cos(angle))
		sliver.material_override = _crystal_mat
		sliver.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sliver)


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
	var fade := clampf(remaining / 0.5, 0.0, 1.0)
	if _base_mat != null:
		_base_mat.albedo_color.a = 0.86 * fade
	if _vein_mat != null:
		_vein_mat.albedo_color.a = (0.76 + 0.16 * sin(_phase)) * fade
	if _crystal_mat != null:
		_crystal_mat.albedo_color.a = 0.82 * fade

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
		var hitbox := inside[hid] as Hitbox
		if not is_instance_valid(hitbox) or hitbox.health == null:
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
	for hid in inside:
		if _dedup_owner != null and _dedup_owner.has_method("claim_scorch_damage_tick"):
			if not bool(_dedup_owner.call("claim_scorch_damage_tick", self, hid)):
				continue
		var hitbox := inside[hid] as Hitbox
		if not is_instance_valid(hitbox) or hitbox.health == null or hitbox.health.is_dead():
			continue
		var target_node := hitbox.health.get_parent()
		var hit_pos := hitbox.global_position
		var ctx := {
			"kind": &"gun",
			"tag": &"laser_scorch_trail",
			"proc_depth": 1,
			"source": owner_actor,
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
		var dealt := 0.0 if ctx.cancelled else hitbox.apply_hit_at(maxf(ctx.damage, 0.0), owner_actor, hit_pos, surface_normal, false, ctx)
		ctx.dealt = minf(dealt, hp_before)
		ctx.killed = hitbox.health != null and hitbox.health.is_dead()
		if boon_hook.is_valid():
			boon_hook.call(&"hit_after", ctx)
