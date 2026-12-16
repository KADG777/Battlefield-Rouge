extends Node
## Native Vulkan GPU visual proof for:
##   01_opening_entry_orb_before_combat.png - Room 1 entry: physical TalentOrb in front of player, 0 enemies, no auto popup
##   02_room_clear_hitstop_crystal_pulse.png - Hades-style last-kill hitstop peak: octagonal crystal shockwave + obsidian vignette
##   03_orb_crystallize_rise_in_front.png   - Post-hitstop crystallization ritual: rising geode + 8-sided prism veil + octagonal floor sigil + splinters
##   04_orb_settled_crystal_ready.png       - Settled faceted obsidian TalentOrb in front of player with HUD interact prompt

const STAGE_SCENE := preload("res://maps/realms/sloth_1.tscn")

var _out_dir := "res://docs/proof/hades-boon-orb-spawn"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.begins_with("res://") or _out_dir.begins_with("user://"):
		_out_dir = ProjectSettings.globalize_path(_out_dir)
	if DisplayServer.get_name() == "headless":
		push_error("hades_boon_orb_spawn_proof requires a native GPU display")
		get_tree().quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_out_dir) != OK:
		push_error("Cannot create output directory: " + _out_dir)
		get_tree().quit(1)
		return

	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	get_viewport().size = Vector2i(1280, 720)
	print("GPU Adapter: %s" % RenderingServer.get_video_adapter_name())
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	await _frames(6)

	# ------------------------------------------------------------------
	# Shot 1: Opening Room 1 Entry TalentOrb (no popup, 0 enemies yet)
	# ------------------------------------------------------------------
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(2042, false)
	RunDirector.order.assign([0, 1, 2, 3])
	var opening_stage := STAGE_SCENE.instantiate() as RealmStage
	opening_stage.campaign = true
	opening_stage.depth = 0
	opening_stage.room_index = 0
	opening_stage.skip_entry_reward = false
	add_child(opening_stage)
	await _frames(6)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	opening_stage.player.weapon.set_process(false)
	opening_stage.player.melee.set_process(false)
	# Let the opening orb finish assembling & settle cleanly in front of the player.
	await _advance_sim(1.85)
	if is_instance_valid(opening_stage.talent_orb):
		opening_stage.player.aim_at(opening_stage.talent_orb.global_position)
	await _frames(6)
	_save_png(await _grab_frame(), "01_opening_entry_orb_before_combat.png")
	opening_stage.queue_free()
	await _frames(4)

	# ------------------------------------------------------------------
	# Shots 2-4: Combat Room Clear Hitstop -> Rising Crystal Ritual -> Settled Orb
	# ------------------------------------------------------------------
	var stage := STAGE_SCENE.instantiate() as RealmStage
	stage.campaign = true
	stage.depth = 0
	stage.room_index = 0
	stage.skip_entry_reward = true
	add_child(stage)
	await _frames(6)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	stage.player.weapon.set_process(false)
	stage.player.melee.set_process(false)
	# Position player cleanly in the open central nave facing north (-Z).
	stage.player.global_position = Vector3(0.0, 0.08, 6.2)
	stage.player.rotation = Vector3.ZERO
	stage.player._pitch = -0.05
	stage.player._apply_look()
	await _frames(6)

	# Clear all enemies and stage a real final-kill impact burst right ahead.
	var accent := DoorRewardMarker.color_for(stage.realm)
	var kill_spot := Vector3(0.0, 0.95, 1.8)
	for actor in stage.enemies:
		if is_instance_valid(actor):
			actor.queue_free()
	stage.enemies.clear()
	CrystalBurst.spawn(stage, kill_spot, stage.realm, &"shatter")
	if is_instance_valid(stage.hud) and is_instance_valid(stage.hud.room_clear_feedback):
		stage.hud.room_clear_feedback.set_preview_state(0.30, accent, 1.08)
	stage.player.add_view_shake(1.35, -0.055, 0.62, true)
	await _frames(4)
	_save_png(await _grab_frame(), "02_room_clear_hitstop_crystal_pulse.png")

	# Clear preview pulse and any leftover shatter rings before spawning the TalentOrb.
	if is_instance_valid(stage.hud) and is_instance_valid(stage.hud.room_clear_feedback):
		stage.hud.room_clear_feedback.cancel()
	for child in stage.get_children():
		if child is CrystalBurst:
			child.queue_free()
	await _frames(2)
	stage.cleared = true
	stage._spawn_talent_orb(RealmStage.OrbRole.CLEAR)
	# Capture mid-rise crystal prism + octagonal floor sigil + converging dark obsidian facets.
	await _advance_sim(0.62)
	if is_instance_valid(stage.talent_orb):
		stage.player.aim_at(stage.talent_orb.global_position - Vector3.UP * 0.12)
	await _frames(3)
	_save_png(await _grab_frame(), "03_orb_crystallize_rise_in_front.png")

	# Let crystallization complete and step inside interact range so [ F ] prompt reads clearly.
	await _advance_sim(1.35)
	if is_instance_valid(stage.talent_orb):
		var orb_pos := stage.talent_orb.global_position
		stage.player.global_position = Vector3(orb_pos.x, 0.08, orb_pos.z + 1.95)
		stage.player.aim_at(orb_pos - Vector3.UP * 0.05)
	await _frames(6)
	_save_png(await _grab_frame(), "04_orb_settled_crystal_ready.png")

	HitStop.restore()
	stage.queue_free()
	await _frames(2)
	print("HADES BOON ORB SPAWN PROOF: DONE (4 captures in %s)" % _out_dir)
	get_tree().quit(0)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _advance_sim(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, false).timeout
	await _frames(2)


func _grab_frame() -> Image:
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _save_png(img: Image, filename: String) -> void:
	var full_path := _out_dir.path_join(filename)
	var err := img.save_png(full_path)
	if err == OK:
		print("  [shot] saved %s (%dx%d)" % [full_path, img.get_width(), img.get_height()])
	else:
		push_error("Failed to save %s (err=%d)" % [full_path, err])
