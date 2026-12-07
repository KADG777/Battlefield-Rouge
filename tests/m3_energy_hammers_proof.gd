extends Node3D
## Visual proof generator for M3-3 Energy Hammers (1280x720 real renderer):
## 1) m3_3_1_laser_tri_prism_scorch.png — Prism Laser H1 Tri-Prism 2-way fork refraction
##    + H4 Scorch Trail hexagonal obsidian-prism ground strips.
## 2) m3_3_2_laser_mirror_bounce_pulse.png — Prism Laser H2 Pulse Cannon + H5 Mirror Bounce
##    super-wide faceted mega-beam reflecting off an obsidian monolith into corner enemies.
## 3) m3_3_3_gatling_critical_melt.png — Obsidian Gatling H2 Critical Melt 12m molten cone
##    with obsidian-gold emitter collar, crystal veins & ember shards penetrating enemies.
## 4) m3_3_4_gatling_mines_vent_blast.png — Obsidian Gatling H4 Crystal Casing Minefield
##    + H3 Vent Blast high-explosive obsidian-gold shockwave dome.

const GATLING_RES := preload("res://weapons/gatling/gatling.tres")
const LASER_RES := preload("res://weapons/laser/laser.tres")
const ENEMY_SCENE := preload("res://actors/enemy/enemy.tscn")

var _out_dir := ""
var _saved := 0
var _stage: Node3D
var _view_cam: Camera3D
var _caption_title: Label
var _caption_sub: Label


func _ready() -> void:
	seed(20261207)
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("user://m3_energy_hammers_proof")
	DirAccess.make_dir_recursive_absolute(_out_dir)

	get_viewport().size = Vector2i(1280, 720)
	_build_environment_and_overlay()

	await _shot_1_laser_tri_prism_and_scorch()
	await _shot_2_laser_mirror_bounce_pulse()
	await _shot_3_gatling_critical_melt()
	await _shot_4_gatling_mines_and_vent_blast()

	print("M3-3 PROOF SAVED %d PNGs to %s" % [_saved, _out_dir])
	get_tree().quit(0 if _saved == 4 else 1)


func _build_environment_and_overlay() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.038, 0.042, 0.062)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.18, 0.21, 0.28)
	env.ambient_light_energy = 0.85
	env.glow_enabled = true
	env.glow_intensity = 0.42
	env.glow_bloom = 0.08
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-42.0, -28.0, 0.0)
	key_light.light_color = Color(0.92, 0.90, 0.96)
	key_light.light_energy = 1.45
	key_light.shadow_enabled = true
	add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-22.0, 145.0, 0.0)
	rim_light.light_color = Color(0.45, 0.72, 1.0)
	rim_light.light_energy = 0.65
	add_child(rim_light)

	_view_cam = Camera3D.new()
	_view_cam.fov = 56.0
	_view_cam.current = true
	add_child(_view_cam)

	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(24, 22)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.045, 0.07, 0.84)
	sb.border_color = Color(0.82, 0.66, 0.34, 0.92)
	sb.border_width_left = 3
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.content_margin_left = 16
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(panel)

	var vbox := VBoxContainer.new()
	panel.add_child(vbox)
	_caption_title = Label.new()
	_caption_title.add_theme_font_size_override("font_size", 22)
	_caption_title.add_theme_color_override("font_color", Color(0.96, 0.88, 0.68))
	vbox.add_child(_caption_title)
	_caption_sub = Label.new()
	_caption_sub.add_theme_font_size_override("font_size", 14)
	_caption_sub.add_theme_color_override("font_color", Color(0.74, 0.82, 0.92))
	vbox.add_child(_caption_sub)


func _reset_stage(title: String, subtitle: String) -> Node3D:
	for child in get_children():
		if child is CrystalCasingMine or child is PrismScorchTrail \
				or child is EnergyHammerVfx.PulseCannonMegaBeam \
				or child is EnergyHammerVfx.VentBlastShockwave \
				or child is EnergyHammerVfx.HeavyLanceStreak \
				or child is EnergyHammerVfx.PrismImplosionBurst \
				or child is CrystalImpact:
			child.queue_free()
	if is_instance_valid(_stage):
		_stage.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame

	_stage = Node3D.new()
	_stage.name = "Stage"
	add_child(_stage)
	_build_obsidian_arena(_stage)
	_caption_title.text = title
	_caption_sub.text = subtitle
	return _stage


func _build_obsidian_arena(parent: Node3D) -> void:
	# Dark obsidian stone floor
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = CollisionLayers.WORLD
	var floor_col := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(50.0, 1.0, 50.0)
	floor_col.shape = floor_box
	floor_body.add_child(floor_col)
	var floor_mi := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(50.0, 1.0, 50.0)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.065, 0.072, 0.095)
	fmat.metallic = 0.35
	fmat.roughness = 0.52
	fm.material = fmat
	floor_mi.mesh = fm
	floor_body.add_child(floor_mi)
	floor_body.position = Vector3(0.0, -0.5, -8.0)
	parent.add_child(floor_body)

	# Subtle brushed-gold floor inlay trim strips for spatial depth
	var trim_mat := EnergyHammerVfx._make_gold_mat(0.28)
	for x in [-6.0, 0.0, 6.0]:
		var strip := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.05, 0.015, 24.0)
		sm.material = trim_mat
		strip.mesh = sm
		strip.position = Vector3(x, 0.008, -8.0)
		parent.add_child(strip)

	# Background obsidian sanctuary pillars
	var pillar_mat := EnergyHammerVfx._make_obsidian_mat(Color(0.18, 0.24, 0.38), 0.25)
	for px in [-11.0, -6.5, 6.5, 11.0]:
		var pillar := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.55
		pm.bottom_radius = 0.72
		pm.height = 9.0
		pm.radial_segments = 6
		pm.material = pillar_mat
		pillar.mesh = pm
		pillar.position = Vector3(px, 4.5, -18.0)
		parent.add_child(pillar)


func _spawn_wall(parent: Node3D, pos: Vector3, size: Vector3, rot_y_deg := 0.0, mirror_finish := false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = CollisionLayers.WORLD
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	if mirror_finish:
		mat.albedo_color = Color(0.04, 0.055, 0.085)
		mat.metallic = 0.94
		mat.roughness = 0.06
		mat.emission_enabled = true
		mat.emission = Color(0.14, 0.36, 0.56)
		mat.emission_energy_multiplier = 0.14
	else:
		mat.albedo_color = Color(0.07, 0.075, 0.10)
		mat.metallic = 0.45
		mat.roughness = 0.42
	bm.material = mat
	mi.mesh = bm
	body.add_child(mi)

	if mirror_finish:
		# Brushed-gold crystal frame around obsidian mirror monolith
		var frame := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = size + Vector3(0.16, 0.16, -0.06)
		fm.material = EnergyHammerVfx._make_gold_mat(0.65)
		frame.mesh = fm
		body.add_child(frame)

	parent.add_child(body)
	body.global_position = pos
	body.rotation_degrees.y = rot_y_deg
	return body


func _spawn_enemy(parent: Node3D, pos: Vector3, face_pos: Vector3) -> Enemy:
	var dummy := CharacterBody3D.new()
	parent.add_child(dummy)
	dummy.global_position = face_pos
	var e := ENEMY_SCENE.instantiate() as Enemy
	parent.add_child(e)
	e.global_position = pos
	e.setup(dummy, [])
	e.set_physics_process(false)
	e.look_at(Vector3(face_pos.x, pos.y, face_pos.z), Vector3.UP)
	if e.health != null:
		e.health.max_health = 5000.0
		e.health.health = 5000.0
	return e


func _make_aim_camera(parent: Node3D, pos: Vector3, target: Vector3) -> Camera3D:
	var cam := Camera3D.new()
	cam.current = false
	parent.add_child(cam)
	cam.global_position = pos
	cam.look_at(target, Vector3.UP)
	return cam


func _make_showcase_weapon(parent: Node3D, aim_cam: Camera3D, res: WeaponData, hammers: Array[String]) -> Weapon:
	var w := Weapon.new()
	w.data = res.duplicate() as WeaponData
	w.data.hip_spread = 0.0
	w.data.spread_per_shot = 0.0
	w.camera = aim_cam
	aim_cam.add_child(w)
	w.set_process(false)
	w.set_active_hammers(hammers)
	return w


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame
	for _i in 3:
		await get_tree().process_frame


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _out_dir.path_join(filename)
	if img.save_png(path) == OK:
		_saved += 1
		print("SAVED %s (%dx%d)" % [path, img.get_width(), img.get_height()])


func _shot_1_laser_tri_prism_and_scorch() -> void:
	var st := await _reset_stage(
		"M3-3 棱镜光束枪 · H1 三棱链射 + H4 灼痕光轨",
		"主光束命中目标折射 2 路棱镜分叉光束（55%伤，严格1跳）+ 地面高温棱晶灼痕带（45% DPS + 25% 减速）"
	)
	var aim_cam := _make_aim_camera(st, Vector3(0.0, 1.55, 0.0), Vector3(0.0, 1.35, -8.5))
	var w := _make_showcase_weapon(st, aim_cam, LASER_RES, ["laser_tri_prism", "laser_scorch_trail"])
	_spawn_enemy(st, Vector3(0.0, 0.0, -8.5), Vector3(0.0, 0.0, 0.0))
	_spawn_enemy(st, Vector3(-4.2, 0.0, -9.8), Vector3(0.0, 0.0, 0.0))
	_spawn_enemy(st, Vector3(4.5, 0.0, -9.5), Vector3(0.0, 0.0, 0.0))

	# Place a curved ribbon of real PrismScorchTrail ground strips sweeping into the target zone.
	var scorch_pts := [
		Vector3(-2.6, 0.0, -5.2),
		Vector3(-1.3, 0.0, -6.4),
		Vector3(0.0, 0.0, -7.4),
		Vector3(1.6, 0.0, -8.2),
		Vector3(3.1, 0.0, -8.8),
	]
	for pt in scorch_pts:
		var trail := PrismScorchTrail.new()
		st.add_child(trail)
		trail.setup(pt, Vector3.UP, null, LASER_RES.beam_dps * 0.45, 3.0, Callable(), w.get_energy_hammers())
		trail.set_physics_process(false)

	await _frames(3)
	w.beam_heat = 0.85
	w.set_trigger_held(true)
	w._process(0.1)

	_view_cam.global_position = Vector3(-5.8, 4.6, 1.8)
	_view_cam.look_at(Vector3(0.4, 1.2, -8.5), Vector3.UP)
	await _frames(2)
	await _save_shot("m3_3_1_laser_tri_prism_scorch.png")


func _shot_2_laser_mirror_bounce_pulse() -> void:
	var st := await _reset_stage(
		"M3-3 棱镜光束枪 · H2 脉冲狙击炮 + H5 镜面折返",
		"0.8s 蓄能贯穿超宽棱镜巨束命中 45° 黑曜镜面石柱精确反射 1 次（反射段 +45% 贯穿爆发）"
	)
	_spawn_wall(st, Vector3(0.0, 2.2, -8.5), Vector3(5.2, 4.4, 0.45), 45.0, true)
	_spawn_enemy(st, Vector3(4.5, 0.0, -8.5), Vector3(0.0, 0.0, -8.5))
	_spawn_enemy(st, Vector3(8.5, 0.0, -8.5), Vector3(0.0, 0.0, -8.5))
	var aim_cam := _make_aim_camera(st, Vector3(0.0, 1.6, 0.0), Vector3(0.0, 1.6, -8.5))
	var w := _make_showcase_weapon(st, aim_cam, LASER_RES, ["laser_pulse_cannon", "laser_mirror_bounce"])
	await _frames(3)

	# Full 0.8s charge fires mega-beam + exact 1 mirror reflection into corner enemies.
	w.set_trigger_held(true)
	w._process(0.4)
	w._process(0.41)

	_view_cam.global_position = Vector3(-4.8, 5.2, 1.6)
	_view_cam.look_at(Vector3(2.8, 1.5, -8.2), Vector3.UP)
	await _frames(1)
	await _save_shot("m3_3_2_laser_mirror_bounce_pulse.png")


func _shot_3_gatling_critical_melt() -> void:
	var st := await _reset_stage(
		"M3-3 黑曜加特林 · H2 临界过热喷射（热量 ≥75%）",
		"告别过热锁死：红温态喷出 12m 锥形穿透熔流（×1.4 伤害），黑曜暗金晶环 + 内部晶体熔脉"
	)
	var aim_cam := _make_aim_camera(st, Vector3(0.0, 1.55, 0.0), Vector3(0.0, 1.35, -10.0))
	var w := _make_showcase_weapon(st, aim_cam, GATLING_RES, ["gatling_critical_melt"])
	_spawn_enemy(st, Vector3(-0.9, 0.0, -5.8), Vector3(0.0, 0.0, 0.0))
	_spawn_enemy(st, Vector3(0.7, 0.0, -8.2), Vector3(0.0, 0.0, 0.0))
	_spawn_enemy(st, Vector3(-0.3, 0.0, -10.4), Vector3(0.0, 0.0, 0.0))
	await _frames(3)

	w.spin_progress = 1.0
	w.overheat_heat = 0.92
	w.try_fire()

	_view_cam.global_position = Vector3(5.2, 3.4, 1.4)
	_view_cam.look_at(Vector3(0.0, 1.3, -6.5), Vector3.UP)
	await _frames(1)
	await _save_shot("m3_3_3_gatling_critical_melt.png")


func _shot_4_gatling_mines_and_vent_blast() -> void:
	var st := await _reset_stage(
		"M3-3 黑曜加特林 · H4 弹壳地雷阵 + H3 泄压震爆",
		"高温黑曜晶壳地雷阵（触敌 55 范围伤）+ 右键泄压冲击波（瞬间清槽最高 280 伤与强击退）"
	)
	var aim_cam := _make_aim_camera(st, Vector3(0.0, 1.55, 0.0), Vector3(0.2, 1.1, -9.2))
	var w := _make_showcase_weapon(st, aim_cam, GATLING_RES, ["gatling_vent_blast", "gatling_casing_mines"])
	_spawn_enemy(st, Vector3(-1.4, 0.0, -8.6), Vector3(0.0, 0.0, 0.0))
	_spawn_enemy(st, Vector3(0.2, 0.0, -9.2), Vector3(0.0, 0.0, 0.0))
	_spawn_enemy(st, Vector3(1.8, 0.0, -8.5), Vector3(0.0, 0.0, 0.0))

	# Foreground obsidian crystal casing minefield (armed)
	var mine_pts := [
		Vector3(-2.4, 0.02, -3.2),
		Vector3(-0.4, 0.02, -4.1),
		Vector3(1.9, 0.02, -3.5),
		Vector3(-1.3, 0.02, -5.6),
		Vector3(1.3, 0.02, -5.8),
	]
	for pt in mine_pts:
		var m := CrystalCasingMine.new()
		st.add_child(m)
		m.setup(pt, Vector3.ZERO, null, CrystalCasingMine.BASE_DAMAGE)
		m._grounded = true
		m.armed = true
		m.set_physics_process(false)

	await _frames(3)
	w.overheat_heat = 1.0
	w.try_vent_blast()

	_view_cam.global_position = Vector3(5.6, 4.2, 1.6)
	_view_cam.look_at(Vector3(0.0, 1.1, -6.5), Vector3.UP)
	await _frames(2)
	await _save_shot("m3_3_4_gatling_mines_vent_blast.png")
