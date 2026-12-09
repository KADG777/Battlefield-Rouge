extends Node
## Native Vulkan GPU visual proof for Laser overheat rework and 4-weapon crystal reassembly.
## Captures real first-person combat frames (ProtagonistBody + LeftGrip + RealmHUD + Crosshair):
##   01_laser_high_heat_warning.png  - Laser full heat + redline thermal warning (beam + crosshair + HUD)
##   02_laser_overheat_lockout.png   - Laser forced OVERHEATED lockout (vent plumes + flared braces + crimson ring + HUD)
##   03_laser_reassembly_compare.png - Laser reassembly mid-bloom (0.50) vs restored rest (1.00) side-by-side
##   04_rifle_reassembly_bloom.png   - Rifle mid-reassembly (0.50): split magazine/rail/barrel + glowing core
##   05_shotgun_reassembly_bloom.png - Shotgun mid-reassembly (0.50): dropped drum + splayed vents + lifted receiver
##   06_gatling_reassembly_bloom.png - Gatling mid-reassembly (0.50): 6-barrel radial blossom + detached side drum

const STAGE_SCENE := preload("res://maps/realms/sloth_1.tscn")

var _out_dir := "res://docs/proof/weapon-reassembly-laser"
var _failures := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.begins_with("res://") or _out_dir.begins_with("user://"):
		_out_dir = ProjectSettings.globalize_path(_out_dir)
	if DisplayServer.get_name() == "headless":
		push_error("weapon_reassembly_laser_proof requires a native GPU display")
		get_tree().quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_out_dir) != OK:
		push_error("Cannot create output directory: " + _out_dir)
		get_tree().quit(1)
		return

	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	get_viewport().size = Vector2i(1280, 720)
	print("GPU Adapter: %s" % RenderingServer.get_video_adapter_name())
	await _frames(6)

	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(1042, false)
	RunDirector.order.assign([0, 1, 2, 3])
	var stage := STAGE_SCENE.instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	add_child(stage)
	await _frames(2)

	var player := stage.player
	var hud: RealmHUD = stage.hud
	_freeze_stage(stage)
	if player.health != null:
		player.health.health = player.health.max_health
	if hud != null and hud.has_method("_refresh_vitals"):
		hud.call("_refresh_vitals")
	await _frames(6)
	player.global_position = Vector3(0.0, 0.05, 8.0)
	player.rotation = Vector3.ZERO
	player._pitch = -0.04
	player._apply_look()
	player.weapon.set_process(false)
	player.melee.set_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _frames(4)

	# 1) Laser High-Heat Redline Warning
	player.equip_weapon("laser", 1)
	await _frames(4)
	_pose_player(player)
	var lw := player.weapon
	lw.ammo = 16
	lw._state = Weapon.ActionState.BEAMING
	lw.beam_heat = 1.0
	lw.beam_overheat_pressure = 0.78
	lw._beam_origin = lw._muzzle_position(player.view_camera.global_position)
	lw._beam_end = player.view_camera.global_position - player.view_camera.global_basis.z * 22.0
	lw._beam_hitting = true
	lw._update_beam_visual()
	lw._sync_view_thermal_state()
	_sync_hud(hud, lw)
	var img_heat := await _grab_frame()
	_save_png(img_heat, "01_laser_high_heat_warning.png")

	# 2) Laser Forced Overheat Lockout (vent plumes + flared prism braces + crimson arc + HUD)
	lw._stop_beam()
	lw._state = Weapon.ActionState.OVERHEATED
	lw._overheat_left = 1.15
	lw.beam_heat = 0.72
	lw.beam_overheat_pressure = 0.72
	lw._sync_view_thermal_state()
	_sync_hud(hud, lw)
	var img_overheat := await _grab_frame()
	_save_png(img_overheat, "02_laser_overheat_lockout.png")

	# 3) Laser Reassembly mid-bloom (0.50) vs restored rest (1.00)
	lw._state = Weapon.ActionState.RELOADING
	lw._overheat_left = 0.0
	lw.beam_heat = 0.0
	lw.beam_overheat_pressure = 0.0
	lw._reload_total = 1.45
	lw._reload_left = 1.45 * 0.50
	lw._sync_view_thermal_state()
	lw._update_reassembly(0.50)
	_pose_player(player)
	_sync_hud(hud, lw)
	var img_laser_bloom := await _grab_frame()

	lw._state = Weapon.ActionState.IDLE
	lw._reload_left = 0.0
	lw.ammo = lw.magazine_capacity()
	lw._update_reassembly(1.0)
	_pose_player(player)
	_sync_hud(hud, lw)
	var img_laser_rest := await _grab_frame()
	_save_compare_png(img_laser_bloom, img_laser_rest, "03_laser_reassembly_compare.png")

	# 4) Rifle Reassembly mid-bloom (0.50)
	await _capture_weapon_reassembly(player, hud, "rifle", 1.35, 0.50, "04_rifle_reassembly_bloom.png")

	# 5) Shotgun Reassembly mid-bloom (0.50)
	await _capture_weapon_reassembly(player, hud, "shotgun", 1.65, 0.50, "05_shotgun_reassembly_bloom.png")

	# 6) Gatling Reassembly mid-bloom (0.50)
	await _capture_weapon_reassembly(player, hud, "gatling", 2.10, 0.50, "06_gatling_reassembly_bloom.png")

	stage.queue_free()
	await _frames(2)
	print("WEAPON_REASSEMBLY_LASER_PROOF %s" % ("ALL PASSED" if _failures == 0 else "FAIL (%d)" % _failures))
	get_tree().quit(0 if _failures == 0 else 1)


func _capture_weapon_reassembly(
	player: Player,
	hud: RealmHUD,
	weapon_id: String,
	reload_total: float,
	progress: float,
	filename: String
) -> void:
	player.equip_weapon(weapon_id, 1)
	await _frames(4)
	var w := player.weapon
	w.set_process(false)
	w.ammo = maxi(1, int(w.magazine_capacity() * 0.25))
	w._state = Weapon.ActionState.RELOADING
	w._reload_total = reload_total
	w._reload_left = reload_total * (1.0 - progress)
	w._update_reassembly(progress)
	_pose_player(player)
	_sync_hud(hud, w)
	var img := await _grab_frame()
	_save_png(img, filename)


func _pose_player(player: Player) -> void:
	player._apply_look()
	var body := player.get_node_or_null("ShadowBody") as ProtagonistBody
	if body != null:
		body.pose_arms()


func _sync_hud(hud: RealmHUD, weapon: Weapon) -> void:
	if hud == null:
		return
	if hud.crosshair != null:
		hud.crosshair.focused = false
		hud.crosshair.show_lines = true
		hud.crosshair.gap = 3.0 + weapon.spread_degrees() * 8.0
		hud.crosshair.sync_weapon_thermal(weapon)
		hud.crosshair.queue_redraw()
	if hud.weapon_panel != null and hud.weapon_panel.has_method("_sync"):
		hud.weapon_panel.call("_sync")
		hud.weapon_panel.queue_redraw()


func _freeze_stage(stage: RealmStage) -> void:
	stage.player.set_process(false)
	stage.player.set_physics_process(false)
	for enemy: Enemy in stage.enemies:
		if is_instance_valid(enemy):
			enemy.visible = false
			enemy.set_process(false)
			enemy.set_physics_process(false)
			enemy.queue_free()
	if is_instance_valid(stage.boss):
		stage.boss.set_process(false)
		stage.boss.set_physics_process(false)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _grab_frame() -> Image:
	await _frames(4)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _save_png(img: Image, filename: String) -> void:
	if img == null:
		_failures += 1
		push_error("Null image for " + filename)
		return
	var path := _out_dir.path_join(filename)
	var err := img.save_png(path)
	if err != OK:
		_failures += 1
		push_error("Failed to save %s: %d" % [path, err])
	else:
		print("  [saved] %s (%dx%d)" % [path, img.get_width(), img.get_height()])


func _save_compare_png(left_img: Image, right_img: Image, filename: String) -> void:
	if left_img == null or right_img == null:
		_failures += 1
		push_error("Null image for compare " + filename)
		return
	var left_rgba := left_img.duplicate() as Image
	var right_rgba := right_img.duplicate() as Image
	if left_rgba.get_format() != Image.FORMAT_RGBA8:
		left_rgba.convert(Image.FORMAT_RGBA8)
	if right_rgba.get_format() != Image.FORMAT_RGBA8:
		right_rgba.convert(Image.FORMAT_RGBA8)
	var w := left_rgba.get_width()
	var h := left_rgba.get_height()
	var gap := 8
	var out := Image.create(w * 2 + gap, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.03, 0.035, 0.045, 1.0))
	out.blit_rect(left_rgba, Rect2i(0, 0, w, h), Vector2i(0, 0))
	out.blit_rect(right_rgba, Rect2i(0, 0, w, h), Vector2i(w + gap, 0))
	_save_png(out, filename)
