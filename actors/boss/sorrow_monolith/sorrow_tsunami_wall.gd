class_name SorrowTsunamiWall
extends Node3D
## Cross-arena low-altitude curling tsunami wave wall with jump and dash counterplay.
## Built with a custom curling wave-crest ArrayMesh + BoonVfxStyle SHADER_SORROW_CREST
## and ground foam wake (SHADER_SORROW_RIPPLE), lifted via BoonVfxStyle.surface_y().

const WALL_WIDTH := 28.0
const WALL_HEIGHT := 1.05
const WALL_THICKNESS := 1.4
const WALL_SPEED := 14.5
const WALL_DAMAGE := 26.0
const MAX_TRAVEL := 52.0
const WATER_JUMP_CLEARANCE := 0.58
const AIRBORNE_JUMP_CLEARANCE := 0.45

static var _cached_crest_meshes: Dictionary = {}

var source: Enemy
var target: Player
var arena: SorrowRealm
var water_level := 0.14
var damage := WALL_DAMAGE
var speed := WALL_SPEED
var wall_width := WALL_WIDTH
var wall_height := WALL_HEIGHT
var wall_thickness := WALL_THICKNESS
var travel_dir := Vector3.BACK
var max_travel := MAX_TRAVEL

var traveled := 0.0
var hit_player := false
var crest_mesh_instance: MeshInstance3D
var wake_mesh_instance: MeshInstance3D
var _crest_mat: ShaderMaterial
var _wake_mat: ShaderMaterial
var _seed_offset := 0.0


func _ready() -> void:
	_seed_offset = randf() * 6.283185
	var flat_dir := Vector3(travel_dir.x, 0.0, travel_dir.z)
	if flat_dir.length_squared() < 0.0001:
		flat_dir = Vector3.BACK
	travel_dir = flat_dir.normalized()
	_sync_surface_y()
	_align_orientation()
	_build_visuals()


func _resolve_surface_y(clearance := 0.03) -> float:
	var base_y := global_position.y
	var deprived := is_instance_valid(arena) and arena.deprived
	if not deprived:
		var wl := arena.water_level if is_instance_valid(arena) else water_level
		base_y = maxf(base_y, wl + clearance)
	var parent := get_parent()
	if parent != null:
		return maxf(BoonVfxStyle.surface_y(parent, Vector3(global_position.x, global_position.y, global_position.z), clearance), base_y)
	return base_y


func _sync_surface_y() -> void:
	global_position.y = _resolve_surface_y(0.03)


func _align_orientation() -> void:
	# Local -Z points along travel_dir, local +X spans the wall width.
	var forward := travel_dir
	var right := forward.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	global_basis = Basis(right, Vector3.UP, -forward)


func _build_visuals() -> void:
	crest_mesh_instance = MeshInstance3D.new()
	crest_mesh_instance.name = "TsunamiCrestWall"
	crest_mesh_instance.mesh = _build_wave_crest_mesh(wall_width, wall_height, wall_thickness)
	crest_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crest_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_CREST, {
		"progress": 0.14,
		"is_fan": 1.0,
		"time_offset": _seed_offset,
		"deep_color": Color(0.008, 0.08, 0.20, 1.0),
		"mid_color": Color(0.09, 0.58, 0.92, 1.0),
		"crest_silver": Color(0.88, 0.98, 1.0, 1.0),
		"curl_strength": 0.24,
		"intensity": 1.28,
	})
	crest_mesh_instance.material_override = _crest_mat
	add_child(crest_mesh_instance)

	wake_mesh_instance = MeshInstance3D.new()
	wake_mesh_instance.name = "TsunamiFoamWake"
	var wake_plane := PlaneMesh.new()
	wake_plane.size = Vector2(wall_width * 1.04, wall_thickness * 3.0)
	wake_plane.subdivide_width = 8
	wake_plane.subdivide_depth = 3
	wake_mesh_instance.mesh = wake_plane
	wake_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wake_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_RIPPLE, {
		"progress": 0.34,
		"time_offset": _seed_offset,
		"deep_color": Color(0.012, 0.10, 0.24, 1.0),
		"crest_color": Color(0.18, 0.76, 1.0, 1.0),
		"foam_color": Color(0.86, 0.97, 1.0, 1.0),
		"refraction_strength": 0.022,
		"intensity": 1.12,
	})
	wake_mesh_instance.material_override = _wake_mat
	wake_mesh_instance.position = Vector3(0.0, 0.02, wall_thickness * 0.45)
	add_child(wake_mesh_instance)


static func _build_wave_crest_mesh(width: float, height: float, thickness: float) -> ArrayMesh:
	var cache_key := "tsunami_%.2f_%.2f_%.2f" % [width, height, thickness]
	if _cached_crest_meshes.has(cache_key):
		return _cached_crest_meshes[cache_key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGMENTS := 40
	const ROWS := 6
	var half_w := width * 0.5
	var half_t := thickness * 0.5
	for i in SEGMENTS:
		var u0 := float(i) / float(SEGMENTS)
		var u1 := float(i + 1) / float(SEGMENTS)
		var x0 := lerpf(-half_w, half_w, u0)
		var x1 := lerpf(-half_w, half_w, u1)
		# Keep broad uniform crest across combat span with graceful taper at outer tips.
		var arch0 := 0.82 + 0.18 * sin(u0 * PI)
		var arch1 := 0.82 + 0.18 * sin(u1 * PI)
		for r in ROWS:
			var v0 := float(r) / float(ROWS)
			var v1 := float(r + 1) / float(ROWS)
			# Curling profile in local Z: rises from trailing backwash (+Z) to curling forward lip (-Z).
			var z0 := lerpf(half_t * 1.15, -half_t * 0.65, pow(v0, 0.85)) - sin(v0 * PI) * half_t * 0.42
			var z1 := lerpf(half_t * 1.15, -half_t * 0.65, pow(v1, 0.85)) - sin(v1 * PI) * half_t * 0.42
			var y0a := height * arch0 * sin(v0 * PI * 0.56)
			var y1a := height * arch0 * sin(v1 * PI * 0.56)
			var y0b := height * arch1 * sin(v0 * PI * 0.56)
			var y1b := height * arch1 * sin(v1 * PI * 0.56)
			var p00 := Vector3(x0, y0a, z0)
			var p10 := Vector3(x1, y0b, z0)
			var p11 := Vector3(x1, y1b, z1)
			var p01 := Vector3(x0, y1a, z1)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(p10)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(p01)
	st.generate_normals()
	var mesh := st.commit()
	_cached_crest_meshes[cache_key] = mesh
	return mesh


func _physics_process(delta: float) -> void:
	if not is_instance_valid(source) or source.health.is_dead():
		queue_free()
		return
	if source.boon_stunned or source.boon_time_scale <= 0.0:
		return
	delta *= source.boon_time_scale
	var step := speed * delta
	global_position += travel_dir * step
	traveled += step
	_sync_surface_y()

	var life_ratio := clampf(traveled / maxf(max_travel, 1.0), 0.0, 1.0)
	if _crest_mat != null:
		_crest_mat.set_shader_parameter("progress", lerpf(0.12, 0.92, pow(life_ratio, 1.8)))
	if _wake_mat != null:
		_wake_mat.set_shader_parameter("progress", lerpf(0.28, 0.92, pow(life_ratio, 1.5)))

	if not hit_player and damage > 0.0:
		_check_player_hit(step)

	if traveled >= max_travel:
		queue_free()


func _check_player_hit(step: float) -> void:
	if not is_instance_valid(target) or target.health == null or target.health.is_dead():
		return
	var right := travel_dir.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	var rel := target.global_position - global_position
	var lateral := absf(rel.dot(right))
	if lateral > wall_width * 0.5:
		return
	var along := rel.dot(travel_dir)
	var prev_along := along + step
	var half_thick := wall_thickness * 0.5
	if along > half_thick or prev_along < -half_thick:
		return
	# Counterplay 1: Jumping cleanly above the low wave crest clears the wall
	# (works both from elevated refuges/shallow water and when wading on the pool floor at P2 high tide).
	var sy := _resolve_surface_y(0.03)
	if target.global_position.y >= sy + WATER_JUMP_CLEARANCE:
		return
	if not target.is_on_floor():
		var space := get_world_3d().direct_space_state if get_world_3d() != null else null
		if space != null:
			var probe := PhysicsRayQueryParameters3D.create(
				target.global_position + Vector3.UP * 0.25,
				target.global_position - Vector3.UP * 3.0,
				CollisionLayers.WORLD
			)
			var floor_hit := space.intersect_ray(probe)
			if not floor_hit.is_empty() and target.global_position.y - float(floor_hit.position.y) >= AIRBORNE_JUMP_CLEARANCE:
				return
	# Counterplay 2: Dashing through the wave wall grants clean counterplay.
	var player_dashing := (target.dash != null and target.dash.is_dashing()) or target.health.dash_invulnerable
	if player_dashing:
		return
	hit_player = true
	var dealt := target.health.apply_damage(
		damage,
		Hitbox.BodyPart.BODY,
		source,
		{"tag": &"sorrow_tsunami_wall"}
	)
	if dealt > 0.0 and target.has_method("apply_external_impulse"):
		target.apply_external_impulse(travel_dir + Vector3.UP * 0.18, 12.5, 0.34)
