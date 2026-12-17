class_name RifleView
extends Node3D
## First-person crystal reassembly reload for the obsidian crystal rifle.
## Splits the monolithic AK ArrayMesh by connected islands on _ready() before
## WeaponAspectVisuals skins the live split meshes.

const MUZZLE_LIGHT_COLOR := Color(1.0, 0.72, 0.36)
const MUZZLE_LIGHT_ENERGY := 8.8
const MUZZLE_LIGHT_RANGE := 5.0
const MUZZLE_LIGHT_TIME := CrystalReassemblyUtil.MUZZLE_LIGHT_TOTAL_TIME
const FIRE_KICK_TIME := 0.085
const FIRE_KICK_Z := 0.028
const DUST_CENTER := Vector3(0.010, 0.052, -0.155)
const DUST_RADIUS := Vector3(0.044, 0.042, 0.095)
const CORE_POS := Vector3(0.002, 0.058, -0.145)

const CLUSTER_ORDER := [
	&"magazine",
	&"top_rail",
	&"barrel_front",
	&"left_shroud",
	&"right_shroud",
	&"chassis",
]

const CLUSTER_NAMES := {
	&"magazine": "Rifle_Magazine",
	&"top_rail": "Rifle_TopRail",
	&"barrel_front": "Rifle_BarrelFront",
	&"left_shroud": "Rifle_LeftShroud",
	&"right_shroud": "Rifle_RightShroud",
	&"chassis": "Rifle_Chassis",
}

const CLUSTER_ANIM := {
	&"magazine": [Vector3(0.024, -0.086, -0.018), Vector3(0.14, 0.08, -0.12), 0.0025],
	&"top_rail": [Vector3(0.022, 0.058, -0.014), Vector3(-0.09, 0.05, -0.11), 0.0022],
	&"barrel_front": [Vector3(0.010, 0.008, -0.082), Vector3(0.0, 0.0, 0.24), 0.0020],
	&"left_shroud": [Vector3(-0.036, 0.012, -0.022), Vector3(0.04, 0.08, 0.14), 0.0018],
	&"right_shroud": [Vector3(0.060, 0.018, -0.022), Vector3(0.04, -0.08, -0.16), 0.0018],
}

var reassembly_progress := 1.0
var _pieces: Array[CrystalReassemblyUtil.PieceSpec] = []
var _dust: Array[MeshInstance3D] = []
var _core_prism: MeshInstance3D
var _core_mat: StandardMaterial3D
var _muzzle_light: OmniLight3D
var _fire_kick_left := 0.0
var _muzzle_light_left := 0.0


func _ready() -> void:
	_split_ak_mesh()
	_muzzle_light = CrystalReassemblyUtil.create_muzzle_light(self, MUZZLE_LIGHT_COLOR, MUZZLE_LIGHT_RANGE)
	_dust = CrystalReassemblyUtil.create_dust_ring(
		self,
		8,
		Color(0.020, 0.018, 0.018),
		Color(0.86, 0.56, 0.22)
	)
	_build_inner_core()


func _split_ak_mesh() -> void:
	var ak := get_node_or_null("Model/RifleCrystal/AK") as MeshInstance3D
	if ak == null:
		var model := get_node_or_null("Model") as Node3D
		if model != null:
			ak = model.find_child("AK", true, false) as MeshInstance3D
	if ak == null or not (ak.mesh is ArrayMesh):
		return
	var parent := ak.get_parent()
	if parent == null:
		return
	var clusters := CrystalReassemblyUtil.split_mesh_by_islands(
		ak.mesh as ArrayMesh,
		_classify_island
	)
	if clusters.is_empty():
		return
	var phase_idx := 0
	for cid in CLUSTER_ORDER:
		if not clusters.has(cid):
			continue
		var mi := MeshInstance3D.new()
		mi.name = CLUSTER_NAMES[cid] as String
		mi.mesh = clusters[cid] as ArrayMesh
		mi.transform = ak.transform
		mi.cast_shadow = ak.cast_shadow
		mi.layers = ak.layers
		parent.add_child(mi)
		if CLUSTER_ANIM.has(cid):
			var anim: Array = CLUSTER_ANIM[cid]
			var spec := CrystalReassemblyUtil.PieceSpec.new(
				mi,
				anim[0] as Vector3,
				anim[1] as Vector3,
				float(anim[2]),
				float(phase_idx) * 0.95
			)
			_pieces.append(spec)
			phase_idx += 1
	parent.remove_child(ak)
	ak.queue_free()
	_register_extra_accents(parent)


func _register_extra_accents(parent: Node) -> void:
	var extras := [
		["Top_Sight_Rail_Left", Vector3(-0.018, 0.044, -0.012), Vector3(-0.06, 0.05, 0.12), 0.0018, 5.2],
		["Top_Sight_Rail_Right", Vector3(0.022, 0.044, -0.012), Vector3(-0.06, -0.05, -0.12), 0.0018, 5.7],
		["Receiver_Crystal_Vein_Left", Vector3(-0.028, 0.008, -0.018), Vector3(0.03, 0.06, 0.10), 0.0015, 6.1],
		["Receiver_Crystal_Vein_Right", Vector3(0.036, 0.010, -0.018), Vector3(0.03, -0.06, -0.10), 0.0015, 6.6],
	]
	for item in extras:
		var node := parent.find_child(str(item[0]), true, false) as MeshInstance3D
		if node == null:
			continue
		var spec := CrystalReassemblyUtil.PieceSpec.new(
			node,
			item[1] as Vector3,
			item[2] as Vector3,
			float(item[3]),
			float(item[4])
		)
		_pieces.append(spec)


static func _classify_island(
	centroid: Vector3,
	_aabb_min: Vector3,
	_aabb_max: Vector3
) -> StringName:
	if centroid.y < 0.015 and centroid.z < -0.085:
		return &"magazine"
	if centroid.z < -0.245:
		return &"barrel_front"
	if centroid.y > 0.064 and centroid.z >= -0.245 and centroid.z < 0.02:
		return &"top_rail"
	if centroid.x < -0.009 and centroid.y >= 0.026 and centroid.z < -0.025:
		return &"left_shroud"
	if centroid.x > 0.009 and centroid.y >= 0.026 and centroid.z < -0.025:
		return &"right_shroud"
	return &"chassis"


func _build_inner_core() -> void:
	var dust_root := get_node_or_null("ReassemblyDust") as Node3D
	if dust_root == null:
		dust_root = Node3D.new()
		dust_root.name = "ReassemblyDust"
		add_child(dust_root)
	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = Color(0.24, 0.16, 0.09)
	_core_mat.roughness = 0.28
	_core_mat.metallic = 0.35
	_core_mat.emission_enabled = true
	_core_mat.emission = Color(0.92, 0.58, 0.20)
	_core_mat.emission_energy_multiplier = 1.6
	var prism := PrismMesh.new()
	prism.size = Vector3(0.018, 0.026, 0.072)
	_core_prism = MeshInstance3D.new()
	_core_prism.name = "ReassemblyCore"
	_core_prism.mesh = prism
	_core_prism.material_override = _core_mat
	_core_prism.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core_prism.position = CORE_POS
	_core_prism.visible = false
	dust_root.add_child(_core_prism)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if _fire_kick_left > 0.0:
		_fire_kick_left = maxf(_fire_kick_left - delta, 0.0)
		_apply_pieces()
	if _muzzle_light_left > 0.0:
		_muzzle_light_left = maxf(_muzzle_light_left - delta, 0.0)
		_apply_muzzle_light()


func kick_fire() -> void:
	_fire_kick_left = FIRE_KICK_TIME
	_muzzle_light_left = MUZZLE_LIGHT_TIME
	_apply_muzzle_light()
	_apply_pieces()


func reset_fire_feedback(keep_muzzle_light := false) -> void:
	_fire_kick_left = 0.0
	if not keep_muzzle_light:
		_muzzle_light_left = 0.0
		_apply_muzzle_light()
	_apply_pieces()


func set_reassembly_progress(progress: float) -> void:
	reassembly_progress = clampf(progress, 0.0, 1.0)
	_apply_pieces()
	CrystalReassemblyUtil.update_dust_ring(_dust, reassembly_progress, DUST_CENTER, DUST_RADIUS)
	_update_inner_core()


func _apply_muzzle_light() -> void:
	if _muzzle_light == null:
		return
	if _muzzle_light_left <= 0.0:
		_muzzle_light.light_energy = 0.0
		_muzzle_light.visible = false
		return
	var elapsed := MUZZLE_LIGHT_TIME - _muzzle_light_left
	var env := CrystalReassemblyUtil.muzzle_light_envelope(elapsed)
	_muzzle_light.light_energy = MUZZLE_LIGHT_ENERGY * env
	_muzzle_light.visible = env > 0.0001


func _apply_pieces() -> void:
	CrystalReassemblyUtil.apply_pieces(_pieces, reassembly_progress, _extra_piece_offset)


func _extra_piece_offset(spec: CrystalReassemblyUtil.PieceSpec, _bloom: float) -> Vector3:
	if _fire_kick_left <= 0.0 or reassembly_progress < 0.999:
		return Vector3.ZERO
	if spec.node.name == "Rifle_TopRail":
		var t := _fire_kick_left / FIRE_KICK_TIME
		return Vector3(0.0, 0.0, FIRE_KICK_Z * t * t)
	return Vector3.ZERO


func _update_inner_core() -> void:
	if _core_prism == null or _core_mat == null:
		return
	var bloom := CrystalReassemblyUtil.bloom_amount(reassembly_progress)
	_core_prism.visible = bloom > 0.05
	if not _core_prism.visible:
		return
	var snap := CrystalReassemblyUtil.snap_impulse(reassembly_progress)
	_core_prism.position = CORE_POS + Vector3(0.0, sin(reassembly_progress * 90.0) * 0.002 * bloom, 0.0)
	_core_prism.rotation = Vector3(0.0, 0.0, reassembly_progress * TAU * 0.5)
	_core_prism.scale = Vector3.ONE * (0.72 + 0.28 * bloom)
	_core_mat.emission_energy_multiplier = 1.4 + 1.2 * bloom + 1.6 * snap
