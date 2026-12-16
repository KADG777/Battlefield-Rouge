extends Node
## Real 1280x720 rendered visual verification generator for the StasisHub
## 5-weapon Hades-style physical ArmoryGallery.
## Default output directory: /tmp/hub_5_weapon_gallery_verify (never committed to git).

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
		_out_dir = "/tmp/hub_5_weapon_gallery_verify"
	DirAccess.make_dir_recursive_absolute(_out_dir)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	get_viewport().size = Vector2i(1280, 720)
	await _frames(6)
	print("HUB 5-WEAPON GALLERY PROOF START -> %s (viewport=%s, gpu=%s)" % [
		_out_dir, str(get_viewport().get_visible_rect().size), RenderingServer.get_video_adapter_name()
	])

	var prev_meta := MetaProgression._payload()
	MetaProgression.reset_profile()
	# Unlock rifle & shotgun + leave 150 Will so gatling (140) is gold-unlockable and laser (180) is sealed.
	MetaProgression.settle_run("gallery-proof-seed", 300, 4)
	MetaProgression.unlock_weapon("rifle")
	MetaProgression.unlock_weapon("shotgun")

	var hub := HUB_SCENE.instantiate() as StasisHub
	add_child(hub)
	await _physics_frames(5)
	await _frames(8)

	var player := hub.player
	var gallery := hub.armory_gallery

	# Shot 1: Wide panoramic view from across the hall showing all 5 weapon pedestals in crescent arc.
	player.recover_from_fall(Vector3(1.10, 0.02, -6.50))
	player.aim_at(Vector3(-4.95, 1.32, -6.50))
	await _physics_frames(4)
	await _frames(10)
	await _capture("01_gallery_panorama_5_weapons.png")

	# Shot 2: Spawn arrival sightline showing the 5-weapon gallery clear of ForgeAltar on the left.
	player.recover_from_fall(Vector3(0.10, 0.02, 1.90))
	player.aim_at(Vector3(-3.60, 1.32, -6.50))
	await _physics_frames(4)
	await _frames(10)
	await _capture("02_spawn_sightline_panorama.png")

	# Shot 3: Close-up walk-up focus on rifle plinth showing pedestal highlight and 2-line direct-equip prompt.
	var rifle_pos := gallery.slot_world_position("rifle")
	var closeup_pos := rifle_pos + Vector3(1.75, 0.02, 0.25)
	player.recover_from_fall(closeup_pos)
	player.aim_at(rifle_pos + Vector3(0.0, 1.36, 0.0))
	await _physics_frames(18)
	await _frames(10)
	await _capture("03_closeup_focus_prompt.png")

	# Shot 4: Directly press [F] to equip rifle -> weapon enters hands, rifle plinth becomes empty held sigil,
	# adjacent weapons remain physically displayed!
	_send_action(&"interact")
	await _physics_frames(34)
	await _frames(10)
	await _capture("04_after_direct_pickup_held_and_sigil.png")

	hub.queue_free()
	await _frames(3)
	MetaProgression._restore(prev_meta)
	await _frames(3)
	print("HUB 5-WEAPON GALLERY PROOF COMPLETE")
	get_tree().quit(0)


func _send_action(action: StringName) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		get_viewport().push_input(event)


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
