extends Node
## A native portrait rig in the production court. Run with -- --out=<path>.
var _out := ""
var _camera: Camera3D
var _failed := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = ProjectSettings.globalize_path(arg.trim_prefix("--out="))
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	var stage := preload("res://maps/realms/sorrow_1.tscn").instantiate() as RealmStage
	add_child(stage)
	stage.hud.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	stage.player.set_physics_process(false)
	stage.player.set_process_unhandled_input(false)
	stage.player.health.invulnerable = true
	_camera = Camera3D.new()
	stage.add_child(_camera)
	_camera.make_current()
	_camera.fov = 34
	for actor in stage.enemies:
		actor.set_physics_process(false)
		actor.hide()
	for i in [1, 2, 3]:
		var enemy := stage.enemies[i] as SorrowRealmEnemy
		enemy.show()
		enemy.position = Vector3(0, 0.04, 10.5)
		enemy.rotation.y = PI
		for part in ["HeadHitbox", "CoreHitbox", "TorsoHitbox"]:
			print(i, " ", part, " ", enemy.get_node(part).position)
		var center := enemy.position + Vector3.UP * (1.32 if i == 1 else 1.46)
		var label: String = ["", "bell", "vigil", "mourner"][i]
		await _shot(label, center, Vector3(1.42, 0.23, 4.35))
		await _shot(label + "-back", center, Vector3(-3.4, 0.6, -3.18))
		enemy.action_left = 0
		enemy.set_physics_process(true)
		for tick in 48:
			await get_tree().physics_frame
		await _shot(label + "-cast", center, Vector3(-0.4, 0.32, 4.85))
		enemy.set_physics_process(false)
		enemy.health.apply_damage(10000, Hitbox.BodyPart.BODY, stage.player, {"true_damage":true})
		await _shot(label + "-shatter", center, Vector3(0, 0.32, 4.85))
		for tick in 120:
			await get_tree().physics_frame
	stage.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(1 if _failed else 0)


func _shot(label: String, center: Vector3, offset: Vector3) -> void:
	_camera.look_at_from_position(center + offset, center, Vector3.UP)
	for frame in 8:
		await RenderingServer.frame_post_draw
	var err := get_viewport().get_texture().get_image().save_jpg(_out.path_join(label + ".jpg"), 0.95)
	_failed = _failed or err != OK
	print(label, " ", error_string(err))
