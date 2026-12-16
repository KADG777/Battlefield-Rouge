class_name CrystalModalOrnaments
extends RefCounted
## Minimalist architectural geometric accent layer for centered obsidian modals.
## Draws pure-code restrained 1px corner brackets and a single tiny top-center diamond
## micro-mark without heavy textures, baroque clusters, or overhanging flourishes.
## Lives inside the modal panel so it scales, slides, and fades cleanly with CrystalModalMotion.

const HOST_NAME := "_CrystalModalOrnamentsHost"
const ROOT_NAME := "_CrystalModalOrnaments"
const CURSOR_NAME := "_CrystalFocusCursor"

const ACCENT_LINE := Color(0.56, 0.62, 0.72, 0.58)
const ACCENT_MUTED_GOLD := Color(0.76, 0.63, 0.38, 0.66)
const ACCENT_BRIGHT := Color(0.92, 0.80, 0.54, 0.88)


class _MinimalFrameOverlay extends Control:
	var show_top_mark := true
	var accent_color := ACCENT_LINE
	var gold_color := ACCENT_MUTED_GOLD

	func _init() -> void:
		name = "MinimalFrameGeometry"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = false

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 48.0 or h < 36.0:
			return

		var line_col := accent_color
		var corner_col := Color(line_col.r, line_col.g, line_col.b, minf(line_col.a * 1.25, 0.82))
		var arm := 8.0
		var inset := 1.0

		# Crisp restrained 1px perimeter hairline
		draw_rect(Rect2(Vector2(inset, inset), Vector2(w - inset * 2.0, h - inset * 2.0)),
			Color(line_col.r, line_col.g, line_col.b, line_col.a * 0.42), false, 1.0)

		# Four minimalist 8px architectural corner ticks (pure geometry, zero overhang clutter)
		# Top-left
		draw_polyline(PackedVector2Array([
			Vector2(inset, inset + arm), Vector2(inset, inset), Vector2(inset + arm, inset),
		]), corner_col, 1.4, true)
		# Top-right
		draw_polyline(PackedVector2Array([
			Vector2(w - inset - arm, inset), Vector2(w - inset, inset), Vector2(w - inset, inset + arm),
		]), corner_col, 1.4, true)
		# Bottom-left
		draw_polyline(PackedVector2Array([
			Vector2(inset, h - inset - arm), Vector2(inset, h - inset), Vector2(inset + arm, h - inset),
		]), corner_col, 1.4, true)
		# Bottom-right
		draw_polyline(PackedVector2Array([
			Vector2(w - inset - arm, h - inset), Vector2(w - inset, h - inset), Vector2(w - inset, h - inset - arm),
		]), corner_col, 1.4, true)

		# Optional tiny single 4px geometric diamond accent at top center
		if show_top_mark and w >= 180.0:
			var mid := Vector2(w * 0.5, inset)
			var r := 4.0
			var diamond := PackedVector2Array([
				mid + Vector2(0.0, -r),
				mid + Vector2(r, 0.0),
				mid + Vector2(0.0, r),
				mid + Vector2(-r, 0.0),
			])
			draw_colored_polygon(diamond, Color(0.04, 0.046, 0.06, 0.96))
			draw_polyline(PackedVector2Array([
				diamond[0], diamond[1], diamond[2], diamond[3], diamond[0],
			]), gold_color, 1.1, true)


class _MinimalFocusCursor extends Control:
	var accent_color := ACCENT_BRIGHT

	func _init() -> void:
		name = CURSOR_NAME
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = false

	func _draw() -> void:
		var cx := size.x * 0.5
		var cy := size.y * 0.5
		var half_h := minf(size.y * 0.34, 7.0)
		draw_line(Vector2(cx, cy - half_h), Vector2(cx, cy + half_h), accent_color, 2.0, true)


class _HintMicroMark extends Control:
	var color := ACCENT_MUTED_GOLD

	func _init() -> void:
		name = "HintDiamond"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(10.0, 10.0)

	func _draw() -> void:
		var c := size * 0.5
		var r := 3.5
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(0.0, -r),
			c + Vector2(r, 0.0),
			c + Vector2(0.0, r),
			c + Vector2(-r, 0.0),
		]), color)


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

	var overlay := _MinimalFrameOverlay.new()
	overlay.show_top_mark = bool(opts.get("show_finials", true))
	if opts.has("accent"):
		overlay.accent_color = opts.get("accent")
	root.add_child(overlay)

	var sync_fn := func() -> void:
		if not is_instance_valid(panel) or not is_instance_valid(root):
			return
		var pad := _resolve_panel_pad_offset(panel)
		var sz := Vector2(maxf(panel.size.x, 32.0), maxf(panel.size.y, 32.0))
		root.position = -pad
		root.size = sz
		overlay.position = Vector2.ZERO
		overlay.size = sz
		overlay.queue_redraw()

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
	var cursor_size := Vector2(6.0, 20.0)
	var offset_x := float(opts.get("offset_x", -8.0))
	var always_show_when_pressed := bool(opts.get("show_when_toggled", false))

	var cursor := _MinimalFocusCursor.new()
	cursor.size = cursor_size
	cursor.visible = false
	cursor.z_index = 3
	button.add_child(cursor)

	var layout_fn := func() -> void:
		if not is_instance_valid(button) or not is_instance_valid(cursor):
			return
		cursor.position = Vector2(offset_x, (button.size.y - cursor_size.y) * 0.5)
		cursor.queue_redraw()

	var refresh_fn := func() -> void:
		if not is_instance_valid(button) or not is_instance_valid(cursor):
			return
		cursor.visible = not button.disabled and (
			button.has_focus()
			or button.is_hovered()
			or (always_show_when_pressed and button.toggle_mode and button.button_pressed)
		)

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
	var style := CrystalStyle.make_recessed_stylebox(Color(ACCENT_LINE, 0.34), 12, 6, 1)
	style.bg_color = Color(0.024, 0.028, 0.036, 0.88)
	style.border_width_left = 2
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	bar.add_theme_stylebox_override("panel", style)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	bar.add_child(row)

	var icon := _HintMicroMark.new()
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)

	var label := CrystalStyle.make_etched_label(default_text, 13, Color(0.68, 0.72, 0.79, 0.92), 500, false, 0)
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


static func _resolve_panel_pad_offset(panel: Control) -> Vector2:
	if not (panel is PanelContainer):
		return Vector2.ZERO
	var sb := panel.get_theme_stylebox("panel")
	if sb == null:
		return Vector2.ZERO
	var left := sb.get_margin(SIDE_LEFT)
	var top := sb.get_margin(SIDE_TOP)
	return Vector2(maxf(left, 0.0), maxf(top, 0.0))
