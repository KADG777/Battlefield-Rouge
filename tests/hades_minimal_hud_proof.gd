extends Node
## Live-rendered GPU (Forward+) screenshot verification for the Hades x FPS
## frameless minimal HUD & StasisHub vs Combat scene-adaptive HUD.
## Outputs into --out=/tmp/hades_hud_verify (never committed into git):
##   1) 01_stasis_hub_hud.png
##   2) 02_combat_hud_rich.png
##   3) 03_combat_hud_fresh_default.png

const SLOTH_GUN := preload("res://buffs/resources/sloth/sloth_gun_pulse.tres")
const WRATH_BLADE := preload("res://buffs/resources/wrath/wrath_blade_sweep.tres")
const FEAR_DASH := preload("res://buffs/resources/fear/tremor_decoy.tres")
const SORROW_PULSE := preload("res://buffs/resources/sorrow/sorrow_pulse.tres")
const SLOTH_TRAIT := preload("res://buffs/resources/sloth/sloth_drowsy.tres")
const WRATH_TRAIT := preload("res://buffs/resources/wrath/wrath_frenzy.tres")

var _out_dir := "/tmp/hades_hud_verify"
var _failures := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.begins_with("res://") or _out_dir.begins_with("user://"):
		_out_dir = ProjectSettings.globalize_path(_out_dir)
	if DisplayServer.get_name() == "headless":
		push_error("hades_minimal_hud_proof requires a native GPU display")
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

	var prev_override := MetaProgression.override_path
	var temp_save := "user://hades_hud_proof_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	MetaProgression.override_path = temp_save
	MetaProgression.reset_profile()
	MetaProgression.save()

	await _capture_stasis_hub()
	await _capture_combat_rich()
	await _capture_combat_fresh_default()

	MetaProgression.override_path = prev_override
	var abs_save := ProjectSettings.globalize_path(temp_save)
	if FileAccess.file_exists(abs_save):
		DirAccess.remove_absolute(abs_save)
	if FileAccess.file_exists(abs_save + ".bak"):
		DirAccess.remove_absolute(abs_save + ".bak")
	MetaProgression.load_save()
	get_tree().paused = false

	print("HADES_MINIMAL_HUD_PROOF %s" % ("ALL PASSED" if _failures == 0 else "FAIL (%d)" % _failures))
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


func _grab_and_save(filename: String) -> void:
	await _frames(6)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _out_dir.path_join(filename)
	var err := img.save_png(path)
	_check("Saved %s (%dx%d)" % [path, img.get_width(), img.get_height()], err == OK)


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


func _capture_stasis_hub() -> void:
	print("== Capturing 01_stasis_hub_hud.png")
	MetaProgression.reset_profile()
	MetaProgression.will_shards = 1280
	MetaProgression.reality_anchors = 9
	MetaProgression.mirror_ranks["reroll"] = 3
	MetaProgression.mirror_ranks["reroute_authority"] = 2
	MetaProgression.set_mirror_side("r8", "A")
	MetaProgression.unlock_keepsake_direct("sloth_gear", false)
	MetaProgression.keepsake_clears["sloth_gear"] = KeepsakeCatalog.STAR_3_CLEARS
	MetaProgression.equip_keepsake("sloth_gear", false)
	MetaProgression.save()

	var tree := get_tree()
	tree.current_scene = null
	RunState.clear_fixture()
	RunDirector.randomize_realm_order = false
	RunDirector.enter_hub("proof_hud")
	await _frames(8)

	var hub := tree.current_scene as StasisHub
	_check("StasisHub mounted for capture", hub != null)
	if hub != null:
		hub.player.set_process(false)
		hub.player.set_physics_process(false)
		# Refresh wallet cleanly so full 4-currency stack renders without transient deltas
		hub.hub_resource_wallet.setup_hub()
		hub.hub_build_rail.refresh()
		await _grab_and_save("01_stasis_hub_hud.png")
		hub.queue_free()
		tree.current_scene = null
		await _frames(4)


func _capture_combat_rich() -> void:
	print("== Capturing 02_combat_hud_rich.png")
	MetaProgression.reset_profile()
	MetaProgression.will_shards = 1280
	MetaProgression.reality_anchors = 9
	MetaProgression.mirror_ranks["defiance"] = 3
	MetaProgression.set_mirror_side("r3", "A")
	MetaProgression.defiance_used_count = 1
	MetaProgression.mirror_ranks["reflex"] = 3
	MetaProgression.set_mirror_side("r4", "A")
	MetaProgression.mirror_ranks["reroll"] = 3
	MetaProgression.mirror_ranks["reroute_authority"] = 2
	MetaProgression.unlock_keepsake_direct("wrath_newsprint", false)
	MetaProgression.keepsake_clears["wrath_newsprint"] = KeepsakeCatalog.STAR_2_CLEARS
	MetaProgression.equip_keepsake("wrath_newsprint", false)
	MetaProgression.save()

	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(8102, false)
	RunDirector.order.assign([0, 1, 2, 3])
	RunDirector.rerolls = 3
	RunDirector.door_rerolls = 2
	RunDirector.add_mind_dust(120)

	var stage := (load("res://maps/realms/sloth_1.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	stage.edict_snapshot = {"total_heat": 4, "extreme_measures_rank": 0, "floor_time_limit_sec": 0.0}
	add_child(stage)
	await _frames(8)
	get_tree().paused = false
	_freeze_stage(stage)

	# Trim to 3 remaining enemies to showcase high-contrast straggler radar rings + "剩余 3"
	var living: Array[Enemy] = []
	for e: Enemy in stage.enemies:
		if is_instance_valid(e) and e.health != null and not e.health.is_dead():
			living.append(e)
	for i in range(3, living.size()):
		living[i].health.apply_damage(99999.0, Hitbox.BodyPart.BODY, stage.player, {"true_damage": true})
	await _frames(3)
	for i in mini(3, living.size()):
		if is_instance_valid(living[i]) and not living[i].health.is_dead():
			living[i].global_position = stage.player.global_position + [
				Vector3(-7.0, 0.2, -11.0),
				Vector3(6.5, 0.2, -13.0),
				Vector3(1.5, 0.2, -16.0),
			][i]

	# Equip 4 diverse-domain core boons + 2 traits (shows lit diamonds + "+2" side badge)
	stage.player.boons.equip(SLOTH_GUN)
	stage.player.boons.equip(WRATH_BLADE)
	stage.player.boons.equip(FEAR_DASH)
	stage.player.boons.equip(SORROW_PULSE)
	stage.player.boons.equip(SLOTH_TRAIT)
	stage.player.boons.equip(WRATH_TRAIT)
	stage.player.boons.upgrade_boon(WRATH_BLADE.id)

	# Set realistic mid-combat HP (82 / 100), ammo (4 / 6), full dash (2 / 2), and trigger Mind Dust +25 popup
	stage.player.health.health = minf(82.0, stage.player.health.max_health)
	stage.player.weapon.ammo = mini(4, stage.player.weapon.magazine_capacity())
	stage.hud.vitals.advance(0.0)
	stage.hud.build_rail.refresh()
	stage.hud.resource_wallet.refresh()
	RunDirector.add_mind_dust(25)
	stage.hud.mind_dust_badge.step_animation(0.16)
	stage.hud.minimap.queue_redraw()
	if is_instance_valid(stage.edict_overlay):
		stage.edict_overlay.update_state(4, null, 0)

	await _grab_and_save("02_combat_hud_rich.png")
	stage.queue_free()
	await _frames(4)


func _capture_combat_fresh_default() -> void:
	print("== Capturing 03_combat_hud_fresh_default.png")
	MetaProgression.reset_profile()
	MetaProgression.will_shards = 0
	MetaProgression.reality_anchors = 0
	MetaProgression.save()

	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(8103, false)
	RunDirector.order.assign([0, 1, 2, 3])
	RunDirector.rerolls = 0
	RunDirector.door_rerolls = 0

	var stage := (load("res://maps/realms/sloth_1.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	add_child(stage)
	await _frames(8)
	get_tree().paused = false
	_freeze_stage(stage)

	stage.hud.vitals.advance(0.0)
	stage.hud.build_rail.refresh()
	stage.hud.resource_wallet.refresh()
	stage.hud.minimap.queue_redraw()

	await _grab_and_save("03_combat_hud_fresh_default.png")
	stage.queue_free()
	await _frames(4)
