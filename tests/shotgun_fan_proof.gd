extends Node3D
## Render with --fixed-fps 60 --resolution 1120x630 -- --out=user://fan-proof
## Columns: side, first person, strafing with both hammers. Rows: frames 0, 1, 4.
const PLAYER := preload("res://actors/player/player.tscn")
const CELL := Vector2i(560, 315)
const FRAMES := [0, 1, 4]


func _ready() -> void:
	var out := "user://fan-proof"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.18, 0.21, 0.26)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_energy = 0.6
	add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, 30, 0)
	add_child(light)
	var sheet := Image.create_empty(3 * CELL.x, FRAMES.size() * CELL.y, false, Image.FORMAT_RGB8)
	for column in 3:
		var player := PLAYER.instantiate() as Player
		add_child(player)
		player.set_physics_process(false)
		player.set_process_unhandled_input(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		player.equip_weapon("shotgun", 1)
		var hammers: Array[String] = ["shotgun_wide_fan"]
		if column == 2:
			hammers.append("shotgun_double_barrel")
		player.set_active_hammers(hammers)
		player.view_camera.make_current()
		for i in 38:
			await get_tree().process_frame
		if column == 0:
			var side := Camera3D.new()
			player.add_child(side)
			var muzzle := player.weapon._muzzle.global_position
			side.look_at_from_position(muzzle + Vector3(-1.0, 0.16, -0.4), muzzle + Vector3.FORWARD * 0.43)
			side.make_current()
		await get_tree().create_timer(0.0).timeout
		player.weapon._cooldown = 0.0
		var fired := player.weapon.ballistic_hammers.try_double_barrel() if column == 2 else player.weapon.try_fire()
		if not fired:
			push_error("Shot failed in column %d" % column)
			get_tree().quit(1)
			return
		for frame in range(FRAMES.back() + 1):
			await RenderingServer.frame_post_draw
			if frame in FRAMES:
				var img := get_viewport().get_texture().get_image()
				img.convert(Image.FORMAT_RGB8)
				img.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
				sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(column, FRAMES.find(frame)) * CELL)
			if column == 2:
				player.position.x += 0.08
		player.queue_free()
		await get_tree().process_frame
	var result := sheet.save_jpg(out.path_join("fan.jpg"), 0.95)
	print("Fan proof ", out, " ", error_string(result))
	get_tree().quit(result)
