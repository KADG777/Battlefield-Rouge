extends Node
## Real 1280x720 rendered visual proof generator for M5-1 Edicts of Perfection.
## Captures:
## 1) docs/proof/m5-1/01_stasis_hub_edict_altar_3d.png
## 2) docs/proof/m5-1/02_edicts_heat_panel_ui.png
## 3) docs/proof/m5-1/03_bounty_claimed_and_simclock_hud.png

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
		_out_dir = ProjectSettings.globalize_path("res://docs/proof/m5-1")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	await _frames(3)
	print("M5-1 PROOF START -> %s (viewport=%s)" % [_out_dir, str(get_viewport().get_visible_rect().size)])

	var prev_meta := MetaProgression._payload()
	MetaProgression.reset_profile()
	# Reconciled profile with realistic Heat 11 configuration and partial tier-2 bounty progress
	MetaProgression.record_archive(0, true, false)
	MetaProgression.record_archive(1, true, false)
	MetaProgression.record_archive(2, true, false)
	MetaProgression.record_archive(3, true, false)
	MetaProgression.record_archive(-1, false, true)
	# Complete tier 1 for obsidian_pistol, plus 2/5 on tier 2 (sloth & fear claimed, wrath/sorrow/pride open)
	for slot in EdictCatalog.BOSS_SLOTS:
		MetaProgression.claim_heat_bounty("obsidian_pistol", 2, slot, 1, false)
	MetaProgression.claim_heat_bounty("obsidian_pistol", 4, "sloth", 2, false)
	MetaProgression.claim_heat_bounty("obsidian_pistol", 4, "fear", 2, false)
	MetaProgression.set_edict_rank("h1", 1, false)  # +2
	MetaProgression.set_edict_rank("h3", 2, false)  # +3 (7 min)
	MetaProgression.set_edict_rank("h4", 1, false)  # +2 (+15%)
	MetaProgression.set_edict_rank("h6", 2, false)  # +4 (2x elite + affix)
	MetaProgression.set_edict_rank("h7", 2, false)  # +3 (EM 2)
	MetaProgression.set_edict_rank("h9", 1, false)  # +1 (+40% shop)
	# Total Heat = 15 (eligible for Tier 2 bounty)

	# --- Shot 1: StasisHub 3D Edict of Perfection Altar (Ultra-1 Stone + Mirror Obsidian + Dark Gold) ---
	var hub := HUB_SCENE.instantiate() as StasisHub
	add_child(hub)
	await _frames(8)
	var altar_xf := hub._edict_altar.global_transform
	var altar_pos := altar_xf.origin
	var altar_front := altar_xf.basis.z.normalized()
	var altar_right := altar_xf.basis.x.normalized()
	hub.player.set_physics_process(false)
	# Hero 3/4 front framing: clearly shows twin mirror-obsidian steles, 10 lit notches, dark-gold astrolabe rings & title
	var cam_pos := altar_pos + altar_front * 3.55 - altar_right * 0.85
	hub.player.global_position = Vector3(cam_pos.x, 0.02, cam_pos.z)
	var look_pt := Vector3(altar_pos.x, 1.85, altar_pos.z)
	var flat_dir := Vector3(look_pt.x - hub.player.global_position.x, 0.0, look_pt.z - hub.player.global_position.z)
	hub.player.rotation.y = atan2(-flat_dir.x, -flat_dir.z)
	if "head" in hub.player and is_instance_valid(hub.player.head):
		hub.player.head.rotation = Vector3(0.05, 0.0, 0.0)
	hub._prompt.visible = true
	hub._prompt_label.text = "[ %s ] 完美主义戒律祭坛（当前 Heat %d · 下档赏金 Heat %d）" % [
		KeyHint.of("interact"),
		MetaProgression.selected_total_heat(),
		MetaProgression.active_bounty_tier(),
	]
	await _frames(14)
	await _capture("01_stasis_hub_edict_altar_3d.png")

	# --- Shot 2: Matte Obsidian Crystal Edicts of Perfection UI Panel ---
	var ui := hub.open_edicts_panel()
	await _frames(10)
	await _capture("02_edicts_heat_panel_ui.png")
	ui.close()
	await _frames(3)
	hub.queue_free()
	await _frames(4)

	# --- Shot 3: Active Heat + SimClock Floor Countdown Overlay + First-Clear Bounty Claimed Banner ---
	var snap := MetaProgression.active_edict_snapshot()
	var stage := SLOTH_BOSS.instantiate() as RealmStage
	stage.campaign = true
	stage.boss_room = true
	stage.room_index = RunDirector.ROOM_BOSS
	stage.run_seed = 7711
	stage.edict_snapshot = snap
	stage.floor_timer_remaining = 374.0  # 06:14 remaining on 07:00 SimClock
	add_child(stage)
	await _frames(10)
	# Frame the Sloth Colossus arena cleanly while showing the top-right SimClock pill & top-center Bounty Claimed banner
	stage.notify_bounty_claimed({
		"claimed": true,
		"weapon_id": "obsidian_pistol",
		"tier": 2,
		"boss_slot": "sloth",
		"anchors_granted": 1,
	})
	if is_instance_valid(stage.edict_overlay):
		stage.edict_overlay.update_state(int(snap["total_heat"]), stage.floor_timer, stage.get_extreme_measures_rank())
	await _frames(12)
	await _capture("03_bounty_claimed_and_simclock_hud.png")

	stage.queue_free()
	MetaProgression._restore(prev_meta)
	await _frames(3)
	print("M5-1 PROOF COMPLETE")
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
