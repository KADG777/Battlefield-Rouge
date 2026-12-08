class_name ClimaxCombatHUD
extends CanvasLayer
## The climax composition root injects the player (and optionally the final boss)
## and owns visibility/lifetime. Styled in Scheme B (Architectural Editorial).

class ScopedPauseMenu extends PauseMenu:
	func _exit_tree() -> void:
		if is_open():
			close()

const SLOT_SHORT: Array[String] = ["枪", "刃", "步", "脉"]

var player: Player
var boss: Enemy
var settings: GameSettings
var crosshair: Crosshair
var vitals: Vitals
var weapon_panel: EditorialWeaponPanel
var ammo: Label
var combat_root: Control
var combat_feedback: CombatFeedbackLayer
var pause_layer: CanvasLayer
var inspector: BuildInspector
var pause_menu: PauseMenu
var mind_dust_badge: MindDustBadge
var _boss_header: PanelContainer
var _boss_name: Label
var _boss_hp: Label
var _boss_state: Label
var _boss_bar: RealmBossBar
var _slot_badges: Array[Label] = []
var _trait_count_badge: Label
var _tab_badge: Label
var _resonance: Label
var _ability_dock: HBoxContainer
var _q_slot: AbilitySlot
var _sig_slot: AbilitySlot
var combat_visible := false
var _finished := false
var _base_sensitivity := 0.0022


func setup(value: Player, boss_target: Enemy = null) -> void:
	player = value
	boss = boss_target


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_PAUSABLE
	CrystalStyle.ensure_back_buffer_copy(self, 0)
	combat_root = Control.new()
	combat_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	combat_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	EditorialStyle.apply_theme(combat_root)
	add_child(combat_root)

	var enemy_bars := EnemyHealthBars.new()
	combat_root.add_child(enemy_bars)
	enemy_bars.setup(player, player.get_parent())

	_build_top_left_plaque()
	_build_boss_ruler()
	_build_top_right_slots()

	crosshair = Crosshair.new()
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combat_root.add_child(crosshair)

	vitals = Vitals.new()
	vitals.size = Vector2(384, 98)
	vitals.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	vitals.offset_left = 28
	vitals.offset_top = -124
	vitals.offset_right = 412
	vitals.offset_bottom = -26
	vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combat_root.add_child(vitals)
	vitals.setup(player)

	BoonHitstop.attach(self, player)

	_ability_dock = HBoxContainer.new()
	_ability_dock.name = "AbilityDock"
	_ability_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_dock.alignment = BoxContainer.ALIGNMENT_CENTER
	_ability_dock.add_theme_constant_override("separation", 8)
	_ability_dock.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_ability_dock.offset_left = -208
	_ability_dock.offset_right = 208
	_ability_dock.offset_top = -124
	_ability_dock.offset_bottom = -26
	combat_root.add_child(_ability_dock)

	var shield_slot := AbilitySlot.new()
	shield_slot.name = "ShieldSlot"
	shield_slot.mode = AbilitySlot.Mode.SHIELD
	shield_slot.key_text = KeyHint.of("shield") if InputMap.has_action("shield") else "G"
	shield_slot.icon = preload("res://assets/ui/abilities/shield.svg")
	shield_slot.custom_minimum_size = Vector2(70, 96)
	_ability_dock.add_child(shield_slot)
	shield_slot.setup(player)

	var melee_slot := AbilitySlot.new()
	melee_slot.name = "MeleeSlot"
	melee_slot.mode = AbilitySlot.Mode.MELEE
	melee_slot.key_text = KeyHint.of("melee") if InputMap.has_action("melee") else "V"
	melee_slot.custom_minimum_size = Vector2(70, 96)
	_ability_dock.add_child(melee_slot)
	melee_slot.setup(player)

	var pulse_slot := AbilitySlot.new()
	pulse_slot.name = "PulseSlot"
	pulse_slot.mode = AbilitySlot.Mode.MAGAZINE
	pulse_slot.key_text = KeyHint.of("throw_magazine") if InputMap.has_action("throw_magazine") else "C"
	pulse_slot.icon = preload("res://assets/ui/buffs/firearm_damage.svg")
	pulse_slot.custom_minimum_size = Vector2(70, 96)
	_ability_dock.add_child(pulse_slot)
	pulse_slot.setup(player)

	_q_slot = AbilitySlot.new()
	_q_slot.name = "ResonanceSlot"
	_q_slot.mode = AbilitySlot.Mode.SIGNATURE
	_q_slot.use_obsidian_shard = false
	_q_slot.sin_kind = CrystalStyle.SinKind.SLOTH
	_q_slot.key_text = KeyHint.of("psyche_resonance") if InputMap.has_action("psyche_resonance") else "Q"
	_q_slot.icon = preload("res://assets/ui/boons/sloth.svg")
	_q_slot.current_icon = _q_slot.icon
	_q_slot.custom_minimum_size = Vector2(70, 96)
	_ability_dock.add_child(_q_slot)

	var sep := ColorRect.new()
	sep.color = Color(CrystalStyle.DIVIDER_SLATE.r, CrystalStyle.DIVIDER_SLATE.g, CrystalStyle.DIVIDER_SLATE.b, 0.55)
	sep.custom_minimum_size = Vector2(2, 62)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_dock.add_child(sep)

	_sig_slot = AbilitySlot.new()
	_sig_slot.name = "SignatureSlot"
	_sig_slot.mode = AbilitySlot.Mode.SIGNATURE
	_sig_slot.use_obsidian_shard = true
	_sig_slot.sin_kind = CrystalStyle.SinKind.SLOTH
	_sig_slot.key_text = KeyHint.of("interact") if InputMap.has_action("interact") else "F"
	_sig_slot.custom_minimum_size = Vector2(86, 98)
	_ability_dock.add_child(_sig_slot)

	weapon_panel = EditorialWeaponPanel.new()
	weapon_panel.name = "EditorialWeaponPanel"
	weapon_panel.size = Vector2(308, 98)
	weapon_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	weapon_panel.offset_left = -336
	weapon_panel.offset_top = -124
	weapon_panel.offset_right = -28
	weapon_panel.offset_bottom = -26
	combat_root.add_child(weapon_panel)
	weapon_panel.setup(player.weapon)

	_resonance = CrystalStyle.make_etched_label("", 13, CrystalStyle.MUTED_BRONZE_LIGHT, 700, true, 1)
	_resonance.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_resonance.offset_left = -240
	_resonance.offset_right = 240
	_resonance.offset_top = -164
	_resonance.offset_bottom = -132
	_resonance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resonance.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_resonance.add_theme_stylebox_override("normal",
		CrystalStyle.make_flat_stylebox(CrystalStyle.OBSIDIAN_DEEP, CrystalStyle.MUTED_BRONZE, 1, 14, 5, 2))
	combat_root.add_child(_resonance)

	# Kept hidden for compatibility with callers inspecting `ammo.text`.
	ammo = Label.new()
	ammo.visible = false
	ammo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combat_root.add_child(ammo)

	combat_feedback = CombatFeedbackLayer.new()
	combat_feedback.name = "CombatFeedbackLayer"
	add_child(combat_feedback)
	combat_feedback.setup(player)

	settings = GameSettings.new()
	if DisplayServer.get_name() != "headless":
		settings.load_from(GameSettings.settings_path)
	_base_sensitivity = player.mouse_sensitivity
	settings.changed.connect(_apply_settings)
	_apply_settings()

	# Keep Esc above the print/nova flash, and outside the hidden combat panel.
	pause_layer = CanvasLayer.new()
	pause_layer.layer = 90
	add_child(pause_layer)
	pause_menu = ScopedPauseMenu.new()
	pause_layer.add_child(pause_menu)
	pause_menu.setup(settings, player, null)
	inspector = preload("res://ui/codex/build_inspector.tscn").instantiate() as BuildInspector
	inspector.player = player
	inspector.can_open = func(): return combat_visible and not _finished
	pause_layer.add_child(inspector)
	if is_instance_valid(player.boons):
		player.boons.changed.connect(_refresh_boons)
		_refresh_boons()
	set_combat_visible(false)


func _build_top_left_plaque() -> void:
	var plaque := PanelContainer.new()
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.position = Vector2(28, 24)
	CrystalStyle.attach_crystal_slab(plaque, {
		"cuts": Vector4(12.0, 4.0, 12.0, 4.0),
		"bevel_width": 5.0,
		"shadow_pad": 14.0,
		"accent": CrystalStyle.MUTED_BRONZE,
		"accent_inlay_width": 2.5,
		"crack_seed": 4.9,
		"inner_groove_alpha": 0.34,
		"pad_left": 16.0,
		"pad_right": 18.0,
		"pad_top": 10.0,
		"pad_bottom": 10.0,
	})
	combat_root.add_child(plaque)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	plaque.add_child(row)

	var idx_lbl := CrystalStyle.make_etched_label("05", 22, CrystalStyle.MUTED_BRONZE_LIGHT, 800, true)
	idx_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(idx_lbl)

	var vrule := ColorRect.new()
	vrule.color = CrystalStyle.DIVIDER_SLATE
	vrule.custom_minimum_size = Vector2(1, 32)
	vrule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vrule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(vrule)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	col.add_child(CrystalStyle.make_etched_label("CLIMAX  /  心智终局", 11, CrystalStyle.TEXT_SECONDARY, 700, true, 1))
	col.add_child(CrystalStyle.make_etched_label("减速破盾 · 破绽暴击 · 撞墙", 16, CrystalStyle.TEXT_PRIMARY, 700))


func _build_boss_ruler() -> void:
	_boss_header = PanelContainer.new()
	_boss_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_header.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_boss_header.offset_left = -310
	_boss_header.offset_right = 310
	_boss_header.offset_top = 20
	_boss_header.offset_bottom = 106
	CrystalStyle.attach_crystal_slab(_boss_header, {
		"cuts": Vector4(12.0, 12.0, 6.0, 6.0),
		"bevel_width": 5.0,
		"shadow_pad": 16.0,
		"accent": CrystalStyle.BOSS_BRONZE_CORE,
		"crack_seed": 7.3,
		"inner_groove_alpha": 0.34,
		"pad_left": 18.0,
		"pad_right": 18.0,
		"pad_top": 10.0,
		"pad_bottom": 12.0,
	})
	combat_root.add_child(_boss_header)

	var boss_col := VBoxContainer.new()
	boss_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_col.add_theme_constant_override("separation", 12)
	_boss_header.add_child(boss_col)

	var header_row := HBoxContainer.new()
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 10)
	boss_col.add_child(header_row)

	var accent_tag := ColorRect.new()
	accent_tag.color = CrystalStyle.MUTED_BRONZE
	accent_tag.custom_minimum_size = Vector2(4, 16)
	accent_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	accent_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_child(accent_tag)

	_boss_name = CrystalStyle.make_etched_label("完美替身", 17, CrystalStyle.TEXT_PRIMARY, 800, false, 3)
	_boss_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boss_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(_boss_name)

	_boss_state = CrystalStyle.make_etched_label("", 11, CrystalStyle.TEXT_PRIMARY, 800, false, 1)
	_boss_state.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_boss_state.hide()
	header_row.add_child(_boss_state)

	_boss_hp = CrystalStyle.make_etched_label("", 14, CrystalStyle.TEXT_PRIMARY, 700, true, 1)
	_boss_hp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(_boss_hp)

	var code := CrystalStyle.make_etched_label("FINAL // 05", 11, CrystalStyle.TEXT_SECONDARY, 700, true, 2)
	code.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(code)

	_boss_bar = RealmBossBar.new()
	_boss_bar.name = "BossBar"
	_boss_bar.custom_minimum_size = Vector2(0, 22)
	_boss_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boss_col.add_child(_boss_bar)
	_boss_bar.setup(boss.health if is_instance_valid(boss) else null, CrystalStyle.BOSS_BRONZE_CORE)

	_boss_header.visible = _boss_bar.visible
	_boss_bar.visibility_changed.connect(func() -> void: _boss_header.visible = _boss_bar.visible)
	_update_boss_readout()


func _build_top_right_slots() -> void:
	var strip := PanelContainer.new()
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	strip.offset_left = -268
	strip.offset_right = -28
	strip.offset_top = 24
	strip.offset_bottom = 66
	CrystalStyle.attach_crystal_slab(strip, {
		"cuts": Vector4(4.0, 10.0, 4.0, 10.0),
		"bevel_width": 4.4,
		"shadow_pad": 12.0,
		"accent": CrystalStyle.MUTED_BRONZE,
		"crack_seed": 5.9,
		"inner_groove_alpha": 0.28,
		"pad_left": 10.0,
		"pad_right": 10.0,
		"pad_top": 7.0,
		"pad_bottom": 7.0,
	})
	combat_root.add_child(strip)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 6)
	strip.add_child(row)

	_slot_badges.clear()
	for i in 4:
		var badge := CrystalStyle.make_etched_label(SLOT_SHORT[i], 12, CrystalStyle.TEXT_MUTED, 700)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.custom_minimum_size = Vector2(28, 26)
		badge.add_theme_stylebox_override("normal",
			CrystalStyle.make_flat_stylebox(CrystalStyle.BED_DARK, CrystalStyle.MUTED_SLATE_LIP, 1, 0, 0, 2))
		row.add_child(badge)
		_slot_badges.append(badge)

	_trait_count_badge = CrystalStyle.make_etched_label("", 12, CrystalStyle.MUTED_BRONZE_LIGHT, 700, true)
	_trait_count_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_trait_count_badge.hide()
	row.add_child(_trait_count_badge)

	_tab_badge = CrystalStyle.make_etched_label(KeyHint.of("inspect_build"), 11, CrystalStyle.TEXT_PRIMARY, 700, true, 1)
	_tab_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tab_badge.add_theme_stylebox_override("normal",
		CrystalStyle.make_flat_stylebox(Color(0.022, 0.026, 0.034, 0.94), CrystalStyle.DIVIDER_SLATE, 1, 8, 3, 2))
	row.add_child(_tab_badge)

	mind_dust_badge = MindDustBadge.new()
	mind_dust_badge.name = "MindDustBadge"
	mind_dust_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	mind_dust_badge.offset_left = -208
	mind_dust_badge.offset_right = -28
	mind_dust_badge.offset_top = 74
	mind_dust_badge.offset_bottom = 114
	combat_root.add_child(mind_dust_badge)
	mind_dust_badge.bind(RunDirector)


func _refresh_boons() -> void:
	if not is_instance_valid(player) or player.boons == null:
		return
	for i in mini(_slot_badges.size(), BoonData.CORE_SLOTS.size()):
		var badge := _slot_badges[i]
		var slot_index := BoonData.CORE_SLOTS[i]
		var card: BoonData = player.boons.slots[slot_index].data if slot_index < player.boons.slots.size() else null
		if card != null:
			var accent := CrystalStyle.MUTED_BRONZE_LIGHT if card.rarity == BoonData.Rarity.DUAL else CrystalStyle.sin_accent(card.sin)
			badge.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY)
			badge.add_theme_stylebox_override("normal",
				CrystalStyle.make_flat_stylebox(accent.darkened(0.68), accent, 1, 0, 0, 2))
		else:
			badge.add_theme_color_override("font_color", CrystalStyle.TEXT_MUTED)
			badge.add_theme_stylebox_override("normal",
				CrystalStyle.make_flat_stylebox(CrystalStyle.BED_DARK, CrystalStyle.MUTED_SLATE_LIP, 1, 0, 0, 2))
	var trait_count := player.boons.traits.size()
	_trait_count_badge.visible = trait_count > 0
	if trait_count > 0:
		_trait_count_badge.text = "+%d" % trait_count


func _update_boss_readout() -> void:
	if _boss_hp == null:
		return
	if not is_instance_valid(boss) or boss.health == null or boss.health.is_dead():
		_boss_hp.text = ""
		_boss_state.text = ""
		_boss_state.hide()
		return
	var h := boss.health
	var cur := maxi(0, ceili(h.health))
	var max_h := maxi(1, ceili(h.max_health))
	var pct := clampi(roundi(100.0 * h.health / maxf(h.max_health, 1.0)), 0, 100)
	_boss_hp.text = "%d / %d  ·  %d%%" % [cur, max_h, pct]
	if boss is FlawlessDoppelganger:
		var dop := boss as FlawlessDoppelganger
		match dop.phase:
			FlawlessDoppelganger.Phase.GUARD:
				if _boss_state.text != "护盾":
					_boss_state.text = "护盾"
					_boss_state.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY)
					_boss_state.add_theme_stylebox_override("normal",
						CrystalStyle.make_flat_stylebox(Color("162738"), CrystalStyle.SHIELD_STEEL_CORE, 1, 7, 2))
				_boss_state.show()
			FlawlessDoppelganger.Phase.EXPOSED:
				if _boss_state.text != "破绽":
					_boss_state.text = "破绽"
					_boss_state.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY)
					_boss_state.add_theme_stylebox_override("normal",
						CrystalStyle.make_flat_stylebox(Color("3b181b"), CrystalStyle.HP_CRIMSON_CORE, 1, 7, 2))
				_boss_state.show()
			_:
				_boss_state.text = ""
				_boss_state.hide()


func set_combat_visible(value: bool) -> void:
	var was_visible := combat_root.visible
	combat_visible = value and not _finished
	combat_root.visible = combat_visible and not player.health.is_dead()
	if not combat_root.visible and was_visible and not _finished and not player.health.is_dead() \
			and is_instance_valid(boss) and boss.health.is_dead():
		combat_feedback.finish_with_kill_numbers()
	else:
		combat_feedback.set_enabled(combat_root.visible)


func _process(_delta: float) -> void:
	if _finished or not is_instance_valid(player):
		return
	combat_root.visible = combat_visible and not player.health.is_dead()
	if not combat_root.visible:
		return
	_update_boss_readout()
	if player.fragments != null:
		var cooldown := player.fragments.resonance_cooldown
		var res_text := "[ %s ] 沉睡共鸣 %s" % [KeyHint.of("psyche_resonance"), "就绪" if cooldown <= 0 else "%.1f s" % cooldown]
		var bar_text := "温润屏障 %d" % int(roundf(player.fragments.barrier))
		_resonance.text = "%s   //   %s" % [res_text, bar_text]
		_resonance.visible = true
		if is_instance_valid(_q_slot):
			_q_slot.locked = false
			_q_slot.cooldown_seconds = maxf(cooldown, 0.0)
			_q_slot.cooling = cooldown > 0.001
			_q_slot.cooldown_fraction = clampf(cooldown / 10.0, 0.0, 1.0) if _q_slot.cooling else 0.0
			_q_slot.slot_ready = not _q_slot.cooling
			_q_slot.signature_charge = 1.0 - _q_slot.cooldown_fraction
	else:
		_resonance.visible = false
		if is_instance_valid(_q_slot):
			_q_slot.locked = true
	if is_instance_valid(_sig_slot):
		_sig_slot.slot_ready = true
		_sig_slot.signature_charge = 1.0
	ammo.text = "%d / %d\n%s" % [player.weapon.ammo, player.weapon.magazine_capacity(), "晶体重组…" if player.weapon.is_reloading() else "黑晶手枪"]
	var half_height := get_viewport().get_visible_rect().size.y * 0.5
	crosshair.gap = 2.0 + half_height * tan(deg_to_rad(player.weapon.spread_degrees())) / tan(deg_to_rad(player.view_camera.fov) * 0.5) if settings.dynamic_gap else crosshair.min_gap
	crosshair.show_lines = not player.is_aiming()
	crosshair.focused = player.is_aiming()
	crosshair.queue_redraw()


func _apply_settings() -> void:
	crosshair.style = settings.crosshair_style
	crosshair.line_length = 5 * settings.crosshair_size
	crosshair.thickness = settings.crosshair_thickness
	crosshair.color = Color(settings.crosshair_color, settings.crosshair_alpha)
	player.set_look_sensitivity(_base_sensitivity * settings.mouse_sensitivity, settings.ads_sensitivity)
	KeyBindings.apply(settings.bindings)
	if _tab_badge != null:
		_tab_badge.text = KeyHint.of("inspect_build")
	var bus := AudioServer.get_bus_index(MusicDirector.BUS)
	if bus >= 0:
		AudioServer.set_bus_mute(bus, settings.music_volume <= 0.001)
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(settings.music_volume, 0.001)))


func finish() -> void:
	if is_instance_valid(inspector):
		inspector.close(true)
		inspector.queue_free()
	_finished = true
	set_combat_visible(false)
	vitals.set_process(false)
	if is_instance_valid(weapon_panel):
		weapon_panel.set_process(false)
	if is_instance_valid(pause_menu):
		pause_menu.close()
		pause_menu.set_process_input(false)
		pause_menu.set_process_unhandled_input(false)
		pause_menu.queue_free()
	pause_layer.hide()
	set_process(false)
