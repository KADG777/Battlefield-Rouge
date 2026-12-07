extends Node
## Real 1280x720 rendered visual proof generator for M4-1 Crown Dual Mirror.
## Captures:
## 1) docs/proof/m4-1/01_crown_forge_dual_mirror.png
## 2) docs/proof/m4-1/02_renunciation_boon_picker.png
## 3) docs/proof/m4-1/03_reroute_authority_door.png

const FORGE_SCENE := preload("res://ui/meta_forge/crown_forge.tscn")
const SLOTH_STAGE := preload("res://maps/realms/sloth_1.tscn")

var _out_dir := ""


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("res://docs/proof/m4-1")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	await get_tree().process_frame
	print("M4 PROOF START -> %s (viewport=%s)" % [_out_dir, str(get_viewport().get_visible_rect().size)])

	var profile := "user://m4_proof_%d.json" % OS.get_process_id()
	var store := MetaProgressionStore.new()
	store.override_path = profile
	add_child(store)
	store.will_shards = 1480
	store.reality_anchors = 12
	store.mirror_ranks["first_edge"] = 1
	store.mirror_ranks["scar_resonance"] = 2
	store.mirror_ranks["resolve"] = 3
	store.mirror_ranks["breathing_mend"] = 2
	store.mirror_ranks["defiance"] = 2
	store.mirror_ranks["stubborn_ember"] = 1
	store.mirror_ranks["reflex"] = 2
	store.mirror_ranks["unbalanced_counter"] = 2
	store.mirror_ranks["focus"] = 2
	store.mirror_ranks["emotion_confluence"] = 1
	store.mirror_ranks["order_ration"] = 2
	store.mirror_ranks["renunciation"] = 3
	store.mirror_ranks["edict_selection"] = 2
	store.mirror_ranks["twin_resonance"] = 1
	store.mirror_ranks["reroll"] = 2
	store.mirror_ranks["reroute_authority"] = 3
	store.mirror_sides["r4"] = "B"
	store.mirror_sides["r6"] = "B"
	store.mirror_sides["r8"] = "B"
	store.pride_mirror_b_seen.assign(["r4", "r6", "r8"])
	store._sync_legacy_levels()
	store.save()

	# Shot 1: CrownForge 8-row dual mirror full view + live R1 flip to trigger Pride first-B reaction banner
	var forge := FORGE_SCENE.instantiate() as CrownForge
	add_child(forge)
	forge.setup(store)
	await _frames(4)
	(forge._row_toggles["r1"] as Button).pressed.emit()
	await _frames(4)
	await _capture("01_crown_forge_dual_mirror.png")
	forge.close()
	await _frames(3)

	# Shot 2: R6-B Renunciation inside real BoonPicker on Sloth RealmStage
	var stage := SLOTH_STAGE.instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	stage.run_seed = 4108
	stage.rerolls_remaining = 2
	stage.door_rerolls_remaining = 3
	stage.configure_exit_doors([
		{"index": 0, "room_index": 1, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.WRATH), "is_miniboss": false, "label": ""},
		{"index": 1, "room_index": 1, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.VITALITY), "is_miniboss": false, "label": ""},
	])
	add_child(stage)
	await _frames(6)
	store.apply_to_player(stage.player)
	var offer_rng := RandomNumberGenerator.new()
	offer_rng.seed = 4108
	var offers := BoonOffers.pick(stage.player.boons, offer_rng, 3)
	stage._reward_offer = offers
	stage._reward_context = "clear"
	stage._build_picker("怠惰领域 · 门扉馈赠")
	await _frames(10)
	await _capture("02_renunciation_boon_picker.png")

	# Click Renunciation to verify live transition and unlock exit doors for Shot 3
	var picker := stage.selection as BoonPicker
	if picker != null:
		picker._continue.pressed.emit()
	await _frames(8)

	# Shot 3: R8-B Reroute Authority in front of unlocked exit doors + HUD + marker change
	if not stage.exit_ready:
		stage._unlock_gate()
	await _frames(4)
	var door0_pos := stage.get_exit_door_position(0)
	var door1_pos := stage.get_exit_door_position(1)
	stage.player.set_physics_process(false)
	stage.player.global_position = Vector3(door0_pos.x + 1.8, door0_pos.y + 0.1, door0_pos.z + 5.2)
	var yaw_target := Vector3((door0_pos.x + door1_pos.x) * 0.5 - 0.6, stage.player.global_position.y, door0_pos.z)
	stage.player.look_at(yaw_target, Vector3.UP)
	if "head" in stage.player and is_instance_valid(stage.player.head):
		stage.player.head.rotation = Vector3(0.20, 0.0, 0.0)
	await _frames(4)
	var before_rw := int(stage.exit_door_entries[0]["data"]["reward_type"])
	var ok := stage.request_reroll_exit_door(0)
	var after_rw := int(stage.exit_door_entries[0]["data"]["reward_type"])
	print("M4 PROOF DOOR REROLL: ok=%s before=%d after=%d left=%d" % [str(ok), before_rw, after_rw, stage.door_rerolls_remaining])
	await _frames(8)
	await _capture("03_reroute_authority_door.png")

	stage.queue_free()
	store.queue_free()
	await _frames(3)
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(profile + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(profile + suffix))
	get_tree().paused = false
	print("M4 PROOF DONE")
	OS.delay_msec(200)
	get_tree().quit(0)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _capture(filename: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var full := _out_dir.path_join(filename)
	var err := img.save_png(full)
	print("M4 PROOF CAPTURED: %s (%dx%d err=%d)" % [full, img.get_width(), img.get_height(), err])
