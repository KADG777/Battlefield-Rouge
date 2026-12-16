extends Node
## Regression suite for CrystalModalMotion and full-game modal transitions:
## 1) Core state machine, paused-tree Tween progression, frame-1 input shield,
##    slab sheen, card stagger, reduced-motion, and rapid open/close interrupts.
## 2) Real end-to-end modal open -> animate -> close lifecycles across
##    Stasis Hub facilities, in-run pickers, BuildInspector, and PauseMenu.

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("PASS %s" % label)
	else:
		_failures += 1
		push_error("FAIL: %s" % label)


func _frames(count := 2) -> void:
	for _i in count:
		await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true).timeout


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(60.0, true).timeout.connect(func():
		push_error("TIMEOUT in crystal_modal_motion_test")
		get_tree().quit(2))

	RunState.fixture = null
	var prev_instant := CrystalModalMotion.headless_instant_close
	var prev_settings_path := GameSettings.settings_path
	var tmp_settings := "user://crystal_modal_motion_test_%d.cfg" % OS.get_process_id()
	var tmp_meta := "user://crystal_modal_motion_test_meta_%d.json" % OS.get_process_id()
	GameSettings.settings_path = tmp_settings
	CrystalModalMotion.headless_instant_close = false

	await _test_core_motion_under_pause()
	await _test_rapid_interrupt_and_reentry()
	await _test_reduced_motion()
	await _test_stasis_hub_modals(tmp_meta)
	await _test_in_run_modals(tmp_settings)
	await _test_review_r1_regressions(tmp_settings)

	CrystalModalMotion.headless_instant_close = prev_instant
	GameSettings.settings_path = prev_settings_path
	for path in [tmp_settings, tmp_meta, tmp_meta + ".bak"]:
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)
	Engine.remove_meta(&"crystal_reduced_motion_override")
	get_tree().paused = false
	print("CRYSTAL MODAL MOTION: %d checks, %d failed" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _build_dummy_modal() -> Dictionary:
	var host := Control.new()
	host.process_mode = Node.PROCESS_MODE_ALWAYS
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(host)

	var scrim := ColorRect.new()
	scrim.color = CrystalStyle.MODAL_SCRIM
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(scrim)

	var panel := PanelContainer.new()
	panel.position = Vector2(240, 140)
	panel.size = Vector2(640, 420)
	panel.custom_minimum_size = Vector2(640, 420)
	var slab := CrystalStyle.attach_crystal_slab(panel, {"accent": CrystalStyle.MUTED_BRONZE})
	host.add_child(panel)

	var cards: Array[Control] = []
	var box := HBoxContainer.new()
	panel.add_child(box)
	for i in 3:
		var card := Button.new()
		card.custom_minimum_size = Vector2(180, 120)
		box.add_child(card)
		cards.append(card)

	var motion := CrystalModalMotion.create(host, scrim, panel, {"play_sfx": false})
	return {"host": host, "scrim": scrim, "panel": panel, "slab": slab, "cards": cards, "motion": motion}


func _test_core_motion_under_pause() -> void:
	get_tree().paused = true
	var d := _build_dummy_modal()
	var host: Control = d.host
	var scrim: ColorRect = d.scrim
	var panel: PanelContainer = d.panel
	var slab: ColorRect = d.slab
	var cards: Array[Control] = d.cards
	var motion: CrystalModalMotion = d.motion
	await _frames(2)

	var base_top := panel.offset_top
	motion.play_open(cards)
	_check("core open starts in OPENING with zero alpha and compressed scale",
		motion.is_opening()
		and is_equal_approx(scrim.self_modulate.a, 0.0)
		and is_equal_approx(panel.modulate.a, 0.0)
		and panel.scale.x < 0.95
		and panel.offset_top > base_top + 10.0)

	var slab_mat := slab.material as ShaderMaterial
	var sheen_start := float(slab_mat.get_shader_parameter("highlight_boost")) if slab_mat != null else 0.0
	_check("core open triggers Crystal slab highlight sheen", sheen_start > 0.25)

	await _wait(0.09)
	_check("core open advances smoothly while tree is paused",
		motion.is_opening()
		and panel.modulate.a > 0.05 and panel.modulate.a < 0.995
		and panel.scale.x > 0.935 and panel.scale.x <= 1.0
		and scrim.self_modulate.a > 0.05)

	await _wait(0.26)
	var sheen_end := float(slab_mat.get_shader_parameter("highlight_boost")) if slab_mat != null else -1.0
	_check("core open settles to OPEN with exact rest transforms and card opacity",
		motion.phase() == CrystalModalMotion.Phase.OPEN
		and is_equal_approx(panel.modulate.a, 1.0)
		and is_equal_approx(panel.scale.x, 1.0)
		and is_equal_approx(panel.offset_top, base_top)
		and is_equal_approx(scrim.self_modulate.a, 1.0)
		and is_equal_approx(sheen_end, 0.0)
		and cards.all(func(c: Control): return c.modulate.a > 0.99 and is_equal_approx(c.scale.x, 1.0)))

	var close_hits := [0]
	var accepted := motion.play_close(func(): close_hits[0] += 1)
	var dup_rejected := not motion.play_close(func(): close_hits[0] += 1)
	var shield := host.get_node_or_null("_CrystalModalInputShield") as Control
	_check("core close blocks re-entry and raises input shield on frame 1",
		accepted and dup_rejected
		and motion.is_closing()
		and close_hits[0] == 0
		and is_instance_valid(shield) and shield.visible and shield.mouse_filter == Control.MOUSE_FILTER_STOP)

	await _wait(0.06)
	_check("core close animates alpha/scale while tree is paused",
		motion.is_closing() and panel.modulate.a < 0.98 and panel.scale.x < 0.999)

	await _wait(0.16)
	_check("core close completes once, drops shield, and restores defaults",
		motion.phase() == CrystalModalMotion.Phase.CLOSED
		and close_hits[0] == 1
		and is_instance_valid(shield) and not shield.visible
		and is_equal_approx(panel.scale.x, 1.0)
		and is_equal_approx(panel.offset_top, base_top))

	host.queue_free()
	await _frames(2)
	get_tree().paused = false


func _test_rapid_interrupt_and_reentry() -> void:
	get_tree().paused = true
	var d := _build_dummy_modal()
	var host: Control = d.host
	var panel: PanelContainer = d.panel
	var motion: CrystalModalMotion = d.motion
	await _frames(2)

	var base_top := panel.offset_top
	# 1) Interrupt OPENING mid-flight with play_close
	motion.play_open()
	await _wait(0.06)
	var hits := [0]
	motion.play_close(func(): hits[0] += 1)
	await _wait(0.22)
	_check("mid-open close interrupt completes cleanly once with zero drift",
		motion.phase() == CrystalModalMotion.Phase.CLOSED
		and hits[0] == 1
		and is_equal_approx(panel.offset_top, base_top))

	# 2) Interrupt CLOSING mid-flight with play_open -> stale close callback MUST NOT fire
	motion.play_open()
	await _wait(0.26)
	var stale_hits := [0]
	motion.play_close(func(): stale_hits[0] += 1)
	await _wait(0.05)
	motion.play_open()
	await _wait(0.30)
	_check("mid-close reopen cancels stale close callback and settles OPEN",
		stale_hits[0] == 0
		and motion.phase() == CrystalModalMotion.Phase.OPEN
		and is_equal_approx(panel.modulate.a, 1.0)
		and is_equal_approx(panel.scale.x, 1.0)
		and is_equal_approx(panel.offset_top, base_top))

	# 3) External teardown mid-animation does not error or leak
	motion.play_close(func(): stale_hits[0] += 1)
	motion.cancel()
	host.queue_free()
	await _wait(0.18)
	_check("cancel before queue_free prevents stale close callback", stale_hits[0] == 0)
	get_tree().paused = false


func _test_reduced_motion() -> void:
	Engine.set_meta(&"crystal_reduced_motion_override", true)
	get_tree().paused = true
	var d := _build_dummy_modal()
	var host: Control = d.host
	var panel: PanelContainer = d.panel
	var motion: CrystalModalMotion = d.motion
	await _frames(2)

	var base_top := panel.offset_top
	motion.play_open()
	_check("reduced motion skips scale and vertical displacement on open",
		is_equal_approx(panel.scale.x, 1.0)
		and is_equal_approx(panel.offset_top, base_top)
		and is_equal_approx(panel.modulate.a, 0.0))
	await _wait(0.16)
	_check("reduced motion finishes opacity fade cleanly",
		motion.phase() == CrystalModalMotion.Phase.OPEN and is_equal_approx(panel.modulate.a, 1.0))

	host.queue_free()
	await _frames(2)
	Engine.remove_meta(&"crystal_reduced_motion_override")
	get_tree().paused = false


func _test_stasis_hub_modals(tmp_meta: String) -> void:
	var store := MetaProgressionStore.new()
	store.override_path = tmp_meta
	add_child(store)

	# 1) WeaponArmory animated open -> double close -> single closed + unpause
	var armory := preload("res://ui/weapon_armory/weapon_armory.tscn").instantiate() as WeaponArmory
	add_child(armory)
	armory.setup(store, null)
	_check("WeaponArmory starts OPENING while paused with active scale compression",
		get_tree().paused and armory._motion != null and armory._motion.is_opening()
		and armory._motion.current_scale().x < 0.96)
	await _wait(0.06)
	_check("WeaponArmory CenterContainer scale stays animated mid-flight (not reset to 1.0)",
		armory._motion.current_scale().x > 0.93 and armory._motion.current_scale().x < 0.998)
	await _wait(0.28)
	_check("WeaponArmory settles OPEN while paused",
		armory._motion.phase() == CrystalModalMotion.Phase.OPEN
		and is_equal_approx(armory._motion.current_scale().x, 1.0))
	var armory_closes := [0]
	armory.closed.connect(func(): armory_closes[0] += 1)
	armory.close()
	armory.close()
	_check("WeaponArmory stays paused during exit tween and blocks duplicate close",
		get_tree().paused and armory_closes[0] == 0 and armory._motion.is_closing())
	await _wait(0.22)
	_check("WeaponArmory finishes close once, unpauses, and frees",
		armory_closes[0] == 1 and not get_tree().paused and not is_instance_valid(armory))

	# 2) CrownForge animated open -> mid-open close interrupt -> single closed + unpause
	var forge := preload("res://ui/meta_forge/crown_forge.tscn").instantiate() as CrownForge
	add_child(forge)
	forge.setup(store, null)
	var forge_closes := [0]
	forge.closed.connect(func(): forge_closes[0] += 1)
	await _wait(0.06)
	forge.close()
	forge.close()
	await _wait(0.22)
	_check("CrownForge mid-open close completes once and unpauses",
		forge_closes[0] == 1 and not get_tree().paused and not is_instance_valid(forge))

	# 3) KeepsakeCabinetUI animated open -> close -> unpause
	var cabinet := preload("res://ui/keepsakes/keepsake_cabinet_ui.tscn").instantiate() as KeepsakeCabinetUI
	add_child(cabinet)
	cabinet.setup(store, null, KeepsakeCabinetUI.Mode.HUB, true)
	var cab_closes := [0]
	cabinet.closed.connect(func(): cab_closes[0] += 1)
	await _wait(0.26)
	cabinet.close()
	cabinet.close()
	await _wait(0.22)
	_check("KeepsakeCabinetUI completes animated close once and unpauses",
		cab_closes[0] == 1 and not get_tree().paused and not is_instance_valid(cabinet))

	# 4) EdictsHeatUI animated open -> double close -> single closed + unpause
	var edicts := preload("res://ui/edicts/edicts_heat_ui.tscn").instantiate() as EdictsHeatUI
	edicts.setup(store)
	add_child(edicts)
	var edict_closes := [0]
	edicts.closed.connect(func(): edict_closes[0] += 1)
	await _wait(0.26)
	edicts.close()
	edicts.close()
	await _wait(0.22)
	_check("EdictsHeatUI completes animated close once and unpauses",
		edict_closes[0] == 1 and not get_tree().paused and not is_instance_valid(edicts))

	# 5) StasisArchiveModal open -> close -> reopen cycle
	var archive := StasisArchiveModal.new()
	archive.setup(store.archive_snapshot(), [])
	add_child(archive)
	var arch_closes := [0]
	archive.closed.connect(func(): arch_closes[0] += 1)
	_check("StasisArchiveModal opens with CrystalModalMotion",
		archive.try_open() and get_tree().paused and archive._motion.is_opening())
	await _wait(0.26)
	archive.close()
	_check("StasisArchiveModal rejects reopen while closing", not archive.try_open())
	await _wait(0.22)
	_check("StasisArchiveModal closes once, unpauses, and can reopen cleanly",
		arch_closes[0] == 1 and not get_tree().paused and not archive.visible and archive.try_open())
	archive.close(true)
	archive.queue_free()
	store.queue_free()
	await _frames(2)


func _test_in_run_modals(_tmp_settings: String) -> void:
	# 1) BoonPicker open -> staggered cards -> pick -> animated close -> chosen once + unpause
	var player := preload("res://actors/player/player.tscn").instantiate() as Player
	add_child(player)
	await _frames(2)

	var offers: Array[BoonData] = []
	for card: BoonData in BoonCatalog.all():
		if card.rarity != BoonData.Rarity.DUAL and player.boons.can_equip(card):
			offers.append(card)
			if offers.size() >= 3:
				break
	var picker := preload("res://ui/boon_picker/boon_picker.tscn").instantiate() as BoonPicker
	add_child(picker)
	picker.setup(offers, player.boons, "测试心魔赐福", 1)
	_check("BoonPicker starts OPENING while paused",
		get_tree().paused and picker._motion != null and picker._motion.is_opening())
	await _wait(0.32)
	_check("BoonPicker settles OPEN with opaque staggered buttons",
		picker._motion.phase() == CrystalModalMotion.Phase.OPEN
		and picker._buttons.all(func(b: Button): return b.modulate.a > 0.95))
	var chosen_cards: Array = []
	picker.chosen.connect(func(card: BoonData): chosen_cards.append(card))
	picker._buttons[0].pressed.emit()
	_check("BoonPicker stays paused during close animation before emitting chosen",
		get_tree().paused and picker._motion.is_closing() and chosen_cards.is_empty())
	await _wait(0.22)
	_check("BoonPicker finishes animated close, emits chosen once, unpauses, and frees",
		chosen_cards.size() == 1 and not get_tree().paused and not is_instance_valid(picker))

	# 2) BuildInspector open -> animated close -> reopen
	var inspector := preload("res://ui/codex/build_inspector.tscn").instantiate() as BuildInspector
	inspector.player = player
	add_child(inspector)
	_check("BuildInspector opens with CrystalModalMotion",
		inspector.try_open() and get_tree().paused and inspector._motion.is_opening())
	await _wait(0.26)
	inspector.close()
	_check("BuildInspector retains pause during Crystal close",
		get_tree().paused and inspector._motion.is_closing())
	await _wait(0.22)
	_check("BuildInspector releases pause after close and can reopen",
		not inspector.opened and not get_tree().paused and inspector.try_open())
	inspector.close(true)
	inspector.queue_free()

	# 3) PauseMenu open -> animated close -> reopen
	PauseMenu.allow_headless = true
	var pause_menu := PauseMenu.new()
	add_child(pause_menu)
	pause_menu.setup(GameSettings.new(), player, null)
	var pause_closes := [0]
	pause_menu.closed.connect(func(): pause_closes[0] += 1)
	_check("PauseMenu opens with CrystalModalMotion",
		pause_menu.try_open() and pause_menu.is_open() and get_tree().paused and pause_menu._motion.is_opening())
	await _wait(0.26)
	pause_menu.close()
	pause_menu.close()
	_check("PauseMenu stays open/paused during close animation and ignores duplicate close",
		pause_menu.is_open() and get_tree().paused and pause_closes[0] == 0)
	await _wait(0.22)
	_check("PauseMenu completes animated close once, unpauses, and reopens cleanly",
		pause_closes[0] == 1 and not pause_menu.is_open() and not get_tree().paused and pause_menu.try_open())
	pause_menu.close(true)
	PauseMenu.allow_headless = false
	pause_menu.queue_free()
	player.queue_free()
	await _frames(2)


func _test_review_r1_regressions(tmp_settings: String) -> void:
	var player := preload("res://actors/player/player.tscn").instantiate() as Player
	add_child(player)
	await _frames(2)

	# P0 regression: PauseMenu must NOT open while a ZoneDirector BUFF_SELECT picker is closing.
	var director := ZoneDirector.new()
	director.phase = ZoneDirector.Phase.BUFF_SELECT
	var offers: Array[BoonData] = []
	for card: BoonData in BoonCatalog.all():
		if card.rarity != BoonData.Rarity.DUAL and player.boons.can_equip(card):
			offers.append(card)
			if offers.size() >= 3:
				break
	var picker := preload("res://ui/boon_picker/boon_picker.tscn").instantiate() as BoonPicker
	add_child(picker)
	picker.setup(offers, player.boons, "P0 回归测试", 0)
	director.selection = picker
	PauseMenu.allow_headless = true
	var pause_menu := PauseMenu.new()
	add_child(pause_menu)
	var settings := GameSettings.new()
	pause_menu.setup(settings, player, director)
	_check("P0: PauseMenu can still open while BUFF_SELECT picker is idle", pause_menu.try_open())
	pause_menu.close(true)
	picker._buttons[0].pressed.emit()
	_check("P0: PauseMenu refuses to open during BoonPicker close transition",
		picker._motion.is_closing() and not pause_menu.try_open())
	await _wait(0.22)
	_check("P0: BoonPicker finishes cleanly and unpauses without PauseMenu softlock",
		not is_instance_valid(picker) and not get_tree().paused)

	# P1 #2 regression: HammerPicker & RiftPicker dismiss_for_transition() must not clobber pause/mouse on _exit_tree().
	var hammer := preload("res://ui/boon_picker/hammer_picker.tscn").instantiate() as HammerPicker
	add_child(hammer)
	hammer.dismiss_for_transition()
	get_tree().paused = true
	await _frames(2)
	_check("P1#2: HammerPicker dismiss_for_transition preserves caller pause ownership",
		not is_instance_valid(hammer) and get_tree().paused)
	get_tree().paused = false

	var rift := preload("res://ui/boon_picker/rift_picker.tscn").instantiate() as RiftPicker
	add_child(rift)
	rift.dismiss_for_transition()
	get_tree().paused = true
	await _frames(2)
	_check("P1#2: RiftPicker dismiss_for_transition preserves caller pause ownership",
		not is_instance_valid(rift) and get_tree().paused)
	get_tree().paused = false

	# P1 #3 regression: BuildInspector close(true) preempts active close tween immediately.
	var inspector := preload("res://ui/codex/build_inspector.tscn").instantiate() as BuildInspector
	inspector.player = player
	add_child(inspector)
	inspector.try_open()
	inspector.close()
	inspector.close(true)
	_check("P1#3: BuildInspector close(true) preempts closing tween immediately",
		not inspector.opened and not inspector.visible and not get_tree().paused)
	inspector.queue_free()

	# P1 #3 regression: PauseMenu freed mid-close flushes GameSettings to isolated temp path and unpauses.
	settings.mouse_sensitivity = 2.35
	pause_menu.try_open()
	pause_menu.close()
	pause_menu.queue_free()
	await _frames(2)
	var reloaded := GameSettings.new()
	reloaded.load_from(tmp_settings)
	_check("P1#3: PauseMenu freed mid-close still persists GameSettings and restores pause",
		is_equal_approx(reloaded.mouse_sensitivity, 2.35) and not get_tree().paused)
	PauseMenu.allow_headless = false

	# P1 #3 regression: BuffSelect freed mid-close restores pause state.
	var buff_sel := preload("res://ui/buff_select.tscn").instantiate()
	add_child(buff_sel)
	var buffs: Array[Buff] = [BuffPool.ALL[0], BuffPool.ALL[1], BuffPool.ALL[2]]
	buff_sel.call("setup", buffs, "P1 回归")
	(buff_sel.get_node("Center/Box/Choices").get_child(0) as Button).pressed.emit()
	buff_sel.queue_free()
	await _frames(2)
	_check("P1#3: BuffSelect freed mid-close restores pause state", not get_tree().paused)

	# P1 #4 regression: ConfirmationDialog has internal CanvasItem children for animate_window_open().
	var dlg := ConfirmationDialog.new()
	add_child(dlg)
	var internal_items := dlg.get_children(true).filter(func(c: Node): return c is CanvasItem)
	CrystalModalMotion.animate_window_open(dlg)
	_check("P1#4: ConfirmationDialog exposes internal CanvasItems and animate_window_open runs cleanly",
		not internal_items.is_empty())
	dlg.queue_free()

	director.free()
	player.queue_free()
	await _frames(2)
