class_name BoonPicker
extends RewardPicker
## Hades-style 3-row horizontal Crystal boon picker with on-demand right-side mechanic glossary.
## The zone owns offer RNG and reroll currency.

signal chosen(boon: BoonData)
signal reroll_requested
signal skipped
signal renounced(reward: Dictionary)

enum InspectSource { NONE, HOVER, KEYBOARD }

class SelectionAudio extends AudioStreamPlayer:
	func _exit_tree() -> void:
		stop()
		stream = null

const TEXT := CrystalStyle.TEXT_PRIMARY
const MUTED := CrystalStyle.TEXT_SECONDARY
const DESC_TEXT := Color("d6d3cb")
const REPLACE_TEXT := Color("ebb2b4")
const IDLE_HINT := "悬停或按方向键查看机制词条   ·   点击或按 1 / 2 / 3 直接装配"
const PRIDE_IDLE_HINT := "皇冠中立律令不占用四心魔核心主动槽   ·   悬停查看细则"
const PRIDE_QUOTES: Array[String] = [
	"「节奏本身就是力量。选一条能让你走得更稳、更快的律令吧。」",
	"「你的直觉已经很敏锐了——把多余的滞涩省下来，会更从容。」",
	"「不必硬扛每一次消耗，精准的步调总能带你走得更远。」",
	"「每一次收束动作，都是为了把精力留给真正重要的瞬间。」",
]

const FRAME_H := 696.0
const STAGE_TOP_BASE := 116.0
const STAGE_TOP_PRIDE := 152.0
const STAGE_H := 448.0
const FOOTER_TOP := 592.0

var manager: BoonManager
var _selected := false
var _pending: BoonData
var _charges := 0
var _tweens: Array[Tween] = []
var _slabs: Array[ColorRect] = []
var _confirmation: PanelContainer
var _confirm_text: Label
var _reroll: Button
var _continue: Button
var _renunciation_override: Dictionary = {}
var _notice: Label
var _eyebrow: Label
var _title: Label
var _pride_quote: Label
var _mechanic: Label
var _owned: Label
var _choices: VBoxContainer
var _mechanic_panel: PickerMechanicPanel
var _box: Control
var _header_box: VBoxContainer
var _footer_box: VBoxContainer
var _action_bar: PanelContainer
var _audio: AudioStreamPlayer
var _previous_pause := false
var _previous_mouse := Input.MOUSE_MODE_VISIBLE
var _completed := false
var _built := false

var _inspect_source: InspectSource = InspectSource.NONE
var _inspect_index: int = -1
var _hovered_index: int = -1
var _keyboard_nav_armed := false
var _motion: CrystalModalMotion
var _confirm_motion: CrystalModalMotion


func prebuild_ui() -> void:
	if _built:
		return
	_built = true
	_build()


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


func setup(boons: Array[BoonData], owner_manager: BoonManager, title: String = "选择心魔的馈赠", charges: int = 0, renunciation_offer: Dictionary = {}) -> void:
	manager = owner_manager
	_renunciation_override = renunciation_offer.duplicate(true)
	_title.text = title
	update_offer(boons, charges)


func _active_renunciation() -> Dictionary:
	if not _renunciation_override.is_empty():
		return _renunciation_override
	if manager != null and manager.has_method("mirror_renunciation_reward"):
		return manager.mirror_renunciation_reward()
	return {}


func _apply_renunciation_button_style(active_renounce: bool) -> void:
	if not is_instance_valid(_continue):
		return
	if not active_renounce:
		_continue.custom_minimum_size = Vector2(176, 44)
		CrystalStyle.style_button(_continue, false, CrystalStyle.COLD_SLATE_RIM, 14)
		return
	_continue.custom_minimum_size = Vector2(308, 44)
	CrystalStyle.style_button(_continue, true, CrystalStyle.RIFT_CORE, 14)
	_continue.add_theme_color_override("font_color", CrystalStyle.RIFT_RIM.lerp(TEXT, 0.45))


func update_offer(boons: Array[BoonData], charges: int) -> void:
	if _selected or _pending != null:
		return
	_offered.assign(boons)
	_charges = maxi(0, charges)
	for tween in _tweens:
		if tween.is_valid():
			tween.kill()
	_tweens.clear()
	_buttons.clear()
	_slabs.clear()
	_clear_inspect(true)
	_hovered_index = -1
	_keyboard_nav_armed = false
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	for i in _offered.size():
		var button := _make_row(_offered[i], i)
		_choices.add_child(button)
		_buttons.append(button)
	var all_replace := _all_replacements()
	var renounce := _active_renunciation()
	var can_renounce := not _offered.is_empty() and not renounce.is_empty() and int(renounce.get("rank", 0)) > 0
	_reroll.text = "重抽 [R]  /  剩余 %d 次" % _charges
	_reroll.disabled = _charges <= 0 or _offered.is_empty()
	_continue.visible = _offered.is_empty() or all_replace or can_renounce
	_apply_renunciation_button_style(can_renounce)
	if can_renounce:
		var hp_add := int(renounce.get("max_health_add", 0))
		var dust_add := int(renounce.get("mind_dust", 0))
		_continue.text = "断舍离 [X] · +%d 生命 / +%d 思绪尘" % [hp_add, dust_add]
		_continue.tooltip_text = "R6-B 圣镜裂隙面：放弃本次赐福，永久 +%d 最大生命并获得 +%d 思绪尘" % [hp_add, dust_add]
	else:
		_continue.text = "继续前进" if _offered.is_empty() else "放弃这次馈赠"
		_continue.tooltip_text = ""
	if _offered.is_empty():
		_notice.text = "当前没有可选赐福"
	elif can_renounce:
		_notice.text = "按 1 / 2 / 3 选择  ·  R 重抽  ·  X 断舍离"
	elif all_replace:
		_notice.text = "三张都会替换现有赐福  ·  可以放弃  ·  R 重抽"
	else:
		_notice.text = "按 1 / 2 / 3 选择  ·  R 重抽"
	_refresh_owned()
	_refresh_pride_header()
	_sync_stage_offsets()
	_reset_help()
	_animate_cards.call_deferred()


func is_mechanic_panel_visible() -> bool:
	return is_instance_valid(_mechanic_panel) and _mechanic_panel.is_showing()


func mechanic_panel() -> PickerMechanicPanel:
	return _mechanic_panel


func inspect_row(index: int, via_keyboard := false) -> void:
	if index < 0 or index >= _offered.size():
		_clear_inspect()
		return
	if via_keyboard:
		_keyboard_nav_armed = true
		if index < _buttons.size() and is_instance_valid(_buttons[index]):
			_buttons[index].grab_focus()
		_show_inspect(index, InspectSource.KEYBOARD)
	else:
		_hovered_index = index
		_keyboard_nav_armed = false
		_show_inspect(index, InspectSource.HOVER)


func _is_pride_offer() -> bool:
	if _offered.is_empty():
		return false
	for card in _offered:
		if card == null or card.sin != BoonData.Sin.PRIDE:
			return false
	return true


func _refresh_pride_header() -> void:
	var is_pride := _is_pride_offer()
	if is_instance_valid(_eyebrow):
		var accent := CrystalStyle.PRIDE_CORE if is_pride else CrystalStyle.MUTED_BRONZE
		_eyebrow.text = "CROWN EDICT   //   皇冠中立律令" if is_pride else "MIND FREAK   //   心魔馈赠"
		_eyebrow.add_theme_color_override("font_color", accent.lerp(TEXT, 0.42))
		_eyebrow.add_theme_stylebox_override("normal", CrystalStyle.make_recessed_stylebox(accent, 11, 4, 2))
	if is_instance_valid(_pride_quote):
		_pride_quote.visible = is_pride
		if is_pride:
			var seed_idx := absi(_offered[0].id.hash()) % PRIDE_QUOTES.size()
			_pride_quote.text = PRIDE_QUOTES[seed_idx]


func _stage_top() -> float:
	return STAGE_TOP_PRIDE if (is_instance_valid(_pride_quote) and _pride_quote.visible) else STAGE_TOP_BASE


func _sync_stage_offsets() -> void:
	_reflow_layout()


func _reflow_layout() -> void:
	var layout := _apply_picker_box_layout(_box, FRAME_H)
	var main_w := float(layout["main_w"])
	var top := _stage_top()
	if is_instance_valid(_header_box):
		_header_box.position = Vector2(0.0, 0.0)
		_header_box.size = Vector2(main_w, 112.0)
	if is_instance_valid(_choices):
		_choices.position = Vector2(0.0, top)
		_choices.size = Vector2(main_w, STAGE_H)
	for btn in _buttons:
		if is_instance_valid(btn):
			btn.custom_minimum_size = Vector2(main_w, 128)
	if is_instance_valid(_footer_box):
		_footer_box.position = Vector2(0.0, FOOTER_TOP)
		_footer_box.size = Vector2(main_w, 98.0)
	if is_instance_valid(_action_bar):
		_action_bar.custom_minimum_size = Vector2(main_w, 0.0)
		_action_bar.size.x = main_w
	_position_mechanic_panel(_mechanic_panel, top, _box)


func _build() -> void:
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

	# --- HEADER ---
	_header_box = VBoxContainer.new()
	_header_box.name = "Header"
	_header_box.position = Vector2(0.0, 0.0)
	_header_box.size = Vector2(PICKER_MAIN_W, 112.0)
	_header_box.add_theme_constant_override("separation", 6)
	_box.add_child(_header_box)

	var eyebrow_row := HBoxContainer.new()
	eyebrow_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_box.add_child(eyebrow_row)
	_eyebrow = CrystalStyle.make_eyebrow("MIND FREAK   //   心魔馈赠", CrystalStyle.MUTED_BRONZE, 12)
	eyebrow_row.add_child(_eyebrow)

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	title_row.add_theme_constant_override("separation", 18)
	_header_box.add_child(title_row)

	_title = CrystalStyle.make_etched_label("选择心魔的馈赠", 34, TEXT, 800, false, 2)
	title_row.add_child(_title)

	_mechanic = CrystalStyle.make_etched_label(IDLE_HINT, 13, MUTED, 500)
	_mechanic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mechanic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mechanic.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_row.add_child(_mechanic)

	_pride_quote = CrystalStyle.make_etched_label("", 15, CrystalStyle.PRIDE_RIM, 600, false, 1)
	_pride_quote.name = "PrideQuote"
	_pride_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pride_quote.add_theme_stylebox_override(
		"normal",
		CrystalStyle.make_recessed_stylebox(CrystalStyle.PRIDE_CORE, 14, 6, 2)
	)
	_pride_quote.hide()
	_header_box.add_child(_pride_quote)

	# --- CENTER COLUMN: 3 HORIZONTAL CRYSTAL ROWS (keeps exact path Center/Box/Choices) ---
	_choices = VBoxContainer.new()
	_choices.name = "Choices"
	_choices.position = Vector2(0.0, STAGE_TOP_BASE)
	_choices.size = Vector2(PICKER_MAIN_W, STAGE_H)
	_choices.add_theme_constant_override("separation", 14)
	_box.add_child(_choices)

	# --- RIGHT FLOATING PANEL: ON-DEMAND MECHANIC GLOSSARY (hidden on open) ---
	_mechanic_panel = PickerMechanicPanel.new()
	_position_mechanic_panel(_mechanic_panel, STAGE_TOP_BASE, _box)
	_box.add_child(_mechanic_panel)

	# --- FOOTER (aligned strictly with Choices width) ---
	_footer_box = VBoxContainer.new()
	_footer_box.name = "Footer"
	_footer_box.position = Vector2(0.0, FOOTER_TOP)
	_footer_box.size = Vector2(PICKER_MAIN_W, 98.0)
	_footer_box.add_theme_constant_override("separation", 10)
	_box.add_child(_footer_box)

	_owned = CrystalStyle.make_etched_label("", 13, MUTED, 600, true, 1)
	_owned.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_owned.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_footer_box.add_child(_owned)

	_action_bar = PanelContainer.new()
	_action_bar.name = "ActionBar"
	_action_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action_bar.custom_minimum_size = Vector2(PICKER_MAIN_W, 0.0)
	var footer_panel := _action_bar
	CrystalStyle.attach_crystal_groove(footer_panel, {
		"cuts": Vector4(6.0, 2.0, 6.0, 2.0),
		"wall_width": 2.4,
		"lip_accent": CrystalStyle.COLD_SLATE_RIM,
		"pad_x": 16.0,
		"pad_y": 8.0,
	})
	_footer_box.add_child(footer_panel)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_BEGIN
	footer.add_theme_constant_override("separation", 12)
	footer_panel.add_child(footer)

	var key_badge := CrystalStyle.make_keycap("1-3", CrystalStyle.COLD_SLATE_RIM, 12)
	footer.add_child(key_badge)

	_notice = CrystalStyle.make_etched_label("按 1 / 2 / 3 选择  ·  R 重抽", 13, TEXT, 500)
	_notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_notice.clip_text = true
	footer.add_child(_notice)

	_reroll = Button.new()
	_reroll.name = "Reroll"
	_reroll.custom_minimum_size = Vector2(196, 44)
	CrystalStyle.style_button(_reroll, false, CrystalStyle.MUTED_BRONZE, 14)
	_reroll.pressed.connect(_request_reroll)
	_reroll.focus_entered.connect(_on_footer_focus_entered)
	footer.add_child(_reroll)

	_continue = Button.new()
	_continue.name = "Continue"
	_continue.text = "继续前进"
	_continue.custom_minimum_size = Vector2(176, 44)
	CrystalStyle.style_button(_continue, false, CrystalStyle.COLD_SLATE_RIM, 14)
	_continue.pressed.connect(_skip_empty)
	_continue.focus_entered.connect(_on_footer_focus_entered)
	_continue.hide()
	footer.add_child(_continue)

	_build_confirmation()
	_audio = SelectionAudio.new()
	_audio.stream = ProceduralAudio.generate("hit_tink")
	_audio.volume_db = -8.0
	add_child(_audio)
	_reflow_layout()


func _make_row(data: BoonData, index: int) -> Button:
	var replaced := _replaced(data)
	var accent := BoonPresentation.crystal_accent(data)
	var rim := BoonPresentation.crystal_rim(data)
	var border_accent := CrystalStyle.WARNING_CRIMSON if replaced != null else accent

	var button := Button.new()
	button.name = "Choice%d" % (index + 1)
	button.flat = true
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.custom_minimum_size = Vector2(_layout_main_w, 128)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(_choose.bind(data))

	var slab := CrystalStyle.attach_crystal_card(button, border_accent, {
		"cuts": Vector4(10.0, 3.0, 10.0, 3.0),
		"bevel_width": 4.0,
		"shadow_pad": 10.0,
		"crack_seed": 2.4 + float(index) * 3.1,
		"accent_inlay_width": 3.0,
		"inner_groove_alpha": 0.28,
		"pad_x": 18.0,
		"pad_y": 14.0,
	})
	_slabs.append(slab)

	button.mouse_entered.connect(_on_row_mouse_entered.bind(index))
	button.mouse_exited.connect(_on_row_mouse_exited.bind(index))
	button.focus_entered.connect(_on_row_focus_entered.bind(index))

	# Child 0 is VBoxContainer so tests inspecting button.get_children()[0].get_children().back()
	# reliably read the replacement label when occupied.
	var content := VBoxContainer.new()
	content.name = "RowContent"
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 18
	content.offset_top = 14
	content.offset_right = -18
	content.offset_bottom = -14
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 6)
	button.add_child(content)

	var main_row := HBoxContainer.new()
	main_row.name = "MainRow"
	main_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_row.alignment = BoxContainer.ALIGNMENT_CENTER
	main_row.add_theme_constant_override("separation", 16)
	content.add_child(main_row)

	# --- Left crystal groove emblem ---
	var icon_frame := PanelContainer.new()
	icon_frame.name = "IconGroove"
	icon_frame.custom_minimum_size = Vector2(56, 56)
	icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_frame.add_theme_stylebox_override(
		"panel",
		CrystalStyle.make_recessed_stylebox(accent, 9, 9, 2)
	)
	main_row.add_child(icon_frame)

	var icon := TextureRect.new()
	icon.texture = BoonPresentation.icon(data)
	icon.custom_minimum_size = Vector2(36, 36)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_frame.add_child(icon)

	# --- Center: Title + inline meta tags + 1-line highlighted headline ---
	var info := VBoxContainer.new()
	info.name = "Info"
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_theme_constant_override("separation", 5)
	main_row.add_child(info)

	var meta_row := HBoxContainer.new()
	meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_theme_constant_override("separation", 12)
	info.add_child(meta_row)

	var title_lbl := CrystalStyle.make_etched_label(data.name, 22, TEXT, 800, false, 1)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_child(title_lbl)

	var is_resonance := BoonOffers.is_resonance_offer(data)
	var meta_parts := PackedStringArray([
		BoonPresentation.identity(data),
		BoonPresentation.SLOT_NAMES[data.slot],
		BoonPresentation.RARITIES[data.rarity],
	])
	if is_resonance and manager != null:
		var cur_lv := manager.get_boon_level(data.id)
		meta_parts.append("共振强化 Lv.%d → Lv.%d" % [cur_lv, mini(cur_lv + 1, BoonManager.POM_MAX_LEVEL)])
	var meta_lbl := CrystalStyle.make_etched_label(" · ".join(meta_parts), 13, rim.lerp(MUTED, 0.28), 700)
	meta_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_child(meta_lbl)

	var headline := PickerMechanicPanel.make_rich_label(15, DESC_TEXT)
	headline.name = "Headline"
	headline.text = MechanicGlossary.boon_headline_bbcode(data)
	info.add_child(headline)

	# --- Right lightweight keycap ---
	var key_lbl := CrystalStyle.make_keycap("%d" % (index + 1), rim, 13)
	key_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	main_row.add_child(key_lbl)

	# Last child of RowContent: compact inline replacement line (hidden on normal cards)
	var replace_lbl := CrystalStyle.make_etched_label(
		("◆ 将替换现有核心：%s" % replaced.name) if replaced != null else "",
		12,
		REPLACE_TEXT,
		700
	)
	replace_lbl.name = "ReplaceNote"
	replace_lbl.visible = replaced != null
	replace_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(replace_lbl)

	# Keep slab behind RowContent so content stays child 0.
	if is_instance_valid(slab) and slab.get_parent() == button:
		button.move_child(content, 0)
		slab.show_behind_parent = true

	return button


func _on_row_mouse_entered(index: int) -> void:
	if _selected or _pending != null or index < 0 or index >= _offered.size():
		return
	_hovered_index = index
	_keyboard_nav_armed = false
	_show_inspect(index, InspectSource.HOVER)
	if index < _buttons.size() and is_instance_valid(_buttons[index]) and not _buttons[index].disabled:
		_buttons[index].grab_focus()


func _on_row_mouse_exited(index: int) -> void:
	if _hovered_index == index:
		_hovered_index = -1
	if _inspect_source == InspectSource.HOVER and _inspect_index == index:
		if index < _buttons.size() and is_instance_valid(_buttons[index]) and _buttons[index].has_focus():
			_buttons[index].release_focus()
		_clear_inspect()


func _on_footer_focus_entered() -> void:
	if _selected or _pending != null:
		return
	_clear_inspect()


func _on_row_focus_entered(index: int) -> void:
	# Guard against initial grab_focus() on picker open: only pop up when user actively navigates.
	if not _keyboard_nav_armed or _selected or _pending != null:
		return
	if index < 0 or index >= _offered.size():
		return
	_show_inspect(index, InspectSource.KEYBOARD)


func _show_inspect(index: int, source: InspectSource) -> void:
	if index < 0 or index >= _offered.size():
		_clear_inspect()
		return
	_inspect_source = source
	_inspect_index = index
	_sync_row_visuals()
	var data := _offered[index]
	_hover_help(data)
	if is_instance_valid(_mechanic_panel):
		_reflow_layout()
		_mechanic_panel.show_payload(MechanicGlossary.build_boon_payload(data, _replaced(data)))
		_sync_mechanic_panel_bounds.call_deferred(_mechanic_panel, _stage_top(), _box)


func _clear_inspect(immediate := false) -> void:
	_inspect_source = InspectSource.NONE
	_inspect_index = -1
	_sync_row_visuals()
	_reset_help()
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
	if _buttons.is_empty():
		return
	_keyboard_nav_armed = true
	var target := 0
	if _inspect_index >= 0 and _inspect_index < _buttons.size():
		target = posmod(_inspect_index + delta, _buttons.size())
	else:
		target = 0 if delta > 0 else _buttons.size() - 1
	_buttons[target].grab_focus()
	_show_inspect(target, InspectSource.KEYBOARD)


func _animate_cards() -> void:
	if _motion != null:
		_motion.play_stagger(_buttons, CrystalModalMotion.STAGGER_STEP, 0.22, 0.04)
	else:
		for i in _buttons.size():
			var button := _buttons[i]
			button.pivot_offset = button.size * 0.5
			button.scale = Vector2(0.96, 0.96)
			button.modulate.a = 0.0
			var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			_tweens.append(tween)
			tween.tween_interval(i * 0.06)
			tween.set_parallel(true)
			tween.tween_property(button, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
			tween.tween_property(button, "modulate:a", 1.0, 0.18)
	# Grab focus for accessibility while _keyboard_nav_armed remains false so glossary stays hidden.
	if not _buttons.is_empty():
		_buttons[0].grab_focus()


func _build_confirmation() -> void:
	var overlay := CenterContainer.new()
	overlay.name = "ReplaceOverlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	CrystalStyle.apply_theme(overlay)
	add_child(overlay)

	_confirmation = PanelContainer.new()
	_confirmation.name = "Confirmation"
	_confirmation.custom_minimum_size = Vector2(600, 250)
	CrystalStyle.attach_crystal_slab(_confirmation, {
		"cuts": Vector4(12.0, 4.0, 12.0, 4.0),
		"bevel_width": 5.0,
		"shadow_pad": 18.0,
		"accent": CrystalStyle.WARNING_CRIMSON,
		"use_card_depth": true,
		"accent_inlay_width": 3.0,
		"inner_groove_alpha": 0.40,
		"pad_x": 30.0,
		"pad_y": 24.0,
	})
	overlay.add_child(_confirmation)
	_confirmation.hide()
	_confirm_motion = CrystalModalMotion.create(self, null, _confirmation, {"slide_target": overlay, "play_sfx": false})

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	_confirmation.add_child(box)
	box.add_child(CrystalStyle.make_etched_label("替换现有核心槽位？", 25, REPLACE_TEXT, 800, false, 1))
	box.add_child(CrystalStyle.make_divider(CrystalStyle.WARNING_CRIMSON, 1))
	_confirm_text = CrystalStyle.make_etched_label("", 18, TEXT, 500)
	_confirm_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_text.custom_minimum_size.x = 536
	box.add_child(_confirm_text)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	for accept in [false, true]:
		var button := Button.new()
		button.name = "Confirm" if accept else "Cancel"
		button.text = "确认替换" if accept else "保留原赐福"
		button.custom_minimum_size = Vector2(258, 46)
		CrystalStyle.style_button(
			button,
			accept,
			CrystalStyle.WARNING_CRIMSON if accept else CrystalStyle.COLD_SLATE_RIM,
			17
		)
		button.pressed.connect(confirm_replacement.bind(accept))
		row.add_child(button)


## 卡片悬浮说明：普通卡只讲自己那一系，双重卡把两系的机制都列出来。
func _help_for(data: BoonData) -> String:
	if data.rarity == BoonData.Rarity.DUAL and not data.required_sins.is_empty():
		var parts: PackedStringArray = []
		for sin in data.required_sins:
			parts.append(BoonPresentation.realm_help_inline(sin, 2))
		return "  ／  ".join(parts)
	return BoonPresentation.realm_help_inline(data.sin)


func _hover_help(data: BoonData) -> void:
	if not is_instance_valid(_mechanic):
		return
	_mechanic.text = _help_for(data)
	_mechanic.add_theme_color_override("font_color", BoonPresentation.crystal_rim(data))


func _reset_help() -> void:
	if not is_instance_valid(_mechanic):
		return
	_mechanic.text = PRIDE_IDLE_HINT if _is_pride_offer() else IDLE_HINT
	_mechanic.add_theme_color_override("font_color", MUTED)


func _replaced(data: BoonData) -> BoonData:
	if manager == null or not data.core or BoonOffers.is_resonance_offer(data):
		return null
	var old: BoonData = manager.slots[data.slot].data
	return old if old != null and old.id != data.id else null


## 三张都会替换现有核心卡吗？是的话这一轮其实没有真正的选择。
func _all_replacements() -> bool:
	if _offered.is_empty() or manager == null:
		return false
	for card in _offered:
		if _replaced(card) == null:
			return false
	return true


func _choose(data: BoonData) -> void:
	if _selected or _pending != null or not _offered.has(data) or manager == null:
		return
	if BoonOffers.is_resonance_offer(data):
		var held := manager.get_boon(data.id)
		if held != null and manager.is_boon_upgradeable(held):
			manager.upgrade_boon(data.id, 1)
			_accept(data)
		return
	if not manager.can_equip(data):
		return
	var old := _replaced(data)
	if manager.request_equip(data):
		_accept(data)
	elif old != null:
		_pending = data
		_clear_inspect(true)
		_confirm_text.text = "「%s」将替换「%s」。旧槽位效果会移除；其余特性保留。" % [data.name, old.name]
		_confirmation.show()
		if _confirm_motion != null:
			_confirm_motion.play_open([], {"offset_y": 10.0, "duration": 0.18, "play_sfx": false})
		for button in _buttons:
			button.disabled = true
		for slab in _slabs:
			CrystalStyle.update_slab_state(slab, 0.0, 0.55)
		_reroll.disabled = true
		(_confirmation.find_child("Cancel", true, false) as Button).grab_focus()


func confirm_replacement(accept: bool) -> void:
	if _pending == null or _selected:
		return
	var data := _pending
	_pending = null
	if _confirm_motion != null:
		_confirm_motion.cancel()
	_confirmation.hide()
	var equipped := manager.confirm_replace(accept)
	if accept and equipped:
		_accept(data)
	else:
		for button in _buttons:
			button.disabled = false
		for slab in _slabs:
			CrystalStyle.update_slab_state(slab, 0.0, 0.0)
		_reroll.disabled = _charges <= 0


func _accept(data: BoonData) -> void:
	_selected = true
	for button in _buttons:
		button.disabled = true
	if is_instance_valid(_audio) and _audio.get_parent() == self and manager != null:
		remove_child(_audio)
		manager.add_child(_audio)
		_audio.play()
		_audio.finished.connect(_audio.queue_free)
	if manager != null and is_instance_valid(manager.player):
		manager.feedback(manager.player.global_position + Vector3.UP, BoonPresentation.accent(data), 0.7)
	var finish := func() -> void:
		if _completed:
			return
		_completed = true
		if get_tree() != null:
			get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		chosen.emit(data)
		queue_free()
	if _motion != null:
		_motion.play_close(finish, false, {"play_sfx": false})
	else:
		finish.call()


func _request_reroll() -> void:
	if _selected or _pending != null or _charges <= 0:
		return
	_reroll.disabled = true
	reroll_requested.emit()


func show_reroll_cost() -> void:
	_notice.text = "重抽消耗 −1   ·   余下 %d 次" % _charges
	_audio.play()


## 空池、整轮都会替换现有构筑、或激活 R6-B「断舍离」时可直接跳过。
func _skip_empty() -> void:
	if _selected or _pending != null:
		return
	var renounce := _active_renunciation()
	var can_renounce := not _offered.is_empty() and not renounce.is_empty() and int(renounce.get("rank", 0)) > 0
	if not (_offered.is_empty() or _all_replacements() or can_renounce):
		return
	_selected = true
	if can_renounce and is_instance_valid(_audio) and _audio.get_parent() == self and manager != null:
		remove_child(_audio)
		manager.add_child(_audio)
		_audio.play()
		_audio.finished.connect(_audio.queue_free)
	var renounce_copy := renounce.duplicate(true)
	var finish := func() -> void:
		if _completed:
			return
		_completed = true
		if get_tree() != null:
			get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if can_renounce:
			renounced.emit(renounce_copy)
		else:
			skipped.emit()
		queue_free()
	if _motion != null:
		_motion.play_close(finish, false, {"play_sfx": not can_renounce})
	else:
		finish.call()


func _refresh_owned() -> void:
	var parts: PackedStringArray = []
	if manager != null:
		for slot_index in BoonData.CORE_SLOTS:
			if slot_index >= manager.slots.size():
				continue
			var data: BoonData = manager.slots[slot_index].data
			parts.append(BoonPresentation.SLOT_NAMES[slot_index] + " / " + (data.name if data != null else "未赋能"))
	_owned.text = "    ·    ".join(parts)


func _focusable_controls() -> Array[Control]:
	var out: Array[Control] = []
	for btn in _buttons:
		if is_instance_valid(btn) and btn.visible and not btn.disabled:
			out.append(btn)
	for footer_btn in [_reroll, _continue]:
		if is_instance_valid(footer_btn) and footer_btn.visible and not footer_btn.disabled:
			out.append(footer_btn)
	return out


func _input(event: InputEvent) -> void:
	if _selected or _pending != null:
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
	if _buttons.is_empty():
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
	if _selected:
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key_event := event as InputEventKey
	var pk := key_event.physical_keycode
	var kc := key_event.keycode
	if _pending != null:
		if pk == KEY_ESCAPE or kc == KEY_ESCAPE:
			confirm_replacement(false)
		get_viewport().set_input_as_handled()
		return
	var index: int = pk - KEY_1
	if index < 0 or index >= _offered.size():
		if pk >= KEY_KP_1 and pk <= KEY_KP_3:
			index = pk - KEY_KP_1
		elif kc >= KEY_1 and kc <= KEY_3:
			index = kc - KEY_1
	if index >= 0 and index < _offered.size():
		_choose(_offered[index])
		get_viewport().set_input_as_handled()
	elif pk == KEY_R or kc == KEY_R:
		_request_reroll()
		get_viewport().set_input_as_handled()
	elif pk == KEY_X or kc == KEY_X:
		var renounce := _active_renunciation()
		if not _offered.is_empty() and not renounce.is_empty() and int(renounce.get("rank", 0)) > 0:
			_skip_empty()
			get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if _confirm_motion != null:
		_confirm_motion.cancel()
	if _motion != null:
		_motion.cancel()
	if not _completed and is_inside_tree() and get_tree() != null:
		if _pending != null and is_instance_valid(manager):
			manager.confirm_replace(false)
		get_tree().paused = _previous_pause
		Input.mouse_mode = _previous_mouse


func dismiss_for_transition() -> void:
	_selected = true
	_completed = true
	if _confirm_motion != null:
		_confirm_motion.cancel()
	if _motion != null:
		_motion.cancel()
	if _pending != null and is_instance_valid(manager):
		manager.confirm_replace(false)
	queue_free()
