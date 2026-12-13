extends Node3D
## Model-local costume. Bake each rigid assembly once, then animate just its pivot.
const FINISH := preload("res://actors/enemy/sorrow/vigil_finish.gdshader")
const INK := Color("#0b1633")
const BLUE := Color("#133971")
const SEA := Color("#167bb1")
const ICE := Color("#75e7ff")
const PEARL := Color("#f1e6ca")
const GOLD := Color("#dbad61")
const BRASS := Color("#886035")
const LAMP := Vector3(0, 1.06, -0.47)

static var _meshes := {}
var _surface: SurfaceTool
var _finish := ShaderMaterial.new()
var _focus: MeshInstance3D
var _weights: MeshInstance3D
var _wings: Array[MeshInstance3D] = []
var _bell: bool


func build(bell: bool) -> void:
	_bell = bell
	_finish.shader = FINISH
	if bell:
		_part(&"Bearer", _bearer)
		_weights = _part(&"Weights", _gauntlets)
		_focus = _part(&"Bell", _great_bell)
	else:
		_part(&"Vestments", _vestments)
		_focus = _part(&"Tear", _tear)
		_focus.position = LAMP
		for side: float in [-1.0, 1.0]:
			var fan := _part(&"Reliquary", _fan)
			fan.scale.x = side
			fan.position = Vector3(side * 0.14, 1.05, 0.16)
			_wings.append(fan)
	animate(0, 0, false)


func animate(time: float, charge: float, quiet: bool) -> void:
	var power := 0.0 if quiet else charge
	_finish.set_shader_parameter("power", -0.8 if quiet else power)
	if _bell:
		_weights.position.y = smoothstep(0.0, 0.9, power) * 0.19
		_focus.position = Vector3(0, 1.57 + power * 0.13, 0.31)
		_focus.rotation.x = -0.28 + sin(time * 2.3) * 0.045 - power * 0.36
		_focus.rotation.z = sin(time * 1.8) * (0.055 + power * 0.22)
	else:
		_focus.scale = Vector3.ONE * (0.22 if quiet else 1.0 + power * 0.26)
		_focus.rotation.y = time * 1.5 + power * TAU
		for i in _wings.size():
			var angle := -0.04 + 0.055 * sin(time * 1.8) + power * 0.99
			_wings[i].rotation.z = angle if i == 0 else -angle


func _part(label: StringName, draw: Callable) -> MeshInstance3D:
	if not _meshes.has(label):
		_surface = SurfaceTool.new()
		_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surface.set_smooth_group(-1)
		draw.call()
		_surface.generate_normals()
		_meshes[label] = _surface.commit()
		_surface = null
	var piece := MeshInstance3D.new()
	piece.name = label
	piece.mesh = _meshes[label]
	piece.material_override = _finish
	add_child(piece)
	return piece


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	_surface.set_color(tint.srgb_to_linear())
	_surface.set_uv(Vector2(1 if tint == ICE else 0, 1 if tint == GOLD or tint == BRASS else 0))
	if a != b:
		_surface.add_vertex(a)
		_surface.add_vertex(b)
		_surface.add_vertex(c)
	if c != d:
		_surface.add_vertex(a)
		_surface.add_vertex(c)
		_surface.add_vertex(d)


# A pair of horizontal rings. Alternate the hem depth for folded cloth.
func _band(p: Vector3, y: float, r: float, top: float, rt: float, tint: Color,
		depth := 1.0, fold := 0.0, count := 24) -> void:
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	for i in count + 1:
		var t := TAU * i / count
		var dir := Vector3(sin(t), 0, -cos(t) * depth)
		var pleat := fold * (i % 2)
		var lo := p + dir * (r - pleat) + Vector3.UP * (y + pleat * 2)
		var hi := p + dir * (rt - pleat * 0.45) + Vector3.UP * (top + pleat)
		if i > 0:
			_quad(a, lo, hi, b, tint)
		a = lo
		b = hi


func _rod(a: Vector3, b: Vector3, radius: float, tint: Color) -> void:
	var axis := (b - a).normalized()
	var normal := axis.cross(Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT).normalized()
	var prev := normal * radius
	for i in range(1, 7):
		var offset := normal.rotated(axis, TAU * i / 6.0) * radius
		_quad(a + prev, b + prev, b + offset, a + offset, tint)
		prev = offset


func _gem(p: Vector3, size: Vector3, tint: Color, tilt := 0.0) -> void:
	var up := Vector3.UP.rotated(Vector3.FORWARD, tilt) * size.y
	var right := Vector3.RIGHT.rotated(Vector3.FORWARD, tilt) * size.x
	for i in 8:
		var a := TAU * i / 8
		var b := a + PI / 4
		var v := p + right * cos(a) + Vector3.BACK * size.z * sin(a)
		var w := p + right * cos(b) + Vector3.BACK * size.z * sin(b)
		_quad(v, p + up, w, p - up, tint)


func _loop(p: Vector3, width: float, height: float, radius: float, tint: Color) -> void:
	var prev := p + Vector3.RIGHT * width
	for i in range(1, 17):
		var angle := TAU * i / 16
		var next := p + Vector3(cos(angle) * width, sin(angle) * height, 0)
		_rod(prev, next, radius, tint)
		prev = next


func _mask(p: Vector3) -> void:
	_gem(p, Vector3(0.209, 0.298, 0.19), INK)
	var face := p + Vector3.FORWARD * 0.157
	_gem(face, Vector3(0.148, 0.192, 0.072), PEARL)
	_gem(face + Vector3(0, 0.117, -0.042), Vector3(0.039, 0.084, 0.029), GOLD)
	for s: float in [-1, 1]:
		var eye := face + Vector3(s * 0.063, 0.013, -0.056)
		_rod(eye + Vector3(s * -0.038, 0.014, -0.012), eye, 0.009, INK)
		_rod(eye, eye + Vector3(s * 0.041, 0.005, 0.012), 0.009, INK)
		_rod(eye, eye + Vector3(s * -0.02, -0.1, 0.022), 0.008, SEA)
		_gem(eye + Vector3(s * -0.02, -0.117, 0.021), Vector3(0.014, 0.034, 0.016), ICE)
		_gem(p + Vector3(s * 0.158, -0.022, -0.127), Vector3(0.046, 0.189, 0.06), BLUE, s * 0.26)


func _great_bell() -> void:
	var p := Vector3.ZERO
	_loop(Vector3(0, 0.62, 0), 0.115, 0.151, 0.035, GOLD)
	_band(p, 0.47, 0.28, 0.59, 0.04, BRASS)
	_band(p, 0.34, 0.39, 0.48, 0.28, BLUE)
	_band(p, -0.28, 0.48, 0.35, 0.39, INK)
	_band(p, -0.46, 0.61, -0.28, 0.48, BLUE)
	_band(p, -0.49, 0.61, -0.46, 0.61, GOLD)
	_band(p, -0.49, 0.61, 0.32, 0.0, INK)
	for y: float in [-0.28, 0.29, 0.35]:
		var r := 0.451 - y * 0.145
		_band(p, y, r, y + 0.024, r, GOLD)
	_band(p, -0.416, 0.59, -0.386, 0.563, ICE)
	_band(p, 0.467, 0.31, 0.5, 0.286, GOLD)
	for i in 16:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16)
		var crest := dir * 0.423 + Vector3.UP * 0.28
		var foot := dir * 0.497 - Vector3.UP * 0.24
		for s: float in [-1, 1]:
			var rim := dir.rotated(Vector3.UP, s * PI / 16) * 0.46
			_rod(crest, rim, 0.01, GOLD)
			_rod(rim, foot, 0.01, BRASS)
		_gem(dir * 0.456, Vector3(0.035, 0.139, 0.035), ICE if i % 2 == 0 else SEA)
	_rod(p, Vector3.DOWN * 0.64, 0.029, GOLD)
	_gem(Vector3.DOWN * 0.633, Vector3(0.106, 0.18, 0.106), GOLD)


func _bearer() -> void:
	_mask(Vector3(0, 1.24, -0.392))
	var hood := Vector3(0, 1.312, -0.38)
	_band(hood, 0.007, 0.237, 0.167, 0.125, INK, 1.06, 0.012)
	_band(hood, 0, 0.238, 0.021, 0.238, GOLD, 1.06, 0.012)
	_band(hood, 0.165, 0.13, 0.2, 0.0, BRASS)
	_gem(hood + Vector3(0, 0.036, -0.241), Vector3(0.037, 0.073, 0.025), ICE)
	_band(Vector3.ZERO, 0.69, 0.335, 1.04, 0.214, BLUE, 0.86, 0.045)
	_band(Vector3.ZERO, 0.67, 0.34, 0.718, 0.333, GOLD, 0.86, 0.045)
	for s: float in [-1, 1]:
		var leg := Vector3(s * 0.103, 0, 0)
		_band(leg, 0.12, 0.11, 0.42, 0.083, INK, 1.23, 0, 10)
		_band(leg, 0.392, 0.088, 0.43, 0.093, GOLD, 1.23, 0, 10)
		_gem(leg + Vector3(0, 0.505, -0.085), Vector3(0.084, 0.176, 0.062), BLUE)
		_gem(leg + Vector3(0, 0.47, -0.138), Vector3(0.032, 0.093, 0.022), GOLD)
		var shoulder := Vector3(s * 0.346, 1.41, -0.055)
		_band(shoulder, -0.20, 0.235, 0.133, 0.17, INK)
		_band(shoulder, -0.22, 0.247, -0.18, 0.24, GOLD)
		_band(shoulder, 0.12, 0.19, 0.244, 0.0, BLUE)
		_rod(Vector3(0, 1.497, -0.29), shoulder + Vector3(s * 0.26, 0.17, -0.179), 0.057, BRASS)
		_gem(shoulder + Vector3(0, -0.024, -0.215), Vector3(0.103, 0.172, 0.049), GOLD)
		_gem(shoulder + Vector3(0, -0.024, -0.24), Vector3(0.07, 0.128, 0.047), SEA)
		for i in 6:
			_loop(Vector3(s * (0.581 - i * 0.016), 1.55 - i * 0.137, -0.222),
				0.048 if i % 2 == 0 else 0.012, 0.081, 0.014, GOLD)
		var wrist := Vector3(s * 0.455, 0.48, -0.162)
		_rod(shoulder, wrist, 0.112, BLUE)
		_gem(wrist + Vector3(0, 0.449, -0.037), Vector3(0.145, 0.296, 0.136), SEA, -s * 0.14)


func _gauntlets() -> void:
	for s: float in [-1, 1]:
		var wrist := Vector3(s * 0.455, 0.48, -0.162)
		_band(wrist, -0.27, 0.232, 0.18, 0.166, INK, 1.0, 0.024, 16)
		_band(wrist, 0.161, 0.173, 0.258, 0.108, BRASS)
		_band(wrist, -0.315, 0.233, -0.264, 0.24, GOLD)
		_band(wrist, -0.229, 0.233, -0.2, 0.226, ICE)
		_gem(wrist + Vector3(0, 0, -0.201), Vector3(0.075, 0.159, 0.045), SEA)
		_gem(wrist + Vector3(0, 0, -0.231), Vector3(0.03, 0.098, 0.02), ICE)


func _tear() -> void:
	_band(Vector3.ZERO, -0.155, 0.0, -0.052, 0.104, ICE, 1, 0, 10)
	_band(Vector3.ZERO, -0.052, 0.104, 0.174, 0.0, ICE, 1, 0, 10)
	for i in 6:
		var edge := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 6) * 0.113
		_rod(edge - Vector3.UP * 0.055, Vector3.UP * 0.182, 0.006, GOLD)


func _vestments() -> void:
	_mask(Vector3(0, 1.474, -0.126))
	_band(Vector3.ZERO, -0.34, 0.621, 0.85, 0.176, INK, 1.05, 0.059)
	_band(Vector3.ZERO, -0.19, 0.596, 0.85, 0.187, BLUE, 1.05, 0.055)
	_band(Vector3.ZERO, -0.21, 0.61, -0.156, 0.59, GOLD, 1.05, 0.055)
	_band(Vector3.ZERO, 0.788, 0.205, 0.904, 0.181, GOLD)
	for i in 12:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12)
		_rod(dir * 0.232 + Vector3.UP * 0.8, dir * 0.663 - Vector3.UP * 0.187, 0.008, SEA)
		_gem(dir * 0.596, Vector3(0.033, 0.121, 0.034), GOLD)
	_loop(LAMP, 0.169, 0.199, 0.014, GOLD)
	_band(LAMP, -0.221, 0.056, -0.14, 0.171, GOLD)
	_gem(LAMP - Vector3.UP * 0.261, Vector3(0.039, 0.085, 0.036), ICE)
	_gem(Vector3(0, 0.276, -0.551), Vector3(0.048, 0.102, 0.053), SEA)
	for s: float in [-1, 1]:
		var waist := Vector3(0, 0.885, -0.205)
		var fold := Vector3(s * 0.136, 0.372, -0.437)
		var hem := Vector3(0, -0.128, -0.65)
		var ridge := Vector3(0, 0.401, -0.501)
		_quad(waist, fold, hem, ridge, PEARL)
		_rod(waist, fold, 0.012, GOLD)
		_rod(fold, hem, 0.011, GOLD)
		var high := Vector3(s * 0.144, 1.7, -0.185)
		_gem(high, Vector3(0.058, 0.241, 0.071), PEARL, s * 0.546)
		_gem(high + Vector3(s * 0.004, 0.011, -0.047), Vector3(0.029, 0.183, 0.035), GOLD, s * 0.546)
		var shoulder := Vector3(s * 0.245, 1.302, 0.015)
		_gem(shoulder, Vector3(0.195, 0.185, 0.211), PEARL, s * 1.2)
		var elbow := Vector3(s * 0.365, 0.953, -0.202)
		_rod(shoulder, elbow, 0.089, BLUE)
		_gem(shoulder + Vector3(s * 0.011, -0.044, -0.121), Vector3(0.124, 0.065, 0.083), GOLD, -s * 0.4)
		_rod(elbow, LAMP + Vector3(s * 0.131, -0.135, 0), 0.064, SEA)
		_gem(elbow + Vector3(0, -0.22, 0.015), Vector3(0.104, 0.361, 0.112), BLUE, -s * 0.22)
		_gem(elbow + Vector3(s * 0.075, -0.498, 0.015), Vector3(0.036, 0.085, 0.04), GOLD)
		for j in 3:
			var petal := LAMP + Vector3(s * (0.052 + 0.065 * j), -0.144, -0.107 + j * 0.028)
			_gem(petal, Vector3(0.038, 0.093, 0.046), PEARL, s * (0.26 + j * 0.25))


# A folded lily of mourning. Both halves share a single mirrored mesh.
func _fan() -> void:
	for i in 4:
		var root := Vector3(-0.112, 0.066, -0.083)
		var tip := Vector3(0.26 + i * 0.225, 1.16 - i * 0.235, 0.235 + 0.054 * i)
		var mid := tip * 0.52 + Vector3(0.165, -0.09, -0.12)
		var width := Vector3(tip.y, -tip.x, 0).normalized() * 0.112
		var ridge := mid + Vector3.FORWARD * 0.086
		_quad(root, mid - width, tip, ridge, BLUE)
		_quad(root, mid + width, tip, ridge, SEA)
		_rod(root, ridge, 0.015, GOLD)
		_rod(ridge, tip, 0.009, PEARL)
		_rod(mid + width, tip, 0.009, GOLD)
		var tip_inlay := tip.lerp(ridge, 0.18) + Vector3.FORWARD * 0.008
		var middle := ridge.lerp(mid - width, 0.42) + Vector3.FORWARD * 0.015
		_quad(ridge + Vector3.FORWARD * 0.01, middle, tip_inlay, tip_inlay, ICE)
		var drop := tip - Vector3.UP * (0.16 + i * 0.078)
		_rod(tip, drop, 0.005, GOLD)
		_gem(drop, Vector3(0.032, 0.071, 0.032), ICE)
