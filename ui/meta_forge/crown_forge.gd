class_name CrownForge
extends CanvasLayer
## Ultra-1 + Crystal Dual-Mirror Crown Forge (Perfection A <-> Wholeness B).
## Hades-inspired single-side focus list (R1-R8) + fixed Right Sacred Mirror Inspector
## with 3D-baked PBR icons for all currencies, attributes, and 16 mirror talents.
## All spending and side-flips route through MetaProgressionStore transactions.

signal closed

const BG_SLATE := Color("0a0c12")
const PANEL_SLATE := Color("12151e")
const INSET_SLATE := Color("0d1017")
const ROW_BORDER := Color("2b3140")

const OBSIDIAN_A := Color("151a25")
const OBSIDIAN_A_SEL := Color("1b2232")
const PLATINUM_EDGE := Color("e6eaf2")
const PLATINUM_TRIM := Color("9ba6ba")
const PLATINUM_MUTED := Color("697387")

const OBSIDIAN_B := Color("191325")
const OBSIDIAN_B_SEL := Color("221933")
const AMBER_VIOLET := Color("be8cff")
const AMBER_GOLD := Color("e6b65c")
const VIOLET_TRIM := Color("8d63c9")
const VIOLET_MUTED := Color("6f5d87")

const TEXT_BRIGHT := Color("f4f3ee")
const TEXT_BODY := Color("c8cdd8")
const TEXT_MUTED := Color("808899")
const TEXT_DORMANT := Color("676e7d")
const CRIMSON_SOFT := Color("e86d74")
const EMERALD_SOFT := Color("6dd6a3")
const CYAN_SOFT := Color("7ad8f5")

var store: MetaProgressionStore
var player: Player

# Graphical wallet & baseline stat pill references
var _will_pill: Dictionary = {}
var _anchor_pill: Dictionary = {}
var _hp_pill: Dictionary = {}
var _dust_pill: Dictionary = {}
var _reroll_pill: Dictionary = {}
var _door_pill: Dictionary = {}

# Synced plain-text readouts (kept hidden for lightweight telemetry/compatibility)
var _wallet: Label
var _slots: Label
var _notice: Label

# Pride narrative reaction banner
var _pride_banner: PanelContainer
var _pride_tag: Label
var _pride_label: Label
var _pride_accent: ColorRect

# Left 8-row single-side focus list
var _rows: Dictionary = {}
var _row_toggles: Dictionary = {}
var selected_row_id: String = "r1"

# Right fixed Sacred Mirror Inspector
var _detail_panel: PanelContainer
var _detail_accent: ColorRect
var _detail_icon_slot: Dictionary = {}
var _detail_row_tag: Label
var _detail_side_badge: Label
var _detail_title: Label
var _detail_en_title: Label
var _detail_pips: Label
var _detail_desc: Label
var _detail_cur_label: Label
var _detail_cur_chips: HBoxContainer
var _detail_arrow_label: Label
var _detail_next_label: Label
var _detail_next_chips: HBoxContainer
var _detail_cost_holder: HBoxContainer
var _detail_upgrade_btn: Button
var _detail_ladder_box: HBoxContainer

# Opposite dormant side preview inside right inspector
var _dormant_panel: PanelContainer
var _dormant_header: Label
var _dormant_icon_slot: Dictionary = {}
var _dormant_title: Label
var _dormant_rank: Label
var _dormant_bonus_box: HBoxContainer
var _dormant_desc: Label
var _dormant_flip_btn: Button

var _was_paused := false
var _previous_mouse := Input.MOUSE_MODE_VISIBLE
var _closed := false
var _close_finished := false
var _showing_pride_reaction := false
var _motion: CrystalModalMotion


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_was_paused = get_tree().paused
	_previous_mouse = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build()
	if _motion != null:
		var stagger: Array = []
		for row_id in MetaProgressionStore.MIRROR_ROW_IDS:
			if _rows.has(row_id) and _rows[row_id].has("panel"):
				stagger.append(_rows[row_id]["panel"])
		if is_instance_valid(_detail_panel):
			stagger.append(_detail_panel)
		_motion.play_open(stagger)


func setup(value: MetaProgressionStore, owner_player: Player = null) -> void:
	if is_instance_valid(store):
		if store.changed.is_connected(_refresh):
			store.changed.disconnect(_refresh)
		if store.mirror_b_first_flipped.is_connected(_on_pride_b_first_flipped):
			store.mirror_b_first_flipped.disconnect(_on_pride_b_first_flipped)
	store = value
	player = owner_player
	if is_instance_valid(store):
		store.changed.connect(_refresh)
		store.mirror_b_first_flipped.connect(_on_pride_b_first_flipped)
		if is_instance_valid(player):
			store.apply_to_player(player)
	_refresh()


func select_row(row_id: String) -> void:
	if not MetaProgressionStore.MIRROR_ROWS.has(row_id):
		return
	if selected_row_id == row_id:
		_refresh_detail_panel()
		return
	selected_row_id = row_id
	_refresh_row_selection_styles()
	_refresh_detail_panel()


func get_active_upgrade_button(row_id: String) -> Button:
	if _rows.has(row_id):
		return _rows[row_id]["upgrade_btn"] as Button
	return null


func _sharp_box(bg: Color, border: Color, border_w: int = 1, pad_x: int = 10, pad_y: int = 6,
		shadow_offset: Vector2 = Vector2.ZERO, top_border_w: int = -1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	if top_border_w >= 0:
		s.border_width_top = top_border_w
	s.set_corner_radius_all(0)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	if shadow_offset != Vector2.ZERO:
		s.shadow_color = Color(0.015, 0.018, 0.028, 0.88)
		s.shadow_size = 1
		s.shadow_offset = shadow_offset
	return s


func _style_crystal_button(btn: Button, bg: Color, hover_bg: Color, border: Color,
		hover_border: Color, text_col: Color, font_size: int = 13, pad_x: int = 8, pad_y: int = 4) -> void:
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var normal := _sharp_box(bg, border, 1, pad_x, pad_y)
	var hover := _sharp_box(hover_bg, hover_border, 1, pad_x, pad_y)
	var pressed := _sharp_box(bg.darkened(0.22), hover_border, 1, pad_x, pad_y)
	var disabled := _sharp_box(Color("11131a"), Color("242834"), 1, pad_x, pad_y)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", TEXT_BRIGHT)
	btn.add_theme_color_override("font_focus_color", TEXT_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", AMBER_GOLD)
	btn.add_theme_color_override("font_disabled_color", Color("585f6e"))
	btn.add_theme_font_override("font", CrystalStyle.font_mono(700))
	btn.add_theme_font_size_override("font_size", font_size)


func _build() -> void:
	var shade := ColorRect.new()
	shade.color = BG_SLATE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 14)
	CrystalStyle.apply_theme(margin)
	add_child(margin)
	_motion = CrystalModalMotion.create(self, shade, margin)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	# 1. Header bar: Title + Graphical Currency & Baseline Stat Badges
	root.add_child(_build_header())

	# 2. Compact Pride whisper / B-side reaction strip
	root.add_child(_build_pride_banner())

	# 3. Main Hades-style Split Workspace: Left 8-Row Single-Side List | Right Sacred Mirror Inspector
	var workspace := HBoxContainer.new()
	workspace.name = "MirrorWorkspace"
	workspace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace.add_theme_constant_override("separation", 18)
	root.add_child(workspace)

	workspace.add_child(_build_left_list())
	workspace.add_child(_build_right_inspector())

	# 4. Footer bar
	root.add_child(_build_footer())

	_wire_focus_neighbors()


func _build_header() -> HBoxContainer:
	var header := HBoxContainer.new()
	header.name = "HeaderBar"
	header.add_theme_constant_override("separation", 16)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.alignment = BoxContainer.ALIGNMENT_CENTER
	title_col.add_theme_constant_override("separation", 2)
	header.add_child(title_col)

	var eye := CrystalStyle.make_etched_label("THE CROWN'S DUAL MIRROR   //   PERFECTION ↔ WHOLENESS", 12, AMBER_GOLD, 700, true, 2)
	title_col.add_child(eye)
	var heading := CrystalStyle.make_etched_label("皇冠双态圣镜", 30, TEXT_BRIGHT, 800, false, 3)
	title_col.add_child(heading)

	# Right graphical wallet + run baseline stats stack
	var hud_col := VBoxContainer.new()
	hud_col.name = "GraphicalWalletColumn"
	hud_col.alignment = BoxContainer.ALIGNMENT_CENTER
	hud_col.add_theme_constant_override("separation", 6)
	header.add_child(hud_col)

	var currency_row := HBoxContainer.new()
	currency_row.name = "CurrencyBar"
	currency_row.alignment = BoxContainer.ALIGNMENT_END
	currency_row.add_theme_constant_override("separation", 10)
	hud_col.add_child(currency_row)

	_will_pill = CrystalIconBadge.make_stat_pill(
		"will_shard", "0", TEXT_BRIGHT, Color("151724"), Color("6c5299"),
		"意志碎屑：用于锻造圣镜天赋", 28, 22, 12, 4
	)
	currency_row.add_child(_will_pill.panel)

	_anchor_pill = CrystalIconBadge.make_stat_pill(
		"reality_anchor", "0", AMBER_GOLD, Color("171620"), AMBER_GOLD,
		"现实锚点：用于锻造高阶核心天赋", 28, 22, 12, 4
	)
	currency_row.add_child(_anchor_pill.panel)

	var stats_row := HBoxContainer.new()
	stats_row.name = "RunBaselineStatsBar"
	stats_row.alignment = BoxContainer.ALIGNMENT_END
	stats_row.add_theme_constant_override("separation", 8)
	hud_col.add_child(stats_row)

	_hp_pill = CrystalIconBadge.make_stat_pill(
		"vitality_heart", "100", Color("f2b8bc"), INSET_SLATE, Color("4d282e"),
		"开局初始最大生命", 18, 14, 8, 3
	)
	stats_row.add_child(_hp_pill.panel)

	_dust_pill = CrystalIconBadge.make_stat_pill(
		"mind_dust", "+0", Color("f2d28c"), INSET_SLATE, Color("544527"),
		"开局自带思绪尘", 18, 14, 8, 3
	)
	stats_row.add_child(_dust_pill.panel)

	_reroll_pill = CrystalIconBadge.make_stat_pill(
		"reroll_die", "0", PLATINUM_EDGE, INSET_SLATE, Color("3c4557"),
		"每局自带选牌骰子", 18, 14, 8, 3
	)
	stats_row.add_child(_reroll_pill.panel)

	_door_pill = CrystalIconBadge.make_stat_pill(
		"door_die", "0", AMBER_VIOLET, INSET_SLATE, Color("443361"),
		"每局自带门扉骰子", 18, 14, 8, 3
	)
	stats_row.add_child(_door_pill.panel)

	# Hidden compatibility telemetry labels (never rendered as text walls)
	_wallet = Label.new()
	_wallet.visible = false
	hud_col.add_child(_wallet)
	_slots = Label.new()
	_slots.visible = false
	hud_col.add_child(_slots)

	return header


func _build_pride_banner() -> PanelContainer:
	_pride_banner = PanelContainer.new()
	_pride_banner.name = "PrideReactionBanner"
	_pride_banner.add_theme_stylebox_override("panel", _sharp_box(Color("12141c"), ROW_BORDER, 1, 0, 0))

	var pride_row := HBoxContainer.new()
	pride_row.add_theme_constant_override("separation", 0)
	_pride_banner.add_child(pride_row)

	_pride_accent = ColorRect.new()
	_pride_accent.color = PLATINUM_TRIM
	_pride_accent.custom_minimum_size = Vector2(4, 34)
	pride_row.add_child(_pride_accent)

	var pride_pad := MarginContainer.new()
	pride_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pride_pad.add_theme_constant_override("margin_left", 14)
	pride_pad.add_theme_constant_override("margin_right", 14)
	pride_pad.add_theme_constant_override("margin_top", 6)
	pride_pad.add_theme_constant_override("margin_bottom", 6)
	pride_row.add_child(pride_pad)

	var pride_inner := HBoxContainer.new()
	pride_inner.add_theme_constant_override("separation", 14)
	pride_pad.add_child(pride_inner)

	_pride_tag = CrystalStyle.make_etched_label("PRIDE  //  圣镜双态", 13, AMBER_GOLD, 800, true, 1)
	_pride_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pride_inner.add_child(_pride_tag)

	_pride_label = CrystalStyle.make_etched_label(
		"点按行首晶钮免费翻转白金律令（A）与琥珀裂隙（B），双面等级独立保存；悬停或点选行查看右侧圣镜详览。",
		13, TEXT_BODY, 500
	)
	_pride_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pride_label.clip_text = true
	_pride_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	pride_inner.add_child(_pride_label)

	return _pride_banner


func _build_left_list() -> VBoxContainer:
	var left_col := VBoxContainer.new()
	left_col.name = "LeftMirrorList"
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 1.62
	left_col.add_theme_constant_override("separation", 6)

	# Compact column legend
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 10)
	left_col.add_child(legend)

	var leg_flip := CrystalStyle.make_etched_label("A ↔ B", 12, AMBER_GOLD, 700, true, 1)
	leg_flip.custom_minimum_size = Vector2(78, 18)
	leg_flip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.add_child(leg_flip)

	var leg_talent := CrystalStyle.make_etched_label("当前激活圣镜天赋（8 行单面聚焦）", 12, PLATINUM_TRIM, 700, true, 1)
	leg_talent.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legend.add_child(leg_talent)

	var leg_bonus := CrystalStyle.make_etched_label("核心加成", 12, PLATINUM_MUTED, 700, true, 1)
	leg_bonus.custom_minimum_size = Vector2(146, 18)
	leg_bonus.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	legend.add_child(leg_bonus)

	var leg_forge := CrystalStyle.make_etched_label("锻造消耗", 12, AMBER_GOLD, 700, true, 1)
	leg_forge.custom_minimum_size = Vector2(142, 18)
	leg_forge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.add_child(leg_forge)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_col.add_child(scroll)

	var rows_box := VBoxContainer.new()
	rows_box.name = "MirrorRows"
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_box.add_theme_constant_override("separation", 6)
	scroll.add_child(rows_box)

	for row_id in MetaProgressionStore.MIRROR_ROW_IDS:
		rows_box.add_child(_build_focus_row(row_id))

	return left_col


func _build_focus_row(row_id: String) -> PanelContainer:
	var row_spec: Dictionary = MetaProgressionStore.MIRROR_ROWS[row_id]
	var panel := PanelContainer.new()
	panel.name = "Row_%s" % row_id.to_upper()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0, 66)
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override("panel", _sharp_box(OBSIDIAN_A, ROW_BORDER, 1, 0, 0))
	panel.mouse_entered.connect(select_row.bind(row_id))
	panel.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			select_row(row_id)
	)

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 0)
	split.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(split)

	# Selection / side temperature accent bar on far left
	var accent_bar := ColorRect.new()
	accent_bar.custom_minimum_size = Vector2(4, 0)
	accent_bar.color = PLATINUM_EDGE
	accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(accent_bar)

	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 8)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 5)
	pad.add_theme_constant_override("margin_bottom", 5)
	pad.mouse_filter = Control.MOUSE_FILTER_PASS
	split.add_child(pad)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.mouse_filter = Control.MOUSE_FILTER_PASS
	pad.add_child(hbox)

	# Element 1: Prominent A <-> B flip crystal button
	var toggle := Button.new()
	toggle.name = "Toggle_%s" % row_id.to_upper()
	toggle.custom_minimum_size = Vector2(74, 52)
	toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toggle.pressed.connect(_toggle_row.bind(row_id))
	toggle.mouse_entered.connect(select_row.bind(row_id))
	toggle.focus_entered.connect(select_row.bind(row_id))
	_row_toggles[row_id] = toggle
	hbox.add_child(toggle)

	# Element 2: 52x52 3D-rendered talent icon inside obsidian kintsugi beveled slot
	var icon_slot := CrystalIconBadge.make_icon_slot(
		CrystalIconBadge.mirror_icon_texture(str(row_spec["a"])),
		54, 46, Color("0c0f16"), PLATINUM_TRIM, 1, PLATINUM_EDGE
	)
	hbox.add_child(icon_slot.frame)

	# Element 3: Clean talent name + side chip + crystalline rank pips (zero prose!)
	var name_col := VBoxContainer.new()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.alignment = BoxContainer.ALIGNMENT_CENTER
	name_col.add_theme_constant_override("separation", 3)
	name_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(name_col)

	var name_top := HBoxContainer.new()
	name_top.add_theme_constant_override("separation", 8)
	name_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_col.add_child(name_top)

	var title_lbl := CrystalStyle.make_etched_label("", 18, TEXT_BRIGHT, 800)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_top.add_child(title_lbl)

	var side_chip := CrystalStyle.make_etched_label("A", 11, PLATINUM_EDGE, 800, true, 1)
	side_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	side_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_top.add_child(side_chip)

	var pips_lbl := CrystalStyle.make_etched_label("◇◇◇ 0/3", 13, PLATINUM_TRIM, 700, true, 1)
	pips_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_col.add_child(pips_lbl)

	# Element 4: Big intuitive graphical core bonus readout
	var bonus_wrap := HBoxContainer.new()
	bonus_wrap.custom_minimum_size = Vector2(146, 0)
	bonus_wrap.alignment = BoxContainer.ALIGNMENT_END
	bonus_wrap.add_theme_constant_override("separation", 8)
	bonus_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(bonus_wrap)

	# Element 5: Graphical upgrade button with embedded [shard icon] N (+ [anchor icon] M)
	var upgrade_btn := Button.new()
	upgrade_btn.name = "Upgrade_%s" % row_id.to_upper()
	upgrade_btn.custom_minimum_size = Vector2(142, 48)
	upgrade_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	upgrade_btn.pressed.connect(_purchase_row.bind(row_id))
	upgrade_btn.mouse_entered.connect(select_row.bind(row_id))
	upgrade_btn.focus_entered.connect(select_row.bind(row_id))
	hbox.add_child(upgrade_btn)

	var btn_center := CenterContainer.new()
	btn_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	btn_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	upgrade_btn.add_child(btn_center)

	var btn_content := HBoxContainer.new()
	btn_content.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_content.add_theme_constant_override("separation", 6)
	btn_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_center.add_child(btn_content)

	_rows[row_id] = {
		"panel": panel,
		"accent": accent_bar,
		"toggle": toggle,
		"icon_slot": icon_slot,
		"title": title_lbl,
		"side_chip": side_chip,
		"pips": pips_lbl,
		"bonus_box": bonus_wrap,
		"upgrade_btn": upgrade_btn,
		"btn_content": btn_content,
		"active_node_id": str(row_spec["a"]),
	}
	return panel


func _build_right_inspector() -> PanelContainer:
	_detail_panel = PanelContainer.new()
	_detail_panel.name = "MirrorDetailPanel"
	_detail_panel.custom_minimum_size = Vector2(396, 0)
	_detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_panel.size_flags_stretch_ratio = 1.0
	_detail_panel.add_theme_stylebox_override("panel", _sharp_box(PANEL_SLATE, PLATINUM_TRIM, 1, 0, 0, Vector2(3, 3)))

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	_detail_panel.add_child(outer)

	_detail_accent = ColorRect.new()
	_detail_accent.custom_minimum_size = Vector2(0, 4)
	_detail_accent.color = PLATINUM_EDGE
	outer.add_child(_detail_accent)

	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 18)
	pad.add_theme_constant_override("margin_right", 18)
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_theme_constant_override("margin_bottom", 14)
	outer.add_child(pad)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	pad.add_child(body)

	# Hero Header: Large 112x112 3D icon showcase + Title & Rank
	var hero := HBoxContainer.new()
	hero.add_theme_constant_override("separation", 16)
	body.add_child(hero)

	_detail_icon_slot = CrystalIconBadge.make_icon_slot(
		null, 112, 98, Color("0b0d14"), PLATINUM_EDGE, 2, AMBER_GOLD
	)
	hero.add_child(_detail_icon_slot.frame)

	var hero_meta := VBoxContainer.new()
	hero_meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_meta.alignment = BoxContainer.ALIGNMENT_CENTER
	hero_meta.add_theme_constant_override("separation", 4)
	hero.add_child(hero_meta)

	var tag_row := HBoxContainer.new()
	tag_row.add_theme_constant_override("separation", 8)
	hero_meta.add_child(tag_row)

	_detail_row_tag = CrystalStyle.make_etched_label("R1 · 核心输出", 12, AMBER_GOLD, 800, true, 1)
	tag_row.add_child(_detail_row_tag)

	_detail_side_badge = CrystalStyle.make_etched_label("白金律令 A", 12, PLATINUM_EDGE, 800, true, 1)
	tag_row.add_child(_detail_side_badge)

	_detail_title = CrystalStyle.make_etched_label("无瑕锋芒", 24, TEXT_BRIGHT, 800)
	hero_meta.add_child(_detail_title)

	_detail_en_title = CrystalStyle.make_etched_label("FLAWLESS EDGE", 11, TEXT_MUTED, 700, true, 2)
	hero_meta.add_child(_detail_en_title)

	_detail_pips = CrystalStyle.make_etched_label("◇◇◇ 0/3", 15, PLATINUM_EDGE, 700, true, 1)
	hero_meta.add_child(_detail_pips)

	# Full Mechanism Description Inset
	var desc_panel := PanelContainer.new()
	desc_panel.add_theme_stylebox_override("panel", _sharp_box(INSET_SLATE, ROW_BORDER, 1, 14, 10))
	body.add_child(desc_panel)

	var desc_col := VBoxContainer.new()
	desc_col.add_theme_constant_override("separation", 4)
	desc_panel.add_child(desc_col)

	var desc_hdr := CrystalStyle.make_etched_label("圣镜机制", 11, TEXT_MUTED, 700, true, 2)
	desc_col.add_child(desc_hdr)

	_detail_desc = CrystalStyle.make_etched_label("", 15, TEXT_BODY, 500)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_col.add_child(_detail_desc)

	# Current -> Next Level Comparison Box + Direct Forge CTA
	var prog_panel := PanelContainer.new()
	prog_panel.add_theme_stylebox_override("panel", _sharp_box(INSET_SLATE, ROW_BORDER, 1, 14, 10))
	body.add_child(prog_panel)

	var prog_col := VBoxContainer.new()
	prog_col.add_theme_constant_override("separation", 8)
	prog_panel.add_child(prog_col)

	var prog_hdr := CrystalStyle.make_etched_label("阶位对比与锻造", 11, AMBER_GOLD, 700, true, 2)
	prog_col.add_child(prog_hdr)

	var cmp_row := HBoxContainer.new()
	cmp_row.add_theme_constant_override("separation", 10)
	cmp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	prog_col.add_child(cmp_row)

	var cur_box := VBoxContainer.new()
	cur_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cur_box.add_theme_constant_override("separation", 3)
	cmp_row.add_child(cur_box)
	_detail_cur_label = CrystalStyle.make_etched_label("当前 Lv.0", 11, TEXT_MUTED, 700, true, 1)
	cur_box.add_child(_detail_cur_label)
	_detail_cur_chips = HBoxContainer.new()
	_detail_cur_chips.add_theme_constant_override("separation", 6)
	cur_box.add_child(_detail_cur_chips)

	_detail_arrow_label = CrystalStyle.make_etched_label("→", 20, AMBER_GOLD, 800, true, 0)
	cmp_row.add_child(_detail_arrow_label)

	var next_box := VBoxContainer.new()
	next_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_box.add_theme_constant_override("separation", 3)
	cmp_row.add_child(next_box)
	_detail_next_label = CrystalStyle.make_etched_label("下一阶 Lv.1", 11, AMBER_GOLD, 700, true, 1)
	next_box.add_child(_detail_next_label)
	_detail_next_chips = HBoxContainer.new()
	_detail_next_chips.add_theme_constant_override("separation", 6)
	next_box.add_child(_detail_next_chips)

	var forge_row := HBoxContainer.new()
	forge_row.add_theme_constant_override("separation", 12)
	forge_row.alignment = BoxContainer.ALIGNMENT_CENTER
	prog_col.add_child(forge_row)

	_detail_cost_holder = HBoxContainer.new()
	_detail_cost_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_cost_holder.add_theme_constant_override("separation", 8)
	forge_row.add_child(_detail_cost_holder)

	_detail_upgrade_btn = Button.new()
	_detail_upgrade_btn.name = "DetailUpgradeButton"
	_detail_upgrade_btn.custom_minimum_size = Vector2(132, 38)
	_detail_upgrade_btn.pressed.connect(func() -> void: _purchase_row(selected_row_id))
	forge_row.add_child(_detail_upgrade_btn)

	# Full Rank Ladder strip (Lv.1..max_rank at a glance)
	var ladder_panel := PanelContainer.new()
	ladder_panel.add_theme_stylebox_override("panel", _sharp_box(INSET_SLATE, ROW_BORDER, 1, 14, 10))
	body.add_child(ladder_panel)

	var ladder_col := VBoxContainer.new()
	ladder_col.add_theme_constant_override("separation", 6)
	ladder_panel.add_child(ladder_col)

	var ladder_hdr := CrystalStyle.make_etched_label("全阶位刻度", 11, TEXT_MUTED, 700, true, 2)
	ladder_col.add_child(ladder_hdr)

	_detail_ladder_box = HBoxContainer.new()
	_detail_ladder_box.add_theme_constant_override("separation", 6)
	ladder_col.add_child(_detail_ladder_box)

	# Push dormant opposite-side preview cleanly to bottom of inspector
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(spacer)

	# Dormant Opposite-Side Preview Card
	_dormant_panel = PanelContainer.new()
	_dormant_panel.name = "DormantPreviewPanel"
	_dormant_panel.add_theme_stylebox_override("panel", _sharp_box(Color("0f0e17"), Color("342947"), 1, 14, 10))
	body.add_child(_dormant_panel)

	var dormant_col := VBoxContainer.new()
	dormant_col.add_theme_constant_override("separation", 8)
	_dormant_panel.add_child(dormant_col)

	var dorm_top := HBoxContainer.new()
	dorm_top.add_theme_constant_override("separation", 8)
	dormant_col.add_child(dorm_top)

	_dormant_header = CrystalStyle.make_etched_label("休眠对立面 · 琥珀裂隙 B", 11, AMBER_VIOLET, 800, true, 1)
	_dormant_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dorm_top.add_child(_dormant_header)

	_dormant_rank = CrystalStyle.make_etched_label("Lv.0/3", 12, TEXT_MUTED, 700, true, 1)
	dorm_top.add_child(_dormant_rank)

	var dorm_row := HBoxContainer.new()
	dorm_row.add_theme_constant_override("separation", 12)
	dorm_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dormant_col.add_child(dorm_row)

	_dormant_icon_slot = CrystalIconBadge.make_icon_slot(
		null, 48, 40, Color("0b0c12"), Color("43355c"), 1, VIOLET_MUTED
	)
	dorm_row.add_child(_dormant_icon_slot.frame)

	var dorm_info := VBoxContainer.new()
	dorm_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dorm_info.add_theme_constant_override("separation", 3)
	dorm_row.add_child(dorm_info)

	_dormant_title = CrystalStyle.make_etched_label("伤痕共振", 16, TEXT_BODY, 800)
	dorm_info.add_child(_dormant_title)

	_dormant_bonus_box = HBoxContainer.new()
	_dormant_bonus_box.add_theme_constant_override("separation", 6)
	dorm_info.add_child(_dormant_bonus_box)

	_dormant_flip_btn = Button.new()
	_dormant_flip_btn.name = "DetailFlipButton"
	_dormant_flip_btn.text = "翻转至此面 ⇄"
	_dormant_flip_btn.custom_minimum_size = Vector2(118, 38)
	_dormant_flip_btn.pressed.connect(func() -> void: _toggle_row(selected_row_id))
	dorm_row.add_child(_dormant_flip_btn)

	_dormant_desc = CrystalStyle.make_etched_label("", 12, TEXT_MUTED, 500)
	_dormant_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dormant_col.add_child(_dormant_desc)

	return _detail_panel


func _build_footer() -> HBoxContainer:
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)

	var notice_panel := PanelContainer.new()
	notice_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notice_panel.add_theme_stylebox_override("panel", _sharp_box(Color("10131b"), ROW_BORDER, 1, 14, 7))
	footer.add_child(notice_panel)

	_notice = CrystalStyle.make_etched_label("锻造与翻转裂镜立即原子落盘。每行仅当前激活面在战局中生效。", 14, TEXT_BODY, 500)
	_notice.clip_text = true
	_notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	notice_panel.add_child(_notice)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "返回静滞之门   /   ESC"
	close_btn.custom_minimum_size = Vector2(248, 40)
	_style_crystal_button(close_btn, Color("1d222e"), Color("2a3142"), PLATINUM_TRIM, PLATINUM_EDGE, TEXT_BRIGHT, 14, 16, 6)
	close_btn.pressed.connect(close)
	footer.add_child(close_btn)
	return footer


func _wire_focus_neighbors() -> void:
	var ids := MetaProgressionStore.MIRROR_ROW_IDS
	for i in ids.size():
		var row_id := ids[i]
		var prev_id := ids[(i - 1 + ids.size()) % ids.size()]
		var next_id := ids[(i + 1) % ids.size()]
		var toggle := _rows[row_id]["toggle"] as Button
		var upg := _rows[row_id]["upgrade_btn"] as Button
		var prev_toggle := _rows[prev_id]["toggle"] as Button
		var next_toggle := _rows[next_id]["toggle"] as Button
		var prev_upg := _rows[prev_id]["upgrade_btn"] as Button
		var next_upg := _rows[next_id]["upgrade_btn"] as Button

		toggle.focus_neighbor_top = toggle.get_path_to(prev_toggle)
		toggle.focus_neighbor_bottom = toggle.get_path_to(next_toggle)
		toggle.focus_neighbor_right = toggle.get_path_to(upg)
		upg.focus_neighbor_top = upg.get_path_to(prev_upg)
		upg.focus_neighbor_bottom = upg.get_path_to(next_upg)
		upg.focus_neighbor_left = upg.get_path_to(toggle)


func _rank_pips(rank: int, max_rank: int) -> String:
	var out := ""
	for i in max_rank:
		out += "◆" if i < rank else "◇"
	return "%s  %d/%d" % [out, rank, max_rank]


func _short_rank_value(node_id: String, rank: int) -> String:
	match node_id:
		"first_edge": return "+%d%%" % [0, 10, 20, 30][clampi(rank, 0, 3)]
		"scar_resonance": return "+%d%%" % [0, 4, 6, 8][clampi(rank, 0, 3)]
		"resolve": return "+%d" % (10 * rank)
		"breathing_mend": return "%d%%" % [0, 8, 14, 20, 26, 32][clampi(rank, 0, 5)]
		"defiance": return "×%d" % rank
		"stubborn_ember": return "1/房"
		"reflex": return "-25%/+1" if rank >= 3 else "-%d%%" % [0, 10, 18, 25][clampi(rank, 0, 3)]
		"unbalanced_counter": return "+%d%%" % [0, 25, 40, 55][clampi(rank, 0, 3)]
		"focus": return "+%d%%" % [0, 12, 24, 36][clampi(rank, 0, 3)]
		"emotion_confluence": return "+%d%%" % [40, 55, 70, 85][clampi(rank, 0, 3)]
		"order_ration": return "+%d" % [0, 40, 80, 120][clampi(rank, 0, 3)]
		"renunciation": return "+%d/+%d" % [[0, 15, 20, 25][clampi(rank, 0, 3)], [0, 45, 65, 85][clampi(rank, 0, 3)]]
		"edict_selection": return "+%d%%" % [0, 10, 20, 30][clampi(rank, 0, 3)]
		"twin_resonance": return "+%d%%" % [0, 8, 16, 24][clampi(rank, 0, 3)]
		"reroll": return "+%d 骰" % rank
		"reroute_authority": return "+%d 骰" % rank
	return "Lv.%d" % rank


func _bonus_chips_for(node_id: String, rank: int, active_tint: Color) -> Array:
	var dim := TEXT_MUTED
	var c := active_tint if rank > 0 else dim
	match node_id:
		"first_edge":
			var pct: int = [0, 10, 20, 30][clampi(rank, 0, 3)]
			return [{"text": "+%d%% 伤害" % pct, "icon": "shield_prism", "color": c}]
		"scar_resonance":
			var pct: int = [0, 4, 6, 8][clampi(rank, 0, 3)]
			return [{"text": "+%d%% 伤/暴" % pct, "icon": "vitality_heart", "color": CRIMSON_SOFT if rank > 0 else dim}]
		"resolve":
			return [{"text": "+%d" % (10 * rank), "icon": "vitality_heart", "color": CRIMSON_SOFT if rank > 0 else dim}]
		"breathing_mend":
			var pct: int = [0, 8, 14, 20, 26, 32][clampi(rank, 0, 5)]
			return [{"text": "+%d%% 回复" % pct, "icon": "vitality_heart", "color": EMERALD_SOFT if rank > 0 else dim}]
		"defiance":
			return [{"text": "×%d 抵御" % rank, "icon": "shield_prism", "color": CYAN_SOFT if rank > 0 else dim}]
		"stubborn_ember":
			return [{"text": ("%d/房 余息" % rank) if rank > 0 else "未解锁", "icon": "vitality_heart", "color": AMBER_GOLD if rank > 0 else dim}]
		"reflex":
			var cd: int = [0, 10, 18, 25][clampi(rank, 0, 3)]
			var out: Array = [{"text": "-%d%%" % cd, "icon": "dash_wing", "color": CYAN_SOFT if rank > 0 else dim}]
			if rank >= 3:
				out.append({"text": "+1", "icon": "dash_wing", "color": AMBER_GOLD})
			return out
		"unbalanced_counter":
			var dmg: int = [0, 25, 40, 55][clampi(rank, 0, 3)]
			return [{"text": "+%d%% 反击" % dmg, "icon": "dash_wing", "color": AMBER_GOLD if rank > 0 else dim}]
		"focus":
			var pct: int = [0, 12, 24, 36][clampi(rank, 0, 3)]
			return [{"text": "+%d%% 暴击" % pct, "color": c}]
		"emotion_confluence":
			var pct: int = [40, 55, 70, 85][clampi(rank, 0, 3)]
			return [{"text": "+%d%% 共鸣" % pct, "color": AMBER_VIOLET if rank > 0 else dim}]
		"order_ration":
			var dust: int = [0, 40, 80, 120][clampi(rank, 0, 3)]
			return [{"text": "+%d" % dust, "icon": "mind_dust", "color": AMBER_GOLD if rank > 0 else dim}]
		"renunciation":
			var hp_add: int = [0, 15, 20, 25][clampi(rank, 0, 3)]
			var dust: int = [0, 45, 65, 85][clampi(rank, 0, 3)]
			return [
				{"text": "+%d" % hp_add, "icon": "vitality_heart", "color": CRIMSON_SOFT if rank > 0 else dim},
				{"text": "+%d" % dust, "icon": "mind_dust", "color": AMBER_GOLD if rank > 0 else dim},
			]
		"edict_selection":
			var pct: int = [0, 10, 20, 30][clampi(rank, 0, 3)]
			return [{"text": "+%d%% 稀有" % pct, "color": PLATINUM_EDGE if rank > 0 else dim}]
		"twin_resonance":
			var pct: int = [0, 8, 16, 24][clampi(rank, 0, 3)]
			return [{"text": "+%d%% 双生" % pct, "color": AMBER_VIOLET if rank > 0 else dim}]
		"reroll":
			return [{"text": "+%d" % rank, "icon": "reroll_die", "color": PLATINUM_EDGE if rank > 0 else dim}]
		"reroute_authority":
			return [{"text": "+%d" % rank, "icon": "door_die", "color": AMBER_VIOLET if rank > 0 else dim}]
	return []


func _refresh() -> void:
	if not is_instance_valid(store):
		return

	# 1. Refresh graphical wallet & baseline stat badges
	(_will_pill.label as Label).text = str(store.will_shards)
	(_anchor_pill.label as Label).text = str(store.reality_anchors)
	(_hp_pill.label as Label).text = str(int(store.maximum_health()))
	(_dust_pill.label as Label).text = "+%d" % store.starting_mind_dust()
	(_reroll_pill.label as Label).text = str(store.starting_rerolls())
	(_door_pill.label as Label).text = str(store.starting_door_rerolls())

	_wallet.text = "意志碎屑 %d   //   现实锚点 %d" % [store.will_shards, store.reality_anchors]
	_slots.text = "初始生命 %d · 思绪尘 +%d · 选牌骰 %d · 门扉骰 %d" % [
		int(store.maximum_health()),
		store.starting_mind_dust(),
		store.starting_rerolls(),
		store.starting_door_rerolls(),
	]

	# 2. Refresh each of the 8 single-side focus rows
	for row_id in MetaProgressionStore.MIRROR_ROW_IDS:
		_refresh_row(row_id)

	# 3. Refresh right fixed Sacred Mirror Inspector
	_refresh_detail_panel()

	if store.load_status == "recovered_backup":
		_notice.text = "主存档校验失败，已读取上次有效备份。"
	elif store.load_status == "invalid":
		_notice.text = "存档校验失败；原文件已保留，锻造与翻转已锁定。"


func _refresh_row(row_id: String) -> void:
	if not _rows.has(row_id):
		return
	var row: Dictionary = _rows[row_id]
	var side := store.mirror_side(row_id)
	var is_b := side == "B"
	var active_id := store.active_node(row_id)
	row["active_node_id"] = active_id

	var spec: Dictionary = MetaProgressionStore.MIRROR_NODES[active_id]
	var raw_rank := store.raw_mirror_rank(active_id)
	var max_rank := int(spec["max_rank"])
	var is_maxed := raw_rank >= max_rank
	var blocker := store.purchase_mirror_blocker(active_id)
	var price := store.mirror_cost(active_id)

	# Flip button
	var toggle: Button = row["toggle"]
	if is_b:
		toggle.text = "%s\n⇄ B" % row_id.to_upper()
		_style_crystal_button(toggle, Color("26193b"), Color("382457"), AMBER_VIOLET, AMBER_GOLD, Color("f6ecff"), 13, 6, 4)
	else:
		toggle.text = "%s\nA ⇄" % row_id.to_upper()
		_style_crystal_button(toggle, Color("1a1f2b"), Color("2a3245"), PLATINUM_TRIM, PLATINUM_EDGE, PLATINUM_EDGE, 13, 6, 4)
	toggle.tooltip_text = "点击免费翻转 %s 至另一面（双面等级独立保存）" % row_id.to_upper()

	# 3D Icon Slot
	var icon_slot: Dictionary = row["icon_slot"]
	(icon_slot.icon as TextureRect).texture = CrystalIconBadge.mirror_icon_texture(active_id)
	var slot_border := AMBER_GOLD if is_maxed else (AMBER_VIOLET if is_b else PLATINUM_TRIM)
	var slot_accent := AMBER_GOLD if is_maxed else (AMBER_GOLD if is_b else PLATINUM_EDGE)
	var slot_bg := Color("1a1524") if is_b else Color("101520")
	(icon_slot.frame as PanelContainer).add_theme_stylebox_override(
		"panel", CrystalIconBadge.sharp_style(slot_bg, slot_border, 2 if is_maxed else 1, 0, 0, Vector2(2, 2))
	)
	(icon_slot.accent as ColorRect).color = slot_accent

	# Name & Rank Pips
	var title_lbl: Label = row["title"]
	title_lbl.text = str(spec["name"])
	title_lbl.add_theme_color_override("font_color", Color("f7edff") if is_b else TEXT_BRIGHT)

	var side_chip: Label = row["side_chip"]
	side_chip.text = "❖ B" if is_b else "◈ A"
	side_chip.add_theme_color_override("font_color", AMBER_GOLD if is_b else PLATINUM_TRIM)

	var pips_lbl: Label = row["pips"]
	pips_lbl.text = _rank_pips(raw_rank, max_rank)
	pips_lbl.add_theme_color_override("font_color", AMBER_GOLD if is_maxed else (AMBER_VIOLET if is_b else PLATINUM_EDGE))

	# Core graphical bonus readout
	var bonus_box: HBoxContainer = row["bonus_box"]
	var bonus_tint := AMBER_GOLD if is_b else PLATINUM_EDGE
	CrystalIconBadge.populate_bonus_chips(bonus_box, _bonus_chips_for(active_id, raw_rank, bonus_tint), 16, 20, bonus_tint)

	# Graphical Upgrade Button
	var upg: Button = row["upgrade_btn"]
	var btn_content: HBoxContainer = row["btn_content"]
	for child in btn_content.get_children():
		child.queue_free()

	upg.text = ""
	upg.disabled = not blocker.is_empty()
	if is_maxed:
		var max_lbl := CrystalStyle.make_etched_label("✦ 已满阶", 14, AMBER_GOLD, 800, true, 1)
		max_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn_content.add_child(max_lbl)
		upg.tooltip_text = "「%s」已满阶" % str(spec["name"])
		_style_crystal_button(upg, Color("1a1814"), Color("1a1814"), Color("786032"), AMBER_GOLD, AMBER_GOLD, 13, 6, 4)
	else:
		var can_afford := blocker.is_empty()
		var cost_text_col := TEXT_BRIGHT if can_afford else Color("8a6a70")
		var anchor_col := AMBER_GOLD if can_afford else Color("8a6a70")
		var cost_row := CrystalIconBadge.make_cost_row(price.x, price.y, 20, 16, cost_text_col, anchor_col)
		if not can_afford:
			cost_row.modulate = Color(1.0, 1.0, 1.0, 0.58)
		btn_content.add_child(cost_row)
		upg.tooltip_text = "锻造 Lv.%d 消耗：%d 意志碎屑%s%s" % [
			raw_rank + 1,
			price.x,
			(" + %d 现实锚点" % price.y) if price.y > 0 else "",
			("（%s）" % blocker) if not blocker.is_empty() else "",
		]
		if is_b:
			_style_crystal_button(upg, Color("291b42"), Color("3c2761"), AMBER_VIOLET, AMBER_GOLD, TEXT_BRIGHT, 13, 6, 4)
		else:
			_style_crystal_button(upg, Color("1d2433"), Color("2b354a"), PLATINUM_TRIM, PLATINUM_EDGE, TEXT_BRIGHT, 13, 6, 4)

	_apply_row_selection_style(row_id)


func _refresh_row_selection_styles() -> void:
	for row_id in MetaProgressionStore.MIRROR_ROW_IDS:
		_apply_row_selection_style(row_id)


func _apply_row_selection_style(row_id: String) -> void:
	if not is_instance_valid(store) or not _rows.has(row_id):
		return
	var row: Dictionary = _rows[row_id]
	var is_b := store.mirror_side(row_id) == "B"
	var selected := row_id == selected_row_id
	var panel: PanelContainer = row["panel"]
	var accent: ColorRect = row["accent"]

	if selected:
		var bg := OBSIDIAN_B_SEL if is_b else OBSIDIAN_A_SEL
		var border := AMBER_GOLD if is_b else PLATINUM_EDGE
		panel.add_theme_stylebox_override("panel", _sharp_box(bg, border, 2, 0, 0, Vector2(3, 3)))
		accent.color = AMBER_GOLD if is_b else PLATINUM_EDGE
		accent.custom_minimum_size = Vector2(5, 0)
	else:
		var bg := OBSIDIAN_B if is_b else OBSIDIAN_A
		var border := Color("3b2c57") if is_b else ROW_BORDER
		panel.add_theme_stylebox_override("panel", _sharp_box(bg, border, 1, 0, 0))
		accent.color = VIOLET_TRIM if is_b else PLATINUM_MUTED
		accent.custom_minimum_size = Vector2(3, 0)


func _refresh_detail_panel() -> void:
	if not is_instance_valid(store) or not is_instance_valid(_detail_panel):
		return
	var row_id := selected_row_id if MetaProgressionStore.MIRROR_ROWS.has(selected_row_id) else "r1"
	var row_spec: Dictionary = MetaProgressionStore.MIRROR_ROWS[row_id]
	var side := store.mirror_side(row_id)
	var is_b := side == "B"
	var active_id := str(row_spec["b"] if is_b else row_spec["a"])
	var dormant_id := str(row_spec["a"] if is_b else row_spec["b"])

	var spec: Dictionary = MetaProgressionStore.MIRROR_NODES[active_id]
	var raw_rank := store.raw_mirror_rank(active_id)
	var max_rank := int(spec["max_rank"])
	var is_maxed := raw_rank >= max_rank
	var blocker := store.purchase_mirror_blocker(active_id)
	var price := store.mirror_cost(active_id)

	# Panel framing & temperature
	var panel_border := AMBER_VIOLET if is_b else PLATINUM_TRIM
	var panel_bg := Color("161220") if is_b else PANEL_SLATE
	_detail_panel.add_theme_stylebox_override("panel", _sharp_box(panel_bg, panel_border, 1, 0, 0, Vector2(3, 3)))
	_detail_accent.color = AMBER_GOLD if is_b else PLATINUM_EDGE

	# Hero 96px 3D Icon Showcase
	(_detail_icon_slot.icon as TextureRect).texture = CrystalIconBadge.mirror_icon_texture(active_id)
	var hero_border := AMBER_GOLD if is_maxed else (AMBER_VIOLET if is_b else PLATINUM_EDGE)
	(_detail_icon_slot.frame as PanelContainer).add_theme_stylebox_override(
		"panel", CrystalIconBadge.sharp_style(Color("0b0d14"), hero_border, 2, 0, 0, Vector2(3, 3))
	)
	(_detail_icon_slot.accent as ColorRect).color = AMBER_GOLD if (is_b or is_maxed) else PLATINUM_EDGE

	_detail_row_tag.text = "%s · %s" % [row_id.to_upper(), str(row_spec["title"])]
	_detail_side_badge.text = "❖ 琥珀裂隙面 · B" if is_b else "◈ 白金律令面 · A"
	_detail_side_badge.add_theme_color_override("font_color", AMBER_VIOLET if is_b else PLATINUM_EDGE)
	_detail_title.text = str(spec["name"])
	_detail_title.add_theme_color_override("font_color", Color("f7edff") if is_b else TEXT_BRIGHT)
	_detail_en_title.text = str(spec["en_name"])
	_detail_pips.text = _rank_pips(raw_rank, max_rank)
	_detail_pips.add_theme_color_override("font_color", AMBER_GOLD if is_maxed else (AMBER_VIOLET if is_b else PLATINUM_EDGE))

	# Mechanism description
	_detail_desc.text = store.describe(active_id)

	# Current -> Next Level Comparison
	var bonus_tint := AMBER_GOLD if is_b else PLATINUM_EDGE
	_detail_cur_label.text = "当前 Lv.%d" % raw_rank
	CrystalIconBadge.populate_bonus_chips(_detail_cur_chips, _bonus_chips_for(active_id, raw_rank, bonus_tint), 15, 18, bonus_tint)

	if is_maxed:
		_detail_arrow_label.visible = false
		_detail_next_label.text = "至臻满阶"
		_detail_next_label.add_theme_color_override("font_color", AMBER_GOLD)
		CrystalIconBadge.populate_bonus_chips(_detail_next_chips, [{"text": "✦ MAX", "color": AMBER_GOLD}], 15, 18, AMBER_GOLD)
	else:
		_detail_arrow_label.visible = true
		_detail_next_label.text = "下一阶 Lv.%d" % (raw_rank + 1)
		_detail_next_label.add_theme_color_override("font_color", AMBER_GOLD)
		CrystalIconBadge.populate_bonus_chips(_detail_next_chips, _bonus_chips_for(active_id, raw_rank + 1, AMBER_GOLD), 15, 18, AMBER_GOLD)

	# Cost & Direct Upgrade CTA inside inspector
	for child in _detail_cost_holder.get_children():
		child.queue_free()
	if is_maxed:
		var done_lbl := CrystalStyle.make_etched_label("已达最高阶位", 13, AMBER_GOLD, 700, true, 1)
		_detail_cost_holder.add_child(done_lbl)
		_detail_upgrade_btn.text = "✦ 已满阶"
		_detail_upgrade_btn.disabled = true
		_style_crystal_button(_detail_upgrade_btn, Color("191714"), Color("191714"), Color("6e5932"), AMBER_GOLD, AMBER_GOLD, 13, 10, 5)
	else:
		var cost_lbl := CrystalStyle.make_etched_label("消耗", 12, TEXT_MUTED, 700, true, 1)
		cost_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_detail_cost_holder.add_child(cost_lbl)
		_detail_cost_holder.add_child(CrystalIconBadge.make_cost_row(price.x, price.y, 20, 16, TEXT_BRIGHT, AMBER_GOLD))
		_detail_upgrade_btn.text = ("锻造 Lv.%d" % (raw_rank + 1)) if blocker.is_empty() else blocker
		_detail_upgrade_btn.disabled = not blocker.is_empty()
		if is_b:
			_style_crystal_button(_detail_upgrade_btn, Color("2d1e48"), Color("412b69"), AMBER_VIOLET, AMBER_GOLD, TEXT_BRIGHT, 13, 10, 5)
		else:
			_style_crystal_button(_detail_upgrade_btn, Color("1f2838"), Color("2f3b54"), PLATINUM_TRIM, PLATINUM_EDGE, TEXT_BRIGHT, 13, 10, 5)

	# Full Rank Ladder tiles (Lv.1..max_rank)
	if is_instance_valid(_detail_ladder_box):
		for child in _detail_ladder_box.get_children():
			child.queue_free()
		for lv in range(1, max_rank + 1):
			var reached := raw_rank >= lv
			var is_cur := raw_rank == lv
			var cell := PanelContainer.new()
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var c_bg := Color("241b35") if (is_cur and is_b) else (Color("1b2434") if is_cur else Color("0c0e14"))
			var c_border := AMBER_GOLD if is_cur else ((VIOLET_TRIM if is_b else PLATINUM_MUTED) if reached else Color("242936"))
			cell.add_theme_stylebox_override("panel", _sharp_box(c_bg, c_border, 1, 6, 5))
			var col := VBoxContainer.new()
			col.alignment = BoxContainer.ALIGNMENT_CENTER
			col.add_theme_constant_override("separation", 2)
			cell.add_child(col)
			var lv_lbl := CrystalStyle.make_etched_label("Lv.%d" % lv, 11, AMBER_GOLD if is_cur else (TEXT_BODY if reached else TEXT_MUTED), 700, true, 1)
			lv_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			col.add_child(lv_lbl)
			var val_lbl := CrystalStyle.make_etched_label(_short_rank_value(active_id, lv), 13, TEXT_BRIGHT if reached else TEXT_MUTED, 800, true, 1)
			val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			col.add_child(val_lbl)
			_detail_ladder_box.add_child(cell)

	# Dormant Opposite-Side Preview Card
	var d_spec: Dictionary = MetaProgressionStore.MIRROR_NODES[dormant_id]
	var d_is_b := not is_b
	var d_rank := store.raw_mirror_rank(dormant_id)
	var d_max := int(d_spec["max_rank"])
	_dormant_panel.add_theme_stylebox_override(
		"panel", _sharp_box(Color("110e1a") if d_is_b else Color("0f131b"), Color("3d2f59") if d_is_b else Color("2f3747"), 1, 14, 10)
	)
	_dormant_header.text = "休眠对立面 · %s" % ("琥珀裂隙 B" if d_is_b else "白金律令 A")
	_dormant_header.add_theme_color_override("font_color", AMBER_VIOLET if d_is_b else PLATINUM_TRIM)
	_dormant_rank.text = "已存 Lv.%d/%d" % [d_rank, d_max]
	(_dormant_icon_slot.icon as TextureRect).texture = CrystalIconBadge.mirror_icon_texture(dormant_id)
	(_dormant_icon_slot.accent as ColorRect).color = VIOLET_TRIM if d_is_b else PLATINUM_MUTED
	_dormant_title.text = str(d_spec["name"])
	var d_preview_rank := d_rank if d_rank > 0 else 1
	var d_tint := AMBER_VIOLET if d_is_b else PLATINUM_TRIM
	CrystalIconBadge.populate_bonus_chips(_dormant_bonus_box, _bonus_chips_for(dormant_id, d_preview_rank, d_tint), 13, 16, d_tint)
	if is_instance_valid(_dormant_desc):
		_dormant_desc.text = store.describe(dormant_id)
	if d_is_b:
		_style_crystal_button(_dormant_flip_btn, Color("221636"), Color("352154"), VIOLET_TRIM, AMBER_GOLD, Color("f0e2ff"), 12, 8, 5)
	else:
		_style_crystal_button(_dormant_flip_btn, Color("181e29"), Color("252e40"), PLATINUM_MUTED, PLATINUM_EDGE, PLATINUM_EDGE, 12, 8, 5)


func _purchase_row(row_id: String) -> void:
	if not is_instance_valid(store) or not MetaProgressionStore.MIRROR_ROWS.has(row_id):
		return
	select_row(row_id)
	var active_id := store.active_node(row_id)
	_purchase(active_id)


func _purchase(node_id: String) -> void:
	if not is_instance_valid(store):
		return
	if store.purchase_mirror(node_id):
		var spec: Dictionary = MetaProgressionStore.MIRROR_NODES[node_id]
		var side_label := "裂隙面 B" if str(spec["side"]) == "B" else "律令面 A"
		_notice.text = "已锻造「%s」（%s · Lv.%d）· 本地存档已保存" % [str(spec["name"]), side_label, store.raw_mirror_rank(node_id)]
	else:
		_notice.text = store.last_error
	_refresh()


func _toggle_row(row_id: String) -> void:
	if not is_instance_valid(store):
		return
	select_row(row_id)
	if store.toggle_mirror_side(row_id):
		var side := store.mirror_side(row_id)
		var active_id := store.active_node(row_id)
		var active_name := str(MetaProgressionStore.MIRROR_NODES[active_id]["name"])
		var side_text := "琥珀裂隙面 B" if side == "B" else "白金律令面 A"
		_notice.text = "%s 已免费翻转至 %s「%s」· 另一面自动休眠" % [row_id.to_upper(), side_text, active_name]
	else:
		_notice.text = store.last_error
	_refresh()


func _on_pride_b_first_flipped(row_id: String, line: String) -> void:
	_showing_pride_reaction = true
	if is_instance_valid(_pride_banner):
		_pride_banner.add_theme_stylebox_override("panel", _sharp_box(Color("1c142a"), AMBER_GOLD, 1, 0, 0, Vector2(2, 2)))
	if is_instance_valid(_pride_accent):
		_pride_accent.color = AMBER_VIOLET
	if is_instance_valid(_pride_tag):
		_pride_tag.text = "PRIDE // 首次切入 %s 裂隙面" % row_id.to_upper()
		_pride_tag.add_theme_color_override("font_color", AMBER_GOLD)
	if is_instance_valid(_pride_label):
		_pride_label.text = "「%s」" % line
		_pride_label.add_theme_color_override("font_color", Color("f7effd"))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not event.is_echo():
		close()
		get_viewport().set_input_as_handled()


func close(immediate := false) -> void:
	if _close_finished or (_closed and not immediate):
		return
	_closed = true
	if _motion != null:
		_motion.play_close(_finish_close, immediate)
	else:
		_finish_close()


func _finish_close() -> void:
	if _close_finished:
		return
	_close_finished = true
	if is_instance_valid(store):
		store.save()
	if get_tree() != null:
		get_tree().paused = _was_paused
	Input.mouse_mode = _previous_mouse
	closed.emit()
	queue_free()


func _exit_tree() -> void:
	if _motion != null:
		_motion.cancel()
	if not _close_finished:
		if is_instance_valid(store):
			store.save()
		if get_tree() != null:
			get_tree().paused = _was_paused
		Input.mouse_mode = _previous_mouse
