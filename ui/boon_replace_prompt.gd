class_name BoonReplacePrompt
extends ConfirmationDialog
## Optional standalone host styled in V3 Honed Matte Obsidian Carved Crystal.
## The full picker can own the same manager protocol.
var manager: BoonManager


func _ready() -> void:
	_apply_crystal_style()


func bind(value: BoonManager) -> void:
	manager = value
	manager.replacement_requested.connect(_request)
	confirmed.connect(func(): manager.confirm_replace(true))
	canceled.connect(func(): manager.confirm_replace(false))
	process_mode = Node.PROCESS_MODE_ALWAYS
	title = "替换核心赐福"
	ok_button_text = "确认替换"
	cancel_button_text = "保留原卡"
	_apply_crystal_style()


func _apply_crystal_style() -> void:
	theme = CrystalStyle.build_theme()
	var panel_box := CrystalStyle.make_flat_stylebox(
		CrystalStyle.OBSIDIAN_CARD,
		CrystalStyle.COLD_SLATE_RIM,
		1,
		20,
		16,
		2
	)
	panel_box.border_width_top = 3
	panel_box.border_color = CrystalStyle.WARNING_CRIMSON
	add_theme_stylebox_override("panel", panel_box)
	add_theme_color_override("title_color", CrystalStyle.TEXT_PRIMARY)

	var lbl := get_label()
	if is_instance_valid(lbl):
		CrystalStyle.apply_theme(lbl)
		CrystalStyle.style_label(lbl, 16, CrystalStyle.TEXT_PRIMARY, 500)

	var ok_btn := get_ok_button()
	if is_instance_valid(ok_btn):
		CrystalStyle.apply_theme(ok_btn)
		CrystalStyle.style_button(ok_btn, true, CrystalStyle.WARNING_CRIMSON, 15)

	var cancel_btn := get_cancel_button()
	if is_instance_valid(cancel_btn):
		CrystalStyle.apply_theme(cancel_btn)
		CrystalStyle.style_button(cancel_btn, false, CrystalStyle.COLD_SLATE_RIM, 15)


func _request(previous: BoonData, replacement: BoonData) -> void:
	dialog_text = "%s → %s\n原核心效果将被移除。" % [previous.name, replacement.name]
	popup_centered(Vector2i(420, 180))
	CrystalModalMotion.animate_window_open(self)
