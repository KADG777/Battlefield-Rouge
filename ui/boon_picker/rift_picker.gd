class_name RiftPicker
extends RewardPicker
## Hades-style 3-row horizontal Crystal UI for Subconscious Rift contracts
## with on-demand right-side mechanic glossary and curse/blessing breakdown.

signal chosen(offer: Dictionary)
signal reroll_requested

enum InspectSource { NONE, HOVER, KEYBOARD }

const RIFT_ICON: Texture2D = preload("res://assets/ui/boons/rift.svg")
const RIFT_ACCENT := CrystalStyle.RIFT_CORE
const RIFT_RIM := CrystalStyle.RIFT_RIM
const TEXT_PRIMARY := CrystalStyle.TEXT_PRIMARY
const TEXT_BODY := Color("d6d3cb")
const TEXT_MUTED := CrystalStyle.TEXT_SECONDARY

const FRAME_H := 688.0
const STAGE_TOP := 118.0
const STAGE_H := 448.0
const FOOTER_TOP := 602.0

var _offers: Array[Dictionary] = []
var _rerolls_left := 0
var _resolved := false
var _previous_mouse_mode := Input.MOUSE_MODE_CAPTURED
var _title_text := "潜意识裂隙  //  混沌契约"
var _subtitle_text := "先承临时诅咒，清场归零后蜕变为永久赐福   ·   悬停或方向键查看契约拆解"

var _backdrop: ColorRect
var _box: Control
var _header_box: VBoxContainer
var _title_label: Label
var _subtitle_label: Label
var _cards_row: VBoxContainer
var _footer_panel: PanelContainer
var _mechanic_panel: PickerMechanicPanel
var _reroll_button: Button
var _card_buttons: Array[Button] = []
var _slabs: Array[ColorRect] = []
var _tweens: Array[Tween] = []

var _inspect_source: InspectSource = InspectSource.NONE
var _inspect_index: int = -1
var _hovered_index: int = -1
var _keyboard_nav_armed := false
var _close_finished := false
var _motion: CrystalModalMotion


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_shell()
	_bind_viewport_reflow(_reflow_layout)
	_reflow_layout()
	if _motion != null:
		_motion.play_open()
	if not _offers.is_empty():
		_render_offers()


func setup(offers: Array[Dictionary], rerolls_remaining := 0, title := "") -> void:
	_offers.clear()
	for entry in offers:
		_offers.append(entry.duplicate(true))
	_rerolls_left = maxi(0, rerolls_remaining)
	if not title.is_empty():
		_title_text = title
	_resolved = false
	_previous_mouse_mode = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_node_ready():
		_render_offers()


func update_offers(offers: Array[Dictionary], rerolls_remaining: int) -> void:
	_offers.clear()
	for entry in offers:
		_offers.append(entry.duplicate(true))
	_rerolls_left = maxi(0, rerolls_remaining)
	if is_node_ready():
		_render_offers()


func offers_snapshot() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for entry in _offers:
		copy.append(entry.duplicate(true))
	return copy


func is_mechanic_panel_visible() -> bool:
	return is_instance_valid(_mechanic_panel) and _mechanic_panel.is_showing()


func mechanic_panel() -> PickerMechanicPanel:
	return _mechanic_panel


func inspect_row(index: int, via_keyboard := false) -> void:
	if index < 0 or index >= _offers.size():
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
	if _resolved or index < 0 or index >= _offers.size():
		return false
	_resolved = true
	var picked := _offers[index].duplicate(true)
	close(false, func(): chosen.emit(picked))
	return true


func close(immediate := false, after_close: Callable = Callable()) -> void:
	if _close_finished or (_resolved and not immediate and _motion != null and _motion.is_closing()):
		return
	_resolved = true
	var finish := func() -> void:
		if _close_finished:
			return
		_close_finished = true
		for tw in _tweens:
			if tw.is_valid():
				tw.kill()
		_tweens.clear()
		if get_tree() != null:
			get_tree().paused = false
		Input.mouse_mode = _previous_mouse_mode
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
		get_tree().paused = false
		Input.mouse_mode = _previous_mouse_mode


func _request_reroll() -> void:
	if _resolved or _rerolls_left <= 0:
		return
	reroll_requested.emit()


func _focusable_controls() -> Array[Control]:
	var out: Array[Control] = []
	for btn in _card_buttons:
		if is_instance_valid(btn) and btn.visible and not btn.disabled:
			out.append(btn)
	if is_instance_valid(_reroll_button) and _reroll_button.visible and not _reroll_button.disabled:
		out.append(_reroll_button)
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
	elif kc == KEY_R or pk == KEY_R:
		if _rerolls_left > 0:
			_request_reroll()
			get_viewport().set_input_as_handled()


func _build_shell() -> void:
	CrystalStyle.ensure_back_buffer_copy(self, 0)

	_backdrop = ColorRect.new()
	_backdrop.name = "RiftBackdrop"
	_backdrop.color = CrystalStyle.MODAL_SCRIM
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	CrystalStyle.apply_theme(_backdrop)
	add_child(_backdrop)

	var center := Control.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	CrystalStyle.apply_theme(center)
	add_child(center)

	_box = Control.new()
	_box.name = "Box"
	_box.custom_minimum_size = Vector2(PICKER_MAIN_W, FRAME_H)
	center.add_child(_box)
	_motion = CrystalModalMotion.create(self, _backdrop, _box, {"slide_target": center})

	# --- HEADER ---
	_header_box = VBoxContainer.new()
	_header_box.name = "Header"
	_header_box.position = Vector2(0.0, 0.0)
	_header_box.size = Vector2(PICKER_MAIN_W, 108.0)
	_header_box.add_theme_constant_override("separation", 6)
	_box.add_child(_header_box)
	var header := _header_box

	var eyebrow_row := HBoxContainer.new()
	eyebrow_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(eyebrow_row)
	eyebrow_row.add_child(CrystalStyle.make_eyebrow("SUBCONSCIOUS RIFT   //   混沌契约", RIFT_ACCENT, 12))

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	title_row.add_theme_constant_override("separation", 14)
	header.add_child(title_row)

	var sigil_well := PanelContainer.new()
	sigil_well.custom_minimum_size = Vector2(44, 44)
	sigil_well.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sigil_well.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(RIFT_ACCENT, 7, 7, 2))
	title_row.add_child(sigil_well)

	var sigil := TextureRect.new()
	sigil.texture = RIFT_ICON
	sigil.custom_minimum_size = Vector2(28, 28)
	sigil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sigil.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sigil.modulate = RIFT_RIM
	sigil_well.add_child(sigil)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	title_row.add_child(title_col)

	_title_label = CrystalStyle.make_etched_label(_title_text, 28, TEXT_PRIMARY, 800, false, 2)
	title_col.add_child(_title_label)
	_subtitle_label = CrystalStyle.make_etched_label(_subtitle_text, 13, TEXT_MUTED, 500)
	title_col.add_child(_subtitle_label)

	# --- CENTER COLUMN: 3 HORIZONTAL RIFT ROWS ---
	_cards_row = VBoxContainer.new()
	_cards_row.name = "RiftCardsRow"
	_cards_row.position = Vector2(0.0, STAGE_TOP)
	_cards_row.size = Vector2(PICKER_MAIN_W, STAGE_H)
	_cards_row.add_theme_constant_override("separation", 14)
	_box.add_child(_cards_row)

	# --- RIGHT FLOATING PANEL: ON-DEMAND MECHANIC GLOSSARY (hidden on open) ---
	_mechanic_panel = PickerMechanicPanel.new()
	_position_mechanic_panel(_mechanic_panel, STAGE_TOP, _box)
	_box.add_child(_mechanic_panel)

	# --- FOOTER (aligned strictly with RiftCardsRow width) ---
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

	footer.add_child(CrystalStyle.make_keycap("1-3", RIFT_RIM, 12))

	var hint := CrystalStyle.make_etched_label("按 1 / 2 / 3 签下裂隙契约  ·  R 重抽  ·  商店 / 静息室 / 裂隙室不消耗倒计时", 13, TEXT_MUTED, 500)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hint.clip_text = true
	footer.add_child(hint)

	_reroll_button = Button.new()
	_reroll_button.name = "RerollButton"
	_reroll_button.custom_minimum_size = Vector2(228, 42)
	_reroll_button.pressed.connect(_request_reroll)
	_reroll_button.focus_entered.connect(_on_footer_focus_entered)
	CrystalStyle.style_button(_reroll_button, false, CrystalStyle.MUTED_BRONZE, 14)
	footer.add_child(_reroll_button)
	_reflow_layout()


func _reflow_layout() -> void:
	var layout := _apply_picker_box_layout(_box, FRAME_H)
	var main_w := float(layout["main_w"])
	if is_instance_valid(_header_box):
		_header_box.position = Vector2(0.0, 0.0)
		_header_box.size = Vector2(main_w, 108.0)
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


func _render_offers() -> void:
	if is_instance_valid(_title_label):
		_title_label.text = _title_text
	if is_instance_valid(_subtitle_label):
		_subtitle_label.text = _subtitle_text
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

	for i in _offers.size():
		var row := _build_rift_row(i, _offers[i])
		_cards_row.add_child(row)
		_card_buttons.append(row)
		_buttons.append(row)
	_reflow_layout()

	if is_instance_valid(_reroll_button):
		_reroll_button.text = "重抽裂隙契约 [R] · 剩 %d 次" % _rerolls_left
		_reroll_button.disabled = _rerolls_left <= 0

	_animate_cards.call_deferred()


func _build_rift_row(index: int, offer: Dictionary) -> Button:
	var c_id := String(offer.get("curse_id", ""))
	var b_id := String(offer.get("blessing_id", ""))
	var rooms := maxi(1, int(offer.get("rooms_left", 2)))
	var tier := int(offer.get("tier", RiftManager.TIER_COMMON))
	var c_spec := RiftManager.curse_spec(c_id)
	var b_spec := RiftManager.blessing_spec(b_id)
	var raw_tier_col := RiftManager.tier_color(tier)
	var tier_col := raw_tier_col.lerp(RIFT_ACCENT, 0.32)
	var tier_rim := raw_tier_col.lerp(TEXT_PRIMARY, 0.28)
	var tier_txt := RiftManager.tier_name(tier)

	var btn := Button.new()
	btn.name = "RiftCard_%d" % index
	btn.flat = true
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		btn.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	btn.custom_minimum_size = Vector2(_layout_main_w, 128)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(func() -> void: choose_index(index))

	var slab := CrystalStyle.attach_crystal_card(btn, tier_col, {
		"cuts": Vector4(10.0, 3.0, 10.0, 3.0),
		"bevel_width": 4.0,
		"shadow_pad": 10.0,
		"crack_seed": 5.3 + float(index) * 1.9,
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

	# --- Left recessed Rift crystal groove ---
	var icon_wrap := PanelContainer.new()
	icon_wrap.custom_minimum_size = Vector2(56, 56)
	icon_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(tier_col, 9, 9, 2))
	main_row.add_child(icon_wrap)

	var icon := TextureRect.new()
	icon.texture = RIFT_ICON
	icon.custom_minimum_size = Vector2(34, 34)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = tier_rim
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_child(icon)

	# --- Center: Dual contract title + compact meta tags + 1-line highlighted trade-off ---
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

	var c_name := String(c_spec.get("name", c_id))
	var b_name := String(b_spec.get("name", b_id))
	var title_lbl := CrystalStyle.make_etched_label("%s  →  %s" % [c_name, b_name], 21, TEXT_PRIMARY, 800, false, 1)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_child(title_lbl)

	var meta_lbl := CrystalStyle.make_etched_label(
		"潜意识裂隙 · 失控 %d 场 · %s" % [rooms, tier_txt],
		13,
		tier_rim.lerp(TEXT_MUTED, 0.25),
		700
	)
	meta_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_child(meta_lbl)

	var headline := PickerMechanicPanel.make_rich_label(15, TEXT_BODY)
	headline.name = "Headline"
	headline.text = MechanicGlossary.rift_headline_bbcode(offer)
	info.add_child(headline)

	# --- Right lightweight keycap ---
	var key_lbl := CrystalStyle.make_keycap("%d" % (index + 1), tier_rim, 13)
	key_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	main_row.add_child(key_lbl)

	if is_instance_valid(slab) and slab.get_parent() == btn:
		btn.move_child(main_row, 0)
		slab.show_behind_parent = true

	return btn


func _on_row_mouse_entered(index: int) -> void:
	if _resolved or index < 0 or index >= _offers.size():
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
	if index < 0 or index >= _offers.size():
		return
	_show_inspect(index, InspectSource.KEYBOARD)


func _show_inspect(index: int, source: InspectSource) -> void:
	if index < 0 or index >= _offers.size():
		_clear_inspect()
		return
	_inspect_source = source
	_inspect_index = index
	_sync_row_visuals()
	if is_instance_valid(_mechanic_panel):
		_reflow_layout()
		_mechanic_panel.show_payload(MechanicGlossary.build_rift_payload(_offers[index]))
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
