extends Node
## Real 1280x720 rendered visual proof generator for M4-2 Keepsakes.
## Captures:
## 1) docs/proof/m4-2/01_stasis_hub_cabinet_3d.png
## 2) docs/proof/m4-2/02_keepsake_cabinet_ui.png
## 3) docs/proof/m4-2/03_boss_transition_keepsake_box.png

const HUB_SCENE := preload("res://levels/stasis_hub/stasis_hub.tscn")
const SLOTH_BOSS := preload("res://maps/realms/sloth_boss.tscn")

var _out_dir := ""


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("res://docs/proof/m4-2")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	await _frames(3)
	print("M4-2 PROOF START -> %s (viewport=%s)" % [_out_dir, str(get_viewport().get_visible_rect().size)])

	var prev_meta := MetaProgression._payload()
	MetaProgression.reset_profile()
	# Populate realistic showcase progression: 6 unlocked (1★/2★/3★ mix) + 2 locked with live progress
	MetaProgression.record_archive(0, true, false)  # unlocks sloth_gear
	MetaProgression.record_archive(1, true, false)  # unlocks fear_monocle
	MetaProgression.record_archive(2, true, false)  # unlocks wrath_newsprint
	MetaProgression.record_rift_entry(false)        # unlocks silent_hourglass
	MetaProgression.record_climax_reached(false)    # unlocks anchor_watch
	# Keep sorrow_boat (1/2 encounters) & flawless_pebble (2/3 flawless clears) locked for visual contrast
	MetaProgression.record_realm_encounter(3, false)
	MetaProgression.record_flawless_clear(false)
	MetaProgression.record_flawless_clear(false)
	for _i in 15:
		MetaProgression.record_keepsake_clear("pride_emblem", false)  # 2★ (15/28)
	for _i in 7:
		MetaProgression.record_keepsake_clear("sloth_gear", false)    # 1★ (7/12)
	for _i in 28:
		MetaProgression.record_keepsake_clear("fear_monocle", false)  # 3★ (28/28)
	for _i in 12:
		MetaProgression.record_keepsake_clear("wrath_newsprint", false)  # 2★ (12/28)
	for _i in 5:
		MetaProgression.record_keepsake_clear("silent_hourglass", false)
	for _i in 19:
		MetaProgression.record_keepsake_clear("anchor_watch", false)  # 2★ (19/28)
	MetaProgression.equip_keepsake("fear_monocle", false)

	# --- Shot 1: StasisHub 3D Keepsake Cabinet (Ultra-1 + Crystal) ---
	var hub := HUB_SCENE.instantiate() as StasisHub
	add_child(hub)
	await _frames(8)
	# Place player near cabinet looking slightly diagonally so 8 niches, floating relic, and [F] prompt all frame cleanly
	var cab_pos := hub._cabinet.global_position
	hub.player.set_physics_process(false)
	hub.player.global_position = Vector3(cab_pos.x - 2.65, 0.02, cab_pos.z + 1.05)
	var look_pt := Vector3(cab_pos.x, 1.55, cab_pos.z)
	var flat_dir := Vector3(look_pt.x - hub.player.global_position.x, 0.0, look_pt.z - hub.player.global_position.z)
	hub.player.rotation.y = atan2(-flat_dir.x, -flat_dir.z)
	if "head" in hub.player and is_instance_valid(hub.player.head):
		hub.player.head.rotation = Vector3(-0.04, 0.0, 0.0)
	hub._prompt.visible = true
	hub._prompt_label.text = "[ %s ] 心锚陈列柜（当前：%s %s）" % [
		KeyHint.of("interact"),
		KeepsakeCatalog.display_name("fear_monocle"),
		KeepsakeCatalog.stars_text(3),
	]
	await _frames(12)
	await _capture("01_stasis_hub_cabinet_3d.png")

	# --- Shot 2: 8-Slot Dark Obsidian Crystal Keepsake Cabinet UI ---
	var ui := hub.open_keepsake_cabinet()
	await _frames(4)
	# Highlight sloth_gear (7/12 progress) while fear_monocle is equipped (3★) and sorrow_boat/flawless_pebble are locked
	ui.select_keepsake("sloth_gear")
	await _frames(8)
	await _capture("02_keepsake_cabinet_ui.png")
	ui.close()
	await _frames(3)
	hub.queue_free()
	await _frames(4)

	# --- Shot 3: Boss Post-Combat Transition 3D Portable Keepsake Box + Prompt ---
	var stage := SLOTH_BOSS.instantiate() as RealmStage
	stage.campaign = true
	stage.boss_room = true
	stage.room_index = RunDirector.ROOM_BOSS
	stage.run_seed = 6408
	stage.active_keepsake_id = "fear_monocle"
	stage.boss_keepsake_swap_available = true
	add_child(stage)
	await _frames(8)
	# Clear boss combat & unlock exit gate to spawn PortableKeepsakeBox in transition area
	if is_instance_valid(stage.boss):
		stage.boss.queue_free()
	for e in stage.enemies:
		if is_instance_valid(e):
			e.queue_free()
	stage.enemies.clear()
	stage.boss_defeated = true
	stage.cleared = true
	stage._unlock_gate("前往下一领域")
	await _frames(8)
	var box_pos := stage.keepsake_box.global_position
	var exit_pos := stage.get_exit_door_position(0)
	stage.player.set_physics_process(false)
	# Frame both the open Portable Keepsake Box (center-left of aim, unobstructed by pistol) and the unlocked Boss exit gate
	var cam_pos := Vector3(box_pos.x + 1.05, box_pos.y + 0.05, box_pos.z + 2.45)
	stage.player.global_position = cam_pos
	var focus := box_pos.lerp(exit_pos, 0.12) + Vector3(0.42, 0.0, 0.0)
	var bdir := Vector3(focus.x - cam_pos.x, 0.0, focus.z - cam_pos.z)
	stage.player.rotation.y = atan2(-bdir.x, -bdir.z)
	if "head" in stage.player and is_instance_valid(stage.player.head):
		stage.player.head.rotation = Vector3(-0.08, 0.0, 0.0)
	stage.keepsake_box.set_prompt_visible(true)
	await _frames(12)
	await _capture("03_boss_transition_keepsake_box.png")

	stage.queue_free()
	MetaProgression._restore(prev_meta)
	await _frames(3)
	print("M4-2 PROOF COMPLETE")
	get_tree().quit(0)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _capture(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var full := _out_dir.path_join(filename)
	var err := img.save_png(full)
	if err != OK:
		push_error("Failed to save proof screenshot: %s (err=%d)" % [full, err])
		return
	print("SAVED PROOF: %s (%dx%d)" % [full, img.get_width(), img.get_height()])
