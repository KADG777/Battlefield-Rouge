class_name ArchiveReader
extends Control
## Menu reader (V3 Honed Matte Obsidian Carved Crystal).
## No player, pause or campaign mutation; receives a snapshot.

signal closed
var archive: Dictionary = {}
var diary: Control
var _back: Button
var _closing := false
var _close_finished := false
var _motion: CrystalModalMotion


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	CrystalStyle.apply_theme(self)

	var background := ColorRect.new()
	background.color = Color(0.020, 0.024, 0.032, 1.0)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	CrystalStyle.ensure_back_buffer_copy(self, 1)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	_back = Button.new()
	_back.text = "返回  ·  ESC"
	_back.custom_minimum_size = Vector2(180, 44)
	_back.size_flags_horizontal = Control.SIZE_SHRINK_END
	CrystalStyle.style_button(_back, false, CrystalStyle.MUTED_BRONZE, 17)
	_back.pressed.connect(close)
	column.add_child(_back)

	diary = load("res://ui/codex/lore_diary.tscn").instantiate() as Control
	diary.size_flags_vertical = Control.SIZE_EXPAND_FILL
	diary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diary.call("setup", archive)
	column.add_child(diary)
	_motion = CrystalModalMotion.create(self, background, margin)
	_motion.play_open()
	_back.grab_focus()


func close(immediate := false) -> void:
	if _close_finished or (_closing and not immediate):
		return
	_closing = true
	var finish := func() -> void:
		if _close_finished:
			return
		_close_finished = true
		closed.emit()
	if _motion != null:
		_motion.play_close(finish, immediate)
	else:
		finish.call()


func _exit_tree() -> void:
	if _motion != null:
		_motion.cancel()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not event.is_echo():
		close()
		get_viewport().set_input_as_handled()
