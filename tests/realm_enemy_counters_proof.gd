extends Node3D
## Runtime Forward+ visual proof for:
## 1) docs/proof/realm-enemy-counters/sorrow_rework_live.png
##    Real res://maps/realms/sorrow_1.tscn (S3 Elegy Cloister water & rain lighting),
##    showing Sunken tidal burst (contracting caustic ring + lifted eruption),
##    Mourner 3-way SorrowWaterShear crescent blades + SorrowCry abyssal wave curtain,
##    and an active Sorrow whirlpool on the water nearby.
## 2) docs/proof/realm-enemy-counters/sloth_counters_wrath_live.png
##    Real res://maps/realms/wrath_1.tscn arena lighting, showing a rushing Wrath Piercer
##    entering a Sloth stasis field (SlothWave + SlothTimeField) and triggering the live
##    Sloth -> Wrath hard-brake counter (amber/frost crystal spires, SHADER_SLOTH_STASIS
##    shockwave ring, and 3D floating "克制刹停 +30%易伤" above the braked Piercer).

const SORROW_STAGE_SCENE := preload("res://maps/realms/sorrow_1.tscn")
const WRATH_STAGE_SCENE := preload("res://maps/realms/wrath_1.tscn")
const SORROW_ENEMY_SCENE := preload("res://actors/enemy/sorrow/sorrow_realm_enemy.tscn")
const WRATH_ENEMY_SCENE := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn")

const OUT_DIR := "res://docs/proof/realm-enemy-counters"


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	var out_abs := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(out_abs)

	var ok1 := await _capture_sorrow_rework(out_abs.path_join("sorrow_rework_live.png"))
	var ok2 := await _capture_sloth_counters_wrath(out_abs.path_join("sloth_counters_wrath_live.png"))
	MonumentOptics.set_sorrow_style_override("")

	print("REALM ENEMY COUNTERS PROOF: sorrow=%s sloth_vs_wrath=%s" % [str(ok1), str(ok2)])
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	OS.delay_msec(200)
	get_tree().quit(0 if (ok1 and ok2) else 1)


func _strip_stage_overlays(stage: Node) -> void:
	for n in stage.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	for n in stage.find_children("*", "TalentOrb", true, false):
		n.queue_free()
	for n in stage.find_children("*", "DoorRewardMarker", true, false):
		n.queue_free()
	for n in stage.find_children("*", "Enemy", true, false):
		n.queue_free()
	if stage is RealmStage:
		var rs := stage as RealmStage
		rs.set_physics_process(false)
		if is_instance_valid(rs.player):
			rs.player.hide()
			rs.player.set_physics_process(false)
			rs.player.set_process_input(false)
			rs.player.stats.set_modifier(&"proof_no_shield", {
				Stats.MAX_SHIELD: {"mul": 0.0},
				Stats.MAX_HEALTH: {"add": 9900.0},
			})
			rs.player.health.health = rs.player.health.max_health


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _capture_sorrow_rework(output_path: String) -> bool:
	MonumentOptics.set_sorrow_style_override("S3")
	var stage := SORROW_STAGE_SCENE.instantiate() as RealmStage
	stage.rest_room = false
	add_child(stage)
	await _frames(4)
	_strip_stage_overlays(stage)

	var realm := stage.geometry as SorrowRealm
	var player := stage.player
	# Place hidden target player in foreground-right so Mourner fires its 3-way
	# SorrowWaterShear fan diagonally across the mirror water toward the viewer.
	player.position = Vector3(3.2, 0.0, 7.6)
	realm.clear_whirlpools()

	# Spawn an active whirlpool on open water right in the midground
	var wp_spot := realm.spawn_whirlpool(Vector3(-0.3, 0.0, 1.4), 2.7, 18.0)
	if wp_spot == Vector3.INF:
		wp_spot = realm.spawn_whirlpool(Vector3(0.0, 0.0, 2.5), 2.5, 18.0)

	# Sunken on the left-midground, actively releasing tidal burst + contracting caustic ring
	var sunken := SORROW_ENEMY_SCENE.instantiate() as SorrowRealmEnemy
	sunken.variant = 1
	sunken.position = Vector3(-3.3, 0.0, -1.2)
	sunken.arena = realm
	stage.add_child(sunken)
	sunken.setup(player, [])
	sunken.set_physics_process(false)
	sunken.look_at(Vector3(player.position.x, sunken.position.y, player.position.z), Vector3.UP)

	# Mourner on the right-midground, firing 3-way SorrowWaterShear + SorrowCry wave curtain
	var mourner := SORROW_ENEMY_SCENE.instantiate() as SorrowRealmEnemy
	mourner.variant = 2
	mourner.position = Vector3(2.8, 0.0, -2.4)
	mourner.arena = realm
	stage.add_child(mourner)
	mourner.setup(player, [])
	mourner.set_physics_process(false)
	mourner.look_at(Vector3(player.position.x, mourner.position.y, player.position.z), Vector3.UP)

	var cam := Camera3D.new()
	cam.fov = 52.0
	stage.add_child(cam)
	cam.position = Vector3(-0.4, 3.85, 8.9)
	cam.look_at(Vector3(-0.2, 0.85, -1.4), Vector3.UP)
	cam.current = true

	# Let rain, water reflections, and whirlpool vortex develop cleanly
	await _frames(48)
	realm.add_ripple(wp_spot if wp_spot != Vector3.INF else Vector3(-0.3, 0.0, 1.4), 2.0)

	# Trigger Mourner's real 3-way SorrowWaterShear crescent fan + SorrowCry curtain
	mourner.release_cry()
	# Spawn Sunken's contracting caustic telegraph ring (mid-charge visual) AND real tidal eruption
	var telegraph := RealmCounterVfx.spawn_tidal_telegraph(stage, sunken.global_position, SorrowRealmEnemy.TIDAL_RADIUS * 0.88, 1.2)
	if telegraph != null and telegraph.has_method("set_progress"):
		telegraph.call("set_progress", 0.68)
	sunken.release_tidal_burst()

	# Advance ~10 physics frames so the 3 crescent blades fan across water, cry curtain expands,
	# and tidal water eruption rises cleanly above water surface via BoonVfxStyle.surface_y().
	await _frames(10)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw

	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(output_path)
	print("SHOT 1 (sorrow_rework_live): err=%d size=%dx%d shears=%d tidal=%d wp=%d" % [
		err, img.get_width(), img.get_height(), mourner.shear_count, sunken.tidal_bursts, realm.active_whirlpool_count()])

	stage.queue_free()
	await _frames(4)
	return err == OK


func _capture_sloth_counters_wrath(output_path: String) -> bool:
	var stage := WRATH_STAGE_SCENE.instantiate() as RealmStage
	stage.rest_room = false
	add_child(stage)
	await _frames(4)
	_strip_stage_overlays(stage)

	var player := stage.player
	player.position = Vector3(0.0, 0.0, 9.0)

	# Place rushing Wrath Piercer in the unobstructed central corridor of the Wrath kiln
	var piercer := WRATH_ENEMY_SCENE.instantiate() as WrathRealmEnemy
	piercer.variant = WrathRealmEnemy.Variant.PIERCER
	piercer.position = Vector3(0.0, 0.0, -2.5)
	stage.add_child(piercer)
	piercer.setup(player, [])
	piercer.health.max_health = 300.0
	piercer.health.health = 300.0
	piercer.attack_phase = WrathRealmEnemy.Attack.RUSH
	piercer.attack_left = 1.4
	piercer.locked_direction = Vector3(0.0, 0.0, 1.0)
	piercer.look_at(Vector3(0.0, piercer.position.y, 6.0), Vector3.UP)

	var cam := Camera3D.new()
	cam.fov = 50.0
	stage.add_child(cam)
	cam.position = Vector3(-1.45, 2.85, 5.25)
	cam.look_at(Vector3(0.0, 1.25, -0.6), Vector3.UP)
	cam.current = true

	# Let Piercer rush forward briefly so motion & arena lighting settle
	await _frames(8)

	# Spawn live Sloth stasis field (SlothTimeField + SlothWave SHADER_SLOTH_STASIS) right at Piercer's feet
	var brake_pos := piercer.global_position
	var time_field := SlothTimeField.new()
	time_field.recluse_wave = false
	time_field.reach = 3.6
	stage.add_child(time_field)
	time_field.global_position = Vector3(brake_pos.x, brake_pos.y + 0.02, brake_pos.z)
	time_field.show_active(0.45, 3.2, 2.6)

	var wave := SlothWave.spawn(stage, Vector3(brake_pos.x, brake_pos.y + 0.03, brake_pos.z), 3.4, 1.2, false)
	# Trigger real Sloth -> Wrath hard-brake counter: spawns crystal spires,
	# SHADER_SLOTH_STASIS shockwave ring, and floating 3D "克制刹停 +30%易伤" label!
	piercer.set_external_slow(&"sloth_stasis_field", 0.45)

	# Advance ~8 physics frames so crystal spires rise to peak height, shockwave ring glows brightly,
	# and the 3D floating counter text sits crisply above the braked Piercer.
	await _frames(8)
	cam.look_at(Vector3(brake_pos.x, 1.30, brake_pos.z), Vector3.UP)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw

	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(output_path)
	print("SHOT 2 (sloth_counters_wrath_live): err=%d size=%dx%d brakes=%d phase=%d wave_valid=%s" % [
		err, img.get_width(), img.get_height(), piercer.sloth_brakes, piercer.attack_phase, str(is_instance_valid(wave))])

	stage.queue_free()
	await _frames(4)
	return err == OK
