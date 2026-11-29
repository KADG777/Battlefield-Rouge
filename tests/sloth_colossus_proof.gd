extends Node3D
## Posed with the real combat clock in the production Sloth boss room.
const ARENA := preload("res://maps/realms/sloth_boss.tscn")
const OUTPUT := "res://docs/proof/sloth-colossus-clock"

var _boss: SlothColossus
var _sculpture: SlothColossusVisual
var _failed := false

func _ready() -> void:
	var room := ARENA.instantiate() as RealmStage
	add_child(room)
	_boss = room.enemies[0] as SlothColossus
	_sculpture = _boss.visual as SlothColossusVisual
	_boss.set_physics_process(false)
	room.player.set_physics_process(false)
	room.player.set_process_input(false)
	room.player.health.invulnerable = true
	room.hud.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var camera := Camera3D.new()
	camera.fov = 47.0
	add_child(camera)
	camera.position = _boss.position + _boss.basis * Vector3(3.7, 2.55, -7.95)
	camera.look_at(_boss.global_position + Vector3.UP * 2.45)
	camera.current = true
	await _capture("01-sleeping", "rest")
	_boss.start_attack(4)
	await _wait_until(func() -> bool: return _boss.hibernating and _sculpture._closed > 0.99)
	await _capture("02-hibernation", "hibernation")

	_boss.health.apply_damage(200.0, Hitbox.BodyPart.BODY, room.player)
	await _wait_until(func() -> bool: return not _boss.hibernating and _sculpture._closed < 0.01)
	_boss.health.apply_damage(_boss.health.max_health * 0.52, Hitbox.BodyPart.BODY, room.player,
		{"true_damage": true})
	# This diagnostic holds the boss AI between attacks.
	_boss.stagger_left = 0.0
	await _wait_until(func() -> bool: return _boss.boss_phase == 2 and _sculpture._rise > 0.99)
	_boss.start_attack(0)
	await _wait_until(func() -> bool: return _sculpture._pendulum.rotation.x > 0.87)
	await _capture("03-awakened", "phase 2 windup")

	_boss.active_attack.cancel()
	_boss.active_attack = null
	_boss.start_attack(2)
	await _wait_until(func() -> bool: return _boss.active_attack.phase == 1)
	await _capture("04-clock-ray", "clock ray")

	room.queue_free()
	for i in 5:
		await RenderingServer.frame_post_draw
	get_tree().quit(1 if _failed else 0)

func _wait_until(condition: Callable) -> void:
	for i in 260:
		if condition.call():
			return
		await get_tree().physics_frame
	_failed = true

func _capture(label: String, state: String) -> void:
	await RenderingServer.frame_post_draw
	var output := ProjectSettings.globalize_path(OUTPUT)
	DirAccess.make_dir_recursive_absolute(output)
	var result := get_viewport().get_texture().get_image().save_jpg(output.path_join(label + ".jpg"), 0.93)
	print("COLOSSUS NATIVE %s: image=%d pose=%s phase=%d shell=%.2f rise=%.2f pendulum=%.2f" % [
		label, result, state, _boss.boss_phase, _sculpture._closed, _sculpture._rise, _sculpture._pendulum.rotation.x])
	_failed = _failed or result != OK
