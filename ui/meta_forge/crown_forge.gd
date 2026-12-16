class_name CrownForge
extends CanvasLayer
## Ultra-1 + Crystal Dual-Mirror Crown Forge (Perfection A <-> Wholeness B).
## Dry matte slate + obsidian mirror facets + 0px sharp crystal bevels + brushed metal trims.
## All spending and side-flips route through MetaProgressionStore transactions.

signal closed

const BG_SLATE := Color("0b0d12")
const ROW_SLATE := Color("14171f")
const ROW_BORDER := Color("2d3240")
const OBSIDIAN_A := Color("161a24")
const OBSIDIAN_A_DORMANT := Color("0f1117")
const PLATINUM_EDGE := Color("e6e8ee")
const PLATINUM_TRIM := Color("9fa8b8")
const PLATINUM_MUTED := Color("697182")
const OBSIDIAN_B := Color("1a1326")
const OBSIDIAN_B_DORMANT := Color("100e16")
const AMBER_VIOLET := Color("be8cff")
const AMBER_GOLD := Color("e2b15a")
const VIOLET_TRIM := Color("8d63c9")
const VIOLET_MUTED := Color("6f5d87")
const TEXT_BRIGHT := Color("f4f3ee")
const TEXT_BODY := Color("c8ccd6")
const TEXT_DORMANT := Color("6c717e")
const BRUSHED_DARK := Color("20242f")

var store: MetaProgressionStore
var player: Player
var _wallet: Label
var _slots: Label
var _notice: Label
var _pride_banner: PanelContainer
var _pride_tag: Label
var _pride_label: Label
var _pride_accent: ColorRect
var _cards: Dictionary = {}
var _row_toggles: Dictionary = {}
var _row_bars: Dictionary = {}
var _row_headers: Dictionary = {}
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
		for entry in _cards.values():
			if entry is Dictionary and entry.has("panel"):
				stagger.append(entry["panel"])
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
		s.shadow_color = Color(0.02, 0.02, 0.04, 0.88)
		s.shadow_size = 1
		s.shadow_offset = shadow_offset
	return s


func _style_crystal_button(btn: Button, bg: Color, hover_bg: Color, border: Color,
		hover_border: Color, text_col: Color, font_size: int = 12, pad_x: int = 8, pad_y: int = 4) -> void:
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var normal := _sharp_box(bg, border, 1, pad_x, pad_y)
	var hover := _sharp_box(hover_bg, hover_border, 1, pad_x, pad_y)
	var pressed := _sharp_box(bg.darkened(0.2), hover_border, 1, pad_x, pad_y)
	var disabled := _sharp_box(Color("12141a"), Color("252934"), 1, pad_x, pad_y)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", TEXT_BRIGHT)
	btn.add_theme_color_override("font_focus_color", TEXT_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", AMBER_GOLD)
	btn.add_theme_color_override("font_disabled_color", Color("545a68"))
	btn.add_theme_font_override("font", CrystalStyle.font_mono(700))
	btn.add_theme_font_size_override("font_size", font_size)


func _build() -> void:
	var shade := ColorRect.new()
	shade.color = BG_SLATE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 18)
	CrystalStyle.apply_theme(margin)
	add_child(margin)
	_motion = CrystalModalMotion.create(self, shade, margin)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	# 1. Header bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	root.add_child(header)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	header.add_child(title_col)

	var eye := CrystalStyle.make_etched_label("THE CROWN'S DUAL MIRROR   //   PERFECTION ↔ WHOLENESS", 14, AMBER_GOLD, 700, true, 2)
	title_col.add_child(eye)
	var heading := CrystalStyle.make_etched_label("皇冠双态圣镜", 36, TEXT_BRIGHT, 800, false, 4)
	title_col.add_child(heading)

	var wallet_panel := PanelContainer.new()
	wallet_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wallet_panel.add_theme_stylebox_override("panel", _sharp_box(Color("151822"), AMBER_GOLD, 1, 22, 10, Vector2(3, 3)))
	header.add_child(wallet_panel)

	var wallet_col := VBoxContainer.new()
	wallet_col.add_theme_constant_override("separation", 3)
	wallet_panel.add_child(wallet_col)
	_wallet = CrystalStyle.make_etched_label("意志碎屑 0   //   现实锚点 0", 22, TEXT_BRIGHT, 800, true, 1)
	_wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wallet_col.add_child(_wallet)
	_slots = CrystalStyle.make_etched_label("", 14, PLATINUM_TRIM, 600, true, 1)
	_slots.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wallet_col.add_child(_slots)

	# 2. Pride narrative reaction banner (also holds idle mirror guidance)
	_pride_banner = PanelContainer.new()
	_pride_banner.name = "PrideReactionBanner"
	_pride_banner.add_theme_stylebox_override("panel", _sharp_box(Color("13151d"), ROW_BORDER, 1, 0, 0))
	root.add_child(_pride_banner)

	var pride_row := HBoxContainer.new()
	pride_row.add_theme_constant_override("separation", 0)
	_pride_banner.add_child(pride_row)

	_pride_accent = ColorRect.new()
	_pride_accent.color = PLATINUM_TRIM
	_pride_accent.custom_minimum_size = Vector2(5, 48)
	pride_row.add_child(_pride_accent)

	var pride_pad := MarginContainer.new()
	pride_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pride_pad.add_theme_constant_override("margin_left", 16)
	pride_pad.add_theme_constant_override("margin_right", 16)
	pride_pad.add_theme_constant_override("margin_top", 8)
	pride_pad.add_theme_constant_override("margin_bottom", 8)
	pride_row.add_child(pride_pad)

	var pride_inner := HBoxContainer.new()
	pride_inner.add_theme_constant_override("separation", 16)
	pride_pad.add_child(pride_inner)

	_pride_tag = CrystalStyle.make_etched_label("PRIDE  //  皇冠低语", 15, AMBER_GOLD, 800, true, 1)
	_pride_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pride_inner.add_child(_pride_tag)

	_pride_label = CrystalStyle.make_etched_label(
		"左侧白金律令面（A）追求无瑕可控，右侧琥珀裂隙面（B）接纳失衡与共振。每行可免费翻转裂镜，双面等级独立保存。",
		16, TEXT_BODY, 500)
	_pride_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pride_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pride_inner.add_child(_pride_label)

	# 3. Column legend header
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 10)
	root.add_child(legend)

	var leg_row := CrystalStyle.make_etched_label("镜行", 14, PLATINUM_MUTED, 700, true, 1)
	leg_row.custom_minimum_size = Vector2(114, 24)
	leg_row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.add_child(leg_row)

	var leg_a := CrystalStyle.make_etched_label("◈  白金律令面  ·  A   //   PERFECTION", 14, PLATINUM_EDGE, 800, true, 2)
	leg_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legend.add_child(leg_a)

	var leg_mid := CrystalStyle.make_etched_label("◇ 裂镜切换", 14, AMBER_GOLD, 700, true, 1)
	leg_mid.custom_minimum_size = Vector2(142, 24)
	leg_mid.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.add_child(leg_mid)

	var leg_b := CrystalStyle.make_etched_label("❖  琥珀裂隙面  ·  B   //   WHOLENESS", 14, AMBER_VIOLET, 800, true, 2)
	leg_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leg_b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	legend.add_child(leg_b)

	# 4. Eight dual-state rows
	var rows_scroll := ScrollContainer.new()
	rows_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(rows_scroll)

	var rows_box := VBoxContainer.new()
	rows_box.name = "MirrorRows"
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_box.add_theme_constant_override("separation", 8)
	rows_scroll.add_child(rows_box)

	for row_id in MetaProgressionStore.MIRROR_ROW_IDS:
		rows_box.add_child(_build_mirror_row(row_id))

	# 5. Footer bar
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	root.add_child(footer)

	var notice_panel := PanelContainer.new()
	notice_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notice_panel.add_theme_stylebox_override("panel", _sharp_box(Color("12151d"), ROW_BORDER, 1, 18, 10))
	footer.add_child(notice_panel)

	_notice = CrystalStyle.make_etched_label("锻造与翻转裂镜立即原子落盘。每行仅当前激活面在战局中生效。", 16, TEXT_BODY, 500)
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice_panel.add_child(_notice)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "返回静滞之门   /   ESC"
	close_btn.custom_minimum_size = Vector2(300, 46)
	_style_crystal_button(close_btn, Color("1d222e"), Color("2a3142"), PLATINUM_TRIM, PLATINUM_EDGE, TEXT_BRIGHT, 16, 18, 8)
	close_btn.pressed.connect(close)
	footer.add_child(close_btn)


func _build_mirror_row(row_id: String) -> HBoxContainer:
	var row_spec: Dictionary = MetaProgressionStore.MIRROR_ROWS[row_id]
	var row := HBoxContainer.new()
	row.name = "Row_%s" % row_id.to_upper()
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size = Vector2(0, 88)

	# Row badge plaque
	var tag_panel := PanelContainer.new()
	tag_panel.custom_minimum_size = Vector2(114, 88)
	tag_panel.add_theme_stylebox_override("panel", _sharp_box(ROW_SLATE, ROW_BORDER, 1, 0, 0))
	row.add_child(tag_panel)

	var tag_split := HBoxContainer.new()
	tag_split.add_theme_constant_override("separation", 0)
	tag_panel.add_child(tag_split)

	var row_bar := ColorRect.new()
	row_bar.custom_minimum_size = Vector2(4, 0)
	row_bar.color = PLATINUM_EDGE
	tag_split.add_child(row_bar)
	_row_bars[row_id] = row_bar

	var tag_vbox := VBoxContainer.new()
	tag_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	tag_vbox.add_theme_constant_override("separation", 4)
	tag_split.add_child(tag_vbox)

	var code_lbl := CrystalStyle.make_etched_label(row_id.to_upper(), 20, TEXT_BRIGHT, 800, true, 2)
	code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_vbox.add_child(code_lbl)

	var title_lbl := CrystalStyle.make_etched_label(str(row_spec["title"]), 14, PLATINUM_TRIM, 600)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_vbox.add_child(title_lbl)
	_row_headers[row_id] = {"panel": tag_panel, "code": code_lbl, "title": title_lbl}

	# Side A card
	row.add_child(_build_side_card(str(row_spec["a"]), "A"))

	# Center crystal fracture toggle
	var toggle := Button.new()
	toggle.name = "Toggle_%s" % row_id.to_upper()
	toggle.custom_minimum_size = Vector2(142, 88)
	toggle.pressed.connect(_toggle_row.bind(row_id))
	_row_toggles[row_id] = toggle
	row.add_child(toggle)

	# Side B card
	row.add_child(_build_side_card(str(row_spec["b"]), "B"))
	return row


func _build_side_card(node_id: String, side: String) -> PanelContainer:
	var spec: Dictionary = MetaProgressionStore.MIRROR_NODES[node_id]
	var panel := PanelContainer.new()
	panel.name = "Card_%s" % node_id
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0, 88)
	panel.add_theme_stylebox_override("panel", _sharp_box(OBSIDIAN_A if side == "A" else OBSIDIAN_B, ROW_BORDER, 1, 0, 0))

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	panel.add_child(outer)

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(0, 3)
	bar.color = PLATINUM_EDGE if side == "A" else AMBER_VIOLET
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(bar)

	var pad := MarginContainer.new()
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	outer.add_child(pad)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	pad.add_child(hbox)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 4)
	hbox.add_child(info)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	info.add_child(head)

	var title := CrystalStyle.make_etched_label(str(spec["name"]), 20, TEXT_BRIGHT, 800)
	head.add_child(title)

	var state_tag := CrystalStyle.make_etched_label("生效中", 13, PLATINUM_EDGE if side == "A" else AMBER_VIOLET, 800, true, 1)
	state_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(state_tag)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)

	var level_tag := CrystalStyle.make_etched_label("0 / 0", 16, PLATINUM_TRIM, 700, true, 1)
	head.add_child(level_tag)

	var description := CrystalStyle.make_etched_label("", 15, TEXT_BODY, 500)
	description.clip_text = true
	description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(description)

	var button := Button.new()
	button.name = "Upgrade_%s" % node_id
	button.custom_minimum_size = Vector2(182, 60)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(_purchase.bind(node_id))
	hbox.add_child(button)

	_cards[node_id] = {
		"panel": panel,
		"bar": bar,
		"title": title,
		"state_tag": state_tag,
		"level": level_tag,
		"description": description,
		"button": button,
		"side": side,
	}
	return panel


func _rank_pips(rank: int, max_rank: int) -> String:
	var out := ""
	for i in max_rank:
		out += "◆" if i < rank else "◇"
	return "%s %d/%d" % [out, rank, max_rank]


func _refresh() -> void:
	if not is_instance_valid(store):
		return
	_wallet.text = "意志碎屑 %d   //   现实锚点 %d" % [store.will_shards, store.reality_anchors]
	_slots.text = "初始生命 %d  ·  开局思绪尘 +%d  ·  选牌骰 %d  ·  门扉骰 %d" % [
		int(store.maximum_health()),
		store.starting_mind_dust(),
		store.starting_rerolls(),
		store.starting_door_rerolls(),
	]

	for row_id in MetaProgressionStore.MIRROR_ROW_IDS:
		var side := store.mirror_side(row_id)
		var is_b := side == "B"
		if _row_bars.has(row_id):
			(_row_bars[row_id] as ColorRect).color = AMBER_VIOLET if is_b else PLATINUM_EDGE
		if _row_headers.has(row_id):
			var hdr: Dictionary = _row_headers[row_id]
			(hdr["panel"] as PanelContainer).add_theme_stylebox_override("panel",
				_sharp_box(Color("191423") if is_b else ROW_SLATE, VIOLET_TRIM if is_b else ROW_BORDER, 1, 0, 0))
			(hdr["code"] as Label).add_theme_color_override("font_color", AMBER_VIOLET if is_b else TEXT_BRIGHT)
			(hdr["title"] as Label).add_theme_color_override("font_color", AMBER_GOLD if is_b else PLATINUM_TRIM)
		if _row_toggles.has(row_id):
			var toggle: Button = _row_toggles[row_id]
			if is_b:
				toggle.text = "裂隙 B ▶\n免费翻转"
				_style_crystal_button(toggle, Color("241838"), Color("33214f"), AMBER_VIOLET, AMBER_GOLD, Color("f3e8ff"), 15, 8, 6)
			else:
				toggle.text = "◀ 律令 A\n免费翻转"
				_style_crystal_button(toggle, Color("1a1e29"), Color("282f40"), PLATINUM_TRIM, PLATINUM_EDGE, PLATINUM_EDGE, 15, 8, 6)
			toggle.tooltip_text = "点击免费在律令面（A）与裂隙面（B）之间翻转"

	for node_id: String in _cards:
		var card: Dictionary = _cards[node_id]
		var spec: Dictionary = MetaProgressionStore.MIRROR_NODES[node_id]
		var side := str(card["side"])
		var is_b := side == "B"
		var active := store.is_mirror_node_active(node_id)
		var raw_rank := store.raw_mirror_rank(node_id)
		var max_rank := int(spec["max_rank"])
		var blocker := store.purchase_mirror_blocker(node_id)
		var price := store.mirror_cost(node_id)

		var panel: PanelContainer = card["panel"]
		var bar: ColorRect = card["bar"]
		var title: Label = card["title"]
		var state_tag: Label = card["state_tag"]
		var level_tag: Label = card["level"]
		var desc: Label = card["description"]
		var button: Button = card["button"]

		if active:
			panel.add_theme_stylebox_override("panel", _sharp_box(
				OBSIDIAN_B if is_b else OBSIDIAN_A,
				AMBER_VIOLET if is_b else PLATINUM_TRIM,
				1, 0, 0, Vector2(2, 2)))
			bar.color = AMBER_VIOLET if is_b else PLATINUM_EDGE
			title.add_theme_color_override("font_color", Color("f4e8ff") if is_b else TEXT_BRIGHT)
			state_tag.text = "裂隙生效" if is_b else "律令生效"
			state_tag.add_theme_color_override("font_color", AMBER_GOLD if is_b else PLATINUM_EDGE)
			level_tag.add_theme_color_override("font_color", AMBER_VIOLET if is_b else PLATINUM_EDGE)
			desc.add_theme_color_override("font_color", Color("ddd5eb") if is_b else TEXT_BODY)
		else:
			panel.add_theme_stylebox_override("panel", _sharp_box(
				OBSIDIAN_B_DORMANT if is_b else OBSIDIAN_A_DORMANT,
				Color("282136") if is_b else Color("232732"),
				1, 0, 0))
			bar.color = VIOLET_MUTED if is_b else Color("343946")
			title.add_theme_color_override("font_color", TEXT_DORMANT)
			state_tag.text = "休眠面"
			state_tag.add_theme_color_override("font_color", Color("585d6b"))
			level_tag.add_theme_color_override("font_color", Color("666c7a"))
			desc.add_theme_color_override("font_color", Color("6b707d"))

		title.text = str(spec["name"])
		level_tag.text = _rank_pips(raw_rank, max_rank)
		desc.text = store.describe(node_id)
		desc.tooltip_text = desc.text

		button.disabled = not blocker.is_empty()
		if raw_rank >= max_rank:
			button.text = "已满级"
		elif not blocker.is_empty():
			button.text = "%s\n%s" % [blocker, _format_cost(price)]
		else:
			button.text = "锻造 Lv.%d\n%s" % [raw_rank + 1, _format_cost(price)]
		button.tooltip_text = "下一级消耗：%d 意志碎屑 + %d 现实锚点" % [price.x, price.y]
		if is_b:
			_style_crystal_button(
				button,
				Color("261a3b") if active else Color("171321"),
				Color("382457"),
				AMBER_VIOLET if active else VIOLET_MUTED,
				AMBER_GOLD,
				Color("f4ebff") if active else TEXT_DORMANT,
				14, 8, 5)
		else:
			_style_crystal_button(
				button,
				Color("1f2533") if active else Color("14171f"),
				Color("2d3548"),
				PLATINUM_TRIM if active else Color("343a47"),
				PLATINUM_EDGE,
				TEXT_BRIGHT if active else TEXT_DORMANT,
				14, 8, 5)

	if store.load_status == "recovered_backup":
		_notice.text = "主存档校验失败，已读取上次有效备份。"
	elif store.load_status == "invalid":
		_notice.text = "存档校验失败；原文件已保留，锻造与翻转已锁定。"


func _format_cost(price: Vector2i) -> String:
	if price.y > 0:
		return "%d 碎屑 + %d 锚" % [price.x, price.y]
	return "%d 碎屑" % price.x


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
	if _closed:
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
	if not _close_finished and get_tree() != null:
		get_tree().paused = _was_paused
		Input.mouse_mode = _previous_mouse
