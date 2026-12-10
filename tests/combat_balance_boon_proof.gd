extends Node
## Live-rendered GPU screenshot proof for 1A (HUD bare HP vs independent boon shield)
## and 4A (Hades-style 4-slot-full boon picker with zero unowned-sin swap cards).
##
## Run via Windows Godot (after --headless --import):
##   Godot_v4.7.2-stable_win64_console.exe --path "$(wslpath -w .)" res://tests/combat_balance_boon_proof.tscn

const SLOTH_GUN := preload("res://buffs/resources/sloth/sloth_gun_pulse.tres")
const FEAR_BLADE := preload("res://buffs/resources/fear/flash_backstab.tres")
const WRATH_DASH := preload("res://buffs/resources/wrath/wrath_dash_ram.tres")
const SLOTH_PULSE := preload("res://buffs/resources/sloth/sloth_pulse.tres")
const SLOTH_RELOAD := preload("res://buffs/resources/sloth/sloth_reload.tres")
const PICKER_SCENE := preload("res://ui/boon_picker/boon_picker.tscn")

var _out_dir := "res://docs/proof/combat-balance-boon-pool"
var _failures := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.begins_with("res://") or _out_dir.begins_with("user://"):
		_out_dir = ProjectSettings.globalize_path(_out_dir)
	if DisplayServer.get_name() == "headless":
		push_error("combat_balance_boon_proof requires a native GPU display")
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

	await _capture_suite()

	print("COMBAT_BALANCE_BOON_PROOF %s" % ("ALL PASSED" if _failures == 0 else "FAIL (%d)" % _failures))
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


func _grab() -> Image:
	await _frames(5)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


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


func _capture_suite() -> void:
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(202612, false)
	RunDirector.order.assign([0, 1, 2, 3])

	var stage := (load("res://maps/realms/sloth_1.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	add_child(stage)
	await _frames(8)
	_freeze_stage(stage)

	var player := stage.player
	var hud: RealmHUD = stage.hud
	hud.vitals.set_process(false)

	# 1. Pure HP HUD state (1A: zero base shield, no empty shield bar)
	player.health.health = 82.0
	hud.vitals.setup(player)
	player.health.health = 76.0
	hud.vitals.advance(0.08)
	_check("Shot 1 bare state has shield_visible == false", not hud.vitals.shield_visible and is_zero_approx(player.health.max_shield))
	var img_bare := await _grab()
	var path1 := _out_dir.path_join("01_hud_bare_hp_only.png")
	_check("Saved 01_hud_bare_hp_only.png", img_bare.save_png(path1) == OK)

	# 2. Active independent boon shield state (Sloth empty-reload +35 shield)
	player.boons.equip(SLOTH_GUN)
	player.boons.equip(SLOTH_RELOAD)
	player.boons.grant_shield(35.0)
	hud.vitals.advance(0.04)
	_check("Shot 2 boon shield state shows +35 steel-blue groove", hud.vitals.shield_visible and is_equal_approx(hud.vitals.shield_amount, 35.0))
	var img_shield := await _grab()
	var path2 := _out_dir.path_join("02_hud_boon_temp_shield.png")
	_check("Saved 02_hud_boon_temp_shield.png", img_shield.save_png(path2) == OK)

	# 3. 2x enlarged side-by-side closeup of Vitals (Bare HP vs +35 Boon Shield)
	var vr := hud.vitals.get_global_rect().grow(14.0)
	var region := Rect2i(Vector2i(vr.position.floor()), Vector2i(vr.size.ceil()))
	region = region.intersection(Rect2i(Vector2i.ZERO, img_bare.get_size()))
	var crop_bare := img_bare.get_region(region)
	var crop_shield := img_shield.get_region(region)
	crop_bare.convert(Image.FORMAT_RGBA8)
	crop_shield.convert(Image.FORMAT_RGBA8)
	crop_bare.resize(crop_bare.get_width() * 2, crop_bare.get_height() * 2, Image.INTERPOLATE_LANCZOS)
	crop_shield.resize(crop_shield.get_width() * 2, crop_shield.get_height() * 2, Image.INTERPOLATE_LANCZOS)
	var gap := 24
	var pad := 20
	var collage := Image.create(crop_bare.get_width() * 2 + gap + pad * 2, crop_bare.get_height() + pad * 2, false, Image.FORMAT_RGBA8)
	collage.fill(Color("0b0c10"))
	collage.blit_rect(crop_bare, Rect2i(Vector2i.ZERO, crop_bare.get_size()), Vector2i(pad, pad))
	collage.blit_rect(crop_shield, Rect2i(Vector2i.ZERO, crop_shield.get_size()), Vector2i(pad + crop_bare.get_width() + gap, pad))
	var path3 := _out_dir.path_join("03_vitals_side_by_side_closeup.png")
	_check("Saved 03_vitals_side_by_side_closeup.png", collage.save_png(path3) == OK)

	# 4. 4-slot-full BoonPicker via live BoonOffers.pick (zero swap warnings, 100% owned-sin Traits/Duals)
	player.boons.equip(FEAR_BLADE)
	player.boons.equip(WRATH_DASH)
	player.boons.equip(SLOTH_PULSE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261210
	var offer := BoonOffers.pick(player.boons, rng, 3, -1, [], false)
	var no_swaps := offer.size() == 3
	for c in offer:
		if BoonOffers._would_replace(c, player.boons) or c.sin == BoonData.Sin.SORROW:
			no_swaps = false
	_check("Shot 4 live 4-slot-full offer has 3 cards, 0 swaps, 0 unowned sins", no_swaps)

	var picker := PICKER_SCENE.instantiate() as BoonPicker
	add_child(picker)
	picker.setup(offer, player.boons, "满槽赐福 · 仅限已持有流派成长", 2)
	await get_tree().create_timer(0.85, true).timeout
	var img_picker := await _grab()
	var path4 := _out_dir.path_join("04_boon_picker_4slots_full.png")
	_check("Saved 04_boon_picker_4slots_full.png", img_picker.save_png(path4) == OK)

	picker.dismiss_for_transition()
	picker.queue_free()
	stage.queue_free()
	await _frames(4)
