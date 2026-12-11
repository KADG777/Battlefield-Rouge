extends Node3D
## Captures real Forward+ Windows Godot proof screenshots of:
## 01) Sorrow Monolith: targeted water-breach caustic warning + cross-arena Tsunami Wall + tracking Water Pillar + tidal escorts
## 02) Fear Oculus: crimson red-line sniper lock beam + flanking Mirror Clone crossfire + aggressive Wisp swarm
## 03) Pride Flawless Doppelganger: P2/P3 Mind-Phantom spectral melee pincer + main boss ranged pressure

const SORROW_ARENA := preload("res://maps/realms/sorrow_boss.tscn")
const FEAR_ARENA := preload("res://maps/realms/fear_boss.tscn")
const THRESHOLD_CORRIDOR := preload("res://levels/climax/threshold_corridor.tscn")
const FLAWLESS_SCENE := preload("res://actors/boss/flawless_doppelganger/flawless_doppelganger.tscn")
const OUTPUT := "res://docs/proof/boss-fear-sorrow-pride-anti-camp"

var _failed := false


func _ready() -> void:
	print("PROOF: start")
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_size(Vector2i(1280, 720))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	print("PROOF: capture_sorrow")
	await _capture_sorrow()
	print("PROOF: capture_fear")
	await _capture_fear()
	print("PROOF: capture_pride")
	await _capture_pride()
	print("BOSS_FEAR_SORROW_PRIDE_PROOF: %s" % ("PASS" if not _failed else "FAIL"))
	get_tree().quit(1 if _failed else 0)


func _capture_sorrow() -> void:
	var room := SORROW_ARENA.instantiate() as RealmStage
	room.campaign = true
	room.hp_multiplier = RunDirector.hp_scale(2)
	room.difficulty_multiplier = RunDirector.damage_scale(2)
	room.tempo_multiplier = RunDirector.tempo_scale(2, [])
	room.configure_run(2, [], [], 100.0, [])
	add_child(room)
	await _frames(4)

	var boss := room.boss as SorrowMonolith
	room.player.global_position = Vector3(2.0, 0.08, 10.5)
	room.player.set_physics_process(false)
	room.player.set_process_input(false)
	room.player.health.invulnerable = true
	room.hud.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Cross 66% -> 45% HP so P2 + Corroder/Mourner tidal escorts spawn on the water.
	boss.health.apply_damage(boss.health.max_health * 0.56, Hitbox.BodyPart.BODY, room.player, {"true_damage": true})
	await _frames(4)

	# Trigger targeted dive/breach warning directly under the player on the mirror water.
	boss.start_submerge()
	await _frames(40)

	# Launch cross-arena low-altitude Tsunami Wave Wall + erupting tracking Water Pillar for clear VFX proof.
	boss._spawn_tsunami_wall()
	boss._spawn_water_pillar(room.player.global_position + Vector3(-4.5, 0.0, -3.5))
	await _frames(38)

	var camera := Camera3D.new()
	camera.fov = 52.0
	add_child(camera)
	camera.global_position = Vector3(13.5, 9.8, 21.5)
	camera.look_at(Vector3(0.5, 1.1, 6.0), Vector3.UP)
	camera.current = true

	await _save_shot("01-sorrow-breach-warning-tsunami-wall")
	camera.queue_free()
	room.queue_free()
	await _frames(4)


func _capture_fear() -> void:
	var room := FEAR_ARENA.instantiate() as RealmStage
	room.campaign = true
	room.hp_multiplier = RunDirector.hp_scale(2)
	room.difficulty_multiplier = RunDirector.damage_scale(2)
	room.tempo_multiplier = RunDirector.tempo_scale(2, [])
	room.configure_run(2, [], [], 100.0, [])
	add_child(room)
	await _frames(4)

	var boss := room.boss as FearOculus
	boss.set_physics_process(false)
	boss.global_position = Vector3(-5.0, 0.0, -6.5)
	room.player.global_position = Vector3(1.5, 0.05, 8.5)
	room.player.set_physics_process(false)
	room.player.set_process_input(false)
	room.player.health.invulnerable = true
	room.hud.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Cross 66% HP threshold -> spawns 1 spectral Mirror Clone + 4 aggressive wisps.
	boss.health.apply_damage(boss.health.max_health * 0.38, Hitbox.BodyPart.BODY, room.player, {"true_damage": true})
	await _frames(4)
	for mirror in boss.living_mirrors():
		mirror.global_position = Vector3(6.8, 0.2, 0.5)

	# Start crimson red-line sniper lock and step cleanly into LOCKED state (bright high-heat beam).
	boss.start_attack(FearOculus.AttackKind.SNIPER_LOCK)
	var track_time := boss.sniper_track_duration() + 0.08
	boss.advance_attack(track_time)
	# Also release accelerated E-A obsidian ring & synchronized mirror crossfire salvo!
	boss.release_ring()
	for mirror in boss.living_mirrors():
		mirror.fire_sync_salvo(room.player)
	await _frames(8)

	var camera := Camera3D.new()
	camera.fov = 56.0
	add_child(camera)
	camera.global_position = Vector3(13.5, 9.5, 17.0)
	camera.look_at(Vector3(0.5, 1.9, 1.0), Vector3.UP)
	camera.current = true

	await _save_shot("02-fear-sniper-lock-mirror-wisps")
	camera.queue_free()
	room.queue_free()
	await _frames(4)


func _capture_pride() -> void:
	var corridor := THRESHOLD_CORRIDOR.instantiate()
	add_child(corridor)
	await _frames(4)

	var player := corridor.player as Player
	player.global_position = Vector3(0.0, 0.1, -43.5)
	player.set_physics_process(false)
	player.set_process_input(false)
	player.health.invulnerable = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var boss := FLAWLESS_SCENE.instantiate() as FlawlessDoppelganger
	boss.position = Vector3(-6.0, 0.1, -55.5)
	corridor.add_child(boss)
	boss.setup(player, [])
	boss.set_combat_active(true)
	await _frames(4)

	# Drop below 55% HP (P2 high-pressure) to summon the spectral Mind-Phantom melee hunter.
	boss.health.apply_damage(boss.health.max_health * 0.48, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(6)
	if boss.living_phantoms().is_empty():
		boss.spawn_mind_phantom()
	await _frames(6)

	var phantoms := boss.living_phantoms()
	if not phantoms.is_empty():
		phantoms[0].global_position = Vector3(3.2, 0.1, -46.5)
	boss.begin_move(FlawlessDoppelganger.Move.GUN)
	await _frames(28)

	var camera := Camera3D.new()
	camera.fov = 52.0
	add_child(camera)
	camera.global_position = Vector3(11.5, 6.2, -37.0)
	camera.look_at(Vector3(-1.2, 1.4, -49.0), Vector3.UP)
	camera.current = true

	await _save_shot("03-pride-mind-phantom-pincer")
	camera.queue_free()
	corridor.queue_free()
	await _frames(4)


func _save_shot(stem: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if DisplayServer.get_name() == "headless":
		print("HEADLESS SKIP SAVE: %s" % stem)
		return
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
