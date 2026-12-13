extends RefCounted
## Static kiln fittings. All transforms are in room space. Only the host room
## owns collision, navigation and the material controlling heat deprivation.

const IRON := Color("291f24")
const STEEL := Color("554349")
const BRONZE := Color("995335")
const BRASS := Color("d69a57")
const SIDES := [-1.0, 1.0]

var _boxes := BoxMesh.new()
var _drums := CylinderMesh.new()
var _stacks := CylinderMesh.new()
var _metal := StandardMaterial3D.new()
var _heat: Material
var _smoke := QuadMesh.new()
var _ash := ShaderMaterial.new()
var plumes: MultiMeshInstance3D
var _batches: Dictionary = {}


func _init(heat: Material) -> void:
	_heat = heat
	_ash.shader = preload("res://assets/materials/wrath_stack_ash.gdshader")
	_metal.vertex_color_use_as_albedo = true
	_metal.vertex_color_is_srgb = true
	_metal.roughness = 0.53
	_metal.metallic = 0.42
	for mesh: CylinderMesh in [_drums, _stacks]:
		mesh.height = 1.0
		mesh.radial_segments = 12
		mesh.rings = 0
	_stacks.top_radius = 0.31


func _piece(mesh: Mesh, frame: Transform3D, pos: Vector3, size: Vector3, tint: Color) -> void:
	var material := _heat if tint == Color.WHITE else _metal
	if mesh == _smoke:
		material = _ash
	if not _batches.has(mesh):
		_batches[mesh] = {}
	if not _batches[mesh].has(material):
		_batches[mesh][material] = []
	_batches[mesh][material].append([frame * Transform3D(Basis.from_scale(size), pos), tint])


func flush(parent: Node3D) -> void:
	for mesh: Mesh in _batches:
		for material: Material in _batches[mesh]:
			var parts: Array = _batches[mesh][material]
			var batch := MultiMesh.new()
			batch.mesh = mesh
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.use_colors = material == _metal
			batch.instance_count = parts.size()
			for i in parts.size():
				batch.set_instance_transform(i, parts[i][0])
				if batch.use_colors:
					batch.set_instance_color(i, parts[i][1])
			var fittings := MultiMeshInstance3D.new()
			fittings.name = "KilnFittings%d" % parent.get_child_count()
			fittings.multimesh = batch
			fittings.material_override = material
			if mesh == _smoke:
				plumes = fittings
				plumes.extra_cull_margin = 18.0
			fittings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(fittings)
	_batches.clear()


func _box(frame: Transform3D, pos: Vector3, size: Vector3, tint: Color) -> void:
	_piece(_boxes, frame, pos, size, tint)


func _disc(frame: Transform3D, pos: Vector3, radius: float, depth: float, tint: Color) -> void:
	var axis := frame.translated_local(pos).rotated_local(Vector3.RIGHT, PI / 2)
	_piece(_drums, axis, Vector3.ZERO, Vector3(radius * 2, depth, radius * 2), tint)


func _beam(a: Vector3, b: Vector3, width: float, depth: float, color: Color) -> void:
	var up := a.direction_to(b)
	var right := up.cross(Vector3.BACK).normalized()
	var frame := Transform3D(Basis(right, up, right.cross(up)), (a + b) * 0.5)
	_box(frame, Vector3.ZERO, Vector3(width, a.distance_to(b), depth), color)


# Porcelain clamps wrap over the lid. The split diamond echoes the central iris.
func porcelain(frame: Transform3D, size: Vector3) -> void:
	var w := size.x
	var h := size.y
	for side: float in SIDES:
		var x := side * w * 0.31
		_box(frame, Vector3(x, h * 0.5 + 0.045, 0), Vector3(0.21, 0.054, size.z + 0.21), IRON)
		_box(frame, Vector3(x, h * 0.5 + 0.077, 0), Vector3(0.053, 0.02, size.z + 0.21), BRONZE)
		var face := frame.rotated_local(Vector3.UP, PI if side < 0 else 0.0)
		face = face.translated_local(Vector3.BACK * (size.z * 0.5 + 0.078))
		for s: float in SIDES:
			var clamp_pos := Vector3(s * w * 0.31, h * 0.38, 0)
			_box(face, clamp_pos, Vector3(0.21, h * 0.24 + 0.14, 0.085), IRON)
			_disc(face, clamp_pos + Vector3(0, -0.08, 0.055), 0.069, 0.049, BRASS)
			_box(face, Vector3(s * w * 0.31, -h * 0.27, 0.027), Vector3(w * 0.20, 0.06, 0.035), BRONZE)
			for direction: float in SIDES:
				var slash := face.rotated_local(Vector3.BACK, s * direction * 0.58)
				_box(slash, Vector3(s * h * 0.093, direction * 0.09, 0.008), Vector3(0.053, h * 0.255, 0.054), BRONZE)
		_disc(face, Vector3(0, 0.075, 0.01), h * 0.086, 0.06, IRON)
		_disc(face, Vector3(0, 0.075, 0.05), h * 0.059, 0.04, BRASS)
		_box(face, Vector3(0, 0.075, 0.082), Vector3(0.078, h * 0.16, 0.035), IRON)


func fire_doors(frame: Transform3D) -> void:
	for s: float in SIDES:
		var face := frame.rotated_local(Vector3.UP, PI if s < 0 else 0.0)
		face = face.translated_local(Vector3.BACK * 1.54)
		for i in range(-2, 3):
			var plate := face.translated_local(Vector3.RIGHT * (i * 2.65))
			for edge: float in SIDES:
				var jamb := Vector3(edge * 0.93, 0.12, 0.022)
				_box(plate, jamb, Vector3(0.095, 2.61, 0.085), STEEL)
				for y: float in [-0.85, 1.08]:
					_box(plate, jamb + Vector3.UP * y, Vector3(0.32, 0.21, 0.16), BRONZE)
					_disc(plate, jamb + Vector3(0, y, 0.105), 0.061, 0.08, BRASS)
			if i == 0:
				_disc(plate, Vector3.UP * 0.16, 0.83, 0.15, IRON)
				_disc(plate, Vector3(0, 0.16, 0.10), 0.69, 0.07, BRONZE)
				_disc(plate, Vector3(0, 0.16, 0.16), 0.58, 0.09, STEEL)
				for j in range(-1, 2):
					_box(plate, Vector3(j * 0.24, 0.16, 0.21), Vector3(0.089, 0.88 - abs(j) * 0.28, 0.046), BRASS)
			else:
				var tilt := plate.rotated_local(Vector3.BACK, -signi(i) * 0.49)
				_box(tilt, Vector3(0, 0.13, 0.022), Vector3(0.18, 2.82, 0.076), BRONZE)


# Hanging forge above the divider. The open space beneath is intentional.
func hanging_iris(center: Vector3) -> void:
	var hub := Transform3D(Basis.IDENTITY, center)
	_disc(hub, Vector3.ZERO, 3.24, 1.24, IRON)
	for s: float in SIDES:
		var anchor := center + Vector3(s * 2.05, 2.0, 0)
		var apex := center + Vector3(s * 5.3, 6.6, 0)
		_beam(anchor, apex, 0.39, 0.54, BRONZE)
		var pier := center + Vector3(s * 26.4, 4.6, 0)
		_beam(apex, pier, 0.72, 0.9, IRON)
		_beam(apex, pier + Vector3.DOWN * 2.4, 0.17, 0.24, BRONZE)
		_beam(pier + Vector3.UP, pier + Vector3.DOWN * 10, 1.4, 2.2, STEEL)
		for i in 6:
			var a := apex.lerp(pier, (i + 1) / 6.0)
			var b := a + Vector3.DOWN * ((i + 1) * 0.4)
			_beam(a, b, 0.18, 0.3, BRONZE)
			_beam(apex.lerp(pier, i / 6.0), b, 0.15, 0.25, IRON)
			_disc(hub, a - center + Vector3.BACK * 0.49, 0.18, 0.13, BRASS)
		_beam(center + Vector3(s * 2.9, 0, 0), apex.lerp(pier, 0.42), 0.15, 0.22, IRON)
		_disc(hub, apex - center, 0.77, 0.95, STEEL)
		_disc(hub, apex - center + Vector3.BACK * 0.54, 0.39, 0.28, BRASS)
		var face := hub.rotated_local(Vector3.UP, PI if s < 0 else 0.0)
		_disc(face, Vector3.BACK * 0.65, 2.63, 0.20, BRONZE)
		_disc(face, Vector3.BACK * 0.78, 2.44, 0.14, Color.WHITE)
		for i in 24:
			var spoke := face.rotated_local(Vector3.BACK, i * TAU / 24)
			_box(spoke, Vector3(0, 3.06, 0.58), Vector3(0.70, 0.81, 0.36), STEEL if i % 3 else BRONZE)
			_disc(spoke, Vector3(0, 3.04, 0.8), 0.105, 0.12, BRASS)
			if i % 2 == 0:
				var blade := spoke.translated_local(Vector3(0, 1.77, 0.9)).rotated_local(Vector3.BACK, -0.42)
				_box(blade, Vector3.ZERO, Vector3(0.48, 1.49, 0.24), IRON)
				_box(blade, Vector3(0.17, 0.02, 0.14), Vector3(0.075, 1.28, 0.06), BRASS)
			if i % 3 == 0:
				_box(spoke, Vector3(0, 3.61, 0), Vector3(0.42, 1.29, 1.09), IRON)
				_box(spoke, Vector3(0, 3.65, 0.57), Vector3(0.13, 0.84, 0.07), BRASS)
		_disc(face, Vector3.BACK * 1.01, 1.1, 0.27, BRONZE)
		_disc(face, Vector3.BACK * 1.19, 0.9, 0.2, IRON)
		for i in range(-1, 2):
			_box(face, Vector3(i * 0.34, 0, 1.32), Vector3(0.15, 1.37 - abs(i) * 0.52, 0.09), Color.WHITE)


# Inset air registers on both sides of the brickwork, aligned to the cover yaw.
func register(frame: Transform3D, size: Vector3) -> void:
	var w := size.x
	var h := size.y
	var span := minf(1.75, w * 0.26)
	var height := minf(2.72, h * 0.63)
	for s: float in SIDES:
		var face := frame.rotated_local(Vector3.UP, PI if s < 0 else 0.0)
		face = face.translated_local(Vector3.BACK * (size.z * 0.5 + 0.02))
		_box(face, Vector3.ZERO, Vector3(span, height, 0.09), IRON)
		for end: float in SIDES:
			_box(face, Vector3(0, end * (h * 0.5 - 0.105), 0), Vector3(w, 0.17, 0.085), STEEL)
			_box(face, Vector3(0, end * (h * 0.5 - 0.105), 0.059), Vector3(w, 0.038, 0.04), BRONZE)
			var edge := end * (w * 0.5 - 0.08)
			_box(face, Vector3(edge, 0, 0), Vector3(0.16, h, 0.16), IRON)
			_box(face, Vector3(end * span * 0.51, 0, 0.05), Vector3(0.056, height, 0.07), BRONZE)
			for row: float in SIDES:
				var bolt := Vector3(edge, row * (h * 0.5 - 0.21), 0.092)
				_disc(face, bolt, 0.059, 0.055, BRASS)
			_box(face, Vector3(0, end * height * 0.5, 0.06), Vector3(span + 0.18, 0.115, 0.11), BRONZE)
		var slots := clampi(roundi(height / 0.31), 3, 7)
		for i in slots:
			var y := height * ((i + 0.5) / slots - 0.5)
			var lip := face.translated_local(Vector3.UP * y)
			_box(lip.rotated_local(Vector3.RIGHT, 0.53), Vector3(0, 0.045, 0.078),
				Vector3(span * 0.91, height * 0.44 / slots, 0.09), STEEL)
			if i > 0 and i < slots - 1:
				_box(lip, Vector3(0, -0.084, 0.074), Vector3(span * 0.74, 0.038, 0.027), Color.WHITE)
		var flank := frame.rotated_local(Vector3.UP, s * PI / 2)
		flank = flank.translated_local(Vector3.BACK * (w * 0.5 + 0.027))
		for end: float in SIDES:
			_box(flank, Vector3(0, end * (h * 0.5 - 0.105), 0), Vector3(size.z + 0.1, 0.17, 0.08), STEEL)
			_box(flank, Vector3(end * size.z * 0.32, 0, 0), Vector3(0.12, h, 0.08), BRONZE)
			_disc(flank, Vector3(end * size.z * 0.32, h * 0.33, 0.054), 0.068, 0.04, BRASS)


func tie_plate(center: Vector3, gauge: float) -> void:
	for s: float in SIDES:
		var seat := Transform3D(Basis.IDENTITY, center + Vector3(s * gauge, 0.043, 0))
		_box(seat, Vector3.ZERO, Vector3(0.35, 0.019, 0.215), STEEL)
		for offset: float in SIDES:
			_piece(_drums, seat, Vector3(0.122 * offset, 0.027, 0), Vector3(0.058, 0.04, 0.058), BRASS)


func hoist(start: Vector3, end: Vector3, carriage: Vector3, lifted: Vector3) -> void:
	var frame := Transform3D(Basis.IDENTITY, carriage)
	for s: float in SIDES:
		var face := frame.rotated_local(Vector3.UP, PI if s < 0 else 0.0)
		_disc(face, Vector3.BACK * 0.65, 1.19, 0.35, IRON)
		_disc(face, Vector3.BACK * 0.84, 1.03, 0.12, BRONZE)
		_disc(face, Vector3.BACK * 0.93, 0.85, 0.13, STEEL)
		for i in 8:
			var spoke := face.rotated_local(Vector3.BACK, i * TAU / 8)
			_box(spoke, Vector3(0, 0.61, 1.01), Vector3(0.13, 0.56, 0.085), IRON)
			_disc(spoke, Vector3(0, 0.95, 0.94), 0.065, 0.09, BRASS)
		_disc(face, Vector3.BACK * 1.05, 0.37, 0.2, BRASS)
		_disc(face, Vector3.BACK * 1.19, 0.19, 0.21, IRON)
		for i in 11:
			var joint := start.lerp(end, i * 0.1) + Vector3.BACK * (s * 0.59)
			_box(Transform3D(Basis.IDENTITY, joint), Vector3.UP * 0.53, Vector3(0.18, 1.91, 0.14), STEEL)
			_disc(face, face.affine_inverse() * joint, 0.22, 0.21, BRASS)
		var load_frame := Transform3D(Basis.from_euler(Vector3(0.04, 0.22, -0.085)), lifted)
		_box(load_frame, Vector3(s * 1.1, -0.135, 0), Vector3(0.18, 0.82, 2.48), BRONZE)
		for edge: float in SIDES:
			var hook := load_frame * Vector3(s * 1.1, 0.18, edge * 1.05)
			_beam(carriage + Vector3(s * 0.73, 0, edge * 0.49), hook, 0.061, 0.068, BRONZE)
			_disc(load_frame, Vector3(s * 1.1, -0.12, edge * 1.26), 0.086, 0.08, BRASS)


func stack(base: Vector3, height: float, width: float) -> void:
	var frame := Transform3D(Basis.IDENTITY, base)
	var mouth := Vector3.UP * (height + width * 0.12)
	_piece(_drums, frame, mouth, Vector3(width * 0.59, 0.06, width * 0.59), IRON)
	_piece(_drums, frame, mouth + Vector3.UP * 0.04, Vector3(width * 0.43, 0.04, width * 0.43), Color.WHITE)
	if width > 3.5:
		_piece(_smoke, frame, mouth + Vector3.UP * 10.9, Vector3(width * 3.9, 22, 1), STEEL)
	_piece(_stacks, frame, Vector3.UP * height * 0.50, Vector3(width, height, width), STEEL)
	for t: float in [0.04, 0.18, 0.68, 0.91, 1.0]:
		var diameter := width * (1.12 - t * 0.38)
		var collar := Vector3.UP * height * t
		_piece(_drums, frame, collar, Vector3(diameter, width * 0.13, diameter), IRON)
		_piece(_drums, frame, collar + Vector3.UP * width * 0.07,
			Vector3(diameter * 1.02, width * 0.048, diameter * 1.02), BRONZE)
	for i in 8:
		var rib := frame.rotated_local(Vector3.UP, i * TAU / 8)
		_box(rib, Vector3(0, height * 0.79, width * 0.344), Vector3(width * 0.07, height * 0.19, width * 0.085), IRON)
		_box(rib, Vector3(0, height * 0.79, width * 0.39), Vector3(width * 0.031, height * 0.155, width * 0.02), Color.WHITE)


func arcade(shoulder: Vector3, crown: Vector3) -> void:
	var edge := Vector3.BACK * 1.32
	_beam(shoulder + edge, crown + edge, 0.23, 0.21, BRONZE)
	for i in 5:
		var seat := Transform3D(Basis.IDENTITY, shoulder.lerp(crown, i * 0.25))
		_box(seat, Vector3.ZERO, Vector3(0.48, 2.03, 2.82), STEEL)
		_disc(seat, edge + Vector3.BACK * 0.13, 0.15, 0.14, BRASS)
	# Suspension cable under the masonry.
	var low := shoulder.lerp(crown, 0.5) + Vector3.DOWN * 3.8
	var prev := shoulder
	for i in range(1, 13):
		var t := i / 12.0
		var p := shoulder.bezier_interpolate(low, low, crown, t)
		_beam(prev, p, 0.081, 0.081, IRON)
		prev = p
		if i % 3 == 0:
			_beam(p, shoulder.lerp(crown, t), 0.12, 0.12, BRONZE)


func furnace(center: Vector3) -> void:
	var hub := Transform3D(Basis.IDENTITY, center)
	for i in 32:
		var spoke := hub.rotated_local(Vector3.BACK, TAU * i / 32)
		_box(spoke, Vector3(0, 5.98, 0.31), Vector3(0.86, 0.89, 0.34), STEEL)
		_box(spoke, Vector3(0, 6.18, 0.51), Vector3(0.79, 0.075, 0.12), BRASS)
		_disc(spoke, Vector3(0, 5.84, 0.55), 0.106, 0.18, BRONZE)
		if i % 4 == 0:
			_box(spoke, Vector3(0, 5.18, 0.17), Vector3(0.41, 1.45, 0.7), IRON)
	for s: float in SIDES:
		stack(center + Vector3(s * 10.1, 10.8, -2.85), 12.7 + s * 2.4, 4.1)
		stack(center + Vector3(s * 16, -10, -7.7), 25.0 - s * 3.0, 4.8)
		for i in 3:
			var pipe := center + Vector3(s * (13.37 + i * 0.82), -9.9, -1.64)
			var top := pipe + Vector3.UP * (18.0 - i * 2.0)
			_beam(pipe, top, 0.69, 0.72, BRONZE)
			_beam(top, top + Vector3(-s * (2.8 + i * 0.82), 1.38, 0), 0.69, 0.72, BRONZE)
			for j in 4:
				_box(hub, pipe - center + Vector3.UP * (2 + j * 3.2), Vector3(0.82, 0.3, 0.86), STEEL)
		var tower := center + Vector3(s * 10.1, 8.45, 0)
		for j in 5:
			_box(hub, tower - center + Vector3((j - 2) * 0.81, 0, 0), Vector3(0.31, 4.6, 0.94), STEEL)
		var support := center + Vector3(s * 30, 2, -6)
		_beam(tower, support, 0.47, 0.62, BRONZE)
		_beam(tower, support + Vector3.DOWN * 2, 0.16, 0.32, IRON)
		_box(hub, support - center + Vector3.DOWN * 6, Vector3(3.4, 16.0, 4.6), STEEL)
		stack(support + Vector3.UP * 1.9, 7.5, 3.3)
		for j in 4:
			_box(hub, support - center + Vector3.DOWN * (j * 3.0), Vector3(3.8, 0.41, 4.9), BRONZE)
		# Break up the horizon behind the gate without adding walkable ledges.
		for j in 6:
			var high := 8.0 + (j * 7 + int(s) + 1) % 11
			var bay := Vector3(s * (17 + j * 6), -10, -13 - j % 3 * 3)
			_box(hub, bay, Vector3(6.3, high * 2, 7.1), STEEL)
			_box(hub, bay + Vector3.UP * high, Vector3(6.7, 0.72, 7.5), IRON)
			for k in 3:
				_box(hub, bay + Vector3((k - 1) * 1.29, high - 2.55, 3.58), Vector3(0.24, 2.9, 0.14), BRONZE)
