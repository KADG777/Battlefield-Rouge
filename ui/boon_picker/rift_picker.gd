class_name RiftPicker
extends RewardPicker
## V3 Honed Matte Obsidian Carved Crystal dual-segment 3-pick-1 UI for Subconscious Rift
## (top segment: temporary curse + room countdown; bottom segment: permanent blessing).

signal chosen(offer: Dictionary)
signal reroll_requested

const RIFT_ICON: Texture2D = preload("res://assets/ui/boons/rift.svg")
const RIFT_ACCENT := CrystalStyle.RIFT_CORE
const RIFT_RIM := CrystalStyle.RIFT_RIM
const BRONZE_RIM := CrystalStyle.MUTED_BRONZE_LIGHT
const CURSE_BORDER := CrystalStyle.WARNING_CRIMSON
const CURSE_BG := Color(0.11, 0.045, 0.052, 0.96)
const CURSE_TEXT := Color("e2b0b6")
const CURSE_NOTE := Color("94787e")
const BLESSING_BG := CrystalStyle.GROOVE_FILL
const TEXT_PRIMARY := CrystalStyle.TEXT_PRIMARY
const TEXT_MUTED := CrystalStyle.TEXT_SECONDARY

var _offers: Array[Dictionary] = []
var _rerolls_left := 0
var _resolved := false
var _previous_mouse_mode := Input.MOUSE_MODE_CAPTURED
var _title_text := "潜意识裂隙  //  混沌契约"
var _subtitle_text := "先承受临时失控诅咒，战斗清场归零后立即蜕变为永久底层赐福"

var _backdrop: ColorRect
var _title_label: Label
var _subtitle_label: Label
var _cards_row: HBoxContainer
var _reroll_button: Button
var _card_buttons: Array[Button] = []


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_shell()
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


func choose_index(index: int) -> bool:
	if _resolved or index < 0 or index >= _offers.size():
		return false
	_resolved = true
	var picked := _offers[index].duplicate(true)
	close()
	chosen.emit(picked)
	return true


func close() -> void:
	get_tree().paused = false
	Input.mouse_mode = _previous_mouse_mode
	queue_free()


func _request_reroll() -> void:
	if _resolved or _rerolls_left <= 0:
		return
	reroll_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if _resolved or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	match key:
		KEY_1:
			if choose_index(0):
				get_viewport().set_input_as_handled()
		KEY_2:
			if choose_index(1):
				get_viewport().set_input_as_handled()
		KEY_3:
			if choose_index(2):
				get_viewport().set_input_as_handled()
		KEY_R:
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

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 44)
	margin.add_theme_constant_override("margin_right", 44)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	_backdrop.add_child(margin)

	var layout := VBoxContainer.new()
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_theme_constant_override("separation", 16)
	margin.add_child(layout)

	# Header plaque with recessed Rift crystal socket.
	var eyebrow_wrap := CenterContainer.new()
	eyebrow_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(eyebrow_wrap)
	eyebrow_wrap.add_child(CrystalStyle.make_eyebrow("SUBCONSCIOUS RIFT   //   混沌契约", RIFT_ACCENT, 12))

	var header_row := HBoxContainer.new()
	header_row.alignment = BoxContainer.ALIGNMENT_CENTER
	header_row.add_theme_constant_override("separation", 14)
	layout.add_child(header_row)

	var sigil_well := PanelContainer.new()
	sigil_well.custom_minimum_size = Vector2(52, 52)
	CrystalStyle.attach_crystal_groove(sigil_well, {
		"cuts": Vector4(6.0, 2.0, 6.0, 2.0),
		"wall_width": 2.8,
		"lip_accent": RIFT_RIM,
		"pad_x": 8.0,
		"pad_y": 8.0,
	})
	header_row.add_child(sigil_well)

	var sigil := TextureRect.new()
	sigil.texture = RIFT_ICON
	sigil.custom_minimum_size = Vector2(34, 34)
	sigil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sigil.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sigil.modulate = RIFT_RIM
	sigil_well.add_child(sigil)

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 4)
	header_row.add_child(title_box)

	_title_label = CrystalStyle.make_etched_label(_title_text, 28, TEXT_PRIMARY, 800, true, 2)
	title_box.add_child(_title_label)
	_subtitle_label = CrystalStyle.make_etched_label(_subtitle_text, 14, TEXT_MUTED, 500)
	title_box.add_child(_subtitle_label)

	layout.add_child(CrystalStyle.make_divider(RIFT_ACCENT, 1))

	_cards_row = HBoxContainer.new()
	_cards_row.name = "RiftCardsRow"
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override("separation", 22)
	layout.add_child(_cards_row)

	# Bottom bar: recessed action well with Reroll + key hints.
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
	layout.add_child(footer_panel)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 18)
	footer_panel.add_child(footer)

	_reroll_button = Button.new()
	_reroll_button.name = "RerollButton"
	_reroll_button.custom_minimum_size = Vector2(246, 40)
	_reroll_button.pressed.connect(_request_reroll)
	CrystalStyle.style_button(_reroll_button, false, CrystalStyle.MUTED_BRONZE, 15)
	footer.add_child(_reroll_button)

	footer.add_child(CrystalStyle.make_keycap("1-3", RIFT_RIM, 12))

	var hint := CrystalStyle.make_etched_label("按键 [1] [2] [3] 选择契约  ·  [R] 重抽  ·  仅战斗房 / 中 Boss 房清场消耗诅咒房数", 13, TEXT_MUTED, 500)
	footer.add_child(hint)


func _render_offers() -> void:
	if is_instance_valid(_title_label):
		_title_label.text = _title_text
	if is_instance_valid(_subtitle_label):
		_subtitle_label.text = _subtitle_text
	for child in _cards_row.get_children():
		_cards_row.remove_child(child)
		child.queue_free()
	_card_buttons.clear()
	_buttons.clear()

	for i in _offers.size():
		var card := _build_dual_card(i, _offers[i])
		_cards_row.add_child(card)

	if is_instance_valid(_reroll_button):
		_reroll_button.text = "重抽裂隙契约 [R] · 剩 %d 次" % _rerolls_left
		_reroll_button.disabled = _rerolls_left <= 0


func _build_dual_card(index: int, offer: Dictionary) -> Control:
	var c_id := String(offer.get("curse_id", ""))
	var b_id := String(offer.get("blessing_id", ""))
	var rooms := maxi(1, int(offer.get("rooms_left", 2)))
	var tier := int(offer.get("tier", RiftManager.TIER_COMMON))
	var c_spec := RiftManager.curse_spec(c_id)
	var b_spec := RiftManager.blessing_spec(b_id)
	var raw_tier_col := RiftManager.tier_color(tier)
	var tier_col := raw_tier_col.lerp(RIFT_ACCENT, 0.32)
	var tier_rim := raw_tier_col.lerp(TEXT_PRIMARY, 0.25)
	var tier_txt := RiftManager.tier_name(tier)

	var outer := PanelContainer.new()
	outer.name = "RiftCard_%d" % index
	outer.custom_minimum_size = Vector2(368, 476)
	var slab := CrystalStyle.attach_crystal_card(outer, tier_col, {
		"cuts": Vector4(12.0, 4.0, 12.0, 4.0),
		"bevel_width": 5.0,
		"shadow_pad": 14.0,
		"crack_seed": 5.3 + float(index) * 1.7,
		"accent_inlay_width": 2.5,
		"inner_groove_alpha": 0.36,
		"pad_x": 16.0,
		"pad_y": 14.0,
	})

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	outer.add_child(vbox)

	# --- TOP SEGMENT: TEMPORARY CURSE (Recessed Crimson Obsidian Well) ---
	var curse_panel := PanelContainer.new()
	curse_panel.name = "CurseSegment"
	curse_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var curse_style := CrystalStyle.make_recessed_stylebox(CURSE_BORDER, 14, 12, 2)
	curse_style.bg_color = CURSE_BG
	curse_panel.add_theme_stylebox_override("panel", curse_style)
	vbox.add_child(curse_panel)

	var curse_box := VBoxContainer.new()
	curse_box.add_theme_constant_override("separation", 8)
	curse_panel.add_child(curse_box)

	var curse_tag_row := HBoxContainer.new()
	curse_tag_row.add_theme_constant_override("separation", 6)
	curse_box.add_child(curse_tag_row)
	var curse_tag := CrystalStyle.make_etched_label("◇ 临时失控诅咒", 12, CURSE_TEXT, 800, true, 1)
	curse_tag_row.add_child(curse_tag)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	curse_tag_row.add_child(spacer)
	var rooms_badge := CrystalStyle.make_etched_label("持续 %d 场战斗" % rooms, 12, Color("f0cbd0"), 800)
	var rooms_box := CrystalStyle.make_recessed_stylebox(CURSE_BORDER, 8, 2, 2)
	rooms_box.bg_color = Color(0.16, 0.055, 0.068, 0.96)
	rooms_badge.add_theme_stylebox_override("normal", rooms_box)
	curse_tag_row.add_child(rooms_badge)

	var curse_title := CrystalStyle.make_etched_label(
		"%s  %s" % [String(c_spec.get("icon", "⚡")), String(c_spec.get("name", c_id))],
		21, Color("f2dfe2"), 800)
	curse_box.add_child(curse_title)

	var curse_desc := CrystalStyle.make_etched_label(String(c_spec.get("description", "")), 14, CURSE_TEXT, 600)
	curse_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	curse_box.add_child(curse_desc)

	var curse_note := CrystalStyle.make_etched_label("商店 / 静息室 / 裂隙室不消耗倒计时", 11, CURSE_NOTE, 500)
	curse_box.add_child(curse_note)

	# --- MIDDLE CARVED TRANSFORMATION DIVIDER ---
	var divider := PanelContainer.new()
	divider.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 10, 5, 2))
	vbox.add_child(divider)
	var div_lbl := CrystalStyle.make_etched_label("── ◆  清场归零后永久蜕变  ◆ ──", 12, BRONZE_RIM, 800, true, 1)
	div_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	divider.add_child(div_lbl)

	# --- BOTTOM SEGMENT: PERMANENT BLESSING (Recessed Obsidian Well) ---
	var bless_panel := PanelContainer.new()
	bless_panel.name = "BlessingSegment"
	bless_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bless_style := CrystalStyle.make_recessed_stylebox(tier_col, 14, 12, 2)
	bless_style.bg_color = BLESSING_BG
	bless_panel.add_theme_stylebox_override("panel", bless_style)
	vbox.add_child(bless_panel)

	var bless_box := VBoxContainer.new()
	bless_box.add_theme_constant_override("separation", 8)
	bless_panel.add_child(bless_box)

	var bless_tag_row := HBoxContainer.new()
	bless_tag_row.add_theme_constant_override("separation", 6)
	bless_box.add_child(bless_tag_row)
	var bless_tag := CrystalStyle.make_etched_label("◆ 永久底层赐福", 12, RIFT_RIM, 800, true, 1)
	bless_tag_row.add_child(bless_tag)
	var b_spacer := Control.new()
	b_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bless_tag_row.add_child(b_spacer)
	var rarity_badge := CrystalStyle.make_etched_label(tier_txt, 12, tier_rim, 800)
	rarity_badge.add_theme_stylebox_override("normal", CrystalStyle.make_recessed_stylebox(tier_col, 8, 2, 2))
	bless_tag_row.add_child(rarity_badge)
	bless_tag_row.add_child(CrystalStyle.make_keycap("%d" % (index + 1), tier_rim, 11))

	var bless_title := CrystalStyle.make_etched_label(
		"%s  %s" % [String(b_spec.get("icon", "✦")), String(b_spec.get("name", b_id))],
		21, BRONZE_RIM if tier == RiftManager.TIER_LEGENDARY else TEXT_PRIMARY, 800)
	bless_box.add_child(bless_title)

	var bless_desc := CrystalStyle.make_etched_label(RiftManager.format_blessing_description(b_id, tier), 14, tier_rim, 600)
	bless_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bless_box.add_child(bless_desc)

	# --- ACTION CTA (V3 Honed Matte Obsidian Button + Slab Hover Sync) ---
	var cta := Button.new()
	cta.name = "ChooseButton_%d" % index
	cta.text = "[%d]  签订裂隙契约" % (index + 1)
	cta.custom_minimum_size = Vector2(0, 42)
	CrystalStyle.style_button(cta, true, tier_col, 15)
	CrystalStyle.bind_slab_hover(cta, slab, 0.0, 0.42)
	cta.pressed.connect(choose_index.bind(index))
	vbox.add_child(cta)
	_card_buttons.append(cta)
	_buttons.append(cta)

	return outer
