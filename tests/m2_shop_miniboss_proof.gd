extends Node
## Visual proof generator for M2-2 (1280x720 real Godot renderer):
## 1) m2_shop_gallery_approach.png — Crown Supply Shop: 3 black-gold pedestals,
##    proximity title/price label + HUD buy plaque, and 2 immediately unlocked exit doors.
## 2) m2_shop_sold_out_state.png — Post-purchase sold-out pedestal state + updated Mind Dust.
## 3) m2_miniboss_shielded_elite.png — Miniboss trial room with 1.6x shielded elite champion,
##    twin gold-cyan halo, and enhanced overhead health/shield bar + nameplate.
## 4) m2_miniboss_rare_reward_ui.png — Miniboss clear RARE+ BoonPicker UI.
## 5) m2_miniboss_double_resonance_ui.png — Miniboss clear Double Resonance (Lv+2) ResonancePicker UI.

var _out_dir := ""
var _saved := 0


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("user://m2_shop_miniboss_proof")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	await get_tree().process_frame
	get_tree().current_scene = null

	await _shot_shop_rooms()
	await _shot_miniboss_combat_and_rewards()

	RunDirector.reset_run()
	print("M2-2 PROOF SAVED %d PNGs to %s" % [_saved, _out_dir])
	get_tree().quit(0 if _saved == 5 else 1)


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


func _shot_shop_rooms() -> void:
	RunDirector.reset_run()
	RunDirector.add_mind_dust(260)

	var stage := preload("res://maps/realms/sloth_rest.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.rest_room = false
	stage.shop_room = true
	stage.room_type = RunDirector.ROOM_TYPE_SHOP
	stage.room_index = 2
	stage.skip_entry_reward = true
	stage.shop_offer_options = {
		"override_offers": [
			ShopPedestal.ItemKind.BOON,
			ShopPedestal.ItemKind.VITALITY,
			ShopPedestal.ItemKind.HEAL,
		],
	}
	stage.configure_exit_doors([
		{"room_index": 3, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.WRATH), "is_miniboss": false},
		{"room_index": 3, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.RESONANCE), "is_miniboss": false},
	])
	stage.configure_run(0, [], [], 68.0, [])
	add_child(stage)
	await _frames(6)

	stage.player.set_physics_process(false)
	# Stand just inside proximity/interact range of the center pedestal (0, 0, -3.0)
	# so all 3 black-gold pedestals + 2 unlocked exit doors + HUD buy plaque are visible in one shot.
	stage.player.position = Vector3(0.0, 0.1, 0.45)
	stage.player.aim_at(Vector3(0.0, 1.95, -8.5))
	await _frames(8)
	await _save_shot("m2_shop_gallery_approach.png")

	# Purchase the center pedestal (VITALITY 125) and right pedestal (HEAL 60) ->
	# center & right turn sold-out, left stays active, Mind Dust drops 260 -> 75, 2 doors stay open.
	stage.purchase_shop_pedestal(1)
	stage.purchase_shop_pedestal(2)
	# Step back slightly to frame all 3 pedestals (1 active + 2 sold-out) and both unlocked exit doors.
	stage.player.position = Vector3(0.0, 0.1, 3.8)
	stage.player.aim_at(Vector3(0.0, 2.0, -9.0))
	await _frames(28)
	await _save_shot("m2_shop_sold_out_state.png")

	stage.queue_free()
	await _frames(3)


func _shot_miniboss_combat_and_rewards() -> void:
	RunDirector.reset_run()
	RunDirector.add_mind_dust(120)
	var fear_core := load("res://buffs/resources/fear/gaze_pierce.tres") as BoonData
	var wrath_core := load("res://buffs/resources/wrath/wrath_blade_sweep.tres") as BoonData
	var sloth_core := load("res://buffs/resources/sloth/sloth_dash_ripple.tres") as BoonData

	# 1) Shielded Elite Miniboss combat presentation (Sloth courtyard for bright Ultra-1 lighting)
	var stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.room_index = RunDirector.ROOM_BRANCH
	stage.room_type = RunDirector.ROOM_TYPE_MINIBOSS
	stage.is_miniboss = true
	stage.room_reward = int(DoorRewardMarker.Reward.FEAR)
	stage.skip_entry_reward = true
	stage.configure_run(1, [], [], 100.0, [fear_core, wrath_core, sloth_core], {
		fear_core.id: 1,
		wrath_core.id: 1,
		sloth_core.id: 1,
	})
	add_child(stage)
	await _frames(8)

	stage.player.set_physics_process(false)
	var champ := stage.miniboss_champion
	if is_instance_valid(champ):
		champ.set_physics_process(false)
		champ.position = Vector3(0.0, 0.1, 4.0)
		champ.rotation.y = 0.0
		# Place two escorts flanking left & right for visual scale comparison
		var escort_idx := 0
		for e in stage.enemies:
			if is_instance_valid(e) and e != champ:
				e.set_physics_process(false)
				e.position = Vector3(-3.4 if escort_idx == 0 else 3.4, 0.1, 2.2)
				escort_idx += 1
				if escort_idx >= 2:
					break
		# Chip a small bit of shield so shield bar + health bar both show vivid combat telemetry
		champ.health.apply_damage(champ.health.max_shield * 0.22, Hitbox.BodyPart.BODY, stage.player)
		stage.player.position = Vector3(0.0, 0.1, 12.2)
		stage.player.aim_at(champ.global_position + Vector3(0.0, 1.85, 0.0))
	await _frames(10)
	await _save_shot("m2_miniboss_shielded_elite.png")

	# 2) Clear miniboss -> show RARE+ BoonPicker UI
	stage._fulfill_room_reward()
	await _frames(6)
	await _save_shot("m2_miniboss_rare_reward_ui.png")
	if is_instance_valid(stage.selection):
		stage.selection.dismiss_for_transition()
	stage.queue_free()
	await _frames(3)

	# 3) Miniboss RESONANCE reward -> show Double Resonance (Lv+2) ResonancePicker UI
	var res_stage := preload("res://maps/realms/fear_1.tscn").instantiate() as RealmStage
	res_stage.campaign = true
	res_stage.room_index = RunDirector.ROOM_BRANCH
	res_stage.room_type = RunDirector.ROOM_TYPE_MINIBOSS
	res_stage.is_miniboss = true
	res_stage.room_reward = int(DoorRewardMarker.Reward.RESONANCE)
	res_stage.skip_entry_reward = true
	res_stage.configure_run(1, [], [], 100.0, [fear_core, wrath_core, sloth_core], {
		fear_core.id: 1,
		wrath_core.id: 1,
		sloth_core.id: 1,
	})
	add_child(res_stage)
	await _frames(6)
	res_stage._fulfill_room_reward()
	await _frames(6)
	await _save_shot("m2_miniboss_double_resonance_ui.png")
	if is_instance_valid(res_stage.resonance_selection):
		res_stage.resonance_selection.dismiss_for_transition()
	res_stage.queue_free()
	await _frames(2)
