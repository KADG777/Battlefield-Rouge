extends Node3D
## A dry kiln shelf between two low lava channels, joined behind the exit.

const TOWERS := preload("res://environments/wrath/boss_ruin_towers.gd")
const MONUMENT := preload("res://environments/wrath/boss_kiln_monument.gd")
const MELT := preload("res://environments/wrath/boss_valley_lava.gdshader")
const LAVA_Y := -2.6
const BED_Y := -3.35
const LAVA_HIT := 12.0
const LAVA_INTERVAL := 0.65
const BOSS_RIM_HEIGHT := 10.0
const BOSS_RIM_WIDTH := 0.30
const RIM_X := 44.0
const REAR_BANK := -27.5
const REAR_RIM := -46.0
const SECTIONS := [-24.0, -19.0, -13.0, -7.0, 0.0, 6.0, 12.0, 18.0, 24.0]
const WEST_SHORE := [14.0, 15.0, 17.3, 15.6, 17.6, 15.0, 14.6, 17.6, 18.6]
const EAST_SHORE := [14.5, 16.6, 15.0, 17.3, 16.0, 17.1, 15.0, 15.8, 18.6]
## Section, centre within the section, and width at the foot of each lava cut.
const WEST_RUNS := {1: Vector2(0.55, 0.29), 3: Vector2(0.28, 0.48), 5: Vector2(0.62, 0.31),
	7: Vector2(0.42, 0.40), 9: Vector2(0.61, 0.27), 11: Vector2(0.45, 0.46)}
const EAST_RUNS := {2: Vector2(0.48, 0.43), 4: Vector2(0.64, 0.29), 6: Vector2(0.31, 0.40),
	8: Vector2(0.55, 0.46), 10: Vector2(0.66, 0.24), 12: Vector2(0.30, 0.42)}
const REAR_RUNS := {1: Vector2(0.64, 0.37), 3: Vector2(0.41, 0.49), 5: Vector2(0.25, 0.26),
	8: Vector2(0.67, 0.26), 10: Vector2(0.35, 0.53), 12: Vector2(0.48, 0.39)}
const FRONT_RUNS := {1: Vector2(0.38, 0.39), 2: Vector2(0.75, 0.18),
	11: Vector2(0.33, 0.48), 12: Vector2(0.71, 0.24)}
const STRATUM_UV := [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)]

var player: Player
## 领域坠落边界：玩家跌进熔岩槽按同一套 30 点坠落代价处理（复归平台 / 致命接复活与深渊演出）。
var void_fall: RealmVoid
var paving: ShaderMaterial
var _towers: TOWERS
var _rock := StandardMaterial3D.new()
var _lava := ShaderMaterial.new()
var _runoff := ShaderMaterial.new()
var _glows: Array[OmniLight3D] = []
var _enemy_lava_detector: Area3D
var _flow_time := 0.0
var _until_hit := 0.0


func _ready() -> void:
	_rock.vertex_color_use_as_albedo = true
	_rock.roughness = 0.94
	_lava.shader = MELT
	_runoff.shader = MELT
	_runoff.set_shader_parameter("cliff_flow", true)
	_build_shelf()
	_build_boss_boundary()
	_build_banks()
	_build_cliffs()
	_towers = TOWERS.new()
	_towers.name = "DamagedKilnTowers"
	_towers.lava_level = LAVA_Y
	add_child(_towers)
	var monument := MONUMENT.new()
	monument.name = "KilnMonument"
	add_child(monument)


func _build_shelf() -> void:
	var top := _surface()
	for i in SECTIONS.size() - 1:
		_quad(top, _shore(-1.0, i), _shore(1.0, i), _shore(1.0, i + 1), _shore(-1.0, i + 1), Vector3.UP)
	_install("ValleyCombatShelf", top, paving, true, true)
	# Low broken masonry gives cover on the flanks without cutting across the charge lane.
	_outcrop("WestKilnRemnant", Vector3(-10.7, -0.18, 4.3), Vector3(2.15, 1.62, 0.91), 0.32, true)
	_outcrop("EastKilnRemnant", Vector3(10.8, -0.15, -9.4), Vector3(2.42, 1.86, 1.22), -0.37, true)
	_outcrop("BrokenButtress", Vector3(11.7, -0.12, 12.8), Vector3(1.56, 0.94, 0.82), 0.51, true)
	# The exit can open at its original position. A low, solid ridge closes the far shore behind it.
	_outcrop("RearRetainingRidge", Vector3(0, -0.38, -24.3), Vector3(14.9, 1.9, 1.36), 0.0, false)
	_outcrop("EntranceRetainingRidge", Vector3(0, -0.38, 24.9), Vector3(19.0, 2.15, 1.86), 0.0, false)


func _build_boss_boundary() -> void:
	var boundary := StaticBody3D.new()
	boundary.name = "BossRimBoundary"
	boundary.collision_layer = CollisionLayers.WRATH_BOSS_BOUNDARY
	boundary.collision_mask = CollisionLayers.NONE
	add_child(boundary)
	for side: float in [-1.0, 1.0]:
		for index in SECTIONS.size() - 1:
			_boss_boundary_segment(boundary, _shore(side, index), _shore(side, index + 1))
	for index: int in [0, SECTIONS.size() - 1]:
		_boss_boundary_segment(boundary, _shore(-1.0, index), _shore(1.0, index))


func _boss_boundary_segment(boundary: StaticBody3D, start: Vector3, end: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# Overlap adjacent segments at the turns and extend down to the lava bed.
	box.size = Vector3(BOSS_RIM_WIDTH, BOSS_RIM_HEIGHT, start.distance_to(end) + BOSS_RIM_WIDTH)
	shape.shape = box
	var centre_y := BED_Y + BOSS_RIM_HEIGHT * 0.5
	shape.transform = Transform3D(Basis.looking_at(end - start),
		(start + end) * 0.5 + Vector3.UP * centre_y)
	boundary.add_child(shape, true)


func _build_banks() -> void:
	var dry := _surface()
	var floor := _surface()
	var melt := _surface()
	for side: float in [-1.0, 1.0]:
		for i in SECTIONS.size() - 1:
			var tint := Color("59403e").lerp(Color("34252b"), 0.5 + 0.5 * sin(i * 2.7 + side))
			var a := _shore(side, i)
			var b := _shore(side, i + 1)
			var wet_a := _water_edge(side, i)
			var wet_b := _water_edge(side, i + 1)
			# Shelves continue below the visible shoreline; the channel has a real bed.
			_quad(dry, a, wet_a, wet_b, b, Vector3.UP, tint)
			_quad(floor, wet_a, Vector3(side * RIM_X, BED_Y, a.z),
				Vector3(side * RIM_X, BED_Y, b.z), wet_b, Vector3.UP, Color("2d2026"))
			_quad(melt, wet_a, Vector3(side * RIM_X, LAVA_Y, a.z),
				Vector3(side * RIM_X, LAVA_Y, b.z), wet_b, Vector3.UP)
		var corner := _water_edge(side, 0)
		var rear_corner := Vector3(corner.x, LAVA_Y, REAR_BANK)
		_quad(melt, corner, Vector3(side * RIM_X, LAVA_Y, -24.0),
			Vector3(side * RIM_X, LAVA_Y, REAR_BANK), rear_corner, Vector3.UP)
		_triangle(dry, _shore(side, 0), corner, rear_corner, Vector3.UP, Color("4e3739"))
		_quad(floor, Vector3(0, BED_Y, 24), Vector3(side * RIM_X, BED_Y, 24),
			Vector3(side * RIM_X, 2.1, 29), Vector3(0, 2.1, 29), Vector3.UP, Color("403137"))
		_light_pool(Vector3(side * 23.0, 0.3, 13.0))
		_light_pool(Vector3(side * 24.0, 0.0, -11.0))
	var west := _water_edge(-1.0, 0).x
	var east := _water_edge(1.0, 0).x
	_quad(dry, _shore(-1.0, 0), _shore(1.0, 0), Vector3(east, LAVA_Y, REAR_BANK),
		Vector3(west, LAVA_Y, REAR_BANK), Vector3.UP, Color("483337"))
	_quad(melt, Vector3(-RIM_X, LAVA_Y, REAR_BANK), Vector3(RIM_X, LAVA_Y, REAR_BANK),
		Vector3(RIM_X, LAVA_Y, REAR_RIM), Vector3(-RIM_X, LAVA_Y, REAR_RIM), Vector3.UP)
	_quad(floor, Vector3(-RIM_X, BED_Y, -24.0), Vector3(RIM_X, BED_Y, -24.0),
		Vector3(RIM_X, BED_Y, REAR_RIM), Vector3(-RIM_X, BED_Y, REAR_RIM), Vector3.UP, Color("2d2026"))
	_install("BasaltBanks", dry, _rock, true, false, false, false)
	_install("LavaChannelBed", floor, _rock, true, false, false, true)
	var liquid := _install("ConnectedLavaSurface", melt, _lava)
	liquid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_install_enemy_lava_detector()


func _build_cliffs() -> void:
	var walls := _surface()
	var flows := _surface()
	for side: float in [-1.0, 1.0]:
		var runs := WEST_RUNS if side < 0 else EAST_RUNS
		var last := PackedVector3Array()
		for section in 13:
			var z := lerpf(REAR_RIM, 34.0, float(section) / 12.0)
			var phase := float(section) * 1.67 + side * 1.93
			var ledge := sin(phase) * 2.8
			var spire := sin(phase * 1.44 + 0.5) * 5.3 + cos(phase * 0.7) * 2.5
			var ring := PackedVector3Array([
				Vector3(side * (RIM_X - 0.35), BED_Y - 0.70, z),
				Vector3(side * (44.4 + ledge * 0.44), 2.2 + sin(phase) * 0.9, z),
				Vector3(side * (46.1 + ledge), 8.0 + sin(phase * 0.8) * 2.2, z + 0.5 * cos(phase)),
				Vector3(side * (47.4 + ledge * 0.75), 13.6 + cos(phase) * 2.5, z - 1.3 * sin(phase)),
				Vector3(side * (49.7 + ledge * 1.1), 21.0 + spire, z + 0.8 * cos(phase)),
				Vector3(side * (57.5 + ledge), 23.0 + spire * 0.90, z),
			])
			if not last.is_empty():
				_strata(walls, flows, last, ring, Vector3(-side, 0.35, 0), section, phase,
					runs.get(section, Vector2.ZERO))
			last = ring
	var prior := PackedVector3Array()
	for i in 13:
		var x := lerpf(-RIM_X, RIM_X, float(i) / 12.0)
		var wave := sin(i * 2.13) * 2.4
		var ridge := sin(i * 1.42) * 3.7 + 4.8 * absf(x / RIM_X)
		var rim := PackedVector3Array([
			Vector3(x, BED_Y - 0.70, REAR_RIM + 0.35),
			Vector3(x, 1.8 + wave * 0.3, REAR_RIM + wave * 0.4),
			Vector3(x, 6.6 + ridge * 0.53, REAR_RIM - 1.4 + wave),
			Vector3(x, 11.5 + wave, REAR_RIM - 2.0 + wave),
			Vector3(x, 17.2 + ridge, REAR_RIM - 7.0 + wave),
			Vector3(x, 21.0 + ridge, REAR_RIM - 15.0),
		])
		if not prior.is_empty():
			_strata(walls, flows, prior, rim, Vector3(0, 0.35, 1), i, wave,
				REAR_RUNS.get(i, Vector2.ZERO))
		prior = rim
	prior.clear()
	for i in 13:
		var x := lerpf(-RIM_X, RIM_X, float(i) / 12.0)
		var shoulder := 1.0 - smoothstep(14.0, 23.0, absf(x))
		var z := 23.85 + 4.9 * shoulder
		var rise := (1.0 - shoulder) * (8.4 + 3.5 * sin(i * 2.4))
		var rim := PackedVector3Array([
			Vector3(x, BED_Y - 0.55, z),
			Vector3(x, 1.0, z + 1.0),
			Vector3(x, 2.8 + 0.52 * rise, z + 3.4),
			Vector3(x, 4.1 + 0.70 * rise, z + 4.4),
			Vector3(x, 5.1 + rise, z + 5.8),
			Vector3(x, 5.5 + rise, z + 7.2),
		])
		if not prior.is_empty():
			_strata(walls, flows, prior, rim, Vector3(0, 0.28, -1), i, x * 0.07,
				FRONT_RUNS.get(i, Vector2.ZERO))
		prior = rim
	_install("GorgeWalls", walls, _rock, true)
	var runoff := _install("LavaCascades", flows, _runoff)
	runoff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_light_pool(Vector3(-16.0, 1.5, -39.5))
	_light_pool(Vector3(20.7, 4.0, -42.1))


func _strata(surface: SurfaceTool, flows: SurfaceTool, a: PackedVector3Array, b: PackedVector3Array,
		facing: Vector3, section: int, variation: float, stream: Vector2) -> void:
	const LAYERS := ["292129", "4b393e", "302831", "51434b", "3d3542"]
	for band in a.size() - 1:
		var tint := Color(LAYERS[band]).lightened(0.105 * absf(sin(variation + band * 4.9)))
		var corners: Array[Vector3] = [a[band], a[band + 1], b[band + 1], b[band]]
		var split := (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25
		split += facing * (0.24 + 1.22 * absf(sin(section * 4.1 + band * 3.8)))
		var tones := [tint.darkened(0.14), tint, tint.darkened(0.11), tint.lightened(0.046)]
		for edge in 4:
			var next := (edge + 1) % 4
			_triangle(surface, corners[edge], corners[next], split, facing, tones[edge])
			if stream.y > 0.0:
				var bounds_low := _run_bounds(stream, band, variation)
				var bounds_high := _run_bounds(stream, band + 1, variation)
				_runoff_face(flows, corners[edge], corners[next], split, facing,
					STRATUM_UV[edge], STRATUM_UV[next], bounds_low, bounds_high)


func _run_bounds(stream: Vector2, height_band: int, variation: float) -> Vector2:
	const WIDTH_FACTORS := [1.17, 1.0, 0.81, 0.74, 0.59, 0.16]
	var centre := stream.x + 0.10 * sin(height_band * 2.38 + variation)
	var half_width := stream.y * float(WIDTH_FACTORS[height_band]) * 0.5
	return Vector2(maxf(0.03, centre - half_width), minf(0.97, centre + half_width))


func _runoff_face(surface: SurfaceTool, a: Vector3, b: Vector3, ridge: Vector3,
		facing: Vector3, u: Vector2, v: Vector2, low: Vector2, high: Vector2) -> void:
	# Clip against each actual cliff triangle so the stream hugs the rock even
	# where a ridge protrudes. Its lowest band ends below the level of the lake.
	var middle := Vector2(0.5, 0.5)
	var strip := PackedVector2Array([
		Vector2(low.x, 0), Vector2(low.y, 0), Vector2(high.y, 1), Vector2(high.x, 1),
	])
	for polygon in Geometry2D.intersect_polygons(strip, PackedVector2Array([u, v, middle])):
		var points := PackedVector3Array()
		var uv := PackedVector2Array()
		var denom := (v - u).cross(middle - u)
		for flat: Vector2 in polygon:
			var w_b := (flat - u).cross(middle - u) / denom
			var w_ridge := (v - u).cross(flat - u) / denom
			var point := a + (b - a) * w_b + (ridge - a) * w_ridge
			points.append(point + facing * 0.11)
			var banks := low.lerp(high, flat.y)
			uv.append(Vector2(inverse_lerp(banks.x, banks.y, flat.x), -point.y))
		for i in range(1, points.size() - 1):
			var normal := (points[i + 1] - points[0]).cross(points[i] - points[0])
			if normal.length_squared() <= 0.00000001:
				continue
			var reverse := normal.dot(facing) < 0.0
			normal = normal.normalized()
			for index: int in [0, i + 1 if reverse else i, i if reverse else i + 1]:
				surface.set_normal(-normal if reverse else normal)
				surface.set_uv(uv[index])
				surface.add_vertex(points[index])


func _outcrop(label: String, at: Vector3, size_m: Vector3, angle: float, navigation: bool) -> void:
	var surface := _surface()
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for i in 8:
		var theta := TAU * i / 8.0 + PI * 0.125
		var rim := Vector3(cos(theta) * size_m.x, 0, sin(theta) * size_m.z).rotated(Vector3.UP, angle)
		low.append(at + rim)
		high.append(at + 0.82 * rim + Vector3.UP * size_m.y * (0.79 + 0.19 * sin(i * 2.3)))
	for i in 8:
		var j := (i + 1) % 8
		var tint := Color("604649").lerp(Color("9d7a68"), 0.32 + 0.32 * sin(i * 3.11))
		_quad(surface, low[i], low[j], high[j], high[i], low[i] + low[j] - 2.0 * at, tint)
		_triangle(surface, high[i], high[j], at + Vector3.UP * size_m.y, Vector3.UP, tint.lightened(0.11))
	_install(label, surface, _rock, true, navigation)


func _shore(side: float, i: int) -> Vector3:
	var bank := WEST_SHORE if side < 0.0 else EAST_SHORE
	return Vector3(side * bank[i], 0.0, SECTIONS[i])


func _water_edge(side: float, i: int) -> Vector3:
	var top := _shore(side, i)
	var slope_run := 3.8 + 0.63 * sin(i * 2.4 + side)
	return Vector3(top.x + side * slope_run, LAVA_Y, top.z)


func _inside_lava(feet: Vector3) -> bool:
	if feet.y > LAVA_Y + 0.10 or absf(feet.x) > RIM_X:
		return false
	if feet.z >= REAR_RIM and feet.z <= REAR_BANK:
		return true
	var side := -1.0 if feet.x < 0.0 else 1.0
	if feet.z < SECTIONS[0]:
		return feet.z >= REAR_BANK and absf(feet.x) >= absf(_water_edge(side, 0).x)
	for i in SECTIONS.size() - 1:
		if feet.z <= SECTIONS[i + 1]:
			var t := inverse_lerp(SECTIONS[i], SECTIONS[i + 1], feet.z)
			return absf(feet.x) >= absf(lerpf(_water_edge(side, i).x, _water_edge(side, i + 1).x, t))
	return false


func _physics_process(delta: float) -> void:
	_flow_time += delta
	_lava.set_shader_parameter("flow_time", _flow_time)
	_runoff.set_shader_parameter("flow_time", _flow_time)
	_until_hit = maxf(0.0, _until_hit - delta)
	_process_enemy_lava_traps()
	if _until_hit > 0.0 or not is_instance_valid(player) or player.health.is_dead():
		return
	if _inside_lava(to_local(player.global_position)):
		if is_instance_valid(void_fall):
			# 坠入熔岩槽等同坠出平台：固定 30 点真实生命并送回熔炉平台；
			# 生命不足时照常走复活拦截 / 深渊坠落死亡演出，不再原地反复烧血。
			void_fall.queue_fall_penalty(player)
		else:
			_until_hit = LAVA_INTERVAL
			player.health.apply_damage(LAVA_HIT, Hitbox.BodyPart.BODY, null, {"tag": &"lava"})


## 坠落边界的落点过滤：熔岩槽底与陡坡不算安全平台。
func is_safe_floor_global(point: Vector3) -> bool:
	var local := to_local(point)
	if local.y < -0.5:
		return false
	return not _inside_lava(local)


func _install_enemy_lava_detector() -> void:
	var area := Area3D.new()
	area.name = "BossValleyLavaEnemyDetector"
	area.collision_layer = CollisionLayers.NONE
	area.collision_mask = CollisionLayers.ENEMIES
	area.monitorable = false
	area.position = Vector3(0.0, LAVA_Y + 0.85, (REAR_RIM + 24.0) * 0.5)
	var box := BoxShape3D.new()
	box.size = Vector3(RIM_X * 2.0 + 2.0, 4.4, (24.0 - REAR_RIM) + 2.0)
	var col := CollisionShape3D.new()
	col.shape = box
	area.add_child(col)
	add_child(area)
	_enemy_lava_detector = area


func _process_enemy_lava_traps() -> void:
	if not is_instance_valid(_enemy_lava_detector):
		return
	for body in _enemy_lava_detector.get_overlapping_bodies():
		if not (body is Enemy):
			continue
		var enemy := body as Enemy
		if enemy.health == null or enemy.health.is_dead() or enemy.is_boss or enemy.is_flying:
			continue
		var feet := to_local(enemy.global_position)
		if feet.y <= LAVA_Y + 0.35 and _inside_lava(Vector3(feet.x, minf(feet.y, LAVA_Y), feet.z)):
			var parent_node := get_parent()
			if parent_node != null:
				LavaTrapVfx.spawn(parent_node, enemy.global_position)
			var killer: Node = player if is_instance_valid(player) else null
			var fatal := maxf(enemy.health.health + enemy.health.shield_points + 9999.0, 99999.0)
			enemy.health.apply_damage(fatal, Hitbox.BodyPart.BODY, killer, {
				"environmental_fatal": true,
				"true_damage": true,
				"tag": &"lava_trap",
				"lava_trap_kill": true,
			})
		elif feet.y <= -0.45:
			# Non-boss enemies knocked onto the steep non-walkable basalt bank slide down into lava
			# instead of stranding halfway down the gorge slope.
			var push_dir := Vector3(0.0, 0.0, -1.0) if feet.z < -23.5 else Vector3(signf(feet.x) if absf(feet.x) > 0.1 else 1.0, 0.0, 0.0)
			enemy.apply_fragment_impact(push_dir, 12.0, 0.35)
			enemy.velocity.y = minf(enemy.velocity.y, -4.0)


func set_deprivation(active: bool) -> void:
	_lava.set_shader_parameter("heat", 0.0 if active else 1.0)
	_runoff.set_shader_parameter("heat", 0.0 if active else 1.0)
	_until_hit = 0.0
	set_physics_process(not active)
	for glow in _glows:
		glow.visible = not active
	_towers.set_deprivation(active)


func _light_pool(at: Vector3) -> void:
	var bounce := OmniLight3D.new()
	bounce.name = "LavaBounce"
	bounce.position = at
	bounce.light_color = Color("ff7d36")
	bounce.light_energy = 1.65
	bounce.omni_range = 19.0
	bounce.omni_attenuation = 1.35
	add_child(bounce)
	_glows.append(bounce)


func _surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		facing: Vector3, tint := Color.WHITE) -> void:
	_triangle(surface, a, b, c, facing, tint)
	_triangle(surface, a, c, d, facing, tint)


func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		facing: Vector3, tint: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var reverse := normal.dot(facing) < 0.0
	for point: Vector3 in [a, c if reverse else b, b if reverse else c]:
		surface.set_normal(-normal if reverse else normal)
		surface.set_color(tint.srgb_to_linear())
		surface.add_vertex(point)


func _install(label: String, surface: SurfaceTool, material: Material, solid := false,
		navigation := false, walkable := true, lava_hazard := false) -> MeshInstance3D:
	var mesh := surface.commit()
	var visual := MeshInstance3D.new()
	visual.name = label
	visual.mesh = mesh
	visual.material_override = material
	add_child(visual)
	if solid:
		var body := StaticBody3D.new()
		body.name = label + "Collision"
		body.collision_layer = CollisionLayers.WORLD
		body.collision_mask = 0
		if not walkable:
			body.set_meta("walkable_surface", false)
		if lava_hazard:
			body.set_meta("lava_hazard", true)
		if navigation:
			body.add_to_group("navigation_geometry")
		var shape := CollisionShape3D.new()
		shape.shape = mesh.create_trimesh_shape()
		body.add_child(shape)
		add_child(body)
	return visual
