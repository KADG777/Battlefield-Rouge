extends Node
## Regression test and optional native visual proof for:
## 1) Player death -> third-person pullback & 56-shard crystal shatter (no death popup / no restart)
## 2) Automatic direct return to StasisHub with RunState/MetaProgression settled cleanly
## 3) StasisHub third-person shard reassembly -> smooth transition back to first-person view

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
		print("TIMEOUT in death_shatter_reassembly_test")
		tree.quit(2)
	)
	tree.current_scene = null
	if not _proof_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(_proof_dir)
		if DisplayServer.get_name() != "headless":
			DisplayServer.window_set_size(Vector2i(1280, 720))

	RunState.clear_fixture()
	RunDirector.randomize_realm_order = false
	MetaProgression.settle_run("death-shatter-seed", 120, 0)

	await _test_campaign_death_to_hub_reassembly()
	if _proof_dir.is_empty():
		await _test_non_death_hub_entry_is_immediate()
		await _test_zone_director_death_skips_run_end()

	print("SUMMARY: %d checks, %d failed" % [_checks, _failures])
	if _failures == 0:
		print("ALL PASSED")
	tree.quit(0 if _failures == 0 else 1)


func _test_campaign_death_to_hub_reassembly() -> void:
	var tree := get_tree()
	RunDirector.begin_run(404)
	RunDirector.install_stage(load(RunDirector.scene_path()) as PackedScene)
	var stage := RunDirector.current_stage as RealmStage
	await _physics_frames(4)
	if not _check("campaign stage mounts cleanly", stage != null and is_instance_valid(stage.player)):
		return

	var player := stage.player
	var body := player.get_node("ShadowBody") as ProtagonistBody
	# Disable any initial entry boon prompt occlusion and face open space so shots are clear.
	if is_instance_valid(stage.selection):
		stage.selection.dismiss_for_transition()
	player.health.invulnerable = false
	player.health.dash_invulnerable = false

	# Trigger lethal combat damage twice to verify idempotency.
	player.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, null, {"true_damage": true})
	player.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, null, {"true_damage": true})
	await _physics_frames(2)

	var shatter := stage.death_shatter
	_check("death starts PlayerDeathShatter without showing death popup or RunEnd",
		stage.fallen and is_instance_valid(shatter) and shatter.is_active()
		and not stage.hud._death_panel.visible and not stage.hud._death_backdrop.visible
		and stage.hud.cinematic_hidden
		and stage.get_children().all(func(n: Node): return not n.has_signal("restart_pressed")))
	_check("death locks player input, hides weapons, shows full third-person body, and switches camera",
		player.cinematic_locked and not player.weapon.visible and not player.melee.visible
		and body.third_person_visible
		and is_instance_valid(shatter.camera)
		and tree.root.get_camera_3d() == shatter.camera)
	_check("death settles meta progression and clears active_run immediately",
		RunDirector._dead and not MetaProgression.has_active_run())

	# Pressing R during death must NOT restart the stage.
	var r_ev := InputEventKey.new()
	r_ev.physical_keycode = KEY_R
	r_ev.pressed = true
	Input.parse_input_event(r_ev)
	await _physics_frames(2)
	_check("pressing R during death does not restart combat", RunDirector.current_stage == stage and RunDirector._dead)

	# Wait for SHATTER phase (56 crystal rigid shards flying outward).
	var reached_shatter := await _wait_until(
		func() -> bool:
			return is_instance_valid(shatter) and shatter.phase == PlayerDeathShatter.Phase.SHATTER,
		240
	)
	_check("death transitions into SHATTER with 56 crystal RigidBody3D pieces",
		reached_shatter and is_instance_valid(shatter)
		and shatter.pieces.size() == 56
		and shatter.pieces.all(func(p): return is_instance_valid(p) and p is RigidBody3D and not p.freeze)
		and not body.visible)

	# Advance ~0.18s into the shatter explosion for a dramatic mid-air shard burst shot.
	await _physics_frames(11)
	if not _proof_dir.is_empty():
		await _save_shot("01_death_third_person_shatter.png")

	# Wait for shatter completion -> automatic direct transition into StasisHub.
	var reached_hub := await _wait_until(
		func() -> bool:
			return tree.current_scene is StasisHub,
		360
	)
	if not _check("death shatter automatically routes directly into StasisHub", reached_hub):
		return

	var hub := tree.current_scene as StasisHub
	_check("post-death hub carries post_death reason and clean time_scale/pause",
		hub.hub_reason == "post_death" and not tree.paused
		and is_equal_approx(Engine.time_scale, 1.0)
		and not RunDirector.active and not RunDirector._dead)

	var reassembly := hub.reassembly
	if not _check("post-death hub starts third-person HubBodyReassembly with 56 shards",
		is_instance_valid(reassembly) and reassembly.is_active()
		and reassembly.pieces.size() == 56
		and is_instance_valid(reassembly.camera)
		and tree.root.get_camera_3d() == reassembly.camera
		and hub.player.cinematic_locked
		and not hub._hub_ui.visible):
		return

	# Wait for mid-convergence (~62% into CONVERGE) so the converging humanoid silhouette is unmistakable.
	var prev_allow_pause := PauseMenu.allow_headless
	PauseMenu.allow_headless = true
	var esc_ev := InputEventKey.new()
	esc_ev.physical_keycode = KEY_ESCAPE
	esc_ev.pressed = true
	Input.parse_input_event(esc_ev)
	await _physics_frames(2)
	_check("pressing ESC during hub reassembly does not silently pause or freeze",
		not tree.paused and is_instance_valid(hub._pause_menu) and not hub._pause_menu.is_open())

	var reached_converge := await _wait_until(
		func() -> bool:
			return (is_instance_valid(reassembly)
				and reassembly.phase == HubBodyReassembly.Phase.CONVERGE
				and reassembly.elapsed >= HubBodyReassembly.CONVERGE_DURATION * 0.62),
		240
	)
	_check("hub shards actively converge toward protagonist spawn", reached_converge)
	if not _proof_dir.is_empty():
		await _save_shot("02_hub_third_person_reassembly.png")

	# Wait for SOLIDIFY (complete body visible in third person before camera glide).
	var reached_solidify := await _wait_until(
		func() -> bool:
			return is_instance_valid(reassembly) and reassembly.phase == HubBodyReassembly.Phase.SOLIDIFY,
		240
	)
	var hub_body := hub.player.get_node("ShadowBody") as ProtagonistBody
	_check("reassembly solidifies complete protagonist body in third person",
		reached_solidify and hub_body.visible and hub_body.third_person_visible)

	# Wait for CAMERA_RETURN -> COMPLETE (first-person view restored & controls unlocked).
	var reassembly_done := await _wait_until(
		func() -> bool:
			return is_instance_valid(reassembly) and reassembly.phase == HubBodyReassembly.Phase.COMPLETE,
		240
	)
	await _physics_frames(4)
	_check("reassembly finishes smoothly back into first-person camera and unlocks controls",
		reassembly_done and not hub.is_reassembling()
		and tree.root.get_camera_3d() == hub.player.view_camera
		and not hub.player.cinematic_locked
		and hub_body.visible and not hub_body.third_person_visible
		and hub._hub_ui.visible
		and is_equal_approx(Engine.time_scale, 1.0)
		and not tree.paused
		and hub.player.view_forward().dot(Vector3.FORWARD) > 0.98)
	_check("pause menu is re-enabled after hub reassembly completes",
		is_instance_valid(hub._pause_menu)
		and hub._pause_menu.process_mode == Node.PROCESS_MODE_ALWAYS)
	PauseMenu.allow_headless = prev_allow_pause

	if not _proof_dir.is_empty():
		await _save_shot("03_hub_first_person_restored.png")

	hub.queue_free()
	tree.current_scene = null
	await _physics_frames(2)


func _test_non_death_hub_entry_is_immediate() -> void:
	var tree := get_tree()
	var hub := (load("res://levels/stasis_hub/stasis_hub.tscn") as PackedScene).instantiate() as StasisHub
	hub.hub_reason = "title"
	tree.root.add_child(hub)
	tree.current_scene = hub
	await _physics_frames(3)
	var body := hub.player.get_node("ShadowBody") as ProtagonistBody
	_check("non-death hub entry skips reassembly and starts immediately controllable in first person",
		not hub.is_reassembling() and hub.reassembly == null
		and tree.root.get_camera_3d() == hub.player.view_camera
		and not hub.player.cinematic_locked
		and not body.third_person_visible
		and hub._hub_ui.visible)
	hub.queue_free()
	tree.current_scene = null
	await _physics_frames(2)


func _test_zone_director_death_skips_run_end() -> void:
	var tree := get_tree()
	RunState.clear_fixture()
	RunState.start_new_run()
	var scene := (load(RunState.ZONE_SCENES[0]) as PackedScene).instantiate()
	tree.root.add_child(scene)
	tree.current_scene = scene
	await _physics_frames(3)
	var director := scene.get_node("ZoneDirector") as ZoneDirector
	if is_instance_valid(director.selection):
		director.selection.dismiss_for_transition()
		director.selection = null
		tree.paused = false
	var player := director.get("_player") as Player
	player.health.invulnerable = false
	player.health.dash_invulnerable = false
	player.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, null, {"true_damage": true})
	await _physics_frames(2)
	_check("ZoneDirector death never spawns RunEnd popup and starts death shatter",
		director.get_children().all(func(n: Node): return not n.has_signal("restart_pressed"))
		and is_instance_valid(director.death_shatter) and director.death_shatter.is_active()
		and RunState.buffs.is_empty() and RunState.boons.is_empty())
	var routed := await _wait_until(func() -> bool: return tree.current_scene is StasisHub, 360)
	var standalone_hub := tree.current_scene as StasisHub
	_check("ZoneDirector death shatter routes directly to post-death StasisHub",
		routed and standalone_hub != null and standalone_hub.hub_reason == "post_death")
	if standalone_hub != null:
		await _wait_until(func() -> bool: return not standalone_hub.is_reassembling(), 360)
		standalone_hub.confirm_armory_pickup(false)
		standalone_hub._request_departure()
		var departed := await _wait_until(
			func() -> bool:
				return tree.current_scene != null and tree.current_scene.get_node_or_null("ZoneDirector") != null,
			120
		)
		_check("standalone post-death StasisHub departs cleanly without softlock", departed)
	if is_instance_valid(tree.current_scene):
		tree.paused = false
		tree.current_scene.queue_free()
		tree.current_scene = null
	await _physics_frames(2)


func _save_shot(filename: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for _i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var out_path := _proof_dir.path_join(filename)
	var err := img.save_png(out_path)
	_check("native visual proof saved: %s" % out_path, err == OK)


func _wait_until(predicate: Callable, max_physics_frames: int) -> bool:
	for _i in max_physics_frames:
		if bool(predicate.call()):
			return true
		await get_tree().physics_frame
	return bool(predicate.call())


func _physics_frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _check(label: String, ok: bool) -> bool:
	_checks += 1
	if not ok:
		_failures += 1
	print("  [%s] %s" % ["ok" if ok else "FAIL", label])
	return ok
