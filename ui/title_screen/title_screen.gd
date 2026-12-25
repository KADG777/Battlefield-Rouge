class_name TitleScreen
extends Control

signal action_requested(action: Action)

enum Action { START, RESET, RESUME, HUB, ABANDON }

const LOGO_TEXTURE: Texture2D = preload("res://assets/ui/title/wordmark.tres")
const CROWN_MARK := preload("res://assets/ui/title/crowned_self.png")
const CROWN_SHADER := preload("res://ui/title_screen/crown_mark.gdshader")
const TAGLINE := "在停摆的那一刻，醒来。"
const RECONCILED_TAGLINE := "不再完美，但终于完整。"
const REALM_NAMES := ["怠惰", "恐惧", "愤怒", "悲伤"]
const CROWN_HOVER := 0.14

const MENU_ACCENT_GOLD := Color(0.92, 0.77, 0.44, 0.92)
const MENU_ACCENT_SILVER := Color(0.84, 0.88, 0.95, 0.86)
const MENU_TEXT_NORMAL := Color(0.79, 0.83, 0.89, 0.94)
const MENU_TEXT_ACTIVE := Color(0.98, 0.99, 1.0, 1.0)
const MENU_TEXT_PRIMARY := Color(0.95, 0.97, 1.0, 1.0)

@onready var _gallery: Node3D = $Gallery
@onready var _body: ProtagonistBody = $Gallery/Portrait/Body
@onready var _camera: Camera3D = $Gallery/Camera
@onready var _crown_light: OmniLight3D = $Gallery/Portrait/CrownLight
var _crown: CrownModel
var _flow: KintsugiFlow
var _time := 0.0
var _parallax := Vector2.ZERO
var _camera_rest: Vector3
var _settings := GameSettings.new()
var _menu: VBoxContainer
var _options: VBoxContainer
var _logo_rect: TextureRect
var _summary: Label
var _error: Label
var _primary: Button
var _buttons: Dictionary
var _pause_menu: PauseMenu
var _confirmation: ConfirmationDialog
var _confirm_action: Action
var _primary_action: Action
var _modal_focus: Button
var _reconciled := false
var _lit_realms := 0


func _ready() -> void:
	CrystalStyle.apply_theme(self)
	_build_gallery()
	_build_menu()
	_camera_rest = _camera.position
	_crown = CrownModel.new()
	_crown.show_when_worn = true
	_body.add_child(_crown)
	_settings.load_from(GameSettings.settings_path)
	_pause_menu.setup(_settings)
	_settings.changed.connect(_apply_motion)
	MetaProgression.changed.connect(refresh_from_store.bind(MetaProgression))
	refresh_from_store(MetaProgression)
	_apply_motion()
	resized.connect(_position_gallery)
	_position_gallery()
	_primary.grab_focus()


func get_logo_texture() -> Texture2D:
	return _logo_rect.texture if is_instance_valid(_logo_rect) else null


func refresh_from_store(store: MetaProgressionStore) -> void:
	var archive := store.archive_snapshot()
	var reconciled: bool = archive.reconciled
	var defeated: Array = archive.defeated_realms
	var crowned := store.opening_completed or reconciled
	var level := clampi(defeated.size(), 0, 4) if crowned and not reconciled else 0
	if reconciled:
		if not is_instance_valid(_flow):
			_flow = KintsugiFlow.attach(_body, BodyReassembly.COLORS)
			_flow.reduced_motion = _settings.reduced_motion
	else:
		if is_instance_valid(_flow):
			_body.remove_child(_flow)
			_flow.queue_free()
			_flow = null
		_body.set_fracture_level(level)
	_crown.set_worn(crowned)
	_crown.set_emission_strength(0.55 if reconciled else 0.5 * pow(2.4, level))
	_crown_light.light_energy = minf(_crown.emission_strength * 0.065, 0.65)
	_reconciled = reconciled
	if not crowned:
		_lit_realms = 0
	elif reconciled:
		_lit_realms = REALM_NAMES.size()
	else:
		_lit_realms = clampi(defeated.size(), 0, REALM_NAMES.size())
	_update_pose()

	var has_profile := store.has_profile()
	var checkpoint := store.active_run
	_buttons.Reset.visible = has_profile
	_buttons.Abandon.visible = not checkpoint.is_empty()
	if not checkpoint.is_empty():
		_primary_action = Action.RESUME
		_primary.text = "继续当前挑战"
		var floor_index: int = checkpoint.floor_index
		_summary.text = "终局返程回廊" if floor_index == 4 else _checkpoint_summary(checkpoint, floor_index)
	elif has_profile:
		_primary_action = Action.HUB
		_primary.text = "继续游戏"
		_summary.text = "静滞之门 · 第 %d 次 · %d/4 心魔 · %d 碎屑" % [
			store.history.run_count, defeated.size(), store.will_shards]
	else:
		_primary_action = Action.START
		_primary.text = "开始游戏"
		_summary.text = ""
	_summary.visible = not _summary.text.is_empty()
	_link_focus()


## Resume caption. The sanctuary occupies slot five (index 4) while Sloth lives,
## so the same floor reads /6 with rest and collapses to /5 once Sloth is lost.
func _checkpoint_summary(checkpoint: Dictionary, floor_index: int) -> String:
	var realm_name: String = REALM_NAMES[checkpoint.order[floor_index]]
	var room_value := int(checkpoint.room_index)
	var room_type := str(checkpoint.get("room_type", "combat"))
	var has_rest := not (checkpoint.deprivations as Array).any(
		func(value: Variant) -> bool: return int(value) == 0)
	var total := 6 if has_rest else 5
	var kind := "房"
	if room_type == "shop":
		kind = "补给站"
	elif bool(checkpoint.get("is_miniboss", false)) or room_type == "miniboss":
		kind = "精英试炼"
	if has_rest:
		var number := clampi(room_value + 1, 1, 6)
		if room_value == 4:
			kind = "休息室"
		elif room_value == 5:
			kind = "首领"
		return "第 %d 层 · %s %s %d/%d" % [floor_index + 1, realm_name, kind, number, total]
	var number := clampi(room_value + 1, 1, 5)
	if room_value >= 5:
		number = 5
		kind = "首领"
	return "第 %d 层 · %s %s %d/%d" % [floor_index + 1, realm_name, kind, number, total]


func bust_state() -> Dictionary:
	return {
		"crown_hovering": not _crown.worn,
		"crown_emission": _crown.emission_strength,
		"fracture_level": _body.fracture_level,
		"kintsugi": is_instance_valid(_flow),
		"tagline": RECONCILED_TAGLINE if _reconciled else TAGLINE,
		"lit_realms": _lit_realms,
		"logo_texture": get_logo_texture(),
	}


func reduced_motion_enabled() -> bool:
	return _settings.reduced_motion


func set_routing(routing: bool) -> void:
	_options.process_mode = Node.PROCESS_MODE_DISABLED if routing else Node.PROCESS_MODE_INHERIT
	_pause_menu.process_mode = Node.PROCESS_MODE_DISABLED if routing else Node.PROCESS_MODE_ALWAYS
	for button: Button in _buttons.values():
		button.disabled = routing
	if not routing:
		_primary.grab_focus()


func show_error(message: String) -> void:
	_error.text = "无法进入，请重试。" if message.is_empty() else message
	_error.show()


func _position_gallery() -> void:
	var aspect := size.x / maxf(size.y, 1.0)
	_camera.h_offset = -0.205 * _camera.size * aspect
	_update_pose()


func _process(delta: float) -> void:
	_time += delta
	var pointer := get_local_mouse_position() / size - Vector2(0.5, 0.5)
	var target := pointer.clamp(-Vector2.ONE, Vector2.ONE) * 0.017
	_parallax = _parallax.lerp(target, 1.0 - exp(-delta * 4.0))
	_update_pose()


func _apply_motion() -> void:
	set_process(not _settings.reduced_motion)
	_body.set_portrait_motion(not _settings.reduced_motion)
	_body.fracture.set_process(not _settings.reduced_motion)
	if is_instance_valid(_flow):
		_flow.reduced_motion = _settings.reduced_motion
		_flow.refresh()
	if _settings.reduced_motion:
		_time = 0.0
		_parallax = Vector2.ZERO
	_update_pose()


func _update_pose() -> void:
	var hover := (CROWN_HOVER + 0.012 * sin(_time * 1.25)) if not _crown.worn else 0.0
	_crown.position = _body.portrait_crown_position() + Vector3.UP * hover
	_crown_light.position = _crown.position + Vector3(-0.05, 0.08, -0.12)
	_camera.position = _camera_rest + Vector3(_parallax.x, _parallax.y, 0)


func _build_gallery() -> void:
	var world: WorldEnvironment = $Gallery/WorldEnvironment
	var environment := world.environment.duplicate() as Environment
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("0c0e14")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("5a6478")
	environment.ambient_light_energy = 0.58
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_enabled = true
	environment.glow_intensity = 0.28
	world.environment = environment
	var stone := CrownModel.material(Color("171b25"), 0.08, 0.88)
	_stone(Vector3(0, -0.1, 3), Vector3(18, 0.2, 18), stone)
	for index in 7:
		var x := -2.65 + index * 0.62
		_stone(Vector3(x, 1.13, 2.8), Vector3(0.16, 2.26, 0.48), stone)
		_stone(Vector3(x, 2.03, 2.8), Vector3(0.21, 0.12, 0.56), stone)
	_stone(Vector3(0, 2.19, 2.8), Vector3(11, 0.22, 0.72), stone)


func _stone(center: Vector3, dimensions: Vector3, material: Material) -> void:
	var block := CrownModel.slab(dimensions, material)
	block.position = center
	_gallery.add_child(block)


func _brand_image(id: String, asset: Texture2D, height: float) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = id
	rect.texture = asset
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size.y = height
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _draw_emblem_rules(emblem: TextureRect) -> void:
	var center := emblem.size * 0.5
	for side in [-1.0, 1.0]:
		var inner := center + Vector2(side * 60.0, 0.0)
		var outer := center + Vector2(side * center.x * 0.80, 0.0)
		var tint := Color(MENU_ACCENT_GOLD, 0.54)
		emblem.draw_primitive(
			PackedVector2Array([inner + Vector2.UP, inner + Vector2.DOWN, outer]),
			PackedColorArray([tint, tint, Color(tint, 0.0)]), PackedVector2Array())
		emblem.draw_colored_polygon(PackedVector2Array([
			inner + Vector2.UP * 3, inner + Vector2.RIGHT * 6,
			inner + Vector2.DOWN * 3, inner + Vector2.LEFT * 6]), MENU_ACCENT_GOLD)


func _build_menu() -> void:
	# Subtle left-edge darkening wash so the floating crystal logo and minimal menu read effortlessly
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.34, 0.58, 1.0])
	gradient.colors = PackedColorArray([
		Color(0.014, 0.017, 0.024, 0.78),
		Color(0.014, 0.017, 0.024, 0.48),
		Color(0.014, 0.017, 0.024, 0.0),
		Color(0.014, 0.017, 0.024, 0.0),
	])
	var wash := GradientTexture2D.new()
	wash.gradient = gradient
	wash.width = 1024
	wash.height = 1
	var scrim := TextureRect.new()
	scrim.name = "LeftWash"
	scrim.texture = wash
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	CrystalStyle.ensure_back_buffer_copy(self, get_child_count())

	# Keep the freestanding emblem and single-line poster title clear of the live portrait.
	var column := Control.new()
	column.name = "MinimalMenuColumn"
	column.anchor_left = 0.048
	column.anchor_right = 0.495
	column.anchor_top = 0.125
	column.anchor_bottom = 0.840
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)

	_menu = VBoxContainer.new()
	_menu.name = "MenuStack"
	_menu.add_theme_constant_override("separation", 20)
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_child(_menu)

	var brand := VBoxContainer.new()
	brand.name = "TitleBrand"
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brand.add_theme_constant_override("separation", 4)
	_menu.add_child(brand)

	var emblem := _brand_image("CrownedSelf", CROWN_MARK, 152.0)
	var cutout := ShaderMaterial.new()
	cutout.shader = CROWN_SHADER
	emblem.material = cutout
	emblem.draw.connect(_draw_emblem_rules.bind(emblem))
	brand.add_child(emblem)
	_logo_rect = _brand_image("TitleLogo", LOGO_TEXTURE, 150.0)
	brand.add_child(_logo_rect)

	var options_indent := MarginContainer.new()
	options_indent.name = "OptionsIndent"
	options_indent.add_theme_constant_override("margin_left", 26)
	options_indent.add_theme_constant_override("margin_right", 220)
	_menu.add_child(options_indent)

	_options = VBoxContainer.new()
	_options.name = "Options"
	_options.add_theme_constant_override("separation", 8)
	options_indent.add_child(_options)

	_primary = _button("Primary", "", _request_primary, true)

	var summary_margin := MarginContainer.new()
	summary_margin.name = "SummaryMargin"
	summary_margin.add_theme_constant_override("margin_left", 22)
	summary_margin.add_theme_constant_override("margin_top", -2)
	summary_margin.add_theme_constant_override("margin_bottom", 8)
	summary_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_summary = CrystalStyle.make_etched_label("", 14, Color(0.60, 0.65, 0.74, 0.88), 500, false, 0)
	_summary.name = "Summary"
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_margin.add_child(_summary)
	_options.add_child(summary_margin)

	_button("Abandon", "返回静滞之门", _confirm.bind(Action.ABANDON))
	_button("Reset", "新游戏", _confirm.bind(Action.RESET))
	_button("Settings", "设置与按键", func(): _pause_menu.try_open())
	_button("Quit", "退出游戏", func(): get_tree().quit())

	_error = CrystalStyle.make_etched_label("", 16, CrystalStyle.WARNING_CRIMSON, 600)
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error.add_theme_stylebox_override("normal",
		CrystalStyle.make_recessed_stylebox(CrystalStyle.WARNING_CRIMSON, 12, 8, 2))
	_error.hide()
	_menu.add_child(_error)

	_pause_menu = PauseMenu.new()
	_pause_menu.name = "PauseMenu"
	add_child(_pause_menu)
	_pause_menu.opened.connect(func(): _options.hide())
	_pause_menu.closed.connect(func():
		_options.show()
		_buttons.Settings.grab_focus())

	_confirmation = ConfirmationDialog.new()
	_confirmation.name = "Confirmation"
	_confirmation.exclusive = true
	_confirmation.cancel_button_text = "取消"
	_confirmation.confirmed.connect(func(): action_requested.emit(_confirm_action))
	_confirmation.canceled.connect(func():
		if is_instance_valid(_modal_focus):
			_modal_focus.grab_focus.call_deferred())
	add_child(_confirmation)
	_confirmation.theme = theme
	var dialog_panel := CrystalStyle.make_flat_stylebox(CrystalStyle.OBSIDIAN_CARD, CrystalStyle.COLD_SLATE_RIM, 1, 24, 20, 0)
	_confirmation.add_theme_stylebox_override("panel", dialog_panel)
	_confirmation.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	CrystalStyle.style_label(_confirmation.get_label(), 20, CrystalStyle.TEXT_PRIMARY, 500)
	CrystalStyle.style_button(_confirmation.get_cancel_button(), false, CrystalStyle.COLD_SLATE_RIM, 18)
	CrystalStyle.style_button(_confirmation.get_ok_button(), true, CrystalStyle.WARNING_CRIMSON, 18)


func _make_menu_stylebox(bg: Color, left_bar_color: Color, left_bar_width: int, pad_left: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = left_bar_width
	sb.border_width_right = 0
	sb.border_width_top = 0
	sb.border_width_bottom = 0
	sb.border_color = left_bar_color
	sb.content_margin_left = pad_left
	sb.content_margin_right = 20.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	return sb


func _button(id: String, label: String, callback: Callable, primary := false) -> Button:
	var button := Button.new()
	button.name = id
	button.text = label
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(300.0, 56.0 if primary else 46.0)
	button.focus_mode = Control.FOCUS_ALL

	var font_size := 25 if primary else 21
	button.add_theme_font_override("font", CrystalStyle.font_sans(600 if primary else 500))
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", MENU_TEXT_PRIMARY if primary else MENU_TEXT_NORMAL)
	button.add_theme_color_override("font_hover_color", MENU_TEXT_ACTIVE)
	button.add_theme_color_override("font_focus_color", MENU_TEXT_ACTIVE)
	button.add_theme_color_override("font_pressed_color", MENU_TEXT_ACTIVE)
	button.add_theme_color_override("font_outline_color", Color(0.01, 0.012, 0.018, 0.88))
	button.add_theme_constant_override("outline_size", 2)

	var accent := MENU_ACCENT_GOLD if primary else MENU_ACCENT_SILVER
	var idle_bar := Color(0.55, 0.60, 0.70, 0.28) if primary else Color(0.45, 0.50, 0.60, 0.14)
	var normal_sb := _make_menu_stylebox(
		Color(0.04, 0.048, 0.064, 0.18 if primary else 0.0), idle_bar, 2, 18.0
	)
	var active_sb := _make_menu_stylebox(
		Color(0.09, 0.105, 0.138, 0.56), accent, 3, 24.0
	)
	var pressed_sb := _make_menu_stylebox(
		Color(0.13, 0.15, 0.19, 0.72), accent, 3, 26.0
	)
	var focus_sb := StyleBoxEmpty.new()

	button.add_theme_stylebox_override("normal", normal_sb)
	button.add_theme_stylebox_override("hover", active_sb)
	button.add_theme_stylebox_override("pressed", pressed_sb)
	button.add_theme_stylebox_override("focus", focus_sb)

	# Keep focused state visually active even when keyboard-navigating without mouse hover
	var sync_focus_style := func() -> void:
		if not is_instance_valid(button):
			return
		var show_active := not button.disabled and (button.has_focus() or button.is_hovered())
		button.add_theme_stylebox_override("normal", active_sb if show_active else normal_sb)
	button.focus_entered.connect(sync_focus_style)
	button.focus_exited.connect(sync_focus_style)
	button.mouse_entered.connect(sync_focus_style)
	button.mouse_exited.connect(sync_focus_style)

	button.pressed.connect(callback)
	_options.add_child(button)
	_buttons[id] = button
	return button


func _link_focus() -> void:
	var visible_buttons := _buttons.values().filter(func(button: Button): return button.visible)
	for index in visible_buttons.size():
		var button: Button = visible_buttons[index]
		button.focus_neighbor_top = button.get_path_to(visible_buttons[posmod(index - 1, visible_buttons.size())])
		button.focus_neighbor_bottom = button.get_path_to(visible_buttons[(index + 1) % visible_buttons.size()])


func _request_primary() -> void:
	action_requested.emit(_primary_action)


func _confirm(action: Action) -> void:
	_confirm_action = action
	var reset := action == Action.RESET
	_modal_focus = _buttons.Reset if reset else _buttons.Abandon
	_confirmation.title = "开启新游戏？" if reset else "放弃当前挑战？"
	_confirmation.dialog_text = (
		"当前进度、解锁与未完挑战将被重置。原存档会保留为 .bak 备份。"
		if reset else "将结算已保存至房间起点的碎屑与锚点。当前挑战将结束，未保存的本房收益将丢失。")
	_confirmation.ok_button_text = "重置并开始" if reset else "结算并返回"
	_confirmation.popup_centered(Vector2i(660, 230))
	CrystalModalMotion.animate_window_open(_confirmation)
	_confirmation.get_cancel_button().grab_focus.call_deferred()
