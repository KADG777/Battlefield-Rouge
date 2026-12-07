extends Node
## Real-rendered screenshot proof for M1-2: Mind Resonance (Pom single-card upgrade).
## Captures:
## 1) ResonancePicker 3-pick-1 UI with green Lv.N -> Lv.N+1 & live before/after numeric diffs
## 2) RealmStage cleared RESONANCE orb + DoorRewardMarker + HUD upgraded slot badges
## 3) 0-upgradeable-card fallback banner (+60 Mind Dust) + MindDustBadge update
## 4) Tab BuildInspector showing green Lv.N badges & scaled stat modifiers

const STAGE_SCENE := preload("res://maps/realms/sloth_1.tscn")
const PICKER_SCENE := preload("res://ui/boon_picker/resonance_picker.tscn")

const SLOTH_GUN := preload("res://buffs/resources/sloth/sloth_gun_pulse.tres")
const FEAR_BLADE := preload("res://buffs/resources/fear/flash_backstab.tres")
const SORROW_DASH := preload("res://buffs/resources/sorrow/sorrow_dash_ribbon.tres")
const WRATH_PULSE := preload("res://buffs/resources/wrath/wrath_pulse.tres")
const WRATH_DESPERATION := preload("res://buffs/resources/wrath/wrath_desperation.tres")


func _save(out_dir: String, filename: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var full := out_dir.path_join(filename)
	var err := img.save_png(full)
	print("SAVED %s (%dx%d) err=%d" % [full, img.get_width(), img.get_height(), err])


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(45.0, true).timeout.connect(func(): get_tree().quit(2))
	var out_dir := ProjectSettings.globalize_path("res://verification/m1-2")
	DirAccess.make_dir_recursive_absolute(out_dir)

	RunDirector.reset_run()
	RunDirector.begin_run(202612, false)

	var stage := STAGE_SCENE.instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	stage.room_reward = DoorRewardMarker.Reward.RESONANCE
	stage.run_seed = 202612
	RunDirector.current_stage = stage
	stage.resonance_fallback_granted.connect(RunDirector._resonance_fallback_granted)
	stage.resonance_upgraded.connect(RunDirector._resonance_upgraded)
	add_child(stage)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	# Clear encounter waves so the RESONANCE orb and DoorRewardMarker spawn cleanly.
	for _pass in 10:
		if stage.cleared:
			break
		for actor in stage.enemies.duplicate():
			if is_instance_valid(actor) and not actor.health.is_dead():
				actor.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, stage.player)
		await get_tree().process_frame
		await get_tree().process_frame

	var player := stage.player
	var bm := player.boons

	# 1. ResonancePicker 3-pick-1 UI with Lv.2->Lv.3 and Lv.1->Lv.2 green diffs.
	bm.clear()
	bm.equip(SLOTH_GUN)
	bm.equip(FEAR_BLADE)
	bm.equip(SORROW_DASH)
	bm.equip(WRATH_PULSE)
	bm.equip(WRATH_DESPERATION)
	bm.upgrade_boon(SLOTH_GUN.id, 1) # Lv2 so card 1 shows Lv.2 -> Lv.3 (x1.40 -> x1.65)
	var picker := PICKER_SCENE.instantiate() as ResonancePicker
	add_child(picker)
	picker.setup([SLOTH_GUN, FEAR_BLADE, WRATH_PULSE], bm, "怠惰 · 心智共振")
	await get_tree().create_timer(0.35, true).timeout
	await _save(out_dir, "01_resonance_picker_3cards.png")
	picker.dismiss_for_transition()
	await get_tree().process_frame
	get_tree().paused = false

	# 2. Live 3D world RESONANCE orb + DoorRewardMarker + HUD upgraded badges.
	bm.upgrade_boon(SLOTH_GUN.id, 1) # Lv3
	bm.upgrade_boon(FEAR_BLADE.id, 1) # Lv2
	bm.upgrade_boon(WRATH_PULSE.id, 1) # Lv2
	if is_instance_valid(stage.talent_orb):
		var orb_pos := stage.talent_orb.global_position
		player.global_position = Vector3(orb_pos.x, player.global_position.y, orb_pos.z + 4.8)
		player.aim_at(orb_pos + Vector3(0.0, 0.8, 0.0))
	await get_tree().create_timer(0.45, true).timeout
	await _save(out_dir, "02_resonance_door_marker_and_hud.png")

	# 3. Tab BuildInspector showing green Lv.N badges and scaled stat modifiers.
	if is_instance_valid(stage.hud) and is_instance_valid(stage.hud.inspector):
		stage.hud.inspector.try_open()
		await get_tree().create_timer(0.30, true).timeout
		await _save(out_dir, "04_tab_build_inspector_levels.png")
		stage.hud.inspector.close(true)
		await get_tree().process_frame
		get_tree().paused = false

	# 4. 0-upgradeable-card fallback banner (+60 Mind Dust) + MindDustBadge update.
	bm.clear()
	stage.claim_talent()
	await get_tree().create_timer(0.25, true).timeout
	await _save(out_dir, "03_zero_card_fallback_banner.png")

	RunDirector.reset_run()
	print("MIND RESONANCE PROOF DONE")
	get_tree().quit(0)
