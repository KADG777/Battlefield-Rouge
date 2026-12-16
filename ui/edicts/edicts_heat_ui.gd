class_name EdictsHeatUI
extends CanvasLayer
## Matte Obsidian Skeuomorphic Crystal UI for M5-1 Edicts of Perfection (Heat 1-16).
## Low-key restrained obsidian palette: 4-6px matte bevels, recessed carved slots,
## muted crimson / cold steel blue / dark bronze accents, high-contrast legibility.
## Strictly self-contained; never touches global combat HUD.

signal closed
signal edicts_changed(total_heat: int)

const BG_SCRIM := Color(0.018, 0.022, 0.030, 0.86)
const SHELL_BG := Color("0d1016")
const SHELL_BORDER := Color("2a3242")
const SHELL_TOP_EDGE := Color("3b465c")
const INSET_BG := Color("080a0f")
const CARD_BG := Color("10141c")
const CARD_ACTIVE_BG := Color("151319")
const CARD_BORDER := Color("222938")
const BTN_BG := Color("141923")
const BTN_HOVER := Color("1c2332")
const BTN_DISABLED := Color("0b0e14")

const CRIMSON_DIM := Color("692729")
const CRIMSON := Color("a83c3e")
const CRIMSON_SOFT := Color("cc6060")
const STEEL_DIM := Color("2f3f52")
const STEEL := Color("5d7e9e")
const STEEL_SOFT := Color("86a8c7")
const BRONZE_DIM := Color("57462f")
const BRONZE := Color("9c7e4e")
const BRONZE_SOFT := Color("c2a36e")

const TEXT_BRIGHT := Color("ecebe6")
const TEXT_BODY := Color("b6bcc9")
const TEXT_MUTED := Color("6e7687")


class BossBountyCrest extends Control:
	var boss_slot: String = "sloth"
	var claimed: bool = false
	var eligible: bool = false

	func configure(slot: String, is_claimed: bool, is_eligible: bool) -> void:
		boss_slot = slot
		claimed = is_claimed
		eligible = is_eligible
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.42
		var accent: Color = EdictCatalog.BOSS_SLOT_ACCENTS.get(boss_slot, STEEL)
		var plate_bg := Color("0b0d13")
		var inner_bg := Color("141210") if claimed else Color("0f131b")
		var rim_col := BRONZE if claimed else (STEEL if eligible else Color("2a3140"))
		var glyph_col := BRONZE_SOFT if claimed else (accent.lerp(TEXT_BODY, 0.28) if eligible else Color("545c6c"))

		# Recessed matte-obsidian chamfered octagon slot
		var outer := _poly(c, r * 1.02, 8, PI / 8.0)
		var inner := _poly(c, r * 0.86, 8, PI / 8.0)
		draw_colored_polygon(outer, plate_bg)
		draw_colored_polygon(inner, inner_bg)
		_stroke_poly(outer, rim_col, 1.6 if (claimed or eligible) else 1.2)
		_stroke_poly(inner, Color(rim_col.r, rim_col.g, rim_col.b, 0.35), 1.0)

		# Subtle crystal facet sheen (low-key matte)
		var sheen := PackedVector2Array([
			c + Vector2(-r * 0.60, -r * 0.50),
			c + Vector2(r * 0.10, -r * 0.68),
			c + Vector2(-r * 0.15, r * 0.16),
			c + Vector2(-r * 0.65, -r * 0.04),
		])
		draw_colored_polygon(sheen, Color(1.0, 1.0, 1.0, 0.04))

		# Distinct geometric glyph per Boss
		match boss_slot:
			"sloth":
				draw_arc(c, r * 0.44, 0.0, TAU, 20, glyph_col, 2.0, true)
				draw_line(c, c + Vector2(0.0, -r * 0.30), glyph_col, 2.0)
				draw_line(c, c + Vector2(r * 0.24, r * 0.12), glyph_col, 1.8)
			"fear":
				var top_arc := PackedVector2Array([
					c + Vector2(-r * 0.54, 0.0),
					c + Vector2(-r * 0.20, -r * 0.30),
					c + Vector2(r * 0.20, -r * 0.30),
					c + Vector2(r * 0.54, 0.0),
					c + Vector2(r * 0.20, r * 0.30),
					c + Vector2(-r * 0.20, r * 0.30),
				])
				_stroke_poly(top_arc, glyph_col, 1.9)
				draw_colored_polygon(_poly(c, r * 0.18, 4, 0.0), glyph_col)
			"wrath":
				var spire := PackedVector2Array([
					c + Vector2(0.0, -r * 0.54),
					c + Vector2(r * 0.38, r * 0.40),
					c + Vector2(0.0, r * 0.18),
					c + Vector2(-r * 0.38, r * 0.40),
				])
				_stroke_poly(spire, glyph_col, 2.0)
				draw_line(c + Vector2(0.0, -r * 0.28), c + Vector2(0.0, r * 0.16), glyph_col, 1.8)
			"sorrow":
				for row_i in 3:
					var y := -r * 0.22 + float(row_i) * r * 0.22
					var w := r * (0.48 - float(row_i) * 0.08)
					var pts := PackedVector2Array([
						c + Vector2(-w, y),
						c + Vector2(-w * 0.35, y - r * 0.10),
						c + Vector2(w * 0.35, y + r * 0.10),
						c + Vector2(w, y),
					])
					draw_polyline(pts, glyph_col, 1.9, true)
			"pride":
				var crown := PackedVector2Array([
					c + Vector2(-r * 0.46, r * 0.30),
					c + Vector2(-r * 0.46, -r * 0.16),
					c + Vector2(-r * 0.18, r * 0.04),
					c + Vector2(0.0, -r * 0.42),
					c + Vector2(r * 0.18, r * 0.04),
					c + Vector2(r * 0.46, -r * 0.16),
					c + Vector2(r * 0.46, r * 0.30),
				])
				_stroke_poly(crown, glyph_col, 2.0)

		# Claimed dark-bronze check badge in bottom-right corner
		if claimed:
			var badge_c := c + Vector2(r * 0.62, r * 0.58)
			draw_circle(badge_c, r * 0.28, Color("1a150e"))
			draw_arc(badge_c, r * 0.28, 0.0, TAU, 16, BRONZE_SOFT, 1.5, true)
			draw_line(badge_c + Vector2(-r * 0.13, 0.0), badge_c + Vector2(-r * 0.02, r * 0.11), BRONZE_SOFT, 2.0)
			draw_line(badge_c + Vector2(-r * 0.02, r * 0.11), badge_c + Vector2(r * 0.15, -r * 0.11), BRONZE_SOFT, 2.0)

	func _poly(center: Vector2, rad: float, sides: int, rot: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in sides:
			var ang := rot + float(i) * TAU / float(sides)
			pts.append(center + Vector2(cos(ang), sin(ang)) * rad)
		return pts

	func _stroke_poly(pts: PackedVector2Array, col: Color, width: float) -> void:
		var closed_pts := PackedVector2Array(pts)
		if pts.size() > 0:
			closed_pts.append(pts[0])
		draw_polyline(closed_pts, col, width, true)


var _meta: MetaProgressionStore
var _player: Player
var _prev_paused := false
var _prev_mouse_mode := Input.MOUSE_MODE_CAPTURED
var _built := false

var _heat_value_label: Label
var _heat_target_label: Label
var _heat_badge_style: StyleBoxFlat
var _bounty_header_label: Label
var _bounty_status_label: Label
var _bounty_weapon_label: Label
var _anchor_balance_label: Label
var _footer_summary_label: Label

var _bounty_slots: Dictionary = {}  # boss_slot -> {crest, name, state}
var _edict_rows: Dictionary = {}    # edict_id -> {card, style, rank_label, heat_label, effect_label, pips, minus_btn, plus_btn}


func setup(meta: MetaProgressionStore, player: Player = null) -> void:
	_meta = meta
	_player = player
	if not _built:
		_build_ui()
	_refresh()


var _closed := false
var _close_finished := false
var _motion: CrystalModalMotion


func _ready() -> void:
	layer = 32
	process_mode = Node.PROCESS_MODE_ALWAYS
	_prev_paused = get_tree().paused
	_prev_mouse_mode = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _meta == null:
		_meta = MetaProgression
	if not _built:
		_build_ui()
	_refresh()
	if _motion != null:
		var stagger: Array = []
		for entry in _edict_rows.values():
			if entry is Dictionary and entry.has("card"):
				stagger.append(entry["card"])
		_motion.play_open(stagger)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := event as InputEventKey
	if key.physical_keycode == KEY_ESCAPE or event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		close()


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
	if get_tree() != null:
		get_tree().paused = _prev_paused
	Input.mouse_mode = _prev_mouse_mode
	closed.emit()
	queue_free()


func _exit_tree() -> void:
	if _motion != null:
		_motion.cancel()
	if not _close_finished and get_tree() != null:
		get_tree().paused = _prev_paused
		Input.mouse_mode = _prev_mouse_mode


func _build_ui() -> void:
	_built = true
	var root := Control.new()
	root.name = "EdictsRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	CrystalStyle.apply_theme(root)
	add_child(root)

	var scrim := ColorRect.new()
	scrim.color = BG_SCRIM
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var shell := PanelContainer.new()
	shell.name = "EdictsShell"
	shell.custom_minimum_size = Vector2(1140, 660)
	var shell_style := _box(SHELL_BG, SHELL_BORDER, 6, 1)
	shell_style.border_width_top = 2
	shell_style.border_color = SHELL_BORDER
	shell_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	shell_style.shadow_size = 18
	shell_style.content_margin_left = 20
	shell_style.content_margin_right = 20
	shell_style.content_margin_top = 16
	shell_style.content_margin_bottom = 14
	shell.add_theme_stylebox_override("panel", shell_style)
	center.add_child(shell)
	CrystalModalOrnaments.attach_frame(shell, {"corner_scale": 0.86})
	_motion = CrystalModalMotion.create(root, scrim, shell, {"slide_target": center})

	var main_col := VBoxContainer.new()
	main_col.add_theme_constant_override("separation", 11)
	shell.add_child(main_col)

	# --- Header Row ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	main_col.add_child(header)

	var title_col := VBoxContainer.new()
	title_col.add_theme_constant_override("separation", 2)
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_col)

	var title_lbl := Label.new()
	title_lbl.text = "完美主义戒律  ·  EDICTS OF PERFECTION"
	title_lbl.add_theme_font_size_override("font_size", 21)
	title_lbl.add_theme_color_override("font_color", TEXT_BRIGHT)
	title_col.add_child(title_lbl)

	_anchor_balance_label = Label.new()
	_anchor_balance_label.add_theme_font_size_override("font_size", 12)
	_anchor_balance_label.add_theme_color_override("font_color", TEXT_MUTED)
	title_col.add_child(_anchor_balance_label)

	# Total Heat recessed counter
	var heat_panel := PanelContainer.new()
	heat_panel.custom_minimum_size = Vector2(230, 52)
	_heat_badge_style = _box(INSET_BG, CRIMSON_DIM, 5, 1)
	_heat_badge_style.border_width_left = 3
	_heat_badge_style.content_margin_left = 14
	_heat_badge_style.content_margin_right = 14
	_heat_badge_style.content_margin_top = 6
	_heat_badge_style.content_margin_bottom = 6
	heat_panel.add_theme_stylebox_override("panel", _heat_badge_style)
	header.add_child(heat_panel)

	var heat_hbox := HBoxContainer.new()
	heat_hbox.add_theme_constant_override("separation", 12)
	heat_panel.add_child(heat_hbox)

	_heat_value_label = Label.new()
	_heat_value_label.name = "TotalHeatLabel"
	_heat_value_label.text = "HEAT 0"
	_heat_value_label.add_theme_font_size_override("font_size", 22)
	_heat_value_label.add_theme_color_override("font_color", CRIMSON_SOFT)
	heat_hbox.add_child(_heat_value_label)

	_heat_target_label = Label.new()
	_heat_target_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_heat_target_label.add_theme_font_size_override("font_size", 12)
	_heat_target_label.add_theme_color_override("font_color", STEEL_SOFT)
	heat_hbox.add_child(_heat_target_label)

	var reset_btn := _make_action_button("全部归零", 94)
	reset_btn.name = "ResetEdictsButton"
	reset_btn.pressed.connect(_on_reset_pressed)
	header.add_child(reset_btn)

	var close_btn := _make_action_button("关闭 [ESC]", 104)
	close_btn.name = "CloseEdictsButton"
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	# --- Bounty Ledger Strip (Current Weapon Next Tier · 5 Boss Icons) ---
	var bounty_panel := PanelContainer.new()
	bounty_panel.name = "BountyLedgerBar"
	var bounty_style := _box(INSET_BG, CARD_BORDER, 5, 1)
	bounty_style.content_margin_left = 16
	bounty_style.content_margin_right = 16
	bounty_style.content_margin_top = 9
	bounty_style.content_margin_bottom = 9
	bounty_panel.add_theme_stylebox_override("panel", bounty_style)
	main_col.add_child(bounty_panel)

	var bounty_row := HBoxContainer.new()
	bounty_row.add_theme_constant_override("separation", 16)
	bounty_panel.add_child(bounty_row)

	var bounty_meta_col := VBoxContainer.new()
	bounty_meta_col.custom_minimum_size = Vector2(340, 0)
	bounty_meta_col.add_theme_constant_override("separation", 3)
	bounty_row.add_child(bounty_meta_col)

	_bounty_weapon_label = Label.new()
	_bounty_weapon_label.add_theme_font_size_override("font_size", 14)
	_bounty_weapon_label.add_theme_color_override("font_color", TEXT_BRIGHT)
	bounty_meta_col.add_child(_bounty_weapon_label)

	_bounty_header_label = Label.new()
	_bounty_header_label.add_theme_font_size_override("font_size", 13)
	_bounty_header_label.add_theme_color_override("font_color", BRONZE_SOFT)
	bounty_meta_col.add_child(_bounty_header_label)

	_bounty_status_label = Label.new()
	_bounty_status_label.add_theme_font_size_override("font_size", 12)
	_bounty_status_label.add_theme_color_override("font_color", TEXT_MUTED)
	bounty_meta_col.add_child(_bounty_status_label)

	var boss_bar := HBoxContainer.new()
	boss_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boss_bar.alignment = BoxContainer.ALIGNMENT_END
	boss_bar.add_theme_constant_override("separation", 12)
	bounty_row.add_child(boss_bar)

	for slot in EdictCatalog.BOSS_SLOTS:
		var slot_box := PanelContainer.new()
		slot_box.name = "BountySlot_%s" % slot
		slot_box.custom_minimum_size = Vector2(126, 66)
		var slot_st := _box(Color("0e121a"), Color("222938"), 4, 1)
		slot_st.content_margin_left = 8
		slot_st.content_margin_right = 8
		slot_st.content_margin_top = 5
		slot_st.content_margin_bottom = 5
		slot_box.add_theme_stylebox_override("panel", slot_st)
		boss_bar.add_child(slot_box)

		var sh := HBoxContainer.new()
		sh.add_theme_constant_override("separation", 8)
		slot_box.add_child(sh)

		var crest := BossBountyCrest.new()
		crest.custom_minimum_size = Vector2(44, 44)
		crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sh.add_child(crest)

		var text_col := VBoxContainer.new()
		text_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		text_col.add_theme_constant_override("separation", 2)
		sh.add_child(text_col)

		var name_lbl := Label.new()
		name_lbl.text = str(EdictCatalog.BOSS_SLOT_SHORT.get(slot, slot))
		name_lbl.add_theme_font_size_override("font_size", 13)
		name_lbl.add_theme_color_override("font_color", TEXT_BRIGHT)
		text_col.add_child(name_lbl)

		var state_lbl := Label.new()
		state_lbl.text = "待领"
		state_lbl.add_theme_font_size_override("font_size", 11)
		state_lbl.add_theme_color_override("font_color", TEXT_MUTED)
		text_col.add_child(state_lbl)

		_bounty_slots[slot] = {
			"panel": slot_box,
			"style": slot_st,
			"crest": crest,
			"name": name_lbl,
			"state": state_lbl,
		}

	# --- 10 Edicts 2x5 Recessed Grid ---
	var grid := GridContainer.new()
	grid.name = "EdictsGrid"
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	main_col.add_child(grid)

	for eid in EdictCatalog.ORDER:
		grid.add_child(_build_edict_card(eid))

	# --- Footer Summary ---
	var footer := PanelContainer.new()
	var foot_st := _box(INSET_BG, Color("1d2330"), 4, 1)
	foot_st.content_margin_left = 14
	foot_st.content_margin_right = 14
	foot_st.content_margin_top = 7
	foot_st.content_margin_bottom = 7
	footer.add_theme_stylebox_override("panel", foot_st)
	main_col.add_child(footer)

	var foot_row := HBoxContainer.new()
	foot_row.add_theme_constant_override("separation", 12)
	footer.add_child(foot_row)

	_footer_summary_label = Label.new()
	_footer_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_summary_label.add_theme_font_size_override("font_size", 12)
	_footer_summary_label.add_theme_color_override("font_color", TEXT_BODY)
	foot_row.add_child(_footer_summary_label)

	var hint_lbl := Label.new()
	hint_lbl.text = "按 [ - / + ] 调节戒律档位 · 修改立即持久化保存"
	hint_lbl.add_theme_font_size_override("font_size", 12)
	hint_lbl.add_theme_color_override("font_color", TEXT_MUTED)
	foot_row.add_child(hint_lbl)


func _build_edict_card(edict_id: String) -> Control:
	var spec := EdictCatalog.spec(edict_id)
	var card := PanelContainer.new()
	card.name = "EdictCard_%s" % edict_id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(536, 78)
	var st := _box(CARD_BG, CARD_BORDER, 5, 1)
	st.border_width_left = 3
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", st)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 4)
	row.add_child(left)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	left.add_child(top)

	var code_lbl := Label.new()
	code_lbl.text = str(spec.get("code", edict_id.to_upper()))
	code_lbl.add_theme_font_size_override("font_size", 12)
	code_lbl.add_theme_color_override("font_color", STEEL_SOFT)
	top.add_child(code_lbl)

	var name_lbl := Label.new()
	name_lbl.text = str(spec.get("name", edict_id))
	name_lbl.add_theme_font_size_override("font_size", 15)
	name_lbl.add_theme_color_override("font_color", TEXT_BRIGHT)
	top.add_child(name_lbl)

	var pips_lbl := Label.new()
	pips_lbl.add_theme_font_size_override("font_size", 12)
	top.add_child(pips_lbl)

	var effect_lbl := Label.new()
	effect_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect_lbl.add_theme_font_size_override("font_size", 12)
	effect_lbl.add_theme_color_override("font_color", TEXT_MUTED)
	left.add_child(effect_lbl)

	# Right stepper controls
	var ctrl := HBoxContainer.new()
	ctrl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ctrl.add_theme_constant_override("separation", 6)
	row.add_child(ctrl)

	var minus_btn := _make_step_button("-")
	minus_btn.name = "Minus_%s" % edict_id
	minus_btn.pressed.connect(_on_step_edict.bind(edict_id, -1))
	ctrl.add_child(minus_btn)

	var readout_col := VBoxContainer.new()
	readout_col.custom_minimum_size = Vector2(62, 0)
	readout_col.alignment = BoxContainer.ALIGNMENT_CENTER
	readout_col.add_theme_constant_override("separation", 1)
	ctrl.add_child(readout_col)

	var heat_lbl := Label.new()
	heat_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heat_lbl.add_theme_font_size_override("font_size", 14)
	readout_col.add_child(heat_lbl)

	var rank_lbl := Label.new()
	rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank_lbl.add_theme_font_size_override("font_size", 11)
	rank_lbl.add_theme_color_override("font_color", TEXT_MUTED)
	readout_col.add_child(rank_lbl)

	var plus_btn := _make_step_button("+")
	plus_btn.name = "Plus_%s" % edict_id
	plus_btn.pressed.connect(_on_step_edict.bind(edict_id, 1))
	ctrl.add_child(plus_btn)

	_edict_rows[edict_id] = {
		"card": card,
		"style": st,
		"pips": pips_lbl,
		"effect": effect_lbl,
		"heat": heat_lbl,
		"rank": rank_lbl,
		"minus": minus_btn,
		"plus": plus_btn,
	}
	return card


func _on_step_edict(edict_id: String, delta: int) -> void:
	if _meta == null:
		return
	if _meta.adjust_edict_rank(edict_id, delta):
		_refresh()
		edicts_changed.emit(_meta.selected_total_heat())


func _on_reset_pressed() -> void:
	if _meta == null:
		return
	if _meta.reset_edicts():
		_refresh()
		edicts_changed.emit(0)


func refresh() -> void:
	_refresh()


func _refresh() -> void:
	if not _built or _meta == null:
		return
	var total := _meta.selected_total_heat()
	var snap := _meta.active_edict_snapshot()
	var status := _meta.bounty_tier_status()
	var wid := str(status.get("weapon_id", WeaponCatalog.DEFAULT_WEAPON_ID))
	var tier := int(status.get("tier", 1))
	var active_tier := int(status.get("active_tier", 1))
	var all_cleared := bool(status.get("all_cleared", false))
	var eligible := bool(status.get("eligible", false))

	_anchor_balance_label.text = "已持有现实锚点：%d  ·  最高可配置 Heat %d  ·  每档 5 位首领首通各奖励 +%d 现实锚点" % [
		_meta.reality_anchors,
		EdictCatalog.max_possible_heat(),
		EdictCatalog.BOUNTY_ANCHOR_REWARD,
	]
	_heat_value_label.text = "HEAT %d" % total
	if all_cleared:
		_heat_target_label.text = "当前武器 16 档全清"
		_heat_target_label.add_theme_color_override("font_color", BRONZE_SOFT)
		_heat_badge_style.border_color = BRONZE
	elif eligible:
		_heat_target_label.text = "达标 · 赏金激活 (≥%d)" % active_tier
		_heat_target_label.add_theme_color_override("font_color", BRONZE_SOFT)
		_heat_badge_style.border_color = CRIMSON
	else:
		var need := maxi(0, active_tier - total)
		_heat_target_label.text = "距第 %d 档差 %d Heat" % [active_tier, need]
		_heat_target_label.add_theme_color_override("font_color", STEEL_SOFT)
		_heat_badge_style.border_color = CRIMSON_DIM if total > 0 else STEEL_DIM

	var wspec := WeaponCatalog.get_spec(wid)
	var wname := wspec.display_name if wspec != null else wid
	_bounty_weapon_label.text = "当前装备：%s（5 把武器独立 16 档账本）" % wname
	if all_cleared:
		_bounty_header_label.text = "首通赏金账本：16 / 16 档全部领完 ✓"
		_bounty_status_label.text = "可随时切换其他武器继续挑战并获取现实锚点。"
	else:
		var claimed_n := int(status.get("claimed_count", 0))
		_bounty_header_label.text = "下一档首通赏金：Heat %d / %d 档（已领 %d / 5）" % [tier, EdictCatalog.MAX_BOUNTY_TIER, claimed_n]
		if eligible:
			_bounty_status_label.text = "当前 Heat %d ≥ %d，本局击杀未打勾 Boss 立即发放 +1 现实锚点。" % [total, tier]
			_bounty_status_label.add_theme_color_override("font_color", BRONZE_SOFT)
		else:
			_bounty_status_label.text = "将总 Heat 提升至 %d 以上即可激活本档首通赏金。" % tier
			_bounty_status_label.add_theme_color_override("font_color", TEXT_MUTED)

	var claimed_slots: Dictionary = status.get("claimed_slots", {})
	for slot in EdictCatalog.BOSS_SLOTS:
		var ui_slot: Dictionary = _bounty_slots[slot]
		var is_done := bool(claimed_slots.get(slot, false))
		var crest := ui_slot["crest"] as BossBountyCrest
		crest.configure(slot, is_done, eligible)
		var st := ui_slot["style"] as StyleBoxFlat
		var state_lbl := ui_slot["state"] as Label
		if is_done:
			st.bg_color = Color("14120e")
			st.border_color = BRONZE
			state_lbl.text = "已领 ✓"
			state_lbl.add_theme_color_override("font_color", BRONZE_SOFT)
		elif eligible:
			st.bg_color = Color("101520")
			st.border_color = STEEL
			state_lbl.text = "可领 +1"
			state_lbl.add_theme_color_override("font_color", STEEL_SOFT)
		else:
			st.bg_color = Color("0c0e14")
			st.border_color = CARD_BORDER
			state_lbl.text = "待领 ○"
			state_lbl.add_theme_color_override("font_color", TEXT_MUTED)

	for eid in EdictCatalog.ORDER:
		var row: Dictionary = _edict_rows[eid]
		var r := _meta.edict_rank(eid)
		var mr := EdictCatalog.max_rank(eid)
		var h := EdictCatalog.heat_for_rank(eid, r)
		var st := row["style"] as StyleBoxFlat
		st.bg_color = CARD_ACTIVE_BG if r > 0 else CARD_BG
		st.border_color = CRIMSON if r > 0 else CARD_BORDER

		var pips := ""
		for idx in mr:
			pips += "●" if idx < r else "○"
		var pips_lbl := row["pips"] as Label
		pips_lbl.text = pips
		pips_lbl.add_theme_color_override("font_color", CRIMSON_SOFT if r > 0 else TEXT_MUTED)

		var eff_lbl := row["effect"] as Label
		eff_lbl.text = EdictCatalog.rank_description(eid, r) if r > 0 else str(EdictCatalog.spec(eid).get("summary", ""))
		eff_lbl.add_theme_color_override("font_color", TEXT_BODY if r > 0 else TEXT_MUTED)

		var heat_lbl := row["heat"] as Label
		heat_lbl.text = "+%d" % h if h > 0 else "0"
		heat_lbl.add_theme_color_override("font_color", CRIMSON_SOFT if h > 0 else TEXT_MUTED)

		var rank_lbl := row["rank"] as Label
		rank_lbl.text = "%d/%d 档" % [r, mr]

		var minus_btn := row["minus"] as Button
		var plus_btn := row["plus"] as Button
		minus_btn.disabled = r <= 0
		plus_btn.disabled = r >= mr

	var parts: Array[String] = []
	if float(snap["floor_time_limit_sec"]) > 0.0:
		parts.append("层限时 %s" % EdictCatalog.format_clock(float(snap["floor_time_limit_sec"])))
	if float(snap["enemy_tempo_mult"]) > 1.0:
		parts.append("敌速 +%d%%" % int(round((float(snap["enemy_tempo_mult"]) - 1.0) * 100.0)))
	if float(snap["enemy_damage_mult"]) > 1.0:
		parts.append("敌伤 +%d%%" % int(round((float(snap["enemy_damage_mult"]) - 1.0) * 100.0)))
	if int(snap["offer_count"]) < 3:
		parts.append("选项 2 选 1")
	if float(snap["shop_price_multiplier"]) > 1.0:
		parts.append("商店 +%d%%" % int(round((float(snap["shop_price_multiplier"]) - 1.0) * 100.0)))
	if float(snap["healing_multiplier"]) < 1.0:
		parts.append("回血 -%d%%" % int(round((1.0 - float(snap["healing_multiplier"])) * 100.0)))
	if int(snap["extreme_measures_rank"]) > 0:
		parts.append("极端心魔 %d 档" % int(snap["extreme_measures_rank"]))
	_footer_summary_label.text = ("当前生效：" + "  ·  ".join(parts)) if not parts.is_empty() else "当前生效：无戒律约束（标准战役难度）"


func _make_step_button(caption: String) -> Button:
	var btn := Button.new()
	btn.text = caption
	btn.custom_minimum_size = Vector2(34, 34)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 16)
	btn.add_theme_color_override("font_color", TEXT_BRIGHT)
	btn.add_theme_color_override("font_disabled_color", Color("3b4252"))
	btn.add_theme_stylebox_override("normal", _box(BTN_BG, STEEL_DIM, 4, 1))
	btn.add_theme_stylebox_override("hover", _box(BTN_HOVER, STEEL, 4, 1))
	btn.add_theme_stylebox_override("pressed", _box(INSET_BG, CRIMSON, 4, 1))
	btn.add_theme_stylebox_override("disabled", _box(BTN_DISABLED, Color("1a1f2b"), 4, 1))
	return btn


func _make_action_button(caption: String, width: float) -> Button:
	var btn := Button.new()
	btn.text = caption
	btn.custom_minimum_size = Vector2(width, 38)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_color_override("font_color", TEXT_BRIGHT)
	btn.add_theme_stylebox_override("normal", _box(BTN_BG, STEEL_DIM, 4, 1))
	btn.add_theme_stylebox_override("hover", _box(BTN_HOVER, STEEL, 4, 1))
	btn.add_theme_stylebox_override("pressed", _box(INSET_BG, BRONZE, 4, 1))
	return btn


func _box(bg: Color, border: Color, radius: int, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	return sb
