extends WrathRealm
## Collision and scenery for the two connected kiln chambers in Wrath's second room.

signal rear_entered

const TOWER_ART := preload("res://environments/wrath/hide_towers.gd")
const MELT_SHADER := preload("res://assets/materials/wrath_kiln_melt.gdshader")
const FRONT_OUTLINE := [
	Vector2(-4.6, 21.0), Vector2(4.8, 21.0), Vector2(11.7, 15.1),
	Vector2(16.0, 6.0), Vector2(15.4, 0.0), Vector2(10.7, -3.0),
	Vector2(5.3, -3.0), Vector2(-0.8, -4.6), Vector2(-8.3, -3.0),
	Vector2(-14.0, -0.5), Vector2(-16.0, 6.1), Vector2(-10.9, 14.9),
]
const REAR_ANGLES := [
	27.0, 39.0, 52.0, 66.0, 78.0, 86.0, 94.0, 102.0, 116.0, 132.0,
	146.0, 160.0, 176.0, 194.0, 211.0, 225.0, 239.0, 253.0, 267.0, 281.0,
	296.0, 310.0, 326.0,
]
const REAR_RAMPS := [Vector2(132.0, 160.0), Vector2(225.0, 253.0), Vector2(281.0, 310.0)]
const PIT_Z := -31.0
const PIT_LOW_Y := -0.72
const PIT_HIGH_Y := 1.25
const MOLTEN_Y := -1.82
const BED_Y := -2.28
const LAKE_BANK_INSET := 0.36
const LAKE_EXIT_ANGLES := [45.0, 70.0, 110.0, 147.0, 188.0, 217.0, 239.0, 263.0, 296.0, 318.0]
const SHUTTER_Z := -14.15
const THRESHOLD := Vector3(0.5, 0.0, -16.6)
const SHUTTER_WIDTH := 5.8
const SHUTTER_HEIGHT := 4.2
const LAVA_HIT_INTERVAL := 0.65
const MASONRY := Color("52464c")
const CARBON := Color("312a2e")
const CLAY_TRIM := Color("b28669")

var _floor := ShaderMaterial.new()
var _molten := ShaderMaterial.new()
var _char: StandardMaterial3D
var _brick: StandardMaterial3D
var _trim: StandardMaterial3D
var _metal: StandardMaterial3D
var _ember: StandardMaterial3D
var _slot_hot: StandardMaterial3D
var _slot_cool: StandardMaterial3D
var _door_collision: CollisionShape3D
var _door_leaf: Node3D
var _door_lamps: Array[MeshInstance3D] = []
var _door_motion: Tween
var _connector_open := false
var _entered_rear := false
var _lake_bank_outline := PackedVector2Array()
var _lake_outline := PackedVector2Array()
var _lava_lights: Array[OmniLight3D] = []
var _lava_clock := 0.0
var _lava_hit_left := 0.0


func _ready() -> void:
	_floor.shader = KILN_FLOOR
	_molten.shader = MELT_SHADER
	_brick = _mat(MASONRY, 0.91)
	_char = _mat(CARBON, 0.93)
	_trim = _mat(CLAY_TRIM, 0.78)
	_metal = _mat(Color("4a3532"), 0.61)
	_metal.metallic = 0.35
	_ember = _glaze(Color("e27040"), 2.4)
	_slot_hot = _glaze(Color("ef7138"), 3.1)
	_slot_cool = _glaze(Color("71caa7"), 1.9)
	_build_forecourt()
	_build_passage()
	_build_rear_pit()
	_build_towers()
	_build_lighting()
	_install_ambience()
	_install_void()
	set_deprivation(deprived)


func provides_stage_lighting() -> bool:
	return true


func exit_position() -> Vector3:
	return Vector3(-2.0, PIT_HIGH_Y, -44.1)


func spawn_points() -> Array[Vector3]:
	return split_spawn_points(0)


func split_spawn_points(section: int) -> Array[Vector3]:
	if section == 0:
		return [
			Vector3(-6.6, 0.1, 2.8), Vector3(7.7, 0.1, 0.4), Vector3(9.7, 0.1, 7.5),
			Vector3(-10.3, 0.1, 7.3), Vector3(2.5, 0.1, 3.9), Vector3(-2.5, 0.1, 0.0),
			Vector3(0.5, 0.1, 8.0), Vector3(5.6, 0.1, 11.0), Vector3(-6.2, 0.1, 10.7),
		]
	# Last slots remain on validated dry terrain when deeper encounters add elites.
	return [
		Vector3(-12.6, -0.56, -27.2), Vector3(-13.7, 1.4, -37.6),
		Vector3(4.9, 1.4, -44.1), Vector3(-9.0, -0.56, -36.4),
		Vector3(-16.0, 1.4, -31.5), Vector3(-5.6, 1.4, -43.1),
		Vector3(-6.5, 0.72, -18.7), Vector3(-9.1, -0.56, -28.7),
		Vector3(10.8, 1.4, -41.2),
	]


func lake_escape_point(world_feet: Vector3) -> Vector3:
	var feet := to_local(world_feet)
	if feet.y > PIT_LOW_Y + 0.12 or not Geometry2D.is_point_in_polygon(_xz(feet), _lake_bank_outline):
		return Vector3.INF
	# These land on the low stone walkway. The wall on the open side of the
	# crescent has no exit, even when its bank is the closest one.
	var closest := Vector3.INF
	var best_distance := INF
	for angle: float in LAKE_EXIT_ANGLES:
		var candidate := _rear_point(angle, 0.15, PIT_LOW_Y)
		var distance := _xz(feet).distance_squared_to(_xz(candidate))
		if distance < best_distance:
			closest = candidate
			best_distance = distance
	return to_global(closest)


func lake_rush_lane_clear(from: Vector3, to: Vector3) -> bool:
	var start := _xz(to_local(from))
	var end := _xz(to_local(to))
	if Geometry2D.is_point_in_polygon(start, _lake_bank_outline) or Geometry2D.is_point_in_polygon(end, _lake_bank_outline):
		return false
	for i in _lake_bank_outline.size():
		var a := _lake_bank_outline[i]
		var b := _lake_bank_outline[(i + 1) % _lake_bank_outline.size()]
		if Geometry2D.segment_intersects_segment(start, end, a, b) != null:
			return false
	return true


func set_deprivation(active: bool) -> void:
	super.set_deprivation(active)
	_molten.set_shader_parameter("heat", 0.0 if active else 1.0)
	_lava_hit_left = 0.0
	for light in _lava_lights:
		light.visible = not active
	if _ember != null:
		_ember.emission_energy_multiplier = 0.15 if active else 2.4


func set_connector_open(open: bool) -> void:
	if _connector_open == open:
		return
	_connector_open = open
	_door_collision.set_deferred("disabled", open)
	if _door_motion != null and _door_motion.is_running():
		_door_motion.kill()
	_door_motion = create_tween()
	_door_motion.set_trans(Tween.TRANS_SINE)
	_door_motion.tween_property(_door_leaf, "position:y", SHUTTER_HEIGHT + 0.34 if open else 0.0, 0.44)
	for lamp in _door_lamps:
		lamp.material_override = _slot_cool if open else _slot_hot


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or player.health.is_dead():
		return
	var feet := to_local(player.global_position)
	# Wait until the capsule is two metres behind the shutter before stage logic
	# can close it. An enemy or a projectile crossing cannot wake the rear room.
	if _connector_open and not _entered_rear and feet.z <= THRESHOLD.z and feet.z > -20.5 \
			and absf(feet.x - THRESHOLD.x) < 3.05 and feet.y > -0.65 and feet.y < 2.6:
		_entered_rear = true
		rear_entered.emit()
	if deprived:
		return
	_lava_clock += delta
	_molten.set_shader_parameter("flow_time", _lava_clock)
	_lava_hit_left = maxf(0.0, _lava_hit_left - delta)
	if _lava_hit_left == 0.0 and feet.y <= MOLTEN_Y + 0.12 \
			and Geometry2D.is_point_in_polygon(Vector2(feet.x, feet.z), _lake_outline):
		_lava_hit_left = LAVA_HIT_INTERVAL
		player.health.apply_damage(12.0, Hitbox.BodyPart.BODY, null, {"tag": &"lava"})


func _build_forecourt() -> void:
	var contour := PackedVector2Array(FRONT_OUTLINE)
	_level_polygon("FanShapedForecourt", contour, 0.0, _floor, true, true)
	for i in contour.size():
		if i == 5:
			continue
		var j := (i + 1) % contour.size()
		var height := 5.5 + sin(1.4 * i) * 1.3
		_wall_line("ForecourtBank", contour[i], contour[j], -0.5, -0.5, height, _brick)
		if i in [1, 2, 7, 8, 9, 10]:
			_wall_course(contour[i], contour[j], 1.3, 0.22, 0.57, _trim)
	_masonry_cover("BrokenPierCover", Vector3(-4.0, 0.0, 7.3), Vector3(3.25, 1.35, 1.25), 0.44)
	_masonry_cover("FurnaceShield", Vector3(5.5, 0.0, 5.4), Vector3(3.2, 2.0, 1.3), -0.55)
	_masonry_cover("WestFallenCourse", Vector3(-10.8, 0.0, 3.1), Vector3(2.9, 1.0, 1.05), 0.12)
	_masonry_cover("AnvilCover", Vector3(-0.9, 0.0, 1.2), Vector3(2.6, 1.2, 1.35), -0.57)
	_entrance_arch(Vector3(8.0, 0.0, -2.9), 5.5, 4.9)
	for pt: Vector3 in [Vector3(-13.1, 0.62, 4.2), Vector3(13.0, 0.55, 4.2), Vector3(6.9, 0.14, -1.4)]:
		_brazier(pt)


func _build_passage() -> void:
	# The two exact forecourt and rim edges meet without stacked collision faces.
	var outline := PackedVector2Array([
		Vector2(5.3, -3.0), Vector2(10.7, -3.0), Vector2(10.7, -14.7),
		Vector2(3.35, -14.7), _xz(_rear_point(78.0, 1.0, 0.0)),
		_xz(_rear_point(86.0, 1.0, 0.0)), _xz(_rear_point(94.0, 1.0, 0.0)),
		_xz(_rear_point(102.0, 1.0, 0.0)), Vector2(-2.45, -14.7),
		Vector2(-2.45, -9.1), Vector2(5.3, -9.1),
	])
	_level_polygon("DoglegServicePassage", outline, 0.0, _floor, true, true)
	for i in outline.size():
		if i == 0 or i in [4, 5, 6]:
			continue
		var j := (i + 1) % outline.size()
		_wall_line("PassageScreen", outline[i], outline[j], -0.36, -0.36, 6.85, _char)
		if i in [1, 9, 10]:
			_wall_course(outline[i], outline[j], 2.65, 0.22, 0.58, _brick)
	# Two short lintels signal the turn and the back of the furnace without
	# darkening the entire walk or hiding its shape from above.
	_decor_box(self, "PassageLintel", Vector3(8.0, 4.75, -6.1), Vector3(5.9, 0.9, 1.25), _brick)
	_decor_box(self, "PassageLintel", Vector3(8.0, 4.28, -6.1), Vector3(5.92, 0.22, 1.29), _trim)
	_entrance_arch(Vector3(0.45, 0.0, SHUTTER_Z), SHUTTER_WIDTH, 4.55)
	_build_shutter()
	for pt: Vector3 in [Vector3(10.1, 2.55, -6.2), Vector3(-1.4, 2.55, -10.3), Vector3(2.72, 2.31, -13.4)]:
		_decor_box(self, "PassageLamp", pt, Vector3(0.24, 0.6, 0.20), _ember)
		_local_warm(pt, Color("ffc278"), 1.4, 7.2)
	var marker := Marker3D.new()
	marker.name = "RearThreshold"
	marker.position = THRESHOLD
	add_child(marker)


func _build_shutter() -> void:
	var body := StaticBody3D.new()
	body.name = "KilnShutter"
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = CollisionLayers.NONE
	body.position = Vector3(0.45, 0.0, SHUTTER_Z)
	add_child(body)
	_door_collision = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(SHUTTER_WIDTH + 0.32, SHUTTER_HEIGHT, 0.48)
	_door_collision.shape = shape
	_door_collision.position.y = SHUTTER_HEIGHT * 0.5
	body.add_child(_door_collision)
	_door_leaf = Node3D.new()
	_door_leaf.name = "ShutterLeaf"
	body.add_child(_door_leaf)
	var panel_size := Vector3(SHUTTER_WIDTH, SHUTTER_HEIGHT, 0.44)
	_decor_box(_door_leaf, "ShutterPanel", Vector3(0, SHUTTER_HEIGHT * 0.5, 0), panel_size, _metal)
	for i in 6:
		var x := -2.3 + float(i) * 0.92
		_decor_box(_door_leaf, "RaisedRib", Vector3(x, 2.03, 0), Vector3(0.17, 3.75, 0.59), _char)
	for height: float in [0.4, 2.35, 3.84]:
		_decor_box(_door_leaf, "CrossBrace", Vector3(0, height, 0), Vector3(SHUTTER_WIDTH, 0.27, 0.62), _trim)
	for side: float in [-1.0, 1.0]:
		_door_lamps.append(_decor_box(body, "ShutterSignal", Vector3(side * 3.0, 2.2, 0), Vector3(0.15, 1.16, 0.62), _slot_hot))


func _build_rear_pit() -> void:
	var dry := _surface_batch()
	var risers := _surface_batch()
	var ramps := _surface_batch()
	var ramp_sides := _surface_batch()
	var bedrock := _surface_batch()
	var bedrock_y := PIT_LOW_Y - 0.12
	var ramp_body := StaticBody3D.new()
	ramp_body.name = "CrescentRampCollision"
	ramp_body.collision_layer = CollisionLayers.WORLD
	ramp_body.collision_mask = CollisionLayers.NONE
	ramp_body.add_to_group("navigation_geometry")
	for i in REAR_ANGLES.size() - 1:
		var a: float = REAR_ANGLES[i]
		var b: float = REAR_ANGLES[i + 1]
		var high_a := _ledge_y(a)
		var high_b := _ledge_y(b)
		var ramp_limits := _ramp_limits(a, b)
		var ramp := ramp_limits != Vector2.ZERO
		var low_edge := 0.30 if ramp else 0.73
		# Keep a continuous stone base under the tier changes. It ends at the
		# actual lake bank so it cannot carry the player over the lava.
		_ring_patch(bedrock, a, b, 0.0, 1.0, bedrock_y, bedrock_y, bedrock_y, bedrock_y)
		_ring_patch(dry, a, b, 0.0, low_edge, PIT_LOW_Y, PIT_LOW_Y, PIT_LOW_Y, PIT_LOW_Y)
		if ramp:
			var foot_a := _rear_point(a, low_edge, PIT_LOW_Y)
			var foot_b := _rear_point(b, low_edge, PIT_LOW_Y)
			var crest_a := _rear_point(a, 0.73, high_a)
			var crest_b := _rear_point(b, 0.73, high_b)
			_quad(ramps, foot_a, foot_b, crest_b, crest_a, Vector3.UP)
			_add_ramp_solid(ramp_body, foot_a, foot_b, crest_b)
			_add_ramp_solid(ramp_body, foot_a, crest_b, crest_a)
			for edge: float in [ramp_limits.x, ramp_limits.y]:
				if edge != a and edge != b:
					continue
				# The render and collision triangles must face the adjacent low walkway.
				var toward_walkway := _rear_point(edge, 0.5, 0.0) - _rear_point((a + b) * 0.5, 0.5, 0.0)
				_triangle(ramp_sides, _rear_point(edge, low_edge, PIT_LOW_Y),
					_rear_point(edge, 0.73, PIT_LOW_Y), _rear_point(edge, 0.73, _ledge_y(edge)), toward_walkway)
		else:
			var toward_pit := Vector3(0, 0, PIT_Z) - _rear_point((a + b) * 0.5, 0.73, 0.0)
			_quad(risers, _rear_point(a, 0.73, PIT_LOW_Y), _rear_point(b, 0.73, PIT_LOW_Y),
				_rear_point(b, 0.73, high_b), _rear_point(a, 0.73, high_a), toward_pit)
		_ring_patch(dry, a, b, 0.73, 1.0, high_a, high_b, high_a, high_b)
		if not (a >= 78.0 and b <= 102.0):
			var height := 6.2 + sin(i * 1.42) * 1.48
			var pa := _xz(_rear_point(a, 1.0, 0.0))
			var pb := _xz(_rear_point(b, 1.0, 0.0))
			_wall_line("PitRetainingRing", pa, pb, high_a - 0.39, high_b - 0.39, height, _brick, true)
			if i % 3 == 1:
				_wall_course(pa, pb, (high_a + high_b) * 0.5 + 1.42, 0.22, 0.58, _trim)
	_install_surface("CrescentWalkways", dry, _floor, true, true)
	_install_surface("TerraceRetainingWalls", risers, _char, true, true)
	_install_surface("CrescentBedrock", bedrock, _char, true, false)
	_install_surface("CrescentRamps", ramps, _floor, false, false)
	_install_surface("RampStoneSides", ramp_sides, _char, false, false)
	add_child(ramp_body)
	for angle: float in [27.0, 326.0]:
		var bank := _xz(_rear_point(angle, 0.0, 0.0))
		var tip := _xz(_rear_point(angle, 1.0, 0.0))
		_wall_line("CrescentEndPier", bank, tip, PIT_LOW_Y - 0.7, PIT_LOW_Y - 0.7, 7.6, _brick, true)
	_build_lake()
	_masonry_cover("PitShield", Vector3(-5.3, PIT_LOW_Y, -24.5), Vector3(1.6, 1.1, 0.86), -0.29)
	_masonry_cover("LowSlagCover", Vector3(-8.3, PIT_LOW_Y, -33.1), Vector3(2.35, 1.05, 0.91), 0.35)
	# The portal is inset into the outer wall. A freestanding base here used
	# to pinch the only route from the east platform to the western ramp.
	_entrance_arch(exit_position() + Vector3(0, 0, -1.46), 4.8, 4.8, 0.64)


func _ramp_limits(a: float, b: float) -> Vector2:
	for limits: Vector2 in REAR_RAMPS:
		if a >= limits.x and b <= limits.y:
			return limits
	return Vector2.ZERO


func _add_ramp_solid(body: StaticBody3D, a: Vector3, b: Vector3, c: Vector3) -> void:
	# A closed prism under each top triangle keeps the exact slope and supports its edges.
	var points := PackedVector3Array([a, b, c])
	for point: Vector3 in [a, b, c]:
		points.append(Vector3(point.x, BED_Y - 0.25, point.z))
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	var collider := CollisionShape3D.new()
	collider.shape = hull
	body.add_child(collider, true)


func _ledge_y(angle: float) -> float:
	if angle < 78.0:
		return PIT_HIGH_Y * (1.0 - smoothstep(46.0, 78.0, angle))
	return PIT_HIGH_Y * smoothstep(102.0, 132.0, angle)


func _rear_point(angle: float, fraction: float, height: float) -> Vector3:
	var rad := deg_to_rad(angle)
	var axis := Vector2(cos(rad), sin(rad))
	var inner := Vector2(3.1, PIT_Z) + axis * Vector2(7.25 + 0.43 * cos(rad * 3.0), 8.14 + 0.51 * sin(rad * 2.0))
	var outer := Vector2(0, PIT_Z) + axis * Vector2(17.9, 15.1)
	var point := inner.lerp(outer, fraction)
	return Vector3(point.x, height, point.y)


func _ring_patch(batch: SurfaceTool, a: float, b: float, inner: float, outer: float,
		inner_a: float, inner_b: float, outer_a: float, outer_b: float) -> void:
	_quad(batch, _rear_point(a, inner, inner_a), _rear_point(b, inner, inner_b),
		_rear_point(b, outer, outer_b), _rear_point(a, outer, outer_a), Vector3.UP)


func _build_lake() -> void:
	# Match the exact walkable rim samples; no rectangular collider lies under
	# the whole arena. The banks slope up from the genuine submerged bed.
	var bank := _surface_batch()
	var bed_outline := PackedVector2Array()
	var center := Vector2(3.1, PIT_Z)
	var waterline := inverse_lerp(PIT_LOW_Y, BED_Y, MOLTEN_Y)
	var angles: Array[float] = [0.0, 13.0]
	for angle: float in REAR_ANGLES:
		angles.append(angle)
	angles.append(344.0)
	for i in angles.size():
		var j := (i + 1) % angles.size()
		var top_a := _xz(_rear_point(angles[i], 0.0, PIT_LOW_Y))
		var top_b := _xz(_rear_point(angles[j], 0.0, PIT_LOW_Y))
		var inner_a := top_a.lerp(center, LAKE_BANK_INSET)
		var inner_b := top_b.lerp(center, LAKE_BANK_INSET)
		_lake_bank_outline.append(top_a)
		bed_outline.append(inner_a)
		_lake_outline.append(top_a.lerp(inner_a, waterline))
		_quad(bank, _at(top_a, PIT_LOW_Y), _at(top_b, PIT_LOW_Y), _at(inner_b, BED_Y),
			_at(inner_a, BED_Y), Vector3.UP)
		if angles[i] >= REAR_ANGLES[-1] or angles[i] < REAR_ANGLES[0]:
			# Close the open side of the crescent with a visible wall rooted below the lake bed.
			_wall_line("LakeEndRetainingWall", top_a, top_b, BED_Y - 0.4, BED_Y - 0.4, 6.8, _brick, true)
	_install_surface("SlopedBasaltLakeBanks", bank, _char, true, false)
	_level_polygon("SubmergedLakeBed", bed_outline, BED_Y, _char, true, false)
	_level_polygon("MoltenLavaSurface", _lake_outline, MOLTEN_Y, _molten, false, false)
	for pt: Vector3 in [Vector3(2.7, -1.1, -25.8), Vector3(1.0, -0.6, -34.8), Vector3(8.5, -1.1, -30.1)]:
		_lava_lights.append(_local_warm(pt, Color("ff6d37"), 2.8, 12.0))


func _build_towers() -> void:
	var artwork := TOWER_ART.new()
	var stone := _mat(Color.WHITE, 0.84)
	stone.vertex_color_use_as_albedo = true
	var pelts := ShaderMaterial.new()
	pelts.shader = TOWER_ART.FUR_SHADER
	var tall := artwork._tower_mesh(9.5, 1.53, stone, pelts)
	var short := artwork._tower_mesh(6.7, 1.20, stone, pelts)
	artwork.free()
	var positions := [Vector3(-13.6, 0.0, 8.1), Vector3(13.8, 0.0, 8.0), Vector3(-18.8, 1.25, -33.0),
		Vector3(11.3, 1.25, -44.3), Vector3(15.7, -0.1, -20.6)]
	for i in positions.size():
		var tower := MeshInstance3D.new()
		tower.name = "HideTower"
		tower.position = positions[i] + Vector3.UP * 0.35
		tower.mesh = tall if i % 2 == 0 else short
		tower.rotation.y = 0.16 * i
		add_child(tower, true)
		var radius := 2.7 if i % 2 == 0 else 2.15
		if i < 2:
			_solid_box("TowerFooting", positions[i] + Vector3.UP * 0.18,
				Vector3(radius, 0.48, radius), _brick, 0.16 * i, true)
			_solid_box("TowerShaft", positions[i] + Vector3.UP * 3.2,
				Vector3(radius * 0.92, 6.2, radius * 0.92), null, 0.16 * i, true)
		else:
			# The rear towers are part of the outer wall, clear of the walking ring.
			var base_height: float = positions[i].y - BED_Y
			_decor_box(self, "OuterTowerFoundation", positions[i] - Vector3.UP * base_height * 0.5,
				Vector3(radius, base_height + 0.48, radius), _brick).rotation.y = 0.16 * i


func _build_lighting() -> void:
	var preset := MonumentOptics.realm_preset("wrath")
	var world := WorldEnvironment.new()
	world.name = "SplitKilnEnvironment"
	world.environment = preload("res://environments/default_env.tres").duplicate() as Environment
	MonumentOptics.configure_environment(world.environment, preset["env"])
	world.environment.fog_density = 0.012
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "ForecourtKey"
	MonumentOptics.configure_sun(sun, preset["sun_rot"], preset["sun_color"], preset["sun_energy"])
	add_child(sun)
	_local_warm(Vector3(-5.0, 3.35, 2.5), Color("ffc095"), 3.3, 19.0)
	_local_warm(Vector3(-10.0, 4.2, -29.3), Color("e8ad87"), 2.7, 17.0)


func _local_warm(at: Vector3, tint: Color, energy: float, extent: float) -> OmniLight3D:
	var glow := OmniLight3D.new()
	glow.name = "KilnWarmth"
	glow.position = at
	glow.light_color = tint
	glow.light_energy = energy
	glow.omni_range = extent
	glow.omni_attenuation = 1.25
	add_child(glow, true)
	return glow


func _entrance_arch(at: Vector3, width: float, height: float, depth := 1.38) -> void:
	for side: float in [-1.0, 1.0]:
		var x := at.x + side * (width * 0.5 + 0.47)
		_solid_box("KilnPortalPier", Vector3(x, at.y + height * 0.5, at.z),
			Vector3(0.93, height, depth), _brick, 0.0, true)
		_decor_box(self, "PortalCollar", Vector3(x, at.y + 0.55, at.z), Vector3(1.06, 0.40, depth + 0.14), _trim)
		_decor_box(self, "PortalCollar", Vector3(x, at.y + height - 0.25, at.z), Vector3(1.1, 0.34, depth + 0.20), _trim)
	_decor_box(self, "PortalCrown", at + Vector3.UP * height, Vector3(width + 1.9, 0.68, depth + 0.24), _char)
	_decor_box(self, "PortalCrownTrim", at + Vector3.UP * (height + 0.35), Vector3(width + 2.14, 0.19, depth + 0.43), _trim)


func _masonry_cover(label: String, at: Vector3, size_value: Vector3, yaw: float) -> void:
	var body := _solid_box(label, at + Vector3.UP * size_value.y * 0.5, size_value, _brick, yaw, true)
	_decor_box(body, "BasaltToe", Vector3(0, -size_value.y * 0.29, 0),
		Vector3(size_value.x * 1.04, 0.19, size_value.z * 1.04), _char)
	_decor_box(body, "PorcelainCourse", Vector3(0, size_value.y * 0.36, 0),
		Vector3(size_value.x * 0.94, 0.13, size_value.z * 1.015), _trim)


func _brazier(at: Vector3) -> void:
	_decor_box(self, "BrazierBase", at, Vector3(0.95, 0.85, 0.81), _char)
	_decor_box(self, "BrazierCoal", at + Vector3.UP * 0.41, Vector3(0.61, 0.07, 0.53), _ember)
	_lava_lights.append(_local_warm(at + Vector3.UP * 0.7, Color("ff8f4a"), 1.45, 6.0))


func _wall_line(label: String, a: Vector2, b: Vector2, bottom_a: float, bottom_b: float,
		height: float, material: Material, navigation := false) -> void:
	var floor_a := _at(a, bottom_a)
	var floor_b := _at(b, bottom_b)
	var span := floor_b - floor_a
	var body := _solid_box(label, (floor_a + floor_b) * 0.5 + Vector3.UP * height * 0.5,
		Vector3(0.52, height, a.distance_to(b) + 0.44), material, atan2(span.x, span.z), navigation)
	_decor_box(body, "StoneLedge", Vector3(0, height * 0.49, 0),
		Vector3(0.65, 0.24, a.distance_to(b) + 0.44), _char)


func _wall_course(a: Vector2, b: Vector2, height: float, thickness: float,
		depth: float, material: Material) -> void:
	var span := b - a
	_decor_box(self, "RetainingCourse", _at((a + b) * 0.5, height),
		Vector3(depth, thickness, span.length()), material).rotation.y = atan2(span.x, span.y)


func _solid_box(label: String, at: Vector3, size_value: Vector3, material: Material,
		yaw: float, navigation: bool) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.position = at
	body.rotation.y = yaw
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = CollisionLayers.NONE
	if navigation:
		body.add_to_group("navigation_geometry")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size_value
	shape.shape = box
	body.add_child(shape)
	if material != null:
		_decor_box(body, "Masonry", Vector3.ZERO, size_value, material)
	add_child(body, true)
	return body


func _decor_box(host: Node3D, label: String, at: Vector3, size_value: Vector3,
		material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size_value
	instance.name = label
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	host.add_child(instance, true)
	return instance


func _level_polygon(label: String, outline: PackedVector2Array, height: float,
		material: Material, collision: bool, navigation: bool) -> void:
	var surface := _surface_batch()
	var indices := Geometry2D.triangulate_polygon(outline)
	for i in range(0, indices.size(), 3):
		_triangle(surface, _at(outline[indices[i]], height), _at(outline[indices[i + 1]], height),
			_at(outline[indices[i + 2]], height), Vector3.UP)
	_install_surface(label, surface, material, collision, navigation)


func _install_surface(label: String, surface: SurfaceTool, material: Material,
		collision: bool, navigation: bool) -> void:
	var mesh := surface.commit()
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.material_override = material
	if material == _molten:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	if collision:
		var body := StaticBody3D.new()
		body.name = label + "Collision"
		body.collision_layer = CollisionLayers.WORLD
		body.collision_mask = CollisionLayers.NONE
		if navigation:
			body.add_to_group("navigation_geometry")
		var collider := CollisionShape3D.new()
		collider.shape = mesh.create_trimesh_shape()
		body.add_child(collider)
		add_child(body)


func _surface_batch() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, facing: Vector3) -> void:
	_triangle(surface, a, b, c, facing)
	_triangle(surface, a, c, d, facing)


func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, facing: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var reverse := normal.dot(facing) < 0.0
	for point: Vector3 in [a, c if reverse else b, b if reverse else c]:
		surface.set_normal(-normal if reverse else normal)
		surface.set_uv(Vector2(inverse_lerp(-4.5, 11.7, point.x), point.z + 31.0))
		surface.set_uv2(Vector2(16.2, 1.0))
		surface.add_vertex(point)


func _glaze(color: Color, energy: float) -> StandardMaterial3D:
	var material := _mat(color, 0.48)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


func _xz(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


func _at(point: Vector2, height: float) -> Vector3:
	return Vector3(point.x, height, point.y)
