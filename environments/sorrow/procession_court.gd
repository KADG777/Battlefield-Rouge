extends "res://environments/sorrow/flooded_court.gd"
## Two surviving courts of the same flooded royal approach.
const INDIGO := Color("536675")
const MARBLE := Color("8e9fa8")
const PALE := Color("aab8bf")
const TARNISH := Color("626c68")
const LINEN := Color("626d7d")
const ARCHIVE_SITES := [
	Vector2(1,10),Vector2(1,4),Vector2(0,-14),Vector2(15.5,9),
	Vector2(15,0),Vector2(14,-8),Vector2(14,-17),Vector2(-6.8,9),
	Vector2(-13,-17),Vector2(-5,-16),Vector2(5,16),Vector2(7,-19),
]
var archive := false
var _solids: Array[StaticBody3D] = []
var _wicks: SurfaceTool

func _ready() -> void:
	_wicks = SurfaceTool.new()
	_wicks.begin(Mesh.PRIMITIVE_TRIANGLES)
	super._ready()
	_build_routes()
	var lantern := StandardMaterial3D.new()
	lantern.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lantern.vertex_color_use_as_albedo = true
	lantern.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wicks.generate_normals()
	var glow := _install_mesh(self,"VotiveWicks",_wicks.commit(),lantern)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wicks = null

func _build_broken_walkway(st: SurfaceTool) -> void:
	var start := Vector3(-22.3,10.6,-3.0 if archive else 2.0)
	var span := Basis(Vector3.UP,0.13 if archive else -0.2)
	for bay in 8 if archive else 6:
		var anchor := start+span*Vector3(bay*2.44,-bay*0.18,0)
		_box(st,anchor,Vector3(2.46,0.63,3.6),INDIGO,span)
		for side: float in [-1.0,1.0]:
			_box(st,anchor+span*Vector3(0,0.48,side*1.71),Vector3(2.44,0.35,0.34),MARBLE,span)
			if bay < 5:
				_box(st,anchor+span*Vector3(0.73,0.83,side*1.64),Vector3(0.34,0.90,0.31),INDIGO,span)
				_box(st,anchor+span*Vector3(0,1.27,side*1.64),Vector3(2.5,0.17,0.28),MARBLE,span)
	# Hanging debris shows the break without taking space away from the fight.
	_box(st,start+span*Vector3(18.4,-3.5,0.84),Vector3(1.98,0.35,2.36),INDIGO,
		Basis.from_euler(Vector3(0.32,0.2,-0.46)))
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
			# Salt-worn hanging cloth above the bank, out of the player's path.
			if i%2==0:
				_banner(st,Vector3(side*19.1,8.12,z-2.7),PI*0.5,3.5+i*0.14)

func _build_memorial(st: SurfaceTool) -> void:
	super._build_memorial(st)
	for side: float in [-1.0,1.0]:
		for i in 3:
			var x := side*(4.0+i*2.3)
			_box(st,Vector3(x,4.78,-24.32),Vector3(1.57,1.38,0.37),INDIGO.darkened(0.39))
			_arch(st,Vector3(x,5.45,-24.01),0.0,0.75,0.62,0.16,0.30,9)
			_pier(st,Vector3(x-side*0.94,4.27,-23.93),1.35,0.13)
		_banner(st,Vector3(side*6.4,10.8,-23.63),0.0,3.1 if archive else 2.2)
	if archive:
		# The rear archive rises behind the departure arch like a second room.
		_box(st,Vector3(0,8.0,-32.9),Vector3(25.8,17.6,1.9),INDIGO.darkened(0.31))
		for x: float in [-10.3,-5.4,0.0,5.4,10.3]:
			_box(st,Vector3(x,9.15,-31.81),Vector3(3.04,10.1,0.23),BASALT.darkened(0.57))
			_arch(st,Vector3(x,14.17,-31.57),0.0,1.5,2.1,0.44,0.72,12)
			_box(st,Vector3(x,9.65,-31.53),Vector3(0.17,10.8,0.19),MARBLE)
		_box(st,Vector3(0,16.68,-31.7),Vector3(27.2,0.67,3.2),MARBLE)

func _build_routes() -> void:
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
			var center := Vector3(side*(18.82-i*0.1),0.17,14.0-i*11.4+side*1.25)
			_skiff(st,center,0.24*side+i*0.47)
	st.generate_normals()
	_install_mesh(self,"ProcessionStone",st.commit(),_stone)

func _build_vigil(st: SurfaceTool) -> void:
	# Offset the two sides so the route opens in alternating pockets of cover.
	_vigil_statue(st,Vector3(-10.9,0,5.8),0.28,true)
	_vigil_statue(st,Vector3(10.0,0,0.78),-0.34,false)
	for side: float in [-1.0,1.0]:
		_pew(st,Vector3(side*5.45,0,10.6 if side<0 else 6.8),side*0.20)
		_pew(st,Vector3(side*9.6,0,-6.0 if side<0 else -2.6),-side*0.32)
		var pier := Vector3(side*4.9,0,-10.0 if side<0 else -12.1)
		_pier(st,pier,3.2 if side<0 else 4.3,0.78)
		_solid(pier+Vector3.UP*1.62,Vector3(1.67,3.24,1.67))
		_pier(st,Vector3(side*14.2,0,-4.1+side*1.1),5.2-side*0.55,0.89)
		_solid(Vector3(side*14.2,2.1,-4.1+side*1.1),Vector3(1.76,4.2,1.76))
		_stele(st,Vector3(side*6.25,0,-17.8),side*0.13,2.15)
		# A submerged row of worn paving only appears at the crooked edges.
		for i in 6:
			_box(st,Vector3(side*2.45,0.037,13.5-i*4.52+0.25*side),Vector3(1.38,0.16,1.9),INDIGO,
				Basis(Vector3.UP,0.16*sin(i*2.4+side)))

func _build_archive(st: SurfaceTool) -> void:
	# The collapsed bridge cuts the centre sightline. Staggered screens leave
	# flanks with different elevations and keep the rear arch partly visible.
	_vigil_statue(st,Vector3(-11.8,0,7.0),0.29,true)
	_vigil_statue(st,Vector3(12.4,0,-12.1),-0.21,false)
	for i in 5:
		var x := -4.28+i*2.13
		var top: float = [2.48,3.17,3.54,2.87,2.35][i]
		var z := -4.3+0.34*sin(i*2.1)
		_cover(st,Vector3(x,top*0.5,z),Vector3(2.18,top,2.16))
		_box(st,Vector3(x,top+0.12,z),Vector3(2.02,0.28,2.29),MARBLE,
			Basis(Vector3.BACK,0.11*sin(i*1.82)))
	for side: float in [-1.0,1.0]:
		var pier := Vector3(side*5.55,0,-4.9)
		_pier(st,pier,5.0 if side<0 else 3.75,0.66)
		_solid(pier+Vector3.UP*1.75,Vector3(1.28,3.5,1.28))
		var screen := Vector3(side*8.35,0,-9.0 if side>0 else -10.9)
		_stele(st,screen-side*Vector3.RIGHT,side*0.13,2.60)
		_cover(st,screen+Vector3.UP*0.9+Vector3.RIGHT*side,Vector3(3.15,1.8,1.25),Basis(Vector3.UP,-side*0.24))
		_pew(st,Vector3(side*7.1,0,13.1-side*0.8),-side*0.31)
		_stele(st,Vector3(side*8.1,0,-17.3),side*0.23,2.7+side*0.42)
	_elevated_lane(st)
	# East side stays at water level. The two broken slabs provide knee-high cover.
	for i in 2:
		_cover(st,Vector3(11.65+i*0.72,0.52,2.9-i*7.8),Vector3(2.7,1.04,1.12),
			Basis(Vector3.UP,0.28-i*0.62))

func _elevated_lane(st: SurfaceTool) -> void:
	const X := -15.75
	const H := 0.72
	const RAMP_RUN := 3.65
	const HALF_LENGTH := 7.3
	_cover(st,Vector3(X,H*0.5,0.8),Vector3(3.72,H,HALF_LENGTH*2.0))
	for side: float in [-1.0,1.0]:
		var slope := Basis(Vector3.RIGHT,side*atan2(H,RAMP_RUN))
		var center := Vector3(X,H*0.5,0.8+side*(HALF_LENGTH+RAMP_RUN*0.5))
		var size := Vector3(3.72,0.24,Vector2(RAMP_RUN,H).length())
		var underside := center+slope*Vector3.DOWN*size.y*0.5
		_cover(st,underside,size,slope,false)
	for i in 5:
		var z := 6.4-i*2.65
		_box(st,Vector3(X-1.74,1.07,z),Vector3(0.24,0.64,0.28),MARBLE)
		if i%2==0:
			_box(st,Vector3(X-1.74,1.40,z-0.67),Vector3(0.27,0.15,1.53),INDIGO)
	for edge: float in [-1.0,1.0]:
		_box(st,Vector3(X+edge*1.57,0.733,0.8),Vector3(0.11,0.027,14.30),PALE)

func _pew(st: SurfaceTool, center: Vector3, yaw: float) -> void:
	var axis := Basis(Vector3.UP,yaw)
	_cover(st,center+Vector3.UP*0.43,Vector3(3.25,0.86,1.38),axis)
	_cover(st,center+axis*Vector3(0.27,1.02,-0.49),Vector3(2.66,0.69,0.38),axis)
	for side: float in [-1.0,1.0]:
		_box(st,center+axis*Vector3(side*1.40,0.76,0.09),Vector3(0.28,0.94,1.1),MARBLE,axis)
	_box(st,center+axis*Vector3(0.55,0.886,0.28),Vector3(0.63,0.05,0.31),TARNISH,axis)

func _stele(st: SurfaceTool, center: Vector3, yaw: float, height: float) -> void:
	var axis := Basis(Vector3.UP,yaw)
	_cover(st,center+Vector3.UP*height*0.5,Vector3(1.53,height,0.84),axis)
	_box(st,center+axis*Vector3(0,height*0.60,0.433),Vector3(1.09,height*0.49,0.10),
		INDIGO.darkened(0.48),axis)
	for side: float in [-1.0,1.0]:
		_box(st,center+axis*Vector3(side*0.63,height*0.52,0.46),Vector3(0.13,height*0.80,0.23),MARBLE,axis)
	_box(st,center+Vector3.UP*(height+0.08),Vector3(1.66,0.21,0.99),MARBLE,axis*Basis(Vector3.BACK,0.09))

func _pier(st: SurfaceTool, foot: Vector3, height: float, radius: float) -> void:
	_box(st,foot+Vector3.UP*0.19,Vector3(radius*2.62,0.38,radius*2.62),INDIGO)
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
		_hood(st,base+axis*Vector3(0,1.57,0.15),axis*Basis(Vector3.RIGHT,0.38))
		for side: float in [-1.0,1.0]:
			var outer := base+axis*Vector3(side*0.32,0.98,0.16)
			var crossed := base+axis*Vector3(-side*0.15,1.08+side*0.08,0.37)
			_box(st,(outer+crossed)*0.5,Vector3(0.17,0.15,outer.distance_to(crossed)),MARBLE,
				Basis.looking_at(crossed-outer))
		_solid(base+Vector3.UP*0.77,Vector3(1.12,1.54,1.03),axis)
	for i in 3:
		_candle(st,base+axis*Vector3(-0.63+i*0.28,0,0.60),0.20+0.10*i,i!=1)
	var light := OmniLight3D.new()
	light.position = base+axis*Vector3(0,0.46,0.86)
	light.light_color = Color("dcc494")
	light.light_energy = 0.48 if intact else 0.30
	light.omni_range = 3.65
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

func _solid(center: Vector3, size: Vector3, axis := Basis.IDENTITY) -> void:
	var body := StaticBody3D.new()
	body.name = "ProcessionMasonry"
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = CollisionLayers.NONE
	body.transform = Transform3D(axis,center)
	body.add_to_group("navigation_geometry")
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	_solids.append(body)

func funnel_clear(point: Vector2, radius: float) -> bool:
	for body in _solids:
		var box := (body.get_child(0) as CollisionShape3D).shape as BoxShape3D
		var local := body.transform.affine_inverse()*Vector3(point.x,body.position.y,point.y)
		var corner := Vector2(box.size.x,box.size.z)*0.5
		var flat := Vector2(local.x,local.z)
		if flat.distance_squared_to(flat.clamp(-corner,corner)) < radius*radius:
			return false
	return true
