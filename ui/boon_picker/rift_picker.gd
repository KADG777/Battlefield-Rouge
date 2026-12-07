class_name RiftPicker
extends RewardPicker
## Dark-violet shattered-mirror dual-segment 3-pick-1 UI for Subconscious Rift
## (top segment: temporary curse + room countdown; bottom segment: permanent blessing).

signal chosen(offer: Dictionary)
signal reroll_requested

const RIFT_ICON: Texture2D = preload("res://assets/ui/boons/rift.svg")
const BG_SCRIM := Color(0.04, 0.04, 0.05, 0.86)
const CARD_FRAME := Color("131317")
const CURSE_BG := Color("1d1418")
const CURSE_BORDER := Color("b84459")
const CURSE_TEXT := Color("e6a3b0")
const DIVIDER_BG := Color("1a1820")
const BLESSING_BG := Color("14131c")
const VIOLET_ACCENT := Color("a584db")
const GOLD_ACCENT := Color("d6b874")
const BRUSHED_LINE := Color("4a4554")
const INK_LIGHT := Color("efecf5")
const INK_MUTED := Color("9c96a8")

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
	_backdrop = ColorRect.new()
	_backdrop.name = "RiftBackdrop"
	_backdrop.color = BG_SCRIM
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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

	# Header plaque with Rift sigil.
	var header_row := HBoxContainer.new()
	header_row.alignment = BoxContainer.ALIGNMENT_CENTER
	header_row.add_theme_constant_override("separation", 14)
	layout.add_child(header_row)

	var sigil := TextureRect.new()
	sigil.texture = RIFT_ICON
	sigil.custom_minimum_size = Vector2(36, 36)
	sigil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sigil.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sigil.modulate = VIOLET_ACCENT
	header_row.add_child(sigil)

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 3)
	header_row.add_child(title_box)

	_title_label = EditorialStyle.make_label(_title_text, 28, INK_LIGHT, 800, true, 2)
	title_box.add_child(_title_label)
	_subtitle_label = EditorialStyle.make_label(_subtitle_text, 14, INK_MUTED, 500)
	title_box.add_child(_subtitle_label)

	var rule := ColorRect.new()
	rule.color = Color(VIOLET_ACCENT, 0.45)
	rule.custom_minimum_size = Vector2(0, 2)
	layout.add_child(rule)

	_cards_row = HBoxContainer.new()
	_cards_row.name = "RiftCardsRow"
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override("separation", 22)
	layout.add_child(_cards_row)

	# Bottom bar: Reroll + key hints.
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 24)
	layout.add_child(footer)

	_reroll_button = Button.new()
	_reroll_button.name = "RerollButton"
	_reroll_button.custom_minimum_size = Vector2(246, 40)
	_reroll_button.pressed.connect(_request_reroll)
	var btn_style := _panel_style(Color("18171d"), GOLD_ACCENT, 1, 16, 8, Vector2(3, 3))
	var btn_hover := _panel_style(Color("24202c"), GOLD_ACCENT, 2, 16, 8, Vector2(3, 3))
	var btn_disabled := _panel_style(Color("121216"), Color("35323d"), 1, 16, 8)
	_reroll_button.add_theme_stylebox_override("normal", btn_style)
	_reroll_button.add_theme_stylebox_override("hover", btn_hover)
	_reroll_button.add_theme_stylebox_override("pressed", btn_hover)
	_reroll_button.add_theme_stylebox_override("disabled", btn_disabled)
	_reroll_button.add_theme_color_override("font_color", GOLD_ACCENT)
	_reroll_button.add_theme_color_override("font_disabled_color", Color("5e5968"))
	_reroll_button.add_theme_font_size_override("font_size", 14)
	footer.add_child(_reroll_button)

	var hint := EditorialStyle.make_label("按键 [1] [2] [3] 选择契约  ·  [R] 重抽  ·  仅战斗房 / 中 Boss 房清场消耗诅咒房数", 13, INK_MUTED, 500)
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
	var tier_col := RiftManager.tier_color(tier)
	var tier_txt := RiftManager.tier_name(tier)

	var outer := PanelContainer.new()
	outer.name = "RiftCard_%d" % index
	outer.custom_minimum_size = Vector2(368, 468)
	var outer_style := _panel_style(CARD_FRAME, tier_col, 1, 0, 0, Vector2(6, 6))
	outer_style.border_width_top = 3
	outer.add_theme_stylebox_override("panel", outer_style)

	var frame_hbox := HBoxContainer.new()
	frame_hbox.add_theme_constant_override("separation", 0)
	outer.add_child(frame_hbox)

	# Sharp left crystal facet rail (matches BuildInspector / EditorialStyle cards).
	var facet_rail := ColorRect.new()
	facet_rail.color = tier_col
	facet_rail.custom_minimum_size = Vector2(4, 0)
	frame_hbox.add_child(facet_rail)

	var card_margin := MarginContainer.new()
	card_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_margin.add_theme_constant_override("margin_left", 14)
	card_margin.add_theme_constant_override("margin_right", 14)
	card_margin.add_theme_constant_override("margin_top", 12)
	card_margin.add_theme_constant_override("margin_bottom", 12)
	frame_hbox.add_child(card_margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	card_margin.add_child(vbox)

	# --- TOP SEGMENT: TEMPORARY CURSE ---
	var curse_panel := PanelContainer.new()
	curse_panel.name = "CurseSegment"
	curse_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var curse_style := _panel_style(CURSE_BG, CURSE_BORDER, 1, 14, 12)
	curse_style.border_width_left = 3
	curse_panel.add_theme_stylebox_override("panel", curse_style)
	vbox.add_child(curse_panel)

	var curse_box := VBoxContainer.new()
	curse_box.add_theme_constant_override("separation", 8)
	curse_panel.add_child(curse_box)

	var curse_tag_row := HBoxContainer.new()
	curse_box.add_child(curse_tag_row)
	var curse_tag := EditorialStyle.make_label("◇ 临时失控诅咒", 12, CURSE_TEXT, 800, true, 1)
	curse_tag_row.add_child(curse_tag)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	curse_tag_row.add_child(spacer)
	var rooms_badge := EditorialStyle.make_label("持续 %d 场战斗" % rooms, 12, Color("f0cbd4"), 800)
	rooms_badge.add_theme_stylebox_override("normal", _panel_style(Color("2e151d"), CURSE_BORDER, 1, 8, 2))
	curse_tag_row.add_child(rooms_badge)

	var curse_title := EditorialStyle.make_label(
		"%s  %s" % [String(c_spec.get("icon", "⚡")), String(c_spec.get("name", c_id))],
		21, Color("f7e4e8"), 800)
	curse_box.add_child(curse_title)

	var curse_desc := EditorialStyle.make_label(String(c_spec.get("description", "")), 14, CURSE_TEXT, 600)
	curse_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	curse_box.add_child(curse_desc)

	var curse_note := EditorialStyle.make_label("商店 / 静息室 / 裂隙室不消耗倒计时", 11, Color("8f737d"), 500)
	curse_box.add_child(curse_note)

	# --- MIDDLE SHATTERED-CRYSTAL FRACTURE DIVIDER ---
	var divider := PanelContainer.new()
	divider.add_theme_stylebox_override("panel", _panel_style(DIVIDER_BG, BRUSHED_LINE, 1, 10, 5))
	vbox.add_child(divider)
	var div_lbl := EditorialStyle.make_label("── ◆  清场归零后永久蜕变  ◆ ──", 12, GOLD_ACCENT, 800, true, 1)
	div_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	divider.add_child(div_lbl)

	# --- BOTTOM SEGMENT: PERMANENT BLESSING ---
	var bless_panel := PanelContainer.new()
	bless_panel.name = "BlessingSegment"
	bless_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bless_style := _panel_style(BLESSING_BG, BRUSHED_LINE, 1, 14, 12)
	bless_style.border_width_left = 3
	bless_style.border_color = tier_col
	bless_panel.add_theme_stylebox_override("panel", bless_style)
	vbox.add_child(bless_panel)

	var bless_box := VBoxContainer.new()
	bless_box.add_theme_constant_override("separation", 8)
	bless_panel.add_child(bless_box)

	var bless_tag_row := HBoxContainer.new()
	bless_box.add_child(bless_tag_row)
	var bless_tag := EditorialStyle.make_label("◆ 永久底层赐福", 12, VIOLET_ACCENT, 800, true, 1)
	bless_tag_row.add_child(bless_tag)
	var b_spacer := Control.new()
	b_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bless_tag_row.add_child(b_spacer)
	var rarity_badge := EditorialStyle.make_label(tier_txt, 12, tier_col, 800)
	rarity_badge.add_theme_stylebox_override("normal", _panel_style(Color(tier_col, 0.12), tier_col, 1, 8, 2))
	bless_tag_row.add_child(rarity_badge)

	var bless_title := EditorialStyle.make_label(
		"%s  %s" % [String(b_spec.get("icon", "✦")), String(b_spec.get("name", b_id))],
		21, GOLD_ACCENT if tier == RiftManager.TIER_LEGENDARY else INK_LIGHT, 800)
	bless_box.add_child(bless_title)

	var bless_desc := EditorialStyle.make_label(RiftManager.format_blessing_description(b_id, tier), 14, tier_col.lightened(0.20), 700)
	bless_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bless_box.add_child(bless_desc)

	# --- ACTION CTA (sharp brushed-metal architectural button) ---
	var cta := Button.new()
	cta.name = "ChooseButton_%d" % index
	cta.text = "[%d]  签订裂隙契约" % (index + 1)
	cta.custom_minimum_size = Vector2(0, 40)
	cta.add_theme_stylebox_override("normal", _panel_style(Color("1c1a24"), tier_col, 1, 12, 8))
	cta.add_theme_stylebox_override("hover", _panel_style(Color("2a2538"), GOLD_ACCENT, 2, 12, 8))
	cta.add_theme_stylebox_override("pressed", _panel_style(Color("342d45"), GOLD_ACCENT, 2, 12, 8))
	cta.add_theme_color_override("font_color", INK_LIGHT)
	cta.add_theme_font_size_override("font_size", 14)
	cta.pressed.connect(choose_index.bind(index))
	vbox.add_child(cta)
	_card_buttons.append(cta)
	_buttons.append(cta)

	return outer


static func _panel_style(bg: Color, border: Color, border_w: int, pad_h: int, pad_v: int, shadow_off := Vector2.ZERO) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = border_w
	style.border_width_top = border_w
	style.border_width_right = border_w
	style.border_width_bottom = border_w
	# Sharp 0px architectural corners matching Ultra-1 EditorialStyle.
	style.corner_radius_top_left = 0
	style.corner_radius_top_right = 0
	style.corner_radius_bottom_left = 0
	style.corner_radius_bottom_right = 0
	style.content_margin_left = pad_h
	style.content_margin_right = pad_h
	style.content_margin_top = pad_v
	style.content_margin_bottom = pad_v
	if shadow_off != Vector2.ZERO:
		style.shadow_color = Color(0.02, 0.02, 0.03, 0.85)
		style.shadow_size = 1
		style.shadow_offset = shadow_off
	return style
