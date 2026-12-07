extends Node
## Visual proof generator for M3-1 (1280x720 real Godot renderer):
## 1) m3_1_hammer_exit_door.png — Exit door with DoorRewardMarker.Reward.HAMMER sigil & 3D arch.
## 2) m3_2_hammer_picker_ui.png — Ultra-1 Crystal 3-pick-1 HammerPicker UI (current weapon,
##    1 equipped hammer slot, mutually exclusive lock notice, brushed-gold 0px cards).
## 3) m3_3_build_inspector_hammers.png — Tab BuildInspector showing 2 equipped Cognitive Hammers.
## 4) m3_4_shop_slot1_hammer.png — Crown Supply Shop Slot 1 featuring Cognitive Reforge Hammer (220 Mind Dust).

var _out_dir := ""
var _saved := 0


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("user://m3_hammer_core_proof")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	await get_tree().process_frame
	get_tree().current_scene = null

	await _shot_door_picker_and_inspector()
	await _shot_shop_slot1_hammer()

	RunDirector.reset_run()
	print("M3-1 PROOF SAVED %d PNGs to %s" % [_saved, _out_dir])
	get_tree().quit(0 if _saved == 4 else 1)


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


func _shot_door_picker_and_inspector() -> void:
	RunDirector.reset_run()
	RunDirector.add_mind_dust(180)
	var stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.room_index = 1
	stage.skip_entry_reward = true
	stage.room_reward = int(DoorRewardMarker.Reward.HAMMER)
	stage.configure_exit_doors([
		{"room_index": 2, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.HAMMER), "is_miniboss": false},
		{"room_index": 2, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.PRIDE), "is_miniboss": false},
		{"room_index": 2, "room_type": "shop", "reward_type": int(DoorRewardMarker.Reward.SHOP), "is_miniboss": false},
	])
	var starter_boons: Array = []
	for card in BoonCatalog.all():
		if card.core and card.prerequisites.is_empty() and starter_boons.size() < 2:
			starter_boons.append(card)
	stage.configure_run(0, [], [], 96.0, starter_boons)
	add_child(stage)
	await _frames(6)

	for e in stage.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	stage.enemies.clear()
	stage.player.set_physics_process(false)
	stage._unlock_gate()
	await _frames(4)

	# Shot 1: HAMMER exit door sigil + 3D amber-gold arch clearly framed.
	var hammer_door_pos := stage.get_exit_door_position(0)
	stage.player.position = hammer_door_pos + Vector3(1.2, 0.1, 7.6)
	stage.player.aim_at(hammer_door_pos + Vector3(0.0, 3.6, 0.0))
	await _frames(8)
	await _save_shot("m3_1_hammer_exit_door.png")

	# Shot 2: 3-pick-1 HammerPicker UI (1st hammer already installed, showing exclusive mod + free mods).
	stage.player.set_active_hammers(["pistol_finale_six"])
	var picker := preload("res://ui/boon_picker/hammer_picker.tscn").instantiate() as HammerPicker
	picker.name = "HammerPickerProof"
	stage.add_child(picker)
	var showcase_offers: Array[WeaponHammerCatalog.HammerSpec] = [
		WeaponHammerCatalog.get_spec("pistol_wild_fan"),
		WeaponHammerCatalog.get_spec("pistol_deflect_reload"),
		WeaponHammerCatalog.get_spec("pistol_ricochet_trick"),
	]
	picker.setup(
		showcase_offers,
		stage.player.equipped_weapon_id,
		stage.player.get_active_hammers(),
		"怠惰 · 凝滞庭院 · 认知重铸锤"
	)
	stage.attach_hammer_picker(picker)
	await _frames(10)
	await _save_shot("m3_2_hammer_picker_ui.png")

	# Select H2 狂野双扇 so player now holds 2/2 hammers, then open Tab BuildInspector!
	picker.choose_index(0)
	await _frames(4)
	stage.player.set_physics_process(true)
	stage.hud.inspector.try_open()
	await _frames(10)
	await _save_shot("m3_3_build_inspector_hammers.png")
	stage.hud.inspector.close(true)
	await _frames(2)

	stage.queue_free()
	await _frames(2)


func _shot_shop_slot1_hammer() -> void:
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
			ShopPedestal.ItemKind.HAMMER,
			ShopPedestal.ItemKind.RESONANCE,
			ShopPedestal.ItemKind.HEAL,
		],
	}
	stage.configure_exit_doors([
		{"room_index": 3, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.WRATH), "is_miniboss": false},
		{"room_index": 3, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.PRIDE), "is_miniboss": false},
	])
	stage.configure_run(0, [], [], 88.0, [])
	add_child(stage)
	await _frames(6)

	stage.player.set_physics_process(false)
	var slot0_pos := stage.shop_pedestals[0].global_position
	# Stand inside proximity & interact range of Slot 1 (HAMMER 220 Mind Dust) so
	# the Crystal Forge Hammer pedestal, 3D price billboard, HUD buy plaque, and neighboring stalls are crisp.
	stage.player.position = slot0_pos + Vector3(0.45, 0.1, 2.75)
	stage.player.aim_at(slot0_pos + Vector3(0.35, 1.75, -0.3))
	stage._update_shop_pedestals()
	await _frames(10)
	await _save_shot("m3_4_shop_slot1_hammer.png")

	stage.queue_free()
	await _frames(2)
