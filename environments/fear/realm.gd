class_name FearRealm
extends Node3D
## Falling players lose a fixed amount of HP and return to stable bridge ground.
@export var boss_arena := false
@export var warnings_enabled := true
@export_range(0,1) var chamber_style := 0
@export var broken_crossing := false
const TRIBUNAL := preload("res://environments/fear/tribunal.gd")
const STAIR_START := -12.20
const STAIR_END := -24.40
const STAIR_WIDTH := 10.8
const LANDING_WIDTH := 16.4
const LANDING_HEIGHT := 2.90
const WEST_GALLERY_X := -8.94
const WEST_GALLERY_HEIGHT := 1.50
const EAST_BRIDGE_X := 9.75
const SHORTCUT_GAP_HALF := 0.78
const CHOIR_LINES := [19.0, -13.5]
const REAR_EXTENSION := 23.7
const LONG_SPAWN := 47.0
const TRANSEPT_LANE := 20.0
const ORGAN_HEIGHT := 3.2
const MOON_HEIGHT := -2.2
const HALL_CENTER_Z := 1.0
const HALL_HALF_DEPTH := 7.0
const WING_RUN := 8.9
var sanctum: FearSanctum
var tiles: Array[FearFlipTile] = []
var abyss: Area3D
var void_fall: RealmVoid
var deprivation := false
var _crossing_player: Player

func set_player(value: Player) -> void:
	if is_instance_valid(void_fall):
		void_fall.setup(value)
	if is_instance_valid(sanctum):
		value.view_camera.environment = sanctum.environment
	if broken_crossing:
		_crossing_player = value

func provides_stage_lighting() -> bool:
	return true

func _ready() -> void:
	sanctum = TRIBUNAL.new() if boss_arena else FearSanctum.new()
	sanctum.name = "VioletCastle"
	sanctum.chamber = chamber_style
	sanctum.boss_room = boss_arena
	sanctum.broken_crossing = broken_crossing
	sanctum.landing_height = LANDING_HEIGHT
	add_child(sanctum)
	var stone := sanctum.walk_stone
	_floor("Entry", Vector3(0, -0.3, LONG_SPAWN if broken_crossing else 17.35), Vector3(9, 0.6, 11.0), stone)
	_build_exit_stair(stone)
	if broken_crossing:
		_build_broken_crossing(stone)
		_processional_halls(stone)
		_build_elevation_nav_links()
	else:
		_build_bridge(stone)
		if not boss_arena:
			GroundLocomotion3D.add_elevation_link_pair(
				self,
				"ExitStairDrop",
				Vector3(0.0, LANDING_HEIGHT * 0.5, (STAIR_START + STAIR_END) * 0.5),
				Vector3(0.0, 0.0, STAIR_START + 0.8),
				true
			)
	var tile_positions := [5.0, -5.0] if broken_crossing else [5.0, 0.0, -5.0]
	for z in tile_positions:
		var tile := FearFlipTile.new()
		tile.position = Vector3(0, -0.225, z)
		tile.stone_material = stone
		tile.warnings_enabled = warnings_enabled
		add_child(tile)
		if broken_crossing:
			# Ground enemies take the permanent routes even while the slabs are closed.
			tile.remove_from_group("navigation_geometry")
		tiles.append(tile)
	if boss_arena:
		_floor("OculusDais", Vector3(0, -0.45, -8), Vector3(18, 0.9, 11), stone)
	set_physics_process(broken_crossing)
	_install_void()


func _build_elevation_nav_links() -> void:
	# WestGallery (y=1.50) <-> CrossingIsland (y=0.0) dry solid landings at north & south corners.
	GroundLocomotion3D.add_elevation_link_pair(
		self,
		"WestGallerySouth",
		Vector3(-8.1, WEST_GALLERY_HEIGHT, 2.3),
		Vector3(-5.5, 0.0, 5.4),
		true
	)
	GroundLocomotion3D.add_elevation_link_pair(
		self,
		"WestGalleryNorth",
		Vector3(-8.1, WEST_GALLERY_HEIGHT, -2.3),
		Vector3(-5.5, 0.0, -5.4),
		true
	)
	# HighChoir west loft (y=1.60) <-> ChoirCross (y=0.0).
	GroundLocomotion3D.add_elevation_link_pair(
		self,
		"HighChoirWest",
		Vector3(-8.5, 1.6, 27.0),
		Vector3(-6.2, 0.0, 23.4),
		true
	)
	# HighChoir east loft (y=2.10) <-> BellCross / BellCourt (y=0.0).
	GroundLocomotion3D.add_elevation_link_pair(
		self,
		"HighChoirEastSouth",
		Vector3(12.2, 2.1, -21.2),
		Vector3(15.2, 0.0, -18.2),
		true
	)
	GroundLocomotion3D.add_elevation_link_pair(
		self,
		"HighChoirEastNorth",
		Vector3(9.5, 2.1, -25.5),
		Vector3(6.8, 0.0, -30.2),
		true
	)


func _build_bridge(stone: Material) -> void:
	# Fixed gaps coincide exactly with rotating slabs. Side routes stay connected.
	for segment in [[10.0, 4.0], [7.45, 1.1], [2.5, 1.2], [-2.5, 1.2], [-10.5, 7.2], [-15.5, 3.0]]:
		_floor("Bridge", Vector3(0, -0.225, segment[0]), Vector3(4, 0.45, segment[1]), stone)
	for side in [-1.0, 1.0]:
		for z in [8.0, -8.0]:
			_floor("Island", Vector3(side * 7, -0.4, z), Vector3(7, 0.8, 7), stone)
			_floor("Crossing", Vector3(side * 3.5, -0.23, z), Vector3(7, 0.46, 3), stone)
		_floor("SideBridge", Vector3(side * 7, -0.25, 0), Vector3(2.7, 0.5, 16), stone)


func _build_broken_crossing(stone: Material) -> void:
	_floor("FrontCauseway", Vector3(0, -0.31, 9.40), Vector3(15.1, 0.62, 5.02), stone)
	_floor("RearCauseway", Vector3(0, -0.30, -10.07), Vector3(15.1, 0.60, 4.36), stone)
	_floor("StairCauseway", Vector3(0, -0.23, -7.445), Vector3(4.0, 0.46, 1.11), stone)
	var landing_depth := 3.11 - SHORTCUT_GAP_HALF
	for side: float in [-1.0, 1.0]:
		var z := side * (SHORTCUT_GAP_HALF + landing_depth * 0.5)
		var landing := _floor("ShortcutLanding", Vector3(0, -0.225, z), Vector3(4.0, 0.45, landing_depth), stone)
		# Isolated between the permanent break and non-navigable FlipTiles; keep out of NavMesh.
		landing.remove_from_group("navigation_geometry")
	for side: float in [-1.0, 1.0]:
		for z: float in [-8.0, 8.0]:
			_floor("CrossingIsland", Vector3(side * 7.22, -0.4, z), Vector3(7.42, 0.8, 7.05), stone)
	_floor("WestGallery", Vector3(WEST_GALLERY_X, WEST_GALLERY_HEIGHT - 0.31, 0),
		Vector3(3.94, 0.62, 6.34), stone)
	_floor("EastBridge", Vector3(EAST_BRIDGE_X, -0.29, 0.18), Vector3(3.85, 0.58, 10.92), stone)
	for side: float in [-1.0, 1.0]:
		const RAMP_RUN := 4.68
		const RAMP_DEPTH := 0.32
		var angle := atan2(WEST_GALLERY_HEIGHT, RAMP_RUN) * side
		var basis := Basis(Vector3.RIGHT, angle)
		var center := Vector3(WEST_GALLERY_X, WEST_GALLERY_HEIGHT * 0.5, side * 5.49)
		var ramp := _floor("WestGalleryRamp", center - basis.y * RAMP_DEPTH * 0.5,
			Vector3(3.94, RAMP_DEPTH, Vector2(RAMP_RUN, WEST_GALLERY_HEIGHT).length()), stone)
		ramp.rotation.x = angle
		_ramp_side_nav_curbs("WestGalleryRamp", WEST_GALLERY_X - 1.97, WEST_GALLERY_X + 1.97,
			side * 3.15, side * 7.55, WEST_GALLERY_HEIGHT)


# The middle keeps the original physical gap. Each new hall fans out from
# an exposed spine into two lateral approaches, joined only at the ends.
func _processional_halls(stone: Material) -> void:
	_floor("ChoirApron", Vector3(0,-0.36,38), Vector3(26,0.72,7.2),stone)
	_floor("ChoirCross", Vector3(0,-0.36,20), Vector3(31,0.72,8),stone)
	_floor("Neck", Vector3(0,-0.3,13.93), Vector3(6.4,0.6,4.26),stone)
	_floor("ChoirSpine", Vector3(0,-0.3,29.2), Vector3(5.6,0.6,10.54),stone)
	_floor("RearSpine", Vector3(0,-0.3,-23.85), Vector3(5.4,0.6,23.5),stone)
	_floor("BellCross", Vector3(0,-0.36,-15.6), Vector3(29,0.72,6.9),stone)
	_floor("BellCourt", Vector3(0,-0.36,-31.85), Vector3(32,0.72,8.24),stone)
	# Flat eastern processional lane and western escape route.
	_floor("ChoirAisle",Vector3(10,-0.3,29.2),Vector3(4.2,0.6,10.6),stone)
	_floor("BellAisle",Vector3(-11,-0.3,-23.4),Vector3(4.6,0.6,9.0),stone)
	_loft(Vector3(-10,1.6,29.2),6.2,stone)
	_loft(Vector3(11,2.1,-23.4),6.0,stone)
	_transepts(stone)


func _transepts(stone: Material) -> void:
	# Offset the outer approaches. Only the west route reaches the apron,
	# only the east route continues directly to the rear court.
	_floor("OrganLanding", Vector3(-18.4,-0.36,38), Vector3(11,0.72,6.4), stone)
	_floor("OrganBridge", Vector3(-TRANSEPT_LANE,-0.3,29), Vector3(5.2,0.6,12), stone)
	_floor("MoonBridge", Vector3(TRANSEPT_LANE,-0.3,-24.6), Vector3(5.2,0.6,8.6), stone)
	for side: float in [-1,1]:
		for z: float in [20,-31.85]:
			_floor("ChapelWing",Vector3(side*19.8,-0.32,z),Vector3(9,0.64,6.2),stone)
		_floor("TranseptReturn",Vector3(side*19.3,-0.32,-17.65),Vector3(10,0.64,5.5),stone)
		var height := ORGAN_HEIGHT if side < 0 else MOON_HEIGHT
		_octagonal_floor(Vector3(side*24, height, HALL_CENTER_Z), stone)
		for end: float in [-1,1]:
			var x := side * TRANSEPT_LANE
			var z := HALL_CENTER_Z + end * HALL_HALF_DEPTH
			var tilt := end * atan(height / WING_RUN)
			var mid := Vector3(x, height*0.5, z + end*WING_RUN*0.5)
			var ramp := _floor("TranseptRamp", mid - Basis(Vector3.RIGHT,tilt).y*0.16,
				Vector3(4.8,0.32,Vector2(WING_RUN,height).length()), stone)
			ramp.rotation.x = tilt
			_ramp_side_nav_curbs("Transept", x-2.4, x+2.4, z, z+end*WING_RUN, height)


func _octagonal_floor(center: Vector3, stone: Material) -> void:
	# Build a flat-topped convex prism with shared rendering and collision edges.
	# The 4.8 m ramps meet a full straight edge on both ends.
	var outline := PackedVector2Array([Vector2(-6.5,-7),Vector2(6.5,-7),
		Vector2(8,-5.5),Vector2(8,5.5),Vector2(6.5,7),Vector2(-6.5,7),
		Vector2(-8,5.5),Vector2(-8,-5.5)])
	var prism := SurfaceTool.new()
	prism.begin(Mesh.PRIMITIVE_TRIANGLES)
	var down := Vector3.DOWN * 0.85
	for i in outline.size():
		var a := Vector3(outline[i-1].x,0,outline[i-1].y)
		var b := Vector3(outline[i].x,0,outline[i].y)
		for p: Vector3 in [Vector3.ZERO,a,b,down,b+down,a+down]:
			prism.set_uv(Vector2(p.x/16.0, p.z/14.0) + Vector2.ONE*0.5)
			prism.add_vertex(p)
		for p: Vector3 in [a,a+down,b, b,a+down,b+down]:
			prism.set_uv(Vector2((p-a).dot((b-a).normalized())/a.distance_to(b), -p.y/0.85))
			prism.add_vertex(p)
	prism.generate_normals()
	prism.generate_tangents()
	var body := StaticBody3D.new()
	body.name = "OrganLoft" if center.x < 0 else "MoonCrypt"
	body.position = center
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = CollisionLayers.NONE
	body.set_meta("walkable_surface", true)
	body.add_to_group("navigation_geometry")
	add_child(body)
	var visual := MeshInstance3D.new()
	visual.mesh = prism.commit()
	visual.material_override = stone
	body.add_child(visual)
	var collider := CollisionShape3D.new()
	collider.shape = visual.mesh.create_convex_shape()
	body.add_child(collider)


func _loft(center: Vector3, length: float, stone: Material) -> void:
	var width := 5.2
	var run := 5.6
	_floor("HighChoir",center-Vector3.UP*0.28,Vector3(width,0.56,length),stone)
	for side: float in [-1,1]:
		var tilt := side * atan(center.y / run)
		var mid := Vector3(center.x, center.y*0.5, center.z + side*(length+run)*0.5)
		var ramp := _floor("ChoirRamp",mid - Basis(Vector3.RIGHT,tilt).y*0.16,
			Vector3(width,0.32,Vector2(run,center.y).length()+0.025),stone)
		ramp.rotation.x = tilt
		var z_top := center.z + side * length * 0.5
		var z_foot := center.z + side * (length * 0.5 + run - 0.28)
		_ramp_side_nav_curbs("ChoirRamp", center.x - width * 0.5, center.x + width * 0.5,
			z_top, z_foot, center.y)


func _ramp_side_nav_curbs(label: String, left_x: float, right_x: float, z_a: float, z_b: float, top_y: float) -> void:
	var z_len := absf(z_b - z_a)
	if z_len <= 0.05:
		return
	var curb := StaticBody3D.new()
	curb.name = label + "SideNavCurb"
	curb.collision_layer = CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	curb.collision_mask = CollisionLayers.NONE
	curb.add_to_group("navigation_geometry")
	curb.set_meta("walkable_surface", false)
	add_child(curb, true)
	var height := absf(top_y) + 1.4
	var center_y := (top_y + 1.0) * 0.5
	var center_z := (z_a + z_b) * 0.5
	for side_x: float in [left_x + 0.08, right_x - 0.08]:
		var node := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.16, height, z_len)
		node.shape = box
		node.position = Vector3(side_x, center_y, center_z)
		curb.add_child(node)


func crossing_points(wave: int, approach_x := 0.0) -> Array[Vector3]:
	# Keep the bridge fight for central approaches. Entering an outer hall
	# instead moves that wave into the chosen hall, never a second encounter.
	if wave == 1 and absf(approach_x) >= 14.0:
		var side := signf(approach_x)
		var y := (ORGAN_HEIGHT if side < 0 else MOON_HEIGHT) + 0.06
		return [Vector3(side*20,y,4), Vector3(side*20,y,-3.6),
			Vector3(side*24,y,5.4), Vector3(side*24,y,-3.4),
			Vector3(side*28,y,3.8), Vector3(side*28,y,-1.8)]
	match wave:
		0:
			return [Vector3(0,0.06,30),Vector3(10,0.06,31),Vector3(10,0.06,26),
				Vector3(-10,1.66,29),Vector3(1,0.06,21),Vector3(-7,0.06,19),
				Vector3(7,0.06,21),Vector3(-12,0.06,20)]
		1:
			return [Vector3(-7.1,0.06,8.0), Vector3(7.7,0.06,8.2),
				Vector3(-7.25,0.06,-8.9), Vector3(7.55,0.06,-8.9),
				Vector3(WEST_GALLERY_X,1.56,0), Vector3(EAST_BRIDGE_X-0.52,0.06,-1.25),
				Vector3(0,0.06,-10.7)]
		_:
			return [Vector3(-11,0.06,-24),Vector3(11,2.16,-24),Vector3(0,0.06,-29),
				Vector3(-8,0.06,-33),Vector3(8,0.06,-33),Vector3(-13,0.06,-34),
				Vector3(13,0.06,-34)]


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_crossing_player) or not _crossing_player.is_on_floor():
		return
	var feet := to_local(_crossing_player.global_position)
	if absf(feet.x) >= 1.85 or absf(feet.y) > 0.28:
		return
	for tile in tiles:
		if absf(tile.position.z - feet.z) < 1.52:
			tile.trigger()
			return

func _build_exit_stair(stone: Material) -> void:
	var run := STAIR_START - STAIR_END
	var angle := atan2(LANDING_HEIGHT, run)
	var basis := Basis(Vector3.RIGHT, angle)
	var thickness := 0.25
	var shift := REAR_EXTENSION if broken_crossing else 0.0
	var middle := Vector3(0, LANDING_HEIGHT * 0.5, (STAIR_START + STAIR_END) * 0.5 - shift)
	var ramp := _floor("ExitSlope", middle - basis.y * thickness * 0.5,
		Vector3(STAIR_WIDTH, thickness, sqrt(run * run + LANDING_HEIGHT * LANDING_HEIGHT)), null)
	ramp.rotation.x = angle
	var landing_edge := STAIR_END + 0.015 - shift
	var landing_back := -28.0 - shift
	_floor("Exit", Vector3(0, LANDING_HEIGHT - 0.3, (landing_edge + landing_back) * 0.5),
		Vector3(LANDING_WIDTH, 0.6, landing_edge - landing_back), stone)
	var back_wall := _floor("ChancelBackWall", Vector3(0, 7.7, -28.30 - shift), Vector3(72.0 if broken_crossing else 35.4, 31.4, 0.60), null)
	back_wall.set_meta("walkable_surface", false)
	sanctum.dress_stairs(STAIR_START - shift, STAIR_END - shift, STAIR_WIDTH)


func _floor(label: String, pos: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.position = pos
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = CollisionLayers.NONE
	body.add_to_group("navigation_geometry")
	body.set_meta("walkable_surface", true)
	if mat != null:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = size
		mesh.mesh = box
		mesh.material_override = mat
		# Shared collision stays flush. Separate only the visible tops where slabs overlap.
		match label:
			"Entry", "Exit": mesh.position.y = -0.006
			"ChoirApron", "ChoirCross", "BellCourt", "BellCross": mesh.position.y = -0.012
			"ChapelWing", "Neck", "OrganLanding", "TranseptReturn": mesh.position.y = -0.021
			"Island": mesh.position.y = -0.010
			"Crossing": mesh.position.y = -0.015
			"SideBridge": mesh.position.y = -0.020
			"CrossingIsland": mesh.position.y = -0.013
			"FrontCauseway", "RearCauseway": mesh.position.y = -0.008
			"EastBridge", "StairCauseway": mesh.position.y = -0.019
			"OculusDais": mesh.position.y = 0.006
		body.add_child(mesh)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	return body

## 坠落边界统一交给 RealmVoid。这里的 `abyss` 只是把组件的体积转发出去，
## 供既有诊断与测试读取；行为与其余三关完全一致（玩家 -30 血、敌人致死）。
func _install_void() -> void:
	void_fall = RealmVoid.new()
	void_fall.name = "VoidFall"
	void_fall.fall_height = -12.0
	void_fall.spawn_fallback = player_spawn()
	add_child(void_fall)
	abyss = void_fall.abyss

func flip_tile_near(point: Vector3) -> bool:
	var selected: FearFlipTile
	var distance := 6.0
	for tile in tiles:
		var next := tile.global_position.distance_to(point)
		if next < distance and tile.elapsed < 0.0:
			distance = next
			selected = tile
	return selected.trigger() if selected != null else false

func set_deprivation(active: bool) -> void:
	deprivation = active
	if sanctum is TRIBUNAL:
		sanctum.set_released(active)
	warnings_enabled = not active
	for tile in tiles:
		tile.set_warnings_enabled(warnings_enabled)

func spawn_points() -> Array[Vector3]:
	if broken_crossing:
		return crossing_points(0)
	# Islands first (legacy single-room layout), then side bridges and the two
	# stable rear bridge segments. Never on a gap or a FearFlipTile.
	return [
		Vector3(-7, 0, 8), Vector3(7, 0, 8), Vector3(-7, 0, -8), Vector3(7, 0, -8),
		Vector3(-6.5, 0, 0), Vector3(6.5, 0, 0),
		Vector3(0, 0, -11.5), Vector3(0, _stair_height(-15.5), -15.5),
	]

func _stair_height(z: float) -> float:
	return LANDING_HEIGHT * clampf(inverse_lerp(STAIR_START, STAIR_END, z), 0.0, 1.0)


func player_spawn() -> Vector3:
	return Vector3(0, 0, LONG_SPAWN if broken_crossing else 17.5)

func exit_position() -> Vector3:
	return Vector3(0, LANDING_HEIGHT, -25.8 - (REAR_EXTENSION if broken_crossing else 0.0))


## Splits Fear rooms along cell_size-aligned (0.15m) planes into south hall,
## central FlipTile bridge section, and north hall so dynamic FlipTile rebakes
## only re-voxelize the bridge region instead of the full arena.
func navigation_region_aabbs() -> Array[AABB]:
	if broken_crossing:
		return [
			AABB(Vector3(-36.0, -4.5, 12.0), Vector3(72.0, 12.6, 45.0)),
			AABB(Vector3(-36.0, -4.5, -12.0), Vector3(72.0, 12.6, 24.0)),
			AABB(Vector3(-36.0, -4.5, -60.0), Vector3(72.0, 12.6, 48.0)),
		]
	return [
		AABB(Vector3(-21.0, -3.0, 9.6), Vector3(42.0, 9.6, 18.0)),
		AABB(Vector3(-21.0, -3.0, -9.6), Vector3(42.0, 9.6, 19.2)),
		AABB(Vector3(-21.0, -3.0, -36.0), Vector3(42.0, 9.6, 26.4)),
	]
