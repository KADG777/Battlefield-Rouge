extends Node
## Real GPU screenshot proof for CrystalModalMotion transitions:
## Captures mid-transition vs settled-open frames over real 3D scenes:
## 1) 01_weapon_armory_mid.png  vs 02_weapon_armory_open.png  (StasisHub + WeaponArmory)
## 2) 03_boon_picker_mid.png    vs 04_boon_picker_open.png    (Sloth Arena + BoonPicker)
## 3) 05_pause_menu_mid.png     vs 06_pause_menu_open.png     (Sloth Arena + PauseMenu)

var _out_dir := "/tmp/crystal_modal_motion_verify"
var _failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.begins_with("res://") or _out_dir.begins_with("user://"):
		_out_dir = ProjectSettings.globalize_path(_out_dir)
	if DisplayServer.get_name() == "headless":
		push_error("crystal_modal_motion_proof requires a GPU display")
		get_tree().quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_out_dir) != OK:
		push_error("Cannot create output directory: " + _out_dir)
		get_tree().quit(1)
		return

	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	get_viewport().size = Vector2i(1280, 720)
	var prev_settings_path := GameSettings.settings_path
	var tmp_settings := "user://crystal_modal_motion_proof_%d.cfg" % OS.get_process_id()
	GameSettings.settings_path = tmp_settings
	await _frames(3)

	await _capture_weapon_armory()
	await _capture_combat_modals()

	GameSettings.settings_path = prev_settings_path
	var abs_cfg := ProjectSettings.globalize_path(tmp_settings)
	if FileAccess.file_exists(abs_cfg):
		DirAccess.remove_absolute(abs_cfg)
	print("CRYSTAL_MODAL_MOTION_PROOF %s" % ("ALL PASSED" if _failures == 0 else "FAIL (%d)" % _failures))
	get_tree().quit(0 if _failures == 0 else 1)


func _check(label: String, ok: bool) -> void:
	if ok:
		print("  [ok] %s" % label)
	else:
		_failures += 1
		print("  [FAIL] %s" % label)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _grab_now() -> Image:
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _save(img: Image, filename: String) -> void:
	var path := _out_dir.path_join(filename)
	var err := img.save_png(path) if img != null else ERR_CANT_CREATE
	_check("Saved %s (%dx%d)" % [filename, img.get_width() if img != null else 0, img.get_height() if img != null else 0], err == OK)


func _freeze_at_mid(motion: CrystalModalMotion, step_sec: float = 0.075) -> void:
	if motion == null:
		return
	if motion._active_tween != null and motion._active_tween.is_valid():
		motion._active_tween.pause()
		motion._active_tween.custom_step(step_sec)
	for tw in motion._stagger_tweens:
		if tw != null and tw.is_valid():
			tw.pause()
			tw.custom_step(step_sec)


func _resume_and_settle(motion: CrystalModalMotion) -> void:
	if motion == null:
		return
	if motion._active_tween != null and motion._active_tween.is_valid():
		motion._active_tween.play()
	for tw in motion._stagger_tweens:
		if tw != null and tw.is_valid():
			tw.play()
	var waited := 0.0
	while motion.phase() != CrystalModalMotion.Phase.OPEN and waited < 2.0:
		await get_tree().process_frame
		waited += 0.05
	await _frames(3)


func _capture_weapon_armory() -> void:
	var hub := preload("res://levels/stasis_hub/stasis_hub.tscn").instantiate()
	add_child(hub)
	await _frames(3)

	var armory := preload("res://ui/weapon_armory/weapon_armory.tscn").instantiate() as WeaponArmory
	add_child(armory)
	armory.setup(MetaProgression, null)
	_freeze_at_mid(armory._motion, 0.065)
	await _frames(2)
	var mid_alpha: float = armory._motion.current_panel_alpha()
	var mid_scale: float = armory._motion.current_scale().x
	var mid_scrim: float = armory._motion.current_backdrop_alpha()
	print("  [telemetry] WeaponArmory MID: phase=%d panel_alpha=%.3f scale=%.4f scrim_alpha=%.3f" % [
		armory._motion.phase(), mid_alpha, mid_scale, mid_scrim])
	_save(await _grab_now(), "01_weapon_armory_mid.png")
	_check("WeaponArmory MID frame is mid-transition", mid_alpha > 0.15 and mid_alpha < 0.90 and mid_scale < 0.996)

	await _resume_and_settle(armory._motion)
	var open_alpha: float = armory._motion.current_panel_alpha()
	var open_scale: float = armory._motion.current_scale().x
	print("  [telemetry] WeaponArmory OPEN: phase=%d panel_alpha=%.3f scale=%.4f" % [
		armory._motion.phase(), open_alpha, open_scale])
	_save(await _grab_now(), "02_weapon_armory_open.png")
	_check("WeaponArmory OPEN frame settled cleanly",
		armory._motion.phase() == CrystalModalMotion.Phase.OPEN and open_alpha > 0.99 and open_scale > 0.999)

	armory.close(true)
	hub.queue_free()
	await _frames(4)
	get_tree().paused = false


func _capture_combat_modals() -> void:
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(2048, false)
	RunDirector.order.assign([0, 1, 2, 3])
	var stage := (load("res://maps/realms/sloth_boss.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	add_child(stage)
	await _frames(3)
	if is_instance_valid(stage.player):
		stage.player.set_process(false)
		stage.player.set_physics_process(false)

	# 1) BoonPicker mid vs settled
	var offers: Array[BoonData] = []
	for card: BoonData in BoonCatalog.all():
		if card.rarity != BoonData.Rarity.DUAL and stage.player.boons.can_equip(card):
			offers.append(card)
			if offers.size() >= 3:
				break
	var picker := preload("res://ui/boon_picker/boon_picker.tscn").instantiate() as BoonPicker
	add_child(picker)
	picker.setup(offers, stage.player.boons, "怠惰心魔 · 赐福择取", 2)
	picker._animate_cards()
	_freeze_at_mid(picker._motion, 0.065)
	await _frames(2)
	var bp_mid_alpha: float = picker._motion.current_panel_alpha()
	var bp_mid_scale: float = picker._motion.current_scale().x
	print("  [telemetry] BoonPicker MID: phase=%d panel_alpha=%.3f scale=%.4f" % [
		picker._motion.phase(), bp_mid_alpha, bp_mid_scale])
	_save(await _grab_now(), "03_boon_picker_mid.png")
	_check("BoonPicker MID frame is mid-transition", bp_mid_alpha > 0.15 and bp_mid_alpha < 0.95 and bp_mid_scale < 0.998)

	await _resume_and_settle(picker._motion)
	var bp_open_alpha: float = picker._motion.current_panel_alpha()
	var bp_open_scale: float = picker._motion.current_scale().x
	print("  [telemetry] BoonPicker OPEN: phase=%d panel_alpha=%.3f scale=%.4f" % [
		picker._motion.phase(), bp_open_alpha, bp_open_scale])
	_save(await _grab_now(), "04_boon_picker_open.png")
	_check("BoonPicker OPEN frame settled cleanly",
		picker._motion.phase() == CrystalModalMotion.Phase.OPEN and bp_open_alpha > 0.99 and bp_open_scale > 0.999)
	picker.dismiss_for_transition()
	await _frames(3)
	get_tree().paused = false

	# 2) PauseMenu mid vs settled
	var pause_menu := PauseMenu.new()
	add_child(pause_menu)
	pause_menu.setup(GameSettings.new(), stage.player, null)
	pause_menu.configure_exit_button(true, "返回标题画面将保留当前房间起点存档")
	pause_menu.try_open()
	_freeze_at_mid(pause_menu._motion, 0.065)
	await _frames(2)
	var pm_mid_alpha: float = pause_menu._motion.current_panel_alpha()
	var pm_mid_scale: float = pause_menu._motion.current_scale().x
	print("  [telemetry] PauseMenu MID: phase=%d panel_alpha=%.3f scale=%.4f" % [
		pause_menu._motion.phase(), pm_mid_alpha, pm_mid_scale])
	_save(await _grab_now(), "05_pause_menu_mid.png")
	_check("PauseMenu MID frame is mid-transition", pm_mid_alpha > 0.15 and pm_mid_alpha < 0.90 and pm_mid_scale < 0.996)

	await _resume_and_settle(pause_menu._motion)
	var pm_open_alpha: float = pause_menu._motion.current_panel_alpha()
	var pm_open_scale: float = pause_menu._motion.current_scale().x
	print("  [telemetry] PauseMenu OPEN: phase=%d panel_alpha=%.3f scale=%.4f" % [
		pause_menu._motion.phase(), pm_open_alpha, pm_open_scale])
	_save(await _grab_now(), "06_pause_menu_open.png")
	_check("PauseMenu OPEN frame settled cleanly",
		pause_menu._motion.phase() == CrystalModalMotion.Phase.OPEN and pm_open_alpha > 0.99 and pm_open_scale > 0.999)

	pause_menu.close(true)
	pause_menu.queue_free()
	stage.queue_free()
	await _frames(3)
	get_tree().paused = false
