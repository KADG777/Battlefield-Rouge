class_name WrathEmbers
extends Node3D
## Three-second physical molten obsidian slag & ember fissure patch; damage is local and wall-occluded.
var manager: BoonManager
var remaining := 3.0
var _tick_left := 0.5
var _depth := 2
var _scorch_mat: ShaderMaterial
var _slag_mat: ShaderMaterial
var _spark_timer := 0.0


static func create(owner_manager: BoonManager, point: Vector3, normal: Vector3, depth: int) -> WrathEmbers:
	var patch := WrathEmbers.new()
	patch.name = "WrathEmbersPatch"
	patch.manager = owner_manager
	patch._depth = depth
	owner_manager.player.get_parent().add_child(patch)
	patch.global_position = point + normal * 0.03
	return patch


func _ready() -> void:
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var seed_val := fmod(absf(global_position.x * 5.3 + global_position.z * 3.9), 22.0)

	# Smoldering volcanic scorch fissure pool on the stone floor.
	var scorch := MeshInstance3D.new()
	scorch.mesh = BoonVfxStyle.ground_quad(1.15)
	_scorch_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_POOL, {
		"fade": 1.0,
		"seed_offset": seed_val,
		"pool_deep": Color(0.10, 0.015, 0.008, 1.0),
		"pool_caustic": Color(1.0, 0.34, 0.06, 1.0),
		"intensity": 1.35 if not is_prism else 1.75,
	})
	scorch.material_override = _scorch_mat
	scorch.position.y = 0.02
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(scorch)

	# Clustered jagged volcanic obsidian slag shards glowing along internal magma cracks.
	_slag_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_CRYSTAL_PROJ, {
		"time_offset": seed_val,
		"obsidian_color": Color(0.028, 0.010, 0.008, 1.0),
		"vein_color": Color(1.0, 0.28, 0.05, 1.0),
		"rim_color": Color(1.0, 0.80, 0.34, 1.0),
		"vein_scale": 5.8,
		"vein_width": 0.34,
		"emission_strength": 2.4 if not is_prism else 3.3,
		"roughness_val": 0.28,
	})
	var layouts := [
		[Vector3(0.0, 0.24, 0.0), Vector3(0.12, 0.4, -0.08), 0.14, 0.68],
		[Vector3(-0.32, 0.18, 0.18), Vector3(-0.28, 1.2, 0.36), 0.11, 0.52],
		[Vector3(0.30, 0.20, -0.14), Vector3(0.24, 2.3, -0.32), 0.12, 0.56],
		[Vector3(-0.14, 0.14, -0.28), Vector3(-0.34, 3.8, -0.22), 0.09, 0.42],
		[Vector3(0.22, 0.13, 0.26), Vector3(0.30, 5.1, 0.26), 0.09, 0.38],
	]
	for entry in layouts:
		var shard := MeshInstance3D.new()
		shard.mesh = BoonVfxStyle.faceted_crystal_mesh(float(entry[2]), float(entry[3]), 5, true, 0.36)
		shard.material_override = _slag_mat
		shard.position = entry[0] as Vector3
		shard.rotation = entry[1] as Vector3
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shard)

	# Initial upward rising cinder embers.
	BoonVfxParticles.spawn_burst(
		self, Vector3(0.0, 0.14, 0.0), 10 if not is_prism else 15, 0.95,
		0.25, 0.95, 1.1, 2.6, -0.6, 0.042,
		Color(1.0, 0.82, 0.36, 0.92), WrathBoons.COLOR, 2.6 if not is_prism else 3.5,
		seed_val, 0.42, 1.8, 1.6)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(manager):
		queue_free()
		return
	var active_delta := minf(delta, remaining)
	remaining -= active_delta
	_tick_left -= active_delta
	_spark_timer += active_delta
	if _spark_timer >= 0.45 and remaining > 0.35:
		_spark_timer = 0.0
		BoonVfxParticles.spawn_burst(
			self, Vector3(0.0, 0.12, 0.0), 6, 0.65,
			0.18, 0.72, 1.0, 2.2, -0.7, 0.036,
			Color(1.0, 0.78, 0.32, 0.88), WrathBoons.COLOR, 2.4,
			remaining * 17.0, 0.38, 1.6, 1.5)
	if _scorch_mat != null:
		_scorch_mat.set_shader_parameter("fade", clampf(remaining / 0.75, 0.0, 1.0))
	if _slag_mat != null and remaining < 0.65:
		_slag_mat.set_shader_parameter("dissolve", clampf(1.0 - remaining / 0.65, 0.0, 0.98))
	while _tick_left <= 0.000001:
		_tick_left += 0.5
		manager.aoe(global_position, 2.4, 8.0, {"tag": &"wrath_embers", "proc_depth": _depth})
	if remaining <= 0.000001:
		queue_free()
