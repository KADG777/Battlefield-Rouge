extends "res://environments/wrath/kiln_spillway.gd"
## Small tap streams use the kiln's solid, closed flow mesh and cooling clock.
## All mouths sit over the existing recessed pools, below the crossing decks.


var fire := ShaderMaterial.new()


func _ready() -> void:
	_melt.shader = MELT
	fire.shader = preload("res://assets/materials/wrath_terrace_fire.gdshader")


func _process(delta: float) -> void:
	super(delta)
	fire.set_shader_parameter("furnace_time", _flow_time)


func set_deprivation(active: bool) -> void:
	super(active)
	fire.set_shader_parameter("heat", 0.0 if active else 1.0)


func pour(mouth: Transform3D) -> void:
	for i in 2:
		var x := -0.12 if i == 0 else 0.4
		var spread := 1.07 if i == 0 else 0.92
		var spine := PackedVector3Array([
			mouth * Vector3(x, -0.06, 0.14),
			mouth * Vector3(x, -0.09, 0.66),
			mouth * Vector3(x, -0.17, 0.88),
			mouth * Vector3(x * 1.07, -0.48, spread + 0.14),
			mouth * Vector3(x * 1.17, -0.97, spread + 0.3),
			mouth * Vector3(x * 1.28, -1.4, spread + 0.42),
		])
		var widths := PackedFloat32Array([0.94, 0.94, 0.91, 0.82, 0.7, 1.05]) if i == 0 else PackedFloat32Array([0.23, 0.22, 0.19, 0.14, 0.11, 0.2])
		_cast_flow(self, spine, widths, mouth.basis.x)
