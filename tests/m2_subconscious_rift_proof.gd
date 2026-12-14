extends Node
## Visual proof generator for M2-4 Subconscious Rift (1280x720 real Godot renderer):
## 1) m2_rift_portal_approach.png — Combat room floor-torn Subconscious Rift portal + interact prompt (HP > 20).
## 2) m2_rift_portal_low_hp_reject.png — Low-HP (<= 20) rejection feedback & crimson warning prompt.
## 3) m2_rift_picker_dual_cards.png — Quiet shattered-mirror Rift room with 3-pick-1 Dual-Segment RiftPicker UI.
## 4) m2_rift_hud_curse_and_transform.png — Main combat HUD top curse pill + Rift transformation banner.
## 5) m2_rift_build_inspector_tab.png — Tab BuildInspector showing active Rift curse + completed permanent blessings.

var _out_dir := ""
var _saved := 0


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("user://m2_subconscious_rift_proof")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	await get_tree().process_frame
	get_tree().current_scene = null

	await _shot_combat_portal_and_reject()
	await _shot_rift_room_and_picker()
	await _shot_hud_curse_transform_and_tab()

	RunDirector.reset_run()
	print("M2-4 RIFT PROOF SAVED %d PNGs to %s" % [_saved, _out_dir])
	get_tree().quit(0 if _saved == 6 else 1)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame
	for _i in 3:
		await get_tree().process_frame


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _out_dir.path_join(filename)
	var err := img.save_png(path)
	if err == OK:
		_saved += 1
		print("SAVED %s (%dx%d)" % [path, img.get_width(), img.get_height()])
	else:
		push_error("Failed saving %s: %d" % [path, err])


func _shot_combat_portal_and_reject() -> void:
	RunDirector.reset_run()
	var stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.room_index = 0
	stage.room_type = RunDirector.ROOM_TYPE_COMBAT
	stage.rift_portal_enabled = true
	stage.skip_entry_reward = true
	stage.configure_run(0, [], [], 85.0, [])
	add_child(stage)
	await _frames(6)

	# Clear room enemies so the ground-torn portal is unlocked and crisp in sightline.
	while not stage.cleared:
		for e in stage.enemies.duplicate():
			if is_instance_valid(e):
				var h: Health = e.get("health") as Health
				if h != null and not h.is_dead():
					h.apply_damage(99999.0, Hitbox.BodyPart.BODY)
		await _frames(3)
		if stage.cleared or (stage.living_enemies() == 0 and not stage.has_pending_waves()):
			break
	stage.player.health.health = 85.0
	stage.player.set_physics_process(false)
	var p_pos := stage.rift_portal.global_position
	stage.player.global_position = p_pos + Vector3(0.0, 0.1, 3.35)
	stage.player.aim_at(p_pos + Vector3(0.0, 1.35, 0.0))
	stage.rift_portal.refresh_for_player(stage.player)
	await _frames(6)
	await _save_shot("m2_rift_portal_approach.png")

	# Shot 2: Drop player HP to 18 (<= 20) and trigger rejection banner + crimson portal state.
	stage.player.health.health = 18.0
	stage.rift_portal.refresh_for_player(stage.player)
	stage.request_rift_interact()
	await _frames(6)
	await _save_shot("m2_rift_portal_low_hp_reject.png")

	stage.queue_free()
	await _frames(3)


func _shot_rift_room_and_picker() -> void:
	RunDirector.reset_run()
	var stage := preload("res://maps/realms/sloth_rest.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.rest_room = false
	stage.shop_room = false
	stage.rift_room = true
	stage.room_type = RunDirector.ROOM_TYPE_RIFT
	stage.room_index = 1
	stage.rerolls_remaining = 2
	stage.skip_entry_reward = true
	stage.configure_exit_doors([
		{"room_index": 2, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.FEAR), "is_miniboss": false, "label": "归返主线"},
	])
	stage.configure_run(0, [], [], 65.0, [])
	add_child(stage)
	await _frames(6)

	stage.player.set_physics_process(false)
	stage.player.global_position = Vector3(0.0, 0.1, 4.6)
	stage.player.aim_at(Vector3(0.0, 1.55, -2.0))
	await _frames(6)
	await _save_shot("m2_rift_sanctuary_chamber.png")

	# Open the dual-segment 3-pick-1 RiftPicker with 3 representative tiers (Rare, Epic, Legendary).
	var showcase_offers: Array[Dictionary] = [
		{
			"curse_id": "dash_overload",
			"rooms_left": 2,
			"initial_rooms": 2,
			"blessing_id": "shattered_gun_soul",
			"tier": RiftManager.TIER_RARE,
		},
		{
			"curse_id": "stagnant_pulse",
			"rooms_left": 3,
			"initial_rooms": 3,
			"blessing_id": "runaway_pulse",
			"tier": RiftManager.TIER_EPIC,
		},
		{
			"curse_id": "blind_reticle",
			"rooms_left": 3,
			"initial_rooms": 3,
			"blessing_id": "immortal_echo",
			"tier": RiftManager.TIER_LEGENDARY,
		},
	]
	stage.open_rift_picker(showcase_offers)
	for _i in 6:
		await get_tree().process_frame
	await _save_shot("m2_rift_picker_dual_cards.png")

	if is_instance_valid(stage.rift_selection):
		stage.rift_selection.call("close")
	stage.queue_free()
	await _frames(3)


func _shot_hud_curse_transform_and_tab() -> void:
	RunDirector.reset_run()
	var stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.room_index = 1
	stage.room_type = RunDirector.ROOM_TYPE_COMBAT
	stage.rift_portal_enabled = false
	stage.skip_entry_reward = true
	stage.configure_run(0, [], [], 90.0, [])
	add_child(stage)
	await _frames(6)

	for e in stage.enemies:
		if is_instance_valid(e):
			e.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.player.global_position = Vector3(0.0, 0.1, 10.0)
	stage.player.aim_at(Vector3(0.0, 2.0, -6.0))

	# Equip one active curse ("⚡ 冲刺过载 · 剩 2 房 → 碎镜枪魂 +50%") and trigger one transformation banner!
	var rm := stage.player.boons.rift
	rm.accept_offer({
		"curse_id": "dash_overload",
		"rooms_left": 2,
		"initial_rooms": 2,
		"blessing_id": "shattered_gun_soul",
		"tier": RiftManager.TIER_RARE,
	})
	rm.accept_offer({
		"curse_id": "fragile_shell",
		"rooms_left": 1,
		"initial_rooms": 2,
		"blessing_id": "void_stride",
		"tier": RiftManager.TIER_COMMON,
	})
	# Clear 1 room -> fragile_shell zeroes & transforms into void_stride, dash_overload becomes 1 (set back to 2 for exact HUD preview).
	rm.on_combat_room_cleared("proof_clear_1", "combat")
	rm.active_rift_curses[0]["rooms_left"] = 2
	stage.hud._refresh_rift_curses()
	await _frames(5)
	await _save_shot("m2_rift_hud_curse_and_transform.png")

	# Also grant immortal_echo so Tab BuildInspector shows active curse + multiple completed blessings!
	rm.grant_completed_blessing("immortal_echo", RiftManager.TIER_LEGENDARY, "blind_reticle")
	stage.player.set_physics_process(true)
	var opened := stage.hud.inspector.try_open()
	if not opened:
		push_error("BuildInspector failed to open in proof!")
	stage.hud.inspector.modulate.a = 1.0
	for _i in 6:
		await get_tree().process_frame
	# Scroll BuildInspector down so the Subconscious Rift section is front-and-center.
	var scroll: ScrollContainer = null
	for node in stage.hud.inspector.find_children("*", "ScrollContainer", true, false):
		scroll = node as ScrollContainer
		break
	if scroll != null:
		scroll.scroll_vertical = 320
	for _i in 6:
		await get_tree().process_frame
	stage.hud.inspector.modulate.a = 1.0
	await _save_shot("m2_rift_build_inspector_tab.png")

	stage.hud.inspector.close()
	stage.queue_free()
	await _frames(3)
