class_name WeaponArmory
extends CanvasLayer
## Matte Obsidian Skeuomorphic Crystal Hub Weapon & Aspects Armory (M5-2).
## Restrained obsidian palette: 4-6px matte bevels, recessed carved slots,
## muted steel / brushed platinum / domain crystal accents, high-contrast legibility.
## Spends currency exclusively through MetaProgressionStore atomic transaction APIs.

signal closed
signal weapon_selected(weapon_id: String, aspect_id: String)

const BG_SCRIM := Color(0.018, 0.022, 0.030, 0.88)
const SHELL_BG := Color("0d1016")
const SHELL_BORDER := Color("2a3242")
const SHELL_TOP_EDGE := Color("3b465c")
const INSET_BG := Color("080a0f")
const CARD_BG := Color("10141c")
const CARD_SELECTED_BG := Color("141925")
const CARD_ACTIVE_BG := Color("16151b")
const CARD_BORDER := Color("222938")
const BTN_BG := Color("141923")
const BTN_HOVER := Color("1c2332")
const BTN_DISABLED := Color("0b0e14")

const STEEL_DIM := Color("2f3f52")
const STEEL := Color("5d7e9e")
const STEEL_SOFT := Color("86a8c7")
const BRONZE_DIM := Color("57462f")
const BRONZE := Color("9c7e4e")
const BRONZE_SOFT := Color("c2a36e")
const PLATINUM := Color("d6d2c6")
const CRIMSON := Color("a83c3e")

const TEXT_BRIGHT := Color("ecebe6")
const TEXT_BODY := Color("b6bcc9")
const TEXT_MUTED := Color("6e7687")


class AspectCrystalCrest extends Control:
	## Procedural carved matte-obsidian crystal emblem for each weapon aspect.
	var kind: StringName = WeaponAspectCatalog.KIND_ORIGINAL
	var domain: StringName = &"obsidian"
	var accent: Color = STEEL
	var secondary: Color = STEEL_DIM
	var unlocked: bool = true
	var equipped: bool = false
	var rank: int = 1
	var max_rank: int = 1

	func configure(
		spec: WeaponAspectCatalog.AspectSpec,
		is_unlocked: bool,
		is_equipped: bool,
		cur_rank: int
	) -> void:
		kind = spec.kind
		domain = spec.domain
		accent = spec.accent_color
		secondary = spec.secondary_color
		unlocked = is_unlocked
		equipped = is_equipped
		rank = cur_rank
		max_rank = spec.max_rank()
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.44
		var plate_bg := Color("090c11")
		var inner_bg := Color("13161e") if equipped else (Color("0e121a") if unlocked else Color("0a0c10"))
		var rim_col := accent if equipped else (accent.darkened(0.28) if unlocked else Color("272e3c"))
		var core_col := accent if unlocked else Color("4a5160")

		# Recessed chamfered octagonal obsidian socket
		var outer := _poly(c, r * 1.02, 8, PI / 8.0)
		var inner := _poly(c, r * 0.85, 8, PI / 8.0)
		draw_colored_polygon(outer, plate_bg)
		draw_colored_polygon(inner, inner_bg)
		_stroke_poly(outer, rim_col, 1.8 if equipped else 1.2)
		_stroke_poly(inner, Color(rim_col.r, rim_col.g, rim_col.b, 0.35), 1.0)

		# Inner faceted crystal glyph tailored by aspect archetype
		if kind == WeaponAspectCatalog.KIND_ORIGINAL:
			var d := _diamond(c, r * 0.44, r * 0.56)
			draw_colored_polygon(d, Color(core_col.r, core_col.g, core_col.b, 0.24))
			_stroke_poly(d, core_col, 1.8)
			draw_line(c + Vector2(0, -r * 0.56), c + Vector2(0, r * 0.56), Color(core_col.r, core_col.g, core_col.b, 0.55), 1.1)
		elif kind == WeaponAspectCatalog.KIND_PRIDE:
			# Brushed platinum prism spire + 3-point sovereign bevel crown
			var spire := PackedVector2Array([
				c + Vector2(0, -r * 0.62),
				c + Vector2(r * 0.30, -r * 0.08),
				c + Vector2(r * 0.16, r * 0.54),
				c + Vector2(-r * 0.16, r * 0.54),
				c + Vector2(-r * 0.30, -r * 0.08),
			])
			draw_colored_polygon(spire, Color(core_col.r, core_col.g, core_col.b, 0.22))
			_stroke_poly(spire, core_col, 1.8)
			draw_line(c + Vector2(-r * 0.48, -r * 0.14), c + Vector2(r * 0.48, -r * 0.14), Color(BRONZE_SOFT.r, BRONZE_SOFT.g, BRONZE_SOFT.b, 0.85 if unlocked else 0.35), 1.4)
			draw_line(c + Vector2(0, -r * 0.62), c + Vector2(0, r * 0.54), Color(core_col.r, core_col.g, core_col.b, 0.7), 1.2)
		else:
			# Sin resonance faceted crystal vein sigil
			match domain:
				&"fear":
					# Split eye crystal almond + vertical slit pupil
					var eye := PackedVector2Array([
						c + Vector2(-r * 0.58, 0),
						c + Vector2(0, -r * 0.34),
						c + Vector2(r * 0.58, 0),
						c + Vector2(0, r * 0.34),
					])
					draw_colored_polygon(eye, Color(core_col.r, core_col.g, core_col.b, 0.22))
					_stroke_poly(eye, core_col, 1.8)
					var slit := _diamond(c, r * 0.12, r * 0.30)
					draw_colored_polygon(slit, core_col)
				&"wrath":
					# Twin volcanic shard chevrons
					var flame := PackedVector2Array([
						c + Vector2(0, -r * 0.60),
						c + Vector2(r * 0.40, r * 0.08),
						c + Vector2(r * 0.18, r * 0.54),
						c + Vector2(0, r * 0.22),
						c + Vector2(-r * 0.18, r * 0.54),
						c + Vector2(-r * 0.40, r * 0.08),
					])
					draw_colored_polygon(flame, Color(core_col.r, core_col.g, core_col.b, 0.24))
					_stroke_poly(flame, core_col, 1.8)
				&"sloth":
					# Hourglass stasis prism
					var top_tri := PackedVector2Array([c + Vector2(-r * 0.40, -r * 0.48), c + Vector2(r * 0.40, -r * 0.48), c])
					var bot_tri := PackedVector2Array([c, c + Vector2(r * 0.40, r * 0.48), c + Vector2(-r * 0.40, r * 0.48)])
					draw_colored_polygon(top_tri, Color(core_col.r, core_col.g, core_col.b, 0.24))
					draw_colored_polygon(bot_tri, Color(core_col.r, core_col.g, core_col.b, 0.24))
					_stroke_poly(top_tri, core_col, 1.7)
					_stroke_poly(bot_tri, core_col, 1.7)
				_:
					# Sorrow twin refraction wave arcs
					var hex := _poly(c, r * 0.46, 6, 0.0)
					draw_colored_polygon(hex, Color(core_col.r, core_col.g, core_col.b, 0.22))
					_stroke_poly(hex, core_col, 1.7)
					draw_line(c + Vector2(-r * 0.44, -r * 0.12), c + Vector2(0, r * 0.10), core_col, 1.6)
					draw_line(c + Vector2(0, r * 0.10), c + Vector2(r * 0.44, -r * 0.12), core_col, 1.6)

	func _poly(center: Vector2, rad: float, sides: int, offset: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in sides:
			var a := offset + TAU * float(i) / float(sides)
			pts.append(center + Vector2(cos(a), sin(a)) * rad)
		return pts

	func _diamond(center: Vector2, rx: float, ry: float) -> PackedVector2Array:
		return PackedVector2Array([
			center + Vector2(0, -ry),
			center + Vector2(rx, 0),
			center + Vector2(0, ry),
			center + Vector2(-rx, 0),
		])

	func _stroke_poly(pts: PackedVector2Array, col: Color, width: float) -> void:
		var closed_pts := PackedVector2Array(pts)
		closed_pts.append(pts[0])
		draw_polyline(closed_pts, col, width, true)


var store: MetaProgressionStore
var player: Player
var selected_weapon_id: String = WeaponCatalog.DEFAULT_WEAPON_ID
var _wallet: Label
var _wallet_will_label: Label
var _wallet_anchor_label: Label
var _equipped_summary: Label
var _detail_title: Label
var _detail_meta: Label
var _detail_affix: Label
var _notice: Label
var _status_notice := ""
var _cards: Dictionary = {}
var _aspect_cards: Dictionary = {}
var _aspect_row: HBoxContainer
var _was_paused := false
var _previous_mouse := Input.MOUSE_MODE_VISIBLE
var _closed := false
var _close_finished := false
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
	if is_instance_valid(store) and store.changed.is_connected(_refresh):
		store.changed.disconnect(_refresh)
	store = value
	player = owner_player
	if is_instance_valid(store):
		if WeaponCatalog.is_valid(store.equipped_weapon):
			selected_weapon_id = store.equipped_weapon
		if not store.changed.is_connected(_refresh):
			store.changed.connect(_refresh)
	if is_instance_valid(store) and is_instance_valid(player):
		store.apply_to_player(player)
	_rebuild_aspect_cards()
	_refresh()


func select_weapon(weapon_id: String) -> void:
	if not WeaponCatalog.is_valid(weapon_id):
		return
	if selected_weapon_id == weapon_id and not _aspect_cards.is_empty():
		_refresh()
		return
	selected_weapon_id = weapon_id
	_rebuild_aspect_cards()
	_refresh()


func _build() -> void:
	var scrim := ColorRect.new()
	scrim.color = BG_SCRIM
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	CrystalStyle.apply_theme(center)
	add_child(center)

	var shell := PanelContainer.new()
	shell.custom_minimum_size = Vector2(1220, 676)
	shell.add_theme_stylebox_override("panel", _box(SHELL_BG, SHELL_BORDER, 6, 1, 20, 14, SHELL_TOP_EDGE))
	center.add_child(shell)
	CrystalModalOrnaments.attach_frame(shell, {"corner_scale": 0.84})
	_motion = CrystalModalMotion.create(self, scrim, shell, {"slide_target": center})

	var root_col := VBoxContainer.new()
	root_col.add_theme_constant_override("separation", 12)
	shell.add_child(root_col)

	# --- Header Row ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root_col.add_child(header)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	header.add_child(title_col)

	var eye := _label("THE ARSENAL   //   静滞之门 · 武器形态军械架", 11, STEEL_SOFT, 700)
	title_col.add_child(eye)
	var heading := _label("武器与形态军械架", 26, TEXT_BRIGHT, 800)
	title_col.add_child(heading)
	_equipped_summary = _label("", 12, TEXT_MUTED, 500)
	title_col.add_child(_equipped_summary)

	var wallet_box := PanelContainer.new()
	wallet_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wallet_box.add_theme_stylebox_override("panel", _box(INSET_BG, BRONZE_DIM, 4, 1, 14, 6))
	header.add_child(wallet_box)
	var wallet_row := HBoxContainer.new()
	wallet_row.add_theme_constant_override("separation", 14)
	wallet_row.alignment = BoxContainer.ALIGNMENT_CENTER
	wallet_box.add_child(wallet_row)

	var will_pill := CrystalIconBadge.make_stat_pill(
		"will_shard", "0", TEXT_BRIGHT, Color("141722"), Color("4b3c6e"),
		"意志碎屑", 22, 17, 8, 3
	)
	_wallet_will_label = will_pill.label
	wallet_row.add_child(will_pill.panel)

	var anchor_pill := CrystalIconBadge.make_stat_pill(
		"reality_anchor", "0", BRONZE_SOFT, Color("141722"), BRONZE_DIM,
		"现实锚点", 22, 17, 8, 3
	)
	_wallet_anchor_label = anchor_pill.label
	wallet_row.add_child(anchor_pill.panel)

	_wallet = _label("", 15, BRONZE_SOFT, 800)
	_wallet.visible = false
	wallet_row.add_child(_wallet)

	var close_btn := _button("关闭 [ESC]", 112, 36, false)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	root_col.add_child(_divider())

	# --- Split Body: Left 5-Weapon Rail | Right 3-Aspect Showcase ---
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	root_col.add_child(body)

	var left_rail := VBoxContainer.new()
	left_rail.custom_minimum_size = Vector2(392, 0)
	left_rail.add_theme_constant_override("separation", 7)
	body.add_child(left_rail)

	for spec in WeaponCatalog.all():
		left_rail.add_child(_build_weapon_card(spec))

	var right_stage := VBoxContainer.new()
	right_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_stage.add_theme_constant_override("separation", 10)
	body.add_child(right_stage)

	# Selected Weapon Summary Banner (recessed matte obsidian strip)
	var detail_bar := PanelContainer.new()
	detail_bar.add_theme_stylebox_override("panel", _box(INSET_BG, CARD_BORDER, 5, 1, 16, 10))
	right_stage.add_child(detail_bar)

	var detail_col := VBoxContainer.new()
	detail_col.add_theme_constant_override("separation", 4)
	detail_bar.add_child(detail_col)

	var detail_top := HBoxContainer.new()
	detail_top.add_theme_constant_override("separation", 10)
	detail_col.add_child(detail_top)

	_detail_title = _label("黑晶手枪 · 形态共鸣", 18, TEXT_BRIGHT, 800)
	_detail_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_top.add_child(_detail_title)

	_detail_meta = _label("", 12, BRONZE_SOFT, 700)
	detail_top.add_child(_detail_meta)

	_detail_affix = _label("", 12, TEXT_BODY, 500)
	_detail_affix.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_col.add_child(_detail_affix)

	# 3-Aspect Showcase Row
	_aspect_row = HBoxContainer.new()
	_aspect_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aspect_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_aspect_row.add_theme_constant_override("separation", 10)
	right_stage.add_child(_aspect_row)

	# Bottom Footer Notice Bar
	var footer := PanelContainer.new()
	footer.add_theme_stylebox_override("panel", _box(INSET_BG, CARD_BORDER, 4, 1, 14, 8))
	right_stage.add_child(footer)
	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 12)
	footer.add_child(footer_row)
	_notice = _label("形态与武器 Lv.1–5 及局内认知改造锤完全正交；解锁与升阶消耗现实锚点。", 12, TEXT_BODY, 500)
	_notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer_row.add_child(_notice)

	_rebuild_aspect_cards()


func _build_weapon_card(spec: WeaponCatalog.WeaponSpec) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(392, 95)
	panel.add_theme_stylebox_override("panel", _box(CARD_BG, CARD_BORDER, 5, 1, 0, 0))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	panel.add_child(row)

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(4, 0)
	bar.color = STEEL_DIM
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)

	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 11)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 7)
	pad.add_theme_constant_override("margin_bottom", 7)
	row.add_child(pad)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	pad.add_child(col)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	col.add_child(top)

	var title := _label(spec.display_name, 15, TEXT_BRIGHT, 800)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)

	var status := _label("", 11, TEXT_MUTED, 700)
	top.add_child(status)

	var aspect_tag := _label("", 11, STEEL_SOFT, 600)
	col.add_child(aspect_tag)

	var affix := _label("", 11, TEXT_MUTED, 500)
	affix.clip_text = true
	affix.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(affix)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	col.add_child(actions)

	var inspect_btn := _button("形态", 56, 26, false)
	inspect_btn.pressed.connect(select_weapon.bind(spec.id))
	actions.add_child(inspect_btn)

	var unlock_btn := _button("", 120, 26, true)
	unlock_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unlock_btn.pressed.connect(_unlock.bind(spec.id))
	actions.add_child(unlock_btn)

	var equip_btn := _button("", 92, 26, true)
	equip_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equip_btn.pressed.connect(_equip.bind(spec.id))
	actions.add_child(equip_btn)

	var upgrade_btn := _button("", 112, 26, false)
	upgrade_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upgrade_btn.pressed.connect(_upgrade.bind(spec.id))
	actions.add_child(upgrade_btn)

	_cards[spec.id] = {
		"panel": panel,
		"bar": bar,
		"title": title,
		"status": status,
		"aspect_tag": aspect_tag,
		"affix": affix,
		"inspect_button": inspect_btn,
		"unlock_button": unlock_btn,
		"equip_button": equip_btn,
		"upgrade_button": upgrade_btn,
	}
	return panel


func _rebuild_aspect_cards() -> void:
	if not is_instance_valid(_aspect_row):
		return
	for child in _aspect_row.get_children():
		_aspect_row.remove_child(child)
		child.queue_free()
	_aspect_cards.clear()

	for spec in WeaponAspectCatalog.aspects_for_weapon(selected_weapon_id):
		var card_panel := PanelContainer.new()
		card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card_panel.add_theme_stylebox_override("panel", _box(CARD_BG, CARD_BORDER, 5, 1, 0, 0))
		_aspect_row.add_child(card_panel)

		var outer := VBoxContainer.new()
		outer.add_theme_constant_override("separation", 0)
		card_panel.add_child(outer)

		var top_accent := ColorRect.new()
		top_accent.custom_minimum_size = Vector2(0, 3)
		top_accent.color = spec.accent_color.darkened(0.25)
		top_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		outer.add_child(top_accent)

		var pad := MarginContainer.new()
		pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pad.add_theme_constant_override("margin_left", 14)
		pad.add_theme_constant_override("margin_right", 14)
		pad.add_theme_constant_override("margin_top", 12)
		pad.add_theme_constant_override("margin_bottom", 12)
		outer.add_child(pad)

		var col := VBoxContainer.new()
		col.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 7)
		pad.add_child(col)

		var preview_model: Node3D = null
		if DisplayServer.get_name() != "headless":
			var preview_box := _build_aspect_3d_preview(spec)
			col.add_child(preview_box["panel"])
			preview_model = preview_box["model"] as Node3D

		var head_row := HBoxContainer.new()
		head_row.add_theme_constant_override("separation", 10)
		col.add_child(head_row)

		var crest := AspectCrystalCrest.new()
		crest.custom_minimum_size = Vector2(54, 54)
		head_row.add_child(crest)

		var name_col := VBoxContainer.new()
		name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_col.add_theme_constant_override("separation", 2)
		head_row.add_child(name_col)

		var badge_lbl := _label(spec.badge, 10, spec.accent_color, 700)
		name_col.add_child(badge_lbl)

		var name_lbl := _label(spec.display_name, 17, TEXT_BRIGHT, 800)
		name_col.add_child(name_lbl)

		var rank_lbl := _label("", 11, BRONZE_SOFT, 700)
		name_col.add_child(rank_lbl)

		# Recessed tagline pill
		var tag_box := PanelContainer.new()
		tag_box.add_theme_stylebox_override("panel", _box(INSET_BG, CARD_BORDER, 4, 1, 9, 5))
		col.add_child(tag_box)
		var tag_lbl := _label(spec.tagline, 12, TEXT_BRIGHT, 700)
		tag_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tag_box.add_child(tag_lbl)

		# Mechanic description
		var desc_lbl := _label(spec.description, 12, TEXT_BODY, 500)
		desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(desc_lbl)

		# Current rank scaling readout (recessed slot)
		var scale_box := PanelContainer.new()
		scale_box.add_theme_stylebox_override("panel", _box(INSET_BG, CARD_BORDER, 4, 1, 10, 6))
		col.add_child(scale_box)
		var scale_lbl := _label("", 12, BRONZE_SOFT, 700)
		scale_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		scale_box.add_child(scale_lbl)

		# Action buttons
		var btn_col := VBoxContainer.new()
		btn_col.add_theme_constant_override("separation", 6)
		col.add_child(btn_col)

		var unlock_btn := _button("", 0, 32, true)
		unlock_btn.pressed.connect(_unlock_aspect.bind(spec.id))
		btn_col.add_child(unlock_btn)

		var equip_btn := _button("", 0, 32, true)
		equip_btn.pressed.connect(_equip_aspect.bind(spec.weapon_id, spec.id))
		btn_col.add_child(equip_btn)

		var upgrade_btn := _button("", 0, 30, false)
		upgrade_btn.pressed.connect(_upgrade_aspect.bind(spec.id))
		btn_col.add_child(upgrade_btn)

		_aspect_cards[spec.id] = {
			"panel": card_panel,
			"top_accent": top_accent,
			"crest": crest,
			"preview_model": preview_model,
			"rank_label": rank_lbl,
			"scale_label": scale_lbl,
			"unlock_button": unlock_btn,
			"equip_button": equip_btn,
			"upgrade_button": upgrade_btn,
			"spec": spec,
		}


func _build_aspect_3d_preview(spec: WeaponAspectCatalog.AspectSpec) -> Dictionary:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(0, 102)
	frame.add_theme_stylebox_override("panel", _box(INSET_BG, CARD_BORDER, 4, 1, 2, 2))

	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_child(svc)

	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.process_mode = Node.PROCESS_MODE_ALWAYS
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	svc.add_child(vp)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0a0d14")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.70, 0.76, 0.86)
	env.ambient_light_energy = 1.05
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env_node.environment = env
	vp.add_child(env_node)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-24.0, 42.0, 0.0)
	key_light.light_color = Color(0.98, 0.96, 0.92)
	key_light.light_energy = 2.4
	vp.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(12.0, -135.0, 0.0)
	rim_light.light_color = spec.accent_color.lerp(Color(0.86, 0.92, 1.0), 0.30)
	rim_light.light_energy = 2.0
	vp.add_child(rim_light)

	var model: Node3D = null
	var focus_center := Vector3(0.0, 0.02, -0.08)
	var cam_dist := 0.68
	var view_path := WeaponCatalog.view_scene_path(spec.weapon_id)
	if not view_path.is_empty() and ResourceLoader.exists(view_path):
		var scene := load(view_path) as PackedScene
		if scene != null:
			model = scene.instantiate() as Node3D
			if model != null:
				model.rotation_degrees = Vector3(-4.0, 12.0, 0.0)
				vp.add_child(model)
				WeaponAspectVisuals.apply_to_view(model, spec.weapon_id, spec.id, 1)
				var bounds := _compute_model_aabb(model)
				if bounds.size.length_squared() > 0.0001:
					focus_center = bounds.get_center()
					cam_dist = clampf(bounds.size.length() * 1.12, 0.34, 1.35)

	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.current = true
	var cam_pos := focus_center + Vector3(cam_dist * 0.88, cam_dist * 0.24, cam_dist * 0.42)
	cam.look_at_from_position(cam_pos, focus_center, Vector3.UP)
	vp.add_child(cam)

	return {"panel": frame, "model": model}


func _compute_model_aabb(root: Node3D) -> AABB:
	var combined := AABB()
	var has_any := false
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		if "Flash" in mi.name or "Dust" in mi.name:
			continue
		var aabb := mi.mesh.get_aabb()
		var xf := mi.transform
		var cur: Node = mi.get_parent()
		while cur != null and cur != root:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		var world_aabb := xf * aabb
		combined = world_aabb if not has_any else combined.merge(world_aabb)
		has_any = true
	return combined


func _refresh() -> void:
	if not is_instance_valid(store):
		return
	if not WeaponCatalog.is_valid(selected_weapon_id):
		selected_weapon_id = store.equipped_weapon
	if _aspect_cards.is_empty():
		_rebuild_aspect_cards()

	_wallet.text = "意志碎屑 %d   //   现实锚点 %d" % [store.will_shards, store.reality_anchors]
	if is_instance_valid(_wallet_will_label):
		_wallet_will_label.text = str(store.will_shards)
	if is_instance_valid(_wallet_anchor_label):
		_wallet_anchor_label.text = str(store.reality_anchors)
	var eq_spec := WeaponCatalog.get_spec(store.equipped_weapon)
	var eq_name := eq_spec.display_name if eq_spec != null else store.equipped_weapon
	var eq_lvl := store.get_weapon_level(store.equipped_weapon)
	var eq_aid := store.get_equipped_aspect(store.equipped_weapon)
	var eq_aspec := WeaponAspectCatalog.get_spec(eq_aid)
	var eq_aname := eq_aspec.display_name if eq_aspec != null else "原初"
	var eq_arank := store.get_aspect_rank(eq_aid)
	var rank_suffix := "" if (eq_aspec != null and eq_aspec.is_original()) else " %d阶" % eq_arank
	var holding_weapon := _is_player_holding_weapon()
	if not holding_weapon:
		_equipped_summary.text = "尚未取械 · 请从左侧拿取武器（展示台：%s Lv.%d · 「%s%s」）   |   已解锁 %d / %d" % [
			eq_name, eq_lvl, eq_aname, rank_suffix, store.unlocked_weapons.size(), WeaponCatalog.IDS.size()
		]
	else:
		_equipped_summary.text = "当前出征：%s Lv.%d · 「%s%s」   |   已解锁武器 %d / %d   ·   出征后锁定装备" % [
			eq_name, eq_lvl, eq_aname, rank_suffix, store.unlocked_weapons.size(), WeaponCatalog.IDS.size()
		]

	for spec in WeaponCatalog.all():
		var card: Dictionary = _cards[spec.id]
		var unlocked := store.is_weapon_unlocked(spec.id)
		var equipped := unlocked and store.equipped_weapon == spec.id
		var holding_this := equipped and holding_weapon
		var selected := selected_weapon_id == spec.id
		var lvl := store.get_weapon_level(spec.id) if unlocked else WeaponCatalog.MIN_LEVEL
		var cur_spec := spec.level_spec(lvl)
		var w_aid := store.get_equipped_aspect(spec.id)
		var w_aspec := WeaponAspectCatalog.get_spec(w_aid)
		var w_arank := store.get_aspect_rank(w_aid)

		var panel := card.panel as PanelContainer
		var bg := CARD_SELECTED_BG if selected else (CARD_ACTIVE_BG if equipped else CARD_BG)
		var border := BRONZE if equipped else (STEEL if selected else CARD_BORDER)
		panel.add_theme_stylebox_override("panel", _box(bg, border, 5, 1, 0, 0))

		(card.title as Label).text = spec.display_name
		var aspect_desc := w_aspec.display_name if w_aspec != null else "原初"
		if w_aspec != null and not w_aspec.is_original():
			aspect_desc += " · %d/%d阶" % [w_arank, WeaponAspectCatalog.MAX_RANK]
		(card.aspect_tag as Label).text = "形态：%s" % aspect_desc
		(card.aspect_tag as Label).add_theme_color_override("font_color",
			w_aspec.accent_color if (w_aspec != null and unlocked) else TEXT_MUTED)
		(card.affix as Label).text = "Lv.%d：%s" % [lvl, cur_spec.affix]

		var unlock_btn := card.unlock_button as Button
		var equip_btn := card.equip_button as Button
		var upgrade_btn := card.upgrade_button as Button

		if not unlocked:
			(card.bar as ColorRect).color = Color("2a3140")
			(card.status as Label).text = "未解锁"
			(card.status as Label).add_theme_color_override("font_color", TEXT_MUTED)
			var blocker := store.unlock_weapon_blocker(spec.id)
			unlock_btn.visible = true
			unlock_btn.disabled = not blocker.is_empty()
			unlock_btn.text = "解锁 %d 碎屑" % spec.unlock_will_cost if blocker.is_empty() else "%s (%d)" % [blocker, spec.unlock_will_cost]
			equip_btn.visible = false
			equip_btn.disabled = true
			upgrade_btn.visible = false
			upgrade_btn.disabled = true
		else:
			(card.bar as ColorRect).color = BRONZE_SOFT if equipped else (STEEL_SOFT if selected else STEEL_DIM)
			if holding_this:
				(card.status as Label).text = "持械出战 · Lv.%d" % lvl
			elif equipped:
				(card.status as Label).text = "展示台上 · Lv.%d" % lvl
			else:
				(card.status as Label).text = "Lv.%d / %d" % [lvl, WeaponCatalog.MAX_LEVEL]
			(card.status as Label).add_theme_color_override("font_color", BRONZE_SOFT if equipped else TEXT_BODY)

			unlock_btn.visible = false
			unlock_btn.disabled = true

			equip_btn.visible = true
			var eq_blocker := store.equip_weapon_blocker(spec.id)
			if holding_this:
				equip_btn.disabled = true
				equip_btn.text = "已手持"
			elif equipped:
				equip_btn.disabled = false
				equip_btn.text = "拿取"
			else:
				equip_btn.disabled = not eq_blocker.is_empty()
				equip_btn.text = ("拿取" if not holding_weapon else "装备") if eq_blocker.is_empty() else eq_blocker

			upgrade_btn.visible = true
			if lvl >= WeaponCatalog.MAX_LEVEL:
				upgrade_btn.disabled = true
				upgrade_btn.text = "已满级"
			else:
				var up_blocker := store.upgrade_weapon_blocker(spec.id)
				var anchor_cost := spec.anchor_cost_for_next_level(lvl)
				upgrade_btn.disabled = not up_blocker.is_empty()
				upgrade_btn.text = "升Lv.%d (%d锚)" % [lvl + 1, anchor_cost] if up_blocker.is_empty() else "%s (%d锚)" % [up_blocker, anchor_cost]

	# Refresh Right-Hand Selected Weapon Detail & 3 Aspects
	var sel_spec := WeaponCatalog.get_spec(selected_weapon_id)
	if sel_spec != null:
		var sel_unlocked := store.is_weapon_unlocked(selected_weapon_id)
		var sel_lvl := store.get_weapon_level(selected_weapon_id) if sel_unlocked else WeaponCatalog.MIN_LEVEL
		var sel_cur := sel_spec.level_spec(sel_lvl)
		var sel_aid := store.get_equipped_aspect(selected_weapon_id)
		var sel_aspec := WeaponAspectCatalog.get_spec(sel_aid)
		_detail_title.text = "%s · 三形态共鸣" % sel_spec.display_name
		_detail_meta.text = "Lv.%d / %d   ·   当前形态：%s" % [
			sel_lvl, WeaponCatalog.MAX_LEVEL, sel_aspec.display_name if sel_aspec != null else ""
		]
		_detail_affix.text = "伤害 ×%.2f · 射速 ×%.2f · 弹匣 ×%.2f   |   %s" % [
			sel_cur.damage_mul, sel_cur.fire_rate_mul, sel_cur.magazine_mul, sel_cur.affix
		]

		for raw_aid in _aspect_cards:
			var aid := str(raw_aid)
			var ac: Dictionary = _aspect_cards[raw_aid]
			var aspec := ac["spec"] as WeaponAspectCatalog.AspectSpec
			var a_unlocked := store.is_aspect_unlocked(aid)
			var a_equipped: bool = sel_unlocked and sel_aid == aid
			var a_rank := store.get_aspect_rank(aid) if a_unlocked else WeaponAspectCatalog.MIN_RANK

			var crest := ac["crest"] as AspectCrystalCrest
			crest.configure(aspec, a_unlocked and sel_unlocked, a_equipped, a_rank)

			var pmodel := ac.get("preview_model", null) as Node3D
			if is_instance_valid(pmodel):
				WeaponAspectVisuals.apply_to_view(pmodel, aspec.weapon_id, aid, a_rank)

			var apanel := ac["panel"] as PanelContainer
			var aborder := aspec.accent_color if a_equipped else (CARD_BORDER if not a_unlocked else aspec.secondary_color.lightened(0.22))
			var abg := CARD_ACTIVE_BG if a_equipped else CARD_BG
			apanel.add_theme_stylebox_override("panel", _box(abg, aborder, 5, 1, 0, 0))
			(ac["top_accent"] as ColorRect).color = aspec.accent_color if a_equipped else (aspec.secondary_color if a_unlocked else Color("232a38"))

			var rlbl := ac["rank_label"] as Label
			if aspec.is_original():
				rlbl.text = "默认解锁 · 原初基准"
				rlbl.add_theme_color_override("font_color", TEXT_MUTED)
			elif not a_unlocked:
				rlbl.text = "未解锁 · 需 %d 现实锚点" % aspec.unlock_anchor_cost
				rlbl.add_theme_color_override("font_color", TEXT_MUTED)
			else:
				var pips := _rank_pips(a_rank, WeaponAspectCatalog.MAX_RANK)
				rlbl.text = "等阶 %s  (%d / %d)" % [pips, a_rank, WeaponAspectCatalog.MAX_RANK]
				rlbl.add_theme_color_override("font_color", BRONZE_SOFT if a_rank >= WeaponAspectCatalog.MAX_RANK else aspec.accent_color)

			(ac["scale_label"] as Label).text = WeaponAspectCatalog.format_rank_summary(aid, a_rank)
			(ac["scale_label"] as Label).add_theme_color_override("font_color",
				aspec.accent_color if (a_unlocked and sel_unlocked) else TEXT_MUTED)

			var ubtn := ac["unlock_button"] as Button
			var ebtn := ac["equip_button"] as Button
			var upbtn := ac["upgrade_button"] as Button

			if not a_unlocked:
				var u_block := store.unlock_aspect_blocker(aid)
				ubtn.visible = true
				ubtn.disabled = not u_block.is_empty()
				ubtn.text = "解锁形态 · %d 锚点" % aspec.unlock_anchor_cost if u_block.is_empty() else "%s · %d 锚点" % [u_block, aspec.unlock_anchor_cost]
				ebtn.visible = false
				ebtn.disabled = true
				upbtn.visible = false
				upbtn.disabled = true
			else:
				ubtn.visible = false
				ubtn.disabled = true
				ebtn.visible = true
				var e_block := store.equip_aspect_blocker(selected_weapon_id, aid)
				if a_equipped:
					ebtn.disabled = true
					ebtn.text = "当前已装备此形态"
				else:
					ebtn.disabled = not e_block.is_empty()
					ebtn.text = "装备此形态" if e_block.is_empty() else e_block

				if aspec.is_original():
					upbtn.visible = false
					upbtn.disabled = true
				else:
					upbtn.visible = true
					if a_rank >= WeaponAspectCatalog.MAX_RANK:
						upbtn.disabled = true
						upbtn.text = "已达满阶 (III / III)"
					else:
						var up_block := store.upgrade_aspect_blocker(aid)
						var up_cost := WeaponAspectCatalog.upgrade_cost(aid, a_rank)
						upbtn.disabled = not up_block.is_empty()
						upbtn.text = "升至 %d 阶 · %d 锚点" % [a_rank + 1, up_cost] if up_block.is_empty() else "%s · %d 锚点" % [up_block, up_cost]

	if not _status_notice.is_empty():
		_notice.text = _status_notice
	elif store.load_status == "recovered_backup":
		_notice.text = "主存档校验失败，已读取上次有效备份。"
	elif store.load_status == "invalid":
		_notice.text = "存档校验失败；原文件已保留，军械操作已锁定。"
	else:
		_notice.text = "形态与武器 Lv.1–5 及局内认知改造锤完全正交；解锁与升阶消耗现实锚点。"


func _rank_pips(current: int, total: int) -> String:
	var out := ""
	for i in total:
		out += "◆" if i < current else "◇"
	return out


func _is_player_holding_weapon() -> bool:
	if is_instance_valid(player):
		return player.is_weapon_held()
	return true


func _sync_live_player() -> void:
	if is_instance_valid(store) and is_instance_valid(player):
		var eq_w := store.equipped_weapon
		var eq_a := store.get_equipped_aspect(eq_w)
		player.equip_weapon(eq_w, store.get_weapon_level(eq_w), eq_a, store.get_aspect_rank(eq_a))


func _unlock(id: String) -> void:
	if not is_instance_valid(store):
		return
	var spec := WeaponCatalog.get_spec(id)
	var label := spec.display_name if spec != null else id
	if store.unlock_weapon(id):
		selected_weapon_id = id
		_rebuild_aspect_cards()
		_status_notice = "已解锁「%s」· 本地存档已保存" % label
	else:
		_status_notice = store.last_error
	_refresh()


func _upgrade(id: String) -> void:
	if not is_instance_valid(store):
		return
	var spec := WeaponCatalog.get_spec(id)
	var label := spec.display_name if spec != null else id
	if store.upgrade_weapon(id):
		if id == store.equipped_weapon:
			_sync_live_player()
		_status_notice = "已强化「%s」至 Lv.%d · 本地存档已保存" % [label, store.get_weapon_level(id)]
	else:
		_status_notice = store.last_error
	_refresh()


func _equip(id: String) -> void:
	if not is_instance_valid(store):
		return
	var spec := WeaponCatalog.get_spec(id)
	var label := spec.display_name if spec != null else id
	var was_holding := _is_player_holding_weapon()
	var taking_current_weapon := not was_holding and store.is_weapon_unlocked(id) and store.equipped_weapon == id
	if taking_current_weapon or store.equip_weapon(id):
		selected_weapon_id = id
		_rebuild_aspect_cards()
		_sync_live_player()
		if is_instance_valid(player):
			player.set_weapon_held(true)
		weapon_selected.emit(id, store.get_equipped_aspect(id))
		_status_notice = ("已拿起「%s」· 展示台已清空，可前往心智之门出征" if not was_holding else "已换持「%s」· 第一视角持枪已刷新") % label
	else:
		_status_notice = store.last_error
	_refresh()


func _unlock_aspect(aspect_id: String) -> void:
	if not is_instance_valid(store):
		return
	var spec := WeaponAspectCatalog.get_spec(aspect_id)
	var label := spec.display_name if spec != null else aspect_id
	if store.unlock_aspect(aspect_id):
		_status_notice = "已解锁形态「%s」· 消耗 %d 现实锚点" % [label, spec.unlock_anchor_cost if spec != null else 0]
	else:
		_status_notice = store.last_error
	_refresh()


func _upgrade_aspect(aspect_id: String) -> void:
	if not is_instance_valid(store):
		return
	var spec := WeaponAspectCatalog.get_spec(aspect_id)
	var label := spec.display_name if spec != null else aspect_id
	if store.upgrade_aspect(aspect_id):
		if spec != null and spec.weapon_id == store.equipped_weapon and store.get_equipped_aspect(spec.weapon_id) == aspect_id:
			_sync_live_player()
		_status_notice = "形态「%s」已升至 %d 阶 · 晶体共鸣增强" % [label, store.get_aspect_rank(aspect_id)]
	else:
		_status_notice = store.last_error
	_refresh()


func _equip_aspect(weapon_id: String, aspect_id: String) -> void:
	if not is_instance_valid(store):
		return
	var spec := WeaponAspectCatalog.get_spec(aspect_id)
	var label := spec.display_name if spec != null else aspect_id
	if store.equip_aspect(weapon_id, aspect_id):
		if weapon_id == store.equipped_weapon:
			_sync_live_player()
			if is_instance_valid(player):
				player.set_weapon_held(true)
			weapon_selected.emit(weapon_id, aspect_id)
		_status_notice = "已切换形态为「%s」· 枪模材质已同步" % label
	else:
		_status_notice = store.last_error
	_refresh()


func _box(
	bg: Color,
	border: Color,
	radius: int,
	border_w: int,
	pad_x: int,
	pad_y: int,
	top_edge: Color = Color(0, 0, 0, 0)
) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	if top_edge.a > 0.01:
		s.border_width_top = border_w + 1
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s


func _label(text_val: String, size_px: int, col: Color, weight: int = 500) -> Label:
	var l := Label.new()
	l.text = text_val
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	if weight >= 700:
		l.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.6))
		l.add_theme_constant_override("outline_size", 1)
	return l


func _button(text_val: String, min_w: float, min_h: float, emphasized: bool) -> Button:
	var b := Button.new()
	b.text = text_val
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", TEXT_BRIGHT)
	b.add_theme_color_override("font_hover_color", TEXT_BRIGHT)
	b.add_theme_color_override("font_disabled_color", TEXT_MUTED)
	var border := BRONZE if emphasized else STEEL_DIM
	b.add_theme_stylebox_override("normal", _box(BTN_BG, border, 4, 1, 10, 4))
	b.add_theme_stylebox_override("hover", _box(BTN_HOVER, BRONZE_SOFT if emphasized else STEEL_SOFT, 4, 1, 10, 4))
	b.add_theme_stylebox_override("pressed", _box(INSET_BG, border, 4, 1, 10, 4))
	b.add_theme_stylebox_override("disabled", _box(BTN_DISABLED, Color("1a202c"), 4, 1, 10, 4))
	b.add_theme_stylebox_override("focus", _box(BTN_HOVER, STEEL_SOFT, 4, 1, 10, 4))
	return b


func _divider() -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(0, 1)
	r.color = SHELL_BORDER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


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
	if is_instance_valid(store) and store.changed.is_connected(_refresh):
		store.changed.disconnect(_refresh)
	if not _close_finished:
		if is_instance_valid(store):
			store.save()
		if get_tree() != null:
			get_tree().paused = _was_paused
		Input.mouse_mode = _previous_mouse
