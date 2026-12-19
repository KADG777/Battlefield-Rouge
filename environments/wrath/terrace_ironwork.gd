extends "res://environments/wrath/kiln_ironwork.gd"
## Fittings cast into the second room's existing batches. Local +Z faces the viewer.
const SCALE_IRON := Color("191820")
const COPPER := Color("b97646")
const TILE := Color("d4beb0")
const CINDER := Color("47363a")

var _bolt := CylinderMesh.new()
var _stamp := stamp_mesh()


func _init(heat: Material) -> void:
	super(heat)
	_bolt.height = 1
	_bolt.radial_segments = 6
	_bolt.rings = 0
	_bolt.cap_bottom = false


func _disc(frame: Transform3D, pos: Vector3, radius: float, depth: float, tint: Color) -> void:
	if radius >= 0.14:
		super(frame, pos, radius, depth, tint)
		return
	var axis := frame.translated_local(pos).rotated_local(Vector3.RIGHT, PI / 2)
	_piece(_bolt, axis, Vector3.ZERO, Vector3(radius * 2, depth, radius * 2), tint)


func flush(parent: Node3D) -> void:
	# A room-wide MultiMesh would keep the entry crane and every rivet in
	# view even at the far door. Keep one smoke batch for deprivation.
	var courts: Array[Dictionary] = [{}, {}, {}]
	for mesh: Mesh in _batches:
		for material: Material in _batches[mesh]:
			for part: Array in _batches[mesh][material]:
				var z: float = part[0].origin.z
				var region := 1 if mesh == _smoke or absf(z) < 17.0 else (0 if z > 0 else 2)
				var court := courts[region]
				if not court.has(mesh):
					court[mesh] = {}
				if not court[mesh].has(material):
					court[mesh][material] = []
				court[mesh][material].append(part)
	for court in courts:
		_batches = court
		super(parent)


func _band(frame: Transform3D, radius: float, gauge: float, depth: float, count: int, tint: Color) -> void:
	var length := 2.0 * radius * tan(PI / count)
	for i in count:
		var mount := frame.rotated_local(Vector3.BACK, i * TAU / count)
		_box(mount, Vector3.UP * radius, Vector3(length, gauge, depth), tint)


func mill(hub: Vector3, support: Vector3) -> void:
	var wheel := Transform3D(Basis.IDENTITY, hub)
	# The horizontal spindle terminates in a triangular, braced bearing on the bank.
	var bearing := Vector3(hub.x, hub.y, support.z + 1.02)
	_beam(bearing, support + Vector3.UP * 3.48, 0.35, 0.48, STEEL)
	_beam(bearing, support + Vector3.UP * 0.72, 0.32, 0.48, IRON)
	_disc(wheel, Vector3.FORWARD * 1.46, 0.31, 3.14, BRONZE)
	_disc(wheel, Vector3.FORWARD * 2.85, 0.59, 0.49, IRON)
	for i in 3:
		_disc(wheel, Vector3.FORWARD * (1.24 + i * 0.62), 0.39, 0.105, STEEL)
	_disc(wheel, Vector3.ZERO, 1.24, 1.27, SCALE_IRON)
	for side: float in SIDES:
		var face := wheel.rotated_local(Vector3.UP, PI if side < 0 else 0.0)
		_disc(face, Vector3.BACK * 0.62, 1.4, 0.16, BRONZE)
		_disc(face, Vector3.BACK * 0.71, 1.29, 0.12, IRON)
		_band(face.translated_local(Vector3.BACK * 0.79), 1.07, 0.08, 0.05, 24, Color.WHITE)
		_disc(face, Vector3.BACK * 0.86, 0.56, 0.24, STEEL)
		_disc(face, Vector3.BACK * 1.0, 0.44, 0.15, COPPER)
		_disc(face, Vector3.BACK * 1.1, 0.32, 0.13, SCALE_IRON)
		_disc(face, Vector3.BACK * 1.18, 0.21, 0.12, BRASS)
		for i in 12:
			var tooth := face.rotated_local(Vector3.BACK, i * TAU / 12)
			_box(tooth, Vector3(0, 1.38, 0.59), Vector3(0.26, 0.34, 0.46), STEEL)
			_disc(tooth, Vector3(0, 1.35, 0.83), 0.065, 0.08, BRASS)
			if i % 2 == 0:
				var arm := tooth.rotated_local(Vector3.BACK, -0.24)
				_box(arm, Vector3(-0.17, 0.78, 0.86), Vector3(0.25, 0.8, 0.14), BRONZE)
				_box(arm, Vector3(-0.17, 0.79, 0.94), Vector3(0.11, 0.52, 0.04), COPPER)
			if side > 0:
				_box(tooth, Vector3(0, 1.24, 0), Vector3(0.14, 0.09, 1.16), STEEL)


func tap(frame: Transform3D) -> void:
	_box(frame, Vector3(0, 0, -0.11), Vector3(1.68, 0.94, 0.55), SCALE_IRON)
	_box(frame, Vector3(0, 0, 0.19), Vector3(1.18, 0.46, 0.085), Color.WHITE)
	_box(frame, Vector3(0, 0.34, 0.2), Vector3(1.9, 0.16, 0.25), BRONZE)
	_box(frame, Vector3(0, -0.24, 0.4), Vector3(1.34, 0.13, 0.6), STEEL)
	for side: float in SIDES:
		_box(frame, Vector3(side * 0.66, -0.06, 0.42), Vector3(0.17, 0.53, 0.68), BRONZE)
		_disc(frame, Vector3(side * 0.66, -0.02, 0.78), 0.065, 0.06, BRASS)
		_box(frame, Vector3(side * 0.32, 0.22, 0.23), Vector3(0.095, 0.4, 0.14), STEEL)


func channel_edge(slot: Vector2, z: float, toward_lava: float) -> void:
	var n := floori((slot.y - slot.x) / 1.35)
	for i in n:
		var x := slot.x + 0.52 + i * 1.35
		var seat := Transform3D(Basis(Vector3.UP, PI if toward_lava < 0 else 0.0), Vector3(x, 0, z))
		var up := seat.rotated_local(Vector3.RIGHT, -PI / 2)
		_disc(up, Vector3(0, 0.17, 0.171), 0.082, 0.04, SCALE_IRON)
		_disc(up, Vector3(0, 0.17, 0.198), 0.049, 0.03, BRASS)
		_box(seat, Vector3(0, -0.16, 0.173), Vector3(0.19, 0.6, 0.155), STEEL)
		_disc(seat, Vector3(0, -0.18, 0.269), 0.057, 0.04, COPPER)
		if i == n - 1:
			continue
		var bay := seat.translated_local(Vector3(toward_lava * 0.675, 0, 0))
		_box(bay, Vector3(0, -0.19, 0.024), Vector3(1.31, 0.55, 0.09), SCALE_IRON)
		_box(bay, Vector3(0, -0.36, 0.09), Vector3(1.2, 0.072, 0.07), BRONZE)
		_box(bay, Vector3(0, -0.29, 0.08), Vector3(1.03, 0.044, 0.04), Color.WHITE)
		# Recessed drain and alternating firebrick teeth along the safe lip.
		_box(bay, Vector3(0, 0.014, -0.38), Vector3(1.32, 0.04, 0.39), IRON)
		for j in 5:
			var grate := bay.translated_local(Vector3((j - 2) * 0.228, 0.052, -0.38))
			_box(grate.rotated_local(Vector3.UP, 0.4), Vector3.ZERO, Vector3(0.104, 0.039, 0.4), STEEL)
			_box(bay, Vector3((j - 2) * 0.211, -0.16, 0.091), Vector3(0.096, 0.23, 0.055), CINDER)


func girder(x: float, width: float, start: Vector2, end: Vector2) -> void:
	var height := start.y
	var count := maxi(roundi((start.x - end.x) / 2.35), 2)
	var bay_width := (start.x - end.x) / count
	for side: float in SIDES:
		var edge := Vector3(x + side * width * 0.5, 0, start.x)
		var skeleton := Transform3D(Basis(Vector3.UP, side * PI / 2), edge)
		for i in count:
			var bay := skeleton.translated_local(Vector3(side * bay_width * (i + 0.5), height * 0.5, 0))
			var diagonal := Vector2(bay_width * 0.85, height * 0.71)
			_box(bay, Vector3(0, 0, 0.012), Vector3(bay_width - 0.1, height * 0.89, 0.051), CINDER)
			for s: float in SIDES:
				_box(bay, Vector3(0, s * height * 0.42, 0.055), Vector3(bay_width, 0.13, 0.13), STEEL)
			var plate := bay.rotated_local(Vector3.BACK, diagonal.angle() * (-1 if i % 2 else 1))
			_box(plate, Vector3.BACK * 0.1, Vector3(diagonal.length(), 0.15, 0.092), BRONZE)
			var seam := bay.translated_local(Vector3(-side * bay_width * 0.5, 0, 0.091))
			_box(seam, Vector3.ZERO, Vector3(0.21, height, 0.15), IRON)
			for s: float in SIDES:
				_disc(seam, Vector3(0, s * height * 0.39, 0.099), 0.062, 0.053, BRASS)


# A clipped corner and a bevel catch the light on the porcelain and its clasps.
static func stamp_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var rim := PackedVector2Array([Vector2(-0.49, 0.31), Vector2(-0.38, 0.5),
		Vector2(0.44, 0.5), Vector2(0.5, 0.39), Vector2(0.5, -0.27),
		Vector2(0.32, -0.5), Vector2(-0.45, -0.5), Vector2(-0.5, -0.4)])
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		var p := Vector3(a.x, a.y, 0.12)
		var q := Vector3(b.x, b.y, 0.12)
		var u := Vector3(a.x * 0.945, a.y * 0.86, 0.5)
		var v := Vector3(b.x * 0.945, b.y * 0.86, 0.5)
		var lo := Vector3(a.x, a.y, -0.5)
		var hi := Vector3(b.x, b.y, -0.5)
		for corner: Vector3 in [Vector3.BACK * 0.5, u, v, u, p, q, u, q, v, p, lo, hi, p, hi, q]:
			st.set_uv(Vector2(0.5 + corner.x, 0.5 - corner.y))
			st.add_vertex(corner)
	st.generate_normals()
	return st.commit()


func sheathing(frame: Transform3D, size: Vector3, ceramic: Material) -> void:
	if not _batches.has(_stamp):
		_batches[_stamp] = {ceramic: []}
	var w := size.x
	var h := size.y
	var count := clampi(roundi(h / 0.81), 2, 7)
	var inner := minf(1.75, w * 0.26) * 0.5 + 0.13
	var width := w * 0.5 - 0.18 - inner
	var rise := (h - 0.48) / count
	var face := frame.translated_local(Vector3.BACK * (size.z * 0.5 + 0.048))
	for side: float in SIDES:
		if width > 0.28:
			for i in count:
				var gap := 0.09 + 0.055 * sin(i * 2.4 + side * w)
				var run := width * (1.0 - gap)
				var y := rise * (i - (count - 1) * 0.5)
				var tile := face.translated_local(Vector3(side * (inner + width * 0.51), y, 0.022))
				var tilt := side * minf(0.082, rise * 0.115 / run) * (1 if i % 2 else -1)
				var plate := tile.rotated_local(Vector3.BACK, tilt + (PI if side < 0 else 0.0))
				var shape := Vector3(run, rise * 0.87, 0.21)
				_batches[_stamp][ceramic].append([plate.scaled_local(shape), TILE])
				var latch := tile.translated_local(Vector3(side * run * (-0.32 if i % 2 else 0.32), 0, 0.14))
				_box(latch, Vector3.ZERO, Vector3(0.123, rise * 0.64, 0.054), STEEL)
				_disc(latch, Vector3.BACK * 0.042, 0.043, 0.041, BRASS)
		var cap := frame.translated_local(Vector3(side * w * 0.34, h * 0.5 + 0.16, 0))
		_box(cap, Vector3.ZERO, Vector3(0.19, 0.069, size.z + 0.17), BRONZE)
		_box(cap, Vector3.UP * 0.039, Vector3(0.067, 0.031, size.z + 0.18), COPPER)
		if w < 2.35:
			continue
		# Kept off the working vent. The teeth sit on the end caps, visible when flanking.
		var flank := frame.rotated_local(Vector3.UP, side * PI / 2)
		flank = flank.translated_local(Vector3.BACK * (w * 0.5 + 0.046))
		var radius := minf(size.z * 0.24, h * 0.206)
		_seal(flank.scaled_local(Vector3(1, 1, 0.52)), radius)
		for end: float in SIDES:
			var key := flank.translated_local(Vector3(0, end * (radius + h * 0.5) * 0.5, 0))
			_box(key, Vector3.ZERO, Vector3(0.18, h * 0.5 - radius, 0.065), IRON)
			_box(key, Vector3.BACK * 0.04, Vector3(0.042, h * 0.5 - radius, 0.032), BRONZE)


func _seal(face: Transform3D, radius: float) -> void:
	var diamond := face.rotated_local(Vector3.BACK, PI * 0.25)
	_box(diamond, Vector3.BACK * 0.04, Vector3(1.48 * radius, 1.48 * radius, 0.1), SCALE_IRON)
	_box(diamond, Vector3.BACK * 0.101, Vector3(1.25 * radius, 1.25 * radius, 0.045), COPPER)
	_disc(face, Vector3.BACK * 0.129, radius * 0.72, 0.062, IRON)
	for i in range(-1, 2):
		var slit := Vector3(i * 0.33, 0.0, 0) * radius
		_box(face, slit + Vector3.BACK * 0.176, Vector3(radius * 0.14, radius * (1.03 - abs(i) * 0.42), 0.059), BRASS)


func grate(center: Vector3) -> void:
	var hub := Transform3D(Basis.IDENTITY, center)
	# Refractory liner between the incandescent firebox and the front ring.
	_band(hub.translated_local(Vector3.FORWARD * 1.67), 4.92, 0.25, 1.24, 32, SCALE_IRON)
	_band(hub.translated_local(Vector3.FORWARD * 0.51), 4.87, 0.17, 0.73, 32, BRONZE)
	for i in range(-4, 5):
		var x := i * 1.04
		var height := 2.0 * sqrt(4.94 * 4.94 - x * x)
		_box(hub, Vector3(x, 0, -1.06), Vector3(0.26, height, 0.44), SCALE_IRON)
		_box(hub, Vector3(x, 0, -0.826), Vector3(0.074, height * 0.97, 0.05), COPPER)
		for end: float in SIDES:
			_box(hub, Vector3(x, height * 0.45 * end, -0.91), Vector3(0.47, height * 0.12, 0.32), STEEL)
	# Swept vanes stand proud of the grate and close around the split-diamond seal.
	for i in 16:
		var root := hub.rotated_local(Vector3.BACK, (i + 0.5) * TAU / 16)
		var arm := root.translated_local(Vector3(0, 4.96, -0.11)).rotated_local(Vector3.BACK, 0.32)
		var reach := 1.34 if i % 2 else 2.06
		_box(arm, Vector3(0, -reach * 0.45, 0), Vector3(0.44, reach, 0.43), IRON)
		_box(arm, Vector3(-0.09, -reach * 0.45, 0.234), Vector3(0.088, reach * 0.89, 0.073), COPPER)
		_disc(arm, Vector3(0, -0.23, 0.29), 0.113, 0.165, BRASS)
	_band(hub.translated_local(Vector3.BACK * 0.21), 3.92, 0.124, 0.16, 32, BRONZE)
	var seal := hub.translated_local(Vector3.BACK * 0.52)
	for side: float in SIDES:
		var brace := seal.rotated_local(Vector3.BACK, side * 0.81)
		_box(brace, Vector3.ZERO, Vector3(0.29, 10.05, 0.42), SCALE_IRON)
		_box(brace, Vector3.BACK * 0.24, Vector3(0.095, 9.84, 0.09), BRONZE)
		var pier := hub.translated_local(Vector3(side * 10.1, -4.5, 0.44))
		for edge: float in SIDES:
			var trim := pier.translated_local(Vector3(edge * 2.62, 0, 0))
			_box(trim, Vector3.ZERO, Vector3(0.64, 10.5, 0.56), IRON)
			_box(trim, Vector3.BACK * 0.301, Vector3(0.17, 10.3, 0.09), BRONZE)
			for j in 5:
				_box(trim, Vector3(0, j * 2.05 - 4.3, 0.16), Vector3(0.87, 0.29, 0.59), STEEL)
		var door := pier.translated_local(Vector3(0, -2.33, 0.12))
		_box(pier, Vector3(0, 4.76, 0.08), Vector3(3.85, 0.56, 0.82), IRON)
		_box(pier, Vector3(0, 4.76, 0.51), Vector3(3.55, 0.11, 0.09), COPPER)
		_box(door, Vector3.ZERO, Vector3(3.35, 5.64, 0.42), SCALE_IRON)
		for j in 7:
			_box(door, Vector3(0, j * 0.62 - 1.89, 0.27), Vector3(3.12, 0.53, 0.18), STEEL)
		_seal(door.translated_local(Vector3.BACK * 0.38), 1.04)
		for j in 4:
			var pipe := pier.translated_local(Vector3((j - 1.5) * 0.74, 2.5, 0.11))
			_piece(_drums, pipe, Vector3.ZERO, Vector3(0.41, 4.57, 0.41), BRONZE)
			for y: float in [-1.75, 1.75]:
				_piece(_drums, pipe, Vector3.UP * y, Vector3(0.59, 0.31, 0.59), IRON)
		# Stepped crown against the sky.
		for j in 4:
			var crest := hub.translated_local(Vector3(side * (0.71 + j * 1.46), 9.3, -2.8))
			var rise := 5.86 - j * 0.97
			_box(crest, Vector3.ZERO, Vector3(1.26, rise, 2.02), STEEL)
			_box(crest, Vector3(0, rise * 0.5, 0), Vector3(1.46, 0.24, 2.22), BRONZE)
			_box(crest, Vector3(0, 0, 1.03), Vector3(0.24, rise * 0.73, 0.13), Color.WHITE)
	_seal(seal.translated_local(Vector3.BACK * 0.32), 2.11)
	_band(seal.translated_local(Vector3.BACK * 0.52), 1.61, 0.10, 0.16, 24, BRONZE)
	for i in range(-1, 2):
		_box(seal, Vector3(i * 0.696, 0, 0.538), Vector3(0.15, 1.97 - abs(i) * 0.89, 0.042), Color.WHITE)


func hammered_finish(stone: ShaderMaterial) -> void:
	# The existing mineral normal supplies casting pits without a new texture.
	_metal.normal_enabled = true
	_metal.normal_texture = stone.get_shader_parameter("micro_normal_tex")
	_metal.normal_scale = 0.21
	_metal.uv1_triplanar = true
	_metal.uv1_world_triplanar = true
	_metal.uv1_scale = Vector3.ONE * 0.31


func turntable() -> void:
	var table := Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 0.012, 38.5))
	_band(table, 4.67, 0.37, 0.019, 48, IRON)
	_band(table, 4.77, 0.048, 0.031, 48, COPPER)
	_band(table, 4.22, 0.079, 0.02, 48, BRONZE)
	for i in 32:
		var tie := table.rotated_local(Vector3.BACK, (i + 0.5) * TAU / 32)
		_box(tie, Vector3(0, 4.59, 0.015), Vector3(0.16, 0.5, 0.034), STEEL)
		_disc(tie, Vector3(0, 4.56, 0.041), 0.049, 0.038, BRASS)
	for side: float in SIDES:
		_box(table, Vector3(side * 0.67, 1.59, 0.061), Vector3(0.144, 11.76, 0.032), IRON)
		_box(table, Vector3(side * 0.67, 1.59, 0.086), Vector3(0.044, 11.76, 0.021), BRONZE)
		for j in 9:
			var rib := table.translated_local(Vector3(side * 2.37, (j - 4) * 0.59, 0))
			_box(rib, Vector3.ZERO, Vector3(2.68 - 0.039 * (j - 4) * (j - 4), 0.057, 0.022), BRONZE)
	for j in range(-3, 7):
		tie_plate(Vector3(0, 0, 38.5 - j * 1.1), 0.67)
		_box(table, Vector3(0, j * 1.1, 0.013), Vector3(1.8, 0.12, 0.034), STEEL)


func hoist(start: Vector3, end: Vector3, carriage: Vector3, lifted: Vector3) -> void:
	super(start, end, carriage, lifted)
	var head := start.lerp(end, 0.23) + Vector3.UP * 5.45
	var base := start.lerp(end, 0.23)
	_beam(base, head, 0.54, 1.26, STEEL)
	_beam(start, head, 0.37, 0.54, IRON)
	for side: float in SIDES:
		var eye := head + Vector3.BACK * (side * 0.57)
		_beam(eye, end + Vector3.BACK * (side * 0.53), 0.119, 0.119, BRONZE)
		_beam(eye, start.lerp(end, 0.55) + Vector3.UP, 0.088, 0.088, IRON)
		for z: float in [0.0, 0.17]:
			_disc(Transform3D(Basis.IDENTITY, eye), Vector3.BACK * side * z, 0.79 - 2.3 * z, 0.28, IRON if z == 0 else COPPER)
		_beam(start + Vector3(0, -0.23, side * 0.61), end + Vector3(0, -0.23, side * 0.61), 0.12, 0.12, COPPER)
	for i in 6:
		var bracket := head.lerp(end, (i + 1) / 8.0)
		_beam(bracket + Vector3.BACK * 0.56, Vector3(bracket.x, base.y + 0.52, bracket.z + 0.56), 0.077, 0.074, STEEL)
	# Bundled billets over the turntable line. Inset clasps carry the same seal as the gate.
	var tray := Transform3D(Basis.from_euler(Vector3(0.04, 0.22, -0.085)), lifted)
	for row in 3:
		for col in 4 - row:
			var bar := Vector3(0, 0.43 + row * 0.375, (col - (3 - row) * 0.5) * 0.49)
			_box(tray, bar, Vector3(2.73 - row * 0.21, 0.346, 0.43), IRON)
			for s: float in SIDES:
				_box(tray, bar + Vector3.RIGHT * s * (1.36 - row * 0.105), Vector3(0.041, 0.26, 0.34), Color.WHITE)
			if row == 0 or col == 0:
				_box(tray, bar + Vector3.DOWN * 0.18, Vector3(2.67 - row * 0.21, 0.033, 0.39), Color.WHITE)
	for s: float in SIDES:
		_box(tray, Vector3(s * 0.77, 0.78, 0), Vector3(0.14, 1.266, 2.01), BRONZE)
		_box(tray, Vector3(s * 0.77, 0, 1.21), Vector3(0.154, 0.52, 0.095), COPPER)
	_seal(tray.translated_local(Vector3(0, 0.21, 1.23)), 0.48)
	for i in range(-3, 4):
		_box(tray, Vector3(i * 0.267, -0.53, 0), Vector3(0.139, 0.085, 1.69), STEEL)


func foundry_row(side: float) -> void:
	# High service galleries and recessed bays close the gaps behind the chimney stacks.
	var row := Transform3D(Basis(Vector3.UP, -side * PI / 2), Vector3(side * 46.0, 0, 0))
	for i in 7:
		var height := 8.8 + 2.23 * ((i * 7 + int(side)) % 4)
		var bay := row.translated_local(Vector3((i - 3) * 15.6, height, 0))
		_box(bay, Vector3.DOWN * 10.0, Vector3(15.46, 20.0, 5.1), CINDER)
		_box(bay, Vector3.ZERO, Vector3(15.63, 0.68, 5.94), IRON)
		_box(bay, Vector3(0, -0.29, 2.98), Vector3(15.6, 0.18, 0.18), BRONZE)
		for k in 5:
			var vent := bay.translated_local(Vector3((k - 2) * 2.42, -2.3, 2.64))
			_box(vent, Vector3.ZERO, Vector3(1.81, 2.42, 0.34), IRON)
			for s: float in SIDES:
				_box(vent, Vector3(s * 0.34, 0, 0.19), Vector3(0.19, 1.86, 0.13), Color.WHITE if (i + k) % 3 else STEEL)
		for k in 3:
			var pipe := bay.translated_local(Vector3(-4.0 + k * 4.0, 0.91, 0))
			_piece(_drums, pipe, Vector3.ZERO, Vector3(2.2, 1.85, 2.2), STEEL)
			_piece(_drums, pipe, Vector3.UP, Vector3(2.55, 0.34, 2.55), BRONZE)
	for y: float in [5.62, 6.15, 7.18]:
		_box(row, Vector3(0, y, 7.48), Vector3(96, 0.5 if y < 6 else 0.13, 2.3 if y < 6 else 0.17), IRON)
	for j in 33:
		_box(row, Vector3((j - 16) * 3.0, 6.36, 7.48), Vector3(0.17, 1.83, 0.17), BRONZE)
