extends RefCounted
## Reliefs, tracery and offerings for the two ordinary courts. Built once in
## court space, in two surfaces so the floating offerings can follow the tide.

const FINISH := preload("res://environments/sorrow/memorial_finish.gdshader")
const INK := Color("172940")
const SLATE := Color("435e78")
const SILVER := Color("9fbdd2")
const GOLD := Color("c19b63")
const LIGHT := Color("ffcd81")
const PEARL := Color("d5edff")
const GLASS := [Color("2e5d91"), Color("598fc0"), Color("78c8e3"), Color("b7e4f0")]
const SIDES := [-1.0, 1.0]

var _drifting := 0.0
var _surface: SurfaceTool
var material := ShaderMaterial.new()
var offerings: MeshInstance3D


func _init() -> void:
	material.shader = FINISH
	_begin()


func _begin() -> void:
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_smooth_group(-1)


func _finish(parent: Node3D, label: String) -> MeshInstance3D:
	_surface.generate_normals()
	var model := MeshInstance3D.new()
	model.name = label
	model.mesh = _surface.commit()
	model.material_override = material
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(model)
	_surface = null
	return model


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, light := 0.0) -> void:
	_surface.set_color(tint.srgb_to_linear())
	_surface.set_uv(Vector2(light, _drifting))
	for p: Vector3 in [a, b, c, a, c, d]:
		_surface.add_vertex(p)


func _rod(a: Vector3, b: Vector3, radius: float, tint: Color, light := 0.0) -> void:
	var axis := a.direction_to(b)
	var r := axis.cross(Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT).normalized() * radius
	var s := axis.cross(r)
	_quad(a + r, b + r, b + s, a + s, tint, light)
	_quad(a + s, b + s, b - r, a - r, tint, light)
	_quad(a - r, b - r, b - s, a - s, tint, light)
	_quad(a - s, b - s, b + r, a + r, tint, light)


func _arc(frame: Transform3D, radius: float, width: float, tint: Color, light: float,
		start := 0.0, sweep := TAU, count := 48) -> void:
	for i in count:
		var a := Vector3.RIGHT.rotated(Vector3.BACK, start + sweep * i / count)
		var b := Vector3.RIGHT.rotated(Vector3.BACK, start + sweep * (i + 1) / count)
		_quad(frame * (a * radius), frame * (b * radius), frame * (b * (radius - width)),
			frame * (a * (radius - width)), tint, light)


# A turned profile makes a flared bell, a lantern or a flower bowl.
func _band(base: Vector3, y: float, r: float, top: float, end: float, color: Color,
		light := 0.0, count := 12) -> void:
	for i in count:
		var a := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / count)
		var b := Vector3.RIGHT.rotated(Vector3.UP, (i + 1) * TAU / count)
		_quad(base + a * r + Vector3.UP * y, base + b * r + Vector3.UP * y,
			base + b * end + Vector3.UP * top, base + a * end + Vector3.UP * top, color, light)


func _lamp(at: Vector3, size: float) -> void:
	_band(at, 0, 0.35 * size, 0.17 * size, 0.51 * size, GOLD, 0.26, 8)
	_band(at, 0.17 * size, 0.47 * size, 0.89 * size, 0.38 * size, LIGHT, 2.9, 8)
	_band(at, 0.89 * size, 0.51 * size, 1.16 * size, 0.06 * size, GOLD, 0.18, 8)
	for i in 4:
		var edge := Vector3.RIGHT.rotated(Vector3.UP, PI * (0.25 + i * 0.5))
		_rod(at + (edge * 0.49 + Vector3.UP * 0.16) * size,
			at + (edge * 0.4 + Vector3.UP * 0.91) * size, size * 0.046, INK)


func _bell() -> void:
	var base := Vector3(0, 6.76, -26.7)
	var profile := [Vector2(2.14, 0), Vector2(2.12, 0.24), Vector2(1.75, 0.55),
		Vector2(1.42, 1.28), Vector2(1.19, 3.48), Vector2(1.02, 3.93),
		Vector2(0.6, 4.21), Vector2(0.29, 4.25), Vector2(0.29, 5.97)]
	for i in profile.size() - 1:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		_band(base, a.y, a.x, b.y, b.x, GOLD if i in [0, 5] else SLATE, 0.14, 32)
	_band(base, 0, 2.14, 0.08, 1.85, LIGHT, 1.2, 32)
	_band(base, 0.08, 1.85, 1.3, 1.22, INK, 0.05, 32)
	for y: float in [1.21, 1.45, 3.23, 3.51]:
		var r := 1.62 - y * 0.11
		_band(base, y, r, y + 0.082, r, GOLD, 0.5, 32)
	for i in 16:
		var edge := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16)
		var left := edge.rotated(Vector3.UP, 0.16)
		var right := edge.rotated(Vector3.UP, -0.16)
		var tip := base + edge * 1.46 + Vector3.UP * 1.61
		for dir: Vector3 in [left, right]:
			var elbow := base + dir * 1.40 + Vector3.UP * 2.59
			_rod(tip, elbow, 0.038, GOLD, 0.68)
			_rod(elbow, base + edge * 1.32 + Vector3.UP * 3.12, 0.038, GOLD, 0.68)
	_band(base, -1.06, 0.04, -0.59, 0.33, LIGHT, 1.65)
	_band(base, -0.59, 0.33, -0.39, 0.13, GOLD, 0.38)
	_rod(base + Vector3.DOWN * 0.4, base + Vector3.UP * 2.0, 0.13, GOLD)
	for side: float in SIDES:
		_rod(base + Vector3(0, 4.18, 0), base + Vector3(side * 3.25, 5.0, 0), 0.105, GOLD, 0.24)


# Petals are cut from strips of colored glass between narrow lead seams.
func _rose(frame: Transform3D, radius: float, petals: int) -> void:
	var pane := frame.scaled_local(Vector3.ONE * radius)
	var intensity := 1.15 if radius > 3 else 0.37
	_arc(pane.translated_local(Vector3.FORWARD * 0.018), 1.02, 1.019, INK, 0.32)
	_arc(pane, 1.06, 0.1, INK, 0.18)
	_arc(pane.translated_local(Vector3.BACK * 0.013), 1.025, 0.021, GOLD, 0.79)
	_arc(pane, 0.96, 0.087, GLASS[0], 0.52)
	_arc(pane.translated_local(Vector3.BACK * 0.013), 0.884, 0.013, SILVER, 0.86)
	for i in petals:
		var pivot := pane.rotated_local(Vector3.BACK, i * TAU / petals)
		for j in 8:
			var y1 := j / 8.0
			var y2 := (j + 1) / 8.0
			var w1 := (0.015 + sin(PI * y1) * 0.47) * 3.14 / petals
			var w2 := (0.015 + sin(PI * y2) * 0.47) * 3.14 / petals
			var a := Vector3(0, 0.136 + y1 * 0.73, 0.016)
			var b := Vector3(0, 0.136 + y2 * 0.73, 0.016)
			for s: float in SIDES:
				var u := a + Vector3.RIGHT * s * w1
				var v := b + Vector3.RIGHT * s * w2
				_quad(pivot * a, pivot * b, pivot * v, pivot * u, GLASS[(i + j + int(s)) % 4], intensity)
				_quad(pivot * u, pivot * v, pivot * (v + Vector3.RIGHT * s * 0.009),
					pivot * (u + Vector3.RIGHT * s * 0.009), GOLD, 0.68)
		var jewel := pivot.translated_local(Vector3(0, 0.918, 0.02))
		_arc(jewel, 0.033, 0.028, PEARL, intensity, 0, TAU, 8)
		var bar := pivot.rotated_local(Vector3.BACK, PI / petals)
		_rod(bar * Vector3(0, 0.14, 0), bar * Vector3(0, 0.99, 0), radius * 0.011, SILVER, 0.43)
	_arc(pane, 0.154, 0.036, GOLD, 0.96)
	_arc(pane, 0.12, 0.119, PEARL, intensity * 1.5, 0, TAU, 16)

func _garland(a: Vector3, b: Vector3, sag: float, length: float) -> void:
	var prev := a
	for i in range(1, 25):
		var t := i / 24.0
		var p := a.lerp(b, t) + Vector3.DOWN * sag * sin(PI * t)
		_rod(prev, p, 0.045, GOLD, 0.34)
		if i % 4 == 0 and i < 24:
			var drop := length * (0.44 + 0.40 * sin(PI * t) + 0.12 * cos(PI * i / 4))
			var end := p + Vector3.DOWN * drop
			_rod(p, end, 0.026, SILVER, 0.24)
			_lamp(end + Vector3.DOWN * 0.47, 0.43)
		prev = p


func _veil(hook: Vector3, yaw: float, length: float) -> void:
	var axis := Basis(Vector3.UP, yaw)
	_rod(hook - axis.x * 1.27, hook + axis.x * 1.27, 0.072, GOLD, 0.39)
	for i in 12:
		var a := (i - 6.0) / 6.0
		var b := (i - 5.0) / 6.0
		for j in 10:
			var lo := j * 0.1
			var hi := lo + 0.1
			var edge := i == 0 or i == 11 or j == 8
			var color := Color("bba682") if edge else Color("4c678a").darkened(0.14 * sin(i * 1.7))
			_quad(hook + axis * _fold(a, lo, length), hook + axis * _fold(b, lo, length),
				hook + axis * _fold(b, hi, length), hook + axis * _fold(a, hi, length), color, 0.28)


func _fold(x: float, t: float, length: float) -> Vector3:
	var hem := t * t * t * (0.24 * cos(10 * x) - 0.8 * absf(x))
	return Vector3(x + 0.36 * t * t, -t * length - hem, 0.14 * sin(x * 11) + 0.20 * t * sin(t * 6 + x))


func _sanctuary(archive: bool) -> void:
	for side: float in SIDES:
		var tower := Vector3(side * 7.25, 15.32, -27.79)
		_band(tower, 0, 1.35, 0.44, 1.14, GOLD, 0.26)
		_band(tower, 0.44, 1.12, 4.08, 0.97, INK, 0.24)
		for i in 8:
			var at := tower + Vector3.BACK.rotated(Vector3.UP, i * PI / 4) * 1.12
			_rod(at + Vector3.UP * 0.56, at + Vector3.UP * 3.7, 0.086, GLASS[2], 1.15)
		_band(tower, 3.94, 1.52, 4.35, 1.48, GOLD, 0.32)
		_band(tower, 4.35, 1.44, 8.75 if archive else 6.98, 0.06, SLATE, 0.24)
		_rod(tower + Vector3.UP * 4.2, tower + Vector3.UP * (9.7 if archive else 7.94), 0.095, GOLD, 0.44)
		var corner := Vector3(side * 20.65, 8.86, -17.4)
		_garland(tower + Vector3.DOWN * 1.6, corner, 2.44, 2.24)
		for bay in 4:
			var z := 16.4 - 8.45 * bay
			if side > 0 and bay == 2:
				continue
			var spring := Vector3(side * 20.65, 8.45, z - 4.225)
			var side_frame := Transform3D(Basis(Vector3.UP, -side * PI / 2), spring)
			if archive:
				_rose(side_frame.translated_local(Vector3(0, 0.39, -0.46)), 1.86, 8)
				for s: float in SIDES:
					_rod(side_frame * Vector3(s * 1.47, 1.46, -0.46), side_frame * Vector3(s * 3.7, -1.3, -0.46), 0.13, GOLD, 0.18)
			else:
				_garland(spring + Vector3.BACK * 4.225, spring + Vector3.FORWARD * 4.225, 1.67, 1.27)
			_veil(Vector3(side * 19.21, 8.8, z), -side * PI / 2, 3.71 + 0.62 * sin(z))
	if archive:
		_rose(Transform3D(Basis.IDENTITY, Vector3(0, 17.46, -29.7)), 6.65, 14)
		# The west half of the vault broke away with the elevated walkway.
		for z: float in [-17.4, -8.95, 7.95]:
			var crown := Transform3D(Basis.IDENTITY, Vector3(0, 8.55, z))
			var reach := 0.39 if z < -10 else 0.26
			for side: float in SIDES:
				var stop := reach if side > 0 else reach * 0.62
				var turn := crown.rotated_local(Vector3.UP, PI if side < 0 else 0.0)
				_rib(turn, PI * stop)
				for i in 6:
					var pivot := turn.rotated_local(Vector3.BACK, i * PI * stop / 6.0)
					_rod(pivot * Vector3(19.28, 0, 0), pivot * Vector3(20.52, 0, 0), 0.20, SILVER, 0.28)
	else:
		_bell()
		var center := Vector3(0, 14.1, -26.6)
		for side: float in SIDES:
			var tower := Vector3(side * 7.25, 16.5, -27.79)
			_garland(center, tower, 1.86, 1.52)
			_veil(Vector3(side * 7.25, 11.76, -25.8), 0, 5.87)


func _rib(frame: Transform3D, sweep: float) -> void:
	for side: float in SIDES:
		var face := frame.translated_local(Vector3.BACK * 0.54 * side)
		_arc(face, 20.4, 0.81, SLATE, 0.16, 0, sweep, 24)
		_arc(face, 19.59, 0.13, GOLD, 0.36, 0, sweep, 24)
	for i in 24:
		var a := frame.rotated_local(Vector3.BACK, sweep * i / 24)
		var b := frame.rotated_local(Vector3.BACK, sweep * (i + 1) / 24)
		for r: float in [19.46, 20.4]:
			var p := Vector3(r, 0, 0.54)
			var q := Vector3(r, 0, -0.54)
			_quad(a * p, b * p, b * q, a * q, INK, 0.21)
		if i == 23:
			_quad(b * Vector3(19.46, 0, 0.54), b * Vector3(20.4, 0, 0.54),
				b * Vector3(20.4, 0, -0.54), b * Vector3(19.46, 0, -0.54), SILVER)


func inlay(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var lift := Vector3.UP * 0.023
	for t: float in [0.074, 0.21]:
		_rod(a.lerp(b, t) + lift, d.lerp(c, t) + lift, 0.018, GOLD, 0.29)
	var mid := a.lerp(b, 0.14).lerp(d.lerp(c, 0.14), 0.5) + lift
	for edge: float in [0.09, 0.19]:
		var point := a.lerp(b, edge).lerp(d.lerp(c, edge), 0.5) + lift
		for t: float in [-0.25, 0.25]:
			_rod(point, mid + (d - a) * t, 0.016, SILVER, 0.4)


func ramp_edge(frame: Transform3D, length: float) -> void:
	var end := length * 0.5 - 0.1
	_rod(frame * Vector3(0, 0.061, end), frame * Vector3(0, 0.061, -end), 0.024, GOLD, 0.45)


func flower(base: Vector3, size: float, lit := false) -> void:
	for tier in 2:
		for i in 7:
			var v := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 7 + 0.4 * tier + base.x)
			var w := v.cross(Vector3.UP) * size * (0.24 - tier * 0.045)
			var mid := base + (v * (0.56 - tier * 0.23) + Vector3.UP * 0.12) * size
			var tip := base + (v * (0.98 - tier * 0.38) + Vector3.UP * (0.31 + 0.36 * tier)) * size
			var shade := GLASS[1] if tier == 0 else SILVER
			var curl := mid.lerp(tip, 0.64) + Vector3.UP * size * 0.046
			for side: float in SIDES:
				var edge := mid + w * side + Vector3.UP * size * 0.092
				_quad(base, edge, curl + w * side * 0.56, mid, shade, 0.25)
				_quad(mid, curl + w * side * 0.56, tip, curl, PEARL, 0.32 + tier * 0.13)
	if lit:
		_lamp(base + Vector3.UP * size * 0.11, size * 0.74)


func inscription(frame: Transform3D) -> void:
	for i in 5:
		var y := 0.13 - i * 0.066
		var width := 0.31 + 0.075 * sin(1.7 * i)
		for s: float in SIDES:
			_rod(frame * Vector3(0.045 * s, y, 0), frame * Vector3(width * s, y, 0), 0.012, GOLD, 0.22)
	for s: float in SIDES:
		_rod(frame * Vector3(0.50 * s, -0.18, 0), frame * Vector3(0.50 * s, 0.18, 0), 0.023, GOLD, 0.38)


func halo(center: Vector3, axis: Basis) -> void:
	var frame := Transform3D(axis, center)
	_arc(frame, 0.78, 0.047, GOLD, 0.43)
	_arc(frame, 0.67, 0.017, SILVER, 0.38)
	for i in range(-5, 6):
		var spoke := frame.rotated_local(Vector3.BACK, 0.24 * i)
		var point := spoke * Vector3(0, 1.0 - 0.13 * absi(i % 2), 0)
		_quad(spoke * Vector3(0, 0.72, 0), spoke * Vector3(0.043, 0.81, 0), point,
			spoke * Vector3(-0.043, 0.81, 0), GOLD, 0.45)


func screen_edge(frame: Transform3D, height: float) -> void:
	for side: float in SIDES:
		var edge := frame.rotated_local(Vector3.UP, side * PI / 2)
		var base := edge.translated_local(Vector3(0, height * 0.52, 1.001))
		for s: float in SIDES:
			var joint := base * Vector3(0.13 * s, 0, 0)
			for end: float in SIDES:
				_rod(joint, base * Vector3(0, height * 0.33 * end, 0), 0.016, GOLD, 0.19)
		_arc(base, 0.083, 0.038, SILVER, 0.24, 0, TAU, 12)


func garland(a: Vector3, b: Vector3, sag: float, length: float) -> void:
	_garland(a,b,sag,length)


func rosette(center: Vector3, radius: float) -> void:
	_rose(Transform3D(Basis.IDENTITY,center),radius,10)


func build(parent: Node3D, archive: bool, shell_scale: Vector3) -> void:
	if archive:
		_finish(parent,"ArchiveInlays")
		_begin()
	_sanctuary(archive)
	var vault := _finish(parent, "RoseVault" if archive else "FarewellBell")
	vault.scale = shell_scale
	_begin()
	_drifting = 1.0
	for side: float in SIDES:
		for i in (25 if archive else 10):
			var at := Vector3(side * ((35.0 if archive else 19.12) + 0.11 * sin(i * 5)), 0, (49.2 if archive else 18.3) - i * 4.1 + side * 0.87)
			flower(at, 0.37 + 0.08 * cos(i), i % 3 != 0)
		for i in 5:
			# Keep the petals clear of both rooms' jittered funnel sites.
			var x := (3.86 if side > 0 and i == 4 else 2.87 + 0.43 * sin(i * 2.61 + side))
			var z := 13.60 - i * 0.34 + side * 0.12
			flower(Vector3(side * x, 0, z), 0.14 + 0.12 * (i % 2), i == 1 or i == 4)
	if archive:
		for i in 16:
			var a := TAU * i / 16
			flower(Vector3(4.63 * cos(a), 0, -2.5 + 4.63 * sin(a)), 0.23 + 0.12 * cos(i * 3.0), i % 3 == 0)
	offerings = _finish(parent, "FloatingLotuses")
