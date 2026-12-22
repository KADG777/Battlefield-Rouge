class_name SorrowRealm
extends Node3D
const FLOODED_COURT := preload("res://environments/sorrow/flooded_court.gd")
const PROCESSION_COURT := preload("res://environments/sorrow/procession_court.gd")
const WHALE_BASIN := preload("res://environments/sorrow/whale_basin.gd")
const FLOODED_SKY := preload("res://environments/sorrow/flooded_sky.gdshader")
const WHIRLPOOL_RADIUS := 2.6
const WHIRLPOOL_DEPTH := 0.60
const WHIRLPOOL_INTERVAL := 5.0
const WHIRLPOOL_DURATION := 15.0
const WHIRLPOOL_LIMIT := int(WHIRLPOOL_DURATION / WHIRLPOOL_INTERVAL)
const WHIRLPOOL_PULL_SPEED := 11.0
const WHIRLPOOL_CORE_RADIUS := 0.80
const WHIRLPOOL_JITTER := 0.35
const WHIRLPOOL_CORE_TICK := 0.65
const WHIRLPOOL_CORE_DAMAGE := 6.0
const WHIRLPOOL_PULSE_INTERVAL := 3.0
const WHIRLPOOL_PULSE_RADIUS := 1.65
const WHIRLPOOL_PULSE_DAMAGE := 12.0
## Clear patches of water with enough room to form a full funnel.
const WHIRLPOOL_SITES := [
	Vector2(-14, 8), Vector2(-11, 15), Vector2(8, 8), Vector2(1, 10),
	Vector2(-10, 0), Vector2(-1, 4), Vector2(14, -3), Vector2(1, -5),
	Vector2(-13, -9), Vector2(0, -14), Vector2(-15, -16), Vector2(12, -15), Vector2(5, -18),
]

@export var boss_arena := false
@export_range(0, 1) var chamber_style := 0
@export_enum("Classic", "Vigil", "Archive") var ordinary_layout := 0
var deprived := false
var water_level := 0.14
var water: MeshInstance3D
var water_material: ShaderMaterial
var rain: GPUParticles3D
var platforms: Array[StaticBody3D] = []
var _refuge_bounds: Array[Rect2] = []
var columns: Array[Node3D] = []
var player: Player
var audio_managed := false
var splash: AudioStreamPlayer3D
var ripple_count := 0
var footstep_count := 0
var clock := 0.0
var _foot_left := 0.0
var _last_step := Vector3.INF
const RIPPLE_CAPACITY := 32
var _ripples := PackedVector4Array()
var _rain_motion: ShaderMaterial
var _walkers: Dictionary = {}
var _tears: Dictionary = {}
var movement_ripple_count := 0
var shot_ripple_count := 0
var tear_ripple_count := 0
var _white: StandardMaterial3D
var _court: FLOODED_COURT
var _hall_floor_visual: MeshInstance3D
var _basin_floor_visual: MeshInstance3D
var _whirlpool_rng: RandomNumberGenerator
var _ambient_funnel_sites: Array = WHIRLPOOL_SITES
var _whirlpools: Array[Vector4] = [] # x/z center, radius, birth time
var _whirlpool_pulse_at: Array[float] = []
var _whirlpool_core_timer := 0.0
var whirlpool_pulse_count := 0
var whirlpool_damage_ticks := 0
var _next_whirlpool_at := 0.0
## Lifetime the shader and the current share. Boss skills shorten it per spawn.
var _whirlpool_duration := WHIRLPOOL_DURATION
var mirror_environment: Environment
var void_fall: RealmVoid

func _ready() -> void:
	_white = StandardMaterial3D.new()
	_white.albedo_color = Color(0.75, 0.82, 0.84)
	_white.roughness = 0.62
	var size := PROCESSION_COURT.ARCHIVE_SIZE if ordinary_layout == 2 else Vector2(40, 48)
	var floor_body := _block("BasinFloor", Vector3(0,-0.5,0), Vector3(size.x,1,size.y))
	var banks: Array[StaticBody3D] = []
	if boss_arena:
		_make_round_court(floor_body)
	else:
		for side in [-1.0,1.0]:
			banks.append(_block("Boundary", Vector3(side*size.x*0.5,2,0), Vector3(0.5,4,size.y)))
			banks.append(_block("Boundary", Vector3(0,2,side*size.y*0.5), Vector3(size.x,4,0.5)))
	if boss_arena or ordinary_layout != 2:
		var plat_idx := 0
		# Leave a straight walk to the Vigil's left exit without moving the whale refuges.
		var rear_x := -8.15 if ordinary_layout == 1 and not boss_arena else -7.0
		for pos in [Vector3(-7,0.3,6),Vector3(7,0.3,-5),Vector3(rear_x,0.6,-13),Vector3(8,0.6,14)]:
			platforms.append(_block("DrowningPlatform",pos,Vector3(4, pos.y*2,4)))
			if not boss_arena:
				var top_y: float = pos.y * 2.0
				var inward: float = -signf(pos.x)
				GroundLocomotion3D.add_elevation_link_pair(
					self,
					"DrowningPlatform%d" % plat_idx,
					Vector3(pos.x + inward * 1.1, top_y, pos.z),
					Vector3(pos.x + inward * 3.1, 0.0, pos.z),
					true
				)
			plat_idx += 1
	if provides_stage_lighting():
		if boss_arena:
			_court = WHALE_BASIN.new()
		elif ordinary_layout > 0:
			var procession := PROCESSION_COURT.new()
			procession.archive = ordinary_layout == 2
			_court = procession
		else:
			_court = FLOODED_COURT.new()
		_court.name = "WhaleBasin" if boss_arena else "FloodedCourt"
		add_child(_court)
		_court.dress_basin(floor_body, banks, platforms)
		if boss_arena:
			_cache_refuge_bounds()
		if is_instance_valid(_hall_floor_visual):
			_hall_floor_visual.material_override = (floor_body.get_child(1) as MeshInstance3D).material_override
		if not boss_arena and not _court is PROCESSION_COURT:
			_build_basin_ruins()
	else:
		for side in [-1.0,1.0]:
			for i in 4:
				_column(Vector3(side*15,0,-18+i*11))
	if is_instance_valid(_court) or boss_arena:
		# The visible floor sits below the funnels, the walking collision stays level.
		_basin_floor_visual = floor_body.get_child(1) as MeshInstance3D
		_basin_floor_visual.position.y = -WHIRLPOOL_DEPTH
	water = MeshInstance3D.new()
	water.name = "MirrorWater"
	var plane := PlaneMesh.new()
	plane.size = WHALE_BASIN.RADII*2.0 if boss_arena else size - Vector2(0.4,0.4)
	if is_instance_valid(_court) or boss_arena:
		plane.subdivide_width = 171 if ordinary_layout == 2 else 95
		plane.subdivide_depth = 259 if ordinary_layout == 2 else 115
		water.extra_cull_margin = WHIRLPOOL_DEPTH
	water.mesh = plane
	water_material = ShaderMaterial.new()
	water_material.shader = preload("res://environments/sorrow/water_mirror.gdshader")
	if boss_arena:
		water_material.set_shader_parameter("basin_radii",WHALE_BASIN.RADII)
		water_material.set_shader_parameter("hall_width",WHALE_BASIN.HALL_HALF_WIDTH)
		water_material.set_shader_parameter("hall_end",WHALE_BASIN.HALL_END)
		water.custom_aabb = AABB(Vector3(-WHALE_BASIN.RADII.x,-2,WHALE_BASIN.HALL_END),
			Vector3(WHALE_BASIN.RADII.x*2,5,WHALE_BASIN.RADII.y-WHALE_BASIN.HALL_END))
		water_material.set_shader_parameter("rain_enabled",false)
	for i in RIPPLE_CAPACITY:
		_ripples.append(Vector4(0,0,-100,0))
	water_material.set_shader_parameter("ripples",_ripples)
	var preset := MonumentOptics.sorrow_style_preset("", boss_arena)
	if _court is PROCESSION_COURT:
		# A luminous overcast sky fills the shadowed faces, leaving the
		# player, HUD and the whale basin on their existing exposure.
		var sky: Dictionary = preset["env"]
		sky["ambient_light_energy"] = 1.62
		sky["fog_light_color"] = Color("799cb6")
		sky["fog_density"] = 0.0039
		sky["volumetric_fog_albedo"] = Color("c0daee")
		sky["adjustment_contrast"] = 1.055
		preset["sun_energy"] = 1.96
		var pool: Dictionary = preset["water"]
		pool["water_color"] = Color("244661")
		pool["deep_glow_color"] = Color("295574")
		pool["rim_emission_color"] = Color("4e869c")
		pool["foam_color"] = Color("8ab4c9")
		pool["micro_ripple_strength"] = 0.022
	var wcfg: Dictionary = preset.get("water", {})
	if not wcfg.is_empty():
		water_material.set_shader_parameter("water_color", wcfg.get("water_color", Color("091520")))
		water_material.set_shader_parameter("foam_color", wcfg.get("foam_color", Color("3b5d6e")))
		water_material.set_shader_parameter("rim_emission_color", wcfg.get("rim_emission_color", Color("102c3d")))
		water_material.set_shader_parameter("deep_glow_color", wcfg.get("deep_glow_color", Color("0c2030")))
		water_material.set_shader_parameter("roughness_base", float(wcfg.get("roughness_base", 0.055)))
		water_material.set_shader_parameter("micro_ripple_strength", float(wcfg.get("micro_ripple_strength", 0.015)))
	water.material_override = water_material
	add_child(water)
	set_water_level(water_level)
	_rain()
	splash = AudioStreamPlayer3D.new()
	splash.stream = _splash_sound()
	splash.volume_db = SorrowSoundBank.MOTION_VOLUME_DB
	splash.max_distance = 25
	add_child(splash)
	var wall_mat := MonumentOptics.make_sorrow_stone_material(preset["wall"], false, water_level)
	var floor_mat := MonumentOptics.make_stone_material(preset["floor"], true)
	var trim_mat := MonumentOptics.make_trim_material(
		preset["trim_color"],
		float(preset.get("trim_roughness", 0.30)),
		float(preset.get("trim_metallic", 0.86))
	)
	var dark_mat := MonumentOptics.make_obsidian_material(preset["obsidian_color"])
	# Keep BasinFloor on canonical mind_monument_stone while all walls/courts/boss architecture use Sorrow Ultra-1
	MonumentOptics.apply_monument_override(floor_body, wall_mat, floor_mat, trim_mat, dark_mat)
	MonumentOptics.apply_monument_override(self, wall_mat, floor_mat, trim_mat, dark_mat)
	var world := WorldEnvironment.new()
	world.name = "SorrowEnvironment"
	world.environment = preload("res://environments/default_env.tres").duplicate() as Environment
	mirror_environment = world.environment
	MonumentOptics.configure_environment(world.environment, preset["env"])
	if _court is PROCESSION_COURT:
		var rain_sky := ShaderMaterial.new()
		rain_sky.shader = FLOODED_SKY
		world.environment.sky.sky_material = rain_sky
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "SorrowOvercastSun"
	MonumentOptics.configure_sun(sun, preset["sun_rot"], preset["sun_color"], preset["sun_energy"], 140.0 if boss_arena else 120.0)
	add_child(sun)
	var shaft_col: Color = preset.get("shaft_color", Color("a6dcf2"))
	var shaft_e: float = float(preset.get("shaft_energy", 10.0))
	var shaft_fog: float = float(preset.get("shaft_fog", 3.4))
	var apse_col: Color = preset.get("apse_light_color", shaft_col)
	var apse_e: float = float(preset.get("apse_light_energy", 7.2))
	if boss_arena:
		# Sculpted cathedral apse light pouring through the drowned lancet onto the throne steps & pool axis
		MonumentOptics.add_volumetric_shaft(
			self, Vector3(0.0, 15.8, -44.8), Vector3(0.0, 1.2, -23.0),
			apse_col, apse_e * 1.55, shaft_fog * 1.15, 62.0, 38.0, true
		)
		MonumentOptics.add_volumetric_shaft(
			self, Vector3(-16.5, 22.0, -14.0), Vector3(4.0, 0.0, -28.0),
			shaft_col, shaft_e * 0.85, shaft_fog * 0.62, 56.0, 36.0, false
		)
		# Soft overhead arena key so the 4 rising-tide refuge islands read crisply in combat
		MonumentOptics.add_volumetric_shaft(
			self, Vector3(0.0, 21.0, 3.0), Vector3(0.0, 0.0, -5.0),
			shaft_col, 3.2, 0.32, 46.0, 56.0, false
		)
		var probe := MonumentOptics.add_reflection_probe(self, Vector3(68.0, 34.0, 92.0), Vector3(0.0, 10.0, -10.0), 0.52)
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		probe.box_projection = false
		probe.enable_shadows = true
	else:
		MonumentOptics.add_volumetric_shaft(
			self, Vector3(-15.5, 19.5, -14.0), Vector3(4.0, 0.0, -2.0),
			shaft_col, shaft_e, shaft_fog, 54.0, 36.0, true
		)
		MonumentOptics.add_volumetric_shaft(
			self, Vector3(0.0, 14.5, -28.5), Vector3(0.0, 1.2, -21.5),
			apse_col, apse_e, shaft_fog * 0.62, 32.0, 34.0, false
		)
		var probe := MonumentOptics.add_reflection_probe(self, Vector3(56.0, 28.0, 68.0), Vector3(0.0, 8.0, -2.0), 0.52)
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		probe.box_projection = false
		probe.enable_shadows = true
	Events.enemy_registered.connect(_register_walker)
	Events.gunshot.connect(_on_gunshot)
	get_tree().node_added.connect(_on_node_added)
	# A realm can be inserted after actors (standalone benches / restored rooms).
	_scan_existing(get_parent())
	_install_void()

func _make_round_court(floor_body: StaticBody3D) -> void:
	var stone := StaticBody3D.new()
	stone.name = "PalaceStone"
	stone.collision_layer = CollisionLayers.WORLD
	stone.collision_mask = 0
	stone.add_to_group("navigation_geometry")
	add_child(stone)
	var verts := PackedVector3Array()
	for i in WHALE_BASIN.RIM_COUNT:
		var a := WHALE_BASIN.shore(i)
		var b := WHALE_BASIN.shore(i+1)
		verts.append(a+Vector3.UP*0.5)
		verts.append(a-Vector3.UP*0.5)
		var center := (a+b)*0.5
		if WHALE_BASIN.is_hall_opening(center):
			continue
		for tier in 3:
			var pos := center+center.normalized()*(0.78+tier*0.79)+Vector3.UP*(0.57+tier*0.87)
			_solid(stone,pos,Vector3(1.82,1.12,a.distance_to(b)*(1.06+tier*0.04)),Basis.looking_at(b-a))
	# The extension overlaps the elliptical floor underwater. Its visible bed is
	# a few centimetres lower, so the two stone surfaces never compete for depth.
	var hall_length := -WHALE_BASIN.HALL_END
	var hall := _block("FloodedHallFloor",Vector3(0,-0.5,-hall_length*0.5),
		Vector3(WHALE_BASIN.HALL_HALF_WIDTH*2,1,hall_length))
	_hall_floor_visual = hall.get_child(1) as MeshInstance3D
	_hall_floor_visual.position.y = -WHIRLPOOL_DEPTH-0.055
	for side: float in [-1.0,1.0]:
		_solid(stone,Vector3(side*15.72,6.4,-31.3),Vector3(1.44,12.8,30.0))
		for z: float in WHALE_BASIN.PIER_ROWS:
			_solid(stone,Vector3(side*WHALE_BASIN.PIER_X,5.0,z),Vector3(1.55,10.0,1.55))
		_solid(stone,Vector3(side*13.6,0.6,-20.3+side),Vector3(1.65,1.5+side*0.65,1.65))
	_solid(stone,Vector3(0,7,WHALE_BASIN.HALL_END-0.65),Vector3(32,14,1.3))
	for i in 7:
		var height := 0.23+i*0.39
		_solid(stone,Vector3(0,height*0.5,-38.8-i*0.84),Vector3(12.8-i*0.70,height,0.90))
	_solid(stone,Vector3(0,2.85,-43.58),Vector3(4.4,0.75,2.8))
	_solid(stone,Vector3(0,4.5,-44.18),Vector3(2.4,5.85,0.52))

	var hull := ConvexPolygonShape3D.new()
	hull.points = verts
	(floor_body.get_child(0) as CollisionShape3D).shape = hull
	var disc := CylinderMesh.new()
	disc.radial_segments = WHALE_BASIN.RIM_COUNT
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 1.0
	var slab := floor_body.get_child(1) as MeshInstance3D
	slab.mesh = disc
	slab.scale = Vector3(WHALE_BASIN.RADII.x,1.0,WHALE_BASIN.RADII.y)

func _solid(body: StaticBody3D, center: Vector3, size_value: Vector3, orientation := Basis.IDENTITY) -> void:
	var shape := BoxShape3D.new()
	shape.size = size_value
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.transform = Transform3D(orientation,center)
	body.add_child(collider)

func inside_whale_pool(local_xz: Vector2, margin: float) -> bool:
	if local_xz.y <= 0 and local_xz.y >= WHALE_BASIN.HALL_END+margin and absf(local_xz.x) <= WHALE_BASIN.HALL_HALF_WIDTH-margin:
		return true
	return (local_xz/(WHALE_BASIN.RADII-Vector2.ONE*margin)).length_squared() <= 1.0

func _build_basin_ruins() -> void:
	var points := [Vector2(-4.8, 0.7), Vector2(4.6, 4.2), Vector2(-4.6, -9.9),
		Vector2(5.0, -12.0), Vector2(-12.8, -3.9), Vector2(10.7, 0.3)]
	var sizes := [Vector3(1.68, 3.6, 1.56), Vector3(1.76, 2.85, 1.60),
		Vector3(1.55, 2.55, 1.60), Vector3(1.96, 3.38, 1.65), Vector3(3.85, 1.30, 1.02), Vector3(2.75, 1.24, 0.95)]
	var ruins: Array[StaticBody3D] = []
	for i in points.size():
		var size: Vector3 = sizes[i]
		var block := _block("BasinRuin%d" % (i + 1), Vector3(points[i].x, size.y * 0.5, points[i].y), size)
		block.rotation.y = [0.17, -0.31, 0.24, 0.11, 0.51, -0.35][i]
		ruins.append(block)
	_court.dress_ruins(ruins)

func _cache_refuge_bounds() -> void:
	for deck in platforms:
		var center := Vector2(deck.position.x,deck.position.z)
		var bounds := Rect2(center-Vector2(2,2),Vector2(4,4))
		for child in deck.get_children():
			var collider := child as CollisionShape3D
			if collider == null or not collider.shape is ConvexPolygonShape3D:
				continue
			for vertex in (collider.shape as ConvexPolygonShape3D).points:
				var point: Vector3 = deck.transform*collider.transform*vertex
				bounds = bounds.expand(Vector2(point.x,point.z))
		_refuge_bounds.append(bounds)

func provides_stage_lighting() -> bool:
	return boss_arena or chamber_style == 1

func start_whirlpools(run_seed: int, room_index: int) -> void:
	if boss_arena or not is_instance_valid(_court):
		return
	_whirlpool_rng = RandomNumberGenerator.new()
	_whirlpool_rng.seed = run_seed ^ ((room_index + 1) * 0x47B9A13D)
	_whirlpools.clear()
	_whirlpool_pulse_at.clear()
	_whirlpool_core_timer = 0.0
	var sites: Array = PROCESSION_COURT.ARCHIVE_SITES if ordinary_layout == 2 else WHIRLPOOL_SITES
	_ambient_funnel_sites = sites
	if _court is PROCESSION_COURT:
		var clearance := WHIRLPOOL_RADIUS + WHIRLPOOL_JITTER * sqrt(2.0)
		_ambient_funnel_sites = sites.filter(func(site: Vector2) -> bool:
			return _whirlpool_site_clear(site,clearance,[]))
	_next_whirlpool_at = clock
	water_material.set_shader_parameter("whirlpool_lifetime", WHIRLPOOL_DURATION)
	water_material.set_shader_parameter("whirlpool_depth", WHIRLPOOL_DEPTH)
	_tick_whirlpools()


func _tick_whirlpools() -> void:
	if _whirlpool_rng == null or clock + 0.00001 < _next_whirlpool_at:
		return
	var clear_sites := _ambient_funnel_sites.filter(func(site: Vector2) -> bool:
		for funnel in _whirlpools:
			if site.distance_to(Vector2(funnel.x, funnel.y)) < 2.0 * WHIRLPOOL_RADIUS + WHIRLPOOL_JITTER * 2.0:
				return false
		return true)
	if clear_sites.is_empty():
		_next_whirlpool_at += WHIRLPOOL_INTERVAL
		return
	var center: Vector2 = clear_sites[_whirlpool_rng.randi_range(0, clear_sites.size() - 1)]
	center += Vector2(_whirlpool_rng.randf_range(-WHIRLPOOL_JITTER, WHIRLPOOL_JITTER),
		_whirlpool_rng.randf_range(-WHIRLPOOL_JITTER, WHIRLPOOL_JITTER))
	if _whirlpools.size() == WHIRLPOOL_LIMIT:
		_whirlpools.pop_front()
		if not _whirlpool_pulse_at.is_empty():
			_whirlpool_pulse_at.pop_front()
	_whirlpools.append(Vector4(center.x, center.y, WHIRLPOOL_RADIUS, _next_whirlpool_at))
	_whirlpool_pulse_at.append(_next_whirlpool_at + WHIRLPOOL_PULSE_INTERVAL)
	_next_whirlpool_at += WHIRLPOOL_INTERVAL
	_sync_whirlpools()

func _sync_whirlpools() -> void:
	if water_material == null:
		return
	var shader_funnels := PackedVector4Array(_whirlpools)
	shader_funnels.resize(WHIRLPOOL_LIMIT)
	water_material.set_shader_parameter("whirlpools",shader_funnels)

## Boss funnels carry their own lifetime, so the ambient cadence never expires
## them early while a nine-second funnel still clears on schedule.
func _prune_whirlpools() -> void:
	var live: Array[Vector4] = []
	var live_pulses: Array[float] = []
	for i in _whirlpools.size():
		var funnel := _whirlpools[i]
		if clock - funnel.w < _whirlpool_duration:
			live.append(funnel)
			var next_pulse := _whirlpool_pulse_at[i] if i < _whirlpool_pulse_at.size() else funnel.w + WHIRLPOOL_PULSE_INTERVAL
			live_pulses.append(next_pulse)
	if live.size() == _whirlpools.size():
		return
	_whirlpools = live
	_whirlpool_pulse_at = live_pulses
	_sync_whirlpools()


func _tick_whirlpool_hazard(delta: float) -> void:
	if deprived or not is_inside_tree() or get_tree().paused or _whirlpools.is_empty():
		_whirlpool_core_timer = 0.0
		return
	var player_alive := is_instance_valid(player) and is_instance_valid(player.health) and not player.health.is_dead()
	var player_in_water := player_alive and is_over_water(player.global_position)
	var player_local := to_local(player.global_position) if player_in_water else Vector3.ZERO
	var in_any_core := false
	var vfx_parent: Node = get_parent() if get_parent() != null else self

	for i in _whirlpools.size():
		var funnel := _whirlpools[i]
		var age := clock - funnel.w
		if age < 0.15 or age >= _whirlpool_duration:
			continue
		if player_in_water:
			var dist := Vector2(player_local.x - funnel.x, player_local.z - funnel.y).length()
			if dist <= WHIRLPOOL_CORE_RADIUS:
				in_any_core = true
		while i >= _whirlpool_pulse_at.size():
			_whirlpool_pulse_at.append(funnel.w + WHIRLPOOL_PULSE_INTERVAL)
		if clock + 0.00001 >= _whirlpool_pulse_at[i]:
			_whirlpool_pulse_at[i] += WHIRLPOOL_PULSE_INTERVAL
			whirlpool_pulse_count += 1
			var center_world := to_global(Vector3(funnel.x, water_level, funnel.y))
			var lifted := Vector3(center_world.x, BoonVfxStyle.surface_y(vfx_parent, center_world, 0.04), center_world.z)
			EnemyVfxStyle.spawn_ground_ripple(
				vfx_parent, lifted, WHIRLPOOL_PULSE_RADIUS * 1.15, 4,
				Color(0.08, 0.58, 1.0), Color(0.82, 0.98, 1.0), Color(0.01, 0.03, 0.08), 0.65
			)
			if player_in_water and not player.health.dash_invulnerable:
				var p_dist := Vector2(player_local.x - funnel.x, player_local.z - funnel.y).length()
				if p_dist <= WHIRLPOOL_PULSE_RADIUS and player.global_position.y < global_position.y + water_level + 0.85:
					player.health.apply_damage(WHIRLPOOL_PULSE_DAMAGE, Hitbox.BodyPart.BODY, self, {
						"tag": &"sorrow_whirlpool_pulse",
					})
					whirlpool_damage_ticks += 1

	if in_any_core and player_in_water and not player.health.dash_invulnerable:
		_whirlpool_core_timer += delta
		if _whirlpool_core_timer >= WHIRLPOOL_CORE_TICK:
			_whirlpool_core_timer -= WHIRLPOOL_CORE_TICK
			player.health.apply_damage(WHIRLPOOL_CORE_DAMAGE, Hitbox.BodyPart.BODY, self, {
				"tag": &"sorrow_whirlpool_core",
			})
			whirlpool_damage_ticks += 1
	else:
		_whirlpool_core_timer = 0.0

## Picks the nearest open-water spot for a funnel: inside the basin, clear of
## the four dry platforms and of every other funnel. Returns Vector3.INF when
## no non-overlapping spot exists.
func resolve_whirlpool_point(world_point: Vector3, radius := WHIRLPOOL_RADIUS, extra_avoid: Array[Vector3] = []) -> Vector3:
	_prune_whirlpools()
	var local := to_local(world_point)
	var bounds := PROCESSION_COURT.ARCHIVE_SIZE * 0.5 - Vector2.ONE * 3.5 if ordinary_layout == 2 else Vector2(16.5,20.5)
	var far_limit := -37.0 if boss_arena else -bounds.y
	var seed_point := Vector2(clampf(local.x,-bounds.x,bounds.x),clampf(local.z,far_limit,bounds.y))
	if _whirlpool_site_clear(seed_point,radius,extra_avoid):
		return to_global(Vector3(seed_point.x,water_level,seed_point.y))
	for ring: float in [1.0, 2.0, 3.0, 4.0]:
		for index in 8:
			var angle := TAU*index/8.0
			var candidate: Vector2 = seed_point+Vector2(cos(angle),sin(angle))*radius*ring
			if absf(candidate.x) > bounds.x or candidate.y < far_limit or candidate.y > bounds.y:
				continue
			if _whirlpool_site_clear(candidate,radius,extra_avoid):
				return to_global(Vector3(candidate.x,water_level,candidate.y))
	return Vector3.INF

func _whirlpool_site_clear(candidate: Vector2, radius: float, extra_avoid: Array[Vector3]) -> bool:
	if boss_arena and not inside_whale_pool(candidate,radius):
		return false
	if _court is PROCESSION_COURT and not (_court as PROCESSION_COURT).funnel_clear(candidate,radius):
		return false
	for i in platforms.size():
		var platform := platforms[i]
		var bounds := _refuge_bounds[i] if boss_arena else Rect2(Vector2(platform.position.x-2,platform.position.z-2),Vector2(4,4))
		if candidate.distance_squared_to(candidate.clamp(bounds.position,bounds.end)) < radius*radius:
			return false
	for funnel in _whirlpools:
		if candidate.distance_to(Vector2(funnel.x,funnel.y)) < radius+funnel.z:
			return false
	for point in extra_avoid:
		var avoid := to_local(point)
		if candidate.distance_to(Vector2(avoid.x,avoid.z)) < radius*2.0:
			return false
	return true

func spawn_whirlpool(world_point: Vector3, radius := WHIRLPOOL_RADIUS, duration := WHIRLPOOL_DURATION) -> Vector3:
	_prune_whirlpools()
	if deprived or not is_inside_tree() or _whirlpools.size() >= WHIRLPOOL_LIMIT:
		return Vector3.INF
	var spot := resolve_whirlpool_point(world_point,radius)
	if spot == Vector3.INF:
		return Vector3.INF
	var local := to_local(spot)
	_whirlpool_duration = duration
	if water_material != null:
		water_material.set_shader_parameter("whirlpool_lifetime",_whirlpool_duration)
		water_material.set_shader_parameter("whirlpool_depth",WHIRLPOOL_DEPTH)
	_whirlpools.append(Vector4(local.x,local.z,radius,clock))
	_whirlpool_pulse_at.append(clock + WHIRLPOOL_PULSE_INTERVAL)
	_sync_whirlpools()
	add_ripple(spot,1.8)
	return spot

func clear_whirlpools() -> void:
	_whirlpools.clear()
	_whirlpool_pulse_at.clear()
	_whirlpool_core_timer = 0.0
	_sync_whirlpools()

func active_whirlpool_count() -> int:
	_prune_whirlpools()
	return _whirlpools.size()


func _ground_current(point: Vector3) -> Vector4:
	if deprived or not is_inside_tree() or not is_over_water(point):
		return Vector4.ZERO
	var local := to_local(point)
	for funnel in _whirlpools:
		var toward := Vector2(funnel.x - local.x, funnel.y - local.z)
		var distance := toward.length()
		if distance >= funnel.z:
			continue
		var age := clock - funnel.w
		var strength := smoothstep(0.0, 0.55, age) * smoothstep(0.0, 0.55, _whirlpool_duration - age)
		var in_core := distance <= WHIRLPOOL_CORE_RADIUS and age >= 0.15 and age < _whirlpool_duration
		# Slow down at the center so the current settles the player without oscillating.
		var falloff := minf(distance / WHIRLPOOL_CORE_RADIUS, 1.0) * (1.0 - smoothstep(0.70, 1.0, distance / funnel.z))
		var flow := toward.normalized() * WHIRLPOOL_PULL_SPEED * falloff * strength
		var world_flow := global_basis * Vector3(flow.x, 0.0, flow.y)
		return Vector4(world_flow.x, world_flow.y, world_flow.z, 1.0 if in_core else 0.0)
	return Vector4.ZERO

## 坠落边界：玩家掉出去扣 20 点生命并回到上次稳定平台，敌人掉出去直接死。
func player_spawn() -> Vector3:
	return Vector3(0, 0, 47 if ordinary_layout == 2 else 16)


## Legacy five first, then open basin floor clear of BasinRuins, platform
## edges and the boundary walls in both chamber styles.
func spawn_points() -> Array[Vector3]:
	if ordinary_layout == 2:
		return [
			Vector3(-7,0.1,33), Vector3(4,0.1,32), Vector3(-3,0.1,27),
			Vector3(12,0.1,28), Vector3(-14,0.1,25), Vector3(14,0.1,38),
			Vector3(-17,0.1,30), Vector3(6,0.1,23), Vector3(2,0.1,30),
		]
	return [
		Vector3(-8, 0.1, 3), Vector3(11.5, 0.1, -4), Vector3(0, 0.1, -12),
		Vector3(-11, 0.1, -12), Vector3(11, 0.1, -14),
		Vector3(-14, 0.1, 10), Vector3(14, 0.1, 8),
		Vector3(-12, 0.1, -19), Vector3(2, 0.1, 8),
	]

func court_wave_threshold(next_wave: int) -> float:
	# The vigil centre aisle, or the near and far edges of the archive ring.
	return -1.0 if ordinary_layout == 1 else (9.0 if next_wave == 1 else -22.0)


func court_wave_points(wave_index: int) -> Array[Vector3]:
	if ordinary_layout == 1:
		if wave_index == 0:
			return [Vector3(-8,0.1,3), Vector3(6,0.1,1.5), Vector3(0,0.1,0.2),
				Vector3(14,0.1,8), Vector3(-14,0.1,10)]
		return [Vector3(-11,0.1,-12), Vector3(11,0.1,-14), Vector3(0,0.1,-12),
			Vector3(-12,0.1,-19), Vector3(13,0.1,-18), Vector3(3,0.1,-16), Vector3(-3,0.1,-16)]
	if wave_index == 0:
		return spawn_points()
	if wave_index == 1:
		return [Vector3(-13,0.1,-2), Vector3(14,0.1,-4), Vector3(-9.6,0.1,-5.2),
			Vector3(9.6,0.1,-5.2), Vector3(-15,0.1,-8), Vector3(15,0.1,-8),
			Vector3(-3,0.1,-4), Vector3(1,0.1,-4)]
	return rear_spawn_points()


func rear_spawn_points() -> Array[Vector3]:
	return [
		Vector3(-7,0.1,-33), Vector3(5,0.1,-35), Vector3(-14,0.1,-31),
		Vector3(14,0.1,-34), Vector3(9,0.1,-39), Vector3(-9,0.1,-39),
		Vector3(1,0.1,-37), Vector3(-17,0.1,-36), Vector3(18,0.1,-35),
	]


func exit_position() -> Vector3:
	if ordinary_layout == 2:
		return Vector3(0,0,-49.5)
	return Vector3(7.8,0,-35.0) if boss_arena else Vector3(0,0,-20)


func _install_void() -> void:
	void_fall = RealmVoid.new()
	void_fall.name = "VoidFall"
	void_fall.spawn_fallback = player_spawn()
	add_child(void_fall)
	if is_instance_valid(player):
		void_fall.setup(player)

## Room audio owns splashes in production; standalone geometry keeps fallback.
func set_audio_managed(active: bool) -> void:
	audio_managed = active
	if active and is_instance_valid(splash): splash.stop()

func set_player(value: Player) -> void:
	player = value
	if is_instance_valid(_court) or boss_arena:
		player.realm_effects.ground_current = _ground_current
	_register_walker(value)
	# RealmStage also owns a generic WorldEnvironment; use an explicit camera
	# override so sorrow SSR cannot depend on world-environment ready order.
	player.view_camera.environment = mirror_environment
	if is_instance_valid(void_fall):
		void_fall.setup(value)

func set_water_level(value: float) -> void:
	water_level = clampf(value,0.0,1.7)
	if is_instance_valid(water):
		water.position.y = water_level
	if is_instance_valid(_court):
		_court.set_water_height(water_level)
	if _rain_motion != null:
		_rain_motion.set_shader_parameter("water_level",water_level)

func set_deprivation(active: bool) -> void:
	deprived = active
	_walkers.clear()
	_last_step = Vector3.INF
	if water_material != null:
		for i in RIPPLE_CAPACITY:
			_ripples[i] = Vector4(0,0,-100,0)
		water_material.set_shader_parameter("ripples",_ripples)
		water_material.set_shader_parameter("rain_enabled",not active and not boss_arena)
	if not active:
		_scan_existing(get_parent())
	if is_instance_valid(water):
		water.visible = not active
	if is_instance_valid(rain):
		rain.emitting = not active
		rain.visible = not active
	if active and is_instance_valid(splash):
		splash.stop()
	if _white != null:
		_white.albedo_color = Color(0.72,0.69,0.66) if active else Color(0.75,0.82,0.84)
	if active:
		clear_whirlpools()
	if is_instance_valid(_basin_floor_visual):
		_basin_floor_visual.position.y = 0.0 if active else -WHIRLPOOL_DEPTH
	if is_instance_valid(_hall_floor_visual):
		_hall_floor_visual.position.y = -0.055 if active else -WHIRLPOOL_DEPTH-0.055
	if is_instance_valid(_court):
		_court.set_deprivation(active)

## Presentation only. Existing dive/resurface callers and splash audio keep
## their interface. Positions are checked against this basin before allocation.
func add_ripple(point: Vector3, strength := 1.0) -> void:
	if deprived or not is_inside_tree() or get_tree().paused or not is_over_water(point,0.42):
		return
	var local := to_local(point)
	_ripples[ripple_count % RIPPLE_CAPACITY] = Vector4(local.x,local.z,clock,clampf(strength,0.1,2.0))
	ripple_count += 1
	water_material.set_shader_parameter("ripples",_ripples)

func is_over_water(point: Vector3, allowance := 0.04) -> bool:
	var local := to_local(point)
	if local.y < -0.15 or local.y > water_level+allowance:
		return false
	if boss_arena:
		return inside_whale_pool(Vector2(local.x,local.z),0.0)
	if ordinary_layout == 2:
		return absf(local.x) < 35.75 and absf(local.z) < 53.75
	return absf(local.x) < 19.75 and absf(local.z) < 23.7

func _belongs(node: Node) -> bool:
	return is_instance_valid(node) and is_instance_valid(get_parent()) and get_parent().is_ancestor_of(node)

func _register_walker(node: Node3D) -> void:
	if not _belongs(node) or not node is CharacterBody3D:
		return
	_walkers[node.get_instance_id()] = {"ref":weakref(node),"point":node.global_position,"side":1.0}

func _on_node_added(node: Node) -> void:
	if node is TearCrystal and _belongs(node):
		# spawn_tear sets position after add_child; observe it on the next tick.
		if not _tears.has(node.get_instance_id()):
			_tears[node.get_instance_id()] = {"ref":weakref(node),"landed":false}
			node.tree_exiting.connect(_on_tear_exiting.bind(node),CONNECT_ONE_SHOT)

func _scan_existing(root: Node) -> void:
	for child in root.get_children():
		if child is Enemy or child is Player:
			_register_walker(child)
		elif child is TearCrystal:
			_on_node_added(child)
		_scan_existing(child)

func _tick_visuals() -> void:
	for key: int in _walkers.keys():
		var entry: Dictionary = _walkers[key]
		var body := entry.ref.get_ref() as CharacterBody3D
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			_walkers.erase(key)
			continue
		var point := body.global_position
		var health := body.get("health") as Health
		if health == null or health.is_dead() or not is_over_water(point) or not body.is_on_floor():
			entry.point = point
			continue
		var distance := point.distance_to(entry.point)
		# Teleports/resurfacing must not draw a wake across the whole room.
		if distance > 5.5:
			entry.point = point
			continue
		var fast := Vector2(body.velocity.x,body.velocity.z).length() > 10.0
		var spacing := 0.32 if fast else 0.6
		if distance < spacing:
			continue
		var origin: Vector3 = entry.point
		var count := mini(6,int(distance / spacing))
		for i in count:
			var foot: Vector3 = origin.move_toward(point,(i+1)*spacing) + body.global_basis.x * entry.side * 0.11
			add_ripple(foot,1.6 if fast else 0.8)
			movement_ripple_count += 1
			entry.side *= -1.0
		entry.point = origin.move_toward(point,count*spacing)
	for key: int in _tears.keys():
		var entry: Dictionary = _tears[key]
		var tear := entry.ref.get_ref() as TearCrystal
		if not is_instance_valid(tear):
			_tears.erase(key)
			continue
		if tear.consumed:
			_tear_ring(tear.global_position,1.8)
			_tears.erase(key)
		elif not entry.landed:
			_tear_ring(tear.global_position,0.8)
			entry.landed = true

func _on_tear_exiting(tear: TearCrystal) -> void:
	if _tears.has(tear.get_instance_id()) and tear.consumed and not is_queued_for_deletion():
		_tear_ring(tear.global_position,1.8)
	_tears.erase(tear.get_instance_id())

func _tear_ring(point: Vector3, strength: float) -> void:
	var before := ripple_count
	add_ripple(point,strength)
	if ripple_count > before:
		tear_ripple_count += 1

func _on_gunshot(point: Vector3) -> void:
	if deprived or get_tree().paused or not _belongs(player):
		return
	# A successful shot transmits its recoil to the shooter's wet feet.
	# Do not re-raycast an approximate aim direction: the weapon owns spread
	# and hit resolution. Real tear firing/pickup is observed independently.
	if player.health.is_dead() or point.distance_to(player.weapon.global_position) > 0.1:
		return
	var before := ripple_count
	if is_over_water(player.global_position):
		add_ripple(player.global_position,0.65)
	shot_ripple_count += ripple_count - before

func _physics_process(delta: float) -> void:
	if deprived:
		return
	clock += delta
	_tick_whirlpools()
	_prune_whirlpools()
	_tick_whirlpool_hazard(delta)
	if is_instance_valid(_court):
		_court.set_clock(clock)
	water_material.set_shader_parameter("clock",clock)
	if _rain_motion != null:
		_rain_motion.set_shader_parameter("clock",clock)
	_tick_visuals()
	_foot_left -= delta
	if not is_instance_valid(player) or player.health.is_dead():
		return
	var point := player.global_position
	if point.y > water_level or not player.is_on_floor():
		return
	if _last_step == Vector3.INF:
		_last_step = point
	if _foot_left <= 0 and point.distance_to(_last_step) > 0.5:
		_last_step = point
		_foot_left = 0.3
		add_ripple(point)
		if not audio_managed:
			splash.global_position = point
			splash.play()
		footstep_count += 1

func _block(label: String, pos: Vector3, size_value: Vector3) -> StaticBody3D:
	var node := StaticBody3D.new()
	node.name = label
	node.collision_layer = CollisionLayers.WORLD
	node.collision_mask = 0
	node.add_to_group("navigation_geometry")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size_value
	shape.shape = box
	node.add_child(shape)
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size_value
	visual.mesh = mesh
	visual.material_override = _white
	node.add_child(visual)
	node.position = pos
	add_child(node)
	return node

func _column(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	columns.append(root)
	for tier in 6:
		var mesh := CylinderMesh.new()
		mesh.radial_segments = 7
		mesh.top_radius = 0.48 + tier * 0.04
		mesh.bottom_radius = 0.6 + (5-tier)*0.11
		mesh.height = 0.9
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.material_override = _white
		part.position = Vector3(sin(tier*0.7)*0.30,tier*0.76+0.4,0)
		part.rotation.z = sin(tier)*0.10
		root.add_child(part)
	for i in 4:
		var melt := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.08
		cone.bottom_radius = 0.3
		cone.height = 2.3+i*0.3
		cone.radial_segments = 5
		melt.mesh = cone
		melt.material_override = _white
		melt.position = Vector3(sin(i*1.7)*0.7,cone.height*0.5,cos(i*1.7)*0.6)
		root.add_child(melt)

func _rain() -> void:
	if boss_arena:
		rain = GPUParticles3D.new()
		rain.name = "PalaceSnow"
		rain.amount = 920
		rain.lifetime = 12.0
		rain.preprocess = 9.0
		rain.fixed_fps = 20
		rain.position = Vector3(0,8.0,4.0)
		rain.visibility_aabb = AABB(Vector3(-27,-12,-32),Vector3(54,30,64))
		var snow := ParticleProcessMaterial.new()
		snow.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		snow.emission_box_extents = Vector3(23,7,22)
		snow.direction = Vector3(0.28,-1,0.13)
		snow.spread = 13
		snow.gravity = Vector3(0.015,-0.044,0)
		snow.initial_velocity_min = 0.50
		snow.initial_velocity_max = 0.98
		snow.scale_min = 0.65
		snow.scale_max = 1.4
		rain.process_material = snow
		var flake := SphereMesh.new()
		flake.radius = 0.011
		flake.height = 0.022
		flake.radial_segments = 4
		flake.rings = 1
		var frost := StandardMaterial3D.new()
		frost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		frost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		frost.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		frost.distance_fade_min_distance = 4.5
		frost.distance_fade_max_distance = 13.0
		frost.albedo_color = Color(0.76, 0.84, 0.92, 0.30)
		flake.material = frost
		rain.draw_pass_1 = flake
		rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rain)
		return
	rain = preload("res://environments/sorrow/rain_particles.tscn").instantiate() as GPUParticles3D
	_rain_motion = rain.process_material as ShaderMaterial
	if ordinary_layout == 2:
		# Match the existing 1.58 m drop spacing and keep GPU impacts in lockstep.
		var grid := Vector2(45,68)
		rain.amount = int(grid.x * grid.y)
		rain.visibility_aabb = AABB(Vector3(-36,0,-54),Vector3(72,14,108))
		_rain_motion.set_shader_parameter("rain_grid",grid)
		water_material.set_shader_parameter("rain_grid",grid)
	_rain_motion.set_shader_parameter("water_level",water_level)
	add_child(rain)

func _splash_sound() -> AudioStreamWAV:
	return SorrowSoundBank.get_sound(&"water_step")

func _exit_tree() -> void:
	if Events.enemy_registered.is_connected(_register_walker):
		Events.enemy_registered.disconnect(_register_walker)
	if Events.gunshot.is_connected(_on_gunshot):
		Events.gunshot.disconnect(_on_gunshot)
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	_walkers.clear()
	_tears.clear()
	if is_instance_valid(splash):
		splash.stop()
		splash.stream = null
