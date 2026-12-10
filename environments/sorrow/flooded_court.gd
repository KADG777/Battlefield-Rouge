extends Node3D
## Scenery for the two campaign basins. Only the owning realm builds colliders.

const FALL := preload("res://environments/sorrow/flooded_fall.gdshader")
const LIMESTONE := Color("aec4cc")
const SLATE := Color("526a7a")
const BASALT := Color("364b5c")
const BRONZE := Color("667c80")

var style_preset: Dictionary = {}
var _stone: ShaderMaterial
var _stone_floor: ShaderMaterial
var _obsidian_mat: StandardMaterial3D
var _metal_mat: StandardMaterial3D
var _accent_mat: Material
var _lancet_mat: ShaderMaterial
var _ember_mat: StandardMaterial3D
var _stone_surfaces: Array[ShaderMaterial] = []
var _prism_surfaces: Array[ShaderMaterial] = []
var _fall := ShaderMaterial.new()
var _cascades: Node3D
var _obs_st: SurfaceTool
var _met_st: SurfaceTool
var _acc_st: SurfaceTool
var _glass_st: SurfaceTool
var _ember_st: SurfaceTool
var _motif_lights: Array[Light3D] = []


func _is_boss_court() -> bool:
	return false


func _init_optics_materials() -> void:
	style_preset = MonumentOptics.sorrow_style_preset("", _is_boss_court())
	_stone = MonumentOptics.make_sorrow_stone_material(style_preset["wall"], false, 0.14)
	_stone_floor = MonumentOptics.make_sorrow_stone_material(style_preset["floor"], true, 0.14)
	_obsidian_mat = MonumentOptics.make_obsidian_material(style_preset["obsidian_color"])
	_obsidian_mat.roughness = 0.22
	_obsidian_mat.clearcoat = 0.42
	_obsidian_mat.clearcoat_roughness = 0.14
	_metal_mat = MonumentOptics.make_trim_material(
		style_preset["trim_color"],
		float(style_preset.get("trim_roughness", 0.34)),
		float(style_preset.get("trim_metallic", 0.86))
	)
	_metal_mat.clearcoat = 0.0
	_lancet_mat = MonumentOptics.make_sorrow_lancet_material(style_preset["lancet"])
	var motif: String = style_preset.get("motif", "basilica")
	if motif == "prism":
		var pm := MonumentOptics.make_sorrow_prism_material(style_preset["prism"], 0.14)
		_accent_mat = pm
		_prism_surfaces.append(pm)
	elif motif == "elegy":
		var gold := MonumentOptics.make_trim_material(Color("cfa355"), 0.26, 0.92)
		gold.clearcoat = 0.24
		_accent_mat = gold
	else:
		var dark_obs := MonumentOptics.make_obsidian_material(Color("0b141f"))
		dark_obs.roughness = 0.09
		dark_obs.clearcoat = 0.92
		_accent_mat = dark_obs

	_ember_mat = StandardMaterial3D.new()
	_ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ember_mat.albedo_color = Color("ffdca0") if motif == "elegy" else Color("a8dcff")
	_ember_mat.emission_enabled = true
	_ember_mat.emission = Color("ffbe66") if motif == "elegy" else Color("7cc6f5")
	_ember_mat.emission_energy_multiplier = 2.6 if motif == "elegy" else 1.4

	_stone_surfaces = [_stone, _stone_floor]

	_fall.shader = FALL
	var fall_cfg: Dictionary = style_preset.get("fall", {})
	if not fall_cfg.is_empty():
		_fall.set_shader_parameter("deep_color", fall_cfg.get("deep_color", Color("0e212e")))
		_fall.set_shader_parameter("spray_color", fall_cfg.get("spray_color", Color("658291")))
		_fall.set_shader_parameter("mist_emission", fall_cfg.get("mist_emission", Color("163040")))


func _begin_aux_batches() -> void:
	_obs_st = SurfaceTool.new()
	_obs_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_obs_st.set_smooth_group(-1)
	_met_st = SurfaceTool.new()
	_met_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_met_st.set_smooth_group(-1)
	_acc_st = SurfaceTool.new()
	_acc_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_acc_st.set_smooth_group(-1)
	_glass_st = SurfaceTool.new()
	_glass_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_glass_st.set_smooth_group(-1)
	_ember_st = SurfaceTool.new()
	_ember_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ember_st.set_smooth_group(-1)


func _commit_aux_batches(prefix: String = "Monument") -> void:
	var pairs := [
		[_obs_st, prefix + "Obsidian", _obsidian_mat, true],
		[_met_st, prefix + "Metal", _metal_mat, true],
		[_acc_st, prefix + "Accent", _accent_mat, true],
		[_glass_st, prefix + "Lancets", _lancet_mat, false],
		[_ember_st, prefix + "Embers", _ember_mat, false],
	]
	for entry in pairs:
		var st: SurfaceTool = entry[0]
		if st == null:
			continue
		st.generate_normals()
		var mesh := st.commit()
		if mesh != null and mesh.get_surface_count() > 0:
			var mi := _install_mesh(self, entry[1], mesh, entry[2])
			if not entry[3]:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_obs_st = null
	_met_st = null
	_acc_st = null
	_glass_st = null
	_ember_st = null


func _ready() -> void:
	_init_optics_materials()
	_begin_aux_batches()
	var masonry := SurfaceTool.new()
	masonry.begin(Mesh.PRIMITIVE_TRIANGLES)
	masonry.set_smooth_group(-1)
	_build_banks(masonry)
	_build_broken_walkway(masonry)
	_build_memorial(masonry)
	_build_horizon(masonry)
	masonry.generate_normals()
	_install_mesh(self, "Masonry", masonry.commit(), _stone)
	_commit_aux_batches("Monument")

	_cascades = Node3D.new()
	_cascades.name = "Spillways"
	add_child(_cascades)
	var reservoir := PlaneMesh.new()
	reservoir.size = Vector2(172, 172)
	var calm_water := StandardMaterial3D.new()
	calm_water.albedo_color = style_preset.get("water", {}).get("water_color", Color("091520"))
	calm_water.metallic = 0.08
	calm_water.roughness = 0.14
	calm_water.clearcoat = 0.72
	var lower_water := _install_mesh(_cascades, "LowerReservoir", reservoir, calm_water)
	lower_water.position = Vector3(0, -3.58, -34)
	lower_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_falls()


func dress_basin(floor_body: StaticBody3D, banks: Array[StaticBody3D], platforms: Array[StaticBody3D]) -> void:
	var basin_finish := _stone_floor.duplicate() as ShaderMaterial
	(floor_body.get_child(1) as MeshInstance3D).material_override = basin_finish
	var bank_finish := _stone.duplicate() as ShaderMaterial
	for wall in banks:
		(wall.get_child(1) as MeshInstance3D).material_override = bank_finish
	var deck_finish := _stone_floor.duplicate() as ShaderMaterial
	_stone_surfaces.append_array([basin_finish, bank_finish, deck_finish])
	_dress_platforms(platforms, deck_finish)


func _dress_platforms(platforms: Array[StaticBody3D], deck_finish: Material) -> void:
	if platforms.is_empty():
		return
	var trims := SurfaceTool.new()
	trims.begin(Mesh.PRIMITIVE_TRIANGLES)
	trims.set_smooth_group(-1)
	var obs_trim := SurfaceTool.new()
	obs_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	obs_trim.set_smooth_group(-1)
	var met_trim := SurfaceTool.new()
	met_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	met_trim.set_smooth_group(-1)
	for deck in platforms:
		(deck.get_child(1) as MeshInstance3D).material_override = deck_finish
		# Coping occupies the outer face of the existing slab. Its walking top is unobstructed.
		var top_y := deck.position.y * 2.0
		var edge_y := top_y - 0.11
		for side: float in [-1.0, 1.0]:
			_box(trims, Vector3(deck.position.x + side * 2.018, edge_y, deck.position.z),
				Vector3(0.055, 0.14, 4.04), LIMESTONE)
			_box(trims, Vector3(deck.position.x, edge_y, deck.position.z + side * 2.018),
				Vector3(4.04, 0.14, 0.055), LIMESTONE)
			# Recessed dark obsidian collar + brushed metal inlay band beneath coping lip
			_box(obs_trim, Vector3(deck.position.x + side * 2.008, top_y - 0.25, deck.position.z),
				Vector3(0.032, 0.12, 3.98), BASALT)
			_box(obs_trim, Vector3(deck.position.x, top_y - 0.25, deck.position.z + side * 2.008),
				Vector3(3.98, 0.12, 0.032), BASALT)
			_box(met_trim, Vector3(deck.position.x + side * 2.036, top_y - 0.04, deck.position.z),
				Vector3(0.022, 0.032, 4.06), BRONZE)
			_box(met_trim, Vector3(deck.position.x, top_y - 0.04, deck.position.z + side * 2.036),
				Vector3(4.06, 0.032, 0.022), BRONZE)
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				_box(met_trim, Vector3(deck.position.x + sx * 2.025, top_y - 0.14, deck.position.z + sz * 2.025),
					Vector3(0.11, 0.26, 0.11), BRONZE)
	trims.generate_normals()
	_install_mesh(self, "BasinCoping", trims.commit(), _stone)
	obs_trim.generate_normals()
	_install_mesh(self, "BasinCopingObsidian", obs_trim.commit(), _obsidian_mat)
	met_trim.generate_normals()
	_install_mesh(self, "BasinCopingMetal", met_trim.commit(), _metal_mat)


func dress_ruins(ruins: Array[StaticBody3D]) -> void:
	var finish := _stone.duplicate() as ShaderMaterial
	_stone_surfaces.append(finish)
	var masonry := SurfaceTool.new()
	masonry.begin(Mesh.PRIMITIVE_TRIANGLES)
	masonry.set_smooth_group(-1)
	var met := SurfaceTool.new()
	met.begin(Mesh.PRIMITIVE_TRIANGLES)
	met.set_smooth_group(-1)
	var obs := SurfaceTool.new()
	obs.begin(Mesh.PRIMITIVE_TRIANGLES)
	obs.set_smooth_group(-1)
	for i in ruins.size():
		var ruin := ruins[i]
		var visual := ruin.get_child(1) as MeshInstance3D
		var size := (visual.mesh as BoxMesh).size
		visual.material_override = finish
		var cap := ruin.position + Vector3.UP * (size.y * 0.5 - 0.06)
		if size.y > 2.0:
			_box(masonry, cap, Vector3(size.x + 0.16, 0.16, size.z + 0.14), LIMESTONE, ruin.basis)
			_box(met, cap + Vector3.UP * 0.09, Vector3(size.x + 0.20, 0.04, size.z + 0.18), BRONZE, ruin.basis)
		else:
			for stone in 3:
				var top := cap + ruin.basis * Vector3((stone - 1) * size.x / 3.0, 0.033 * (stone % 2), 0)
				_box(masonry, top, Vector3(size.x * 0.318, 0.16, size.z + 0.10),
					LIMESTONE if stone != 1 else SLATE, ruin.basis * Basis(Vector3.UP, (stone - 1) * 0.055))
		_box(obs, ruin.position + Vector3.UP * (0.29 - size.y * 0.5),
			Vector3(size.x + 0.18, 0.28, size.z + 0.20), BASALT, ruin.basis)
		for side: float in [-1.0, 1.0]:
			var rib := ruin.basis * Vector3(side * size.x * 0.29, 0, size.z * 0.5 + 0.025)
			_box(met, ruin.position + rib, Vector3(0.14, size.y * 0.78, 0.095), BRONZE, ruin.basis)
		if size.y > 2.0:
			for shoulder: float in [-1.0, 1.0]:
				var edge := ruin.basis * Vector3(shoulder * (size.x * 0.5 + 0.03), size.y * 0.22, 0)
				_box(masonry, ruin.position + edge, Vector3(0.13, 0.20, size.z * 0.96), LIMESTONE, ruin.basis)
		var chip := ruin.basis * Vector3(size.x * (0.42 if i % 2 == 0 else -0.40), 0.07 - size.y * 0.5, size.z * 0.74)
		_box(masonry, ruin.position + chip, Vector3(0.58, 0.15, 0.43), SLATE,
			ruin.basis * Basis(Vector3.UP, i * 0.81))
	masonry.generate_normals()
	_install_mesh(self, "RuinTrim", masonry.commit(), _stone)
	met.generate_normals()
	_install_mesh(self, "RuinMetal", met.commit(), _metal_mat)
	obs.generate_normals()
	_install_mesh(self, "RuinObsidian", obs.commit(), _obsidian_mat)


func set_clock(seconds: float) -> void:
	_fall.set_shader_parameter("water_clock", seconds)


func set_water_height(level: float) -> void:
	for finish in _stone_surfaces:
		if finish != null:
			finish.set_shader_parameter("water_level", level)
	for pm in _prism_surfaces:
		if pm != null:
			pm.set_shader_parameter("water_level", level)


func set_deprivation(active: bool) -> void:
	_cascades.visible = not active
	for finish in _stone_surfaces:
		if finish != null:
			finish.set_shader_parameter("wetness", 0.0 if active else 1.0)


func _build_banks(st: SurfaceTool) -> void:
	var motif: String = style_preset.get("motif", "basilica")
	for side: float in [-1.0, 1.0]:
		var x := side * 20.65
		# Main retaining wall crown + recessed obsidian frieze + metallic stringcourse
		_box(st, Vector3(x, 4.02, 0), Vector3(2.35, 0.44, 48.2), LIMESTONE)
		_box(_obs_st, Vector3(x - side * 0.55, 3.62, 0), Vector3(1.25, 0.26, 47.6), BASALT)
		_box(_met_st, Vector3(x - side * 0.98, 3.80, 0), Vector3(0.16, 0.08, 47.8), BRONZE)
		_box(_met_st, Vector3(x - side * 0.98, 3.31, 0), Vector3(0.18, 0.12, 47.4), BRONZE)
		# Lower tidal basalt plinth along water edge (inside outer bank wall face)
		_box(_obs_st, Vector3(side * 19.72, 0.45, 0), Vector3(0.24, 0.92, 47.4), BASALT)
		# A rhythm of towering stepped colonnade piers & double-molded arches
		for bay in 5:
			var z := 16.4 - bay * 8.45
			# Stepped lower pier buttress descending into the water
			_box(st, Vector3(x - side * 0.18, 2.05, z), Vector3(2.10, 4.10, 1.62), SLATE)
			_box(_obs_st, Vector3(x - side * 0.94, 2.05, z), Vector3(0.22, 3.40, 0.62), BASALT)
			# Upper colonnade pier shaft + obsidian spine + metal astragal bands
			_box(st, Vector3(x, 6.25, z), Vector3(1.88, 4.65, 1.56), SLATE)
			_box(_obs_st, Vector3(x, 4.52, z), Vector3(2.26, 0.72, 2.04), BASALT)
			_box(st, Vector3(x, 8.68, z), Vector3(2.36, 0.42, 2.04), LIMESTONE)
			_box(_met_st, Vector3(x, 8.95, z), Vector3(2.44, 0.10, 2.12), BRONZE)
			_box(_met_st, Vector3(x, 4.94, z), Vector3(2.14, 0.09, 1.92), BRONZE)
			for face: float in [-1.0, 1.0]:
				_box(st, Vector3(x - side * 0.92, 6.35, z + face * 0.36),
					Vector3(0.24, 3.45, 0.16), LIMESTONE)
			_box(_obs_st, Vector3(x - side * 0.98, 6.35, z), Vector3(0.14, 3.45, 0.34), BASALT)
			_box(_met_st, Vector3(x - side * 1.05, 6.35, z), Vector3(0.05, 3.10, 0.07), BRONZE)

			# Outer preset-specific towering architectural buttress behind each bank pier
			_build_bank_motif(st, Vector3(side * 22.15, 0.0, z), side, bay, motif)

			if bay < 4 and not (side > 0 and bay == 2):
				var az := z - 4.225
				_arch(st, Vector3(x, 8.45, az), PI * 0.5, 3.48, 2.85, 0.72, 1.18, 13)
				# Recessed metallic intrados rib & crown keystone
				_arch(_met_st, Vector3(x - side * 0.12, 8.45, az), PI * 0.5, 3.36, 2.74, 0.12, 0.24, 13)
				_box(_met_st, Vector3(x - side * 0.10, 11.55, az), Vector3(1.36, 0.62, 0.52), BRONZE)
				_box(_obs_st, Vector3(x - side * 0.10, 11.55, az), Vector3(1.44, 0.42, 0.32), BASALT)
				if motif == "prism":
					# Suspended deep sapphire-obsidian tear-prism inside each side arch
					_prism_shard(_acc_st, Vector3(x - side * 0.15, 9.55, az), 2.15, 0.36, side * 0.14)
				elif motif == "elegy":
					# Hanging bronze-gold sanctuary censer & warm glow beneath each arch
					_hanging_censer(Vector3(x - side * 0.65, 8.75, az), side, bay % 2 == 0)

		# Monumental entrance portal lintel frame behind the player
		_box(st, Vector3(side * 20.68, 8.65, 22.15), Vector3(3.25, 8.20, 1.80), BASALT)
		_box(_obs_st, Vector3(side * 19.65, 8.65, 21.45), Vector3(0.45, 7.60, 0.45), BASALT)
		_box(st, Vector3(side * 11.91, 9.25, 21.50), Vector3(16.90, 1.10, 2.25), SLATE)
		_box(_met_st, Vector3(side * 11.91, 8.66, 21.50), Vector3(16.90, 0.10, 2.34), BRONZE)
		_box(st, Vector3(side * 14.8, 8.42, 20.32), Vector3(11.0, 0.36, 1.05), LIMESTONE)


func _build_bank_motif(st: SurfaceTool, base: Vector3, side: float, bay: int, motif: String) -> void:
	if motif == "prism":
		# S2: Oblique-cut faceted sapphire-obsidian prism monoliths erupting from carved sockets
		var h := 13.8 + float(bay % 3) * 2.1
		var tilt := Basis.from_euler(Vector3(0.08 * sin(bay * 1.7), side * 0.28 + bay * 0.12, side * 0.21))
		_box(st, base + Vector3(0.0, 4.4, 0.0), Vector3(2.8, 8.8, 2.4), BASALT)
		_box(_met_st, base + Vector3(-side * 0.6, 8.9, 0.0), Vector3(2.2, 0.18, 2.5), BRONZE)
		_prism_monolith(_acc_st, base + Vector3(side * 0.3, 6.2, 0.0), h, 1.05, tilt)
		_prism_monolith(_acc_st, base + Vector3(side * 1.1, 4.8, 1.25), h * 0.62, 0.62,
			tilt * Basis.from_euler(Vector3(-0.18, 0.6, side * 0.16)))
	elif motif == "elegy":
		# S3: Rain-worn leaning charcoal obelisks banded with oxidized antique gold + recessed warm niche
		var h := 12.6 + float((bay + 1) % 3) * 1.8
		var lean := Basis.from_euler(Vector3(0.03 * cos(bay * 1.9), side * 0.06, side * 0.09))
		_box(st, base + Vector3(side * 0.3, h * 0.5, 0.0), Vector3(2.25, h, 1.95), SLATE, lean)
		_box(_obs_st, base + Vector3(side * 0.3 - side * 0.98, h * 0.52, 0.0), Vector3(0.32, h * 0.84, 0.88), BASALT, lean)
		for band_y in [4.6, 7.8, 10.6]:
			if band_y < h - 0.6:
				_box(_acc_st, base + lean * Vector3(side * 0.3, band_y, 0.0), Vector3(2.42, 0.18, 2.12), BRONZE, lean)
		# Crown finial in tarnished gold
		_box(_acc_st, base + lean * Vector3(side * 0.3, h + 0.35, 0.0), Vector3(1.55, 0.72, 1.35), BRONZE, lean)
		# Recessed warm lantern niche facing inward onto the water
		var niche_pos := Vector3(side * 19.62, 3.05, base.z)
		_box(_obs_st, niche_pos, Vector3(0.18, 1.55, 1.15), BASALT)
		_box(_acc_st, niche_pos + Vector3(-side * 0.10, 0.82, 0.0), Vector3(0.28, 0.14, 1.32), BRONZE)
		_box(_acc_st, niche_pos + Vector3(-side * 0.10, -0.78, 0.0), Vector3(0.32, 0.14, 1.32), BRONZE)
		_box(_ember_st, niche_pos + Vector3(-side * 0.08, -0.25, 0.0), Vector3(0.14, 0.42, 0.14), Color("ffcf80"))
		if bay in [1, 3]:
			var lamp := SpotLight3D.new()
			lamp.position = niche_pos + Vector3(-side * 1.15, 0.35, 0.0)
			lamp.light_color = Color("ffa447")
			lamp.light_energy = 1.45
			lamp.spot_range = 11.0
			lamp.spot_angle = 68.0
			lamp.spot_attenuation = 1.6
			add_child(lamp)
			lamp.look_at_from_position(lamp.position, niche_pos + Vector3(-side * 4.5, -3.2, 0.0), Vector3.UP)
			_motif_lights.append(lamp)
	else:
		# S1: Canonical Tidal Obsidian Basilica stepped aqueduct buttresses + leaded lancet slits
		var h := 13.2 + float(bay % 2) * 2.2
		_box(st, base + Vector3(side * 0.4, h * 0.5, 0.0), Vector3(2.45, h, 2.10), BASALT)
		_box(st, base + Vector3(side * 0.4, h + 0.35, 0.0), Vector3(2.80, 0.55, 2.45), LIMESTONE)
		_box(_obs_st, base + Vector3(side * 0.4 - side * 1.15, h * 0.52, 0.0), Vector3(0.26, h * 0.82, 0.78), BASALT)
		_box(_met_st, base + Vector3(side * 0.4, h + 0.68, 0.0), Vector3(2.90, 0.10, 2.55), BRONZE)
		_box(_met_st, base + Vector3(side * 0.4, h * 0.62, 0.0), Vector3(2.60, 0.11, 2.24), BRONZE)
		# Recessed vertical lancet glass slit high on the buttress
		var slit_x := base.x - side * 0.88
		_quad(_glass_st,
			Vector3(slit_x, 6.0, base.z - 0.24), Vector3(slit_x, 11.4, base.z - 0.24),
			Vector3(slit_x, 11.4, base.z + 0.24), Vector3(slit_x, 6.0, base.z + 0.24), LIMESTONE)


func _hanging_censer(pos: Vector3, side: float, add_light: bool) -> void:
	# Vertical chain + bronze-gold flared lantern bowl + warm candle heart
	_box(_met_st, pos + Vector3(0.0, 1.15, 0.0), Vector3(0.06, 2.30, 0.06), BRONZE)
	_box(_acc_st, pos, Vector3(0.56, 0.36, 0.56), BRONZE)
	_box(_acc_st, pos + Vector3(0.0, 0.38, 0.0), Vector3(0.68, 0.12, 0.68), BRONZE)
	_box(_acc_st, pos - Vector3(0.0, 0.28, 0.0), Vector3(0.32, 0.24, 0.32), BRONZE)
	_box(_ember_st, pos + Vector3(0.0, 0.12, 0.0), Vector3(0.24, 0.28, 0.24), Color("ffd282"))
	if add_light:
		# Aim strictly downward onto the water & lower cloister so bridge/arch soffits never blow out
		var lamp := SpotLight3D.new()
		lamp.position = pos + Vector3(-side * 0.9, -0.45, 0.0)
		lamp.light_color = Color("ffa64a")
		lamp.light_energy = 1.85
		lamp.spot_range = 14.5
		lamp.spot_angle = 62.0
		lamp.spot_attenuation = 1.5
		add_child(lamp)
		lamp.look_at_from_position(lamp.position, pos + Vector3(-side * 3.8, -8.8, 0.0), Vector3.UP)
		_motif_lights.append(lamp)


func _build_memorial(st: SurfaceTool) -> void:
	var motif: String = style_preset.get("motif", "basilica")
	var axis := Vector3(0.0, 7.3, -27.1)
	_arch(st, axis, 0.0, 4.25, 5.50, 0.78, 2.28, 15)
	_arch(st, axis + Vector3(0, 0.14, -0.58), 0.0, 5.06, 6.18, 0.86, 1.88, 15)
	_arch(st, axis + Vector3(0, 0.32, -1.58), 0.0, 6.26, 6.84, 0.66, 1.44, 17)
	# Crisp obsidian inner archivolt + brushed metal crown rib & keystone
	_arch(_obs_st, axis + Vector3(0, 0.0, 0.16), 0.0, 4.02, 5.26, 0.24, 0.55, 15)
	_arch(_met_st, axis + Vector3(0, 0.08, 0.24), 0.0, 4.70, 5.88, 0.12, 0.24, 15)
	_box(_met_st, axis + Vector3(0.0, 6.25, 0.15), Vector3(0.76, 1.15, 2.46), BRONZE)

	for side: float in [-1.0, 1.0]:
		for tier in 4:
			var y := 0.42 + tier * 1.89
			_box(st, Vector3(side * 5.07, y, -26.77),
				Vector3(2.26 - tier * 0.14, 1.84, 2.94 - tier * 0.14), SLATE if tier % 2 else LIMESTONE)
			_box(_met_st, Vector3(side * 5.07, y + 0.90, -26.77),
				Vector3(2.34 - tier * 0.14, 0.08, 3.02 - tier * 0.14), BRONZE)
		# Twin monumental flanking obelisk pylons framing the departure sanctuary
		_box(st, Vector3(side * 7.25, 5.8, -27.79), Vector3(2.85, 11.6, 3.2), BASALT)
		_box(st, Vector3(side * 7.25, 11.85, -27.79), Vector3(3.25, 0.58, 3.6), LIMESTONE)
		_box(_obs_st, Vector3(side * 7.25, 5.9, -26.15), Vector3(1.18, 10.6, 0.24), BASALT)
		_box(_met_st, Vector3(side * 7.25, 12.22, -27.79), Vector3(3.36, 0.12, 3.70), BRONZE)
		_box(_met_st, Vector3(side * 7.25, 6.0, -26.02), Vector3(0.14, 10.0, 0.08), BRONZE)
		for i in 3:
			_box(st, Vector3(side * (8.16 + i * 2.16), 3.78, -24.08),
				Vector3(1.81, 0.24, 0.28), LIMESTONE)
		# Pilasters and a broken lintel at eye level link the route to the high arch.
		_box(st, Vector3(side * 2.86, 1.45, -23.77), Vector3(0.74, 2.90, 0.76), BASALT)
		_box(_obs_st, Vector3(side * 2.86, 1.45, -23.36), Vector3(0.28, 2.50, 0.10), BASALT)
		_box(st, Vector3(side * 2.84, 2.94, -23.73), Vector3(1.16, 0.38, 0.80), LIMESTONE)
		_box(_met_st, Vector3(side * 2.84, 3.16, -23.73), Vector3(1.22, 0.08, 0.86), BRONZE)
		_box(st, Vector3(side * 1.88, 3.62, -23.75), Vector3(2.68, 0.70, 0.65), SLATE,
			Basis.from_euler(Vector3(0, 0, side * 0.15)))

		# Recessed leaded lancet glass behind flanking north bays
		var gx := side * 9.8
		_quad(_glass_st,
			Vector3(gx - 0.85, 4.4, -26.9), Vector3(gx + 0.85, 4.4, -26.9),
			Vector3(gx + 0.85, 10.6, -26.9), Vector3(gx - 0.85, 10.6, -26.9), LIMESTONE)
		_box(_obs_st, Vector3(gx, 7.5, -26.82), Vector3(0.16, 6.3, 0.18), BASALT)

		# Flanking preset hero towers behind the memorial pylons
		if motif == "prism":
			_prism_monolith(_acc_st, Vector3(side * 7.25, 11.8, -27.79), 7.2, 0.92,
				Basis.from_euler(Vector3(0.08, side * 0.35, -side * 0.16)))
		elif motif == "elegy":
			_box(st, Vector3(side * 7.25, 13.8, -27.79), Vector3(1.85, 3.6, 1.85), BASALT,
				Basis.from_euler(Vector3(0.0, 0.0, -side * 0.07)))
			_box(_acc_st, Vector3(side * 7.25, 13.4, -27.79), Vector3(2.02, 0.22, 2.02), BRONZE,
				Basis.from_euler(Vector3(0.0, 0.0, -side * 0.07)))
			_box(_acc_st, Vector3(side * 7.25, 15.7, -27.79), Vector3(0.92, 0.92, 0.92), BRONZE,
				Basis.from_euler(Vector3(0.0, PI * 0.25, 0.0)))
			_box(_ember_st, Vector3(side * 4.9, 5.2, -25.1), Vector3(0.24, 0.52, 0.24), Color("ffd282"))
		else:
			# S1: Stepped cathedral obsidian & silver finial crowning the north pylons
			_box(st, Vector3(side * 7.25, 13.0, -27.79), Vector3(2.15, 1.65, 2.35), BASALT)
			_box(_obs_st, Vector3(side * 7.25, 14.45, -27.79), Vector3(1.38, 1.55, 1.48), BASALT)
			_box(_met_st, Vector3(side * 7.25, 13.88, -27.79), Vector3(2.26, 0.12, 2.46), BRONZE)
			_box(_met_st, Vector3(side * 7.25, 15.32, -27.79), Vector3(0.68, 0.72, 0.68), BRONZE,
				Basis(Vector3.UP, PI * 0.25))

	# Elevated centerpiece suspended high inside the north arch crown (clear of portal sightline)
	if motif == "prism":
		_prism_shard(_acc_st, Vector3(0.0, 9.65, -28.95), 5.6, 0.88, 0.18)
		for side: float in [-1.0, 1.0]:
			_prism_shard(_acc_st, Vector3(side * 2.15, 9.10, -28.65), 3.1, 0.42, -side * 0.26)
	elif motif == "elegy":
		# Suspended fractured tarnished-gold mourning crown & central obelisk shard
		_box(_obs_st, Vector3(0.0, 9.45, -29.0), Vector3(1.05, 4.65, 1.05), BASALT,
			Basis.from_euler(Vector3(0.06, PI * 0.25, 0.08)))
		_arch(_acc_st, Vector3(0.0, 8.95, -28.8), 0.0, 2.35, 2.35, 0.24, 0.28, 12)
		_box(_acc_st, Vector3(0.0, 9.55, -29.0), Vector3(1.26, 0.18, 1.26), BRONZE,
			Basis.from_euler(Vector3(0.06, PI * 0.25, 0.08)))
		_box(_ember_st, Vector3(0.0, 8.15, -28.55), Vector3(0.26, 0.65, 0.26), Color("ffcf7d"))
		var apse_lamp := SpotLight3D.new()
		apse_lamp.position = Vector3(0.0, 7.4, -25.4)
		apse_lamp.light_color = Color("ffa84c")
		apse_lamp.light_energy = 2.2
		apse_lamp.spot_range = 15.0
		apse_lamp.spot_angle = 58.0
		apse_lamp.spot_attenuation = 1.5
		add_child(apse_lamp)
		apse_lamp.look_at_from_position(apse_lamp.position, Vector3(0.0, 0.0, -21.0), Vector3.UP)
		_motif_lights.append(apse_lamp)
	else:
		# S1: Suspended carved obsidian monolith with cold brushed silver collar rings
		var shard_basis := Basis.from_euler(Vector3(0.08, 0.72, 0.14))
		_box(_obs_st, Vector3(0.0, 9.35, -29.10), Vector3(1.18, 4.90, 1.18), BASALT, shard_basis)
		for ring_h in [-1.2, 0.0, 1.25]:
			_box(_met_st, Vector3(0.0, 9.35, -29.10) + shard_basis * Vector3(0, ring_h, 0),
				Vector3(1.34, 0.12, 1.34), BRONZE, shard_basis)

	_box(st, Vector3(0, 4.13, -24.17), Vector3(15.20, 0.30, 0.88), LIMESTONE)
	_box(_met_st, Vector3(0, 4.30, -24.17), Vector3(15.24, 0.08, 0.92), BRONZE)


func _build_broken_walkway(st: SurfaceTool) -> void:
	# The fractured upper aqueduct pulls in from the west without crossing the main sightline.
	var rotation_basis := Basis.from_euler(Vector3(0.075, -0.28, -0.19))
	var base := Vector3(-15.0, 8.32, 1.9)
	for bay in 4:
		var anchor := base + rotation_basis * Vector3((bay - 1.7) * 2.71, 0, 0)
		_box(st, anchor, Vector3(2.61, 0.56, 3.85), SLATE, rotation_basis)
		_box(st, anchor + rotation_basis * Vector3(0, -0.34, 0), Vector3(2.55, 0.24, 1.25), BASALT, rotation_basis)
		for side: float in [-1.0, 1.0]:
			_box(st, anchor + rotation_basis * Vector3(0, -0.03, side * 1.91),
				Vector3(2.57, 0.84, 0.32), LIMESTONE, rotation_basis)
			_box(_met_st, anchor + rotation_basis * Vector3(0, -0.45, side * 1.91),
				Vector3(2.60, 0.08, 0.36), BRONZE, rotation_basis)
			if bay < 3:
				_box(st, anchor + rotation_basis * Vector3(0.87, 0.78, side * 1.65),
					Vector3(0.40, 1.04, 0.44), BASALT, rotation_basis)
				_box(st, anchor + rotation_basis * Vector3(0, 1.32, side * 1.66),
					Vector3(2.83, 0.24, 0.50), LIMESTONE, rotation_basis)
				_box(_met_st, anchor + rotation_basis * Vector3(0, 1.46, side * 1.66),
					Vector3(2.86, 0.06, 0.54), BRONZE, rotation_basis)
	_box(st, Vector3(-8.0, 6.06, 4.75), Vector3(2.62, 0.39, 1.36), SLATE,
		Basis.from_euler(Vector3(0.23, -0.37, -0.43)))
	_box(st, Vector3(-9.73, 5.24, 5.79), Vector3(1.78, 0.38, 1.30), BASALT,
		Basis.from_euler(Vector3(-0.34, 0.44, 0.24)))


func _build_horizon(st: SurfaceTool) -> void:
	var motif: String = style_preset.get("motif", "basilica")
	var piers := [
		Vector3(-19.1, 23.8, -40.0), Vector3(-30.0, 29.5, -52.1), Vector3(-44.1, 35.0, -69.6),
		Vector3(21.7, 26.8, -47.0), Vector3(37.2, 21.4, -57.4), Vector3(52.8, 34.4, -75.8),
		Vector3(3.7, 30.2, -76.0), Vector3(-7.0, 36.2, -94.0),
	]
	for i in piers.size():
		var p: Vector3 = piers[i]
		var width := 4.10 + (i % 3) * 0.95
		var tilt_z := (0.09 if i % 2 == 0 else -0.07) if motif == "elegy" else 0.0
		var tower_basis := Basis.from_euler(Vector3(0, -0.17 + i * 0.047, tilt_z))
		_box(st, Vector3(p.x, p.y * 0.47 - 3.0, p.z), Vector3(width, p.y, width * 0.82), SLATE, tower_basis)
		_box(st, Vector3(p.x, p.y - 3.4, p.z), Vector3(width * 1.22, 0.78, width * 1.04), LIMESTONE, tower_basis)
		_box(_obs_st, Vector3(p.x, p.y * 0.52 - 2.2, p.z + width * 0.43), Vector3(width * 0.32, p.y * 0.84, 0.32), BASALT, tower_basis)
		_box(_met_st, Vector3(p.x, p.y - 2.95, p.z), Vector3(width * 1.28, 0.16, width * 1.10), BRONZE, tower_basis)
		if motif == "prism" and i % 2 == 0:
			_prism_monolith(_acc_st, Vector3(p.x, p.y - 4.2, p.z), 12.5, width * 0.34,
				tower_basis * Basis.from_euler(Vector3(0.06, 0.4, 0.14 if p.x < 0 else -0.14)))
		else:
			_box(st, Vector3(p.x, p.y - 1.25, p.z), Vector3(width * 0.52, 5.10, width * 0.58), BASALT, tower_basis)
			if motif == "elegy":
				_box(_acc_st, Vector3(p.x, p.y - 0.8, p.z), Vector3(width * 0.62, 0.28, width * 0.66), BRONZE, tower_basis)
		for inset in [-1.0, 1.0]:
			_box(st, Vector3(p.x + inset * width * 0.32, p.y * 0.54 - 1.6, p.z + width * 0.42),
				Vector3(0.32, p.y * 0.79, 0.66), LIMESTONE, tower_basis)
	for bank: float in [-1.0, 1.0]:
		var source := Color("6c8493")
		for tier in 3:
			_box(st, Vector3(bank * (29.6 + 7.1 * tier), 0.3 + 1.6 * tier, -38.5 - 10.0 * tier),
				Vector3(20.9, 7.1 + 3.9 * tier, 13.7), source.darkened(tier * 0.06),
				Basis.from_euler(Vector3(0, bank * 0.19, 0.0)))


func _prism_monolith(st: SurfaceTool, base: Vector3, height: float, radius: float, orient: Basis) -> void:
	# Faceted 6-sided oblique-sheared crystal spire for S2 Sunken Prism Catacomb
	const SIDES := 6
	var bot: Array[Vector3] = []
	var mid: Array[Vector3] = []
	var top: Array[Vector3] = []
	var apex := base + orient * Vector3(0.0, height, 0.0)
	for i in SIDES:
		var a := TAU * float(i) / SIDES + 0.26
		var r_var := 1.0 + 0.14 * sin(float(i) * 2.1)
		var d := Vector3(cos(a), 0.0, sin(a)) * radius * r_var
		bot.append(base + orient * d)
		mid.append(base + orient * (d * 0.86 + Vector3.UP * (height * 0.68)))
		var shear_y := height * (0.80 + 0.12 * cos(a - 0.6))
		top.append(base + orient * (d * 0.56 + Vector3.UP * shear_y))
	for i in SIDES:
		var j := (i + 1) % SIDES
		_quad(st, bot[i], mid[i], mid[j], bot[j], LIMESTONE)
		_quad(st, mid[i], top[i], top[j], mid[j], LIMESTONE)
		_tri(st, top[i], apex, top[j], LIMESTONE)


func _prism_shard(st: SurfaceTool, center: Vector3, length: float, radius: float, tilt_z: float) -> void:
	# Double-terminated suspended crystal teardrop / diamond shard
	var orient := Basis.from_euler(Vector3(0.08, 0.52, tilt_z))
	const SIDES := 6
	var upper_tip := center + orient * Vector3(0.0, length * 0.55, 0.0)
	var lower_tip := center + orient * Vector3(0.0, -length * 0.45, 0.0)
	var ring_a: Array[Vector3] = []
	var ring_b: Array[Vector3] = []
	for i in SIDES:
		var a := TAU * float(i) / SIDES
		var d := Vector3(cos(a), 0.0, sin(a)) * radius
		ring_a.append(center + orient * (d + Vector3.UP * (length * 0.10)))
		ring_b.append(center + orient * (d * 0.82 - Vector3.UP * (length * 0.12)))
	for i in SIDES:
		var j := (i + 1) % SIDES
		_tri(st, ring_a[i], upper_tip, ring_a[j], LIMESTONE)
		_quad(st, ring_b[i], ring_a[i], ring_a[j], ring_b[j], LIMESTONE)
		_tri(st, lower_tip, ring_b[i], ring_b[j], LIMESTONE)


func _falls() -> void:
	# Off the navigable footprint. Each falling sheet bends into its own basin lip.
	_cascade("WestOverflow", Vector3(-25.2, 0, -9.4), PI * 0.50, 4.5, 9.0)
	_cascade("EastOverflow", Vector3(24.7, 0, -6.8), -PI * 0.50, 5.6, 10.3)
	_cascade("MemorialOverflow", Vector3(9.66, 0, -30.0), 0.09, 3.15, 8.4)


func _cascade(label: String, origin: Vector3, yaw: float, width: float, height: float) -> void:
	var root := Node3D.new()
	root.name = label
	root.position = origin
	root.rotation.y = yaw
	_cascades.add_child(root)
	var trough := SurfaceTool.new()
	trough.begin(Mesh.PRIMITIVE_TRIANGLES)
	trough.set_smooth_group(-1)
	_box(trough, Vector3(0, height - 0.44, -0.26), Vector3(width + 1.05, 0.89, 3.05), BASALT)
	for side: float in [-1.0, 1.0]:
		_box(trough, Vector3(side * (width * 0.5 + 0.20), height + 0.05, -0.29),
			Vector3(0.57, 0.72, 2.94), LIMESTONE)
		_box(trough, Vector3(side * (width * 0.5 + 0.39), height * 0.43, -0.86),
			Vector3(0.77, height * 0.93, 1.32), SLATE)
	trough.generate_normals()
	# Masonry stays in place when the water vanishes.
	var housing := _install_mesh(self, label + "Stone", trough.commit(), _stone)
	housing.transform = root.transform
	var sheet := SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ACROSS := 18
	const DOWN := 30
	for row in DOWN + 1:
		var v := float(row) / DOWN
		for col in ACROSS + 1:
			var u := float(col) / ACROSS
			var wet_edge := width * (0.5 + 0.064 * v + 0.035 * sin(8.0 * v))
			var ribs := sin(u * TAU * 5.0 + v * 2.4) * 0.13 + sin(u * 31.0 - v * 5.2) * 0.07
			var travel := 1.17 * (1.0 - exp(-9.0 * v)) + v * v * 0.69
			sheet.set_uv(Vector2(u, v))
			sheet.add_vertex(Vector3((u * 2.0 - 1.0) * wet_edge, height - (height + 3.6) * v, travel + ribs))
			if row < DOWN and col < ACROSS:
				var a := row * (ACROSS + 1) + col
				var b := a + ACROSS + 1
				for k in [a, a + 1, b + 1, a, b + 1, b]:
					sheet.add_index(k)
	sheet.generate_normals()
	var water_mesh := _install_mesh(root, "FallingSheet", sheet.commit(), _fall)
	water_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _arch(st: SurfaceTool, origin: Vector3, yaw: float, half_span: float, rise: float,
		thickness: float, depth: float, stones: int) -> void:
	var rotation_basis := Basis(Vector3.UP, yaw)
	for i in stones:
		var a := PI * i / stones + 0.012
		var b := PI * (i + 1) / stones - 0.012
		var left := Vector3(cos(a) * half_span, sin(a) * rise, 0)
		var right := Vector3(cos(b) * half_span, sin(b) * rise, 0)
		var outside_left := left + Vector3(cos(a), sin(a), 0) * thickness
		var outside_right := right + Vector3(cos(b), sin(b), 0) * thickness
		var rim: Array[Vector3] = [left, right, outside_right, outside_left]
		var depth_axis := rotation_basis.z * depth * 0.5
		var face: Array[Vector3] = []
		for corner in rim:
			face.append(origin + rotation_basis * corner)
		var tint := LIMESTONE.lerp(SLATE, 0.14 + 0.46 * (0.5 + 0.5 * sin(float(i) * 2.03)))
		_quad(st, face[0] + depth_axis, face[1] + depth_axis, face[2] + depth_axis, face[3] + depth_axis, tint)
		_quad(st, face[3] - depth_axis, face[2] - depth_axis, face[1] - depth_axis, face[0] - depth_axis, tint)
		for j in 4:
			var k := (j + 1) % 4
			_quad(st, face[j] - depth_axis, face[k] - depth_axis, face[k] + depth_axis, face[j] + depth_axis, tint.darkened(0.12))


func _box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color, orientation := Basis.IDENTITY) -> void:
	var half := size * 0.5
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var normal := Vector3.ZERO
			var across := Vector3.ZERO
			var lift := Vector3.ZERO
			normal[axis] = side * half[axis]
			across[(axis + 1) % 3] = side * half[(axis + 1) % 3]
			lift[(axis + 2) % 3] = half[(axis + 2) % 3]
			var face := center + orientation * normal
			across = orientation * across
			lift = orientation * lift
			_quad(st, face - across - lift, face - across + lift, face + across + lift, face + across - lift, color)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	var color := tint.srgb_to_linear()
	var pts := [a, b, c, a, c, d]
	var uvs := [
		Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0),
		Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0),
	]
	for idx in 6:
		st.set_color(color)
		st.set_uv(uvs[idx])
		st.add_vertex(pts[idx])


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var color := tint.srgb_to_linear()
	var pts := [a, b, c]
	var uvs := [Vector2(0.0, 0.0), Vector2(0.5, 1.0), Vector2(1.0, 0.0)]
	for idx in 3:
		st.set_color(color)
		st.set_uv(uvs[idx])
		st.add_vertex(pts[idx])


func _install_mesh(parent: Node3D, label: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.name = label
	visual.mesh = mesh
	visual.material_override = material
	parent.add_child(visual)
	return visual
