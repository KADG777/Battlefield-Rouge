extends "res://environments/fear/sanctum.gd"
## The arena shares the outer castle shell and all its collision with FearSanctum.
## Only the boss room has the eclipse, stone judges and suspended reliquary.
const GLASSWORK := preload("res://environments/fear/tribunal_glass.gdshader")
const SIDES := [-1.0, 1.0]
const MOON := Vector3(0, 15.12, -27.68)

var _gilt := _material(Color("c09564"), 0.35, 0.12)
var _pearl := _material(Color("ffcf8f"), 0.38, 1.6)
var _iris := _material(Color("9c71ff"), 0.36, 1.7)
var _veil := _material(Color("352052"), 0.89)
var _slate := _material(Color("333048"), 0.64)
var _ivory := _material(Color("b7abc9"), 0.57)
var _void := _material(Color("0b0614"), 0.95)
var _drum := CylinderMesh.new()
var _taper := CylinderMesh.new()
var _orb := SphereMesh.new()
var _opening := 0.0
var _released := false


func set_released(value: bool) -> void:
	_released = value


func _process(delta: float) -> void:
	super(delta)
	var target := 1.0 if _released else 0.0
	if _opening != target:
		_opening = move_toward(_opening, target, delta / 1.8)
		_medallion.set_shader_parameter("reveal", smoothstep(0.0, 1.0, _opening))


func _build_environment() -> void:
	super()
	environment.volumetric_fog_density = 0.0052
	environment.fog_density = 0.0041
	environment.fog_light_color = Color("3b245e")
	environment.ambient_light_energy = 0.66
	environment.volumetric_fog_albedo = Color("996bc8")
	walk_stone.set_shader_parameter("stone_albedo", Color("534e6c"))
	_frame.roughness = 0.54
	_metal.roughness = 0.46
	(get_node("MoonKeyLight") as DirectionalLight3D).light_energy = 0.63
	environment.glow_intensity = 0.66
	environment.glow_hdr_threshold = 1.18
	_glass.shader = GLASSWORK
	_medallion.shader = GLASSWORK
	_medallion.set_shader_parameter("eclipse", true)
	_medallion.set_shader_parameter("reveal", _opening)
	_gilt.metallic = 0.52
	_void.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ivory.emission_enabled = true
	_ivory.emission = Color("baaadb")
	_ivory.emission_energy_multiplier = 0.21
	_veil.cull_mode = BaseMaterial3D.CULL_DISABLED
	for shape: CylinderMesh in [_drum, _taper]:
		shape.height = 1.0
		shape.radial_segments = 10
		shape.rings = 0
	_taper.top_radius = 0.0
	_taper.radial_segments = 6
	_orb.radial_segments = 12
	_orb.rings = 4


func _cast(shape: Mesh, mat: Material, center: Vector3, size: Vector3, axis := Basis.IDENTITY) -> void:
	if not _batches.has(mat):
		var batch := SurfaceTool.new()
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		_batches[mat] = batch
	_batches[mat].append_from(shape, 0, Transform3D(axis * Basis.from_scale(size), center))


# Local XY plane, +Z towards the viewer. A small overlap closes the mitres.
func _ring(frame: Transform3D, r: float, width: float, depth: float, mat: Material, n := 48) -> void:
	var length := (r + width * 0.5) * 2.0 * tan(PI / n)
	for i in n:
		var edge := frame.rotated_local(Vector3.BACK, TAU * i / n)
		_box(edge * (Vector3.UP * r), Vector3(length, width, depth), mat, edge.basis)


func _chain(a: Vector3, b: Vector3, gauge: float) -> void:
	var count := maxi(2, roundi(a.distance_to(b) / (gauge * 2.7)))
	var axis := (b - a).normalized()
	var right := axis.cross(Vector3.BACK).normalized()
	var frame := Basis(right, axis, right.cross(axis))
	var step := a.distance_to(b) / count
	for i in count:
		var link := frame.rotated(axis, PI * 0.5 * (i % 2) + 0.32)
		var p := a.lerp(b, (i + 0.5) / count)
		for s: float in SIDES:
			_box(p + s * link.x * gauge * 0.84, Vector3(gauge * 0.62, step * 1.33, gauge * 0.65), _metal, link)
			_box(p + s * axis * step * 0.66, Vector3(gauge * 2.1, gauge * 0.62, gauge * 0.65), _brass, link)


func _vault() -> void:
	super()
	# Recessed arcades on the two long walls. Stay beyond the islands' outer edges.
	for side: float in SIDES:
		var x := side * 14.65
		for i in 5:
			var z := 19.0 - 11.0 * i
			var foot := Vector3(x, 0, z)
			_cast(_drum, _slate, foot + Vector3.UP, Vector3(2.42, 17, 2.42))
			for flute in 7:
				var phi := (flute - 3) * 0.49
				var offset := Vector3(-side * cos(phi), 0, sin(phi)) * 1.12
				_cast(_drum, _ashlar, foot + offset, Vector3(0.49, 17.5, 0.49))
			for y: float in [-3.6, 1.48, 7.4, 8.7]:
				_cast(_drum, _frame, foot + Vector3.UP * y, Vector3(3.17, 0.55, 3.17))
				_cast(_drum, _gilt, foot + Vector3.UP * (y + 0.19), Vector3(3.22, 0.082, 3.22))
			# Stone ribs converge above the nave.
			var last := foot + Vector3.UP * 8.7
			for j in range(1, 9):
				var t := j / 8.0
				var next := Vector3(x * (1.0 - t * t), 8.7 + 11.5 * t, z)
				_rib(last, next, 0.59, _slate)
				_rib(last + Vector3.DOWN * 0.33, next + Vector3.DOWN * 0.33, 0.076, _gilt)
				last = next
			if i < 4:
				_gallery(side, z - 5.5)
	_crown()
	_commit_architecture()


func _gallery(side: float, z: float) -> void:
	var x := side * 14.5
	for h: float in [1.4, -3.6]:
		_box(Vector3(x, h, z), Vector3(4.6, 0.55, 10.9), _ashlar)
		_box(Vector3(x - side * 0.18, h - 0.4, z), Vector3(4.5, 0.31, 11.0), _frame)
		_box(Vector3(x - side * 2.4, h + 0.12, z), Vector3(0.11, 0.082, 10.9), _gilt)
		for k in range(-5, 6):
			_box(Vector3(x - side * 2.15, h + 0.69, z + k * 0.87), Vector3(0.23, 0.95, 0.23), _frame)
		_box(Vector3(x - side * 2.15, h + 1.2, z), Vector3(0.46, 0.21, 9.7), _slate)
	for s: float in SIDES:
		var spring := Vector3(x - side * 0.6, 6.1, z + s * 5.1)
		var last := spring
		for i in range(1, 7):
			var t := i / 6.0
			var next := Vector3(spring.x, spring.y + 5.36 * t, z + s * 5.1 * (1.0 - t * t))
			_rib(last, next, 0.64, _slate)
			_rib(last - Vector3.UP * 0.38, next - Vector3.UP * 0.38, 0.079, _gilt)
			last = next
		for j in 3:
			var candle := Vector3(side * 12.32, 2.7, z + s * (0.84 + j * 1.34))
			_votives(candle)
	# Rows of silent, veiled witnesses between the lancets and the balustrade.
	for k in range(-2, 3):
		var p := Vector3(side * 13.3, 1.7, z + k * 1.54)
		var h := 1.66 + 0.17 * (k % 2)
		_cast(_taper, _void, p + Vector3.UP * h * 0.68, Vector3(1.38, h * 1.42, 1.38))
		_cast(_orb, _veil, p + Vector3.UP * h, Vector3(0.72, 0.95, 0.7))
		_cast(_orb, _void, p + Vector3(-side * 0.21, h, 0), Vector3(0.45, 0.68, 0.52))
		_box(p + Vector3(-side * 0.435, h, 0), Vector3(0.02, 0.04, 0.2), _iris)


func _votives(p: Vector3) -> void:
	for j in 3:
		var h := 0.21 + 0.14 * ((j + 1) % 3)
		var point := p + Vector3((j - 1) * 0.155, 0, (j - 1) * 0.148)
		_cast(_drum, _ivory, point + Vector3.UP * h * 0.5, Vector3(0.119, h, 0.119))
		_cast(_taper, _pearl, point + Vector3.UP * (h + 0.081), Vector3(0.1, 0.19, 0.1))


func _crown() -> void:
	var center := Vector3(0, 13.75, -0.85)
	var wheel := Transform3D(Basis(Vector3.RIGHT, -PI / 2), center)
	_ring(wheel, 6.3, 0.56, 0.68, _frame, 64)
	_ring(wheel.translated_local(Vector3.FORWARD * 0.36), 6.3, 0.092, 0.082, _iris, 64)
	_ring(wheel, 4.6, 0.22, 0.36, _gilt, 64)
	_ring(wheel.translated_local(Vector3.BACK * 1.2), 3.64, 0.16, 0.24, _brass)
	for i in 24:
		var arm := wheel.rotated_local(Vector3.BACK, TAU * i / 24.0)
		var tip := arm * Vector3(0, 6.3, 0)
		var drop := 1.23 if i % 3 else 2.48
		_rib(tip, arm * Vector3(0, 4.6, 0), 0.17, _metal)
		_rib(arm * Vector3(0, 4.6, 0), arm * Vector3(0, 3.64, 1.2), 0.105, _gilt)
		_cast(_taper, _brass, tip - Vector3.UP * drop * 0.5, Vector3(0.49, drop, 0.49), Basis(Vector3.RIGHT, PI))
		_cast(_orb, _iris, tip - Vector3.UP * drop, Vector3(0.15, 0.46, 0.15))
		if i % 6 == 3:
			_chain(tip, center + (tip - center) * 1.96 + Vector3.UP * 2.6, 0.114)
	# Suspended fleuron below the crown. No points descend into the boss's attack plane.
	_ring(wheel, 2.66, 0.19, 0.28, _gilt)
	_ring(wheel.translated_local(Vector3.FORWARD * 0.17), 2.64, 0.063, 0.11, _iris)
	for i in 12:
		var axis := wheel.rotated_local(Vector3.BACK, TAU * i / 12.0)
		var a := axis * Vector3(0, 0.64, -0.56)
		var b := axis * Vector3(0, 3.64, 1.2)
		for s: float in SIDES:
			var joint := axis * Vector3(0.58 * s, 2.24, 0)
			_rib(a, joint, 0.12, _brass)
			_rib(joint, b, 0.115, _gilt)
			_rib(joint, axis * Vector3(0, 2.66, 0), 0.077, _iris)
	_cast(_drum, _metal, center, Vector3(1.82, 1.32, 1.82))
	_cast(_drum, _gilt, center - Vector3.UP * 0.61, Vector3(1.96, 0.21, 1.96))
	_cast(_taper, _iris, center - Vector3.UP * 1.83, Vector3(1.34, 2.45, 1.34), Basis(Vector3.RIGHT, PI))
	_omni(center - Vector3.UP * 1.8, Color("9964fa"), 4.3, 9.5)


func _chancel() -> void:
	_box(Vector3(0, 1.4, -28.3), Vector3(35.4, 40, 0.8), _slate)
	_box(Vector3(0, 1.4, 23.5), Vector3(35.4, 40, 1.0), _wall)
	_wall_solid("ChancelFrontWall", Vector3(0, 2.4, 23.5), Vector3(35.4, 42.0, 1.0))
	var circle := PackedVector2Array()
	for i in 96:
		circle.append(Vector2(0, 0.5) + Vector2.from_angle(i * TAU / 96) * 0.5)
	_pane(MOON - Vector3.UP * 4.73, Vector3.RIGHT, Vector2.ONE * 9.46,
		circle, _medallion, Vector2(0, 0.5), "RoseWindow")
	var rose := Transform3D(Basis.from_scale(Vector3(0.83, 0.83, 1)), MOON + Vector3.BACK * 0.2)
	_ring(rose, 5.78, 0.45, 0.48, _frame, 72)
	_ring(rose.translated_local(Vector3.BACK * 0.27), 5.81, 0.124, 0.11, _gilt, 72)
	_ring(rose.translated_local(Vector3.BACK * 0.18), 5.36, 0.11, 0.17, _brass, 72)
	for i in 32:
		var ray := rose.rotated_local(Vector3.BACK, TAU * i / 32.0)
		_cast(_taper, _gilt, ray * Vector3(0, 5.14, 0.26), Vector3(0.27, 1.16, 0.2),
			ray.basis.rotated(Vector3.BACK, PI))
		if i % 2 == 0:
			_box(ray * Vector3(0, 5.83, 0.41), Vector3(0.29, 0.29, 0.17),
				_pearl, ray.basis.rotated(Vector3.BACK, PI * 0.25))
	for s: float in SIDES:
		for j in 2:
			_lancet(Vector3(s * (9.0 + 3.7 * j), 2.1, -27.75), Vector3.RIGHT, 2.89, 11.8 - 2.7 * j)
		for j in 7:
			var h := 13.9 - j * 1.08
			var p := Vector3(s * (5.5 + j * 1.49), 0, -26.16)
			_box(p + Vector3.UP * (h * 0.5 - 4), Vector3(1.25, h + 8, 1.34), _frame)
			_cast(_taper, _brass, p + Vector3.UP * (h + 1.24), Vector3(1.13, 2.8, 1.13))
			_box(p + Vector3(0, h - 3, 0.69), Vector3(0.114, 5.12, 0.088), _iris)
		_judge(s)
		_chain(Vector3(s * 12.55, 12, -14), Vector3(s * 5.38, 3.05, -22.4), 0.142)
		_omni(Vector3(s * 7.4, 5.6, -13.5), Color("b698ff"), 7.9, 11.0)
		_omni(Vector3(s * 3.2, 1.6, 13.4), Color("ffc18f"), 2.1, 6.0)
		_beacon(Vector3(s * 3.29, 0, 13.25))
		_torn_banner(Vector3(s * 6.65, 12.6, 21.75), 2.85, 9.2)
	_omni(Vector3(0, 9.5, -24.3), Color("ce8aff"), 6.7, 15.0)
	_portal(Vector3(0, landing_height, -26.95), 3.35, 5.1, 1.0)
	_portal(Vector3(0, 0, 22.35), 4.52, 11.4, -1.0)
	_commit_architecture()


func _portal(foot: Vector3, radius: float, height: float, sign_z: float) -> void:
	var toward := Vector3.BACK * sign_z
	_box(foot + Vector3.UP * height * 0.32, Vector3(radius * 2.0, height * 0.64, 0.25), _void)
	for s: float in SIDES:
		var base := foot + Vector3.RIGHT * s * radius
		_box(base + Vector3.UP * height * 0.3, Vector3(0.86, height * 0.68, 0.88), _ashlar)
		_box(base + Vector3.UP * height * 0.31 + toward * 0.47, Vector3(0.14, height * 0.66, 0.16), _gilt)
		_box(base + Vector3.UP * height * 0.62, Vector3(1.18, 0.5, 1.27), _frame)
		var last := base + Vector3.UP * height * 0.63
		for j in range(1, 9):
			var t := j / 8.0
			var point := foot + Vector3(s * radius * (1.0 - pow(t, 1.64)), height * (0.63 + t * 0.37), 0)
			_rib(last, point, 0.67, _ashlar)
			_rib(last + toward * 0.36, point + toward * 0.36, 0.11, _gilt)
			last = point
		for i in 6:
			var y := height * (0.97 - 0.32 * pow(i / 6.0, 2.2))
			_box(foot + Vector3(s * (i + 0.5) * radius / 6.0, y * 0.5, 0) + toward * 0.14,
				Vector3(radius / 6.0 - 0.062, y, 0.19), _frame)
		if sign_z < 0:
			_chain(base + Vector3.UP * 6.5 + toward * 0.48,
				foot + Vector3.UP * 3.1 + toward * 0.67, 0.15)
	var seal := Transform3D(Basis.IDENTITY, foot + Vector3.UP * height * 0.64 + toward * 0.41)
	_ring(seal, 0.69, 0.088, 0.13, _gilt, 24)
	_box(seal.origin, Vector3(0.50, 0.50, 0.22), _iris, Basis(Vector3.BACK, PI / 4))


func _beacon(p: Vector3) -> void:
	_cast(_drum, _slate, p + Vector3.UP * 0.62, Vector3(0.54, 1.31, 0.54))
	_cast(_drum, _frame, p + Vector3.UP * 0.065, Vector3(0.88, 0.13, 0.88))
	for i in 8:
		var axis := Basis(Vector3.UP, i * PI / 4)
		_box(p + axis * Vector3(0, 0.66, 0.267), Vector3(0.066, 0.97, 0.084), _brass, axis)
		_box(p + axis * Vector3(0, 0.81, 0.323), Vector3(0.083, 0.083, 0.035), _gilt,
			axis * Basis(Vector3.BACK, PI / 4))
	for h: float in [0.15, 1.13, 1.32]:
		_cast(_drum, _gilt, p + Vector3.UP * h, Vector3(0.79, 0.089, 0.79))
	_cast(_drum, _frame, p + Vector3.UP * 1.26, Vector3(0.85, 0.2, 0.85))
	for i in 6:
		var axis := Basis(Vector3.UP, TAU * i / 6)
		_box(p + axis * Vector3(0, 1.66, 0.35), Vector3(0.041, 0.66, 0.05), _metal, axis)
		for s: float in SIDES:
			_rib(p + axis * Vector3(0, 1.72, 0.35), p + axis * Vector3(s * 0.17, 1.98, 0.27), 0.029, _gilt)
	_cast(_orb, _pearl, p + Vector3.UP * 1.66, Vector3(0.27, 0.55, 0.27))
	_cast(_drum, _gilt, p + Vector3.UP * 1.98, Vector3(0.85, 0.08, 0.85))
	_cast(_taper, _brass, p + Vector3.UP * 2.28, Vector3(0.79, 0.56, 0.79))
	_cast(_orb, _gilt, p + Vector3.UP * 2.55, Vector3.ONE * 0.14)


# Pleated, tapering habit, built as successive elliptical cross sections.
func _mantle(pose: Transform3D) -> void:
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := PackedVector3Array()
	for row: Vector3 in [Vector3(0, 2.23, 1.68), Vector3(1.0, 2.07, 1.46), Vector3(4.58, 1.37, 1.06),
			Vector3(7.35, 2.08, 1.14), Vector3(7.78, 1.07, 0.82)]:
		var ring := PackedVector3Array()
		for i in 48:
			var a := TAU * i / 48.0
			var fold := 1.0 + 0.096 * cos(a * 12.0)
			ring.append(Vector3(sin(a) * row.y * fold, row.x, cos(a) * row.z * fold))
		if not last.is_empty():
			for i in ring.size():
				var j := (i + 1) % ring.size()
				for v: Vector3 in [last[i], ring[i], ring[j], last[i], ring[j], last[j]]:
					cloth.add_vertex(v)
		last = ring
	cloth.generate_normals()
	var robe := _mesh(cloth.commit(), _veil, pose.origin, "JudgeMantle")
	robe.basis = pose.basis


func _judge(side: float) -> void:
	var base := Vector3(8.82 * side, -0.51, -17.4)
	var pose := Transform3D(Basis(Vector3.UP, -side * 0.31), base)
	_cast(_drum, _wall, base + Vector3.DOWN * 7, Vector3(4.6, 14.1, 4.6))
	for y: float in [-2.1, -0.58, -0.13]:
		_cast(_drum, _frame, base + y * Vector3.UP, Vector3(5.5, 0.41, 5.5))
		_cast(_drum, _gilt, base + (y + 0.185) * Vector3.UP, Vector3(5.59, 0.095, 5.59))
	_mantle(pose)
	var halo := pose.translated_local(Vector3(0, 8.61, -0.54))
	_ring(halo, 2.01, 0.16, 0.14, _gilt, 40)
	_ring(halo, 1.79, 0.06, 0.12, _iris, 40)
	for i in range(-5, 6):
		var ray := halo.rotated_local(Vector3.BACK, i * 0.264)
		var tip := 2.2 if i % 2 == 0 else 1.1
		_cast(_taper, _brass, ray * Vector3(0, 1.91 + tip * 0.5, 0), Vector3(0.41, tip, 0.36), ray.basis)
	# The face is a recess beneath the brow. A blindfold leaves the real eye as the only target.
	_cast(_orb, _slate, pose * Vector3(0, 8.65, 0.25), Vector3(2.72, 3.19, 2.51), pose.basis)
	_cast(_orb, _void, pose * Vector3(0, 8.55, 1.04), Vector3(1.81, 2.36, 1.21), pose.basis)
	_box(pose * Vector3(0, 8.82, 1.59), Vector3(1.63, 0.31, 0.14), _gilt, pose.basis)
	for s: float in SIDES:
		var brow := pose * Vector3(s * 1.07, 8.76, 1.26)
		_rib(brow, pose * Vector3(0, 9.94, 1.16), 0.35, _ivory)
		_rib(brow, pose * Vector3(s * 0.95, 7.26, 1.36), 0.29, _ivory)
		_rib(pose * Vector3(s * 0.41, 8.63, 1.61), pose * Vector3(s * 0.32, 7.93, 1.55), 0.065, _gilt)
		_rib(pose * Vector3(s * 0.84, 7.8, 1.19), pose * Vector3(0, 6.81, 1.32), 0.13, _gilt)
		for j in 3:
			var gem := pose * Vector3(s * (0.99 + 0.31 * j), 7.2 - 0.16 * j, 1.36)
			_box(gem, Vector3(0.2, 0.2, 0.09), _gilt, pose.basis * Basis(Vector3.BACK, PI / 4))
		# Two falling embroidered seams on either side of the sword.
		for j in 2:
			var top := Vector3(s * (0.61 + 0.21 * j), 4.67, 1.19)
			var bottom := Vector3(s * (1.12 + 0.31 * j), 0.34, 1.57 - 0.18 * j)
			_rib(pose * top, pose * bottom, 0.084 if j == 0 else 0.05, _brass)
			_box(pose * bottom, Vector3(0.21, 0.21, 0.12), _gilt, pose.basis * Basis(Vector3.BACK, PI / 4))
		# Layered pauldrons, sleeves and gauntlets together over a point-down sword.
		for j in 3:
			var tilt := pose.basis * Basis(Vector3.BACK, -s * 0.44)
			_cast(_orb, _brass if j == 1 else _slate, pose * Vector3(s * (1.71 + j * 0.1), 7.21 - j * 0.33, 0.06),
				Vector3(2.6, 0.9, 2.7), tilt)
		var elbow := pose * Vector3(s * 2.0, 5.08, 0.93)
		var wrist := pose * Vector3(s * 0.51, 5.84 + s * 0.19, 1.81)
		_rib(pose * Vector3(s * 1.84, 6.55, 0), elbow, 1.17, _slate)
		_rib(elbow, wrist, 0.91, _slate)
		_rib(elbow + pose.basis.z * 0.49, wrist + pose.basis.z * 0.49, 0.11, _gilt)
		for j in 4:
			_box(pose * Vector3(s * (0.1 + j * 0.12), 5.84 + s * 0.23, 2.01),
				Vector3(0.107, 0.36, 0.54), _ivory, pose.basis)
		_rib(pose * Vector3(s * 0.34, 5.1, 1.84), pose * Vector3(s * 1.14, 5.36, 1.8), 0.18, _gilt)
		_rib(pose * Vector3(s * 0.35, 4.91, 1.91), pose * Vector3(s * 0.20, 1.12, 1.91), 0.06, _pearl)
		_rib(pose * Vector3(s * 0.20, 1.12, 1.91), pose * Vector3(0, 0.44, 1.91), 0.06, _pearl)
	_box(pose * Vector3(0, 5.79, 1.85), Vector3(0.24, 1.67, 0.24), _gilt, pose.basis)
	_box(pose * Vector3(0, 6.72, 1.85), Vector3.ONE * 0.42, _iris, pose.basis * Basis(Vector3.BACK, PI / 4))
	_box(pose * Vector3(0, 5.08, 1.88), Vector3(1.37, 0.16, 0.31), _gilt, pose.basis)
	_box(pose * Vector3(0, 5.09, 2.07), Vector3(0.37, 0.37, 0.13), _iris, pose.basis * Basis(Vector3.BACK, PI / 4))
	_box(pose * Vector3(0, 3.02, 1.88), Vector3(0.47, 3.93, 0.11), _ivory, pose.basis)
	_box(pose * Vector3(0, 3.04, 1.96), Vector3(0.085, 3.46, 0.09), _brass, pose.basis)
	_cast(_taper, _ivory, pose * Vector3(0, 0.77, 1.88), Vector3(0.49, 0.73, 0.19),
		pose.basis * Basis(Vector3.RIGHT, PI))


func _bridge_details() -> void:
	# Plate bands end at the gaps. The three rotating slabs never carry fixed trim.
	_medallion_floor(Vector3(0, 0.006, 17.5), 3.18)
	_medallion_floor(Vector3(0, 0.014, -8.0), 3.56)
	for s: float in SIDES:
		for line: float in [4.06, 4.32]:
			_box(Vector3(s * line, 0.012, 17.4), Vector3(0.075, 0.022, 10.74), _gilt)
		for z: float in [8.0, -8.0]:
			var p := Vector3(s * 7, 0.014, z)
			_medallion_floor(p, 2.55)
			_cast(_drum, _slate, p + Vector3.DOWN * 1.2, Vector3(7.05, 1.21, 7.05))
			_cast(_drum, _frame, p + Vector3.DOWN * 1.81, Vector3(6.67, 0.29, 6.67))
			_cast(_drum, _gilt, p + Vector3.DOWN * 1.99, Vector3(6.43, 0.08, 6.43))
			_cast(_taper, _ashlar, p + Vector3.DOWN * 5.4, Vector3(6.25, 7.0, 6.25), Basis(Vector3.RIGHT, PI))
			for i in 8:
				var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0)
				_rib(p + dir * 3.0 - Vector3.UP * 1.85, p + dir * 0.51 - Vector3.UP * 7.3, 0.18, _frame)
			_chain(p + Vector3(s * 3.32, -0.56, 0), Vector3(s * 14.28, 7.5, z), 0.134)
		for edge: float in SIDES:
			var x := s * 7 + edge * 1.28
			_box(Vector3(x, -0.008, 0), Vector3(0.12, 0.018, 8.97), _gilt)
			_box(Vector3(x, -0.29, 0), Vector3(0.19, 0.17, 9.08), _frame)
			for j in range(-4, 5):
				_box(Vector3(x, 0.004, j), Vector3(0.19, 0.022, 0.19), _rim, Basis(Vector3.UP, PI * 0.25))
		for z: float in [2.5, -2.5, 7.45]:
			_box(Vector3(s * 1.91, 0.014, z), Vector3(0.113, 0.021, 1.04), _gilt)
		_box(Vector3(s * 1.91, 0.014, 10), Vector3(0.113, 0.021, 3.92), _gilt)
		_box(Vector3(s * 6.69, -0.26, 11.48), Vector3(6.31, 0.18, 0.12), _frame)
		_box(Vector3(s * 6.9, 0.005, 11.31), Vector3(6.86, 0.02, 0.064), _gilt)


func _medallion_floor(center: Vector3, r: float) -> void:
	var seal := Transform3D(Basis(Vector3.RIGHT, -PI / 2), center)
	_ring(seal, r, 0.144, 0.015, _frame, 40)
	_ring(seal, r * 0.89, 0.048, 0.017, _gilt, 40)
	_ring(seal, r * 0.296, 0.084, 0.016, _brass, 24)
	for i in 20:
		var mark := seal.rotated_local(Vector3.BACK, TAU * i / 20.0)
		_box(mark * Vector3(0, r, 0.012), Vector3(0.14, 0.14, 0.018), _gilt,
			mark.basis.rotated(Vector3.UP, PI / 4))
	# The engraved eye is deliberately unlit to distinguish it from attack warnings.
	for s: float in SIDES:
		var last := center - Vector3.RIGHT * (r * 0.77)
		for j in range(1, 13):
			var x := j / 6.0 - 1.0
			var point := center + Vector3(x * r * 0.77, 0.0, s * r * 0.322 * (1.0 - x * x))
			var chord := point - last
			_box((point + last) * 0.5, Vector3(0.078, 0.022, chord.length() + 0.01),
				_gilt, Basis.looking_at(chord))
			last = point
	_box(center, Vector3(r * 0.082, 0.018, r * 0.42), _frame)


func dress_stairs(start_z: float, end_z: float, width: float) -> void:
	super(start_z, end_z, width)
	var step := (start_z - end_z) / 18.0
	for s: float in SIDES:
		for j in 18:
			var y := landing_height * (j + 0.5) / 18.0
			var p := Vector3(s * (width * 0.5 - 0.37), y, start_z - (j + 0.5) * step)
			_box(p + Vector3.UP * 0.01, Vector3(0.087, 0.016, step - 0.075), _gilt)
			if j % 3 == 1:
				_votives(p + Vector3.RIGHT * s * 0.205)
	_commit_architecture()


func _crypt() -> void:
	# A deep shaft with broken flying buttresses and rings descending below the kill plane.
	var pit := PlaneMesh.new()
	pit.size = Vector2(66, 66)
	var stars := ShaderMaterial.new()
	stars.shader = preload("res://environments/fear/tribunal_abyss.gdshader")
	_mesh(pit, stars, Vector3(0, -26, 0), "StarlessWell")
	for i in 3:
		var level := Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, -7.6 - 5.5 * i, 0))
		var r := 11.5 - 2.2 * i
		_ring(level, r, 0.75, 1.06, _slate, 32)
		_ring(level, r - 0.45, 0.16, 0.15, _iris, 32)
		for j in 16:
			var axis := level.rotated_local(Vector3.BACK, j * TAU / 16.0)
			var foot := axis * Vector3(0, r, 0)
			var tooth := 1.8 + 1.12 * (j % 2)
			_cast(_taper, _brass, foot + Vector3.UP * (tooth * 0.5), Vector3(0.8, tooth, 0.8))
			_rib(foot, axis * Vector3(0, r - 2.2, -5.5), 0.36, _ashlar)
	for s: float in SIDES:
		for z: float in [-3.5, 3.5]:
			_chain(Vector3(s * 7, -0.38, z), Vector3(s * 5.4, -18.8, z), 0.113)
		_omni(Vector3(s * 4, -4.5, 0), Color("8d4fff"), 6.1, 10.5)


func _ghosts() -> void:
	super()
	# Open lanes under both sides of the bridge, clear of the island supports.
	for s: float in SIDES:
		_abyss_routes.append(_make_ghost_route([
			Vector3(s * 3.5, -2.2, -1.7), Vector3(s * 5, -3.8, 2.3),
			Vector3(s * 3, -5.4, 5.5), Vector3(s * 2.3, -4.7, 0.6),
			Vector3(s * 4.5, -3.4, -2.2)]))
		var spirit := ghosts[0].duplicate() as Node3D
		spirit.name = "DrownedWitness"
		spirit.scale *= 0.82
		scenery.add_child(spirit, true)
		abyss_ghosts.append(spirit)
	_fly_ghosts()
