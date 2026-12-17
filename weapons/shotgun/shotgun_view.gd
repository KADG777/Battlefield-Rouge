class_name ShotgunView
extends Node3D
## First-person crystal reassembly reload and firing feedback for the
## obsidian crystal drum shotgun. Preserves body materials for WeaponAspectVisuals.

const MUZZLE_LIGHT_COLOR := Color(1.0, 0.84, 0.58)
const MUZZLE_LIGHT_ENERGY := 10.5
const MUZZLE_LIGHT_RANGE := 5.5
const MUZZLE_LIGHT_TIME := CrystalReassemblyUtil.MUZZLE_LIGHT_TOTAL_TIME
const FIRE_KICK_TIME := 0.13
const CHARGING_KICK_Z := 0.038
const DUST_CENTER := Vector3(0.02, 0.055, -0.18)
const DUST_RADIUS := Vector3(0.056, 0.060, 0.12)

const DRUM_PIVOT := Vector3(0.0, -0.002, -0.092)
const FOREND_PIVOT := Vector3(0.0, 0.078, -0.340)
const UPPER_PIVOT := Vector3(0.0, 0.090, -0.090)

const DRUM_OFFSET := Vector3(0.026, -0.078, -0.020)
const DRUM_ROT := Vector3(0.06, 0.05, -0.35)
const DRUM_CORE_OFFSET := Vector3(0.032, -0.090, -0.024)
# Let the upper shell slide along the supporting hand without rolling through it.
const FOREND_OFFSET := Vector3(0.0, 0.008, -0.050)
const FOREND_ROT := Vector3.ZERO
const UPPER_OFFSET := Vector3(0.016, 0.036, -0.010)
const UPPER_ROT := Vector3(-0.06, 0.0, -0.08)

const DRUM_ASSEMBLY := [
	"Crystal_Drum_Shell",
	"Drum_Gold_Band",
	"Drum_Gold_Ring_Front",
	"Drum_Gold_Ring_Rear",
	"Drum_Magwell_Collar",
]

const FOREND_ASSEMBLY := [
	"Wide_Handguard",
	"Handguard_Front_Collar",
	"Heavy_Barrel",
	"Muzzle_Compensator",
	"Obsidian_Bore",
	"Muzzle_Bore_Recess",
	"Under_Gas_Tube",
	"Front_Sight_Base",
]

const UPPER_ASSEMBLY := [
	"Top_Rail",
	"Upper_Receiver",
	"Rear_Sight_L",
	"Rear_Sight_R",
	"Receiver_Gold_Collar",
	"Left_Receiver_Vein",
	"Right_Receiver_Vein",
]

var reassembly_progress := 1.0
var _pieces: Array[CrystalReassemblyUtil.PieceSpec] = []
var _dust: Array[MeshInstance3D] = []
var _muzzle_light: OmniLight3D
var _fire_kick_left := 0.0
var _muzzle_light_left := 0.0


func _ready() -> void:
	var model := get_node_or_null("Model") as Node3D
	if model != null:
		_register_group(model, DRUM_ASSEMBLY, DRUM_OFFSET, DRUM_ROT, 0.0022, 0.2, DRUM_PIVOT)
		_register_piece(model, "Drum_Amber_Core_Front", DRUM_CORE_OFFSET, DRUM_ROT, 0.0028, 0.6, DRUM_PIVOT)
		_register_piece(model, "Drum_Amber_Core_Rear", DRUM_CORE_OFFSET, DRUM_ROT, 0.0028, 0.9, DRUM_PIVOT)
		_register_piece(model, "Drum_Side_Vein_Left", DRUM_CORE_OFFSET + Vector3(-0.018, 0.0, 0.0), Vector3(0.06, 0.08, -0.25), 0.0026, 1.3)
		_register_piece(model, "Drum_Side_Vein_Right", DRUM_CORE_OFFSET + Vector3(0.018, 0.0, 0.0), Vector3(0.06, -0.08, -0.45), 0.0026, 1.7)

		_register_group(model, FOREND_ASSEMBLY, FOREND_OFFSET, FOREND_ROT, 0.0018, 2.1, FOREND_PIVOT)
		for i in range(1, 4):
			var idx := float(i - 1)
			_register_piece(
				model,
				"Handguard_Vent_Left_%d" % i,
				Vector3(-0.036 - idx * 0.003, 0.006 + idx * 0.002, -0.054 - idx * 0.004),
				Vector3(0.02, 0.08, 0.14),
				0.0022,
				2.5 + idx * 0.55
			)
			_register_piece(
				model,
				"Handguard_Vent_Right_%d" % i,
				Vector3(0.056 + idx * 0.004, 0.010 + idx * 0.002, -0.054 - idx * 0.004),
				Vector3(0.02, -0.08, -0.14),
				0.0022,
				3.8 + idx * 0.55
			)

		_register_group(model, UPPER_ASSEMBLY, UPPER_OFFSET, UPPER_ROT, 0.0018, 5.1, UPPER_PIVOT)
		_register_piece(
			model,
			"Charging_Handle",
			UPPER_OFFSET + Vector3(0.0, 0.0, 0.018),
			UPPER_ROT,
			0.0020,
			5.5,
			UPPER_PIVOT
		)

	_muzzle_light = CrystalReassemblyUtil.create_muzzle_light(self, MUZZLE_LIGHT_COLOR, MUZZLE_LIGHT_RANGE)
	_dust = CrystalReassemblyUtil.create_dust_ring(
		self,
		8,
		Color(0.020, 0.017, 0.016),
		Color(0.90, 0.54, 0.18)
	)


func _register_group(
	model: Node3D,
	names: Array,
	offset: Vector3,
	rot_rad: Vector3,
	bob_amp: float,
	phase: float,
	parent_pivot: Vector3
) -> void:
	for n in names:
		_register_piece(model, n as String, offset, rot_rad, bob_amp, phase, parent_pivot)


func _register_piece(
	model: Node3D,
	node_name: String,
	offset: Vector3,
	rot_rad: Vector3,
	bob_amp: float,
	phase: float,
	parent_pivot := Vector3.INF
) -> void:
	var node := model.find_child(node_name, true, false) as Node3D
	if node == null:
		return
	var spec := CrystalReassemblyUtil.PieceSpec.new(node, offset, rot_rad, bob_amp, phase)
	if parent_pivot.is_finite():
		spec.set_parent_pivot(parent_pivot)
	_pieces.append(spec)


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
	if spec.node.name == "Charging_Handle":
		var t := _fire_kick_left / FIRE_KICK_TIME
		return Vector3(0.0, 0.0, CHARGING_KICK_Z * t * t)
	return Vector3.ZERO
