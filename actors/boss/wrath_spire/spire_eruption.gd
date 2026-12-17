class_name SpireEruption
extends Node3D
## A locked ground warning, then one physical-radius crystal eruption.
var source: WrathSpire
var target: CharacterBody3D
var warning_seconds := 1.2
var radius := 1.6
var damage := 18.0
var elapsed := 0.0
var released := false
var hit_player := false
var marker: MeshInstance3D
var marker_material: StandardMaterial3D
var spikes: Node3D
var _warn_shader_mat: ShaderMaterial
var _spike_shader_mat: ShaderMaterial
var _crater_mesh: MeshInstance3D

func _ready() -> void:
	var surge := EnemyVfxStyle.preset_surge()
	# Keep marker_material reference for any external reader while rendering the
	# cracked volcanic fissure shader on the ground disc.
	marker_material = StandardMaterial3D.new()
	marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	marker_material.albedo_color = Color(1.0, 0.13, 0.025)
	marker_material.emission_enabled = true
	marker_material.emission = marker_material.albedo_color
	marker_material.emission_energy_multiplier = 0.6

	marker = MeshInstance3D.new()
	marker.name = "VolcanicFissureWarning"
	var disc := PlaneMesh.new()
	disc.size = Vector2(radius * 2.0, radius * 2.0)
	marker.mesh = disc
	marker.position.y = 0.045
	_warn_shader_mat = EnemyVfxStyle.make_shockwave_material(
		2,
		Color(1.0, 0.22, 0.025),
		Color(1.0, 0.88, 0.42),
		Color(0.03, 0.014, 0.012),
		0.17
	)
	_warn_shader_mat.set_shader_parameter("progress", 0.0)
	marker.material_override = _warn_shader_mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)
	marker.visible = is_instance_valid(source) and source.warnings_enabled

	spikes = Node3D.new()
	spikes.name = "VolcanicSpikes"
	_spike_shader_mat = EnemyVfxStyle.make_shatter_material(
		4,
		Color(0.04, 0.016, 0.014),
		Color(1.0, 0.24, 0.03),
		Color(1.0, 0.88, 0.44),
		0.29
	)
	_spike_shader_mat.set_shader_parameter("fracture_age", 0.0)

	# Scorched magma crater base under the erupted basalt-magma cluster
	_crater_mesh = MeshInstance3D.new()
	_crater_mesh.name = "EruptionCrater"
	_crater_mesh.mesh = disc
	var crater_mat := EnemyVfxStyle.make_shockwave_material(
		2,
		Color(1.0, 0.26, 0.03),
		Color(1.0, 0.90, 0.48),
		Color(0.025, 0.012, 0.010),
		0.53
	)
	crater_mat.set_shader_parameter("progress", 1.0)
	_crater_mesh.material_override = crater_mat
	_crater_mesh.position.y = 0.04
	_crater_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spikes.add_child(_crater_mesh)

	# Central jagged volcanic monolith + ring of outward-canting obsidian-magma shards
	var spike_count := 7 if surge < 0.5 else 11
	var center_spike := MeshInstance3D.new()
	center_spike.mesh = EnemyVfxStyle.crystal_spire_mesh(0.36, 2.75 if surge < 0.5 else 3.25, 6)
	center_spike.material_override = _spike_shader_mat
	center_spike.rotation = Vector3(0.08, 0.4, -0.06)
	spikes.add_child(center_spike)

	for index in spike_count:
		var spike := MeshInstance3D.new()
		var h := (1.55 + float(index % 4) * 0.34) * (1.0 + 0.16 * surge)
		var r_base := 0.20 + float(index % 3) * 0.045
		spike.mesh = EnemyVfxStyle.crystal_spire_mesh(r_base, h, 5)
		spike.material_override = _spike_shader_mat
		var angle := float(index) * TAU / float(spike_count) + 0.25
		var dist := radius * (0.34 if index % 2 == 0 else 0.58)
		spike.position = Vector3(cos(angle) * dist, -0.06, sin(angle) * dist)
		# Tilt outward like violently shattered volcanic crust
		var tilt := 0.24 + float(index % 3) * 0.10
		spike.rotation = Vector3(sin(angle) * tilt, -angle, -cos(angle) * tilt)
		spikes.add_child(spike)

	# Rising ember shards in E-B for dramatic volcanic surge
	if surge >= 0.5:
		var bolt_m := EnemyVfxStyle.crystal_bolt_mesh(0.065, 0.16, 0.14, 4)
		for j in 8:
			var ember := MeshInstance3D.new()
			ember.mesh = bolt_m
			ember.material_override = _spike_shader_mat
			var a := float(j) * TAU / 8.0 + 0.3
			ember.position = Vector3(cos(a) * radius * 0.72, 1.2 + float(j % 3) * 0.65, sin(a) * radius * 0.72)
			ember.rotation = Vector3(float(j) * 0.8, a, float(j) * 0.5)
			ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			spikes.add_child(ember)

	add_child(spikes)
	spikes.hide()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(source) or source.health.is_dead():
		queue_free()
		return
	if source.boon_stunned or source.boon_time_scale <= 0:
		return
	elapsed += delta*source.boon_time_scale*source.effective_attack_scale()
	marker.visible = source.warnings_enabled and not released
	if not released:
		var progress := clampf(elapsed/maxf(warning_seconds,0.001),0.0,1.0)
		var pulse := 0.5+0.5*sin(elapsed*(12.0+28.0*progress))
		marker_material.emission_energy_multiplier = 0.8+progress*2.4+pulse*(0.6+progress)
		_warn_shader_mat.set_shader_parameter("progress", progress)
		marker.scale = Vector3.ONE * (1.0 + 0.035 * pulse)
	if not released and elapsed >= warning_seconds:
		released = true
		marker_material.emission_energy_multiplier = 3.0
		marker.hide()
		spikes.show()
		if get_parent() != null:
			EnemyVfxStyle.spawn_ground_ripple(
				get_parent(), global_position, radius * 1.45, 4,
				Color(1.0, 0.24, 0.03), Color(1.0, 0.88, 0.44), Color(0.03, 0.012, 0.01), 0.48
			)
		try_hit()
	if released:
		var post_t := clampf((elapsed - warning_seconds) / 0.55, 0.0, 1.0)
		spikes.scale.y = maxf(0.0, 1.0 - post_t)
		_spike_shader_mat.set_shader_parameter("fracture_age", post_t * 0.85)
	if elapsed >= warning_seconds+0.55:
		queue_free()

func try_hit() -> void:
	if hit_player or not is_instance_valid(target):
		return
	var offset := target.global_position-global_position
	if Vector2(offset.x,offset.z).length() > radius or offset.y > 0.45 or offset.y < -0.5:
		return
	var ray := PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*0.3,target.global_position+Vector3.UP*0.8,CollisionLayers.WORLD)
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return
	var health := target.get_node_or_null("Health") as Health
	if health != null:
		hit_player = true
		health.apply_damage(damage,Hitbox.BodyPart.BODY,source,{"tag":&"spire_eruption"})
