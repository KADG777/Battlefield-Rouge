extends Node
## Live-rendered GPU screenshot proof for Wave 1 V3 Honed Matte Obsidian Crystal HUD:
## 1) 01_combat_hud_sloth_full.png  (Sloth sunlit floor + full Crystal HUD + Boss + Heat/SimClock)
## 2) 02_combat_hud_dark_realm.png  (Fear dark cathedral + Boss shield + Gatling thermostat + Crystal HUD)
## 3) 03_combat_hud_closeup.png     (2x enlarged real-render collage: Vitals, 4+1 Ability Dock, Boss Bar, Weapon Panels)

var _out_dir := "res://docs/proof/crystal-hud-wave1"
var _failures := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.begins_with("res://") or _out_dir.begins_with("user://"):
		_out_dir = ProjectSettings.globalize_path(_out_dir)
	if DisplayServer.get_name() == "headless":
		push_error("crystal_hud_wave1_proof requires a native GPU display")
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

	var sloth_img := await _capture_sloth_full()
	var fear_img := await _capture_dark_realm()
	_check("Captured sloth and dark realm frames", sloth_img != null and fear_img != null)
	if sloth_img != null and fear_img != null:
		_compose_closeup(sloth_img, fear_img)

	print("CRYSTAL_HUD_WAVE1_PROOF %s" % ("ALL PASSED" if _failures == 0 else "FAIL (%d)" % _failures))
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
	await _frames(4)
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


func _capture_sloth_full() -> Image:
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(1042, false)
	RunDirector.order.assign([0, 1, 2, 3])
	RunDirector.add_mind_dust(245)

	var stage := (load("res://maps/realms/sloth_boss.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	add_child(stage)
	await _frames(8)
	_freeze_stage(stage)

	var player := stage.player
	var hud: RealmHUD = stage.hud

	# Equip representative boons & fragments so every HUD cluster displays rich live data
	player.fragments.acquire(PsycheFragments.SLOTH)
	player.fragments.acquire(PsycheFragments.SORROW)
	player.fragments.barrier = 28.0
	player.stats.base[Stats.SKILL_UNLOCKED] = 1.0
	player.stats.base[Stats.RELOAD_BLAST_DAMAGE] = 60.0
	for card: BoonData in BoonCatalog.all():
		if card.slot == BoonData.Slot.GUN and card.sin == PsycheFragments.SLOTH:
			player.boons.equip(card)
			break
	for card: BoonData in BoonCatalog.all():
		if card.slot == BoonData.Slot.BLADE and card.sin == PsycheFragments.WRATH:
			player.boons.equip(card)
			break
	for card: BoonData in BoonCatalog.all():
		if card.slot == BoonData.Slot.PULSE and card.sin == PsycheFragments.SORROW:
			player.boons.equip(card)
			break
	player.boons.pulse_cooldown_duration = 8.0
	player.boons.pulse_cooldown_remaining = 3.2

	# Stage Vitals: continuous HP with ash damage trail, steel-blue Sorrow barrier shield, Shift dashes
	player.health.max_health = 100.0
	player.health.health = 88.0
	hud.vitals.setup(player)
	player.health.health = 74.0
	hud.vitals.advance(0.08)

	# Stage Pistol ammo (6/8 loaded obsidian chambers)
	player.weapon.ammo = 6
	hud.weapon_panel.setup(player.weapon)

	# Stage Boss bar: continuous antique bronze bar with oxblood damage trail
	if is_instance_valid(stage.boss) and stage.boss.health != null:
		var bh := stage.boss.health
		bh.health = bh.max_health * 0.79
		hud._boss_bar.setup(bh, CrystalStyle.sin_accent(stage.realm))
		bh.health = bh.max_health * 0.68
		hud._boss_bar._advance(0.06)

	# Stage EdictRunOverlay (Heat 6 + SimClock countdown below MindDustBadge)
	var edict_overlay := EdictRunOverlay.new()
	add_child(edict_overlay)
	var timer := EdictFloorTimer.new()
	timer.enabled = true
	timer.remaining_seconds = 252.0
	edict_overlay.update_state(6, timer, 1)

	await _frames(6)
	# Non-overlap layout checks across HUD clusters
	var vr := hud.vitals.get_global_rect()
	var ar := hud._ability_dock.get_global_rect()
	var wr := hud.weapon_panel.get_global_rect()
	var br := hud._boss_header.get_global_rect()
	var md := hud.mind_dust_badge.get_global_rect()
	var bs := hud._boon_strip.get_global_rect()
	var ep := edict_overlay._pill.get_global_rect()
	_check("Sloth bottom HUD non-overlapping (Vitals / AbilityDock / Weapon)", not vr.intersects(ar) and not ar.intersects(wr))
	_check("Sloth top-right stack non-overlapping (BoonStrip / MindDust / EdictPill)", not bs.intersects(md) and not md.intersects(ep))
	_check("Sloth top plaques clear of Boss header", not hud._realm_plaque.get_global_rect().intersects(br) and not br.intersects(bs))

	var img := await _grab_viewport_image()
	var path := _out_dir.path_join("01_combat_hud_sloth_full.png")
	_check("Saved 01_combat_hud_sloth_full.png", img.save_png(path) == OK)

	edict_overlay.queue_free()
	stage.queue_free()
	await _frames(4)
	return img


func _capture_dark_realm() -> Image:
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(2088, false)
	RunDirector.order.assign([1, 2, 3, 0])
	RunDirector.add_mind_dust(410)

	var stage := (load("res://maps/realms/fear_boss.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	add_child(stage)
	await _frames(8)
	_freeze_stage(stage)

	var player := stage.player
	var hud: RealmHUD = stage.hud

	# Switch weapon to Gatling + Thermostat aspect inside sweet-spot thermal zone
	var gatling_spec := WeaponCatalog.get_spec("gatling")
	if gatling_spec != null and not gatling_spec.data_path.is_empty():
		var gdata := load(gatling_spec.data_path) as WeaponData
		if gdata != null:
			player.weapon.data = gdata.duplicate(true)
			player.weapon.set_aspect("gatling_thermostat", 3)
			player.weapon.ammo = 42
			player.weapon.overheat_heat = 0.68
	hud.weapon_panel.setup(player.weapon)

	player.fragments.acquire(PsycheFragments.SLOTH)
	player.fragments.acquire(PsycheFragments.FEAR)
	player.fragments.resonance_cooldown = 4.5
	player.stats.base[Stats.SKILL_UNLOCKED] = 1.0
	for card: BoonData in BoonCatalog.all():
		if card.slot == BoonData.Slot.GUN and card.sin == PsycheFragments.FEAR:
			player.boons.equip(card)
			break
	for card: BoonData in BoonCatalog.all():
		if card.slot == BoonData.Slot.DASH and card.sin == PsycheFragments.SORROW:
			player.boons.equip(card)
			break

	# Stage Vitals: lower HP with visible ash trail + shield + dash
	player.health.max_health = 100.0
	player.health.health = 78.0
	hud.vitals.setup(player)
	player.health.health = 58.0
	hud.vitals.advance(0.08)

	# Stage Boss bar: Phase 2 + active steel-blue Boss shield strip + oxblood trail
	if is_instance_valid(stage.boss) and stage.boss.health != null:
		var bh := stage.boss.health
		stage.boss.boss_phase = 2
		bh.max_shield = bh.max_health * 0.15
		bh.shield_points = bh.max_shield * 0.72
		bh.health = bh.max_health * 0.56
		hud._boss_bar.setup(bh, CrystalStyle.sin_accent(stage.realm))
		bh.health = bh.max_health * 0.44
		hud._boss_bar._advance(0.06)

	var edict_overlay := EdictRunOverlay.new()
	add_child(edict_overlay)
	var timer := EdictFloorTimer.new()
	timer.enabled = true
	timer.remaining_seconds = 48.0
	edict_overlay.update_state(12, timer, 2)

	await _frames(6)
	var img := await _grab_viewport_image()
	var path := _out_dir.path_join("02_combat_hud_dark_realm.png")
	_check("Saved 02_combat_hud_dark_realm.png", img.save_png(path) == OK)

	edict_overlay.queue_free()
	stage.queue_free()
	await _frames(4)
	return img


func _compose_closeup(sloth_img: Image, fear_img: Image) -> void:
	# Compose a crisp 1920x1080 2x closeup inspection sheet directly from live GPU captures
	var out := Image.create(1920, 1080, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.022, 0.025, 0.032, 1.0))

	# 1. Vitals closeup (Sloth bottom-left 10..430 x 936..1072 -> 420x136, scaled 2x -> 840x272)
	_blit_scaled_crop(sloth_img, Rect2i(10, 936, 420, 136), out, Vector2i(60, 72), 2.0)

	# 2. Boss continuous bar closeup (Sloth top-center 630..1290 x 8..120 -> 660x112, scaled 1.38x -> 910x154)
	_blit_scaled_crop(sloth_img, Rect2i(630, 8, 660, 112), out, Vector2i(950, 72), 1.38)
	# Also show Fear Phase-2 + Shield Boss bar directly underneath
	_blit_scaled_crop(fear_img, Rect2i(630, 8, 660, 112), out, Vector2i(950, 246), 1.38)

	# 3. 4+1 Ability Dock + 3D obsidian shard closeup (Sloth bottom-center 736..1184 x 936..1072 -> 448x136, scaled 2x -> 896x272)
	_blit_scaled_crop(sloth_img, Rect2i(736, 936, 448, 136), out, Vector2i(60, 520), 2.0)

	# 4. Weapon Panels closeup: Pistol obsidian chambers (Sloth) + Gatling Thermostat sweet-spot (Fear)
	_blit_scaled_crop(sloth_img, Rect2i(1564, 936, 344, 136), out, Vector2i(1040, 496), 2.0)
	_blit_scaled_crop(fear_img, Rect2i(1564, 936, 344, 136), out, Vector2i(1040, 782), 2.0)

	var path := _out_dir.path_join("03_combat_hud_closeup.png")
	_check("Saved 03_combat_hud_closeup.png", out.save_png(path) == OK)


func _blit_scaled_crop(src: Image, crop: Rect2i, dst: Image, dst_pos: Vector2i, scale_f: float) -> void:
	var clamped := crop.intersection(Rect2i(Vector2i.ZERO, src.get_size()))
	if clamped.size.x <= 0 or clamped.size.y <= 0:
		return
	var sub := src.get_region(clamped)
	if sub.get_format() != dst.get_format():
		sub.convert(dst.get_format())
	var tw := int(round(float(clamped.size.x) * scale_f))
	var th := int(round(float(clamped.size.y) * scale_f))
	sub.resize(tw, th, Image.INTERPOLATE_LANCZOS)
	# Subtle cold-slate 2px frame around each closeup crop
	for y in range(maxi(dst_pos.y - 2, 0), mini(dst_pos.y + th + 2, dst.get_height())):
		for x in range(maxi(dst_pos.x - 2, 0), mini(dst_pos.x + tw + 2, dst.get_width())):
			if x < dst_pos.x or x >= dst_pos.x + tw or y < dst_pos.y or y >= dst_pos.y + th:
				dst.set_pixel(x, y, Color(0.28, 0.32, 0.40, 1.0))
	dst.blit_rect(sub, Rect2i(0, 0, tw, th), dst_pos)
