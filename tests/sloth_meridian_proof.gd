extends Node
## Same cameras in the two campaign rooms. Run with -- --out=<directory>.
var _output := ""
var _failed := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_output = ProjectSettings.globalize_path(arg.trim_prefix("--out="))
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_output)
	for room in [1, 2]:
		var stage := load("res://maps/realms/sloth_%d.tscn" % room).instantiate() as RealmStage
		add_child(stage)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var player := stage.player
		player.health.invulnerable = true
		player.set_physics_process(false)
		player.set_process_unhandled_input(false)
		for actor in stage.enemies:
			actor.set_physics_process(false)
		for frame in 10:
			await get_tree().physics_frame
		await _shot(player, room, "entry", player.position, Vector3(0, 4, -22))
		await _shot(player, room, "gallery", Vector3(-8, 0.1, 9), Vector3(-17, 3.7, -5))
		await _shot(player, room, "court", Vector3(5, 0.1, 2), Vector3(-1, 2, -10))
		stage.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	get_tree().quit(1 if _failed else 0)


func _shot(player: Player, room: int, label: String, at: Vector3, target: Vector3) -> void:
	player.position = at
	player.aim_at(target)
	await get_tree().create_timer(0.20).timeout
	await RenderingServer.frame_post_draw
	var file := _output.path_join("room-%d-%s.jpg" % [room, label])
	var result := get_viewport().get_texture().get_image().save_jpg(file, 0.94)
	if result != OK:
		_failed = true
	print(file, " ", error_string(result))
