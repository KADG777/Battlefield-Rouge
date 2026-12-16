extends Node3D
## Interactive 5-weapon gunfeel & hybrid stereo audio shooting range.
## Press 1-5 to hot-swap all 5 weapons, shoot body/head/shield/moving targets,
## and test recoil, muzzle lighting, 4-layer hit feedback, and mix ducking.

const WEAPON_KEYS := [
	{"id": "obsidian_pistol", "key": KEY_1, "label": "1 黑晶手枪 (右键速射)"},
	{"id": "rifle", "key": KEY_2, "label": "2 晶振步枪 (右键ADS)"},
	{"id": "shotgun", "key": KEY_3, "label": "3 碎晶霰弹 (右键ADS)"},
	{"id": "gatling", "key": KEY_4, "label": "4 黑曜加特林 (右键预转/松手刹车)"},
	{"id": "laser", "key": KEY_5, "label": "5 棱镜激光 (连射升调/控温)"},
]

var player: Player
var feedback: CombatFeedbackLayer
var crosshair: Crosshair
var _hud_label: Label
var _dummies: Array[Dictionary] = []
var _time := 0.0
var _active_weapon_idx := 0


func _ready() -> void:
	CrystalBurst.prepare(self)
	ProceduralAudio.prepare_common()
	ProceduralAudio.prepare_arsenal()
	seed(20261216)

	_build_environment()
	_build_arena()
	_spawn_targets()

	player = load("res://actors/player/player.tscn").instantiate() as Player
	player.position = Vector3(0.0, 0.1, 4.5)
	player.combat_enabled = true
	add_child(player)
	player.health.max_health = 10000.0
	player.health.health = 10000.0
	player.equip_weapon("obsidian_pistol", 1)

	var canvas := CanvasLayer.new()
	canvas.name = "RangeHUD"
	add_child(canvas)

	crosshair = Crosshair.new()
	crosshair.name = "Crosshair"
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(crosshair)

	feedback = CombatFeedbackLayer.new()
	feedback.name = "CombatFeedback"
	canvas.add_child(feedback)
	feedback.setup(player, {"room": self})

	var panel := PanelContainer.new()
	panel.position = Vector2(20, 20)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.08, 0.84)
	style.border_color = Color(0.28, 0.32, 0.42, 0.9)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	canvas.add_child(panel)

	_hud_label = Label.new()
	_hud_label.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
	_hud_label.add_theme_font_size_override("font_size", 18)
	panel.add_child(_hud_label)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
			return
		for idx in WEAPON_KEYS.size():
			if key == int(WEAPON_KEYS[idx]["key"]):
				_equip_idx(idx)
				return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _equip_idx(idx: int) -> void:
	_active_weapon_idx = clampi(idx, 0, WEAPON_KEYS.size() - 1)
	var wid: String = str(WEAPON_KEYS[_active_weapon_idx]["id"])
	if is_instance_valid(player):
		player.equip_weapon(wid, 1)


func _physics_process(delta: float) -> void:
	_time += delta
	for d: Dictionary in _dummies:
		var root := d["root"] as Node3D
		var hp := d["health"] as Health
		var label := d["label"] as Label3D
		var shield_mesh := d["shield_mesh"] as MeshInstance3D
		var respawn := float(d["respawn"])
		if respawn > 0.0:
			respawn = maxf(respawn - delta, 0.0)
			d["respawn"] = respawn
			if respawn == 0.0:
				hp.health = hp.max_health
				hp.shield_points = float(d["max_shield"])
				root.visible = true
				for hb: Hitbox in d["hitboxes"]:
					hb.set_deferred("monitoring", true)
					hb.set_deferred("monitorable", true)
					for ch in hb.get_children():
						if ch is CollisionShape3D:
							(ch as CollisionShape3D).disabled = false
				_update_dummy_label(d)
			continue
		if hp.is_dead():
			d["respawn"] = 0.75
			root.visible = false
			for hb: Hitbox in d["hitboxes"]:
				for ch in hb.get_children():
					if ch is CollisionShape3D:
						(ch as CollisionShape3D).disabled = true
			continue
		var origin: Vector3 = d["origin"]
		var impact: Vector3 = d["impact"]
		impact = impact.move_toward(Vector3.ZERO, delta * 2.5)
		d["impact"] = impact
		var move_amp := float(d["move_amp"])
		var x_off := sin(_time * float(d["move_speed"]) + float(d["phase"])) * move_amp if move_amp > 0.0 else 0.0
		root.position = origin + impact + Vector3(x_off, 0.0, 0.0)
		if is_instance_valid(shield_mesh):
			shield_mesh.visible = hp.shield_points > 0.0
		_update_dummy_label(d)


func _process(_delta: float) -> void:
	if not is_instance_valid(player) or player.weapon == null:
		return
	var w := player.weapon
	if is_instance_valid(crosshair):
		crosshair.focused = w.aiming
		crosshair.sync_weapon_thermal(w)
		var vp_h := get_viewport().get_visible_rect().size.y
		var fov_rad := deg_to_rad(maxf(player.view_camera.fov, 20.0))
		crosshair.gap = tan(deg_to_rad(w.spread_degrees())) / tan(fov_rad * 0.5) * (vp_h * 0.5)
		crosshair.queue_redraw()
	var lines: PackedStringArray = [
		"MIND FREAK · 5 武器手感与音效试射靶场 (Esc 释放鼠标)",
		"切换武器: 1 手枪 | 2 步枪 | 3 霰弹 | 4 加特林 | 5 激光",
		"当前: %s   弹匣: %d / %d%s" % [
			str(WEAPON_KEYS[_active_weapon_idx]["label"]),
			w.ammo, w.magazine_capacity(),
			"  [低余弹警示]" if (w.magazine_capacity() > 0 and w.ammo <= clampi(ceili(float(w.magazine_capacity()) * 0.25), 2, 12)) else ""
		],
		"靶区: 左侧近距脆皮(爆头/击杀) · 中路晶盾靶(破盾音) · 右侧移动靶(激光升调/跟枪)",
	]
	_hud_label.text = "\n".join(lines)


func _build_environment() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.095, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.48, 0.62)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.15
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.65
	sun.light_color = Color(1.0, 0.94, 0.86)
	sun.shadow_enabled = true
	add_child(sun)

	var rim := OmniLight3D.new()
	rim.position = Vector3(0.0, 5.5, -8.0)
	rim.light_color = Color(0.45, 0.72, 1.0)
	rim.light_energy = 2.4
	rim.omni_range = 28.0
	add_child(rim)


func _build_arena() -> void:
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.14, 0.15, 0.19)
	floor_mat.roughness = 0.82
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.18, 0.20, 0.25)
	wall_mat.roughness = 0.78
	_box(Vector3(0, -0.25, -10), Vector3(34, 0.5, 40), floor_mat)
	_box(Vector3(0, 3.0, -30), Vector3(34, 6.0, 0.6), wall_mat)
	_box(Vector3(-17, 2.0, -10), Vector3(0.6, 4.0, 40), wall_mat)
	_box(Vector3(17, 2.0, -10), Vector3(0.6, 4.0, 40), wall_mat)
	_box(Vector3(0, 2.0, 10), Vector3(34, 4.0, 0.6), wall_mat)
	# Distance markers on the floor.
	for dist in [8, 15, 24]:
		var lbl := Label3D.new()
		lbl.text = "%d m" % dist
		lbl.position = Vector3(-11.5, 0.08, 4.5 - float(dist))
		lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		lbl.font_size = 56
		lbl.modulate = Color(0.65, 0.75, 0.92)
		add_child(lbl)


func _spawn_targets() -> void:
	# Left lane: close & mid killable dummies for crisp body / headshot dink / kill confirm.
	_spawn_dummy(Vector3(-7.0, 0.0, -4.0), 140.0, 0.0, 0.0, 0.0, "近距靶 (140 HP)\n瞄金色晶体头测爆头 Dink")
	_spawn_dummy(Vector3(-5.0, 0.0, -12.0), 180.0, 0.0, 0.0, 0.0, "中距靶 (180 HP)")
	# Center lane: shielded elite dummies to test shield crack & shield break SFX.
	_spawn_dummy(Vector3(0.0, 0.0, -6.5), 220.0, 120.0, 0.0, 0.0, "晶盾精英靶\n120 盾 + 220 HP")
	_spawn_dummy(Vector3(0.0, 0.0, -16.0), 320.0, 180.0, 0.0, 0.0, "远程重盾靶\n180 盾 + 320 HP")
	# Right lane: moving strafing dummies for rifle / gatling / laser tracking + pitch ramp.
	_spawn_dummy(Vector3(6.5, 0.0, -9.0), 450.0, 0.0, 3.2, 1.3, "移动跟枪靶 (450 HP)\n测步枪/激光升调锁定")
	_spawn_dummy(Vector3(7.0, 0.0, -19.0), 650.0, 150.0, 4.0, 0.9, "远距重装移动靶\n测加特林/霰弹对比")


func _spawn_dummy(at: Vector3, max_hp: float, max_shield: float, move_amp: float, move_speed: float, title: String) -> void:
	var root := Node3D.new()
	root.position = at
	add_child(root)

	var hp := Health.new()
	hp.max_health = max_hp
	hp.health = max_hp
	hp.shield_points = max_shield
	hp.team = 1
	root.add_child(hp)

	# Body hitbox + matte obsidian torso
	var body_hb := Hitbox.new()
	body_hb.name = "BodyHitbox"
	body_hb.body_part = Hitbox.BodyPart.BODY
	body_hb.position = Vector3(0.0, 0.85, 0.0)
	var body_cs := CollisionShape3D.new()
	var body_cap := CapsuleShape3D.new()
	body_cap.radius = 0.42
	body_cap.height = 1.45
	body_cs.shape = body_cap
	body_hb.add_child(body_cs)
	root.add_child(body_hb)

	var body_mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.34
	cyl.bottom_radius = 0.44
	cyl.height = 1.45
	cyl.radial_segments = 6
	body_mesh.mesh = cyl
	body_mesh.position = Vector3(0.0, 0.85, 0.0)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.18, 0.14, 0.18)
	bmat.roughness = 0.45
	bmat.metallic = 0.25
	body_mesh.material_override = bmat
	root.add_child(body_mesh)

	# Head weakpoint hitbox + glowing amber crystal head
	var head_hb := Hitbox.new()
	head_hb.name = "HeadHitbox"
	head_hb.body_part = Hitbox.BodyPart.HEAD
	head_hb.position = Vector3(0.0, 1.88, 0.0)
	var head_cs := CollisionShape3D.new()
	var head_sp := SphereShape3D.new()
	head_sp.radius = 0.30
	head_cs.shape = head_sp
	head_hb.add_child(head_cs)
	root.add_child(head_hb)

	var head_mesh := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.28
	sph.height = 0.56
	sph.radial_segments = 8
	sph.rings = 4
	head_mesh.mesh = sph
	head_mesh.position = Vector3(0.0, 1.88, 0.0)
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.95, 0.68, 0.22)
	hmat.emission_enabled = true
	hmat.emission = Color(1.0, 0.62, 0.18)
	hmat.emission_energy_multiplier = 1.6
	head_mesh.material_override = hmat
	root.add_child(head_mesh)

	# Optional cyan crystal shield ring
	var shield_mesh: MeshInstance3D = null
	if max_shield > 0.0:
		shield_mesh = MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.56
		torus.outer_radius = 0.64
		shield_mesh.mesh = torus
		shield_mesh.position = Vector3(0.0, 1.15, 0.0)
		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color(0.25, 0.85, 1.0, 0.72)
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.emission_enabled = true
		smat.emission = Color(0.25, 0.85, 1.0)
		smat.emission_energy_multiplier = 2.0
		shield_mesh.material_override = smat
		root.add_child(shield_mesh)

	var lbl := Label3D.new()
	lbl.position = Vector3(0.0, 2.65, 0.0)
	lbl.font_size = 40
	lbl.pixel_size = 0.006
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(0.90, 0.93, 0.98)
	root.add_child(lbl)

	var rec := {
		"root": root,
		"health": hp,
		"hitboxes": [body_hb, head_hb],
		"label": lbl,
		"shield_mesh": shield_mesh,
		"origin": at,
		"impact": Vector3.ZERO,
		"max_shield": max_shield,
		"move_amp": move_amp,
		"move_speed": move_speed,
		"phase": float(_dummies.size()) * 1.4,
		"title": title,
		"respawn": 0.0,
	}
	_dummies.append(rec)
	_update_dummy_label(rec)


func _update_dummy_label(d: Dictionary) -> void:
	var hp := d["health"] as Health
	var lbl := d["label"] as Label3D
	if hp.shield_points > 0.0:
		lbl.text = "%s\n盾 %d | 血 %d/%d" % [str(d["title"]), ceili(hp.shield_points), ceili(hp.health), ceili(hp.max_health)]
	else:
		lbl.text = "%s\n血 %d/%d" % [str(d["title"]), ceili(hp.health), ceili(hp.max_health)]


func _box(at: Vector3, dimensions: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.collision_layer = CollisionLayers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var geometry := BoxMesh.new()
	geometry.size = dimensions
	mesh.mesh = geometry
	mesh.material_override = mat
	body.add_child(mesh)
	add_child(body)
