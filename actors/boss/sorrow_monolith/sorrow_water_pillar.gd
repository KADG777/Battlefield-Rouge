class_name SorrowWaterPillar
extends Node3D
## Predictive tracking water pillar with typed Telegraph -> Erupting -> Dissipating state machine.
## Uses BoonVfxStyle shaders (SHADER_SORROW_RIPPLE / SHADER_SORROW_CREST / SHADER_SORROW_POOL)
## and BoonVfxStyle.surface_y() so all water-surface VFX sit cleanly above the opaque SSR mirror plane.

enum PillarState { TELEGRAPH, ERUPTING, DISSIPATING }

const TELEGRAPH_DURATION := 0.60
const ERUPT_DURATION := 0.42
const DISSIPATE_DURATION := 0.28
const PILLAR_RADIUS := 2.6
const PILLAR_HEIGHT := 5.8
const PILLAR_DAMAGE := 18.0
const SPLASH_TEAR_COUNT := 5

var source: Enemy
var target: Player
var arena: SorrowRealm
var water_level := 0.14
var damage := PILLAR_DAMAGE
var radius := PILLAR_RADIUS
var height := PILLAR_HEIGHT
var warnings_enabled := true
var exclude_rids: Array[RID] = []
var splash_tears_enabled := true
var damage_scale := 1.0

var pillar_state: PillarState = PillarState.TELEGRAPH
var state_elapsed := 0.0
var hit_player := false
var erupted := false
var splash_tears_spawned := 0

var telegraph_mesh: MeshInstance3D
var pillar_mesh: MeshInstance3D
var base_pool_mesh: MeshInstance3D
var _telegraph_mat: ShaderMaterial
var _pillar_mat: ShaderMaterial
var _pool_mat: ShaderMaterial
var _seed_offset := 0.0


func _ready() -> void:
	_seed_offset = randf() * 6.283185
	_sync_surface_y()
	_build_telegraph()
	_build_pillar_meshes()
	if not warnings_enabled and is_instance_valid(telegraph_mesh):
		telegraph_mesh.visible = false


func _resolve_surface_y(clearance := 0.04) -> float:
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
	global_position.y = _resolve_surface_y(0.04)


func _build_telegraph() -> void:
	telegraph_mesh = MeshInstance3D.new()
	telegraph_mesh.name = "PillarTelegraphRing"
	telegraph_mesh.mesh = BoonVfxStyle.ground_quad(radius * 1.24)
	telegraph_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_telegraph_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_RIPPLE, {
		"progress": 0.88,
		"time_offset": _seed_offset,
		"deep_color": Color(0.014, 0.10, 0.24, 1.0),
		"crest_color": Color(0.24, 0.82, 1.0, 1.0),
		"foam_color": Color(0.90, 0.98, 1.0, 1.0),
		"refraction_strength": 0.026,
		"intensity": 1.35,
	})
	telegraph_mesh.material_override = _telegraph_mat
	add_child(telegraph_mesh)


func _build_pillar_meshes() -> void:
	pillar_mesh = MeshInstance3D.new()
	pillar_mesh.name = "PillarFluidColumn"
	pillar_mesh.mesh = BoonVfxStyle.helical_pillar_mesh(radius * 0.42, radius * 0.82, height, 32)
	pillar_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pillar_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_CREST, {
		"progress": 0.08,
		"is_fan": 0.0,
		"time_offset": _seed_offset,
		"deep_color": Color(0.010, 0.09, 0.22, 1.0),
		"mid_color": Color(0.10, 0.62, 0.94, 1.0),
		"crest_silver": Color(0.88, 0.98, 1.0, 1.0),
		"curl_strength": 0.28,
		"intensity": 1.30,
	})
	pillar_mesh.material_override = _pillar_mat
	pillar_mesh.visible = false
	add_child(pillar_mesh)

	base_pool_mesh = MeshInstance3D.new()
	base_pool_mesh.name = "PillarBasePool"
	base_pool_mesh.mesh = BoonVfxStyle.ground_quad(radius * 1.42)
	base_pool_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pool_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_POOL, {
		"fade": 1.0,
		"seed_offset": _seed_offset,
		"pool_deep": Color(0.010, 0.085, 0.19, 1.0),
		"pool_caustic": Color(0.22, 0.78, 1.0, 1.0),
		"intensity": 1.20,
	})
	base_pool_mesh.material_override = _pool_mat
	base_pool_mesh.position.y = 0.01
	base_pool_mesh.visible = false
	add_child(base_pool_mesh)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(source) or source.health.is_dead():
		queue_free()
		return
	if source.boon_stunned or source.boon_time_scale <= 0.0:
		return
	delta *= source.boon_time_scale
	_sync_surface_y()
	state_elapsed += delta

	match pillar_state:
		PillarState.TELEGRAPH:
			var t := clampf(state_elapsed / TELEGRAPH_DURATION, 0.0, 1.0)
			if is_instance_valid(telegraph_mesh) and _telegraph_mat != null:
				# Contracting caustic ring pulls inward toward eruption point.
				var contract_scale := lerpf(1.18, 0.78, t * t)
				telegraph_mesh.scale = Vector3(contract_scale, 1.0, contract_scale)
				_telegraph_mat.set_shader_parameter("progress", lerpf(0.92, 0.18, t))
				_telegraph_mat.set_shader_parameter("intensity", lerpf(1.15, 1.85, t))
			if state_elapsed >= TELEGRAPH_DURATION:
				_enter_erupting()

		PillarState.ERUPTING:
			var t := clampf(state_elapsed / ERUPT_DURATION, 0.0, 1.0)
			if is_instance_valid(pillar_mesh) and _pillar_mat != null:
				var rise := clampf(t / 0.22, 0.0, 1.0)
				pillar_mesh.scale = Vector3(lerpf(0.72, 1.08, rise), lerpf(0.18, 1.05, rise), lerpf(0.72, 1.08, rise))
				pillar_mesh.rotate_y(delta * 4.2)
				_pillar_mat.set_shader_parameter("progress", lerpf(0.06, 0.42, t))
			if is_instance_valid(base_pool_mesh) and _pool_mat != null:
				_pool_mat.set_shader_parameter("fade", lerpf(1.0, 0.82, t))
			if not hit_player:
				_try_hit_target()
			if state_elapsed >= ERUPT_DURATION:
				_enter_dissipating()

		PillarState.DISSIPATING:
			var t := clampf(state_elapsed / DISSIPATE_DURATION, 0.0, 1.0)
			if is_instance_valid(pillar_mesh) and _pillar_mat != null:
				pillar_mesh.scale = Vector3(lerpf(1.08, 1.24, t), lerpf(1.05, 0.55, t), lerpf(1.08, 1.24, t))
				pillar_mesh.rotate_y(delta * 2.4)
				_pillar_mat.set_shader_parameter("progress", lerpf(0.42, 1.0, t))
			if is_instance_valid(base_pool_mesh) and _pool_mat != null:
				_pool_mat.set_shader_parameter("fade", 1.0 - t)
			if state_elapsed >= DISSIPATE_DURATION:
				queue_free()


func _enter_erupting() -> void:
	pillar_state = PillarState.ERUPTING
	state_elapsed = 0.0
	erupted = true
	if is_instance_valid(telegraph_mesh):
		telegraph_mesh.visible = false
	if is_instance_valid(pillar_mesh):
		pillar_mesh.visible = true
		pillar_mesh.scale = Vector3(0.72, 0.18, 0.72)
	if is_instance_valid(base_pool_mesh):
		base_pool_mesh.visible = true
	if is_instance_valid(arena):
		arena.add_ripple(global_position, 1.6)
	_try_hit_target()
	if splash_tears_enabled:
		_spawn_splash_tears()


func _enter_dissipating() -> void:
	pillar_state = PillarState.DISSIPATING
	state_elapsed = 0.0


func _try_hit_target() -> void:
	if hit_player or not is_instance_valid(target) or target.health == null or target.health.is_dead():
		return
	var offset := target.global_position - global_position
	var flat_dist_sq := offset.x * offset.x + offset.z * offset.z
	if flat_dist_sq > radius * radius:
		return
	if target.global_position.y > global_position.y + height:
		return
	hit_player = true
	var dealt := target.health.apply_damage(
		damage * damage_scale,
		Hitbox.BodyPart.BODY,
		source,
		{"tag": &"sorrow_water_pillar"}
	)
	if dealt > 0.0 and target.has_method("apply_external_impulse"):
		var outward := Vector3(offset.x, 0.0, offset.z)
		if outward.length_squared() < 0.001:
			outward = Vector3.BACK
		target.apply_external_impulse(outward.normalized() + Vector3.UP * 0.45, 9.5, 0.28)


func _spawn_splash_tears() -> void:
	var parent := get_parent()
	if parent == null or not is_instance_valid(source):
		return
	var origin := global_position + Vector3.UP * 1.45
	var base_angle := _seed_offset
	for i in SPLASH_TEAR_COUNT:
		var ang := base_angle + TAU * float(i) / float(SPLASH_TEAR_COUNT)
		var dir := Vector3(cos(ang), -0.06, sin(ang)).normalized()
		var bolt := Projectile.spawn(
			parent,
			origin + Vector3(cos(ang), 0.0, sin(ang)) * 0.65,
			dir,
			source,
			7.0 * damage_scale,
			15.0,
			exclude_rids.duplicate(),
			Projectile.realm_tint(&"sorrow")
		)
		bolt.max_distance = 16.0
		splash_tears_spawned += 1
		if source is SorrowRealmEnemy:
			(source as SorrowRealmEnemy)._owned.append(weakref(bolt))
