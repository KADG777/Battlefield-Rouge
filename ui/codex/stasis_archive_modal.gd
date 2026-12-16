## Displays snapshots supplied by the hub and owns the modal input state.
class_name StasisArchiveModal
extends Control

signal closed

var _archive: Dictionary = {}
var _discovered: Array[String] = []
var _opened := false
var _closing := false
var _was_paused := false
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
var _previous_focus: Control
var _diary: LoreDiary
var _codex: DualBoonCodex
var _tabs: Array[Button] = []
var _motion: CrystalModalMotion


func setup(archive: Dictionary, discovered: Array[String]) -> void:
	_archive = archive.duplicate(true)
	_discovered = discovered.duplicate()
	if is_node_ready():
		_diary.setup(_archive)
		_codex.setup(null, _discovered)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	CrystalStyle.apply_theme(self)
	hide()

	var background := ColorRect.new()
	background.color = Color(0.018, 0.022, 0.030, 0.98)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	CrystalStyle.ensure_back_buffer_copy(self, 1)

	var shell := VBoxContainer.new()
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell.add_theme_constant_override("separation", 0)
	add_child(shell)
	_motion = CrystalModalMotion.create(self, background, shell)

	var header := PanelContainer.new()
	var header_box := CrystalStyle.make_flat_stylebox(
		CrystalStyle.OBSIDIAN_SURFACE, CrystalStyle.COLD_SLATE_RIM, 0, 28, 16, 0)
	header_box.border_width_bottom = 2
	header_box.shadow_size = 6
	header.add_theme_stylebox_override("panel", header_box)
	shell.add_child(header)

	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 16)
	header.add_child(heading)
	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 4)
	heading.add_child(title_col)
	var eyebrow := CrystalStyle.make_eyebrow("STASIS ARCHIVES   //   静滞档案", CrystalStyle.MUTED_BRONZE, 11)
	eyebrow.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	title_col.add_child(eyebrow)
	var title := CrystalStyle.make_etched_label("静滞档案", 28, CrystalStyle.TEXT_PRIMARY, 800, false, 2)
	title_col.add_child(title)
	var back := Button.new()
	back.text = "返回  ·  ESC"
	back.custom_minimum_size = Vector2(180, 44)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	CrystalStyle.style_button(back, false, CrystalStyle.MUTED_BRONZE, 17)
	back.pressed.connect(close)
	heading.add_child(back)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	shell.add_child(margin)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 10)
	margin.add_child(tab_row)
	var titles := ["01 心象日记", "02 赐福图鉴"]
	var group := ButtonGroup.new()
	for index in titles.size():
		var tab := Button.new()
		tab.text = titles[index]
		tab.custom_minimum_size = Vector2(180, 42)
		tab.toggle_mode = true
		tab.button_group = group
		CrystalStyle.style_tab(tab, CrystalStyle.MUTED_BRONZE, 18)
		tab.pressed.connect(_show_page.bind(index))
		tab_row.add_child(tab)
		_tabs.append(tab)
	_tabs[0].focus_neighbor_right = _tabs[0].get_path_to(_tabs[1])
	_tabs[1].focus_neighbor_left = _tabs[1].get_path_to(_tabs[0])

	shell.add_child(CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1))
	_diary = LoreDiary.new()
	_diary.setup(_archive)
	shell.add_child(_diary)
	_codex = DualBoonCodex.new()
	_codex.setup(null, _discovered)
	shell.add_child(_codex)


func try_open() -> bool:
	if _opened or _closing or not is_node_ready():
		return false
	_opened = true
	_was_paused = get_tree().paused
	_mouse_mode = Input.mouse_mode
	_previous_focus = get_viewport().gui_get_focus_owner()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_page(0)
	show()
	if _motion != null:
		_motion.play_open()
	_tabs[0].grab_focus.call_deferred()
	return true


func close(immediate := false) -> void:
	if not _opened or (_closing and not immediate):
		return
	_closing = true
	if _motion != null:
		_motion.play_close(_finish_close, immediate)
	else:
		_finish_close()


func _finish_close() -> void:
	if not _opened:
		return
	_closing = false
	hide()
	_restore_input()
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()
	_previous_focus = null
	closed.emit()


func _exit_tree() -> void:
	if _motion != null:
		_motion.cancel()
	if _opened:
		_restore_input()


func _restore_input() -> void:
	_opened = false
	_closing = false
	if get_tree() != null:
		get_tree().paused = _was_paused
	Input.mouse_mode = _mouse_mode


func _show_page(index: int) -> void:
	_diary.visible = index == 0
	_codex.visible = index == 1
	_tabs[index].button_pressed = true
	if visible:
		CrystalModalMotion.play_tab_reveal(_diary if index == 0 else _codex)
		_tabs[index].grab_focus.call_deferred()


func _input(event: InputEvent) -> void:
	if _opened and event.is_action_pressed("pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		close()


func _unhandled_input(event: InputEvent) -> void:
	if not _opened:
		return
	get_viewport().set_input_as_handled()
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A:
		var button := get_viewport().gui_get_focus_owner() as Button
		if is_instance_valid(button) and is_ancestor_of(button) and not button.disabled:
			button.pressed.emit()
