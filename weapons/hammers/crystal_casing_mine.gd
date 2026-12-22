class_name CrystalCasingMine
extends Node3D
## High-temp obsidian-gold crystal casing mine spawned by Gatling H4
## (`gatling_casing_mines`). Tossed near player feet/front, arms briefly,
## triggers on enemy proximity, and detonates for 55 AoE damage.

const BASE_DAMAGE := 55.0
const TRIGGER_RADIUS := 2.2
const BLAST_RADIUS := 3.8
const ARM_DELAY := 0.15
const LIFETIME := 14.0
const GRAVITY := 18.0

var owner_actor: Node
var owner_team := 0
var damage := BASE_DAMAGE
var boon_hook: Callable
var on_kill_callback: Callable
var armed := false
var detonated := false
var _age := 0.0
var _velocity := Vector3.ZERO
var _grounded := false
var _pulse_phase := 0.0
var _core_mat: ShaderMaterial
var _ring_mat: ShaderMaterial
var _ring_mesh_node: MeshInstance3D
var _body_root: Node3D
var _core_flash: MeshInstance3D
var _core_flash_mat: ShaderMaterial


func setup(p_origin: Vector3, p_velocity: Vector3, p_owner: Node, p_damage: float,
		p_boon_hook: Callable = Callable(), p_on_kill: Callable = Callable()) -> void:
	top_level = true
	process_mode = Node.PROCESS_MODE_PAUSABLE
	global_position = p_origin
	_velocity = p_velocity
	owner_actor = p_owner
	owner_team = int(p_owner.get("team")) if p_owner != null and "team" in p_owner else 0
	damage = maxf(p_damage, 1.0)
	boon_hook = p_boon_hook
	on_kill_callback = p_on_kill
	_build_visual()


func _build_visual() -> void:
	var p := WeaponVFXStyle.params()
	var is_arc := WeaponVFXStyle.is_deadzone_arc()
	_body_root = Node3D.new()
	_body_root.name = "ObsidianCasing"
	add_child(_body_root)

	# 1. Physical obsidian-crystal hexagonal mine housing with pulsing internal magma fractures
	_core_mat = WeaponVFXStyle.make_crystal_shard_material(
		Color(0.32, 0.82, 1.0) if is_arc else Color(1.0, 0.68, 0.24),
		Color(1.0, 0.42, 0.12) if is_arc else Color(1.0, 0.72, 0.22),
		Color(0.028, 0.030, 0.042, 1.0),
		1.45
	)
	_core_mat.set_shader_parameter("vein_scale", 4.2)
	_core_mat.set_shader_parameter("vein_width", 0.058)
	_core_mat.set_shader_parameter("pulse_speed", 6.5)

	var body_mesh := CylinderMesh.new()
	body_mesh.top_radius = 0.16
	body_mesh.bottom_radius = 0.23
	body_mesh.height = 0.13
	body_mesh.radial_segments = 6
	body_mesh.rings = 1
	var body := MeshInstance3D.new()
	body.mesh = body_mesh
	body.position = Vector3(0.0, 0.065, 0.0)
	body.material_override = _core_mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body_root.add_child(body)

	# Brushed-gold chamfered locking band
	var collar_mesh := TorusMesh.new()
	collar_mesh.inner_radius = 0.155
	collar_mesh.outer_radius = 0.195
	collar_mesh.rings = 12
	collar_mesh.ring_segments = 6
	var collar := MeshInstance3D.new()
	collar.mesh = collar_mesh
	collar.position = Vector3(0.0, 0.115, 0.0)
	collar.material_override = EnergyHammerVfx._make_gold_mat(0.75)
	collar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body_root.add_child(collar)

	# Central faceted high-temp crystal spire
	var spire := MeshInstance3D.new()
	spire.mesh = WeaponVFXStyle.obsidian_shard_mesh(0)
	spire.position = Vector3(0.0, 0.21, 0.0)
	spire.scale = Vector3(0.24, 0.34, 0.24)
	spire.material_override = WeaponVFXStyle.make_crystal_shard_material(
		Color(1.0, 0.86, 0.42),
		Color(1.0, 0.94, 0.72),
		Color(0.08, 0.04, 0.02, 1.0),
		2.2
	)
	spire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body_root.add_child(spire)

	# Soft pulsing HDR beacon glint above the core spire
	_core_flash_mat = WeaponVFXStyle.make_impact_burst_material(
		Color(1.0, 0.34, 0.10), Color(1.0, 0.76, 0.24), Color(1.0, 0.98, 0.90),
		0.0, float(p["impact_hdr"]) * 0.75, true, 2.7
	)
	_core_flash_mat.set_shader_parameter("progress", 0.25)
	_core_flash = MeshInstance3D.new()
	_core_flash.mesh = WeaponVFXStyle.unit_quad_mesh()
	_core_flash.material_override = _core_flash_mat
	_core_flash.position = Vector3(0.0, 0.28, 0.0)
	_core_flash.scale = Vector3.ONE * 0.34
	_core_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body_root.add_child(_core_flash)

	# 2. Holographic shader radar & sonar scan perimeter halo (replaces polygonal torus!)
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = WeaponVFXStyle.SH_SCORCH
	_ring_mat.set_shader_parameter("mode", 1.0)
	_ring_mat.set_shader_parameter("outer_ember", Color(1.0, 0.36, 0.10))
	_ring_mat.set_shader_parameter("mid_ember", Color(1.0, 0.76, 0.26))
	_ring_mat.set_shader_parameter("core_ember", Color(1.0, 0.96, 0.84))
	_ring_mat.set_shader_parameter("prism_accent", Color(0.28, 0.86, 1.0))
	_ring_mat.set_shader_parameter("hdr_peak", 6.2 * float(p["hdr_scale"]))
	_ring_mat.set_shader_parameter("armed_amount", 0.35)

	_ring_mesh_node = MeshInstance3D.new()
	_ring_mesh_node.name = "ProximityHalo"
	_ring_mesh_node.mesh = WeaponVFXStyle.unit_plane_mesh()
	_ring_mesh_node.position = Vector3(0.0, 0.025, 0.0)
	_ring_mesh_node.scale = Vector3(TRIGGER_RADIUS * 2.15, 1.0, TRIGGER_RADIUS * 2.15)
	_ring_mesh_node.material_override = _ring_mat
	_ring_mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_mesh_node)


func _physics_process(delta: float) -> void:
	if get_tree().paused or detonated:
		return
	step(delta)


func step(delta: float) -> void:
	if detonated or not is_inside_tree():
		return
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	if not _grounded:
		_step_ballistic(delta)
	if not armed and _age >= ARM_DELAY:
		armed = true
	_pulse_phase += delta * (6.0 if armed else 2.2)
	if _core_mat != null:
		var pulse_e := (4.8 + 2.4 * sin(_pulse_phase)) * float(WeaponVFXStyle.params()["hdr_scale"])
		_core_mat.set_shader_parameter("vein_energy", pulse_e)
	if _core_flash_mat != null:
		_core_flash_mat.set_shader_parameter("progress", 0.22 + 0.18 * (0.5 - 0.5 * sin(_pulse_phase)))
	if _ring_mat != null:
		_ring_mat.set_shader_parameter("armed_amount", 1.0 if armed else 0.35)
		_ring_mat.set_shader_parameter("pulse_phase", _pulse_phase)
	if armed and _has_enemy_in_radius(TRIGGER_RADIUS):
		detonate()


func _step_ballistic(delta: float) -> void:
	var prev := global_position
	_velocity.y -= GRAVITY * delta
	var next := prev + _velocity * delta
	var space := get_world_3d().direct_space_state
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(prev + Vector3.UP * 0.08, next, CollisionLayers.WORLD)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			global_position = hit.position + hit.normal * 0.02
			_velocity = Vector3.ZERO
			_grounded = true
			return
	global_position = next
	if global_position.y <= 0.02 and _velocity.y < 0.0:
		# Fallback ground clamp in minimal test worlds without floor collider.
		global_position.y = 0.02
		_velocity = Vector3.ZERO
		_grounded = true


func _collect_enemy_hitboxes(radius: float) -> Dictionary:
	var targets: Dictionary = {}
	var world := get_world_3d()
	if world == null or world.direct_space_state == null:
		return targets
	var shape := SphereShape3D.new()
	shape.radius = radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * 0.45)
	params.collision_mask = CollisionLayers.HITBOXES
	var hits := world.direct_space_state.intersect_shape(params, 32)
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


func _has_enemy_in_radius(radius: float) -> bool:
	return not _collect_enemy_hitboxes(radius).is_empty()


func detonate() -> int:
	if detonated:
		return 0
	detonated = true
	var hit_count := 0
	var src: Node = owner_actor if is_instance_valid(owner_actor) else null
	var targets := _collect_enemy_hitboxes(BLAST_RADIUS)
	for hid in targets:
		var raw_hitbox: Variant = targets[hid]
		if not is_instance_valid(raw_hitbox) or not (raw_hitbox is Hitbox):
			continue
		var hitbox := raw_hitbox as Hitbox
		if hitbox.health == null or hitbox.health.is_dead():
			continue
		var target_node := hitbox.health.get_parent()
		var hit_pos := hitbox.global_position
		var push_dir := hit_pos - global_position
		if push_dir.length_squared() < 0.0001:
			push_dir = Vector3.FORWARD
		else:
			push_dir = push_dir.normalized()
		var ctx := {
			"kind": &"gun",
			"tag": &"gatling_casing_mine",
			"proc_depth": 1,
			"source": src,
			"target": target_node,
			"health": hitbox.health,
			"hitbox": hitbox,
			"position": hit_pos,
			"direction": push_dir,
			"damage": damage,
			"base_damage": damage,
			"body_part": Hitbox.BodyPart.BODY,
			"critical": false,
			"critical_multiplier": 1.0,
			"cancelled": false,
			"damage_scaled": true,
		}
		if boon_hook.is_valid():
			boon_hook.call(&"hit_before", ctx)
		var hp_before := hitbox.health.health
		var dealt := 0.0 if ctx.cancelled else hitbox.apply_hit_at(maxf(ctx.damage, 0.0), src, hit_pos, push_dir, false, ctx)
		var health_valid := is_instance_valid(hitbox) and is_instance_valid(hitbox.health)
		ctx.dealt = minf(dealt, hp_before)
		ctx.killed = (not health_valid and hp_before > 0.0 and dealt > 0.0) or (health_valid and hitbox.health.is_dead())
		if boon_hook.is_valid():
			boon_hook.call(&"hit_after", ctx)
		if dealt > 0.0:
			hit_count += 1
		if ctx.killed and on_kill_callback.is_valid():
			on_kill_callback.call(target_node)

	var parent_node := get_parent()
	if parent_node != null:
		EnergyHammerVfx.spawn_vent_shockwave(parent_node, global_position + Vector3.UP * 0.25,
			global_position + Vector3.UP * 0.25, BLAST_RADIUS * 0.78, 0.55)
	visible = false
	queue_free()
	return hit_count
