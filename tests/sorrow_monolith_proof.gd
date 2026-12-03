extends Node3D
## Native screenshots use the production campaign scene and its combat clock.
const OUTPUT := "res://docs/proof/sorrow-song-whale"
var camera := Camera3D.new()
var failed := false

func _ready() -> void:
	var stage := preload("res://maps/realms/sorrow_boss.tscn").instantiate() as RealmStage
	add_child(stage)
	var boss := stage.boss as SorrowMonolith
	var figure := boss.visual as SorrowMonolithVisual
	stage.hud.hide()
	stage.player.hide()
	stage.player.set_physics_process(false)
	boss.action_left = 60.0
	boss.set_physics_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	add_child(camera)
	camera.environment = (stage.geometry as SorrowRealm).mirror_environment
	camera.current = true
	if "--attack-proof" in OS.get_cmdline_user_args():
		await _capture_attacks(boss,stage.player)
		stage.queue_free()
		await get_tree().process_frame
		get_tree().quit(1 if failed else 0)
		return
	_view(Vector3(0,2.15,15.3),Vector3(0,4.6,-9),67)
	await _capture("01-entrance")
	_view(Vector3(-9.2,2.25,-13.8),Vector3(1.8,7.5,-38),72)
	await _capture("06-flooded-hall")
	_view(Vector3(-12.3,3.45,9.4),Vector3(-6.0,0.50,4.7),54)
	await _capture("07-fallen-shaft")
	_view(Vector3(4.0,4.15,17.55),Vector3(8.3,0.95,13.8),54)
	await _capture("08-mosaic")
	_view(Vector3(12.2,4.3,-1.5),Vector3(7.15,0.38,-5.0),52)
	await _capture("09-fan-stairs")
	_view(Vector3(-11.5,3.65,-9.1),Vector3(-6.65,0.67,-13.12),54)
	await _capture("10-column-capital")
	_view(boss.to_global(Vector3(13.7,3.8,-5.1)),boss.to_global(Vector3(0,1.45,0.2)),55)
	await _capture("02-whale")
	_view(boss.to_global(Vector3(6.65,3.14,-4.74)),boss.to_global(Vector3(1.5,2.16,-3.45)),43)
	await _capture("05-eye")
	boss.set_physics_process(true)
	_view(boss.to_global(Vector3(13.7,3.8,-5.1)),boss.to_global(Vector3(0,1.45,0.2)),55)
	boss.begin_move(SorrowMonolith.Move.CRY)
	for i in 100:
		if figure._song >= 0.82:
			break
		await get_tree().physics_frame
	failed = failed or figure._song < 0.82
	await _capture("03-song")
	boss.start_submerge()
	for i in 40:
		if figure._sink > 0.40:
			break
		await get_tree().physics_frame
	failed = failed or not boss.submerged
	await _capture("04-dive")
	stage.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if failed else 0)

func _capture_attacks(boss: SorrowMonolith, player: Player) -> void:
	player.recover_from_fall(Vector3(0,0.05,6))
	boss.set_physics_process(true)
	boss.begin_move(SorrowMonolith.Move.TIDE)
	_view(Vector3(12,3.2,10.0),Vector3(0,2.1,-5.0),70)
	for i in 130:
		if boss.tides_released > 0:
			break
		await get_tree().physics_frame
	failed = failed or boss.tides_released != 1
	for i in 31:
		await get_tree().physics_frame
	await _capture("11-giant-wave")
	boss._clear_owned()
	boss.start_submerge()
	_view(Vector3(8,3.2,10.0),Vector3(0,1.6,4.5),67)
	for i in 100:
		if is_instance_valid(boss.tell) and boss.submerge_left < 0.65:
			break
		await get_tree().physics_frame
	failed = failed or not is_instance_valid(boss.tell)
	await _capture("12-breach-warning")
	_view(Vector3(10.5,4.1,13.2),Vector3(0,2.9,5.0),69)
	for i in 115:
		if boss.breaches_released == 1 and boss._breach_elapsed >= 0.23:
			break
		await get_tree().physics_frame
	failed = failed or boss.breaches_released != 1
	await _capture("13-breaching-whale")

func _view(eye: Vector3, aim: Vector3, angle: float) -> void:
	camera.global_position = eye
	camera.look_at(aim)
	camera.fov = angle

func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var folder := ProjectSettings.globalize_path(OUTPUT)
	DirAccess.make_dir_recursive_absolute(folder)
	var err := get_viewport().get_texture().get_image().save_jpg(folder.path_join(label+".jpg"),0.92)
	failed = failed or err!=OK
	print("WHALE NATIVE ",label," ",error_string(err))
