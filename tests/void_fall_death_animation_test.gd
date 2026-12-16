extends Node
## Regression test and optional Forward+ visual proof for abyss fatal fall timing
## and exclusive PlayerDeathShatter (&"abyss") presentation:
## 1) Non-fatal fall (HP=80): loses 30 HP, returns to bridge, emits recovered.
## 2) Revive-protected fall (HP=20 with rescue hook): stays alive, returns to bridge.
## 3) Fatal fall (HP=25): stays in abyss (never teleports to bridge), plays overhead
##    abyss plunge + mid-air 56-shard crystal shatter + fadeout -> StasisHub(post_death).
## 4) Combat death (&"combat") preserves existing pullback/shatter behavior.
## 5) reduced_motion + early teardown cleanly restores Engine.time_scale.

var _checks := 0
var _failures := 0
var _proof_dir := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof-dir="):
			_proof_dir = arg.trim_prefix("--proof-dir=")
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	tree.create_timer(150.0).timeout.connect(func():
		print("TIMEOUT in void_fall_death_animation_test")
		tree.quit(2)
	)
	tree.current_scene = null
	if not _proof_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(_proof_dir)
		if DisplayServer.get_name() != "headless":
			DisplayServer.window_set_size(Vector2i(1280, 720))

	RunState.clear_fixture()
	RunDirector.randomize_realm_order = false
	MetaProgression.settle_run("void-fall-death-seed", 120, 0)

	if not _proof_dir.is_empty():
		await _test_fatal_abyss_fall_and_hub_transition(true)
	else:
		await _test_non_fatal_and_revive_protected_falls()
		await _test_fatal_abyss_fall_and_hub_transition(false)
		await _test_combat_death_behavior_preserved()
		await _test_reduced_motion_and_early_teardown()

	print("VOID FALL DEATH SUMMARY: %d checks, %d failed" % [_checks, _failures])
	if _failures == 0:
		print("ALL PASSED")
	tree.quit(0 if _failures == 0 else 1)


func _mount_fear_stage(seed_value: int) -> RealmStage:
	RunDirector.begin_run(seed_value)
	RunDirector.install_stage(load("res://maps/realms/fear_1.tscn") as PackedScene)
	var stage := RunDirector.current_stage as RealmStage
	await _physics_frames(5)
	if is_instance_valid(stage):
		if is_instance_valid(stage.selection):
			stage.selection.dismiss_for_transition()
		if is_instance_valid(stage.player):
			stage.player.health.invulnerable = false
			stage.player.health.dash_invulnerable = false
			stage.player.set_physics_process(false)
		for enemy in stage.enemies:
			if is_instance_valid(enemy):
				enemy.set_physics_process(false)
				enemy.set_process(false)
	return stage


func _cleanup_stage() -> void:
	var tree := get_tree()
	tree.paused = false
	Engine.time_scale = 1.0
	if is_instance_valid(RunDirector.current_stage):
		RunDirector.current_stage.queue_free()
	RunDirector.current_stage = null
	if is_instance_valid(tree.current_scene):
		tree.current_scene.queue_free()
	tree.current_scene = null
	RunDirector.active = false
	await _physics_frames(3)


func _test_non_fatal_and_revive_protected_falls() -> void:
	var stage := await _mount_fear_stage(6101)
	if not _check("fear stage mounts cleanly for non-fatal fall checks",
			is_instance_valid(stage) and is_instance_valid(stage.player)):
		return
	var player := stage.player
	var realm := stage.geometry as FearRealm
	var void_fall := realm.void_fall
	var counts := {"recovered": 0, "fatal": 0, "rescued": false}
	void_fall.recovered.connect(func(): counts.recovered += 1)
	void_fall.fatal_fall.connect(func(_b: Node3D): counts.fatal += 1)

	# Scenario 1: Non-fatal fall (HP=80 -> 50, returned to bridge).
	player.health.health = 80.0
	player.global_position = Vector3(3.4, -14.0, 2.5)
	await _physics_frames(5)
	_check("scenario 1: non-fatal fall deducts 30 HP (80 -> 50) without death",
		is_equal_approx(player.health.health, 50.0) and not player.health.is_dead() and not stage.fallen)
	_check("scenario 1: non-fatal fall returns player to bridge and emits recovered only",
		player.global_position.y > -1.0 and counts.recovered == 1 and counts.fatal == 0
		and not is_instance_valid(stage.death_shatter))

	# Wait out RealmVoid 0.3s cooldown.
	await _physics_frames(24)

	# Scenario 2: Revive-protected fall (HP=20 with rescue hook preventing death -> returns to bridge).
	var rescue_cb := func(_dealt: float, _part: int, _src: Node) -> void:
		if not counts.rescued and player.health.health <= 0.0:
			counts.rescued = true
			player.health.health = 45.0
	player.health.damaged.connect(rescue_cb)
	player.health.health = 20.0
	player.global_position = Vector3(3.4, -14.0, 2.5)
	await _physics_frames(5)
	player.health.damaged.disconnect(rescue_cb)
	_check("scenario 2: revive-protected fall prevents death and restores HP",
		counts.rescued and not player.health.is_dead() and is_equal_approx(player.health.health, 45.0)
		and not stage.fallen)
	_check("scenario 2: revived player returns to bridge with recovered signal and no death shatter",
		player.global_position.y > -1.0 and counts.recovered == 2 and counts.fatal == 0
		and not is_instance_valid(stage.death_shatter))

	await _cleanup_stage()


func _test_fatal_abyss_fall_and_hub_transition(capture_proof: bool) -> void:
	var stage := await _mount_fear_stage(6102)
	if not _check("fear stage mounts cleanly for fatal abyss fall check",
			is_instance_valid(stage) and is_instance_valid(stage.player)):
		return
	var tree := get_tree()
	var player := stage.player
	var realm := stage.geometry as FearRealm
	var void_fall := realm.void_fall
	var body := player.get_node("ShadowBody") as ProtagonistBody

	var counts := {"recovered": 0, "fatal": 0}
	void_fall.recovered.connect(func(): counts.recovered += 1)
	void_fall.fatal_fall.connect(func(_b: Node3D): counts.fatal += 1)

	# Place player over the open Fear chasm just beside the central bridge with real downward momentum.
	player.health.health = 25.0
	player.rotation = Vector3(0.0, deg_to_rad(-145.0), 0.0)
	player.velocity = Vector3(0.35, -9.5, 0.25)
	player.global_position = Vector3(3.6, -12.3, 3.2)
	await _physics_frames(3)

	var shatter := stage.death_shatter
	_check("scenario 3: fatal abyss fall kills player and emits fatal_fall (never recovered)",
		stage.fallen and player.health.is_dead()
		and counts.fatal == 1 and counts.recovered == 0
		and RunDirector.last_death_cause == &"abyss")
	_check("scenario 3: fatal fall keeps player in abyss (y <= -10.0) and never teleports to bridge",
		player.global_position.y <= -10.0)
	_check("scenario 3: PlayerDeathShatter activates exclusive abyss mode with full third-person body",
		is_instance_valid(shatter) and shatter.is_active() and shatter.is_abyss_fall()
		and body.third_person_visible and body.visible
		and is_instance_valid(shatter.camera) and tree.root.get_camera_3d() == shatter.camera)

	var y_start := player.global_position.y
	var fov_start := shatter.camera.fov
	var cam_above_start := shatter.camera.global_position.y > shatter._focus.y + 1.5
	var cam_looking_down := (-shatter.camera.global_basis.z).y < -0.25
	_check("scenario 3: abyss camera hovers overhead looking steeply down at falling player",
		cam_above_start and cam_looking_down)

	# Advance into PULLBACK plunge (~0.25s) and capture Shot 1 if proof enabled.
	await _physics_frames(14)
	var y_mid := player.global_position.y
	_check("scenario 3: player keeps descending in abyss while camera stays overhead and widens FOV",
		y_mid < y_start - 0.5 and y_mid <= -10.0
		and shatter.camera.global_position.y > shatter._focus.y + 1.5
		and shatter.camera.fov > fov_start)
	if capture_proof:
		await _save_shot("01_abyss_plunge_overhead.png")

	# Wait for mid-air SHATTER phase.
	var reached_shatter := await _wait_until(
		func() -> bool:
			return is_instance_valid(shatter) and shatter.phase == PlayerDeathShatter.Phase.SHATTER,
		180
	)
	var avg_y_shatter_start := _avg_piece_y(shatter)
	_check("scenario 3: mid-air abyss shatter spawns 56 un-frozen RigidBody3D shards in the abyss",
		reached_shatter and is_instance_valid(shatter)
		and shatter.pieces.size() == 56
		and shatter.pieces.all(func(p): return is_instance_valid(p) and p is RigidBody3D and not p.freeze)
		and avg_y_shatter_start <= -12.0
		and not body.visible)

	# Advance ~0.18s into mid-air shard explosion (Shot 2).
	await _physics_frames(11)
	if capture_proof:
		await _save_shot("02_abyss_midair_shatter.png")

	# Advance another ~0.25s and verify shards keep falling downward into the abyss.
	await _physics_frames(15)
	var avg_y_shatter_later := _avg_piece_y(shatter)
	_check("scenario 3: shattered crystal shards continue descending into the abyss",
		avg_y_shatter_later < avg_y_shatter_start - 0.8
		and shatter.camera.global_position.y > avg_y_shatter_later + 2.0)

	# Wait for AFTERMATH fadeout phase (Shot 3).
	var reached_aftermath := await _wait_until(
		func() -> bool:
			return is_instance_valid(shatter) and shatter.phase == PlayerDeathShatter.Phase.AFTERMATH,
		240
	)
	_check("scenario 3: abyss shatter enters AFTERMATH smooth fadeout", reached_aftermath)
	if capture_proof and reached_aftermath:
		await _physics_frames(10)
		await _save_shot("03_abyss_aftermath_sink.png")

	# Wait for completion -> automatic transition to StasisHub(post_death).
	var reached_hub := await _wait_until(
		func() -> bool:
			return tree.current_scene is StasisHub,
		300
	)
	var hub := tree.current_scene as StasisHub
	_check("scenario 3: abyss death completes cleanly and routes to StasisHub(post_death)",
		reached_hub and hub != null and hub.hub_reason == "post_death"
		and not tree.paused and is_equal_approx(Engine.time_scale, 1.0))

	await _cleanup_stage()


func _test_combat_death_behavior_preserved() -> void:
	var stage := await _mount_fear_stage(6103)
	if not _check("fear stage mounts cleanly for combat death regression check",
			is_instance_valid(stage) and is_instance_valid(stage.player)):
		return
	var tree := get_tree()
	var player := stage.player
	player.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, null, {"true_damage": true})
	await _physics_frames(3)
	var shatter := stage.death_shatter
	_check("scenario 4: combat death stays on standard combat shatter path (not abyss)",
		is_instance_valid(shatter) and shatter.is_active() and not shatter.is_abyss_fall())
	var reached_shatter := await _wait_until(
		func() -> bool:
			return is_instance_valid(shatter) and shatter.phase == PlayerDeathShatter.Phase.SHATTER,
		180
	)
	_check("scenario 4: combat death spawns 56 crystal shards and completes cleanly",
		reached_shatter and is_instance_valid(shatter) and shatter.pieces.size() == 56)
	var reached_hub := await _wait_until(
		func() -> bool:
			return tree.current_scene is StasisHub,
		300
	)
	_check("scenario 4: combat death routes cleanly to StasisHub",
		reached_hub and is_equal_approx(Engine.time_scale, 1.0))
	await _cleanup_stage()


func _test_reduced_motion_and_early_teardown() -> void:
	var stage := await _mount_fear_stage(6104)
	if not _check("fear stage mounts cleanly for reduced_motion and teardown check",
			is_instance_valid(stage) and is_instance_valid(stage.player)):
		return
	var player := stage.player
	player.reduced_motion = true
	player.health.health = 25.0
	player.global_position = Vector3(3.6, -12.5, 3.2)
	await _physics_frames(3)
	var shatter := stage.death_shatter
	_check("scenario 5: reduced_motion abyss death keeps overhead framing",
		is_instance_valid(shatter) and shatter.is_abyss_fall() and shatter._reduced_motion
		and shatter.camera.global_position.y > shatter._focus.y + 1.5)
	var reached_shatter := await _wait_until(
		func() -> bool:
			return is_instance_valid(shatter) and shatter.phase == PlayerDeathShatter.Phase.SHATTER,
		180
	)
	_check("scenario 5: reduced_motion disables shatter camera shake",
		reached_shatter and is_equal_approx(shatter._shake_amp, 0.0))
	# Force-free shatter mid-sequence to verify Engine.time_scale and audio cleanup.
	shatter.queue_free()
	await _physics_frames(3)
	_check("scenario 5: early teardown leaves Engine.time_scale at 1.0 with zero residue",
		not is_instance_valid(shatter) and is_equal_approx(Engine.time_scale, 1.0))
	await _cleanup_stage()


func _avg_piece_y(shatter: PlayerDeathShatter) -> float:
	if not is_instance_valid(shatter) or shatter.pieces.is_empty():
		return 0.0
	var total := 0.0
	var count := 0
	for p in shatter.pieces:
		if is_instance_valid(p):
			total += p.global_position.y
			count += 1
	return total / float(count) if count > 0 else 0.0


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	var path := _proof_dir.path_join(filename)
	img.save_png(path)
	print("CAPTURED: " + path)


func _wait_until(predicate: Callable, max_frames: int) -> bool:
	for _i in max_frames:
		if predicate.call():
			return true
		await get_tree().physics_frame
	return predicate.call()


func _physics_frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _check(label: String, passed: bool) -> bool:
	_checks += 1
	if not passed:
		_failures += 1
	print(("[%s] %s" % ["OK" if passed else "FAIL", label]))
	return passed
