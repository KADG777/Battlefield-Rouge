class_name HammerPicker
extends RewardPicker
## V3 Honed Matte Obsidian Carved Crystal 3-pick-1 Daedalus Hammer UI.

signal hammer_chosen(spec: WeaponHammerCatalog.HammerSpec)
signal skipped

const HAMMER_ICON: Texture2D = preload("res://assets/ui/boons/hammer.svg")

const ACCENT_BRONZE := CrystalStyle.MUTED_BRONZE
const ACCENT_RIM := CrystalStyle.MUTED_BRONZE_LIGHT
const EXCL_RED := CrystalStyle.WARNING_CRIMSON
const EXCL_BG := Color(0.11, 0.045, 0.052, 0.96)
const EXCL_TEXT := Color("e6b0b2")
const COMPAT_ACCENT := CrystalStyle.POSITIVE_SAGE
const COMPAT_TEXT := CrystalStyle.TEXT_SECONDARY
const TEXT_PRIMARY := CrystalStyle.TEXT_PRIMARY
const TEXT_BODY := Color("cbc9c1")
const TEXT_MUTED := CrystalStyle.TEXT_MUTED

var _hammer_offers: Array[WeaponHammerCatalog.HammerSpec] = []
var _weapon_id: String = WeaponCatalog.DEFAULT_WEAPON_ID
var _equipped_hammers: Array[String] = []
var _title_text := "认知重铸锤  ·  武器形态重塑"
var _resolved := false
var _built := false
var _previous_pause := false
var _previous_mouse := Input.MOUSE_MODE_CAPTURED

var _title_label: Label
var _weapon_badge_label: Label
var _installed_row: HBoxContainer
var _cards_row: HBoxContainer
var _notice_label: Label
var _continue_button: Button
var _card_buttons: Array[Button] = []
var _tweens: Array[Tween] = []


func prebuild_ui() -> void:
	if _built:
		return
	_built = true
	_build_shell()


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	_previous_pause = get_tree().paused
	_previous_mouse = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	prebuild_ui()
	if not _hammer_offers.is_empty():
		_render()


func setup(
	offers: Array[WeaponHammerCatalog.HammerSpec],
	weapon_id: String,
	equipped_ids: Array[String],
	title: String = ""
) -> void:
	prebuild_ui()
	_hammer_offers.clear()
	for spec in offers:
		if spec != null:
			_hammer_offers.append(spec.duplicate_spec())
	_weapon_id = weapon_id if WeaponCatalog.is_valid(weapon_id) else WeaponCatalog.DEFAULT_WEAPON_ID
	_equipped_hammers.assign(equipped_ids.duplicate())
	if not title.is_empty():
		_title_text = title
	_resolved = false
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_render()


func offers_snapshot() -> Array[WeaponHammerCatalog.HammerSpec]:
	var out: Array[WeaponHammerCatalog.HammerSpec] = []
	for spec in _hammer_offers:
		out.append(spec.duplicate_spec())
	return out


func choose_index(index: int) -> bool:
	if _resolved or index < 0 or index >= _hammer_offers.size():
		return false
	choose_hammer(_hammer_offers[index])
	return true


func choose_hammer(spec: WeaponHammerCatalog.HammerSpec) -> void:
	if _resolved or spec == null:
		return
	_resolved = true
	_restore_and_close()
	hammer_chosen.emit(spec.duplicate_spec())


func _skip_empty() -> void:
	if _resolved:
		return
	_resolved = true
	_restore_and_close()
	skipped.emit()


func _restore_and_close() -> void:
	for tw in _tweens:
		if tw.is_valid():
			tw.kill()
	_tweens.clear()
	get_tree().paused = _previous_pause
	Input.mouse_mode = _previous_mouse
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if _resolved or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_1, KEY_KP_1:
			if choose_index(0):
				get_viewport().set_input_as_handled()
		KEY_2, KEY_KP_2:
			if choose_index(1):
				get_viewport().set_input_as_handled()
		KEY_3, KEY_KP_3:
			if choose_index(2):
				get_viewport().set_input_as_handled()


func _build_shell() -> void:
	CrystalStyle.ensure_back_buffer_copy(self, 0)

	var dim := ColorRect.new()
	dim.name = "Backdrop"
	dim.color = CrystalStyle.MODAL_SCRIM
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	CrystalStyle.apply_theme(center)
	add_child(center)

	var frame := PanelContainer.new()
	frame.name = "ForgeFrame"
	frame.custom_minimum_size = Vector2(1140, 0)
	CrystalStyle.attach_crystal_slab(frame, {
		"cuts": Vector4(14.0, 5.0, 14.0, 5.0),
		"bevel_width": 5.2,
		"shadow_pad": 18.0,
		"accent": ACCENT_BRONZE,
		"use_card_depth": false,
		"crack_seed": 7.1,
		"accent_inlay_width": 2.5,
		"inner_groove_alpha": 0.36,
		"pad_x": 28.0,
		"pad_y": 22.0,
	})
	center.add_child(frame)

	var layout := VBoxContainer.new()
	layout.name = "Layout"
	layout.add_theme_constant_override("separation", 16)
	frame.add_child(layout)

	# --- HEADER: Recessed Obsidian Crystal Socket + Title ---
	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 16)
	layout.add_child(header)

	var sigil_box := PanelContainer.new()
	sigil_box.custom_minimum_size = Vector2(58, 58)
	CrystalStyle.attach_crystal_groove(sigil_box, {
		"cuts": Vector4(6.0, 2.0, 6.0, 2.0),
		"wall_width": 3.0,
		"lip_accent": ACCENT_RIM,
		"pad_x": 8.0,
		"pad_y": 8.0,
	})
	header.add_child(sigil_box)

	var sigil := TextureRect.new()
	sigil.texture = HAMMER_ICON
	sigil.custom_minimum_size = Vector2(40, 40)
	sigil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sigil.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sigil_box.add_child(sigil)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 6)
	header.add_child(title_col)

	var eyebrow_wrap := HBoxContainer.new()
	title_col.add_child(eyebrow_wrap)
	var eyebrow := CrystalStyle.make_eyebrow(
		"COGNITIVE REFORGE   //   DAEDALUS HAMMER   //   PURE MECHANIC",
		ACCENT_BRONZE,
		11
	)
	eyebrow_wrap.add_child(eyebrow)

	_title_label = CrystalStyle.make_etched_label(_title_text, 28, TEXT_PRIMARY, 800, false, 2)
	title_col.add_child(_title_label)

	# --- WEAPON CONTEXT & INSTALLED HAMMER SLOTS BAR (Recessed Groove) ---
	var status_bar := PanelContainer.new()
	status_bar.name = "WeaponStatusBar"
	CrystalStyle.attach_crystal_groove(status_bar, {
		"cuts": Vector4(6.0, 2.0, 6.0, 2.0),
		"wall_width": 2.8,
		"lip_accent": ACCENT_BRONZE,
		"pad_x": 16.0,
		"pad_y": 10.0,
	})
	layout.add_child(status_bar)

	var status_hbox := HBoxContainer.new()
	status_hbox.add_theme_constant_override("separation", 18)
	status_bar.add_child(status_hbox)

	_weapon_badge_label = CrystalStyle.make_etched_label("当前装配武器 · 黑晶手枪", 15, ACCENT_RIM, 700)
	_weapon_badge_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_hbox.add_child(_weapon_badge_label)

	_installed_row = HBoxContainer.new()
	_installed_row.name = "InstalledHammersRow"
	_installed_row.add_theme_constant_override("separation", 8)
	status_hbox.add_child(_installed_row)

	# Restrained slate hairline divider with muted bronze center bar
	var rule_row := HBoxContainer.new()
	rule_row.add_theme_constant_override("separation", 6)
	layout.add_child(rule_row)
	var rule_l := CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1)
	rule_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule_row.add_child(rule_l)
	var rule_mid := CrystalStyle.make_divider(ACCENT_BRONZE, 2)
	rule_mid.custom_minimum_size = Vector2(84, 2)
	rule_row.add_child(rule_mid)
	var rule_r := CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1)
	rule_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule_row.add_child(rule_r)

	# --- 3-PICK-1 FORGE CARDS ---
	_cards_row = HBoxContainer.new()
	_cards_row.name = "HammerCardsRow"
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override("separation", 20)
	layout.add_child(_cards_row)

	# --- FOOTER ---
	var footer_panel := PanelContainer.new()
	footer_panel.name = "ActionBar"
	footer_panel.add_theme_stylebox_override("panel",
		CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 16, 8, 2))
	layout.add_child(footer_panel)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 16)
	footer_panel.add_child(footer)

	footer.add_child(CrystalStyle.make_keycap("1-3", ACCENT_RIM, 12))

	_notice_label = CrystalStyle.make_etched_label(
		"按键 [1] [2] [3] 选择认知重铸   ·   单局上限 2 枚   ·   严禁覆盖局外 Lv1–5 线性成长",
		13,
		CrystalStyle.TEXT_SECONDARY,
		500
	)
	footer.add_child(_notice_label)

	_continue_button = Button.new()
	_continue_button.text = "返回"
	_continue_button.custom_minimum_size = Vector2(140, 38)
	_continue_button.visible = false
	_continue_button.pressed.connect(_skip_empty)
	CrystalStyle.style_button(_continue_button, false, ACCENT_BRONZE, 15)
	footer.add_child(_continue_button)


func _render() -> void:
	if is_instance_valid(_title_label):
		_title_label.text = _title_text
	_render_status_bar()
	for tw in _tweens:
		if tw.is_valid():
			tw.kill()
	_tweens.clear()
	for child in _cards_row.get_children():
		_cards_row.remove_child(child)
		child.queue_free()
	_card_buttons.clear()
	_buttons.clear()

	for i in _hammer_offers.size():
		var card := _build_hammer_card(i, _hammer_offers[i])
		_cards_row.add_child(card)

	_continue_button.visible = _hammer_offers.is_empty()
	if _hammer_offers.is_empty():
		_notice_label.text = "当前武器无可用认知重铸模组"
	else:
		var keys: PackedStringArray = []
		for i in _hammer_offers.size():
			keys.append("[%d]" % (i + 1))
		_notice_label.text = "按键 %s 或点击晶体锻造卡完成重铸   ·   单局上限 %d 枚   ·   与 Lv1–5 强化完全正交" % [
			" ".join(keys),
			WeaponHammerCatalog.MAX_HAMMERS_PER_RUN,
		]
	_animate_cards.call_deferred()


func _render_status_bar() -> void:
	var w_spec := WeaponCatalog.get_spec(_weapon_id)
	var w_name := w_spec.display_name if w_spec != null else _weapon_id
	_weapon_badge_label.text = "当前装配武器 · %s   (%s)   ·   已装重铸锤 %d / %d" % [
		w_name,
		_weapon_id.to_upper(),
		_equipped_hammers.size(),
		WeaponHammerCatalog.MAX_HAMMERS_PER_RUN,
	]
	for child in _installed_row.get_children():
		_installed_row.remove_child(child)
		child.queue_free()

	for slot_idx in WeaponHammerCatalog.MAX_HAMMERS_PER_RUN:
		var chip := PanelContainer.new()
		chip.name = "InstalledSlot_%d" % slot_idx
		if slot_idx < _equipped_hammers.size():
			var h_spec := WeaponHammerCatalog.get_spec(_equipped_hammers[slot_idx])
			chip.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(ACCENT_BRONZE, 10, 4, 2))
			var text := "%s %s" % [h_spec.slot_code, h_spec.display_name] if h_spec != null else _equipped_hammers[slot_idx]
			chip.add_child(CrystalStyle.make_etched_label("◆ " + text, 13, ACCENT_RIM, 700))
		else:
			chip.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 10, 4, 2))
			chip.add_child(CrystalStyle.make_etched_label("◇ 锻造槽 %d · 空置" % (slot_idx + 1), 13, TEXT_MUTED, 500))
		_installed_row.add_child(chip)


func _build_hammer_card(index: int, spec: WeaponHammerCatalog.HammerSpec) -> Control:
	var has_excl := not spec.exclusive_with.is_empty()
	var partner := WeaponHammerCatalog.get_spec(spec.exclusive_with) if has_excl else null

	var btn := Button.new()
	btn.name = "HammerCard_%d" % index
	btn.custom_minimum_size = Vector2(342, 360)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.focus_mode = Control.FOCUS_ALL

	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		btn.add_theme_stylebox_override(state, empty)

	var slab := CrystalStyle.attach_crystal_card(btn, ACCENT_BRONZE, {
		"cuts": Vector4(12.0, 4.0, 12.0, 4.0),
		"bevel_width": 5.0,
		"shadow_pad": 12.0,
		"crack_seed": 2.9 + float(index) * 1.8,
		"accent_inlay_width": 2.5,
		"inner_groove_alpha": 0.36,
		"pad_x": 0.0,
		"pad_y": 0.0,
	})
	CrystalStyle.bind_slab_hover(btn, slab, 0.0, 0.42)
	btn.pressed.connect(choose_hammer.bind(spec))
	_card_buttons.append(btn)
	_buttons.append(btn)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	btn.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	# --- TOP META STRIP: Slot Code + Corner Badge + Keycap ---
	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 8)
	vbox.add_child(top_row)

	var code_plaque := PanelContainer.new()
	code_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	code_plaque.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(ACCENT_BRONZE, 8, 3, 2))
	code_plaque.add_child(CrystalStyle.make_etched_label(spec.slot_code, 12, ACCENT_RIM, 800, true, 1))
	top_row.add_child(code_plaque)

	var badge_plaque := PanelContainer.new()
	badge_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_plaque.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(CrystalStyle.COLD_SLATE_RIM, 9, 3, 2))
	badge_plaque.add_child(CrystalStyle.make_etched_label(spec.badge, 12, CrystalStyle.TEXT_SECONDARY, 700))
	top_row.add_child(badge_plaque)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(spacer)

	var key_box := CrystalStyle.make_keycap("%d" % (index + 1), ACCENT_RIM, 12)
	top_row.add_child(key_box)

	# --- HERO: Recessed Hammer Emblem + Display Name ---
	var hero_row := HBoxContainer.new()
	hero_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_row.add_theme_constant_override("separation", 12)
	vbox.add_child(hero_row)

	var icon_wrap := PanelContainer.new()
	icon_wrap.custom_minimum_size = Vector2(46, 46)
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(ACCENT_BRONZE, 6, 6, 2))
	hero_row.add_child(icon_wrap)

	var icon_rect := TextureRect.new()
	icon_rect.texture = HAMMER_ICON
	icon_rect.custom_minimum_size = Vector2(32, 32)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_child(icon_rect)

	var name_col := VBoxContainer.new()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_col.add_theme_constant_override("separation", 2)
	hero_row.add_child(name_col)

	var name_lbl := CrystalStyle.make_etched_label(spec.display_name, 22, TEXT_PRIMARY, 800)
	name_col.add_child(name_lbl)

	var id_lbl := CrystalStyle.make_etched_label("REFORGE // " + spec.id.to_upper(), 10, TEXT_MUTED, 600, true, 1)
	name_col.add_child(id_lbl)

	vbox.add_child(CrystalStyle.make_divider(ACCENT_BRONZE, 1))

	# --- MECHANIC DESCRIPTION (Recessed Well) ---
	var desc_panel := PanelContainer.new()
	desc_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_panel.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 12, 12, 2))
	vbox.add_child(desc_panel)

	var desc_lbl := CrystalStyle.make_etched_label(spec.description, 16, TEXT_BODY, 500)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_panel.add_child(desc_lbl)

	# --- MUTUAL EXCLUSION / COMPATIBILITY NOTICE ---
	var excl_panel := PanelContainer.new()
	excl_panel.name = "ExclusivityTag"
	excl_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var excl_style := CrystalStyle.make_recessed_stylebox(
		EXCL_RED if has_excl else COMPAT_ACCENT,
		10,
		8,
		2
	)
	if has_excl:
		excl_style.bg_color = EXCL_BG
	excl_panel.add_theme_stylebox_override("panel", excl_style)
	vbox.add_child(excl_panel)

	var excl_text := ""
	if has_excl and partner != null:
		excl_text = "互斥锁定 · 与「%s %s」不可共存" % [partner.slot_code, partner.display_name]
	else:
		excl_text = "自由混搭 · 可与同武器任意其他重铸锤共存"
	var excl_lbl := CrystalStyle.make_etched_label(excl_text, 12, EXCL_TEXT if has_excl else COMPAT_TEXT, 700 if has_excl else 500)
	excl_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	excl_panel.add_child(excl_lbl)

	# --- ACTION FOOTER BAR ---
	var action_lbl := CrystalStyle.make_etched_label("◆  按 [%d] 或点击锻造此形态" % (index + 1), 13, ACCENT_RIM, 700)
	action_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action_lbl.add_theme_stylebox_override("normal", CrystalStyle.make_recessed_stylebox(ACCENT_BRONZE, 10, 7, 2))
	vbox.add_child(action_lbl)

	return btn


func _animate_cards() -> void:
	for i in _card_buttons.size():
		var btn := _card_buttons[i]
		if not is_instance_valid(btn):
			continue
		btn.modulate.a = 0.0
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_interval(float(i) * 0.045)
		tw.tween_property(btn, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tweens.append(tw)
