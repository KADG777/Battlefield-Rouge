extends Node
## Real 1280x720 rendered visual proof generator for StasisHub empty-hand entry,
## armory weapon pickup (display cleared + first-person armed + weapon HUD),
## and unarmed DepartureGate blocking prompt.
## Captures:
## 1) docs/proof/hub-armory-pickup/01_hub_unarmed_armory_display.png
## 2) docs/proof/hub-armory-pickup/02_hub_armed_cleared_display.png
## 3) docs/proof/hub-armory-pickup/03_hub_unarmed_gate_blocked.png

const HUB_SCENE := preload("res://levels/stasis_hub/stasis_hub.tscn")

var _out_dir := ""


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(90.0).timeout.connect(func():
		push_error("hub_armory_pickup_proof timed out")
		get_tree().quit(2)
	)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("res://docs/proof/hub-armory-pickup")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	get_viewport().size = Vector2i(1280, 720)
	await _frames(6)
	print("HUB ARMORY PICKUP PROOF START -> %s (viewport=%s, gpu=%s)" % [
		_out_dir, str(get_viewport().get_visible_rect().size), RenderingServer.get_video_adapter_name()
	])

	var prev_meta := MetaProgression._payload()
	MetaProgression.reset_profile()

	var hub := HUB_SCENE.instantiate() as StasisHub
	add_child(hub)
	await _physics_frames(4)
	await _frames(6)

	var player := hub.player
	var cam_pos := Vector3(-2.55, 0.02, -4.45)
	var look_target := Vector3(-4.2, 1.38, -6.5)

	# --- Shot 1: Unarmed arrival facing ArmoryAltar with weapon showcased on display ---
	player.recover_from_fall(cam_pos)
	player.aim_at(look_target)
	await _physics_frames(4)
	await _frames(10)
	await _capture("01_hub_unarmed_armory_display.png")

	# --- Shot 3 (before pickup): Unarmed attempt at DepartureGate ---
	player.recover_from_fall(Vector3(0.0, 0.02, hub._gate.position.z - 1.1))
	player.aim_at(Vector3(-1.4, 1.45, hub._gate.position.z - 1.5))
	await _physics_frames(4)
	await _frames(8)
	await _capture("03_hub_unarmed_gate_blocked.png")

	# --- Shot 2: Same ArmoryAltar camera after picking up weapon via WeaponArmory ---
	player.recover_from_fall(cam_pos)
	player.aim_at(look_target)
	await _physics_frames(3)
	var armory := hub.open_armory()
	await _frames(4)
	(armory._cards[WeaponCatalog.DEFAULT_WEAPON_ID].equip_button as Button).pressed.emit()
	await _frames(2)
	armory.close()
	# Let the weapon raise settle smoothly and pickup convergence VFX finish cleanly.
	await _physics_frames(32)
	await _frames(8)
	await _capture("02_hub_armed_cleared_display.png")

	hub.queue_free()
	await _frames(3)
	MetaProgression._restore(prev_meta)
	await _frames(3)
	print("HUB ARMORY PICKUP PROOF COMPLETE")
	get_tree().quit(0)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _physics_frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _capture(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var full := _out_dir.path_join(filename)
	var err := img.save_png(full)
	if err != OK:
		push_error("Failed to save proof screenshot: %s (err=%d)" % [full, err])
		return
	print("SAVED PROOF: %s (%dx%d)" % [full, img.get_width(), img.get_height()])
