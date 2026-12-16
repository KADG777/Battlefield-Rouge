class_name FearFlipTile
extends AnimatableBody3D
## A warned bridge segment physically rotates away; it never teleports actors.
signal flipped
signal restored
@export var warnings_enabled := true
var elapsed := -1.0
var warning_time := 0.85
var open_time := 2.4
var warning: MeshInstance3D
var alarm: AudioStreamPlayer3D
var size := Vector3(4.0, 0.45, 3.8)
var stone_material: Material
var _restore_nav_group := false
var _nav_obstacle: NavigationObstacle3D
var _terrain_barrier: StaticBody3D
var _hazard_active := false

func _ready() -> void:
	collision_layer = CollisionLayers.WORLD
	collision_mask = 0
	add_to_group("navigation_geometry")
	set_meta("walkable_surface", true)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	add_child(shape)
	var slab := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	slab.mesh = mesh
	if stone_material == null:
		var stone := StandardMaterial3D.new()
		stone.albedo_color = Color(0.84, 0.82, 0.9)
		stone.roughness = 0.8
		stone_material = stone
	slab.material_override = stone_material
	add_child(slab)
	warning = MeshInstance3D.new()
	var edge := BoxMesh.new()
	edge.size = Vector3(size.x, 0.012, size.z)
	warning.mesh = edge
	warning.position.y = size.y * 0.5 + 0.009
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.42, 0.15, 0.7, 0.35)
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.emission_enabled = true
	glow.emission = Color(0.5, 0.12, 0.9)
	glow.emission_energy_multiplier = 1.8
	warning.material_override = glow
	add_child(warning)
	warning.hide()
	alarm = AudioStreamPlayer3D.new()
	alarm.stream = ProceduralAudio.generate("enemy_shot")
	alarm.pitch_scale = 1.8
	alarm.volume_db = -13.0
	add_child(alarm)
	_build_dynamic_hazards()


func _build_dynamic_hazards() -> void:
	# Keep both runtime hazards top_level so they remain horizontally aligned
	# over the void opening even while the visual slab rotates 90 degrees.
	_nav_obstacle = NavigationObstacle3D.new()
	_nav_obstacle.name = "FlipNavObstacle"
	_nav_obstacle.top_level = true
	_nav_obstacle.avoidance_enabled = false
	_nav_obstacle.affect_navigation_mesh = false
	_nav_obstacle.radius = maxf(size.x, size.z) * 0.5 + 0.25
	_nav_obstacle.height = 2.4
	var hx := size.x * 0.5 + 0.12
	var hz := size.z * 0.5 + 0.12
	_nav_obstacle.vertices = PackedVector3Array([
		Vector3(-hx, 0.0, -hz),
		Vector3(hx, 0.0, -hz),
		Vector3(hx, 0.0, hz),
		Vector3(-hx, 0.0, hz),
	])
	add_child(_nav_obstacle)

	_terrain_barrier = StaticBody3D.new()
	_terrain_barrier.name = "FlipTerrainBarrier"
	_terrain_barrier.top_level = true
	_terrain_barrier.collision_layer = CollisionLayers.NONE
	_terrain_barrier.collision_mask = CollisionLayers.NONE
	_terrain_barrier.set_meta("walkable_surface", false)
	_terrain_barrier.set_meta("flip_tile_hazard", true)
	var b_shape := CollisionShape3D.new()
	var b_box := BoxShape3D.new()
	b_box.size = Vector3(size.x + 0.16, 2.6, size.z + 0.16)
	b_shape.shape = b_box
	_terrain_barrier.add_child(b_shape)
	add_child(_terrain_barrier)
	_sync_hazard_transforms()


func _sync_hazard_transforms() -> void:
	if not is_inside_tree():
		return
	var origin := global_position
	var flat_basis := Basis(Vector3.UP, global_rotation.y)
	if is_instance_valid(_nav_obstacle):
		_nav_obstacle.global_transform = Transform3D(flat_basis, origin + Vector3.UP * (size.y * 0.5))
	if is_instance_valid(_terrain_barrier):
		_terrain_barrier.global_transform = Transform3D(flat_basis, origin + Vector3.UP * 0.95)


func _set_open_hazards(active: bool) -> void:
	_hazard_active = active
	_sync_hazard_transforms()
	if is_instance_valid(_nav_obstacle):
		_nav_obstacle.avoidance_enabled = active
	if is_instance_valid(_terrain_barrier):
		_terrain_barrier.collision_layer = CollisionLayers.ENEMY_TERRAIN_BOUNDARY if active else CollisionLayers.NONE


func set_navigation_map(nav_map: RID) -> void:
	if is_instance_valid(_nav_obstacle) and nav_map.is_valid():
		_nav_obstacle.set_navigation_map(nav_map)


func is_open() -> bool:
	return _hazard_active


func get_nav_obstacle() -> NavigationObstacle3D:
	return _nav_obstacle


func get_terrain_barrier() -> StaticBody3D:
	return _terrain_barrier

func trigger() -> bool:
	if elapsed >= 0.0:
		return false
	elapsed = 0.0
	warning.visible = warnings_enabled
	if warnings_enabled:
		alarm.play()
	return true

func set_warnings_enabled(enabled: bool) -> void:
	warnings_enabled = enabled
	if is_instance_valid(warning):
		warning.visible = enabled and elapsed >= 0.0 and elapsed < warning_time
	if not enabled and is_instance_valid(alarm):
		alarm.stop()

func _physics_process(delta: float) -> void:
	if elapsed < 0.0:
		return
	var previous := elapsed
	elapsed += delta
	warning.visible = warnings_enabled and elapsed < warning_time
	if previous < warning_time and elapsed >= warning_time:
		set_meta("walkable_surface", false)
		_restore_nav_group = is_in_group("navigation_geometry")
		if _restore_nav_group:
			remove_from_group("navigation_geometry")
		_set_open_hazards(true)
		flipped.emit()
	if elapsed < warning_time:
		rotation.z = 0.018 * sin(elapsed * 42.0)
	elif elapsed < warning_time + 0.25:
		rotation.z = smoothstep(warning_time, warning_time + 0.25, elapsed) * PI * 0.5
	elif elapsed < warning_time + open_time:
		rotation.z = PI * 0.5
	else:
		rotation.z = (1.0 - smoothstep(warning_time + open_time, warning_time + open_time + 0.55, elapsed)) * PI * 0.5
	if elapsed > warning_time + open_time + 0.55:
		rotation.z = 0.0
		elapsed = -1.0
		set_meta("walkable_surface", true)
		if _restore_nav_group:
			add_to_group("navigation_geometry")
		_restore_nav_group = false
		_set_open_hazards(false)
		restored.emit()

func _exit_tree() -> void:
	if is_instance_valid(_nav_obstacle):
		_nav_obstacle.avoidance_enabled = false
	if is_instance_valid(_terrain_barrier):
		_terrain_barrier.collision_layer = CollisionLayers.NONE
	if is_instance_valid(alarm):
		alarm.stop()
		alarm.stream = null
