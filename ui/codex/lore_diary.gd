class_name LoreDiary
extends Control
## A read-only, embeddable honed matte obsidian dossier page (V3 Carved Crystal).
## The host owns input capture, pause and persistence.

const TEXT_PRIMARY := CrystalStyle.TEXT_PRIMARY
const TEXT_SECONDARY := CrystalStyle.TEXT_SECONDARY
const TEXT_MUTED := CrystalStyle.TEXT_MUTED
const ACCENT_BRONZE := CrystalStyle.MUTED_BRONZE

var _archive: Dictionary = {}
var _dossier := false
var _selected := 0
var _pages: Array[Dictionary] = []
var _margin: MarginContainer
var _layout: HBoxContainer
var _nav: VBoxContainer
var _buttons: Array[Button] = []
var _tabs: Array[Button] = []
var _reader: ScrollContainer
var _reader_slab: ColorRect
var _paper: MarginContainer
var _copy: VBoxContainer
var _count: Label
var _heading: Label
var _footer: Label
var _built := false
var _compact := false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	CrystalStyle.apply_theme(self)
	_build()
	_built = true
	resized.connect(_resize)
	visibility_changed.connect(_focus_when_shown)
	_resize()
	refresh()
	_focus_when_shown()


func setup(archive: Dictionary) -> void:
	_archive = archive
	refresh()


func refresh() -> void:
	if not _built:
		return
	_pages = LoreEntries.project(_archive, _dossier)
	_selected = clampi(_selected, 0, _pages.size() - 1)
	var unlocked := 0
	for page in _pages:
		if page.unlocked:
			unlocked += 1
	_count.text = "%02d / %02d  已显影" % [unlocked, _pages.size()]
	for index in _buttons.size():
		var button := _buttons[index]
		button.visible = index < _pages.size()
		if not button.visible:
			button.text = ""
			button.tooltip_text = ""
			continue
		var page := _pages[index]
		var selected := index == _selected
		button.text = "%02d    %s\n        %s" % [index + 1, page.realm, _nav_title(page)]
		button.set_pressed_no_signal(selected)
		var accent := _page_accent(page)
		var rim := _page_rim(page)
		button.add_theme_color_override("font_color", TEXT_PRIMARY if selected else (TEXT_PRIMARY if page.unlocked else TEXT_MUTED))
		button.add_theme_color_override("font_hover_color", Color("f4f1ea"))
		button.add_theme_color_override("font_pressed_color", Color("f4f1ea"))
		button.add_theme_color_override("font_hover_pressed_color", Color("f4f1ea"))
		button.add_theme_color_override("font_focus_color", TEXT_PRIMARY)
		var nav_style: StyleBoxFlat
		if selected:
			nav_style = CrystalStyle.make_flat_stylebox(
				CrystalStyle.OBSIDIAN_ELEVATED.lerp(accent, 0.14), rim, 1, 12, 8, 2)
			nav_style.border_width_left = 4
			nav_style.shadow_size = 3
		elif page.unlocked:
			nav_style = CrystalStyle.make_recessed_stylebox(Color(accent, 0.55), 12, 8, 2)
		else:
			nav_style = CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 12, 8, 2)
		var hover_style := CrystalStyle.make_flat_stylebox(
			CrystalStyle.OBSIDIAN_SURFACE.lerp(accent, 0.08), rim, 1, 12, 8, 2)
		hover_style.border_width_left = 4
		hover_style.shadow_size = 0
		var focus_style := CrystalStyle.make_flat_stylebox(
			CrystalStyle.OBSIDIAN_SURFACE, accent.lerp(TEXT_PRIMARY, 0.25), 2, 12, 8, 2)
		focus_style.border_width_left = 4
		focus_style.shadow_size = 0
		button.add_theme_stylebox_override("normal", nav_style)
		button.add_theme_stylebox_override("pressed", nav_style)
		button.add_theme_stylebox_override("hover", hover_style)
		button.add_theme_stylebox_override("hover_pressed", hover_style)
		button.add_theme_stylebox_override("focus", focus_style)
		button.tooltip_text = ""
		var above: Control = _tabs[1 if _dossier else 0] if index == 0 else _buttons[index - 1]
		button.focus_neighbor_top = button.get_path_to(above)
		button.focus_neighbor_bottom = button.get_path_to(_buttons[(index + 1) % _pages.size()])
		button.focus_neighbor_right = button.get_path_to(_reader)
		button.focus_next = button.get_path_to(_reader)
	_reader.focus_neighbor_left = _reader.get_path_to(_buttons[_selected])
	_reader.focus_previous = _reader.get_path_to(_buttons[_selected])
	for tab in _tabs:
		tab.focus_neighbor_bottom = tab.get_path_to(_buttons[_selected])
	_tabs[0].focus_neighbor_right = _tabs[0].get_path_to(_tabs[1])
	_tabs[1].focus_neighbor_left = _tabs[1].get_path_to(_tabs[0])
	_show_page()


func _nav_title(page: Dictionary) -> String:
	if not page.unlocked:
		return "封存中"
	if _dossier:
		return "双面档案 · " + ("两面显影" if page.human_unlocked else "一面显影")
	return String(page.title).split("：")[0]


func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.018, 0.022, 0.030, 0.90)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_margin)

	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 16)
	_margin.add_child(shell)

	var eyebrow := CrystalStyle.make_eyebrow("PSYCHE ARCHIVES   //   心象档案", ACCENT_BRONZE, 12)
	eyebrow.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	shell.add_child(eyebrow)
	var masthead := HBoxContainer.new()
	shell.add_child(masthead)
	_heading = CrystalStyle.make_etched_label("留在纸上的声音", 34, TEXT_PRIMARY, 800, false, 2)
	_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	masthead.add_child(_heading)
	_count = CrystalStyle.make_etched_label("", 15, TEXT_SECONDARY, 700, true)
	_count.custom_minimum_size.x = 170
	_count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	masthead.add_child(_count)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 10)
	shell.add_child(tab_row)
	for index in 2:
		var tab := _tab_button("现实心象日记" if index == 0 else "心魔双面档案")
		tab.custom_minimum_size = Vector2(194, 40)
		tab.pressed.connect(_change_section.bind(index == 1))
		tab.set_pressed_no_signal(index == 0)
		tab_row.add_child(tab)
		_tabs.append(tab)

	shell.add_child(CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1))

	_layout = HBoxContainer.new()
	_layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_layout.add_theme_constant_override("separation", 28)
	shell.add_child(_layout)

	var nav_scroll := ScrollContainer.new()
	nav_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	nav_scroll.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	nav_scroll.follow_focus = true
	_layout.add_child(nav_scroll)

	_nav = VBoxContainer.new()
	_nav.add_theme_constant_override("separation", 10)
	nav_scroll.add_child(_nav)
	for index in 5:
		var button := _nav_button("")
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 72
		button.pressed.connect(_select.bind(index))
		_nav.add_child(button)
		_buttons.append(button)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reader_slab = CrystalStyle.attach_crystal_slab(panel, {
		"cuts": Vector4(12.0, 4.0, 12.0, 4.0),
		"bevel_width": 5.0,
		"shadow_pad": 12.0,
		"accent": ACCENT_BRONZE,
		"use_card_depth": true,
		"accent_inlay_width": 2.5,
		"inner_groove_alpha": 0.34,
		"pad_x": 4.0,
		"pad_y": 4.0,
	})
	_layout.add_child(panel)

	_reader = ScrollContainer.new()
	_reader.name = "ReadingScroll"
	_reader.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_reader.focus_mode = Control.FOCUS_ALL
	var reader_focus := CrystalStyle.make_flat_stylebox(Color.TRANSPARENT, ACCENT_BRONZE, 2, 2, 2, 2)
	reader_focus.shadow_size = 0
	_reader.add_theme_stylebox_override("focus", reader_focus)
	_reader.gui_input.connect(_scroll_input)
	panel.add_child(_reader)

	_paper = MarginContainer.new()
	_paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reader.add_child(_paper)

	_copy = VBoxContainer.new()
	_copy.add_theme_constant_override("separation", 22)
	_paper.add_child(_copy)

	_footer = CrystalStyle.make_etched_label("↑ ↓ 选择篇目   ·   Enter / A 打开   ·   → 阅读   ·   滚轮 / 方向键 滚动   ·   ← 返回目录", 14, TEXT_MUTED, 600, true)
	shell.add_child(_footer)


func _show_page() -> void:
	for child in _copy.get_children():
		child.free()
	_reader.scroll_vertical = 0
	var page := _pages[_selected]
	var accent := _page_accent(page)
	var rim := _page_rim(page)
	CrystalStyle.update_slab_state(_reader_slab, -1.0, -1.0, accent)
	_copy.add_child(CrystalStyle.make_etched_label("%02d    //    %s" % [_selected + 1, "本能的两面" if _dossier else "现实心象"], 14, rim, 700, true, 2))
	var title_lbl := CrystalStyle.make_etched_label(page.title, 26 if _compact else 32, TEXT_PRIMARY, 800, false, 1)
	title_lbl.add_theme_font_override("font", CrystalStyle.font_serif(700))
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_copy.add_child(title_lbl)
	_copy.add_child(_label(page.hint, 15, TEXT_SECONDARY))
	_copy.add_child(CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1))

	if not page.unlocked:
		var blank := Control.new()
		blank.custom_minimum_size.y = 36
		_copy.add_child(blank)
		_copy.add_child(CrystalStyle.make_etched_label("纸页还没有留下文字。", 22, TEXT_SECONDARY, 600))
		_copy.add_child(_label("此处只收录你已经走过的部分。", 17, TEXT_MUTED))
	elif not _dossier:
		_copy.add_child(_body(page.body))
		_copy.add_child(CrystalStyle.make_etched_label("—  我的手记", 16, rim, 700))
	else:
		_copy.add_child(CrystalStyle.make_etched_label("皇冠眼中的绊脚石  /  " + page.obstacle, 19, rim, 800))
		_copy.add_child(_body(page.crown))
		_copy.add_child(CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1))
		if page.human_unlocked:
			_copy.add_child(CrystalStyle.make_etched_label("人性内核的保护价值  /  " + page.value, 19, rim, 800))
			_copy.add_child(_body(page.human))
		else:
			_copy.add_child(CrystalStyle.make_etched_label("另一面 · 尚未显影", 19, TEXT_MUTED, 700))
			_copy.add_child(_label("击败此境心魔后，再来翻开这一面。", 17, TEXT_MUTED))
	_copy.add_child(_label("■   ■   ■", 12, CrystalStyle.MUTED_SLATE_LIP))


static func _page_accent(page: Dictionary) -> Color:
	var idx := int(page.get("index", 4))
	return ACCENT_BRONZE if idx >= 4 else CrystalStyle.sin_accent(idx)


static func _page_rim(page: Dictionary) -> Color:
	var idx := int(page.get("index", 4))
	return CrystalStyle.MUTED_BRONZE_LIGHT if idx >= 4 else CrystalStyle.sin_rim(idx)


func _change_section(dossier: bool) -> void:
	_dossier = dossier
	for index in _tabs.size():
		_tabs[index].set_pressed_no_signal((index == 1) == dossier)
	refresh()


func _select(index: int) -> void:
	_selected = index
	refresh()


func _button_input(event: InputEvent, button: Button) -> void:
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A and event.pressed and not event.is_action("ui_accept"):
		button.pressed.emit()
		button.accept_event()


func _resize() -> void:
	if not _built:
		return
	_compact = size.x < 1500 or size.y < 850
	var gutter := 28 if _compact else 48
	for side in ["left", "right", "top", "bottom"]:
		_margin.add_theme_constant_override("margin_" + side, gutter)
		_paper.add_theme_constant_override("margin_" + side, 26 if _compact else 44)
	_nav.custom_minimum_size.x = 280 if _compact else 340
	_heading.add_theme_font_size_override("font_size", 30 if _compact else 38)
	_layout.add_theme_constant_override("separation", 24 if _compact else 40)
	if not _pages.is_empty():
		_show_page()


func _focus_when_shown() -> void:
	if _built and is_visible_in_tree():
		_buttons[_selected].grab_focus.call_deferred()


func _scroll_input(event: InputEvent) -> void:
	var direction := 0
	if event.is_action_pressed("ui_down", true):
		direction = 60
	elif event.is_action_pressed("ui_up", true):
		direction = -60
	elif event.is_action_pressed("ui_page_down", true):
		direction = int(_reader.size.y * 0.8)
	elif event.is_action_pressed("ui_page_up", true):
		direction = -int(_reader.size.y * 0.8)
	elif event.is_action_pressed("ui_home"):
		_reader.scroll_vertical = 0
		_reader.accept_event()
	elif event.is_action_pressed("ui_end"):
		_reader.scroll_vertical = int(_reader.get_v_scroll_bar().max_value)
		_reader.accept_event()
	if direction != 0:
		_reader.scroll_vertical += direction
		_reader.accept_event()


func _body(text: String) -> Label:
	var lbl := _label(text, 19 if _compact else 22, TEXT_PRIMARY)
	lbl.add_theme_font_override("font", CrystalStyle.font_serif(400))
	lbl.add_theme_constant_override("line_spacing", 10 if _compact else 14)
	return lbl


static func _label(text: String, font_size: int, color: Color) -> Label:
	var lbl := CrystalStyle.make_etched_label(text, font_size, color, 500)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return lbl


func _tab_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.gui_input.connect(_button_input.bind(button))
	CrystalStyle.style_tab(button, ACCENT_BRONZE, 16)
	return button


func _nav_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.gui_input.connect(_button_input.bind(button))
	CrystalStyle.style_tab(button, ACCENT_BRONZE, 16)
	return button
