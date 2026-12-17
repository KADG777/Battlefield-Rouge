extends Node3D
## The glowing ellipses are the damage footprint. Their dark lips are safe.

const MELT := preload("res://assets/materials/wrath_kiln_melt.gdshader")
const DAMAGE := 12.0
const TICK_INTERVAL := 0.65
const NAV_BLOCKER_MARGIN := 0.16
const NAV_BLOCKER_SIDES := 16
const ENEMY_TRAP_MAX_FEET_Y := 0.32
const BEDS: Array[Vector4] = [
	Vector4(-6.5, 9.7, 2.55, 1.55),
	Vector4(5.0, -3.5, 1.85, 2.03),
	Vector4(-7.0, -13.2, 2.40, 1.70),
]

var player: Player
var beds: Array[Vector4] = BEDS
## When true (formal kiln ellipses), build ENEMY_TERRAIN_BOUNDARY blockers in
## `navigation_geometry` so NavMesh carves lava basins and self-driven AI stays out.
## Furnace terraces provide their own rectangular channel boundaries and set this false.
var build_nav_blockers := true
## Optional rectangular trench x-intervals (x_min, x_max) combined with trench_z_range
## so enemies knocked into recessed slag trench corners also trigger trap kills cleanly.
var trench_slots: Array = []
var trench_z_range := Vector2(-11.0, -6.0)
var _molten := ShaderMaterial.new()
var _lights: Array[OmniLight3D] = []
var _enemy_detectors: Array[Area3D] = []
var _clock := 0.0
var _until_tick := 0.0
var _deprived := false


func _ready() -> void:
	_molten.shader = MELT
	var basalt := StandardMaterial3D.new()
	basalt.albedo_color = Color("382a2d")
	basalt.roughness = 0.92
	basalt.vertex_color_use_as_albedo = true
	for i in beds.size():
		var bed: Vector4 = beds[i]
		var basin := Node3D.new()
		basin.position = Vector3(bed.x, 0.0, bed.y)
		add_child(basin)
		var radii := Vector2(bed.z, bed.w)
		_add_mesh(basin, _surface(radii), _molten)
		_add_mesh(basin, _lip(radii), basalt)
		if build_nav_blockers:
			_add_nav_blocker(basin, radii)
		_add_enemy_detector(basin, bed, i)
		var glow := OmniLight3D.new()
		glow.position.y = 0.66
		glow.light_color = Color("ff6940")
		glow.light_energy = 0.72
		glow.light_specular = 0.24
		glow.omni_range = maxf(5.0, radii.length() * 1.35)
		basin.add_child(glow)
		_lights.append(glow)


func set_deprivation(active: bool) -> void:
	_deprived = active
	_molten.set_shader_parameter("heat", 0.0 if active else 1.0)
	for glow in _lights:
		glow.visible = not active
	_until_tick = 0.0
	set_physics_process(not active)


func _physics_process(delta: float) -> void:
	_clock += delta
	_molten.set_shader_parameter("flow_time", _clock)
	_until_tick = maxf(0.0, _until_tick - delta)
	_process_enemy_traps()
	if _until_tick > 0.0 or not is_instance_valid(player) or player.health.is_dead() or not player.is_on_floor():
		return
	var feet := to_local(player.global_position)
	if feet.y > 0.18:
		return
	for bed: Vector4 in beds:
		var offset := (Vector2(feet.x, feet.z) - Vector2(bed.x, bed.y)) / Vector2(bed.z, bed.w)
		if offset.length_squared() <= 1.0:
			_until_tick = TICK_INTERVAL
			player.health.apply_damage(DAMAGE, Hitbox.BodyPart.BODY, null, {"tag": &"lava"})
			return


func _process_enemy_traps() -> void:
	if _deprived or _enemy_detectors.is_empty():
		return
	var killed_ids: Dictionary = {}
	for detector: Area3D in _enemy_detectors:
		if not is_instance_valid(detector):
			continue
		for body in detector.get_overlapping_bodies():
			if not (body is Enemy):
				continue
			var enemy := body as Enemy
			var eid := enemy.get_instance_id()
			if killed_ids.has(eid) or enemy.health == null or enemy.health.is_dead():
				continue
			if enemy.is_boss or enemy.is_flying:
				continue
			var feet := to_local(enemy.global_position)
			if not _is_enemy_in_lava(feet):
				continue
			killed_ids[eid] = true
			_trigger_enemy_lava_trap(enemy)


func _is_enemy_in_lava(feet: Vector3) -> bool:
	if feet.y > ENEMY_TRAP_MAX_FEET_Y:
		return false
	for bed: Vector4 in beds:
		var offset := (Vector2(feet.x, feet.z) - Vector2(bed.x, bed.y)) / Vector2(bed.z, bed.w)
		if offset.length_squared() <= 1.06:
			return true
	if not trench_slots.is_empty() and feet.z >= trench_z_range.x - 0.15 and feet.z <= trench_z_range.y + 0.15:
		for slot: Vector2 in trench_slots:
			if feet.x >= slot.x - 0.15 and feet.x <= slot.y + 0.15:
				return true
	return false


func _trigger_enemy_lava_trap(enemy: Enemy) -> void:
	var parent_node := get_parent()
	if parent_node != null:
		LavaTrapVfx.spawn(parent_node, enemy.global_position)
	var killer: Node = player if is_instance_valid(player) else null
	var fatal := maxf(enemy.health.health + enemy.health.shield_points + 9999.0, 99999.0)
	enemy.health.apply_damage(fatal, Hitbox.BodyPart.BODY, killer, {
		"environmental_fatal": true,
		"true_damage": true,
		"tag": &"lava_trap",
		"lava_trap_kill": true,
	})


func _add_nav_blocker(basin: Node3D, radii: Vector2) -> void:
	var rx := radii.x + NAV_BLOCKER_MARGIN
	var rz := radii.y + NAV_BLOCKER_MARGIN
	# 1. Recast non-carving NavMesh exclusion so agent_radius erosion adds concentric
	# capsule clearance around the physical rim barrier without shrinking knockback traps.
	var carver := NavigationObstacle3D.new()
	carver.name = "LavaNavCarver"
	carver.affect_navigation_mesh = true
	carver.carve_navigation_mesh = false
	carver.avoidance_enabled = false
	carver.height = 1.6
	var outline := PackedVector3Array()
	for side in NAV_BLOCKER_SIDES:
		var angle := TAU * float(side) / float(NAV_BLOCKER_SIDES)
		outline.append(Vector3(cos(angle) * rx, 0.0, sin(angle) * rz))
	carver.vertices = outline
	carver.add_to_group("navigation_geometry")
	basin.add_child(carver)
	# 2. Physics rim barrier on ENEMY_TERRAIN_BOUNDARY (cleared during knockback for trap kills).
	var blocker := StaticBody3D.new()
	blocker.name = "LavaNavBlocker"
	blocker.collision_layer = CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	blocker.collision_mask = CollisionLayers.NONE
	blocker.set_meta("walkable_surface", false)
	blocker.set_meta("lava_hazard", true)
	var hull := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for side in NAV_BLOCKER_SIDES:
		var angle := TAU * float(side) / float(NAV_BLOCKER_SIDES)
		var px := cos(angle) * rx
		var pz := sin(angle) * rz
		pts.append(Vector3(px, -0.2, pz))
		pts.append(Vector3(px, 2.2, pz))
	hull.points = pts
	var col := CollisionShape3D.new()
	col.shape = hull
	blocker.add_child(col)
	basin.add_child(blocker)


func _add_enemy_detector(basin: Node3D, bed: Vector4, index: int) -> void:
	var area := Area3D.new()
	area.name = "LavaEnemyDetector"
	area.collision_layer = CollisionLayers.NONE
	area.collision_mask = CollisionLayers.ENEMIES
	area.monitorable = false
	var box := BoxShape3D.new()
	var half_x := bed.z + 0.35
	var half_z := bed.w + 0.35
	if index < trench_slots.size():
		var slot: Vector2 = trench_slots[index]
		half_x = maxf(half_x, (slot.y - slot.x) * 0.5 + 0.2)
		half_z = maxf(half_z, (trench_z_range.y - trench_z_range.x) * 0.5 + 0.2)
	box.size = Vector3(half_x * 2.0, 1.2, half_z * 2.0)
	area.position = Vector3(0.0, 0.25, 0.0)
	var col := CollisionShape3D.new()
	col.shape = box
	area.add_child(col)
	basin.add_child(area)
	_enemy_detectors.append(area)


func _surface(radii: Vector2) -> ArrayMesh:
	const SIDES := 40
	const BANDS := 5
	var steps := SurfaceTool.new()
	steps.begin(Mesh.PRIMITIVE_TRIANGLES)
	for band in BANDS + 1:
		var fraction := float(band) / BANDS
		for side in SIDES:
			var angle := TAU * side / SIDES
			var uv := Vector2(cos(angle), sin(angle)) * fraction
			steps.set_normal(Vector3.UP)
			steps.set_uv(Vector2(0.5 + uv.x * 0.5, uv.y * radii.y))
			steps.set_uv2(Vector2(radii.x * 2.0, 1.0))
			steps.add_vertex(Vector3(uv.x * radii.x, 0.070 - fraction * fraction * 0.010, uv.y * radii.y))
			if band > 0:
				var inner := (band - 1) * SIDES + side
				var inner_next := (band - 1) * SIDES + (side + 1) % SIDES
				for index in [inner, inner + SIDES, inner_next + SIDES]:
					steps.add_index(index)
				if band > 1:
					for index in [inner, inner_next + SIDES, inner_next]:
						steps.add_index(index)
	return steps.commit()


func _lip(radii: Vector2) -> ArrayMesh:
	const SIDES := 40
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for side in SIDES:
		var a := TAU * side / SIDES
		var b := TAU * (side + 1) / SIDES
		var inner_a := _rim_point(radii, a, 0.995, 0.055)
		var inner_b := _rim_point(radii, b, 0.995, 0.055)
		var ridge_a := _rim_point(radii, a, 1.07, 0.135 + sin(a * 17.0) * 0.047)
		var ridge_b := _rim_point(radii, b, 1.07, 0.135 + sin(b * 17.0) * 0.047)
		var outer_a := _rim_point(radii, a, 1.16 + 0.031 * sin(a * 9.0), 0.008)
		var outer_b := _rim_point(radii, b, 1.16 + 0.031 * sin(b * 9.0), 0.008)
		st.set_color(Color.WHITE.darkened(0.20 + 0.24 * absf(sin(side * 3.7))))
		for point in [inner_a, ridge_b, inner_b, inner_a, ridge_a, ridge_b,
				ridge_a, outer_b, ridge_b, ridge_a, outer_a, outer_b]:
			st.add_vertex(point)
	st.generate_normals()
	return st.commit()


func _rim_point(radii: Vector2, angle: float, scale_value: float, height: float) -> Vector3:
	return Vector3(cos(angle) * radii.x * scale_value, height, sin(angle) * radii.y * scale_value)


func _add_mesh(parent: Node3D, mesh: ArrayMesh, material: Material) -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(visual)
