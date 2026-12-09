extends Node3D
## Behavioral test for Fear laser aim Panic (zero-damage control inversion)
## on FearRealmEnemy (Watcher), FearOculus boss, Player/Dash, and RealmHUD.

var checks := 0
var failures := 0
var output := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			output = arg.trim_prefix("--out=")
	if not output.is_empty() and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_size(Vector2i(1280, 720))
	await _run_checks()
	get_tree().paused = false
	_release_move_inputs()
	for child in get_children():
		_stop_audio(child)
		child.queue_free()
	await get_tree().process_frame
	OS.delay_msec(150)
	await get_tree().process_frame
	print("FEAR PANIC LASER: %s (%d checks, %d failures)" % ["ALL PASSED" if failures == 0 else "FAIL", checks, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _run_checks() -> void:
	await _test_watcher_and_player_controls()
	await _test_oculus_beam_and_death_clear()
	await _test_realm_hud_feedback()


func _test_watcher_and_player_controls() -> void:
	var arena := Node3D.new()
	add_child(arena)
	_add_floor(arena, Vector3(40.0, 1.0, 40.0))

	var player := preload("res://actors/player/player.tscn").instantiate() as Player
	player.position = Vector3(0.0, 0.02, 0.0)
	arena.add_child(player)
	player.stats.set_modifier(&"test_no_shield", {Stats.MAX_SHIELD: {"mul": 0.0}})
	player.set_process_unhandled_input(false)
	player.rotation.y = 0.0
	player._pitch = 0.0
	player._apply_look()

	var watcher := preload("res://actors/enemy/fear/fear_realm_enemy.tscn").instantiate() as FearRealmEnemy
	watcher.variant = FearRealmEnemy.Variant.WATCHER
	# 反向操作现在只有精英会放，所以这条测试要把它标成精英。
	watcher.is_elite = true
	watcher.position = Vector3(10.0, 0.02, 0.0)
	arena.add_child(watcher)
	watcher.setup(player, [])
	watcher.set_physics_process(false)
	await _frames(4)

	# 1. Baseline non-panicked movement
	var baseline_z := await _sample_move_delta(player, &"move_forward", 12)
	check("normal move_forward advances toward -Z", baseline_z.z < -0.3)
	var baseline_x := await _sample_move_delta(player, &"move_right", 12)
	check("normal move_right strafes toward +X", baseline_x.x > 0.3)

	# 2. Watcher aim laser applies Panic with zero damage
	_reset_player_at(player, Vector3(0.0, 0.02, 0.0))
	await _frames(2)
	var hp_before := player.health.health
	var shield_before := player.health.shield_points
	check("watcher starts aim cast", watcher.start_attack())
	watcher.advance_attack(0.2)
	check("watcher aim laser deals zero damage", is_equal_approx(player.health.health, hp_before) and is_equal_approx(player.health.shield_points, shield_before))
	check("watcher aim laser triggers player Panic control inversion", player.is_controls_inverted() and player.panic_remaining() > 0.5)

	# 3. Inverted WASD directions during Panic
	var panic_fwd := await _sample_move_delta(player, &"move_forward", 12)
	check("panicked move_forward moves backward (+Z)", panic_fwd.z > 0.3)
	_refresh_watcher_panic(player, watcher)
	var panic_back := await _sample_move_delta(player, &"move_back", 12)
	check("panicked move_back moves forward (-Z)", panic_back.z < -0.3)
	_refresh_watcher_panic(player, watcher)
	var panic_left := await _sample_move_delta(player, &"move_left", 12)
	check("panicked move_left strafes right (+X)", panic_left.x > 0.3)
	_refresh_watcher_panic(player, watcher)
	var panic_right := await _sample_move_delta(player, &"move_right", 12)
	check("panicked move_right strafes left (-X)", panic_right.x < -0.3)

	# 4. Inverted Dash direction during Panic
	_refresh_watcher_panic(player, watcher)
	_reset_player_at(player, Vector3(0.0, 0.02, 0.0))
	await _frames(2)
	var dash_start := player.global_position
	Input.action_press(&"move_right")
	var dashed := player.dash.try_dash()
	await _frames(14)
	Input.action_release(&"move_right")
	check("panicked dash with move_right dashes left (-X)", dashed and (player.global_position.x - dash_start.x) < -1.0)

	# 5. Mouse look stays non-inverted during Panic (real _unhandled_input in windowed mode; headless fallback only)
	_refresh_watcher_panic(player, watcher)
	var prev_mouse_mode := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var use_headless_fallback := DisplayServer.get_name() == "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	player.rotation.y = 0.0
	player._pitch = 0.0
	if use_headless_fallback:
		player.apply_look_delta(Vector2(24.0, -10.0))
	else:
		var motion_panic := InputEventMouseMotion.new()
		motion_panic.relative = Vector2(24.0, -10.0)
		player._unhandled_input(motion_panic)
	var yaw_panic := player.rotation.y
	var pitch_panic := player._pitch
	player.realm_effects.clear_all()
	player.rotation.y = 0.0
	player._pitch = 0.0
	if use_headless_fallback:
		player.apply_look_delta(Vector2(24.0, -10.0))
	else:
		var motion_normal := InputEventMouseMotion.new()
		motion_normal.relative = Vector2(24.0, -10.0)
		player._unhandled_input(motion_normal)
	var yaw_normal := player.rotation.y
	var pitch_normal := player._pitch
	Input.mouse_mode = prev_mouse_mode
	check("mouse look yaw and pitch are unaffected by Panic", absf(yaw_normal) > 0.001 and absf(pitch_normal) > 0.001 and is_equal_approx(yaw_panic, yaw_normal) and is_equal_approx(pitch_panic, pitch_normal))

	# 5b. Overlapping panic sources with different durations report fraction from the latest-expiring source
	player.realm_effects.clear_all()
	player.set_realm_effect(&"panic_long", {"duration": 2.0, "invert_controls": true})
	await _frames(108) # ~1.8s elapsed, ~0.2s left on panic_long
	player.set_realm_effect(&"panic_short", {"duration": 1.0, "invert_controls": true})
	var frac_overlap := player.realm_effects.panic_fraction()
	await _frames(18) # ~0.3s elapsed: panic_long expired, panic_short ~0.7s left
	var frac_after := player.realm_effects.panic_fraction()
	check("overlapping panic sources use dominant source duration without rebound", frac_overlap > 0.90 and frac_after < frac_overlap and frac_after > 0.55)
	player.realm_effects.clear_all()

	# 6. Continuous aim refreshes timer; leaving aim lets Panic expire and restores movement
	_reset_player_at(player, Vector3(0.0, 0.02, 0.0))
	await _frames(2)
	watcher.attack_elapsed = -1.0
	watcher.attack_cooldown = 0.0
	watcher.start_attack()
	watcher.advance_attack(0.1)
	await _frames(45) # ~0.75s at 60fps
	var decayed := player.panic_remaining()
	# 反转自己会过期，而 8 秒免疫仍在走——这才是新的正确状态。
	# 这一发打中了：反转正在生效，同时 8 秒免疫已经挂上并开始倒数。
	check("a landed flip starts the 8s immunity window", player.is_controls_inverted() and player.realm_effects.panic_immunity > 0.0)
	watcher.advance_attack(0.1)
	var refreshed := player.panic_remaining()
	# 8 秒内置冷却：这一发不会再刷新计时，所以只能持平或更短。
	check("continued aim cannot refresh the panic timer (8s immunity)", refreshed <= decayed + 0.01)
	watcher.attack_elapsed = -1.0
	await _frames(105) # ~1.75s -> past duration
	check("panic expires automatically after leaving laser aim", not player.is_controls_inverted() and is_equal_approx(player.panic_remaining(), 0.0))
	var recovered_fwd := await _sample_move_delta(player, &"move_forward", 12)
	check("movement returns to normal (-Z) after panic expires", recovered_fwd.z < -0.3)

	# 7. Solid WORLD cover blocks aim laser Panic
	_reset_player_at(player, Vector3(0.0, 0.02, 0.0))
	var wall := _add_wall(arena, Vector3(5.0, 2.0, 0.0), Vector3(0.8, 5.0, 6.0))
	await _frames(3)
	watcher.attack_elapsed = -1.0
	watcher.attack_cooldown = 0.0
	watcher.start_attack()
	watcher.advance_attack(0.2)
	check("solid cover blocks watcher aim laser panic", not player.is_controls_inverted())
	wall.queue_free()
	await _frames(3)

	# 7b. Time-stop / stun hides Watcher aim line and resets panic tint
	_reset_player_at(player, Vector3(0.0, 0.02, 0.0))
	await _frames(2)
	watcher.attack_elapsed = -1.0
	watcher.attack_cooldown = 0.0
	watcher.start_attack()
	watcher.advance_attack(0.2)
	watcher.boon_time_scale = 0.0
	watcher._physics_process(0.05)
	check("time-stopped watcher hides aim line and resets panic tint", not watcher._line.visible and watcher._line_material.albedo_color == FearRealmEnemy.LOCK_COLOR_IDLE)
	watcher.boon_time_scale = 1.0

	# 8. Watcher firing phase still deals normal damage
	_reset_player_at(player, Vector3(0.0, 0.02, 0.0))
	player.set_physics_process(false)
	hp_before = player.health.health
	watcher.attack_elapsed = -1.0
	watcher.attack_cooldown = 0.0
	watcher.start_attack()
	watcher.advance_attack(watcher.windup() + 0.05)
	await _frames(35)
	check("watcher firing phase deals normal projectile damage", watcher.shots_fired >= 1 and player.health.health < hp_before)

	_stop_audio(arena)
	arena.queue_free()
	await _frames(2)


func _test_oculus_beam_and_death_clear() -> void:
	var bench := preload("res://tests/fear_oculus_bench.tscn").instantiate()
	add_child(bench)
	var player: Player = bench.player
	var boss: FearOculus = bench.boss
	player.position = Vector3(0.0, 0.02, 8.0)
	player.set_physics_process(false)
	player.dash.set_physics_process(false)
	player.stats.set_modifier(&"test_no_shield", {Stats.MAX_SHIELD: {"mul": 0.0}})
	boss.set_physics_process(false)
	await _frames(4)

	# 9. Boss beam aim phase (attack_kind 1, phase 0) applies Panic with zero damage
	var hp_before := player.health.health
	boss.start_attack(1)
	boss.advance_attack(0.2)
	check("oculus beam aim phase deals zero damage", boss.phase == 0 and is_equal_approx(player.health.health, hp_before))
	check("oculus beam aim phase triggers player Panic", player.is_controls_inverted() and player.panic_remaining() > 0.5)
	if not output.is_empty() and DisplayServer.get_name() != "headless":
		player.aim_at(boss.eye_position())
		await _capture("02-oculus-beam-aim-panic")

	# 10. Cover blocks Oculus aim laser Panic
	player.realm_effects.clear_all()
	var wall := _add_wall(bench, Vector3(0.0, 3.0, 0.0), Vector3(6.0, 7.0, 0.6))
	await _frames(3)
	boss.start_attack(1)
	boss.advance_attack(0.2)
	check("solid cover blocks oculus beam aim panic", not player.is_controls_inverted())
	wall.queue_free()
	await _frames(3)

	# 10b. Time-stop / stun hides Oculus aim beam and resets panic tint
	boss.start_attack(1)
	boss.advance_attack(0.2)
	boss.boon_time_scale = 0.0
	boss._physics_process(0.05)
	check("time-stopped oculus hides aim beam and resets panic tint", not boss._beam.visible and boss._beam_material.albedo_color == FearOculus.BEAM_COLOR_DEFAULT)
	boss.boon_time_scale = 1.0

	# 11. Boss beam firing phase (phase 1) driven through advance_attack deals normal damage
	boss.start_attack(1)
	boss.advance_attack(boss.windup() + 0.02)
	hp_before = player.health.health
	for _step in 75:
		if boss.phase != 1:
			break
		boss.advance_attack(1.0 / 60.0)
	check("oculus beam active firing phase deals normal damage via advance_attack", player.health.health < hp_before)

	# 12. Player death clears Panic immediately
	boss.start_attack(1)
	boss.advance_attack(0.2)
	check("panic active before player death", player.is_controls_inverted())
	player.health.apply_damage(10000.0, Hitbox.BodyPart.BODY, boss, {"true_damage": true})
	await _frames(2)
	check("player death clears Panic immediately", not player.is_controls_inverted())

	_stop_audio(bench)
	bench.queue_free()
	await _frames(2)


func _test_realm_hud_feedback() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(19140)
	var stage := load(RunDirector.scene_path()).instantiate() as RealmStage
	add_child(stage)
	await _frames(6)
	for enemy in stage.enemies:
		enemy.set_physics_process(false)
	if is_instance_valid(stage.selection):
		var picker := stage.selection
		if picker._offered.is_empty():
			picker._skip_empty()
		else:
			picker._choose(picker._offered[0])
			picker.confirm_replacement(true)
	await _frames(3)
	var hud: RealmHUD = stage.hud
	check("HUD panic banner hidden before panic", hud != null and hud._panic_banner != null and not hud._panic_banner.visible)
	stage.player.set_realm_effect(&"test_panic", {"duration": 1.4, "invert_controls": true})
	for _i in 12:
		await get_tree().process_frame
	check("HUD panic banner and vignette appear during panic", hud._panic_banner.visible and hud._panic_overlay.visible and hud._panic_title.text.contains("恐慌") and hud._panic_title.text.contains("反转"))
	await _capture("01-fear-panic-hud")
	stage.player.clear_realm_effect(&"test_panic")
	for _i in 120:
		if not hud._panic_overlay.visible:
			break
		await get_tree().process_frame
	check("HUD panic banner and vignette hide after panic clears", not hud._panic_banner.visible and not hud._panic_overlay.visible)
	_stop_audio(stage)
	stage.queue_free()
	await _frames(2)


func _refresh_watcher_panic(player: Player, watcher: FearRealmEnemy) -> void:
	_reset_player_at(player, Vector3(0.0, 0.02, 0.0))
	watcher.attack_elapsed = -1.0
	watcher.attack_cooldown = 0.0
	watcher.start_attack()
	watcher.advance_attack(0.1)


func _reset_player_at(player: Player, pos: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.cancel_forced_movement()
	player.position = pos
	player.rotation.y = 0.0
	player._pitch = 0.0
	player._apply_look()


func _sample_move_delta(player: Player, action: StringName, ticks: int) -> Vector3:
	_reset_player_at(player, Vector3(0.0, 0.02, 0.0))
	await _frames(2)
	var start := player.global_position
	Input.action_press(action)
	await _frames(ticks)
	Input.action_release(action)
	await _frames(2)
	return player.global_position - start


func _add_floor(parent: Node3D, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = CollisionLayers.WORLD
	body.position = Vector3(0.0, -size.y * 0.5, 0.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	return body


func _add_wall(parent: Node3D, pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = CollisionLayers.WORLD
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	return body


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _release_move_inputs() -> void:
	for action in [&"move_forward", &"move_back", &"move_left", &"move_right"]:
		Input.action_release(action)


func _capture(filename: String) -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless":
		return
	for _i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(output)
	var err := get_viewport().get_texture().get_image().save_png(output.path_join(filename + ".png"))
	check("native capture " + filename, err == OK)


func _stop_audio(node: Node) -> void:
	if node is AudioStreamPlayer or node is AudioStreamPlayer3D:
		node.stop()
		node.stream = null
	for child in node.get_children():
		_stop_audio(child)


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
	print("%s %s" % ["PASS" if passed else "FAIL", label])
