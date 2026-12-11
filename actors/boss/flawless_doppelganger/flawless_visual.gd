class_name FlawlessVisual
extends SlothVisual
var guard_shell: MeshInstance3D
var blade: Node3D
var gun: Node3D
var crown_anchor: Node3D
var print_progress := 0.0
var shader_origin := 0.0
var printing := true
var print_material: ShaderMaterial
var _print_meshes: Array[MeshInstance3D] = []
var _crown_offset := Vector3(0,0.10,0)
var crown_fit := Vector3.ONE
var head_bounds := AABB()
var head_mesh: MeshInstance3D
var shattered_level := 0.0
const BEAM_SHADER := preload("res://assets/shaders/vfx_weapon_beam.gdshader")
var _crown_aura: ExtremeCrownAura
var _echo_beam: MeshInstance3D
var _echo_beam_cyl: CylinderMesh
var _echo_beam_mat: ShaderMaterial
var _echo_beam_sheath: MeshInstance3D
var _echo_beam_sheath_cyl: CylinderMesh
var _echo_beam_sheath_mat: ShaderMaterial
var _dash_trail: MeshInstance3D
func _build() -> void:
	if _built:
		return
	_built = true
	_crystal = ShaderMaterial.new()
	_crystal.shader = preload("res://actors/boss/flawless_doppelganger/flawless.gdshader")
	print_material = ShaderMaterial.new()
	print_material.shader = preload("res://levels/climax/shaders/print_slice.gdshader")
	model = BODY.instantiate() as Node3D
	add_child(model)
	model.scale = Vector3.ONE*1.18
	for child in model.find_children("*","MeshInstance3D",true,false):
		(child as MeshInstance3D).material_override = _crystal
		if String(child.name).to_lower().ends_with("_head"):
			head_mesh = child as MeshInstance3D
			head_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for child in model.find_children("*","Skeleton3D",true,false):
		skeleton = child as Skeleton3D
		break
	_fit_crown_to_head()
	for child in model.find_children("*","AnimationPlayer",true,false):
		animation = child as AnimationPlayer
		break
	var library := animation.get_animation_library("").duplicate(true) as AnimationLibrary
	animation.remove_animation_library("")
	animation.add_animation_library("",library)
	for clip in ["idle","run","Aim"]:
		if animation.has_animation(clip):
			animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_outfit = Node3D.new()
	add_child(_outfit)
	_outfit.scale = model.scale
	gun = _equipment("RightHand","MirrorPistol",preload("res://assets/models/weapons/obsidian_pistol.glb"))
	blade = _equipment("LeftHand","AuroraBlade",preload("res://assets/models/weapons/mind_blade.glb"))
	blade.scale = Vector3.ONE*1.7
	guard_shell = MeshInstance3D.new()
	guard_shell.mesh = EnemyVfxStyle.carved_halo_mesh(1.16, 1.46, 0.22, 18)
	guard_shell.material_override = EnemyVfxStyle.make_status_material(
		2, Color(0.92, 0.80, 0.48), Color(0.94, 0.98, 1.0), 1.05
	)
	guard_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	guard_shell.position.y = 1.22
	guard_shell.rotation_degrees = Vector3(14.0, 0.0, -10.0)
	guard_shell.visible = false
	add_child(guard_shell)
	crown_anchor = Node3D.new()
	add_child(crown_anchor)
	play_motion("idle")
	animation.advance(0)
	_update_bones()
	_update_crown_anchor()
	for root in [model,_outfit]:
		for child in root.find_children("*","MeshInstance3D",true,false):
			_print_meshes.append(child as MeshInstance3D)
	set_print_progress(0)
	WrathShatter.prepare_for(self, _crystal)
func _equipment(bone: String,label: String,scene: PackedScene) -> Node3D:
	var follow := _follow(bone,label)
	var equipment := scene.instantiate() as Node3D
	follow.add_child(equipment)
	equipment.position = skeleton.get_bone_global_rest(skeleton.find_bone(bone)).origin
	for child in equipment.find_children("*","MeshInstance3D",true,false):
		(child as MeshInstance3D).material_override = _crystal
	return equipment
func set_print_progress(value: float) -> void:
	print_progress = clampf(value,0,1)
	printing = print_progress < 1
	print_material.set_shader_parameter("print_progress",print_progress)
	print_material.set_shader_parameter("origin_y",shader_origin)
	for mesh in _print_meshes:
		mesh.material_override = print_material if printing else _crystal
func set_print_clock(time: float, reduce: bool) -> void:
	print_material.set_shader_parameter("visual_time",time)
	print_material.set_shader_parameter("reduced_motion",reduce)
func set_guard(value: bool) -> void:
	guard_shell.visible = value and not _dead
	_crystal.set_shader_parameter("guard",1.0 if value else 0.0)


func set_shattered_crown_mode(active: bool, progress: float = 1.0) -> void:
	shattered_level = clampf(progress, 0.0, 1.0) if active else 0.0
	if _crystal != null:
		_crystal.set_shader_parameter("shattered", shattered_level)
	if active:
		if not is_instance_valid(_crown_aura):
			_crown_aura = ExtremeCrownAura.new()
			_crown_aura.name = "ShatteredCrownHalo"
			_crown_aura.position = Vector3(0.0, 2.35, 0.0)
			_crown_aura.configure(EdictCatalog.BOSS_SLOT_ACCENTS["pride"], 1.55, 6, 0.82, 1.05)
			add_child(_crown_aura)
		_crown_aura.visible = not _dead
		_crown_aura.set_pulse(1.0 + shattered_level * 0.85)
	elif is_instance_valid(_crown_aura):
		_crown_aura.visible = false


func _ensure_echo_beam() -> bool:
	if is_instance_valid(_echo_beam):
		return true
	var host := get_parent() as Node3D
	if host == null:
		return false
	_echo_beam_cyl = CylinderMesh.new()
	_echo_beam_cyl.top_radius = 0.085
	_echo_beam_cyl.bottom_radius = 0.055
	_echo_beam_cyl.radial_segments = 14
	_echo_beam_cyl.height = 1.0
	_echo_beam_mat = ShaderMaterial.new()
	_echo_beam_mat.shader = BEAM_SHADER
	_echo_beam_mat.set_shader_parameter("layer_mode", 0.0)
	_echo_beam_mat.set_shader_parameter("heat", 0.35)
	_echo_beam_mat.set_shader_parameter("hdr_peak", 10.5)
	_echo_beam_mat.set_shader_parameter("opacity", 1.0)
	_echo_beam_mat.set_shader_parameter("soft_distance", 0.08)
	_echo_beam = MeshInstance3D.new()
	_echo_beam.name = "PrideEchoBeam"
	_echo_beam.mesh = _echo_beam_cyl
	_echo_beam.material_override = _echo_beam_mat
	_echo_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_echo_beam.visible = false

	_echo_beam_sheath_cyl = CylinderMesh.new()
	_echo_beam_sheath_cyl.top_radius = 0.20
	_echo_beam_sheath_cyl.bottom_radius = 0.11
	_echo_beam_sheath_cyl.radial_segments = 16
	_echo_beam_sheath_cyl.height = 1.0
	_echo_beam_sheath_mat = ShaderMaterial.new()
	_echo_beam_sheath_mat.shader = BEAM_SHADER
	_echo_beam_sheath_mat.set_shader_parameter("layer_mode", 1.0)
	_echo_beam_sheath_mat.set_shader_parameter("heat", 0.40)
	_echo_beam_sheath_mat.set_shader_parameter("hdr_peak", 8.5)
	_echo_beam_sheath_mat.set_shader_parameter("opacity", 0.92)
	_echo_beam_sheath_mat.set_shader_parameter("soft_distance", 0.10)
	_echo_beam_sheath = MeshInstance3D.new()
	_echo_beam_sheath.name = "PrideEchoBeamSheath"
	_echo_beam_sheath.mesh = _echo_beam_sheath_cyl
	_echo_beam_sheath.material_override = _echo_beam_sheath_mat
	_echo_beam_sheath.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_echo_beam.add_child(_echo_beam_sheath)

	host.add_child(_echo_beam)
	return true


func set_echo_beam(origin: Vector3, direction: Vector3, length: float, color: Color, show_beam: bool) -> void:
	if not show_beam or _dead or length <= 0.05 or direction.length_squared() < 0.0001:
		if is_instance_valid(_echo_beam):
			_echo_beam.hide()
		return
	if not _ensure_echo_beam():
		return
	var axis := direction.normalized()
	var side := axis.cross(Vector3.FORWARD)
	if side.length_squared() < 0.001:
		side = axis.cross(Vector3.RIGHT)
	side = side.normalized()
	_echo_beam_cyl.height = length
	_echo_beam_sheath_cyl.height = length
	var mid_c := color.lerp(Color(1.0, 0.94, 0.80), 0.45)
	var hot_c := Color(0.96, 0.78, 0.42)
	for mat in [_echo_beam_mat, _echo_beam_sheath_mat]:
		mat.set_shader_parameter("beam_length", length)
		mat.set_shader_parameter("cold_outer", Color(color.r, color.g, color.b, 1.0))
		mat.set_shader_parameter("cold_mid", Color(mid_c.r, mid_c.g, mid_c.b, 1.0))
		mat.set_shader_parameter("hot_outer", Color(hot_c.r, hot_c.g, hot_c.b, 1.0))
		mat.set_shader_parameter("hot_mid", Color(1.0, 0.92, 0.68, 1.0))
	_echo_beam.global_transform = Transform3D(Basis(side, axis, side.cross(axis).normalized()), origin + axis * (length * 0.5))
	_echo_beam.show()


func _ensure_dash_trail() -> bool:
	if is_instance_valid(_dash_trail):
		return true
	var host := get_parent() as Node3D
	if host == null:
		return false
	var surge := EnemyVfxStyle.preset_surge()
	var t_scale := EnemyVfxStyle.trail_scale()
	_dash_trail = MeshInstance3D.new()
	_dash_trail.name = "PrideDashRibbon"
	_dash_trail.mesh = EnemyVfxStyle.crossed_trail_mesh(0.56 * (1.0 + 0.30 * surge), 2.8 * t_scale)
	_dash_trail.material_override = EnemyVfxStyle.make_trail_material(
		2, Color(0.94, 0.78, 0.44), Color(1.0, 0.98, 0.92), 0.23
	)
	_dash_trail.position = Vector3(0.0, 1.18, 0.65)
	_dash_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dash_trail.visible = false
	host.add_child(_dash_trail)
	return true


func set_dash_trails(active: bool) -> void:
	if not active or _dead:
		if is_instance_valid(_dash_trail):
			_dash_trail.visible = false
		return
	if _ensure_dash_trail():
		_dash_trail.visible = true
func play_motion(motion: String) -> void:
	if animation != null and not _dead and animation.has_animation(motion) and animation.current_animation != motion:
		animation.play(motion,0.08)
func _process(delta: float) -> void:
	if _dead:
		return
	var actor := get_parent() as Enemy
	if actor != null:
		animation.speed_scale = actor.boon_time_scale
		if actor.has_method("tempo_multiplier"):
			animation.speed_scale *= actor.call("tempo_multiplier")
		if actor.boon_stunned:
			animation.speed_scale = 0
	_time += delta
	if is_instance_valid(guard_shell) and guard_shell.visible:
		guard_shell.rotate_y(delta * 1.9)
	_update_bones()
	_update_crown_anchor()
func _update_crown_anchor() -> void:
	var head := skeleton.global_transform*skeleton.get_bone_global_pose(skeleton.find_bone("Head"))
	# Follow the real head pose without scaling the shared, true-size crown.
	var axes := head.basis.orthonormalized()
	crown_anchor.global_transform = Transform3D(axes,head.origin+axes*_crown_offset)
func _fit_crown_to_head() -> void:
	# Imported mesh axes differ from head-bone axes. Evaluate the actual skin
	# bindings once so height/depth cannot be accidentally exchanged.
	var inverse := skeleton.get_bone_global_rest(skeleton.find_bone("Head")).affine_inverse()
	var points: Array[Vector3] = []
	for surface in head_mesh.mesh.get_surface_count():
		var arrays := head_mesh.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var influences := bones.size()/vertices.size()
		for vertex in vertices.size():
			var point := Vector3.ZERO
			for slot in influences:
				var index := vertex*influences+slot
				if weights[index] <= 0:
					continue
				var bind := bones[index]
				var bone := skeleton.find_bone(head_mesh.skin.get_bind_name(bind))
				var transform_value := inverse*skeleton.get_bone_global_rest(bone)*head_mesh.skin.get_bind_pose(bind)
				point += (transform_value*vertices[vertex])*weights[index]
			points.append(point*model.scale)
	head_bounds = AABB(points[0],Vector3.ZERO)
	for point in points:
		head_bounds = head_bounds.expand(point)
	var top := head_bounds.end.y
	var upper: Array[Vector3] = []
	for point in points:
		if point.y >= top-head_bounds.size.y*0.4:
			upper.append(point)
	var band := AABB(upper[0],Vector3.ZERO)
	for point in upper:
		band = band.expand(point)
	crown_fit = Vector3(band.size.x*1.04/CrownModel.INNER_WIDTH,1,band.size.z*1.04/CrownModel.INNER_DEPTH)
	_crown_offset = Vector3(band.get_center().x,top-0.025,band.get_center().z)
func die(point := Vector3.INF,direction := Vector3.FORWARD) -> void:
	if _dead:
		return
	_dead = true
	animation.stop()
	guard_shell.hide()
	if is_instance_valid(_crown_aura):
		_crown_aura.hide()
	if is_instance_valid(_echo_beam):
		_echo_beam.queue_free()
		_echo_beam = null
	if is_instance_valid(_dash_trail):
		_dash_trail.queue_free()
		_dash_trail = null
	shatter = WrathShatter.take(self, _crystal)
	get_parent().get_parent().add_child(shatter)
	shatter.build(self,global_position+Vector3.UP if point == Vector3.INF else point,direction)
	model.hide()
	_outfit.hide()
