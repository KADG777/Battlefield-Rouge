class_name BuildInspector
extends Control
## Read-only player inspection (V3 Honed Matte Obsidian Carved Crystal).
## Owns only the pause acquired by this panel.

var player: Player
var can_open: Callable
var opened := false
var _mouse_mode := Input.MOUSE_MODE_CAPTURED
var _motion: CrystalModalMotion
var _background: ColorRect
var content: VBoxContainer
var tabs: HBoxContainer
var _close_button: Button
var _refresh_pending := false
var _closing := false
var _snapshot := {}
var _page_index := 0
var _pages: VBoxContainer
var _build_scroll: ScrollContainer
var _codex: Control
var _diary: Control
var _page_buttons: Array[Button] = []
var _save_hint: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	CrystalStyle.apply_theme(self)
	hide()

	_background = ColorRect.new()
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var material_value := ShaderMaterial.new()
	material_value.shader = preload("res://ui/codex/inspection_blur.gdshader")
	_background.material = material_value
	add_child(_background)
	CrystalStyle.ensure_back_buffer_copy(self, 1)

	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.anchor_left = 0.055
	panel.anchor_right = 0.945
	panel.anchor_top = 0.06
	panel.anchor_bottom = 0.94
	CrystalStyle.attach_crystal_slab(panel, {
		"cuts": Vector4(16.0, 6.0, 16.0, 6.0),
		"bevel_width": 5.5,
		"shadow_pad": 18.0,
		"accent": CrystalStyle.MUTED_BRONZE,
		"use_card_depth": false,
		"accent_inlay_width": 0.0,
		"inner_groove_alpha": 0.34,
		"pad_x": 0.0,
		"pad_y": 0.0,
	})
	add_child(panel)
	CrystalModalOrnaments.attach_frame(panel, {"corner_scale": 0.90})
	_motion = CrystalModalMotion.create(self, _background, panel, {"animate_in_headless": true})

	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 0)
	panel.add_child(shell)

	# Carved obsidian top header band
	var header := PanelContainer.new()
	var header_box := CrystalStyle.make_flat_stylebox(
		Color(0.026, 0.030, 0.040, 0.92), CrystalStyle.MUTED_SLATE_LIP, 0, 30, 16, 0)
	header_box.border_width_bottom = 1
	header_box.shadow_size = 0
	header.add_theme_stylebox_override("panel", header_box)
	shell.add_child(header)

	tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 16)
	header.add_child(tabs)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 4)
	tabs.add_child(title_col)
	var eyebrow := CrystalStyle.make_eyebrow("MIND FREAK   //   PSYCHE MATRIX", CrystalStyle.MUTED_BRONZE, 11)
	eyebrow.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	title_col.add_child(eyebrow)
	var title := CrystalStyle.make_etched_label("心智矩阵", 30, CrystalStyle.TEXT_PRIMARY, 800, false, 4)
	title_col.add_child(title)

	_close_button = Button.new()
	_close_button.text = "返回  ·  %s / ESC" % KeyHint.of("inspect_build")
	_close_button.custom_minimum_size = Vector2(210, 44)
	_close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	CrystalStyle.style_button(_close_button, false, CrystalStyle.MUTED_BRONZE, 16)
	_close_button.pressed.connect(close)
	tabs.add_child(_close_button)

	# Body container on honed matte obsidian slab
	var margin := MarginContainer.new()
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 20)
	shell.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	var page_row := HBoxContainer.new()
	page_row.add_theme_constant_override("separation", 10)
	column.add_child(page_row)
	for index in 3:
		var button := Button.new()
		button.text = ["01  当前构筑", "02  赐福图鉴", "03  心象日记"][index]
		button.custom_minimum_size = Vector2(180, 42)
		button.toggle_mode = true
		CrystalStyle.style_tab(button, CrystalStyle.MUTED_BRONZE, 18)
		button.pressed.connect(show_page.bind(index))
		page_row.add_child(button)
		_page_buttons.append(button)

	column.add_child(CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1))

	_save_hint = CrystalStyle.make_etched_label("", 15, CrystalStyle.WARNING_CRIMSON, 700)
	column.add_child(_save_hint)

	_pages = VBoxContainer.new()
	_pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_pages)

	var scroll := ScrollContainer.new()
	_build_scroll = scroll
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_pages.add_child(scroll)

	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 18)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)

	if is_instance_valid(player):
		player.boons.changed.connect(_request_refresh)
		player.stats.changed.connect(_request_refresh)
		player.fragments.changed.connect(_request_refresh)
		player.health.died.connect(_on_death)
		if is_instance_valid(player.weapon) and player.weapon.has_signal("hammers_changed"):
			player.weapon.hammers_changed.connect(_on_hammers_changed)
	MetaProgression.changed.connect(_request_refresh)
	_page_buttons[0].button_pressed = true


func try_open() -> bool:
	if opened or _closing or get_tree().paused or RunState.fixture != null:
		return false
	if not is_instance_valid(player) or player.health.is_dead() or not player.is_physics_processing():
		return false
	if can_open.is_valid() and not can_open.call():
		return false
	opened = true
	_mouse_mode = Input.mouse_mode
	_release_actions()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_close_button.text = "返回  ·  %s / ESC" % KeyHint.of("inspect_build")
	if MetaProgression.codex_save_pending:
		MetaProgression.save()
	refresh()
	show()
	if _motion != null:
		_motion.play_open()
	_close_button.grab_focus()
	return true


func close(immediate := false) -> void:
	if not opened or (_closing and not immediate):
		return
	_closing = true
	if _motion != null:
		_motion.play_close(_finish_close, immediate)
	else:
		_finish_close()


func _finish_close() -> void:
	if not opened:
		return
	opened = false
	_closing = false
	hide()
	_release_actions()
	if not is_instance_valid(player) or not player.health.is_dead():
		if get_tree() != null:
			get_tree().paused = false
		Input.mouse_mode = _mouse_mode


func _on_death(_source: Node = null) -> void:
	close(true)


func _exit_tree() -> void:
	if _motion != null:
		_motion.cancel()
	if opened and (not is_instance_valid(player) or not player.health.is_dead()):
		get_tree().paused = false
		Input.mouse_mode = _mouse_mode


func _release_actions() -> void:
	for action in KeyBindings.actions():
		Input.action_release(action)


func _input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if opened:
		if event.is_action_pressed("inspect_build") or event.is_action_pressed("pause"):
			close()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion:
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("inspect_build") and try_open():
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if opened and (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
		get_viewport().set_input_as_handled()


func _request_refresh() -> void:
	if not _refresh_pending:
		_refresh_pending = true
		refresh.call_deferred()


func _on_hammers_changed(_hammer_ids: Array[String]) -> void:
	_request_refresh()


func snapshot() -> Dictionary:
	var rift_curses: Array[Dictionary] = []
	var rift_blessings: Array[Dictionary] = []
	var rift_defiance := 0
	if player.boons != null and player.boons.rift != null:
		for c in player.boons.rift.active_rift_curses:
			rift_curses.append(c.duplicate(true))
		for b in player.boons.rift.completed_rift_blessings:
			rift_blessings.append(b.duplicate(true))
		rift_defiance = player.boons.rift.extra_defiance_charges
	var active_hammers: Array[String] = player.get_active_hammers() if is_instance_valid(player) else []
	var weapon_id: String = player.equipped_weapon_id if is_instance_valid(player) else WeaponCatalog.DEFAULT_WEAPON_ID
	var data := {
		"slots": [],
		"traits": [],
		"weapon_id": weapon_id,
		"active_hammers": active_hammers,
		"levels": player.boons.export_levels(),
		"shards": player.fragments.shards.duplicate(),
		"rift_curses": rift_curses,
		"rift_blessings": rift_blessings,
		"rift_extra_defiance": rift_defiance,
		"stats": {},
	}
	for slot_index in BoonData.CORE_SLOTS:
		var slot: BoonSlot = player.boons.slots[slot_index] if slot_index < player.boons.slots.size() else null
		data.slots.append(slot.data.id if slot != null and slot.data != null else "")
	for card in player.boons.traits:
		data.traits.append(card.id)
	data.stats = {
		"max_health": player.health.max_health,
		"move_speed": player.jog_speed * player.stats.get_value(Stats.MOVE_SPEED) * player.stasis_multiplier() * player.realm_effects.move_multiplier,
		"crit_chance": player.stats.get_value(Stats.CRIT_CHANCE),
		"dash_charges": player.dash_charges(),
		"dash_capacity": player.dash_max_charges(),
		"dash_recharge": player.stats.get_value(Stats.DASH_RECHARGE),
		"impact": 0.0 if player.fragments.deprivations.has(PsycheFragments.WRATH) else player.melee.blade_data.impact_force,
	}
	return data


func refresh() -> void:
	_refresh_pending = false
	if not opened or not is_instance_valid(player):
		return
	_save_hint.text = "档案尚未保存，将在下次打开时重试：" + MetaProgression.last_error if MetaProgression.codex_save_pending else ""
	_save_hint.visible = MetaProgression.codex_save_pending
	_snapshot = snapshot()
	if _page_index == 1:
		if is_instance_valid(_codex):
			_codex.call("setup", player.boons, MetaProgression.discovered_boons)
		return
	if _page_index == 2:
		if is_instance_valid(_diary):
			_diary.call("setup", MetaProgression.archive_snapshot())
		return

	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()

	_build_hammer_section()
	content.add_child(CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1))

	content.add_child(label("核心动作槽位  //  CORE SLOTS", 15, CrystalStyle.TEXT_SECONDARY))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 14)
	content.add_child(grid)
	for slot_index in BoonData.CORE_SLOTS:
		var slot: BoonSlot = player.boons.slots[slot_index] if slot_index < player.boons.slots.size() else null
		var card: BoonData = slot.data if slot != null else null
		var frame := PanelContainer.new()
		frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if card != null:
			var accent := CrystalStyle.boon_accent(card.sin, card.rarity == BoonData.Rarity.DUAL)
			CrystalStyle.attach_crystal_card(frame, accent, {
				"cuts": Vector4(10.0, 4.0, 10.0, 4.0),
				"bevel_width": 4.5,
				"shadow_pad": 8.0,
				"accent_inlay_width": 3.0,
				"pad_x": 16.0,
				"pad_y": 12.0,
			})
		else:
			frame.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 16, 12, 2))
		grid.add_child(frame)

		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		frame.add_child(box)
		box.add_child(CrystalStyle.make_etched_label(BoonIdentity.SLOT_NAMES[slot_index], 14, CrystalStyle.TEXT_SECONDARY if card != null else CrystalStyle.TEXT_MUTED, 700, true, 1))
		add_card(box, card, false, player.boons)

	var pride_edicts: Array[BoonData] = []
	var sin_traits: Array[BoonData] = []
	for card in player.boons.traits:
		if card.sin == BoonData.Sin.PRIDE:
			pride_edicts.append(card)
		else:
			sin_traits.append(card)

	content.add_child(CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1))
	content.add_child(label("皇冠律令  //  PRIDE EDICTS  ·  %d  （中立 · 不占核心槽）" % pride_edicts.size(), 22, CrystalStyle.PRIDE_RIM))
	if pride_edicts.is_empty():
		content.add_child(label("尚未获得皇冠中立律令", 17, CrystalStyle.TEXT_MUTED))
	else:
		var pride_grid := GridContainer.new()
		pride_grid.columns = 2
		pride_grid.add_theme_constant_override("h_separation", 16)
		pride_grid.add_theme_constant_override("v_separation", 10)
		content.add_child(pride_grid)
		for card in pride_edicts:
			var p_panel := PanelContainer.new()
			p_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			CrystalStyle.attach_crystal_card(p_panel, CrystalStyle.PRIDE_CORE, {
				"cuts": Vector4(8.0, 3.0, 8.0, 3.0),
				"bevel_width": 4.2,
				"shadow_pad": 6.0,
				"accent_inlay_width": 3.0,
				"pad_x": 14.0,
				"pad_y": 10.0,
			})
			pride_grid.add_child(p_panel)
			var p_box := VBoxContainer.new()
			p_box.add_theme_constant_override("separation", 4)
			p_panel.add_child(p_box)
			p_box.add_child(CrystalStyle.make_etched_label("皇冠律令  ·  %s" % BoonIdentity.RARITIES[card.rarity], 13, CrystalStyle.PRIDE_RIM, 700, true, 1))
			add_card(p_box, card, true, player.boons)

	var rift_mgr: RiftManager = player.boons.rift if player.boons != null else null
	var active_curses: Array[Dictionary] = rift_mgr.active_rift_curses if rift_mgr != null else []
	var done_blessings: Array[Dictionary] = rift_mgr.completed_rift_blessings if rift_mgr != null else []
	content.add_child(CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1))
	content.add_child(label("潜意识裂隙  //  SUBCONSCIOUS RIFT  ·  在途 %d / 已蜕变 %d" % [active_curses.size(), done_blessings.size()], 22, CrystalStyle.RIFT_RIM))
	if active_curses.is_empty() and done_blessings.is_empty():
		content.add_child(label("尚未签订潜意识裂隙契约", 17, CrystalStyle.TEXT_MUTED))
	else:
		var rift_grid := GridContainer.new()
		rift_grid.columns = 2
		rift_grid.add_theme_constant_override("h_separation", 16)
		rift_grid.add_theme_constant_override("v_separation", 10)
		content.add_child(rift_grid)
		for entry in active_curses:
			var c_id := String(entry.get("curse_id", ""))
			var b_id := String(entry.get("blessing_id", ""))
			var tier := int(entry.get("tier", RiftManager.TIER_COMMON))
			var rooms := int(entry.get("rooms_left", 0))
			var c_spec := RiftManager.curse_spec(c_id)
			var panel := PanelContainer.new()
			panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var curse_box := CrystalStyle.make_recessed_stylebox(CrystalStyle.WARNING_CRIMSON, 14, 10, 2)
			curse_box.bg_color = Color(0.052, 0.026, 0.032, 0.94)
			panel.add_theme_stylebox_override("panel", curse_box)
			rift_grid.add_child(panel)
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 4)
			panel.add_child(box)
			box.add_child(CrystalStyle.make_etched_label("在途诅咒  ·  剩余 %d 场战斗" % rooms, 12, CrystalStyle.WARNING_CRIMSON.lerp(CrystalStyle.TEXT_PRIMARY, 0.24), 800, true, 1))
			box.add_child(CrystalStyle.make_etched_label("%s %s（%s）" % [String(c_spec.get("icon", "⚡")), String(c_spec.get("name", c_id)), String(c_spec.get("short", ""))], 16, CrystalStyle.TEXT_PRIMARY, 800))
			box.add_child(CrystalStyle.make_etched_label("归零蜕变 → %s（%s）" % [RiftManager.format_blessing_short(b_id, tier), RiftManager.tier_name(tier)], 13, CrystalStyle.RIFT_RIM, 700))
		for entry in done_blessings:
			var b_id := String(entry.get("blessing_id", ""))
			var tier := int(entry.get("tier", RiftManager.TIER_COMMON))
			var b_spec := RiftManager.blessing_spec(b_id)
			var panel := PanelContainer.new()
			panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			CrystalStyle.attach_crystal_card(panel, CrystalStyle.RIFT_CORE, {
				"cuts": Vector4(8.0, 3.0, 8.0, 3.0),
				"bevel_width": 4.2,
				"shadow_pad": 6.0,
				"accent_inlay_width": 2.5,
				"pad_x": 14.0,
				"pad_y": 10.0,
			})
			rift_grid.add_child(panel)
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 4)
			panel.add_child(box)
			var header_txt := "永久裂隙赐福  ·  %s" % RiftManager.tier_name(tier)
			if b_id == "immortal_echo" and rift_mgr != null:
				header_txt += "  ·  剩余免死 %d 次" % rift_mgr.extra_defiance_charges
			box.add_child(CrystalStyle.make_etched_label(header_txt, 12, CrystalStyle.RIFT_RIM, 800, true, 1))
			box.add_child(CrystalStyle.make_etched_label("%s %s" % [String(b_spec.get("icon", "✦")), String(b_spec.get("name", b_id))], 16, CrystalStyle.TEXT_PRIMARY, 800))
			box.add_child(CrystalStyle.make_etched_label(RiftManager.format_blessing_description(b_id, tier), 13, CrystalStyle.TEXT_SECONDARY, 600))

	content.add_child(CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1))
	content.add_child(label("次级特质  ·  %d" % sin_traits.size(), 22, CrystalStyle.TEXT_PRIMARY))
	if sin_traits.is_empty():
		content.add_child(label("尚未获得次级特质", 17, CrystalStyle.TEXT_MUTED))
	else:
		var trait_grid := GridContainer.new()
		trait_grid.columns = 2
		trait_grid.add_theme_constant_override("h_separation", 16)
		trait_grid.add_theme_constant_override("v_separation", 10)
		content.add_child(trait_grid)
		for card in sin_traits:
			var t_panel := PanelContainer.new()
			t_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var t_accent := CrystalStyle.boon_accent(card.sin, card.rarity == BoonData.Rarity.DUAL)
			var t_box_style := CrystalStyle.make_flat_stylebox(
				CrystalStyle.OBSIDIAN_CARD, t_accent.lerp(CrystalStyle.MUTED_SLATE_LIP, 0.45), 1, 14, 10, 2)
			t_box_style.border_width_left = 3
			t_box_style.shadow_size = 3
			t_panel.add_theme_stylebox_override("panel", t_box_style)
			trait_grid.add_child(t_panel)
			var t_box := VBoxContainer.new()
			t_box.add_theme_constant_override("separation", 4)
			t_panel.add_child(t_box)
			add_card(t_box, card, true, player.boons)

	content.add_child(CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1))
	content.add_child(label("心魔碎片  //  FRAGMENTS", 22, CrystalStyle.TEXT_PRIMARY))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	content.add_child(row)
	for i in 4:
		var owned_shard := player.fragments.has_shard(i)
		var shard_card := PanelContainer.new()
		shard_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if owned_shard:
			CrystalStyle.attach_crystal_card(shard_card, CrystalStyle.sin_accent(i), {
				"cuts": Vector4(8.0, 3.0, 8.0, 3.0),
				"bevel_width": 4.0,
				"shadow_pad": 6.0,
				"accent_inlay_width": 2.5,
				"pad_x": 12.0,
				"pad_y": 10.0,
			})
		else:
			shard_card.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 12, 10, 2))
		row.add_child(shard_card)

		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 10)
		shard_card.add_child(item)
		var icon := TextureRect.new()
		icon.texture = BoonIdentity.ICONS[i]
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.custom_minimum_size = Vector2(28, 28)
		icon.modulate = Color.WHITE if owned_shard else Color(0.45, 0.45, 0.48)
		item.add_child(icon)
		var caption := CrystalStyle.make_etched_label(
			["沉睡", "警醒", "锋芒", "温润"][i] + (" · 已收集" if owned_shard else " · 未收集"),
			17, CrystalStyle.sin_rim(i) if owned_shard else CrystalStyle.TEXT_MUTED, 700)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.add_child(caption)

	var s: Dictionary = _snapshot.stats
	content.add_child(CrystalStyle.make_divider(CrystalStyle.DIVIDER_SLATE, 1))
	content.add_child(label("当前属性  //  PARAMETERS", 22, CrystalStyle.TEXT_PRIMARY))
	var stat_panel := PanelContainer.new()
	CrystalStyle.attach_crystal_groove(stat_panel, {
		"cuts": Vector4(8.0, 3.0, 8.0, 3.0),
		"wall_width": 3.2,
		"lip_accent": CrystalStyle.COLD_SLATE_RIM,
		"pad_x": 20.0,
		"pad_y": 14.0,
	})
	content.add_child(stat_panel)
	stat_panel.add_child(CrystalStyle.make_etched_label(
		"生命上限 %.0f     |     基础移速 %.2f m/s     |     暴击率 %.0f%%\n冲刺 %d / %d     |     充能速率 ×%.2f     |     普通刀击退 %.2f" % [s.max_health, s.move_speed, s.crit_chance * 100, s.dash_charges, s.dash_capacity, s.dash_recharge, s.impact],
		18, CrystalStyle.TEXT_PRIMARY, 600, true))


static func label(value: String, font_size: int, color := CrystalStyle.TEXT_PRIMARY) -> Label:
	var result := CrystalStyle.make_etched_label(value, font_size, color, 700 if font_size >= 20 else 500)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return result


static func add_card(parent: Control, card: BoonData, trait_card := false, manager: BoonManager = null) -> void:
	if card == null:
		parent.add_child(CrystalStyle.make_etched_label("空槽 · 未赋能", 20, CrystalStyle.TEXT_MUTED, 600))
		return
	var rim := CrystalStyle.boon_rim(card.sin, card.rarity == BoonData.Rarity.DUAL)
	var lv := manager.get_boon_level(card.id) if manager != null else 1
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	parent.add_child(header)
	var title_lbl := CrystalStyle.make_etched_label(card.name + (" ×1" if trait_card else ""), 22, rim, 800)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_lbl)
	if lv > 1:
		var lv_badge := CrystalStyle.make_etched_label("Lv.%d" % lv, 14, CrystalStyle.POSITIVE_SAGE.lerp(CrystalStyle.TEXT_PRIMARY, 0.35), 800, true, 1)
		lv_badge.add_theme_stylebox_override("normal", CrystalStyle.make_recessed_stylebox(CrystalStyle.POSITIVE_SAGE, 7, 2, 2))
		header.add_child(lv_badge)
	var desc := CrystalStyle.make_etched_label(card.description, 16, CrystalStyle.TEXT_PRIMARY, 500)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(desc)
	var active_mods: Dictionary = manager.scaled_stat_modifiers(card, lv) if manager != null else card.stat_modifiers
	if not active_mods.is_empty():
		var parts: PackedStringArray = []
		for key in active_mods:
			var key_str := String(key)
			if key_str == String(Stats.CLOCK_THEME) or key_str == String(Stats.SKILL_UNLOCKED):
				continue
			var modifier: Dictionary = active_mods[key]
			var names := {"max_health": "生命上限", "move_speed": "移速", "damage": "枪伤", "melee_damage": "刀伤", "fire_rate": "射速", "primary_fire_rate": "主武器射速", "reload_speed": "重组速度", "crit_chance": "暴击率", "dash_recharge": "冲刺充能", "dash_charges": "冲刺上限", "pulse_cooldown_scale": "脉冲冷却", "recoil_scale": "后坐力", "damage_taken": "受到伤害", "melee_speed": "挥刃速度", "melee_range": "刀击距离", "melee_arc": "横扫弧度", "crit_multiplier": "暴击伤害", "magazine_size": "弹匣容量", "clock_progress": "敲钟进度", "clock_window": "完美窗口", "projectile_speed": "弹道速度", "armor": "护甲"}
			parts.append("%s  +%.2f / ×%.2f" % [names.get(key_str, "能力增幅"), modifier.get("add", 0), modifier.get("mul", 1)])
		if not parts.is_empty():
			var mod_color := CrystalStyle.POSITIVE_SAGE.lerp(CrystalStyle.TEXT_PRIMARY, 0.30) if lv > 1 else CrystalStyle.TEXT_SECONDARY
			var mod_lbl := CrystalStyle.make_etched_label(" · ".join(parts), 14, mod_color, 600, true)
			mod_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			parent.add_child(mod_lbl)


func _build_hammer_section() -> void:
	var weapon_id := player.equipped_weapon_id if is_instance_valid(player) else WeaponCatalog.DEFAULT_WEAPON_ID
	var w_spec := WeaponCatalog.get_spec(weapon_id)
	var w_name := w_spec.display_name if w_spec != null else weapon_id
	var equipped_hammers: Array[String] = player.get_active_hammers() if is_instance_valid(player) else []

	var section_title := label(
		"认知重铸锤  //  COGNITIVE HAMMERS  ·  %d / %d  （当前武器：%s）" % [
			equipped_hammers.size(),
			WeaponHammerCatalog.MAX_HAMMERS_PER_RUN,
			w_name,
		],
		20,
		CrystalStyle.MUTED_BRONZE_LIGHT
	)
	content.add_child(section_title)

	var hammer_grid := GridContainer.new()
	hammer_grid.name = "CognitiveHammerGrid"
	hammer_grid.columns = 2
	hammer_grid.add_theme_constant_override("h_separation", 18)
	hammer_grid.add_theme_constant_override("v_separation", 12)
	content.add_child(hammer_grid)

	var hammer_icon: Texture2D = preload("res://assets/ui/boons/hammer.svg")
	for slot_idx in WeaponHammerCatalog.MAX_HAMMERS_PER_RUN:
		var has_mod := slot_idx < equipped_hammers.size()
		var h_spec := WeaponHammerCatalog.get_spec(equipped_hammers[slot_idx]) if has_mod else null
		var frame := PanelContainer.new()
		frame.name = "HammerSlot_%d" % slot_idx
		frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if h_spec != null:
			CrystalStyle.attach_crystal_card(frame, CrystalStyle.MUTED_BRONZE, {
				"cuts": Vector4(10.0, 4.0, 10.0, 4.0),
				"bevel_width": 4.5,
				"shadow_pad": 8.0,
				"accent_inlay_width": 3.0,
				"pad_x": 14.0,
				"pad_y": 10.0,
			})
		else:
			frame.add_theme_stylebox_override("panel", CrystalStyle.make_recessed_stylebox(Color.TRANSPARENT, 14, 10, 2))
		hammer_grid.add_child(frame)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 5)
		frame.add_child(vbox)

		if h_spec != null:
			var top := HBoxContainer.new()
			top.add_theme_constant_override("separation", 8)
			vbox.add_child(top)

			var icon := TextureRect.new()
			icon.texture = hammer_icon
			icon.custom_minimum_size = Vector2(26, 26)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			top.add_child(icon)

			top.add_child(CrystalStyle.make_etched_label(
				"%s  %s" % [h_spec.slot_code, h_spec.display_name],
				17,
				CrystalStyle.TEXT_PRIMARY,
				800
			))

			var spacer := Control.new()
			spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			top.add_child(spacer)

			var badge := PanelContainer.new()
			badge.add_theme_stylebox_override("panel",
				CrystalStyle.make_recessed_stylebox(CrystalStyle.MUTED_BRONZE, 8, 2, 2))
			badge.add_child(CrystalStyle.make_etched_label(h_spec.badge, 12, CrystalStyle.MUTED_BRONZE_LIGHT, 700))
			top.add_child(badge)

			var desc := CrystalStyle.make_etched_label(h_spec.description, 13, CrystalStyle.TEXT_SECONDARY, 500)
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vbox.add_child(desc)

			if not h_spec.exclusive_with.is_empty():
				var partner := WeaponHammerCatalog.get_spec(h_spec.exclusive_with)
				var partner_txt := ("%s %s" % [partner.slot_code, partner.display_name]) if partner != null else h_spec.exclusive_with
				vbox.add_child(CrystalStyle.make_etched_label(
					"互斥锁死 · 已屏蔽「%s」" % partner_txt,
					12,
					CrystalStyle.WARNING_CRIMSON.lerp(CrystalStyle.TEXT_PRIMARY, 0.25),
					700
				))
		else:
			vbox.add_child(CrystalStyle.make_etched_label("重铸槽 %d  //  EMPTY FORGE SOCKET" % (slot_idx + 1), 13, CrystalStyle.TEXT_MUTED, 700, true, 1))
			vbox.add_child(CrystalStyle.make_etched_label("未装配认知重铸锤 · 通过重铸锤门扉或商店（220 尘）获取", 14, CrystalStyle.TEXT_MUTED, 500))


func show_page(index: int) -> void:
	_page_index = clampi(index, 0, 2)
	if _page_index == 1 and not is_instance_valid(_codex):
		_codex = load("res://ui/codex/dual_boon_codex.tscn").instantiate() as Control
		_codex.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_codex.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pages.add_child(_codex)
	if _page_index == 2 and not is_instance_valid(_diary):
		_diary = load("res://ui/codex/lore_diary.tscn").instantiate() as Control
		_diary.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_diary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pages.add_child(_diary)
	_build_scroll.visible = _page_index == 0
	if is_instance_valid(_codex):
		_codex.visible = _page_index == 1
	if is_instance_valid(_diary):
		_diary.visible = _page_index == 2
	for i in _page_buttons.size():
		_page_buttons[i].set_pressed_no_signal(i == _page_index)
	refresh()
	if opened and visible:
		var active_page: Control = _build_scroll if _page_index == 0 else (_codex if _page_index == 1 else _diary)
		CrystalModalMotion.play_tab_reveal(active_page)
