class_name WrathShockwave
extends Node3D
## Expanding ring/fan uses actual player distance, jump height and WORLD occlusion.
var source: Enemy
var target: CharacterBody3D
var max_radius := 18.0
var speed := 15.0
var damage := 16.0
var impulse := 9.0
var half_angle := PI
var direction := Vector3.FORWARD
var elapsed := 0.0
var radius := 0.0
var hit_player := false
var ring: MeshInstance3D
var _wave_mat: ShaderMaterial
var _heat_wake: MeshInstance3D
var _embers: Node3D
var _ember_nodes: Array[MeshInstance3D] = []

func _ready() -> void:
	var surge := EnemyVfxStyle.preset_surge()
	ring = MeshInstance3D.new()
	ring.name = "VolcanicRidgeWave"
	var arc_segs := 64 if half_angle >= PI else 36
	var inner_ratio := 0.66 if surge < 0.5 else 0.56
	ring.mesh = EnemyVfxStyle.radial_wave_band_mesh(inner_ratio, half_angle, arc_segs, 6)
	if half_angle < PI:
		ring.rotation.y = atan2(-direction.x, -direction.z)
	_wave_mat = EnemyVfxStyle.make_shockwave_material(
		0,
		Color(1.0, 0.22, 0.025),
		Color(1.0, 0.88, 0.42),
		Color(0.032, 0.015, 0.012),
		0.19
	)
	_wave_mat.set_shader_parameter("wave_radius", 0.5)
	ring.material_override = _wave_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.04
	add_child(ring)

	# Secondary low scorched-ground fissure glow trailing behind the ridge in E-B
	if surge >= 0.5:
		_heat_wake = MeshInstance3D.new()
		_heat_wake.name = "MagmaGroundWake"
		_heat_wake.mesh = EnemyVfxStyle.radial_wave_band_mesh(0.42, half_angle, arc_segs, 3)
		if half_angle < PI:
			_heat_wake.rotation.y = ring.rotation.y
		var wake_mat := EnemyVfxStyle.make_shockwave_material(
			0,
			Color(0.95, 0.16, 0.02),
			Color(1.0, 0.66, 0.18),
			Color(0.02, 0.008, 0.006),
			0.73
		)
		wake_mat.set_shader_parameter("preset_surge", 0.35)
		_heat_wake.material_override = wake_mat
		_heat_wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_heat_wake.position.y = 0.02
		add_child(_heat_wake)

	# Deterministic volcanic rock sparks & ash flecks kicking up off the wave crest (no RNG)
	_embers = Node3D.new()
	_embers.name = "WaveEmbers"
	var ember_count := 16 if surge < 0.5 else 28
	var shard_m := EnemyVfxStyle.crystal_bolt_mesh(0.042, 0.09, 0.07, 4)
	var ember_mat := EnemyVfxStyle.make_shatter_material(
		2, Color(0.03, 0.014, 0.01), Color(1.0, 0.28, 0.04), Color(1.0, 0.86, 0.42), 0.11
	)
	for i in ember_count:
		var sp := MeshInstance3D.new()
		sp.mesh = shard_m
		sp.material_override = ember_mat
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_embers.add_child(sp)
		_ember_nodes.append(sp)
	add_child(_embers)
	_update_embers()

func _update_embers() -> void:
	var count := _ember_nodes.size()
	if count == 0:
		return
	var surge := EnemyVfxStyle.preset_surge()
	var base_yaw := atan2(-direction.x, -direction.z) if half_angle < PI else 0.0
	var r_now := maxf(radius, 0.35)
	for i in count:
		var frac := (float(i) + 0.5) / float(count)
		var a := lerpf(-half_angle * 0.92, half_angle * 0.92, frac) + base_yaw
		var phase := fposmod(elapsed * (2.6 + float(i % 3) * 0.65) + float(i) * 0.37, 1.0)
		var radial := r_now * lerpf(0.84, 1.02, fposmod(float(i) * 0.618, 1.0))
		var h := (0.28 + 0.55 * surge) * sin(phase * PI) + 0.14
		var sp := _ember_nodes[i]
		sp.position = Vector3(sin(a) * radial, h, -cos(a) * radial)
		sp.rotation = Vector3(elapsed * 4.0 + float(i), a, elapsed * 3.0)
		var sc := (0.75 + 0.65 * surge) * sin(phase * PI)
		sp.scale = Vector3.ONE * maxf(0.05, sc)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(source) or source.health.is_dead():
		queue_free()
		return
	delta *= source.boon_time_scale
	if delta <= 0.0 or source.boon_stunned:
		return
	elapsed += delta
	radius = elapsed * speed
	var r_scale := maxf(radius, 0.05)
	ring.scale = Vector3(r_scale, 1.0, r_scale)
	if _wave_mat != null:
		_wave_mat.set_shader_parameter("wave_radius", r_scale)
		_wave_mat.set_shader_parameter("progress", clampf(radius / maxf(max_radius, 0.01), 0.0, 1.0))
	if is_instance_valid(_heat_wake):
		_heat_wake.scale = Vector3(r_scale * 0.94, 0.45, r_scale * 0.94)
	_update_embers()
	if is_instance_valid(target) and not hit_player:
		var offset := target.global_position - global_position
		var flat := Vector3(offset.x, 0, offset.z)
		var distance := flat.length()
		var angle_ok := half_angle >= PI or flat.normalized().dot(direction) >= cos(half_angle)
		if distance <= radius + 0.5 and distance >= radius - speed * delta - 0.8 and offset.y < 0.7 and angle_ok:
			var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.4, target.global_position + Vector3.UP * 0.4, CollisionLayers.WORLD)
			if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				hit_player = true
				var hp := target.get_node_or_null("Health") as Health
				var dealt := 0.0
				if hp != null:
					dealt = hp.apply_damage(damage, Hitbox.BodyPart.BODY, source, {"tag": &"wrath_wave"})
				if dealt > 0.0 and target.has_method("apply_external_impulse"):
					target.call("apply_external_impulse", flat.normalized() + Vector3.UP * 0.35, impulse, 0.3)
	if radius > max_radius:
		queue_free()
