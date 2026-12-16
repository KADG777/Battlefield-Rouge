class_name PickerMechanicPanel
extends PanelContainer
## Reusable right-side V3 Honed Matte Obsidian mechanic glossary drawer.
## Starts hidden by default and only appears when the player actively hovers or
## keyboard-focuses a picker row. Never captures mouse input.

var _slab: ColorRect
var _eyebrow: Label
var _title: Label
var _subtitle: Label
var _divider: ColorRect
var _callout_panel: PanelContainer
var _callout_title: Label
var _callout_body: RichTextLabel
var _terms_box: VBoxContainer
var _tween: Tween
var _active_key := ""
var _term_ids: PackedStringArray = PackedStringArray()
var _target_width := 420.0


func set_panel_width(width: float) -> void:
	_target_width = maxf(260.0, width)
	custom_minimum_size = Vector2(_target_width, 0.0)
	size = Vector2(_target_width, 0.0)


func _on_minimum_size_changed() -> void:
	if not visible:
		return
	var min_sz := get_combined_minimum_size()
	var target_w := maxf(_target_width, min_sz.x)
	if absf(size.x - target_w) > 1.0 or size.y > min_sz.y + 1.0:
		size = Vector2(target_w, min_sz.y)


func _init() -> void:
	name = "MechanicGlossaryPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	modulate.a = 0.0
	_build()


func _build() -> void:
	_slab = CrystalStyle.attach_crystal_slab(self, {
		"cuts": Vector4(12.0, 4.0, 12.0, 4.0),
		"bevel_width": 4.0,
		"shadow_pad": 12.0,
		"accent": CrystalStyle.COLD_SLATE_RIM,
		"use_card_depth": true,
		"crack_seed": 7.4,
		"accent_inlay_width": 2.5,
		"inner_groove_alpha": 0.26,
		"pad_x": 16.0,
		"pad_y": 13.0,
	})

	var root := VBoxContainer.new()
	root.name = "GlossaryContent"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("separation", 7)
	add_child(root)

	_eyebrow = CrystalStyle.make_eyebrow("MECHANICS // 机制词条", CrystalStyle.COLD_SLATE_RIM, 10)
	_eyebrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_eyebrow)

	var head_row := HBoxContainer.new()
	head_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head_row.add_theme_constant_override("separation", 10)
	root.add_child(head_row)

	_title = CrystalStyle.make_etched_label("", 19, CrystalStyle.TEXT_PRIMARY, 800)
	_title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head_row.add_child(_title)

	_subtitle = CrystalStyle.make_etched_label("", 11, CrystalStyle.TEXT_SECONDARY, 600)
	_subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_subtitle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_subtitle.clip_text = true
	_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head_row.add_child(_subtitle)

	_divider = CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1)
	_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_divider)

	_callout_panel = PanelContainer.new()
	_callout_panel.name = "CalloutBox"
	_callout_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_callout_panel.visible = false
	root.add_child(_callout_panel)

	var callout_col := VBoxContainer.new()
	callout_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	callout_col.add_theme_constant_override("separation", 3)
	_callout_panel.add_child(callout_col)

	_callout_title = CrystalStyle.make_etched_label("", 11, CrystalStyle.TEXT_PRIMARY, 800, true, 1)
	_callout_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	callout_col.add_child(_callout_title)

	_callout_body = make_rich_label(12, Color("d4d0c8"))
	callout_col.add_child(_callout_body)

	_terms_box = VBoxContainer.new()
	_terms_box.name = "TermsList"
	_terms_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_terms_box.add_theme_constant_override("separation", 6)
	root.add_child(_terms_box)
	minimum_size_changed.connect(_on_minimum_size_changed)


func show_payload(payload: Dictionary, immediate := false) -> void:
	if payload.is_empty():
		hide_panel(immediate)
		return
	var raw_terms: Array = payload.get("terms", [])
	var c_body := String(payload.get("callout_body", ""))
	if raw_terms.is_empty() and c_body.is_empty():
		hide_panel(immediate)
		return
	var key := String(payload.get("key", ""))
	var accent: Color = payload.get("accent", CrystalStyle.COLD_SLATE_RIM)
	var rim: Color = payload.get("rim", CrystalStyle.TEXT_PRIMARY)

	if key != _active_key or not visible:
		_active_key = key
		_eyebrow.text = String(payload.get("eyebrow", "MECHANICS // 机制词条"))
		_eyebrow.add_theme_color_override("font_color", rim)
		_title.text = String(payload.get("title", ""))
		_subtitle.text = String(payload.get("subtitle", ""))
		_subtitle.visible = not _subtitle.text.is_empty()
		_divider.color = accent.lerp(CrystalStyle.DIVIDER_SLATE, 0.45)

		if is_instance_valid(_slab):
			CrystalStyle.update_slab_state(_slab, 0.16, 0.0, accent)

		var c_title := String(payload.get("callout_title", ""))
		_callout_panel.visible = not c_body.is_empty()
		if _callout_panel.visible:
			var c_accent: Color = payload.get("callout_accent", accent)
			var c_style := CrystalStyle.make_recessed_stylebox(c_accent, 10, 7, 2)
			if c_accent.is_equal_approx(CrystalStyle.WARNING_CRIMSON):
				c_style.bg_color = Color(0.11, 0.045, 0.052, 0.94)
			_callout_panel.add_theme_stylebox_override("panel", c_style)
			_callout_title.text = c_title
			_callout_title.visible = not c_title.is_empty()
			_callout_title.add_theme_color_override("font_color", c_accent.lerp(CrystalStyle.TEXT_PRIMARY, 0.45))
			_callout_body.text = c_body

		_rebuild_terms(raw_terms)

	if _tween != null and _tween.is_valid():
		_tween.kill()
	visible = true
	if immediate or not is_inside_tree() or RunState.fixture != null:
		scale = Vector2.ONE
		modulate.a = 1.0
		return
	var reduced := CrystalModalMotion.is_reduced_motion()
	pivot_offset = size * 0.5
	if not reduced and modulate.a < 0.1:
		scale = Vector2(0.96, 0.96)
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if not reduced:
		_tween.tween_property(self, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)


func hide_panel(immediate := false) -> void:
	_active_key = ""
	_term_ids = PackedStringArray()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if immediate or not is_inside_tree() or not visible or RunState.fixture != null or (DisplayServer.get_name() == "headless" and CrystalModalMotion.headless_instant_close):
		scale = Vector2.ONE
		modulate.a = 0.0
		visible = false
		return
	var reduced := CrystalModalMotion.is_reduced_motion()
	pivot_offset = size * 0.5
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.set_parallel(true)
	_tween.tween_property(self, "modulate:a", 0.0, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if not reduced:
		_tween.tween_property(self, "scale", Vector2(0.97, 0.97), 0.10).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(func() -> void:
		scale = Vector2.ONE
		visible = false
	)


func is_showing() -> bool:
	return visible and not _active_key.is_empty()


func current_term_ids() -> PackedStringArray:
	return _term_ids.duplicate()


func current_title() -> String:
	return _title.text if is_instance_valid(_title) else ""


func _rebuild_terms(raw_terms: Array) -> void:
	for child in _terms_box.get_children():
		_terms_box.remove_child(child)
		child.queue_free()
	_term_ids = PackedStringArray()
	for entry_v in raw_terms:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v
		var tid := String(entry.get("id", ""))
		if not tid.is_empty():
			_term_ids.append(tid)
		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var t_accent: Color = entry.get("accent", CrystalStyle.COLD_SLATE_RIM)
		var t_rim: Color = entry.get("rim", CrystalStyle.TEXT_PRIMARY)
		var style := CrystalStyle.make_recessed_stylebox(t_accent, 10, 6, 2)
		style.border_width_left = 3
		style.border_width_top = 1
		style.border_width_right = 1
		style.border_width_bottom = 1
		card.add_theme_stylebox_override("panel", style)
		_terms_box.add_child(card)

		var col := VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override("separation", 2)
		card.add_child(col)

		var head := HBoxContainer.new()
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_theme_constant_override("separation", 8)
		col.add_child(head)

		var name_lbl := CrystalStyle.make_etched_label(String(entry.get("name", "")), 13, t_rim, 800)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(name_lbl)

		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(spacer)

		var tag_txt := String(entry.get("tag", ""))
		if not tag_txt.is_empty():
			var tag_lbl := CrystalStyle.make_etched_label(tag_txt, 10, CrystalStyle.TEXT_MUTED, 700, true, 1)
			tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			head.add_child(tag_lbl)

		var body_rtl := make_rich_label(12, Color("d2cfc7"))
		body_rtl.text = String(entry.get("body", ""))
		col.add_child(body_rtl)


static func make_rich_label(font_size: int, base_color: Color) -> RichTextLabel:
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rtl.add_theme_font_override("normal_font", CrystalStyle.font_sans(500))
	rtl.add_theme_font_override("bold_font", CrystalStyle.font_sans(800))
	rtl.add_theme_font_size_override("normal_font_size", font_size)
	rtl.add_theme_font_size_override("bold_font_size", font_size)
	rtl.add_theme_color_override("default_color", base_color)
	rtl.add_theme_color_override("font_shadow_color", CrystalStyle.TEXT_SHADOW)
	rtl.add_theme_constant_override("shadow_offset_x", 0)
	rtl.add_theme_constant_override("shadow_offset_y", 1)
	rtl.add_theme_constant_override("line_separation", 2)
	return rtl
