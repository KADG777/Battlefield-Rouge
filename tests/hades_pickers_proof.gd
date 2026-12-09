extends Node
## Live-rendered RTX 4060 / GPU screenshot proof for Hades-style 3-row Pickers:
## 1) 01_boon_picker_idle.png          (BoonPicker default open: 3 horizontal rows, right glossary HIDDEN)
## 2) 02_boon_picker_hover.png         (BoonPicker hovered Dual Boon: right glossary visible with 3 exact terms)
## 3) 03_rift_picker_hover.png         (RiftPicker hovered Epic pulse contract: right breakdown + glossary)
## 4) 04_hammer_picker_hover.png       (HammerPicker hovered exclusive hammer: right exclusivity + glossary)
## 5) 05_boon_picker_replace_hover.png (BoonPicker hovered core-slot replacement: before/after callout)

var _out_dir := "res://docs/proof/hades-pickers"
var _failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.begins_with("res://") or _out_dir.begins_with("user://"):
		_out_dir = ProjectSettings.globalize_path(_out_dir)
	if DisplayServer.get_name() == "headless":
		push_error("hades_pickers_proof requires a native GPU display")
		get_tree().quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_out_dir) != OK:
		push_error("Cannot create output directory: " + _out_dir)
		get_tree().quit(1)
		return

	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	get_viewport().size = Vector2i(1920, 1080)
	await _frames(6)
	await _capture_all_pickers()
	print("HADES_PICKERS_PROOF %s" % ("ALL PASSED" if _failures == 0 else "FAIL (%d)" % _failures))
	get_tree().quit(0 if _failures == 0 else 1)


func _check(label: String, ok: bool) -> void:
	if ok:
		print("  [ok] %s" % label)
	else:
		_failures += 1
		print("  [FAIL] %s" % label)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _grab_viewport_image() -> Image:
	await _frames(6)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _save_shot(img: Image, filename: String) -> void:
	var path := _out_dir.path_join(filename)
	var err := img.save_png(path) if img != null else ERR_CANT_CREATE
	_check("Saved %s (%dx%d)" % [filename, img.get_width() if img != null else 0, img.get_height() if img != null else 0], err == OK)


func _freeze_stage(stage: RealmStage) -> void:
	stage.player.set_process(false)
	stage.player.set_physics_process(false)
	for enemy: Enemy in stage.enemies:
		if is_instance_valid(enemy):
			enemy.set_process(false)
			enemy.set_physics_process(false)


func _capture_all_pickers() -> void:
	RunDirector.reset_run()
	var stage := (load("res://maps/realms/sloth_1.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = false
	add_child(stage)
	await _frames(14)

	var player := stage.player
	var sloth_gun := load("res://buffs/resources/sloth/sloth_gun_pulse.tres") as BoonData
	var wrath_blade := load("res://buffs/resources/wrath/wrath_blade_sweep.tres") as BoonData
	var fear_dash := load("res://buffs/resources/fear/tremor_decoy.tres") as BoonData
	var sorrow_pulse := load("res://buffs/resources/sorrow/sorrow_pulse.tres") as BoonData
	var dual_magma := load("res://buffs/resources/dual/slumber_magma.tres") as BoonData
	var fear_gun := load("res://buffs/resources/fear/gaze_pierce.tres") as BoonData

	# Equip baseline slots for realistic footer build state.
	player.boons.equip(fear_dash)
	player.boons.equip(sorrow_pulse)
	RunDirector.add_mind_dust(370)
	_freeze_stage(stage)
	stage.hud.vitals.setup(player)
	await _frames(4)

	# 1) BoonPicker default idle open (right glossary HIDDEN!)
	var boon_picker := (load("res://ui/boon_picker/boon_picker.tscn") as PackedScene).instantiate() as BoonPicker
	add_child(boon_picker)
	var offer: Array[BoonData] = [sloth_gun, wrath_blade, dual_magma]
	boon_picker.setup(offer, player.boons, "选择心魔的馈赠", 2, {"rank": 2, "max_health_add": 15, "mind_dust": 45})
	await _frames(36)
	_check("BoonPicker default idle has right glossary hidden", not boon_picker.is_mechanic_panel_visible())
	_save_shot(await _grab_viewport_image(), "01_boon_picker_idle.png")

	# 2) BoonPicker hovered Dual Boon row (right glossary visible with 3 exact terms)
	boon_picker.inspect_row(2, false)
	await _frames(16)
	_check("BoonPicker hover shows right glossary", boon_picker.is_mechanic_panel_visible())
	_save_shot(await _grab_viewport_image(), "02_boon_picker_hover.png")
	boon_picker.dismiss_for_transition()
	get_tree().paused = false
	await _frames(4)

	# 5) BoonPicker hovered occupied-slot replacement (before/after callout)
	player.boons.equip(sloth_gun)
	var replace_picker := (load("res://ui/boon_picker/boon_picker.tscn") as PackedScene).instantiate() as BoonPicker
	add_child(replace_picker)
	var rep_offer: Array[BoonData] = [fear_gun, wrath_blade, dual_magma]
	replace_picker.setup(rep_offer, player.boons, "选择心魔的馈赠", 1)
	await _frames(30)
	replace_picker.inspect_row(0, false)
	await _frames(14)
	_check("BoonPicker replacement hover shows right glossary", replace_picker.is_mechanic_panel_visible())
	_save_shot(await _grab_viewport_image(), "05_boon_picker_replace_hover.png")
	replace_picker.dismiss_for_transition()
	get_tree().paused = false
	await _frames(4)

	# 3) RiftPicker hovered Epic pulse contract
	var rift_picker := (load("res://ui/boon_picker/rift_picker.tscn") as PackedScene).instantiate() as RiftPicker
	add_child(rift_picker)
	var rift_offers: Array[Dictionary] = [
		{"curse_id": "weightless_cadence", "blessing_id": "shattered_gun_soul", "rooms_left": 2, "tier": RiftManager.TIER_RARE},
		{"curse_id": "stagnant_pulse", "blessing_id": "runaway_pulse", "rooms_left": 3, "tier": RiftManager.TIER_EPIC},
		{"curse_id": "fragile_shell", "blessing_id": "immortal_echo", "rooms_left": 4, "tier": RiftManager.TIER_LEGENDARY},
	]
	rift_picker.setup(rift_offers, 2)
	await _frames(24)
	_check("RiftPicker default idle hides right glossary", not rift_picker.is_mechanic_panel_visible())
	rift_picker.inspect_row(1, false)
	await _frames(14)
	_check("RiftPicker hover shows right glossary", rift_picker.is_mechanic_panel_visible())
	_save_shot(await _grab_viewport_image(), "03_rift_picker_hover.png")
	rift_picker.close()
	await _frames(4)

	# 4) HammerPicker hovered mutually exclusive hammer
	var hammer_picker := (load("res://ui/boon_picker/hammer_picker.tscn") as PackedScene).instantiate() as HammerPicker
	add_child(hammer_picker)
	var hammer_offers: Array[WeaponHammerCatalog.HammerSpec] = [
		WeaponHammerCatalog.get_spec("pistol_wild_fan"),
		WeaponHammerCatalog.get_spec("pistol_finale_six"),
		WeaponHammerCatalog.get_spec("pistol_ricochet_trick"),
	]
	hammer_picker.setup(hammer_offers, "obsidian_pistol", ["pistol_deflect_reload"])
	await _frames(24)
	_check("HammerPicker default idle hides right glossary", not hammer_picker.is_mechanic_panel_visible())
	hammer_picker.inspect_row(0, false)
	await _frames(14)
	_check("HammerPicker hover shows right glossary", hammer_picker.is_mechanic_panel_visible())
	_save_shot(await _grab_viewport_image(), "04_hammer_picker_hover.png")
	hammer_picker.dismiss_for_transition()
	get_tree().paused = false
	await _frames(4)

	stage.queue_free()
	await _frames(2)
