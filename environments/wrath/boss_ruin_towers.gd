extends "res://environments/wrath/hide_towers.gd"
## Remains of the kiln's hide towers. These physical obstacles lie outside the
## combat floor and are excluded from the navigation bake.

const CHAMFERED_RIM := [
	Vector2(-0.78, 1), Vector2(0.78, 1), Vector2(1, 0.78), Vector2(1, -0.78),
	Vector2(0.78, -1), Vector2(-0.78, -1), Vector2(-1, -0.78), Vector2(-1, 0.78),
]

var lava_level := -2.6
var _deprived := false
var _masonry := StandardMaterial3D.new()
var _basalt := StandardMaterial3D.new()
var _pelt_material := ShaderMaterial.new()
var _flame_mesh: ArrayMesh
var _fires: Array[Node3D] = []
var _emitters: Array[CPUParticles3D] = []


func _ready() -> void:
	_masonry.vertex_color_use_as_albedo = true
	_masonry.roughness = 0.91
	_basalt.vertex_color_use_as_albedo = true
	_basalt.roughness = 0.96
	_pelt_material.shader = FUR_SHADER
	_flame_mesh = _make_flame()
	var tall := _tower_mesh(9.3, 1.82, _masonry, _pelt_material)
	var low := _tower_mesh(6.7, 1.39, _masonry, _pelt_material)

	# The collapsed row no longer has regular bays. A standing tower at the far
	# end of each bank recalls the same silhouette as the standard kiln rooms.
	_standing("WestWatchtower", tall, Vector2(-24.8, -18.4), 2.44, 1.82, 0.22)
	_broken("WestNearStump", Vector2(-23.3, 11.8), 2.0, 1.56, 3.65, -0.23)
	_broken("WestOuterStump", Vector2(-33.2, -7.8), 1.15, 1.39, 2.75, 0.44)
	_fallen("WestBurningTower", low, Vector2(-23.6, -6.8), Vector3(-0.10, 0.39, 0.92), -0.37)

	_standing("EastWatchtower", low, Vector2(28.8, 7.9), 2.72, 1.39, -0.43)
	_standing("EastFarTower", tall, Vector2(24.2, -22.0), 1.74, 1.82, 0.09)
	_broken("EastMiddleStump", Vector2(23.0, 1.8), 1.8, 1.48, 2.97, 0.57)
	_fallen("EastBurningTower", low, Vector2(23.8, -12.4), Vector3(0.33, 0.46, -0.83), 0.34)
	_fallen("EastOuterBurningTower", low, Vector2(33.5, 15.6), Vector3(-0.03, 0.29, -0.95), -0.69)
	set_deprivation(_deprived)


func set_deprivation(active: bool) -> void:
	_deprived = active
	for fire in _fires:
		fire.visible = not active
	for emitter in _emitters:
		emitter.emitting = not active


func _standing(label: String, mesh: ArrayMesh, point: Vector2, rise: float,
		radius: float, yaw: float) -> void:
	var base := Vector3(point.x, lava_level + rise, point.y)
	_plinth(base, radius * 1.78, yaw)
	var tower := _ruin_mesh(label, mesh, base - Vector3.UP * 0.16)
	tower.rotation.y = yaw
	_shaft_collision(tower, radius)


func _broken(label: String, point: Vector2, rise: float, radius: float,
		height: float, yaw: float) -> void:
	var base := Vector3(point.x, lava_level + rise, point.y)
	_plinth(base, radius * 1.8, yaw)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var hull := _prism(surface, radius, 0.0, radius * 0.98, height, 0.91, SHAFT, Color("a48776"))
	_course(surface, radius * 1.055, 1.23, radius * 1.055, 1.49, COURSE)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)]:
		_block(surface, Vector3(corner.x * radius * 0.9, 0.85, corner.y * radius * 0.9),
			Vector3(0.38, 1.7, 0.38), COURSE)
	surface.generate_normals()
	var stump := _ruin_mesh(label, surface.commit(), base - Vector3.UP * 0.16, _masonry)
	stump.rotation.y = yaw
	_collision(stump, hull)

	# One fracture fans out from the plinth into the low bank. The outermost
	# pieces are embedded along the submerged foot of the rock.
	var outward := signf(point.x)
	for index in 5:
		var scale_value := 0.92 - float(index) * 0.12
		var at := base + Vector3(outward * (1.47 + index * 0.44),
			0.12, sin(index * 3.78 + yaw) * 1.1)
		if index >= 3:
			at.y = lava_level - scale_value * 0.11
		_shard(at, scale_value, 1.16 * index + yaw)


func _fallen(label: String, mesh: ArrayMesh, point: Vector2, direction: Vector3, roll: float) -> void:
	const RADIUS := 1.39
	const WATERLINE_ALONG_SHAFT := 3.4
	var axis := direction.normalized()
	var attitude := Basis(Quaternion(Vector3.UP, axis)).rotated(axis, roll)
	var inland := Vector3(-signf(point.x), 0.0, 0.0)
	var local_inland := attitude.inverse() * inland
	var contact_on_tower := Vector3(0.0, WATERLINE_ALONG_SHAFT, 0.0)
	if absf(local_inland.x) > absf(local_inland.z):
		contact_on_tower.x = signf(local_inland.x) * RADIUS * 1.115
	else:
		contact_on_tower.z = signf(local_inland.z) * RADIUS * 1.115
	var waterline := Vector3(point.x, lava_level, point.y)
	var base := waterline - attitude * contact_on_tower
	var tower := _ruin_mesh(label, mesh, base)
	tower.basis = attitude
	_shaft_collision(tower, RADIUS)

	# The exposed half rests on a rock spur. The original foundation and part
	# of the hide are already submerged at the other end.
	var shoulder := tower.transform * Vector3(0.0, 5.26, 0.0)
	var shaft_underside := shoulder.y - RADIUS * (absf(attitude.x.y) + absf(attitude.z.y))
	_plinth(Vector3(shoulder.x, maxf(shaft_underside + 0.24, lava_level - 0.30), shoulder.z),
		1.88, roll + 0.13)
	_fire(waterline + inland * 0.10 + Vector3.UP * 0.12)


func _plinth(top: Vector3, radius: float, yaw: float) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var depth := top.y - lava_level + 4.0
	var hull := _prism(surface, radius * 1.32, -depth, radius, 0.0, 0.32,
		Color("48383b"), Color("5e4948"))
	surface.generate_normals()
	var base := _ruin_mesh("BasaltFoundation", surface.commit(), top, _basalt)
	base.rotation.y = yaw
	_collision(base, hull)


func _shard(at: Vector3, radius: float, yaw: float) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	_prism(surface, radius * 0.78, -radius * 0.58, radius, radius * 0.22,
		radius * 0.73, COURSE.darkened(0.23), Color("947562"))
	surface.generate_normals()
	var piece := _ruin_mesh("LooseMasonry", surface.commit(), at, _masonry)
	piece.rotation = Vector3(0.18, yaw, -0.24 + radius * 0.29)


func _prism(surface: SurfaceTool, foot: float, base_y: float, head: float,
		top_y: float, roughness: float, wall_tint: Color, face_tint: Color) -> PackedVector3Array:
	const RIDGE := [0.14, 0.91, 0.39, -0.71, -1.0, 0.37, 0.62, -0.44]
	var base := PackedVector3Array()
	var top := PackedVector3Array()
	for index in CHAMFERED_RIM.size():
		var point: Vector2 = CHAMFERED_RIM[index]
		base.append(Vector3(point.x * foot, base_y, point.y * foot))
		var r := head * (1.0 + 0.13 * sin(index * 1.47))
		top.append(Vector3(point.x * r, top_y + RIDGE[index] * roughness, point.y * r))
	for index in CHAMFERED_RIM.size():
		var next := (index + 1) % CHAMFERED_RIM.size()
		var tone := 0.1 + 0.09 * sin(index * 3.27)
		_quad(surface, base[index], top[index], top[next], base[next], wall_tint.darkened(tone))
		_tri(surface, Vector3(0.23, top_y - roughness * 0.38, -0.14),
			top[next], top[index], face_tint.darkened(tone))
	return base + top


func _shaft_collision(visual: MeshInstance3D, radius: float) -> void:
	# Fur and ornamental tips are omitted from the physical shaft.
	var crown_height := visual.mesh.get_aabb().end.y - 0.58
	var hull := PackedVector3Array()
	for point: Vector2 in CHAMFERED_RIM:
		hull.append(Vector3(point.x * radius, 0.0, point.y * radius))
		hull.append(Vector3(point.x * radius, crown_height, point.y * radius))
	_collision(visual, hull)


func _collision(visual: MeshInstance3D, hull: PackedVector3Array) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = 0
	var convex := ConvexPolygonShape3D.new()
	convex.points = hull
	var shape := CollisionShape3D.new()
	shape.shape = convex
	body.add_child(shape)
	visual.add_child(body)


func _ruin_mesh(label: String, mesh: ArrayMesh, at: Vector3,
		material: Material = null) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.name = label
	visual.mesh = mesh
	visual.material_override = material
	visual.position = at
	add_child(visual, true)
	return visual


func _fire(at: Vector3) -> void:
	var fire := Node3D.new()
	fire.name = "WaterlineFire"
	fire.position = at
	add_child(fire, true)
	_fires.append(fire)

	var flicker := CPUParticles3D.new()
	flicker.amount = 26
	flicker.lifetime = 0.87
	flicker.randomness = 0.47
	flicker.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flicker.emission_box_extents = Vector3(0.75, 0.07, 0.45)
	flicker.direction = Vector3.UP
	flicker.spread = 22.0
	flicker.initial_velocity_min = 0.84
	flicker.initial_velocity_max = 1.74
	flicker.gravity = Vector3(0.25, 1.0, -0.28)
	flicker.scale_amount_min = 0.66
	flicker.scale_amount_max = 1.40
	flicker.mesh = _flame_mesh
	flicker.color_ramp = _ramp(
		PackedFloat32Array([0.0, 0.22, 0.57, 1.0]),
		PackedColorArray([Color(1.0, 0.64, 0.21, 0.0), Color(1.0, 0.51, 0.10, 0.92),
			Color(0.98, 0.19, 0.028, 0.57), Color(0.45, 0.035, 0.014, 0.0)]))
	_attach_particles(fire, flicker)

	var sparks := CPUParticles3D.new()
	sparks.amount = 13
	sparks.lifetime = 1.47
	sparks.randomness = 0.71
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sparks.emission_box_extents = Vector3(0.48, 0.10, 0.42)
	sparks.direction = Vector3.UP
	sparks.spread = 32.0
	sparks.initial_velocity_min = 1.8
	sparks.initial_velocity_max = 4.4
	sparks.gravity = Vector3(0.28, -0.43, -0.25)
	sparks.scale_amount_min = 0.042
	sparks.scale_amount_max = 0.123
	sparks.mesh = _flame_mesh
	sparks.color_ramp = _ramp(
		PackedFloat32Array([0.0, 0.37, 1.0]),
		PackedColorArray([Color(1.0, 0.78, 0.32, 1.0), Color(1.0, 0.42, 0.09, 1.0),
			Color(0.57, 0.085, 0.02, 0.0)]))
	_attach_particles(fire, sparks)

	var glow := OmniLight3D.new()
	glow.position.y = 0.73
	glow.light_color = Color("ff6935")
	glow.light_energy = 1.8
	glow.omni_range = 5.8
	fire.add_child(glow)


func _attach_particles(fire: Node3D, particles: CPUParticles3D) -> void:
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.emitting = not _deprived
	fire.add_child(particles)
	_emitters.append(particles)


func _make_flame() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outline := PackedVector2Array([
		Vector2(-0.40, -0.47), Vector2(-0.51, 0.11), Vector2(-0.19, 0.30),
		Vector2(-0.22, 0.70), Vector2(0.16, 1.04), Vector2(0.11, 0.49),
		Vector2(0.43, 0.22), Vector2(0.45, -0.26), Vector2(0.15, -0.48),
	])
	for index in outline.size():
		surface.set_color(Color.WHITE)
		surface.add_vertex(Vector3(0, -0.12, 0))
		for corner: Vector2 in [outline[index], outline[(index + 1) % outline.size()]]:
			surface.set_color(Color(1.0, 1.0, 1.0, 0.025))
			surface.add_vertex(Vector3(corner.x, corner.y, 0))
	var flame := StandardMaterial3D.new()
	flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame.vertex_color_use_as_albedo = true
	flame.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	flame.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(flame)
	return surface.commit()


func _ramp(offsets: PackedFloat32Array, colors: PackedColorArray) -> Gradient:
	var ramp := Gradient.new()
	ramp.offsets = offsets
	ramp.colors = colors
	return ramp
