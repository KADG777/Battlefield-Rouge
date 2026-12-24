class_name SorrowMonolithVisual
extends SorrowVisual
## Sections from snout to peduncle: half-width, half-depth, centre height, longitudinal position.
const SECTIONS := [
	Vector4(0.015,0.035,1.66,-4.35), Vector4(0.59,0.36,1.60,-4.15),
	Vector4(1.02,0.72,1.51,-3.67), Vector4(1.34,1.02,1.45,-3.0),
	Vector4(1.52,1.24,1.43,-2.12), Vector4(1.58,1.35,1.43,-1.12),
	Vector4(1.54,1.39,1.42,-0.12), Vector4(1.36,1.27,1.39,0.92),
	Vector4(1.10,0.99,1.37,1.88), Vector4(0.80,0.69,1.37,2.74),
	Vector4(0.52,0.44,1.39,3.47), Vector4(0.32,0.29,1.44,4.04),
	Vector4(0.23,0.19,1.55,4.55), Vector4(0.14,0.14,1.65,4.97),
	Vector4(0.02,0.05,1.68,5.18)]
const SIDES := 72
const SUBDIV := 6
const WHALE_SCALE := 1.30
const EYE_U_START := 0.197
const EYE_U_SPAN := 0.086
const TEAR_EYE_T := 0.82
const TEAR_FLANK_DROP := 0.022
const TEAR_SHADER := preload("res://actors/boss/sorrow_monolith/sorrow_tear.gdshader")
var whale := Node3D.new()
var solid_body: AnimatableBody3D
var hide_mat := ShaderMaterial.new()
var tear_mat := ShaderMaterial.new()
var left_tear_anchor: Marker3D
var right_tear_anchor: Marker3D
var flippers: Array[Node3D] = []
var flukes := Node3D.new()
var slam := 0.0
var tail_strike := 0.0
var _sink := 0.0
var _pitch := 0.0
var _phase := 0.0
var _song := 0.0
var _hulls: Array[Hitbox] = []
var _solid_enabled := true
var _extreme_aura: ExtremeCrownAura
var _extreme_active := false

func _build() -> void:
	if _built:
		return
	kind = 2
	super._build()
	model.hide()
	_outfit.hide()
	drops.hide()
	whale.name = "SongWhale"
	whale.scale = Vector3.ONE*WHALE_SCALE
	add_child(whale)
	whale.position.y = -0.57
	solid_body = AnimatableBody3D.new()
	solid_body.name = "WhaleSolidBody"
	solid_body.sync_to_physics = false
	solid_body.collision_layer = CollisionLayers.ENEMIES
	solid_body.collision_mask = CollisionLayers.NONE
	hide_mat.shader = preload("res://actors/boss/sorrow_monolith/whale_hide.gdshader")
	var barrel: Array[PackedVector3Array] = []
	var last := SECTIONS.size()-1
	for i in last*SUBDIV+1:
		var u := float(i)/(last*SUBDIV)
		var ring := PackedVector3Array()
		for j in SIDES:
			var angle := TAU*j/SIDES
			ring.append(_hull_point(u,angle))
		barrel.append(ring)
	_piece(whale,_loft(barrel,false),hide_mat)
	_build_tears()
	# Split the curved silhouette so a shot under the peduncle passes through.
	var head_rings := barrel.slice(0,3*SUBDIV+1)
	var torso_rings := barrel.slice(3*SUBDIV,9*SUBDIV+1)
	var tail_rings := barrel.slice(9*SUBDIV)
	_hull(get_parent().get_node("HeadHitbox"),head_rings)
	_hull(get_parent().get_node("TorsoHitbox"),torso_rings)
	_hull(get_parent().get_node("TailHitbox"),tail_rings)
	_add_solid_hull(head_rings)
	_add_solid_hull(torso_rings)
	_add_solid_hull(tail_rings)
	var fin_skin := _material(Color("344064"),0.08,0.42)
	flukes.position = Vector3(0,1.62,4.85)
	whale.add_child(flukes)
	for side: float in [-1.,1.]:
		var pivot := Node3D.new()
		pivot.position = Vector3(side*1.40,1.43,-1.32)
		whale.add_child(pivot)
		flippers.append(pivot)
		_make_fin(pivot,side,[
			Vector4(0,0,0,0.48),Vector4(0.43,-0.25,0.18,0.65),
			Vector4(0.91,-0.61,0.56,0.53),Vector4(1.31,-0.90,0.98,0.32),
			Vector4(1.54,-1.01,1.38,0.11),Vector4(1.60,-1.02,1.58,0.015)],fin_skin)
		_make_fin(flukes,side,[
			Vector4(0,-0.01,0,0.24),Vector4(0.40,0.08,0.08,0.49),
			Vector4(0.91,0.13,0.26,0.54),Vector4(1.40,0.22,0.50,0.40),
			Vector4(1.86,0.37,0.80,0.21),Vector4(2.06,0.52,1.0,0.012)],fin_skin)
	var sapphire := _crystal.duplicate() as ShaderMaterial
	sapphire.set_shader_parameter("base_color",Color("244273"))
	sapphire.set_shader_parameter("rim_color",Color("91bbda"))
	sapphire.set_shader_parameter("emission_strength",0.06)
	sapphire.set_shader_parameter("spec_color",Color("abcde6"))
	var heights := [0.27,0.56,0.86,1.06,0.64,0.37,0.17]
	for i in heights.size():
		var ring: PackedVector3Array = barrel[(4+i)*SUBDIV]
		var crystal_base := ring[SIDES/4]
		_dorsal(crystal_base,heights[i],sapphire)
	solid_body.transform = _solid_transform()
	add_child(solid_body)
	for key in ["HeadHitbox","TorsoHitbox","TailHitbox"]:
		var hull := get_parent().get_node(key) as Hitbox
		hull.transform = whale.transform
		_hulls.append(hull)
	# Place existing pooled fragments along the whale when the shell breaks.
	model.transform = Transform3D(Basis(Vector3.RIGHT,PI*0.5).scaled(Vector3(1.5,1.5,4.0)),Vector3(0,1.35,-3.4))

## A socket hollow behind the snout and a fleshy shelf over its closed outer corner.
func _eyelid_line(t: float) -> float:
	return lerpf(0.235,0.105,t)-0.056*sin(PI*t)

func _eyelid_relief(u: float, flank: float) -> float:
	var t := (u-EYE_U_START)/EYE_U_SPAN
	if t<=0.0 or t>=1.0:
		return 0.0
	var envelope := sin(PI*t)
	var line := _eyelid_line(t)
	var lid := exp(-pow((flank-line-0.066)/0.064,2.0))
	var socket := exp(-pow((flank-line)/0.056,2.0))
	return envelope*(0.061*lid-0.070*socket)

func _hull_point(u: float, angle: float) -> Vector3:
	var last := SECTIONS.size()-1
	var scaled := clampf(u,0.0,1.0)*float(last)
	var section := mini(floori(scaled),last-1)
	var frac := scaled-float(section)
	var a: Vector4 = SECTIONS[section]
	var b: Vector4 = SECTIONS[section+1]
	var shape := a.cubic_interpolate(b, SECTIONS[maxi(0,section-1)], SECTIONS[mini(last,section+2)], frac)
	var flank := sin(angle)
	var orbital := _eyelid_relief(u,flank)
	return Vector3((shape.x+orbital)*cos(angle),shape.z+shape.y*flank,shape.w)

func _hull_normal(u: float, angle: float, side_sign: float) -> Vector3:
	var du := 0.0025
	var da := 0.015
	var pu := _hull_point(u+du,angle)-_hull_point(u-du,angle)
	var pa := _hull_point(u,angle+da)-_hull_point(u,angle-da)
	var normal := pu.cross(pa).normalized()
	if normal.x*side_sign < 0.0:
		normal = -normal
	return normal

func _build_tears() -> void:
	tear_mat.shader = TEAR_SHADER
	var u_tear := EYE_U_START+EYE_U_SPAN*TEAR_EYE_T
	var flank_tear := clampf(_eyelid_line(TEAR_EYE_T)-TEAR_FLANK_DROP,-0.95,0.95)
	var base_angle := asin(flank_tear)
	var drop_mesh := _pendant_tear_mesh(0.32,0.092)
	for side_sign: float in [-1.0,1.0]:
		var angle := base_angle if side_sign > 0.0 else PI-base_angle
		var surface_pos := _hull_point(u_tear,angle)
		var out_normal := _hull_normal(u_tear,angle,side_sign)
		# Project whale-down (-Y) onto cheek tangent so the tear drapes naturally down the flank.
		var up_axis := (Vector3.UP-out_normal*Vector3.UP.dot(out_normal)).normalized()
		if up_axis.length_squared() < 0.001:
			up_axis = Vector3.UP
		var fwd_axis := out_normal.cross(up_axis).normalized()
		var anchor := Marker3D.new()
		anchor.name = "LeftTearAnchor" if side_sign < 0.0 else "RightTearAnchor"
		anchor.transform = Transform3D(Basis(out_normal,up_axis,fwd_axis),surface_pos)
		whale.add_child(anchor)
		if side_sign < 0.0:
			left_tear_anchor = anchor
		else:
			right_tear_anchor = anchor
		var tear := _piece(anchor,drop_mesh,tear_mat)
		tear.name = "PendantTear"
		tear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _pendant_tear_mesh(drop_length: float, max_radius: float) -> ArrayMesh:
	# High-resolution analytic surface-tension pendant drop (26 rings x 32 segs):
	# upper meniscus tucks smoothly inside the closed eyelid crease, slender neck
	# stretches gently downward, plump gravity-weighted hemispherical bulb at bottom.
	var rings: Array[PackedVector3Array] = []
	var steps := 26
	var segs := 32
	for i in steps + 1:
		var t := float(i) / float(steps)
		var py := lerpf(0.032, -drop_length, t)
		# Analytic pendant silhouette: gentle upper meniscus -> slender neck -> plump bulb -> smooth round bottom.
		var r_norm: float
		if t < 0.06:
			# Smoothly cap the top meniscus tucked inside the eyelid fold.
			r_norm = lerpf(0.02, 0.24, sin((t / 0.06) * PI * 0.5))
		elif t < 0.78:
			var s := (t - 0.06) / 0.72
			var neck := 0.24 * pow(1.0 - s, 1.35)
			var bulb := pow(sin(s * PI * 0.5), 1.65)
			r_norm = maxf(0.20, neck + bulb * 0.96)
		else:
			var b := (t - 0.78) / 0.22
			r_norm = maxf(0.015, sqrt(maxf(0.0, 1.0 - b * b)) * 0.96)
		var r := max_radius * r_norm
		# Outward cheek bulge smoothly emerges from tucked meniscus (-0.018) to heavy bulb (+0.072).
		var bulge := max_radius * lerpf(-0.22, 0.74, smoothstep(0.0, 0.74, t))
		if t > 0.78:
			var b2 := (t - 0.78) / 0.22
			bulge -= max_radius * 0.16 * b2 * b2
		var ring := PackedVector3Array()
		for j in segs:
			var a := TAU * float(j) / float(segs)
			var c := cos(a)
			# Gently flatten the cheek-contact back (-X) so surface tension hugs the whale hide.
			var x_off := bulge + r * (c * 0.58 if c < 0.0 else c * 0.96)
			ring.append(Vector3(x_off, py, sin(a) * r))
		rings.append(ring)
	return _loft(rings, false, true)

func _loft(rings: Array[PackedVector3Array], flip: bool, smooth := true) -> ArrayMesh:
	var mesh_builder := SurfaceTool.new()
	mesh_builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh_builder.set_smooth_group(0 if smooth else -1)
	var count := rings[0].size()
	for row in rings.size()-1:
		for j in count:
			var k := (j+1)%count
			var corners := [Vector2i(row,j),Vector2i(row+1,j),Vector2i(row+1,k),Vector2i(row,k)]
			for idx in ([0,2,1,0,3,2] if flip else [0,1,2,0,2,3]):
				var rc: Vector2i = corners[idx]
				mesh_builder.set_uv(Vector2(float(rc.x)/(rings.size()-1),float(j+int(idx>=2))/count))
				mesh_builder.add_vertex(rings[rc.x][rc.y])
	mesh_builder.generate_normals()
	mesh_builder.index()
	return mesh_builder.commit()

func _piece(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	parent.add_child(part)
	return part

func _hull_shape(rings: Array, scale_factor := 1.0) -> ConvexPolygonShape3D:
	var vertices := PackedVector3Array()
	for ring: PackedVector3Array in rings:
		for j in range(0,ring.size(),maxi(1,ring.size()/12)):
			vertices.append(ring[j]*scale_factor)
	var shape := ConvexPolygonShape3D.new()
	shape.points = vertices
	return shape

func _hull(target_box: Hitbox, rings: Array) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = _hull_shape(rings)
	target_box.add_child(collision)

func _add_solid_hull(rings: Array) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = _hull_shape(rings,WHALE_SCALE)
	solid_body.add_child(collision)

func _make_fin(parent: Node3D, side: float, sections: Array, material: Material) -> void:
	var rings: Array[PackedVector3Array] = []
	for s: Vector4 in sections:
		var ring := PackedVector3Array()
		for j in 16:
			var a := TAU*j/16
			ring.append(Vector3(side*s.x,s.y+s.w*0.27*sin(a),s.z+s.w*cos(a)))
		rings.append(ring)
	_piece(parent,_loft(rings,side>0),material)
	var limb := Hitbox.new()
	limb.body_part = Hitbox.BodyPart.LIMB
	parent.add_child(limb)
	_hull(limb,rings)

func _dorsal(root: Vector3, height: float, material: Material) -> void:
	var rings: Array[PackedVector3Array] = []
	for s: Vector3 in [Vector3(-0.12,0.83,-0.06),Vector3(0.20,1.0,0.02),Vector3(0.70,0.57,0.24),Vector3(1,0.013,0.53)]:
		var ring := PackedVector3Array()
		for j in 6:
			var a := TAU*j/6+0.24
			ring.append(root+Vector3(cos(a)*0.27*s.y,s.x,(sin(a)*0.55*s.y+s.z))*height)
		rings.append(ring)
	_piece(whale,_loft(rings,true,false),material)
	_hull(get_parent().get_node("TorsoHitbox"),rings)
	_add_solid_hull(rings)

func _process(_delta: float) -> void:
	pass # Pose and hittable silhouette advance on the same physics tick.

func advance_pose(step: float, water_height: float, windup: float, singing: bool, slapping: bool,
		breach_time: float) -> void:
	_phase += step
	_sink = move_toward(_sink,1.0 if submerged else 0.0,step*3.4)
	_song = move_toward(_song,windup if singing else 0.0,step*3.8)
	hide_mat.set_shader_parameter("song",_song)
	tear_mat.set_shader_parameter("song",_song)
	_pitch = _song*0.23 - sin(PI*_sink)*0.38
	whale.position.y = water_height-0.71 + sin(_phase*1.35)*0.065 - _sink*7.0
	if breach_time >= 0.0:
		var rise := smoothstep(0.0,0.25,breach_time)
		var settle := smoothstep(0.25,0.76,breach_time)
		whale.position.y = water_height-0.71+lerpf(-7.0,2.0,rise)*(1.0-settle)
		_pitch = 1.24*smoothstep(0.0,0.10,breach_time)*(1.0-settle)
		# Bring the rising nose over the impact ring even as the tail swings up.
		whale.position.z = 1.1*(1.0-settle)
	else:
		whale.position.z = 0.0
	whale.rotation.x = _pitch
	flukes.rotation.x = sin(_phase*2.3)*0.17 - sin(PI*_sink)*0.54 - tail_strike*0.95
	for i in flippers.size():
		var side := -1.0 if i==0 else 1.0
		flippers[i].rotation.z = side*(sin(_phase*1.5)*0.07 + (windup*0.60-slam*0.57 if slapping else 0.0))
	for hitbox in _hulls:
		hitbox.transform = whale.transform
	whale.visible = breach_time>=0.0 or _sink<0.999
	_sync_solid_body()

func set_solid_collision(enabled: bool) -> void:
	_solid_enabled = enabled
	_sync_solid_body()

func _solid_transform() -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT,_pitch),whale.position)

func _sync_solid_body() -> void:
	if not is_instance_valid(solid_body):
		return
	solid_body.transform = _solid_transform()
	var active := _solid_enabled and not _dead and whale.visible
	solid_body.collision_layer = CollisionLayers.ENEMIES if active else CollisionLayers.NONE

func die(point := Vector3.INF, direction := Vector3.FORWARD) -> void:
	super.die(point,direction)
	_solid_enabled = false
	whale.hide()
	_sync_solid_body()
	if is_instance_valid(_extreme_aura):
		_extreme_aura.hide()


func set_extreme_mode(active: bool) -> void:
	_extreme_active = active
	if active:
		if not is_instance_valid(_extreme_aura):
			_extreme_aura = ExtremeCrownAura.new()
			_extreme_aura.name = "ExtremeCrownAura"
			_extreme_aura.position = Vector3(0.0, 2.55, 0.2)
			_extreme_aura.configure(EdictCatalog.BOSS_SLOT_ACCENTS["sorrow"], 2.85, 5, 1.15, 0.65)
			whale.add_child(_extreme_aura)
		_extreme_aura.visible = not _dead
	elif is_instance_valid(_extreme_aura):
		_extreme_aura.visible = false


func set_extreme_pulse(intensity: float) -> void:
	if is_instance_valid(_extreme_aura):
		_extreme_aura.set_pulse(intensity)
