extends Control
## Epilogue menu (V3 Honed Matte Obsidian Carved Crystal).

var _archive_reader: Control
var _archive_button: Button
var _menu_box: Control


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	CrystalStyle.apply_theme(self)

	var background := ColorRect.new()
	background.color = Color("0b0d13")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.52, 1.0])
	grad.colors = PackedColorArray([
		Color(0.085, 0.072, 0.052, 0.34),
		Color(0.020, 0.024, 0.034, 0.45),
		Color(0.010, 0.012, 0.018, 0.88),
	])
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.fill = GradientTexture2D.FILL_RADIAL
	grad_tex.fill_from = Vector2(0.5, 0.32)
	grad_tex.fill_to = Vector2(0.5, 1.05)
	grad_tex.width = 512
	grad_tex.height = 512
	var glow := TextureRect.new()
	glow.texture = grad_tex
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(glow)

	CrystalStyle.ensure_back_buffer_copy(self, get_child_count())

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(640, 0)
	center.add_child(frame)
	CrystalStyle.attach_crystal_slab(frame, {
		"cuts": Vector4(18.0, 6.0, 18.0, 6.0),
		"bevel_width": 5.4,
		"shadow_pad": 20.0,
		"accent": CrystalStyle.DUAL_BRONZE_CORE,
		"use_card_depth": true,
		"accent_inlay_width": 3.0,
		"inner_groove_alpha": 0.38,
		"pad_left": 52.0,
		"pad_right": 52.0,
		"pad_top": 44.0,
		"pad_bottom": 42.0,
	})
	CrystalModalOrnaments.attach_frame(frame, {"corner_scale": 0.92})
	_menu_box = frame

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	frame.add_child(box)

	var eye_wrap := CenterContainer.new()
	box.add_child(eye_wrap)
	eye_wrap.add_child(CrystalStyle.make_eyebrow("MIND FREAK   //   EPILOGUE", CrystalStyle.DUAL_BRONZE_CORE, 13))

	var title := CrystalStyle.make_etched_label("不再完美，但终于完整。", 34, CrystalStyle.TEXT_PRIMARY, 800, false, 3)
	title.add_theme_font_override("font", CrystalStyle.font_serif(700))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var sub := CrystalStyle.make_etched_label("FROM PERFECTION TO WHOLENESS", 13, CrystalStyle.MUTED_BRONZE_LIGHT, 700, true, 3)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	var summary_well := PanelContainer.new()
	summary_well.add_theme_stylebox_override("panel",
		CrystalStyle.make_recessed_stylebox(CrystalStyle.DUAL_BRONZE_CORE, 18, 10, 2))
	var summary_row := HBoxContainer.new()
	summary_row.alignment = BoxContainer.ALIGNMENT_CENTER
	summary_row.add_theme_constant_override("separation", 14)
	for kind in 4:
		var cell := Control.new()
		cell.custom_minimum_size = Vector2(14, 14)
		var gem := ColorRect.new()
		gem.size = Vector2(9, 9)
		gem.position = Vector2(2.5, 2.5)
		gem.pivot_offset = gem.size * 0.5
		gem.rotation = PI / 4
		gem.color = CrystalStyle.sin_accent(kind)
		gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(gem)
		summary_row.add_child(cell)
	var archive := MetaProgression.archive_snapshot()
	var defeated_count: int = (archive.get("defeated_realms", []) as Array).size()
	var runs: int = int(MetaProgression.history.get("run_count", 0))
	var summary_lbl := CrystalStyle.make_etched_label(
		"第 %d 次旅途  ·  %d/4 心魔和解  ·  %d 碎屑" % [runs, defeated_count, MetaProgression.will_shards],
		14, CrystalStyle.TEXT_SECONDARY, 600, true, 0)
	summary_row.add_child(summary_lbl)
	summary_well.add_child(summary_row)
	box.add_child(summary_well)

	box.add_child(CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1))

	var start := Button.new()
	start.text = "返回静滞之门  →"
	start.custom_minimum_size = Vector2(360, 56)
	start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	CrystalStyle.style_button(start, true, CrystalStyle.DUAL_BRONZE_CORE, 20)
	start.pressed.connect(_start_new_challenge)
	box.add_child(start)

	_archive_button = Button.new()
	_archive_button.text = "心象日记"
	_archive_button.custom_minimum_size = Vector2(360, 52)
	_archive_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	CrystalStyle.style_button(_archive_button, false, CrystalStyle.MUTED_BRONZE, 19)
	_archive_button.pressed.connect(_open_archive)
	box.add_child(_archive_button)

	var title_button := Button.new()
	title_button.text = "返回标题画面"
	title_button.custom_minimum_size = Vector2(360, 48)
	title_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	CrystalStyle.style_button(title_button, false, CrystalStyle.COLD_SLATE_RIM, 18)
	title_button.pressed.connect(RunDirector.return_to_title, CONNECT_DEFERRED)
	box.add_child(title_button)

	var quit_button := Button.new()
	quit_button.text = "退出"
	quit_button.custom_minimum_size = Vector2(360, 48)
	quit_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	CrystalStyle.style_button(quit_button, false, CrystalStyle.COLD_SLATE_RIM, 18)
	quit_button.pressed.connect(func(): get_tree().quit())
	box.add_child(quit_button)

	start.grab_focus()


func _start_new_challenge() -> void:
	RunDirector.enter_hub.call_deferred("epilogue")


func _open_archive() -> void:
	if is_instance_valid(_archive_reader):
		return
	var reader := load("res://ui/codex/archive_reader.gd").new() as Control
	reader.set("archive", MetaProgression.archive_snapshot())
	reader.connect("closed", _close_archive)
	_archive_reader = reader
	_menu_box.hide()
	add_child(reader)


func _close_archive() -> void:
	if is_instance_valid(_archive_reader):
		_archive_reader.queue_free()
	_archive_reader = null
	_menu_box.show()
	_archive_button.grab_focus()
