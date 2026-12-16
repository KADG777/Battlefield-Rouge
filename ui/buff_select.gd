extends CanvasLayer
## A paused, single-choice offer (V3 Honed Matte Obsidian Carved Crystal).
## Players can keep one school or mix upgrades.

signal chosen(buff: Buff)

const TEXT := CrystalStyle.TEXT_PRIMARY
const MUTED := CrystalStyle.TEXT_SECONDARY
const DESC_TEXT := Color("cbc9c1")

var _selected := false
var _close_finished := false
var _offered: Array[Buff] = []
var _motion: CrystalModalMotion

@onready var _dim: ColorRect = $Dim
@onready var _center: CenterContainer = $Center
@onready var _box: Control = $Center/Box
@onready var _choices: HBoxContainer = $Center/Box/Choices
@onready var _title: Label = $Center/Box/Title
@onready var _subtitle: Label = $Center/Box/Subtitle
@onready var _hint: Label = $Center/Box/Hint
@onready var _owned: Label = $Center/Box/Owned


func setup(buffs: Array[Buff], context: String = "选择本局增益") -> void:
	if _selected:
		return
	_title.text = context
	_offered.assign(buffs)
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	for i in buffs.size():
		_choices.add_child(_make_choice(buffs[i], i))
	_refresh_owned()
	if _motion != null and is_inside_tree():
		_motion.play_stagger(_choices.get_children())
	if _choices.get_child_count() > 0:
		_choices.get_child(0).grab_focus()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	CrystalStyle.ensure_back_buffer_copy(self, 0)
	if is_instance_valid(_dim):
		_dim.color = CrystalStyle.MODAL_SCRIM
	if is_instance_valid(_center):
		CrystalStyle.apply_theme(_center)
	if is_instance_valid(_title):
		CrystalStyle.style_label(_title, 38, TEXT, 800, false, 3)
	if is_instance_valid(_subtitle):
		CrystalStyle.style_label(_subtitle, 18, MUTED, 500)
		_subtitle.add_theme_stylebox_override("normal",
			CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 18, 6, 2))
	if is_instance_valid(_hint):
		CrystalStyle.style_label(_hint, 17, MUTED, 600)
		_hint.add_theme_stylebox_override("normal",
			CrystalStyle.make_recessed_stylebox(CrystalStyle.COLD_SLATE_RIM, 18, 6, 2))
	if is_instance_valid(_owned):
		CrystalStyle.style_label(_owned, 16, MUTED, 600, true, 1)
		_owned.add_theme_stylebox_override("normal",
			CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 18, 8, 2))
	_show_school_directions()
	_refresh_owned()
	_motion = CrystalModalMotion.create(self, _dim, _box, {"slide_target": _center})
	_motion.play_open(_choices.get_children())


func _make_choice(buff: Buff, index: int) -> Button:
	var school := SchoolCatalog.find(buff.school_id)
	var accent := school.accent.lerp(CrystalStyle.MUTED_BRONZE, 0.32) if school != null else CrystalStyle.MUTED_BRONZE
	var rim := accent.lerp(TEXT, 0.34)
	var button := Button.new()
	button.name = "Choice%d" % (index + 1)
	button.custom_minimum_size = Vector2(430, 520)
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.tooltip_text = "%s：%s" % [buff.title, buff.description]

	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "focus", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, empty)

	var slab := CrystalStyle.attach_crystal_card(button, accent, {
		"cuts": Vector4(12.0, 4.0, 12.0, 4.0),
		"bevel_width": 5.0,
		"shadow_pad": 14.0,
		"crack_seed": 3.1 + float(index) * 1.8,
		"accent_inlay_width": 2.5,
		"inner_groove_alpha": 0.36,
		"pad_x": 0.0,
		"pad_y": 0.0,
	})
	CrystalStyle.bind_slab_hover(button, slab, 0.0, 0.42)
	button.pressed.connect(_choose.bind(buff))

	var content := VBoxContainer.new()
	content.name = "Content"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 12)
	button.add_child(content)
	button.move_child(content, 0)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 26
	content.offset_top = 22
	content.offset_right = -26
	content.offset_bottom = -22

	var top_bar := ColorRect.new()
	top_bar.color = Color(rim, 0.78)
	top_bar.custom_minimum_size.y = 3
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(top_bar)

	var header_row := HBoxContainer.new()
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.alignment = BoxContainer.ALIGNMENT_CENTER
	header_row.add_theme_constant_override("separation", 10)
	content.add_child(header_row)
	header_row.add_child(CrystalStyle.make_keycap("%d" % (index + 1), rim, 14))
	header_row.add_child(_label(school.title if school != null else "本局增益", 20, rim, 700))

	var icon_center := CenterContainer.new()
	icon_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(icon_center)
	var icon_well := PanelContainer.new()
	icon_well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	CrystalStyle.attach_crystal_groove(icon_well, {
		"cuts": Vector4(6.0, 2.0, 6.0, 2.0),
		"wall_width": 3.0,
		"lip_accent": rim,
		"pad_x": 12.0,
		"pad_y": 12.0,
	})
	icon_center.add_child(icon_well)

	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.texture = buff.icon
	icon.custom_minimum_size = Vector2(96, 96)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_well.add_child(icon)

	var title_lbl := _label(buff.title, 28, TEXT, 800)
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(title_lbl)

	content.add_child(CrystalStyle.make_divider(accent, 1))

	var description := _label(buff.description, 20, DESC_TEXT, 500)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size.y = 86
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(description)

	var stacks := _stack_count(buff)
	var stack_text := "本局未获得  →  选择后 1 层" if stacks == 0 \
		else "本局已有 %d 层  →  选择后 %d 层" % [stacks, stacks + 1]
	var stack_lbl := _label(stack_text, 18, rim, 700)
	stack_lbl.add_theme_stylebox_override("normal", CrystalStyle.make_recessed_stylebox(accent, 12, 8, 2))
	content.add_child(stack_lbl)
	return button


## Shared identity badges also support the existing icon comparison scene.
func _show_school_directions() -> void:
	var box := $Center/Box as VBoxContainer
	var block := VBoxContainer.new()
	block.name = "Schools"
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	for school in SchoolCatalog.all():
		var badge := SchoolBadge.new()
		badge.setup(school)
		badge.custom_minimum_size.x = 360
		row.add_child(badge)
	block.add_child(row)
	box.add_child(block)
	box.move_child(block, 2)


func _refresh_owned() -> void:
	var counts: Dictionary = {}
	var titles: Dictionary = {}
	for buff: Buff in RunState.buffs:
		var key := _buff_key(buff)
		counts[key] = int(counts.get(key, 0)) + 1
		titles[key] = buff.title
	var parts: PackedStringArray = []
	for key: String in counts:
		parts.append("%s ×%d" % [titles[key], counts[key]])
	_owned.text = "本局构筑：" + "  /  ".join(parts) if not parts.is_empty() \
		else "本局构筑：尚未获得增益，从任一流派开始。"


func _stack_count(buff: Buff) -> int:
	var count := 0
	for owned: Buff in RunState.buffs:
		if _buff_key(owned) == _buff_key(buff):
			count += 1
	return count


func _buff_key(buff: Buff) -> String:
	return String(buff.id) if buff.id != &"" else buff.resource_path + buff.title


func _unhandled_input(event: InputEvent) -> void:
	if _selected:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var index: int = event.physical_keycode - KEY_1
		if index >= 0 and index < _offered.size():
			get_viewport().set_input_as_handled()
			_choose(_offered[index])


func _label(text: String, font_size: int, color: Color, weight := 600) -> Label:
	var label := CrystalStyle.make_etched_label(text, font_size, color, weight)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _choose(buff: Buff) -> void:
	# Lock before emitting so multiple input events in one frame apply only once.
	if _selected or not _offered.has(buff):
		return
	_selected = true
	for button: Button in _choices.get_children():
		button.disabled = true
	get_viewport().set_input_as_handled()
	var finish := func() -> void:
		if _close_finished:
			return
		_close_finished = true
		if get_tree() != null:
			get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		chosen.emit(buff)
		queue_free()
	if _motion != null:
		_motion.play_close(finish)
	else:
		finish.call()


func _exit_tree() -> void:
	if _motion != null:
		_motion.cancel()
	if not _close_finished and get_tree() != null:
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
