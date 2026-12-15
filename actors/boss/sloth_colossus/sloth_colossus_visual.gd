class_name SlothColossusVisual
extends SlothRealmVisual
## World-sized stone sculpture on the existing amber rig's death contract.

const DIAL_RADIUS := 1.12
const SHUTTER_HINGE := 1.13
const REST_HAND := TAU / 60.0
const REST_HOUR := -0.49
const HEAD_HEIGHT := 4.43
const PENDULUM_HEIGHT := 2.20
var _sculpture: Node3D
var _shoulders: Node3D
var _head: Node3D
var _dial: Node3D
var _pendulum: Node3D
var _minute_hand: Node3D
var _hour_hand: Node3D
var _shutter_light: Node3D
var _extreme_aura: ExtremeCrownAura
var _extreme_active := false
var _shutters: Array[Node3D] = []
var _gears: Array[Node3D] = []
var _eye_slots: Array[MeshInstance3D] = []
var _stone: ShaderMaterial
var _joints: StandardMaterial3D
var _iron: StandardMaterial3D
var _brass: StandardMaterial3D
var _glow: StandardMaterial3D
var _amber_armor: ShaderMaterial
var _stone_cut: ArrayMesh
var _amber_cut: ArrayMesh
var _closed := 0.0
var _rise := 0.0

func _build() -> void:
	if _built:
		return
	super._build()
	model.hide()
	_outfit.hide()
	_sculpture = _pivot(self, "KneelingColossus")
	# The shared scene still scales the rig and its pooled death fragments.
	_sculpture.scale = Vector3.ONE / scale.x

	_stone = ShaderMaterial.new()
	_stone.shader = preload("res://actors/boss/sloth_colossus/colossus_stone.gdshader")
	_joints = _material(Color(0.28, 0.25, 0.20), 0.10, 0.87)
	_iron = _material(Color(0.14, 0.115, 0.086), 0.45, 0.63)
	_brass = _material(Color(0.60, 0.40, 0.13), 0.52, 0.47)
	_glow = _material(Color(0.98, 0.66, 0.10), 0.20, 0.40)
	_glow.emission_enabled = true
	_glow.emission = Color(1.0, 0.53, 0.06)
	_glow.emission_energy_multiplier = 0.38
	_amber_armor = _crystal.duplicate() as ShaderMaterial
	_amber_armor.set_shader_parameter("base_color", Color(0.97, 0.69, 0.055))
	_amber_armor.set_shader_parameter("rim_color", Color(1.0, 0.83, 0.30))
	_amber_armor.set_shader_parameter("spec_color", Color(1.0, 0.90, 0.51))
	_amber_armor.set_shader_parameter("emission_color", Color(0.95, 0.59, 0.025))
	_amber_armor.set_shader_parameter("roughness_value", 0.27)
	_amber_armor.set_shader_parameter("specular_amount", 0.68)
	_amber_armor.set_shader_parameter("emission_strength", 0.11)

	_stone_cut = _lathe(PackedVector2Array([
		Vector2(0, -0.50), Vector2(0.57, -0.50), Vector2(0.92, -0.32),
		Vector2(1.0, 0.17), Vector2(0.73, 0.50), Vector2(0, 0.50),
	]), 8)
	_amber_cut = _lathe(PackedVector2Array([
		Vector2(0, -0.50), Vector2(0.52, -0.44), Vector2(0.93, -0.22),
		Vector2(1.0, 0.07), Vector2(0.70, 0.36), Vector2(0.04, 0.50),
		Vector2(0, 0.50),
	]), 6)
	_build_body()
	_build_dial()
	_build_pendulum()
	_pose_shutters()

func _build_body() -> void:
	_piece(_sculpture, _stone_cut, _joints, Vector3(0, 1.75, 0.26), Vector3(1.12, 0.91, 0.78))
	var torso := _piece(_sculpture, _stone_cut, _stone, Vector3(0, 2.86, 0.13), Vector3(1.27, 2.32, 0.88))
	torso.rotation.x = -0.19
	for side in [-1.0, 1.0]:
		_stone_segment(Vector3(0.67 * side, 2.06, 0.30), Vector3(1.24 * side, 3.53, 0.16), 0.32, 0.57, _joints)

	_build_leg(Vector3(-0.61, 1.68, 0.37), Vector3(-0.87, 0.31, -0.08), Vector3(-0.90, 0.26, 0.81))
	_build_leg(Vector3(0.60, 1.71, 0.39), Vector3(0.91, 1.37, -1.03), Vector3(0.91, 0.26, -1.11))
	_build_arm(Vector3(-1.22, 3.52, 0.15), Vector3(-1.67, 1.80, -0.35), Vector3(-1.73, 0.31, -1.34), true)
	_build_arm(Vector3(1.23, 3.51, 0.15), Vector3(1.70, 2.23, -0.42), Vector3(1.04, 1.64, -1.13), false)

	_shoulders = _pivot(_sculpture, "RaisedShoulders")
	for side in [-1.0, 1.0]:
		var pad := _pivot(_shoulders, "Shoulder", Vector3(side * 1.27, 3.71, -0.03))
		pad.rotation = Vector3(-0.21, -0.16 * side, -0.33 * side)
		_piece(pad, _stone_cut, _stone, Vector3.ZERO, Vector3(0.78, 0.81, 0.65))
		_piece(pad, _stone_cut, _brass, Vector3(0.06 * side, 0.20, -0.20), Vector3(0.63, 0.54, 0.60))
		var pauldron := _piece(pad, _amber_cut, _amber_armor, Vector3(0.19 * side, 0.35, -0.30), Vector3(0.56, 0.54, 0.52))
		pauldron.rotation.z = -0.18 * side
		var ridge := _piece(pad, _amber_cut, _amber_armor, Vector3(0.46 * side, 0.34, -0.22), Vector3(0.24, 0.63, 0.31))
		ridge.rotation.z = -0.41 * side

	_head = _pivot(_sculpture, "StoneHead", Vector3(0, HEAD_HEIGHT, -0.59))
	_piece(_head, _stone_cut, _joints, Vector3(0, -0.14, 0.18), Vector3(0.53, 0.78, 0.46))
	_piece(_head, _stone_cut, _stone, Vector3(0, 0.09, 0), Vector3(0.45, 0.85, 0.40))
	_piece(_head, _stone_cut, _stone, Vector3(0, 0.02, -0.32), Vector3(0.095, 0.22, 0.12))
	for side in [-1.0, 1.0]:
		var eye := _box(_head, Vector3(0.16 * side, 0.12, -0.398), Vector3(0.19, 0.035, 0.030), _iron)
		eye.rotation.z = -side * 0.12
		_eye_slots.append(eye)
	_head.rotation.x = 0.22

func _build_leg(hip: Vector3, knee: Vector3, ankle: Vector3) -> void:
	_stone_segment(hip, knee, 0.55, 0.62, _stone)
	_stone_segment(knee, ankle, 0.39, 0.48, _stone)
	_piece(_sculpture, _stone_cut, _joints, knee, Vector3(0.44, 0.55, 0.48))
	_piece(_sculpture, _stone_cut, _stone, knee + Vector3(0, -0.025, -0.27), Vector3(0.45, 0.54, 0.36))
	for i in 2:
		var plate := _piece(_sculpture, _amber_cut, _amber_armor, knee + Vector3(0, 0.12 - i * 0.17, -0.56), Vector3(0.38 - i * 0.04, 0.24, 0.18))
		plate.rotation.x = -0.36
	var foot := ankle + Vector3(0, -0.03, -0.20)
	_piece(_sculpture, _stone_cut, _stone, foot, Vector3(0.39, 0.38, 0.58))
	for i in 3:
		_piece(_sculpture, _stone_cut, _stone, foot + Vector3((i - 1) * 0.215, -0.07, -0.36),
			Vector3(0.12, 0.23, 0.27))

func _build_arm(shoulder: Vector3, elbow: Vector3, wrist: Vector3, planted: bool) -> void:
	_stone_segment(shoulder, elbow, 0.42, 0.49, _stone)
	_piece(_sculpture, _stone_cut, _brass, elbow, Vector3(0.37, 0.44, 0.34))
	var bracer := _stone_segment(elbow, wrist, 0.42, 0.44, _stone)
	_piece(bracer, _stone_cut, _joints, Vector3(0, 0, -0.32), Vector3(0.39, 1.12, 0.20))
	_piece(bracer, _amber_cut, _amber_armor, Vector3(0, 0, -0.46), Vector3(0.39, 1.09, 0.17))
	var hand := _pivot(_sculpture, "StoneHand", wrist + Vector3(0, -0.12 if planted else 0.0, -0.13))
	hand.rotation = Vector3(0 if planted else -0.55, -0.17 if planted else 0.42, 0)
	_piece(hand, _stone_cut, _stone, Vector3.ZERO, Vector3(0.37, 0.32, 0.36))
	for i in 4:
		_piece(hand, _stone_cut, _stone, Vector3((i - 1.5) * 0.18, -0.07, -0.32),
			Vector3(0.092, 0.23 - absf(i - 1.5) * 0.015, 0.25))
	_piece(hand, _stone_cut, _stone, Vector3(0.34, -0.02, -0.09), Vector3(0.13, 0.23, 0.21)).rotation.y = -0.54

func _build_dial() -> void:
	var tilt := -0.12
	# Locate the visible hub around the fixed point used by physics and the beam.
	var hub := Basis(Vector3.RIGHT, tilt) * Vector3(0, 0, -0.352)
	_dial = _pivot(_sculpture, "ChestClock", SlothColossus.CLOCK_RAY_ORIGIN - hub)
	_dial.rotation.x = tilt
	_disc(_dial, 1.20, 0.46, _joints, Vector3(0, 0, 0.16))
	_disc(_dial, 1.04, 0.13, _iron, Vector3(0, 0, -0.14))
	var rim := _lathe(PackedVector2Array([
		Vector2(1.008, -0.11), Vector2(DIAL_RADIUS, -0.11), Vector2(1.19, -0.04),
		Vector2(1.19, 0.10), Vector2(1.10, 0.14), Vector2(1.008, 0.14),
	]), 24)
	_piece(_dial, rim, _brass, Vector3(0, 0, -0.19), Vector3.ONE).rotation.x = PI * 0.5
	for i in 12:
		var mark := _pivot(_dial, "Mark%d" % i)
		mark.rotation.z = -i * TAU / 12.0
		var major := i % 3 == 0
		_box(mark, Vector3(0, 0.88, -0.218), Vector3(0.096 if major else 0.052, 0.18 if major else 0.11, 0.041), _brass)
	_minute_hand = _clock_hand("MinuteHand", 0.83, 0.062, -0.256, REST_HAND)
	_hour_hand = _clock_hand("HourHand", 0.53, 0.094, -0.283, REST_HOUR)
	_disc(_dial, 0.17, 0.12, _brass, Vector3(0, 0, -0.29))
	_piece(_dial, _amber_cut, _amber_armor, Vector3(0, 0, -0.338), Vector3(0.122, 0.23, 0.075))


	_shutter_light = _pivot(_dial, "LightThroughShutters", Vector3(0, 0, -0.347))
	_box(_shutter_light, Vector3.ZERO, Vector3(2.03, 0.028, 0.016), _glow)
	_box(_shutter_light, Vector3.ZERO, Vector3(0.028, 2.03, 0.016), _glow)

	var stone_leaf := _clock_sector(PackedVector2Array([
		Vector2(0.040, -0.065), Vector2(0.93, -0.105), Vector2(1.13, -0.053),
		Vector2(1.12, 0.097), Vector2(0.040, 0.097),
	]), 0.035)
	var crystal_leaf := _crystal_inset()
	for i in 4:
		var track := _pivot(_dial, "ClockShutterTrack%d" % i)
		track.rotation.z = PI * 0.25 + i * PI * 0.5
		var shutter := _pivot(track, "CrystalCover")
		_piece(shutter, stone_leaf, _stone, Vector3.ZERO, Vector3.ONE)
		_piece(shutter, crystal_leaf, _amber_armor, Vector3.ZERO, Vector3.ONE)
		_box(shutter, Vector3(0, -0.41, 0.16), Vector3(0.13, 0.87, 0.11), _iron)
		var hinge := _disc(shutter, 0.12, 0.31, _brass, Vector3(0, 0, 0.015))
		hinge.rotation.y = PI * 0.5
		_shutters.append(shutter)

	for side in [-1.0, 1.0]:
		var cog := _pivot(_dial, "ExposedGear", Vector3(1.075 * side, -0.40, 0.042))
		_disc(cog, 0.26, 0.09, _brass, Vector3.ZERO)
		_disc(cog, 0.11, 0.12, _iron, Vector3.ZERO)
		for i in 10:
			var tooth := _pivot(cog, "GearTooth")
			tooth.rotation.z = i * TAU / 10.0
			_box(tooth, Vector3(0, 0.266, 0), Vector3(0.10, 0.10, 0.10), _brass)
		_gears.append(cog)

func _clock_hand(label: String, length: float, width: float, depth: float, angle: float) -> Node3D:
	var hand := _pivot(_dial, label, Vector3(0, 0, depth))
	var pointer := _lathe(PackedVector2Array([
		Vector2(0, -0.16), Vector2(width, -0.16), Vector2(width * 1.44, 0.12),
		Vector2(width * 0.70, length * 0.85), Vector2(0, length),
	]), 4)
	_piece(hand, pointer, _brass, Vector3.ZERO, Vector3(1.0, 1.0, 0.42))
	hand.rotation.z = angle
	return hand

func _build_pendulum() -> void:
	_pendulum = _pivot(_sculpture, "WaistPendulum", Vector3(0, PENDULUM_HEIGHT, -0.70))
	_box(_pendulum, Vector3(0, -0.47, 0), Vector3(0.19, 0.92, 0.14), _iron)
	var link := TorusMesh.new()
	link.inner_radius = 0.075
	link.outer_radius = 0.13
	link.rings = 10
	link.ring_segments = 5
	for i in 3:
		var chain := _piece(_pendulum, link, _brass, Vector3(0, -1.02 - i * 0.19, 0), Vector3(1.0, 1.0, 1.24))
		chain.rotation = Vector3(PI * 0.5, i * PI * 0.5, 0)
	_piece(_pendulum, _stone_cut, _brass, Vector3(0, -1.70, 0), Vector3(0.36, 0.63, 0.34))
	_box(_pendulum, Vector3(0, -1.65, -0.29), Vector3(0.24, 0.20, 0.05), _iron)
	_piece(_pendulum, _amber_cut, _amber_armor, Vector3(0, -1.65, -0.32), Vector3(0.10, 0.19, 0.05))

func _process(delta: float) -> void:
	if _dead or get_tree().paused:
		return
	super._process(delta)
	var boss := get_parent() as SlothColossus
	if boss.boon_stunned or boss.boon_time_scale <= 0.0:
		return
	var step := delta * boss.boon_time_scale * boss.effective_attack_scale()
	var attack := boss.active_attack
	var move_kind := attack.kind if is_instance_valid(attack) else -1
	var windup := 0.0
	var active := -1.0
	if is_instance_valid(attack):
		windup = clampf(attack.elapsed / maxf(attack.warning_time(), 0.001), 0.0, 1.0)
		if attack.phase > 0:
			active = maxf(0.0, attack.elapsed - attack.warning_time())

	var shell_goal := 1.0 if boss.hibernating else 0.0
	if move_kind == 4 and active < 0.0 and boss.warnings_enabled:
		shell_goal = smoothstep(0.0, 0.90, windup)
	_closed = move_toward(_closed, shell_goal, step * (8.0 if boss.stagger_left > 0.0 else 4.9))
	_pose_shutters()

	var rise_goal := 1.0 if boss.boss_phase >= 2 else 0.0
	if boss.hibernating or boss.stagger_left > 0.0:
		rise_goal = 0.0
	_rise = move_toward(_rise, rise_goal, step * 2.75)
	_shoulders.position.y = 0.26 * _rise
	_head.position.y = HEAD_HEIGHT + _rise * 0.32 - _closed * 0.25
	_head.rotation.x = 0.22 - _rise * 0.34 + _closed * 0.12
	for eye in _eye_slots:
		eye.material_override = _glow if _rise > 0.52 else _iron

	var tick := 0.026 * sin(_time * 2.1)
	var pendulum_angle := 0.032 * sin(_time * 1.65)
	var strike := 0.0
	if move_kind == 0:
		if active < 0.0 and boss.warnings_enabled:
			pendulum_angle = smoothstep(0.0, 0.78, windup) * (1.0 - smoothstep(0.80, 1.0, windup))
		elif active >= 0.0:
			var since_impact := active
			if boss.boss_phase >= 2:
				if active < SlothColossusAttack.WAVE_SECOND_DELAY:
					pendulum_angle = 0.54 * sin(PI * smoothstep(0.13, SlothColossusAttack.WAVE_SECOND_DELAY, active))
				else:
					since_impact -= SlothColossusAttack.WAVE_SECOND_DELAY
			strike = 1.0 - smoothstep(0.0, 0.16, since_impact)
	elif move_kind == 2 and active >= 0.0:
		var sweep_rate := SlothColossusAttack.RAY_RATE * (2.0 if boss.boss_phase >= 2 else 1.0)
		tick = sin(active * sweep_rate) * SlothColossusAttack.RAY_SWEEP
	elif move_kind == 6:
		if active < 0.0 and boss.warnings_enabled:
			pendulum_angle = smoothstep(0.0, 0.85, windup) * 0.58
			tick = -smoothstep(0.0, 1.0, windup) * 0.72
		elif active >= 0.0:
			pendulum_angle = 0.20 * (1.0 - smoothstep(0.0, 0.35, active))
			tick = -0.72 * (1.0 - smoothstep(0.0, 0.50, active))
	elif move_kind >= 0 and active < 0.0 and boss.warnings_enabled:
		tick = -floor(windup * 5.0) * 0.125

	_pendulum.rotation.x = pendulum_angle
	_pendulum.position.y = PENDULUM_HEIGHT - 0.17 * strike
	_minute_hand.rotation.z = REST_HAND + tick
	_hour_hand.rotation.z = REST_HOUR + tick * 0.12
	for i in _gears.size():
		_gears[i].rotate_z(step * (0.22 + _closed * 1.5 + _rise * 0.40) * (1 if i == 0 else -1))
	var clock_heat := maxf(_closed * 0.52, 0.65 if (move_kind == 2 or move_kind == 6) and active >= 0.0 else _rise * 0.28)
	var em_boost := 0.24 if _extreme_active else 0.0
	_amber_armor.set_shader_parameter("emission_strength", 0.12 + 0.28 * clock_heat + em_boost)
	_glow.emission_energy_multiplier = 0.38 + clock_heat * 1.1 + em_boost * 1.6


func set_extreme_mode(active: bool) -> void:
	_extreme_active = active
	if active:
		if not is_instance_valid(_extreme_aura):
			_extreme_aura = ExtremeCrownAura.new()
			_extreme_aura.name = "ExtremeCrownAura"
			_extreme_aura.position = Vector3(0.0, 4.95, -0.10)
			_extreme_aura.configure(EdictCatalog.BOSS_SLOT_ACCENTS["sloth"], 2.35, 6, 1.38, 0.72)
			var host: Node3D = _sculpture if is_instance_valid(_sculpture) else self
			host.add_child(_extreme_aura)
		_extreme_aura.visible = not _dead
	elif is_instance_valid(_extreme_aura):
		_extreme_aura.visible = false


func set_extreme_pulse(intensity: float) -> void:
	if is_instance_valid(_extreme_aura):
		_extreme_aura.set_pulse(intensity)

func _pose_shutters() -> void:
	_shutter_light.visible = _closed > 0.91
	for shutter in _shutters:
		shutter.position = Vector3(0, SHUTTER_HINGE + 0.82 * (1.0 - _closed), -0.315)
		shutter.rotation.x = -0.47 * (1.0 - _closed)

func die(point := Vector3.INF, direction := Vector3.FORWARD) -> void:
	super.die(point, direction)
	_sculpture.hide()
	if is_instance_valid(_extreme_aura):
		_extreme_aura.hide()

func _stone_segment(a: Vector3, b: Vector3, width: float, depth: float, material: Material) -> Node3D:
	var dir := (a - b).normalized()
	var joint := _pivot(_sculpture, "StoneLimb", (a + b) * 0.5)
	joint.quaternion = Quaternion(Vector3.UP, dir)
	_piece(joint, _stone_cut, material, Vector3.ZERO, Vector3(width, a.distance_to(b) + 0.25, depth))
	return joint

func _pivot(parent: Node3D, label: String, offset := Vector3.ZERO) -> Node3D:
	var joint := Node3D.new()
	joint.name = label
	joint.position = offset
	parent.add_child(joint)
	return joint

func _piece(parent: Node3D, mesh: Mesh, material: Material, offset: Vector3, dimensions: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = offset
	part.scale = dimensions
	parent.add_child(part)
	return part

func _disc(parent: Node3D, radius: float, depth: float, material: Material, offset: Vector3) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = depth
	mesh.radial_segments = 24
	var part := _piece(parent, mesh, material, offset, Vector3.ONE)
	part.rotation.x = PI * 0.5
	return part

func _lathe(profile: PackedVector2Array, sides: int) -> ArrayMesh:
	return _profile_mesh(profile, sides, 0.0, TAU, false)

func _crystal_inset() -> ArrayMesh:
	var outline := PackedVector3Array([
		Vector3(-0.02, 0.26 - SHUTTER_HINGE, -0.095),
		Vector3(-0.29, 0.47 - SHUTTER_HINGE, -0.115),
		Vector3(-0.54, 0.78 - SHUTTER_HINGE, -0.115),
		Vector3(-0.36, 0.93 - SHUTTER_HINGE, -0.11),
		Vector3(0.16, 0.99 - SHUTTER_HINGE, -0.098),
		Vector3(0.54, 0.78 - SHUTTER_HINGE, -0.105),
		Vector3(0.25, 0.49 - SHUTTER_HINGE, -0.11),
	])
	var ridge := Vector3(0.065, 0.72 - SHUTTER_HINGE, -0.255)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		for point in [a, ridge, b, a, b, b + Vector3.BACK * 0.040, a, b + Vector3.BACK * 0.040, a + Vector3.BACK * 0.040]:
			surface.add_vertex(point)
	surface.generate_normals()
	return surface.commit()

func _clock_sector(profile: PackedVector2Array, margin: float) -> ArrayMesh:
	return _profile_mesh(profile, 6, -PI * 0.25 + margin, PI * 0.5 - 2.0 * margin, true)

func _profile_mesh(profile: PackedVector2Array, sides: int, start: float, sweep: float, sector: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for i in sides:
		var a := start + sweep * float(i) / sides
		var b := start + sweep * float(i + 1) / sides
		for j in profile.size():
			var low := profile[j]
			var high := profile[(j + 1) % profile.size()]
			var p0 := _mesh_point(low, a, sector)
			var p1 := _mesh_point(low, b, sector)
			var p2 := _mesh_point(high, b, sector)
			var p3 := _mesh_point(high, a, sector)
			if not p0.is_equal_approx(p1):
				for p in [p0, p1, p2]:
					surface.add_vertex(p)
			if not p2.is_equal_approx(p3):
				for p in [p0, p2, p3]:
					surface.add_vertex(p)
	if sector:
		for i in range(1, profile.size() - 1):
			for index in [0, i, i + 1]:
				surface.add_vertex(_mesh_point(profile[index], start, true))
			for index in [0, i + 1, i]:
				surface.add_vertex(_mesh_point(profile[index], start + sweep, true))
	surface.generate_normals()
	return surface.commit()

func _mesh_point(point: Vector2, angle: float, sector: bool) -> Vector3:
	if sector:
		return Vector3(sin(angle) * point.x, cos(angle) * point.x - SHUTTER_HINGE, point.y)
	return Vector3(sin(angle) * point.x, point.y, -cos(angle) * point.x)
