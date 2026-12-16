extends Node
## Headless regression test for the Hades x FPS frameless minimal HUD &
## StasisHub vs Combat scene-adaptive HUD layout.

const GUN_BOON := preload("res://buffs/resources/sloth/sloth_gun_pulse.tres")
const BLADE_BOON := preload("res://buffs/resources/sloth/sloth_blade_cleave.tres")
const DASH_BOON := preload("res://buffs/resources/sorrow/sorrow_dash_ribbon.tres")
const PULSE_BOON := preload("res://buffs/resources/sorrow/sorrow_pulse.tres")
const TRAIT_BOON := preload("res://buffs/resources/sloth/sloth_drowsy.tres")

var _checks := 0
var _failures := 0
var _finished := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if ok:
		print("  [ok] %s" % label)
	else:
		_failures += 1
		var suffix := (" -- " + detail) if not detail.is_empty() else ""
		print("  [FAIL] %s%s" % [label, suffix])


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _run() -> void:
	var prev_override := MetaProgression.override_path
	var temp_save := "user://hades_minimal_hud_test_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	MetaProgression.override_path = temp_save
	MetaProgression.reset_profile()
	MetaProgression.save()

	await _test_edict_heat_conditional_visibility()
	await _test_stasis_hub_adaptive_hud()
	await _test_combat_hud_default_and_rich_states()

	MetaProgression.override_path = prev_override
	var abs_save := ProjectSettings.globalize_path(temp_save)
	if FileAccess.file_exists(abs_save):
		DirAccess.remove_absolute(abs_save)
	if FileAccess.file_exists(abs_save + ".bak"):
		DirAccess.remove_absolute(abs_save + ".bak")
	MetaProgression.load_save()
	get_tree().paused = false
	_finished = true

	var ok := _failures == 0 and _finished
	print("HADES_MINIMAL_HUD_TEST %s (%d checks, %d failed)" % [
		"ALL PASSED" if ok else "FAIL",
		_checks,
		_failures,
	])
	get_tree().quit(0 if ok else 1)


func _test_edict_heat_conditional_visibility() -> void:
	print("== EdictRunOverlay conditional visibility (heat == 0 hidden, heat > 0 top-left)")
	var overlay := EdictRunOverlay.new()
	add_child(overlay)
	await _frames(2)

	_check("EdictRunOverlay starts hidden by default", not overlay.is_heat_visible())
	overlay.update_state(0, null, 0)
	_check("EdictRunOverlay stays hidden when total_heat == 0", not overlay.is_heat_visible())

	overlay.update_state(4, null, 0)
	_check("EdictRunOverlay shows compact top-left heat badge when heat > 0",
		overlay.is_heat_visible() and overlay.displayed_heat() == 4
		and overlay._heat_label.text == "4"
		and overlay._pill.offset_left >= 164.0 and overlay._pill.offset_left < 300.0
		and not overlay._timer_label.visible and not overlay._status_label.visible,
		"visible=%s text=%s left=%.1f" % [overlay.is_heat_visible(), overlay._heat_label.text, overlay._pill.offset_left])

	overlay.update_state(0, null, 0)
	_check("EdictRunOverlay hides again when heat returns to 0", not overlay.is_heat_visible())

	overlay.queue_free()
	await _frames(2)


func _test_stasis_hub_adaptive_hud() -> void:
	print("== StasisHub adaptive HUD (full meta wallet + keepsake, zero combat chrome)")
	MetaProgression.reset_profile()
	MetaProgression.will_shards = 420
	MetaProgression.reality_anchors = 7
	MetaProgression.mirror_ranks["reroll"] = 2
	MetaProgression.mirror_ranks["reroute_authority"] = 1
	MetaProgression.set_mirror_side("r8", "A")
	MetaProgression.unlock_keepsake_direct("sloth_gear", false)
	MetaProgression.keepsake_clears["sloth_gear"] = KeepsakeCatalog.STAR_2_CLEARS
	MetaProgression.equip_keepsake("sloth_gear", false)
	MetaProgression.save()

	var tree := get_tree()
	tree.current_scene = null
	RunState.clear_fixture()
	RunDirector.randomize_realm_order = false
	RunDirector.enter_hub("test_hades_hud")
	await _frames(4)

	var hub := tree.current_scene as StasisHub
	_check("StasisHub mounts cleanly", hub != null)
	if hub == null:
		return

	var wallet := hub.hub_resource_wallet
	var rail := hub.hub_build_rail
	var weapon_hud := hub.get_node_or_null("HubInterface/HubWeaponPanel") as EditorialWeaponPanel
	_check("StasisHub hides combat elements (no RealmHUD, Minimap, Vitals, hidden ammo)",
		hub.find_children("*", "RealmHUD", true, false).is_empty()
		and hub.find_children("*", "Minimap", true, false).is_empty()
		and hub.find_children("*", "Vitals", true, false).is_empty()
		and weapon_hud != null and not weapon_hud.visible)

	_check("StasisHub shows full meta wallet stack (will_shard, reality_anchor, reroll_die, door_die)",
		is_instance_valid(wallet) and wallet.visible and wallet.mode == ResourceWalletHUD.Mode.HUB
		and wallet.visible_resource_ids() == ["will_shard", "reality_anchor", "reroll_die", "door_die"]
		and wallet.displayed_amount("will_shard") == 420
		and wallet.displayed_amount("reality_anchor") == 7
		and wallet.displayed_amount("reroll_die") == 2,
		"ids=%s" % [wallet.visible_resource_ids()])

	_check("StasisHub left rail shows equipped Keepsake & star rank without combat core slots",
		is_instance_valid(rail) and rail.visible and rail.mode == HadesBuildRail.Mode.HUB
		and rail.slot_states().is_empty()
		and rail.has_visible_keepsake() and rail.keepsake_id() == "sloth_gear" and rail.keepsake_rank() == 2,
		"ks=%s rank=%d" % [rail.keepsake_id(), rail.keepsake_rank()])

	hub.queue_free()
	tree.current_scene = null
	await _frames(3)


func _test_combat_hud_default_and_rich_states() -> void:
	print("== Combat RealmHUD default (heat=0, revives=0) & rich build transitions")
	MetaProgression.reset_profile()
	MetaProgression.will_shards = 310
	MetaProgression.reality_anchors = 5
	MetaProgression.save()

	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(6101, false)
	RunDirector.rerolls = 0
	RunDirector.door_rerolls = 0

	var stage := (load("res://maps/realms/sloth_1.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	add_child(stage)
	await _frames(4)
	get_tree().paused = false

	var player := stage.player
	var hud: RealmHUD = stage.hud
	player.set_process(false)
	player.set_physics_process(false)
	for enemy: Enemy in stage.enemies:
		if is_instance_valid(enemy):
			enemy.set_process(false)
			enemy.set_physics_process(false)

	# 1. Fresh default state: heat=0 hidden, revives=0 hidden, wallet collapsed to mind_dust only
	_check("Fresh combat room has no EdictRunOverlay when heat == 0",
		not is_instance_valid(stage.edict_overlay) or not stage.edict_overlay.is_heat_visible())
	_check("Vitals starts frameless with 0 revives taking zero space and 3D dash_wing loaded",
		hud.vitals.revive_max_count == 0 and hud.vitals.revive_remaining_count == 0
		and hud.vitals.revive_pips.is_empty()
		and hud.vitals._dash_tex != null
		and not ("_slab" in hud.vitals))
	_check("Combat wallet collapses meta currencies and hides 0-count dice",
		hud.resource_wallet.mode == ResourceWalletHUD.Mode.COMBAT
		and hud.resource_wallet.visible_resource_ids() == ["mind_dust"],
		"ids=%s" % [hud.resource_wallet.visible_resource_ids()])
	_check("Left HadesBuildRail mounts 4 unlit core slots and equipped default keepsake",
		is_instance_valid(hud.build_rail) and hud.build_rail.visible
		and hud.build_rail.slot_states().size() == 4
		and not bool(hud.build_rail.slot_states()[0]["equipped"])
		and hud.build_rail.auxiliary_boon_count() == 0
		and hud.build_rail.keepsake_id() == KeepsakeCatalog.DEFAULT_KEEPSAKE_ID)
	_check("Top-left frameless objective shows remaining enemy count beside radar",
		hud.minimap.visible and hud._realm_plaque.visible
		and hud._objective.text.contains("剩余"),
		"objective='%s'" % hud._objective.text)

	# 2. Rich combat state: revives (R3-A + R3-B), boons + trait, reroll/door dice, dust +N delta, heat > 0
	MetaProgression.mirror_ranks["defiance"] = 2
	MetaProgression.set_mirror_side("r3", "A")
	MetaProgression.defiance_used_count = 1
	hud.vitals.advance(0.0)
	_check("Vitals tracks R3-A Defiance remaining (1/2) accurately",
		hud.vitals.revive_max_count == 2 and hud.vitals.revive_remaining_count == 1
		and bool(hud.vitals.revive_pips[0]["available"])
		and not bool(hud.vitals.revive_pips[1]["available"]))

	MetaProgression.mirror_ranks["stubborn_ember"] = 1
	MetaProgression.set_mirror_side("r3", "B")
	MetaProgression.stubborn_ember_used_in_room = false
	hud.vitals.advance(0.0)
	_check("Vitals tracks R3-B Stubborn Ember (1 available -> 0 when used)",
		hud.vitals.revive_max_count == 1 and hud.vitals.revive_remaining_count == 1
		and str(hud.vitals.revive_pips[0]["icon_id"]) == "mirror_stubborn_ember")
	MetaProgression.stubborn_ember_used_in_room = true
	hud.vitals.advance(0.0)
	_check("Vitals marks spent Stubborn Ember unavailable",
		hud.vitals.revive_max_count == 1 and hud.vitals.revive_remaining_count == 0)

	# Equip core boons + auxiliary trait boon
	player.boons.equip(GUN_BOON)
	player.boons.equip(BLADE_BOON)
	player.boons.equip(DASH_BOON)
	player.boons.equip(PULSE_BOON)
	player.boons.equip(TRAIT_BOON)
	await _frames(2)
	var states := hud.build_rail.slot_states()
	var all_lit := true
	for st in states:
		all_lit = all_lit and bool(st["equipped"])
	_check("Left HadesBuildRail lights all 4 core slots and shows +1 auxiliary badge",
		all_lit and hud.build_rail.auxiliary_boon_count() == 1,
		"states=%s aux=%d" % [states, hud.build_rail.auxiliary_boon_count()])

	# Dice + Mind Dust gain popup + transient meta shard pickup
	RunDirector.rerolls = 3
	RunDirector.door_rerolls = 2
	hud.resource_wallet.refresh()
	RunDirector.add_mind_dust(35)
	await _frames(2)
	_check("Combat wallet reveals non-zero reroll/door dice and Mind Dust +35 popup",
		hud.resource_wallet.visible_resource_ids() == ["reroll_die", "door_die", "mind_dust"]
		and hud.mind_dust_badge.displayed_amount() == RunDirector.mind_dust
		and hud.mind_dust_badge.active_popup_count() >= 1
		and hud.mind_dust_badge.last_popup_text() == "+35",
		"ids=%s popup=%s" % [hud.resource_wallet.visible_resource_ids(), hud.mind_dust_badge.last_popup_text()])

	hud.resource_wallet.notify_delta("will_shard", 20)
	_check("Transient will_shard pickup pops up briefly during combat then collapses",
		hud.resource_wallet.visible_resource_ids().has("will_shard"))
	hud.resource_wallet.step_animation(ResourceWalletHUD.TRANSIENT_DURATION + 0.2)
	_check("Transient will_shard collapses back out after duration",
		not hud.resource_wallet.visible_resource_ids().has("will_shard"))

	# Geometry non-overlap check across all 4 corners + left rail
	var mr := hud.minimap.get_global_rect()
	var pr := hud._realm_plaque.get_global_rect()
	var rail_r := hud.build_rail.get_global_rect()
	var vr := hud.vitals.get_global_rect()
	var wr := hud.weapon_panel.get_global_rect()
	var wallet_r := hud.resource_wallet.get_global_rect()
	_check("Combat HUD corners and left rail do not overlap each other",
		not mr.intersects(pr) and not mr.intersects(rail_r) and not rail_r.intersects(vr)
		and not vr.intersects(wr) and not wr.intersects(wallet_r),
		"minimap=%s plaque=%s rail=%s vitals=%s weapon=%s wallet=%s" % [mr, pr, rail_r, vr, wr, wallet_r])

	stage.queue_free()
	await _frames(3)
