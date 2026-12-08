class_name RealmIntro
extends Control
## One-time explanation of a realm's shared mechanic (Scheme B: Architectural Editorial).

signal dismissed

const PANEL_SIZE := Vector2(760, 460)
const BACKDROP := Color(0.055, 0.062, 0.082, 0.80)

## Realm index matches BoonData.Sin, so the caller just passes stage.realm.
const INTRO := [
	{
		"title": "琥珀时钟",
		"lines": [
			"打中敌人时，它头顶会挂一个钟",
			"钟走完炸 60 伤",
			"钟还在的时候，敌人移动速度 −40%",
		],
		"note": "这个领域的天赋都围着这个钟转",
	},
	{
		"title": "弱点与发慌",
		"lines": [
			"每个敌人身上都有一块发紫的弱点",
			"打中必暴击，弱点多半在后背",
			"被打中的敌人会发慌，发慌时它开火会打偏",
		],
		"note": "绕到背后，或者趁它发慌",
	},
	{
		"title": "撞墙",
		"lines": [
			"你把敌人打飞，撞到墙就会炸",
			"撞得越狠，炸得越痛",
			"它飞出去撞不到墙，就什么都不会发生",
		],
		"note": "看到墙，就想着把人推过去",
	},
	{
		"title": "湿与泪晶",
		"lines": [
			"打中敌人会溅水波并挂溶蚀，水波击杀或泡够两层死后掉泪晶",
			"泪晶会主动飞向你，拾取后回护盾并蓄能",
			"收集三个泪晶，下一发水波强化成泪爆",
		],
		"note": "攒满三颗时枪身上那排格子会全亮",
	},
]

var _previous_mouse := Input.MOUSE_MODE_VISIBLE
var _slab: ColorRect
var _title: Label
var _body: VBoxContainer
var _note: Label
var _top_bar: ColorRect
var _button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	EditorialStyle.apply_theme(self)
	_previous_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build()
	get_tree().paused = true


func setup(realm_id: int) -> void:
	var data: Dictionary = INTRO[clampi(realm_id, 0, INTRO.size() - 1)]
	var accent := _accent(realm_id)
	_top_bar.color = accent
	if is_instance_valid(_slab):
		CrystalStyle.update_slab_state(_slab, 0.0, 0.0, accent)
	if is_instance_valid(_button):
		CrystalStyle.style_button(_button, true, accent, 20)
	_title.text = data["title"]
	_title.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY)
	for line: String in data["lines"]:
		var row := CrystalStyle.make_etched_label("▪   " + line, 22, CrystalStyle.TEXT_PRIMARY, 500)
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.custom_minimum_size = Vector2(PANEL_SIZE.x - 110, 0)
		_body.add_child(row)
	_note.text = data["note"]
	_note.add_theme_color_override("font_color", accent.lerp(CrystalStyle.TEXT_PRIMARY, 0.35))


func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = BACKDROP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = PANEL_SIZE
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -PANEL_SIZE.x * 0.5
	panel.offset_top = -PANEL_SIZE.y * 0.5
	panel.offset_right = PANEL_SIZE.x * 0.5
	panel.offset_bottom = PANEL_SIZE.y * 0.5
	_slab = CrystalStyle.attach_crystal_slab(panel, {
		"cuts": Vector4(14.0, 5.0, 14.0, 5.0),
		"bevel_width": 5.5,
		"shadow_pad": 20.0,
		"accent": CrystalStyle.MUTED_BRONZE,
		"use_card_depth": true,
		"inner_groove_alpha": 0.38,
		"pad_left": 0.0,
		"pad_right": 0.0,
		"pad_top": 0.0,
		"pad_bottom": 0.0,
	})
	add_child(panel)

	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 0)
	panel.add_child(shell)

	_top_bar = ColorRect.new()
	_top_bar.color = CrystalStyle.MUTED_BRONZE
	_top_bar.custom_minimum_size.y = 4
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shell.add_child(_top_bar)

	var margin := MarginContainer.new()
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	shell.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	margin.add_child(column)

	column.add_child(CrystalStyle.make_etched_label("REALM MECHANIC   //   领域机制", 12, CrystalStyle.TEXT_SECONDARY, 700, true, 2))

	_title = CrystalStyle.make_etched_label("", 38, CrystalStyle.TEXT_PRIMARY, 800, false, 2)
	column.add_child(_title)

	column.add_child(EditorialStyle.make_rule(CrystalStyle.DIVIDER_SLATE, 1))

	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 12)
	column.add_child(_body)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)

	_note = CrystalStyle.make_etched_label("", 19, CrystalStyle.MUTED_BRONZE_LIGHT, 700)
	column.add_child(_note)

	_button = Button.new()
	_button.text = "知道了  →"
	_button.custom_minimum_size = Vector2(210, 50)
	_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	CrystalStyle.style_button(_button, true, CrystalStyle.MUTED_BRONZE, 20)
	_button.pressed.connect(_dismiss)
	column.add_child(_button)
	_button.grab_focus()


func _dismiss() -> void:
	get_tree().paused = false
	Input.mouse_mode = _previous_mouse
	dismissed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_dismiss()


func _accent(realm_id: int) -> Color:
	return CrystalStyle.sin_accent(realm_id)
