class_name KintsugiFlow
extends Node
## Owned by the same body as the authored geometry, outlives the reassembly.
const SHADER := preload("res://actors/player/shaders/kintsugi_gold.gdshader")
const CRACK_LEVEL := 4.0

var materials: Array[ShaderMaterial] = []
var crown: CrownVoiceSystem
var reduced_motion := false
var visual_time := 0.0

static func make_material(accent: Color, restored := 1.0, crack_level := CRACK_LEVEL) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	for parameter in BodyFracture.MATERIAL_PARAMETERS:
		material.set_shader_parameter(parameter, BodyFracture.CRYSTAL.get_shader_parameter(parameter))
	material.set_shader_parameter("accent", accent)
	material.set_shader_parameter("crack_level", crack_level)
	material.set_shader_parameter("restored", restored)
	material.set_shader_parameter("visual_time", 0.0)
	material.set_shader_parameter("rest_from_world", Transform3D.IDENTITY)
	return material

static func attach(body: ProtagonistBody, colors: Array, source: CrownVoiceSystem = null) -> KintsugiFlow:
	body.set_fracture_level(0)
	var fracture := body.fracture as BodyFracture
	var old_flow := body.get_node_or_null("KintsugiFlow")
	if old_flow != null:
		body.remove_child(old_flow)
		old_flow.queue_free()
	var flow := KintsugiFlow.new()
	flow.name = "KintsugiFlow"
	flow.crown = source
	body.add_child(flow)
	var index := 0
	for part: String in fracture.source_meshes:
		var entry: Dictionary = fracture.source_meshes[part]
		var material := make_material(colors[index % colors.size()], 1.0, CRACK_LEVEL)
		entry.node.mesh = entry.original_mesh
		entry.node.material_override = material
		entry.node.material_overlay = null
		flow.materials.append(material)
		index += 1
	fracture._apply_grip()
	fracture._update_pose()
	flow.refresh()
	return flow

func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
func _process(delta: float) -> void:
	visual_time += delta
	refresh()
func refresh() -> void:
	var reduce := reduced_motion or (is_instance_valid(crown) and crown.reduced_motion)
	for material in materials:
		material.set_shader_parameter("visual_time", visual_time)
		material.set_shader_parameter("reduced_motion", reduce)
