extends "res://environments/sorrow/flooded_court.gd"
## Two surviving courts of the same flooded royal approach.
const INDIGO := Color("536675")
const DETAILS := preload("res://environments/sorrow/memorial_details.gd")
var _details := DETAILS.new()
const MARBLE := Color("8e9fa8")
const PALE := Color("aab8bf")
const TARNISH := Color("626c68")
const LINEN := Color("626d7d")
const ARCHIVE_SIZE := Vector2(72, 108)
const ARCHIVE_SHELL := Vector3(ARCHIVE_SIZE.x / 40.0, 1.65, ARCHIVE_SIZE.y / 48.0)
const ARCHIVE_SITES := [
	Vector2(-8,36),Vector2(5,33),Vector2(17,39),Vector2(-17,28),Vector2(0,21),
	Vector2(-27,16),Vector2(29,25),Vector2(-29,-20),Vector2(28,-26),
	Vector2(-6,-27),Vector2(4,-32),Vector2(-14,-40),Vector2(15,-44),Vector2(0,-42),
	Vector2(0,-1.5),Vector2(-14.5,8.7),Vector2(14.8,8.0),Vector2(-15.3,-0.4),
	Vector2(15.6,0),Vector2(-14.6,-11.9),Vector2(15.7,-10.5),
	Vector2(-11.9,-17),Vector2(11.8,-17.3),Vector2(-5.9,15.4),Vector2(7.6,17.1),
	Vector2(-5.3,-18.9),Vector2(5.6,-19.2),
]
const RING_CENTER := Vector3(0,0,-2.5)
const INNER_RADIUS := 5.48
const OUTER_RADIUS := 8.66
const WALK_HEIGHT := 0.76
const SCREEN_ANGLES := [53.0,126.0,233.0,301.0]
const SCREEN_RADIUS := 8.13
var archive := false
var _solids: Array[StaticBody3D] = []
var _wicks: SurfaceTool
var _floor_st: SurfaceTool
var _ring_footprints: Array[PackedVector2Array] = []

func _ready() -> void:
	_wicks = SurfaceTool.new()
	_wicks.begin(Mesh.PRIMITIVE_TRIANGLES)
	super._ready()
	var bank_wicks: SurfaceTool
	if archive:
		bank_wicks = _wicks
		_wicks = SurfaceTool.new()
		_wicks.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Only the distant basilica, its spillways and wall lamps change scale.
		# The ring, cover, walkable surfaces and collision stay in metres.
		var shell := Transform3D(Basis.from_scale(ARCHIVE_SHELL),Vector3.ZERO)
		for part in get_children():
			if part is Node3D:
				part.transform = shell * part.transform
	_build_routes()
	_details.build(self, archive, ARCHIVE_SHELL if archive else Vector3.ONE)
	var lantern := StandardMaterial3D.new()
	lantern.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lantern.vertex_color_use_as_albedo = true
	lantern.cull_mode = BaseMaterial3D.CULL_DISABLED
	lantern.emission_enabled = true
	lantern.emission = Color("ffd58c")
	lantern.emission_energy_multiplier = 2.4 if style_preset.get("motif", "basilica") == "elegy" else 1.4
	_wicks.generate_normals()
	var glow := _install_mesh(self,"VotiveWicks",_wicks.commit(),lantern)
	if archive:
		bank_wicks.generate_normals()
		var bank_glow := _install_mesh(self,"BankWicks",bank_wicks.commit(),lantern)
		bank_glow.scale = ARCHIVE_SHELL
		bank_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wicks = null

func set_clock(seconds: float) -> void:
	super.set_clock(seconds)
	_details.material.set_shader_parameter("court_time", seconds)

func set_water_height(level: float) -> void:
	super.set_water_height(level)
	_details.offerings.position.y = level

func set_deprivation(active: bool) -> void:
	super.set_deprivation(active)
	_details.offerings.visible = not active

func _build_broken_walkway(st: SurfaceTool) -> void:
	var start := Vector3(-22.3,10.6,-3.0 if archive else 2.0)
	var span := Basis(Vector3.UP,0.13 if archive else -0.2)
	for bay in 8 if archive else 6:
		var anchor := start+span*Vector3(bay*2.44,-bay*0.18,0)
		_box(st,anchor,Vector3(2.46,0.68,3.68),INDIGO,span)
		_box(st,anchor+span*Vector3(0,-0.40,0),Vector3(2.42,0.24,1.35),BASALT,span)
		for side: float in [-1.0,1.0]:
			_box(st,anchor+span*Vector3(0,0.48,side*1.71),Vector3(2.44,0.36,0.36),MARBLE,span)
			if _met_st != null:
				_box(_met_st,anchor+span*Vector3(0,-0.32,side*1.82),Vector3(2.46,0.09,0.14),BRONZE,span)
			if bay < 5:
				_box(st,anchor+span*Vector3(0.73,0.83,side*1.64),Vector3(0.36,0.92,0.34),INDIGO,span)
				_box(st,anchor+span*Vector3(0,1.27,side*1.64),Vector3(2.5,0.18,0.30),MARBLE,span)
				if _met_st != null:
					_box(_met_st,anchor+span*Vector3(0,1.39,side*1.64),Vector3(2.52,0.06,0.32),BRONZE,span)
	# Fractured canted end slab anchored by a snapped obsidian support beam
	var break_anchor := start+span*Vector3((7.6 if archive else 5.6)*2.44,-(7.6 if archive else 5.6)*0.18,0.2)
	_box(st,break_anchor+Vector3(0.9,-0.55,0.2),Vector3(2.2,0.42,2.6),INDIGO,
		span*Basis.from_euler(Vector3(0.18,0.08,-0.34)))
	_box(st,break_anchor+Vector3(0.3,-0.82,0.1),Vector3(2.4,0.24,1.15),BASALT,
		span*Basis.from_euler(Vector3(0.14,0.05,-0.28)))
	for support: float in [-26.8,-21.8]:
		_pier(st,Vector3(support,0,start.z-0.3),10.3,0.94)

func _build_banks(st: SurfaceTool) -> void:
	super._build_banks(st)
	for side: float in [-1.0,1.0]:
		for i in 5:
			var z := 17.2-i*8.05
			_box(st,Vector3(side*19.73,2.83,z),Vector3(0.11,1.32,2.32),INDIGO.darkened(0.36))
			_arch(st,Vector3(side*19.66,3.43,z),PI*0.50,1.13,0.78,0.22,0.26,9)
			_box(st,Vector3(side*19.16,2.18,z),Vector3(1.37,0.23,2.70),MARBLE)
			for taper in 4:
				var height := 0.23+0.12*((taper*3+i)%4)
				_candle(st,Vector3(side*(19.06+0.17*(taper%2)),2.30,z+(taper-1.5)*0.43),
					height,taper==i%4)

func _build_memorial(st: SurfaceTool) -> void:
	super._build_memorial(st)
	for side: float in [-1.0,1.0]:
		for i in 3:
			var x := side*(4.0+i*2.3)
			_box(st,Vector3(x,4.78,-24.32),Vector3(1.57,1.38,0.37),INDIGO.darkened(0.39))
			_arch(st,Vector3(x,5.45,-24.01),0.0,0.75,0.62,0.16,0.30,9)
			_pier(st,Vector3(x-side*0.94,4.27,-23.93),1.35,0.13)
	if archive:
		# The rear archive rises behind the departure arch like a second cathedral nave.
		_box(st,Vector3(0,8.0,-32.9),Vector3(25.8,17.6,1.9),INDIGO.darkened(0.31))
		for x: float in [-10.3,-5.4,0.0,5.4,10.3]:
			if _glass_st != null:
				_quad(_glass_st,
					Vector3(x-1.38,4.2,-31.82),Vector3(x+1.38,4.2,-31.82),
					Vector3(x+1.38,14.2,-31.82),Vector3(x-1.38,14.2,-31.82),MARBLE)
			else:
				_box(st,Vector3(x,9.15,-31.81),Vector3(3.04,10.1,0.23),BASALT.darkened(0.57))
			_arch(st,Vector3(x,14.17,-31.57),0.0,1.5,2.1,0.44,0.72,12)
			if _met_st != null:
				_arch(_met_st,Vector3(x,14.17,-31.22),0.0,1.42,2.02,0.10,0.18,12)
				_box(_met_st,Vector3(x,9.65,-31.48),Vector3(0.14,10.8,0.16),BRONZE)
			if _obs_st != null:
				_box(_obs_st,Vector3(x,9.65,-31.60),Vector3(0.26,10.8,0.22),BASALT)
		_box(st,Vector3(0,16.68,-31.7),Vector3(27.2,0.72,3.3),MARBLE)
		if _met_st != null:
			_box(_met_st,Vector3(0,17.08,-31.7),Vector3(27.4,0.12,3.4),BRONZE)

func _build_routes() -> void:
	_begin_aux_batches()
	_floor_st = SurfaceTool.new()
	_floor_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_floor_st.set_smooth_group(-1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	if archive:
		_build_archive(st)
	else:
		_build_vigil(st)
	# Adrift offerings gather at the walls, clear of the combat lanes.
	for side: float in [-1.0,1.0]:
		for i in 3:
			var bank := 34.35 if archive else 18.82
			var center := Vector3(side*(bank-i*0.1),0.17,14.0-i*11.4+side*1.25)
			_skiff(st,center,0.24*side+i*0.47)
	st.generate_normals()
	_install_mesh(self,"ProcessionStone",st.commit(),_stone)
	_floor_st.generate_normals()
	var flr_mesh := _floor_st.commit()
	if flr_mesh != null and flr_mesh.get_surface_count() > 0:
		_install_mesh(self,"ProcessionFloor",flr_mesh,_stone_floor)
	_floor_st = null
	_commit_aux_batches("Procession")

func _build_vigil(st: SurfaceTool) -> void:
	# Offset the two sides so the route opens in alternating pockets of cover.
	_vigil_statue(st,Vector3(-10.9,0,5.8),0.28,true)
	_vigil_statue(st,Vector3(10.0,0,0.78),-0.34,false)
	for side: float in [-1.0,1.0]:
		_pew(st,Vector3(side*5.45,0,10.6 if side<0 else 6.8),side*0.20)
		_pew(st,Vector3(side*9.6,0,-6.0 if side<0 else -2.6),-side*0.32)
		# Keep the rear cover outside the side doors (x = ±5.6, half-width 2.24).
		var pier := Vector3(-9.3,0,-9.0) if side < 0 else Vector3(8.6,0,-12.1)
		_pier(st,pier,3.2 if side<0 else 4.3,0.78)
		_solid(pier+Vector3.UP*1.62,Vector3(1.67,3.24,1.67))
		_pier(st,Vector3(side*14.2,0,-4.1+side*1.1),5.2-side*0.55,0.89)
		_solid(Vector3(side*14.2,2.1,-4.1+side*1.1),Vector3(1.76,4.2,1.76))
		_stele(st,Vector3(side*8.75,0,-17.8),side*0.13,2.15)
		# A submerged row of worn paving only appears at the crooked edges.
		for i in 6:
			_box(st,Vector3(side*2.45,0.037,13.5-i*4.52+0.25*side),Vector3(1.38,0.16,1.9),INDIGO,
				Basis(Vector3.UP,0.16*sin(i*2.4+side)))

func _build_archive(st: SurfaceTool) -> void:
	# Two curved walks wrap the flooded centre. The wide breaks to east and
	# west let players cut across the lower water in either direction.
	var circuit := _stone_body("AnnularWalk")
	_ring_arc(st,circuit,28.0,153.0)
	_ring_arc(st,circuit,199.0,333.0)
	_radial_ramp(st,6.10,9.72,3.24)
	_radial_ramp(st,-11.10,-14.75,3.24)
	_radial_ramp(st,-7.97,-5.19,2.62)
	_memorial_stones(st)
	_memorial_cover(st)
	_crescent_canopy(st)
	_sunken_bell(st)
	_grand_aisles(st)


# Processional gates frame the long approach. The broken western gallery and
# raised eastern reading room return to the water on both ends.
func _grand_aisles(st: SurfaceTool) -> void:
	_procession_gate(st, 18.0, 8.6, 6.4)
	_procession_gate(st, -25.0, 10.6, 8.2)
	_gallery(st, Vector3(-22, 0, 15), 24.0, 1.6)
	_gallery(st, Vector3(22, 0, -14), 29.0, 2.1)
	GroundLocomotion3D.add_elevation_link_pair(
		self,
		"WestArchiveGallery",
		Vector3(-19.8, 1.6, 15.0),
		Vector3(-17.0, 0.0, 15.0),
		true
	)
	GroundLocomotion3D.add_elevation_link_pair(
		self,
		"EastArchiveGallery",
		Vector3(19.8, 2.1, -14.0),
		Vector3(17.0, 0.0, -14.0),
		true
	)
	for deg: float in [108.0, 252.0]:
		var rad := deg_to_rad(deg)
		GroundLocomotion3D.add_elevation_link_pair(
			self,
			"AnnularWalk%d" % int(deg),
			_radial(rad, INNER_RADIUS + 1.25, WALK_HEIGHT),
			_radial(rad, INNER_RADIUS - 1.55, 0.0),
			true
		)
	for side: float in [-1,1]:
		# Sloping rows of names, open at the centre and interrupted on the sides.
		for i in 3:
			var x := 6.5 + i * 7.8
			_pew(st, Vector3(side*x,0,37.8 - i*4.6 + side*1.3), -side*0.32)
			_stele(st, Vector3(side*(x + 2.5),0,-43 + i*5.5 + side*1.1), side*0.27, 1.8 + i*0.53)
		_vigil_statue(st,Vector3(side*12.8,0,19.6),-side*0.44,side<0)
		_vigil_statue(st,Vector3(side*10.1,0,-47.3),-side*0.25,side>0)
		for i in 6:
			var at := Vector3(side*(29.7 + sin(i*2.6)),0,40.0 - i*16.0)
			var height := 4.6 if (i + int(side)) % 3 == 0 else 10.7
			_pier(st,at,height,1.22)
			_solid(at+Vector3.UP*height*0.5,Vector3(2.54,height,2.54))
			_banner(st,at+Vector3(-side*1.36,height-0.25,0),PI*0.5,minf(6.2,height-1.25))
		for i in 8:
			var step := Vector3(side*2.9,0.042,44.0-i*3.46)
			_box(st,step,Vector3(1.38,0.17,2.9),INDIGO,Basis(Vector3.UP,0.07*sin(i)))
			_paper_lantern(st,Vector3(side*3.2,0.15,-46.0+i*2.56),side*0.18*i)
	# A collapsed aisle leaves low cover opposite the two high routes.
	for foot: Vector3 in [Vector3(20,0,19),Vector3(23,0,10),Vector3(-20,0,-13),Vector3(-22,0,-29)]:
		_pier(st,foot,3.1,1.12)
		_solid(foot+Vector3.UP*1.56,Vector3(2.31,3.12,2.31))
		_pew(st,foot + Vector3(2.2,0,2.7),0.57)


func _procession_gate(st: SurfaceTool, z: float, span: float, height: float) -> void:
	var spring := Vector3(0,height,z)
	_arch(st,spring,0,span,height*0.78,1.05,1.85,25)
	_arch(_obs_st,spring,0,span-0.28,height*0.78-0.28,0.28,1.55,25)
	_arch(_met_st,spring,0,span+0.24,height*0.78+0.24,0.09,1.93,25)
	for side: float in [-1,1]:
		var foot := Vector3(side*(span+0.48),0,z)
		_pier(st,foot,height,1.1)
		_solid(foot + Vector3.UP*height*0.5,Vector3(2.4,height,2.4))
		_banner(st,foot + Vector3(0,height-0.4,1.27),0,height-1.8)
		_details.halo(foot + Vector3(0,height+0.46,1.12),Basis.IDENTITY)
		_details.garland(spring + Vector3(0,height*0.57,0.99),foot + Vector3(0,height+0.15,0.99),1.35,0.54)
	_details.rosette(spring + Vector3(0,height*0.52,1.01),height*0.28)


func _gallery(st: SurfaceTool, at: Vector3, length: float, height: float) -> void:
	var width := 6.6
	_cover(st,at + Vector3.UP*height*0.5,Vector3(width,height,length))
	for sign_z: float in [-1,1]:
		var slope := Basis(Vector3.RIGHT,sign_z*atan(height/7.0))
		var top := at+Vector3(0,height*0.5,sign_z*(length*0.5+3.5))
		var run := Vector2(7,height).length()
		_cover(st,top-slope.y*0.17,Vector3(width,0.34,run+0.04),slope,false)
		for edge: float in [-1,1]:
			_details.ramp_edge(Transform3D(slope,top+Vector3.RIGHT*edge*2.97),run)
		for step in 10:
			_box(st,top+slope*Vector3(0,0.012,(step-4.5)*run/10.0),Vector3(5.84,0.021,0.07),MARBLE,slope)
		var edge_x := signf(at.x)*2.59
		_votive_screen(st,at+Vector3(-edge_x,height,sign_z*length*0.29),PI*0.5,1.48)
		for i in 2:
			var post := at + Vector3(edge_x,height,sign_z*length*(0.14+i*0.28))
			_pier(st,post,5.3,0.58)
			_solid(post+Vector3.UP*2.65,Vector3(1.3,5.3,1.3))
			_banner(st,post+Vector3(-signf(at.x)*0.8,5.1,0),PI*0.5,3.1)
		_arch(st,at+Vector3(edge_x,height+5.3,sign_z*length*0.28),PI*0.5,length*0.14-0.38,2.9,0.73,1.21,13)

func _ring_arc(st: SurfaceTool, body: StaticBody3D, from_deg: float, to_deg: float) -> void:
	const SECTIONS := 15
	for i in SECTIONS:
		var start := deg_to_rad(lerpf(from_deg,to_deg,float(i)/SECTIONS))
		var end := deg_to_rad(lerpf(from_deg,to_deg,float(i+1)/SECTIONS))
		var rise_a := _arc_height(i,SECTIONS)
		var rise_b := _arc_height(i+1,SECTIONS)
		var a := _radial(start,INNER_RADIUS,rise_a)
		var b := _radial(start,OUTER_RADIUS,rise_a)
		var c := _radial(end,OUTER_RADIUS,rise_b)
		var d := _radial(end,INNER_RADIUS,rise_b)
		var tint := INDIGO.lightened(0.17-0.027*(i%4))
		var top_st := _floor_st if _floor_st != null else st
		_quad(top_st,a,b,c,d,tint)
		_quad(st,_under(a),a,d,_under(d),INDIGO)
		_quad(st,_under(c),c,b,_under(b),INDIGO)
		if i==0:
			_quad(st,_under(b),b,a,_under(a),INDIGO)
		if i==SECTIONS-1:
			_quad(st,_under(d),d,c,_under(c),INDIGO)
		if i>0 and _obs_st != null:
			_quad(_obs_st,a+Vector3.UP*0.009,b+Vector3.UP*0.009,
				b.lerp(c,0.031)+Vector3.UP*0.009,a.lerp(d,0.031)+Vector3.UP*0.009,BASALT)
		# A crisp obsidian & brushed metal inlay follows the curve on the outer shoulder.
		var stripe_a := _radial(start,OUTER_RADIUS-0.29,rise_a+0.019)
		var stripe_b := _radial(start,OUTER_RADIUS-0.12,rise_a+0.019)
		var stripe_c := _radial(end,OUTER_RADIUS-0.12,rise_b+0.019)
		var stripe_d := _radial(end,OUTER_RADIUS-0.29,rise_b+0.019)
		_quad(_obs_st if _obs_st != null else st,stripe_a,stripe_b,stripe_c,stripe_d,BASALT)
		if _met_st != null:
			var m_a := _radial(start,OUTER_RADIUS-0.34,rise_a+0.021)
			var m_b := _radial(start,OUTER_RADIUS-0.30,rise_a+0.021)
			var m_c := _radial(end,OUTER_RADIUS-0.30,rise_b+0.021)
			var m_d := _radial(end,OUTER_RADIUS-0.34,rise_b+0.021)
			_quad(_met_st,m_a,m_b,m_c,m_d,BRONZE)
		if i%4!=1:
			var lip_a := _radial(start,INNER_RADIUS-0.035,rise_a-0.13)
			var lip_b := _radial(end,INNER_RADIUS-0.035,rise_b-0.13)
			_quad(_met_st if _met_st != null else st,lip_a,lip_b,lip_b-Vector3.UP*0.092,lip_a-Vector3.UP*0.092,TARNISH)
		_details.inlay(a, b, c, d)
		_ring_collision(body,[a,b,c,d])

func _arc_height(index: int, length: int) -> float:
	var end_distance := mini(index,length-index)
	return WALK_HEIGHT*clampf(end_distance/3.0,0,1)

func _radial(angle: float, radius: float, height: float) -> Vector3:
	return RING_CENTER+Vector3(cos(angle)*radius,height,sin(angle)*radius)

func _under(point: Vector3) -> Vector3:
	return Vector3(point.x,-0.26,point.z)

func _ring_collision(body: StaticBody3D, top: Array[Vector3]) -> void:
	var hull := PackedVector3Array(top)
	var footprint := PackedVector2Array()
	for point in top:
		hull.append(_under(point))
		footprint.append(Vector2(point.x,point.z))
	var shape := ConvexPolygonShape3D.new()
	shape.points = hull
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	_ring_footprints.append(footprint)

func _radial_ramp(st: SurfaceTool, near_z: float, far_z: float, width: float) -> void:
	var slope := Basis(Vector3.RIGHT,atan(WALK_HEIGHT/(far_z-near_z)))
	var size := Vector3(width,0.28,Vector2(absf(far_z-near_z),WALK_HEIGHT).length()+0.10)
	var top := Vector3(0,WALK_HEIGHT*0.5,(near_z+far_z)*0.5)
	_cover(st,top+slope*Vector3.DOWN*size.y*0.5,size,slope,false)
	for side: float in [-1.0,1.0]:
		_box(st,top+Vector3(side*(width*0.5-0.17),0.026,0),Vector3(0.105,0.035,size.z-0.14),PALE,slope)
		_details.ramp_edge(Transform3D(slope, top + Vector3.RIGHT * side * (width * 0.5 - 0.17)), size.z)
	for i in 6:
		var at := top+slope*Vector3(0,0.014,(i-2.5)*0.44)
		_box(st,at,Vector3(width-0.40,0.021,0.052),INDIGO,slope)

func _memorial_stones(st: SurfaceTool) -> void:
	# Empty niches sit outside the low crossing. Their niches are visible from
	# the raised walk, with one surviving flame among the drowned votives.
	_vigil_statue(st,Vector3(-10.9,0,8.8),0.32,true)
	_vigil_statue(st,Vector3(10.9,0,-14.1),-0.54,false)
	_stele(st,Vector3(-11.0,0,-8.2),-0.43,2.58)
	_stele(st,Vector3(11.7,0,5.0),0.34,2.05)
	_stele(st,Vector3(10.15,0,-10.6),0.52,1.71)
	for side: float in [-1.0,1.0]:
		var stone := Vector3(side*6.8,0,-15.4)
		_pew(st,stone,side*0.38)
		var foot := Vector3(side*11.0,0,1.4)
		_pier(st,foot,2.55 if side<0.0 else 3.95,0.78)
		_solid(foot+Vector3.UP*1.28,Vector3(1.68,2.56,1.68))
		for i in 4:
			var point := Vector3(side*(12.8+0.85*i),0.08,7.3-0.42*i)
			var axis := Basis.from_euler(Vector3(0.02*i,side*0.22-0.17*i,side*(-0.17+0.039*i)))
			_box(st,point,Vector3(0.65+0.35*(i%2),0.48,1.19+0.24*i),INDIGO,axis)
	# Small paper boats with muted candles cluster in quiet corners near the
	# ring ends. Their wax lights are batched with the old votives.
	for i in 9:
		var angle := deg_to_rad(25.0+34.4*i)
		var at := _radial(angle,9.45+0.13*(i%3),0.145)
		_paper_lantern(st,at,angle+0.42*sin(i*1.4))

func _paper_lantern(st: SurfaceTool, at: Vector3, yaw: float) -> void:
	var axis := Basis(Vector3.UP,yaw)
	_box(st,at,Vector3(0.51,0.06,0.72),INDIGO.darkened(0.26),axis)
	for side: float in [-1.0,1.0]:
		_quad(st,at+axis*Vector3(side*0.19,0.02,-0.34),at+axis*Vector3(side*0.19,0.02,0.34),
			at+axis*Vector3(side*0.28,0.20,0.26),at+axis*Vector3(side*0.28,0.20,-0.26),TARNISH.lightened(0.19))
	_candle(st,at,0.185,true)

func _memorial_cover(st: SurfaceTool) -> void:
	# Screens sit on the outer shoulder, leaving the inside of each walk clear.
	for i in SCREEN_ANGLES.size():
		var angle := deg_to_rad(SCREEN_ANGLES[i])
		var foot := _radial(angle,SCREEN_RADIUS,WALK_HEIGHT)
		var yaw := -angle-PI*0.5
		_votive_screen(st,foot,yaw,1.65+0.09*i)
	_votive_screen(st,Vector3(12.55,0,3.7),-0.44,1.89)
	_votive_screen(st,Vector3(-12.6,0,-6.1),0.75,1.72)

func _votive_screen(st: SurfaceTool, foot: Vector3, yaw: float, height: float) -> void:
	var axis := Basis(Vector3.UP,yaw)
	var foot_size := Vector3(2.30,0.26,0.79)
	_box(st,foot+Vector3.UP*0.13,foot_size,MARBLE,axis)
	_solid(foot+Vector3.UP*0.13,foot_size,axis,"VotiveFooting")
	var center := foot+Vector3.UP*(height*0.5+0.08)
	var panel := Vector3(1.98,height,0.46)
	_details.screen_edge(Transform3D(axis, foot), height)
	_box(st,center,panel,INDIGO,axis)
	_solid(center,panel,axis,"VotiveScreen")
	var frame := foot+axis*Vector3(0,height-0.40,0.255)
	_details.inscription(Transform3D(axis, frame + axis.z * 0.054))
	_details.inscription(Transform3D(axis.rotated(Vector3.UP, PI), frame - axis.z * 0.51))
	_box(_obs_st if _obs_st != null else st,frame,Vector3(1.18,0.48,0.07),BASALT,axis)
	for side: float in [-1.0,1.0]:
		_box(st,foot+axis*Vector3(side*0.84,height*0.53,0.28),Vector3(0.16,height*0.82,0.18),MARBLE,axis)
		if _met_st != null:
			_box(_met_st,foot+axis*Vector3(side*0.84,height*0.53,0.38),Vector3(0.05,height*0.76,0.04),BRONZE,axis)
		var ridge := foot+axis*Vector3(side*0.49,height+0.12+side*0.06,0)
		_box(st,ridge,Vector3(1.01,0.17,0.68),PALE,axis*Basis(Vector3.BACK,side*0.10))
	_box(st,frame+axis*Vector3(-0.38,-0.31,0.18),Vector3(0.87,0.08,0.44),MARBLE,axis)
	_candle(st,frame+axis*Vector3(-0.49,-0.26,0.22),0.14,false)
	_candle(st,frame+axis*Vector3(-0.23,-0.26,0.20),0.21,true)

func _crescent_canopy(st: SurfaceTool) -> void:
	# A little canopy over the far crescent frames the gate across the water.
	# One of its aisles has collapsed, leaving the roof ribs at different depths.
	for z: float in [-9.36,-11.1]:
		var spring := Vector3(0,3.58,z)
		_arch(st,spring,0.0,2.28,2.05,0.42,0.57,13)
		if _met_st != null:
			_arch(_met_st,spring+Vector3(0,0,0.06),0.0,2.18,1.96,0.09,0.16,13)
		for side: float in [-1.0,1.0]:
			var base := Vector3(side*2.50,0.74 if z> -10.0 else 0.0,z)
			var height := spring.y-base.y
			_pier(st,base,height,0.44)
			_solid(base+Vector3.UP*height*0.5,Vector3(0.81,height,0.81))
		_banner(st,Vector3(1.4 if z> -10.0 else -1.55,4.08,z+0.36),0.0,1.32 if z> -10.0 else 0.90)
	_box(st,Vector3(0.37,5.54,-10.2),Vector3(2.16,0.26,2.34),INDIGO,
		Basis.from_euler(Vector3(0.065,-0.16,-0.12)))
	# Broken paired posts face the two shallow openings from the outer edge.
	for angle_deg: float in [63.0,125.0,225.0,307.0]:
		var angle := deg_to_rad(angle_deg)
		var foot := _radial(angle,9.39,0.0)
		_pier(st,foot,1.10 if angle_deg<150.0 else 1.56,0.30)
		_solid(foot+Vector3.UP*0.57,Vector3(0.72,1.14,0.72))
		_box(st,foot+Vector3.UP*1.10,Vector3(0.51,0.23,0.96),TARNISH,
			Basis.from_euler(Vector3(0.04,angle-0.19,-0.19)))

func _sunken_bell(st: SurfaceTool) -> void:
	var origin := Vector3(-3.62,0.23,-5.53)
	var tilt := Basis.from_euler(Vector3(-0.94,0.31,0.26))
	# The broad lip and hollow interior remain distinct above the waterline.
	var rim := [[1.11,0.0],[1.02,0.16],[0.81,0.31],[0.65,0.71],[0.57,1.09],
		[0.43,1.26],[0.26,1.36],[0.08,1.42]]
	for strip in rim.size()-1:
		for face in 16:
			var a := Vector2.from_angle(TAU*face/16.0)
			var b := Vector2.from_angle(TAU*(face+1)/16.0)
			var low: Array = rim[strip]
			var high: Array = rim[strip+1]
			var tint := TARNISH.lightened(0.13 if strip in [0,3] else 0.02*(face%3))
			_quad(st,origin+tilt*Vector3(a.x*low[0],low[1],a.y*low[0]),
				origin+tilt*Vector3(b.x*low[0],low[1],b.y*low[0]),
				origin+tilt*Vector3(b.x*high[0],high[1],b.y*high[0]),
				origin+tilt*Vector3(a.x*high[0],high[1],a.y*high[0]),tint)
			if strip == 0:
				_quad(st,origin+tilt*Vector3(a.x*low[0],0,a.y*low[0]),origin+tilt*Vector3(b.x*low[0],0,b.y*low[0]),
					origin+tilt*Vector3(b.x*0.83,0.43,b.y*0.83),origin+tilt*Vector3(a.x*0.83,0.43,a.y*0.83),BASALT)
	_box(st,origin+tilt*Vector3(0,0.21,0),Vector3(0.14,0.74,0.14),INDIGO,tilt)
	_solid(origin+Vector3.UP*0.39,Vector3(1.61,1.19,1.08),tilt)
	for i in 5:
		var shard := Vector3(-3.0+i*0.33,0.15,-6.41-0.14*i)
		_box(st,shard,Vector3(0.25,0.12,0.36),TARNISH,Basis(Vector3.UP,i*0.72))

func _pew(st: SurfaceTool, center: Vector3, yaw: float) -> void:
	var axis := Basis(Vector3.UP,yaw)
	_details.flower(center + axis * Vector3(-0.57, 0.9, 0.17), 0.32, true)
	_details.inscription(Transform3D(axis, center + axis * Vector3(0, 0.52, 0.712)))
	_cover(st,center+Vector3.UP*0.43,Vector3(3.25,0.86,1.38),axis)
	_cover(st,center+axis*Vector3(0.27,1.02,-0.49),Vector3(2.66,0.69,0.38),axis)
	for side: float in [-1.0,1.0]:
		_box(st,center+axis*Vector3(side*1.40,0.76,0.09),Vector3(0.28,0.94,1.1),MARBLE,axis)
		if _met_st != null:
			_box(_met_st,center+axis*Vector3(side*1.40,1.25,0.09),Vector3(0.31,0.06,1.14),BRONZE,axis)
	if _obs_st != null:
		_box(_obs_st,center+axis*Vector3(0.0,0.87,0.12),Vector3(2.48,0.04,0.86),BASALT,axis)
	_box(_met_st if _met_st != null else st,center+axis*Vector3(0.55,0.896,0.28),Vector3(0.63,0.05,0.31),TARNISH,axis)

func _stele(st: SurfaceTool, center: Vector3, yaw: float, height: float) -> void:
	var axis := Basis(Vector3.UP,yaw)
	_cover(st,center+Vector3.UP*height*0.5,Vector3(1.53,height,0.84),axis)
	_box(_obs_st if _obs_st != null else st,center+axis*Vector3(0,height*0.60,0.433),Vector3(1.09,height*0.49,0.10),
		INDIGO.darkened(0.48),axis)
	for side: float in [-1.0,1.0]:
		_box(st,center+axis*Vector3(side*0.63,height*0.52,0.46),Vector3(0.13,height*0.80,0.23),MARBLE,axis)
		if _met_st != null:
			_box(_met_st,center+axis*Vector3(side*0.63,height*0.52,0.58),Vector3(0.05,height*0.74,0.04),BRONZE,axis)
	_box(st,center+Vector3.UP*(height+0.08),Vector3(1.66,0.21,0.99),MARBLE,axis*Basis(Vector3.BACK,0.09))

func _pier(st: SurfaceTool, foot: Vector3, height: float, radius: float) -> void:
	_box(_obs_st if _obs_st != null else st,foot+Vector3.UP*0.19,Vector3(radius*2.62,0.38,radius*2.62),INDIGO)
	if _met_st != null:
		_box(_met_st,foot+Vector3.UP*0.40,Vector3(radius*2.28,0.08,radius*2.28),BRONZE)
		_box(_met_st,foot+Vector3.UP*(height-0.58),Vector3(radius*1.98,0.07,radius*1.98),BRONZE)
	for i in 10:
		var a := TAU*i/10.0
		var b := TAU*(i+1)/10.0
		var edge_a := Vector3(cos(a),0,sin(a))*radius
		var edge_b := Vector3(cos(b),0,sin(b))*radius
		_quad(st,foot+edge_a,foot+edge_b,foot+edge_b*0.88+Vector3.UP*height,foot+edge_a*0.88+Vector3.UP*height,
			MARBLE.darkened(0.10*(i%3)))
	_box(st,foot+Vector3.UP*height,Vector3(radius*2.01,0.28,radius*2.15),INDIGO,Basis(Vector3.BACK,-0.085))
	_box(st,foot+Vector3.UP*(height-0.45),Vector3(radius*1.92,0.18,radius*1.92),PALE)

func _banner(st: SurfaceTool, hanger: Vector3, yaw: float, length: float) -> void:
	var axis := Basis(Vector3.UP,yaw)
	_box(st,hanger,Vector3(2.1,0.16,0.18),TARNISH,axis)
	for strip in 8:
		var x := -0.88+0.22*strip
		var bottom := -length+0.29*sin(strip*1.58)
		var fold := 0.24*sin(strip*0.96)
		var next_fold := 0.24*sin((strip+1)*0.96)
		_quad(st,hanger+axis*Vector3(x,-0.09,fold*0.25),
			hanger+axis*Vector3(x+0.22,-0.09,next_fold*0.25),
			hanger+axis*Vector3(x+0.22,bottom+0.33,next_fold),hanger+axis*Vector3(x,bottom,fold),
			LINEN.lightened(0.07*(strip%3)))

func _candle(st: SurfaceTool, base: Vector3, height: float, lit: bool) -> void:
	_box(st,base+Vector3.UP*height*0.5,Vector3(0.115,height,0.112),Color("7f8175"))
	if lit:
		var wick := base+Vector3.UP*height
		for side: Vector3 in [Vector3.RIGHT,Vector3.BACK]:
			_quad(_wicks,wick-side*0.031+Vector3.UP*0.034,wick,
				wick+side*0.031+Vector3.UP*0.034,wick+Vector3.UP*0.119,Color("ffe2ad"))

func _vigil_statue(st: SurfaceTool, foot: Vector3, yaw: float, intact: bool) -> void:
	var axis := Basis(Vector3.UP,yaw)
	_cover(st,foot+Vector3.UP*0.36,Vector3(2.04,0.72,1.71),axis)
	_box(st,foot+Vector3.UP*0.12,Vector3(2.22,0.24,1.88),INDIGO,axis)
	_box(st,foot+Vector3.UP*0.73,Vector3(1.75,0.16,1.51),MARBLE,axis)
	var base := foot+Vector3.UP*0.81
	var silhouette := [Vector3(0.64,0,0.0),Vector3(0.55,0.46,-0.04),
		Vector3(0.52,0.93,-0.09),Vector3(0.46,1.41,-0.19),Vector3(0.16,1.57,-0.11)]
	if not intact:
		silhouette = [Vector3(0.63,0,0.0),Vector3(0.57,0.25,0.05),Vector3(0.15,0.42,-0.15)]
	for level in silhouette.size()-1:
		for i in 12:
			var angle := TAU*i/12.0
			var next := TAU*(i+1)/12.0
			var lower: Vector3 = silhouette[level]
			var upper: Vector3 = silhouette[level+1]
			var a := Vector3(cos(angle),0,sin(angle)*0.73)
			var b := Vector3(cos(next),0,sin(next)*0.73)
			var from := Vector3(0,lower.y,lower.z)
			var to := Vector3(0,upper.y,upper.z)
			_quad(st,base+axis*(from+a*lower.x),base+axis*(to+a*upper.x),
				base+axis*(to+b*upper.x),base+axis*(from+b*lower.x),MARBLE.darkened(0.10*(i%3)))
	if intact:
		_details.halo(base + axis * Vector3(0, 1.64, -0.27), axis)
		_hood(st,base+axis*Vector3(0,1.57,0.15),axis*Basis(Vector3.RIGHT,0.38))
		for side: float in [-1.0,1.0]:
			var outer := base+axis*Vector3(side*0.32,0.98,0.16)
			var crossed := base+axis*Vector3(-side*0.15,1.08+side*0.08,0.37)
			_box(st,(outer+crossed)*0.5,Vector3(0.17,0.15,outer.distance_to(crossed)),MARBLE,
				Basis.looking_at(crossed-outer))
		_solid(base+Vector3.UP*0.77,Vector3(1.12,1.54,1.03),axis)
	for i in 3:
		_candle(st,base+axis*Vector3(-0.63+i*0.28,0,0.60),0.20+0.10*i,i!=1)
	_details.flower(base + axis * Vector3(0.42, 0.023, 0.56), 0.31)
	_details.inscription(Transform3D(axis, foot + axis * Vector3(0, 0.44, 0.88)))
	var light := OmniLight3D.new()
	light.position = base+axis*Vector3(0,0.46,0.86)
	var is_elegy: bool = style_preset.get("motif", "basilica") == "elegy"
	light.light_color = Color("ffb95c") if is_elegy else Color("e0c89a")
	var base_e := 0.56 if intact else 0.36
	light.light_energy = base_e * (2.0 if is_elegy else 1.15)
	light.omni_range = 7.8 if is_elegy else 4.8
	add_child(light)

func _hood(st: SurfaceTool, center: Vector3, axis: Basis) -> void:
	# Rings curl around an inset face opening. The tilted silhouette reads from
	# the player path even when the recess itself is in shadow.
	const SECTIONS := [Vector3(0.06,0.09,-0.35),Vector3(0.22,0.25,-0.28),
		Vector3(0.31,0.37,-0.08),Vector3(0.31,0.35,0.16),Vector3(0.23,0.27,0.31),
		Vector3(0.16,0.21,0.30),Vector3(0.12,0.16,0.23),Vector3(0.01,0.01,0.20)]
	for section in SECTIONS.size()-1:
		var back: Vector3 = SECTIONS[section]
		var front: Vector3 = SECTIONS[section+1]
		for slice in 12:
			var a := Vector2.from_angle(TAU*slice/12.0)
			var b := Vector2.from_angle(TAU*(slice+1)/12.0)
			var color := PALE.darkened(0.10*(slice%3)) if section<5 else INDIGO.darkened(0.55)
			_quad(st,center+axis*Vector3(a.x*back.x,a.y*back.y,back.z),
				center+axis*Vector3(a.x*front.x,a.y*front.y,front.z),
				center+axis*Vector3(b.x*front.x,b.y*front.y,front.z),
				center+axis*Vector3(b.x*back.x,b.y*back.y,back.z),color)

func _skiff(st: SurfaceTool, point: Vector3, yaw: float) -> void:
	var axis := Basis(Vector3.UP,yaw)*Basis(Vector3.FORWARD,0.11)
	var outline := [Vector3(0,0.24,-1.42),Vector3(0.48,0.04,-0.64),Vector3(0.51,0.00,0.66),
		Vector3(0,0.17,1.32),Vector3(-0.51,0,0.62),Vector3(-0.48,0.04,-0.68)]
	for i in outline.size():
		var a: Vector3 = outline[i]
		var b: Vector3 = outline[(i+1)%outline.size()]
		_quad(st,point+axis*a,point+axis*b,point+axis*(b*0.71-Vector3.UP*0.25),
			point+axis*(a*0.71-Vector3.UP*0.25),TARNISH.darkened(0.12*(i%2)))
	_box(st,point,Vector3(0.78,0.12,0.31),TARNISH,axis)

func _cover(st: SurfaceTool, center: Vector3, size: Vector3, axis := Basis.IDENTITY, trim := true) -> void:
	_box(st,center,size,INDIGO,axis)
	if trim:
		_box(st,center+axis*Vector3.UP*(size.y*0.5-0.10),Vector3(size.x+0.075,0.12,size.z+0.08),MARBLE,axis)
	_solid(center,size,axis)

func _stone_body(label: String, xform := Transform3D.IDENTITY) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.transform = xform
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = CollisionLayers.NONE
	body.add_to_group("navigation_geometry")
	add_child(body)
	return body

func _solid(center: Vector3, size: Vector3, axis := Basis.IDENTITY, label := "ProcessionMasonry") -> void:
	var body := _stone_body(label, Transform3D(axis, center))
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	GroundLocomotion3D.attach_solid_pillar_nav_blocker(body, size, size.y <= 2.35)
	_solids.append(body)

func funnel_clear(point: Vector2, radius: float) -> bool:
	for footprint in _ring_footprints:
		if Geometry2D.is_point_in_polygon(point,footprint):
			return false
		for i in footprint.size():
			var nearest := Geometry2D.get_closest_point_to_segment(point,footprint[i],footprint[(i+1)%footprint.size()])
			if point.distance_squared_to(nearest) < radius*radius:
				return false
	for body in _solids:
		var box := (body.get_child(0) as CollisionShape3D).shape as BoxShape3D
		var local := body.transform.affine_inverse()*Vector3(point.x,body.position.y,point.y)
		var corner := Vector2(box.size.x,box.size.z)*0.5
		var flat := Vector2(local.x,local.z)
		if flat.distance_squared_to(flat.clamp(-corner,corner)) < radius*radius:
			return false
	return true
