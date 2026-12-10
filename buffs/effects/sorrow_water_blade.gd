class_name SorrowWaterBlade
extends Node3D
## Visible, swept, piercing homing crystal. One hit per Health; WORLD blocks it.
var manager: BoonManager
var source: Node
var damage := 14.0
var speed := 22.0
var remaining := 3.0
var boon_time_scale := 1.0
var _hits: Dictionary = {}
var _direction := Vector3.FORWARD


func _ready() -> void:
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var crystal := MeshInstance3D.new()
	crystal.name = "SorrowBladeCore"
	crystal.mesh = BoonVfxStyle.faceted_crystal_mesh(0.16, 0.92, 6, false, 0.28)
	var blade_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_CRYSTAL_PROJ, {
		"obsidian_color": Color(0.012, 0.05, 0.12, 1.0),
		"vein_color": ErosionStatus.CYAN,
		"rim_color": Color(0.86, 0.98, 1.0, 1.0),
		"vein_scale": 6.2,
		"vein_width": 0.32,
		"emission_strength": 2.4 if not is_prism else 3.3,
		"roughness_val": 0.10,
	})
	crystal.material_override = blade_mat
	crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crystal)

	# Swept hydro-obsidian side fins for razor-sharp silhouette in flight.
	for side in [-1.0, 1.0]:
		var fin := MeshInstance3D.new()
		fin.mesh = BoonVfxStyle.faceted_crystal_mesh(0.065, 0.56, 4, false, 0.24)
		fin.material_override = blade_mat
		fin.position = Vector3(side * 0.13, 0.0, 0.14)
		fin.rotation = Vector3(0.0, side * -0.26, side * 0.18)
		fin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fin)

	# Trailing fluid-caustic wake ribbon.
	var wake := BoonVfxStyle.build_wake_ribbon(1.35, 0.24, ErosionStatus.CYAN, 2.3 if not is_prism else 3.2)
	wake.position = Vector3(0.0, 0.0, 0.18)
	add_child(wake)
	manager.register_projectile(self)


func _physics_process(delta: float) -> void:
	if manager == null or not is_instance_valid(manager) or manager.health.is_dead():
		queue_free()
		return
	delta *= boon_time_scale
	remaining -= delta
	if remaining <= 0.0:
		queue_free()
		return
	var best: Node3D
	var nearest := INF
	for enemy: Node3D in manager.enemies():
		var health := manager.health_of(enemy)
		if not manager.is_enemy(enemy) or health.is_dead() or _hits.has(health.get_instance_id()):
			continue
		var point := enemy.global_position + Vector3.UP
		var distance := global_position.distance_squared_to(point)
		if distance < nearest and manager.line_clear(global_position, point):
			nearest = distance
			best = enemy
	if is_instance_valid(best):
		_direction = (best.global_position + Vector3.UP - global_position).normalized()
	var from := global_position
	var end := from + _direction * speed * delta
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, end, CollisionLayers.WORLD))
	if not wall.is_empty():
		end = wall.position
	for enemy: Node3D in manager.enemies():
		var health := manager.health_of(enemy)
		if not manager.is_enemy(enemy) or health.is_dead() or _hits.has(health.get_instance_id()):
			continue
		var point := enemy.global_position + Vector3.UP
		if Geometry3D.get_closest_point_to_segment(point, from, end).distance_to(point) <= 0.55 and manager.line_clear(from, point):
			_hits[health.get_instance_id()] = true
			manager.apply_damage(enemy, damage, {"tag": &"sorrow_water_blade", "proc_depth": 2})
	global_position = end
	if _direction.length_squared() > 0.001:
		look_at(end + _direction, Vector3.UP if absf(_direction.y) < 0.99 else Vector3.FORWARD)
	if not wall.is_empty():
		queue_free()
