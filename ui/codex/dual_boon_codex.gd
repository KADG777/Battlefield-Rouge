class_name DualBoonCodex
extends Control
## Injected, read-only codex (V3 Honed Matte Obsidian Carved Crystal).
## Host owns visibility, pause, input capture and discovery persistence.

const TEXT_PRIMARY := CrystalStyle.TEXT_PRIMARY
const TEXT_SECONDARY := CrystalStyle.TEXT_SECONDARY
const TEXT_MUTED := CrystalStyle.TEXT_MUTED
const ACCENT_DUAL := CrystalStyle.DUAL_BRONZE_CORE
const PAGE_NAMES := ["共鸣合成谱", "怠惰", "恐惧", "暴怒", "悲伤"]

var _manager: BoonManager
var _discovered: Array[String] = []
var _catalog: Array[BoonData] = []
var _duals: Array[BoonData] = []
var _page := 0
var _selected: BoonData
var _buttons: Dictionary = {}
var _tabs: Array[Button] = []
var _topology: CodexTopology
var _summary: Label
var _count: Label
var _core_summary: Label
var _list_scroll: ScrollContainer
var _grid: GridContainer
var _detail_scroll: ScrollContainer
var _detail_slab: ColorRect
var _detail_title: Label
var _detail_meta: Label
var _detail_body: Label
var _detail_status: Label
var _requirements: Label


func setup(manager: BoonManager, discovered: Array[String]) -> void:
	_disconnect_manager()
	_manager = manager
	_discovered = discovered.duplicate()
	if is_instance_valid(_manager):
		_manager.changed.connect(refresh)
	if is_node_ready():
		refresh()


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	CrystalStyle.apply_theme(self)
	_catalog = BoonCatalog.all()
	for card in _catalog:
		if card.rarity == BoonData.Rarity.DUAL:
			_duals.append(card)
	_build()
	visibility_changed.connect(_on_visibility_changed)
	refresh()


func _exit_tree() -> void:
	_disconnect_manager()


func _disconnect_manager() -> void:
	if is_instance_valid(_manager) and _manager.changed.is_connected(refresh):
		_manager.changed.disconnect(refresh)


func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		refresh()


func refresh() -> void:
	if not is_node_ready():
		return
	var available := {}
	var held := {}
	var ready_count := 0
	var core_lines: Array[String] = []
	var has_build := is_instance_valid(_manager)
	if has_build:
		for slot in _manager.slots:
			if slot.data != null:
				held[slot.data.sin] = true
				core_lines.append("%s  /  %s" % [BoonIdentity.SIN_NAMES[slot.data.sin], slot.data.name])
	for card in _duals:
		available[card.id] = has_build and _manager.can_equip(card)
		if available[card.id]:
			ready_count += 1
	_summary.text = "%d 张心魔赐福  /  %d 组双重共鸣" % [_catalog.size() - _duals.size(), _duals.size()]
	if has_build:
		_summary.text += "  /  %d 组当前可获得" % ready_count
		_core_summary.text = "当前核心  /  " + (" · ".join(core_lines) if not core_lines.is_empty() else "尚未持有核心 · 从右侧查看构筑路线")
	else:
		_core_summary.text = "档案阅览 · 选择连线查看合成路线"
	_update_cards()
	_topology.update_state(_duals, available, held, _selected.id if _selected != null else "")
	_topology.style_edges()
	_update_detail()


func _build() -> void:
	var background := ColorRect.new()
	background.color = Color(0.018, 0.022, 0.030, 0.90)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	var heading := HBoxContainer.new()
	root.add_child(heading)
	var title := CrystalStyle.make_etched_label("双重共鸣 · 心智合成谱", 26, TEXT_PRIMARY, 800, false, 2)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	var hint := CrystalStyle.make_etched_label("LB / RB 切页   ·   方向键 浏览   ·   A / Enter 详情", 14, TEXT_MUTED, 600, true)
	heading.add_child(hint)

	_summary = _label("", 16, TEXT_SECONDARY)
	root.add_child(_summary)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	root.add_child(tabs)
	for index in PAGE_NAMES.size():
		var button := Button.new()
		button.text = "%02d   %s" % [index + 1, PAGE_NAMES[index]]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 40
		button.toggle_mode = true
		var tab_accent := ACCENT_DUAL if index == 0 else CrystalStyle.sin_accent(index - 1)
		CrystalStyle.style_tab(button, tab_accent, 16)
		button.pressed.connect(func(): _set_page(index))
		tabs.add_child(button)
		_tabs.append(button)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	root.add_child(body)

	var map_column := VBoxContainer.new()
	map_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_column.size_flags_stretch_ratio = 0.9
	map_column.add_theme_constant_override("separation", 8)
	body.add_child(map_column)
	map_column.add_child(CrystalStyle.make_etched_label("四种心魔，六条相遇的路径", 18, TEXT_PRIMARY, 700))

	var topo_frame := PanelContainer.new()
	topo_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	CrystalStyle.attach_crystal_groove(topo_frame, {
		"cuts": Vector4(10.0, 4.0, 10.0, 4.0),
		"wall_width": 3.5,
		"lip_accent": CrystalStyle.COLD_SLATE_RIM,
		"pad_x": 8.0,
		"pad_y": 8.0,
	})
	map_column.add_child(topo_frame)

	_topology = CodexTopology.new()
	_topology.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_topology.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_topology.card_selected.connect(_select_from_map)
	topo_frame.add_child(_topology)

	var legend := _label("彩色框：已持有核心   ·   金色连线：当前可获得\n共鸣需要两种心魔的核心，特质不能替代。", 15, TEXT_SECONDARY)
	map_column.add_child(legend)
	var core_well := PanelContainer.new()
	core_well.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(CrystalStyle.COLD_SLATE_RIM, 12, 8, 2))
	map_column.add_child(core_well)
	_core_summary = CrystalStyle.make_etched_label("", 15, TEXT_PRIMARY, 700)
	_core_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	core_well.add_child(_core_summary)

	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 560
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.25
	right.add_theme_constant_override("separation", 10)
	body.add_child(right)

	_count = CrystalStyle.make_etched_label("", 16, TEXT_SECONDARY, 700, true)
	right.add_child(_count)

	_list_scroll = ScrollContainer.new()
	_list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.follow_focus = true
	right.add_child(_list_scroll)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_list_scroll.add_child(_grid)

	var detail := PanelContainer.new()
	detail.custom_minimum_size.y = 250
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.size_flags_stretch_ratio = 1.2
	_detail_slab = CrystalStyle.attach_crystal_card(detail, ACCENT_DUAL, {
		"cuts": Vector4(10.0, 4.0, 10.0, 4.0),
		"bevel_width": 4.8,
		"shadow_pad": 10.0,
		"accent_inlay_width": 2.5,
		"pad_x": 18.0,
		"pad_y": 12.0,
	})
	right.add_child(detail)

	_detail_scroll = ScrollContainer.new()
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail_scroll.focus_mode = Control.FOCUS_ALL
	_detail_scroll.gui_input.connect(_scroll_detail)
	detail.add_child(_detail_scroll)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 4)
	_detail_scroll.add_child(content)

	_detail_title = CrystalStyle.make_etched_label("", 24, TEXT_PRIMARY, 800)
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_meta = _label("", 14, TEXT_SECONDARY)
	_detail_status = CrystalStyle.make_etched_label("", 15, CrystalStyle.DUAL_BRONZE_RIM, 700)
	_detail_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_body = _label("", 17, TEXT_PRIMARY)
	var req_well := PanelContainer.new()
	req_well.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(CrystalStyle.COLD_SLATE_RIM, 12, 8, 2))
	_requirements = _label("", 15, TEXT_SECONDARY)
	req_well.add_child(_requirements)
	for lbl in [_detail_title, _detail_meta, _detail_status, _detail_body]:
		content.add_child(lbl)
	content.add_child(req_well)

	root.add_child(_label("未发现的卡同样可以查阅。图鉴仅显示路线，实际获取仍需遇见对应赐福。", 14, TEXT_MUTED))


func _label(value: String, font_size: int, color: Color) -> Label:
	var result := CrystalStyle.make_etched_label(value, font_size, color, 500)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return result


func _style_card_button(button: Button, accent: Color, rim: Color, is_selected: bool, known: bool, owned: bool, eligible: bool) -> void:
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", CrystalStyle.font_sans(600))
	button.add_theme_font_size_override("font_size", 16)
	var normal: StyleBoxFlat
	var fg := TEXT_PRIMARY
	if is_selected:
		normal = CrystalStyle.make_flat_stylebox(CrystalStyle.OBSIDIAN_ELEVATED.lerp(accent, 0.14), rim, 2, 12, 8, 2)
		normal.border_width_left = 5
		fg = Color("f4f1ea")
	elif owned:
		normal = CrystalStyle.make_flat_stylebox(CrystalStyle.OBSIDIAN_SURFACE.lerp(accent, 0.10), accent, 1, 12, 8, 2)
		normal.border_width_left = 5
		fg = TEXT_PRIMARY
	elif eligible:
		normal = CrystalStyle.make_flat_stylebox(CrystalStyle.OBSIDIAN_SURFACE, ACCENT_DUAL.lerp(accent, 0.45), 1, 12, 8, 2)
		normal.border_width_left = 4
		fg = TEXT_PRIMARY
	elif known:
		normal = CrystalStyle.make_recessed_stylebox(accent, 12, 8, 2)
		fg = TEXT_SECONDARY
	else:
		normal = CrystalStyle.make_recessed_stylebox(Color(accent, 0.35), 12, 8, 2)
		fg = TEXT_MUTED
	button.add_theme_stylebox_override("normal", normal)
	var hover := CrystalStyle.make_flat_stylebox(CrystalStyle.OBSIDIAN_ELEVATED.lerp(accent, 0.10), rim, 2, 12, 8, 2)
	hover.border_width_left = 5
	hover.shadow_size = 2
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	var focus_box := CrystalStyle.make_flat_stylebox(CrystalStyle.OBSIDIAN_ELEVATED, CrystalStyle.MUTED_BRONZE_LIGHT, 2, 12, 8, 2)
	focus_box.border_width_left = 5
	focus_box.shadow_size = 0
	button.add_theme_stylebox_override("focus", focus_box)
	button.add_theme_color_override("font_color", fg)
	button.add_theme_color_override("font_hover_color", Color("f4f1ea"))
	button.add_theme_color_override("font_focus_color", Color("f4f1ea"))


func _page_cards() -> Array[BoonData]:
	var cards: Array[BoonData] = []
	for card in _catalog:
		if (_page == 0 and card.rarity == BoonData.Rarity.DUAL) or (_page > 0 and card.rarity != BoonData.Rarity.DUAL and card.sin == _page - 1):
			cards.append(card)
	return cards


func _update_cards() -> void:
	var cards := _page_cards()
	if _buttons.is_empty():
		for card in cards:
			var button := Button.new()
			button.custom_minimum_size = Vector2(0, 74)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.clip_text = true
			button.pressed.connect(func(): _select(card))
			button.focus_entered.connect(func(): _select(card))
			_grid.add_child(button)
			_buttons[card.id] = button
	if _selected == null or not cards.has(_selected):
		_selected = cards[0] if not cards.is_empty() else null
	for i in cards.size():
		var button: Button = _buttons[cards[i].id]
		button.focus_neighbor_top = _tabs[_page].get_path() if i < 2 else _buttons[cards[i - 2].id].get_path()
		button.focus_neighbor_bottom = _buttons[cards[i + 2].id].get_path() if i + 2 < cards.size() else _detail_scroll.get_path()
		button.focus_neighbor_left = _buttons[cards[maxi(i - 1, 0)].id].get_path()
		button.focus_neighbor_right = _buttons[cards[mini(i + 1, cards.size() - 1)].id].get_path()
	for tab in _tabs:
		tab.focus_neighbor_bottom = _buttons[cards[0].id].get_path() if not cards.is_empty() else _detail_scroll.get_path()
	if not cards.is_empty():
		_detail_scroll.focus_neighbor_top = _buttons[cards.back().id].get_path()

	var known_count := 0
	for card in cards:
		var button: Button = _buttons[card.id]
		var known := _discovered.has(card.id)
		known_count += int(known)
		var owned := is_instance_valid(_manager) and _manager.has(card.id)
		var eligible := is_instance_valid(_manager) and _manager.can_equip(card)
		button.text = "%s\n%s · %s" % [card.name, "已发现" if known else "未发现", "已持有" if owned else ("可获得" if eligible else "查看前置")]
		var is_dual := card.rarity == BoonData.Rarity.DUAL
		var accent := CrystalStyle.boon_accent(card.sin, is_dual)
		var rim := CrystalStyle.boon_rim(card.sin, is_dual)
		_style_card_button(button, accent, rim, _selected == card, known, owned, eligible)

	_count.text = "%s  /  %d 张  ·  已发现 %d / %d" % [PAGE_NAMES[_page], cards.size(), known_count, cards.size()]
	for index in _tabs.size():
		_tabs[index].set_pressed_no_signal(index == _page)


func _select(card: BoonData) -> void:
	_selected = card
	_detail_scroll.scroll_vertical = 0
	refresh()


func _select_from_map(card: BoonData) -> void:
	if _page != 0:
		_set_page(0, false)
	_select(card)
	_list_scroll.ensure_control_visible(_buttons[card.id])


func _update_detail() -> void:
	if _selected == null:
		return
	var card := _selected
	var is_dual := card.rarity == BoonData.Rarity.DUAL
	var accent := CrystalStyle.boon_accent(card.sin, is_dual)
	var rim := CrystalStyle.boon_rim(card.sin, is_dual)
	CrystalStyle.update_slab_state(_detail_slab, -1.0, -1.0, accent)
	_detail_title.text = card.name
	_detail_title.add_theme_color_override("font_color", rim)
	var identity := BoonIdentity.identity(card)
	if is_dual:
		var names: Array[String] = []
		for sin_type in card.required_sins:
			names.append(BoonIdentity.SIN_NAMES[sin_type])
		identity = " × ".join(names)
	_detail_meta.text = "%s  /  %s  /  %s" % [identity, BoonIdentity.RARITIES[card.rarity], "核心 · " + BoonIdentity.SLOT_NAMES[card.slot] if card.core else "次级特质"]
	var owned := is_instance_valid(_manager) and _manager.has(card.id)
	var eligible := is_instance_valid(_manager) and _manager.can_equip(card)
	_detail_status.text = "已发现" if _discovered.has(card.id) else "未发现 · 可预览完整效果"
	if is_instance_valid(_manager):
		_detail_status.text += "  /  " + ("当前已持有" if owned else ("当前可获得" if eligible else "当前不可获得"))
	var status_color := CrystalStyle.POSITIVE_SAGE.lerp(TEXT_PRIMARY, 0.30) if owned else (CrystalStyle.DUAL_BRONZE_RIM if eligible else (TEXT_SECONDARY if _discovered.has(card.id) else TEXT_MUTED))
	_detail_status.add_theme_color_override("font_color", status_color)
	_detail_body.text = card.description
	_requirements.text = "合成 / 获取前置\n" + "\n".join(CodexRequirements.describe(card, _manager, _catalog))


func _set_page(index: int, move_focus: bool = true) -> void:
	_page = posmod(index, PAGE_NAMES.size())
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_selected = null
	_list_scroll.scroll_vertical = 0
	_detail_scroll.scroll_vertical = 0
	refresh()
	if move_focus:
		_tabs[_page].grab_focus()


func _scroll_detail(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_down"):
		_detail_scroll.scroll_vertical += 48
		_detail_scroll.accept_event()
	elif event.is_action_pressed(&"ui_up") and _detail_scroll.scroll_vertical > 0:
		_detail_scroll.scroll_vertical = maxi(0, _detail_scroll.scroll_vertical - 48)
		_detail_scroll.accept_event()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		_set_page(_page + (-1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1))
		get_viewport().set_input_as_handled()
