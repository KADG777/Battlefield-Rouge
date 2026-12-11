class_name SorrowTide
extends Node3D
## The tide has a breaking crest. A fin slap uses the smaller ground ripple.
const SPEED := 17.5
const CREST_HALF_WIDTH := 0.65
const CREST := preload("res://actors/boss/sorrow_monolith/sorrow_crest.gdshader")
static var _crest_mesh: ArrayMesh
static var _crest_material: ShaderMaterial
static var _shock_crest_mesh: ArrayMesh
var source: Enemy
var target: Player
var arena: SorrowRealm
var water_level := 0.14
var radius := 0.0
var hit_player := false
var damage := 14.0
var speed := SPEED
var max_radius := 50.0
var crest_height := 0.0
var clearance := 0.30
var ring: MeshInstance3D
var _ripple_mat: ShaderMaterial

func _surface_y(offset := 0.03) -> float:
	var live_water := water_level
	if is_instance_valid(arena):
		if is_instance_valid(arena.water):
			live_water = arena.water.global_position.y
		else:
			live_water = arena.water_level
	var base := Vector3(global_position.x, live_water, global_position.z)
	var parent := get_parent()
	var lifted := BoonVfxStyle.surface_y(parent, base, offset) if parent != null else live_water + offset
	var deprived := is_instance_valid(arena) and arena.deprived
	return lifted if deprived else maxf(lifted, live_water + offset)

func _ready() -> void:
	ring = MeshInstance3D.new()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	if crest_height > 0.0:
		if _crest_mesh == null:
			_build_crest()
		ring.mesh = _crest_mesh
		ring.material_override = _crest_material
		ring.global_position.y = _surface_y(0.02)
		ring.set_instance_shader_parameter("crest_height",crest_height)
		if is_instance_valid(arena) and arena.boss_arena:
			var tint: Variant = arena.water_material.get_shader_parameter("water_color")
			if tint is Color:
				ring.set_instance_shader_parameter("water_color",tint)
			var inverse := arena.global_transform.affine_inverse()
			var radii := SorrowRealm.WHALE_BASIN.RADII
			ring.set_instance_shader_parameter("pool_shape",Vector4(radii.x,radii.y,
				SorrowRealm.WHALE_BASIN.HALL_HALF_WIDTH,SorrowRealm.WHALE_BASIN.HALL_END))
			ring.set_instance_shader_parameter("pool_x",Vector4(inverse.basis.x.x,inverse.basis.y.x,inverse.basis.z.x,inverse.origin.x))
			ring.set_instance_shader_parameter("pool_z",Vector4(inverse.basis.x.z,inverse.basis.y.z,inverse.basis.z.z,inverse.origin.z))
		var extent := max_radius + 2.0
		ring.custom_aabb = AABB(Vector3(-extent,0,-extent),Vector3(2*extent,crest_height,2*extent))
		return
	if _shock_crest_mesh == null:
		_shock_crest_mesh = BoonVfxStyle.breaking_crest_ring_mesh(1.0, 0.44, 36)
	ring.mesh = _shock_crest_mesh
	_ripple_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_CREST, {
		"progress": 0.14,
		"is_fan": 0.0,
		"deep_color": Color(0.010, 0.09, 0.22, 1.0),
		"mid_color": Color(0.10, 0.62, 0.94, 1.0),
		"crest_silver": Color(0.86, 0.97, 1.0, 1.0),
		"curl_strength": 0.18,
		"intensity": 1.25,
	})
	ring.material_override = _ripple_mat
	ring.global_position.y = _surface_y(0.03)

static func _build_crest() -> void:
	# Radial cross-section runs from the backwash up through the lip and
	# down the breaking face. The shader positions it at the live hit front.
	const PROFILE := [Vector2(-1.8,0),Vector2(-1.43,0.22),Vector2(-0.93,0.59),
		Vector2(-0.58,0.93),Vector2(-0.30,1),Vector2(0.04,0.90),Vector2(0.31,0.54),
		Vector2(0.51,0.21),Vector2(0.80,0)]
	const SEGMENTS := 128
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment in SEGMENTS:
		for strip in PROFILE.size()-1:
			for corner: Vector2i in [Vector2i(0,0),Vector2i(1,0),Vector2i(0,1),Vector2i(0,1),Vector2i(1,0),Vector2i(1,1)]:
				var turn := float(segment+corner.x)/SEGMENTS
				var row := strip+corner.y
				var section: Vector2 = PROFILE[row]
				var tangent: Vector2 = PROFILE[mini(row+1,PROFILE.size()-1)]-PROFILE[maxi(row-1,0)]
				var radial := Vector2.from_angle(TAU*turn)
				var normal := Vector3(-radial.x*tangent.y,tangent.x,-radial.y*tangent.y)
				surface.set_uv(Vector2(turn,section.x))
				surface.set_normal(normal.normalized())
				surface.add_vertex(Vector3(radial.x,section.y,radial.y))
	_crest_mesh = surface.commit()
	_crest_material = ShaderMaterial.new()
	_crest_material.shader = CREST

func _physics_process(delta: float) -> void:
	if not is_instance_valid(source) or source.health.is_dead():
		queue_free()
		return
	if source.boon_stunned or source.boon_time_scale <= 0.0:
		return
	delta *= source.boon_time_scale
	var previous_radius := radius
	radius += delta*speed
	if crest_height > 0.0:
		ring.global_position.y = _surface_y(0.02)
		ring.set_instance_shader_parameter("wave_radius",radius)
		if damage <= 0.0:
			ring.set_instance_shader_parameter("visibility",1.0-smoothstep(max_radius*0.57,max_radius,radius))
	else:
		ring.global_position.y = _surface_y(0.03)
		ring.scale = Vector3(maxf(radius,0.05),1,maxf(radius,0.05))
		if _ripple_mat != null:
			_ripple_mat.set_shader_parameter("progress", clampf(radius / maxf(max_radius, 0.1), 0.08, 0.96))
	if damage > 0.0 and is_instance_valid(target) and not hit_player and _target_in_pool():
		var flat := (target.global_position-global_position)*Vector3(1,0,1)
		var d := flat.length()
		var across_front := d <= radius+CREST_HALF_WIDTH and d >= previous_radius-CREST_HALF_WIDTH
		if across_front and target.global_position.y <= water_level+clearance:
			var water_origin := Vector3(global_position.x,water_level+clearance,global_position.z)
			var contact := target.global_position+Vector3.UP*0.4
			var ray := PhysicsRayQueryParameters3D.create(water_origin,contact,CollisionLayers.WORLD)
			if water_origin.is_equal_approx(contact) or get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				hit_player = true
				var dealt := target.health.apply_damage(damage,Hitbox.BodyPart.BODY,source,{"tag":&"sorrow_tide"})
				if dealt > 0:
					target.apply_external_impulse(flat.normalized()+Vector3.UP*0.1,11,0.35)
	if radius > max_radius:
		queue_free()

func _target_in_pool() -> bool:
	if crest_height <= 0.0 or not is_instance_valid(arena) or not arena.boss_arena:
		return true
	var local := arena.to_local(target.global_position)
	return arena.inside_whale_pool(Vector2(local.x,local.z),0.0)
