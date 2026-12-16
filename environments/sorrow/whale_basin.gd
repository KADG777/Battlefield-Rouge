extends "res://environments/sorrow/flooded_court.gd"
## The front of the flooded hall is missing. Ribs project over the open water
## while the surviving rear bays carry the weight of the rockfall.
const RADII := Vector2(20.5,24.5)
const HALL_HALF_WIDTH := 15.0
const HALL_END := -46.0
const PIER_X := 12.4
const PIER_ROWS := [-28.0, -35.4, -42.8]
const RIM_COUNT := 48
const NIGHT := Color("445567")
const SHALE := Color("596779")
const MARBLE := Color("8995a7")
const FROST := Color("bdc9d2")
var _flotsam: Array[Node3D] = []
var _rest: Array[Transform3D] = []
var _level := 0.14
var _cliff_mat: ShaderMaterial


func _is_boss_court() -> bool:
	return true


func _ready() -> void:
	_init_optics_materials()
	_cliff_mat = MonumentOptics.make_sorrow_stone_material(style_preset["cliff"], false, 0.14)
	_stone_surfaces.append(_cliff_mat)
	_begin_aux_batches()
	_cascades = Node3D.new()
	add_child(_cascades)
	var st := _batch()
	_rim(st)
	_palace(st)
	_rockfall()
	_horizon(st)
	st.generate_normals()
	_install_mesh(self,"HalfPalace",st.commit(),_stone)
	_commit_aux_batches("Palace")
	_debris()

func _batch() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	return st

static func shore(i: int) -> Vector3:
	var angle := TAU*i/RIM_COUNT
	return Vector3(RADII.x*cos(angle),0,RADII.y*sin(angle))

func _rim(st: SurfaceTool) -> void:
	for i in RIM_COUNT:
		var a := shore(i)
		var b := shore(i+1)
		var mid := (a+b)*0.5
		if is_hall_opening(mid):
			continue
		var orient := Basis.looking_at(b-a)
		var inner := mid.normalized()
		var width := a.distance_to(b)
		for tier in 3:
			var pos := mid+inner*(0.78+tier*0.79)+Vector3.UP*(0.57+tier*0.87)
			_box(st,pos,Vector3(1.78,1.0,width*(1.06+tier*0.04)),NIGHT if tier==0 else SHALE,orient)
			_box(_obs_st if tier==0 else st,pos+Vector3.UP*0.52,Vector3(1.82,0.09,width*(1.06+tier*0.04)),MARBLE,orient)
			if tier == 2:
				_box(_met_st,pos+Vector3.UP*0.59,Vector3(1.86,0.05,width*(1.06+tier*0.04)),BRONZE,orient)
		if i%4==1 and (absf(mid.x)>9.0 or mid.z>0):
			var foot := mid+inner*3.25
			var h := 3.4+1.1*(i%3)
			_pillar(st,foot+Vector3.UP*2.5,h,0.60,false)
			var motif: String = style_preset.get("motif", "basilica")
			if motif == "prism" and absf(mid.x) > 13.0 and mid.z < 12.0:
				var tilt := Basis.from_euler(Vector3(0.06, atan2(inner.x, inner.z), -signf(mid.x) * 0.22))
				_prism_monolith(_acc_st, foot + Vector3.UP * 2.4 + inner * 3.8, 10.4 + float(i % 3) * 2.4, 0.92, tilt)
			elif motif == "elegy" and absf(mid.x) > 12.0 and mid.z < 12.0:
				var lean := Basis.from_euler(Vector3(0.0, atan2(inner.x, inner.z), -signf(mid.x) * 0.08))
				var ob_base := foot + Vector3.UP * 6.8 + inner * 4.2
				_box(st, ob_base, Vector3(1.85, 9.4, 1.65), NIGHT, lean)
				_box(_obs_st, ob_base - inner * 0.78, Vector3(0.32, 7.6, 0.72), BASALT, lean)
				_box(_acc_st, ob_base + Vector3.UP * 1.4, Vector3(1.98, 0.22, 1.78), BRONZE, lean)
				_box(_acc_st, ob_base + Vector3.UP * 4.9, Vector3(1.35, 0.42, 1.22), BRONZE, lean)
				if i in [25, 29, 41, 45]:
					var brazier_pos := mid + inner * 2.1 + Vector3.UP * 3.45
					_box(_acc_st, brazier_pos, Vector3(0.82, 0.36, 0.82), BRONZE)
					_box(_ember_st, brazier_pos + Vector3.UP * 0.28, Vector3(0.42, 0.34, 0.42), Color("ffd07a"))
					var bl := OmniLight3D.new()
					bl.position = brazier_pos + Vector3.UP * 0.75 - inner * 0.8
					bl.light_color = Color("ffb85c")
					bl.light_energy = 1.65
					bl.omni_range = 15.0
					bl.omni_attenuation = 1.45
					add_child(bl)
					_motif_lights.append(bl)
		if i%4==0 and mid.z>4 and absf(mid.x)>10:
			_arch(st,mid+inner*3.85+Vector3.UP*5.0,atan2(inner.x,inner.z),3.0,2.5,0.6,1.35,9)

func _pillar(st: SurfaceTool, foot: Vector3, height: float, radius: float, capital: bool) -> void:
	_box(_obs_st,foot+Vector3.UP*0.26,Vector3(radius*2.95,0.52,radius*2.95),SHALE)
	_box(_met_st,foot+Vector3.UP*0.56,Vector3(radius*2.48,0.08,radius*2.48),BRONZE)
	for i in 10:
		var a := TAU*i/10
		var b := TAU*(i+1)/10
		var low_a := foot+Vector3(cos(a)*radius,0.43,sin(a)*radius)
		var low_b := foot+Vector3(cos(b)*radius,0.43,sin(b)*radius)
		var high_a := foot+Vector3(cos(a)*radius*0.84,height,sin(a)*radius*0.84)
		var high_b := foot+Vector3(cos(b)*radius*0.84,height,sin(b)*radius*0.84)
		_quad(st,low_a,high_a,high_b,low_b,MARBLE.darkened(0.06*(i%3)))
	for h in [0.66,height*0.34,height*0.68,height-0.22]:
		_box(_met_st,foot+Vector3.UP*h,Vector3(radius*1.90,0.12,radius*1.90),SHALE)
	if capital:
		_box(st,foot+Vector3.UP*(height+0.24),Vector3(radius*2.8,0.53,radius*2.8),MARBLE)
		_box(_obs_st,foot+Vector3.UP*(height+0.56),Vector3(radius*3.18,0.16,radius*3.18),FROST)
		_box(_met_st,foot+Vector3.UP*(height+0.67),Vector3(radius*3.26,0.06,radius*3.26),BRONZE)

static func is_hall_opening(mid: Vector3) -> bool:
	return mid.z < 0 and absf(mid.x) < HALL_HALF_WIDTH

func _palace(st: SurfaceTool) -> void:
	# Both aisles, the crown of the vault and the far wall survive the same Z cut.
	# The middle stays open at water level, right up to the throne dais.
	for side: float in [-1.0, 1.0]:
		_box(st,Vector3(side*15.7,6.4,-33.0),Vector3(1.4,12.8,26.0),NIGHT)
		for row: float in PIER_ROWS:
			_pillar(st,Vector3(side*PIER_X,-0.24,row),10.45,0.78,true)
			_box(st,Vector3(side*14.1,10.86,row),Vector3(3.5,0.9,2.10),SHALE)
			if row != PIER_ROWS[2]:
				_arch(st,Vector3(side*PIER_X,7.25,row-3.7),PI*0.5,3.1,2.44,0.48,0.8,11)
		# Broken stubs in front are all that is left of the former front bays.
		_pillar(st,Vector3(side*13.6,-0.65,-20.3+side),2.2+side*0.7,0.80,false)
	_vault(st)
	_box(st,Vector3(0,8.0,HALL_END-0.65),Vector3(32,16.0,1.3),NIGHT)
	_arch(st,Vector3(0,10.6,HALL_END+0.35),0.0,6.8,7.0,0.8,0.65,19)
	_arch(_obs_st,Vector3(0,10.6,HALL_END+0.52),0.0,6.45,6.65,0.28,0.34,19)
	_arch(_met_st,Vector3(0,10.6,HALL_END+0.62),0.0,7.15,7.32,0.12,0.22,19)
	for side: float in [-1.0,1.0]:
		_pillar(st,Vector3(side*7.15,0,HALL_END+0.65),10.3,0.65,true)
		_box(st,Vector3(side*10.48,6.8,HALL_END+0.09),Vector3(3.65,8.3,0.48),SHALE)
		_arch(st,Vector3(side*10.48,10.85,HALL_END+0.37),0.0,1.83,2.1,0.32,0.55,11)
		_arch(_met_st,Vector3(side*10.48,10.85,HALL_END+0.52),0.0,1.72,1.98,0.09,0.18,11)
	# Cut stone steps disappear beneath the water before the raised seat.
	for i in 7:
		var height := 0.23+i*0.39
		_box(st,Vector3(0,height*0.5,-38.8-i*0.84),Vector3(12.8-i*0.70,height,0.90),SHALE)
		_box(_obs_st,Vector3(0,height+0.015,-38.42-i*0.84),Vector3(12.8-i*0.70,0.06,0.16),MARBLE)
		_box(_met_st,Vector3(0,height+0.048,-38.35-i*0.84),Vector3(12.8-i*0.70,0.025,0.04),BRONZE)
	_box(st,Vector3(0,2.78,-43.58),Vector3(4.4,0.55,2.8),MARBLE)
	_box(_obs_st,Vector3(0,3.07,-43.58),Vector3(4.46,0.06,2.86),BASALT)
	_box(_obs_st,Vector3(0,3.43,-43.5),Vector3(2.30,0.82,1.95),SHALE)
	_box(st,Vector3(0,5.33,-44.26),Vector3(2.25,4.18,0.40),MARBLE)
	_box(_met_st,Vector3(0,5.35,-44.02),Vector3(1.55,3.70,0.08),BRONZE)
	for side: float in [-1.0,1.0]:
		_box(st,Vector3(side*1.25,4.04,-43.6),Vector3(0.44,1.50,1.84),MARBLE)
		_box(_met_st,Vector3(side*1.25,4.82,-43.6),Vector3(0.48,0.07,1.88),BRONZE)

	# Boss apse preset centerpiece motifs
	var motif: String = style_preset.get("motif", "basilica")
	if motif == "prism":
		for side: float in [-1.0, 1.0]:
			_prism_monolith(_acc_st, Vector3(side * 16.5, 4.5, -21.5), 16.5, 1.45,
				Basis.from_euler(Vector3(0.10, side * 0.40, -side * 0.24)))
			_prism_monolith(_acc_st, Vector3(side * 13.8, 12.2, -26.5), 11.2, 1.05,
				Basis.from_euler(Vector3(-0.08, side * 0.25, -side * 0.30)))
			_prism_shard(_acc_st, Vector3(side * 7.15, 12.8, HALL_END + 1.8), 3.6, 0.55, -side * 0.18)
		_prism_shard(_acc_st, Vector3(0.0, 16.8, -28.0), 4.8, 0.65, 0.0)
	elif motif == "elegy":
		for side: float in [-1.0, 1.0]:
			# Flanking antique-gold sanctuary braziers illuminating the sunken throne steps
			for z_b in [-31.0, -38.2]:
				var bp := Vector3(side * 8.2, 2.3 if z_b < -35.0 else 1.2, z_b)
				_box(_obs_st, Vector3(bp.x, bp.y * 0.5, bp.z), Vector3(1.05, bp.y, 1.05), BASALT)
				_box(_acc_st, bp + Vector3.UP * 0.22, Vector3(1.22, 0.32, 1.22), BRONZE)
				_box(_ember_st, bp + Vector3.UP * 0.46, Vector3(0.55, 0.42, 0.55), Color("ffd07a"))
				var bl := OmniLight3D.new()
				bl.position = bp + Vector3(-side * 0.6, 1.25, 0.5)
				bl.light_color = Color("ffb85e")
				bl.light_energy = 1.85
				bl.omni_range = 16.0
				bl.omni_attenuation = 1.4
				add_child(bl)
				_motif_lights.append(bl)
			# Hanging bronze-gold sanctuary censers from the front aisle arches
			_hanging_censer(Vector3(side * PIER_X * 0.86, 8.2, -24.5), side, true)
		# Gilded mourning halo arching behind the royal throne
		_arch(_acc_st, Vector3(0.0, 5.4, -44.05), 0.0, 2.95, 2.95, 0.22, 0.20, 14)
	else:
		# S1: Stepped dark obsidian ceremonial buttress pylons & metallic rib accents framing the broken vault lip
		for side: float in [-1.0, 1.0]:
			_box(_obs_st, Vector3(side * 15.2, 6.2, -19.2), Vector3(1.9, 12.8, 2.2), BASALT)
			_box(_met_st, Vector3(side * 15.2, 12.7, -19.2), Vector3(2.05, 0.16, 2.35), BRONZE)
			_box(_met_st, Vector3(side * 14.2, 6.2, -19.2), Vector3(0.14, 11.4, 0.22), BRONZE)
	# Ragged strips of the old canopy still hang behind the seat.
	for side: float in [-1.0,1.0]:
		var cx := side*5.1
		_box(st,Vector3(cx,10.65,-45.2),Vector3(2.2,0.16,0.24),MARBLE)
		for strip in 8:
			var x := cx-0.88+strip*0.22
			var y0 := 5.0+0.55*sin(strip*1.73+side)+0.35*cos(strip*2.1)
			var fold := -45.14+0.13*cos(strip*1.46)
			_quad(st,Vector3(x,y0,fold),Vector3(x+0.21,y0+0.25,fold-0.06),Vector3(x+0.21,10.6,fold-0.08),Vector3(x,10.6,fold),Color("405662"))
		for i in 3:
			var x := side*(8.6+i*1.4)
			_box(st,Vector3(x,0.29,-40.3+0.55*i),Vector3(1.3,0.60,1.78),SHALE,
				Basis.from_euler(Vector3(-0.22,i*0.86,side*0.17)))
	_backlight(st)

func _vault(st: SurfaceTool) -> void:
	# Four receding ribs expose the depth. A broken lip hangs forward over the pool.
	var parts := 26
	for i in parts:
		var a := PI*float(i)/parts
		var b := PI*float(i+1)/parts
		var near_a := Vector3(cos(a)*16.8,11.3+sin(a)*9.8,-19.0+1.24*sin(3.0*a)+0.84*cos(9.0*a))
		var near_b := Vector3(cos(b)*16.8,11.3+sin(b)*9.8,-19.0+1.24*sin(3.0*b)+0.84*cos(9.0*b))
		var far_a := Vector3(near_a.x,near_a.y,-47.3)
		var far_b := Vector3(near_b.x,near_b.y,-47.3)
		var skin_a := Vector3(cos(a)*0.95,sin(a)*0.95,0)
		var skin_b := Vector3(cos(b)*0.95,sin(b)*0.95,0)
		# Close the gable to the crown; the backlit lancet is the light in the apse.
		if far_a.y>15.8 and far_b.y>15.8:
			_quad(st,far_a,far_b,Vector3(far_b.x,15.8,-47.3),Vector3(far_a.x,15.8,-47.3),NIGHT)
		_quad(st,near_a,near_b,far_b,far_a,SHALE.darkened(0.22))
		_quad(st,far_a+skin_a,far_b+skin_b,near_b+skin_b,near_a+skin_a,NIGHT)
		_quad(st,near_a+skin_a,near_b+skin_b,near_b,near_a,MARBLE.darkened(0.12*(i%3)))
	for z: float in [-23.8,-30.5,-37.2,-44.0]:
		_arch(st,Vector3(0,11.05,z),0,16.2,9.54,0.72,1.02,23)
		_arch(_met_st,Vector3(0,11.05,z),0,15.88,9.24,0.14,0.26,23)
		_box(_obs_st,Vector3(0,20.68,z),Vector3(1.15,0.95,1.25),BASALT)

func _backlight(st: SurfaceTool) -> void:
	# A recessed cathedral lancet silhouettes the empty seat through the rain-dark aisles.
	var glass := _batch()
	var origin := Vector3(0,7.7,HALL_END+0.23)
	for i in 10:
		var x0 := -3.15+0.63*i
		var x1 := x0+0.61
		var top0 := 8.0-0.43*x0*x0
		var top1 := 8.0-0.43*x1*x1
		_quad(glass,origin+Vector3(x0,0,0),origin+Vector3(x1,0,0),origin+Vector3(x1,top1,0),origin+Vector3(x0,top0,0),FROST)
	glass.generate_normals()
	var win := _install_mesh(self,"DrownedWindow",glass.commit(),_lancet_mat)
	win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for x: float in [-2.40,-1.24,0.0,1.24,2.40]:
		var h := 8.0-0.43*x*x
		_box(_obs_st,origin+Vector3(x,h*0.5,0.115),Vector3(0.16,h,0.22),NIGHT)
		_box(_met_st,origin+Vector3(x,h*0.5,0.24),Vector3(0.05,h,0.05),BRONZE)
	for h: float in [1.8,4.4]:
		_box(_obs_st,origin+Vector3(0,h,0.14),Vector3(6.15,0.14,0.22),NIGHT)
		_box(_met_st,origin+Vector3(0,h,0.26),Vector3(6.15,0.04,0.05),BRONZE)

func _rockfall() -> void:
	# Build irregular bedding planes, wedges and sheared undersides, separate from cut masonry.
	var stone := _batch()
	for side: float in [-1.0,1.0]:
		for i in 15:
			var t := float(i%5)
			var tier := floori(i/5.0)
			var center := Vector3(side*(19.0+tier*0.54+sin(i*2.3+side)*2.1),2.1+tier*4.3+t*0.46+1.2*sin(i+side),-20.7-t*6.0+2.4*cos(i+side)+tier*0.68)
			_boulder(stone,center,Vector3(5.6+tier*0.58,3.9+t*0.26,5.6),i*1.37+side,side*(0.10+tier*0.08))
		# Splinters bridge the big strata where the broken masonry enters the cliff.
		for i in 19:
			var f := i/18.0
			var loc := Vector3(side*(16.7+1.5*cos(i*3.2+side)),1.1+f*13.7,-18.0-3.3*sin(i*4.1+side)-f*1.8)
			_boulder(stone,loc,Vector3(1.0+0.8*f,0.64+0.9*f,1.35),i*1.24,side*0.5)
		# Heavy tilted rock shelves bear on the vault at each exposed shoulder.
		for i in 4:
			_boulder(stone,Vector3(side*(15.1-0.9*i),15.0+1.3*i,-24.0-5.4*i),
				Vector3(5.2,2.9,6.9),i*1.79+side,side*0.30)
	stone.generate_normals()
	_install_mesh(self,"Rockfall",stone.commit(),_cliff_mat)

func _boulder(st: SurfaceTool, center: Vector3, extent: Vector3, seed_angle: float, tilt: float) -> void:
	var rings: Array[PackedVector3Array] = []
	var rot := Basis.from_euler(Vector3(0.09*sin(seed_angle),seed_angle,tilt))
	for tier in 4:
		var ring := PackedVector3Array()
		for j in 8:
			var a := TAU*j/8.0+0.09*sin(j*3.3+seed_angle)
			var r: float = (0.85+0.15*sin(j*4.3+seed_angle))*[0.55,1.0,0.91,0.53][tier]
			var pos := Vector3(cos(a)*r,[-0.84,-0.52,0.43,0.77][tier]+0.08*sin(j*3.1+seed_angle),sin(a)*r)
			ring.append(center+rot*(pos*extent))
		rings.append(ring)
	for j in 8:
		var k := (j+1)%8
		for tier in 3:
			var tint := Color("333e4c").lerp(Color("657283"),0.15*tier+0.14*(1+sin(j+seed_angle)))
			# Outward-facing CCW winding so cull_back renders solid wet volcanic strata
			_quad(st,rings[tier][j],rings[tier][k],rings[tier+1][k],rings[tier+1][j],tint)
		st.set_color(SHALE.srgb_to_linear())
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(rings[3][j])
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(rings[3][k])
		st.set_uv(Vector2(0.5, 1.0))
		st.add_vertex(center+rot*(Vector3.UP*extent.y*0.90))

func _horizon(st: SurfaceTool) -> void:
	for side: float in [-1.,1.]:
		for i in 7:
			var height := 6.8+3.2*sin(i*1.3+side)+i*1.0
			var orient := Basis.from_euler(Vector3(0.08,i*0.41,side*0.19))
			_box(st,Vector3(side*(29.5+i*2.3),height*0.34-3.8,15-i*9),
				Vector3(9.6,height,12.5),NIGHT,orient)
		for i in 3:
			var foot := Vector3(side*(27+i*8),-2,-53-i*8)
			_pillar(st,foot,12.0+4.3*sin(i+side),1.6,false)

func _debris() -> void:
	# Partly submerged stone and tile are small, visual driftwood along the shore.
	var sites := [Vector3(-14,0,8),Vector3(13,0,-9),Vector3(-11,0,-15),
		Vector3(15,0,4),Vector3(7,0,-19),Vector3(-15,0,-2),Vector3(11,0,13),Vector3(-10,0,15),
		Vector3(-9,0,-25),Vector3(9.5,0,-30),Vector3(-7.8,0,-36.5),Vector3(5.1,0,-26.5)]
	for i in sites.size():
		var root := Node3D.new()
		_cascades.add_child(root)
		root.position = sites[i]
		root.rotation.y = i*1.77
		var debris := _batch()
		if i%3==0:
			var orient := Basis.from_euler(Vector3(0.17,0.04,1.42))
			# Three adjoining fluted column drums, sharing a broken shaft axis.
			for drum in 3:
				for j in 10:
					var a := TAU*j/10
					var b := TAU*(j+1)/10
					var axis := Vector3.UP*(drum-1)*0.94
					var ra := Vector3(cos(a),0,sin(a))*0.48
					var rb := Vector3(cos(b),0,sin(b))*0.48
					_quad(debris,orient*(axis+ra-Vector3.UP*0.45),orient*(axis+ra+Vector3.UP*0.45),
						orient*(axis+rb+Vector3.UP*0.45),orient*(axis+rb-Vector3.UP*0.45),MARBLE)
				_box(debris,orient*(Vector3.UP*(drum-1)*0.94),Vector3(0.78,0.89,0.78),SHALE,orient)
		elif i%4==1:
			# Fallen tracery: three lobes of a broken rose window at water level.
			for petal in 3:
				var heading := TAU*petal/5.0
				var d := Vector3(cos(heading),0,sin(heading))
				var across := Vector3(-d.z,0,d.x)
				for j in 9:
					var a := TAU*j/10
					var b := TAU*(j+1)/10
					var a0 := d*(0.64+cos(a)*0.63)+across*(sin(a)*0.30)
					var a1 := d*(0.64+cos(b)*0.63)+across*(sin(b)*0.30)
					_box(debris,(a0+a1)*0.5,Vector3(0.13,0.20,a0.distance_to(a1)+0.04),MARBLE,Basis.looking_at(a1-a0))
		elif i%4==2:
			# A capsized ceremonial brazier with an open, concave bowl and a bent rim.
			var lean := Basis.from_euler(Vector3(0.35,0.19,-0.22))
			for j in 15:
				var a := TAU*j/16
				var b := TAU*(j+1)/16
				var d0 := Vector3(cos(a),0,sin(a))
				var d1 := Vector3(cos(b),0,sin(b))
				var inner0 := lean*(d0*0.27-Vector3.UP*0.12)
				var inner1 := lean*(d1*0.27-Vector3.UP*0.12)
				var outer0 := lean*(d0*0.94+Vector3.UP*0.30)
				var outer1 := lean*(d1*0.94+Vector3.UP*0.30)
				_quad(debris,inner0,inner1,outer1,outer0,BRONZE)
				_quad(debris,outer0,outer1,outer1+d1*0.067,outer0+d0*0.067,FROST)
			_box(debris,Vector3.DOWN*0.14,Vector3(0.62,0.17,0.62),SHALE,lean)
		else:
			for tile in 3:
				var pivot := Vector3(tile*0.67-0.7,0.02*tile,0.3*sin(i+tile))
				_box(debris,pivot,Vector3(1.12,0.21,0.81+0.22*tile),MARBLE,Basis(Vector3.UP,0.29*tile))
				_box(debris,pivot+Vector3.UP*0.116,Vector3(0.72,0.027,0.061),FROST,Basis(Vector3.UP,0.29*tile))
		debris.generate_normals()
		_install_mesh(root,"Stone",debris.commit(),_stone)
		_flotsam.append(root)
		_rest.append(root.transform)

# Make each refuge's contact surfaces from the same vertices as the visible stone.
# Coordinates below are relative to the waterbed; the original four anchors still
# determine the low/high refuge tiers used by the fight.
func _dress_platforms(platforms: Array[StaticBody3D], _finish: Material) -> void:
	for i in platforms.size():
		var deck := platforms[i]
		deck.name = ["FallenShaft","FanStairs","OverturnedCapital","MosaicMedallion"][i]
		deck.get_child(1).free()
		deck.get_child(0).free()
		var st := _batch()
		match i:
			0: _fallen_shaft(st,deck)
			1: _fan_stairs(st,deck)
			2: _fallen_capital(st,deck)
			3: _mosaic(st,deck)
		if i>=2:
			# A low piece of the same ruin forms a reachable foothold: the
			# standard jump clears 0.93 m, while the high refuges reach 1.2 m.
			var step := PackedVector2Array([Vector2(-1.20,1.20),Vector2(0.77,1.10),Vector2(1.03,2.12),Vector2(0.53,2.68),Vector2(-0.94,2.57)])
			_prism(st,deck,step,-0.09,0.49 if i==2 else 0.54,SHALE)
		st.generate_normals()
		var sculpture := _install_mesh(deck,"BrokenStone",st.commit(),_stone)
		sculpture.position.y = -deck.position.y
		var blocker := NavigationObstacle3D.new()
		blocker.name = "RefugeNavBlocker"
		blocker.avoidance_enabled = false
		blocker.affect_navigation_mesh = true
		blocker.carve_navigation_mesh = false
		blocker.height = 2.6
		blocker.position = Vector3(0.0, -deck.position.y - 0.1, 0.0)
		blocker.vertices = PackedVector3Array([
			Vector3(-2.3, 0.0, -2.3),
			Vector3(2.3, 0.0, -2.3),
			Vector3(2.3, 0.0, 2.3),
			Vector3(-2.3, 0.0, 2.3),
		])
		deck.add_child(blocker)

func _face_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var col := tint.srgb_to_linear()
	for p in [a, b, c]:
		st.set_color(col)
		st.set_uv(Vector2(p.x * 0.25, p.z * 0.25))
		st.add_vertex(p)

func _solid_piece(deck: StaticBody3D, corners: PackedVector3Array) -> void:
	var shape := ConvexPolygonShape3D.new()
	shape.points = corners
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = -deck.position.y
	deck.add_child(collider)

func _prism(st: SurfaceTool, deck: StaticBody3D, outline: PackedVector2Array, bottom: float, top: float, tint: Color) -> void:
	# All outlines are convex, ordered counterclockwise in X/Z.
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	for point in outline:
		lower.append(Vector3(point.x,bottom,point.y))
		upper.append(Vector3(point.x,top,point.y))
	for i in outline.size():
		var j := (i+1)%outline.size()
		_quad(st,lower[i],upper[i],upper[j],lower[j],tint.darkened(0.23))
		if i>0 and i+1<outline.size():
			_face_tri(st,upper[0],upper[i],upper[j],tint)
	var hull := lower.duplicate()
	hull.append_array(upper)
	_solid_piece(deck,hull)

func _fallen_shaft(st: SurfaceTool, deck: StaticBody3D) -> void:
	# The shaft leans up out of the water. One broad worn flute is uppermost.
	var tilt := Basis(Vector3.UP,-0.40)*Basis(Vector3.BACK,0.092)
	var cuts := [-2.34,-1.77,-0.39,0.77,1.91,2.10]
	for i in cuts.size()-1:
		var a: float = cuts[i]+0.012
		var b: float = cuts[i+1]-0.012
		var radius: float = [1.55,1.33,1.27,1.20,1.28][i]
		var near := PackedVector3Array()
		var far := PackedVector3Array()
		for j in 22:
			var step := floori(j*0.5)
			var angle := TAU*(step+0.50+0.72*(j%2))/11.0
			var flute := 1.0 if j%2==0 else 0.94
			var y := cos(angle)*0.78*flute
			var z := sin(angle)*radius*flute
			var jag := 0.13*sin(j*2.34) if i==cuts.size()-2 else 0.0
			near.append(Vector3.DOWN*0.11+tilt*Vector3(a,y,z))
			far.append(Vector3.DOWN*0.11+tilt*Vector3(b+jag,y,z))
		var cap := Vector3.DOWN*0.11+tilt*Vector3(b,0,0)
		var foot := Vector3.DOWN*0.11+tilt*Vector3(a,0,0)
		for j in near.size():
			var next := (j+1)%near.size()
			_quad(st,near[j],near[next],far[next],far[j],MARBLE.darkened(0.10*(j%2)+0.04*(i%2)))
			_face_tri(st,cap,far[j],far[next],SHALE)
			_face_tri(st,foot,near[next],near[j],SHALE)
		var hull := near.duplicate()
		hull.append_array(far)
		_solid_piece(deck,hull)

func _fan_stairs(st: SurfaceTool, deck: StaticBody3D) -> void:
	# A surviving arc of the palace stair. A missing end stone exposes the risers.
	var pivot := Vector2(-0.75,1.75)
	for tier in 2:
		var inner := 0.50+tier*1.33
		var outer := inner+1.31
		for tile in 7-tier:
			var a := -1.62+tile*0.285
			var b := a+0.278
			var d0 := Vector2(cos(a),sin(a))
			var d1 := Vector2(cos(b),sin(b))
			var face := PackedVector2Array([pivot+d0*inner,pivot+d0*outer,pivot+d1*outer,pivot+d1*inner])
			_prism(st,deck,face,-0.16,0.37+tier*0.26,MARBLE.darkened(0.055*(tile%3)))
			var edge := PackedVector2Array([pivot+d0*(outer-0.12),pivot+d0*(outer-0.045),pivot+d1*(outer-0.045),pivot+d1*(outer-0.12)])
			# Fine limestone nosings on the upper surface.
			var h := 0.379+tier*0.26
			_quad(st,Vector3(edge[0].x,h,edge[0].y),Vector3(edge[1].x,h,edge[1].y),
				Vector3(edge[2].x,h,edge[2].y),Vector3(edge[3].x,h,edge[3].y),FROST)

func _fallen_capital(st: SurfaceTool, deck: StaticBody3D) -> void:
	# An overturned, chipped Ionic capital, with raised volutes on two sides.
	for tier in 4:
		var ring := PackedVector2Array()
		var radius: float = [1.34,1.89,1.98,1.69][tier]
		for j in 10:
			var angle := TAU*j/10.0+0.18
			var cut := 0.72 if j==3 else 1.0
			ring.append(Vector2(cos(angle),sin(angle))*radius*cut)
		_prism(st,deck,ring,[-0.12,0.45,0.72,0.93][tier],[0.46,0.73,0.94,1.20][tier],MARBLE if tier%2 else SHALE)
	for side: float in [-1.0,1.0]:
		for i in 14:
			var angle := i*0.46
			var r := 0.45-0.018*i
			var p := Vector3(side*(1.24+r*cos(angle)),0.70+r*sin(angle),1.26)
			_box(st,p,Vector3(0.22,0.16,0.25),FROST,Basis(Vector3.BACK,side*angle))

func _mosaic(st: SurfaceTool, deck: StaticBody3D) -> void:
	# Three broken tessellated wedges of the same round floor medallion.
	var corners := PackedVector2Array([Vector2(-2.08,-0.84),Vector2(-1.14,-1.90),Vector2(1.17,-1.71),Vector2(2.02,-0.58),Vector2(1.64,1.17),Vector2(0.39,1.91),Vector2(-1.68,1.37)])
	var hub := Vector2(-0.56,-0.37)
	var seams := [0,2,4,7]
	for shard in 3:
		var offset: Vector2 = [Vector2(-0.08,-0.10),Vector2(0.18,-0.04),Vector2(-0.07,0.13)][shard]
		var height: float = [1.16,1.22,1.08][shard]
		var shape := PackedVector2Array([hub+offset])
		for j in range(seams[shard],seams[shard+1]+1):
			shape.append(corners[j%corners.size()]+offset)
		_prism(st,deck,shape,-0.13,height,MARBLE.darkened(shard*0.06))
		var center := Vector3(hub.x+offset.x,height+0.013,hub.y+offset.y)
		for j in range(seams[shard],seams[shard+1]):
			var a := (corners[j]-hub).angle()
			var b := (corners[(j+1)%corners.size()]-hub).angle()
			var sweep := fposmod(b-a,TAU)
			for step in 4:
				var t0 := a+sweep*step/4.0+0.01
				var t1 := a+sweep*(step+1)/4.0-0.01
				var d0 := Vector3(cos(t0),0,sin(t0))
				var d1 := Vector3(cos(t1),0,sin(t1))
				_quad(st,center+d0*0.98,center+d0*1.12,center+d1*1.12,center+d1*0.98,SHALE)
			var mid := a+sweep*0.5
			_face_tri(st,center,center+Vector3(cos(mid-0.22),0,sin(mid-0.22))*0.60,
				center+Vector3(cos(mid),0,sin(mid))*0.87,Color("718c91"))

func set_water_height(value: float) -> void:
	_level = value
	super.set_water_height(value)

func set_clock(seconds: float) -> void:
	for i in _flotsam.size():
		var rest := _rest[i]
		rest.origin += Vector3(0.14*sin(seconds*0.32+i),_level+0.048*sin(seconds*0.87+i),0.08*cos(seconds*0.43+i))
		rest.basis *= Basis(Vector3.FORWARD,0.055*sin(seconds*0.70+i))
		_flotsam[i].transform = rest


func set_deprivation(active: bool) -> void:
	super.set_deprivation(active)
	_cascades.show()
	if active:
		for i in _flotsam.size():
			_flotsam[i].transform = _rest[i]
