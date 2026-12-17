class_name SlothWorksite
extends Node3D
## The foreground repair yard. Visible obstacles use the same WORLD geometry
## the player and enemies move around. The broken span beyond the arena is scenic.
const GEAR_RADIUS := 2.33
const GEAR_INNER := 1.37
const GEAR_DEPTH := 0.72
const BRIDGE_START := -15.68
const BRIDGE_END := -19.07
const BRIDGE_RISE := 0.87
const BRIDGE_WIDTH := 2.72
const SERVICE_DECK := [
	Vector3(-1.86, 0, 10.33), Vector3(-1.86, 0.58, 6.34),
	Vector3(-1.86, 0.58, 2.96), Vector3(1.88, 0.96, 0.56),
	Vector3(1.88, 0.96, -3.26), Vector3(1.88, 0, -7.51),
]
const COUNTERWEIGHT_FEET := [
	Vector3(-3.18, 0.58, 5.21), Vector3(3.24, 0.96, -1.76),
	Vector3(-4.54, 0, -8.63), Vector3(5.20, 0, 9.14),
	Vector3(7.84, 0, -14.48),
]

var gear: StaticBody3D
var beam: StaticBody3D
var bridge_ramp: StaticBody3D
var broken_span: Node3D
var bridge_z := 0.0
var _stone: Material
var _ash: StandardMaterial3D
var _brass: StandardMaterial3D
var _iron: StandardMaterial3D
var _rivet: StandardMaterial3D
var _blackened_iron: StandardMaterial3D
var _plates := Dictionary()


func build(chamber: int, boss: bool, limestone: Material, counterweight_yard := false) -> void:
	_stone = limestone
	_ash = SlothRealm.material(Color("aba18e"), 0.06, 0.77)
	_brass = SlothRealm.material(Color("96754f"), 0.47, 0.58)
	_iron = SlothRealm.material(Color("514438"), 0.33, 0.73)
	_rivet = SlothRealm.material(Color("be9c65"), 0.54, 0.47)
	if boss:
		_debris(Vector3(-12.5, 0, 9.3), 0.42)
		_debris(Vector3(12.8, 0, 6.0), -0.81)
		_lay_out_details()
		return
	_build_gear(-0.55 if chamber == 0 else 1.14)
	_build_suspended_beam(-7.70 if chamber == 0 else -5.40)
	_build_broken_bridge(-2.13 if chamber == 0 else 1.87, 12.0 if counterweight_yard else 0.0)
	_debris(Vector3(-4.20, 0, 6.40), 0.24)
	_debris(Vector3(5.30, 0, 3.42), -0.63)
	_debris(Vector3(-7.65, 0, -10.30), 0.81)
	if counterweight_yard:
		_build_counterweight_yard()
	_lay_out_details()


func _build_counterweight_yard() -> void:
	_blackened_iron = SlothRealm.material(Color("39312a"), 0.18, 0.69)
	var deck := _body("ServiceWalk", Vector3.ZERO)
	deck.add_to_group("sloth_walkable")
	deck.set_meta("walkable_surface", true)
	# Miter the centerline corners so rendered stone and the walkable hull share a seam.
	var cross_sections := PackedVector3Array()
	for index in SERVICE_DECK.size():
		var previous: Vector3 = SERVICE_DECK[maxi(0, index - 1)]
		var point: Vector3 = SERVICE_DECK[index]
		var following: Vector3 = SERVICE_DECK[mini(index + 1, SERVICE_DECK.size() - 1)]
		var incoming := (point - previous).cross(Vector3.UP).normalized()
		var outgoing := (following - point).cross(Vector3.UP).normalized()
		var crosswise := (incoming + outgoing).normalized()
		cross_sections.append(crosswise * (1.14 / maxf(crosswise.dot(incoming), crosswise.dot(outgoing))))
	for index in SERVICE_DECK.size() - 1:
		_service_segment(deck, SERVICE_DECK[index], SERVICE_DECK[index + 1],
			cross_sections[index], cross_sections[index + 1])
	for index in COUNTERWEIGHT_FEET.size():
		var foot: Vector3 = COUNTERWEIGHT_FEET[index]
		var weight := _body("CounterweightCover%d" % (index + 1), foot)
		weight.rotation.y = 0.22 if index % 2 == 0 else -0.18
		var size := Vector3(1.67, 1.88 + 0.16 * (index % 2), 1.32)
		var center := Vector3.UP * (size.y - foot.y) * 0.5
		size.y += foot.y
		_weight_casing(weight, center, size, true)
	_build_weight_gantry(Vector3(-17, 7.25, -7), Vector3(0.9, 9.0, -7.6), 3.55)
	_build_weight_gantry(Vector3(17, 7.25, 5), Vector3(-0.7, 9.70, 1.0), 3.95)
	_build_clockhouse()


func _build_clockhouse() -> void:
	# The clockhouse interrupts the central sightline after the elevated walk.
	# Its shorter wings leave both ground lanes open into the rear court.
	var house := _body("ClockhouseDivider", Vector3(0, 0, -11.35))
	var hall := Vector3(4.65, 5.30, 3.05)
	_add_box_collision(house, Vector3.UP * hall.y * 0.5, hall)
	GroundLocomotion3D.attach_solid_pillar_nav_blocker(house, hall, false, Vector3.UP * hall.y * 0.5)
	_plate(house, Vector3.UP * hall.y * 0.5, hall, _stone)
	for side: float in [-1.0, 1.0]:
		var wing_size := Vector3(1.80, 3.32, 3.50)
		var wing := Vector3(side * 3.14, wing_size.y * 0.5, side * 0.36)
		_add_box_collision(house, wing, wing_size)
		GroundLocomotion3D.attach_solid_pillar_nav_blocker(house, wing_size, false, wing)
		_plate(house, wing, wing_size, _stone)
		_plate(house, wing + Vector3.UP * 1.60, Vector3(1.91, 0.25, 3.63), _blackened_iron)
		_plate(house, wing + Vector3.UP * 1.74, Vector3(2.00, 0.12, 3.66), _brass)
		var intake := wing + Vector3(side * 0.925, 0.30, 0)
		_plate(house, intake, Vector3(0.077, 1.35, 1.67), _blackened_iron)
		_plate(house, intake + Vector3.UP * 0.70, Vector3(0.11, 0.10, 1.78), _brass)
		for bar in 5:
			_plate(house, intake + Vector3(side * 0.052, (bar - 2) * 0.23, 0),
				Vector3(0.09, 0.062, 1.56), _brass)
		for face: float in [-1.0, 1.0]:
			var recess := wing + Vector3(0, 0.20, face * 1.77)
			_plate(house, recess, Vector3(1.17, 1.60, 0.065), _blackened_iron)
			for bar in 5:
				_plate(house, recess + Vector3(0, (bar - 2) * 0.24, face * 0.058),
					Vector3(1.06, 0.059, 0.062), _brass)
	_plate(house, Vector3.UP * 5.24, Vector3(4.92, 0.30, 3.36), _blackened_iron)
	_plate(house, Vector3.UP * 5.43, Vector3(5.04, 0.12, 3.47), _brass)
	for side: float in [-1.0, 1.0]:
		_rod(house, Vector3(side * 2.46, 5.48, 0), Vector3(0, 6.51, 0), 0.25, _brass)
		_plate(house, Vector3(side * 1.22, 5.99, 0), Vector3(2.67, 0.18, 3.47), _stone,
			Basis(Vector3.BACK, -side * atan2(1.03, 2.46)))
	for face: float in [-1.0, 1.0]:
		var dial := Vector3(0, 3.64, face * 1.60)
		var disk := CylinderMesh.new()
		disk.height = 0.17
		disk.top_radius = 1.12
		disk.bottom_radius = 1.12
		disk.radial_segments = 32
		_mesh(house, disk, _blackened_iron, dial).rotate_x(PI * 0.5)
		var rim := TorusMesh.new()
		rim.inner_radius = 1.04
		rim.outer_radius = 1.19
		rim.rings = 32
		rim.ring_segments = 6
		_mesh(house, rim, _brass, dial + Vector3.BACK * face * 0.082).rotate_x(PI * 0.5)
		for index in 12:
			var angle := TAU * index / 12.0
			var rotation := Basis(Vector3.BACK, angle)
			var notch := dial + rotation.y * 0.91 + Vector3.BACK * face * 0.102
			_plate(house, notch, Vector3(0.056, 0.16, 0.035), _rivet, rotation)
		for hand in [Vector2(-0.22, 0.71), Vector2(0.58, 0.16)]:
			var pivot := dial + Vector3.BACK * face * 0.14
			_rod(house, pivot, pivot + Vector3(hand.x, hand.y, 0), 0.083, _brass)
		_plate(house, Vector3(0, 1.19, face * 1.57), Vector3(2.48, 2.14, 0.09), _blackened_iron)
		_plate(house, Vector3(0, 2.27, face * 1.63), Vector3(2.61, 0.16, 0.14), _brass)
		for bar in 7:
			_plate(house, Vector3((bar - 3) * 0.35, 1.19, face * 1.66),
				Vector3(0.063, 2.10, 0.12), _brass)


func _service_segment(deck: StaticBody3D, a: Vector3, b: Vector3,
		side_a: Vector3, side_b: Vector3) -> void:
	var points := PackedVector3Array([a - side_a, a + side_a, b + side_b, b - side_b])
	for index in 4:
		var point := points[index]
		point.y = -0.15
		points.append(point)
	var part := SurfaceTool.new()
	part.begin(Mesh.PRIMITIVE_TRIANGLES)
	part.set_smooth_group(-1)
	for index in [0, 2, 1, 0, 3, 2, 0, 5, 4, 0, 1, 5, 1, 6, 5, 1, 2, 6,
			2, 7, 6, 2, 3, 7, 3, 4, 7, 3, 0, 4]:
		part.add_vertex(points[index])
	part.generate_normals()
	_mesh(deck, part.commit(), _ash)
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	_add_collision(deck, hull, Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		var trim_a := a + side_a * side * 0.88
		var trim_b := b + side_b * side * 0.88
		_rod(deck, trim_a + Vector3.UP * 0.024, trim_b + Vector3.UP * 0.024, 0.054, _brass)
	var direction := (b - a).normalized()
	var across := Vector3.UP.cross(direction).normalized()
	var surface := Basis(across, direction.cross(across), direction)
	var tread_count := maxi(1, floori(a.distance_to(b) / 0.79))
	for index in tread_count:
		var at := a.lerp(b, (float(index) + 0.50) / tread_count)
		_plate(deck, at + surface.y * 0.013, Vector3(1.88, 0.024, 0.065), _iron, surface)
		for side: float in [-1.0, 1.0]:
			_plate(deck, at + across * side * 0.81 + surface.y * 0.026,
				Vector3(0.115, 0.038, 0.23), _brass, surface)


func _weight_casing(parent: Node3D, at: Vector3, size: Vector3, grounded: bool) -> void:
	var corners := PackedVector2Array()
	var half := Vector2(size.x, size.z) * 0.5
	var bevel := 0.14
	corners.append(Vector2(-half.x + bevel, -half.y))
	corners.append(Vector2(half.x - bevel, -half.y))
	corners.append(Vector2(half.x, -half.y + bevel))
	corners.append(Vector2(half.x, half.y - bevel))
	corners.append(Vector2(half.x - bevel, half.y))
	corners.append(Vector2(-half.x + bevel, half.y))
	corners.append(Vector2(-half.x, half.y - bevel))
	corners.append(Vector2(-half.x, -half.y + bevel))
	var stone_points := _weight_prism(parent, at, corners, size.y, 1.0, _stone)
	if grounded:
		var hull := ConvexPolygonShape3D.new()
		hull.points = stone_points
		_add_collision(parent, hull, at)
	for edge: float in [-1.0, 1.0]:
		var collar := at + Vector3.UP * edge * (size.y * 0.5 - 0.18)
		_weight_prism(parent, collar, corners, 0.23, 1.055, _brass)
		_weight_prism(parent, collar + Vector3.UP * 0.072, corners, 0.044, 1.078, _blackened_iron)
		for side: float in [-1.0, 1.0]:
			_rivet_at(parent, collar + Vector3(side * size.x * 0.31, -0.025, half.y + 0.067), 0.069)
	for face: float in [-1.0, 1.0]:
		var plate := at + Vector3.BACK * face * (half.y + 0.023)
		_plate(parent, plate, Vector3(size.x * 0.56, size.y * 0.43, 0.084), _brass)
		_plate(parent, plate + Vector3.BACK * face * 0.04,
			Vector3(size.x * 0.48, size.y * 0.36, 0.055), _blackened_iron)
		for index in 3:
			_plate(parent, plate + Vector3(0, (index - 1) * 0.16, face * 0.067),
				Vector3(size.x * (0.30 - index * 0.054), 0.048, 0.048), _brass)
		for edge: float in [-1.0, 1.0]:
			_plate(parent, plate + Vector3(edge * size.x * 0.37, 0, -face * 0.006),
				Vector3(0.115, size.y - 0.54, 0.075), _blackened_iron)
	if grounded:
		_plate(parent, at + Vector3.UP * (size.y * 0.5 + 0.02), Vector3(size.x * 0.5, 0.13, size.z * 0.63), _ash)
		_link(parent, at + Vector3.UP * (size.y * 0.5 + 0.12), Basis(Vector3.RIGHT, PI * 0.34), 0.23)


func _weight_prism(parent: Node3D, at: Vector3, corners: PackedVector2Array,
		height: float, scale_factor: float, material: Material) -> PackedVector3Array:
	var points := PackedVector3Array()
	for edge: float in [1.0, -1.0]:
		for corner in corners:
			points.append(Vector3(corner.x * scale_factor, height * edge * 0.5, corner.y * scale_factor))
	var part := SurfaceTool.new()
	part.begin(Mesh.PRIMITIVE_TRIANGLES)
	part.set_smooth_group(-1)
	var count := corners.size()
	for index in range(1, count - 1):
		for vertex in [0, index, index + 1, count, count + index + 1, count + index]:
			part.add_vertex(points[vertex])
	for index in count:
		var next := (index + 1) % count
		for vertex in [index, index + count, next + count, index, next + count, next]:
			part.add_vertex(points[vertex])
	part.generate_normals()
	_mesh(parent, part.commit(), material, at)
	return points


func _build_weight_gantry(tower: Vector3, tip: Vector3, drop: float) -> void:
	var crane := Node3D.new()
	crane.name = "WeightGantryWest" if tower.x < 0.0 else "WeightGantryEast"
	add_child(crane)
	_rod(crane, tower, tip, 0.67, _stone)
	_rod(crane, tower + Vector3.DOWN * 1.7, tip.lerp(tower, 0.39) + Vector3.DOWN * 0.29, 0.32, _iron)
	var carriage := tower.lerp(tip, 0.69)
	_plate(crane, carriage, Vector3(1.28, 0.83, 1.06), _iron)
	_plate(crane, carriage + Vector3.UP * 0.43, Vector3(1.37, 0.17, 1.14), _brass)
	var wheel := carriage + Vector3.BACK * 0.63
	var rim := TorusMesh.new()
	rim.inner_radius = 0.30
	rim.outer_radius = 0.41
	rim.rings = 14
	rim.ring_segments = 6
	_mesh(crane, rim, _blackened_iron, wheel).rotate_x(PI * 0.5)
	for index in 3:
		_plate(crane, wheel, Vector3(0.08, 0.69, 0.077), _brass,
			Basis(Vector3.BACK, PI * index / 3.0))
	# The weight hangs vertically from the carriage and sits well above the combat routes.
	var weight := carriage + Vector3.DOWN * drop
	_weight_casing(crane, weight, Vector3(1.32, 1.88, 1.06), false)
	for side: float in [-1.0, 1.0]:
		var chain_plane := Vector3.BACK * side * 0.32
		_chain(crane, carriage + chain_plane, weight + chain_plane + Vector3.UP * 0.87)
		_rivet_at(crane, carriage + Vector3(side * 0.4, 0, 0.56), 0.15)


func _build_gear(z: float) -> void:
	gear = _body("BrokenGear", Vector3(-4.83, 0.19, z))
	gear.rotation = Vector3(-0.13, -0.21, -0.10)
	var segment_count := 12
	var start := -0.16
	var opening := 2.93
	for index in segment_count:
		var a := start + opening * index / segment_count
		var b := start + opening * (index + 1) / segment_count
		_arc_piece(gear, a, b, GEAR_INNER, GEAR_RADIUS, GEAR_DEPTH, _iron, true)
		_arc_piece(gear, a + 0.007, b - 0.007, GEAR_INNER + 0.11, GEAR_RADIUS - 0.10,
			GEAR_DEPTH + 0.040, _brass, false)
		_arc_piece(gear, a, b, GEAR_RADIUS - 0.22, GEAR_RADIUS - 0.15,
			GEAR_DEPTH + 0.068, _rivet, false)
		var angle := (a + b) * 0.5
		var radial := Vector3(cos(angle), sin(angle), 0)
		var facing := Basis(Vector3.BACK, angle - PI * 0.5)
		if index != 3 and index != 10:
			var tip := radial * (GEAR_RADIUS + 0.12)
			_add_box_collision(gear, tip, Vector3(0.29, 0.30, 0.64), facing)
			_plate(gear, tip, Vector3(0.29, 0.30, 0.64), _brass, facing)
			_plate(gear, tip + radial * 0.14, Vector3(0.22, 0.055, 0.53), _rivet, facing)
		_rivet_at(gear, radial * (GEAR_INNER + 0.27) + Vector3.BACK * 0.425, 0.072)
	# The original hub and a bent spoke are still bolted to the floor cradle.
	var hub := Vector3(-0.47, 0.37, 0)
	_add_box_collision(gear, hub, Vector3(1.4, 0.85, 1.06))
	_plate(gear, hub, Vector3(1.4, 0.85, 1.06), _ash)
	_plate(gear, hub + Vector3.UP * 0.46, Vector3(1.44, 0.10, 1.12), _brass)
	_rivet_at(gear, hub + Vector3.BACK * 0.63, 0.34)
	_rod(gear, hub, Vector3(-0.91, 1.69, -0.01), 0.29, _iron)


func _arc_piece(parent: StaticBody3D, start: float, end: float, inner: float, outer: float,
		depth: float, mat: Material, solid: bool) -> void:
	var points := PackedVector3Array()
	for edge: float in [-depth * 0.5, depth * 0.5]:
		for detail: Vector2 in [Vector2(start, inner), Vector2(start, outer),
				Vector2(end, outer), Vector2(end, inner)]:
			points.append(Vector3(cos(detail.x) * detail.y, sin(detail.x) * detail.y, edge))
	var part := SurfaceTool.new()
	part.begin(Mesh.PRIMITIVE_TRIANGLES)
	part.set_smooth_group(-1)
	for index in [0, 1, 2, 0, 2, 3, 4, 6, 5, 4, 7, 6,
			0, 4, 5, 0, 5, 1, 1, 5, 6, 1, 6, 2,
			2, 6, 7, 2, 7, 3, 3, 7, 4, 3, 4, 0]:
		part.add_vertex(points[index])
	part.generate_normals()
	_mesh(parent, part.commit(), mat)
	if solid:
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		_add_collision(parent, hull, Vector3.ZERO)


func _build_suspended_beam(z: float) -> void:
	var rest := _body("BeamRest", Vector3(4.31, 0.57, z + 0.18))
	var size := Vector3(1.65, 1.14, 1.87)
	_add_box_collision(rest, Vector3.ZERO, size)
	_plate(rest, Vector3.ZERO, size, _stone)
	_plate(rest, Vector3(0, -0.40, 0), Vector3(1.71, 0.12, 1.93), _ash)
	_plate(rest, Vector3(0, 0.49, 0), Vector3(1.71, 0.10, 1.93), _brass)
	_plate(rest, Vector3(0, 0.07, 0.947), Vector3(1.30, 0.16, 0.06), _iron)

	beam = _body("SuspendedStoneBeam", Vector3(6.76, 2.45, z))
	beam.rotation = Vector3(0.06, 0.07, 0.36)
	var dimensions := Vector3(6.25, 0.70, 1.18)
	_add_box_collision(beam, Vector3.ZERO, dimensions)
	_plate(beam, Vector3.ZERO, dimensions, _stone)
	_plate(beam, Vector3(0, 0.04, 0.608), Vector3(5.78, 0.15, 0.052), _ash)
	for x: float in [-2.44, -1.31, 1.91, 2.68]:
		_plate(beam, Vector3(x, 0, 0), Vector3(0.19, 0.75, 1.24), _brass)
		_rivet_at(beam, Vector3(x, 0.0, 0.65), 0.083)
	var gantry := Node3D.new()
	gantry.name = "AbandonedHoist"
	add_child(gantry)
	var lifting_point := Vector3(9.24, 8.36, z - 0.14)
	var elbow := Vector3(13.02, 8.58, z + 0.33)
	var base := Vector3(16.99, 7.8, -7.0)
	_rod(gantry, base, elbow, 0.78, _ash)
	_rod(gantry, elbow, lifting_point, 0.73, _stone)
	_rod(gantry, base + Vector3.DOWN * 0.79, elbow + Vector3.DOWN * 0.39, 0.18, _brass)
	_plate(gantry, lifting_point + Vector3.UP * 0.04, Vector3(1.09, 0.66, 1.16), _iron)
	_plate(gantry, elbow, Vector3(0.98, 0.84, 0.95), _brass)
	for side: float in [-1.0, 1.0]:
		_rivet_at(gantry, lifting_point + Vector3.BACK * 0.61 + Vector3.RIGHT * side * 0.27, 0.16)
		var hook := beam.to_global(Vector3(2.48, 0.34, side * 0.49))
		_chain(gantry, lifting_point + Vector3.BACK * side * 0.43, to_local(hook))


func _build_broken_bridge(z: float, extra_width: float) -> void:
	bridge_z = z
	var run := BRIDGE_START - BRIDGE_END
	var slope := -atan2(BRIDGE_RISE, run)
	var rotation := Basis(Vector3.BACK, slope)
	var thickness := 0.28
	var middle := Vector3((BRIDGE_START + BRIDGE_END) * 0.5,
		SlothRealm.TERRACE_HEIGHT + BRIDGE_RISE * 0.5, z)
	bridge_ramp = _body("BrokenBridgeApproach", middle - rotation.y * thickness * 0.5)
	bridge_ramp.basis = rotation
	_add_box_collision(bridge_ramp, Vector3.ZERO, Vector3(Vector2(run, BRIDGE_RISE).length(), thickness, BRIDGE_WIDTH))
	for step in 5:
		var step_size := run / 5.0
		var top := SlothRealm.TERRACE_HEIGHT + BRIDGE_RISE * (float(step) + 0.5) / 5.0
		var x := BRIDGE_START - (float(step) + 0.5) * step_size
		_plate(self, Vector3(x, top - 0.30, z), Vector3(step_size + 0.012, 0.60, BRIDGE_WIDTH), _stone)
		_plate(self, Vector3(x - step_size * 0.36, top - 0.062, z), Vector3(0.073, 0.10, BRIDGE_WIDTH + 0.026), _brass)
	broken_span = Node3D.new()
	broken_span.name = "FloatingBridgeRemnant"
	broken_span.position = Vector3(-24.3 - extra_width, 2.75, z - 0.24)
	broken_span.rotation = Vector3(0.12, -0.20, -0.14)
	add_child(broken_span)
	_plate(broken_span, Vector3(-0.54, -0.25, 0), Vector3(3.22, 0.86, 2.69), _stone)
	_plate(broken_span, Vector3(-1.67, 0.37, 0), Vector3(0.43, 0.91, 2.94), _ash)
	_plate(broken_span, Vector3(0.97, -0.47, 0), Vector3(0.71, 0.51, 1.06), _ash,
		Basis.from_euler(Vector3(0.10, 0.30, -0.32)))
	for side: float in [-1.0, 1.0]:
		var edge := z + side * (BRIDGE_WIDTH * 0.5 + 0.03)
		_rod(self, Vector3(-16, 1.24, edge), Vector3(-18.78, 1.83, edge), 0.17, _ash)
		_plate(self, Vector3(-18.91, 1.98, edge - side * 0.17), Vector3(0.46, 0.41, 0.52), _ash,
			Basis.from_euler(Vector3(side * 0.32, side * 0.21, -0.16)))
		_plate(broken_span, Vector3(0.14, 0.19, side * 1.29), Vector3(2.22, 0.24, 0.27), _brass)
	_plate(self, Vector3(-21.03 - extra_width, 1.57, z + 0.37), Vector3(1.04, 0.29, 0.83), _stone,
		Basis.from_euler(Vector3(0.22, 0.21, -0.28)))


func _debris(point: Vector3, turn: float) -> void:
	var orientation := Basis(Vector3.UP, turn)
	_plate(self, point + Vector3(0, 0.075, 0), Vector3(1.32, 0.15, 0.69), _ash,
		orientation * Basis(Vector3.RIGHT, -0.11))
	_plate(self, point + orientation * Vector3(0.70, 0.062, 0.50), Vector3(0.70, 0.12, 0.32), _stone,
		orientation * Basis(Vector3.UP, 0.24))
	for index in 3:
		var link := point + orientation * Vector3(-0.9 + index * 0.27, 0.067, -0.46)
		_link(self, link, orientation * Basis(Vector3.UP, index * 0.19), 0.12)


func _chain(parent: Node3D, a: Vector3, b: Vector3) -> void:
	_rod(parent, a, b, 0.075, _iron)
	var links := ceili(a.distance_to(b) / 0.27)
	for index in links:
		var point := a.lerp(b, (float(index) + 0.5) / links)
		_link(parent, point, Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.UP, PI * 0.5 * (index % 2)), 0.13)


func _link(parent: Node3D, point: Vector3, orientation: Basis, radius: float) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius * 0.56
	mesh.outer_radius = radius
	mesh.rings = 10
	mesh.ring_segments = 5
	var link := _mesh(parent, mesh, _iron, point)
	link.basis = orientation * Basis.from_scale(Vector3(1.40, 1.0, 0.74))


func _rivet_at(parent: Node3D, point: Vector3, radius: float) -> void:
	var head := CylinderMesh.new()
	head.height = 0.12
	head.top_radius = radius * 0.87
	head.bottom_radius = radius
	head.radial_segments = 8
	_mesh(parent, head, _rivet, point).rotation.x = PI * 0.5


func _rod(parent: Node3D, a: Vector3, b: Vector3, width: float, mat: Material) -> void:
	var direction := (a - b).normalized()
	var up := Vector3.FORWARD if absf(direction.y) > 0.98 else Vector3.UP
	_plate(parent, (a + b) * 0.5, Vector3(width, width, a.distance_to(b)), mat,
		Basis.looking_at(direction, up))


func _body(label: String, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.position = at
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = CollisionLayers.NONE
	body.add_to_group("navigation_geometry")
	add_child(body)
	return body


func _add_box_collision(parent: StaticBody3D, point: Vector3, size: Vector3, transform_basis := Basis.IDENTITY) -> void:
	var box := BoxShape3D.new()
	box.size = size
	_add_collision(parent, box, point, transform_basis)


func _add_collision(parent: StaticBody3D, shape: Shape3D, point: Vector3, transform_basis := Basis.IDENTITY) -> void:
	var hit := CollisionShape3D.new()
	hit.shape = shape
	hit.transform = Transform3D(transform_basis, point)
	parent.add_child(hit)


func _plate(parent: Node3D, point: Vector3, size: Vector3, mat: Material, orientation := Basis.IDENTITY) -> void:
	if not _plates.has(parent):
		_plates[parent] = {}
	var materials: Dictionary = _plates[parent]
	if not materials.has(mat):
		materials[mat] = []
	materials[mat].append(Transform3D(orientation * Basis.from_scale(size), point))


func _lay_out_details() -> void:
	var box := BoxMesh.new()
	for parent in _plates:
		for material in _plates[parent]:
			var transforms: Array = _plates[parent][material]
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = box
			batch.instance_count = transforms.size()
			for index in transforms.size():
				batch.set_instance_transform(index, transforms[index])
			var mesh := MultiMeshInstance3D.new()
			mesh.multimesh = batch
			mesh.material_override = material
			parent.add_child(mesh)
	_plates.clear()


func _mesh(parent: Node3D, shape: Mesh, mat: Material, point := Vector3.ZERO) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = shape
	mesh.material_override = mat
	mesh.position = point
	parent.add_child(mesh)
	return mesh
