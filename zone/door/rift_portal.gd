class_name RiftPortal
extends Node3D
## Ground-torn Subconscious Rift portal (Hades Chaos gate) and Rift Sanctuary altar.
## Built in Ultra-1 visual grammar: dry matte chiseled stone plinth, recessed mirror-obsidian
## basin, brushed metal inlay hairlines, radial stone fractures, and sharp faceted obsidian /
## amethyst crystal clusters using the production obsidian_crystal shader.

signal entered(portal: RiftPortal, cost_dealt: float)
signal entry_rejected(portal: RiftPortal, reason: String)

const ENTRY_HP_COST := 20.0
const MIN_REQUIRED_HP := 20.0
const INTERACT_DISTANCE := 3.8
const REJECT_MESSAGE := "生命不足，无法承受裂隙撕裂"
const COMBAT_LOCKED_MESSAGE := "需先清除房间内全部敌人"
const RIFT_ICON: Texture2D = preload("res://assets/ui/boons/rift.svg")
const OBSIDIAN_SHADER: Shader = preload("res://assets/materials/obsidian_crystal.gdshader")
const VEIL_SHADER: Shader = preload("res://assets/shaders/obsidian_astrolabe_veil.gdshader")
const UNLOCK_PRISM_SHADER: Shader = preload("res://assets/materials/orb_spawn_prism.gdshader")

const STONE_COLOR := Color("9f9585")
const STONE_DARK := Color("59534c")
const BRUSHED_METAL := Color("bba478")
const AMETHYST_GLINT := Color("c8aef8")
const AMETHYST_EMBER := Color("8d5be0")
const GOLD_GLINT := Color("e8cf90")
const REJECT_GLINT := Color("ff7888")
const REJECT_EMBER := Color("d9324b")
const LOCKED_SILVER := Color("9d96a8")
const LOCKED_VIOLET := Color("a89ec0")
const LOCKED_EMBER := Color("352f42")

@export var altar_mode := false
@export var interact_radius := INTERACT_DISTANCE
@export var free_entry := false

var consumed := false
var combat_locked := false
var _age := 0.0
var _sigil: Sprite3D
var _title_label: Label3D
var _status_label: Label3D
var _orbit_node: Node3D
var _astrolabe_halo: Node3D
var _floating_shards: Array[MeshInstance3D] = []
var _floating_bases: Array[float] = []
var _core_monolith: MeshInstance3D
var _light: OmniLight3D
var _amethyst_mat: ShaderMaterial
var _veil_mat: ShaderMaterial
var _metal_mat: StandardMaterial3D
var _fissure_mat: StandardMaterial3D
var _unlock_beam: MeshInstance3D
var _unlock_beam_mat: ShaderMaterial
var _unlock_ring: MeshInstance3D
var _unlock_ring_mat: ShaderMaterial
var _unlock_audio: AudioStreamPlayer3D
var _unlock_pulse := 0.0
var unlock_awakening_count := 0
var _last_hp_ok := true


static func can_player_enter(player: Node, ignore_hp_cost := false) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var h: Health = player.get("health") as Health
	if h == null or h.is_dead():
		return false
	if ignore_hp_cost:
		return true
	return h.health > MIN_REQUIRED_HP


func set_free_entry(enabled: bool) -> void:
	if free_entry == enabled:
		return
	free_entry = enabled
	_refresh_labels(true if free_entry else _last_hp_ok)


func set_combat_locked(locked: bool) -> void:
	var was_locked := combat_locked
	var next := locked and not altar_mode
	if combat_locked == next:
		return
	combat_locked = next
	_refresh_labels(true if free_entry else _last_hp_ok)
	if was_locked and not combat_locked and not consumed and not altar_mode and is_inside_tree():
		_play_unlock_awakening()


static func build_crystal_spire_mesh(radius: float, height: float, sides := 6, tip_ratio := 0.34) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shoulder_y := height * (1.0 - tip_ratio)
	var top_r := radius * 0.72
	var base_ring: Array[Vector3] = []
	var shoulder_ring: Array[Vector3] = []
	for i in sides:
		var ang := float(i) * (TAU / float(sides))
		# Slight deterministic radial irregularity gives organic mineral facets.
		var r_var := 1.0 + (0.12 if i % 2 == 0 else -0.08)
		base_ring.append(Vector3(cos(ang) * radius * r_var, 0.0, sin(ang) * radius * r_var))
		shoulder_ring.append(Vector3(cos(ang) * top_r * r_var, shoulder_y, sin(ang) * top_r * r_var))
	var apex := Vector3(radius * 0.08, height, -radius * 0.05)
	var bottom_center := Vector3.ZERO

	for i in sides:
		var nxt := (i + 1) % sides
		var b0 := base_ring[i]
		var b1 := base_ring[nxt]
		var s0 := shoulder_ring[i]
		var s1 := shoulder_ring[nxt]
		# Side shaft facet (two triangles per flat side)
		st.add_vertex(b0)
		st.add_vertex(s0)
		st.add_vertex(s1)
		st.add_vertex(b0)
		st.add_vertex(s1)
		st.add_vertex(b1)
		# Pyramidal tip facet
		st.add_vertex(s0)
		st.add_vertex(apex)
		st.add_vertex(s1)
		# Bottom cap
		st.add_vertex(bottom_center)
		st.add_vertex(b1)
		st.add_vertex(b0)
	st.generate_normals()
	return st.commit()


static func build_bipyramid_crystal_mesh(radius: float, half_height: float, sides := 6) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: Array[Vector3] = []
	for i in sides:
		var ang := float(i) * (TAU / float(sides))
		var r_var := 1.0 + (0.14 if i % 2 == 0 else -0.09)
		ring.append(Vector3(cos(ang) * radius * r_var, 0.0, sin(ang) * radius * r_var))
	var top := Vector3(0.0, half_height, 0.0)
	var bot := Vector3(0.0, -half_height * 0.85, 0.0)
	for i in sides:
		var nxt := (i + 1) % sides
		var p0 := ring[i]
		var p1 := ring[nxt]
		st.add_vertex(p0)
		st.add_vertex(top)
		st.add_vertex(p1)
		st.add_vertex(p1)
		st.add_vertex(bot)
		st.add_vertex(p0)
	st.generate_normals()
	return st.commit()


func _ready() -> void:
	_build_visuals()
	_refresh_labels(true)


func _process(delta: float) -> void:
	_age += delta
	var locked_dormant := combat_locked and not altar_mode and not consumed
	if _unlock_pulse > 0.0:
		_unlock_pulse = maxf(0.0, _unlock_pulse - delta / 1.6)
	var unlock_ease := _unlock_pulse * _unlock_pulse
	var motion_scale := 0.35 if locked_dormant else (1.0 + 2.4 * unlock_ease)
	if is_instance_valid(_orbit_node):
		_orbit_node.rotation.y += delta * (0.28 if altar_mode else 0.42) * motion_scale
	if is_instance_valid(_astrolabe_halo):
		_astrolabe_halo.rotation.y -= delta * (0.34 if altar_mode else 0.54) * motion_scale
	if is_instance_valid(_core_monolith):
		_core_monolith.rotation.y -= delta * 0.36 * motion_scale
		_core_monolith.position.y = (1.18 if altar_mode else 0.86) + sin(_age * 1.9) * (0.03 if locked_dormant else 0.07) + 0.16 * unlock_ease
	if is_instance_valid(_sigil):
		_sigil.position.y = (2.08 if altar_mode else 1.70) + sin(_age * 2.1) * (0.03 if locked_dormant else 0.06)
	for i in _floating_shards.size():
		var shard := _floating_shards[i]
		if not is_instance_valid(shard):
			continue
		var phase := float(i) * 0.85 + _age * 1.25
		shard.position.y = _floating_bases[i] + sin(phase) * (0.04 if locked_dormant else 0.09) + 0.12 * unlock_ease
		shard.rotation.y += delta * 0.48 * motion_scale
	if is_instance_valid(_light):
		var base_energy := 0.35 if consumed else (0.42 if locked_dormant else 1.28)
		_light.light_energy = base_energy + sin(_age * 2.2) * (0.06 if locked_dormant else 0.15) + 1.45 * unlock_ease
		_light.omni_range = (5.4 if (consumed or locked_dormant) else 7.4) + 3.2 * unlock_ease
	if is_instance_valid(_unlock_beam) and _unlock_beam_mat != null:
		var show_beam := _unlock_pulse > 0.01 and not consumed and not locked_dormant
		_unlock_beam.visible = show_beam
		if show_beam:
			var prog := clampf(1.0 - _unlock_pulse, 0.0, 1.0)
			_unlock_beam.scale = Vector3(1.0 + 0.20 * prog, 0.65 + 0.55 * prog, 1.0 + 0.20 * prog)
			_unlock_beam_mat.set_shader_parameter("progress", prog)
			_unlock_beam_mat.set_shader_parameter("opacity", 0.92 * unlock_ease)
	if is_instance_valid(_unlock_ring) and _unlock_ring_mat != null:
		var show_ring := _unlock_pulse > 0.01 and not consumed and not locked_dormant
		_unlock_ring.visible = show_ring
		if show_ring:
			var prog := clampf(1.0 - _unlock_pulse, 0.0, 1.0)
			_unlock_ring_mat.set_shader_parameter("progress", prog)
			_unlock_ring_mat.set_shader_parameter("opacity", 0.95)


func can_enter(player: Node) -> bool:
	if consumed or (combat_locked and not altar_mode):
		return false
	if altar_mode:
		return player != null and is_instance_valid(player)
	return can_player_enter(player, free_entry)


func is_in_range(player: Node3D) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var delta_v := player.global_position - global_position
	var flat_dist := Vector2(delta_v.x, delta_v.z).length()
	return flat_dist <= interact_radius and absf(delta_v.y) <= 2.6


func refresh_for_player(player: Node) -> void:
	if altar_mode:
		_refresh_labels(true)
		return
	var ok := can_player_enter(player, free_entry)
	if ok != _last_hp_ok:
		_last_hp_ok = ok
		_refresh_labels(ok)


func prompt_text_for(player: Node) -> String:
	if consumed:
		return "裂隙已归寂" if not altar_mode else "契约已立 · 请穿过归返单门"
	if altar_mode:
		return "按 F 开启潜意识裂隙 · 3 选 1 混沌契约"
	if combat_locked:
		return "裂隙封印中 · 清除全部敌人后开启"
	if free_entry and can_player_enter(player, true):
		return "按 F 免费踏入潜意识裂隙（静默沙漏庇护）"
	if can_player_enter(player, false):
		return "按 F 消耗 20 真血踏入潜意识裂隙"
	return "%s（当前生命需 > 20）" % REJECT_MESSAGE


## Enforces the hard >20 true-HP safety gate unless `free_entry` (Silent Hourglass) is active.
## Deducts fixed 20 true HP (leaving >= 1 HP) bypassing shields, absorbers, and damage-taken multipliers.
func try_enter(player: Node) -> Dictionary:
	if consumed:
		return {"ok": false, "reason": "consumed", "message": ""}
	if combat_locked and not altar_mode:
		_refresh_labels(true if free_entry else _last_hp_ok)
		entry_rejected.emit(self, COMBAT_LOCKED_MESSAGE)
		return {
			"ok": false,
			"reason": "combat_locked",
			"message": COMBAT_LOCKED_MESSAGE,
			"dealt": 0.0,
		}
	if altar_mode:
		consumed = true
		_refresh_labels(true)
		entered.emit(self, 0.0)
		return {"ok": true, "dealt": 0.0}
	if player == null or not is_instance_valid(player):
		return {"ok": false, "reason": "no_player", "message": REJECT_MESSAGE}
	var h: Health = player.get("health") as Health
	if h == null or h.is_dead():
		return {"ok": false, "reason": "dead", "message": REJECT_MESSAGE}
	var hp_before := h.health
	if free_entry:
		consumed = true
		_refresh_labels(true)
		entered.emit(self, 0.0)
		return {
			"ok": true,
			"reason": "",
			"message": "",
			"hp_before": hp_before,
			"hp_after": h.health,
			"dealt": 0.0,
			"free_entry": true,
		}
	if hp_before <= MIN_REQUIRED_HP:
		_last_hp_ok = false
		_refresh_labels(false)
		entry_rejected.emit(self, REJECT_MESSAGE)
		return {
			"ok": false,
			"reason": "insufficient_hp",
			"message": REJECT_MESSAGE,
			"hp_before": hp_before,
			"hp_after": h.health,
			"dealt": 0.0,
		}
	var dealt := h.apply_rift_cost(ENTRY_HP_COST, 1.0)
	consumed = true
	_refresh_labels(true)
	entered.emit(self, dealt)
	return {
		"ok": true,
		"reason": "",
		"message": "",
		"hp_before": hp_before,
		"hp_after": h.health,
		"dealt": dealt,
	}


func mark_consumed(value := true) -> void:
	consumed = value
	_refresh_labels(_last_hp_ok)


func _make_obsidian_shader_mat(tint: Color, glint: Color, ember: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = OBSIDIAN_SHADER
	mat.set_shader_parameter("obsidian_tint", tint)
	mat.set_shader_parameter("glint_color", glint)
	mat.set_shader_parameter("ember_tint", ember)
	return mat


func _build_visuals() -> void:
	# 1. Dry matte chiseled stone material matching Ultra-1 sanctuary travertine.
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = STONE_COLOR
	stone_mat.roughness = 0.92
	stone_mat.metallic = 0.02

	var dark_stone_mat := StandardMaterial3D.new()
	dark_stone_mat.albedo_color = STONE_DARK
	dark_stone_mat.roughness = 0.88
	dark_stone_mat.metallic = 0.05

	# 2. Brushed antique metal hairline inlay (no neon glow).
	_metal_mat = StandardMaterial3D.new()
	_metal_mat.albedo_color = BRUSHED_METAL
	_metal_mat.metallic = 0.88
	_metal_mat.roughness = 0.28

	# 3. Real Ultra-1 faceted obsidian & amethyst crystal ShaderMaterials.
	var obsidian_mat := _make_obsidian_shader_mat(
		Color(0.010, 0.010, 0.018, 1.0),
		Color(0.84, 0.88, 1.0, 1.0),
		Color(0.68, 0.46, 0.94, 1.0)
	)
	_amethyst_mat = _make_obsidian_shader_mat(
		Color(0.036, 0.014, 0.068, 1.0),
		AMETHYST_GLINT,
		AMETHYST_EMBER
	)
	_fissure_mat = StandardMaterial3D.new()
	_fissure_mat.albedo_color = Color("190e29")
	_fissure_mat.roughness = 0.16
	_fissure_mat.metallic = 0.45
	_fissure_mat.emission_enabled = true
	_fissure_mat.emission = Color("6b3dc4")
	_fissure_mat.emission_energy_multiplier = 0.72

	var scale_r := 1.18 if altar_mode else 1.0

	# --- STEPPED OCTAGONAL CHISELED STONE BASE ---
	var outer_stone := MeshInstance3D.new()
	outer_stone.name = "ChiseledStonePlinth"
	var plinth_mesh := CylinderMesh.new()
	plinth_mesh.top_radius = 1.62 * scale_r
	plinth_mesh.bottom_radius = 1.82 * scale_r
	plinth_mesh.height = 0.10
	plinth_mesh.radial_segments = 8
	outer_stone.mesh = plinth_mesh
	outer_stone.material_override = stone_mat
	outer_stone.position = Vector3(0.0, 0.05, 0.0)
	add_child(outer_stone)

	# 8 fractured chiseled stone slabs wedged around the rim (organic broken floor).
	for i in 8:
		var ang := float(i) * (TAU / 8.0) + 0.18
		var slab := MeshInstance3D.new()
		slab.name = "FracturedStoneSlab_%d" % i
		var box := BoxMesh.new()
		box.size = Vector3(0.68 * scale_r, 0.09, 0.46 * scale_r)
		slab.mesh = box
		slab.material_override = stone_mat if i % 2 == 0 else dark_stone_mat
		var r_dist := 1.48 * scale_r
		slab.position = Vector3(cos(ang) * r_dist, 0.08 + float(i % 2) * 0.025, sin(ang) * r_dist)
		slab.rotation = Vector3(deg_to_rad(5.0 if i % 2 == 0 else -4.0), -ang, deg_to_rad(6.0 if i % 3 == 0 else -5.0))
		add_child(slab)

	# --- RECESSED MIRROR-OBSIDIAN OCTAGONAL BASIN ---
	var basin := MeshInstance3D.new()
	basin.name = "ObsidianMirrorBasin"
	var basin_mesh := CylinderMesh.new()
	basin_mesh.top_radius = 1.18 * scale_r
	basin_mesh.bottom_radius = 1.24 * scale_r
	basin_mesh.height = 0.12
	basin_mesh.radial_segments = 8
	basin.mesh = basin_mesh
	basin.material_override = obsidian_mat
	basin.position = Vector3(0.0, 0.065, 0.0)
	add_child(basin)

	# Harmonized horizontal Obsidian Astrolabe abyssal parallax void mirror inset into the basin.
	_veil_mat = ShaderMaterial.new()
	_veil_mat.shader = VEIL_SHADER
	_veil_mat.set_shader_parameter("accent_color", AMETHYST_EMBER)
	_veil_mat.set_shader_parameter("rim_color", AMETHYST_GLINT)
	_veil_mat.set_shader_parameter("void_color", Color(0.012, 0.006, 0.024, 1.0))
	_veil_mat.set_shader_parameter("locked_amount", 0.0)
	_veil_mat.set_shader_parameter("selected_boost", 0.15 if altar_mode else 0.0)
	_veil_mat.set_shader_parameter("time_offset", 2.3)
	var rift_veil := MeshInstance3D.new()
	rift_veil.name = "RiftAstrolabeVeil"
	var veil_q := QuadMesh.new()
	veil_q.size = Vector2(2.26 * scale_r, 2.26 * scale_r)
	rift_veil.mesh = veil_q
	rift_veil.material_override = _veil_mat
	rift_veil.position = Vector3(0.0, 0.132, 0.0)
	rift_veil.rotation.x = -PI * 0.5
	rift_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rift_veil)

	# Low-profile canted octagonal obsidian astrolabe halo tying RiftPortal into Scheme B grammar
	# while preserving a distinct horizontal floor-tear silhouette vs standing exit doors.
	_astrolabe_halo = Node3D.new()
	_astrolabe_halo.name = "RiftAstrolabeHalo"
	_astrolabe_halo.position = Vector3(0.0, 0.92 if altar_mode else 0.70, 0.0)
	_astrolabe_halo.rotation = Vector3(deg_to_rad(18.0), 0.0, deg_to_rad(-12.0))
	add_child(_astrolabe_halo)
	var halo_st := SurfaceTool.new()
	halo_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var halo_r := 0.86 * scale_r
	var seg_len := 0.52 * scale_r
	for i in 8:
		var a := float(i) * (TAU / 8.0)
		var xf := Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * halo_r, 0.0, sin(a) * halo_r))
		ObsidianAstrolabePortal._append_box(halo_st, xf, Vector3(0.055, 0.042, seg_len))
	halo_st.generate_normals()
	var halo_mi := MeshInstance3D.new()
	halo_mi.name = "HaloBatchedMesh"
	halo_mi.mesh = halo_st.commit()
	halo_mi.material_override = _amethyst_mat
	halo_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_astrolabe_halo.add_child(halo_mi)

	# Inner stepped brushed-metal octagonal hairline inlay (8 crisp straight bars, never a smooth torus).
	for i in 8:
		var ang := float(i) * (TAU / 8.0)
		var bar := MeshInstance3D.new()
		bar.name = "MetalInlay_%d" % i
		var bar_mesh := BoxMesh.new()
		bar_mesh.size = Vector3(0.045, 0.032, 0.96 * scale_r)
		bar.mesh = bar_mesh
		bar.material_override = _metal_mat
		var r_in := 1.19 * scale_r
		bar.position = Vector3(cos(ang) * r_in, 0.128, sin(ang) * r_in)
		bar.rotation.y = -ang
		add_child(bar)

	# --- RADIAL BRITTLE STONE FRACTURE SEAMS ACROSS FLOOR ---
	for i in 8:
		var ang := float(i) * (TAU / 8.0) + 0.39
		var seam := MeshInstance3D.new()
		seam.name = "FloorFractureSeam_%d" % i
		var len_s := (1.15 + float(i % 3) * 0.35) * scale_r
		var seam_mesh := BoxMesh.new()
		seam_mesh.size = Vector3(0.045 if i % 2 == 0 else 0.028, 0.018, len_s)
		seam.mesh = seam_mesh
		seam.material_override = _fissure_mat
		var r_mid := (1.52 + len_s * 0.42) * scale_r
		seam.position = Vector3(cos(ang) * r_mid, 0.012, sin(ang) * r_mid)
		seam.rotation.y = -ang + PI * 0.5
		seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(seam)

	# --- SHARP FACETED CRYSTAL CLUSTERS (4 asymmetrical mineral clusters around the tear) ---
	var spire_tall := build_crystal_spire_mesh(0.17 * scale_r, 1.02 * scale_r, 6, 0.34)
	var spire_mid := build_crystal_spire_mesh(0.13 * scale_r, 0.68 * scale_r, 5, 0.36)
	var spire_small := build_crystal_spire_mesh(0.095 * scale_r, 0.44 * scale_r, 5, 0.40)

	var cluster_angles: Array[float] = [0.42, 1.98, 3.55, 5.12]
	if altar_mode:
		cluster_angles = [0.35, 1.40, 2.45, 3.50, 4.55, 5.60]
	for c_idx in cluster_angles.size():
		var base_ang := cluster_angles[c_idx]
		var c_root := Node3D.new()
		c_root.name = "CrystalCluster_%d" % c_idx
		var dist := 1.30 * scale_r
		c_root.position = Vector3(cos(base_ang) * dist, 0.08, sin(base_ang) * dist)
		c_root.rotation.y = -base_ang + PI * 0.5
		add_child(c_root)

		# Primary tall spire angled slightly outward.
		var main_c := MeshInstance3D.new()
		main_c.mesh = spire_tall
		main_c.material_override = obsidian_mat if c_idx % 2 == 0 else _amethyst_mat
		main_c.rotation = Vector3(deg_to_rad(18.0), float(c_idx) * 0.7, deg_to_rad(8.0 if c_idx % 2 == 0 else -9.0))
		c_root.add_child(main_c)

		# Flanking secondary crystal spike.
		var side_a := MeshInstance3D.new()
		side_a.mesh = spire_mid
		side_a.material_override = _amethyst_mat if c_idx % 2 == 0 else obsidian_mat
		side_a.position = Vector3(0.22 * scale_r, -0.02, 0.08)
		side_a.rotation = Vector3(deg_to_rad(28.0), 0.6, deg_to_rad(-24.0))
		c_root.add_child(side_a)

		# Low tertiary crystal splinter.
		var side_b := MeshInstance3D.new()
		side_b.mesh = spire_small
		side_b.material_override = obsidian_mat
		side_b.position = Vector3(-0.19 * scale_r, -0.03, 0.12)
		side_b.rotation = Vector3(deg_to_rad(34.0), -0.8, deg_to_rad(26.0))
		c_root.add_child(side_b)

	# --- CENTRAL FLOATING FACETED CRYSTAL MONOLITH ---
	_core_monolith = MeshInstance3D.new()
	_core_monolith.name = "CoreCrystalMonolith"
	_core_monolith.mesh = build_bipyramid_crystal_mesh(0.26 if altar_mode else 0.21, 0.62 if altar_mode else 0.46, 6)
	_core_monolith.material_override = _amethyst_mat
	_core_monolith.position = Vector3(0.0, 1.18 if altar_mode else 0.86, 0.0)
	add_child(_core_monolith)

	# --- ORBITING LEVITATING CRYSTAL SPLINTERS ---
	_orbit_node = Node3D.new()
	_orbit_node.name = "CrystalShardOrbit"
	add_child(_orbit_node)
	var splinter_mesh := build_bipyramid_crystal_mesh(0.065, 0.17, 5)
	var shard_count := 10 if altar_mode else 8
	for i in shard_count:
		var shard := MeshInstance3D.new()
		shard.name = "FloatingCrystal_%d" % i
		shard.mesh = splinter_mesh
		shard.material_override = obsidian_mat if i % 2 == 0 else _amethyst_mat
		var ang := float(i) * (TAU / float(shard_count))
		var r_orb := (0.92 + float(i % 3) * 0.24) * scale_r
		var base_y := (0.68 if altar_mode else 0.54) + float(i % 3) * 0.24
		shard.position = Vector3(cos(ang) * r_orb, base_y, sin(ang) * r_orb)
		shard.rotation = Vector3(deg_to_rad(22.0 if i % 2 == 0 else -18.0), ang, deg_to_rad(15.0))
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_orbit_node.add_child(shard)
		_floating_shards.append(shard)
		_floating_bases.append(base_y)

	# --- FLOATING SIGIL & ULTRA-1 EDITORIAL 3D LABELS ---
	_sigil = Sprite3D.new()
	_sigil.name = "RiftSigil"
	_sigil.texture = RIFT_ICON
	_sigil.pixel_size = 0.0068
	_sigil.modulate = AMETHYST_GLINT
	_sigil.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sigil.position = Vector3(0.0, 2.08 if altar_mode else 1.70, 0.0)
	add_child(_sigil)

	_title_label = Label3D.new()
	_title_label.name = "RiftTitle"
	_title_label.font_size = 36
	_title_label.pixel_size = 0.0046
	_title_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_title_label.outline_size = 11
	_title_label.outline_modulate = Color(0.05, 0.05, 0.07, 0.96)
	_title_label.position = Vector3(0.0, 2.76 if altar_mode else 2.48, 0.0)
	add_child(_title_label)

	_status_label = Label3D.new()
	_status_label.name = "RiftStatus"
	_status_label.font_size = 28
	_status_label.pixel_size = 0.0042
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.outline_size = 10
	_status_label.outline_modulate = Color(0.05, 0.05, 0.07, 0.96)
	_status_label.position = Vector3(0.0, 2.46 if altar_mode else 2.20, 0.0)
	add_child(_status_label)

	_light = OmniLight3D.new()
	_light.name = "RiftCrystalLight"
	_light.light_color = Color("b99ef2")
	_light.light_energy = 1.28
	_light.omni_range = 7.4
	_light.position = Vector3(0.0, 1.15, 0.0)
	add_child(_light)

	# --- UNLOCK AWAKENING BEACON (shader-driven faceted crystal prism + octagonal floor sigil) ---
	_unlock_beam_mat = ShaderMaterial.new()
	_unlock_beam_mat.shader = UNLOCK_PRISM_SHADER
	_unlock_beam_mat.set_shader_parameter("mode", 1)
	_unlock_beam_mat.set_shader_parameter("accent_color", AMETHYST_EMBER)
	_unlock_beam_mat.set_shader_parameter("rim_color", GOLD_GLINT)
	_unlock_beam_mat.set_shader_parameter("progress", 0.0)
	_unlock_beam_mat.set_shader_parameter("opacity", 0.0)
	_unlock_beam = MeshInstance3D.new()
	_unlock_beam.name = "RiftUnlockBeam"
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.42 * scale_r
	beam_mesh.bottom_radius = 0.92 * scale_r
	beam_mesh.height = 4.6
	beam_mesh.radial_segments = 8
	beam_mesh.rings = 1
	beam_mesh.cap_top = false
	beam_mesh.cap_bottom = false
	_unlock_beam.mesh = beam_mesh
	_unlock_beam.material_override = _unlock_beam_mat
	_unlock_beam.position = Vector3(0.0, 2.35, 0.0)
	_unlock_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_unlock_beam.visible = false
	add_child(_unlock_beam)

	_unlock_ring_mat = ShaderMaterial.new()
	_unlock_ring_mat.shader = UNLOCK_PRISM_SHADER
	_unlock_ring_mat.set_shader_parameter("mode", 0)
	_unlock_ring_mat.set_shader_parameter("accent_color", AMETHYST_GLINT)
	_unlock_ring_mat.set_shader_parameter("rim_color", GOLD_GLINT)
	_unlock_ring_mat.set_shader_parameter("progress", 0.0)
	_unlock_ring_mat.set_shader_parameter("opacity", 0.0)
	_unlock_ring = MeshInstance3D.new()
	_unlock_ring.name = "RiftUnlockRing"
	var ring_mesh := QuadMesh.new()
	ring_mesh.size = Vector2(5.4 * scale_r, 5.4 * scale_r)
	_unlock_ring.mesh = ring_mesh
	_unlock_ring.material_override = _unlock_ring_mat
	_unlock_ring.position = Vector3(0.0, 0.145, 0.0)
	_unlock_ring.rotation.x = -PI * 0.5
	_unlock_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_unlock_ring.visible = false
	add_child(_unlock_ring)


func _play_unlock_awakening() -> void:
	unlock_awakening_count += 1
	_unlock_pulse = 1.0
	if is_instance_valid(_unlock_beam):
		_unlock_beam.visible = true
	if is_instance_valid(_unlock_ring):
		_unlock_ring.visible = true
	if DisplayServer.get_name() == "headless":
		return
	if not is_instance_valid(_unlock_audio):
		_unlock_audio = AudioStreamPlayer3D.new()
		_unlock_audio.name = "RiftUnlockChime"
		_unlock_audio.stream = _build_unlock_chime_wav()
		_unlock_audio.volume_db = -9.5
		_unlock_audio.max_distance = 36.0
		_unlock_audio.unit_size = 6.0
		add_child(_unlock_audio)
	_unlock_audio.play()


static func _build_unlock_chime_wav() -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 0.72
	var frame_count := int(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(frame_count * 2)
	for i in frame_count:
		var t := float(i) / float(sample_rate)
		var env := minf(t / 0.025, 1.0) * exp(-t * 4.4)
		# Restrained astrolabe crystal fifth + octave shimmer (zero global RNG).
		var s := sin(TAU * 392.0 * t) * 0.42 \
			+ sin(TAU * 587.33 * t) * 0.34 \
			+ sin(TAU * 1174.66 * t) * 0.16 * exp(-t * 3.0)
		var pcm := clampi(int(round(s * env * 22000.0)), -32767, 32767)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = data
	return wav


func _refresh_labels(hp_ok: bool) -> void:
	if not is_instance_valid(_title_label) or not is_instance_valid(_status_label):
		return
	if altar_mode:
		_title_label.text = "潜意识碎镜 · 混沌契约"
		_title_label.modulate = GOLD_GLINT if not consumed else Color("8b8399")
		_status_label.text = "契约已立 · 归返主线单门已开启" if consumed else "按 F 开启裂隙 3 选 1 混沌契约"
		_status_label.modulate = AMETHYST_GLINT if not consumed else Color("8b8399")
		if is_instance_valid(_amethyst_mat):
			_amethyst_mat.set_shader_parameter("glint_color", GOLD_GLINT if not consumed else Color("776f82"))
			_amethyst_mat.set_shader_parameter("ember_tint", AMETHYST_EMBER if not consumed else Color("3c3645"))
		return
	_title_label.text = "潜意识裂隙 · 混沌试炼"
	if consumed:
		_title_label.modulate = Color("8c8794")
		_status_label.text = "裂隙已归寂"
		_status_label.modulate = Color("8c8794")
	elif combat_locked:
		_title_label.modulate = LOCKED_SILVER
		_status_label.text = "封印中 · 清除全部敌人后开启"
		_status_label.modulate = LOCKED_VIOLET
	elif hp_ok:
		_title_label.modulate = Color("ebe4f7")
		_status_label.text = "按 F 免费踏入裂隙 · 静默沙漏庇护" if free_entry else "按 F 消耗 20 真血踏入裂隙"
		_status_label.modulate = GOLD_GLINT
	else:
		_title_label.modulate = REJECT_GLINT
		_status_label.text = "%s（需 >20 HP）" % REJECT_MESSAGE
		_status_label.modulate = REJECT_GLINT
	if is_instance_valid(_amethyst_mat):
		if consumed:
			_amethyst_mat.set_shader_parameter("glint_color", Color("6b6675"))
			_amethyst_mat.set_shader_parameter("ember_tint", Color("2d2936"))
		elif combat_locked:
			_amethyst_mat.set_shader_parameter("glint_color", Color("767085"))
			_amethyst_mat.set_shader_parameter("ember_tint", LOCKED_EMBER)
		elif hp_ok:
			_amethyst_mat.set_shader_parameter("glint_color", AMETHYST_GLINT)
			_amethyst_mat.set_shader_parameter("ember_tint", AMETHYST_EMBER)
		else:
			_amethyst_mat.set_shader_parameter("glint_color", REJECT_GLINT)
			_amethyst_mat.set_shader_parameter("ember_tint", REJECT_EMBER)
	if is_instance_valid(_fissure_mat):
		_fissure_mat.emission = Color("4b3575") if combat_locked else (Color("6b3dc4") if hp_ok else Color("b52b42"))
		_fissure_mat.emission_energy_multiplier = 0.25 if consumed else (0.28 if combat_locked else (0.72 if hp_ok else 0.95))
	if is_instance_valid(_sigil):
		_sigil.modulate = Color("8a819e") if (consumed or combat_locked) else (AMETHYST_GLINT if hp_ok else REJECT_GLINT)
	if is_instance_valid(_veil_mat):
		_veil_mat.set_shader_parameter("locked_amount", 1.0 if consumed else (0.85 if combat_locked else 0.0))
		_veil_mat.set_shader_parameter("accent_color", Color("4b3575") if combat_locked else (AMETHYST_EMBER if hp_ok else REJECT_EMBER))
		_veil_mat.set_shader_parameter("rim_color", Color("8a819e") if combat_locked else (AMETHYST_GLINT if hp_ok else REJECT_GLINT))
	if is_instance_valid(_light):
		_light.light_color = Color("7d6fa3") if combat_locked else (Color("b99ef2") if hp_ok else Color("e0536a"))
