class_name HammerPicker
extends RewardPicker
## Ultra-1 dry matte chiseled stone + specular obsidian + brushed dark-gold
## 3-pick-1 Daedalus Hammer UI (0px sharp crystal facets, zero rounded plastic).

signal hammer_chosen(spec: WeaponHammerCatalog.HammerSpec)
signal skipped

const HAMMER_ICON: Texture2D = preload("res://assets/ui/boons/hammer.svg")

const BG_SCRIM := Color(0.035, 0.04, 0.055, 0.88)
const STONE_DARK := Color("0f1117")
const OBSIDIAN := Color("141821")
const OBSIDIAN_HOVER := Color("1c212d")
const OBSIDIAN_RECESSED := Color("0c0e13")
const GOLD_BRUSHED := Color("b8924a")
const GOLD_BRIGHT := Color("e5b756")
const AMBER_CRYSTAL := Color("e89b4c")
const AMBER_BRIGHT := Color("f6ce8e")
const AMBER_DIM := Color("6e4a24")
const EXCL_RED := Color("d16042")
const EXCL_BG := Color("1e1413")
const EXCL_TEXT := Color("f0b4a2")
const COMPAT_BG := Color("131820")
const COMPAT_TEXT := Color("9fa8ba")
const INK_LIGHT := Color("f6f4ee")
const INK_BODY := Color("d5d9e2")
const INK_MUTED := Color("9298a6")
const SHADOW_HARD := Color(0.015, 0.018, 0.025, 0.92)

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


func _sharp_style(
	bg: Color,
	border: Color,
	border_w: int = 1,
	pad_x: int = 14,
	pad_y: int = 10,
	shadow_offset: Vector2 = Vector2.ZERO
) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(0)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	if shadow_offset != Vector2.ZERO:
		s.shadow_color = SHADOW_HARD
		s.shadow_size = 0
		s.shadow_offset = shadow_offset
	return s


func _build_shell() -> void:
	var dim := ColorRect.new()
	dim.name = "Backdrop"
	dim.color = BG_SCRIM
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	EditorialStyle.apply_theme(center)
	add_child(center)

	var frame := PanelContainer.new()
	frame.name = "ForgeFrame"
	frame.custom_minimum_size = Vector2(1140, 0)
	var frame_style := _sharp_style(STONE_DARK, GOLD_BRUSHED, 2, 28, 22, Vector2(8, 8))
	frame_style.border_width_top = 4
	frame_style.border_color = GOLD_BRUSHED
	frame.add_theme_stylebox_override("panel", frame_style)
	center.add_child(frame)

	var layout := VBoxContainer.new()
	layout.name = "Layout"
	layout.add_theme_constant_override("separation", 16)
	frame.add_child(layout)

	# --- HEADER: Obsidian Crystal Socket + Title + Amber Forge Rule ---
	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 16)
	layout.add_child(header)

	var sigil_box := PanelContainer.new()
	sigil_box.custom_minimum_size = Vector2(58, 58)
	var sigil_style := _sharp_style(OBSIDIAN_RECESSED, AMBER_CRYSTAL, 2, 8, 8, Vector2(3, 3))
	sigil_box.add_theme_stylebox_override("panel", sigil_style)
	header.add_child(sigil_box)

	var sigil := TextureRect.new()
	sigil.texture = HAMMER_ICON
	sigil.custom_minimum_size = Vector2(40, 40)
	sigil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sigil.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sigil_box.add_child(sigil)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 3)
	header.add_child(title_col)

	var eyebrow := EditorialStyle.make_label(
		"COGNITIVE REFORGE   //   DAEDALUS HAMMER   //   PURE MECHANIC",
		11,
		GOLD_BRIGHT,
		700,
		true,
		2
	)
	title_col.add_child(eyebrow)

	_title_label = EditorialStyle.make_label(_title_text, 28, INK_LIGHT, 800, false, 2)
	title_col.add_child(_title_label)

	# --- WEAPON CONTEXT & INSTALLED HAMMER SLOTS BAR ---
	var status_bar := PanelContainer.new()
	status_bar.name = "WeaponStatusBar"
	var status_style := _sharp_style(OBSIDIAN_RECESSED, Color(GOLD_BRUSHED, 0.55), 1, 16, 10)
	status_style.border_width_left = 4
	status_style.border_color = AMBER_CRYSTAL
	status_bar.add_theme_stylebox_override("panel", status_style)
	layout.add_child(status_bar)

	var status_hbox := HBoxContainer.new()
	status_hbox.add_theme_constant_override("separation", 18)
	status_bar.add_child(status_hbox)

	_weapon_badge_label = EditorialStyle.make_label("当前装配武器 · 黑晶手枪", 15, AMBER_BRIGHT, 700)
	_weapon_badge_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_hbox.add_child(_weapon_badge_label)

	_installed_row = HBoxContainer.new()
	_installed_row.name = "InstalledHammersRow"
	_installed_row.add_theme_constant_override("separation", 8)
	status_hbox.add_child(_installed_row)

	# Sharp brushed-gold divider with amber center bar
	var rule_row := HBoxContainer.new()
	rule_row.add_theme_constant_override("separation", 6)
	layout.add_child(rule_row)
	var rule_l := ColorRect.new()
	rule_l.color = Color(GOLD_BRUSHED, 0.45)
	rule_l.custom_minimum_size = Vector2(0, 2)
	rule_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule_row.add_child(rule_l)
	var rule_mid := ColorRect.new()
	rule_mid.color = AMBER_CRYSTAL
	rule_mid.custom_minimum_size = Vector2(84, 2)
	rule_row.add_child(rule_mid)
	var rule_r := ColorRect.new()
	rule_r.color = Color(GOLD_BRUSHED, 0.45)
	rule_r.custom_minimum_size = Vector2(0, 2)
	rule_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule_row.add_child(rule_r)

	# --- 3-PICK-1 FORGE CARDS ---
	_cards_row = HBoxContainer.new()
	_cards_row.name = "HammerCardsRow"
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override("separation", 20)
	layout.add_child(_cards_row)

	# --- FOOTER ---
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 20)
	layout.add_child(footer)

	_notice_label = EditorialStyle.make_label(
		"按键 [1] [2] [3] 选择认知重铸   ·   单局上限 2 枚   ·   严禁覆盖局外 Lv1–5 线性成长",
		13,
		INK_MUTED,
		500
	)
	footer.add_child(_notice_label)

	_continue_button = Button.new()
	_continue_button.text = "返回"
	_continue_button.custom_minimum_size = Vector2(140, 38)
	_continue_button.visible = false
	_continue_button.pressed.connect(_skip_empty)
	var btn_norm := _sharp_style(OBSIDIAN, GOLD_BRUSHED, 1, 14, 8, Vector2(3, 3))
	var btn_hov := _sharp_style(OBSIDIAN_HOVER, GOLD_BRIGHT, 2, 14, 8, Vector2(3, 3))
	_continue_button.add_theme_stylebox_override("normal", btn_norm)
	_continue_button.add_theme_stylebox_override("hover", btn_hov)
	_continue_button.add_theme_stylebox_override("pressed", btn_hov)
	_continue_button.add_theme_color_override("font_color", INK_LIGHT)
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
			var chip_style := _sharp_style(Color("221b12"), AMBER_CRYSTAL, 1, 10, 4)
			chip_style.border_width_left = 3
			chip.add_theme_stylebox_override("panel", chip_style)
			var text := "%s %s" % [h_spec.slot_code, h_spec.display_name] if h_spec != null else _equipped_hammers[slot_idx]
			chip.add_child(EditorialStyle.make_label("◆ " + text, 13, AMBER_BRIGHT, 700))
		else:
			var empty_style := _sharp_style(STONE_DARK, Color(GOLD_BRUSHED, 0.35), 1, 10, 4)
			chip.add_theme_stylebox_override("panel", empty_style)
			chip.add_child(EditorialStyle.make_label("◇ 锻造槽 %d · 空置" % (slot_idx + 1), 13, INK_MUTED, 500))
		_installed_row.add_child(chip)


func _build_hammer_card(index: int, spec: WeaponHammerCatalog.HammerSpec) -> Control:
	var has_excl := not spec.exclusive_with.is_empty()
	var partner := WeaponHammerCatalog.get_spec(spec.exclusive_with) if has_excl else null

	var btn := Button.new()
	btn.name = "HammerCard_%d" % index
	btn.custom_minimum_size = Vector2(342, 348)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.focus_mode = Control.FOCUS_ALL

	var norm := _sharp_style(OBSIDIAN, GOLD_BRUSHED, 1, 0, 0, Vector2(6, 6))
	norm.border_width_top = 3
	var hov := _sharp_style(OBSIDIAN_HOVER, GOLD_BRIGHT, 2, 0, 0, Vector2(6, 6))
	hov.border_width_top = 4
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	btn.add_theme_stylebox_override("focus", hov)
	btn.pressed.connect(choose_hammer.bind(spec))
	_card_buttons.append(btn)
	_buttons.append(btn)

	var frame_hbox := HBoxContainer.new()
	frame_hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame_hbox.offset_left = 1.0
	frame_hbox.offset_top = 3.0
	frame_hbox.offset_right = -1.0
	frame_hbox.offset_bottom = -1.0
	frame_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame_hbox.add_theme_constant_override("separation", 0)
	btn.add_child(frame_hbox)

	# Sharp left crystal facet rail (amber core + gold bevel caps).
	var rail_col := VBoxContainer.new()
	rail_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail_col.add_theme_constant_override("separation", 0)
	frame_hbox.add_child(rail_col)

	var rail_top := ColorRect.new()
	rail_top.color = AMBER_BRIGHT
	rail_top.custom_minimum_size = Vector2(5, 36)
	rail_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail_col.add_child(rail_top)

	var rail_mid := ColorRect.new()
	rail_mid.color = AMBER_CRYSTAL
	rail_mid.custom_minimum_size = Vector2(5, 0)
	rail_mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail_mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail_col.add_child(rail_mid)

	var rail_bot := ColorRect.new()
	rail_bot.color = EXCL_RED if has_excl else GOLD_BRUSHED
	rail_bot.custom_minimum_size = Vector2(5, 58)
	rail_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail_col.add_child(rail_bot)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	frame_hbox.add_child(margin)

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
	code_plaque.add_theme_stylebox_override("panel", _sharp_style(Color("241b11"), AMBER_CRYSTAL, 1, 8, 3))
	code_plaque.add_child(EditorialStyle.make_label(spec.slot_code, 12, AMBER_BRIGHT, 800, true, 1))
	top_row.add_child(code_plaque)

	var badge_plaque := PanelContainer.new()
	badge_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_plaque.add_theme_stylebox_override("panel", _sharp_style(OBSIDIAN_RECESSED, Color(GOLD_BRUSHED, 0.7), 1, 9, 3))
	badge_plaque.add_child(EditorialStyle.make_label(spec.badge, 12, GOLD_BRIGHT, 700))
	top_row.add_child(badge_plaque)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(spacer)

	var key_box := PanelContainer.new()
	key_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_box.add_theme_stylebox_override("panel", _sharp_style(STONE_DARK, GOLD_BRUSHED, 1, 8, 3))
	key_box.add_child(EditorialStyle.make_label("[%d]" % (index + 1), 12, INK_LIGHT, 700, true))
	top_row.add_child(key_box)

	# --- HERO: Faceted Hammer Emblem + Display Name ---
	var hero_row := HBoxContainer.new()
	hero_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_row.add_theme_constant_override("separation", 12)
	vbox.add_child(hero_row)

	var icon_wrap := PanelContainer.new()
	icon_wrap.custom_minimum_size = Vector2(46, 46)
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_theme_stylebox_override("panel", _sharp_style(OBSIDIAN_RECESSED, AMBER_DIM, 1, 6, 6))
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

	var name_lbl := EditorialStyle.make_label(spec.display_name, 22, INK_LIGHT, 800)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_col.add_child(name_lbl)

	var id_lbl := EditorialStyle.make_label("REFORGE // " + spec.id.to_upper(), 10, INK_MUTED, 600, true, 1)
	id_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_col.add_child(id_lbl)

	# Sharp amber hairline rule
	var card_rule := ColorRect.new()
	card_rule.color = Color(AMBER_CRYSTAL, 0.55)
	card_rule.custom_minimum_size = Vector2(0, 1)
	card_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(card_rule)

	# --- MECHANIC DESCRIPTION ---
	var desc_panel := PanelContainer.new()
	desc_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_panel.add_theme_stylebox_override("panel", _sharp_style(OBSIDIAN_RECESSED, Color(GOLD_BRUSHED, 0.25), 1, 12, 12))
	vbox.add_child(desc_panel)

	var desc_lbl := EditorialStyle.make_label(spec.description, 16, INK_BODY, 500)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_panel.add_child(desc_lbl)

	# --- MUTUAL EXCLUSION / COMPATIBILITY NOTICE ---
	var excl_panel := PanelContainer.new()
	excl_panel.name = "ExclusivityTag"
	excl_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var excl_style := _sharp_style(
		EXCL_BG if has_excl else COMPAT_BG,
		EXCL_RED if has_excl else Color(GOLD_BRUSHED, 0.35),
		1,
		10,
		8
	)
	excl_style.border_width_left = 3
	excl_panel.add_theme_stylebox_override("panel", excl_style)
	vbox.add_child(excl_panel)

	var excl_text := ""
	if has_excl and partner != null:
		excl_text = "互斥锁定 · 与「%s %s」不可共存" % [partner.slot_code, partner.display_name]
	else:
		excl_text = "自由混搭 · 可与同武器任意其他重铸锤共存"
	var excl_lbl := EditorialStyle.make_label(excl_text, 12, EXCL_TEXT if has_excl else COMPAT_TEXT, 700 if has_excl else 500)
	excl_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	excl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	excl_panel.add_child(excl_lbl)

	# --- ACTION FOOTER BAR ---
	var action_lbl := EditorialStyle.make_label("◆  按 [%d] 或点击锻造此形态" % (index + 1), 13, AMBER_BRIGHT, 700)
	action_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
