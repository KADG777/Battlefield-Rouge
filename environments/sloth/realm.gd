class_name SlothRealm
extends Node3D
## Generated maps instantiate this passive environment. Narrative state is injected.
@export var boss_arena := false
@export_range(0,1) var chamber_style := 0
@export var counterweight_yard := false
const TERRACE_HEIGHT := 1.25
const YARD_LINES := [17.0, -16.0]
const YARD_SIZE := Vector2(64, 100)
var rest_zones: Array[Node3D] = []
var rest_lights: Array[OmniLight3D] = []
var rings: Array[Node3D] = []
var rest_enabled := true
var deprived := false
var audio_managed := false
var clock_bpm := 0.0
var clock_ticks := 0
var _clock_left := 0.0
var _clock_audio: AudioStreamPlayer3D
var _industrial_audio: AudioStreamPlayer3D
var _stone: Material
var _clockwork: SlothClockwork
var _worksite: SlothWorksite
var _rest_materials: Array[StandardMaterial3D] = []
var player: Player
var void_fall: RealmVoid

func _ready() -> void:
	var preset := MonumentOptics.realm_preset("sloth")
	_stone = MonumentOptics.make_stone_material(preset["wall"], false)
	var dark := MonumentOptics.make_obsidian_material(preset["obsidian_color"])
	var paving := MonumentOptics.make_stone_material(preset["floor"], true)
	var trim := MonumentOptics.make_trim_material(preset["trim_color"])
	var size := YARD_SIZE if counterweight_yard else Vector2(40, 48)
	box(self,Vector3(0,-0.6,0),Vector3(size.x,1.2,size.y),paving,true)
	# Physical edges define the walkable floor. Scenery never enters navigation.
	for side in [-1.0,1.0]:
		box(self,Vector3(side*size.x*0.5,-0.1,0),Vector3(0.3,0.8,size.y),_stone,true)
		box(self,Vector3(0,-0.1,side*size.y*0.5),Vector3(size.x,0.8,0.3),_stone,true)
		for z in [-17.0,-7.0,5.0,17.0]:
			var tower := box(self,Vector3(side*17,3.5,z),Vector3(2.5,7,2.7),_stone,true)
			box(tower,Vector3(0,4.3,0),Vector3(3.6,0.5,3.6),_stone,false)
	# The central causeway keeps its original elevation and door distance.
	if not boss_arena:
		_build_terraces()
	else:
		for side in [-1.0,1.0]:
			box(self,Vector3(side*10,0.65,-8),Vector3(3.5,1.3,3.5),_stone,true)
	for side in [-1.0,1.0]:
		_build_rest(Vector3(side*13,0,12), dark)
	_worksite = SlothWorksite.new()
	_worksite.name = "ClockRepairYard"
	add_child(_worksite)
	_worksite.build(chamber_style, boss_arena, _stone, counterweight_yard)
	_clockwork = SlothClockwork.new()
	_clockwork.name = "SuspendedClockwork"
	add_child(_clockwork)
	_clockwork.build(boss_arena, chamber_style, counterweight_yard)
	rings.assign(_clockwork.rings)
	MonumentOptics.apply_monument_override(_worksite, _stone, paving, trim, dark)
	MonumentOptics.apply_monument_override(_clockwork, _stone, paving, trim, dark)
	if counterweight_yard:
		preload("res://environments/sloth/long_court.gd").new().build(self, _stone, trim, dark)
	if not boss_arena:
		var dial := _clockwork.get_node("SuspendedMeridian") as Node3D
		preload("res://environments/sloth/meridian.gd").new().build(self, dial.transform, counterweight_yard)
	var mist := CPUParticles3D.new()
	mist.name = "StillAmberMist"
	mist.amount = 42
	mist.lifetime = 14
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(size.x * 0.5 - 2,0.3,size.y * 0.5 - 2)
	mist.position.y = 0.35
	mist.direction = Vector3(1,0,0)
	mist.spread = 10
	mist.initial_velocity_min = 0.025
	mist.initial_velocity_max = 0.055
	mist.gravity = Vector3.ZERO
	var mote := SphereMesh.new()
	mote.radius = 0.045
	mote.height = 0.09
	mote.radial_segments = 4
	mote.rings = 2
	mote.material = material(Color(0.9,0.57,0.22,0.2),0,1,0.2)
	mist.mesh = mote
	add_child(mist)
	_clock_audio = AudioStreamPlayer3D.new()
	_clock_audio.name = "RunawayClock"
	_clock_audio.stream = clock_tone()
	_clock_audio.unit_size = 22
	_clock_audio.volume_db = -9
	_clock_audio.position = Vector3(0,8,-16)
	add_child(_clock_audio)
	_industrial_audio = AudioStreamPlayer3D.new()
	_industrial_audio.name = "IndustrialHum"
	_industrial_audio.stream = industrial_tone()
	_industrial_audio.unit_size = 30
	_industrial_audio.volume_db = -15
	add_child(_industrial_audio)
	set_deprivation(deprived)
	_install_void()

func _build_terraces() -> void:
	var trim := material(Color("b18c56"),0.53,0.37)
	for side in [-1.0,1.0]:
		var x: float = side * 12.4
		var z := _terrace_z(side)
		var terrace := box(self,Vector3(x,TERRACE_HEIGHT * 0.5,z),Vector3(6.8,TERRACE_HEIGHT,7.6),_stone,true)
		terrace.name = "WestTerrace" if side < 0.0 else "EastTerrace"
		for end in [-1.0,1.0]:
			var angle: float = atan2(TERRACE_HEIGHT,4.5) * end
			var ramp_length := Vector2(TERRACE_HEIGHT,4.5).length()
			var center := Vector3(x,TERRACE_HEIGHT * 0.5 - cos(angle) * 0.22,z + end * 6.05 - sin(angle) * 0.22)
			var ramp := box(self,center,Vector3(4.8,0.44,ramp_length + 0.16),_stone,true)
			ramp.name = "TerraceRamp"
			ramp.rotation.x = angle
		# Two separate plinths provide cover without sealing either approach.
		for corner in [-1.0,1.0]:
			var cover := box(self,Vector3(x + side * 1.9,TERRACE_HEIGHT + 0.75,z + corner * 2.45),Vector3(1.9,1.5,1.55),_stone,true)
			box(cover,Vector3(0,0.80,0),Vector3(1.96,0.06,1.61),trim,false)
			box(cover, Vector3(0, -0.54, 0), Vector3(1.93, 0.13, 1.60), trim, false)
			for face: float in [-1.0, 1.0]:
				box(cover, Vector3(0, 0.31, face * 0.783), Vector3(1.75, 0.046, 0.025), trim, false)
				box(cover, Vector3(0, 0.07, face * 0.786), Vector3(0.26, 0.34, 0.035), trim, false)
		box(self,Vector3(x - side * 3.37,TERRACE_HEIGHT * 0.76,z),Vector3(0.075,0.12,7.6),trim,false)
		var link_z := z + (1.2 if (side < 0.0 and chamber_style == 0) else 0.0)
		var high_pt := Vector3(x - side * 2.1, TERRACE_HEIGHT, link_z)
		var low_pt := Vector3(x - side * 4.5, 0.0, link_z)
		var link_tag := "WestTerrace" if side < 0.0 else "EastTerrace"
		GroundLocomotion3D.add_elevation_link_pair(self, link_tag, high_pt, low_pt, true)
	for index in 3:
		var side := -1.0 if (index + chamber_style) % 2 == 0 else 1.0
		var z := 6.0 - index * 9.25
		var screen := box(self,Vector3(side*6.0,0.66,z),Vector3(2.15,1.32,1.22),_stone,true)
		screen.rotation.y = side * 0.16
		box(screen,Vector3(0,0.695,0),Vector3(2.23,0.06,1.32),trim,false)
		box(screen, Vector3(0, -0.48, 0), Vector3(2.20, 0.092, 1.30), trim, false)

func _terrace_z(side: float) -> float:
	if chamber_style == 0:
		return -2.0 if side < 0.0 else 0.0
	return 3.0 if side < 0.0 else -5.0

func charge_mage_spawn() -> Vector3:
	return Vector3(0.0, 0.08, 26.0) if counterweight_yard else Vector3(3.0, 0.08, -1.0)


func guard_positions() -> Array[Vector3]:
	var points: Array[Vector3] = [
		Vector3(-7.8,0.08,3), Vector3(7.7,0.08,-6), Vector3(0,0.08,-12),
		Vector3(12.4,TERRACE_HEIGHT + 0.08,_terrace_z(1.0)),
	]
	if chamber_style == 1:
		points.append(Vector3(-12.4,TERRACE_HEIGHT + 0.08,_terrace_z(-1.0)))
		points.append(Vector3(-12,0.08,-13))
	points.append(Vector3(-9,0.08,-8))
	return points

## Wave reinforcement pool: sunken court plus both terraces. Guard positions
## keep their authored layout; this pool only feeds multi-wave scheduling.
func wave_spawn_points() -> Array[Vector3]:
	if counterweight_yard:
		return [
			Vector3(-8,0.08,27), Vector3(8,0.08,28), Vector3(-2,0.08,23),
			Vector3(13,0.08,34), Vector3(-15,0.08,25), Vector3(10,0.08,24),
		]
	var points: Array[Vector3] = [
		Vector3(-7.8,0.08,3), Vector3(7.7,0.08,-6), Vector3(0,0.08,-12),
		Vector3(12.4,TERRACE_HEIGHT + 0.08,_terrace_z(1.0)),
		Vector3(-12.4,TERRACE_HEIGHT + 0.08,_terrace_z(-1.0)),
		Vector3(-12,0.08,-13), Vector3(-9,0.08,-8),
		Vector3(9,0.08,8), Vector3(0,0.08,-18),
	]
	return points


func middle_spawn_points() -> Array[Vector3]:
	return [
		Vector3(-7.8,0.08,3), Vector3(7.7,0.08,-6), Vector3(0,0.08,-8.75),
		Vector3(-12.4,TERRACE_HEIGHT + 0.08,3), Vector3(12.4,TERRACE_HEIGHT + 0.08,-5),
		Vector3(-9.7,0.08,-10), Vector3(10,0.08,4),
	]


func rear_spawn_points() -> Array[Vector3]:
	return [
		Vector3(-14,0.08,-29), Vector3(-8,0.08,-34), Vector3(-4,0.08,-28),
		Vector3(0,0.08,-38), Vector3(5,0.08,-34), Vector3(10,0.08,-27),
		Vector3(15,0.08,-36), Vector3(18,0.08,-31),
	]


func _build_rest(pos: Vector3,dark: Material) -> void:
	var area := Node3D.new()
	area.name = "RestZone%d" % rest_zones.size()
	area.position = pos
	add_child(area)
	var mat := material(Color(0.92,0.59,0.22),0.1,0.6,0.8)
	_rest_materials.append(mat)
	box(area,Vector3(0,0.04,0),Vector3(4,0.08,3.5),mat,false)
	var bench := box(area,Vector3(0,0.45,-0.8),Vector3(3,0.9,0.8),_stone,true)
	box(bench, Vector3(0, 0.34, 0.408), Vector3(2.68, 0.11, 0.025), dark, false)
	box(bench, Vector3(0, 0.468, 0), Vector3(3.05, 0.055, 0.85), _stone, false)
	torus(area,Vector3(0,0.11,0),1.6,0.05,mat)
	var light := OmniLight3D.new()
	light.position.y = 1.3
	light.light_color = Color(1,0.62,0.24)
	light.light_energy = 1.8
	light.omni_range = 5
	area.add_child(light)
	rest_zones.append(area)
	rest_lights.append(light)
	area.set_meta("rest_radius",1.7)

func set_audio_managed(value: bool) -> void:
	audio_managed = value
	set_deprivation(deprived)

func set_deprivation(active: bool) -> void:
	deprived = active
	rest_enabled = not active
	clock_bpm = 148.0 if active else 0.0
	if is_instance_valid(_clockwork):
		_clockwork.deprived = active
	for light in rest_lights:
		light.light_energy = 0.0 if active else 1.8
	for mat in _rest_materials:
		mat.albedo_color = Color(0.035,0.03,0.025) if active else Color(0.92,0.59,0.22)
		mat.emission_energy_multiplier = 0.0 if active else 0.8
	if is_instance_valid(_industrial_audio):
		if active and not audio_managed:
			_industrial_audio.play()
		else:
			_industrial_audio.stop()
	if (not active or audio_managed) and is_instance_valid(_clock_audio):
		_clock_audio.stop()

func _physics_process(delta: float) -> void:
	if not deprived:
		return
	_clock_left -= delta
	while _clock_left <= 0.0:
		_clock_left += 60.0/clock_bpm
		clock_ticks += 1
		if not audio_managed: _clock_audio.play()

## 坠落边界：玩家掉出去扣 30 点生命并回到上次稳定平台，敌人掉出去直接死。
func set_player(value: Player) -> void:
	player = value
	if is_instance_valid(void_fall):
		void_fall.setup(value)


func player_spawn() -> Vector3:
	return Vector3(0, 0, 43 if counterweight_yard else 16)


func exit_position() -> Vector3:
	return Vector3(0, 0, -44 if counterweight_yard else -20)


func _install_void() -> void:
	void_fall = RealmVoid.new()
	void_fall.name = "VoidFall"
	void_fall.spawn_fallback = player_spawn()
	add_child(void_fall)
	if is_instance_valid(player):
		void_fall.setup(player)


func _exit_tree() -> void:
	for audio in [_clock_audio,_industrial_audio]:
		if is_instance_valid(audio):
			audio.stop()
			audio.stream = null

static func material(color: Color,metallic: float,roughness: float,emission := 0.0) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.metallic = metallic
	result.roughness = roughness
	if color.a < 1:
		result.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	result.emission_enabled = emission>0
	result.emission = color
	result.emission_energy_multiplier = emission
	return result

static func box(parent: Node3D,pos: Vector3,size: Vector3,mat: Material,solid: bool) -> Node3D:
	var holder := StaticBody3D.new() if solid else Node3D.new()
	holder.position = pos
	parent.add_child(holder)
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	mesh.mesh = shape
	mesh.material_override = mat
	holder.add_child(mesh)
	if solid:
		(holder as StaticBody3D).collision_layer = CollisionLayers.WORLD
		(holder as StaticBody3D).collision_mask = 0
		holder.add_to_group("navigation_geometry")
		var collision := CollisionShape3D.new()
		var collision_shape := BoxShape3D.new()
		collision_shape.size = size
		collision.shape = collision_shape
		holder.add_child(collision)
		GroundLocomotion3D.attach_solid_pillar_nav_blocker(holder, size, size.y <= 2.35)
	return holder

static func torus(parent: Node3D,pos: Vector3,radius: float,width: float,mat: Material) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius-width
	mesh.outer_radius = radius+width
	mesh.rings = 48
	mesh.ring_segments = 6
	result.mesh = mesh
	result.material_override = mat
	result.position = pos
	parent.add_child(result)
	return result

static func line(parent: Node3D,a: Vector3,b: Vector3,width: float,mat: Material) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = width
	mesh.bottom_radius = width
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 5
	result.mesh = mesh
	result.material_override = mat
	result.position = (a+b)*0.5
	parent.add_child(result)
	var up := (b-a).normalized()
	var side := up.cross(Vector3.FORWARD)
	if side.length_squared()<0.001:
		side = up.cross(Vector3.RIGHT)
	side = side.normalized()
	result.basis = Basis(side,up,side.cross(up).normalized())
	return result

static func clock_tone() -> AudioStreamWAV:
	return _tone(0.09,false)

static func industrial_tone() -> AudioStreamWAV:
	var wav := _tone(1.0,true)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = wav.data.size()/2
	return wav

static func _tone(duration: float,low: bool) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var data := PackedByteArray()
	var count := int(duration*22050)
	data.resize(count*2)
	for i in count:
		var t := float(i)/22050
		var value := (sin(TAU*48*t)*0.15 + sin(TAU*96*t)*0.06) if low else \
			(sin(TAU*1700*t)+sin(TAU*2700*t)*0.4)*exp(-t*65)*0.35
		data.encode_s16(i*2,int(clampf(value,-1,1)*32767))
	wav.data = data
	return wav
