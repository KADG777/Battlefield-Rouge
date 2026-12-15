extends RefCounted
## Non-interactive ornament shares the nave's material batches. Solid
## screens, altar bases and gate piers also enter the nav bake.
const SIDES := [-1.0, 1.0]
var hall: FearSanctum
var gilt: Material
var jet: Material
var pearl: Material
var amethyst: Material
var wax: Material
var cloth: Material
var _profiles := {}


func build(castle: FearSanctum) -> void:
	hall = castle
	gilt = hall._material(Color("c9985e"),0.35,0.11)
	jet = hall._frame
	pearl = hall._material(Color("ffe5ac"),0.26,1.6)
	amethyst = hall._material(Color("a07aff"),0.25,1.25)
	wax = hall._material(Color("ecdbbd"),0.77)
	cloth = hall._material(Color("472165"),0.92)
	var deep := hall.broken_crossing
	# A suspended pupil above the first bridge. The second hall has a
	# great bell at the threshold and the eye above the narrow return.
	_eye(Vector3(0,6.8,-18.5 if deep else 1.0))
	if deep:
		_long_hall()
	else:
		for side: float in SIDES:
			_shrine(Vector3(side*5.28,0,9.5),1.52)
			_streamer(Vector3(side*8.1,11.7,-7.5),1.7,6.3)
			for z in [8.0,-8.0]:
				_pinnacle(Vector3(side*10.15,0,z+2.96),1.75)
			_candles(Vector3(side*7.7,2.28,0),3)
		_frame_arch(12.2,-8.0,6.75,6.5)
	for side: float in SIDES:
		var front := 47.0 if deep else 17.35
		for index in 5:
			var foot := Vector3(side*4.19,0,front+4.44-index*2.23)
			_candles(foot,4)
		if side > 0:
			hall._box(Vector3(0,0.017,front-2.5),Vector3(0.48,0.016,0.48),gilt,Basis(Vector3.UP,PI/4))
		for x in [3.82,3.92]:
			hall._box(Vector3(side*x,0.008,front),Vector3(0.044,0.019,10.96),gilt)
		for i in 5:
			var step := i*4+1
			var point := Vector3(side*5.02,2.9*(step+0.5)/18.0,
				FearRealm.STAIR_START - (FearRealm.REAR_EXTENSION if deep else 0.0) - 12.2*(step+0.5)/18.0)
			_candles(point,3)
		var rear := -27.3 - (FearRealm.REAR_EXTENSION if deep else 0.0)
		_streamer(Vector3(side*6.35,13.3,rear+1.5),1.44,9.4)
		_pinnacle(Vector3(side*4.38,8.85,rear+0.24),2.6)
		_candles(Vector3(side*3.25,2.91,rear+1.92),6)
		for bay in (9 if deep else 4):
			var z := (43.5 if deep else 13.5) - 11.0*bay
			var base := Vector3(side*(25.8 if deep else 14.25),0,z)
			if deep and bay == 4:
				continue # The transepts open under a double-width arch.
			_pillar(base,9.1)
			if bay % 2 == 0:
				_streamer(base+Vector3(0,8.5,0.90),1.64,6.8)
			if deep and bay == 5:
				_ogive(base+Vector3(0,8.8,11),Vector3.BACK,10.96,4.0,0.56,hall._ashlar)
				_ogive(base+Vector3(-side*0.32,8.7,11),Vector3.BACK,10.74,3.8,0.1,gilt)
			elif bay > 0:
				_ogive(base+Vector3(0,8.8,5.5),Vector3.BACK,5.45,4.0,0.46,hall._ashlar)
				_ogive(base+Vector3(-side*0.30,8.7,5.5),Vector3.BACK,5.28,3.86,0.076,gilt)


func _long_hall() -> void:
	_bell(Vector3(0,8.4,29.0))
	_transept(-1.0,FearRealm.ORGAN_HEIGHT)
	_transept(1.0,FearRealm.MOON_HEIGHT)
	for side: float in SIDES:
		for z in [38.3,20.1,-15.3,-32.2]:
			var foot := Vector3(side*5.6,0,z)
			var height := 1.68 if z > 30 or z < -30 else 2.22
			hall._solid("ChoirScreen",foot+Vector3.UP*height*0.5,Vector3(1.45,height,1.24))
			_shrine(foot,height)
		for z in [19.7,-32.0]:
			var shrine := Vector3(side*22.85,0,z)
			hall._solid("VesperAltar",shrine+Vector3.UP*1.15,Vector3(1.5,2.3,1.36))
			_shrine(shrine,2.3)
			_pinnacle(shrine+Vector3.UP*2.38,2.3)
			hall._omni(shrine+Vector3.UP*3.2,Color("9a79fb"),3.0,8.0)
		for z in [35.3,23.1,-17.55,-29.3]:
			var p := Vector3(side*7.25,0,z)
			hall._solid("BellGatePier",p+Vector3.UP*3.5,Vector3(1.36,7,1.36))
			_pillar(p,7.0)
			_streamer(p+Vector3(0,7.05,0.96),1.45,4.72)
		for z in [39.8,22.3,-16.9,-30.1]:
			_candles(Vector3(side*3.78,0,z),4)
		for z in [29.2,-23.4]:
			var x := 10.0 if z > 0 else 11.0
			var raised: bool = (z > 0) == (side < 0)
			var y := (1.6 if z > 0 else 2.1) if raised else 0.0
			var p := Vector3(side*(x+1.7),y,z)
			hall._solid("ChoirParapet",p+Vector3.UP*0.56,Vector3(0.53,1.12,3.0))
			hall._box(p+Vector3.UP*1.15,Vector3(0.64,0.12,3.14),jet)
			_candles(p+Vector3.UP*1.22,3)
		for segment in [Vector3(2.68,29.2,10.36),Vector3(3.1,13.96,4.0),Vector3(2.59,-23.4,8.66)]:
			var edge := Vector3(side*segment.x,0.014,segment.y)
			hall._box(edge,Vector3(0.085,0.024,segment.z),hall._rim)
			hall._box(edge-Vector3.RIGHT*side*0.17,Vector3(0.045,0.023,segment.z),gilt)
		for z in [38.0,20.0,-15.6,-31.85]:
			var base := Vector3(side*8.95,-0.88,z)
			hall._box(base,Vector3(5.3,0.54,5.5),jet)
			hall._box(base+Vector3.DOWN*5.5,Vector3(3.15,11.0,3.35),hall._ashlar)
			hall._rib(base+Vector3.DOWN*4.1,base-Vector3.RIGHT*side*5.0,0.86,jet)
		# The broken upper gallery now reaches the outer colonnade across the wider nave.
		var shelf := Vector3(side*21,6.9 if side < 0 else 5.85,-8.3 if side < 0 else -8.85)
		hall._box(shelf,Vector3(9.1,0.72,2.04),hall._ashlar)
		hall._box(shelf+Vector3.UP*0.43,Vector3(9.1,0.15,2.1),jet)
		for end: float in SIDES:
			var anchor := shelf+Vector3(end*3.95,0,0)
			hall._rib(anchor,anchor+Vector3.UP*10,0.13,jet)
			_gem(anchor+Vector3.DOWN*0.86,0.23,1.04)
		for i in 7:
			var post := shelf+Vector3((i-3)*1.42,0.9,0.86)
			_turn(post,0.12,0.19,0.9,jet)
		hall._box(shelf+Vector3(0,1.36,0.86),Vector3(9.1,0.16,0.36),gilt)
		# Recessed side chapels bracket the stair, leaving its exposed edges open.
		for j in 3:
			var x: float = side * (10.5+4.6*j)
			var h := 7.5 + 2.4*j
			var foot := Vector3(x,0,-41.0-3.2*j)
			_pillar(foot,h)
			_pinnacle(foot+Vector3.UP*h,3.2)
			_streamer(foot+Vector3(0,h,1.08),1.72,h-1.0)
			_gem(foot+Vector3(0,h+4.36,0),0.24,1.14)
		hall._omni(Vector3(side*12.2,3.2,-39.5),Color("9974ef"),4.0,13.0)
	for z in [35.3,23.1,-17.55,-29.3]:
		_frame_arch(7.25,z,7.0,7.8)
	for z in [30.0,-24.0]:
		hall._omni(Vector3(0,-5,z),Color("9453ef"),4.8,16.0)


func _transept(side: float, y: float) -> void:
	var center := Vector3(side*24,y,FearRealm.HALL_CENTER_Z)
	var lane := side*FearRealm.TRANSEPT_LANE
	var light := pearl if side < 0 else amethyst
	# Octagonal platform, recessed corbels and two interrupted floor circles.
	_turn(center+Vector3.DOWN*1.2,6.25,4.3,1.9,jet,8)
	_turn(center+Vector3.DOWN*8,4.2,2.9,12,hall._ashlar,8)
	for radius in [4.35,4.56,4.94]:
		_circle(center+Vector3.UP*0.025,radius,0.042,gilt if radius != 4.56 else hall._rim,false)
	for i in 16:
		var pose := Basis(Vector3.UP,i*TAU/16.0)
		var p := center+pose*Vector3(0,0.034,4.76)
		hall._box(p,Vector3(0.18,0.025,0.18),light,pose*Basis(Vector3.UP,PI/4))
	for end: float in SIDES:
		var lip := Vector3(lane,y,center.z+end*FearRealm.HALL_HALF_DEPTH)
		var foot := lip+Vector3(0,-y,end*FearRealm.WING_RUN)
		for edge: float in SIDES:
			var offset := Vector3(edge*2.24,0.035,0)
			hall._rib(lip+offset,foot+offset,0.067,gilt)
			hall._rib(lip+offset*0.94,foot+offset*0.94,0.048,hall._rim)
			var post := foot+Vector3(edge*3.24,0,end*0.72)
			hall._solid("TranseptPost",post+Vector3.UP*0.57,Vector3(0.67,1.14,0.67))
			hall._box(post+Vector3.UP*1.14,Vector3(0.72,0.075,0.72),gilt)
			_candles(post+Vector3.UP*1.18,4)
		var a := center+Vector3(-side*7.82,0.034,end*5.4)
		var b := center+Vector3(-side*6.4,0.034,end*6.82)
		hall._rib(a,a-Vector3.BACK*end*5.41,0.07,hall._rim)
		hall._rib(a,b,0.07,hall._rim)
		hall._rib(lip+Vector3(side*2.3,0.034,-end*0.18),b+Vector3(side*12.8,0,0),0.07,hall._rim)
		var link := Vector3(lane+end*2.39,0.023,29 if side < 0 else -24.6)
		hall._box(link,Vector3(0.11,0.039,11.9 if side < 0 else 8.4),gilt)
		for k in [-1.0,0.0,1.0]:
			_candles(link+Vector3(0,0.022,k*3.4),3)
	# Staggered cover, leaving the ramp-to-ramp path clear for both bodies.
	var screen_z := 2.58 if side < 0 else 0.15
	for offset: Vector3 in [Vector3(-1,1.76,screen_z),Vector3(3,2.22,5.32),Vector3(-6.74,1.2,-4.57)]:
		var foot := center+Vector3(side*offset.x,0,side*offset.z)
		hall._solid("TranseptScreen",foot+Vector3.UP*offset.y*0.5,Vector3(1.5,offset.y,1.46))
		_shrine(foot,offset.y)
		var face := foot+Vector3(-side*0.76,offset.y*0.5,0)
		hall._box(face,Vector3(0.045,offset.y*0.86,1.10),jet)
		for edge: float in SIDES:
			var corner := face+Vector3(-side*0.04,0,edge*0.44)
			for end: float in SIDES:
				hall._rib(corner,face+Vector3(-side*0.04,end*offset.y*0.38,0),0.048,gilt)
		_gem(face+Vector3.LEFT*side*0.09,0.125,offset.y*0.42)
	var dais := center+Vector3.RIGHT*side*7.52
	hall._solid("TranseptAltar",dais+Vector3.UP*0.65,Vector3(1.14,1.3,10))
	hall._box(dais+Vector3.UP*1.31,Vector3(1.24,0.11,10.14),jet)
	hall._box(dais+Vector3.UP*1.39,Vector3(1.26,0.05,10.15),gilt)
	if side < 0:
		_organ(dais)
	else:
		_eclipse(dais)


func _organ(dais: Vector3) -> void:
	var silver := hall._material(Color("c1aed1"),0.24,0.13)
	# Each stop has a conical foot, dark cut mouth and two narrow brass collars.
	for bank in range(-1,2):
		var base := dais+Vector3(-0.53,1.4,bank*3.25)
		var peak := 5.94 if bank == 0 else 4.62
		hall._box(base+Vector3(-0.54,1.48,0),Vector3(0.56,3.0,3.34),jet)
		_ogive(base+Vector3(0.28,peak-1.37,0),Vector3.BACK,1.62,1.53,0.19,jet)
		_ogive(base+Vector3(0.4,peak-1.39,0),Vector3.BACK,1.63,1.54,0.05,gilt)
		for i in range(-4,5):
			var root := base+Vector3(0.23*cos(i*0.70),0,i*0.335)
			var h := peak-0.39-0.38*absi(i)
			var mat := gilt if i%3 == 0 else silver
			_turn(root+Vector3.UP*0.34,0.155,0.044,0.68,mat)
			_turn(root+Vector3.UP*(h+0.68)*0.5,0.155,0.155,h-0.68,mat,12,true)
			for level in [0.67,1.1,h-0.13]:
				_turn(root+Vector3.UP*level,0.167,0.167,0.052,gilt)
			hall._box(root+Vector3(0.146,0.88,0),Vector3(0.025,0.27,0.174),jet)
			hall._box(root+Vector3(0.16,0.77,0),Vector3(0.023,0.031,0.162),pearl)
		for end: float in SIDES:
			if bank != 0 and bank*end < 0: continue
			var post := base+Vector3(0.29,0,end*1.615)
			_turn(post+Vector3.UP*0.44,0.13,0.19,0.88,jet)
			hall._rib(post,post+Vector3.UP*(peak-1.38),0.18,jet)
			_pinnacle(post+Vector3.UP*(peak-1.38),1.3)
		_gem(base+Vector3(0.51,peak-0.36,0),0.126,0.6)
		hall._omni(base+Vector3(1.36,1.25,0),Color("ffbb88"),2.8,5.5)
	for row in 2:
		var keyboard := dais+Vector3(0.54-row*0.22,1.46+row*0.14,0)
		hall._box(keyboard,Vector3(0.41,0.116,4.38),jet)
		for i in 35:
			var key := keyboard+Vector3(0.04,0.07,(i-17)*0.12)
			hall._box(key,Vector3(0.36,0.035,0.112),wax)
			if i%7 not in [2,6]:
				hall._box(key+Vector3(-0.062,0.043,0.06),Vector3(0.22,0.063,0.059),jet)
	for i in [-4,-3,3,4]:
		_candles(dais+Vector3(0.28,1.41,i),4)


func _eclipse(dais: Vector3) -> void:
	var center := dais+Vector3(1.48,6.84,0)
	var disk := QuadMesh.new()
	disk.size = Vector2(13,13)
	var corona := ShaderMaterial.new()
	corona.shader = preload("res://environments/fear/eclipse.gdshader")
	hall._mesh(disk,corona,center,"DrownedMoon").rotation.y = -PI*0.5
	for i in 64:
		var a := TAU*i/64.0
		var radial := Vector3(0,cos(a),sin(a))
		var next := Vector3(0,cos(a+TAU/64),sin(a+TAU/64))
		var p := center+Vector3.LEFT*0.35
		if i%16 < 14:
			hall._rib(p+radial*4.85,p+next*4.85,0.105,gilt)
		hall._rib(p+radial*5.09,p+next*5.09,0.18,jet)
		var extent := 0.88 if i%8 == 0 else (0.42 if i%2 == 0 else 0.21)
		hall._rib(p+radial*5.12,p+radial*(5.12+extent),0.065,gilt)
		if i%8 == 0:
			_gem(p+radial*4.85,0.17,0.58)
	for end: float in SIDES:
		for i in 4:
			var foot := dais+Vector3(0,1.42,end*(3.0+i*0.54))
			_pinnacle(foot,1.8+i*0.89)
			_candles(foot+Vector3.LEFT*0.40,3)
			var anchor := center+Vector3(-0.62,0,end*(2.47+i*0.59))
			var pendant := anchor+Vector3.UP*(3.05-i*0.79)
			hall._rib(anchor+Vector3.UP*6.4,pendant,0.038,gilt)
			_gem(pendant,0.105,1.08)
		hall._omni(dais+Vector3(-2.35,3.42,end*3),Color("9675ff"),4.2,9.4)


func _frame_arch(radius: float,z: float,y: float,rise: float) -> void:
	var center := Vector3(0,y,z)
	_ogive(center,Vector3.RIGHT,radius,rise,1.06,hall._ashlar)
	_ogive(center,Vector3.RIGHT,radius-0.62,rise-0.78,0.39,jet)
	_ogive(center+Vector3.BACK*0.56,Vector3.RIGHT,radius-0.27,rise-0.40,0.105,gilt)
	for side: float in SIDES:
		var anchor := Vector3(side*radius,y,z)
		if not hall.broken_crossing:
			_pillar(Vector3(side*radius,0,z),y)
		_pinnacle(anchor+Vector3.RIGHT*side*0.82,3.8)


func _ogive(c: Vector3, axis: Vector3, radius: float, rise: float, width: float, mat: Material) -> void:
	for side: float in SIDES:
		var last := c+axis*side*radius
		for i in range(1,10):
			var t := i/9.0
			var point := c + axis*side*radius*(1.0-t*t)+Vector3.UP*rise*t*(1.55-0.55*t)
			hall._rib(last,point,width,mat)
			last = point


func _pillar(base: Vector3, height: float) -> void:
	# The column continues beneath the walkway into the abyss.
	var top := base+Vector3.UP*height
	_turn(top-Vector3.UP*(height+12)*0.5,0.92,0.92,height+12,hall._ashlar)
	for j in 8:
		var a := TAU*j/8
		_turn(top+Vector3(cos(a)*0.88,-height*0.5,sin(a)*0.88),0.115,0.14,height,jet,6)
	for offset in [0.0,-0.64,-height+0.36]:
		var c: Vector3 = top+Vector3.UP*offset
		_turn(c,1.22,1.02,0.31,jet)
		_turn(c+Vector3.UP*0.16,1.23,1.23,0.062,gilt)


func _shrine(p: Vector3,h: float) -> void:
	var top := p+Vector3.UP*h
	hall._box(top,Vector3(1.6,0.16,1.65),jet)
	hall._box(top+Vector3.UP*0.09,Vector3(1.64,0.045,1.66),gilt)
	for side: float in SIDES:
		for x in [-0.58,0.58]:
			_turn(p+Vector3(x,h/2,0.71*side),0.09,0.12,h,gilt,6)
		var face := p+Vector3(0,h*0.46,0.77*side)
		hall._box(face,Vector3(0.85,h*0.72,0.09),jet)
		for k in SIDES:
			hall._rib(face+Vector3(0,h*0.30,side*0.06),face+Vector3(k*0.32,0,side*0.06),0.046,gilt)
			hall._rib(face+Vector3(0,-h*0.30,side*0.06),face+Vector3(k*0.32,0,side*0.06),0.046,gilt)
		_gem(face+Vector3.BACK*side*0.10,0.10,0.45)
	_candles(top+Vector3(0,0.12,0.48),5)


func _pinnacle(p: Vector3,h: float) -> void:
	_turn(p+Vector3.UP*h*0.26,h*0.12,h*0.16,h*0.52,jet,8)
	_turn(p+Vector3.UP*h*0.52,h*0.16,h*0.16,h*0.05,gilt,8)
	_turn(p+Vector3.UP*h*0.76,0.01,h*0.14,h*0.46,hall._ashlar,8)
	_gem(p+Vector3.UP*h,h*0.043,h*0.2)


func _candles(p: Vector3,count: int) -> void:
	for i in count:
		var foot := p+Vector3(0.145*(i-(count-1)*0.5),0,0.086*cos(i*5.0))
		var h := 0.15 + 0.09*((i*5+1)%4)
		_turn(foot+Vector3.UP*h*0.5,0.046,0.057,h,wax,7)
		_turn(foot+Vector3.UP*(h+0.075),0.004,0.043,0.16,pearl,5)


func _gem(p: Vector3,r: float,h: float) -> void:
	_turn(p+Vector3.UP*h*0.25,0.003,r,h*0.5,amethyst,6)
	_turn(p-Vector3.UP*h*0.25,r,0.003,h*0.5,amethyst,6)


func _turn(p: Vector3,top: float,bottom: float,height: float,mat: Material,sides := 12, hollow := false) -> void:
	var key := Vector3i(sides,roundi(top/maxf(bottom,0.001)*1000.0),int(hollow))
	if not _profiles.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = top/bottom
		mesh.bottom_radius = 1.0
		mesh.height = 1.0
		mesh.radial_segments = sides
		mesh.rings = 0
		mesh.cap_bottom = not hollow
		mesh.cap_top = not hollow
		_profiles[key] = mesh
	if not hall._batches.has(mat):
		var batch := SurfaceTool.new()
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		hall._batches[mat] = batch
	var pose := Transform3D(Basis.from_scale(Vector3(bottom,height,bottom)),p)
	hall._batches[mat].append_from(_profiles[key],0,pose)

func _circle(p: Vector3, radius: float, width: float, mat: Material, upright := true) -> void:
	var along := Vector3.UP if upright else Vector3.BACK
	var last := p+Vector3.RIGHT*radius
	for i in range(1,41):
		var a := TAU*i/40
		var point := p+(Vector3.RIGHT*cos(a)+along*sin(a))*radius
		hall._rib(last,point,width,mat)
		last = point


func _eye(p: Vector3) -> void:
	# A negative-space iris with an illuminated lens, gilt ribs and a cut pupil.
	for side: float in SIDES:
		for x in [1.15,2.3]:
			hall._rib(p+Vector3(x*side,0.48,0),p+Vector3(side*x*2.75,12.5,0),0.065,jet)
		for i in 16:
			var t := i/16.0
			var u := (i+1)/16.0
			var a := Vector3((t-0.5)*5.5,side*sin(t*PI)*1.18,0.34)
			var b := Vector3((u-0.5)*5.5,side*sin(u*PI)*1.18,0.34)
			hall._rib(p+a,p+b,0.22,jet)
			hall._rib(p+a+Vector3.BACK*0.12,p+b+Vector3.BACK*0.12,0.067,gilt)
	for i in 24:
		var angle := TAU*i/24
		var d := Vector3(cos(angle),sin(angle),0)
		var r := 2.34 + 0.46*(i%2)
		hall._rib(p+d*1.67,p+d*r,0.094,gilt)
		if i%2:
			_gem(p+d*(r+0.04),0.098,0.38)
	_circle(p,1.88,0.21,jet)
	_circle(p+Vector3.BACK*0.13,1.89,0.063,gilt)
	_circle(p,1.59,0.072,amethyst)
	_circle(p+Vector3.BACK*0.47,0.93,0.086,pearl)
	var lens := SphereMesh.new()
	lens.radius = 0.93
	lens.height = 1.86
	lens.radial_segments = 24
	lens.rings = 12
	var iris := hall._material(Color("7950ec"),0.31,0.9)
	hall._mesh(lens,iris,p+Vector3.BACK*0.45,"AmethystIris").scale.z = 0.39
	for i in 40:
		var a := TAU*i/40
		var radial := Vector3(cos(a),sin(a),0)
		var start := 0.44+0.10*cos(5*a)
		for j in 4:
			var r1 := lerpf(start,0.89,j/4.0)
			var r2 := lerpf(start,0.89,(j+1)/4.0)
			hall._rib(p+radial*r1+Vector3.BACK*(0.46+0.39*sqrt(0.865-r1*r1)),
				p+radial*r2+Vector3.BACK*(0.46+0.39*sqrt(0.865-r2*r2)),0.025,amethyst if i%4 else pearl)
	hall._mesh(lens,jet,p+Vector3.BACK*0.77,"ObsidianSlit").scale = Vector3(0.26,0.92,0.15)
	_gem(p+Vector3(0.12,0.28,0.91),0.064,0.22)
	for i in range(-3,4):
		var top := p+Vector3(i*0.58,-sqrt(3.53-pow(i*0.58,2)),0)
		var end: Vector3 = top+Vector3.DOWN*(0.42+0.32*(3-abs(i)))
		hall._rib(top,end,0.037,gilt)
		_gem(end,0.09,0.46)
	hall._omni(p,Color("926cff"),3.2,11.0)


func _bell(p: Vector3) -> void:
	for side: float in SIDES:
		hall._rib(p+Vector3(0.55*side,2.8,0),p+Vector3(side*6.6,10.6,0),0.12,jet)
		hall._rib(p+Vector3(0.46*side,2.65,0),p+Vector3(side*6.45,10.7,0),0.044,gilt)
	var profile := [Vector2(2.35,-1.1),Vector2(2.38,-0.87),Vector2(1.86,-0.42),
		Vector2(1.59,0.56),Vector2(1.42,1.94),Vector2(1.04,2.43),Vector2(0.38,2.72)]
	var bronze := hall._material(Color("392242"),0.42)
	bronze.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in profile.size()-1:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i+1]
		_turn(p+Vector3.UP*(a.y+b.y)*0.5,b.x,a.x,b.y-a.y,bronze,32,true)
	for i in [0,1,2,4,5]:
		var a: Vector2 = profile[i]
		_circle(p+Vector3.UP*a.y,a.x,0.105,gilt,false)
	for i in 16:
		var a := i*TAU/16
		var d := Vector3(cos(a),0,sin(a))
		var q := p+d*1.61+Vector3.UP*0.72
		_gem(q,0.16,0.76)
		hall._rib(q+Vector3.UP*0.46,p+d*1.49+Vector3.UP*1.93,0.05,gilt)
		hall._rib(q+Vector3.DOWN*0.46,p+d*1.9+Vector3.DOWN*0.40,0.05,gilt)
	for i in 3:
		var r := 2.24-i*0.29
		_circle(p+Vector3.UP*(-1.06+0.33*i),r,0.075,gilt if i != 1 else amethyst,false)
	_turn(p+Vector3.UP*3.12,0.32,0.34,0.96,gilt)
	_turn(p+Vector3.UP*0.52,0.12,0.12,4.0,gilt)
	_gem(p+Vector3.DOWN*2.15,0.43,1.56)
	hall._omni(p+Vector3.DOWN*2.15,Color("b590ff"),3.5,10.5)


func _streamer(p: Vector3,w: float,h: float) -> void:
	# Pleated strips share a rod, with a split pointed hem.
	hall._rib(p-Vector3.RIGHT*w*0.65,p+Vector3.RIGHT*w*0.65,0.09,gilt)
	for i in 11:
		var t := (i-5)/5.0
		var length := h*(0.96-0.15*absf(t)+0.022*sin(i*4.8))
		var point := p+Vector3(t*w*0.46,-length*0.5,0.046*cos(i*PI))
		hall._box(point,Vector3(w*0.098,length,0.11),cloth)
		hall._box(point+Vector3(0,-length*0.5+0.15,0.075),Vector3(w*0.098,0.10,0.06),gilt)
		if i==0 or i==10:
			hall._box(point+Vector3.BACK*0.09,Vector3(0.047,length,0.032),gilt)
	var center := p+Vector3(0,-h*0.36,0.18)
	for side: float in SIDES:
		for y: float in SIDES:
			hall._rib(center+Vector3.UP*y*w*0.65,center+Vector3.RIGHT*side*w*0.29,0.044,gilt)
	_gem(center,w*0.074,w*0.6)
