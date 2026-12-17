extends Node3D
## Two low working platforms leave the main floor and both flank lanes open.
## The matching convex solids let the player and navigation use both ramps.

const FLAME := preload("res://assets/materials/wrath_workyard_flame.gdshader")
const IRONWORK := preload("res://environments/wrath/kiln_ironwork.gd")
const WEST_X := -13.0
const WEST_WIDTH := 4.6
const WEST_PROFILE := [Vector2(17.0, 0.0), Vector2(10.0, 1.35),
	Vector2(4.0, 1.35), Vector2(-2.5, 0.0)]
const EAST_X := 13.35
const EAST_WIDTH := 4.3
const EAST_PROFILE := [Vector2(19.0, 0.0), Vector2(15.2, 0.65),
	Vector2(10.8, 0.65), Vector2(7.4, 0.0)]

var _deck: ShaderMaterial
var fittings: IRONWORK
var _basalt: StandardMaterial3D
var _iron: StandardMaterial3D
var _brass: StandardMaterial3D
var _porcelain: StandardMaterial3D
var _coal: StandardMaterial3D
var _flame := ShaderMaterial.new()
var _flames := Node3D.new()
var _detail_batches: Dictionary = {}
var _clock := 0.0


func _ready() -> void:
	_deck = MonumentOptics.make_stone_material({
		"stone_albedo": Color("79615a"),
		"dark_albedo": Color("271b1b"),
		"crack_density": 0.23,
		"carved_frame_enabled": false,
		"court_inlay_enabled": false,
	}, true)
	_basalt = _stone(Color("42302c"), 0.93)
	_iron = _stone(Color("332729"), 0.68, 0.65)
	_brass = _stone(Color("9f653b"), 0.66, 0.48)
	_porcelain = _stone(Color("ab8b70"), 0.76)
	_coal = _stone(Color("a83916"), 0.95)
	_coal.emission_enabled = true
	_coal.emission = Color("ff5314")
	_coal.emission_energy_multiplier = 1.6
	_flame.shader = FLAME
	_flames.name = "BrazierFire"
	add_child(_flames)

	_platform("TransferRamp", WEST_X, WEST_WIDTH, WEST_PROFILE)
	_platform("SlagLoadingDeck", EAST_X, EAST_WIDTH, EAST_PROFILE)
	GroundLocomotion3D.add_elevation_link_pair(
		self,
		"TransferRampEdge",
		Vector3(-11.7, 1.35, 7.0),
		Vector3(-9.2, 0.0, 7.0),
		true
	)
	GroundLocomotion3D.add_elevation_link_pair(
		self,
		"SlagLoadingDeckEdge",
		Vector3(12.2, 0.65, 13.0),
		Vector3(9.8, 0.0, 13.0),
		true
	)
	_cover("TransferGuard", Vector3(-14.78, 1.35, 6.7), Vector3(0.52, 0.88, 2.95), _porcelain)
	_build_tipped_skip()
	_build_floor_details()

	_brazier(Vector3(-15.75, 0, 15.4), 1.23, true)
	_brazier(Vector3(-15.72, 0, -0.55), 1.10, true)
	_brazier(Vector3(15.81, 0, 16.85), 1.18, true)
	_brazier(Vector3(15.83, 0, 2.9), 1.27, true)
	_brazier(Vector3(-5.45, 0, -7.18), 0.95, false)
	_brazier(Vector3(6.31, 0, -6.98), 0.95, false)
	_brazier(Vector3(12.8, 0, -23.0), 1.18, true)
	_flush_details()


func set_deprivation(active: bool) -> void:
	_flames.visible = not active
	_coal.emission_enabled = not active
	_coal.albedo_color = Color("3d302b") if active else Color("a83916")
	set_process(not active)


func _process(delta: float) -> void:
	_clock += delta
	_flame.set_shader_parameter("flame_time", _clock)


func _platform(label: String, x: float, width: float, profile: Array) -> void:
	var body := _solid(label)
	var hull := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	var sides := SurfaceTool.new()
	var top := SurfaceTool.new()
	sides.begin(Mesh.PRIMITIVE_TRIANGLES)
	top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := x - width * 0.5
	var hi := x + width * 0.5
	for section: Vector2 in profile:
		for edge in [lo, hi]:
			points.append(Vector3(edge, section.y, section.x))
			points.append(Vector3(edge, -0.16, section.x))
	hull.points = points
	_collision(body, hull)
	for i in range(profile.size() - 1):
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		var al := Vector3(lo, a.y, a.x)
		var ar := Vector3(hi, a.y, a.x)
		var bl := Vector3(lo, b.y, b.x)
		var br := Vector3(hi, b.y, b.x)
		_quad(top, al, ar, br, bl)
		_quad(sides, al, bl, Vector3(lo, -0.16, b.x), Vector3(lo, -0.16, a.x))
		_quad(sides, br, ar, Vector3(hi, -0.16, a.x), Vector3(hi, -0.16, b.x))
		for edge in [lo + 0.17, hi - 0.17]:
			_deck_strip(Vector3(edge, a.y + 0.022, a.x), Vector3(edge, b.y + 0.022, b.x), 0.11, _brass)
		for step in range(1, int(a.x - b.x)):
			var z := a.x - float(step)
			var y := lerpf(a.y, b.y, (z - a.x) / (b.x - a.x))
			_detail_box(Vector3(x, y + 0.020, z), Vector3(width - 0.52, 0.025, 0.055), _iron)
	_render_surface(body, sides, _basalt)
	_render_surface(body, top, _deck)
	_platform_side_nav_curbs(label, lo, hi, profile)


func _platform_side_nav_curbs(label: String, lo: float, hi: float, profile: Array) -> void:
	var curb := StaticBody3D.new()
	curb.name = label + "SideNavCurb"
	curb.collision_layer = CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	curb.collision_mask = CollisionLayers.NONE
	curb.set_meta("walkable_surface", false)
	curb.add_to_group("navigation_geometry")
	add_child(curb)
	for i in range(profile.size() - 1):
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		var z_hi := maxf(a.x, b.x)
		var z_lo := minf(a.x, b.x)
		if minf(a.y, b.y) <= 0.05:
			if a.y <= 0.05:
				z_hi -= 0.25 if a.x > b.x else 0.0
				z_lo += 0.25 if a.x < b.x else 0.0
			if b.y <= 0.05:
				z_hi -= 0.25 if b.x > a.x else 0.0
				z_lo += 0.25 if b.x < a.x else 0.0
		var z_len := z_hi - z_lo
		if z_len <= 0.05:
			continue
		var top_y := maxf(a.y, b.y) + 1.2
		var height := top_y + 0.2
		var center_y := (top_y - 0.2) * 0.5
		var center_z := (z_hi + z_lo) * 0.5
		for side_x in [lo + 0.04, hi - 0.04]:
			var node := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.08, height, z_len)
			node.shape = box
			node.position = Vector3(side_x, center_y, center_z)
			curb.add_child(node)


func _build_tipped_skip() -> void:
	var skip := _solid("TippedSlagSkip")
	skip.position = Vector3(14.72, 0.65, 12.85)
	skip.rotation.y = -0.22
	var base := [Vector3(-0.59, 0, 0.54), Vector3(0.59, 0, 0.54),
		Vector3(0.59, 0, -0.49), Vector3(-0.59, 0, -0.49)]
	var rim := [Vector3(-0.87, 0.37, 0.77), Vector3(0.87, 0.37, 0.77),
		Vector3(0.87, 1.19, -0.66), Vector3(-0.87, 1.19, -0.66)]
	var bed := [Vector3(-0.71, 0.27, 0.68), Vector3(0.71, 0.27, 0.68),
		Vector3(0.68, 0.59, -0.43), Vector3(-0.68, 0.59, -0.43)]
	var hull := ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array(base + rim)
	_collision(skip, hull)
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	var liner := SurfaceTool.new()
	liner.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var next := (i + 1) % 4
		_quad(shell, base[i], base[next], rim[next], rim[i])
		_quad(liner, rim[i], rim[next], bed[next], bed[i])
	_quad(liner, bed[0], bed[1], bed[2], bed[3])
	_render_surface(skip, shell, _basalt)
	_render_surface(skip, liner, _iron)
	for edge: float in [-0.87, 0.87]:
		var trim := MeshInstance3D.new()
		var rail := BoxMesh.new()
		rail.size = Vector3(0.095, 0.095, Vector2(1.43, 0.82).length())
		trim.mesh = rail
		trim.material_override = _brass
		trim.position = Vector3(edge, 0.78, 0.055)
		trim.rotation.x = atan2(0.82, 1.43)
		skip.add_child(trim)
	_detail_box(skip.to_global(Vector3(0, 1.19, -0.66)), Vector3(1.83, 0.105, 0.105), _brass, Vector3(0, -0.22, 0))
	for index in 4:
		_detail_box(Vector3(14.5 - index * 0.25, 0.711, 14.03 + 0.19 * sin(index * 2.4)),
			Vector3(0.18, 0.11, 0.27), _porcelain, Vector3(0.10, index * 0.72, -0.14))


func _build_floor_details() -> void:
	# Rails are worn in and terminate at a grate, marking a route through the
	# middle that stays level during fights and during the Piercer timing test.
	for rail in [-0.60, 0.60]:
		_detail_box(Vector3(rail, 0.033, 12.6), Vector3(0.13, 0.04, 11.0), _iron)
		_detail_box(Vector3(rail, 0.059, 12.6), Vector3(0.055, 0.012, 10.85), _brass)
	for sleeper in 10:
		var z := 7.6 + sleeper * 1.11
		_detail_box(Vector3(0, 0.027, z), Vector3(1.78, 0.030, 0.14), _basalt)
		if fittings:
			fittings.tie_plate(Vector3(0, 0, z), 0.60)
	_detail_box(Vector3(0.4, 0.035, 6.17), Vector3(2.7, 0.05, 1.33), _basalt)
	for bar in 9:
		_detail_box(Vector3(-0.75 + bar * 0.288, 0.074, 6.17), Vector3(0.084, 0.032, 1.23), _iron)
	for side: float in [-1.0, 1.0]:
		_detail_box(Vector3(0.4, 0.070, 6.17 + side * 0.695), Vector3(2.83, 0.056, 0.14), _brass)
	for i in 7:
		var position_in_bed := Vector3(-0.58 + i * 0.286, 0.067, 6.12 + 0.43 * sin(i * 2.24))
		_detail_box(position_in_bed, Vector3(0.09, 0.046, 0.18), _coal, Vector3(0, i * 1.21, 0))
	for i in 9:
		var point := Vector3(2.2 + i * 0.20, 0.045, 6.55 + 0.72 * sin(i * 1.37))
		var size := 0.22 - i * 0.012
		_detail_box(point, Vector3(size, 0.078, size * 0.8), _porcelain if i % 3 == 0 else _basalt,
			Vector3(0.14, i * 0.81, 0.16))
	for i in 6:
		var z := 11.8 - i * 2.09
		_detail_box(Vector3(-15.84 + sin(i * 2.0) * 0.13, 0.058, z),
			Vector3(0.43, 0.09, 0.57), _porcelain, Vector3(0.06, i * 0.89, 0.02))


func _brazier(foot: Vector3, height: float, casts_light: bool) -> void:
	_detail_box(foot + Vector3.UP * 0.08, Vector3(0.65, 0.18, 0.61), _basalt, Vector3(0, PI * 0.25, 0))
	_detail_box(foot + Vector3.UP * height * 0.5, Vector3(0.19, height, 0.19), _iron)
	_collar(foot + Vector3.UP * (height - 0.22), 0.17, 0.11, 0.25, _brass)
	_collar(foot + Vector3.UP * height, 0.39, 0.18, 0.31, _iron)
	_collar(foot + Vector3.UP * (height + 0.153), 0.415, 0.375, 0.071, _brass)
	_collar(foot + Vector3.UP * (height + 0.198), 0.293, 0.305, 0.032, _coal)
	for index in 4:
		var angle := index * PI * 0.5 + PI * 0.25
		var offset := Vector3(sin(angle), 0, cos(angle)) * 0.40
		_detail_box(foot + offset + Vector3.UP * (height + 0.06), Vector3(0.09, 0.28, 0.12), _iron, Vector3(0, angle, 0.19))
	for angle in [0.25, 1.82]:
		var flame := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.96, 1.0)
		flame.mesh = quad
		flame.material_override = _flame
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.position = foot + Vector3.UP * (height + 0.62)
		flame.rotation.y = angle
		_flames.add_child(flame)
	if casts_light:
		var glow := OmniLight3D.new()
		glow.position = foot + Vector3.UP * (height + 0.65)
		glow.light_color = Color("ff7a38")
		glow.light_energy = 2.2
		glow.omni_range = 5.0
		glow.shadow_enabled = false
		_flames.add_child(glow)


func _cover(label: String, floor_center: Vector3, size: Vector3, material: Material) -> StaticBody3D:
	var body := _solid(label)
	body.position = floor_center + Vector3.UP * size.y * 0.5
	var box := BoxShape3D.new()
	box.size = size
	_collision(body, box)
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	visual.material_override = material
	body.add_child(visual)
	return body


func _solid(label: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = CollisionLayers.NONE
	body.add_to_group("navigation_geometry")
	add_child(body)
	return body


func _collision(body: StaticBody3D, shape: Shape3D) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	body.add_child(node)


func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for point in [a, c, b, a, d, c]:
		tool.add_vertex(point)


func _render_surface(parent: Node3D, tool: SurfaceTool, material: Material) -> void:
	tool.generate_normals()
	tool.set_material(material)
	var visual := MeshInstance3D.new()
	visual.mesh = tool.commit()
	parent.add_child(visual)


func _deck_strip(a: Vector3, b: Vector3, width: float, material: Material) -> void:
	var pitch := atan2(b.y - a.y, a.z - b.z)
	_detail_box((a + b) * 0.5, Vector3(width, 0.036, a.distance_to(b)), material, Vector3(pitch, 0, 0))


func _collar(point: Vector3, top: float, bottom: float, height: float, material: Material) -> void:
	var ring := CylinderMesh.new()
	ring.top_radius = top
	ring.bottom_radius = bottom
	ring.height = height
	ring.radial_segments = 8
	ring.rings = 1
	_add_detail(ring, Transform3D(Basis.IDENTITY, point), material)


func _detail_box(point: Vector3, size: Vector3, material: Material, angles := Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add_detail(mesh, Transform3D(Basis.from_euler(angles), point), material)


func _add_detail(mesh: Mesh, transform_value: Transform3D, material: Material) -> void:
	if not _detail_batches.has(material):
		var batch := SurfaceTool.new()
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		batch.set_material(material)
		_detail_batches[material] = batch
	(_detail_batches[material] as SurfaceTool).append_from(mesh, 0, transform_value)


func _flush_details() -> void:
	for material in _detail_batches:
		var visual := MeshInstance3D.new()
		visual.mesh = (_detail_batches[material] as SurfaceTool).commit()
		visual.material_override = material
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(visual)
	_detail_batches.clear()


func _stone(color: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material
