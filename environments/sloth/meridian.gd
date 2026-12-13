extends RefCounted
## Local-space relief for the ordinary chambers. One static surface, no collision.
const INK := Color("182638")
const LAPIS := Color("25516a")
const BRONZE := Color("946033")
const GOLD := Color("e6aa49")
const IVORY := Color("fff0cd")
const SUN := Color("ffca62")
const SIDES := [-1.0, 1.0]
const FLOOR := Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)

var _surface := SurfaceTool.new()


func build(realm: Node3D, dial: Transform3D, yard: bool) -> void:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_smooth_group(-1)
	_celestial_dial(dial, yard)
	for side: float in SIDES:
		var terrace := realm.get_node("WestTerrace" if side < 0 else "EastTerrace") as Node3D
		_gallery(side, terrace.position.z, yard)
		if yard:
			_hourglass(Vector3(side * 15.4, 15.2, -15.8), dial * Vector3(side * 22.15, 17.75, -4.5))
		else:
			_wing(dial, side)
	if yard:
		_long_court(realm.get_node("LongCourt"))
		var worksite := realm.get_node("ClockRepairYard")
		for weight: Node3D in worksite.find_children("CounterweightCover*", "StaticBody3D", false, false):
			_weight_seal(weight.transform)
	_pavement(yard)
	_surface.generate_normals()
	var model := MeshInstance3D.new()
	model.name = "SandRegulators" if yard else "SunMeridian"
	model.mesh = _surface.commit()
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://environments/sloth/meridian.gdshader")
	model.material_override = finish
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	realm.add_child(model)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, light := 0.0) -> void:
	_surface.set_color(tint.srgb_to_linear())
	_surface.set_uv(Vector2(light, float(tint in [BRONZE, GOLD])))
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


func _band(base: Vector3, y: float, r: float, top: float, end: float, color: Color,
		light := 0.0, count := 12) -> void:
	for i in count:
		var a := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / count)
		var b := Vector3.RIGHT.rotated(Vector3.UP, (i + 1) * TAU / count)
		_quad(base + a * r + Vector3.UP * y, base + b * r + Vector3.UP * y,
			base + b * end + Vector3.UP * top, base + a * end + Vector3.UP * top, color, light)


# Raised kite with a ridge down its spine. XY lies on the support.
func _leaf(t: Transform3D, start: float, end: float, width: float, color: Color) -> void:
	var waist := lerpf(start, end, 0.37)
	var a := t * Vector3(0, start, 0)
	var b := t * Vector3(0, end, 0)
	var spine := t * Vector3(0, waist, width * 0.46)
	for side: float in SIDES:
		var edge := t * Vector3(side * width, waist, 0)
		_quad(a, edge, b, spine, color, 0.12 if side > 0 else 0.0)


func _spokes(t: Transform3D, count: int, radius: float, length: float, color: Color) -> void:
	for i in count:
		var shaft := t * Transform3D(Basis(Vector3.BACK, i * TAU / count), Vector3.ZERO)
		_leaf(shaft, radius, radius + length * (1.0 if i % 2 == 0 else 0.55), length * 0.13, color)


func _celestial_dial(t: Transform3D, yard: bool) -> void:
	# Recess the enamel behind the turning gears and pendulum.
	var face := t.translated_local(Vector3.FORWARD * 1.74)
	for i in 24:
		_arc(face, 9.36, 9.35, LAPIS if i % 2 == 0 else INK, 0.12, TAU * i / 24, TAU / 24, 4)
	for radius: float in [3.1, 5.87, 6.15, 7.79]:
		_arc(face.translated_local(Vector3.BACK * 0.06), radius, 0.09, GOLD, 0.42, 0, TAU, 96)
	_spokes(face.translated_local(Vector3.BACK * 0.12), 48, 6.32, 1.35, GOLD)
	_arc(t.translated_local(Vector3.BACK * 0.93), 9.62, 0.115, SUN, 1.3, 0, TAU, 96)
	_arc(t, 10.86, 0.22, BRONZE, 0, 0, TAU, 96)
	_arc(t, 11.18, 0.095, GOLD, 0.45, 0, TAU, 96)
	# Leave the lower edge open above the exit.
	for i in range(-14, 15):
		var ray := t * Transform3D(Basis(Vector3.BACK, i * TAU / 36), Vector3.ZERO)
		var reach := (2.6 if yard else 4.9) if i % 3 == 0 else 1.72
		_leaf(ray, 9.99, 10.1 + reach, 0.61 if i % 3 == 0 else 0.31, GOLD)
		if i % 3 == 0:
			_leaf(ray.translated_local(Vector3.BACK * 0.31), 10.23, 10.1 + reach * 0.84, 0.22, INK)
	# Meridian star on the axle, beyond the moving hands.
	var hub := t.translated_local(Vector3.BACK * 1.55)
	_arc(hub, 0.83, 0.81, INK, 0)
	_arc(hub.translated_local(Vector3.BACK * 0.03), 0.72, 0.23, SUN, 1.15)
	_leaf(hub.translated_local(Vector3.BACK * 0.07), -0.48, 0.55, 0.31, IVORY)


func _wing(t: Transform3D, side: float) -> void:
	# A fan of staggered tablet feathers follows the chain out to its anchor.
	for i in 7:
		var base := Vector3(side * (9.8 + 0.69 * i), 1.3 + 0.99 * i, -1.85)
		var plume := t * Transform3D(Basis(Vector3.BACK, -side * (1.47 - i * 0.081)), base)
		var length := 5.3 + i * 0.73
		_leaf(plume, 0, length, 0.84, IVORY)
		_leaf(plume.translated_local(Vector3.BACK * 0.38), 0.2, length * 0.93, 0.32, BRONZE)
		_leaf(plume.translated_local(Vector3.BACK * 0.55), 1.5, length * 0.88, 0.14, GOLD)
		if i % 2 == 0:
			var hook := plume * Vector3(0, length * 0.82, 0)
			var drop := hook + Vector3.DOWN * (4.5 + i * 0.72)
			_rod(hook, drop, 0.054, BRONZE)
			_leaf(Transform3D(t.basis, drop), -1.65, 0.16, 0.37, GOLD)


func _hourglass(base: Vector3, anchor: Vector3) -> void:
	# Opposing turned bowls enclose a narrow, arrested thread of sand.
	for sign_y: float in SIDES:
		_band(base, sign_y * 0.26, 0.22, sign_y * 1.77, 1.31, GOLD if sign_y > 0 else LAPIS, 0.26)
		_band(base, sign_y * 1.77, 1.31, sign_y * 2.12, 1.54, LAPIS if sign_y > 0 else GOLD, 0.18)
		_band(base, sign_y * 2.12, 1.54, sign_y * 2.91, 1.72, INK)
		_band(base, sign_y * 2.91, 2.34, sign_y * 3.26, 2.34, BRONZE)
		_band(base, sign_y * 3.26, 2.41, sign_y * 3.65, 2.03, IVORY)
		_band(base, sign_y * 3.65, 2.08, sign_y * 3.84, 1.61, GOLD)
		_band(base, sign_y * 3.84, 1.61, sign_y * 4.28, 0.06, INK)
		_band(base, sign_y * 2.91, 2.34, sign_y * 2.92, 1.68, GOLD)
		_band(base, sign_y * 1.72, 1.31, sign_y * 1.84, 1.39, SUN, 1.3)
		for i in 8:
			var turn := Basis(Vector3.UP, TAU * (i + 0.5) / 8)
			var p := base + turn.z * 2.01
			_rod(p, p + Vector3.UP * sign_y * 3, 0.11, GOLD)
			_rod(base + turn.z * 0.22 + Vector3.UP * sign_y * 0.26,
				base + turn.z * 1.56 + Vector3.UP * sign_y * 2.12, 0.054, GOLD)
			_leaf(Transform3D(turn, p), -0.67, 0.67, 0.22, GOLD)
	_band(base, -0.28, 0.23, 0.28, 0.23, SUN, 2.2)
	var hook := base + Vector3.UP * 7.6
	_rod(base + Vector3.UP * 4, hook, 0.12, BRONZE)
	_rod(hook, anchor, 0.18, BRONZE)
	_arc(Transform3D(Basis.IDENTITY, hook), 0.71, 0.24, GOLD, 0.18)
	_leaf(Transform3D(Basis.IDENTITY, base), -5.9, -3.96, 0.58, GOLD)


func _panel(t: Transform3D, w: float, h: float, tint: Color) -> void:
	_quad(t * Vector3(-w, -h, 0), t * Vector3(w, -h, 0),
		t * Vector3(w, h, 0), t * Vector3(-w, h, 0), tint)


func _gallery(side: float, terrace_z: float, yard: bool) -> void:
	var inward := Basis(Vector3.UP, -side * PI / 2)
	for z: float in [-17.0, -7.0, 5.0, 17.0]:
		var pier := Vector3(side * 17, 3.68, z)
		var seal := Transform3D(inward, pier + inward.z * 1.31)
		_arc(seal, 0.62, 0.60, INK, 0)
		_arc(seal.translated_local(Vector3.BACK * 0.025), 0.57, 0.043, GOLD, 0.25)
		_spokes(seal.translated_local(Vector3.BACK * 0.04), 12, 0.07, 0.41, GOLD)
		for x: float in SIDES:
			_leaf(seal.translated_local(Vector3(0.98 * x, 0, 0)), -2.39, 2.38, 0.115, BRONZE)
		_pennant(pier + Vector3(0, 2.83, 1.51), yard)
		_pennant(pier + Vector3(0, 2.83, -1.51), yard)
	# Fine linework follows each existing ramp, including its offset in room two.
	var center := Vector3(side * 12.4, 1.265, terrace_z)
	for x: float in SIDES:
		var edge := center + Vector3.RIGHT * x * 2.21
		_rod(edge + Vector3.FORWARD * 3.8, edge + Vector3.BACK * 3.8, 0.04, BRONZE)
		for end: float in SIDES:
			var lip := edge + Vector3.BACK * end * 3.8
			var run := Vector3(0, -1.25, end * 4.5)
			_rod(lip, lip + run, 0.043, GOLD)
			for tick in 9:
				var p := lip + run * (tick + 0.5) / 9
				_rod(p, p - Vector3.RIGHT * x * (0.29 if tick % 4 == 0 else 0.14), 0.026, BRONZE)


func _pennant(top: Vector3, yard: bool) -> void:
	_rod(top - Vector3.RIGHT * 1.16, top + Vector3.RIGHT * 1.16, 0.086, GOLD)
	for i in 16:
		var x := (i - 8) * 0.104
		var a := top + Vector3(x, 0, sin(x * 12) * 0.053)
		var b := top + Vector3(x + 0.104, 0, sin((x + 0.104) * 12) * 0.053)
		var l := a + Vector3.DOWN * (4.88 - absf(x))
		var r := b + Vector3.DOWN * (4.88 - absf(x + 0.104))
		_quad(a, b, r, l, GOLD if i in [1, 14] else (INK if yard else LAPIS))
		_quad(l, r, r + Vector3.DOWN * 0.11, l + Vector3.DOWN * 0.11, GOLD)
		if i % 2 == 0:
			_rod(l, l + Vector3.DOWN * 0.37, 0.022, GOLD)
	for side: float in SIDES:
		var emblem := Transform3D(Basis.IDENTITY, top + Vector3(0, -2.06, side * 0.084))
		_arc(emblem, 0.53, 0.055, GOLD, 0.17, 0, TAU, 24)
		if yard:
			_sand_mark(emblem, 0.36)
		else:
			_spokes(emblem, 8, 0.01, 0.46, GOLD)
		for y: float in SIDES:
			_leaf(emblem, y * 0.58, y * 1.83, 0.087, GOLD)


func _pavement(yard: bool) -> void:
	var mark := Transform3D(FLOOR, Vector3(0, 0.012, 12.5 if yard else 8.4))
	var radius := 2.04 if yard else 4.12
	_arc(mark, radius, 0.38, INK, 0, 0, TAU, 96)
	_arc(mark, radius + 0.15, 0.09, BRONZE, 0, 0, TAU, 96)
	_arc(mark, radius - 0.43, 0.045, GOLD, 0.05, 0, TAU, 96)
	for i in 60:
		var radial := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 60)
		var start := mark.origin + radial * (radius - 0.04) + Vector3.UP * 0.009
		_rod(start, start - radial * (0.31 if i % 5 == 0 else 0.135), 0.028, GOLD)
	if yard:
		_arc(mark, 1.41, 1.409, LAPIS, 0)
		_arc(mark.translated_local(Vector3.BACK * 0.006), 1.33, 0.044, GOLD, 0.05)
		_sand_mark(mark.translated_local(Vector3.BACK * 0.008), 0.94)
		# Hollow enamel chambers with a thin, interrupted stream of brass.
		for side: float in SIDES:
			var rim := mark.translated_local(Vector3.BACK * 0.007)
			_arc(rim, 1.21, 0.048, GOLD, 0.12, side * PI / 2 + 0.76, PI - 1.52, 18)
			_panel(rim.translated_local(Vector3(side * 1.01, 0, 0)).rotated_local(Vector3.BACK, PI / 4), 0.082, 0.082, GOLD)
			for i in 5:
				_panel(rim.translated_local(Vector3(side * (0.46 + i * 0.086), 0, 0)), 0.021, 0.09 + 0.028 * i, GOLD)
		_sand_mark(mark.translated_local(Vector3.BACK * 0.014), 0.83, INK)
		for i in 6:
			_panel(mark.translated_local(Vector3(0, -i * 0.12, 0.02)), 0.032, 0.032, GOLD)
		_sand_mark(mark.translated_local(Vector3.BACK * 0.021), 0.72, GOLD, 0.43)
		for y: float in SIDES:
			_panel(mark.translated_local(Vector3(0, y * 1.01, 0.009)), 0.72, 0.033, GOLD)
	else:
		_compass(mark, radius)
	for side: float in SIDES:
		for i in 12:
			var at := Vector3(side * 4.46, 0.013, 17 - i * 3.4)
			var rail := Transform3D(FLOOR, at)
			_panel(rail, 0.088, 1.53, BRONZE)
			_panel(rail.translated_local(Vector3(side * 0.185, 0, 0)), 0.024, 1.44, GOLD)
			_panel(rail.translated_local(Vector3.UP * 1.7).rotated_local(Vector3.BACK, PI / 4), 0.105, 0.105, INK)
	for i in 3:
		var side := -1.0 if (i + int(yard)) % 2 == 0 else 1.0
		var screen := Transform3D(Basis(Vector3.UP, side * 0.16), Vector3(side * 6, 0.72, 6 - i * 9.25))
		for face: float in SIDES:
			var plaque := screen * Transform3D(Basis(Vector3.UP, PI if face < 0 else 0.0), Vector3.BACK * face * 0.619)
			_panel(plaque, 0.95, 0.37, INK)
			_arc(plaque.translated_local(Vector3.BACK * 0.011), 0.335, 0.028, GOLD, 0.2)
			_spokes(plaque.translated_local(Vector3.BACK * 0.016), 8, 0.03, 0.27, IVORY)
			for x: float in SIDES:
				for j in 3:
					var p := plaque * Vector3(x * 0.4, (j - 1) * 0.095, 0.019)
					_rod(p, p + plaque.basis.x * x * (0.49 - 0.08 * j), 0.019, GOLD)


func _compass(mark: Transform3D, radius: float) -> void:
	# Flat mosaic, flush with the causeway.
	for i in 16:
		var angle := i * TAU / 16
		var ray := mark * Transform3D(Basis(Vector3.BACK, angle), Vector3.ZERO)
		var reach := (radius - 0.55) * (1.0 if i % 2 == 0 else 0.56)
		for side: float in SIDES:
			_quad(ray * Vector3(0, 0.29, 0), ray * Vector3(side * 0.079 * reach, reach * 0.32, 0),
				ray * Vector3(0, reach, 0), ray * Vector3(0, reach * 0.31, 0), GOLD if side > 0 else LAPIS)
	_arc(mark.translated_local(Vector3.BACK * 0.007), 0.42, 0.2, BRONZE, 0)
	_arc(mark.translated_local(Vector3.BACK * 0.007), 0.21, 0.209, INK, 0)


func _sand_mark(t: Transform3D, size: float, color := IVORY, fill := 1.0) -> void:
	for sign_y: float in SIDES:
		var h := size * sign_y
		var top := fill if h > 0 else 1.0
		var bottom := 0.0 if h > 0 else 1.0 - fill
		var a := size * lerpf(0.045, 0.78, top)
		var b := size * lerpf(0.045, 0.78, bottom)
		_quad(t * Vector3(-a, top * h, 0), t * Vector3(a, top * h, 0),
			t * Vector3(b, bottom * h, 0), t * Vector3(-b, bottom * h, 0), color)


func _weight_seal(weight: Transform3D) -> void:
	for side: float in SIDES:
		var t := weight * Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3(side * 0.845, 0.88, 0))
		_panel(t, 0.39, 0.46, INK)
		_arc(t.translated_local(Vector3.BACK * 0.01), 0.349, 0.028, GOLD, 0.12)
		_sand_mark(t.translated_local(Vector3.BACK * 0.021), 0.23)
		for edge: float in SIDES:
			_panel(t.translated_local(Vector3(0, edge * 0.404, 0.01)), 0.32, 0.012, GOLD)


# The arcade lines up with the brass inlays on the ground and high galleries.
func _long_court(court: Node3D) -> void:
	for child: Node3D in court.get_children():
		if child.is_in_group("sloth_gallery_pier"):
			var high := child.position + Vector3.UP * (child.position.y - 0.52)
			_pennant(high + Vector3.BACK * 1.45, true)
			for x: float in SIDES:
				_rod(high + Vector3(x * 1.12, 0, 1.32), child.position + Vector3(x * 1.12, 0.43 - child.position.y, 1.32), 0.063, GOLD)
			_band(high, 0.89, 1.53, 1.32, 0.88, BRONZE)
			_band(high, 1.32, 0.88, 2.43, 0.075, GOLD)
		elif child.is_in_group("sloth_vault_screen"):
			for face: float in SIDES:
				var t := child.transform * Transform3D(Basis(Vector3.UP, PI if face < 0 else 0.0), Vector3(0, 0.11, 0.77 * face))
				_panel(t, 1.58, 0.365, LAPIS)
				_arc(t.translated_local(Vector3.BACK * 0.02), 0.325, 0.041, GOLD, 0.21, 0, TAU, 20)
				_sand_mark(t.translated_local(Vector3.BACK * 0.035), 0.224)
				for x: float in SIDES:
					_leaf(t.translated_local(Vector3.BACK * 0.014).rotated_local(Vector3.BACK, x * PI / 2), 0.38, 1.5, 0.14, GOLD)
	for z: float in SlothRealm.YARD_LINES:
		var lintel := Transform3D(Basis.IDENTITY, Vector3(0, 8.75, z))
		for i in 24:
			var a := i * PI / 24
			var sweep := PI / 24 - 0.006
			for face: float in SIDES:
				_arc(lintel.translated_local(Vector3.BACK * face * 0.51), 12.22, 1.05,
					GOLD if i % 3 == 0 else IVORY, 0.0, a, sweep, 3)
			for radius: float in [11.17, 12.22]:
				for j in 3:
					var left := lintel * (Vector3.RIGHT.rotated(Vector3.BACK, a + j * sweep / 3) * radius)
					var right := lintel * (Vector3.RIGHT.rotated(Vector3.BACK, a + (j + 1) * sweep / 3) * radius)
					var offset := Vector3.BACK * 0.51
					_quad(left + offset, right + offset, right - offset, left - offset, BRONZE)
		_arc(lintel, 10.91, 0.19, GOLD, 0.37, 0, PI, 48)
		for i in 13:
			var p := lintel * (Vector3.RIGHT.rotated(Vector3.BACK, PI * i / 12) * 11.8)
			var drop := p - Vector3.UP * (3.7 if i % 3 == 0 else 1.63)
			_rod(p, drop, 0.042, BRONZE)
			_leaf(Transform3D(Basis.IDENTITY, drop), -1.34, 0.0, 0.26, GOLD)
		for x in range(-31, 32):
			if absi(x) >= 19 and absi(x) <= 26:
				continue
			var strip := Transform3D(FLOOR, Vector3(x, 0.022, z))
			_panel(strip, 0.5, 0.17, GOLD)
			_panel(strip.translated_local(Vector3.BACK * 0.008), 0.046, 0.15, INK)
	for z: float in [32.0, -32.0]:
		var face := Transform3D(FLOOR, Vector3(0, 0.011, z))
		_arc(face, 7.9, 0.11, BRONZE, 0, 0, TAU, 96)
		_arc(face, 7.57, 0.047, GOLD, 0.16, 0, TAU, 96)
		for i in 60:
			var tick := face.rotated_local(Vector3.BACK, TAU * i / 60)
			_panel(tick.translated_local(Vector3.UP * 7.02), 0.052, 0.42 if i % 5 == 0 else 0.14, BRONZE)
		_compass(face, 6.5)
