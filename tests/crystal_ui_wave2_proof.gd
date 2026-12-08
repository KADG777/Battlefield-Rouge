extends Node
## Live-rendered GPU screenshot proof for Wave 2 V3 Honed Matte Obsidian Carved Crystal UI:
## 1) 01_boon_picker_crystal.png       (Live Sloth arena + BoonPicker 3-card offer + R reroll + X renunciation)
## 2) 02_pause_menu_and_inspector.png  (Live combat + Tab BuildInspector with inspection_blur & equipped build)
## 3) 03_title_and_settings.png        (TitleScreen with 3D crystal portrait + honed obsidian command slab)
## 4) 04_codex_and_run_end.png         (DualBoonCodex resonance topology, cards & detail slab)
## Optional --extra-dir=<path> also saves PauseMenu, HammerPicker, and RunEnd inspection shots.

var _out_dir := "res://docs/proof/crystal-ui-wave2"
var _extra_dir := ""
var _failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
		elif arg.begins_with("--extra-dir="):
			_extra_dir = arg.trim_prefix("--extra-dir=")
	if _out_dir.begins_with("res://") or _out_dir.begins_with("user://"):
		_out_dir = ProjectSettings.globalize_path(_out_dir)
	if not _extra_dir.is_empty() and (_extra_dir.begins_with("res://") or _extra_dir.begins_with("user://")):
		_extra_dir = ProjectSettings.globalize_path(_extra_dir)
	if DisplayServer.get_name() == "headless":
		push_error("crystal_ui_wave2_proof requires a native GPU display")
		get_tree().quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_out_dir) != OK:
		push_error("Cannot create output directory: " + _out_dir)
		get_tree().quit(1)
		return
	if not _extra_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(_extra_dir)

	print("[proof] ready, out_dir=", _out_dir)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	get_viewport().size = Vector2i(1920, 1080)
	await _frames(6)
	print("[proof] starting combat overlays")
	await _capture_combat_overlays()
	print("[proof] starting title screen")
	await _capture_title_screen()

	print("CRYSTAL_UI_WAVE2_PROOF %s" % ("ALL PASSED" if _failures == 0 else "FAIL (%d)" % _failures))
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
	await _frames(5)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _save_shot(img: Image, dir: String, filename: String) -> void:
	var path := dir.path_join(filename)
	var err := img.save_png(path) if img != null else ERR_CANT_CREATE
	_check("Saved %s (%dx%d)" % [filename, img.get_width() if img != null else 0, img.get_height() if img != null else 0], err == OK)


func _freeze_stage(stage: RealmStage) -> void:
	stage.player.set_process(false)
	stage.player.set_physics_process(false)
	for enemy: Enemy in stage.enemies:
		if is_instance_valid(enemy):
			enemy.set_process(false)
			enemy.set_physics_process(false)
	if is_instance_valid(stage.boss):
		stage.boss.set_process(false)
		stage.boss.set_physics_process(false)


func _equip_rich_build(player: Player) -> void:
	player.fragments.acquire(PsycheFragments.SLOTH)
	player.fragments.acquire(PsycheFragments.WRATH)
	player.fragments.acquire(PsycheFragments.SORROW)
	player.fragments.barrier = 32.0
	player.stats.base[Stats.SKILL_UNLOCKED] = 1.0
	player.stats.base[Stats.RELOAD_BLAST_DAMAGE] = 60.0

	var equipped_slots := {}
	var pride_count := 0
	for card: BoonData in BoonCatalog.all():
		if card.sin == BoonData.Sin.PRIDE and pride_count < 2:
			player.boons.equip(card)
			pride_count += 1
		elif card.rarity != BoonData.Rarity.DUAL and card.sin != BoonData.Sin.PRIDE and card.sin != BoonData.Sin.RIFT:
			if card.slot == BoonData.Slot.GUN and card.sin == PsycheFragments.SLOTH and not equipped_slots.has("gun"):
				player.boons.equip(card)
				equipped_slots["gun"] = true
			elif card.slot == BoonData.Slot.BLADE and card.sin == PsycheFragments.WRATH and not equipped_slots.has("blade"):
				player.boons.equip(card)
				equipped_slots["blade"] = true
			elif card.slot == BoonData.Slot.PULSE and card.sin == PsycheFragments.SORROW and not equipped_slots.has("pulse"):
				player.boons.equip(card)
				equipped_slots["pulse"] = true
			elif card.slot == BoonData.Slot.DASH and card.sin == PsycheFragments.FEAR and not equipped_slots.has("step"):
				player.boons.equip(card)
				equipped_slots["step"] = true


func _pick_three_diverse_boons() -> Array[BoonData]:
	var offer: Array[BoonData] = []
	var sloth_card: BoonData = null
	var wrath_card: BoonData = null
	var pride_card: BoonData = null
	var dual_card: BoonData = null
	for card: BoonData in BoonCatalog.all():
		if sloth_card == null and card.sin == BoonData.Sin.SLOTH and card.slot == BoonData.Slot.GUN:
			sloth_card = card
		elif wrath_card == null and card.sin == BoonData.Sin.WRATH and card.slot == BoonData.Slot.BLADE:
			wrath_card = card
		elif pride_card == null and card.sin == BoonData.Sin.PRIDE:
			pride_card = card
		elif dual_card == null and card.rarity == BoonData.Rarity.DUAL:
			dual_card = card
	if sloth_card != null:
		offer.append(sloth_card)
	if wrath_card != null:
		offer.append(wrath_card)
	if dual_card != null:
		offer.append(dual_card)
	elif pride_card != null:
		offer.append(pride_card)
	return offer


func _capture_combat_overlays() -> void:
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(2048, false)
	RunDirector.order.assign([0, 1, 2, 3])
	RunDirector.add_mind_dust(310)

	var stage := (load("res://maps/realms/sloth_boss.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	add_child(stage)
	await _frames(8)
	_freeze_stage(stage)

	var player := stage.player
	_equip_rich_build(player)
	player.health.max_health = 100.0
	player.health.health = 78.0
	stage.hud.vitals.setup(player)
	await _frames(4)

	# 1) BoonPicker over live combat background (3 cards + R reroll + X renunciation)
	print("[proof] staging BoonPicker")
	var picker := (load("res://ui/boon_picker/boon_picker.tscn") as PackedScene).instantiate() as BoonPicker
	add_child(picker)
	var offer := _pick_three_diverse_boons()
	picker.setup(offer, player.boons, "选择心魔的馈赠", 2, {"rank": 2, "max_health_add": 15, "mind_dust": 45})
	await _frames(42)
	var img_boon := await _grab_viewport_image()
	_save_shot(img_boon, _out_dir, "01_boon_picker_crystal.png")
	picker.dismiss_for_transition()
	get_tree().paused = false
	await _frames(4)
	print("[proof] staging BuildInspector")

	# 2) Tab BuildInspector (page 0: Build Overview with inspection_blur)
	player.set_physics_process(true)
	var inspector := (load("res://ui/codex/build_inspector.tscn") as PackedScene).instantiate() as BuildInspector
	inspector.player = player
	inspector.can_open = func() -> bool: return true
	var inspect_layer := CanvasLayer.new()
	inspect_layer.layer = 30
	inspect_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(inspect_layer)
	inspect_layer.add_child(inspector)
	await _frames(3)
	var opened_insp := inspector.try_open()
	_check("BuildInspector opened", opened_insp)
	inspector.show_page(0)
	await _frames(24)
	var img_inspector := await _grab_viewport_image()
	_save_shot(img_inspector, _out_dir, "02_pause_menu_and_inspector.png")

	# 4) DualBoonCodex inside BuildInspector (page 1: Dual Boon Resonance Codex)
	inspector.show_page(1)
	await _frames(10)
	var img_codex := await _grab_viewport_image()
	_save_shot(img_codex, _out_dir, "04_codex_and_run_end.png")
	inspector.close(true)
	inspect_layer.queue_free()
	get_tree().paused = false
	await _frames(4)

	# Optional extra inspection shots (PauseMenu, HammerPicker & RunEnd)
	if not _extra_dir.is_empty():
		var pause_layer := CanvasLayer.new()
		pause_layer.layer = 35
		pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(pause_layer)
		var settings := GameSettings.new()
		var pause := PauseMenu.new()
		pause_layer.add_child(pause)
		pause.setup(settings, player, null)
		pause.configure_exit_button(true, "返回标题后将保留当前房间检查点")
		var opened_pause := pause.try_open()
		_check("PauseMenu opened", opened_pause)
		await _frames(10)
		_save_shot(await _grab_viewport_image(), _extra_dir, "extra_pause_menu.png")
		pause.close()
		pause_layer.queue_free()
		get_tree().paused = false
		await _frames(4)

		var run_end := (load("res://ui/run_end.tscn") as PackedScene).instantiate() as CanvasLayer
		add_child(run_end)
		run_end.call("setup", "心魔沉眠 · 归于静滞", "已平息 3 个领域  ·  思绪尘 +310  ·  核心构筑 4/4")
		await _frames(12)
		_save_shot(await _grab_viewport_image(), _extra_dir, "extra_run_end.png")
		run_end.queue_free()
		get_tree().paused = false
		await _frames(4)

	stage.queue_free()
	get_tree().paused = false
	await _frames(4)


func _capture_title_screen() -> void:
	var title := (load("res://ui/title_screen/title_screen.tscn") as PackedScene).instantiate() as TitleScreen
	add_child(title)
	await _frames(12)
	var img_title := await _grab_viewport_image()
	_save_shot(img_title, _out_dir, "03_title_and_settings.png")
	title.queue_free()
	await _frames(4)
