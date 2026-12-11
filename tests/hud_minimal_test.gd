extends Node
## Headless scene test for the Hades-style minimal bottom HUD cleanup.
## Covers the visibility state machine (HIDDEN_LOCKED, HIDDEN_IDLE, ACTIVE_CHARGING,
## COOLING), zero key labels, removal of center-bottom 5-slot dock / fake F slot /
## [Q] resonance banner, and bottom-left compact tray placement across RealmHUD,
## ClimaxCombatHUD, and Zone HUD.

const PULSE_BOON := preload("res://buffs/resources/sloth/sloth_pulse.tres")

var _checks := 0
var _failures := 0
var _finished := false


func _ready() -> void:
	await _run()
	var ok := _failures == 0 and _finished
	print("HUD_MINIMAL_TEST %s (%d checks, %d failed%s)" % [
		"ALL PASSED" if ok else "FAIL",
		_checks,
		_failures,
		"" if _finished else ", incomplete",
	])
	get_tree().quit(0 if ok else 1)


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


func _collect_descendants(root: Node, out: Array[Node]) -> void:
	for child in root.get_children():
		out.append(child)
		_collect_descendants(child, out)


func _has_forbidden_key_labels(root: Node) -> String:
	var nodes: Array[Node] = []
	_collect_descendants(root, nodes)
	for n in nodes:
		if n is AbilitySlot:
			var slot := n as AbilitySlot
			if slot.has_key_label() or ("key_text" in slot):
				return "AbilitySlot '%s' still exposes key label" % slot.name
		if n is Label:
			var lbl := n as Label
			if lbl.is_visible_in_tree() and (lbl.text.contains("沉睡共鸣") or lbl.text.contains("[ G ]")
					or lbl.text.contains("[ V ]") or lbl.text.contains("[ C ]")
					or lbl.text.contains("[ Q ]") or lbl.text.contains("[ F ]")):
				return "Visible label '%s' carries forbidden ability key text: %s" % [lbl.name, lbl.text]
	return ""


func _run() -> void:
	await _test_realm_hud_minimal_state_machine()
	await _test_climax_hud_minimal_cleanup()
	await _test_zone_hud_minimal_cleanup()
	await get_tree().create_timer(0.1).timeout
	_finished = true


func _test_realm_hud_minimal_state_machine() -> void:
	print("== RealmHUD minimal state machine & geometry")
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(3101, false)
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

	var tray := hud.ability_tray
	_check("RealmHUD exposes bottom-left AbilityStatusTray", is_instance_valid(tray))
	_check("RealmHUD removed center-bottom AbilityDock, SignatureSlot (fake F), and _resonance",
		hud._root.get_node_or_null("AbilityDock") == null
		and hud._root.find_child("SignatureSlot", true, false) == null
		and not ("_ability_dock" in hud) and not ("_sig_slot" in hud) and not ("_resonance" in hud))

	var shield_slot := tray.get_node("ShieldSlot") as AbilitySlot
	var melee_slot := tray.get_node("MeleeSlot") as AbilitySlot
	var pulse_slot := tray.get_node("PulseSlot") as AbilitySlot
	var res_slot := tray.get_node("ResonanceSlot") as AbilitySlot
	tray.set_process_all(false)

	# 1. Locked / baseline state -> every slot & tray completely hidden
	player.stats.clear_buffs()
	player.stats.base[Stats.SKILL_UNLOCKED] = 0.0
	player.stats.base[Stats.PARRY_CAPACITY] = 0.0
	player.stats.base[Stats.RELOAD_BLAST_DAMAGE] = 0.0
	player.boons.clear()
	player.fragments.shards.clear()
	player.fragments.resonance_cooldown = 0.0
	player.combat_traits.stored_rounds = 0
	player.combat_traits.parry_remaining = 0.0
	tray.advance_all(0.0)
	await _frames(2)

	_check("Locked abilities enter HIDDEN_LOCKED and Base Mind Pulse starts HIDDEN_IDLE (all invisible)",
		shield_slot.display_state == AbilitySlot.DisplayState.HIDDEN_LOCKED
		and melee_slot.display_state == AbilitySlot.DisplayState.HIDDEN_LOCKED
		and pulse_slot.display_state == AbilitySlot.DisplayState.HIDDEN_IDLE
		and pulse_slot.pulse_mode and not pulse_slot.locked
		and res_slot.display_state == AbilitySlot.DisplayState.HIDDEN_LOCKED
		and not shield_slot.visible and not melee_slot.visible
		and not pulse_slot.visible and not res_slot.visible)
	_check("Tray collapses completely when all abilities are locked or idle", not tray.visible)

	# 2. Unlocked & ready/idle -> still completely hidden
	player.stats.base[Stats.SKILL_UNLOCKED] = 1.0
	player.stats.base[Stats.PARRY_CAPACITY] = 2.0
	player.boons.equip(PULSE_BOON)
	player.boons.pulse_cooldown_remaining = 0.0
	player.fragments.acquire(PsycheFragments.SLOTH)
	player.fragments.resonance_cooldown = 0.0
	tray.advance_all(0.0)
	await _frames(2)

	_check("Unlocked & ready/idle abilities enter HIDDEN_IDLE and stay invisible",
		shield_slot.display_state == AbilitySlot.DisplayState.HIDDEN_IDLE
		and melee_slot.display_state == AbilitySlot.DisplayState.HIDDEN_IDLE
		and pulse_slot.display_state == AbilitySlot.DisplayState.HIDDEN_IDLE
		and res_slot.display_state == AbilitySlot.DisplayState.HIDDEN_IDLE
		and not shield_slot.visible and not melee_slot.visible
		and not pulse_slot.visible and not res_slot.visible)
	_check("Tray stays collapsed when all unlocked abilities are idle/ready", not tray.visible)

	# 3. Shield active -> surfaces only shield micro-cell; then cooling -> stays visible; then ready -> hides again
	_check("Shield activates in test", player.shield.try_activate())
	tray.advance_all(0.0)
	_check("Active shield enters ACTIVE_CHARGING and surfaces tray with 1 visible cell",
		shield_slot.display_state == AbilitySlot.DisplayState.ACTIVE_CHARGING
		and shield_slot.visible and tray.visible and tray.visible_slots() == [shield_slot])

	player.shield.active_remaining = 0.0
	player.shield.cooldown_remaining = 4.5
	tray.advance_all(0.0)
	_check("Cooling shield enters COOLING and remains visible",
		shield_slot.display_state == AbilitySlot.DisplayState.COOLING
		and shield_slot.visible and tray.visible and shield_slot.cooldown_fraction > 0.0)

	player.shield.cooldown_remaining = 0.0
	tray.advance_all(0.0)
	_check("Finished shield cooldown returns to HIDDEN_IDLE and collapses tray",
		shield_slot.display_state == AbilitySlot.DisplayState.HIDDEN_IDLE
		and not shield_slot.visible and not tray.visible)

	# 4. Pulse boon cooling & Resonance cooling surface compact cells
	player.boons.pulse_cooldown_duration = 10.0
	player.boons.pulse_cooldown_remaining = 4.0
	player.fragments.resonance_cooldown = 6.0
	tray.advance_all(0.0)
	await _frames(2)

	_check("Cooling pulse and resonance surface exactly 2 micro-cells",
		pulse_slot.display_state == AbilitySlot.DisplayState.COOLING
		and res_slot.display_state == AbilitySlot.DisplayState.COOLING
		and pulse_slot.visible and res_slot.visible and tray.visible
		and tray.visible_slots().size() == 2)
	_check("Resonance cooldown fraction uses PsycheFragments.RESONANCE_COOLDOWN (15s)",
		is_equal_approx(res_slot.cooldown_fraction, 6.0 / PsycheFragments.RESONANCE_COOLDOWN))

	# 5. Base Mind Pulse (0 boons): idle stays hidden, cooling surfaces bottom-left cell, stagnant_pulse locks it
	player.boons.clear()
	player.stats.base[Stats.RELOAD_BLAST_DAMAGE] = 0.0
	player.fragments.resonance_cooldown = 0.0
	tray.advance_all(0.0)
	_check("0-boon idle Base Mind Pulse stays hidden (HIDDEN_IDLE)",
		pulse_slot.pulse_mode and pulse_slot.display_state == AbilitySlot.DisplayState.HIDDEN_IDLE
		and not pulse_slot.visible and not tray.visible)
	var base_cast := player.combat_traits.try_activate_c_slot()
	tray.advance_all(0.0)
	_check("Cooling Base Mind Pulse surfaces compact bottom-left cell with ~7.5s CD",
		base_cast and pulse_slot.display_state == AbilitySlot.DisplayState.COOLING
		and pulse_slot.cooling and pulse_slot.visible and tray.visible
		and pulse_slot.cooldown_seconds > 7.0 and pulse_slot.cooldown_fraction > 0.9)

	# 5b. Rift curse "stagnant_pulse" locks C-slot -> hides Base Mind Pulse as HIDDEN_LOCKED
	player.boons.pulse_cooldown_remaining = 0.0
	player.boons.rift.active_rift_curses.append({"curse_id": "stagnant_pulse", "rooms_left": 2})
	tray.advance_all(0.0)
	_check("Stagnant pulse curse locks C-slot and hides Base Mind Pulse",
		player.boons.is_pulse_locked() and not player.combat_traits.try_activate_c_slot()
		and pulse_slot.locked and pulse_slot.display_state == AbilitySlot.DisplayState.HIDDEN_LOCKED
		and not pulse_slot.visible and not tray.visible)
	player.boons.rift.active_rift_curses.clear()
	tray.advance_all(0.0)
	_check("Clearing stagnant pulse restores Base Mind Pulse ready state",
		not player.boons.is_pulse_locked()
		and pulse_slot.display_state == AbilitySlot.DisplayState.HIDDEN_IDLE
		and pulse_slot.slot_ready and not pulse_slot.visible)

	# 5c. Standalone weapon-aspect C pulse (laser_refractor Prism Tower) without PULSE boon
	var saved_weapon_data := player.weapon.data
	var laser_spec := WeaponCatalog.get_spec("laser")
	if laser_spec != null and not laser_spec.data_path.is_empty():
		player.weapon.data = (load(laser_spec.data_path) as WeaponData).duplicate(true)
	player.stats.base[Stats.RELOAD_BLAST_DAMAGE] = 0.0
	player.weapon.set_aspect("laser_refractor", 1)
	player.weapon.trigger_enabled = true
	tray.advance_all(0.0)
	_check("Idle standalone laser_refractor C pulse stays hidden (HIDDEN_IDLE)",
		not pulse_slot.locked and pulse_slot.display_state == AbilitySlot.DisplayState.HIDDEN_IDLE
		and not pulse_slot.visible and not tray.visible)
	var refractor_cast := player.combat_traits.try_activate_c_slot()
	tray.advance_all(0.0)
	_check("Cooling standalone laser_refractor C pulse surfaces micro-cell",
		refractor_cast and pulse_slot.display_state == AbilitySlot.DisplayState.COOLING
		and pulse_slot.cooling and pulse_slot.visible and tray.visible
		and pulse_slot.cooldown_seconds > 7.0 and pulse_slot.cooldown_fraction > 0.8)
	player.weapon.data = saved_weapon_data
	player.weapon.set_aspect("", 1)
	player.stats.base[Stats.RELOAD_BLAST_DAMAGE] = 60.0
	player.weapon.ammo = 0
	player.combat_traits._store_empty_magazine()

	# 6. Geometry & zero key-label checks when tray is visible
	player.shield.cooldown_remaining = 3.2
	player.combat_traits.stored_rounds = 1
	player.fragments.resonance_cooldown = 5.0
	tray.advance_all(0.0)
	await _frames(2)

	var vp := hud.get_viewport().get_visible_rect()
	var vr := hud.vitals.get_global_rect()
	var tr := tray.get_global_rect()
	var wr := hud.weapon_panel.get_global_rect()
	_check("Visible micro-tray sits cleanly above bottom-left Vitals without overlap",
		tray.visible and vp.encloses(tr) and not vr.intersects(tr)
		and tr.end.y <= vr.position.y and is_equal_approx(tr.position.x, vr.position.x))
	_check("Visible micro-tray stays strictly in bottom-left and leaves bottom-center clear",
		tr.end.x < vp.size.x * 0.42 and not tr.intersects(wr),
		"tray=%s vp=%s" % [tr, vp.size])
	_check("Every micro-cell stays compact (<= 52x52) with zero key labels",
		shield_slot.size.x <= 52.0 and shield_slot.size.y <= 52.0
		and _has_forbidden_key_labels(hud._root).is_empty(),
		_has_forbidden_key_labels(hud._root))

	stage.queue_free()
	await _frames(2)


func _test_climax_hud_minimal_cleanup() -> void:
	print("== ClimaxCombatHUD minimal cleanup")
	var player := (load("res://actors/player/player.tscn") as PackedScene).instantiate() as Player
	add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	var climax_hud := ClimaxCombatHUD.new()
	climax_hud.setup(player, null)
	add_child(climax_hud)
	climax_hud.set_combat_visible(true)
	await _frames(3)

	_check("ClimaxCombatHUD removed AbilityDock, fake F SignatureSlot, and bottom-center _resonance",
		climax_hud.combat_root.get_node_or_null("AbilityDock") == null
		and climax_hud.combat_root.find_child("SignatureSlot", true, false) == null
		and not ("_ability_dock" in climax_hud) and not ("_sig_slot" in climax_hud)
		and not ("_resonance" in climax_hud))
	_check("ClimaxCombatHUD hides tray when idle/locked", not climax_hud.ability_tray.visible)

	player.fragments.acquire(PsycheFragments.SLOTH)
	player.fragments.resonance_cooldown = 7.5
	climax_hud.ability_tray.advance_all(0.0)
	await _frames(2)
	var vr := climax_hud.vitals.get_global_rect()
	var tr := climax_hud.ability_tray.get_global_rect()
	_check("ClimaxCombatHUD surfaces unlabeled micro-cell above Vitals on resonance cooldown",
		climax_hud.ability_tray.visible and climax_hud.ability_tray.visible_slots().size() == 1
		and not vr.intersects(tr) and tr.end.y <= vr.position.y
		and _has_forbidden_key_labels(climax_hud.combat_root).is_empty(),
		_has_forbidden_key_labels(climax_hud.combat_root))

	climax_hud.finish()
	climax_hud.queue_free()
	player.queue_free()
	await _frames(2)


func _test_zone_hud_minimal_cleanup() -> void:
	print("== Zone HUD (ui/hud.tscn) minimal cleanup")
	var scene := (load("res://maps/zone_1.tscn") as PackedScene).instantiate()
	add_child(scene)
	await _frames(3)
	get_tree().paused = false

	var hud := scene.get_node("HUD") as CanvasLayer
	var director := scene.get_node("ZoneDirector") as ZoneDirector
	director.phase = ZoneDirector.Phase.CLEAR_GUARDS
	var player := scene.get_node("Player") as Player
	var bar := hud.get_node("AbilityBar") as AbilityStatusTray
	var vitals := hud.get_node("Vitals") as Vitals
	player.set_process(false)
	player.set_physics_process(false)
	bar.set_process_all(false)
	bar.chrome_allowed = true
	bar.advance_all(0.0)

	_check("Zone HUD AbilityBar collapses when abilities are locked", not bar.visible)
	_check("Zone HUD exposes zero key labels on all slots",
		_has_forbidden_key_labels(hud).is_empty(), _has_forbidden_key_labels(hud))

	player.stats.base[Stats.SKILL_UNLOCKED] = 1.0
	player.shield.cooldown_remaining = 2.0
	bar.advance_all(0.0)
	await _frames(2)
	var vr := vitals.get_global_rect()
	var br := bar.get_global_rect()
	_check("Zone HUD AbilityBar surfaces above bottom-left Vitals on cooldown",
		bar.visible and not vr.intersects(br) and br.end.y <= vr.position.y
		and is_equal_approx(br.position.x, vr.position.x))

	scene.queue_free()
	await _frames(2)
