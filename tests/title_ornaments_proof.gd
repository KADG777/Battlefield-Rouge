extends Node
## Real GPU Forward+ screenshot proof for:
## 1) 01_title_screen_logo_v1.png  (3D crystal protagonist + Pride crown + obsidian pistol + Logo V1)
## 2) 02_title_screen_logo_v2.png  (3D crystal protagonist + Pride crown + obsidian pistol + Logo V2)
## 3) 03_pause_modal_ornaments.png (PauseMenu with break-out obsidian crown & amber shards + footer hint)
## 4) 04_other_modal_ornaments.png (StasisHub WeaponArmory with break-out ornaments)

const TITLE_SCENE := preload("res://ui/title_screen/title_screen.tscn")
const HUB_SCENE := preload("res://levels/stasis_hub/stasis_hub.tscn")

var _out_dir := "/tmp/title_ornaments_verify"
var _failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.begins_with("res://") or _out_dir.begins_with("user://"):
		_out_dir = ProjectSettings.globalize_path(_out_dir)
	if DisplayServer.get_name() == "headless":
		push_error("title_ornaments_proof requires a GPU display")
		get_tree().quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_out_dir) != OK:
		push_error("Cannot create output directory: " + _out_dir)
		get_tree().quit(1)
		return

	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	await _frames(4)

	var prev_settings_path := GameSettings.settings_path
	var tmp_settings := "user://title_ornaments_proof_%d.cfg" % OS.get_process_id()
	GameSettings.settings_path = tmp_settings

	await _capture_title_and_pause()
	await _capture_armory_modal()

	GameSettings.settings_path = prev_settings_path
	var abs_cfg := ProjectSettings.globalize_path(tmp_settings)
	if FileAccess.file_exists(abs_cfg):
		DirAccess.remove_absolute(abs_cfg)
	print("TITLE_ORNAMENTS_PROOF %s" % ("ALL PASSED" if _failures == 0 else "FAIL (%d)" % _failures))
	get_tree().quit(0 if _failures == 0 else 1)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _save(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _out_dir.path_join(filename)
	var ok := img != null and img.save_png(path) == OK
	if ok:
		print("  [ok] saved %s (%dx%d)" % [path, img.get_width(), img.get_height()])
	else:
		_failures += 1
		print("  [FAIL] could not save %s" % path)


func _capture_title_and_pause() -> void:
	var title := TITLE_SCENE.instantiate() as TitleScreen
	add_child(title)
	await _frames(6)
	# Ensure primary button has focus so hover bar + diamond cursor are visible in capture
	var primary := title.find_child("Primary", true, false) as Button
	if primary != null:
		primary.grab_focus()
	title.set_logo_variant(TitleScreen.LogoVariant.V1_CHAMPAGNE)
	await get_tree().create_timer(0.45).timeout
	await _frames(3)
	await _save("01_title_screen_logo_v1.png")

	title.set_logo_variant(TitleScreen.LogoVariant.V2_OBSIDIAN)
	await _frames(4)
	await _save("02_title_screen_logo_v2.png")

	# Open PauseMenu over the live 3D title temple stage
	var pause := title.get_node("PauseMenu") as PauseMenu
	pause.try_open()
	await get_tree().create_timer(0.35).timeout
	await _frames(4)
	pause._resume.grab_focus()
	await _frames(3)
	await _save("03_pause_modal_ornaments.png")

	pause.close()
	await get_tree().create_timer(0.25).timeout
	title.queue_free()
	await _frames(3)


func _capture_armory_modal() -> void:
	var hub := HUB_SCENE.instantiate() as Node
	add_child(hub)
	await _frames(8)
	var armory := hub.find_child("WeaponArmory", true, false)
	if armory == null:
		armory = preload("res://ui/weapon_armory/weapon_armory.gd").new()
		hub.add_child(armory)
		await _frames(3)
	if armory.has_method("open"):
		armory.open()
	else:
		armory.visible = true
	await get_tree().create_timer(0.35).timeout
	await _frames(4)
	await _save("04_other_modal_ornaments.png")
	if armory.has_method("close"):
		armory.close()
	await get_tree().create_timer(0.25).timeout
	hub.queue_free()
	await _frames(3)
