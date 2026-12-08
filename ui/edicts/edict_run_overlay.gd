class_name EdictRunOverlay
extends CanvasLayer
## Lightweight independent overlay for M5-1 Edicts of Perfection in-run status:
## - Compact V3 honed matte-obsidian Heat badge & h3 SimClock countdown slab (top-right).
## - First-clear Bounty claimed banner (top-center obsidian crystal toast).
## Strictly isolated from global combat HUD scripts (ui/hud.gd, ui/realm_hud.gd).

const BG_OBS := Color(0.036, 0.041, 0.052, 0.91)
const BG_INSET := Color(0.034, 0.039, 0.049, 0.93)
const BORDER_STEEL := Color("4c5361")
const BORDER_CRIMSON := Color("9e353a")
const BORDER_BRONZE := Color("947647")
const TEXT_MAIN := Color("e5e2da")
const TEXT_SUB := Color("9b9fa8")
const CRIMSON_TEXT := Color("d16064")
const STEEL_TEXT := Color("7fa1bf")
const BRONZE_TEXT := Color("b8a482")

var _pill: PanelContainer
var _pill_slab: ColorRect
var _heat_label: Label
var _timer_label: Label
var _status_label: Label

var _banner: PanelContainer
var _banner_slab: ColorRect
var _banner_title: Label
var _banner_sub: Label
var _banner_timer := 0.0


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

	# Top-right compact V3 matte obsidian slab aligned below MindDust badge (no overlap)
	_pill = PanelContainer.new()
	_pill.name = "EdictTimerPill"
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.anchor_left = 1.0
	_pill.anchor_right = 1.0
	_pill.anchor_top = 0.0
	_pill.anchor_bottom = 0.0
	_pill.offset_left = -268.0
	_pill.offset_right = -28.0
	_pill.offset_top = 122.0
	_pill.offset_bottom = 188.0
	_pill_slab = CrystalStyle.attach_crystal_slab(_pill, {
		"cuts": Vector4(4.0, 10.0, 4.0, 10.0),
		"bevel_width": 4.4,
		"shadow_pad": 12.0,
		"accent": BORDER_STEEL,
		"accent_inlay_width": 2.0,
		"crack_seed": 9.1,
		"inner_groove_alpha": 0.28,
		"pad_left": 14.0,
		"pad_right": 14.0,
		"pad_top": 8.0,
		"pad_bottom": 8.0,
	})
	_pill.visible = false
	root.add_child(_pill)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 3)
	_pill.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 8)
	vbox.add_child(top_row)

	_heat_label = CrystalStyle.make_etched_label("戒律 HEAT 0", 12, CRIMSON_TEXT, 700, true, 1)
	top_row.add_child(_heat_label)

	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(spacer)

	_status_label = CrystalStyle.make_etched_label("", 11, STEEL_TEXT, 600, true)
	top_row.add_child(_status_label)

	_timer_label = CrystalStyle.make_etched_label("", 15, TEXT_MAIN, 700, true, 1)
	vbox.add_child(_timer_label)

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
			CrystalStyle.update_slab_state(_pill_slab, 0.26, 0.0, BORDER_CRIMSON, Color(0.56, 0.28, 0.30, 1.0))
		elif timer.paused:
			_timer_label.text = "绩效倒计时  %s  [暂停]" % EdictCatalog.format_clock(timer.remaining_seconds)
			_timer_label.add_theme_color_override("font_color", STEEL_TEXT)
			CrystalStyle.update_slab_state(_pill_slab, 0.0, 0.25, BORDER_STEEL, Color(0.40, 0.45, 0.53, 1.0))
		else:
			_timer_label.text = "绩效倒计时  %s" % EdictCatalog.format_clock(timer.remaining_seconds)
			_timer_label.add_theme_color_override("font_color", TEXT_MAIN)
			var low_time := timer.remaining_seconds <= 60.0
			CrystalStyle.update_slab_state(
				_pill_slab,
				0.18 if low_time else 0.0,
				0.0,
				BORDER_CRIMSON if low_time else BORDER_BRONZE,
				Color(0.54, 0.30, 0.32, 1.0) if low_time else Color(0.40, 0.45, 0.53, 1.0)
			)
	else:
		_timer_label.visible = true
		_timer_label.text = "完美主义契约生效中"
		_timer_label.add_theme_color_override("font_color", TEXT_SUB)
		CrystalStyle.update_slab_state(_pill_slab, 0.0, 0.0, BORDER_BRONZE, Color(0.40, 0.45, 0.53, 1.0))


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
