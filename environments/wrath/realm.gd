class_name WrathRealm
extends Node3D
## White porcelain plates split around hot fissures; all walking geometry is explicit.
const KILN_SHELL := preload("res://environments/wrath/cracked_kiln.gd")
const LAVA_POOLS := preload("res://environments/wrath/lava_pools.gd")
const BOSS_VALLEY := preload("res://environments/wrath/boss_valley.gd")
const WORKYARD := preload("res://environments/wrath/kiln_workyard.gd")
const FURNACE_TERRACES := preload("res://environments/wrath/furnace_terraces.gd")
const DEEP_KILN_THRESHOLD := -13.0
const TERRACE_THRESHOLDS := [9.0, -22.0]

@export var boss_arena := false
@export_range(0, 1) var chamber_style := 0
@export var divided_kiln := false
@export var furnace_terraces := false
var deprived := false
var audio_managed := false
var lava: Array[MeshInstance3D] = []
var steam: Array[CPUParticles3D] = []
var walls: Array[StaticBody3D] = []
var ambience: AudioStreamPlayer3D
var _white: StandardMaterial3D
var _hot: StandardMaterial3D
var _kiln_shell: KILN_SHELL
var lava_pools: LAVA_POOLS
var _boss_valley: BOSS_VALLEY
var _workyard: WORKYARD
var _terraces: FURNACE_TERRACES
var player: Player
var void_fall: RealmVoid

func _ready() -> void:
	var preset := MonumentOptics.realm_preset("wrath")
	var paving := MonumentOptics.make_stone_material(preset["floor"], true)
	if boss_arena:
		_boss_valley = BOSS_VALLEY.new()
		_boss_valley.name = "BossValley"
		_boss_valley.player = player
		_boss_valley.paving = paving
		add_child(_boss_valley)
		_boss_valley.set_deprivation(deprived)
		_install_kiln_lighting(preset)
		_install_ambience()
		_install_void()
		if is_instance_valid(_boss_valley) and is_instance_valid(void_fall):
			_boss_valley.void_fall = void_fall
			void_fall.safe_floor_validator = _boss_valley.is_safe_floor_global
		return
	if furnace_terraces:
		_terraces = FURNACE_TERRACES.new()
		_terraces.name = "FurnaceTerraces"
		_terraces.paving = paving
		add_child(_terraces)
		_terraces.set_deprivation(deprived)
		lava_pools = LAVA_POOLS.new()
		lava_pools.name = "SlagChannelLava"
		lava_pools.player = player
		lava_pools.beds = FURNACE_TERRACES.BEDS
		lava_pools.build_nav_blockers = false
		lava_pools.trench_slots = FURNACE_TERRACES.TRENCHES
		lava_pools.trench_z_range = Vector2(FURNACE_TERRACES.FAR_BANK, FURNACE_TERRACES.NEAR_BANK)
		lava_pools.position.y = FURNACE_TERRACES.TRENCH_FLOOR
		add_child(lava_pools)
		lava_pools.set_deprivation(deprived)
		var terrace_env: Dictionary = preset["env"].duplicate()
		terrace_env["zenith_color"] = Color("3b343f")
		terrace_env["horizon_color"] = Color("bc7151")
		terrace_env["fog_light_color"] = Color("935d50")
		terrace_env["volumetric_fog_albedo"] = Color("daaaa0")
		terrace_env["volumetric_fog_density"] = 0.0065
		preset["env"] = terrace_env
		preset["sun_color"] = Color("f5ddd0")
		_install_kiln_lighting(preset)
		_install_ambience()
		_install_void()
		return
	_white = _mat(Color(0.83, 0.80, 0.77), 0.7)
	_hot = _mat(Color(1.0, 0.10, 0.015), 0.25)
	_hot.emission_enabled = true
	_hot.emission = Color(1.0, 0.17, 0.025)
	_hot.emission_energy_multiplier = 3.0
	var cracked_kiln := provides_stage_lighting()
	var width := 52.0 if divided_kiln else 40.0
	var length := 64.0 if divided_kiln else 48.0
	var floor := _block("WalkableKiln", Vector3(0, -0.6, 0), Vector3(width, 1.2, length), true)
	if cracked_kiln:
		(floor.get_child(1) as MeshInstance3D).material_override = paving
	for side in [-1.0, 1.0]:
		var bank_count := 7 if divided_kiln else 5
		var bank_spacing := 9.2 if divided_kiln else 9.0
		for i in bank_count:
			var z := (-27.6 if divided_kiln else -20.0) + i * bank_spacing
			var wall := _block("TiltedFracture", Vector3(side * (width * 0.5 - 0.7), 2.4, z),
				Vector3(1.6, 5.5, 9.24 if divided_kiln else 7.4), true, Vector3(0.0, 0.0, side * 0.14))
			walls.append(wall)
			if not cracked_kiln:
				_spike(Vector3(side * 16.8, 0, z), Vector3(0.8, 3.5 + i % 2, 1.4), side * 0.25)
	for side in [-1.0, 1.0]:
		walls.append(_block("EndWall", Vector3(0, 1.4, side * (length * 0.5 - 0.2)), Vector3(width, 3, 0.5), true))
	for side in [-1.0, 1.0]:
		for i in 4:
			var pos := Vector3(side * (5.0 + i * 2.4), 0.025, -16.0 + i * 9.0)
			if not cracked_kiln:
				var crack := _mesh(pos, Vector3(0.20, 0.025, 8.0), _hot)
				crack.rotation.y = side * (0.4 + i * 0.11)
				lava.append(crack)
			_vent(pos)
	if not boss_arena:
		if cracked_kiln:
			var entry_cover := _block("KilnEntryCover", Vector3(8, 1.05, 7.1), Vector3(5.1, 2.1, 2.9), true, Vector3(0.0, -0.12, 0.0))
			var exit_cover := _block("KilnExitCover", Vector3(10.8, 1.15, -7.8), Vector3(4.7, 2.3, 2.8), true, Vector3(0.0, 0.23, 0.0))
			_kiln_shell = KILN_SHELL.new()
			_kiln_shell.name = "CrackedKilnScenery"
			if divided_kiln:
				_kiln_shell.bank_extension = 6.0
				_kiln_shell.rear_extension = 8.0
				_kiln_shell.fittings = KILN_SHELL.IRONWORK.new(_hot)
			add_child(_kiln_shell)
			_kiln_shell.dress_banks(walls.slice(0, -2))
			_kiln_shell.dress_cover(entry_cover)
			_kiln_shell.dress_cover(exit_cover)
			_kiln_shell.dress_end_wall(walls[-2])
			_build_kiln_floor_details()
			if divided_kiln:
				_build_divided_kiln()
			_kiln_shell.spillway.set_deprivation(deprived)
		else:
			for pos in [Vector3(-8, 0.7, 1), Vector3(8, 0.7, -10)]:
				_block("BrokenCover", pos, Vector3(3, 1.4, 3), true, Vector3(0.0, 0.0, 0.12))
	var wall_mat := MonumentOptics.make_stone_material(preset["wall"], false)
	var trim_mat := MonumentOptics.make_trim_material(preset["trim_color"])
	var dark_mat := MonumentOptics.make_obsidian_material(preset["obsidian_color"])
	MonumentOptics.apply_monument_override(self, wall_mat, paving, trim_mat, dark_mat)
	if divided_kiln:
		_workyard = WORKYARD.new()
		_workyard.name = "KilnWorkyard"
		_workyard.fittings = _kiln_shell.fittings
		add_child(_workyard)
		_kiln_shell.fittings.flush(_kiln_shell)
		_workyard.set_deprivation(deprived)
	_install_kiln_lighting(preset)
	_install_ambience()
	_install_void()


func _install_kiln_lighting(preset: Dictionary) -> void:
	var world := WorldEnvironment.new()
	world.name = "WrathEnvironment"
	world.environment = preload("res://environments/default_env.tres").duplicate() as Environment
	MonumentOptics.configure_environment(world.environment, preset["env"])
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "KilnSun"
	MonumentOptics.configure_sun(sun, preset["sun_rot"], preset["sun_color"], preset["sun_energy"])
	add_child(sun)
	var lava_bounce := OmniLight3D.new()
	lava_bounce.name = "LavaForegroundBounce"
	lava_bounce.position = Vector3(-2.0, 3.0, 9.0)
	lava_bounce.light_color = Color("ff935c")
	lava_bounce.light_energy = 4.6
	lava_bounce.omni_range = 24.0
	lava_bounce.omni_attenuation = 1.25
	lava_bounce.shadow_enabled = false
	add_child(lava_bounce)
	MonumentOptics.add_volumetric_shaft(
		self, Vector3(-8.0, 15.0, -14.0), Vector3(1.0, 0.0, 2.0),
		Color("ffc280"), 14.0, 4.0, 48.0, 36.0, true
	)
	MonumentOptics.add_reflection_probe(self)


func _install_ambience() -> void:
	ambience = AudioStreamPlayer3D.new()
	ambience.stream = _kiln_sound()
	ambience.position = Vector3(0, 1, -3)
	ambience.volume_db = -24.0
	ambience.max_distance = 70
	add_child(ambience)
	if not audio_managed and not deprived:
		ambience.play()

func _build_kiln_floor_details() -> void:
	var centers := [Vector2(-4.8, 3.7), Vector2(3.85, 3.5), Vector2(-5.2, -6.2), Vector2(5.9, -11.5)]
	var sizes := [Vector3(1.65, 3.8, 1.62), Vector3(1.58, 2.65, 1.54),
		Vector3(1.73, 3.35, 1.75), Vector3(1.65, 4.1, 1.80)]
	for i in centers.size():
		var size: Vector3 = sizes[i]
		var pillar := _block("KilnPillar%d" % (i + 1), Vector3(centers[i].x, size.y * 0.5, centers[i].y), size, true,
			Vector3(0.0, [-0.19, 0.26, 0.07, -0.23][i], 0.0))
		_kiln_shell.dress_pillar(pillar, i)
	lava_pools = LAVA_POOLS.new()
	lava_pools.name = "LavaPools"
	lava_pools.player = player
	add_child(lava_pools)
	lava_pools.set_deprivation(deprived)

func _build_divided_kiln() -> void:
	# Three staggered obstructions overlap in the entry sightline. Their open
	# tops and the continuous floor keep both halves of the kiln legible.
	var divider := _block("FurnaceCore", Vector3(0, 1.95, -8.8), Vector3(13.6, 3.9, 2.8), true)
	_kiln_shell.dress_divider(divider, _hot)
	for side: float in [-1.0, 1.0]:
		var pier_height := 3.10 if side < 0.0 else 4.25
		var pier := _block("FurnacePier", Vector3(side * 10.55, pier_height * 0.5, -13.9 if side < 0.0 else -12.35),
			Vector3(7.4, pier_height, 2.7), true)
		_kiln_shell.dress_cover(pier)
		var baffle := _block("LaneBaffle", Vector3(side * 22.3, 1.65, -5.3),
			Vector3(4.6, 3.3, 3.4), true)
		_kiln_shell.dress_cover(baffle)
		var front_cover := _block("ApproachCover", Vector3(side * 7.4, 1.2, 17.5 if side < 0.0 else 15.5),
			Vector3(4.9, 2.4, 1.8), true, Vector3(0.0, side * 0.19, 0.0))
		_kiln_shell.dress_cover(front_cover)
		var rear_cover := _block("DeepKilnCover", Vector3(side * 7.4, 1.35, -20.2),
			Vector3(5.2, 2.7, 2.3), true, Vector3(0.0, -side * 0.2, 0.0))
		_kiln_shell.dress_cover(rear_cover)
		for index in 5:
			# Flush inlays identify the dry route without another collision edge.
			var inlay := _mesh(Vector3(side * 16.9, 0.021, 1.0 - index * 3.1), Vector3(0.10, 0.02, 1.7), _hot)
			inlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var stack := _block("DeepKilnStack", Vector3(0, 2.0, -20.4), Vector3(3.0, 4.0, 2.6), true)
	_kiln_shell.dress_pillar(stack, 3)

func provides_stage_lighting() -> bool:
	return boss_arena or furnace_terraces or chamber_style == 1

## 坠落边界：玩家掉出去扣 20 点生命并回到上次稳定平台，敌人掉出去直接死。
func set_player(value: Player) -> void:
	player = value
	if is_instance_valid(_boss_valley):
		_boss_valley.player = value
	if is_instance_valid(lava_pools):
		lava_pools.player = value
	if is_instance_valid(void_fall):
		void_fall.setup(value)


func player_spawn() -> Vector3:
	if furnace_terraces:
		return Vector3(0, 0, 47)
	return Vector3(0, 0, 26 if divided_kiln else 16)


## Legacy five first, then flat kiln floor clear of lava beds, pillars, covers
## and the tilted outer walls in both chamber styles.
func spawn_points() -> Array[Vector3]:
	if furnace_terraces:
		return FURNACE_TERRACES.wave_points(0)
	if divided_kiln:
		return [
			Vector3(-8, 0.1, 6), Vector3(8, 0.1, 10), Vector3(-10, 0.1, 1),
			Vector3(2, 0.1, 1.4), Vector3(12, 0.1, -3), Vector3(-3, 0.1, 8),
			Vector3(1.5, 0.1, 10), Vector3(5, 0.1, 11), Vector3(9, 0.1, -2),
		]
	return [
		# 第一点固定分给穿刺者（variant = i % 3 落在 i=0）：后移到约 23 米外，
		# 避免玩家一进场就被冲锋。其余点保持上游的多波次布局。
		Vector3(-8, 0.1, -6), Vector3(8, 0.1, -4), Vector3(0, 0.1, -12),
		Vector3(-11, 0.1, -12), Vector3(11, 0.1, -14),
		Vector3(-13, 0.1, 6), Vector3(13, 0.1, 12),
		Vector3(-13, 0.1, -17), Vector3(3, 0.1, -18),
	]


func deep_kiln_spawn_points() -> Array[Vector3]:
	return [
		Vector3(-13, 0.1, -16), Vector3(-4, 0.1, -16), Vector3(3.5, 0.1, -15.2),
		Vector3(12, 0.1, -16), Vector3(-17, 0.1, -21.5), Vector3(17, 0.1, -21.5),
		Vector3(-15, 0.1, -27), Vector3(-8, 0.1, -27), Vector3(-3, 0.1, -25.5),
		Vector3(4.5, 0.1, -26), Vector3(10, 0.1, -26), Vector3(16, 0.1, -27),
		Vector3(-18, 0.1, -28.5), Vector3(0, 0.1, -16.7), Vector3(18, 0.1, -28.5),
	]


func is_inside_deep_kiln(world_position: Vector3) -> bool:
	return to_local(world_position).z < DEEP_KILN_THRESHOLD


func encounter_wave_points(wave_index: int) -> Array[Vector3]:
	return FURNACE_TERRACES.wave_points(wave_index) if furnace_terraces else deep_kiln_spawn_points()


func kiln_wave_threshold(wave_index: int) -> float:
	return TERRACE_THRESHOLDS[wave_index - 1] if furnace_terraces else DEEP_KILN_THRESHOLD


func exit_position() -> Vector3:
	if furnace_terraces:
		return Vector3(0, 0, -49.5)
	return Vector3(0, 0, -28 if divided_kiln else -20)


func _install_void() -> void:
	void_fall = RealmVoid.new()
	void_fall.name = "VoidFall"
	void_fall.spawn_fallback = player_spawn()
	add_child(void_fall)
	if is_instance_valid(player):
		void_fall.setup(player)


func set_audio_managed(active: bool) -> void:
	audio_managed = active
	if not is_instance_valid(ambience):
		return
	if active or deprived:
		ambience.stop()
	elif is_inside_tree():
		ambience.play()

func set_deprivation(active: bool) -> void:
	deprived = active
	if is_instance_valid(_boss_valley):
		_boss_valley.set_deprivation(active)
	if _hot != null:
		_hot.emission_energy_multiplier = 0.15 if active else 3.0
		_hot.albedo_color = Color(0.10, 0.085, 0.08) if active else Color(1.0, 0.10, 0.015)
	if is_instance_valid(_kiln_shell):
		_kiln_shell.spillway.set_deprivation(active)
	if is_instance_valid(lava_pools):
		lava_pools.set_deprivation(active)
	if is_instance_valid(_workyard):
		_workyard.set_deprivation(active)
	if is_instance_valid(_terraces):
		_terraces.set_deprivation(active)
	for particles in steam:
		particles.emitting = not active
	if is_instance_valid(ambience):
		if active or audio_managed:
			ambience.stop()
		else:
			ambience.play()

func _block(label: String, pos: Vector3, size_value: Vector3, solid: bool, rot := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = CollisionLayers.WORLD if solid else 0
	body.collision_mask = 0
	body.add_to_group("navigation_geometry")
	body.position = pos
	body.rotation = rot
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size_value
	shape.shape = box
	body.add_child(shape)
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size_value
	visual.mesh = mesh
	visual.material_override = _white
	body.add_child(visual)
	# Mark tall solid box interiors non-walkable without zero-margin carving so Recast
	# eliminates hollow-box interior polygons while still applying full agent_radius erosion.
	if solid and pos.y + size_value.y * 0.5 > 0.3 and is_zero_approx(rot.x) and is_zero_approx(rot.z):
		var obs := NavigationObstacle3D.new()
		obs.affect_navigation_mesh = true
		obs.carve_navigation_mesh = false
		obs.avoidance_enabled = false
		obs.position = Vector3(0.0, -size_value.y * 0.5 - 0.5, 0.0)
		obs.height = size_value.y + 1.0
		var hx := size_value.x * 0.5
		var hz := size_value.z * 0.5
		obs.vertices = PackedVector3Array([
			Vector3(-hx, 0.0, -hz), Vector3(hx, 0.0, -hz),
			Vector3(hx, 0.0, hz), Vector3(-hx, 0.0, hz),
		])
		body.add_child(obs)
	add_child(body)
	return body

func _mesh(pos: Vector3, size_value: Vector3, mat: Material) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size_value
	visual.mesh = mesh
	visual.material_override = mat
	add_child(visual)
	visual.position = pos
	return visual

func _spike(pos: Vector3, size_value: Vector3, tilt: float) -> void:
	var visual := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0
	mesh.bottom_radius = size_value.x
	mesh.height = size_value.y
	mesh.radial_segments = 4
	visual.mesh = mesh
	visual.material_override = _white
	visual.position = pos + Vector3.UP * size_value.y * 0.5
	visual.rotation.z = tilt
	add_child(visual)

func _vent(pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.amount = 18
	p.lifetime = 1.2
	p.direction = Vector3.UP
	p.spread = 16
	p.initial_velocity_min = 1.8
	p.initial_velocity_max = 3.2
	p.gravity = Vector3(0, 0.7, 0)
	p.scale_amount_min = 0.06
	p.scale_amount_max = 0.15
	p.color = Color(0.86, 0.75, 0.66, 0.18)
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1
	mesh.radial_segments = 6
	mesh.rings = 3
	p.mesh = mesh
	var mat := _mat(Color(0.8, 0.74, 0.7, 0.18), 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p.material_override = mat
	p.position = pos
	add_child(p)
	steam.append(p)

func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat

func _kiln_sound() -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	data.resize(rate * 4 * 2)
	for i in rate * 4:
		var t := float(i) / rate
		var hiss := sin(t * 17431.0) * sin(t * 12883.0) * 0.10
		var pulse := 0.5 + 0.5 * sin(t * TAU * 0.75)
		var metal := sin(t * TAU * 530.0) * sin(t * TAU * 0.25) * 0.045
		data.encode_s16(i * 2, int(clampf(hiss * pulse + metal, -1, 1) * 32767))
	var audio := AudioStreamWAV.new()
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate = rate
	audio.data = data
	audio.loop_mode = AudioStreamWAV.LOOP_FORWARD
	audio.loop_end = rate * 4
	return audio

func _exit_tree() -> void:
	if is_instance_valid(ambience):
		ambience.stop()
		ambience.stream = null
