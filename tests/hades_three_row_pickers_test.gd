extends Node
## Automated behavior & layout verification for Hades-style 3-row pickers
## (BoonPicker, RiftPicker, HammerPicker) + MechanicGlossary + PickerMechanicPanel.

const BOON_PICKER_SCENE := preload("res://ui/boon_picker/boon_picker.tscn")
const RIFT_PICKER_SCENE := preload("res://ui/boon_picker/rift_picker.tscn")
const HAMMER_PICKER_SCENE := preload("res://ui/boon_picker/hammer_picker.tscn")

var _checks := 0
var _failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _test_glossary_coverage()
	await _test_boon_picker_hades_rows_and_panel()
	await _test_rift_picker_hades_rows_and_panel()
	await _test_hammer_picker_hades_rows_and_panel()
	print("HADES THREE-ROW PICKERS: %d checks, %d failed" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if passed:
		print("PASS %s" % label)
	else:
		_failures += 1
		print("FAIL %s" % label)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _send_key(keycode: Key, shift := false) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.shift_pressed = shift
	ev.keycode = keycode
	ev.physical_keycode = keycode
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	var up := ev.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()


func _assert_three_horizontal_rows(prefix: String, buttons: Array[Button]) -> void:
	_check("%s exposes 3 row buttons" % prefix, buttons.size() == 3)
	if buttons.size() != 3:
		return
	var r0 := buttons[0].get_global_rect()
	var r1 := buttons[1].get_global_rect()
	var r2 := buttons[2].get_global_rect()
	_check(
		"%s rows stack vertically (y0 < y1 < y2)" % prefix,
		r0.position.y < r1.position.y and r1.position.y < r2.position.y
	)
	_check(
		"%s rows align horizontally on left column" % prefix,
		absf(r0.position.x - r1.position.x) < 2.0 and absf(r1.position.x - r2.position.x) < 2.0
	)
	_check(
		"%s rows have horizontal aspect ratio (w > h * 3)" % prefix,
		r0.size.x > r0.size.y * 3.0 and r1.size.x > r1.size.y * 3.0 and r2.size.x > r2.size.y * 3.0
	)


func _test_glossary_coverage() -> void:
	var all_boons := BoonCatalog.all()
	_check("BoonCatalog exposes all authored boons (>=70)", all_boons.size() >= 70)
	var missing_boons: PackedStringArray = []
	var bad_boon_terms: PackedStringArray = []
	for boon: BoonData in all_boons:
		if not MechanicGlossary.BOON_COPY.has(boon.id):
			missing_boons.append(boon.id)
		var line := MechanicGlossary.boon_headline_bbcode(boon)
		if line.is_empty():
			missing_boons.append(boon.id + ":empty")
		var tids := MechanicGlossary.boon_term_ids(boon)
		if tids.is_empty() or tids.size() > 3:
			bad_boon_terms.append(boon.id)
		for tid in tids:
			if not MechanicGlossary.TERMS.has(tid):
				bad_boon_terms.append(boon.id + ":" + String(tid))
	_check("every authored Boon has a concise headline in MechanicGlossary", missing_boons.is_empty())
	_check("every authored Boon maps to 1-3 verified glossary terms", bad_boon_terms.is_empty())

	var all_hammers := WeaponHammerCatalog.all()
	_check("WeaponHammerCatalog exposes all 30 hammers", all_hammers.size() == 30)
	var missing_hammers: PackedStringArray = []
	for spec in all_hammers:
		if not MechanicGlossary.HAMMER_COPY.has(spec.id) or MechanicGlossary.hammer_headline_bbcode(spec).is_empty():
			missing_hammers.append(spec.id)
	_check("every authored Hammer has a concise headline in MechanicGlossary", missing_hammers.is_empty())

	# Verify Round-2 detail_body overrides match runtime trigger conditions
	var dash_ripple := load("res://buffs/resources/sloth/sloth_dash_ripple.tres") as BoonData
	var magma := load("res://buffs/resources/dual/slumber_magma.tres") as BoonData
	var tearful := load("res://buffs/resources/dual/tearful_panic.tres") as BoonData
	var mire := load("res://buffs/resources/dual/suffocating_mire.tres") as BoonData
	var paranoia := load("res://buffs/resources/fear/paranoia.tres") as BoonData
	_check("sloth_dash_ripple detail specifies 0.5s settle requirement", String(MechanicGlossary.build_boon_payload(dash_ripple).get("detail_body", "")).contains("0.5"))
	_check("dual_slumber_magma detail specifies wall-impact trigger", String(MechanicGlossary.build_boon_payload(magma).get("detail_body", "")).contains("撞墙"))
	_check("dual_tearful_panic detail specifies physical flaw break", String(MechanicGlossary.build_boon_payload(tearful).get("detail_body", "")).contains("实体弱点"))
	_check("dual_suffocating_mire detail specifies death-drop doubling", String(MechanicGlossary.build_boon_payload(mire).get("detail_body", "")).contains("死亡泪晶掉落"))
	_check("fear_paranoia detail specifies visible alive ally filter", String(MechanicGlossary.build_boon_payload(paranoia).get("detail_body", "")).contains("视野内") and String(MechanicGlossary.build_boon_payload(paranoia).get("detail_body", "")).contains("存活同伴"))


func _test_boon_picker_hades_rows_and_panel() -> void:
	var player := preload("res://actors/player/player.tscn").instantiate() as Player
	add_child(player)
	await _frames(2)
	var manager := player.boons

	var sloth_gun := load("res://buffs/resources/sloth/sloth_gun_pulse.tres") as BoonData
	var wrath_blade := load("res://buffs/resources/wrath/wrath_blade_sweep.tres") as BoonData
	var dual_magma := load("res://buffs/resources/dual/slumber_magma.tres") as BoonData
	var fear_gun := load("res://buffs/resources/fear/gaze_pierce.tres") as BoonData
	var original_desc := sloth_gun.description

	# Pre-equip sloth_gun so fear_gun triggers occupied-slot replacement comparison.
	manager.equip(sloth_gun)

	var picker := BOON_PICKER_SCENE.instantiate() as BoonPicker
	add_child(picker)
	picker.setup([fear_gun, wrath_blade, dual_magma], manager, "选择心魔的馈赠", 2)
	await _frames(4)
	await get_tree().create_timer(0.4, true).timeout
	await _frames(2)

	_assert_three_horizontal_rows("BoonPicker", picker._buttons)
	_check(
		"BoonPicker right mechanic panel starts hidden even after initial grab_focus()",
		not picker.is_mechanic_panel_visible() and not picker.mechanic_panel().visible
	)
	_check("BoonData.description remains unmodified", sloth_gun.description == original_desc)

	# Hover row 0 (replacement gun core) -> panel appears with panic term + replacement callout
	picker._buttons[0].mouse_entered.emit()
	await _frames(3)
	_check("BoonPicker hover shows right mechanic panel", picker.is_mechanic_panel_visible() and picker.mechanic_panel().visible)
	_check("BoonPicker hover row 0 shows exact panic term", picker.mechanic_panel().current_term_ids().has("panic"))
	var callout_box := picker.mechanic_panel().find_child("CalloutBox", true, false) as Control
	_check("BoonPicker replacement row shows before/after callout", callout_box != null and callout_box.visible)
	var boon_footer := picker.find_child("Footer", true, false) as Control
	_check(
		"BoonPicker right panel never overlaps Footer on replacement",
		boon_footer != null and picker.mechanic_panel().get_global_rect().end.y <= boon_footer.get_global_rect().position.y
	)

	# Mouse exit hides right panel cleanly
	picker._buttons[0].mouse_exited.emit()
	await _frames(2)
	_check("BoonPicker mouse_exited hides right mechanic panel", not picker.is_mechanic_panel_visible() and not picker.mechanic_panel().visible)

	# Hover row 2 (dual boon) -> shows 3 terms (clock, wall_slam, dual_resonance)
	picker._buttons[2].mouse_entered.emit()
	await _frames(3)
	var dual_terms := picker.mechanic_panel().current_term_ids()
	_check(
		"BoonPicker dual boon displays clock + wall_slam + dual_resonance terms",
		dual_terms.has("clock") and dual_terms.has("wall_slam") and dual_terms.has("dual_resonance")
	)
	_check(
		"BoonPicker right panel never overlaps Footer on 3-term dual boon",
		boon_footer != null and picker.mechanic_panel().get_global_rect().end.y <= boon_footer.get_global_rect().position.y
	)
	picker._buttons[2].mouse_exited.emit()
	await _frames(2)
	_check("BoonPicker mouse_exited after dual hides panel", not picker.is_mechanic_panel_visible())

	# Active keyboard navigation (KEY_DOWN) shows right panel
	_send_key(KEY_DOWN)
	await _frames(2)
	_check("BoonPicker keyboard KEY_DOWN opens right mechanic panel", picker.is_mechanic_panel_visible())
	var first_kb_title := picker.mechanic_panel().current_title()
	_send_key(KEY_DOWN)
	await _frames(2)
	_check("BoonPicker second KEY_DOWN advances mechanic panel to next row", picker.mechanic_panel().current_title() != first_kb_title)

	# Mouse leave on non-hovered row does not break active keyboard browse
	picker._buttons[0].mouse_exited.emit()
	await _frames(1)
	_check("BoonPicker keeps keyboard-focused panel visible on unrelated mouse_exited", picker.is_mechanic_panel_visible())

	# P1 #2: Shift+Tab from row 1 moves backwards to row 0 (not forward to row 2), and Tab reaches Reroll
	_send_key(KEY_TAB, true)
	await _frames(2)
	_check("BoonPicker Shift+Tab moves focus backwards to row 0", picker._buttons[0].has_focus())
	_send_key(KEY_TAB)
	_send_key(KEY_TAB)
	_send_key(KEY_TAB)
	await _frames(2)
	_check("BoonPicker Tab from last row reaches footer Reroll button", picker._reroll.has_focus())
	_check("BoonPicker focusing footer button hides right mechanic panel", not picker.is_mechanic_panel_visible())

	picker.dismiss_for_transition()
	get_tree().paused = false
	player.queue_free()
	await _frames(2)


func _test_rift_picker_hades_rows_and_panel() -> void:
	var offers: Array[Dictionary] = [
		{"curse_id": "weightless_cadence", "blessing_id": "shattered_gun_soul", "rooms_left": 2, "tier": RiftManager.TIER_RARE},
		{"curse_id": "stagnant_pulse", "blessing_id": "runaway_pulse", "rooms_left": 3, "tier": RiftManager.TIER_EPIC},
		{"curse_id": "fragile_shell", "blessing_id": "immortal_echo", "rooms_left": 4, "tier": RiftManager.TIER_LEGENDARY},
	]
	var picker := RIFT_PICKER_SCENE.instantiate() as RiftPicker
	add_child(picker)
	picker.setup(offers, 2)
	await _frames(4)

	_assert_three_horizontal_rows("RiftPicker", picker._buttons)
	_check("RiftPicker right mechanic panel starts hidden", not picker.is_mechanic_panel_visible() and not picker.mechanic_panel().visible)

	# First Tab on freshly opened RiftPicker focuses row 0 and reveals glossary
	_send_key(KEY_TAB)
	await _frames(2)
	_check("RiftPicker first Tab focuses row 0 and opens glossary", picker._buttons[0].has_focus() and picker.is_mechanic_panel_visible())
	picker._buttons[0].release_focus()
	picker._clear_inspect(true)
	await _frames(1)

	# Hover row 1 (stagnant_pulse + runaway_pulse) -> shows rift_curse, rift_blessing, pulse_slot
	picker._buttons[1].mouse_entered.emit()
	await _frames(3)
	_check("RiftPicker hover shows right mechanic panel", picker.is_mechanic_panel_visible())
	var terms := picker.mechanic_panel().current_term_ids()
	_check(
		"RiftPicker pulse contract shows rift_curse + rift_blessing + pulse_slot",
		terms.has("rift_curse") and terms.has("rift_blessing") and terms.has("pulse_slot")
	)
	var rift_bar := picker.find_child("ActionBar", true, false) as Control
	_check(
		"RiftPicker right panel never overlaps ActionBar on 3-term contract",
		rift_bar != null and picker.mechanic_panel().get_global_rect().end.y <= rift_bar.get_global_rect().position.y
	)

	picker._buttons[1].mouse_exited.emit()
	await _frames(2)
	_check("RiftPicker mouse_exited hides right mechanic panel", not picker.is_mechanic_panel_visible())

	_send_key(KEY_DOWN)
	await _frames(2)
	_check("RiftPicker keyboard KEY_DOWN opens right mechanic panel", picker.is_mechanic_panel_visible())

	# P1 #2: Tab from row 2 reaches RerollButton
	_send_key(KEY_DOWN)
	_send_key(KEY_DOWN)
	await _frames(1)
	_send_key(KEY_TAB)
	await _frames(2)
	_check("RiftPicker Tab from last row reaches RerollButton", picker._reroll_button.has_focus())
	_check("RiftPicker focusing RerollButton hides right mechanic panel", not picker.is_mechanic_panel_visible())

	# P1 #1: Down twice (row 1), then hover row 0, then Enter -> must choose row 0!
	_send_key(KEY_DOWN)
	_send_key(KEY_DOWN)
	await _frames(1)
	picker._buttons[0].mouse_entered.emit()
	await _frames(1)
	_check("RiftPicker hover syncs keyboard focus to hovered row 0", picker._buttons[0].has_focus())
	var picked_curse := [""]
	picker.chosen.connect(func(offer: Dictionary) -> void: picked_curse[0] = String(offer.get("curse_id", "")))
	_check("RiftPicker offers_snapshot contract preserved", picker.offers_snapshot().size() == 3)
	_send_key(KEY_ENTER)
	await _frames(2)
	_check("RiftPicker Enter after hovering row 0 confirms row 0 (not stale row 1)", picked_curse[0] == "weightless_cadence")
	await _frames(2)


func _test_hammer_picker_hades_rows_and_panel() -> void:
	var offers: Array[WeaponHammerCatalog.HammerSpec] = [
		WeaponHammerCatalog.get_spec("pistol_wild_fan"),
		WeaponHammerCatalog.get_spec("pistol_finale_six"),
		WeaponHammerCatalog.get_spec("pistol_ricochet_trick"),
	]
	var picker := HAMMER_PICKER_SCENE.instantiate() as HammerPicker
	add_child(picker)
	picker.setup(offers, "obsidian_pistol", ["pistol_deflect_reload"])
	await _frames(4)

	_assert_three_horizontal_rows("HammerPicker", picker._buttons)
	_check("HammerPicker right mechanic panel starts hidden", not picker.is_mechanic_panel_visible() and not picker.mechanic_panel().visible)

	# First Tab on freshly opened HammerPicker focuses row 0 and reveals glossary
	_send_key(KEY_TAB)
	await _frames(2)
	_check("HammerPicker first Tab focuses row 0 and opens glossary", picker._buttons[0].has_focus() and picker.is_mechanic_panel_visible())
	picker._buttons[0].release_focus()
	picker._clear_inspect(true)
	await _frames(1)

	# Hover row 0 (pistol_wild_fan, mutually exclusive with pistol_rail_hammer)
	picker._buttons[0].mouse_entered.emit()
	await _frames(3)
	_check("HammerPicker hover shows right mechanic panel", picker.is_mechanic_panel_visible())
	var excl_terms := picker.mechanic_panel().current_term_ids()
	_check(
		"HammerPicker exclusive hammer displays hammer_reforge + hammer_exclusive",
		excl_terms.has("hammer_reforge") and excl_terms.has("hammer_exclusive")
	)
	var hammer_bar := picker.find_child("ActionBar", true, false) as Control
	_check(
		"HammerPicker right panel never overlaps ActionBar on exclusive hammer",
		hammer_bar != null and picker.mechanic_panel().get_global_rect().end.y <= hammer_bar.get_global_rect().position.y
	)

	picker._buttons[0].mouse_exited.emit()
	await _frames(2)
	_check("HammerPicker mouse_exited hides right mechanic panel", not picker.is_mechanic_panel_visible())

	# Keyboard navigation
	_send_key(KEY_DOWN)
	await _frames(2)
	_check("HammerPicker keyboard KEY_DOWN opens right mechanic panel", picker.is_mechanic_panel_visible())

	_check("HammerPicker offers_snapshot contract preserved", picker.offers_snapshot().size() == 3)
	picker.dismiss_for_transition()
	get_tree().paused = false
	await _frames(2)

	# Empty-pool HammerPicker Tab focuses visible ContinueButton
	var empty_hammer := HAMMER_PICKER_SCENE.instantiate() as HammerPicker
	add_child(empty_hammer)
	var no_offers: Array[WeaponHammerCatalog.HammerSpec] = []
	empty_hammer.setup(no_offers, "obsidian_pistol", ["pistol_wild_fan", "pistol_finale_six"])
	await _frames(3)
	_send_key(KEY_TAB)
	await _frames(2)
	_check("HammerPicker empty-pool Tab focuses ContinueButton", empty_hammer._continue_button.has_focus())
	empty_hammer.dismiss_for_transition()
	get_tree().paused = false
	await _frames(2)
