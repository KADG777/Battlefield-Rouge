extends Node3D
## Only the campaign's second Wrath room. Use --fixed-fps 60 -- --proof-dir=...
const ROOM := preload("res://maps/realms/wrath_2.tscn")
var _out := "user://wrath-terraces"
var _camera := Camera3D.new()
var _failed := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof-dir="):
			_out = arg.trim_prefix("--proof-dir=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	var stage := ROOM.instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	stage.configure_run(0, [], [], -1, [])
	add_child(stage)
	stage.player.set_physics_process(false)
	stage.player.set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for enemy in stage.enemies:
		enemy.set_physics_process(false)
	add_child(_camera)
	_camera.make_current()
	await _shot("01-yard", Vector3(0, 2, 46.4), Vector3(-8, 5.4, 14), 75)
	await _shot("02-cover", Vector3(-3.6, 1.6, 36.2), Vector3(-7, 1.15, 30.8), 61)
	await _shot("03-channel", Vector3(8, 3, 3), Vector3(-6.5, 0.45, -10.6), 70)
	await _shot("04-mill", Vector3(15, 1.7, -3.8), Vector3(20.1, 1.2, -8.2), 70)
	await _shot("05-crossing", Vector3(2.1, 1.9, -5.1), Vector3(-6, 0.2, -10), 73)
	await _shot("06-throat", Vector3(15, 3.6, -27), Vector3(-1, 7, -51), 72)
	await _shot("07-gate", Vector3(-3, 1.9, -36), Vector3(0, 8, -51), 72)
	stage.geometry.set_deprivation(true)
	await _shot("08-cold", Vector3(-3, 1.9, -36), Vector3(0, 8, -51), 72)
	stage.geometry.set_deprivation(false)
	await _shot("09-hoist", Vector3(-12, 1.8, 30), Vector3(-5, 6, 23), 78)
	print("TERRACES PROOF: ", "FAIL" if _failed else "PASS")
	get_tree().quit(1 if _failed else 0)


func _shot(label: String, eye: Vector3, target: Vector3, fov: float) -> void:
	_camera.fov = fov
	_camera.look_at_from_position(eye, target)
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var result := get_viewport().get_texture().get_image().save_jpg(_out.path_join(label + ".jpg"), 0.95)
	_failed = _failed or result != OK
	print(label, " ", error_string(result), " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		" primitives=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
