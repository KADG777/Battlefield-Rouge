class_name EdictRunOverlay
extends CanvasLayer
## Lightweight independent overlay for M5-1 Edicts of Perfection in-run status:
## - Compact matte-obsidian Heat badge & h3 SimClock countdown pill (top-right margin).
## - First-clear Bounty claimed banner (top-center subtle obsidian toast).
## Strictly isolated from global combat HUD scripts (ui/hud.gd, ui/realm_hud.gd).

const BG_OBS := Color(0.055, 0.068, 0.095, 0.90)
const BG_INSET := Color(0.038, 0.046, 0.066, 0.94)
const BORDER_STEEL := Color("334154")
const BORDER_CRIMSON := Color("9e3838")
const BORDER_BRONZE := Color("8c7046")
const TEXT_MAIN := Color("ecebe6")
const TEXT_SUB := Color("aeb5c2")
const CRIMSON_TEXT := Color("d15c5c")
const STEEL_TEXT := Color("7fa1bf")
const BRONZE_TEXT := Color("c4a46e")

var _pill: PanelContainer
var _pill_style: StyleBoxFlat
var _heat_label: Label
var _timer_label: Label
var _status_label: Label

var _banner: PanelContainer
var _banner_title: Label
var _banner_sub: Label
var _banner_timer := 0.0


func _ready() -> void:
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _build_ui() -> void:
	var root := Control.new()
	root.name = "EdictOverlayRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Top-right compact matte obsidian pill positioned cleanly below MindDust badge (no HUD overlap)
	_pill = PanelContainer.new()
	_pill.name = "EdictTimerPill"
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.anchor_left = 1.0
	_pill.anchor_right = 1.0
	_pill.anchor_top = 0.0
	_pill.anchor_bottom = 0.0
	_pill.offset_left = -268.0
	_pill.offset_right = -20.0
	_pill.offset_top = 114.0
	_pill.offset_bottom = 182.0
	_pill_style = _make_box(BG_OBS, BORDER_STEEL, 5)
	_pill.add_theme_stylebox_override("panel", _pill_style)
	_pill.visible = false
	root.add_child(_pill)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	_pill.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	vbox.add_child(top_row)

	_heat_label = Label.new()
	_heat_label.text = "戒律 HEAT 0"
	_heat_label.add_theme_font_size_override("font_size", 13)
	_heat_label.add_theme_color_override("font_color", CRIMSON_TEXT)
	top_row.add_child(_heat_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(spacer)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", STEEL_TEXT)
	top_row.add_child(_status_label)

	_timer_label = Label.new()
	_timer_label.text = ""
	_timer_label.add_theme_font_size_override("font_size", 16)
	_timer_label.add_theme_color_override("font_color", TEXT_MAIN)
	vbox.add_child(_timer_label)

	# Top-center first-clear bounty claimed toast banner (positioned cleanly below Boss health bar)
	_banner = PanelContainer.new()
	_banner.name = "BountyClaimedBanner"
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.anchor_left = 0.5
	_banner.anchor_right = 0.5
	_banner.anchor_top = 0.0
	_banner.anchor_bottom = 0.0
	_banner.offset_left = -255.0
	_banner.offset_right = 255.0
	_banner.offset_top = 96.0
	_banner.offset_bottom = 166.0
	var b_style := _make_box(BG_INSET, BORDER_BRONZE, 6)
	b_style.border_width_left = 3
	b_style.content_margin_left = 18
	b_style.content_margin_right = 18
	b_style.content_margin_top = 10
	b_style.content_margin_bottom = 10
	_banner.add_theme_stylebox_override("panel", b_style)
	_banner.visible = false
	root.add_child(_banner)

	var b_col := VBoxContainer.new()
	b_col.add_theme_constant_override("separation", 3)
	_banner.add_child(b_col)

	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_size_override("font_size", 16)
	_banner_title.add_theme_color_override("font_color", BRONZE_TEXT)
	b_col.add_child(_banner_title)

	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_font_size_override("font_size", 13)
	_banner_sub.add_theme_color_override("font_color", TEXT_SUB)
	b_col.add_child(_banner_sub)


func update_state(total_heat: int, timer: EdictFloorTimer, extreme_rank: int = 0) -> void:
	if _pill == null:
		return
	var show_timer := timer != null and timer.enabled
	if total_heat <= 0 and not show_timer:
		_pill.visible = false
		return
	_pill.visible = true
	_heat_label.text = "戒律 HEAT %d" % total_heat
	if extreme_rank > 0:
		_status_label.text = "极端心魔 %d 档" % extreme_rank
	elif show_timer and timer.paused:
		_status_label.text = "计时暂停"
	elif show_timer and timer.is_overtime():
		_status_label.text = "-%.0f 真伤/秒" % timer.overtime_dps
	else:
		_status_label.text = "SimClock"

	if show_timer:
		_timer_label.visible = true
		if timer.is_overtime():
			_timer_label.text = "绩效超时  00:00  (+%.0fs)" % timer.overtime_seconds
			_timer_label.add_theme_color_override("font_color", CRIMSON_TEXT)
			_pill_style.border_color = BORDER_CRIMSON
		elif timer.paused:
			_timer_label.text = "绩效倒计时  %s  [暂停]" % EdictCatalog.format_clock(timer.remaining_seconds)
			_timer_label.add_theme_color_override("font_color", STEEL_TEXT)
			_pill_style.border_color = BORDER_STEEL
		else:
			_timer_label.text = "绩效倒计时  %s" % EdictCatalog.format_clock(timer.remaining_seconds)
			_timer_label.add_theme_color_override("font_color", TEXT_MAIN)
			_pill_style.border_color = BORDER_CRIMSON if timer.remaining_seconds <= 60.0 else BORDER_STEEL
	else:
		_timer_label.visible = true
		_timer_label.text = "完美主义契约生效中"
		_timer_label.add_theme_color_override("font_color", TEXT_SUB)
		_pill_style.border_color = BORDER_STEEL


func show_bounty_claimed(claim: Dictionary, duration: float = 5.5) -> void:
	if _banner == null or not bool(claim.get("claimed", false)):
		return
	var wid := str(claim.get("weapon_id", WeaponCatalog.DEFAULT_WEAPON_ID))
	var tier := int(claim.get("tier", 1))
	var boss_slot := str(claim.get("boss_slot", ""))
	var anchors := int(claim.get("anchors_granted", EdictCatalog.BOUNTY_ANCHOR_REWARD))
	var boss_name := str(EdictCatalog.BOSS_SLOT_NAMES.get(boss_slot, boss_slot))
	var wspec := WeaponCatalog.get_spec(wid)
	var weapon_name := wspec.display_name if wspec != null else wid
	_banner_title.text = "首通赏金已领取 ✓  +%d 现实锚点" % anchors
	_banner_sub.text = "%s · Heat %d 档 · %s（已记入账本）" % [weapon_name, tier, boss_name]
	_banner.visible = true
	_banner_timer = duration


func _process(delta: float) -> void:
	if _banner != null and _banner.visible and _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			_banner.visible = false


func _make_box(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb
