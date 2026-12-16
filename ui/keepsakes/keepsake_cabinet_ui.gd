class_name KeepsakeCabinetUI
extends CanvasLayer
## Ultra-1 Dark Obsidian Skeuomorphic Crystal 8-slot Keepsake Cabinet & Boss Portable Box UI.
## Supports both StasisHub unlimited equip mode and Boss inter-floor 1-free-swap mode.
## Never modifies global HUD nodes.

signal closed
signal keepsake_equipped(keepsake_id: String)

enum Mode { HUB, BOSS_BOX }

const BG_SCRIM := Color(0.025, 0.032, 0.048, 0.84)
const PANEL_BG := Color("0d1017")
const PANEL_INSET := Color("090b10")
const SLOT_BG := Color("121620")
const SLOT_BG_HOVER := Color("181e2c")
const SLOT_BG_LOCKED := Color("0c0e14")
const SLOT_BG_EQUIPPED := Color("1a1714")
const BORDER_SUBTLE := Color("282e3d")
const BORDER_PLATINUM := Color("9fa8b8")
const GOLD_BRIGHT := Color("e2b15a")
const GOLD_MID := Color("a8813c")
const GOLD_DIM := Color("594524")
const PLATINUM_BRIGHT := Color("eef0f6")
const TEXT_BRIGHT := Color("f4f3ee")
const TEXT_BODY := Color("c8ccd6")
const TEXT_MUTED := Color("7d8394")
const LOCK_TINT := Color("565c6c")
const VIOLET_ACCENT := Color("b48cf2")


class KeepsakeCrestCanvas extends Control:
	var keepsake_id: String = KeepsakeCatalog.DEFAULT_KEEPSAKE_ID
	var unlocked: bool = true
	var rank: int = 1
	var equipped: bool = false
	var selected: bool = false

	func configure(id: String, is_unlocked: bool, item_rank: int, is_equipped: bool, is_selected: bool) -> void:
		keepsake_id = id
		unlocked = is_unlocked
		rank = clampi(item_rank, 1, 3)
		equipped = is_equipped
		selected = is_selected
		queue_redraw()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		var c := rect.size * 0.5
		var r := minf(rect.size.x, rect.size.y) * 0.44
		var accent := KeepsakeCatalog.accent_color(keepsake_id) if unlocked else Color("4a4f5e")
		var metal := Color("d6b268") if unlocked else Color("3a3e4a")
		var obsidian := Color("151924") if unlocked else Color("101218")
		var spec := Color(1.0, 1.0, 1.0, 0.42 if unlocked else 0.08)

		# Recessed octagonal crystal backplate
		var plate_pts := _regular_poly(c, r * 1.02, 8, PI / 8.0)
		draw_colored_polygon(plate_pts, Color("090b10"))
		var inner_pts := _regular_poly(c, r * 0.90, 8, PI / 8.0)
		draw_colored_polygon(inner_pts, obsidian.lerp(accent, 0.14 if unlocked else 0.02))
		# Diagonal crystal facet gloss
		var sheen := PackedVector2Array([
			c + Vector2(-r * 0.68, -r * 0.55),
			c + Vector2(r * 0.12, -r * 0.78),
			c + Vector2(-r * 0.18, r * 0.35),
			c + Vector2(-r * 0.75, r * 0.08),
		])
		draw_colored_polygon(sheen, Color(accent.r, accent.g, accent.b, 0.10 if unlocked else 0.03))
		# Outer beveled frame
		var frame_col := GOLD_BRIGHT if equipped else (accent if selected else metal.darkened(0.25))
		_draw_closed_poly(plate_pts, frame_col, 2.0 if (equipped or selected) else 1.4)
		_draw_closed_poly(inner_pts, Color(frame_col.r, frame_col.g, frame_col.b, 0.40), 1.0)

		# Relic-specific faceted vector icon
		match KeepsakeCatalog.icon_kind(keepsake_id):
			"gear":
				for i in 8:
					var ang := float(i) * TAU / 8.0
					var p0 := c + Vector2(cos(ang), sin(ang)) * (r * 0.50)
					var p1 := c + Vector2(cos(ang), sin(ang)) * (r * 0.74)
					draw_line(p0, p1, metal, maxf(3.0, r * 0.16))
				draw_arc(c, r * 0.48, 0.0, TAU, 24, metal, maxf(2.4, r * 0.13), true)
				draw_colored_polygon(_regular_poly(c, r * 0.25, 4, 0.0), accent)
				draw_line(c + Vector2(-r * 0.12, -r * 0.12), c + Vector2(r * 0.12, -r * 0.02), spec, 1.4)
			"monocle":
				var lens_c := c + Vector2(-r * 0.05, -r * 0.04)
				draw_colored_polygon(_regular_poly(lens_c, r * 0.44, 12, 0.0), Color(accent.r, accent.g, accent.b, 0.38 if unlocked else 0.14))
				draw_arc(lens_c, r * 0.46, 0.0, TAU, 24, metal, maxf(2.2, r * 0.11), true)
				# Rift fracture line across lens
				draw_line(lens_c + Vector2(-r * 0.34, -r * 0.18), lens_c + Vector2(r * 0.04, r * 0.04), accent.lightened(0.35), 2.0)
				draw_line(lens_c + Vector2(r * 0.04, r * 0.04), lens_c + Vector2(r * 0.34, r * 0.24), accent.lightened(0.35), 1.8)
				draw_line(lens_c + Vector2(r * 0.40, r * 0.20), c + Vector2(r * 0.54, r * 0.62), metal, 2.2)
				draw_colored_polygon(_regular_poly(c + Vector2(r * 0.54, r * 0.64), r * 0.11, 4, 0.0), accent)
			"newsprint":
				var left_page := PackedVector2Array([
					c + Vector2(-r * 0.56, -r * 0.48),
					c + Vector2(-r * 0.02, -r * 0.36),
					c + Vector2(-r * 0.02, r * 0.54),
					c + Vector2(-r * 0.56, r * 0.42),
				])
				var right_page := PackedVector2Array([
					c + Vector2(r * 0.02, -r * 0.36),
					c + Vector2(r * 0.56, -r * 0.50),
					c + Vector2(r * 0.56, r * 0.40),
					c + Vector2(r * 0.02, r * 0.54),
				])
				draw_colored_polygon(left_page, obsidian.lightened(0.08))
				draw_colored_polygon(right_page, obsidian.lightened(0.04))
				_draw_closed_poly(left_page, metal, 1.6)
				_draw_closed_poly(right_page, metal, 1.6)
				for row_i in 3:
					var y := -r * 0.18 + float(row_i) * r * 0.22
					draw_line(c + Vector2(-r * 0.44, y - r * 0.04), c + Vector2(-r * 0.12, y + r * 0.02), accent, 2.0)
					draw_line(c + Vector2(r * 0.12, y + r * 0.02), c + Vector2(r * 0.44, y - r * 0.04), accent, 2.0)
			"boat":
				var hull := PackedVector2Array([
					c + Vector2(-r * 0.66, r * 0.12),
					c + Vector2(r * 0.66, r * 0.12),
					c + Vector2(r * 0.42, r * 0.46),
					c + Vector2(-r * 0.42, r * 0.46),
				])
				var sail := PackedVector2Array([
					c + Vector2(0.0, -r * 0.62),
					c + Vector2(r * 0.36, r * 0.10),
					c + Vector2(-r * 0.36, r * 0.10),
				])
				draw_colored_polygon(hull, obsidian.lightened(0.10))
				draw_colored_polygon(sail, Color(accent.r, accent.g, accent.b, 0.72 if unlocked else 0.22))
				_draw_closed_poly(hull, metal, 1.8)
				_draw_closed_poly(sail, accent.lightened(0.25), 1.8)
				draw_line(c + Vector2(0.0, -r * 0.62), c + Vector2(0.0, r * 0.44), spec, 1.4)
			"emblem":
				var crown := PackedVector2Array([
					c + Vector2(-r * 0.56, r * 0.38),
					c + Vector2(-r * 0.62, -r * 0.22),
					c + Vector2(-r * 0.24, r * 0.02),
					c + Vector2(0.0, -r * 0.58),
					c + Vector2(r * 0.24, r * 0.02),
					c + Vector2(r * 0.62, -r * 0.22),
					c + Vector2(r * 0.56, r * 0.38),
				])
				draw_colored_polygon(crown, accent.darkened(0.18))
				_draw_closed_poly(crown, PLATINUM_BRIGHT if unlocked else metal, 1.8)
				draw_colored_polygon(_regular_poly(c + Vector2(0.0, r * 0.06), r * 0.22, 4, 0.0), accent)
				draw_line(c + Vector2(-r * 0.48, r * 0.48), c + Vector2(r * 0.48, r * 0.48), GOLD_BRIGHT if unlocked else metal, 2.2)
			"hourglass":
				var top_cone := PackedVector2Array([
					c + Vector2(-r * 0.42, -r * 0.48),
					c + Vector2(r * 0.42, -r * 0.48),
					c + Vector2(0.0, -r * 0.02),
				])
				var bot_cone := PackedVector2Array([
					c + Vector2(0.0, r * 0.02),
					c + Vector2(r * 0.42, r * 0.48),
					c + Vector2(-r * 0.42, r * 0.48),
				])
				draw_colored_polygon(top_cone, Color(accent.r, accent.g, accent.b, 0.68 if unlocked else 0.2))
				draw_colored_polygon(bot_cone, Color(accent.r, accent.g, accent.b, 0.45 if unlocked else 0.14))
				_draw_closed_poly(top_cone, metal, 1.7)
				_draw_closed_poly(bot_cone, metal, 1.7)
				draw_line(c + Vector2(-r * 0.52, -r * 0.54), c + Vector2(r * 0.52, -r * 0.54), metal, 2.8)
				draw_line(c + Vector2(-r * 0.52, r * 0.54), c + Vector2(r * 0.52, r * 0.54), metal, 2.8)
				draw_circle(c, maxf(2.0, r * 0.09), accent.lightened(0.3))
			"pebble":
				var gem := PackedVector2Array([
					c + Vector2(0.0, -r * 0.62),
					c + Vector2(r * 0.48, -r * 0.08),
					c + Vector2(r * 0.30, r * 0.52),
					c + Vector2(-r * 0.30, r * 0.52),
					c + Vector2(-r * 0.48, -r * 0.08),
				])
				draw_colored_polygon(gem, accent.darkened(0.08))
				var facet := PackedVector2Array([
					c + Vector2(0.0, -r * 0.62),
					c + Vector2(r * 0.48, -r * 0.08),
					c + Vector2(0.0, r * 0.12),
					c + Vector2(-r * 0.24, -r * 0.16),
				])
				draw_colored_polygon(facet, spec)
				_draw_closed_poly(gem, metal, 1.8)
				draw_line(c + Vector2(-r * 0.44, -r * 0.06), c + Vector2(r * 0.44, r * 0.14), GOLD_BRIGHT if unlocked else metal, 1.8)
			"watch":
				draw_colored_polygon(_regular_poly(c + Vector2(0.0, r * 0.06), r * 0.52, 16, 0.0), obsidian.lightened(0.08))
				draw_arc(c + Vector2(0.0, r * 0.06), r * 0.52, 0.0, TAU, 28, metal, maxf(2.4, r * 0.11), true)
				draw_line(c + Vector2(0.0, -r * 0.46), c + Vector2(0.0, -r * 0.66), metal, 3.0)
				draw_arc(c + Vector2(0.0, -r * 0.70), r * 0.12, 0.0, TAU, 16, metal, 1.8, true)
				draw_line(c + Vector2(0.0, r * 0.06), c + Vector2(0.0, -r * 0.26), accent, 2.2)
				draw_line(c + Vector2(0.0, r * 0.06), c + Vector2(r * 0.28, r * 0.06), accent, 2.2)
				draw_circle(c + Vector2(0.0, r * 0.06), maxf(2.4, r * 0.10), GOLD_BRIGHT if unlocked else metal)
			_:
				draw_colored_polygon(_regular_poly(c, r * 0.5, 4, 0.0), accent)

		# Locked seal overlay
		if not unlocked:
			var lock_c := c + Vector2(r * 0.44, r * 0.44)
			var lr := maxf(6.0, r * 0.24)
			draw_rect(Rect2(lock_c - Vector2(lr * 0.72, lr * 0.35), Vector2(lr * 1.44, lr * 1.05)), Color("1b1f2a"), true)
			draw_rect(Rect2(lock_c - Vector2(lr * 0.72, lr * 0.35), Vector2(lr * 1.44, lr * 1.05)), Color("7d8394"), false, 1.5)
			draw_arc(lock_c + Vector2(0.0, -lr * 0.35), lr * 0.45, PI, TAU, 12, Color("9fa8b8"), 1.6, true)

	func _regular_poly(center: Vector2, radius: float, sides: int, phase: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in sides:
			var ang := phase + float(i) * TAU / float(sides)
			pts.append(center + Vector2(cos(ang), sin(ang)) * radius)
		return pts

	func _draw_closed_poly(pts: PackedVector2Array, color: Color, width: float) -> void:
		if pts.size() < 2:
			return
		for i in pts.size():
			draw_line(pts[i], pts[(i + 1) % pts.size()], color, width, true)


var _store: MetaProgressionStore
var _player: Player
var _mode: int = Mode.HUB
var _swap_available: bool = true
var _swap_callback: Callable = Callable()
var _selected_id: String = KeepsakeCatalog.DEFAULT_KEEPSAKE_ID
var _previous_mouse := Input.MOUSE_MODE_CAPTURED
var _previous_pause := false
var _closed_emitted := false

var _mode_badge: Label
var _header_title: Label
var _equipped_pill: Label
var _close_button: Button
var _status_banner: Label
var _slot_buttons: Dictionary = {}
var _slot_cards: Dictionary = {}
var _slot_crests: Dictionary = {}
var _slot_stars: Dictionary = {}
var _slot_progress_labels: Dictionary = {}
var _slot_progress_bars: Dictionary = {}
var _slot_badges: Dictionary = {}

var _detail_crest: KeepsakeCrestCanvas
var _detail_name: Label
var _detail_en_name: Label
var _detail_category: Label
var _detail_stars: Label
var _detail_progress_text: Label
var _detail_progress_bar: ProgressBar
var _detail_effect: Label
var _detail_tier_labels: Array[Label] = []
var _detail_tier_panels: Array[PanelContainer] = []
var _detail_unlock_panel: PanelContainer
var _detail_unlock_label: Label
var _action_button: Button
var _closing := false
var _motion: CrystalModalMotion


func _ready() -> void:
	layer = 42
	process_mode = Node.PROCESS_MODE_ALWAYS
	_previous_mouse = Input.mouse_mode
	_previous_pause = get_tree().paused
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	if _motion != null:
		_motion.play_open(_slot_cards.values())


func setup(store: MetaProgressionStore, player: Player = null, mode: int = Mode.HUB,
		swap_available := true, swap_callback: Callable = Callable()) -> void:
	if _store != null and _store.changed.is_connected(_refresh):
		_store.changed.disconnect(_refresh)
	_store = store
	_player = player
	_mode = mode
	_swap_available = swap_available
	_swap_callback = swap_callback
	if _store != null:
		if not _store.changed.is_connected(_refresh):
			_store.changed.connect(_refresh)
		_selected_id = _store.equipped_keepsake if KeepsakeCatalog.is_valid(_store.equipped_keepsake) else KeepsakeCatalog.DEFAULT_KEEPSAKE_ID
	_refresh()


func select_keepsake(id: String) -> void:
	if not KeepsakeCatalog.is_valid(id):
		return
	_selected_id = id
	_refresh()


func _sharp_box(bg: Color, border: Color, border_w := 1, pad_x := 10, pad_y := 8,
		shadow_offset := Vector2.ZERO, top_border_w := -1) -> StyleBoxFlat:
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
		s.shadow_color = Color(0.0, 0.0, 0.0, 0.62)
		s.shadow_size = 0
		s.shadow_offset = shadow_offset
	return s


func _style_button(btn: Button, bg: Color, hover_bg: Color, border: Color, hover_border: Color,
		text_col: Color, font_size := 14, pad_x := 14, pad_y := 8) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_override("font", CrystalStyle.font_mono(700))
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", TEXT_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", TEXT_BRIGHT)
	btn.add_theme_color_override("font_disabled_color", TEXT_MUTED)
	btn.add_theme_stylebox_override("normal", _sharp_box(bg, border, 2, pad_x, pad_y, Vector2(2, 2)))
	btn.add_theme_stylebox_override("hover", _sharp_box(hover_bg, hover_border, 2, pad_x, pad_y, Vector2(2, 2)))
	btn.add_theme_stylebox_override("pressed", _sharp_box(bg.darkened(0.15), hover_border, 2, pad_x, pad_y))
	btn.add_theme_stylebox_override("disabled", _sharp_box(SLOT_BG_LOCKED, BORDER_SUBTLE, 1, pad_x, pad_y))


func _make_progress_bar(accent: Color, height := 8) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, height)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("080a0f")
	bg.border_color = BORDER_SUBTLE
	bg.set_border_width_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = accent
	fill.border_color = accent.lightened(0.28)
	fill.border_width_top = 1
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.name = "Scrim"
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = BG_SCRIM
	add_child(scrim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	CrystalStyle.apply_theme(center)
	add_child(center)

	var frame := PanelContainer.new()
	frame.name = "CabinetFrame"
	frame.custom_minimum_size = Vector2(1180, 644)
	frame.add_theme_stylebox_override("panel", _sharp_box(PANEL_BG, GOLD_MID, 2, 18, 16, Vector2(8, 8), 4))
	center.add_child(frame)
	CrystalModalOrnaments.attach_frame(frame, {"corner_scale": 0.86})
	_motion = CrystalModalMotion.create(self, scrim, frame, {"slide_target": center})

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	frame.add_child(root_vbox)

	# --- Header bar ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_vbox.add_child(header)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	header.add_child(title_col)

	_header_title = Label.new()
	_header_title.text = "心锚陈列柜  //  MIND ANCHOR KEEPSAKES"
	_header_title.add_theme_font_override("font", CrystalStyle.font_serif(700))
	_header_title.add_theme_font_size_override("font_size", 22)
	_header_title.add_theme_color_override("font_color", TEXT_BRIGHT)
	title_col.add_child(_header_title)

	_mode_badge = Label.new()
	_mode_badge.text = "静滞圣殿陈列柜 · 携带信物通关 12 房升 2★ / 28 房升 3★"
	_mode_badge.add_theme_font_override("font", CrystalStyle.font_sans(500))
	_mode_badge.add_theme_font_size_override("font_size", 12)
	_mode_badge.add_theme_color_override("font_color", GOLD_BRIGHT)
	title_col.add_child(_mode_badge)

	var pill_panel := PanelContainer.new()
	pill_panel.add_theme_stylebox_override("panel", _sharp_box(SLOT_BG_EQUIPPED, GOLD_MID, 1, 12, 6))
	header.add_child(pill_panel)
	_equipped_pill = Label.new()
	_equipped_pill.text = "当前装备：铂金冠印 ★☆☆"
	_equipped_pill.add_theme_font_override("font", CrystalStyle.font_mono(700))
	_equipped_pill.add_theme_font_size_override("font_size", 12)
	_equipped_pill.add_theme_color_override("font_color", GOLD_BRIGHT)
	pill_panel.add_child(_equipped_pill)

	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = "[ ESC ] 关闭"
	_style_button(_close_button, SLOT_BG, SLOT_BG_HOVER, BORDER_PLATINUM, GOLD_BRIGHT, TEXT_BODY, 12, 12, 6)
	_close_button.pressed.connect(close)
	header.add_child(_close_button)

	# Divider line
	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0, 1)
	div.color = GOLD_DIM
	root_vbox.add_child(div)

	# --- Body: Left 2x4 Grid + Right Inspector ---
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	root_vbox.add_child(body)

	var grid_panel := PanelContainer.new()
	grid_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_panel.size_flags_stretch_ratio = 1.48
	grid_panel.add_theme_stylebox_override("panel", _sharp_box(PANEL_INSET, BORDER_SUBTLE, 2, 12, 12))
	body.add_child(grid_panel)

	var grid := GridContainer.new()
	grid.name = "KeepsakeGrid"
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid_panel.add_child(grid)

	for id in KeepsakeCatalog.IDS:
		var slot := _build_slot_card(id)
		grid.add_child(slot)

	# --- Right Inspector ---
	var inspector := PanelContainer.new()
	inspector.name = "InspectorPanel"
	inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector.size_flags_stretch_ratio = 1.0
	inspector.add_theme_stylebox_override("panel", _sharp_box(SLOT_BG, BORDER_PLATINUM, 2, 14, 14, Vector2(3, 3), 3))
	body.add_child(inspector)

	var insp_v := VBoxContainer.new()
	insp_v.add_theme_constant_override("separation", 10)
	inspector.add_child(insp_v)

	# Inspector top identity row
	var id_row := HBoxContainer.new()
	id_row.add_theme_constant_override("separation", 12)
	insp_v.add_child(id_row)

	_detail_crest = KeepsakeCrestCanvas.new()
	_detail_crest.custom_minimum_size = Vector2(78, 78)
	id_row.add_child(_detail_crest)

	var id_text := VBoxContainer.new()
	id_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_text.add_theme_constant_override("separation", 2)
	id_row.add_child(id_text)

	_detail_category = Label.new()
	_detail_category.add_theme_font_override("font", CrystalStyle.font_mono(700))
	_detail_category.add_theme_font_size_override("font_size", 11)
	_detail_category.add_theme_color_override("font_color", GOLD_BRIGHT)
	id_text.add_child(_detail_category)

	_detail_name = Label.new()
	_detail_name.add_theme_font_override("font", CrystalStyle.font_serif(700))
	_detail_name.add_theme_font_size_override("font_size", 22)
	_detail_name.add_theme_color_override("font_color", TEXT_BRIGHT)
	id_text.add_child(_detail_name)

	_detail_en_name = Label.new()
	_detail_en_name.add_theme_font_override("font", CrystalStyle.font_mono(500))
	_detail_en_name.add_theme_font_size_override("font_size", 10)
	_detail_en_name.add_theme_color_override("font_color", TEXT_MUTED)
	id_text.add_child(_detail_en_name)

	_detail_stars = Label.new()
	_detail_stars.add_theme_font_override("font", CrystalStyle.font_mono(700))
	_detail_stars.add_theme_font_size_override("font_size", 16)
	_detail_stars.add_theme_color_override("font_color", GOLD_BRIGHT)
	id_text.add_child(_detail_stars)

	# Rank progress box
	var prog_box := PanelContainer.new()
	prog_box.add_theme_stylebox_override("panel", _sharp_box(PANEL_INSET, BORDER_SUBTLE, 1, 10, 8))
	insp_v.add_child(prog_box)
	var prog_v := VBoxContainer.new()
	prog_v.add_theme_constant_override("separation", 5)
	prog_box.add_child(prog_v)

	_detail_progress_text = Label.new()
	_detail_progress_text.add_theme_font_override("font", CrystalStyle.font_mono(700))
	_detail_progress_text.add_theme_font_size_override("font_size", 12)
	_detail_progress_text.add_theme_color_override("font_color", TEXT_BRIGHT)
	prog_v.add_child(_detail_progress_text)

	_detail_progress_bar = _make_progress_bar(GOLD_BRIGHT, 9)
	prog_v.add_child(_detail_progress_bar)

	# Main effect description
	var eff_box := PanelContainer.new()
	eff_box.add_theme_stylebox_override("panel", _sharp_box(PANEL_INSET, BORDER_SUBTLE, 1, 10, 9))
	insp_v.add_child(eff_box)
	_detail_effect = Label.new()
	_detail_effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_effect.add_theme_font_override("font", CrystalStyle.font_sans(500))
	_detail_effect.add_theme_font_size_override("font_size", 13)
	_detail_effect.add_theme_color_override("font_color", TEXT_BRIGHT)
	eff_box.add_child(_detail_effect)

	# 3 rank tier breakdown rows
	var tiers_v := VBoxContainer.new()
	tiers_v.add_theme_constant_override("separation", 4)
	insp_v.add_child(tiers_v)
	for i in 3:
		var tp := PanelContainer.new()
		tp.add_theme_stylebox_override("panel", _sharp_box(PANEL_INSET, BORDER_SUBTLE, 1, 8, 5))
		tiers_v.add_child(tp)
		var tl := Label.new()
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.add_theme_font_override("font", CrystalStyle.font_sans(500))
		tl.add_theme_font_size_override("font_size", 11)
		tl.add_theme_color_override("font_color", TEXT_BODY)
		tp.add_child(tl)
		_detail_tier_panels.append(tp)
		_detail_tier_labels.append(tl)

	# Unlock condition / Lore panel
	_detail_unlock_panel = PanelContainer.new()
	_detail_unlock_panel.add_theme_stylebox_override("panel", _sharp_box(Color("161222"), VIOLET_ACCENT, 1, 10, 8))
	insp_v.add_child(_detail_unlock_panel)
	_detail_unlock_label = Label.new()
	_detail_unlock_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_unlock_label.add_theme_font_override("font", CrystalStyle.font_sans(500))
	_detail_unlock_label.add_theme_font_size_override("font_size", 12)
	_detail_unlock_label.add_theme_color_override("font_color", TEXT_BODY)
	_detail_unlock_panel.add_child(_detail_unlock_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	insp_v.add_child(spacer)

	# Action button + feedback
	_action_button = Button.new()
	_action_button.name = "EquipActionButton"
	_action_button.custom_minimum_size = Vector2(0, 42)
	_style_button(_action_button, Color("292012"), Color("3b2d18"), GOLD_BRIGHT, PLATINUM_BRIGHT, GOLD_BRIGHT, 14, 16, 10)
	_action_button.pressed.connect(_on_action_pressed)
	insp_v.add_child(_action_button)

	_status_banner = Label.new()
	_status_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_banner.add_theme_font_override("font", CrystalStyle.font_sans(500))
	_status_banner.add_theme_font_size_override("font_size", 12)
	_status_banner.add_theme_color_override("font_color", TEXT_MUTED)
	_status_banner.text = "点击左侧陈列龛查看详述并切换心锚信物"
	insp_v.add_child(_status_banner)


func _build_slot_card(id: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "SlotCard_%s" % id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _sharp_box(SLOT_BG, BORDER_SUBTLE, 2, 8, 8, Vector2(2, 2)))
	_slot_cards[id] = card

	var stack := MarginContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_child(stack)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(v)

	var crest_center := CenterContainer.new()
	crest_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(crest_center)
	var crest := KeepsakeCrestCanvas.new()
	crest.custom_minimum_size = Vector2(68, 68)
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crest_center.add_child(crest)
	_slot_crests[id] = crest

	var name_lbl := Label.new()
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.text = KeepsakeCatalog.display_name(id)
	name_lbl.add_theme_font_override("font", CrystalStyle.font_serif(700))
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.add_theme_color_override("font_color", TEXT_BRIGHT)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(name_lbl)

	var en_lbl := Label.new()
	en_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	en_lbl.text = KeepsakeCatalog.english_name(id)
	en_lbl.add_theme_font_override("font", CrystalStyle.font_mono(500))
	en_lbl.add_theme_font_size_override("font_size", 9)
	en_lbl.add_theme_color_override("font_color", TEXT_MUTED)
	en_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(en_lbl)

	var stars_row := HBoxContainer.new()
	stars_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stars_row.add_theme_constant_override("separation", 6)
	stars_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(stars_row)

	var stars_lbl := Label.new()
	stars_lbl.add_theme_font_override("font", CrystalStyle.font_mono(700))
	stars_lbl.add_theme_font_size_override("font_size", 12)
	stars_lbl.add_theme_color_override("font_color", GOLD_BRIGHT)
	stars_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stars_row.add_child(stars_lbl)
	_slot_stars[id] = stars_lbl

	var prog_lbl := Label.new()
	prog_lbl.add_theme_font_override("font", CrystalStyle.font_mono(500))
	prog_lbl.add_theme_font_size_override("font_size", 10)
	prog_lbl.add_theme_color_override("font_color", TEXT_BODY)
	prog_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stars_row.add_child(prog_lbl)
	_slot_progress_labels[id] = prog_lbl

	var bar := _make_progress_bar(KeepsakeCatalog.accent_color(id), 5)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(bar)
	_slot_progress_bars[id] = bar

	var badge := Label.new()
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_override("font", CrystalStyle.font_mono(700))
	badge.add_theme_font_size_override("font_size", 10)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(badge)
	_slot_badges[id] = badge

	# Transparent click overlay button so the entire recessed card is clickable
	var btn := Button.new()
	btn.name = "Select_%s" % id
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(func(): select_keepsake(id))
	stack.add_child(btn)
	_slot_buttons[id] = btn

	return card


func _refresh() -> void:
	if _store == null:
		return
	var equipped := _store.equipped_keepsake
	var eq_rank := _store.keepsake_rank(equipped)
	_equipped_pill.text = "当前装备：%s  %s" % [KeepsakeCatalog.display_name(equipped), KeepsakeCatalog.stars_text(eq_rank)]

	if _mode == Mode.BOSS_BOX:
		_header_title.text = "便携心锚盒  //  PORTABLE KEEPSAKE BOX"
		if _swap_available:
			_mode_badge.text = "Boss 战后过渡区 · 本层可免费更换 1 次心锚信物（换下无瑕白石会清零本局叠加）"
			_mode_badge.add_theme_color_override("font_color", GOLD_BRIGHT)
		else:
			_mode_badge.text = "本层便携心锚盒已使用并锁定 · 下一层 Boss 战后将重新开启"
			_mode_badge.add_theme_color_override("font_color", VIOLET_ACCENT)
	else:
		_header_title.text = "心锚陈列柜  //  MIND ANCHOR KEEPSAKES"
		_mode_badge.text = "静滞圣殿陈列柜 · 携带信物累计清房 12 升 2★ / 28 升 3★"
		_mode_badge.add_theme_color_override("font_color", GOLD_BRIGHT)

	for id in KeepsakeCatalog.IDS:
		var unlocked := _store.is_keepsake_unlocked(id)
		var clears := _store.keepsake_clear_count(id)
		var rank := _store.keepsake_rank(id)
		var is_eq := id == equipped
		var is_sel := id == _selected_id
		var accent := KeepsakeCatalog.accent_color(id)

		var crest := _slot_crests[id] as KeepsakeCrestCanvas
		crest.configure(id, unlocked, rank, is_eq, is_sel)

		var stars_lbl := _slot_stars[id] as Label
		stars_lbl.text = KeepsakeCatalog.stars_text(rank) if unlocked else "☆☆☆"
		stars_lbl.add_theme_color_override("font_color", GOLD_BRIGHT if unlocked else LOCK_TINT)

		var prog_lbl := _slot_progress_labels[id] as Label
		prog_lbl.text = KeepsakeCatalog.progress_text(clears) if unlocked else "未解锁"
		prog_lbl.add_theme_color_override("font_color", TEXT_BODY if unlocked else TEXT_MUTED)

		var bar := _slot_progress_bars[id] as ProgressBar
		bar.value = KeepsakeCatalog.progress_fraction(clears) * 100.0 if unlocked else 0.0

		var badge := _slot_badges[id] as Label
		if is_eq:
			badge.text = "◆ 装备中"
			badge.add_theme_color_override("font_color", GOLD_BRIGHT)
		elif unlocked:
			badge.text = "已解锁"
			badge.add_theme_color_override("font_color", accent.lightened(0.18))
		else:
			badge.text = "◇ 未解锁"
			badge.add_theme_color_override("font_color", TEXT_MUTED)

		var card := _slot_cards[id] as PanelContainer
		var bg := SLOT_BG_EQUIPPED if is_eq else (SLOT_BG if unlocked else SLOT_BG_LOCKED)
		if is_sel:
			bg = bg.lightened(0.06)
		var border := GOLD_BRIGHT if is_eq else (accent if (is_sel and unlocked) else (BORDER_PLATINUM if is_sel else BORDER_SUBTLE))
		var top_w := 3 if (is_eq or is_sel) else 2
		card.add_theme_stylebox_override("panel", _sharp_box(bg, border, 2 if (is_eq or is_sel) else 1, 8, 8, Vector2(2, 2), top_w))

	_refresh_inspector()


func _refresh_inspector() -> void:
	var id := _selected_id
	var unlocked := _store.is_keepsake_unlocked(id)
	var clears := _store.keepsake_clear_count(id)
	var rank := _store.keepsake_rank(id)
	var is_eq := id == _store.equipped_keepsake
	var accent := KeepsakeCatalog.accent_color(id)
	var counters := _store.keepsake_unlock_counters()

	_detail_crest.configure(id, unlocked, rank, is_eq, true)
	_detail_category.text = KeepsakeCatalog.category_label(id)
	_detail_category.add_theme_color_override("font_color", accent if unlocked else TEXT_MUTED)
	_detail_name.text = KeepsakeCatalog.display_name(id)
	_detail_en_name.text = KeepsakeCatalog.english_name(id)
	_detail_stars.text = "%s  (%d★)" % [KeepsakeCatalog.stars_text(rank), rank] if unlocked else "☆☆☆  (未解锁)"
	_detail_stars.add_theme_color_override("font_color", GOLD_BRIGHT if unlocked else LOCK_TINT)

	if not unlocked:
		_detail_progress_text.text = "升星进度：解锁后携带清房累计（12 房→2★ · 28 房→3★）"
		_detail_progress_bar.value = 0.0
	elif rank >= KeepsakeCatalog.MAX_RANK:
		_detail_progress_text.text = "清房升星：%d / %d  ·  已达 3★ 满级" % [clears, KeepsakeCatalog.STAR_3_CLEARS]
		_detail_progress_bar.value = 100.0
	else:
		var next_thr := KeepsakeCatalog.next_rank_threshold(clears)
		_detail_progress_text.text = "清房升星：%d / %d  →  %d★" % [clears, next_thr, rank + 1]
		_detail_progress_bar.value = KeepsakeCatalog.progress_fraction(clears) * 100.0

	_detail_effect.text = KeepsakeCatalog.describe_effect(id, rank)

	var tier_lines := KeepsakeCatalog.rank_tier_lines(id)
	for i in mini(3, tier_lines.size()):
		var active_tier := unlocked and (i + 1 == rank)
		_detail_tier_labels[i].text = ("▸ " if active_tier else "  ") + tier_lines[i]
		_detail_tier_labels[i].add_theme_color_override("font_color", TEXT_BRIGHT if active_tier else TEXT_MUTED)
		var border := GOLD_BRIGHT if active_tier else BORDER_SUBTLE
		var bg := SLOT_BG_EQUIPPED if active_tier else PANEL_INSET
		_detail_tier_panels[i].add_theme_stylebox_override("panel", _sharp_box(bg, border, 1, 8, 5, Vector2.ZERO, 1))

	if unlocked:
		_detail_unlock_panel.add_theme_stylebox_override("panel", _sharp_box(PANEL_INSET, BORDER_SUBTLE, 1, 10, 8))
		_detail_unlock_label.text = str(KeepsakeCatalog.spec(id).get("lore", ""))
		_detail_unlock_label.add_theme_color_override("font_color", TEXT_BODY)
	else:
		_detail_unlock_panel.add_theme_stylebox_override("panel", _sharp_box(Color("191324"), VIOLET_ACCENT, 2, 10, 8))
		_detail_unlock_label.text = "%s\n%s" % [
			KeepsakeCatalog.unlock_progress_text(id, counters, false),
			KeepsakeCatalog.unlock_hint(id),
		]
		_detail_unlock_label.add_theme_color_override("font_color", Color("e4d6ff"))

	if not unlocked:
		_action_button.disabled = true
		_action_button.text = "尚未解锁此心锚信物"
	elif is_eq:
		_action_button.disabled = true
		_action_button.text = "◆ 当前已装备"
	elif _mode == Mode.BOSS_BOX and not _swap_available:
		_action_button.disabled = true
		_action_button.text = "本层已更换 · 便携心锚盒已锁定"
	else:
		_action_button.disabled = false
		_action_button.text = "免费更换为此心锚（消耗本层 1 次）" if _mode == Mode.BOSS_BOX else "装备此心锚信物"


func _on_action_pressed() -> void:
	if _store == null:
		return
	if not _store.is_keepsake_unlocked(_selected_id):
		return
	if _selected_id == _store.equipped_keepsake:
		return
	if _mode == Mode.BOSS_BOX:
		if not _swap_available:
			return
		var ok := false
		if _swap_callback.is_valid():
			ok = bool(_swap_callback.call(_selected_id))
		else:
			ok = _store.equip_keepsake(_selected_id, true)
		if ok:
			_swap_available = false
			_status_banner.text = "已更换为【%s】，本层便携心锚盒已锁定" % KeepsakeCatalog.display_name(_selected_id)
			_status_banner.add_theme_color_override("font_color", GOLD_BRIGHT)
			keepsake_equipped.emit(_selected_id)
			_refresh()
		else:
			_status_banner.text = "存档写入失败，心锚更换未生效，请重试"
			_status_banner.add_theme_color_override("font_color", Color("e05844"))
			_refresh()
	else:
		if _store.equip_keepsake(_selected_id, true):
			if is_instance_valid(_player):
				_store.apply_to_player(_player)
			_status_banner.text = "已装备心锚信物：【%s】" % KeepsakeCatalog.display_name(_selected_id)
			_status_banner.add_theme_color_override("font_color", GOLD_BRIGHT)
			keepsake_equipped.emit(_selected_id)
			_refresh()
		else:
			_status_banner.text = "存档写入失败，装备未生效，请重试"
			_status_banner.add_theme_color_override("font_color", Color("e05844"))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		close()


func close(immediate := false) -> void:
	if _closed_emitted or (_closing and not immediate):
		return
	_closing = true
	if _motion != null:
		_motion.play_close(_finish_close, immediate)
	else:
		_finish_close()


func _finish_close() -> void:
	if _closed_emitted:
		return
	_closed_emitted = true
	if _store != null:
		if _store.changed.is_connected(_refresh):
			_store.changed.disconnect(_refresh)
		_store.save()
	if get_tree() != null:
		get_tree().paused = _previous_pause
	Input.mouse_mode = _previous_mouse
	closed.emit()
	queue_free()


func _exit_tree() -> void:
	if _motion != null:
		_motion.cancel()
	if not _closed_emitted:
		if _store != null:
			if _store.changed.is_connected(_refresh):
				_store.changed.disconnect(_refresh)
			_store.save()
		if is_inside_tree() and get_tree() != null:
			get_tree().paused = _previous_pause
		Input.mouse_mode = _previous_mouse
