class_name HammerPicker
extends RewardPicker
## Hades-style 3-row horizontal Crystal UI for Daedalus Hammer weapon reforges
## with on-demand right-side mechanic glossary and mutual-exclusion details.

signal hammer_chosen(spec: WeaponHammerCatalog.HammerSpec)
signal skipped

enum InspectSource { NONE, HOVER, KEYBOARD }

const HAMMER_ICON: Texture2D = preload("res://assets/ui/boons/hammer.svg")

const ACCENT_BRONZE := CrystalStyle.MUTED_BRONZE
const ACCENT_RIM := CrystalStyle.MUTED_BRONZE_LIGHT
const EXCL_RED := CrystalStyle.WARNING_CRIMSON
const EXCL_TEXT := Color("e6b0b2")
const COMPAT_ACCENT := CrystalStyle.POSITIVE_SAGE
const TEXT_PRIMARY := CrystalStyle.TEXT_PRIMARY
const TEXT_BODY := Color("d6d3cb")
const TEXT_MUTED := CrystalStyle.TEXT_SECONDARY

const FRAME_H := 696.0
const STAGE_TOP := 136.0
const STAGE_H := 448.0
const FOOTER_TOP := 612.0

var _hammer_offers: Array[WeaponHammerCatalog.HammerSpec] = []
var _weapon_id: String = WeaponCatalog.DEFAULT_WEAPON_ID
var _equipped_hammers: Array[String] = []
var _title_text := "认知重铸锤  ·  武器形态重塑"
var _resolved := false
var _built := false
var _previous_pause := false
var _previous_mouse := Input.MOUSE_MODE_CAPTURED

var _box: Control
var _header_wrap: VBoxContainer
var _title_label: Label
var _weapon_badge_label: Label
var _installed_row: HBoxContainer
var _cards_row: VBoxContainer
var _footer_panel: PanelContainer
var _mechanic_panel: PickerMechanicPanel
var _notice_label: Label
var _continue_button: Button
var _card_buttons: Array[Button] = []
var _slabs: Array[ColorRect] = []
var _tweens: Array[Tween] = []

var _inspect_source: InspectSource = InspectSource.NONE
var _inspect_index: int = -1
var _hovered_index: int = -1
var _keyboard_nav_armed := false
var _close_finished := false
var _motion: CrystalModalMotion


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
	_bind_viewport_reflow(_reflow_layout)
	_reflow_layout()
	if _motion != null:
		_motion.play_open()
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


func is_mechanic_panel_visible() -> bool:
	return is_instance_valid(_mechanic_panel) and _mechanic_panel.is_showing()


func mechanic_panel() -> PickerMechanicPanel:
	return _mechanic_panel


func inspect_row(index: int, via_keyboard := false) -> void:
	if index < 0 or index >= _hammer_offers.size():
		_clear_inspect()
		return
	if via_keyboard:
		_keyboard_nav_armed = true
		if index < _card_buttons.size() and is_instance_valid(_card_buttons[index]):
			_card_buttons[index].grab_focus()
		_show_inspect(index, InspectSource.KEYBOARD)
	else:
		_hovered_index = index
		_keyboard_nav_armed = false
		_show_inspect(index, InspectSource.HOVER)


func choose_index(index: int) -> bool:
	if _resolved or index < 0 or index >= _hammer_offers.size():
		return false
	choose_hammer(_hammer_offers[index])
	return true


func choose_hammer(spec: WeaponHammerCatalog.HammerSpec) -> void:
	if _resolved or spec == null:
		return
	_resolved = true
	var chosen_copy := spec.duplicate_spec()
	_restore_and_close(func(): hammer_chosen.emit(chosen_copy))


func _skip_empty() -> void:
	if _resolved:
		return
	_resolved = true
	_restore_and_close(func(): skipped.emit())


func _restore_and_close(after_close: Callable = Callable(), immediate := false) -> void:
	var finish := func() -> void:
		if _close_finished:
			return
		_close_finished = true
		for tw in _tweens:
			if tw.is_valid():
				tw.kill()
		_tweens.clear()
		if get_tree() != null:
			get_tree().paused = _previous_pause
		Input.mouse_mode = _previous_mouse
		if after_close.is_valid():
			after_close.call()
		queue_free()
	if _motion != null:
		_motion.play_close(finish, immediate)
	else:
		finish.call()


func dismiss_for_transition() -> void:
	_resolved = true
	_close_finished = true
	if _motion != null:
		_motion.cancel()
	for tw in _tweens:
		if tw.is_valid():
			tw.kill()
	_tweens.clear()
	queue_free()


func _exit_tree() -> void:
	if _motion != null:
		_motion.cancel()
	if not _close_finished and get_tree() != null:
		get_tree().paused = _previous_pause
		Input.mouse_mode = _previous_mouse


func _focusable_controls() -> Array[Control]:
	var out: Array[Control] = []
	for btn in _card_buttons:
		if is_instance_valid(btn) and btn.visible and not btn.disabled:
			out.append(btn)
	if is_instance_valid(_continue_button) and _continue_button.visible and not _continue_button.disabled:
		out.append(_continue_button)
	return out


func _input(event: InputEvent) -> void:
	if _resolved:
		return
	var is_tab := event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev")
	var is_shift_tab := event.is_action_pressed("ui_focus_prev")
	if event is InputEventKey and event.pressed and not event.echo:
		var tab_ev := event as InputEventKey
		if tab_ev.physical_keycode == KEY_TAB or tab_ev.keycode == KEY_TAB:
			is_tab = true
			is_shift_tab = tab_ev.shift_pressed
	if is_tab:
		_keyboard_nav_armed = true
		if get_viewport().gui_get_focus_owner() == null:
			var focusables := _focusable_controls()
			if not focusables.is_empty():
				var target := focusables[focusables.size() - 1] if is_shift_tab else focusables[0]
				target.grab_focus()
				get_viewport().set_input_as_handled()
		return
	if _card_buttons.is_empty():
		return
	if event.is_action_pressed("ui_down"):
		_step_keyboard_focus(1)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_up"):
		_step_keyboard_focus(-1)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.physical_keycode in [KEY_DOWN, KEY_S] or ke.keycode in [KEY_DOWN, KEY_S]:
			_step_keyboard_focus(1)
			get_viewport().set_input_as_handled()
			return
		if ke.physical_keycode in [KEY_UP, KEY_W] or ke.keycode in [KEY_UP, KEY_W]:
			_step_keyboard_focus(-1)
			get_viewport().set_input_as_handled()
			return


func _unhandled_input(event: InputEvent) -> void:
	if _resolved or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var ke := event as InputEventKey
	var kc := ke.keycode
	var pk := ke.physical_keycode
	if kc == KEY_1 or pk == KEY_1 or kc == KEY_KP_1 or pk == KEY_KP_1:
		if choose_index(0):
			get_viewport().set_input_as_handled()
	elif kc == KEY_2 or pk == KEY_2 or kc == KEY_KP_2 or pk == KEY_KP_2:
		if choose_index(1):
			get_viewport().set_input_as_handled()
	elif kc == KEY_3 or pk == KEY_3 or kc == KEY_KP_3 or pk == KEY_KP_3:
		if choose_index(2):
			get_viewport().set_input_as_handled()


func _build_shell() -> void:
	CrystalStyle.ensure_back_buffer_copy(self, 0)

	var dim := ColorRect.new()
	dim.name = "Backdrop"
	dim.color = CrystalStyle.MODAL_SCRIM
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := Control.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	CrystalStyle.apply_theme(center)
	add_child(center)

	_box = Control.new()
	_box.name = "Box"
	_box.custom_minimum_size = Vector2(PICKER_MAIN_W, FRAME_H)
	center.add_child(_box)
	_motion = CrystalModalMotion.create(self, dim, _box, {"slide_target": center})

	# --- HEADER + COMPACT WEAPON STATUS ---
	_header_wrap = VBoxContainer.new()
	_header_wrap.name = "Header"
	_header_wrap.position = Vector2(0.0, 0.0)
	_header_wrap.size = Vector2(PICKER_MAIN_W, 126.0)
	_header_wrap.add_theme_constant_override("separation", 8)
	_box.add_child(_header_wrap)
	var header_wrap := _header_wrap

	var eyebrow_row := HBoxContainer.new()
	eyebrow_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_wrap.add_child(eyebrow_row)
	eyebrow_row.add_child(CrystalStyle.make_eyebrow("COGNITIVE REFORGE   //   DAEDALUS HAMMER", ACCENT_BRONZE, 12))

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	title_row.add_theme_constant_override("separation", 14)
	header_wrap.add_child(title_row)

	var sigil_box := PanelContainer.new()
	sigil_box.custom_minimum_size = Vector2(44, 44)
	sigil_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sigil_box.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(ACCENT_BRONZE, 7, 7, 2))
	title_row.add_child(sigil_box)

	var sigil := TextureRect.new()
	sigil.texture = HAMMER_ICON
	sigil.custom_minimum_size = Vector2(28, 28)
	sigil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sigil.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sigil_box.add_child(sigil)

	_title_label = CrystalStyle.make_etched_label(_title_text, 28, TEXT_PRIMARY, 800, false, 2)
	_title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(_title_label)

	var sub_hint := CrystalStyle.make_etched_label("悬停或方向键查看重铸词条与互斥锁定", 13, TEXT_MUTED, 500)
	sub_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sub_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub_hint.clip_text = true
	title_row.add_child(sub_hint)

	# Compact weapon & installed hammer slots line
	var status_bar := HBoxContainer.new()
	status_bar.name = "WeaponStatusBar"
	status_bar.add_theme_constant_override("separation", 16)
	header_wrap.add_child(status_bar)

	_weapon_badge_label = CrystalStyle.make_etched_label("当前装配武器 · 黑晶手枪", 14, ACCENT_RIM, 700)
	_weapon_badge_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_bar.add_child(_weapon_badge_label)

	_installed_row = HBoxContainer.new()
	_installed_row.name = "InstalledHammersRow"
	_installed_row.add_theme_constant_override("separation", 8)
	status_bar.add_child(_installed_row)

	# --- CENTER COLUMN: 3 HORIZONTAL HAMMER ROWS ---
	_cards_row = VBoxContainer.new()
	_cards_row.name = "HammerCardsRow"
	_cards_row.position = Vector2(0.0, STAGE_TOP)
	_cards_row.size = Vector2(PICKER_MAIN_W, STAGE_H)
	_cards_row.add_theme_constant_override("separation", 14)
	_box.add_child(_cards_row)

	# --- RIGHT FLOATING PANEL: ON-DEMAND MECHANIC GLOSSARY (hidden on open) ---
	_mechanic_panel = PickerMechanicPanel.new()
	_position_mechanic_panel(_mechanic_panel, STAGE_TOP, _box)
	_box.add_child(_mechanic_panel)

	# --- FOOTER (aligned strictly with HammerCardsRow width) ---
	_footer_panel = PanelContainer.new()
	_footer_panel.name = "ActionBar"
	_footer_panel.position = Vector2(0.0, FOOTER_TOP)
	_footer_panel.custom_minimum_size = Vector2(PICKER_MAIN_W, 64.0)
	_footer_panel.size = Vector2(PICKER_MAIN_W, 64.0)
	var footer_panel := _footer_panel
	CrystalStyle.attach_crystal_groove(footer_panel, {
		"cuts": Vector4(6.0, 2.0, 6.0, 2.0),
		"wall_width": 2.4,
		"lip_accent": CrystalStyle.MUTED_SLATE_LIP,
		"pad_x": 18.0,
		"pad_y": 8.0,
	})
	_box.add_child(footer_panel)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_BEGIN
	footer.add_theme_constant_override("separation", 14)
	footer_panel.add_child(footer)

	footer.add_child(CrystalStyle.make_keycap("1-3", ACCENT_RIM, 12))

	_notice_label = CrystalStyle.make_etched_label("按 1 / 2 / 3 或点击装配形态重铸  ·  不可重抽  ·  单局每把武器上限 2 枚", 13, TEXT_MUTED, 500)
	_notice_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notice_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_notice_label.clip_text = true
	footer.add_child(_notice_label)

	_continue_button = Button.new()
	_continue_button.name = "ContinueButton"
	_continue_button.text = "返回"
	_continue_button.custom_minimum_size = Vector2(140, 42)
	_continue_button.pressed.connect(_skip_empty)
	_continue_button.focus_entered.connect(_on_footer_focus_entered)
	CrystalStyle.style_button(_continue_button, false, CrystalStyle.COLD_SLATE_RIM, 15)
	_continue_button.hide()
	footer.add_child(_continue_button)
	_reflow_layout()


func _reflow_layout() -> void:
	var layout := _apply_picker_box_layout(_box, FRAME_H)
	var main_w := float(layout["main_w"])
	if is_instance_valid(_header_wrap):
		_header_wrap.position = Vector2(0.0, 0.0)
		_header_wrap.size = Vector2(main_w, 126.0)
	if is_instance_valid(_cards_row):
		_cards_row.position = Vector2(0.0, STAGE_TOP)
		_cards_row.size = Vector2(main_w, STAGE_H)
	for btn in _card_buttons:
		if is_instance_valid(btn):
			btn.custom_minimum_size = Vector2(main_w, 128)
	if is_instance_valid(_footer_panel):
		_footer_panel.position = Vector2(0.0, FOOTER_TOP)
		_footer_panel.custom_minimum_size = Vector2(main_w, 64.0)
		_footer_panel.size = Vector2(main_w, 64.0)
	_position_mechanic_panel(_mechanic_panel, STAGE_TOP, _box)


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
	_slabs.clear()
	_clear_inspect(true)
	_hovered_index = -1
	_keyboard_nav_armed = false

	for i in _hammer_offers.size():
		var row := _build_hammer_row(i, _hammer_offers[i])
		_cards_row.add_child(row)
		_card_buttons.append(row)
		_buttons.append(row)
	_reflow_layout()

	var empty := _hammer_offers.is_empty()
	if is_instance_valid(_continue_button):
		_continue_button.visible = empty
	if is_instance_valid(_notice_label):
		_notice_label.text = (
			"当前武器暂无可用重铸方案"
			if empty
			else "按 1 / 2 / 3 或点击装配形态重铸  ·  不可重抽  ·  单局每把武器上限 2 枚"
		)

	_animate_cards.call_deferred()


func _render_status_bar() -> void:
	var w_spec := WeaponCatalog.get_spec(_weapon_id)
	var weapon_name := w_spec.display_name if w_spec != null else _weapon_id
	if is_instance_valid(_weapon_badge_label):
		_weapon_badge_label.text = "当前装配武器 · %s（已装配 %d / %d）" % [
			weapon_name,
			_equipped_hammers.size(),
			WeaponHammerCatalog.MAX_HAMMERS_PER_RUN,
		]
	if not is_instance_valid(_installed_row):
		return
	for child in _installed_row.get_children():
		_installed_row.remove_child(child)
		child.queue_free()
	for slot_idx in WeaponHammerCatalog.MAX_HAMMERS_PER_RUN:
		var slot_panel := PanelContainer.new()
		slot_panel.name = "InstalledSlot_%d" % slot_idx
		var filled := slot_idx < _equipped_hammers.size()
		var txt := "空槽位 %d" % (slot_idx + 1)
		if filled:
			var spec := WeaponHammerCatalog.get_spec(_equipped_hammers[slot_idx])
			txt = "%s %s" % [spec.slot_code, spec.display_name] if spec != null else _equipped_hammers[slot_idx]
		slot_panel.add_theme_stylebox_override(
			"panel",
			CrystalStyle.make_recessed_stylebox(
				ACCENT_BRONZE if filled else CrystalStyle.MUTED_SLATE_LIP,
				10,
				3,
				2
			)
		)
		var lbl := CrystalStyle.make_etched_label(txt, 12, ACCENT_RIM if filled else TEXT_MUTED, 700 if filled else 500)
		slot_panel.add_child(lbl)
		_installed_row.add_child(slot_panel)


func _build_hammer_row(index: int, spec: WeaponHammerCatalog.HammerSpec) -> Button:
	var partner_id := WeaponHammerCatalog.exclusive_partner(spec.id)
	var partner := WeaponHammerCatalog.get_spec(partner_id) if not partner_id.is_empty() else null
	var has_excl := partner != null

	var btn := Button.new()
	btn.name = "HammerCard_%d" % index
	btn.flat = true
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		btn.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	btn.custom_minimum_size = Vector2(_layout_main_w, 128)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(func() -> void: choose_index(index))

	var slab := CrystalStyle.attach_crystal_card(btn, ACCENT_BRONZE, {
		"cuts": Vector4(10.0, 3.0, 10.0, 3.0),
		"bevel_width": 4.0,
		"shadow_pad": 10.0,
		"crack_seed": 11.7 + float(index) * 2.3,
		"accent_inlay_width": 3.0,
		"inner_groove_alpha": 0.28,
		"pad_x": 18.0,
		"pad_y": 14.0,
	})
	_slabs.append(slab)

	btn.mouse_entered.connect(_on_row_mouse_entered.bind(index))
	btn.mouse_exited.connect(_on_row_mouse_exited.bind(index))
	btn.focus_entered.connect(_on_row_focus_entered.bind(index))

	var main_row := HBoxContainer.new()
	main_row.name = "RowContent"
	main_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main_row.offset_left = 18
	main_row.offset_top = 14
	main_row.offset_right = -18
	main_row.offset_bottom = -14
	main_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_row.alignment = BoxContainer.ALIGNMENT_CENTER
	main_row.add_theme_constant_override("separation", 16)
	btn.add_child(main_row)

	# --- Left crystal groove Hammer emblem ---
	var icon_wrap := PanelContainer.new()
	icon_wrap.custom_minimum_size = Vector2(56, 56)
	icon_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(ACCENT_BRONZE, 9, 9, 2))
	main_row.add_child(icon_wrap)

	var icon := TextureRect.new()
	icon.texture = HAMMER_ICON
	icon.custom_minimum_size = Vector2(34, 34)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_child(icon)

	# --- Center: Name + inline meta tags (slot/badge/exclusivity) + 1-line highlighted headline ---
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_theme_constant_override("separation", 6)
	main_row.add_child(info)

	var meta_row := HBoxContainer.new()
	meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_theme_constant_override("separation", 12)
	info.add_child(meta_row)

	var name_lbl := CrystalStyle.make_etched_label(spec.display_name, 22, TEXT_PRIMARY, 800, false, 1)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_child(name_lbl)

	var meta_text := "%s · %s" % [spec.slot_code, spec.badge]
	var meta_lbl := CrystalStyle.make_etched_label(meta_text, 13, ACCENT_RIM.lerp(TEXT_MUTED, 0.25), 700)
	meta_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_child(meta_lbl)

	var excl_lbl := CrystalStyle.make_etched_label(
		("互斥 %s %s" % [partner.slot_code, partner.display_name]) if has_excl else "自由混搭",
		12,
		EXCL_TEXT if has_excl else COMPAT_ACCENT.lerp(TEXT_PRIMARY, 0.35),
		700 if has_excl else 600
	)
	excl_lbl.name = "ExclusivityTag"
	excl_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	excl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_child(excl_lbl)

	var headline := PickerMechanicPanel.make_rich_label(15, TEXT_BODY)
	headline.name = "Headline"
	headline.text = MechanicGlossary.hammer_headline_bbcode(spec)
	info.add_child(headline)

	# --- Right lightweight keycap ---
	var key_lbl := CrystalStyle.make_keycap("%d" % (index + 1), ACCENT_RIM, 13)
	key_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	main_row.add_child(key_lbl)

	if is_instance_valid(slab) and slab.get_parent() == btn:
		btn.move_child(main_row, 0)
		slab.show_behind_parent = true

	return btn


func _on_row_mouse_entered(index: int) -> void:
	if _resolved or index < 0 or index >= _hammer_offers.size():
		return
	_hovered_index = index
	_keyboard_nav_armed = false
	_show_inspect(index, InspectSource.HOVER)
	if index < _card_buttons.size() and is_instance_valid(_card_buttons[index]) and not _card_buttons[index].disabled:
		_card_buttons[index].grab_focus()


func _on_row_mouse_exited(index: int) -> void:
	if _hovered_index == index:
		_hovered_index = -1
	if _inspect_source == InspectSource.HOVER and _inspect_index == index:
		if index < _card_buttons.size() and is_instance_valid(_card_buttons[index]) and _card_buttons[index].has_focus():
			_card_buttons[index].release_focus()
		_clear_inspect()


func _on_footer_focus_entered() -> void:
	if _resolved:
		return
	_clear_inspect()


func _on_row_focus_entered(index: int) -> void:
	if not _keyboard_nav_armed or _resolved:
		return
	if index < 0 or index >= _hammer_offers.size():
		return
	_show_inspect(index, InspectSource.KEYBOARD)


func _show_inspect(index: int, source: InspectSource) -> void:
	if index < 0 or index >= _hammer_offers.size():
		_clear_inspect()
		return
	_inspect_source = source
	_inspect_index = index
	_sync_row_visuals()
	if is_instance_valid(_mechanic_panel):
		_reflow_layout()
		_mechanic_panel.show_payload(MechanicGlossary.build_hammer_payload(_hammer_offers[index]))
		_sync_mechanic_panel_bounds.call_deferred(_mechanic_panel, STAGE_TOP, _box)


func _clear_inspect(immediate := false) -> void:
	_inspect_source = InspectSource.NONE
	_inspect_index = -1
	_sync_row_visuals()
	if is_instance_valid(_mechanic_panel):
		_mechanic_panel.hide_panel(immediate)


func _sync_row_visuals() -> void:
	for i in _slabs.size():
		var slab := _slabs[i]
		if not is_instance_valid(slab):
			continue
		var boost := 0.48 if (_inspect_source != InspectSource.NONE and i == _inspect_index) else 0.0
		CrystalStyle.update_slab_state(slab, boost)


func _step_keyboard_focus(delta: int) -> void:
	if _card_buttons.is_empty():
		return
	_keyboard_nav_armed = true
	var target := 0
	if _inspect_index >= 0 and _inspect_index < _card_buttons.size():
		target = posmod(_inspect_index + delta, _card_buttons.size())
	else:
		target = 0 if delta > 0 else _card_buttons.size() - 1
	_card_buttons[target].grab_focus()
	_show_inspect(target, InspectSource.KEYBOARD)


func _animate_cards() -> void:
	if _motion != null:
		_motion.play_stagger(_card_buttons, CrystalModalMotion.STAGGER_STEP, 0.20, 0.03)
		return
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
