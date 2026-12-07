class_name KeepsakeVisuals
extends RefCounted
## Ultra-1 + Faceted Crystal 3D visual builder for the 8 Mind Anchor Keepsakes,
## the StasisHub Sanctuary Keepsake Cabinet, and the Boss-transition Portable Keepsake Box.
## Strictly presentation-only: never reads or mutates MetaProgression or RunDirector.

const OBSIDIAN_SHADER: Shader = preload("res://assets/materials/obsidian_crystal.gdshader")

const STONE_LIGHT := Color("ddd8ce")
const STONE_MID := Color("a59d90")
const STONE_DARK := Color("4f4b46")
const OBSIDIAN_DEEP := Color("11141c")
const OBSIDIAN_SLATE := Color("1b202c")
const BRUSHED_GOLD := Color("c6a25e")
const ANTIQUE_GOLD := Color("987941")
const PLATINUM_METAL := Color("d6dbe4")


static func make_obsidian_material(tint: Color, glint: Color, ember: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = OBSIDIAN_SHADER
	mat.set_shader_parameter("obsidian_tint", tint)
	mat.set_shader_parameter("glint_color", glint)
	mat.set_shader_parameter("ember_tint", ember)
	return mat


static func make_metal_material(color: Color, metallic := 0.86, roughness := 0.28, emission := Color.BLACK, emission_energy := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


static func make_crystal_material(color: Color, emission_energy := 0.65, alpha := 0.94) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.metallic = 0.22
	mat.roughness = 0.12
	mat.rim_enabled = true
	mat.rim = 0.55
	mat.rim_tint = 0.65
	if alpha < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = emission_energy
	return mat


static func make_stone_material(color: Color, roughness := 0.88) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.04
	mat.roughness = roughness
	return mat


static func build_octahedron_mesh(radius: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_h := height * 0.5
	var top := Vector3(0.0, half_h, 0.0)
	var bottom := Vector3(0.0, -half_h, 0.0)
	var ring: Array[Vector3] = [
		Vector3(radius, 0.0, 0.0),
		Vector3(0.0, 0.0, radius),
		Vector3(-radius, 0.0, 0.0),
		Vector3(0.0, 0.0, -radius),
	]
	for i in 4:
		var a := ring[i]
		var b := ring[(i + 1) % 4]
		_tri(st, a, top, b)
		_tri(st, b, bottom, a)
	st.generate_normals()
	return st.commit()


static func build_prism_mesh(radius: float, height: float, sides := 6, taper := 0.68) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_h := height * 0.5
	var top_c := Vector3(0.0, half_h, 0.0)
	var bot_c := Vector3(0.0, -half_h, 0.0)
	var top_ring: Array[Vector3] = []
	var bot_ring: Array[Vector3] = []
	for i in sides:
		var ang := float(i) * TAU / float(sides)
		var c := cos(ang)
		var s := sin(ang)
		bot_ring.append(Vector3(c * radius, -half_h, s * radius))
		top_ring.append(Vector3(c * radius * taper, half_h, s * radius * taper))
	for i in sides:
		var ni := (i + 1) % sides
		_tri(st, bot_ring[i], top_ring[i], top_ring[ni])
		_tri(st, bot_ring[i], top_ring[ni], bot_ring[ni])
		_tri(st, top_c, top_ring[ni], top_ring[i])
		_tri(st, bot_c, bot_ring[i], bot_ring[ni])
	st.generate_normals()
	return st.commit()


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	st.set_normal(n)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _mesh_part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func _box_part(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _mesh_part(parent, m, pos, mat, rot)


static func _cyl_part(parent: Node3D, pos: Vector3, top_r: float, bot_r: float, height: float, sides: int, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = top_r
	m.bottom_radius = bot_r
	m.height = height
	m.radial_segments = sides
	return _mesh_part(parent, m, pos, mat, rot)


## Builds one of the 8 keepsake 3D faceted crystal/obsidian relics.
static func build_keepsake_relic(keepsake_id: String, unlocked: bool, rank: int, scale_factor := 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Relic_%s" % keepsake_id
	root.scale = Vector3.ONE * scale_factor

	var accent := KeepsakeCatalog.accent_color(keepsake_id)
	var trim := KeepsakeCatalog.trim_color(keepsake_id)
	var obsidian_mat := make_obsidian_material(
		OBSIDIAN_DEEP if unlocked else Color("171920"),
		accent if unlocked else Color("4a4e5c"),
		accent.darkened(0.35) if unlocked else Color("1c1f28")
	)
	var metal_mat := make_metal_material(
		BRUSHED_GOLD if unlocked else Color("3c3f4a"),
		0.86 if unlocked else 0.35,
		0.26 if unlocked else 0.72,
		accent if unlocked else Color.BLACK,
		0.14 if unlocked else 0.0
	)
	var crystal_mat := make_crystal_material(
		accent if unlocked else Color("303440"),
		(0.55 + 0.25 * float(clampi(rank, 1, 3))) if unlocked else 0.04,
		0.92 if unlocked else 0.75
	)

	match keepsake_id:
		"sloth_gear":
			# Stalled brass-obsidian clock gear with 8 faceted teeth and amber crystal axle.
			var ring := TorusMesh.new()
			ring.inner_radius = 0.095
			ring.outer_radius = 0.145
			ring.rings = 16
			ring.ring_segments = 8
			_mesh_part(root, ring, Vector3.ZERO, metal_mat, Vector3(PI * 0.5, 0.0, 0.0))
			for i in 8:
				var ang := float(i) * TAU / 8.0
				var p := Vector3(cos(ang) * 0.155, sin(ang) * 0.155, 0.0)
				_box_part(root, p, Vector3(0.042, 0.032, 0.036), obsidian_mat, Vector3(0.0, 0.0, ang))
			_box_part(root, Vector3.ZERO, Vector3(0.21, 0.024, 0.022), metal_mat)
			_box_part(root, Vector3.ZERO, Vector3(0.024, 0.21, 0.022), metal_mat)
			_mesh_part(root, build_octahedron_mesh(0.068, 0.11), Vector3.ZERO, crystal_mat, Vector3(PI * 0.5, 0.0, 0.0))
		"fear_monocle":
			# Brushed gold monocle frame enclosing a fractured violet crystal lens + obsidian chain clasp.
			var rim := TorusMesh.new()
			rim.inner_radius = 0.115
			rim.outer_radius = 0.145
			rim.rings = 18
			rim.ring_segments = 8
			_mesh_part(root, rim, Vector3(0.0, 0.02, 0.0), metal_mat, Vector3(PI * 0.5, 0.0, 0.0))
			_cyl_part(root, Vector3(0.0, 0.02, 0.0), 0.115, 0.115, 0.024, 8, crystal_mat, Vector3(PI * 0.5, 0.0, 0.0))
			_box_part(root, Vector3(0.0, 0.02, 0.014), Vector3(0.18, 0.014, 0.016), obsidian_mat, Vector3(0.0, 0.0, 0.52))
			_box_part(root, Vector3(0.14, -0.06, 0.0), Vector3(0.032, 0.11, 0.032), obsidian_mat, Vector3(0.0, 0.0, -0.35))
			_mesh_part(root, build_octahedron_mesh(0.032, 0.065), Vector3(0.15, -0.14, 0.0), metal_mat)
		"wrath_newsprint":
			# Folded charred obsidian newsprint twin-wings scored with ember crystal veins.
			_box_part(root, Vector3(-0.07, 0.0, 0.015), Vector3(0.145, 0.22, 0.016), obsidian_mat, Vector3(0.0, 0.28, 0.06))
			_box_part(root, Vector3(0.07, 0.0, -0.015), Vector3(0.145, 0.22, 0.016), obsidian_mat, Vector3(0.0, -0.28, -0.04))
			_box_part(root, Vector3(0.0, 0.0, 0.0), Vector3(0.024, 0.23, 0.024), metal_mat)
			for i in 3:
				var y := 0.055 - float(i) * 0.055
				_box_part(root, Vector3(-0.065, y, 0.028), Vector3(0.095, 0.012, 0.008), crystal_mat, Vector3(0.0, 0.28, 0.06))
				_box_part(root, Vector3(0.065, y - 0.012, -0.004), Vector3(0.088, 0.012, 0.008), crystal_mat, Vector3(0.0, -0.28, -0.04))
		"sorrow_boat":
			# Faceted origami paper-crystal boat with obsidian hull and glacial crystal central sail.
			_box_part(root, Vector3(0.0, -0.065, 0.0), Vector3(0.24, 0.032, 0.095), obsidian_mat)
			_box_part(root, Vector3(0.0, -0.025, 0.052), Vector3(0.26, 0.068, 0.016), obsidian_mat, Vector3(0.32, 0.0, 0.0))
			_box_part(root, Vector3(0.0, -0.025, -0.052), Vector3(0.26, 0.068, 0.016), obsidian_mat, Vector3(-0.32, 0.0, 0.0))
			_mesh_part(root, build_prism_mesh(0.088, 0.16, 4, 0.08), Vector3(0.0, 0.045, 0.0), crystal_mat, Vector3(0.0, PI * 0.25, 0.0))
			_box_part(root, Vector3(0.0, -0.082, 0.0), Vector3(0.27, 0.014, 0.022), metal_mat)
		"pride_emblem":
			# Platinum three-spire crown crest framing a floating white-crystal diamond core.
			var plat_mat := make_metal_material(
				PLATINUM_METAL if unlocked else Color("4a4f5c"),
				0.90 if unlocked else 0.35,
				0.22 if unlocked else 0.72,
				accent if unlocked else Color.BLACK,
				0.18 if unlocked else 0.0
			)
			_cyl_part(root, Vector3(0.0, -0.075, 0.0), 0.135, 0.125, 0.045, 6, plat_mat)
			_mesh_part(root, build_prism_mesh(0.042, 0.18, 4, 0.12), Vector3(0.0, 0.04, 0.0), plat_mat)
			_mesh_part(root, build_prism_mesh(0.032, 0.13, 4, 0.15), Vector3(-0.095, 0.01, 0.0), plat_mat, Vector3(0.0, 0.0, 0.24))
			_mesh_part(root, build_prism_mesh(0.032, 0.13, 4, 0.15), Vector3(0.095, 0.01, 0.0), plat_mat, Vector3(0.0, 0.0, -0.24))
			_mesh_part(root, build_octahedron_mesh(0.056, 0.115), Vector3(0.0, 0.03, 0.068), crystal_mat)
		"silent_hourglass":
			# Twin hex obsidian endcaps + 4 brushed gold pillars + suspended violet crystal cones.
			_cyl_part(root, Vector3(0.0, 0.135, 0.0), 0.115, 0.125, 0.028, 6, obsidian_mat)
			_cyl_part(root, Vector3(0.0, -0.135, 0.0), 0.125, 0.115, 0.028, 6, obsidian_mat)
			for i in 4:
				var ang := float(i) * TAU / 4.0 + PI * 0.25
				_cyl_part(root, Vector3(cos(ang) * 0.09, 0.0, sin(ang) * 0.09), 0.011, 0.011, 0.25, 6, metal_mat)
			_mesh_part(root, build_prism_mesh(0.078, 0.115, 6, 0.14), Vector3(0.0, 0.062, 0.0), crystal_mat, Vector3(PI, 0.0, 0.0))
			_mesh_part(root, build_prism_mesh(0.078, 0.115, 6, 0.14), Vector3(0.0, -0.062, 0.0), crystal_mat)
		"flawless_pebble":
			# Pure white sanctuary-crystal octahedron belted by a brushed gold hairline ring.
			_mesh_part(root, build_octahedron_mesh(0.13, 0.24), Vector3.ZERO, crystal_mat, Vector3(0.12, 0.35, 0.08))
			var belt := TorusMesh.new()
			belt.inner_radius = 0.122
			belt.outer_radius = 0.142
			belt.rings = 16
			belt.ring_segments = 6
			_mesh_part(root, belt, Vector3.ZERO, metal_mat, Vector3(0.42, 0.2, 0.28))
		"anchor_watch":
			# Faceted obsidian pocket-watch casing + gold crown stem + luminous hands + crystal core.
			_cyl_part(root, Vector3(0.0, 0.0, 0.0), 0.135, 0.135, 0.042, 8, obsidian_mat, Vector3(PI * 0.5, 0.0, 0.0))
			var bezel := TorusMesh.new()
			bezel.inner_radius = 0.12
			bezel.outer_radius = 0.142
			bezel.rings = 16
			bezel.ring_segments = 6
			_mesh_part(root, bezel, Vector3(0.0, 0.0, 0.012), metal_mat, Vector3(PI * 0.5, 0.0, 0.0))
			_cyl_part(root, Vector3(0.0, 0.165, 0.0), 0.022, 0.026, 0.048, 6, metal_mat)
			_box_part(root, Vector3(0.0, 0.042, 0.028), Vector3(0.015, 0.085, 0.01), crystal_mat)
			_box_part(root, Vector3(0.036, 0.0, 0.028), Vector3(0.072, 0.015, 0.01), crystal_mat)
			_mesh_part(root, build_octahedron_mesh(0.036, 0.056), Vector3(0.0, 0.0, 0.032), crystal_mat)
		_:
			_mesh_part(root, build_octahedron_mesh(0.11, 0.20), Vector3.ZERO, crystal_mat)

	# Rank star orbit pips (1..3 faceted brushed-gold diamonds around base when unlocked).
	if unlocked:
		var r := clampi(rank, 1, 3)
		var star_mat := make_metal_material(trim.lerp(BRUSHED_GOLD, 0.55), 0.88, 0.22, accent, 0.55)
		for i in r:
			var offset_x := (float(i) - float(r - 1) * 0.5) * 0.068
			_mesh_part(root, build_octahedron_mesh(0.018, 0.036), Vector3(offset_x, -0.19, 0.04), star_mat)

	return root


## Builds the Ultra-1 Sanctuary Keepsake Cabinet inside StasisHub.
## Returns dictionary with references to update slot relics, featured display, and light.
static func build_stasis_cabinet(parent: Node3D, white_stone: Material = null, dark_stone: Material = null) -> Dictionary:
	var stone_w: Material = white_stone if white_stone != null else make_stone_material(STONE_LIGHT, 0.86)
	var stone_d: Material = dark_stone if dark_stone != null else make_stone_material(STONE_MID, 0.90)
	var obsidian_back := make_obsidian_material(OBSIDIAN_DEEP, Color("b8c4dc"), Color("4a3b69"))
	var gold_mat := make_metal_material(BRUSHED_GOLD, 0.88, 0.26, Color("d4b06a"), 0.14)
	var dark_metal := make_metal_material(Color("2b2f3b"), 0.78, 0.34)

	var body := Node3D.new()
	body.name = "CabinetBody"
	parent.add_child(body)

	# Stepped carved sanctuary stone plinth
	_box_part(body, Vector3(0.0, 0.10, 0.0), Vector3(2.85, 0.20, 1.15), stone_d)
	_box_part(body, Vector3(0.0, 0.26, -0.04), Vector3(2.58, 0.14, 0.96), stone_w)
	_box_part(body, Vector3(0.0, 0.62, -0.10), Vector3(2.44, 0.58, 0.76), stone_w)
	# Brushed gold plinth inlay hairline
	_box_part(body, Vector3(0.0, 0.92, -0.06), Vector3(2.48, 0.032, 0.82), gold_mat)

	# Upper mirror-obsidian recessed shrine wall (2 rows x 4 cols niches)
	_box_part(body, Vector3(0.0, 1.92, -0.32), Vector3(2.38, 1.96, 0.22), obsidian_back)
	# Flanking carved stone piers + gold trim strips
	for side: float in [-1.0, 1.0]:
		_box_part(body, Vector3(side * 1.24, 1.96, -0.16), Vector3(0.24, 2.08, 0.52), stone_w)
		_box_part(body, Vector3(side * 1.11, 1.96, 0.08), Vector3(0.032, 1.98, 0.04), gold_mat)
		_box_part(body, Vector3(side * 1.24, 3.04, -0.16), Vector3(0.32, 0.14, 0.60), stone_d)
	# Crowned architrave & triangular pediment crest
	_box_part(body, Vector3(0.0, 3.02, -0.14), Vector3(2.74, 0.18, 0.56), stone_w)
	_box_part(body, Vector3(0.0, 3.13, -0.10), Vector3(2.86, 0.055, 0.62), gold_mat)
	_mesh_part(body, build_prism_mesh(0.46, 0.34, 4, 0.15), Vector3(0.0, 3.32, -0.14), obsidian_back, Vector3(0.0, PI * 0.25, 0.0))
	_mesh_part(body, build_octahedron_mesh(0.11, 0.24), Vector3(0.0, 3.55, -0.08), make_crystal_material(Color("e8d29c"), 0.85))

	# 8 recessed display niches (2 rows x 4 columns)
	var slot_anchors: Dictionary = {}
	var slot_trim_mats: Dictionary = {}
	var col_xs: Array[float] = [-0.78, -0.26, 0.26, 0.78]
	var row_ys: Array[float] = [2.48, 1.78]
	for idx in KeepsakeCatalog.IDS.size():
		var ks_id := KeepsakeCatalog.IDS[idx]
		var col := idx % 4
		var row := idx / 4
		var cx := col_xs[col]
		var cy := row_ys[row]
		# Dark recessed niche box + shelf
		_box_part(body, Vector3(cx, cy - 0.24, -0.12), Vector3(0.44, 0.035, 0.28), dark_metal)
		var trim_mat := make_metal_material(ANTIQUE_GOLD, 0.85, 0.30)
		slot_trim_mats[ks_id] = trim_mat
		_box_part(body, Vector3(cx, cy - 0.22, 0.015), Vector3(0.44, 0.016, 0.018), trim_mat)
		_box_part(body, Vector3(cx, cy + 0.22, -0.20), Vector3(0.44, 0.018, 0.02), trim_mat)
		var anchor := Node3D.new()
		anchor.name = "Slot_%s" % ks_id
		anchor.position = Vector3(cx, cy - 0.02, -0.10)
		body.add_child(anchor)
		slot_anchors[ks_id] = anchor

	# Front centerpiece pedestal displaying the currently equipped keepsake (larger, hovering)
	_cyl_part(body, Vector3(0.0, 0.98, 0.44), 0.20, 0.26, 0.14, 6, obsidian_back)
	_cyl_part(body, Vector3(0.0, 1.06, 0.44), 0.22, 0.22, 0.02, 6, gold_mat)
	var featured_anchor := Node3D.new()
	featured_anchor.name = "FeaturedKeepsake"
	featured_anchor.position = Vector3(0.0, 1.28, 0.44)
	body.add_child(featured_anchor)

	# World-space sanctuary sign
	var title := Label3D.new()
	title.name = "CabinetTitle"
	title.text = "心锚陈列柜"
	title.font_size = 34
	title.pixel_size = 0.0052
	title.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	title.position = Vector3(0.0, 2.86, 0.16)
	title.modulate = Color("f2e6ca")
	title.outline_size = 8
	title.outline_modulate = Color("10131a")
	body.add_child(title)

	var subtitle := Label3D.new()
	subtitle.name = "CabinetSubtitle"
	subtitle.text = "铂金冠印 · ★☆☆"
	subtitle.font_size = 24
	subtitle.pixel_size = 0.0044
	subtitle.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	subtitle.position = Vector3(0.0, 0.90, 0.66)
	subtitle.modulate = Color("d8deec")
	subtitle.outline_size = 6
	subtitle.outline_modulate = Color("10131a")
	body.add_child(subtitle)

	var light := OmniLight3D.new()
	light.name = "CabinetLight"
	light.position = Vector3(0.0, 2.05, 0.95)
	light.light_color = Color("f4dcb0")
	light.light_energy = 0.85
	light.omni_range = 5.5
	body.add_child(light)

	return {
		"body": body,
		"slot_anchors": slot_anchors,
		"slot_trim_mats": slot_trim_mats,
		"featured_anchor": featured_anchor,
		"title": title,
		"subtitle": subtitle,
		"light": light,
	}


## Builds the Boss-transition 3D Portable Keepsake Box (Ultra-1 stone base + hinged obsidian chest + crystal display).
static func build_portable_box(parent: Node3D) -> Dictionary:
	var stone_mat := make_stone_material(STONE_LIGHT, 0.85)
	var stone_dark := make_stone_material(STONE_DARK, 0.90)
	var obsidian_mat := make_obsidian_material(OBSIDIAN_DEEP, Color("d4c08a"), Color("6c5296"))
	var gold_mat := make_metal_material(BRUSHED_GOLD, 0.90, 0.24, Color("e2b15a"), 0.22)

	var root := Node3D.new()
	root.name = "PortableBoxBody"
	parent.add_child(root)

	# Octagonal carved stone dais
	_cyl_part(root, Vector3(0.0, 0.08, 0.0), 0.72, 0.84, 0.16, 8, stone_dark)
	_cyl_part(root, Vector3(0.0, 0.44, 0.0), 0.50, 0.62, 0.58, 8, stone_mat)
	_cyl_part(root, Vector3(0.0, 0.76, 0.0), 0.58, 0.52, 0.08, 8, stone_dark)
	_cyl_part(root, Vector3(0.0, 0.81, 0.0), 0.60, 0.60, 0.024, 8, gold_mat)

	# Mirror-obsidian coffer chest sitting atop the dais
	_box_part(root, Vector3(0.0, 0.96, 0.0), Vector3(0.74, 0.26, 0.50), obsidian_mat)
	# Brushed gold corner clasps and front lock escutcheon
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box_part(root, Vector3(sx * 0.36, 0.96, sz * 0.24), Vector3(0.05, 0.28, 0.05), gold_mat)
	_box_part(root, Vector3(0.0, 0.96, 0.26), Vector3(0.14, 0.12, 0.03), gold_mat)

	# Hinged lid pivot at the back edge (-Z)
	var lid_pivot := Node3D.new()
	lid_pivot.name = "LidPivot"
	lid_pivot.position = Vector3(0.0, 1.09, -0.24)
	lid_pivot.rotation.x = -1.05
	root.add_child(lid_pivot)
	_box_part(lid_pivot, Vector3(0.0, 0.045, 0.24), Vector3(0.76, 0.09, 0.52), obsidian_mat)
	_box_part(lid_pivot, Vector3(0.0, 0.095, 0.24), Vector3(0.68, 0.022, 0.44), gold_mat)

	# Hovering keepsake display anchor above the open chest
	var relic_anchor := Node3D.new()
	relic_anchor.name = "RelicAnchor"
	relic_anchor.position = Vector3(0.0, 1.48, 0.02)
	root.add_child(relic_anchor)

	# Rotating brushed-gold halo ring around the floating relic
	var halo_mesh := TorusMesh.new()
	halo_mesh.inner_radius = 0.28
	halo_mesh.outer_radius = 0.31
	halo_mesh.rings = 24
	halo_mesh.ring_segments = 6
	var halo := _mesh_part(root, halo_mesh, Vector3(0.0, 1.46, 0.02), gold_mat, Vector3(0.28, 0.0, 0.18))

	# World-space title & status sign
	var title := Label3D.new()
	title.name = "BoxTitle"
	title.text = "便携心锚盒"
	title.font_size = 34
	title.pixel_size = 0.0052
	title.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	title.position = Vector3(0.0, 2.28, 0.0)
	title.modulate = Color("f6e4b8")
	title.outline_size = 8
	title.outline_modulate = Color("10131a")
	root.add_child(title)

	var status := Label3D.new()
	status.name = "BoxStatus"
	status.text = "[ F ] 免费更换心锚信物（本层余 1 次）"
	status.font_size = 25
	status.pixel_size = 0.0046
	status.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	status.position = Vector3(0.0, 2.02, 0.0)
	status.modulate = Color("e2b15a")
	status.outline_size = 7
	status.outline_modulate = Color("10131a")
	root.add_child(status)

	var light := OmniLight3D.new()
	light.name = "BoxLight"
	light.position = Vector3(0.0, 1.68, 0.25)
	light.light_color = Color("f5d38c")
	light.light_energy = 1.15
	light.omni_range = 6.0
	root.add_child(light)

	return {
		"root": root,
		"lid_pivot": lid_pivot,
		"relic_anchor": relic_anchor,
		"halo": halo,
		"title": title,
		"status": status,
		"light": light,
	}
