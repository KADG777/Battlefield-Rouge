class_name ObsidianAstrolabePortal
extends Node3D
## Production Scheme B: Suspended Obsidian Astrolabe Rift portal.
## Built in Ultra-1 carved monument stone + faceted obsidian crystal grammar with
## aggressive ArrayMesh batching (<= 9 MeshInstance3D per door) and smooth state
## transitions between LOCKED (aligned rings + closed basalt iris), UNLOCKED
## (counter-rotating stone/obsidian rings + parallax void mirror), and SELECTED.

enum PortalState {
	LOCKED = 0,
	UNLOCKED = 1,
	SELECTED = 2,
}

enum Preset {
	COMBAT_DOOR = 0,
	HUB_THRESHOLD = 1,
}

const OBSIDIAN_SHADER: Shader = preload("res://assets/materials/obsidian_crystal.gdshader")
const VEIL_SHADER: Shader = preload("res://assets/shaders/obsidian_astrolabe_veil.gdshader")

## Clear half-width of the COMBAT_DOOR footprint (diameter 4.48m -> 1.12m gap at 5.6m 3-door spacing).
const COMBAT_FOOTPRINT_RADIUS := 2.24
const COLLIDER_HALF_DEPTH := 0.32

class _MeshPack extends RefCounted:
	var data: Dictionary
	func _init(d: Dictionary) -> void:
		data = d


# WeakRef mesh cache keyed by preset so sibling doors share GPU vertex buffers without exit leaks.
static var _mesh_cache: Dictionary = {}

@export var preset: Preset = Preset.COMBAT_DOOR
@export var realm_id := "sloth"
@export var accent_color := Color("cbb37a")

var state: PortalState = PortalState.UNLOCKED
var _lock_blend := 0.0
var _select_blend := 0.0
var _focused := false
var _focus_blend := 0.0
var _age := 0.0
var _phase_offset := 0.0

var _outer_ring: Node3D
var _inner_ring: Node3D
var _stabilizers: Node3D
var _iris_lock: MeshInstance3D
var _veil_node: MeshInstance3D
var _light: OmniLight3D

var _obsidian_mat: ShaderMaterial
var _veil_mat: ShaderMaterial
var _trim_active_mat: StandardMaterial3D
var _trim_locked_mat: StandardMaterial3D
var _sealed_basalt_mat: StandardMaterial3D

var _trim_targets: Array[MeshInstance3D] = []
var _outer_ring_mesh_node: MeshInstance3D
var _inner_ring_mesh_node: MeshInstance3D
var _anchor_spikes_node: MeshInstance3D
var _collider: StaticBody3D
var _collider_shape: CollisionShape3D
var _mesh_pack: _MeshPack
var _built := false


func configure(
	p_preset: Preset,
	p_realm_id: String,
	p_accent: Color,
	initial_state: PortalState = PortalState.UNLOCKED,
	phase_offset := 0.0
) -> void:
	preset = p_preset
	realm_id = p_realm_id
	accent_color = p_accent
	state = initial_state
	_phase_offset = phase_offset
	_lock_blend = 1.0 if state == PortalState.LOCKED else 0.0
	_select_blend = 1.0 if state == PortalState.SELECTED else 0.0
	if is_node_ready() and not _built:
		_build()
	elif _built:
		set_accent(accent_color)
		set_state(state, true)


func _ready() -> void:
	if not _built:
		_build()


func crown_marker_position() -> Vector3:
	# Exact anchor above the outer stone ring where DoorRewardMarker mounts with zero ring clipping.
	if preset == Preset.HUB_THRESHOLD:
		return Vector3(0.0, 5.25, 0.22)
	return Vector3(0.0, 5.30, 0.20)


func status_label_position() -> Vector3:
	# Cleanly centered on the basalt iris face when locked/selected (hidden when unlocked with reward marker).
	if preset == Preset.HUB_THRESHOLD:
		return Vector3(0.0, 0.55, 0.36)
	return Vector3(0.0, 2.58, 0.38)


func footprint_radius() -> float:
	if preset == Preset.HUB_THRESHOLD:
		return 2.68
	return COMBAT_FOOTPRINT_RADIUS


func collider_rid() -> RID:
	return _collider.get_rid() if is_instance_valid(_collider) else RID()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _built:
		_sync_collider_state()


func set_accent(new_accent: Color) -> void:
	accent_color = new_accent
	if not _built:
		return
	if _veil_mat != null:
		_veil_mat.set_shader_parameter("accent_color", accent_color)
		_veil_mat.set_shader_parameter("rim_color", accent_color.lerp(Color(0.95, 0.96, 1.0), 0.52))
	if _obsidian_mat != null:
		_obsidian_mat.set_shader_parameter("glint_color", accent_color.lerp(Color(0.88, 0.92, 0.98), 0.56))
		_obsidian_mat.set_shader_parameter("ember_tint", accent_color.lerp(Color(0.88, 0.72, 0.40), 0.35))
	if is_instance_valid(_light):
		_light.light_color = accent_color.lerp(Color(0.90, 0.93, 1.0), 0.40)


func set_state(new_state: PortalState, instant := false) -> void:
	state = new_state
	if state != PortalState.UNLOCKED:
		_focused = false
	if not _built:
		return
	_sync_collider_state()
	if instant:
		_lock_blend = 1.0 if state == PortalState.LOCKED else 0.0
		_select_blend = 1.0 if state == PortalState.SELECTED else 0.0
		if state != PortalState.UNLOCKED:
			_focus_blend = 0.0
		_apply_visual_blend()


func set_focused(focused: bool, instant := false) -> void:
	var next_focus := focused and state == PortalState.UNLOCKED
	if _focused == next_focus and not instant:
		return
	_focused = next_focus
	if not _built:
		return
	if instant:
		_focus_blend = 1.0 if _focused else 0.0
		_apply_visual_blend()


func is_focused() -> bool:
	return _focused and state == PortalState.UNLOCKED


func _process(delta: float) -> void:
	if not _built:
		return
	_age += delta
	var target_lock := 1.0 if state == PortalState.LOCKED else 0.0
	var target_sel := 1.0 if state == PortalState.SELECTED else 0.0
	var target_focus := 1.0 if (_focused and state == PortalState.UNLOCKED) else 0.0
	var rate := minf(1.0, delta * 5.2)
	_lock_blend = lerpf(_lock_blend, target_lock, rate)
	_select_blend = lerpf(_select_blend, target_sel, rate)
	_focus_blend = lerpf(_focus_blend, target_focus, minf(1.0, delta * 8.0))
	_apply_visual_blend()

	var spin_mult := (1.0 - _lock_blend) * (1.0 + maxf(_select_blend * 1.45, _focus_blend * 0.42))
	if is_instance_valid(_outer_ring):
		if _lock_blend > 0.98:
			_outer_ring.rotation.z = lerpf(_outer_ring.rotation.z, 0.0, minf(1.0, delta * 6.0))
		else:
			_outer_ring.rotation.z = wrapf(_outer_ring.rotation.z + delta * 0.14 * spin_mult, -PI, PI)
	if is_instance_valid(_inner_ring):
		if _lock_blend > 0.98:
			_inner_ring.rotation.z = lerpf(_inner_ring.rotation.z, 0.0, minf(1.0, delta * 6.0))
			_inner_ring.rotation.y = lerpf(_inner_ring.rotation.y, 0.0, minf(1.0, delta * 6.0))
		else:
			_inner_ring.rotation.z = wrapf(_inner_ring.rotation.z - delta * 0.28 * spin_mult, -PI, PI)
			var tilt_y := 0.12 * (1.0 - _lock_blend) * sin(_age * 0.45 + _phase_offset)
			_inner_ring.rotation.y = lerpf(_inner_ring.rotation.y, tilt_y, minf(1.0, delta * 4.0))
	if is_instance_valid(_stabilizers):
		var bob := sin(_age * 1.35 + _phase_offset) * 0.055 * (1.0 - _lock_blend)
		_stabilizers.position.y = bob


func _apply_visual_blend() -> void:
	var visual_boost := maxf(_select_blend, _focus_blend * 0.62)
	if _veil_mat != null:
		_veil_mat.set_shader_parameter("locked_amount", _lock_blend)
		_veil_mat.set_shader_parameter("selected_boost", visual_boost)
	if is_instance_valid(_iris_lock):
		_iris_lock.visible = _lock_blend > 0.02
		var s := clampf(_lock_blend, 0.01, 1.0)
		_iris_lock.scale = Vector3(s, s, 1.0)
	if is_instance_valid(_light):
		var energy := (1.0 - _lock_blend) * (1.15 + maxf(_select_blend * 0.75, _focus_blend * 0.48))
		_light.light_energy = energy
		_light.visible = energy > 0.02
	var locked_mat_mode := _lock_blend > 0.55
	var trim_m: Material = _trim_locked_mat if locked_mat_mode else _trim_active_mat
	for mi in _trim_targets:
		if is_instance_valid(mi):
			mi.material_override = trim_m
	if is_instance_valid(_outer_ring_mesh_node) and _outer_ring_mesh_node.mesh != null:
		_outer_ring_mesh_node.set_surface_override_material(2, trim_m)
	var crystal_m: Material = _sealed_basalt_mat if locked_mat_mode else _obsidian_mat
	if is_instance_valid(_inner_ring_mesh_node):
		_inner_ring_mesh_node.material_override = crystal_m
	if is_instance_valid(_anchor_spikes_node):
		_anchor_spikes_node.material_override = crystal_m


func _build() -> void:
	_built = true
	var cfg := _preset_dims(preset)
	_mesh_pack = _get_batched_mesh_pack(preset, cfg)
	var meshes: Dictionary = _mesh_pack.data
	var pal := _make_palette(realm_id)

	_trim_active_mat = pal["trim"]
	_trim_locked_mat = pal["dark_metal"]
	_sealed_basalt_mat = pal["sealed_basalt"]
	_obsidian_mat = _make_obsidian_crystal_mat(accent_color)
	_veil_mat = _make_veil_mat(accent_color, _phase_offset)

	var ring_center := Vector3(0.0, float(cfg["ring_y"]), 0.0)

	# 1. Batched static floor plinth & carved travertine base (1 draw call)
	if meshes["plinth_stone"] != null:
		_add_mi("BatchedStonePlinth", meshes["plinth_stone"], pal["plinth"])

	# 2. Batched mirror-obsidian floor basin (1 draw call)
	_add_mi("ObsidianFloorBasin", meshes["basin"], pal["obsidian_slab"])

	# 3. Batched brushed-gold octagonal floor inlay bars (1 draw call)
	var floor_trim := _add_mi("BatchedFloorTrim", meshes["floor_trim"], _trim_active_mat)
	_trim_targets.append(floor_trim)

	# 4. Batched 4 basalt anchor pylons + crown crest pedestal (1 draw call)
	_add_mi("BatchedDarkAnchors", meshes["anchors_dark"], pal["dark_stone"])

	# 5. Batched 4 anchor obsidian conductor spikes (1 draw call)
	_anchor_spikes_node = _add_mi("BatchedAnchorSpikes", meshes["anchor_spikes"], _obsidian_mat)

	# 6. Outer 12-segment stone/dark-stone/gold astrolabe ring (1 MeshInstance3D, 3 surfaces!)
	_outer_ring = Node3D.new()
	_outer_ring.name = "OuterStoneAstrolabeRing"
	_outer_ring.position = ring_center
	_outer_ring.rotation.z = 0.0 if state == PortalState.LOCKED else 0.14
	add_child(_outer_ring)
	_outer_ring_mesh_node = MeshInstance3D.new()
	_outer_ring_mesh_node.name = "OuterRingBatchedMesh"
	_outer_ring_mesh_node.mesh = meshes["outer_ring"]
	_outer_ring_mesh_node.set_surface_override_material(0, pal["stone"])
	_outer_ring_mesh_node.set_surface_override_material(1, pal["dark_stone"])
	_outer_ring_mesh_node.set_surface_override_material(2, _trim_active_mat)
	_outer_ring.add_child(_outer_ring_mesh_node)

	# 7. Inner counter-rotating 8-segment faceted obsidian crystal ring (1 draw call!)
	_inner_ring = Node3D.new()
	_inner_ring.name = "InnerObsidianCrystalRing"
	_inner_ring.position = ring_center
	_inner_ring.rotation = Vector3.ZERO if state == PortalState.LOCKED else Vector3(0.0, 0.10, -0.22)
	add_child(_inner_ring)
	_inner_ring_mesh_node = MeshInstance3D.new()
	_inner_ring_mesh_node.name = "InnerRingBatchedMesh"
	_inner_ring_mesh_node.mesh = meshes["inner_ring"]
	_inner_ring_mesh_node.material_override = _obsidian_mat
	_inner_ring.add_child(_inner_ring_mesh_node)

	# 8. Lateral levitating obsidian stabilizers (1 draw call)
	_stabilizers = Node3D.new()
	_stabilizers.name = "LateralStabilizers"
	add_child(_stabilizers)
	var stab_mi := MeshInstance3D.new()
	stab_mi.name = "StabilizerPrismsBatched"
	stab_mi.mesh = meshes["stabilizers"]
	stab_mi.material_override = _obsidian_mat
	_stabilizers.add_child(stab_mi)

	# 9. Central octagonal parallax void mirror core (1 draw call, shadowless)
	_veil_node = MeshInstance3D.new()
	_veil_node.name = "ObsidianVoidVeil"
	_veil_node.mesh = meshes["veil"]
	_veil_node.position = ring_center
	_veil_node.material_override = _veil_mat
	_veil_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_veil_node)

	# 10. Sealed basalt octagonal iris lock (1 MeshInstance3D, 2 surfaces, visible only when locked)
	_iris_lock = MeshInstance3D.new()
	_iris_lock.name = "SealedBasaltIris"
	_iris_lock.mesh = meshes["iris_lock"]
	_iris_lock.position = ring_center + Vector3(0.0, 0.0, 0.12)
	_iris_lock.set_surface_override_material(0, _sealed_basalt_mat)
	_iris_lock.set_surface_override_material(1, _trim_locked_mat)
	add_child(_iris_lock)

	# 11. Subtle shadowless mineral OmniLight grazing inner facets when unlocked
	_light = OmniLight3D.new()
	_light.name = "AstrolabeMineralLight"
	_light.light_color = accent_color.lerp(Color(0.90, 0.93, 1.0), 0.40)
	_light.light_energy = 1.15
	_light.omni_range = 5.4 if preset == Preset.COMBAT_DOOR else 6.8
	_light.omni_attenuation = 1.55
	_light.shadow_enabled = false
	_light.position = ring_center + Vector3(0.0, 0.0, 1.0)
	add_child(_light)

	_build_collider(cfg)
	_apply_visual_blend()


func _should_block_collision() -> bool:
	if not is_visible_in_tree():
		return false
	if preset == Preset.HUB_THRESHOLD:
		return state == PortalState.LOCKED
	return true


func _build_collider(cfg: Dictionary) -> void:
	var active := _should_block_collision()
	var body := StaticBody3D.new()
	body.name = "PortalCollider"
	body.position = Vector3.ZERO
	body.collision_layer = CollisionLayers.BOUNDARY if active else CollisionLayers.NONE
	body.collision_mask = CollisionLayers.NONE

	var shape := CollisionShape3D.new()
	shape.name = "PortalColliderShape"
	var box := BoxShape3D.new()
	box.size = cfg["collider_size"]
	shape.shape = box
	shape.position = cfg["collider_offset"]
	shape.disabled = not active

	body.add_child(shape)
	add_child(body)
	_collider = body
	_collider_shape = shape


func _sync_collider_state() -> void:
	if not is_instance_valid(_collider) or not is_instance_valid(_collider_shape):
		return
	var active := _should_block_collision()
	_collider_shape.disabled = not active
	_collider.collision_layer = CollisionLayers.BOUNDARY if active else CollisionLayers.NONE


func _add_mi(node_name: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	return mi


static func _preset_dims(p: Preset) -> Dictionary:
	if p == Preset.HUB_THRESHOLD:
		return {
			"has_plinth": false,
			"plinth_top_r": 2.48,
			"plinth_bot_r": 2.66,
			"basin_r": 2.12,
			"basin_y": 0.025,
			"anchor_r": 2.38,
			"anchor_h": 1.16,
			"ring_y": 2.68,
			"r_outer": 2.12,
			"r_inner": 1.66,
			"veil_size": 3.22,
			"iris_r": 1.04,
			"stab_x": 2.58,
			"has_crest_base": false,
			"collider_size": Vector3(5.68, 5.40, COLLIDER_HALF_DEPTH * 2.0),
			"collider_offset": Vector3(0.0, 2.70, 0.0),
		}
	# COMBAT_DOOR: tuned to 4.48m outer diameter for clean >=1.1m gap at 5.6m 3-door spacing.
	return {
		"has_plinth": true,
		"plinth_top_r": 2.08,
		"plinth_bot_r": 2.24,
		"basin_r": 1.58,
		"basin_y": 0.12,
		"anchor_r": 1.88,
		"anchor_h": 0.96,
		"ring_y": 2.58,
		"r_outer": 1.66,
		"r_inner": 1.30,
		"veil_size": 2.48,
		"iris_r": 0.80,
		"stab_x": 2.14,
		"has_crest_base": true,
		"collider_size": Vector3(3.64, 4.44, COLLIDER_HALF_DEPTH * 2.0),
		"collider_offset": Vector3(0.0, 2.22, 0.0),
	}


static func _make_palette(p_realm_id: String) -> Dictionary:
	var preset_data := MonumentOptics.realm_preset(p_realm_id)
	var wall_mat := MonumentOptics.make_stone_material(preset_data["wall"], false)
	var plinth_cfg: Dictionary = preset_data["wall"].duplicate()
	plinth_cfg["crack_density"] = 0.22
	plinth_cfg["carved_frame_enabled"] = true
	var plinth_mat := MonumentOptics.make_stone_material(plinth_cfg, false)

	var dark_stone_cfg: Dictionary = preset_data["wall"].duplicate()
	dark_stone_cfg["stone_albedo"] = Color("525761")
	dark_stone_cfg["dark_albedo"] = Color("0f131b")
	dark_stone_cfg["crack_density"] = 0.34
	var dark_stone_mat := MonumentOptics.make_stone_material(dark_stone_cfg, false)

	var trim_mat := MonumentOptics.make_trim_material(preset_data["trim_color"], 0.34, 0.88)
	var dark_metal_mat := MonumentOptics.make_trim_material(Color("2c313b"), 0.44, 0.72)
	var obsidian_slab_mat := MonumentOptics.make_obsidian_material(Color("0b0e15"))

	var sealed_basalt := StandardMaterial3D.new()
	sealed_basalt.albedo_color = Color("161920")
	sealed_basalt.roughness = 0.72
	sealed_basalt.metallic = 0.14

	return {
		"stone": wall_mat,
		"plinth": plinth_mat,
		"dark_stone": dark_stone_mat,
		"trim": trim_mat,
		"dark_metal": dark_metal_mat,
		"obsidian_slab": obsidian_slab_mat,
		"sealed_basalt": sealed_basalt,
	}


static func _make_obsidian_crystal_mat(p_accent: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = OBSIDIAN_SHADER
	mat.set_shader_parameter("obsidian_tint", Color(0.007, 0.009, 0.015, 1.0))
	mat.set_shader_parameter("glint_color", p_accent.lerp(Color(0.88, 0.92, 0.98), 0.56))
	mat.set_shader_parameter("ember_tint", p_accent.lerp(Color(0.88, 0.72, 0.40), 0.35))
	return mat


static func _make_veil_mat(p_accent: Color, phase_off: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = VEIL_SHADER
	mat.set_shader_parameter("accent_color", p_accent)
	mat.set_shader_parameter("rim_color", p_accent.lerp(Color(0.95, 0.96, 1.0), 0.52))
	mat.set_shader_parameter("void_color", Color(0.005, 0.007, 0.013, 1.0))
	mat.set_shader_parameter("locked_amount", 0.0)
	mat.set_shader_parameter("selected_boost", 0.0)
	mat.set_shader_parameter("time_offset", phase_off)
	return mat


# --- BATCHED ARRAYMESH BUILDERS (CACHED PER PRESET) ---

static func _get_batched_mesh_pack(p: Preset, cfg: Dictionary) -> _MeshPack:
	var key := int(p)
	if _mesh_cache.has(key):
		var cached_ref: WeakRef = _mesh_cache[key]
		var cached = cached_ref.get_ref()
		if cached is _MeshPack:
			return cached as _MeshPack

	var result := {}

	# 1. Octagonal floor plinth
	if bool(cfg["has_plinth"]):
		var st_p := SurfaceTool.new()
		st_p.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_oct_prism(st_p, Vector3(0.0, 0.10, 0.0), float(cfg["plinth_top_r"]), float(cfg["plinth_bot_r"]), 0.20)
		st_p.generate_normals()
		st_p.generate_tangents()
		result["plinth_stone"] = st_p.commit()
	else:
		result["plinth_stone"] = null

	# 2. Mirror obsidian floor basin
	var st_b := SurfaceTool.new()
	st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var basin_h := 0.24 if bool(cfg["has_plinth"]) else 0.05
	_append_oct_prism(st_b, Vector3(0.0, float(cfg["basin_y"]), 0.0), float(cfg["basin_r"]), float(cfg["basin_r"]) + 0.06, basin_h)
	st_b.generate_normals()
	st_b.generate_tangents()
	result["basin"] = st_b.commit()

	# 3. 8 floor gold inlay bars merged into 1 ArrayMesh
	var st_ft := SurfaceTool.new()
	st_ft.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trim_r: float = float(cfg["basin_r"]) + 0.05
	var bar_len := trim_r * 0.78
	var bar_y := 0.245 if bool(cfg["has_plinth"]) else 0.055
	for i in 8:
		var ang := float(i) * (TAU / 8.0)
		var xf := Transform3D(Basis(Vector3.UP, -ang), Vector3(cos(ang) * trim_r, bar_y, sin(ang) * trim_r))
		_append_box(st_ft, xf, Vector3(0.048, 0.028, bar_len))
	st_ft.generate_normals()
	st_ft.generate_tangents()
	result["floor_trim"] = st_ft.commit()

	# 4. 4 basalt anchor pylons + optional top crown pedestal merged into 1 ArrayMesh
	var st_anc := SurfaceTool.new()
	st_anc.begin(Mesh.PRIMITIVE_TRIANGLES)
	var anchor_angles := [-2.35, -0.79, 0.79, 2.35]
	var anc_r: float = float(cfg["anchor_r"])
	var anc_h: float = float(cfg["anchor_h"])
	var anc_base_y := 0.16 if bool(cfg["has_plinth"]) else 0.0
	for ang: float in anchor_angles:
		var rot_b := Basis.from_euler(Vector3(sin(ang) * 0.20, -ang, -cos(ang) * 0.20))
		var xf := Transform3D(rot_b, Vector3(cos(ang) * anc_r, anc_base_y, sin(ang) * anc_r))
		_append_tapered_monolith(st_anc, xf, 0.54, 0.58, 0.28, 0.32, anc_h)
	if bool(cfg["has_crest_base"]):
		var crest_y := float(cfg["ring_y"]) + float(cfg["r_outer"]) + 0.42
		_append_box(st_anc, Transform3D(Basis.IDENTITY, Vector3(0.0, crest_y, 0.10)), Vector3(0.96, 0.20, 0.34))
	st_anc.generate_normals()
	st_anc.generate_tangents()
	result["anchors_dark"] = st_anc.commit()

	# 5. 4 anchor obsidian conductor spikes merged into 1 ArrayMesh
	var st_sp := SurfaceTool.new()
	st_sp.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sp_r := anc_r - 0.22
	var sp_y := anc_base_y + anc_h * 0.68
	for ang: float in anchor_angles:
		var rot_b := Basis.from_euler(Vector3(sin(ang) * 0.32, -ang, -cos(ang) * 0.32))
		var xf := Transform3D(rot_b, Vector3(cos(ang) * sp_r, sp_y, sin(ang) * sp_r))
		_append_crystal_blade(st_sp, xf, 0.16, 0.60, 0.14, 0.36)
	st_sp.generate_normals()
	result["anchor_spikes"] = st_sp.commit()

	# 6. Outer 12-segment stone ring (3 surfaces on 1 ArrayMesh: travertine / dark stone / gold trim)
	var outer_mesh := ArrayMesh.new()
	var r_out: float = float(cfg["r_outer"])
	var seg_h := r_out * 0.44
	var st_o_stone := SurfaceTool.new()
	var st_o_dark := SurfaceTool.new()
	var st_o_trim := SurfaceTool.new()
	st_o_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_o_dark.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_o_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		var a := float(i) * (TAU / 12.0)
		var is_major := (i % 3 == 0)
		var xf := Transform3D(Basis(Vector3.BACK, a), Vector3(cos(a) * r_out, sin(a) * r_out, 0.0))
		if is_major:
			_append_box(st_o_stone, xf, Vector3(0.30, seg_h, 0.42))
		else:
			_append_box(st_o_dark, xf, Vector3(0.22, seg_h, 0.30))
		var xf_trim := Transform3D(Basis(Vector3.BACK, a), Vector3(cos(a) * (r_out + 0.145), sin(a) * (r_out + 0.145), 0.0))
		_append_box(st_o_trim, xf_trim, Vector3(0.038, seg_h * 0.92, 0.065))
	for st_s: SurfaceTool in [st_o_stone, st_o_dark, st_o_trim]:
		st_s.generate_normals()
		st_s.generate_tangents()
		st_s.commit(outer_mesh)
	result["outer_ring"] = outer_mesh

	# 7. Inner 8-segment faceted obsidian crystal ring merged into 1 ArrayMesh
	var st_in := SurfaceTool.new()
	st_in.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_in: float = float(cfg["r_inner"])
	var blade_h := r_in * 0.70
	for i in 8:
		var a := float(i) * (TAU / 8.0) + PI / 8.0
		var z_off := 0.06 if i % 2 == 0 else -0.06
		var pos := Vector3(cos(a) * r_in, sin(a) * r_in, z_off) - Vector3(-sin(a), cos(a), 0.0) * (blade_h * 0.5)
		var xf := Transform3D(Basis(Vector3.BACK, a), pos)
		_append_crystal_blade(st_in, xf, 0.20, blade_h, 0.20, 0.20)
	st_in.generate_normals()
	result["inner_ring"] = st_in.commit()

	# 8. Twin lateral levitating stabilizer prisms merged into 1 ArrayMesh
	var st_st := SurfaceTool.new()
	st_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stab_x: float = float(cfg["stab_x"])
	var stab_y := float(cfg["ring_y"]) - 0.36
	for sx: float in [-1.0, 1.0]:
		var xf := Transform3D(Basis.from_euler(Vector3(0.08, 0.0, sx * 0.14)), Vector3(sx * stab_x, stab_y, 0.06))
		_append_crystal_blade(st_st, xf, 0.24, 0.76, 0.20, 0.36)
	st_st.generate_normals()
	result["stabilizers"] = st_st.commit()

	# 9. Central octagonal veil quad
	var veil_q := QuadMesh.new()
	var vs: float = float(cfg["veil_size"])
	veil_q.size = Vector2(vs, vs)
	result["veil"] = veil_q

	# 10. Sealed matte basalt octagonal iris lock (2 surfaces on 1 ArrayMesh)
	var iris_mesh := ArrayMesh.new()
	var ir: float = float(cfg["iris_r"])
	var st_ir0 := SurfaceTool.new()
	st_ir0.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_oct_medallion(st_ir0, Transform3D.IDENTITY, ir, 0.26)
	st_ir0.generate_normals()
	st_ir0.commit(iris_mesh)

	var st_ir1 := SurfaceTool.new()
	st_ir1.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_oct_medallion(st_ir1, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.03)), ir * 0.56, 0.30)
	st_ir1.generate_normals()
	st_ir1.commit(iris_mesh)
	result["iris_lock"] = iris_mesh

	var pack := _MeshPack.new(result)
	_mesh_cache[key] = weakref(pack)
	return pack


# --- GEOMETRY APPEND HELPERS FOR BATCHED SURFACETOOL ---

static func _quad(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var va := xf * a
	var vb := xf * b
	var vc := xf * c
	var vd := xf * d
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(va)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(vc)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(vb)
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(va)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(vd)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(vc)


static func _tri(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_uv(Vector2(0.5, 0.5))
	st.add_vertex(xf * a)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(xf * c)
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(xf * b)


static func _append_box(st: SurfaceTool, xf: Transform3D, sz: Vector3) -> void:
	var hx := sz.x * 0.5
	var hy := sz.y * 0.5
	var hz := sz.z * 0.5
	var b0 := Vector3(-hx, -hy, hz)
	var b1 := Vector3(hx, -hy, hz)
	var b2 := Vector3(hx, -hy, -hz)
	var b3 := Vector3(-hx, -hy, -hz)
	var t0 := Vector3(-hx, hy, hz)
	var t1 := Vector3(hx, hy, hz)
	var t2 := Vector3(hx, hy, -hz)
	var t3 := Vector3(-hx, hy, -hz)
	_quad(st, xf, b0, b1, t1, t0)
	_quad(st, xf, b1, b2, t2, t1)
	_quad(st, xf, b2, b3, t3, t2)
	_quad(st, xf, b3, b0, t0, t3)
	_quad(st, xf, t0, t1, t2, t3)
	_quad(st, xf, b3, b2, b1, b0)


static func _append_tapered_monolith(st: SurfaceTool, xf: Transform3D, bw: float, bd: float, tw: float, td: float, h: float) -> void:
	var b := [
		Vector3(-bw * 0.5, 0.0, bd * 0.5),
		Vector3(bw * 0.5, 0.0, bd * 0.5),
		Vector3(bw * 0.5, 0.0, -bd * 0.5),
		Vector3(-bw * 0.5, 0.0, -bd * 0.5),
	]
	var t := [
		Vector3(-tw * 0.5, h, td * 0.5),
		Vector3(tw * 0.5, h, td * 0.5),
		Vector3(tw * 0.5, h, -td * 0.5),
		Vector3(-tw * 0.5, h, -td * 0.5),
	]
	for i in 4:
		var n := (i + 1) % 4
		_quad(st, xf, b[i], b[n], t[n], t[i])
	_quad(st, xf, t[0], t[1], t[2], t[3])
	_quad(st, xf, b[3], b[2], b[1], b[0])


static func _append_oct_prism(st: SurfaceTool, center: Vector3, top_r: float, bot_r: float, h: float) -> void:
	var xf := Transform3D(Basis.IDENTITY, center)
	var hy := h * 0.5
	var top_pts: Array[Vector3] = []
	var bot_pts: Array[Vector3] = []
	for i in 8:
		var a := float(i) * (TAU / 8.0) + PI / 8.0
		top_pts.append(Vector3(cos(a) * top_r, hy, sin(a) * top_r))
		bot_pts.append(Vector3(cos(a) * bot_r, -hy, sin(a) * bot_r))
	var tc := Vector3(0.0, hy, 0.0)
	var bc := Vector3(0.0, -hy, 0.0)
	for i in 8:
		var n := (i + 1) % 8
		_quad(st, xf, bot_pts[n], bot_pts[i], top_pts[i], top_pts[n])
		_tri(st, xf, tc, top_pts[n], top_pts[i])
		_tri(st, xf, bc, bot_pts[i], bot_pts[n])


static func _append_crystal_blade(st: SurfaceTool, xf: Transform3D, w: float, h: float, d: float, tip_h := 0.32) -> void:
	var hw := w * 0.5
	var hd := d * 0.5
	var y_low := h * tip_h * 0.65
	var y_high := h * (1.0 - tip_h)
	var bot := Vector3.ZERO
	var top := Vector3(0.0, h, 0.0)
	var ring_l := [
		Vector3(-hw * 0.85, y_low, 0.0),
		Vector3(-hw * 0.35, y_low, hd),
		Vector3(hw * 0.35, y_low, hd),
		Vector3(hw * 0.85, y_low, 0.0),
		Vector3(hw * 0.35, y_low, -hd),
		Vector3(-hw * 0.35, y_low, -hd),
	]
	var ring_h := [
		Vector3(-hw, y_high, 0.0),
		Vector3(-hw * 0.42, y_high, hd * 1.1),
		Vector3(hw * 0.42, y_high, hd * 1.1),
		Vector3(hw, y_high, 0.0),
		Vector3(hw * 0.42, y_high, -hd * 1.1),
		Vector3(-hw * 0.42, y_high, -hd * 1.1),
	]
	for i in 6:
		var nxt := (i + 1) % 6
		_tri(st, xf, bot, ring_l[nxt], ring_l[i])
		_quad(st, xf, ring_l[i], ring_l[nxt], ring_h[nxt], ring_h[i])
		_tri(st, xf, ring_h[i], ring_h[nxt], top)


static func build_oct_medallion_mesh(radius: float, thickness: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_oct_medallion(st, Transform3D.IDENTITY, radius, thickness)
	st.generate_normals()
	return st.commit()


static func _append_oct_medallion(st: SurfaceTool, xf: Transform3D, radius: float, thickness: float) -> void:
	var hz := thickness * 0.5
	var inner_r := radius * 0.82
	var front: Array[Vector3] = []
	var rim_f: Array[Vector3] = []
	var rim_b: Array[Vector3] = []
	var back: Array[Vector3] = []
	for i in 8:
		var a := float(i) * (TAU / 8.0) + PI / 8.0
		var c := cos(a)
		var s := sin(a)
		front.append(Vector3(c * inner_r, s * inner_r, hz))
		rim_f.append(Vector3(c * radius, s * radius, hz * 0.42))
		rim_b.append(Vector3(c * radius, s * radius, -hz * 0.42))
		back.append(Vector3(c * inner_r, s * inner_r, -hz))
	var fc := Vector3(0.0, 0.0, hz)
	var bc := Vector3(0.0, 0.0, -hz)
	for i in 8:
		var n := (i + 1) % 8
		_tri(st, xf, fc, front[i], front[n])
		_quad(st, xf, front[i], rim_f[i], rim_f[n], front[n])
		_quad(st, xf, rim_f[i], rim_b[i], rim_b[n], rim_f[n])
		_quad(st, xf, rim_b[i], back[i], back[n], rim_b[n])
		_tri(st, xf, bc, back[n], back[i])
