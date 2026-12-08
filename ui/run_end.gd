extends CanvasLayer
## Death or victory screen (V3 Honed Matte Obsidian Carved Crystal).
## Pauses the game; the button asks for a new run.

signal restart_pressed

@onready var _dim: ColorRect = $Dim
@onready var _center: CenterContainer = $Center
@onready var _box: VBoxContainer = $Center/Box
@onready var _title: Label = $Center/Box/Title
@onready var _subtitle: Label = $Center/Box/Subtitle
@onready var _button: Button = $Center/Box/Restart

var _accent: Color = CrystalStyle.WARNING_CRIMSON
var _slab: ColorRect
var _eyebrow: Label
var _divider: ColorRect


func setup(title: String, subtitle: String) -> void:
	_title.text = title
	_subtitle.text = subtitle
	var victory := (title.contains("胜") or title.contains("完成")
		or title.contains("突破") or title.contains("通关") or title.contains("和解"))
	_accent = CrystalStyle.DUAL_BRONZE_CORE if victory else CrystalStyle.WARNING_CRIMSON
	_apply_accent()
	_sync_slab.call_deferred()


func _ready() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_dim.color = CrystalStyle.MODAL_SCRIM
	CrystalStyle.ensure_back_buffer_copy(self, 1)
	CrystalStyle.apply_theme(_center)

	var slab_layer := Control.new()
	slab_layer.name = "SlabLayer"
	slab_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slab_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(slab_layer)
	move_child(slab_layer, _center.get_index())
	_slab = CrystalStyle.create_crystal_slab(
		slab_layer,
		Rect2(Vector2.ZERO, Vector2(620.0, 320.0)),
		Vector4(18.0, 6.0, 18.0, 6.0),
		5.4,
		20.0,
		_accent,
		true,
		4.3,
		0.0,
		3.0,
		0.38
	)

	var eye_wrap := CenterContainer.new()
	eye_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_eyebrow = CrystalStyle.make_eyebrow("RUN CONCLUDED  //  结算", _accent, 13)
	eye_wrap.add_child(_eyebrow)
	_box.add_child(eye_wrap)
	_box.move_child(eye_wrap, 0)

	CrystalStyle.style_label(_title, 52, CrystalStyle.TEXT_PRIMARY, 800, false, 4)
	_title.add_theme_font_override("font", CrystalStyle.font_serif(700))

	CrystalStyle.style_label(_subtitle, 20, CrystalStyle.MUTED_BRONZE_LIGHT, 600, false, 1)
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_divider = CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1)
	_box.add_child(_divider)
	_box.move_child(_divider, _button.get_index())

	# The restart key follows the player's reload binding.
	var key_text := KeyHint.of("reload")
	_button.text = "重新开始（%s）" % key_text
	_button.pressed.connect(_on_restart)

	var hint_wrap := CenterContainer.new()
	hint_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hint_row := HBoxContainer.new()
	hint_row.add_theme_constant_override("separation", 8)
	hint_row.add_child(CrystalStyle.make_keycap(key_text, CrystalStyle.COLD_SLATE_RIM, 12))
	hint_row.add_child(CrystalStyle.make_etched_label("快速重新开始", 13, CrystalStyle.TEXT_MUTED, 600))
	hint_wrap.add_child(hint_row)
	_box.add_child(hint_wrap)

	_apply_accent()
	_box.item_rect_changed.connect(_sync_slab)
	_sync_slab.call_deferred()
	_button.grab_focus()


func _apply_accent() -> void:
	if is_instance_valid(_slab):
		CrystalStyle.update_slab_state(_slab, 0.0, 0.0, _accent)
	if is_instance_valid(_eyebrow):
		_eyebrow.add_theme_color_override("font_color", _accent.lerp(CrystalStyle.TEXT_PRIMARY, 0.42))
		_eyebrow.add_theme_stylebox_override("normal", CrystalStyle.make_recessed_stylebox(_accent, 12, 4, 2))
	if is_instance_valid(_subtitle):
		_subtitle.add_theme_color_override("font_color", _accent.lerp(CrystalStyle.TEXT_PRIMARY, 0.48))
		_subtitle.add_theme_stylebox_override("normal", CrystalStyle.make_recessed_stylebox(_accent, 20, 10, 2))
	if is_instance_valid(_button):
		CrystalStyle.style_button(_button, true, _accent, 22)


func _sync_slab() -> void:
	if not is_instance_valid(_slab) or not is_instance_valid(_box):
		return
	var pad := Vector2(54.0, 42.0)
	var rect := Rect2(_box.global_position - pad, _box.size + pad * 2.0)
	CrystalStyle.sync_slab_rect(_slab, rect)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reload"):
		_on_restart()


func _on_restart() -> void:
	get_tree().paused = false
	restart_pressed.emit()
