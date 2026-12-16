class_name EdictRunOverlay
extends CanvasLayer
## Lightweight frameless Hades-style overlay for M5-1 Edicts of Perfection:
## - Top-left compact burning crystal Heat emblem + bold outlined Heat number
##   (plus compact SimClock timer when h3 timer is active). Completely hidden
##   when total_heat <= 0 and no floor timer is active.
## - First-clear Bounty claimed banner (top-center obsidian crystal toast).

const BORDER_BRONZE := Color("947647")
const TEXT_MAIN := Color("f4f2ec")
const TEXT_SUB := Color("b4b8c2")
const CRIMSON_TEXT := Color("ff6c72")
const STEEL_TEXT := Color("88b4dc")
const BRONZE_TEXT := Color("e0bf7a")
const EMBER_CORE := Color("ffbe48")
const EMBER_OUTER := Color("e35235")

var _pill: PanelContainer
var _flame_emblem: Control
var _heat_label: Label
var _timer_label: Label
var _status_label: Label
var _current_heat: int = 0

var _banner: PanelContainer
var _banner_slab: ColorRect
var _banner_title: Label
var _banner_sub: Label
var _banner_timer := 0.0


class _HeatFlameCrest extends Control:
	var intensity := 1.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(26.0, 28.0)

	func _draw() -> void:
		var c := size * 0.5
		# Grounded drop shadow
		draw_circle(c + Vector2(0.0, 2.5), 11.5, Color(0.0, 0.0, 0.0, 0.52))
		# Outer flame silhouette (sculpted crystal-flame tongues)
		var flame_outer := PackedVector2Array([
			c + Vector2(0.0, -13.0),
			c + Vector2(5.5, -5.5),
			c + Vector2(9.2, -7.8),
			c + Vector2(9.6, 2.0),
			c + Vector2(5.8, 10.2),
			c + Vector2(0.0, 12.2),
			c + Vector2(-5.8, 10.2),
			c + Vector2(-9.6, 2.0),
			c + Vector2(-9.2, -7.8),
			c + Vector2(-5.5, -5.5),
		])
		draw_colored_polygon(flame_outer, EMBER_OUTER)
		var flame_inner := PackedVector2Array([
			c + Vector2(0.0, -9.2),
			c + Vector2(5.8, -0.5),
			c + Vector2(4.4, 8.2),
			c + Vector2(0.0, 9.6),
			c + Vector2(-4.4, 8.2),
			c + Vector2(-5.8, -0.5),
		])
		draw_colored_polygon(flame_inner, EMBER_CORE)
		# Dark obsidian faceted crystal core perched inside flame
		var gem := PackedVector2Array([
			c + Vector2(0.0, -4.5),
			c + Vector2(5.0, 1.5),
			c + Vector2(0.0, 8.5),
			c + Vector2(-5.0, 1.5),
		])
		draw_colored_polygon(gem, Color(0.06, 0.04, 0.05, 0.94))
		var rim := gem.duplicate()
		rim.append(gem[0])
		draw_polyline(rim, Color("f6d27a"), 1.3, true)
		# Bright glowing inner spark
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(0.0, -1.2),
			c + Vector2(2.0, 1.6),
			c + Vector2(0.0, 4.2),
			c + Vector2(-2.0, 1.6),
		]), Color("fff2c4"))


func _ready() -> void:
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS
	CrystalStyle.ensure_back_buffer_copy(self, 0)
	_build_ui()


func _build_ui() -> void:
	var root := Control.new()
	root.name = "EdictOverlayRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Frameless top-left Heat emblem + bold outlined number (right of radar, below room line)
	_pill = PanelContainer.new()
	_pill.name = "EdictTimerPill"
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.anchor_left = 0.0
	_pill.anchor_right = 0.0
	_pill.anchor_top = 0.0
	_pill.anchor_bottom = 0.0
	_pill.offset_left = 176.0
	_pill.offset_right = 468.0
	_pill.offset_top = 56.0
	_pill.offset_bottom = 92.0
	_pill.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_pill.visible = false
	root.add_child(_pill)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	_pill.add_child(row)

	_flame_emblem = _HeatFlameCrest.new()
	_flame_emblem.name = "HeatFlameCrest"
	_flame_emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_flame_emblem)

	_heat_label = CrystalStyle.make_etched_label("0", 23, TEXT_MAIN, 800, true, 0)
	_heat_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_heat_label)

	_timer_label = CrystalStyle.make_etched_label("", 16, TEXT_MAIN, 700, true, 1)
	_timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_timer_label.visible = false
	row.add_child(_timer_label)

	_status_label = CrystalStyle.make_etched_label("", 12, BRONZE_TEXT, 700, false, 1)
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_label.visible = false
	row.add_child(_status_label)

	# Top-center first-clear bounty claimed toast slab (cleanly below Boss bar)
	_banner = PanelContainer.new()
	_banner.name = "BountyClaimedBanner"
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.anchor_left = 0.5
	_banner.anchor_right = 0.5
	_banner.anchor_top = 0.0
	_banner.anchor_bottom = 0.0
	_banner.offset_left = -255.0
	_banner.offset_right = 255.0
	_banner.offset_top = 104.0
	_banner.offset_bottom = 172.0
	_banner_slab = CrystalStyle.attach_crystal_slab(_banner, {
		"cuts": Vector4(10.0, 4.0, 10.0, 4.0),
		"bevel_width": 4.8,
		"shadow_pad": 14.0,
		"accent": BORDER_BRONZE,
		"accent_inlay_width": 2.5,
		"crack_seed": 5.3,
		"inner_groove_alpha": 0.34,
		"pad_left": 18.0,
		"pad_right": 18.0,
		"pad_top": 10.0,
		"pad_bottom": 10.0,
	})
	_banner.visible = false
	root.add_child(_banner)

	var b_col := VBoxContainer.new()
	b_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_col.add_theme_constant_override("separation", 3)
	_banner.add_child(b_col)

	_banner_title = CrystalStyle.make_etched_label("", 16, BRONZE_TEXT, 700)
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_col.add_child(_banner_title)

	_banner_sub = CrystalStyle.make_etched_label("", 12, TEXT_SUB, 500)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_col.add_child(_banner_sub)


func is_heat_visible() -> bool:
	return _pill != null and _pill.visible


func displayed_heat() -> int:
	return _current_heat


func update_state(total_heat: int, timer: EdictFloorTimer, extreme_rank: int = 0) -> void:
	if _pill == null:
		return
	_current_heat = maxi(0, total_heat)
	var show_timer := timer != null and timer.enabled
	if _current_heat <= 0 and not show_timer:
		_pill.visible = false
		return
	_pill.visible = true
	_heat_label.text = "%d" % _current_heat
	_heat_label.add_theme_color_override("font_color", CRIMSON_TEXT if _current_heat >= 10 else TEXT_MAIN)

	if show_timer:
		_timer_label.visible = true
		if timer.is_overtime():
			_timer_label.text = "· 00:00 (+%.0fs)" % timer.overtime_seconds
			_timer_label.add_theme_color_override("font_color", CRIMSON_TEXT)
		elif timer.paused:
			_timer_label.text = "· %s [暂停]" % EdictCatalog.format_clock(timer.remaining_seconds)
			_timer_label.add_theme_color_override("font_color", STEEL_TEXT)
		else:
			_timer_label.text = "· %s" % EdictCatalog.format_clock(timer.remaining_seconds)
			var low_time := timer.remaining_seconds <= 60.0
			_timer_label.add_theme_color_override("font_color", CRIMSON_TEXT if low_time else BRONZE_TEXT)
	else:
		_timer_label.visible = false
		_timer_label.text = ""

	if extreme_rank > 0:
		_status_label.text = "极端×%d" % extreme_rank
		_status_label.add_theme_color_override("font_color", CRIMSON_TEXT)
		_status_label.visible = true
	elif show_timer and timer.is_overtime():
		_status_label.text = "-%.0f/s" % timer.overtime_dps
		_status_label.add_theme_color_override("font_color", CRIMSON_TEXT)
		_status_label.visible = true
	else:
		_status_label.text = ""
		_status_label.visible = false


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
