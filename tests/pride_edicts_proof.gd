extends Node
## Real-rendered 1280x720 visual proof for M2-3 Pride Neutral Edicts:
## 1) PRIDE door room cleared -> F claim -> 3-pick-1 platinum crown BoonPicker with Pride efficiency quote
## 2) Tab BuildInspector showing acquired Pride neutral edicts separate from 4 core active slots

const SLOTH_STAGE := preload("res://maps/realms/sloth_1.tscn")
const INSPECTOR_SCENE := preload("res://ui/codex/build_inspector.tscn")
const SLOTH_GUN := preload("res://buffs/resources/sloth/sloth_gun_pulse.tres")
const FEAR_BLADE := preload("res://buffs/resources/fear/flash_backstab.tres")


func _save(out_dir: String, filename: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var full := out_dir.path_join(filename)
	var err := img.save_png(full)
	print("SAVED %s (%dx%d) err=%d" % [full, img.get_width(), img.get_height(), err])


func _frames(count: int = 3) -> void:
	for _i in count:
		await get_tree().physics_frame


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	get_tree().create_timer(60.0, true).timeout.connect(func() -> void:
		push_error("PRIDE PROOF TIMED OUT")
		get_tree().quit(2))
	await get_tree().process_frame
	get_tree().current_scene = null
	var out_dir := ProjectSettings.globalize_path("res://verification/m2-3")
	DirAccess.make_dir_recursive_absolute(out_dir)

	var prev_path := MetaProgression.override_path
	MetaProgression.override_path = "user://pride_proof_%d.json" % OS.get_process_id()
	MetaProgression.load_save()
	RunDirector.reset_run()
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(202612, false)
	RunDirector.room_index = RunDirector.ROOM_BRANCH
	RunDirector.entry_reward_claimed = true
	RunDirector.current_room_reward = int(DoorRewardMarker.Reward.PRIDE)
	RunDirector._reward_bound_floor = 0
	RunDirector._reward_bound_room = RunDirector.ROOM_BRANCH
	RunDirector.boons = [SLOTH_GUN, FEAR_BLADE]
	RunDirector.boon_levels = {"sloth_gun_pulse": 1, "flash_backstab": 1}
	RunDirector.install_stage(SLOTH_STAGE)
	await _frames(5)

	var stage := RunDirector.current_stage as RealmStage
	stage.player.set_physics_process(false)
	stage.wave_spawned.connect(func(s: RealmStage, _w: int, _t: int) -> void:
		for actor in s.enemies:
			actor.set_physics_process(false))
	var guard := 0
	while (stage.living_enemies() > 0 or stage.has_pending_waves()) and guard < 16:
		for actor in stage.enemies:
			actor.set_physics_process(false)
			if is_instance_valid(actor) and not actor.health.is_dead():
				actor.health.apply_damage(100000.0, Hitbox.BodyPart.BODY, stage.player, {"true_damage": true})
		await _frames(4)
		guard += 1

	# 1) Claim PRIDE reward -> real 3-pick-1 platinum crown BoonPicker with Pride efficiency quote.
	stage.claim_talent()
	await get_tree().create_timer(0.45, true).timeout
	await _save(out_dir, "01_pride_door_picker_platinum.png")

	# Pick first offered Pride edict and add two distinct rarities to showcase Tab BuildInspector.
	var picker := stage.selection as BoonPicker
	if is_instance_valid(picker) and not picker._offered.is_empty():
		picker._choose(picker._offered[0])
	await get_tree().create_timer(0.25, true).timeout
	get_tree().paused = false
	var extra_ids := ["pride_momentum_verdict", "pride_cadence_leap", "pride_swift_stride"]
	var extra_rarities := [BoonData.Rarity.EPIC, BoonData.Rarity.RARE, BoonData.Rarity.COMMON]
	for idx in extra_ids.size():
		if not stage.player.boons.has(extra_ids[idx]):
			for card in BoonCatalog.pride_all():
				if card.id == extra_ids[idx]:
					stage.player.boons.equip(PrideEffect.with_rarity(card, extra_rarities[idx]))
					break
	stage.player.boons.upgrade_boon("pride_momentum_verdict", 1)

	# 2) Real Tab BuildInspector showing acquired Pride neutral edicts + 4 core slots (DASH/PULSE still free!).
	stage.player.set_physics_process(true)
	await get_tree().process_frame
	var inspector := stage.hud.inspector as BuildInspector if is_instance_valid(stage.hud) and is_instance_valid(stage.hud.inspector) else null
	var owns_layer := false
	var insp_layer: CanvasLayer = null
	if inspector == null:
		owns_layer = true
		insp_layer = CanvasLayer.new()
		insp_layer.layer = 20
		add_child(insp_layer)
		inspector = INSPECTOR_SCENE.instantiate() as BuildInspector
		inspector.player = stage.player
		insp_layer.add_child(inspector)
	var opened := inspector.try_open()
	if not opened:
		push_error("BuildInspector.try_open() failed in pride_edicts_proof")
		get_tree().quit(3)
		return
	await get_tree().create_timer(0.35, true).timeout
	await _save(out_dir, "02_tab_build_inspector_pride_edicts.png")
	inspector.close(true)
	if owns_layer and is_instance_valid(insp_layer):
		insp_layer.queue_free()

	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(MetaProgression.override_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(MetaProgression.override_path + suffix))
	MetaProgression.override_path = prev_path
	print("PRIDE EDICTS PROOF DONE")
	get_tree().quit(0)
