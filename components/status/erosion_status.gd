class_name ErosionStatus
extends Node3D
## Refreshing five-layer water erosion. Explicit fixed-interval accumulator
## keeps damage identical under different render frame partitions.
signal pulse(status: ErosionStatus, layers: int)
signal saturated(status: ErosionStatus)
signal expired(status: ErosionStatus)
const CYAN := Color(0.12, 0.65, 0.95)
var target: Node3D
var layers := 0
var remaining := 5.0
var duration := 5.0
var interval := 0.5
var _until_tick := 0.5
var active := true
var _crystals: Array[MeshInstance3D] = []
var _crystal_mat: ShaderMaterial
var _rift_ring: MeshInstance3D
var _rift_mat: ShaderMaterial
var _anim_t := 0.0


func setup(victim: Node3D, seconds: float, cadence: float) -> void:
	target = victim
	duration = seconds
	remaining = seconds
	interval = cadence
	_until_tick = cadence
	position = Vector3(0, 1.05, 0)


func add_layers(amount: int) -> void:
	var previous := layers
	layers = clampi(layers + amount, 0, 5)
	remaining = duration
	_update_visual()
	if previous < 5 and layers == 5:
		saturated.emit(self)


func advance(delta: float) -> void:
	if not active or not is_inside_tree() or get_tree().paused:
		return
	var step := minf(maxf(delta, 0.0), remaining)
	remaining -= step
	_until_tick -= step
	while _until_tick <= 0.000001 and active:
		_until_tick += interval
		pulse.emit(self, layers)
	if remaining <= 0.000001 and active:
		active = false
		expired.emit(self)
		queue_free()


func cancel() -> void:
	active = false
	visible = false
	queue_free()


func _ready() -> void:
	var surge := EnemyVfxStyle.preset_surge()
	_crystal_mat = EnemyVfxStyle.make_status_material(
		0, CYAN, Color(0.78, 0.97, 1.0), 0.85
	)
	# Five clinging crystalline fracture clusters wrapping the enemy torso/shoulders
	for index in 5:
		var cluster := MeshInstance3D.new()
		cluster.name = "ErosionGrowth_%d" % index
		var h := 0.34 + float(index % 3) * 0.12
		cluster.mesh = EnemyVfxStyle.crystal_spire_mesh(0.085, h, 5)
		cluster.material_override = _crystal_mat
		var angle := float(index) * TAU / 5.0 + 0.35
		var y_off := lerpf(-0.42, 0.34, float(index) / 4.0)
		var radial := 0.30 if surge < 0.5 else 0.33
		cluster.position = Vector3(cos(angle) * radial, y_off, sin(angle) * radial)
		# Jut outward and upward like parasitic abyssal crystal veins erupting from the host
		cluster.rotation = Vector3(sin(angle) * 0.68, -angle, -cos(angle) * 0.68)
		cluster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cluster)
		_crystals.append(cluster)

		# Secondary side splinter fused into the cluster root
		var splinter := MeshInstance3D.new()
		splinter.mesh = EnemyVfxStyle.crystal_spire_mesh(0.055, h * 0.62, 4)
		splinter.material_override = _crystal_mat
		splinter.position = Vector3(0.04, 0.02, 0.03)
		splinter.rotation = Vector3(0.45, 1.1, -0.35)
		splinter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cluster.add_child(splinter)

	# Creeping erosion ring hugging the host's base
	_rift_ring = MeshInstance3D.new()
	_rift_ring.name = "ErosionSeepRing"
	var disc := PlaneMesh.new()
	disc.size = Vector2(1.35, 1.35)
	_rift_ring.mesh = disc
	_rift_mat = EnemyVfxStyle.make_shockwave_material(
		3, CYAN, Color(0.76, 0.96, 1.0), Color(0.008, 0.025, 0.052), 0.44
	)
	_rift_ring.material_override = _rift_mat
	_rift_ring.position = Vector3(0.0, -0.98, 0.0)
	_rift_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rift_ring)
	_update_visual()


func _process(delta: float) -> void:
	if not active or layers <= 0:
		return
	_anim_t += delta
	var sat_boost := 1.25 if layers >= 5 else 1.0
	if is_instance_valid(_rift_ring):
		_rift_ring.rotation.y += delta * (0.9 + float(layers) * 0.25)
		var pulse_s := (0.65 + float(layers) * 0.11) * (1.0 + 0.05 * sin(_anim_t * 5.0)) * sat_boost
		_rift_ring.scale = Vector3(pulse_s, 1.0, pulse_s)


func _update_visual() -> void:
	if _crystal_mat != null:
		_crystal_mat.set_shader_parameter("intensity", clampf(float(layers) / 5.0, 0.25, 1.0))
	for index in _crystals.size():
		var visible_layer := index < layers
		_crystals[index].visible = visible_layer
		if visible_layer:
			var growth := 0.82 + 0.08 * float(layers)
			_crystals[index].scale = Vector3.ONE * growth
	if is_instance_valid(_rift_ring):
		_rift_ring.visible = layers > 0
