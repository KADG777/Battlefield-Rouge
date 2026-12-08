extends Node
## Live-rendered GPU screenshot proof for the Hades-style minimal bottom HUD cleanup:
## 1) 01_idle_clean_combat.png         (Unlocked/ready abilities fully hidden; bottom-center completely clear)
## 2) 02_active_cooldown_micro_tray.png (Cooling/active abilities surface compact unlabeled crystal cells above bottom-left Vitals)
## 3) 03_bottom_hud_closeup.png         (2x real-render closeup: idle clean vs cooling cells vs charging/stack cells)

const SORROW_PULSE := preload("res://buffs/resources/sorrow/sorrow_pulse.tres")

var _out_dir := "res://docs/proof/hud-minimal"
var _failures := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.begins_with("res://") or _out_dir.begins_with("user://"):
		_out_dir = ProjectSettings.globalize_path(_out_dir)
	if DisplayServer.get_name() == "headless":
		push_error("hud_minimal_proof requires a native GPU display")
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

	var images := await _capture_minimal_hud_states()
	var idle_img: Image = images.get("idle")
	var cooling_img: Image = images.get("cooling")
	var charging_img: Image = images.get("charging")
	_check("Captured all 3 real GPU HUD frames", idle_img != null and cooling_img != null and charging_img != null)
	if idle_img != null and cooling_img != null and charging_img != null:
		_compose_closeup(idle_img, cooling_img, charging_img)

	print("HUD_MINIMAL_PROOF %s" % ("ALL PASSED" if _failures == 0 else "FAIL (%d)" % _failures))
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


func _capture_minimal_hud_states() -> Dictionary:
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
	hud.ability_tray.set_process_all(false)

	# Equip representative boons & fragments
	player.fragments.acquire(PsycheFragments.SLOTH)
	player.fragments.acquire(PsycheFragments.SORROW)
	player.fragments.barrier = 28.0
	player.stats.base[Stats.SKILL_UNLOCKED] = 1.0
	for card: BoonData in BoonCatalog.all():
		if card.slot == BoonData.Slot.GUN and card.sin == PsycheFragments.SLOTH:
			player.boons.equip(card)
			break
	for card: BoonData in BoonCatalog.all():
		if card.slot == BoonData.Slot.BLADE and card.sin == PsycheFragments.WRATH:
			player.boons.equip(card)
			break
	player.boons.equip(SORROW_PULSE)

	# Stage Vitals & Weapon & Boss bar
	player.health.max_health = 100.0
	player.health.health = 88.0
	hud.vitals.setup(player)
	player.health.health = 74.0
	hud.vitals.advance(0.08)
	player.weapon.ammo = 6
	hud.weapon_panel.setup(player.weapon)
	if is_instance_valid(stage.boss) and stage.boss.health != null:
		var bh := stage.boss.health
		bh.health = bh.max_health * 0.79
		hud._boss_bar.setup(bh, CrystalStyle.sin_accent(stage.realm))
		bh.health = bh.max_health * 0.68
		hud._boss_bar._advance(0.06)

	# 1. Idle/Ready state: all abilities unlocked & ready -> micro-tray completely hidden
	player.shield.cancel()
	player.shield.cooldown_remaining = 0.0
	player.boons.pulse_cooldown_remaining = 0.0
	player.fragments.resonance_cooldown = 0.0
	player.combat_traits.stored_rounds = 0
	player.combat_traits.parry_remaining = 0.0
	hud.ability_tray.chrome_allowed = true
	hud.ability_tray.advance_all(0.0)
	await _frames(6)
	_check("Idle state collapses bottom-left tray completely", not hud.ability_tray.visible)
	var idle_img := await _grab_viewport_image()
	_check("Saved 01_idle_clean_combat.png",
		idle_img.save_png(_out_dir.path_join("01_idle_clean_combat.png")) == OK)

	# 2. Cooling state: Shield + Sorrow Pulse + Slumber Resonance cooling -> 3 compact unlabeled cells above Vitals
	player.shield.cooldown_remaining = 3.4
	player.boons.pulse_cooldown_duration = 8.0
	player.boons.pulse_cooldown_remaining = 4.2
	player.fragments.resonance_cooldown = 6.5
	hud.ability_tray.advance_all(0.0)
	await _frames(6)
	var vr := hud.vitals.get_global_rect()
	var tr := hud.ability_tray.get_global_rect()
	_check("Cooling state surfaces 3 unlabeled cells above Vitals without overlap",
		hud.ability_tray.visible and hud.ability_tray.visible_slots().size() == 3
		and not vr.intersects(tr) and tr.end.y <= vr.position.y)
	var cooling_img := await _grab_viewport_image()
	_check("Saved 02_active_cooldown_micro_tray.png",
		cooling_img.save_png(_out_dir.path_join("02_active_cooldown_micro_tray.png")) == OK)

	# 3. Active charging / stacks state: Counter-shield active (35/100) + Melee parry stacks (1/2) + Dangerous magazine (1/1)
	player.shield.cooldown_remaining = 0.0
	player.stats.apply_buff(load("res://buffs/skill_unlock.tres") as Buff)
	player.shield.try_activate()
	player.health.apply_damage(35.0, Hitbox.BodyPart.BODY, stage.boss)
	player.stats.base[Stats.PARRY_CAPACITY] = 2.0
	player.combat_traits.stored_rounds = 1
	player.boons.clear()
	player.stats.base[Stats.RELOAD_BLAST_DAMAGE] = 60.0
	player.weapon.ammo = 0
	player.combat_traits._store_empty_magazine()
	player.weapon.ammo = 6
	player.fragments.resonance_cooldown = 0.0
	hud.vitals.advance(0.0)
	hud.ability_tray.advance_all(0.0)
	await _frames(6)
	_check("Charging/stack state surfaces 3 unlabeled cells above Vitals",
		hud.ability_tray.visible and hud.ability_tray.visible_slots().size() == 3)
	var charging_img := await _grab_viewport_image()

	stage.queue_free()
	await _frames(4)
	return {"idle": idle_img, "cooling": cooling_img, "charging": charging_img}


func _compose_closeup(idle_img: Image, cooling_img: Image, charging_img: Image) -> void:
	var out := Image.create(1920, 1080, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.022, 0.025, 0.032, 1.0))

	# Top: full bottom strip of idle state (0..1920 x 870..1080 -> scaled 0.94x) showing clean bottom-center
	_blit_scaled_crop(idle_img, Rect2i(0, 860, 1920, 220), out, Vector2i(56, 60), 0.94)

	# Bottom-left: 2x closeup of cooling micro-cells above Vitals (10..440 x 875..1072 -> 430x197 -> 860x394)
	_blit_scaled_crop(cooling_img, Rect2i(10, 875, 430, 197), out, Vector2i(56, 360), 2.0)

	# Bottom-right: 2x closeup of charging/stack micro-cells above Vitals (10..440 x 875..1072 -> 430x197 -> 860x394)
	_blit_scaled_crop(charging_img, Rect2i(10, 875, 430, 197), out, Vector2i(980, 360), 2.0)

	var path := _out_dir.path_join("03_bottom_hud_closeup.png")
	_check("Saved 03_bottom_hud_closeup.png", out.save_png(path) == OK)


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
	for y in range(maxi(dst_pos.y - 2, 0), mini(dst_pos.y + th + 2, dst.get_height())):
		for x in range(maxi(dst_pos.x - 2, 0), mini(dst_pos.x + tw + 2, dst.get_width())):
			if x < dst_pos.x or x >= dst_pos.x + tw or y < dst_pos.y or y >= dst_pos.y + th:
				dst.set_pixel(x, y, Color(0.28, 0.32, 0.40, 1.0))
	dst.blit_rect(sub, Rect2i(0, 0, tw, th), dst_pos)
