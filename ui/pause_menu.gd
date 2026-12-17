class_name PauseMenu
extends Control
## Esc menu with the look, crosshair and key-binding settings on two tabs.
## Styled in V3 Honed Matte Obsidian Carved Crystal (CrystalStyle).

signal return_to_title_requested
signal opened
signal closed

static var allow_headless := false

var capture_requests := 0
## Set by in-combat cinematics (e.g. talent revival) so Esc cannot open the menu
## while the HUD is hidden and player control is locked.
var input_blocked := false
var _settings: GameSettings
var _player: Player
var _director: ZoneDirector
var _open := false
var _closing := false
var _motion: CrystalModalMotion
## Whether the tree was already paused when the menu opened (buff screen).
var _was_paused := false
var _prev_mouse_mode := Input.MOUSE_MODE_CAPTURED
var _updating := false
var _preview: Crosshair
var _style: OptionButton
var _dynamic: CheckButton
var _reduced_motion: CheckButton
var _colors: Array[Button] = []
var _sliders: Dictionary = {}
var _labels: Dictionary = {}
var _fields: Dictionary = {}
var _settings_box: VBoxContainer
var _bindings_box: VBoxContainer
var _tab_settings: Button
var _tab_bindings: Button
var _status: Label
var _bind_buttons: Dictionary = {}
var _awaiting_action := ""
var _show_title_exit := false
var _title_exit_note := ""
var _title_exit: Button
var _exit_note: Label
var _footer_hint: Label
var _panel: PanelContainer
var _resume: Button
var _esc_hint: Label
var _build_strip: PanelContainer
var _build_strip_label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	CrystalStyle.apply_theme(self)
	visible = false
	_build()
	_refresh()
	_refresh_exit_controls()


func setup(settings: GameSettings, player: Player = null, director: ZoneDirector = null) -> void:
	_settings = settings
	_player = player
	_director = director
	if _settings != null:
		CrystalModalMotion.set_reduced_motion_cached(_settings.reduced_motion)
	_refresh()
	_refresh_exit_controls()


func configure_exit_button(show_button: bool, note_text := "") -> void:
	_show_title_exit = show_button
	_title_exit_note = note_text
	_refresh_exit_controls()


func _refresh_exit_controls() -> void:
	if _title_exit == null:
		return
	_title_exit.visible = _show_title_exit and RunState.fixture == null
	_exit_note.text = _title_exit_note
	_exit_note.visible = _title_exit.visible and not _title_exit_note.is_empty()
	_resume.text = "继续游戏" if is_instance_valid(_player) else "关闭"
	_esc_hint.text = "ESC  " + _resume.text


func is_open() -> bool:
	return _open


func set_input_blocked(blocked: bool) -> void:
	input_blocked = blocked


func try_open() -> bool:
	if input_blocked:
		return false
	if _open or _closing or not _can_open():
		return false
	_open = true
	visible = true
	_was_paused = get_tree().paused
	_prev_mouse_mode = Input.mouse_mode
	HitStop.restore()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()
	_refresh_exit_controls()
	if _motion != null:
		_motion.play_open()
	if not is_instance_valid(_player):
		_tab_settings.grab_focus()
	opened.emit()
	return true


func close(immediate := false) -> void:
	_close(false, immediate)


func _return_to_title() -> void:
	if not _open or _closing or not _title_exit.visible or RunState.fixture != null:
		return
	_close(true, true)
	return_to_title_requested.emit()


func _close(leaving_scene: bool, immediate := false) -> void:
	if not _open or (_closing and not immediate):
		return
	_closing = true
	if not _awaiting_action.is_empty():
		_end_capture()
	if _motion != null:
		_motion.play_close(_finish_close.bind(leaving_scene), immediate)
	else:
		_finish_close(leaving_scene)


func _finish_close(leaving_scene: bool) -> void:
	if not _open:
		return
	_closing = false
	_open = false
	visible = false
	if _settings != null and (DisplayServer.get_name() != "headless" or allow_headless):
		_settings.save_to(GameSettings.settings_path)
	if get_tree() != null:
		get_tree().paused = _was_paused
	if leaving_scene:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		# Headless cannot capture the mouse; count the combat resume for the tests.
		if not _was_paused and (_prev_mouse_mode == Input.MOUSE_MODE_CAPTURED
				or (DisplayServer.get_name() == "headless" and is_instance_valid(_player))):
			capture_requests += 1
		Input.mouse_mode = _prev_mouse_mode
	closed.emit()


func _exit_tree() -> void:
	if _motion != null:
		_motion.cancel()
	if _open:
		if _settings != null and (DisplayServer.get_name() != "headless" or allow_headless):
			_settings.save_to(GameSettings.settings_path)
		_open = false
		_closing = false
		if get_tree() != null:
			get_tree().paused = _was_paused
		Input.mouse_mode = _prev_mouse_mode


func _can_open() -> bool:
	if _settings == null or not is_node_ready():
		return false
	if get_tree().paused:
		if _director == null or _director.phase != ZoneDirector.Phase.BUFF_SELECT:
			return false
		var sel := _director.selection
		if is_instance_valid(sel):
			if sel.get("_selected") == true or sel.get("_resolved") == true:
				return false
			var sel_motion: Variant = sel.get("_motion")
			if sel_motion is CrystalModalMotion and (sel_motion as CrystalModalMotion).is_closing():
				return false
	if RunState.fixture != null:
		return false
	if DisplayServer.get_name() == "headless" and not allow_headless:
		return false
	if is_instance_valid(_player) and _player.health.is_dead():
		return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if input_blocked or event.is_echo():
		return
	if _open:
		if event.is_action_pressed("pause"):
			close()
			get_viewport().set_input_as_handled()
		elif (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed():
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause") and try_open():
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if not _awaiting_action.is_empty():
		if event is InputEventKey and event.is_echo():
			return
		if event is InputEventMouseButton and event.is_pressed():
			var clicked := _bind_button_at((event as InputEventMouseButton).position)
			if not clicked.is_empty() and clicked != _awaiting_action:
				_end_capture()
				_on_bind_pressed(clicked)
				get_viewport().set_input_as_handled()
				return
		if (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed():
			_capture_binding(event)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.is_pressed() and not event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()


func _bind_button_at(pos: Vector2) -> String:
	for action: String in _bind_buttons:
		var button := _bind_buttons[action] as Button
		if button.get_global_rect().has_point(pos):
			return action
	return ""


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = CrystalStyle.MODAL_SCRIM
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	CrystalStyle.ensure_back_buffer_copy(self, 1)

	var panel := PanelContainer.new()
	panel.name = "PausePanel"
	_panel = panel
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -470.0
	panel.offset_top = -465.0
	panel.offset_right = 470.0
	panel.offset_bottom = 465.0
	add_child(panel)
	CrystalStyle.attach_crystal_slab(panel, {
		"cuts": Vector4(16.0, 5.0, 16.0, 5.0),
		"bevel_width": 5.2,
		"shadow_pad": 18.0,
		"accent": CrystalStyle.MUTED_BRONZE,
		"use_card_depth": true,
		"accent_inlay_width": 3.0,
		"inner_groove_alpha": 0.36,
		"pad_x": 0.0,
		"pad_y": 0.0,
	})
	CrystalModalOrnaments.attach_frame(panel, {
		"corner_scale": 1.04,
		"show_finials": true,
	})
	_motion = CrystalModalMotion.create(self, dim, panel)

	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 0)
	panel.add_child(shell)

	# Carved obsidian recessed header bar
	var header_bar := PanelContainer.new()
	var header_style := CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 28, 16, 2)
	header_style.bg_color = Color(0.022, 0.026, 0.036, 0.96)
	header_style.border_width_left = 0
	header_style.border_width_right = 0
	header_style.border_width_top = 0
	header_style.border_width_bottom = 1
	header_style.border_color = Color(CrystalStyle.MUTED_BRONZE, 0.55)
	header_bar.add_theme_stylebox_override("panel", header_style)
	shell.add_child(header_bar)

	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 12)
	header_bar.add_child(head_row)
	var title_lbl := CrystalStyle.make_etched_label("暂停  //  SYSTEM", 25, CrystalStyle.TEXT_PRIMARY, 800, false, 2)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_row.add_child(title_lbl)
	_esc_hint = CrystalStyle.make_keycap("", CrystalStyle.MUTED_BRONZE, 13)
	head_row.add_child(_esc_hint)

	var margin := MarginContainer.new()
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	shell.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)

	var subtitle := _text("设置改动立即生效，关闭时保存", 14, CrystalStyle.TEXT_SECONDARY)
	box.add_child(subtitle)

	_build_strip = PanelContainer.new()
	_build_strip.add_theme_stylebox_override("panel",
		CrystalStyle.make_recessed_stylebox(CrystalStyle.COLD_SLATE_RIM, 14, 7, 2))
	_build_strip_label = CrystalStyle.make_etched_label("", 13, CrystalStyle.TEXT_SECONDARY, 600, true, 0)
	_build_strip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_strip.add_child(_build_strip_label)
	_build_strip.visible = false
	box.add_child(_build_strip)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	var group := ButtonGroup.new()
	for row in [["设置", false], ["按键绑定", true]]:
		var tab := Button.new()
		tab.text = row[0]
		tab.toggle_mode = true
		tab.button_group = group
		tab.custom_minimum_size = Vector2(180.0, 40.0)
		CrystalStyle.style_tab(tab, CrystalStyle.MUTED_BRONZE, 18)
		var is_bindings: bool = row[1]
		tab.button_pressed = not is_bindings
		tab.toggled.connect(_on_tab.bind(is_bindings))
		tabs.add_child(tab)
		if is_bindings:
			_tab_bindings = tab
		else:
			_tab_settings = tab
	box.add_child(tabs)
	box.add_child(CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1))

	_settings_box = VBoxContainer.new()
	_settings_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_settings_box.add_theme_constant_override("separation", 9)
	box.add_child(_settings_box)
	_build_settings(_settings_box)

	_bindings_box = VBoxContainer.new()
	_bindings_box.visible = false
	_bindings_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bindings_box.add_theme_constant_override("separation", 9)
	box.add_child(_bindings_box)
	_build_bindings(_bindings_box)

	box.add_child(CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1))

	const DEFAULT_FOOTER_HINT := "悬停或切换任意选项查看说明 · 设置改动立即生效并在关闭时自动落盘"
	var footer_spec := CrystalModalOrnaments.create_footer_hint_bar(DEFAULT_FOOTER_HINT)
	_footer_hint = footer_spec.label as Label
	box.add_child(footer_spec.bar as Control)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 14)
	_title_exit = _button("返回标题画面", 180.0, false, CrystalStyle.WARNING_CRIMSON)
	_title_exit.pressed.connect(_return_to_title)
	buttons.add_child(_title_exit)
	_exit_note = _text("", 13, CrystalStyle.TEXT_SECONDARY)
	_exit_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_exit_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_exit_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	buttons.add_child(_exit_note)
	var reset := _button("恢复默认", 168.0, false, CrystalStyle.COLD_SLATE_RIM)
	reset.pressed.connect(_on_reset)
	buttons.add_child(reset)
	_resume = _button("", 168.0, true, CrystalStyle.MUTED_BRONZE)
	_resume.pressed.connect(close)
	buttons.add_child(_resume)
	box.add_child(buttons)

	CrystalModalOrnaments.attach_focus_cursor(_tab_settings, {"offset_x": -10.0, "show_when_toggled": true})
	CrystalModalOrnaments.attach_focus_cursor(_tab_bindings, {"offset_x": -10.0, "show_when_toggled": true})
	CrystalModalOrnaments.attach_focus_cursor(_title_exit, {"offset_x": -10.0})
	CrystalModalOrnaments.attach_focus_cursor(reset, {"offset_x": -10.0})
	CrystalModalOrnaments.attach_focus_cursor(_resume, {"offset_x": -10.0})

	CrystalModalOrnaments.bind_footer_hint(_tab_settings, _footer_hint, "调整灵敏度、准星外观、音量与动态效果偏好。", DEFAULT_FOOTER_HINT)
	CrystalModalOrnaments.bind_footer_hint(_tab_bindings, _footer_hint, "自定义移动、射击、意志短刃与技能快捷键。", DEFAULT_FOOTER_HINT)
	CrystalModalOrnaments.bind_footer_hint(_title_exit, _footer_hint, "返回标题画面；当前房间起点快照与已结算碎屑将保留。", DEFAULT_FOOTER_HINT)
	CrystalModalOrnaments.bind_footer_hint(reset, _footer_hint, "将当前标签页的灵敏度、准星或键位恢复为出厂默认值。", DEFAULT_FOOTER_HINT)
	CrystalModalOrnaments.bind_footer_hint(_resume, _footer_hint, "保存当前设置并返回游戏（快捷键 ESC）。", DEFAULT_FOOTER_HINT)


func _build_settings(parent: VBoxContainer) -> void:
	var rows := [
		["mouse", "鼠标灵敏度", GameSettings.SENS_MIN, GameSettings.SENS_MAX, 0.05, "mouse_sensitivity"],
		["ads", "开镜灵敏度", GameSettings.ADS_MIN, GameSettings.ADS_MAX, 0.05, "ads_sensitivity"],
		["size", "准星大小", GameSettings.SIZE_MIN, GameSettings.SIZE_MAX, 0.05, "crosshair_size"],
		["thickness", "准星粗细", GameSettings.THICKNESS_MIN, GameSettings.THICKNESS_MAX, 0.5, "crosshair_thickness"],
		["alpha", "准星透明度", GameSettings.ALPHA_MIN, GameSettings.ALPHA_MAX, 0.05, "crosshair_alpha"],
		["music", "音乐音量", 0.0, 1.0, 0.05, "music_volume"]]
	for row in rows:
		_slider(parent, row[0], row[1], row[2], row[3], row[4], row[5])

	var style_row := HBoxContainer.new()
	style_row.add_theme_constant_override("separation", 12)
	var style_label := _text("准星样式", 18, CrystalStyle.TEXT_PRIMARY)
	style_label.custom_minimum_size.x = 170.0
	_style = OptionButton.new()
	_style.custom_minimum_size = Vector2(260.0, 38.0)
	for name in GameSettings.STYLE_NAMES:
		_style.add_item(name)
	_style.item_selected.connect(func(index: int) -> void:
		if not _updating:
			_settings.crosshair_style = index
			_after())
	style_row.add_child(style_label)
	style_row.add_child(_style)
	parent.add_child(style_row)

	var color_row := HBoxContainer.new()
	color_row.add_theme_constant_override("separation", 10)
	var color_label := _text("准星颜色", 18, CrystalStyle.TEXT_PRIMARY)
	color_label.custom_minimum_size.x = 170.0
	color_row.add_child(color_label)
	for i in GameSettings.COLOR_PRESETS.size():
		var button := Button.new()
		button.custom_minimum_size = Vector2(42.0, 32.0)
		button.tooltip_text = GameSettings.COLOR_NAMES[i]
		button.pressed.connect(_on_color.bind(i))
		color_row.add_child(button)
		_colors.append(button)
	parent.add_child(color_row)

	_dynamic = CheckButton.new()
	_dynamic.text = "动态准星（随扩散张开）"
	_dynamic.add_theme_font_size_override("font_size", 17)
	_dynamic.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY)
	_dynamic.toggled.connect(func(on: bool) -> void:
		if not _updating:
			_settings.dynamic_gap = on
			_after())
	parent.add_child(_dynamic)

	_reduced_motion = CheckButton.new()
	_reduced_motion.text = "减少标题与开场动态效果"
	_reduced_motion.add_theme_font_size_override("font_size", 17)
	_reduced_motion.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY)
	_reduced_motion.toggled.connect(func(on: bool) -> void:
		if not _updating:
			_settings.reduced_motion = on
			_after())
	parent.add_child(_reduced_motion)

	var preview_row := HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 16)
	var preview_lbl := _text("准星预览", 18, CrystalStyle.TEXT_SECONDARY)
	preview_lbl.custom_minimum_size.x = 170.0
	preview_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	preview_row.add_child(preview_lbl)

	var preview_box := PanelContainer.new()
	CrystalStyle.attach_crystal_groove(preview_box, {
		"cuts": Vector4(6.0, 3.0, 6.0, 3.0),
		"wall_width": 3.0,
		"lip_accent": CrystalStyle.COLD_SLATE_RIM,
		"pad_x": 0.0,
		"pad_y": 0.0,
	})
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(180.0, 136.0)
	_preview = Crosshair.new()
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(_preview)
	preview_box.add_child(holder)
	preview_row.add_child(preview_box)
	parent.add_child(preview_row)


func _build_bindings(parent: VBoxContainer) -> void:
	var hint := _text("点击后按下新按键或鼠标键 · Esc 取消 · 与其它动作冲突时自动互换", 15, CrystalStyle.TEXT_SECONDARY)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(hint)
	_status = _text("", 15, CrystalStyle.MUTED_BRONZE_LIGHT)
	parent.add_child(_status)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 20)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(columns)
	var grid: Array[VBoxContainer] = [VBoxContainer.new(), VBoxContainer.new()]
	for column in grid:
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 6)
		columns.add_child(column)
	for i in KeyBindings.REBINDABLE.size():
		var row: Array = KeyBindings.REBINDABLE[i]
		var slot := PanelContainer.new()
		slot.add_theme_stylebox_override("panel",
			CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 12, 4, 2))
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		var label := _text(row[1], 17, CrystalStyle.TEXT_PRIMARY)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var button := Button.new()
		button.custom_minimum_size = Vector2(164.0, 36.0)
		_style_bind_button(button, false)
		var action: String = row[0]
		button.pressed.connect(_on_bind_pressed.bind(action))
		line.add_child(label)
		line.add_child(button)
		slot.add_child(line)
		grid[0 if i < 8 else 1].add_child(slot)
		_bind_buttons[action] = button


func _on_tab(on: bool, bindings: bool) -> void:
	if _settings_box == null or _bindings_box == null:
		return
	var show_bindings := bindings and on
	_settings_box.visible = not show_bindings
	_bindings_box.visible = show_bindings
	if _open and visible:
		CrystalModalMotion.play_tab_reveal(_bindings_box if show_bindings else _settings_box)


func _text(text: String, font_size: int, color: Color) -> Label:
	return CrystalStyle.make_etched_label(text, font_size, color, 600)


func _button(text: String, width: float, primary := false, accent := CrystalStyle.MUTED_BRONZE) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, 44.0)
	CrystalStyle.style_button(button, primary, accent, 17)
	return button


func _style_bind_button(button: Button, capturing: bool) -> void:
	var accent := CrystalStyle.MUTED_BRONZE if capturing else CrystalStyle.COLD_SLATE_RIM
	CrystalStyle.style_button(button, capturing, accent, 15)
	button.add_theme_font_override("font", CrystalStyle.font_mono(700))


func _slider(parent: VBoxContainer, key: String, text: String, min_value: float,
		max_value: float, step: float, field: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var label := _text(text, 18, CrystalStyle.TEXT_PRIMARY)
	label.custom_minimum_size.x = 170.0
	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.custom_minimum_size.x = 240.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var value := CrystalStyle.make_etched_label("", 15, CrystalStyle.MUTED_BRONZE_LIGHT, 700, true)
	value.custom_minimum_size.x = 76.0
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.add_theme_stylebox_override("normal",
		CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 8, 3, 2))
	row.add_child(label)
	row.add_child(slider)
	row.add_child(value)
	parent.add_child(row)
	_sliders[key] = slider
	_labels[key] = value
	_fields[key] = field
	slider.value_changed.connect(func(v: float) -> void:
		if _updating:
			return
		_settings.set(field, v)
		value.text = _format(key, v)
		if field == "music_volume":
			_apply_music_volume()
		_after())


func _after() -> void:
	_settings.clamp_values()
	CrystalModalMotion.set_reduced_motion_cached(_settings.reduced_motion)
	_settings.changed.emit()
	_update_preview()
	_update_colors()


func _on_color(index: int) -> void:
	_settings.crosshair_color = GameSettings.COLOR_PRESETS[index]
	_after()


func _on_reset() -> void:
	_settings.reset_defaults()
	_apply_music_volume()
	KeyBindings.apply(_settings.bindings)
	_set_status("", CrystalStyle.MUTED_BRONZE_LIGHT)
	_refresh()


func _apply_music_volume() -> void:
	var bus := AudioServer.get_bus_index(&"Music")
	if bus >= 0:
		AudioServer.set_bus_mute(bus, _settings.music_volume <= 0.001)
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(_settings.music_volume, 0.001)))


func _on_bind_pressed(action: String) -> void:
	if not _awaiting_action.is_empty():
		_end_capture()
	_awaiting_action = action
	var btn := _bind_buttons[action] as Button
	btn.text = "按下按键…"
	_style_bind_button(btn, true)
	_set_status("", CrystalStyle.MUTED_BRONZE_LIGHT)


func _capture_binding(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_end_capture()
		_set_status("已取消", CrystalStyle.TEXT_SECONDARY)
		return
	if not KeyBindings.can_bind(event):
		_set_status("该按键被保留（Esc / F3 / 滚轮），请换一个", CrystalStyle.WARNING_CRIMSON)
		return
	var action := _awaiting_action
	var swapped := KeyBindings.assign(_settings.bindings, action, event)
	_end_capture()
	KeyBindings.apply(_settings.bindings)
	if not swapped.is_empty():
		_set_status("已与「%s」互换" % _label_of(swapped), CrystalStyle.MUTED_BRONZE_LIGHT)
	else:
		_set_status("", CrystalStyle.MUTED_BRONZE_LIGHT)
	_settings.changed.emit()
	_refresh_bindings()


func _end_capture() -> void:
	_awaiting_action = ""
	_refresh_bindings()


func _refresh_bindings() -> void:
	if _bind_buttons.is_empty():
		return
	for action: String in _bind_buttons:
		var btn := _bind_buttons[action] as Button
		btn.text = KeyHint.of(action)
		_style_bind_button(btn, action == _awaiting_action)


func _set_status(text: String, color: Color) -> void:
	if _status == null:
		return
	_status.text = text
	_status.add_theme_color_override("font_color", color)


func _label_of(action: String) -> String:
	for row in KeyBindings.REBINDABLE:
		if row[0] == action:
			return row[1]
	return action


func _refresh() -> void:
	if _settings == null or _sliders.is_empty():
		return
	_updating = true
	for key in _sliders:
		var value: float = _settings.get(_fields[key])
		(_sliders[key] as HSlider).value = value
		(_labels[key] as Label).text = _format(key, value)
	_style.selected = _settings.crosshair_style
	_dynamic.button_pressed = _settings.dynamic_gap
	_reduced_motion.set_pressed_no_signal(_settings.reduced_motion)
	_update_colors()
	_update_preview()
	_refresh_bindings()
	_refresh_build_summary()
	_updating = false


func _refresh_build_summary() -> void:
	if _build_strip == null or _build_strip_label == null:
		return
	if not is_instance_valid(_player):
		_build_strip.visible = false
		return
	var parts: Array[String] = []
	if _player.health != null:
		parts.append("HP %d/%d" % [roundi(_player.health.health), roundi(_player.health.max_health)])
	if _player.weapon != null and _player.weapon.data != null:
		var w_name: String = str(_player.weapon.data.get("display_name"))
		if w_name.is_empty():
			w_name = _player.weapon.data.resource_name
		if not w_name.is_empty():
			parts.append("武装 " + w_name)
	var boon_count: int = _player.boons.all_equipped().size() if _player.boons != null else RunState.boons.size()
	var buff_count: int = RunState.buffs.size()
	parts.append("恩赐 %d · 强化 %d" % [boon_count, buff_count])
	if RunDirector.active:
		parts.append("第 %d 层" % (RunDirector.floor_index + 1))
	_build_strip_label.text = "当前构筑  //  " + "  ·  ".join(parts)
	_build_strip.visible = not parts.is_empty()


func _format(key: String, value: float) -> String:
	if key == "music":
		return "%d%%" % roundi(value * 100.0)
	return "%.1f px" % value if key == "thickness" else "%.2f" % value


func _update_colors() -> void:
	for i in _colors.size():
		var chosen: bool = _settings.crosshair_color == GameSettings.COLOR_PRESETS[i]
		var style := StyleBoxFlat.new()
		style.bg_color = GameSettings.COLOR_PRESETS[i]
		style.border_color = CrystalStyle.TEXT_PRIMARY if chosen else CrystalStyle.MUTED_SLATE_LIP
		style.set_border_width_all(3 if chosen else 1)
		style.set_corner_radius_all(2)
		_colors[i].add_theme_stylebox_override("normal", style)
		var hover := style.duplicate() as StyleBoxFlat
		hover.border_color = CrystalStyle.MUTED_BRONZE_LIGHT
		hover.set_border_width_all(3)
		_colors[i].add_theme_stylebox_override("hover", hover)
		_colors[i].add_theme_stylebox_override("focus", hover)
		_colors[i].add_theme_stylebox_override("pressed", hover)


func _update_preview() -> void:
	if _preview == null or _settings == null:
		return
	_preview.style = _settings.crosshair_style
	_preview.line_length = 5.0 * _settings.crosshair_size
	_preview.thickness = _settings.crosshair_thickness
	_preview.color = Color(_settings.crosshair_color, _settings.crosshair_alpha)
	_preview.show_lines = true
	_preview.gap = _preview.min_gap
	_preview.pivot_offset = Vector2(90.0, 68.0)
	_preview.scale = Vector2(3.0, 3.0)
	_preview.queue_redraw()
