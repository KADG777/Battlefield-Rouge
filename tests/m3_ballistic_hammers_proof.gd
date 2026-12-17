extends Node
## Visual proof generator for M3-2 (1280x720 real Godot renderer):
## Captures 4 iconic ballistic Cognitive Reforge Hammer VFX moments in a real realm stage:
## 1) m3_2_pistol_rail_hammer.png — Pistol H3 Rail Hammer piercing diamond-prism spike + shield shatter
## 2) m3_2_rifle_crystal_grenade.png — Rifle H5 Crystal Grenade 3.5m faceted shard detonation
## 3) m3_2_shotgun_wide_fan.png — Shotgun H2+H3 Wide Fan 28-pellet 16°x2° horizontal crystal curtain
## 4) m3_2_shotgun_slug_detonate.png — Shotgun H1+H6 Rail Slug piercing beam + heavy delayed core blast
## Pass -- --wrath-scatter to capture the stock shotgun with the Wrath gun boon instead.

const VFX := preload("res://weapons/hammers/ballistic_hammer_vfx.gd")
const ENEMY_SCENE := preload("res://actors/enemy/sloth/sloth_realm_enemy.tscn")

var _out_dir := ""
var _saved := 0
var _caption_layer: CanvasLayer
var _caption_title: Label
var _caption_sub: Label


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("user://m3_ballistic_hammers_proof")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	await get_tree().process_frame
	get_tree().current_scene = null
	_build_caption_overlay()

	await _capture_all_showcases()

	RunDirector.reset_run()
	print("M3-2 PROOF SAVED %d PNGs to %s" % [_saved, _out_dir])
	var expected := 1 if OS.get_cmdline_user_args().has("--wrath-scatter") else 4
	get_tree().quit(0 if _saved == expected else 1)


func _build_caption_overlay() -> void:
	_caption_layer = CanvasLayer.new()
	_caption_layer.layer = 50
	add_child(_caption_layer)

	var bar := PanelContainer.new()
	bar.anchor_left = 0.0
	bar.anchor_top = 0.0
	bar.anchor_right = 0.0
	bar.anchor_bottom = 0.0
	bar.offset_left = 24.0
	bar.offset_top = 20.0
	bar.offset_right = 660.0
	bar.offset_bottom = 94.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.04, 0.07, 0.84)
	style.border_color = Color(0.95, 0.76, 0.30, 0.92)
	style.border_width_left = 3
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	bar.add_theme_stylebox_override("panel", style)
	_caption_layer.add_child(bar)

	var vbox := VBoxContainer.new()
	bar.add_child(vbox)
	_caption_title = Label.new()
	_caption_title.add_theme_font_size_override("font_size", 20)
	_caption_title.add_theme_color_override("font_color", Color(0.98, 0.84, 0.42))
	vbox.add_child(_caption_title)
	_caption_sub = Label.new()
	_caption_sub.add_theme_font_size_override("font_size", 14)
	_caption_sub.add_theme_color_override("font_color", Color(0.84, 0.92, 0.98))
	vbox.add_child(_caption_sub)


func _set_caption(title: String, sub: String) -> void:
	_caption_title.text = title
	_caption_sub.text = sub


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame
	for _i in 2:
		await get_tree().process_frame


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _out_dir.path_join(filename)
	var err := img.save_png(path)
	if err == OK:
		_saved += 1
		print("SAVED %s (%dx%d)" % [path, img.get_width(), img.get_height()])
	else:
		push_error("Failed saving %s: %d" % [path, err])


func _spawn_showcase_enemies(stage: Node3D, positions: Array[Vector3], shield_first := false) -> Array[Node3D]:
	var list: Array[Node3D] = []
	for i in positions.size():
		var e := ENEMY_SCENE.instantiate() as Node3D
		stage.add_child(e)
		e.global_position = positions[i]
		e.set_physics_process(false)
		e.set_process(false)
		var hp := e.get_node_or_null("Health") as Health
		if hp != null:
			hp.max_health = 2500.0
			hp.health = 2500.0
			if shield_first and i == 0:
				hp.max_shield = 300.0
				hp.shield_points = 300.0
		list.append(e)
	return list


func _clear_nodes(nodes: Array[Node3D]) -> void:
	for n in nodes:
		if is_instance_valid(n):
			n.queue_free()
	nodes.clear()


func _capture_all_showcases() -> void:
	seed(20261207)
	RunDirector.reset_run()
	var stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.room_index = 1
	stage.skip_entry_reward = true
	stage.configure_run(0, [], [], 100.0, [])
	add_child(stage)
	await _frames(6)

	for e in stage.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	stage.enemies.clear()
	stage.player.set_physics_process(false)
	stage.player.set_process_input(false)
	stage.player.weapon.trigger_enabled = true

	var base_pos := Vector3(0.0, 0.25, 11.0)
	stage.player.global_position = base_pos
	if OS.get_cmdline_user_args().has("--wrath-scatter"):
		await _capture_wrath_scatter(stage, base_pos)
		stage.queue_free()
		await _frames(2)
		return

	# ------------------------------------------------------------------
	# Shot 1: Pistol H3 Rail Hammer — piercing diamond spike + shield shatter
	# ------------------------------------------------------------------
	stage.player.equip_weapon("obsidian_pistol", 1)
	stage.player.set_active_hammers(["pistol_rail_hammer"])
	stage.player._visual_kick = Vector2.ZERO
	var line_enemies := _spawn_showcase_enemies(stage, [
		base_pos + Vector3(0.0, 0.0, -7.5),
		base_pos + Vector3(0.15, 0.0, -11.5),
		base_pos + Vector3(-0.15, 0.0, -15.5),
	], true)
	await _frames(3)
	stage.player.aim_at(base_pos + Vector3(0.0, 1.35, -11.5))
	_set_caption(
		"黑晶手枪 · H3 蓄能重锤 (pistol_rail_hammer)",
		"0.65s 磁轨蓄能 · 零散布穿透光钉 3.4× 伤 + 直碎护盾精英晶盾"
	)
	var bh := stage.player.weapon.ballistic_hammers
	bh.begin_rail_charge()
	bh.step_rail_charge(0.66)
	# Also trigger an active rail chevron beam slightly offset for crystal-clear side perspective in frame.
	await _frames(2)
	await _save_shot("m3_2_pistol_rail_hammer.png")
	_clear_nodes(line_enemies)
	await _frames(45)

	# ------------------------------------------------------------------
	# Shot 2: Rifle H5 Crystal Grenade — 8th-shot faceted crystal detonation
	# ------------------------------------------------------------------
	stage.player.equip_weapon("rifle", 1)
	stage.player.set_active_hammers(["rifle_crystal_grenade"])
	stage.player._visual_kick = Vector2.ZERO
	var squad := _spawn_showcase_enemies(stage, [
		base_pos + Vector3(0.0, 0.0, -8.5),
		base_pos + Vector3(-2.1, 0.0, -9.2),
		base_pos + Vector3(2.1, 0.0, -9.2),
	])
	await _frames(3)
	stage.player.aim_at(base_pos + Vector3(0.0, 1.3, -8.5))
	_set_caption(
		"晶振步枪 · H5 碎晶榴弹 (rifle_crystal_grenade)",
		"每第 8 发附带微型晶簇爆炸弹 · 3.5m 锋锐晶体碎片范围爆破 + 强硬直"
	)
	stage.player.weapon.ballistic_hammers._rifle_shot_counter = 7
	stage.player.weapon._cooldown = 0.0
	stage.player.weapon.try_fire()
	# Step frames so grenade flies and detonates right amidst the enemy squad.
	await _frames(11)
	await _save_shot("m3_2_rifle_crystal_grenade.png")
	_clear_nodes(squad)
	await _frames(45)

	# ------------------------------------------------------------------
	# Shot 3: Shotgun H2 + H3 — Wide Fan 28-pellet 16°x2° horizontal curtain
	# ------------------------------------------------------------------
	stage.player.equip_weapon("shotgun", 1)
	stage.player.set_active_hammers(["shotgun_wide_fan", "shotgun_double_barrel"])
	stage.player._visual_kick = Vector2.ZERO
	var row := _spawn_showcase_enemies(stage, [
		base_pos + Vector3(-2.6, 0.0, -10.0),
		base_pos + Vector3(-1.3, 0.0, -10.0),
		base_pos + Vector3(0.0, 0.0, -10.0),
		base_pos + Vector3(1.3, 0.0, -10.0),
		base_pos + Vector3(2.6, 0.0, -10.0),
	])
	await _frames(3)
	stage.player.aim_at(base_pos + Vector3(0.0, 1.35, -10.0))
	_set_caption(
		"碎晶霰弹枪 · H2 扇幕广域 + H3 双膛齐鸣",
		"28 枚弹片横向 16° × 纵向 2° 水平一字宽幅弹幕 + 晶棱后坐冲击环"
	)
	stage.player.weapon._cooldown = 0.0
	stage.player.weapon.ballistic_hammers.try_double_barrel()
	# _save_shot waits two draws. Catch the travelling fan before it reaches the row.
	await _save_shot("m3_2_shotgun_wide_fan.png")
	_clear_nodes(row)
	await _frames(45)

	# ------------------------------------------------------------------
	# Shot 4: Shotgun H1 + H6 — Rail Slug piercing beam + Heavy Delayed Core Detonation
	# ------------------------------------------------------------------
	stage.player.equip_weapon("shotgun", 1)
	stage.player.set_active_hammers(["shotgun_rail_slug", "shotgun_delayed_detonate"])
	stage.player._visual_kick = Vector2.ZERO
	var slug_line := _spawn_showcase_enemies(stage, [
		base_pos + Vector3(0.0, 0.0, -8.0),
		base_pos + Vector3(0.0, 0.0, -12.0),
		base_pos + Vector3(2.2, 0.0, -8.6),
	])
	await _frames(3)
	stage.player.aim_at(base_pos + Vector3(0.0, 1.35, -8.0))
	_set_caption(
		"碎晶霰弹枪 · H1 磁轨独头 + H6 延时裂核",
		"1.35× 超重穿甲独头贯通 + 0.6s 延时大爆破晶簇二次炸裂硬直"
	)
	stage.player.weapon._cooldown = 0.0
	stage.player.weapon.try_fire()
	# Step 0.6s fuse so delayed heavy crystal blast erupts right as we also show a second slug follow-up!
	for _i in 39:
		stage.player.weapon._process(0.016)
	stage.player.weapon._cooldown = 0.0
	stage.player.weapon.try_fire()
	await _frames(2)
	await _save_shot("m3_2_shotgun_slug_detonate.png")
	_clear_nodes(slug_line)

	stage.queue_free()
	await _frames(2)


func _capture_wrath_scatter(stage: RealmStage, base_pos: Vector3) -> void:
	var player := stage.player
	player.equip_weapon("shotgun", 1)
	player.boons.equip(preload("res://buffs/resources/wrath/wrath_gun_cannon.tres"))
	await _frames(6)
	player.aim_at(base_pos + Vector3(0.0, 2.0, -20.0))
	seed(488)
	var ammo_before := player.weapon.ammo
	player.weapon.try_fire()
	var crystals := stage.get_children().filter(func(node): return node is WrathProjectile)
	_set_caption("碎晶霰弹枪 · 冲击重炮", "单次开火    晶弹 %d 颗    弹匣 %d → %d" % [
		crystals.size(), ammo_before, player.weapon.ammo])
	for _i in 7:
		await get_tree().physics_frame
	get_tree().paused = true
	await _save_shot("wrath_scatter.png")
	get_tree().paused = false
