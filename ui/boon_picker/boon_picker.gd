class_name BoonPicker
extends RewardPicker
## Paused reward presentation (V3 Honed Matte Obsidian Carved Crystal).
## The zone owns offer RNG and reroll currency.

signal chosen(boon: BoonData)
signal reroll_requested
signal skipped
signal renounced(reward: Dictionary)

class SelectionAudio extends AudioStreamPlayer:
	func _exit_tree() -> void:
		stop()
		stream = null

const TEXT := CrystalStyle.TEXT_PRIMARY
const MUTED := CrystalStyle.TEXT_SECONDARY
const DESC_TEXT := Color("cbc9c1")
const REPLACE_WELL_BG := Color(0.11, 0.045, 0.052, 0.96)
const REPLACE_TEXT := Color("ebb2b4")
const IDLE_HINT := "以心魔的力量改变你的枪、刃与步伐   ·   悬停卡片查看该领域机制"
const PRIDE_IDLE_HINT := "皇冠中立律令不占用四心魔核心主动槽   ·   悬停卡片查看说明"
const PRIDE_QUOTES: Array[String] = [
	"「节奏本身就是力量。选一条能让你走得更稳、更快的律令吧。」",
	"「你的直觉已经很敏锐了——把多余的滞涩省下来，会更从容。」",
	"「不必硬扛每一次消耗，精准的步调总能带你走得更远。」",
	"「每一次收束动作，都是为了把精力留给真正重要的瞬间。」",
]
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
var _choices: HBoxContainer
var _audio: AudioStreamPlayer
var _previous_pause := false
var _previous_mouse := Input.MOUSE_MODE_VISIBLE
var _completed := false
var _built := false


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
		_continue.custom_minimum_size = Vector2(196, 46)
		CrystalStyle.style_button(_continue, false, CrystalStyle.COLD_SLATE_RIM, 16)
		return
	_continue.custom_minimum_size = Vector2(368, 46)
	CrystalStyle.style_button(_continue, true, CrystalStyle.RIFT_CORE, 16)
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
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	for i in _offered.size():
		var button := _make_card(_offered[i], i)
		_choices.add_child(button)
		_buttons.append(button)
	var all_replace := _all_replacements()
	var renounce := _active_renunciation()
	var can_renounce := not _offered.is_empty() and not renounce.is_empty() and int(renounce.get("rank", 0)) > 0
	_reroll.text = "重抽 [R]   /   剩余 %d 次" % _charges
	_reroll.disabled = _charges <= 0 or _offered.is_empty()
	_continue.visible = _offered.is_empty() or all_replace or can_renounce
	_apply_renunciation_button_style(can_renounce)
	if can_renounce:
		var hp_add := int(renounce.get("max_health_add", 0))
		var dust_add := int(renounce.get("mind_dust", 0))
		_continue.text = "断舍离 [X]  ·  +%d 生命上限 / +%d 思绪尘" % [hp_add, dust_add]
		_continue.tooltip_text = "R6-B 圣镜裂隙面：放弃本次赐福，永久 +%d 最大生命并获得 +%d 思绪尘" % [hp_add, dust_add]
	else:
		_continue.text = "继续前进" if _offered.is_empty() else "放弃这次馈赠"
		_continue.tooltip_text = ""
	if _offered.is_empty():
		_notice.text = "当前没有可选赐福"
	elif can_renounce:
		var hp_add := int(renounce.get("max_health_add", 0))
		var dust_add := int(renounce.get("mind_dust", 0))
		_notice.text = "按 1 / 2 / 3 选择  ·  R 重抽  ·  X 断舍离（+%d 生命 / +%d 思绪尘）" % [hp_add, dust_add]
	elif all_replace:
		_notice.text = "三张都会替换现有赐福   ·   可以放弃   ·   R 重抽"
	else:
		_notice.text = "按 1 / 2 / 3 选择   ·   R 重抽"
	_refresh_owned()
	_refresh_pride_header()
	_reset_help()
	_animate_cards.call_deferred()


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

	var eyebrow_wrap := CenterContainer.new()
	eyebrow_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(eyebrow_wrap)
	_eyebrow = CrystalStyle.make_eyebrow("MIND FREAK   //   心魔馈赠", CrystalStyle.MUTED_BRONZE, 13)
	eyebrow_wrap.add_child(_eyebrow)

	_title = CrystalStyle.make_etched_label("选择心魔的馈赠", 38, TEXT, 800, false, 3)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)

	_pride_quote = CrystalStyle.make_etched_label("", 17, CrystalStyle.PRIDE_RIM, 600, false, 1)
	_pride_quote.name = "PrideQuote"
	_pride_quote.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pride_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pride_quote.add_theme_stylebox_override("normal",
		CrystalStyle.make_recessed_stylebox(CrystalStyle.PRIDE_CORE, 20, 8, 2))
	_pride_quote.hide()
	box.add_child(_pride_quote)

	# 机制说明栏：悬停哪张卡就显示哪个领域的机制，放在标题与卡片之间且参与布局。
	_mechanic = CrystalStyle.make_etched_label(IDLE_HINT, 15, MUTED, 500)
	_mechanic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mechanic.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mechanic.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mechanic.custom_minimum_size = Vector2(0, 42)
	_mechanic.add_theme_stylebox_override("normal",
		CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 18, 8, 2))
	box.add_child(_mechanic)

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
	footer_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	CrystalStyle.attach_crystal_groove(footer_panel, {
		"cuts": Vector4(6.0, 2.0, 6.0, 2.0),
		"wall_width": 2.6,
		"lip_accent": CrystalStyle.MUTED_SLATE_LIP,
		"pad_x": 20.0,
		"pad_y": 10.0,
	})
	box.add_child(footer_panel)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 18)
	footer_panel.add_child(footer)

	var keycap_pick := CrystalStyle.make_keycap("1-3", CrystalStyle.COLD_SLATE_RIM, 12)
	footer.add_child(keycap_pick)

	_notice = CrystalStyle.make_etched_label("", 15, MUTED, 600)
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

	_build_confirmation()
	_audio = SelectionAudio.new()
	_audio.stream = ProceduralAudio.generate("hit_tink")
	_audio.volume_db = -13.0
	add_child(_audio)


func _make_card(data: BoonData, index: int) -> Button:
	var is_pride := data.sin == BoonData.Sin.PRIDE
	var is_dual := data.rarity == BoonData.Rarity.DUAL
	var accent := BoonPresentation.crystal_accent(data)
	var rim := BoonPresentation.crystal_rim(data)
	var button := Button.new()
	button.name = "Choice%d" % (index + 1)
	var viewport := get_viewport().get_visible_rect().size
	var card_height := clampf(viewport.y - 400.0, 412.0, 540.0)
	button.custom_minimum_size = Vector2(clampf((viewport.x - 160.0) / 3.0, 290.0, 396.0), card_height)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "focus", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, empty)

	var slab := CrystalStyle.attach_crystal_card(button, accent, {
		"cuts": Vector4(12.0, 4.0, 12.0, 4.0),
		"bevel_width": 5.0,
		"shadow_pad": 14.0,
		"crack_seed": 2.3 + float(index) * 1.9,
		"accent_inlay_width": 3.0 if (is_pride or is_dual) else 2.5,
		"inner_groove_alpha": 0.36,
		"pad_x": 0.0,
		"pad_y": 0.0,
	})
	CrystalStyle.bind_slab_hover(button, slab, 0.0, 0.42)
	_slabs.append(slab)

	button.pressed.connect(_choose.bind(data))
	button.mouse_entered.connect(_hover_help.bind(data))
	button.mouse_exited.connect(_reset_help)
	button.button_down.connect(func(): button.scale = Vector2.ONE * 0.98)
	button.button_up.connect(func(): button.scale = Vector2.ONE)

	# Child 0 MUST remain the main VBoxContainer whose last child is the replacement/CTA Label
	# (verified by tests/boon_picker_test.gd). `_CrystalSlabRect` uses show_behind_parent = true
	# so it still renders beneath the button and content even at child index 1.
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 10)
	button.add_child(content)
	button.move_child(content, 0)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 0
	content.offset_right = 0
	content.offset_top = 0
	content.offset_bottom = 0

	# Top restrained mineral rim strip
	if is_pride:
		var band := VBoxContainer.new()
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		band.add_theme_constant_override("separation", 0)
		var top_bar := ColorRect.new()
		top_bar.color = Color(CrystalStyle.PRIDE_RIM, 0.85)
		top_bar.custom_minimum_size.y = 3
		top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		band.add_child(top_bar)
		var inlay := ColorRect.new()
		inlay.color = Color(CrystalStyle.PRIDE_CORE, 0.55)
		inlay.custom_minimum_size.y = 1
		inlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		band.add_child(inlay)
		content.add_child(band)
	else:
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

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	body.add_child(row)
	var identity := CrystalStyle.make_etched_label(BoonPresentation.identity(data), 14, rim, 800, false, 1)
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(identity)

	var rarity_color := MUTED
	var rarity_border := CrystalStyle.MUTED_SLATE_LIP
	if data.rarity == BoonData.Rarity.RARE:
		rarity_color = CrystalStyle.sin_rim(CrystalStyle.SinKind.SORROW)
		rarity_border = CrystalStyle.sin_accent(CrystalStyle.SinKind.SORROW)
	elif data.rarity == BoonData.Rarity.EPIC:
		rarity_color = CrystalStyle.MUTED_BRONZE_LIGHT
		rarity_border = CrystalStyle.MUTED_BRONZE
	elif data.rarity == BoonData.Rarity.DUAL:
		rarity_color = CrystalStyle.DUAL_BRONZE_RIM
		rarity_border = CrystalStyle.DUAL_BRONZE_CORE
	var rarity_label := CrystalStyle.make_etched_label(BoonPresentation.RARITIES[data.rarity], 12, rarity_color, 700, true, 1)
	rarity_label.add_theme_stylebox_override("normal", CrystalStyle.make_recessed_stylebox(rarity_border, 8, 2, 2))
	row.add_child(rarity_label)

	var keycap := CrystalStyle.make_keycap("%d" % (index + 1), rim, 12)
	row.add_child(keycap)

	# Physically carved recessed obsidian crystal well for the boon emblem
	var icon_center := CenterContainer.new()
	icon_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(icon_center)
	var icon_frame := PanelContainer.new()
	icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	CrystalStyle.attach_crystal_groove(icon_frame, {
		"cuts": Vector4(6.0, 2.0, 6.0, 2.0),
		"wall_width": 3.0,
		"lip_accent": rim,
		"pad_x": 10.0,
		"pad_y": 10.0,
	})
	icon_center.add_child(icon_frame)
	var icon := TextureRect.new()
	icon.texture = BoonPresentation.icon(data)
	icon.custom_minimum_size = Vector2(56, 56)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_frame.add_child(icon)

	var title := CrystalStyle.make_etched_label(data.name, 25, TEXT, 800, false, 1)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(title)

	var slot_text := "◈  中立律令 · 不占核心槽" if is_pride else (("◆  " if data.core else "◇  ") + BoonPresentation.SLOT_NAMES[data.slot] + ("核心槽" if data.core else "特性"))
	var slot_badge := CrystalStyle.make_etched_label(slot_text, 13, rim, 700)
	slot_badge.add_theme_stylebox_override("normal", CrystalStyle.make_recessed_stylebox(accent, 10, 4, 2))
	body.add_child(slot_badge)

	body.add_child(CrystalStyle.make_divider(accent if (is_pride or is_dual) else CrystalStyle.DIVIDER_SLATE, 1))

	var description := CrystalStyle.make_etched_label(data.description, 16, DESC_TEXT, 500)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_constant_override("line_spacing", 5)
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(description)

	# Bottom recessed action bar (MUST remain the last direct child of `content` for test contract)
	var old := _replaced(data)
	var is_replace := old != null
	var cta_text := "替换「%s」" % old.name if is_replace else ("[ %d ]   采纳律令  →" % (index + 1) if is_pride else "[ %d ]   接受馈赠  →" % (index + 1))
	var cta_fg := REPLACE_TEXT if is_replace else (CrystalStyle.PRIDE_RIM if is_pride else TEXT)
	var warning := CrystalStyle.make_etched_label(cta_text, 15, cta_fg, 700, false, 1)
	warning.custom_minimum_size.y = 44
	warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var cta_box := CrystalStyle.make_recessed_stylebox(
		CrystalStyle.WARNING_CRIMSON if is_replace else rim, 16, 10, 2)
	if is_replace:
		cta_box.bg_color = REPLACE_WELL_BG
		cta_box.border_width_left = 4
	warning.add_theme_stylebox_override("normal", cta_box)
	content.add_child(warning)
	return button


func _animate_cards() -> void:
	for i in _buttons.size():
		var button := _buttons[i]
		button.pivot_offset = button.size * 0.5
		button.scale = Vector2(0.92, 0.92)
		button.modulate.a = 0.0
		var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_tweens.append(tween)
		tween.tween_interval(i * 0.08)
		tween.set_parallel(true)
		tween.tween_property(button, "scale", Vector2.ONE, 0.30).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		tween.tween_property(button, "modulate:a", 1.0, 0.20)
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
	if manager == null or not data.core:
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
	if _selected or _pending != null or not _offered.has(data) or manager == null or not manager.can_equip(data):
		return
	var old := _replaced(data)
	if manager.request_equip(data):
		_accept(data)
	elif old != null:
		_pending = data
		_confirm_text.text = "「%s」将替换「%s」。旧槽位效果会移除；其余特性保留。" % [data.name, old.name]
		_confirmation.show()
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
	_completed = true
	for button in _buttons:
		button.disabled = true
	# Keep the click sound alive while the selection layer closes.
	remove_child(_audio)
	manager.add_child(_audio)
	_audio.play()
	_audio.finished.connect(_audio.queue_free)
	manager.feedback(manager.player.global_position + Vector3.UP, BoonPresentation.accent(data), 0.7)
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	chosen.emit(data)
	queue_free()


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
	_completed = true
	if can_renounce and is_instance_valid(_audio) and manager != null:
		remove_child(_audio)
		manager.add_child(_audio)
		_audio.play()
		_audio.finished.connect(_audio.queue_free)
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if can_renounce:
		renounced.emit(renounce.duplicate(true))
	else:
		skipped.emit()
	queue_free()


func _refresh_owned() -> void:
	var parts: PackedStringArray = []
	if manager != null:
		for slot_index in BoonData.CORE_SLOTS:
			if slot_index >= manager.slots.size():
				continue
			var data: BoonData = manager.slots[slot_index].data
			parts.append(BoonPresentation.SLOT_NAMES[slot_index] + " / " + (data.name if data != null else "未赋能"))
	_owned.text = "    ·    ".join(parts)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or _selected:
		return
	if _pending != null:
		if event.physical_keycode == KEY_ESCAPE:
			confirm_replacement(false)
		get_viewport().set_input_as_handled()
		return
	var index: int = event.physical_keycode - KEY_1
	if index >= 0 and index < _offered.size():
		_choose(_offered[index])
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_R:
		_request_reroll()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_X:
		var renounce := _active_renunciation()
		if not _offered.is_empty() and not renounce.is_empty() and int(renounce.get("rank", 0)) > 0:
			_skip_empty()
			get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if not _completed and is_inside_tree() and get_tree() != null:
		if _pending != null and is_instance_valid(manager):
			manager.confirm_replace(false)
		get_tree().paused = _previous_pause
		Input.mouse_mode = _previous_mouse


func dismiss_for_transition() -> void:
	# The incoming end screen/scene already owns the pause and mouse state.
	_selected = true
	_completed = true
	if _pending != null and is_instance_valid(manager):
		manager.confirm_replace(false)
	queue_free()
