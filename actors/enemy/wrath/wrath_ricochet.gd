class_name WrathRicochet
extends Projectile
var bounces_left := 1
var bounce_count := 0
var _bolt_mesh: MeshInstance3D

static func launch(parent: Node3D, from: Vector3, direction: Vector3, owner_node: Node, amount := 10.0, speed_value := 18.0) -> WrathRicochet:
	var bullet := WrathRicochet.new()
	bullet.source = owner_node
	bullet.damage = amount
	bullet.speed = speed_value
	bullet.max_distance = 50.0
	bullet.tint = Projectile.realm_tint(&"wrath")
	if owner_node is CollisionObject3D:
		bullet.exclude.append(owner_node.get_rid())
	for box in owner_node.find_children("*", "Hitbox", true, false):
		bullet.exclude.append((box as Hitbox).get_rid())
	parent.add_child(bullet)
	bullet.global_position = from
	bullet.look_at(from + direction, Vector3.UP if absf(direction.y) < 0.99 else Vector3.FORWARD)
	Events.projectile_registered.emit(bullet)
	return bullet

func _ready() -> void:
	super._ready()
	EnemyVfxStyle.strip_plastic_projectile_visuals(self, Color(1.0, 0.28, 0.06), 1.45, 2.8)
	var surge := EnemyVfxStyle.preset_surge()
	var t_scale := EnemyVfxStyle.trail_scale()

	_bolt_mesh = MeshInstance3D.new()
	_bolt_mesh.name = "VolcanicBoltCore"
	_bolt_mesh.mesh = EnemyVfxStyle.crystal_bolt_mesh(0.115 if surge < 0.5 else 0.135, 0.42, 0.36, 6)
	_bolt_mesh.material_override = EnemyVfxStyle.make_projectile_material(
		2, Color(1.0, 0.24, 0.03), Color(1.0, 0.86, 0.42), 0.13
	)
	_bolt_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt_mesh.position.z = -0.18
	add_child(_bolt_mesh)

	var tail := MeshInstance3D.new()
	tail.name = "EmberWake"
	tail.mesh = EnemyVfxStyle.crossed_trail_mesh(0.28 * (1.0 + 0.38 * surge), 1.25 * t_scale)
	tail.material_override = EnemyVfxStyle.make_trail_material(
		2, Color(1.0, 0.20, 0.02), Color(1.0, 0.88, 0.45), 0.39
	)
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tail.position.z = 0.05
	add_child(tail)

func _physics_process(delta: float) -> void:
	if boon_time_scale <= 0.0:
		return
	if is_instance_valid(_bolt_mesh):
		_bolt_mesh.rotate_z(delta * 9.0 * boon_time_scale)
	if bounces_left > 0:
		var from := global_position
		var direction := -global_basis.z
		var query := PhysicsRayQueryParameters3D.create(from, from + direction * speed * delta * boon_time_scale, MASK, exclude)
		query.collide_with_areas = true
		query.hit_from_inside = true
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		# A nearer hitbox or blade must resolve before a wall in the same sweep.
		if not hit.is_empty() and hit.collider is CollisionObject3D and (hit.collider as CollisionObject3D).collision_layer & CollisionLayers.WORLD:
			global_position = hit.position + hit.normal * 0.04
			direction = direction.bounce(hit.normal).normalized()
			look_at(global_position + direction, Vector3.UP if absf(direction.y) < 0.99 else Vector3.FORWARD)
			bounces_left -= 1
			bounce_count += 1
			if get_parent() != null:
				EnemyVfxStyle.spawn_ground_ripple(
					get_parent(), hit.position, 0.85, 4,
					Color(1.0, 0.22, 0.03), Color(1.0, 0.86, 0.42), Color(0.05, 0.015, 0.01), 0.32
				)
	super._physics_process(delta)
