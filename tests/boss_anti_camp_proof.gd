extends Node3D
## Captures real Forward+ Windows Godot proof screenshots of:
## 01) Sloth Colossus: long-range Gravity Anchor Well + Predictive Heavy Cannon + Shield Pylons & Tethers
## 02) Wrath Spire: straight-line locked flame dash + landing cinder fan + summoned Piercers

const SLOTH_ARENA := preload("res://maps/realms/sloth_boss.tscn")
const WRATH_ARENA := preload("res://maps/realms/wrath_boss.tscn")
const OUTPUT := "res://docs/proof/boss-depth-scaling-anti-camp"

var _failed := false


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	await _capture_sloth()
	await _capture_wrath()
	print("BOSS_ANTI_CAMP_PROOF: %s" % ("PASS" if not _failed else "FAIL"))
	get_tree().quit(1 if _failed else 0)


func _capture_sloth() -> void:
	var room := SLOTH_ARENA.instantiate() as RealmStage
	room.campaign = true
	room.hp_multiplier = RunDirector.hp_scale(2)
	room.difficulty_multiplier = RunDirector.damage_scale(2)
	room.tempo_multiplier = RunDirector.tempo_scale(2, [])
	room.configure_run(2, [], [], 100.0, [])
	add_child(room)
	await _frames(4)

	var boss := room.boss as SlothColossus
	boss.set_physics_process(false)
	room.player.set_physics_process(false)
	room.player.set_process_input(false)
	room.player.health.invulnerable = true
	room.hud.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Position player at 19m (>18m old safe zone) and trigger 70% Shield Pylons.
	room.player.global_position = boss.global_position + Vector3(0.0, 0.0, 19.0)
	boss.health.apply_damage(boss.health.max_health * 0.32, Hitbox.BodyPart.BODY, room.player, {"true_damage": true})
	await _frames(4)

	# Trigger a pylon outward shockwave pulse + Sloth kind 5 (Gravity Well + Heavy Cannon).
	for child in room.get_children():
		if child is SlothShieldPylon:
			(child as SlothShieldPylon).pulse_timer = 0.02
	boss.start_attack(5)
	await _frames(62)

	var camera := Camera3D.new()
	camera.fov = 52.0
	add_child(camera)
	camera.global_position = boss.global_position + Vector3(13.5, 11.5, 22.5)
	camera.look_at(boss.global_position + Vector3(0.0, 1.8, 7.5), Vector3.UP)
	camera.current = true

	await _save_shot("01-sloth-gravity-well-pylons")
	camera.queue_free()
	room.queue_free()
	await _frames(4)


func _capture_wrath() -> void:
	var room := WRATH_ARENA.instantiate() as RealmStage
	room.campaign = true
	room.hp_multiplier = RunDirector.hp_scale(2)
	room.difficulty_multiplier = RunDirector.damage_scale(2)
	room.tempo_multiplier = RunDirector.tempo_scale(2, [])
	room.configure_run(2, [], [], 100.0, [])
	add_child(room)
	await _frames(4)

	var boss := room.boss as WrathSpire
	boss.global_position = Vector3(-4.0, 0.05, -7.0)
	room.player.global_position = Vector3(5.0, 0.05, 11.0)
	room.player.set_physics_process(false)
	room.player.set_process_input(false)
	room.player.health.invulnerable = true
	room.hud.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Cross 65% HP to summon 2 flanking Piercers.
	boss.health.apply_damage(boss.health.max_health * 0.38, Hitbox.BodyPart.BODY, room.player, {"true_damage": true})
	await _frames(4)

	# Trigger single straight-line VORTEX dash and shift player laterally so player cleanly evades the lane.
	boss.begin_move(WrathSpire.Move.VORTEX)
	var wait := 0
	while boss.dash_fan_bursts < 1 and wait < 140:
		if wait == 24:
			room.player.global_position = Vector3(-6.0, 0.05, 9.0)
		await get_tree().physics_frame
		wait += 1
	await _frames(6)

	var camera := Camera3D.new()
	camera.fov = 52.0
	add_child(camera)
	camera.global_position = Vector3(13.5, 11.0, 16.5)
	camera.look_at(boss.global_position.lerp(room.player.global_position, 0.45) + Vector3.UP * 1.2, Vector3.UP)
	camera.current = true

	await _save_shot("02-wrath-zigzag-dash-fan-piercers")
	camera.queue_free()
	room.queue_free()
	await _frames(4)


func _save_shot(stem: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		push_error("Empty viewport capture for " + stem)
		_failed = true
		return
	var path := ProjectSettings.globalize_path(OUTPUT.path_join(stem + ".png"))
	var err := image.save_png(path)
	if err != OK:
		push_error("Failed saving %s (err=%d)" % [path, err])
		_failed = true
		return
	print("SHOT SAVED: %s (%dx%d)" % [path, image.get_width(), image.get_height()])


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame
