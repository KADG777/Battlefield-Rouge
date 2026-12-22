extends Node3D
## Fixed camera comparisons in the production boss room. No campaign save required.
const ROOM := preload("res://maps/realms/fear_boss.tscn")

var _output := "user://fear-tribunal"
var _camera := Camera3D.new()
var _failed := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_output = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_output))
	var stage := ROOM.instantiate() as RealmStage
	add_child(stage)
	stage.player.set_process_unhandled_input(false)
	stage.player.set_physics_process(false)
	stage.player.health.invulnerable = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var eye := stage.boss as FearOculus
	eye.set_physics_process(false)
	stage.player.aim_at(Vector3(0, 5.4, -8))
	await _capture("01-entry")
	add_child(_camera)
	_camera.make_current()
	await _shot("02-tribunal", Vector3(0, 2.1, 12.4), Vector3(0, 6.3, -7), 72)
	await _shot("03-flank", Vector3(-7.3, 1.75, 7.5), Vector3(2.5, 4.3, -8), 75)
	await _shot("04-abyss", Vector3(4.75, 2.2, 4.9), Vector3(1.8, -4.0, -1.6), 78)
	await _shot("05-crown", Vector3(0, 2.0, 7.4), Vector3(0, 15, -2), 88)
	await _shot("06-reverse", Vector3(1, 4.7, -24), Vector3(0, 4.8, 8), 73)
	await _shot("07-stair", Vector3(-4.0, 1.7, -11.7), Vector3(0, 8.7, -27), 75)
	eye.start_attack(1)
	eye.advance_attack(eye.windup() + 0.01)
	eye.advance_attack(0.75)
	await _shot("08-beam", Vector3(7.15, 2.2, 7.6), Vector3(0, 3.0, -6), 74)
	eye.health.apply_damage(100000, Hitbox.BodyPart.BODY, stage.player, {"true_damage":true})
	await get_tree().create_timer(2.15).timeout
	var glass := stage.geometry.get_node("VioletCastle/CastleArchitecture/RoseWindow") as MeshInstance3D
	var moon := glass.material_override as ShaderMaterial
	var revealed := is_equal_approx(moon.get_shader_parameter("reveal"), 1.0)
	print("TRIBUNAL victory=", stage.boss_defeated, " shard=", is_instance_valid(stage.shard), " moon=", revealed)
	_failed = _failed or not (stage.boss_defeated and is_instance_valid(stage.shard) and revealed)
	await _shot("09-release", Vector3(0, 2.1, 12.4), Vector3(0, 6.3, -7), 72)
	print("TRIBUNAL: ", "FAIL" if _failed else "PASS")
	get_tree().quit(1 if _failed else 0)


func _shot(label: String, pos: Vector3, target: Vector3, fov: float) -> void:
	_camera.fov = fov
	_camera.look_at_from_position(pos, target)
	await _capture(label)


func _capture(label: String) -> void:
	for frame in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var shot := get_viewport().get_texture().get_image()
	var result := shot.save_jpg(_output.path_join(label + ".jpg"), 0.95)
	_failed = _failed or result != OK
	print("CAPTURE ", label, " ", error_string(result),
		" draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		" primitives=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
