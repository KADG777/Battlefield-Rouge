extends Node3D
## An unloading court, slag channel and raised furnace throat built as one arena.

const WIDTH := 72.0
const IRONWORK := preload("res://environments/wrath/kiln_ironwork.gd")
const LENGTH := 108.0
const NEAR_BANK := -6.0
const FAR_BANK := -11.0
const TRENCH_FLOOR := -0.65
const TRENCHES := [Vector2(-29.0,-17.0), Vector2(-11.0,5.0), Vector2(11.0,29.0)]
const BEDS: Array[Vector4] = [
	Vector4(-23.0,-8.5,5.7,2.25), Vector4(-3.0,-8.5,7.5,2.27), Vector4(20.0,-8.5,8.55,2.23),
]
const POOLS := [
	[Vector3(-8,0.08,22),Vector3(8,0.08,23),Vector3(-20,0.08,20),Vector3(2,0.08,18),
		Vector3(27.5,0.08,20),Vector3(-3,0.08,27),Vector3(12.9,0.08,13),Vector3(-15.8,0.08,12),
		Vector3(6,0.08,29),Vector3(-12.7,0.08,35.2)],
	[Vector3(0,0.08,-2),Vector3(14,0.08,-2),Vector3(-20,0.08,-1),Vector3(20,0.08,-14),
		Vector3(-7,0.08,-15),Vector3(5,0.08,-14),Vector3(-7,0.08,1),Vector3(-22,0.08,-15),
		Vector3(-14,2.18,-10),Vector3(8,0.08,-12.9),Vector3(32,2.53,-4),Vector3(-24,0.08,-19)],
	[Vector3(-6,0.08,-34),Vector3(11,2.28,-33),Vector3(-20,0.08,-33),Vector3(22,0.08,-36),
		Vector3(3,2.28,-31),Vector3(-14,0.08,-40),Vector3(16,0.08,-39),Vector3(-7,0.08,-27),
		Vector3(2,0.08,-45.6),Vector3(24,0.08,-28),Vector3(-22,0.08,-25),Vector3(-18,0.08,-37.6)],
]

var paving: Material
var _fittings: IRONWORK
var _clinker: Material
var _ceramic: Material
var _ash: Material
var _iron: Material
var _copper: Material
var _hearth: StandardMaterial3D
var _coal: StandardMaterial3D
var _lamps: Array[OmniLight3D] = []
var _sparks: Array[CPUParticles3D] = []
var _detail_batches: Dictionary = {}


static func wave_points(wave: int) -> Array[Vector3]:
	var points: Array[Vector3] = []
	points.assign(POOLS[wave])
	return points


func _ready() -> void:
	_clinker = MonumentOptics.make_stone_material({
		"stone_albedo": Color("68524e"), "dark_albedo": Color("292022"),
		"crack_density": 0.28, "carved_frame_enabled": false, "court_inlay_enabled": false,
	}, true)
	_ceramic = MonumentOptics.make_stone_material({
		"stone_albedo": Color("a59e99"), "dark_albedo": Color("312b33"),
		"crack_density": 0.30, "carved_frame_enabled": false,
	}, false)
	_ash = MonumentOptics.make_stone_material({
		"stone_albedo": Color("574b4f"), "dark_albedo": Color("231a20"),
		"crack_density": 0.42, "carved_frame_enabled": false,
	}, false)
	_iron = _stone(Color("30252a"), 0.67, 0.47)
	_copper = _stone(Color("a46e46"), 0.51, 0.58)
	_hearth = _stone(Color("c34a22"), 0.47)
	_hearth.emission_enabled = true
	_hearth.emission = Color("ff5722")
	_hearth.emission_energy_multiplier = 1.7
	_coal = _stone(Color("722d26"), 0.60)
	_coal.emission_enabled = true
	_coal.emission = Color("ff381b")
	_coal.emission_energy_multiplier = 0.92
	_fittings = IRONWORK.new(_coal)
	_build_floor()
	_build_courts()
	_build_loading_hoist()
	_build_slag_mills()
	_build_furnace()
	_build_skyline()
	_fittings.flush(self)
	_flush_details()


func _build_floor() -> void:
	var half_width := WIDTH * 0.5
	var half_length := LENGTH * 0.5
	_floor_strip("UnloadingCourt", -half_width, half_width, NEAR_BANK, half_length)
	_floor_strip("ThroatCourt", -half_width, half_width, -half_length, FAR_BANK)
	var edge := -WIDTH * 0.5
	for i in TRENCHES.size():
		var slot: Vector2 = TRENCHES[i]
		_floor_strip("DryChannelCrossing", edge, slot.x, FAR_BANK, NEAR_BANK)
		var slag_bed := _block("SlagChannelBed", Vector3((slot.x + slot.y) * 0.5,TRENCH_FLOOR - 0.18,-8.5),
			Vector3(slot.y - slot.x,0.36,5.0),_ash,false)
		slag_bed.set_meta("walkable_surface", false)
		slag_bed.set_meta("lava_hazard", true)
		_guard_channel(slot)
		for bank: float in [NEAR_BANK, FAR_BANK]:
			_detail(Vector3((slot.x+slot.y)*0.5,0.077,bank),Vector3(slot.y-slot.x,0.16,0.34),_iron)
			for index in floori((slot.y-slot.x)/1.35):
				var x := slot.x + 0.52 + index * 1.35
				_detail(Vector3(x,0.11,bank),Vector3(0.25,0.105,0.61),_copper)
		edge = slot.y
	_floor_strip("EastBankWalk", edge, WIDTH * 0.5, FAR_BANK, NEAR_BANK)

	# Different elevations create a covered detour, a bridge and a back route.
	_deck("WestTransferBridge",-14.0,5.8,[
		Vector2(10,0.002),Vector2(1,2.1),Vector2(-15,2.1),Vector2(-22,0.002)])
	_deck("EastLoadingTerrace",18.0,7.2,[
		Vector2(32,0.002),Vector2(24.3,1.45),Vector2(16.6,1.45),Vector2(8.5,0.002)])
	_deck("FurnaceThroat",7.0,10.8,[
		Vector2(-22,0.002),Vector2(-29,2.2),Vector2(-38,2.2),Vector2(-44,0.002)])
	_deck("EastTrenchBypass",32.0,4.65,[
		Vector2(9.0,0.002),Vector2(-0.5,2.45),Vector2(-17,2.45),Vector2(-26,0.002)])
	_deck("AnnealingTerrace",-27.2,6.5,[
		Vector2(-22.2,0.002),Vector2(-31,1.85),Vector2(-40,1.85),Vector2(-47,0.002)])
	_build_elevation_nav_links()

	for side: float in [-1.0,1.0]:
		_block("CeramicBank",Vector3(side*(half_width-0.35),2.15,0),Vector3(0.7,4.3,LENGTH),_ash)
		for level: float in [3.47, 4.04]:
			_detail(Vector3(side * (half_width - 0.87), level, 0), Vector3(0.38, 0.37, LENGTH), _iron)
			_detail(Vector3(side * (half_width - 1.07), level, 0), Vector3(0.064, 0.077, LENGTH), _copper)
		for index in 9:
			var z := -47.0 + index * 11.45
			var x := side * (half_width-1.37)
			_block("WallRib",Vector3(x,3.15,z),Vector3(2.45,6.3,2.4),_ash)
			_detail(Vector3(x-side*1.15,2.8,z),Vector3(0.20,3.95,1.20),_ceramic)
			_detail(Vector3(x,5.82,z),Vector3(2.81,0.22,2.65),_copper)
			_detail(Vector3(x - side * 1.24, 5.22, z), Vector3(0.18, 0.79, 1.4), _iron)
			for slit in range(-1, 2):
				_detail(Vector3(x - side * 1.35, 5.22, z + slit * 0.36), Vector3(0.092, 0.48, 0.11), _coal)
		_block("ClosingEndWall",Vector3(0,1.5,side*(half_length-0.4)),Vector3(WIDTH-0.5,3.0,0.8),_ash)


func _guard_channel(slot: Vector2) -> void:
	var center := Vector3((slot.x + slot.y) * 0.5, 1.1, (NEAR_BANK + FAR_BANK) * 0.5)
	var span := Vector3(slot.y - slot.x - 0.08, 4.0, NEAR_BANK - FAR_BANK - 0.08)
	# Affect NavMesh without zero-margin carve so Recast erodes by agent_radius,
	# and clamp top to y = 1.20m (TRENCH_FLOOR + 1.85m) so WestTransferBridge at y = 2.1m stays intact.
	var carver := NavigationObstacle3D.new()
	carver.name = "SlagNavCarver"
	carver.position = Vector3(center.x, TRENCH_FLOOR, center.z)
	carver.affect_navigation_mesh = true
	carver.carve_navigation_mesh = false
	carver.avoidance_enabled = false
	carver.height = 1.85
	var hx := (slot.y - slot.x) * 0.5 + 0.12
	var hz := (NEAR_BANK - FAR_BANK) * 0.5 + 0.12
	carver.vertices = PackedVector3Array([
		Vector3(-hx, 0.0, -hz),
		Vector3(hx, 0.0, -hz),
		Vector3(hx, 0.0, hz),
		Vector3(-hx, 0.0, hz),
	])
	carver.add_to_group("navigation_geometry")
	add_child(carver, true)
	var barrier := StaticBody3D.new()
	barrier.name = "SlagGuardBoundary"
	barrier.collision_layer = CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	barrier.collision_mask = CollisionLayers.NONE
	barrier.set_meta("walkable_surface", false)
	barrier.set_meta("lava_hazard", true)
	barrier.position = center
	var shape := BoxShape3D.new()
	shape.size = span
	_collision(barrier, shape)
	add_child(barrier, true)


func _build_elevation_nav_links() -> void:
	# Dry-bank vertical links only (strictly clear of the slag trenches at z in [-11.0, -6.0]).
	GroundLocomotion3D.add_elevation_link_pair(
		self,
		"WestTransferSouth",
		Vector3(-12.1, 2.1, -1.5),
		Vector3(-9.5, 0.0, -1.5),
		true
	)
	GroundLocomotion3D.add_elevation_link_pair(
		self,
		"WestTransferNorth",
		Vector3(-12.1, 2.1, -13.5),
		Vector3(-9.5, 0.0, -13.5),
		true
	)
	GroundLocomotion3D.add_elevation_link_pair(
		self,
		"EastLoadingTerraceEdge",
		Vector3(15.5, 1.45, 20.5),
		Vector3(12.8, 0.0, 20.5),
		true
	)
	GroundLocomotion3D.add_elevation_link_pair(
		self,
		"FurnaceThroatWest",
		Vector3(2.8, 2.2, -33.5),
		Vector3(0.0, 0.0, -33.5),
		true
	)
	GroundLocomotion3D.add_elevation_link_pair(
		self,
		"FurnaceThroatEast",
		Vector3(11.2, 2.2, -33.5),
		Vector3(14.0, 0.0, -33.5),
		true
	)
	GroundLocomotion3D.add_elevation_link_pair(
		self,
		"AnnealingTerraceEdge",
		Vector3(-25.0, 1.85, -35.5),
		Vector3(-22.2, 0.0, -35.5),
		true
	)


func _build_courts() -> void:
	# Offset masonry prevents one sightline from running through all three fights.
	_buttress("KilnIntake",Vector3(-3.7,0,11.6),Vector3(12.6,5.2,2.5),-0.11)
	_buttress("LateralBaffle",Vector3(14.3,0,6.3),Vector3(8.0,3.25,2.1),0.21)
	_buttress("WestIntakeBaffle",Vector3(-19.8,0,10.8),Vector3(5.0,3.3,2.1),0.1)
	_buttress("FurnaceDivider",Vector3(-1.9,0,-19.4),Vector3(11.0,5.0,2.7),0.12)
	_buttress("EastThroatBaffle",Vector3(17.0,0,-23.6),Vector3(7.4,3.9,2.0),-0.19)
	for spec in [
		[Vector3(-7,0,30.8),Vector3(5.8,2.25,2.1),-0.19],
		[Vector3(8.9,0,32.7),Vector3(4.6,1.9,2.3),0.28],
		[Vector3(-19.7,0,26),Vector3(3.7,2.2,2.4),0.43],
		[Vector3(14,1.45,20.3),Vector3(1.0,1.35,4.2),0.0],
		[Vector3(5.3,0,16),Vector3(1.5,3.2,1.4),-0.14],
		[Vector3(-22.2,0,4.5),Vector3(5.2,2.15,2.3),-0.26],
		[Vector3(3.1,0,-3.5),Vector3(2.6,3.4,1.65),0.28],
		[Vector3(23,0,-2.8),Vector3(4.7,2.4,2.45),0.16],
		[Vector3(-19,0,-13.1),Vector3(2.0,4.8,1.8),-0.21],
		[Vector3(-7.3,0,-13.0),Vector3(3.0,2.35,1.6),0.04],
		[Vector3(13,0,-16.3),Vector3(3.0,2.5,2.1),-0.14],
		[Vector3(-15.5,0,-30.2),Vector3(5.8,3.0,2.3),-0.23],
		[Vector3(19,0,-33),Vector3(4.75,3.4,2.75),0.29],
		[Vector3(7.5,2.2,-33.5),Vector3(1.6,2.2,3.1),0.12],
		[Vector3(-6.8,0,-38),Vector3(3.5,2.3,1.8),0.31],
	]:
		_buttress("BrokenPorcelainCover",spec[0],spec[1],spec[2])
	_rail_markers(0.0,31.0,14.0)
	_rail_markers(7.8,4.4,-5.6)
	_rail_markers(8.2,-11.5,-20.0)
	_brazier(Vector3(-25.8,0,22),1.25)
	_brazier(Vector3(24.9,0,12.7),1.05)
	_brazier(Vector3(16,0,2.9),0.9)
	_brazier(Vector3(-24.4,0,-22.1),1.12)
	_brazier(Vector3(22.8,0,-40.2),1.12)
	for x: float in [-4.3,4.3]:
		_buttress("ExitJamb",Vector3(x,0,-51.5),Vector3(2.2,6.4,2.30),0)
		_block("ExitJambBacking",Vector3(x,3.19,-53.33),Vector3(2.16,6.38,1.38),_ash)
		var side := signf(x)
		_block("FurnacePierShoulder",Vector3(side*6.18,3.18,-52.77),Vector3(1.60,6.36,2.48),_ash)
	_block("FurnaceThroatSill",Vector3(0,0.925,-52.76),Vector3(6.46,1.85,2.48),_iron)
	_solid_collider("FurnaceThroatUpperSeal",Vector3(0,4.15,-52.76),Vector3(6.6,4.6,2.48))
	_detail(Vector3(0,6.32,-51.5),Vector3(8.9,0.96,2.09),_ceramic)
	_detail(Vector3(0,6.18,-50.35),Vector3(7.5,0.18,0.22),_copper)


func _build_loading_hoist() -> void:
	# A side-loaded crane hangs over the first fight, with enough clearance to run beneath.
	for spec in [[Vector3(-22,0,34),8.8],[Vector3(-24,0,21),11.6]]:
		var foot: Vector3 = spec[0]
		var height: float = spec[1]
		_buttress("HoistMasonry",foot,Vector3(2.3,height,2.7),0.11)
		var lattice := foot + Vector3(0,height-0.4,0)
		_strut(lattice,Vector3(-12,11.2,27),0.73,1.30,_iron)
		_strut(lattice-Vector3.UP*2.8,Vector3(-12,11.2,27),0.19,0.22,_copper)
	var start := Vector3(-22,11.4,27)
	var end := Vector3(4.7,10.2,22.5)
	_strut(start,end,0.68,1.17,_iron)
	_strut(start+Vector3.UP*1.36,end+Vector3.UP*1.36,0.19,0.52,_copper)
	for i in 10:
		var a := start.lerp(end,float(i)/10.0)
		var b := start.lerp(end,float(i+1)/10.0)
		_strut(a,b+Vector3.UP*1.36,0.17,0.26,_iron)
	var carriage := start.lerp(end,0.72) + Vector3.DOWN*0.62
	_drum(carriage,0.72,0.58,_copper,Vector3(0,0,PI*0.5))
	for side: float in [-1.0,1.0]:
		_strut(carriage+Vector3.RIGHT*side*0.38,
			Vector3(carriage.x+side*1.31,5.72,carriage.z+0.14),0.086,0.085,_iron)
	var lifted := Vector3(carriage.x,5.46,carriage.z+0.14)
	_fittings.hoist(start, end, carriage, lifted)
	_detail(lifted,Vector3(3.42,0.46,2.38),_iron,Vector3(0.04,0.22,-0.085))
	_detail(lifted-Vector3.UP*0.34,Vector3(2.84,0.34,2.10),_ceramic,Vector3(0.04,0.22,-0.085))
	for y: float in [0.45,1.34]:
		_drum(Vector3(-31.1,y,35.5),1.28,0.62,_iron)
		_drum(Vector3(-31.1,y+0.35,35.5),1.37,0.11,_copper)
		_drum(Vector3(-27.7,y-0.02,38.6),0.94,0.36,_ceramic)
	_buttress("QuenchedIngotRack",Vector3(-30.6,0,34.9),Vector3(4.6,1.2,6.1),0.15)
	_solid_collider("IngotDrumStack",Vector3(-27.7,0.85,38.6),Vector3(1.88,1.70,1.88))
	for row in 3:
		for slot in 4:
			_detail(Vector3(-31.3+slot*0.67,1.17+row*0.25,34.35+0.19*row),
				Vector3(0.53,0.22,1.25),_ceramic,Vector3(0.14*row,0.13,-0.08))


func _build_slag_mills() -> void:
	# The two channels borrow the same molten palette but have different equipment on their banks.
	for x: float in [-23.7,20.2]:
		var side := signf(x)
		var support := Vector3(x+side*2.0,0,-12.5)
		_buttress("MillSideSupport",support,Vector3(2.5,3.75,2.1),side*0.13)
		_strut(support+Vector3.UP*3.4,Vector3(x,3.3,-8.25),0.22,0.62,_iron)
		_drum(Vector3(x,2.4,-8.15),1.24,1.3,_iron,Vector3(PI*0.5,0,0))
		for z: float in [-8.9,-7.41]:
			_drum(Vector3(x,2.4,z),1.39,0.14,_copper,Vector3(PI*0.5,0,0))
		for index in 12:
			var angle := TAU*float(index)/12.0
			_detail(Vector3(x,2.4,-7.36)+Vector3(cos(angle),sin(angle),0)*1.36,
				Vector3(0.28,0.32,0.33),_ash,Vector3(0,0,angle))
		for i in 7:
			var point := Vector3(x-3.1+i*0.62,0.05,-10.8)
			_detail(point,Vector3(0.42+0.14*sin(i),0.25,0.53),_irregular_mill_material(i),
				Vector3(i*0.45,i*0.31,-i*0.18))
	_spark_vent(Vector3(-21.0,-0.52,-8.4),26)
	_spark_vent(Vector3(18.0,-0.52,-8.4),26)


func _irregular_mill_material(index: int) -> Material:
	return _coal if index % 3 == 0 else _ash


func _build_furnace() -> void:
	var center := Vector3(0,9.75,-51.85)
	_fittings.furnace(center)
	# Grounded tiers and an inset circular mouth give this end a shape distinct from the unloading court.
	for side: float in [-1.0,1.0]:
		var x := side * 10.1
		_block("FurnacePier",Vector3(x,7.15,-54.2),Vector3(6.3,16.5,5.4),_ash)
		_solid_collider("FurnacePipeBank",Vector3(side*14.20,7.0,-53.50),Vector3(2.50,14.0,0.96))
		_detail(Vector3(x,15.78,-54.5),Vector3(7.1,0.72,5.92),_copper)
		_detail(Vector3(x,18.3,-54.7),Vector3(4.8,4.8,4.5),_iron)
		for vent in 4:
			var vent_pos := Vector3(x+(vent-1.5)*0.76,13.12,-51.39)
			_detail(vent_pos,Vector3(0.57,3.1,0.21),_iron)
			_detail(vent_pos + Vector3(0,0.14,0.18),Vector3(0.16,2.2,0.14),_coal)
		_strut(Vector3(x+side*1.6,3.15,-51.8),Vector3(side*5.50,11.2,-51.7),0.58,0.68,_ceramic)
		for collar in 4:
			_detail(Vector3(x+side*2.1,3.6+collar*2.15,-51.36),Vector3(0.68,0.17,0.45),_copper)
	_detail(Vector3(0,9.75,-56.15),Vector3(15.3,19.6,3.6),_ash)
	_furnace_ring(center,7.9,6.7,0.33,-0.07,_ceramic)
	_furnace_ring(center,6.66,6.4,0.38,0.26,_copper)
	_furnace_ring(center,6.38,5.37,0.23,-0.79,_iron)
	_furnace_ring(center,5.35,4.86,-0.78,-1.14,_coal)
	_drum(center-Vector3.BACK*1.28,4.87,0.20,_iron,Vector3(PI/2,0,0))
	# Behind the mouth are incandescent baffles, rather than one flat bright disc.
	for i in 9:
		var x := (i-4)*0.97
		var height := 1.88*sqrt(4.6*4.6-x*x)
		_detail(center+Vector3(x,0,-1.11),Vector3(0.48,height,0.20),_coal,Vector3(0,0,0.06))
		_detail(center+Vector3(x-0.09,-0.08,-0.96),Vector3(0.12,height*0.92,0.11),_hearth,Vector3(0,0,0.06))
	for angle_index in 20:
		var a := TAU*float(angle_index)/20.0
		var edge := center+Vector3(sin(a),cos(a),0)*7.68+Vector3.BACK*0.28
		_detail(edge,Vector3(0.46,0.76,0.49),_iron,Vector3(0,0,-a))
		_detail(edge+Vector3.BACK*0.30,Vector3(0.21,0.21,0.15),_copper,Vector3(0,0,-a))
	_glow(center + Vector3.BACK*2.55,20.0,4.5)
	_spark_vent(center + Vector3(0,-3.9,0.84),19)


func _furnace_ring(center: Vector3, outside: float, inside: float, front: float, back: float, material: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		var a := TAU * (i+0.022) / 32.0
		var b := TAU * (i+0.977) / 32.0
		var da := Vector3(cos(a),sin(a),0)
		var db := Vector3(cos(b),sin(b),0)
		var outer_a := center + da*outside + Vector3.BACK*back
		var outer_b := center + db*outside + Vector3.BACK*back
		var inner_a := center + da*inside + Vector3.BACK*front
		var inner_b := center + db*inside + Vector3.BACK*front
		_quad(surface,inner_a,inner_b,outer_b,outer_a)
	surface.generate_normals()
	var model := MeshInstance3D.new()
	model.mesh = surface.commit()
	model.material_override = material
	add_child(model)


func _drum(point: Vector3, radius: float, height: float, material: Material, tilt := Vector3.ZERO) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius*0.98
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.material_override = material
	model.position = point
	model.rotation = tilt
	add_child(model)


func _spark_vent(point: Vector3, amount: int) -> void:
	var vent := CPUParticles3D.new()
	vent.position = point
	vent.amount = amount
	vent.lifetime = 2.0
	vent.direction = Vector3(0,1,0.22)
	vent.spread = 38.0
	vent.initial_velocity_min = 0.35
	vent.initial_velocity_max = 2.35
	vent.gravity = Vector3(0,0.35,0)
	vent.scale_amount_min = 0.02
	vent.scale_amount_max = 0.067
	vent.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	vent.emission_box_extents = Vector3(1.55,0.035,0.37)
	var ember := SphereMesh.new()
	ember.radial_segments = 5
	ember.rings = 2
	vent.mesh = ember
	vent.material_override = _hearth
	vent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(vent)
	_sparks.append(vent)


func _build_skyline() -> void:
	# These arched gantries and suspended kiln moulds are above combat clearance.
	for z: float in [9.2, -35.8]:
		for side: float in [-1.0,1.0]:
			var stagger := 3.6 if side < 0.0 else 0.0
			var foot := Vector3(side*31.8,4.32,z+stagger)
			var shoulder := Vector3(side*22.5,12.0,z+stagger*0.60)
			var crown := Vector3(side*8.7,15.6,z)
			_fittings.arcade(shoulder, crown)
			_strut(foot,shoulder,2.0,2.6,_ash)
			_strut(shoulder,crown,1.75,2.5,_ceramic)
			_strut(foot + Vector3.FORWARD*1.28,crown + Vector3.FORWARD*1.24,0.145,0.145,_copper)
			_detail(foot+Vector3.UP*0.38,Vector3(3.8,0.74,3.25),_iron)
			_detail(shoulder,Vector3(2.9,0.62,3.22),_copper)
		_strut(Vector3(-8.7,15.6,z),Vector3(8.7,15.6,z),1.6,2.5,_ash)
	for side: float in [-1.0,1.0]:
		for index in 5:
			var height := 12.0 + 3.4 * (index % 3)
			var x := side * (40.8 + 2.2 * (index % 2))
			var z := 43.5 - index * 20.25
			_fittings.stack(Vector3(x, height * 0.92 + 0.67, z), 6.0 + 3.3 * ((index + int(side) + 1) % 3), 3.4)
			_fittings.stack(Vector3(x + side * 9.2, -3, z - 7.2), 23.0 + 5.3 * ((index + 1) % 3), 5.6)
			_strut(Vector3(x, height * 0.78, z), Vector3(x + side * 9.2, height * 0.78, z - 7.2), 0.88, 1.1, _iron)
			_detail(Vector3(x,height*0.28,z),Vector3(4.8,height*1.33,5.1),_ash)
			_detail(Vector3(x,height*0.85,z),Vector3(5.42,0.47,5.60),_ceramic)
			_detail(Vector3(x,height*0.92,z),Vector3(3.8,1.5,3.75),_iron)
			for panel in 3:
				_detail(Vector3(x-side*2.43,height*0.56,z-1.45+panel*1.45),Vector3(0.18,3.4,0.25),_iron)
	_glow(Vector3(4,5,-23),14.0,2.2)
	_glow(Vector3(0,7.1,-48.3),21.0,2.6)


func set_deprivation(active: bool) -> void:
	_fittings.plumes.visible = not active
	_hearth.emission_enabled = not active
	_hearth.albedo_color = Color("3b2c2a") if active else Color("c34a22")
	_coal.emission_enabled = not active
	for lamp in _lamps:
		lamp.visible = not active
	for emitter in _sparks:
		emitter.emitting = not active


func _floor_strip(label: String, left: float, right: float, back: float, front: float) -> void:
	_block(label,Vector3((left+right)*0.5,-0.60,(back+front)*0.5),Vector3(right-left,1.20,front-back),paving)


func _deck(label: String, x: float, width: float, profile: Array[Vector2]) -> void:
	var body := _make_world_body(label, true)
	var finish := SurfaceTool.new()
	finish.begin(Mesh.PRIMITIVE_TRIANGLES)
	var left := x - width * 0.5
	var right := x + width * 0.5
	for i in range(profile.size()-1):
		var a := profile[i]
		var b := profile[i+1]
		var top := [Vector3(left,a.y,a.x),Vector3(right,a.y,a.x),
			Vector3(right,b.y,b.x),Vector3(left,b.y,b.x)]
		var bottom: Array[Vector3] = []
		for point: Vector3 in top:
			bottom.append(Vector3(point.x,-0.17,point.z))
		var hull := ConvexPolygonShape3D.new()
		hull.points = PackedVector3Array(top + bottom)
		_collision(body,hull)
		_quad(finish,top[0],top[3],top[2],top[1])
		_quad(finish,top[0],bottom[0],bottom[3],top[3])
		_quad(finish,top[2],bottom[2],bottom[1],top[1])
		for rail: float in [left+0.25,right-0.25]:
			_strut(Vector3(rail,a.y+0.035,a.x),Vector3(rail,b.y+0.035,b.x),0.14,0.07,_copper)
		for step in range(1,floori(a.x-b.x)):
			var t := float(step)/(a.x-b.x)
			_detail(Vector3(x,lerpf(a.y,b.y,t)+0.033,lerpf(a.x,b.x,t)),Vector3(width-0.73,0.033,0.085),_iron)
	finish.generate_normals()
	var roof := MeshInstance3D.new()
	roof.mesh = finish.commit()
	roof.material_override = _clinker
	body.add_child(roof)
	_carve_deck_underside(body, left, right, profile)
	add_child(body, true)
	_deck_side_nav_curbs(label, left, right, profile)


func _carve_deck_underside(body: StaticBody3D, left: float, right: float, profile: Array[Vector2]) -> void:
	for i in range(profile.size() - 1):
		var a := profile[i]
		var b := profile[i + 1]
		var hi_y := maxf(a.y, b.y)
		if hi_y < 1.6:
			continue
		var lo_y := minf(a.y, b.y)
		var z0 := a.x
		var z1 := b.x
		var carve_top := lo_y - 0.35
		if lo_y < 1.5:
			var t := (1.5 - a.y) / (b.y - a.y)
			if a.y < b.y:
				z0 = lerpf(a.x, b.x, t)
			else:
				z1 = lerpf(a.x, b.x, t)
			carve_top = 1.15
		if absf(z1 - z0) < 0.25 or carve_top <= 0.2:
			continue
		var obs := NavigationObstacle3D.new()
		obs.affect_navigation_mesh = true
		obs.carve_navigation_mesh = false
		obs.position = Vector3(0.0, -0.2, 0.0)
		obs.height = carve_top + 0.2
		var z_min := minf(z0, z1)
		var z_max := maxf(z0, z1)
		obs.vertices = PackedVector3Array([
			Vector3(left, 0.0, z_min), Vector3(right, 0.0, z_min),
			Vector3(right, 0.0, z_max), Vector3(left, 0.0, z_max),
		])
		body.add_child(obs)


func _deck_side_nav_curbs(label: String, left: float, right: float, profile: Array[Vector2]) -> void:
	var curb := StaticBody3D.new()
	curb.name = label + "SideNavCurb"
	curb.collision_layer = CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	curb.collision_mask = CollisionLayers.NONE
	curb.set_meta("walkable_surface", false)
	curb.add_to_group("navigation_geometry")
	for i in range(profile.size() - 1):
		var a := profile[i]
		var b := profile[i + 1]
		var z_hi := maxf(a.x, b.x)
		var z_lo := minf(a.x, b.x)
		if minf(a.y, b.y) <= 0.05:
			if a.y <= 0.05:
				z_hi -= 0.25 if a.x > b.x else 0.0
				z_lo += 0.25 if a.x < b.x else 0.0
			if b.y <= 0.05:
				z_hi -= 0.25 if b.x > a.x else 0.0
				z_lo += 0.25 if b.x < a.x else 0.0
		var z_len := z_hi - z_lo
		if z_len <= 0.05:
			continue
		var top_y := maxf(a.y, b.y) + 1.2
		var height := top_y + 0.2
		var center_y := (top_y - 0.2) * 0.5
		var center_z := (z_hi + z_lo) * 0.5
		for side_x in [left + 0.04, right - 0.04]:
			var node := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.08, height, z_len)
			node.shape = box
			node.position = Vector3(side_x, center_y, center_z)
			curb.add_child(node)
	add_child(curb, true)


func _quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	for vertex: Vector3 in [a,b,c,a,c,d]:
		st.set_uv(Vector2(vertex.x,vertex.z)*0.15)
		st.add_vertex(vertex)


func _buttress(label: String, foot: Vector3, size: Vector3, yaw: float) -> void:
	var pivot := _block(label,foot + Vector3.UP*(size.y*0.5),size,_ash,true,yaw)
	_fittings.register(pivot.transform, size)
	for edge: float in [-1.0,1.0]:
		var frame := Basis(Vector3.UP,yaw)
		for segment in 3:
			var stagger := 0.04*sin(float(segment)*2.4+size.x)
			var tile := Vector3(edge*size.x*(0.322+stagger),size.y*(0.22+0.258*segment),size.z*0.514)
			_detail(foot + frame*tile,Vector3(size.x*(0.27-absf(stagger)),size.y*0.235,0.17),
				_ceramic,Vector3(0.023*segment,yaw,edge*(0.09-0.066*segment)))
			if size.x > 4.0:
				_detail(foot + frame*(tile+Vector3(-edge*size.x*0.1,size.y*0.059,0.106)),
					Vector3(0.11,0.31,0.07),_iron,Vector3(0.0,yaw,-0.17*edge))
		_detail(foot + frame*Vector3(edge*size.x*0.331,size.y*0.22,-size.z*0.51),
			Vector3(size.x*0.26,0.11,0.18),_copper,Vector3(0,yaw,0))
	_detail(foot+Vector3.UP*(size.y+0.08),Vector3(size.x*1.045,0.16,size.z*1.07),_iron,Vector3(0,yaw,0))


func _rail_markers(x: float, start: float, end: float) -> void:
	for side: float in [-1.0,1.0]:
		_detail(Vector3(x+side*0.67,0.031,(start+end)*0.5),Vector3(0.13,0.044,start-end),_iron)
		_detail(Vector3(x+side*0.67,0.058,(start+end)*0.5),Vector3(0.037,0.012,start-end-0.05),_copper)
	for i in floori((start-end)/1.2):
		_fittings.tie_plate(Vector3(x, 0, end + i * 1.2), 0.67)
		_detail(Vector3(x,0.026,end+i*1.2),Vector3(1.7,0.036,0.095),_ash)


func _brazier(point: Vector3, size: float) -> void:
	_block("SlagBrazierPlinth",point+Vector3.UP*0.35,Vector3(size*1.26,0.7,size*1.05),_ash)
	_detail(point+Vector3.UP*0.75,Vector3(size*1.27,0.16,size*1.15),_iron)
	_detail(point+Vector3.UP*0.85,Vector3(size*0.89,0.085,size*0.78),_hearth)
	for side: float in [-1.0,1.0]:
		_detail(point+Vector3(side*size*0.56,0.92,0.0),Vector3(0.11,0.23,size),_copper)
	_glow(point+Vector3.UP*1.65,7.1,1.20)


func _glow(point: Vector3, reach: float, energy: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("ff8756")
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.position = point
	add_child(lamp)
	_lamps.append(lamp)


func _make_world_body(label: String, bake: bool, point := Vector3.ZERO, yaw := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.position = point
	body.rotation.y = yaw
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = CollisionLayers.NONE
	if bake:
		body.add_to_group("navigation_geometry")
	return body


func _attach_box_nav_obstacle(body: StaticBody3D, size: Vector3) -> void:
	# Mark tall solid box interiors non-walkable without zero-margin carving so Recast
	# eliminates hollow-box interior polygons while still applying full agent_radius erosion.
	var obs := NavigationObstacle3D.new()
	obs.affect_navigation_mesh = true
	obs.carve_navigation_mesh = false
	obs.avoidance_enabled = false
	obs.position = Vector3(0.0, -size.y * 0.5 - 0.5, 0.0)
	obs.height = size.y + 1.0
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	obs.vertices = PackedVector3Array([
		Vector3(-hx, 0.0, -hz), Vector3(hx, 0.0, -hz),
		Vector3(hx, 0.0, hz), Vector3(-hx, 0.0, hz),
	])
	body.add_child(obs)


func _block(label: String, point: Vector3, size: Vector3, material: Material, bake := true, yaw := 0.0) -> StaticBody3D:
	var body := _make_world_body(label, bake, point, yaw)
	var box := BoxShape3D.new()
	box.size = size
	_collision(body,box)
	var mesh := BoxMesh.new()
	mesh.size = size
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.material_override = material
	body.add_child(model)
	if bake and point.y + size.y * 0.5 > 0.3:
		_attach_box_nav_obstacle(body, size)
	add_child(body, true)
	return body


func _solid_collider(label: String, point: Vector3, size: Vector3, yaw := 0.0) -> StaticBody3D:
	var body := _make_world_body(label, true, point, yaw)
	var box := BoxShape3D.new()
	box.size = size
	_collision(body, box)
	_attach_box_nav_obstacle(body, size)
	add_child(body, true)
	return body


func _collision(body: StaticBody3D, shape: Shape3D) -> void:
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)


func _detail(point: Vector3, size: Vector3, material: Material, tilt := Vector3.ZERO) -> void:
	_add_detail(Transform3D(Basis.from_euler(tilt).scaled_local(size),point),material)


func _strut(from: Vector3, to: Vector3, thickness: float, depth: float, material: Material) -> void:
	var along := from.direction_to(to)
	var normal := Vector3.BACK
	if absf(along.dot(normal)) > 0.97:
		normal = Vector3.UP
	var right := along.cross(normal).normalized()
	var basis := Basis(right,along,right.cross(along))
	_add_detail(Transform3D(basis.scaled_local(Vector3(thickness,from.distance_to(to),depth)),(to+from)*0.5),material)


func _add_detail(xform: Transform3D, material: Material) -> void:
	if not _detail_batches.has(material):
		_detail_batches[material] = []
	_detail_batches[material].append(xform)


func _flush_details() -> void:
	for material: Material in _detail_batches:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		mesh.material = material
		batch.mesh = mesh
		var transforms: Array = _detail_batches[material]
		batch.instance_count = transforms.size()
		for i in transforms.size():
			batch.set_instance_transform(i,transforms[i])
		var model := MultiMeshInstance3D.new()
		model.multimesh = batch
		add_child(model)
	_detail_batches.clear()


func _stone(color: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material
