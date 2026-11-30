extends "res://environments/wrath/hide_towers.gd"
## The old kiln gate stands behind the actual exit, across the lava channel.

const FRONT_Z := -35.65
const REAR_Z := -40.05
const PIER_Z := -37.4
const FOUNDATION_Y := -4.10
const PIER_Y := -2.08
const PIER_X := 10.15
const PIER_RADIUS := 2.68
const PIER_HEIGHT := 20.4
const SPRING_Y := 5.75
const ROOF_Y := 15.94
const INNER_ARCH := Vector2(7.48, 7.44)
const OUTER_ARCH := Vector2(9.82, 9.61)
const ARCH_STONES := 15
const BASALT := Color("3c3239")
const FIRED_STONE := Color("665053")
const GLAZE_EDGE := Color("957768")

var _gate_body := StaticBody3D.new()
var _stone := StandardMaterial3D.new()


func _ready() -> void:
	_stone.vertex_color_use_as_albedo = true
	_stone.roughness = 0.91
	_gate_body.name = "MonumentWorldCollision"
	_gate_body.collision_layer = CollisionLayers.WORLD
	_gate_body.collision_mask = 0
	add_child(_gate_body)
	_build_piers()
	_build_arch_and_crown()


func _build_piers() -> void:
	var fur := ShaderMaterial.new()
	fur.shader = FUR_SHADER
	var dressed_stone := _stone.duplicate() as StandardMaterial3D
	dressed_stone.albedo_color = Color("b4a6a6")
	var pier_mesh := _tower_mesh(PIER_HEIGHT, PIER_RADIUS, dressed_stone, fur)
	var podium := _masonry_surface()
	for side: float in [-1.0, 1.0]:
		var pier := MeshInstance3D.new()
		pier.name = "WestHidePier" if side < 0.0 else "EastHidePier"
		pier.mesh = pier_mesh
		pier.position = Vector3(side * PIER_X, PIER_Y, PIER_Z)
		add_child(pier)

		# The broad submerged foot narrows into dressed stone at the waterline.
		var footing := _masonry_surface()
		_course(footing, 3.87, FOUNDATION_Y, 3.49, -2.72, BASALT)
		_course(footing, 3.49, -2.72, 3.09, -1.72, FIRED_STONE)
		_course(footing, 3.13, -1.89, 3.06, -1.56, GLAZE_EDGE)
		_add_mesh("SubmergedPierFooting", footing).position = Vector3(side * PIER_X, 0.0, PIER_Z)
		_box_shape(Vector3(side * PIER_X, (FOUNDATION_Y + PIER_Y) * 0.5, PIER_Z),
			Vector3(6.76, PIER_Y - FOUNDATION_Y, 6.76))
		_box_shape(pier.position + Vector3.UP * PIER_HEIGHT * 0.48,
			Vector3(PIER_RADIUS * 1.84, PIER_HEIGHT * 0.96, PIER_RADIUS * 1.84))

		# A thick front buttress and two ceramic courses interrupt each shaft.
		var rib := Vector3(side * 11.7, 0.85, -34.42)
		_block(podium, rib, Vector3(2.64, 6.0, 1.75), BASALT)
		_block(podium, rib + Vector3(0.0, 3.0, 0.02), Vector3(2.91, 0.42, 1.92), GLAZE_EDGE)
		_block(podium, rib + Vector3(0.0, -1.45, 0.06), Vector3(2.84, 0.31, 1.89), FIRED_STONE)
		_box_shape(rib, Vector3(2.64, 6.0, 1.75))
	_add_mesh("PierButtresses", podium)


func _build_arch_and_crown() -> void:
	var stones := _masonry_surface()
	for index in ARCH_STONES:
		var start := PI * float(index) / ARCH_STONES
		var end := PI * float(index + 1) / ARCH_STONES
		var mouth := PackedVector2Array([
			_arch_point(start + 0.008, INNER_ARCH), _arch_point(start + 0.008, OUTER_ARCH),
			_arch_point(end - 0.008, OUTER_ARCH), _arch_point(end - 0.008, INNER_ARCH),
		])
		var tint := FIRED_STONE.lerp(GLAZE_EDGE, 0.22 + 0.16 * sin(index * 4.13))
		var is_key := index * 2 + 1 == ARCH_STONES
		_ashlar(stones, mouth, FRONT_Z + (0.28 if is_key else 0.0), REAR_Z,
			tint.lightened(0.12) if is_key else tint, 0.11)
		var outer_start := _arch_point(start, OUTER_ARCH)
		var outer_end := _arch_point(end, OUTER_ARCH)
		var solid := PackedVector2Array([
			outer_start - Vector2(0.0, 0.08), Vector2(outer_start.x, ROOF_Y),
			Vector2(outer_end.x, ROOF_Y), outer_end - Vector2(0.0, 0.08),
		])
		_ashlar(stones, solid, FRONT_Z - 0.21, REAR_Z + 0.14,
			BASALT.lerp(FIRED_STONE, 0.22 + 0.11 * cos(index * 3.47)), 0.0)
	_add_mesh("FullDepthMasonryArch", stones)

	var roof := _masonry_surface()
	var cap := Vector3(0.0, ROOF_Y + 0.20, (FRONT_Z + REAR_Z) * 0.5)
	_block(roof, cap, Vector3(21.38, 0.64, 5.33), BASALT)
	_block(roof, cap + Vector3.UP * 0.43, Vector3(21.65, 0.23, 5.45), GLAZE_EDGE)
	_block(roof, cap + Vector3.UP * 0.71, Vector3(19.50, 0.34, 4.70), FIRED_STONE)
	_box_shape(cap + Vector3.UP * 0.22, Vector3(21.38, 1.08, 5.21))
	for x: float in [-6.40, -3.35, 0.0, 3.65, 6.36]:
		var h := 1.24 if is_zero_approx(x) else (0.59 if x > 5.0 else 0.82)
		var merlon := Vector3(x, cap.y + 0.88 + h * 0.5, FRONT_Z - 0.64)
		_block(roof, merlon, Vector3(1.62, h, 1.30), FIRED_STONE)
		_block(roof, merlon + Vector3.UP * (h * 0.5 - 0.04), Vector3(1.74, 0.18, 1.40), GLAZE_EDGE)
		_box_shape(merlon, Vector3(1.62, h, 1.30))

	# A dark stone clasp and paired ivory hooks echo the mounts on the towers.
	var crest := Vector3(0.0, ROOF_Y - 0.31, FRONT_Z + 0.32)
	_block(roof, crest, Vector3(2.25, 1.12, 0.60), LEATHER)
	for side: float in [-1.0, 1.0]:
		_block(roof, crest + Vector3(side * 0.82, 0.0, 0.31), Vector3(0.24, 0.71, 0.23), IRON)
		_tusk(roof, crest + Vector3(side * 1.35, -0.05, 0.39), Vector3.BACK, Vector3(side, 0, 0))
	_add_mesh("BuckledBattlements", roof)


func _arch_point(bearing: float, radii: Vector2) -> Vector2:
	return Vector2(cos(bearing) * radii.x, SPRING_Y + sin(bearing) * radii.y)


func _ashlar(surface: SurfaceTool, seam: PackedVector2Array, front_z: float,
		back_z: float, tint: Color, bevel: float) -> void:
	var center := (seam[0] + seam[1] + seam[2] + seam[3]) * 0.25
	var front := PackedVector3Array()
	var lip := PackedVector3Array()
	var back := PackedVector3Array()
	for point in seam:
		var eased := point.lerp(center, bevel)
		front.append(Vector3(eased.x, eased.y, front_z))
		lip.append(Vector3(point.x, point.y, front_z - bevel * 1.55))
		back.append(Vector3(point.x, point.y, back_z))
	_facing_quad(surface, front[0], front[1], front[2], front[3], Vector3.BACK, tint)
	_facing_quad(surface, back[0], back[1], back[2], back[3], Vector3.FORWARD, tint.darkened(0.23))
	for index in seam.size():
		var next := (index + 1) % seam.size()
		var outward := (seam[index] + seam[next]) * 0.5 - center
		var facing := Vector3(outward.x, outward.y, 0.0)
		_facing_quad(surface, lip[index], lip[next], back[next], back[index], facing, tint.darkened(0.28))
		if bevel > 0.0:
			_facing_quad(surface, front[index], front[next], lip[next], lip[index],
				facing + Vector3.BACK, tint.lightened(0.09))
	var hull := ConvexPolygonShape3D.new()
	hull.points = front + lip + back
	_add_shape(hull, Vector3.ZERO)


func _facing_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		d: Vector3, outward: Vector3, tint: Color) -> void:
	if (b - a).cross(c - a).dot(outward) > 0.0:
		_quad(surface, a, d, c, b, tint)
	else:
		_quad(surface, a, b, c, d, tint)


func _masonry_surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	surface.set_material(_stone)
	return surface


func _add_mesh(label: String, surface: SurfaceTool) -> MeshInstance3D:
	surface.generate_normals()
	var visual := MeshInstance3D.new()
	visual.name = label
	visual.mesh = surface.commit()
	add_child(visual, true)
	return visual


func _box_shape(center: Vector3, size_value: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size_value
	_add_shape(box, center)


func _add_shape(shape: Shape3D, center: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = center
	_gate_body.add_child(collision)
