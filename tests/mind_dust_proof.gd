extends Node
## Live-rendered screenshot proof for M1-3 Mind Dust HUD badge and "+30" popup
## across both RealmHUD (campaign stage) and ui/hud.tscn (legacy zone HUD).

var _out_dir := "user://mind_dust_proof"
var _failures := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.begins_with("res://") or _out_dir.begins_with("user://"):
		_out_dir = ProjectSettings.globalize_path(_out_dir)
	if DisplayServer.get_name() == "headless":
		push_error("MindDustProof requires a native display")
		get_tree().quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_out_dir) != OK:
		push_error("Cannot create proof output directory: " + _out_dir)
		get_tree().quit(1)
		return
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await _frames(3)
	await _capture_realm_hud()
	await _capture_legacy_hud()
	print("ALL PASSED" if _failures == 0 else "FAIL (%d)" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)


func _capture_realm_hud() -> void:
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(4242, false)
	RunDirector.order.assign([0, 1, 2, 3])
	var stage := (load("res://maps/realms/sloth_1.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	add_child(stage)
	await _frames(4)
	stage.player.set_process(false)
	stage.player.set_physics_process(false)
	for enemy: Enemy in stage.enemies:
		if is_instance_valid(enemy):
			enemy.set_process(false)
			enemy.set_physics_process(false)
	var badge: MindDustBadge = stage.hud.mind_dust_badge
	badge.set_process(false)
	RunDirector.add_mind_dust(RunDirector.DUST_ELITE_KILL)
	badge.step_animation(0.24)
	RunDirector.add_mind_dust(RunDirector.DUST_ROOM_CLEAR)
	badge.step_animation(0.16)
	badge.queue_redraw()
	await _frames(4)
	await _save_shot("01_realm_hud_mind_dust", Rect2i(1520, 0, 400, 260))
	stage.queue_free()
	await _frames(3)


func _capture_legacy_hud() -> void:
	RunDirector.reset_run()
	RunState.start_fixture(RunFixture.by_id("FX-001"))
	var scene: Node = (load("res://maps/zone_1.tscn") as PackedScene).instantiate()
	add_child(scene)
	var player := scene.get_node("Player") as Player
	var hud := scene.get_node("HUD") as CanvasLayer
	var director := scene.get_node("ZoneDirector") as ZoneDirector
	player.set_process(false)
	player.set_physics_process(false)
	for enemy: Enemy in get_tree().get_nodes_in_group("enemy"):
		enemy.set_process(false)
		enemy.set_physics_process(false)
	await _frames(3)
	var choose := InputEventKey.new()
	choose.physical_keycode = KEY_1
	choose.pressed = true
	Input.parse_input_event(choose)
	await _frames(2)
	choose.pressed = false
	Input.parse_input_event(choose)
	await _frames(3)
	if is_instance_valid(director.selection) or get_tree().paused:
		_failures += 1
		push_error("Entry buff choice did not dismiss")
	var badge := hud.get_node("MindDustBadge") as MindDustBadge
	badge.set_process(false)
	RunState.add_mind_dust(RunState.DUST_ROOM_CLEAR)
	badge.step_animation(0.16)
	badge.queue_redraw()
	await _frames(4)
	await _save_shot("02_hud_mind_dust", Rect2i(1560, 0, 360, 360))
	RunState.clear_fixture()
	RunState.start_new_run()
	scene.queue_free()
	await _frames(2)


func _save_shot(stem: String, crop: Rect2i) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var mean_luma := _mean_luminance(image)
	print("SHOT %s size=%dx%d luma=%.4f" % [stem, image.get_width(), image.get_height(), mean_luma])
	if mean_luma < 0.03:
		_failures += 1
		push_error("Captured frame appears black: " + stem)
	var full_path := _out_dir.path_join(stem + ".png")
	if image.save_png(full_path) != OK:
		_failures += 1
		push_error("Failed to save PNG: " + full_path)
	var safe_crop := crop.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	if safe_crop.size.x > 0 and safe_crop.size.y > 0:
		var region := image.get_region(safe_crop)
		region.resize(safe_crop.size.x * 2, safe_crop.size.y * 2, Image.INTERPOLATE_NEAREST)
		var crop_path := _out_dir.path_join(stem + "_closeup.png")
		if region.save_png(crop_path) != OK:
			_failures += 1
			push_error("Failed to save closeup PNG: " + crop_path)


func _mean_luminance(img: Image) -> float:
	var w := img.get_width()
	var h := img.get_height()
	if w <= 0 or h <= 0:
		return 0.0
	var total := 0.0
	var count := 0
	var step_x := maxi(1, w / 32)
	var step_y := maxi(1, h / 18)
	for y in range(0, h, step_y):
		for x in range(0, w, step_x):
			var c := img.get_pixel(x, y)
			total += c.r * 0.299 + c.g * 0.587 + c.b * 0.114
			count += 1
	return total / float(maxi(1, count))


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame
