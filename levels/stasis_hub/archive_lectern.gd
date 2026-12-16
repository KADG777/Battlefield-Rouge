class_name ArchiveLectern
extends Node3D
## Ultra-1 Crystal / Obsidian / Kintsugi 3D Astral Archive Lectern for StasisHub.
## Replaces the four tall pastel pillars with a low-profile sculpted sanctuary book lectern
## topped by a 3D open hardcover Astral Tome and flanked by four bound realm volumes.
## Strictly presentation-only: receives archive snapshots via apply_archive_state().

const OBSIDIAN_SHADER: Shader = preload("res://assets/materials/obsidian_crystal.gdshader")

const REALM_NAMES: Array[String] = ["怠惰", "恐惧", "愤怒", "悲伤"]
const LECTERN_YAW_DEG := -18.0
const DESK_TILT_DEG := 26.0
const MAX_SOLID_HEIGHT := 1.30

const STONE_LIGHT := Color("e6e1d7")
const STONE_DARK := Color("9f9789")
const OBSIDIAN_DEEP := Color("11151f")
const OBSIDIAN_GLINT := Color("bfd0ea")
const OBSIDIAN_EMBER := Color("c99e52")
const GOLD_BRUSHED := Color("be9852")
const GOLD_ANTIQUE := Color("8b6f3d")
const GOLD_KINTSUGI := Color("d4ae62")
const LEATHER_DORMANT := Color("1d222e")
const LEATHER_OPEN_TOME := Color("171c28")
const PARCHMENT_TOP := Color("efe5ce")
const PARCHMENT_EDGE := Color("cab78f")
const PARCHMENT_INK := Color("342b21")
const RIBBON_SILK := Color("6e292b")
const GEM_DORMANT := Color("2b313e")
const BRONZE_DORMANT := Color("594c38")

# Indexed by realm (0..3): side shelf X, fan yaw deg, open-page constellation node offset.
const VOLUME_SLOTS: Array[Dictionary] = [
	{"x": -0.645, "yaw": 10.0, "chart": Vector2(-0.078, 0.0)},
	{"x": -0.515, "yaw": 5.0, "chart": Vector2(0.0, -0.078)},
	{"x": 0.515, "yaw": -5.0, "chart": Vector2(0.078, 0.0)},
	{"x": 0.645, "yaw": -10.0, "chart": Vector2(0.0, 0.078)},
]

var _visual_root: Node3D
var _astral_focus: Node3D
var _astral_prism: MeshInstance3D
var _astral_ring: MeshInstance3D
var _astral_prism_mat: StandardMaterial3D
var _archive_light: OmniLight3D
var _lectern_kintsugi: Node3D
var _turning_page: MeshInstance3D
var _turning_base_rot_z := 0.0

var _volume_covers: Array[MeshInstance3D] = []
var _volume_gems: Array[MeshInstance3D] = []
var _volume_trims: Array[MeshInstance3D] = []
var _volume_bookmarks: Array[MeshInstance3D] = []
var _volume_kintsugis: Array[Node3D] = []
var _chart_nodes: Array[MeshInstance3D] = []

var _cover_mats: Array[StandardMaterial3D] = []
var _gem_mats: Array[StandardMaterial3D] = []
var _trim_mats: Array[StandardMaterial3D] = []
var _bookmark_mats: Array[StandardMaterial3D] = []
var _chart_node_mats: Array[StandardMaterial3D] = []

var _reconciled := false
var _built := false


func build(white_stone: Material = null, dark_stone: Material = null) -> void:
	if _built:
		return
	_built = true

	var stone_w: Material = white_stone if white_stone != null else _make_stone_mat(STONE_LIGHT, 0.86)
	var stone_d: Material = dark_stone if dark_stone != null else _make_stone_mat(STONE_DARK, 0.90)
	var obsidian_facet_mat := _make_obsidian_mat(OBSIDIAN_DEEP, OBSIDIAN_GLINT, OBSIDIAN_EMBER)
	var obsidian_panel_mat := _make_metal_mat(Color("121620"), 0.24, 0.30)
	var gold_mat := _make_metal_mat(GOLD_BRUSHED, 0.88, 0.28, Color("d8b46a"), 0.08)
	var antique_gold := _make_metal_mat(GOLD_ANTIQUE, 0.82, 0.36)
	var kintsugi_mat := _make_metal_mat(GOLD_KINTSUGI, 0.90, 0.22, Color("e4c070"), 0.36)
	var tome_cover_mat := _make_leather_mat(LEATHER_OPEN_TOME, 0.52)
	var parchment_top_mat := _make_parchment_mat(PARCHMENT_TOP, 0.88, 0.0, Color("ebd096"), 0.09)
	var parchment_edge_mat := _make_parchment_mat(PARCHMENT_EDGE, 0.68, 0.14, Color.BLACK, 0.0)
	var ink_mat := _make_stone_mat(Color("2a2118"), 0.90)
	var ribbon_mat := _make_leather_mat(RIBBON_SILK, 0.70)

	var yaw_rad := deg_to_rad(LECTERN_YAW_DEG)

	# Jolt first-frame safety: configure StaticBody3D transform BEFORE add_child().
	var collider_body := StaticBody3D.new()
	collider_body.name = "LecternCollider"
	collider_body.position = Vector3(0.0, 0.56, 0.0)
	collider_body.rotation.y = yaw_rad
	collider_body.collision_layer = CollisionLayers.WORLD
	collider_body.collision_mask = CollisionLayers.NONE
	var collision_shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(1.52, 1.12, 0.82)
	collision_shape.shape = box_shape
	collider_body.add_child(collision_shape)
	add_child(collider_body)

	_visual_root = Node3D.new()
	_visual_root.name = "LecternRoot"
	_visual_root.rotation.y = yaw_rad
	add_child(_visual_root)

	_build_pedestal(_visual_root, stone_w, stone_d, obsidian_panel_mat, gold_mat, antique_gold, kintsugi_mat)
	_build_plaque(_visual_root, obsidian_panel_mat, gold_mat)
	var desk := _build_reading_desk(_visual_root, stone_w, obsidian_panel_mat, gold_mat)
	_build_open_tome(desk, tome_cover_mat, parchment_top_mat, parchment_edge_mat, ink_mat, gold_mat, ribbon_mat)
	_build_realm_volumes(_visual_root, parchment_edge_mat, kintsugi_mat)
	_build_astral_focus(_visual_root, gold_mat, obsidian_facet_mat)

	apply_archive_state({
		"visited_realms": [],
		"defeated_realms": [],
		"introduced_realms": [],
		"reconciled": false,
	})


func apply_archive_state(archive: Dictionary) -> void:
	if not _built:
		return
	var visited: Array = archive.get("visited_realms", [])
	var defeated: Array = archive.get("defeated_realms", [])
	_reconciled = bool(archive.get("reconciled", false))

	var unlocked_count := 0
	for realm in REALM_NAMES.size():
		var is_visited := visited.has(realm)
		var is_defeated := defeated.has(realm)
		if is_visited or is_defeated:
			unlocked_count += 1
		var accent := EditorialStyle.realm_accent(realm)
		# Restrained jewel tones on deep archival leather: anti-plastic contrast.
		var cover_col := LEATHER_DORMANT.lerp(accent, 0.24) if is_defeated else LEATHER_DORMANT
		var cover_mat := _cover_mats[realm]
		cover_mat.albedo_color = cover_col
		cover_mat.roughness = 0.44 if is_defeated else 0.58

		var trim_mat := _trim_mats[realm]
		if is_defeated:
			trim_mat.albedo_color = GOLD_BRUSHED
			trim_mat.roughness = 0.24
			trim_mat.emission_enabled = true
			trim_mat.emission = GOLD_BRUSHED
			trim_mat.emission_energy_multiplier = 0.16
		elif is_visited:
			trim_mat.albedo_color = GOLD_ANTIQUE
			trim_mat.roughness = 0.30
			trim_mat.emission_enabled = false
			trim_mat.emission_energy_multiplier = 0.0
		else:
			trim_mat.albedo_color = BRONZE_DORMANT
			trim_mat.roughness = 0.46
			trim_mat.emission_enabled = false
			trim_mat.emission_energy_multiplier = 0.0

		var gem_mat := _gem_mats[realm]
		var bm_mat := _bookmark_mats[realm]
		var chart_mat := _chart_node_mats[realm]
		if is_defeated:
			var jewel := accent.lerp(Color.WHITE, 0.14)
			_set_crystal_state(gem_mat, jewel, accent, 1.05, 0.14)
			_set_crystal_state(bm_mat, jewel, accent, 0.90, 0.16)
			_set_crystal_state(chart_mat, jewel, accent, 0.95, 0.18)
		elif is_visited:
			var soft_jewel := accent.lerp(Color("454c5c"), 0.22)
			_set_crystal_state(gem_mat, soft_jewel, accent, 0.45, 0.20)
			_set_crystal_state(bm_mat, soft_jewel, accent, 0.38, 0.22)
			_set_crystal_state(chart_mat, soft_jewel, accent, 0.42, 0.24)
		else:
			_set_crystal_state(gem_mat, GEM_DORMANT, Color.BLACK, 0.0, 0.42)
			_set_crystal_state(bm_mat, BRONZE_DORMANT, Color.BLACK, 0.0, 0.46)
			_set_crystal_state(chart_mat, BRONZE_DORMANT, Color.BLACK, 0.0, 0.48)

		_volume_kintsugis[realm].visible = _reconciled

	if is_instance_valid(_lectern_kintsugi):
		_lectern_kintsugi.visible = _reconciled

	if _astral_prism_mat != null:
		if _reconciled:
			_set_crystal_state(_astral_prism_mat, Color("edd294"), Color("e2b964"), 0.92, 0.12)
		elif unlocked_count > 0:
			var blend := float(unlocked_count) / float(REALM_NAMES.size())
			_set_crystal_state(
				_astral_prism_mat,
				Color("242b3c").lerp(Color("b69c6c"), blend * 0.65),
				Color("d6b26a"),
				0.22 + blend * 0.45,
				0.18
			)
		else:
			_set_crystal_state(_astral_prism_mat, Color("1a202d"), Color("7888a6"), 0.14, 0.22)

	if is_instance_valid(_archive_light):
		_archive_light.light_energy = 0.58 if _reconciled else (0.42 + float(unlocked_count) * 0.03)


func update_motion(elapsed: float) -> void:
	if not _built:
		return
	if is_instance_valid(_astral_focus):
		_astral_focus.position.y = 1.37 + 0.016 * sin(elapsed * 1.65)
	if is_instance_valid(_astral_prism):
		_astral_prism.rotation.y = elapsed * 0.48
	if is_instance_valid(_astral_ring):
		_astral_ring.rotation.y = -elapsed * 0.34
		_astral_ring.rotation.z = deg_to_rad(14.0) + 0.06 * sin(elapsed * 1.1)
	if is_instance_valid(_turning_page):
		_turning_page.rotation.z = _turning_base_rot_z + 0.018 * sin(elapsed * 1.35)


func get_volume_node(realm: int) -> Node3D:
	if _visual_root == null or realm < 0 or realm >= REALM_NAMES.size():
		return null
	return _visual_root.get_node_or_null("Volume%d" % realm) as Node3D


func get_open_tome_node() -> Node3D:
	if _visual_root == null:
		return null
	return _visual_root.find_child("OpenAstralTome", true, false) as Node3D


func measure_visual_bounds() -> AABB:
	var result := AABB()
	var has_any := false
	for node in find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		var local_aabb := mi.mesh.get_aabb()
		var xform := global_transform.affine_inverse() * mi.global_transform
		for corner_idx in 8:
			var pt := xform * local_aabb.get_endpoint(corner_idx)
			if not has_any:
				result = AABB(pt, Vector3.ZERO)
				has_any = true
			else:
				result = result.expand(pt)
	return result


func _build_pedestal(parent: Node3D, stone_w: Material, stone_d: Material,
		obsidian_mat: Material, gold_mat: Material, antique_gold: Material,
		kintsugi_mat: Material) -> void:
	var ped := Node3D.new()
	ped.name = "LecternPedestal"
	parent.add_child(ped)

	# Stepped architectural sanctuary plinth
	_box(ped, "PlinthStepDark", Vector3(0.0, 0.04, 0.0), Vector3(1.54, 0.08, 0.84), stone_d)
	_box(ped, "PlinthStepLight", Vector3(0.0, 0.12, 0.0), Vector3(1.40, 0.08, 0.72), stone_w)
	_box(ped, "PlinthGoldReveal", Vector3(0.0, 0.17, 0.0), Vector3(1.42, 0.02, 0.74), gold_mat)

	# Central limestone column + corner pilasters
	_box(ped, "CentralColumn", Vector3(0.0, 0.52, -0.02), Vector3(0.68, 0.68, 0.48), stone_w)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var px := sx * 0.31
			var pz := -0.02 + sz * 0.21
			_box(ped, "Pilaster", Vector3(px, 0.52, pz), Vector3(0.10, 0.70, 0.10), stone_w)
			_box(ped, "PilasterCap", Vector3(px, 0.87, pz), Vector3(0.12, 0.025, 0.12), antique_gold)

	# Recessed dark obsidian front & back architectural panels with recessed gold framing
	_box(ped, "FrontObsidianPanel", Vector3(0.0, 0.43, 0.22), Vector3(0.48, 0.42, 0.04), obsidian_mat)
	_box(ped, "BackObsidianPanel", Vector3(0.0, 0.52, -0.26), Vector3(0.48, 0.54, 0.04), obsidian_mat)
	_box(ped, "FrontGoldTrimBottom", Vector3(0.0, 0.225, 0.238), Vector3(0.48, 0.016, 0.020), gold_mat)
	_box(ped, "FrontGoldTrimTop", Vector3(0.0, 0.630, 0.238), Vector3(0.48, 0.014, 0.020), antique_gold)
	for sx: float in [-1.0, 1.0]:
		_box(ped, "FrontGoldTrimSide", Vector3(sx * 0.232, 0.428, 0.238), Vector3(0.014, 0.40, 0.020), antique_gold)

	# Reconciled kintsugi seam on the front obsidian fascia
	_lectern_kintsugi = Node3D.new()
	_lectern_kintsugi.name = "LecternKintsugi"
	ped.add_child(_lectern_kintsugi)
	_build_kintsugi_chain(
		_lectern_kintsugi,
		[Vector2(-0.20, 0.26), Vector2(-0.04, 0.41), Vector2(0.06, 0.48), Vector2(0.19, 0.61)],
		0.244, 0.014, 0.008, kintsugi_mat
	)

	# Flanking side book-cradle shelves for the four bound realm volumes
	for side: float in [-1.0, 1.0]:
		var wing_x := side * 0.575
		_box(ped, "WingShelfStone", Vector3(wing_x, 0.64, -0.01), Vector3(0.36, 0.048, 0.40), stone_w)
		_box(ped, "WingShelfObsidian", Vector3(wing_x, 0.668, -0.01), Vector3(0.33, 0.014, 0.35), obsidian_mat)
		_box(ped, "WingSupportCore", Vector3(side * 0.50, 0.41, -0.01), Vector3(0.24, 0.42, 0.34), stone_d)
		# Outer stone + gold bookend flank so the bound volumes sit in a real cradle
		_box(ped, "WingBookend", Vector3(side * 0.74, 0.74, -0.01), Vector3(0.032, 0.16, 0.32), stone_w)
		_box(ped, "WingBookendTrim", Vector3(side * 0.722, 0.74, -0.01), Vector3(0.014, 0.14, 0.30), antique_gold)
		# Front obsidian label bezel + gold lip under each volume pair
		_box(ped, "WingLabelBezel", Vector3(wing_x, 0.625, 0.195), Vector3(0.35, 0.078, 0.028), obsidian_mat)
		_box(ped, "WingLabelRailTop", Vector3(wing_x, 0.668, 0.202), Vector3(0.36, 0.014, 0.020), gold_mat)
		_box(ped, "WingLabelRailBot", Vector3(wing_x, 0.586, 0.202), Vector3(0.36, 0.012, 0.020), antique_gold)
		# Back retaining rail
		_box(ped, "WingBackRail", Vector3(wing_x, 0.72, -0.185), Vector3(0.32, 0.022, 0.018), antique_gold)


func _build_plaque(parent: Node3D, obsidian_mat: Material, gold_mat: Material) -> void:
	var plaque := Node3D.new()
	plaque.name = "ArchivePlaque"
	plaque.position = Vector3(0.0, 0.735, 0.278)
	plaque.rotation.x = deg_to_rad(-16.0)
	parent.add_child(plaque)

	_box(plaque, "PlaqueBacking", Vector3(0.0, 0.0, 0.0), Vector3(0.56, 0.175, 0.026), obsidian_mat)
	_box(plaque, "PlaqueTopRail", Vector3(0.0, 0.092, 0.004), Vector3(0.58, 0.014, 0.032), gold_mat)
	_box(plaque, "PlaqueBotRail", Vector3(0.0, -0.092, 0.004), Vector3(0.58, 0.014, 0.032), gold_mat)
	for sx: float in [-1.0, 1.0]:
		_box(plaque, "PlaqueEndCap", Vector3(sx * 0.284, 0.0, 0.004), Vector3(0.014, 0.198, 0.032), gold_mat)

	var title := Label3D.new()
	title.name = "ArchiveTitle"
	title.text = "星象档案"
	title.font = EditorialStyle.font_serif(700)
	title.font_size = 36
	title.pixel_size = 0.00235
	title.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	title.position = Vector3(0.0, 0.022, 0.017)
	title.modulate = Color("f4e6c6")
	title.outline_size = 6
	title.outline_modulate = Color("0e1118")
	plaque.add_child(title)

	var subtitle := Label3D.new()
	subtitle.name = "ArchiveSubtitle"
	subtitle.text = "ASTRAL ARCHIVE · 典籍与图鉴"
	subtitle.font = EditorialStyle.font_sans(700)
	subtitle.font_size = 24
	subtitle.pixel_size = 0.00118
	subtitle.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	subtitle.position = Vector3(0.0, -0.044, 0.017)
	subtitle.modulate = Color("cfb176")
	subtitle.outline_size = 4
	subtitle.outline_modulate = Color("0e1118")
	plaque.add_child(subtitle)


func _build_reading_desk(parent: Node3D, stone_w: Material, obsidian_mat: Material,
		gold_mat: Material) -> Node3D:
	var desk := Node3D.new()
	desk.name = "LecternDesk"
	desk.position = Vector3(0.0, 0.94, 0.02)
	# Positive X rotation tilts the +Y desk surface toward the reader standing at +Z.
	desk.rotation.x = deg_to_rad(DESK_TILT_DEG)
	parent.add_child(desk)

	_box(desk, "DeskStoneBoard", Vector3(0.0, 0.0, 0.0), Vector3(0.86, 0.048, 0.58), stone_w)
	_box(desk, "DeskObsidianCradle", Vector3(0.0, 0.028, -0.005), Vector3(0.80, 0.016, 0.52), obsidian_mat)
	# Brushed-gold perimeter molding & front bookstop lip
	_box(desk, "DeskBookstopLip", Vector3(0.0, 0.048, 0.272), Vector3(0.84, 0.042, 0.026), gold_mat)
	_box(desk, "DeskTopTrim", Vector3(0.0, 0.028, -0.284), Vector3(0.86, 0.022, 0.020), gold_mat)
	for sx: float in [-1.0, 1.0]:
		_box(desk, "DeskSideTrim", Vector3(sx * 0.424, 0.028, 0.0), Vector3(0.020, 0.022, 0.58), gold_mat)
	return desk


func _build_open_tome(desk: Node3D, cover_mat: Material, parchment_top_mat: Material,
		parchment_edge_mat: Material, ink_mat: Material, gold_mat: Material,
		ribbon_mat: Material) -> void:
	var tome := Node3D.new()
	tome.name = "OpenAstralTome"
	tome.position = Vector3(0.0, 0.036, -0.008)
	desk.add_child(tome)

	var board_w := 0.375
	var board_h := 0.475
	var board_t := 0.018
	var board_angle := deg_to_rad(10.0)

	# Central leather spine hub + 5 raised gold spine bands
	_box(tome, "SpineHub", Vector3(0.0, 0.005, 0.0), Vector3(0.064, 0.022, board_h + 0.01), cover_mat)
	for band_i in 5:
		var bz := lerpf(-board_h * 0.44, board_h * 0.44, float(band_i) / 4.0)
		_box(tome, "SpineBand_%d" % band_i, Vector3(0.0, 0.002, bz), Vector3(0.070, 0.010, 0.014), gold_mat)

	# Left & Right hardcover boards angled gently upward from the spine gutter
	for side_idx in 2:
		var side := -1.0 if side_idx == 0 else 1.0
		var side_tag := "Left" if side_idx == 0 else "Right"
		var board := Node3D.new()
		board.name = "%sCover" % side_tag
		board.position = Vector3(side * 0.020, 0.010, 0.0)
		board.rotation.z = side * board_angle
		tome.add_child(board)

		_box(board, "CoverBoard", Vector3(side * board_w * 0.5, 0.0, 0.0),
			Vector3(board_w, board_t, board_h), cover_mat)
		# Outer brushed-gold corner guards (head and tail corners)
		for z_dir: float in [-1.0, 1.0]:
			var cx := side * (board_w - 0.026)
			var cz := z_dir * (board_h * 0.5 - 0.006)
			_box(board, "CornerGuardH", Vector3(cx, 0.003, cz), Vector3(0.068, 0.024, 0.018), gold_mat)
			_box(board, "CornerGuardV", Vector3(side * (board_w - 0.006), 0.003, z_dir * (board_h * 0.5 - 0.028)),
				Vector3(0.018, 0.024, 0.068), gold_mat)

	# Curved multi-layer open parchment page blocks (left and right gull-wing spread)
	var page_w := 0.342
	var page_h := 0.438
	for side_idx in 2:
		var side := -1.0 if side_idx == 0 else 1.0
		var side_tag := "Left" if side_idx == 0 else "Right"
		var block_meshes := _build_curved_page_block(side, page_w, page_h, 14)

		var top_mi := MeshInstance3D.new()
		top_mi.name = "%sPageSurface" % side_tag
		top_mi.mesh = block_meshes["top"]
		top_mi.material_override = parchment_top_mat
		tome.add_child(top_mi)

		var side_mi := MeshInstance3D.new()
		side_mi.name = "%sPageBlock" % side_tag
		side_mi.mesh = block_meshes["sides"]
		side_mi.material_override = parchment_edge_mat
		tome.add_child(side_mi)

		# Subtle gilded page-edge strata grooves along front edge so stack reads as layered sheets
		for layer_i in 3:
			var frac := 0.28 + float(layer_i) * 0.24
			var groove_x := side * (0.045 + page_w * 0.46)
			var groove_y := _page_bot_y(0.55) + (_page_top_y(0.55) - _page_bot_y(0.55)) * frac
			var groove := _box(tome, "%sPageStrata_%d" % [side_tag, layer_i],
				Vector3(groove_x, groove_y, page_h * 0.5 + 0.001),
				Vector3(page_w * 0.84, 0.0024, 0.003), ink_mat)
			groove.rotation.z = side * deg_to_rad(10.0)

	# Slightly lifted turning parchment leaf over the right page carrying the celestial chart
	_turning_page = MeshInstance3D.new()
	_turning_page.name = "TurningPage"
	_turning_page.mesh = _build_turning_leaf_mesh(page_w * 0.96, page_h * 0.98, 12)
	_turning_page.material_override = parchment_top_mat
	_turning_page.position = Vector3(0.008, 0.004, 0.0)
	_turning_base_rot_z = deg_to_rad(3.2)
	_turning_page.rotation.z = _turning_base_rot_z
	tome.add_child(_turning_page)

	# Left page: illuminated diary header + drop-cap + ruled manuscript script lines
	var diary_group := Node3D.new()
	diary_group.name = "DiaryScriptLines"
	tome.add_child(diary_group)
	var u_center := 0.52
	var left_y := _page_top_y(u_center) + 0.0035
	var left_slope := _page_top_slope(u_center, page_w)
	# Header golden ornament bar + illuminated gilded drop-cap square
	var header_bar := _box(diary_group, "DiaryHeader",
		Vector3(-(0.012 + u_center * page_w), left_y, -0.155),
		Vector3(0.21, 0.0025, 0.012), gold_mat)
	header_bar.rotation.z = -atan(left_slope)
	var drop_cap_u := 0.80
	var drop_cap := _box(diary_group, "DiaryDropCap",
		Vector3(-(0.012 + drop_cap_u * page_w), _page_top_y(drop_cap_u) + 0.0035, -0.098),
		Vector3(0.044, 0.0026, 0.044), gold_mat)
	drop_cap.rotation.z = -atan(_page_top_slope(drop_cap_u, page_w))
	var line_widths: Array[float] = [0.16, 0.16, 0.22, 0.23, 0.21, 0.16, 0.23, 0.20, 0.17]
	for idx in line_widths.size():
		var w := line_widths[idx]
		var lz := -0.112 + float(idx) * 0.032
		var lx := -(0.012 + u_center * page_w + ((0.24 - w) * 0.5 if idx >= 2 else -0.025))
		var u_line := clampf((absf(lx) - 0.012) / page_w, 0.12, 0.88)
		var line_mi := _box(diary_group, "ScriptLine_%d" % idx,
			Vector3(lx, _page_top_y(u_line) + 0.0032, lz),
			Vector3(w, 0.002, 0.0065), ink_mat)
		line_mi.rotation.z = -atan(_page_top_slope(u_line, page_w))

	# Right page: golden celestial astrolabe chart + 4 realm constellation crystal pips mounted ON TurningPage
	var chart_pivot := Node3D.new()
	chart_pivot.name = "AstralChart"
	var u_chart := 0.52
	var chart_y := _turning_leaf_y(u_chart) + 0.0045
	var chart_slope := _turning_leaf_slope(u_chart, page_w * 0.96)
	chart_pivot.position = Vector3(0.010 + u_chart * page_w * 0.96, chart_y, -0.008)
	chart_pivot.rotation.z = atan(chart_slope)
	_turning_page.add_child(chart_pivot)

	_add_flat_ring(chart_pivot, "OuterAstrolabeRing", 0.092, 0.104, 32, gold_mat)
	_add_flat_ring(chart_pivot, "InnerAstrolabeRing", 0.050, 0.059, 24, gold_mat)
	_box(chart_pivot, "ChartAxisX", Vector3.ZERO, Vector3(0.22, 0.003, 0.007), gold_mat)
	_box(chart_pivot, "ChartAxisZ", Vector3.ZERO, Vector3(0.007, 0.003, 0.22), gold_mat)
	var diag_a := _box(chart_pivot, "ChartDiagA", Vector3.ZERO, Vector3(0.155, 0.0025, 0.005), ink_mat)
	diag_a.rotation.y = PI * 0.25
	var diag_b := _box(chart_pivot, "ChartDiagB", Vector3.ZERO, Vector3(0.155, 0.0025, 0.005), ink_mat)
	diag_b.rotation.y = -PI * 0.25
	_box(chart_pivot, "ChartCenterPip", Vector3(0.0, 0.0035, 0.0), Vector3(0.018, 0.007, 0.018), gold_mat).rotation.y = PI * 0.25
	# Corner astral folio header & footer inscriptions on right page
	_box(chart_pivot, "ChartTopCaption", Vector3(0.0, 0.002, -0.155), Vector3(0.17, 0.0025, 0.009), gold_mat)
	_box(chart_pivot, "ChartBotCaption", Vector3(0.0, 0.002, 0.155), Vector3(0.14, 0.0025, 0.006), ink_mat)

	for realm in REALM_NAMES.size():
		var cpos: Vector2 = VOLUME_SLOTS[realm]["chart"]
		var node_mat := _make_crystal_mat(BRONZE_DORMANT, Color.BLACK, 0.0, 0.48)
		_chart_node_mats.append(node_mat)
		var pip := MeshInstance3D.new()
		pip.name = "ChartNode_%d" % realm
		pip.mesh = _build_octahedron_mesh(0.015, 0.019)
		pip.material_override = node_mat
		pip.position = Vector3(cpos.x, 0.007, cpos.y)
		chart_pivot.add_child(pip)
		_chart_nodes.append(pip)

	# Draped crimson-silk bookmark ribbon running down the spine crease and over the front lip
	var ribbon := Node3D.new()
	ribbon.name = "CenterBookmark"
	tome.add_child(ribbon)
	_box(ribbon, "RibbonSpine", Vector3(0.0, 0.025, 0.02), Vector3(0.018, 0.003, 0.44), ribbon_mat)
	var drape := _box(ribbon, "RibbonDrape", Vector3(0.0, 0.010, 0.268), Vector3(0.018, 0.003, 0.095), ribbon_mat)
	drape.rotation.x = deg_to_rad(32.0)
	var tassel := MeshInstance3D.new()
	tassel.name = "RibbonFinial"
	tassel.mesh = _build_octahedron_mesh(0.011, 0.024)
	tassel.material_override = gold_mat
	tassel.position = Vector3(0.0, -0.016, 0.308)
	ribbon.add_child(tassel)


func _build_realm_volumes(parent: Node3D, parchment_edge_mat: Material, kintsugi_mat: Material) -> void:
	var vol_w := 0.084
	var vol_h := 0.295
	var vol_d := 0.225
	var cover_mesh := _build_bound_volume_cover_mesh(vol_w, vol_h, vol_d, 0.011)
	var gem_mesh := _build_octahedron_mesh(0.022, 0.056)
	var finial_mesh := _build_octahedron_mesh(0.013, 0.036)

	for realm in REALM_NAMES.size():
		var slot: Dictionary = VOLUME_SLOTS[realm]
		var vol := Node3D.new()
		vol.name = "Volume%d" % realm
		vol.position = Vector3(float(slot["x"]), 0.675 + vol_h * 0.5, -0.01)
		vol.rotation.y = deg_to_rad(float(slot["yaw"]))
		parent.add_child(vol)

		var cover_mat := _make_leather_mat(LEATHER_DORMANT, 0.58)
		var trim_mat := _make_metal_mat(BRONZE_DORMANT, 0.80, 0.46)
		var gem_mat := _make_crystal_mat(GEM_DORMANT, Color.BLACK, 0.0, 0.42)
		var bm_mat := _make_crystal_mat(BRONZE_DORMANT, Color.BLACK, 0.0, 0.46)
		_cover_mats.append(cover_mat)
		_trim_mats.append(trim_mat)
		_gem_mats.append(gem_mat)
		_bookmark_mats.append(bm_mat)

		# U-shaped hardcover shell (left board, right board, front spine facing +Z)
		var cover_mi := MeshInstance3D.new()
		cover_mi.name = "Cover"
		cover_mi.mesh = cover_mesh
		cover_mi.material_override = cover_mat
		vol.add_child(cover_mi)
		_volume_covers.append(cover_mi)

		# Recessed cream parchment page block clearly visible at top and fore-edge
		_box(vol, "PageBlock", Vector3(0.0, 0.0, -0.008),
			Vector3(vol_w - 0.022, vol_h - 0.016, vol_d - 0.016), parchment_edge_mat)

		# Raised metallic spine bands & corner clasps merged as SpineTrim
		var trim_mi := MeshInstance3D.new()
		trim_mi.name = "SpineTrim"
		trim_mi.mesh = _build_volume_trim_mesh(vol_w, vol_h, vol_d)
		trim_mi.material_override = trim_mat
		vol.add_child(trim_mi)
		_volume_trims.append(trim_mi)

		# Faceted crystal realm emblem inset on the spine face (+Z)
		var gem_mi := MeshInstance3D.new()
		gem_mi.name = "RealmGem"
		gem_mi.mesh = gem_mesh
		gem_mi.material_override = gem_mat
		gem_mi.position = Vector3(0.0, 0.024, vol_d * 0.5 + 0.006)
		gem_mi.scale = Vector3(1.0, 1.0, 0.55)
		vol.add_child(gem_mi)
		_volume_gems.append(gem_mi)

		# Faceted bookmark finial rising subtly from the top page edge
		var bm_mi := MeshInstance3D.new()
		bm_mi.name = "BookmarkFinial"
		bm_mi.mesh = finial_mesh
		bm_mi.material_override = bm_mat
		bm_mi.position = Vector3(0.0, vol_h * 0.5 + 0.020, 0.020)
		vol.add_child(bm_mi)
		_volume_bookmarks.append(bm_mi)

		# Reconciled kintsugi gold seam along the spine
		var kintsugi := Node3D.new()
		kintsugi.name = "Kintsugi"
		kintsugi.visible = false
		vol.add_child(kintsugi)
		_build_kintsugi_chain(
			kintsugi,
			[Vector2(-0.022, -0.105), Vector2(0.010, -0.032), Vector2(-0.008, 0.046), Vector2(0.022, 0.112)],
			vol_d * 0.5 + 0.005, 0.008, 0.005, kintsugi_mat
		)
		_volume_kintsugis.append(kintsugi)

		# Engraved realm title flush on the dark obsidian shelf bezel directly below each volume
		var label := Label3D.new()
		label.name = "RealmLabel_%d" % realm
		label.text = REALM_NAMES[realm]
		label.font = EditorialStyle.font_sans(700)
		label.font_size = 28
		label.pixel_size = 0.00175
		label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		label.position = Vector3(float(slot["x"]), 0.625, 0.214)
		label.modulate = Color("f2e4c4")
		label.outline_size = 5
		label.outline_modulate = Color("0e1118")
		parent.add_child(label)


func _build_astral_focus(parent: Node3D, gold_mat: Material, obsidian_facet_mat: Material) -> void:
	_astral_focus = Node3D.new()
	_astral_focus.name = "AstralFocus"
	_astral_focus.position = Vector3(0.0, 1.37, -0.01)
	parent.add_child(_astral_focus)

	_astral_prism_mat = _make_crystal_mat(Color("1a202d"), Color("7888a6"), 0.14, 0.22)
	_astral_prism = MeshInstance3D.new()
	_astral_prism.name = "AstralPrism"
	_astral_prism.mesh = _build_octahedron_mesh(0.040, 0.096)
	_astral_prism.material_override = _astral_prism_mat
	_astral_focus.add_child(_astral_prism)

	var prism_collar := MeshInstance3D.new()
	prism_collar.name = "AstralPrismCollar"
	var collar_mesh := TorusMesh.new()
	collar_mesh.inner_radius = 0.046
	collar_mesh.outer_radius = 0.053
	collar_mesh.rings = 24
	collar_mesh.ring_segments = 8
	prism_collar.mesh = collar_mesh
	prism_collar.material_override = obsidian_facet_mat
	_astral_focus.add_child(prism_collar)

	_astral_ring = MeshInstance3D.new()
	_astral_ring.name = "AstralRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.094
	torus.outer_radius = 0.104
	torus.rings = 36
	torus.ring_segments = 10
	_astral_ring.mesh = torus
	_astral_ring.material_override = gold_mat
	_astral_ring.rotation_degrees = Vector3(28.0, 0.0, 14.0)
	_astral_focus.add_child(_astral_ring)

	_archive_light = OmniLight3D.new()
	_archive_light.name = "ArchiveLight"
	_archive_light.position = Vector3(0.0, 1.58, 0.08)
	_archive_light.light_color = Color("f6dfb0")
	_archive_light.light_energy = 0.45
	_archive_light.omni_range = 3.2
	parent.add_child(_archive_light)


func _page_bot_y(u: float) -> float:
	return 0.015 + u * 0.062


func _page_top_y(u: float) -> float:
	var stack := 0.042 * smoothstep(0.0, 0.22, u)
	var arch := sin(u * PI) * 0.022
	return _page_bot_y(u) + 0.008 + stack + arch


func _page_top_slope(u: float, width: float) -> float:
	var eps := 0.01
	var u0 := clampf(u - eps, 0.0, 1.0)
	var u1 := clampf(u + eps, 0.0, 1.0)
	return (_page_top_y(u1) - _page_top_y(u0)) / ((u1 - u0) * width)


func _turning_leaf_y(u: float) -> float:
	return _page_top_y(u) + sin(u * PI) * 0.022 + pow(u, 1.6) * 0.018


func _turning_leaf_slope(u: float, width: float) -> float:
	var eps := 0.01
	var u0 := clampf(u - eps, 0.0, 1.0)
	var u1 := clampf(u + eps, 0.0, 1.0)
	return (_turning_leaf_y(u1) - _turning_leaf_y(u0)) / ((u1 - u0) * width)


func _build_curved_page_block(side: float, width: float, height: float, segments: int) -> Dictionary:
	var half_h := height * 0.5
	var st_top := SurfaceTool.new()
	st_top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_side := SurfaceTool.new()
	st_side.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in segments:
		var u0 := float(i) / float(segments)
		var u1 := float(i + 1) / float(segments)
		var x0 := side * (0.012 + u0 * width)
		var x1 := side * (0.012 + u1 * width)
		var yt0 := _page_top_y(u0)
		var yt1 := _page_top_y(u1)
		var yb0 := _page_bot_y(u0)
		var yb1 := _page_bot_y(u1)

		var t00 := Vector3(x0, yt0, -half_h)
		var t10 := Vector3(x1, yt1, -half_h)
		var t11 := Vector3(x1, yt1, half_h)
		var t01 := Vector3(x0, yt0, half_h)

		var b00 := Vector3(x0, yb0, -half_h)
		var b10 := Vector3(x1, yb1, -half_h)
		var b11 := Vector3(x1, yb1, half_h)
		var b01 := Vector3(x0, yb0, half_h)

		# Top arched parchment face (+Y outward)
		_add_quad_outward(st_top, t00, t10, t11, t01, Vector3.UP)
		# Front (tail) page-stack thickness (+Z outward)
		_add_quad_outward(st_side, t01, t11, b11, b01, Vector3(0.0, 0.0, 1.0))
		# Back (head) page-stack thickness (-Z outward)
		_add_quad_outward(st_side, t10, t00, b00, b10, Vector3(0.0, 0.0, -1.0))
		# Bottom face resting on cover board (-Y outward)
		_add_quad_outward(st_side, b00, b01, b11, b10, Vector3.DOWN)

	# Outer fore-edge face (side * +X outward)
	var x_out := side * (0.012 + width)
	var yt_out := _page_top_y(1.0)
	var yb_out := _page_bot_y(1.0)
	_add_quad_outward(
		st_side,
		Vector3(x_out, yt_out, -half_h),
		Vector3(x_out, yt_out, half_h),
		Vector3(x_out, yb_out, half_h),
		Vector3(x_out, yb_out, -half_h),
		Vector3(side, 0.0, 0.0)
	)

	st_top.generate_normals()
	st_side.generate_normals()
	return {"top": st_top.commit(), "sides": st_side.commit()}


func _build_turning_leaf_mesh(width: float, height: float, segments: int) -> ArrayMesh:
	var half_h := height * 0.5
	var thickness := 0.0028
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in segments:
		var u0 := float(i) / float(segments)
		var u1 := float(i + 1) / float(segments)
		var x0 := 0.010 + u0 * width
		var x1 := 0.010 + u1 * width
		var y0 := _turning_leaf_y(u0)
		var y1 := _turning_leaf_y(u1)

		var t00 := Vector3(x0, y0, -half_h)
		var t10 := Vector3(x1, y1, -half_h)
		var t11 := Vector3(x1, y1, half_h)
		var t01 := Vector3(x0, y0, half_h)

		var b00 := t00 - Vector3(0.0, thickness, 0.0)
		var b10 := t10 - Vector3(0.0, thickness, 0.0)
		var b11 := t11 - Vector3(0.0, thickness, 0.0)
		var b01 := t01 - Vector3(0.0, thickness, 0.0)

		_add_quad_outward(st, t00, t10, t11, t01, Vector3.UP)
		_add_quad_outward(st, b00, b01, b11, b10, Vector3.DOWN)
		_add_quad_outward(st, t01, t11, b11, b01, Vector3(0.0, 0.0, 1.0))
		_add_quad_outward(st, t10, t00, b00, b10, Vector3(0.0, 0.0, -1.0))

	st.generate_normals()
	return st.commit()


func _build_bound_volume_cover_mesh(w: float, h: float, d: float, board_t: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := w * 0.5
	var hh := h * 0.5
	var hd := d * 0.5
	# Left board
	_append_box(st, Vector3(-hw + board_t * 0.5, 0.0, 0.0), Vector3(board_t, h, d))
	# Right board
	_append_box(st, Vector3(hw - board_t * 0.5, 0.0, 0.0), Vector3(board_t, h, d))
	# Front spine connecting both boards (+Z face)
	_append_box(st, Vector3(0.0, 0.0, hd - board_t * 0.55), Vector3(w, h, board_t * 1.1))
	st.generate_normals()
	return st.commit()


func _build_volume_trim_mesh(w: float, h: float, d: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hd := d * 0.5
	# 4 raised horizontal spine ribs
	for y_frac: float in [-0.36, -0.22, 0.22, 0.36]:
		_append_box(st, Vector3(0.0, h * y_frac, hd + 0.002), Vector3(w + 0.006, 0.011, 0.008))
	# Top and bottom spine headcaps
	for sy: float in [-1.0, 1.0]:
		_append_box(st, Vector3(0.0, sy * (h * 0.5 - 0.006), hd + 0.002), Vector3(w + 0.008, 0.014, 0.014))
	# Diamond bezel frame behind the spine crystal gem
	_append_box(st, Vector3(0.0, 0.024, hd + 0.002), Vector3(0.052, 0.070, 0.006))
	st.generate_normals()
	return st.commit()


func _build_octahedron_mesh(radius: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_h := height * 0.5
	var top := Vector3(0.0, half_h, 0.0)
	var bot := Vector3(0.0, -half_h, 0.0)
	var ring: Array[Vector3] = [
		Vector3(radius, 0.0, 0.0),
		Vector3(0.0, 0.0, radius),
		Vector3(-radius, 0.0, 0.0),
		Vector3(0.0, 0.0, -radius),
	]
	for i in 4:
		var a := ring[i]
		var b := ring[(i + 1) % 4]
		var out_dir := (a + b).normalized()
		_add_tri_outward(st, a, top, b, (out_dir + Vector3.UP).normalized())
		_add_tri_outward(st, a, b, bot, (out_dir + Vector3.DOWN).normalized())
	st.generate_normals()
	return st.commit()


func _add_flat_ring(parent: Node3D, node_name: String, inner_r: float, outer_r: float,
		segments: int, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segments:
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var p0 := Vector3(cos(a0) * inner_r, 0.002, sin(a0) * inner_r)
		var p1 := Vector3(cos(a0) * outer_r, 0.002, sin(a0) * outer_r)
		var p2 := Vector3(cos(a1) * outer_r, 0.002, sin(a1) * outer_r)
		var p3 := Vector3(cos(a1) * inner_r, 0.002, sin(a1) * inner_r)
		_add_quad_outward(st, p0, p1, p2, p3, Vector3.UP)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _build_kintsugi_chain(parent: Node3D, points: Array[Vector2], z_pos: float,
		width: float, depth: float, mat: Material) -> void:
	for idx in points.size() - 1:
		var start := points[idx]
		var end_pt := points[idx + 1]
		var center := (start + end_pt) * 0.5
		var strip := _box(
			parent,
			"Seam_%d" % idx,
			Vector3(center.x, center.y, z_pos),
			Vector3(width, start.distance_to(end_pt), depth),
			mat
		)
		strip.rotation.z = (end_pt - start).angle() - PI * 0.5


func _append_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	var c000 := center + Vector3(-h.x, -h.y, -h.z)
	var c100 := center + Vector3(h.x, -h.y, -h.z)
	var c110 := center + Vector3(h.x, h.y, -h.z)
	var c010 := center + Vector3(-h.x, h.y, -h.z)
	var c001 := center + Vector3(-h.x, -h.y, h.z)
	var c101 := center + Vector3(h.x, -h.y, h.z)
	var c111 := center + Vector3(h.x, h.y, h.z)
	var c011 := center + Vector3(-h.x, h.y, h.z)
	_add_quad_outward(st, c011, c111, c101, c001, Vector3(0, 0, 1))
	_add_quad_outward(st, c110, c010, c000, c100, Vector3(0, 0, -1))
	_add_quad_outward(st, c010, c110, c111, c011, Vector3(0, 1, 0))
	_add_quad_outward(st, c001, c101, c100, c000, Vector3(0, -1, 0))
	_add_quad_outward(st, c111, c110, c100, c101, Vector3(1, 0, 0))
	_add_quad_outward(st, c010, c011, c001, c000, Vector3(-1, 0, 0))


func _add_quad_outward(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		hint_normal: Vector3) -> void:
	_add_tri_outward(st, a, b, c, hint_normal)
	_add_tri_outward(st, a, c, d, hint_normal)


func _add_tri_outward(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		hint_normal: Vector3) -> void:
	# Godot 4 front faces use clockwise winding: outward normal is (c - a).cross(b - a).
	var n := (c - a).cross(b - a)
	if n.dot(hint_normal) < 0.0:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
	else:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)


func _box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3,
		mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _make_obsidian_mat(tint: Color, glint: Color, ember: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = OBSIDIAN_SHADER
	mat.set_shader_parameter("obsidian_tint", tint)
	mat.set_shader_parameter("glint_color", glint)
	mat.set_shader_parameter("ember_tint", ember)
	return mat


static func _make_stone_mat(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.04
	mat.roughness = roughness
	return mat


static func _make_leather_mat(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.12
	mat.roughness = roughness
	return mat


static func _make_parchment_mat(color: Color, roughness: float, metallic: float,
		emission: Color, emission_energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


static func _make_metal_mat(color: Color, metallic: float, roughness: float,
		emission := Color.BLACK, emission_energy := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


static func _make_crystal_mat(albedo: Color, emission: Color, emission_energy: float,
		roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = 0.22
	mat.roughness = roughness
	mat.rim_enabled = true
	mat.rim = 0.55
	mat.rim_tint = 0.65
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


static func _set_crystal_state(mat: StandardMaterial3D, albedo: Color, emission: Color,
		emission_energy: float, roughness: float) -> void:
	mat.albedo_color = albedo
	mat.roughness = roughness
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	else:
		mat.emission_enabled = false
		mat.emission_energy_multiplier = 0.0
