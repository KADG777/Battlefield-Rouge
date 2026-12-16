class_name CrystalModalOrnaments
extends RefCounted
## Reusable Hades-inspired break-out obsidian & amber ornament layer for centered stone-slab modals.
## Attaches non-interactive (MOUSE_FILTER_IGNORE) break-out corner ornaments, subtle architectural
## antique-gold etched top/bottom borders, focus diamond cursors, and Hades-style footer hint strips.
## Because the ornament host lives directly inside the modal panel, it scales, slides, and fades
## in 100% lockstep with CrystalModalMotion without drift, clipping, or ghosting.

const TEX_CORNER_CROWN: Texture2D = preload("res://assets/ui/ornaments/corner_crown_obsidian.png")
const TEX_CORNER_AMBER: Texture2D = preload("res://assets/ui/ornaments/corner_amber_shards.png")
const TEX_HOVER_BAR: Texture2D = preload("res://assets/ui/ornaments/menu_hover_bar.png")
const TEX_CURSOR_DIAMOND: Texture2D = preload("res://assets/ui/ornaments/menu_cursor_diamond.png")

const HOST_NAME := "_CrystalModalOrnamentsHost"
const ROOT_NAME := "_CrystalModalOrnaments"
const CURSOR_NAME := "_CrystalFocusCursor"
const HOVER_BAR_NAME := "_CrystalHoverBar"

const ANTIQUE_GOLD := Color(0.76, 0.59, 0.30, 0.78)
const ANTIQUE_GOLD_DIM := Color(0.54, 0.42, 0.22, 0.48)
const ANTIQUE_GOLD_BRIGHT := Color(0.95, 0.80, 0.48, 0.92)
const CRACK_DARK := Color(0.02, 0.022, 0.03, 0.72)


class _FrameEtchingOverlay extends Control:
	var show_top_rule := true
	var show_bottom_rule := true
	var show_bottom_brackets := true
	var show_finials := true
	var top_inset_left := 82.0
	var top_inset_right := 74.0
	var accent_color := ANTIQUE_GOLD

	func _init() -> void:
		name = "FrameEtching"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = false

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 64.0 or h < 48.0:
			return

		var gold := accent_color
		var dim := Color(gold.r * 0.72, gold.g * 0.72, gold.b * 0.72, gold.a * 0.58)
		var bright := Color(minf(gold.r * 1.24, 1.0), minf(gold.g * 1.22, 1.0), minf(gold.b * 1.18, 1.0), minf(gold.a * 1.15, 0.95))

		# Architectural top double-line rule + central chevron finial
		if show_top_rule:
			var lx := minf(top_inset_left, w * 0.28)
			var rx := maxf(w - top_inset_right, w * 0.72)
			if rx > lx + 24.0:
				var mid := w * 0.5
				var gap := 26.0 if show_finials else 0.0
				if show_finials and (rx - lx) > 90.0:
					draw_line(Vector2(lx, 1.5), Vector2(mid - gap, 1.5), gold, 1.8, true)
					draw_line(Vector2(mid + gap, 1.5), Vector2(rx, 1.5), gold, 1.8, true)
					draw_line(Vector2(lx + 10.0, 5.5), Vector2(mid - gap - 8.0, 5.5), dim, 1.0, true)
					draw_line(Vector2(mid + gap + 8.0, 5.5), Vector2(rx - 10.0, 5.5), dim, 1.0, true)
					_draw_finial(Vector2(mid, 1.5), 1.0, gold, bright)
				else:
					draw_line(Vector2(lx, 1.5), Vector2(rx, 1.5), gold, 1.8, true)
					draw_line(Vector2(lx + 10.0, 5.5), Vector2(rx - 10.0, 5.5), dim, 1.0, true)

		# Architectural bottom double-line rule + central inverted chevron finial
		if show_bottom_rule:
			var blx := 22.0
			var brx := w - 22.0
			if brx > blx + 40.0:
				var mid := w * 0.5
				var gap := 26.0 if show_finials else 0.0
				if show_finials and (brx - blx) > 100.0:
					draw_line(Vector2(blx, h - 1.5), Vector2(mid - gap, h - 1.5), gold, 1.8, true)
					draw_line(Vector2(mid + gap, h - 1.5), Vector2(brx, h - 1.5), gold, 1.8, true)
					draw_line(Vector2(blx + 12.0, h - 5.5), Vector2(mid - gap - 8.0, h - 5.5), dim, 1.0, true)
					draw_line(Vector2(mid + gap + 8.0, h - 5.5), Vector2(brx - 12.0, h - 5.5), dim, 1.0, true)
					_draw_finial(Vector2(mid, h - 1.5), -1.0, gold, bright)
				else:
					draw_line(Vector2(blx, h - 1.5), Vector2(brx, h - 1.5), gold, 1.8, true)

		# Subtle etched bottom-left and bottom-right architectural corner brackets
		if show_bottom_brackets:
			var arm := clampf(minf(w, h) * 0.065, 18.0, 34.0)
			# Bottom-left
			var bl := Vector2(1.5, h - 1.5)
			draw_polyline(PackedVector2Array([
				bl + Vector2(0.0, -arm),
				bl,
				bl + Vector2(arm, 0.0),
			]), gold, 2.0, true)
			draw_polyline(PackedVector2Array([
				bl + Vector2(5.0, -arm * 0.62),
				bl + Vector2(5.0, -5.0),
				bl + Vector2(arm * 0.62, -5.0),
			]), dim, 1.0, true)
			# Bottom-right
			var br := Vector2(w - 1.5, h - 1.5)
			draw_polyline(PackedVector2Array([
				br + Vector2(0.0, -arm),
				br,
				br + Vector2(-arm, 0.0),
			]), gold, 2.0, true)
			draw_polyline(PackedVector2Array([
				br + Vector2(-5.0, -arm * 0.62),
				br + Vector2(-5.0, -5.0),
				br + Vector2(-arm * 0.62, -5.0),
			]), dim, 1.0, true)

		# Subtle restrained stone-crack hairlines near lower flanks (non-obtrusive)
		draw_polyline(PackedVector2Array([
			Vector2(2.0, h * 0.68),
			Vector2(11.0, h * 0.66),
			Vector2(17.0, h * 0.62),
		]), CRACK_DARK, 1.5, true)
		draw_polyline(PackedVector2Array([
			Vector2(2.0, h * 0.68),
			Vector2(10.0, h * 0.66),
		]), dim, 0.9, true)
		draw_polyline(PackedVector2Array([
			Vector2(w - 2.0, h * 0.74),
			Vector2(w - 12.0, h * 0.72),
			Vector2(w - 19.0, h * 0.68),
		]), CRACK_DARK, 1.5, true)
		draw_polyline(PackedVector2Array([
			Vector2(w - 2.0, h * 0.74),
			Vector2(w - 10.0, h * 0.72),
		]), dim, 0.9, true)

	func _draw_finial(center: Vector2, dir: float, gold: Color, bright: Color) -> void:
		# Architectural obsidian-and-gold chevron diamond breaking slightly past the rim
		var outer := PackedVector2Array([
			center + Vector2(-22.0, 0.0),
			center + Vector2(0.0, -7.5 * dir),
			center + Vector2(22.0, 0.0),
			center + Vector2(0.0, 7.5 * dir),
		])
		draw_colored_polygon(outer, Color(0.055, 0.052, 0.068, 0.96))
		draw_polyline(PackedVector2Array([
			outer[0], outer[1], outer[2], outer[3], outer[0]
		]), gold, 1.6, true)
		var inner := PackedVector2Array([
			center + Vector2(-8.0, 0.0),
			center + Vector2(0.0, -3.5 * dir),
			center + Vector2(8.0, 0.0),
			center + Vector2(0.0, 3.5 * dir),
		])
		draw_colored_polygon(inner, bright)


static func attach_frame(panel: Control, opts: Dictionary = {}) -> Control:
	if not is_instance_valid(panel):
		return null

	var prev_host := panel.get_node_or_null(HOST_NAME)
	if is_instance_valid(prev_host):
		prev_host.free()
	var prev_root := panel.get_node_or_null(ROOT_NAME)
	if is_instance_valid(prev_root):
		prev_root.free()

	panel.clip_contents = false
	var parent_ctrl := panel.get_parent() as Control
	if is_instance_valid(parent_ctrl) and parent_ctrl is CenterContainer:
		parent_ctrl.clip_contents = false

	var corner_scale := float(opts.get("corner_scale", 1.0))
	var show_top_left := bool(opts.get("show_top_left", true))
	var show_top_right := bool(opts.get("show_top_right", true))
	var show_etching := bool(opts.get("show_etching", true))
	var accent: Color = opts.get("accent", ANTIQUE_GOLD)
	var z_order := int(opts.get("z_index", 2))

	var root := Control.new()
	root.name = ROOT_NAME
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.clip_contents = false
	root.z_index = z_order

	if panel is PanelContainer:
		var host := Control.new()
		host.name = HOST_NAME
		host.mouse_filter = Control.MOUSE_FILTER_IGNORE
		host.clip_contents = false
		host.custom_minimum_size = Vector2.ZERO
		host.z_index = z_order
		panel.add_child(host)
		host.add_child(root)
	else:
		panel.add_child(root)

	var etching: _FrameEtchingOverlay = null
	if show_etching:
		etching = _FrameEtchingOverlay.new()
		etching.show_top_rule = bool(opts.get("show_top_rule", true))
		etching.show_bottom_rule = bool(opts.get("show_bottom_rule", true))
		etching.show_bottom_brackets = bool(opts.get("show_bottom_brackets", true))
		etching.show_finials = bool(opts.get("show_finials", true))
		etching.accent_color = accent
		root.add_child(etching)

	var tl_orn: TextureRect = null
	if show_top_left:
		tl_orn = _make_ornament_rect("CornerCrownObsidian", TEX_CORNER_CROWN)
		root.add_child(tl_orn)

	var tr_orn: TextureRect = null
	if show_top_right:
		tr_orn = _make_ornament_rect("CornerAmberShards", TEX_CORNER_AMBER)
		root.add_child(tr_orn)

	var sync_fn := func() -> void:
		if not is_instance_valid(panel) or not is_instance_valid(root):
			return
		var pad := _resolve_panel_pad_offset(panel)
		var sz := Vector2(maxf(panel.size.x, 32.0), maxf(panel.size.y, 32.0))
		root.position = -pad
		root.size = sz

		# Responsive corner scale so compact dialogs never get swamped
		var responsive := clampf(minf(sz.x / 900.0, sz.y / 620.0), 0.58, 1.08)
		var eff_scale := corner_scale * maxf(responsive, 0.72)

		var tl_w := 146.0 * eff_scale
		var tl_h := tl_w * (437.0 / 426.0)
		var tr_w := 112.0 * eff_scale
		var tr_h := tr_w * (376.0 / 338.0)

		if is_instance_valid(tl_orn):
			tl_orn.size = Vector2(tl_w, tl_h)
			# Align inner golden L-bracket directly to top-left corner (0, 0),
			# letting obsidian crown & crystals break cleanly outward past top and left edges
			# without ever overlapping top-left eyebrow or title text.
			tl_orn.position = Vector2(-tl_w * 0.58, -tl_h * 0.50)

		if is_instance_valid(tr_orn):
			tr_orn.size = Vector2(tr_w, tr_h)
			# Align right-angle golden finial directly to top-right corner (sz.x, 0),
			# letting amber shards drape cleanly outside the right rim clear of close/ESC buttons.
			tr_orn.position = Vector2(sz.x - tr_w * 0.70, -tr_h * 0.16)

		if is_instance_valid(etching):
			etching.position = Vector2.ZERO
			etching.size = sz
			etching.top_inset_left = tl_w * 0.46 if is_instance_valid(tl_orn) else 22.0
			etching.top_inset_right = tr_w * 0.66 if is_instance_valid(tr_orn) else 22.0
			etching.queue_redraw()

	if panel.has_meta(&"_crystal_ornaments_sync_cb"):
		var prev_cb: Variant = panel.get_meta(&"_crystal_ornaments_sync_cb")
		if prev_cb is Callable and panel.resized.is_connected(prev_cb):
			panel.resized.disconnect(prev_cb)
	panel.set_meta(&"_crystal_ornaments_sync_cb", sync_fn)
	panel.resized.connect(sync_fn)
	sync_fn.call()
	return root


static func has_ornaments(panel: Control) -> bool:
	return is_instance_valid(get_ornaments_root(panel))


static func get_ornaments_root(panel: Control) -> Control:
	if not is_instance_valid(panel):
		return null
	var host := panel.get_node_or_null(HOST_NAME)
	if is_instance_valid(host):
		return host.get_node_or_null(ROOT_NAME) as Control
	return panel.get_node_or_null(ROOT_NAME) as Control


static func attach_focus_cursor(button: Button, opts: Dictionary = {}) -> Control:
	if not is_instance_valid(button):
		return null
	var existing := button.get_node_or_null(CURSOR_NAME)
	if is_instance_valid(existing):
		existing.free()

	button.clip_contents = false
	var cursor_size := Vector2(float(opts.get("cursor_width", 18.0)), float(opts.get("cursor_height", 26.0)))
	var offset_x := float(opts.get("offset_x", -11.0))
	var use_hover_bar := bool(opts.get("use_hover_bar", false))
	var always_show_when_pressed := bool(opts.get("show_when_toggled", false))

	var cursor := _make_ornament_rect(CURSOR_NAME, TEX_CURSOR_DIAMOND)
	cursor.size = cursor_size
	cursor.visible = false
	cursor.z_index = 3
	button.add_child(cursor)

	var hover_bar: TextureRect = null
	if use_hover_bar:
		var prev_bar := button.get_node_or_null(HOVER_BAR_NAME)
		if is_instance_valid(prev_bar):
			prev_bar.free()
		hover_bar = _make_ornament_rect(HOVER_BAR_NAME, TEX_HOVER_BAR)
		hover_bar.stretch_mode = TextureRect.STRETCH_SCALE
		hover_bar.show_behind_parent = true
		hover_bar.visible = false
		hover_bar.modulate = Color(1.0, 0.96, 0.88, 0.92)
		button.add_child(hover_bar)
		button.move_child(hover_bar, 0)

	var layout_fn := func() -> void:
		if not is_instance_valid(button) or not is_instance_valid(cursor):
			return
		cursor.position = Vector2(offset_x, (button.size.y - cursor_size.y) * 0.5)
		if is_instance_valid(hover_bar):
			hover_bar.position = Vector2(-6.0, -3.0)
			hover_bar.size = button.size + Vector2(12.0, 6.0)

	var refresh_fn := func() -> void:
		if not is_instance_valid(button) or not is_instance_valid(cursor):
			return
		var active := not button.disabled and (
			button.has_focus()
			or button.is_hovered()
			or (always_show_when_pressed and button.toggle_mode and button.button_pressed)
		)
		cursor.visible = active
		if is_instance_valid(hover_bar):
			hover_bar.visible = active

	button.resized.connect(layout_fn)
	button.mouse_entered.connect(refresh_fn)
	button.mouse_exited.connect(refresh_fn)
	button.focus_entered.connect(refresh_fn)
	button.focus_exited.connect(refresh_fn)
	if button.toggle_mode:
		button.toggled.connect(func(_on: bool) -> void: refresh_fn.call())
	layout_fn.call()
	refresh_fn.call()
	return cursor


static func create_footer_hint_bar(default_text: String = "") -> Dictionary:
	var bar := PanelContainer.new()
	bar.name = "OrnamentsFooterHint"
	var style := CrystalStyle.make_recessed_stylebox(Color(ANTIQUE_GOLD, 0.42), 14, 7, 2)
	style.bg_color = Color(0.022, 0.024, 0.032, 0.92)
	style.border_width_left = 2
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	bar.add_theme_stylebox_override("panel", style)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	bar.add_child(row)

	var icon := _make_ornament_rect("HintDiamond", TEX_CURSOR_DIAMOND)
	icon.custom_minimum_size = Vector2(12.0, 17.0)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)

	var label := CrystalStyle.make_etched_label(default_text, 14, CrystalStyle.MUTED_BRONZE_LIGHT, 500, false, 0)
	label.name = "HintLabel"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(label)

	return {"bar": bar, "label": label}


static func bind_footer_hint(control: Control, label: Label, hint_text: String, default_text: String) -> void:
	if not is_instance_valid(control) or not is_instance_valid(label):
		return
	var set_hint := func() -> void:
		if is_instance_valid(label):
			label.text = hint_text
	var restore_hint := func() -> void:
		if is_instance_valid(label) and label.text == hint_text:
			label.text = default_text
	control.mouse_entered.connect(set_hint)
	control.focus_entered.connect(set_hint)
	control.mouse_exited.connect(restore_hint)
	control.focus_exited.connect(restore_hint)


static func _make_ornament_rect(node_name: String, tex: Texture2D) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = node_name
	rect.texture = tex
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.clip_contents = false
	return rect


static func _resolve_panel_pad_offset(panel: Control) -> Vector2:
	if not (panel is PanelContainer):
		return Vector2.ZERO
	var sb := panel.get_theme_stylebox("panel")
	if sb == null:
		return Vector2.ZERO
	var left := sb.get_margin(SIDE_LEFT)
	var top := sb.get_margin(SIDE_TOP)
	return Vector2(maxf(left, 0.0), maxf(top, 0.0))
