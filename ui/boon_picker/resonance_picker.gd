class_name ResonancePicker
extends RewardPicker
## Paused 3-pick-1 Pom upgrade overlay (V3 Honed Matte Obsidian Carved Crystal).
## Displays live Lv.N -> Lv.N+1 before/after diffs computed by BoonManager.preview_upgrade().

signal upgraded(boon: BoonData, from_level: int, to_level: int)
signal reroll_requested
signal skipped

class SelectionAudio extends AudioStreamPlayer:
	func _exit_tree() -> void:
		stop()
		stream = null

const TEXT := CrystalStyle.TEXT_PRIMARY
const MUTED := CrystalStyle.TEXT_SECONDARY
const DESC_TEXT := Color("b8bbc2")
const UPGRADE_SAGE := CrystalStyle.POSITIVE_SAGE
const UPGRADE_SAGE_LIGHT := Color("8eb89e")
const UPGRADE_WELL_BG := Color(0.020, 0.035, 0.029, 0.96)
const IDLE_HINT := "以心智共振推升已有赐福阶位   ·   按 1 / 2 / 3 选择强化"

var manager: BoonManager
var level_delta := 1
var _previews: Dictionary = {}
var _tweens: Array[Tween] = []
var _selected := false
var _completed := false
var _built := false
var _previous_pause := false
var _previous_mouse := Input.MOUSE_MODE_VISIBLE

var _title: Label
var _subtitle: Label
var _choices: HBoxContainer
var _owned: Label
var _notice: Label
var _reroll: Button
var _continue: Button
var _charges := 0
var _audio: AudioStreamPlayer
var _motion: CrystalModalMotion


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
	if _motion != null:
		_motion.play_open()


func setup(boons: Array[BoonData], owner_manager: BoonManager, title: String = "选择心智共振", upgrade_delta: int = 1, charges: int = 0) -> void:
	prebuild_ui()
	manager = owner_manager
	level_delta = maxi(upgrade_delta, 1)
	_charges = maxi(0, charges)
	_title.text = title
	if is_instance_valid(_subtitle):
		_subtitle.text = ("精英试炼 · 双倍心智共振（单次强化 Lv+%d）   ·   按 1 / 2 / 3 选择" % level_delta) if level_delta > 1 else IDLE_HINT
	update_offer(boons, _charges)


func update_offer(boons: Array[BoonData], charges: int = -1) -> void:
	if _selected:
		return
	if charges >= 0:
		_charges = charges
	_offered.assign(boons)
	_previews.clear()
	for tween in _tweens:
		if tween.is_valid():
			tween.kill()
	_tweens.clear()
	_buttons.clear()
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	for i in _offered.size():
		var card := _offered[i]
		var preview: Dictionary = manager.preview_upgrade(card.id, level_delta) if manager != null else {}
		_previews[card.id] = preview
		var button := _make_card(card, preview, i)
		_choices.add_child(button)
		_buttons.append(button)
	if is_instance_valid(_reroll):
		_reroll.text = "重抽 [R]   /   剩余 %d 次" % _charges
		_reroll.disabled = _charges <= 0 or _offered.is_empty()
		_reroll.visible = _charges > 0 or not _offered.is_empty()
	_continue.visible = _offered.is_empty()
	if _offered.is_empty():
		_notice.text = "当前无可强化的赐福"
	elif _offered.size() == 1:
		_notice.text = "按 1 或点击卡片完成强化" + ("   ·   R 重抽" if _charges > 0 else "")
	else:
		var keys: PackedStringArray = []
		for i in _offered.size():
			keys.append(str(i + 1))
		_notice.text = ("按 %s 选择强化" % " / ".join(keys)) + ("   ·   R 重抽" if _charges > 0 else "")
	_refresh_owned()
	_animate_cards.call_deferred()


func _build() -> void:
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

	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override("separation", 16)
	center.add_child(box)
	_motion = CrystalModalMotion.create(self, dim, box, {"slide_target": center})

	var eyebrow_wrap := CenterContainer.new()
	eyebrow_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(eyebrow_wrap)
	eyebrow_wrap.add_child(CrystalStyle.make_eyebrow("MIND FREAK   //   心智共振", UPGRADE_SAGE, 13))

	_title = CrystalStyle.make_etched_label("选择心智共振", 38, TEXT, 800, false, 3)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)

	_subtitle = CrystalStyle.make_etched_label(IDLE_HINT, 15, MUTED, 500)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle.add_theme_stylebox_override("normal",
		CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 18, 7, 2))
	box.add_child(_subtitle)

	_choices = HBoxContainer.new()
	_choices.name = "Choices"
	_choices.alignment = BoxContainer.ALIGNMENT_CENTER
	_choices.add_theme_constant_override("separation", 24)
	box.add_child(_choices)

	_owned = CrystalStyle.make_etched_label("", 15, MUTED, 600, true, 1)
	_owned.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_owned.add_theme_stylebox_override("normal",
		CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 16, 6, 2))
	box.add_child(_owned)

	var footer_panel := PanelContainer.new()
	footer_panel.name = "ActionBar"
	footer_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CrystalStyle.attach_crystal_groove(footer_panel, {
		"cuts": Vector4(6.0, 2.0, 6.0, 2.0),
		"wall_width": 2.6,
		"lip_accent": CrystalStyle.MUTED_SLATE_LIP,
		"pad_x": 20.0,
		"pad_y": 10.0,
	})
	box.add_child(footer_panel)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_BEGIN
	footer.add_theme_constant_override("separation", 16)
	footer_panel.add_child(footer)

	footer.add_child(CrystalStyle.make_keycap("1-3", UPGRADE_SAGE_LIGHT, 12))

	_notice = CrystalStyle.make_etched_label("", 15, MUTED, 600)
	_notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_notice.clip_text = true
	footer.add_child(_notice)

	_reroll = Button.new()
	_reroll.name = "Reroll"
	_reroll.custom_minimum_size = Vector2(236, 44)
	CrystalStyle.style_button(_reroll, false, CrystalStyle.MUTED_BRONZE, 16)
	_reroll.pressed.connect(_request_reroll)
	footer.add_child(_reroll)

	_continue = Button.new()
	_continue.name = "Continue"
	_continue.text = "继续前进"
	_continue.custom_minimum_size = Vector2(196, 44)
	CrystalStyle.style_button(_continue, false, CrystalStyle.COLD_SLATE_RIM, 16)
	_continue.pressed.connect(_skip_empty)
	footer.add_child(_continue)
	_continue.hide()

	_audio = SelectionAudio.new()
	_audio.stream = ProceduralAudio.generate("hit_tink")
	_audio.volume_db = -13.0
	add_child(_audio)


func _make_card(data: BoonData, preview: Dictionary, index: int) -> Button:
	var accent := BoonPresentation.crystal_accent(data)
	var rim := BoonPresentation.crystal_rim(data)
	var from_lv := int(preview.get("from_lv", 1))
	var to_lv := int(preview.get("to_lv", from_lv + 1))
	var from_mul := float(preview.get("from_multiplier", 1.0))
	var to_mul := float(preview.get("to_multiplier", 1.4))
	var diffs: Array = preview.get("diffs", [])

	var button := Button.new()
	button.name = "Choice%d" % (index + 1)
	var viewport := get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280, 720)
	var card_height := clampf(viewport.y - 360.0, 448.0, 560.0)
	button.custom_minimum_size = Vector2(clampf((viewport.x - 160.0) / 3.0, 310.0, 404.0), card_height)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "focus", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, empty)

	var slab := CrystalStyle.attach_crystal_card(button, accent, {
		"cuts": Vector4(12.0, 4.0, 12.0, 4.0),
		"bevel_width": 5.0,
		"shadow_pad": 14.0,
		"crack_seed": 4.1 + float(index) * 2.1,
		"accent_inlay_width": 2.5,
		"inner_groove_alpha": 0.36,
		"pad_x": 0.0,
		"pad_y": 0.0,
	})
	CrystalStyle.bind_slab_hover(button, slab, 0.0, 0.42)

	button.pressed.connect(_choose.bind(data))
	button.button_down.connect(func(): button.scale = Vector2.ONE * 0.98)
	button.button_up.connect(func(): button.scale = Vector2.ONE)

	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 8)
	button.add_child(content)
	button.move_child(content, 0)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 0
	content.offset_right = 0
	content.offset_top = 0
	content.offset_bottom = 0

	var top_bar := ColorRect.new()
	top_bar.color = Color(rim, 0.80)
	top_bar.custom_minimum_size.y = 3
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(top_bar)

	var body_margin := MarginContainer.new()
	body_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 22)
	body_margin.add_theme_constant_override("margin_right", 22)
	body_margin.add_theme_constant_override("margin_top", 12)
	body_margin.add_theme_constant_override("margin_bottom", 8)
	content.add_child(body_margin)

	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 10)
	body_margin.add_child(body)

	var header_row := HBoxContainer.new()
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 8)
	body.add_child(header_row)
	var identity := CrystalStyle.make_etched_label(BoonPresentation.identity(data), 14, rim, 800, false, 1)
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(identity)

	var level_badge := CrystalStyle.make_etched_label("Lv.%d → Lv.%d" % [from_lv, to_lv], 13, UPGRADE_SAGE_LIGHT, 800, true, 1)
	level_badge.name = "LevelBadge"
	var lv_box := CrystalStyle.make_recessed_stylebox(UPGRADE_SAGE, 8, 3, 2)
	lv_box.bg_color = UPGRADE_WELL_BG
	level_badge.add_theme_stylebox_override("normal", lv_box)
	header_row.add_child(level_badge)

	header_row.add_child(CrystalStyle.make_keycap("%d" % (index + 1), rim, 12))

	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_theme_constant_override("separation", 12)
	body.add_child(title_row)

	var icon_frame := PanelContainer.new()
	icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	CrystalStyle.attach_crystal_groove(icon_frame, {
		"cuts": Vector4(5.0, 2.0, 5.0, 2.0),
		"wall_width": 2.8,
		"lip_accent": rim,
		"pad_x": 8.0,
		"pad_y": 8.0,
	})
	title_row.add_child(icon_frame)
	var icon := TextureRect.new()
	icon.texture = BoonPresentation.icon(data)
	icon.custom_minimum_size = Vector2(44, 44)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_frame.add_child(icon)

	var title_col := VBoxContainer.new()
	title_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 4)
	title_row.add_child(title_col)

	var title := CrystalStyle.make_etched_label(data.name, 22, TEXT, 800, false, 1)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_col.add_child(title)

	var slot_badge := CrystalStyle.make_etched_label(("◆  " if data.core else "◇  ") + BoonPresentation.SLOT_NAMES[data.slot] + ("核心槽" if data.core else "特性"), 13, rim, 700)
	title_col.add_child(slot_badge)

	# Recessed obsidian sage comparison well
	var diff_panel := PanelContainer.new()
	diff_panel.name = "DiffPanel"
	diff_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var diff_style := CrystalStyle.make_recessed_stylebox(UPGRADE_SAGE, 12, 10, 2)
	diff_style.bg_color = UPGRADE_WELL_BG
	diff_panel.add_theme_stylebox_override("panel", diff_style)
	body.add_child(diff_panel)

	var diff_box := VBoxContainer.new()
	diff_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	diff_box.add_theme_constant_override("separation", 6)
	diff_panel.add_child(diff_box)

	var mult_line := CrystalStyle.make_etched_label(
		"共振系数   ×%.2f  →  ×%.2f" % [from_mul, to_mul],
		13, UPGRADE_SAGE_LIGHT, 800, true, 1
	)
	diff_box.add_child(mult_line)
	diff_box.add_child(CrystalStyle.make_divider(UPGRADE_SAGE, 1))

	var shown_count := mini(diffs.size(), 4)
	for d_idx in shown_count:
		var item: Dictionary = diffs[d_idx]
		var diff_row := HBoxContainer.new()
		diff_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		diff_row.add_theme_constant_override("separation", 6)
		diff_box.add_child(diff_row)

		var attr_label := CrystalStyle.make_etched_label(String(item.get("label", item.get("key", ""))), 14, TEXT, 700)
		attr_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		diff_row.add_child(attr_label)

		var from_label := CrystalStyle.make_etched_label(String(item.get("from_text", "")), 14, CrystalStyle.TEXT_MUTED, 600, true)
		diff_row.add_child(from_label)

		var arrow := CrystalStyle.make_etched_label("→", 14, UPGRADE_SAGE_LIGHT, 800, true)
		diff_row.add_child(arrow)

		var to_label := CrystalStyle.make_etched_label(String(item.get("to_text", "")), 15, UPGRADE_SAGE_LIGHT, 800, true)
		diff_row.add_child(to_label)

	if diffs.size() > 4:
		var more_label := CrystalStyle.make_etched_label("+ 其余 %d 项数值同步提升" % (diffs.size() - 4), 12, UPGRADE_SAGE_LIGHT, 700)
		diff_box.add_child(more_label)

	var description := CrystalStyle.make_etched_label(data.description, 14, DESC_TEXT, 500)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_constant_override("line_spacing", 3)
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(description)

	var cta_text := ("[ %d ]   双倍共振  Lv.%d → Lv.%d (+%d)  →" % [index + 1, from_lv, to_lv, to_lv - from_lv]) \
		if level_delta > 1 else ("[ %d ]   共振强化  Lv.%d → Lv.%d  →" % [index + 1, from_lv, to_lv])
	var cta := CrystalStyle.make_etched_label(cta_text, 15, UPGRADE_SAGE_LIGHT, 800, false, 1)
	cta.name = "CTA"
	cta.custom_minimum_size.y = 44
	cta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cta.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var cta_box := CrystalStyle.make_recessed_stylebox(UPGRADE_SAGE, 14, 10, 2)
	cta_box.bg_color = UPGRADE_WELL_BG
	cta.add_theme_stylebox_override("normal", cta_box)
	content.add_child(cta)
	return button


func _animate_cards() -> void:
	if _motion != null:
		_motion.play_stagger(_buttons, CrystalModalMotion.STAGGER_STEP, 0.22, 0.04)
	else:
		for i in _buttons.size():
			var button := _buttons[i]
			button.pivot_offset = button.size * 0.5
			button.scale = Vector2(0.92, 0.92)
			button.modulate.a = 0.0
			var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			_tweens.append(tween)
			tween.tween_interval(i * 0.07)
			tween.set_parallel(true)
			tween.tween_property(button, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
			tween.tween_property(button, "modulate:a", 1.0, 0.18)
	if not _buttons.is_empty():
		_buttons[0].grab_focus()


func _refresh_owned() -> void:
	if manager == null:
		_owned.text = ""
		return
	var parts: PackedStringArray = []
	for slot_index in BoonData.CORE_SLOTS:
		var slot: BoonSlot = manager.slots[slot_index] if slot_index < manager.slots.size() else null
		if slot != null and slot.data != null:
			var lv := manager.get_boon_level(slot.data.id)
			parts.append("%s：%s Lv.%d" % [BoonPresentation.SLOT_NAMES[slot_index], slot.data.name, lv])
		else:
			parts.append("%s：空" % BoonPresentation.SLOT_NAMES[slot_index])
	if not manager.traits.is_empty():
		parts.append("特性 %d" % manager.traits.size())
	_owned.text = "当前构筑  ·  " + "   |   ".join(parts)


func _choose(data: BoonData) -> void:
	if _selected or data == null:
		return
	_selected = true
	if is_instance_valid(_audio):
		_audio.play()
	var from_lv := manager.get_boon_level(data.id) if manager != null else 1
	var to_lv := manager.upgrade_boon(data.id, level_delta) if manager != null else from_lv + level_delta
	var finish := func() -> void:
		_complete()
		upgraded.emit(data, from_lv, to_lv)
		queue_free()
	if _motion != null:
		_motion.play_close(finish, false, {"play_sfx": false})
	else:
		finish.call()


func _request_reroll() -> void:
	if _selected or _charges <= 0 or _offered.is_empty():
		return
	if is_instance_valid(_reroll):
		_reroll.disabled = true
	reroll_requested.emit()


func show_reroll_cost() -> void:
	_notice.text = "重抽消耗 −1   ·   余下 %d 次" % _charges
	if is_instance_valid(_audio):
		_audio.play()


func _skip_empty() -> void:
	if _selected:
		return
	_selected = true
	var finish := func() -> void:
		_complete()
		skipped.emit()
		queue_free()
	if _motion != null:
		_motion.play_close(finish)
	else:
		finish.call()


func _complete() -> void:
	if _completed:
		return
	_completed = true
	for tween in _tweens:
		if tween.is_valid():
			tween.kill()
	_tweens.clear()
	if get_tree() != null:
		get_tree().paused = _previous_pause
	Input.mouse_mode = _previous_mouse


func dismiss_for_transition() -> void:
	_selected = true
	if _motion != null:
		_motion.cancel()
	_complete()
	queue_free()


func _exit_tree() -> void:
	if _motion != null:
		_motion.cancel()
	if not _completed and is_inside_tree():
		_complete()


func _input(event: InputEvent) -> void:
	if _selected or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).physical_keycode
	var pick_idx := -1
	if key == KEY_1 or key == KEY_KP_1:
		pick_idx = 0
	elif key == KEY_2 or key == KEY_KP_2:
		pick_idx = 1
	elif key == KEY_3 or key == KEY_KP_3:
		pick_idx = 2
	if pick_idx >= 0 and pick_idx < _offered.size():
		get_viewport().set_input_as_handled()
		_choose(_offered[pick_idx])
	elif key == KEY_R and _charges > 0 and not _offered.is_empty():
		get_viewport().set_input_as_handled()
		_request_reroll()
