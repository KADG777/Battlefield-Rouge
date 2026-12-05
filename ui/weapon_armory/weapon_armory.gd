class_name WeaponArmory
extends CanvasLayer
## Hub weapon armory modal (Hades-style unlock, upgrade, and pre-run equip).
## Spends currency exclusively through MetaProgressionStore transaction APIs.

signal closed

var store: MetaProgressionStore
var player: Player
var _wallet: Label
var _equipped_summary: Label
var _notice: Label
var _status_notice := ""
var _cards: Dictionary = {}
var _was_paused := false
var _previous_mouse := Input.MOUSE_MODE_VISIBLE
var _closed := false


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_was_paused = get_tree().paused
	_previous_mouse = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build()


func setup(value: MetaProgressionStore, owner_player: Player = null) -> void:
	if is_instance_valid(store) and store.changed.is_connected(_refresh):
		store.changed.disconnect(_refresh)
	store = value
	player = owner_player
	if is_instance_valid(store) and not store.changed.is_connected(_refresh):
		store.changed.connect(_refresh)
	if is_instance_valid(store) and is_instance_valid(player):
		store.apply_to_player(player)
	_refresh()


func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color("111317")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	EditorialStyle.apply_theme(center)
	add_child(center)

	var panel := VBoxContainer.new()
	panel.custom_minimum_size = Vector2(1320, 0)
	panel.add_theme_constant_override("separation", 16)
	center.add_child(panel)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 20)
	panel.add_child(header_row)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 4)
	header_row.add_child(title_col)

	var eye := EditorialStyle.make_label("THE ARSENAL   //   静滞之门", 13, EditorialStyle.GOLD_BRIGHT, 700, true, 2)
	title_col.add_child(eye)
	var heading := EditorialStyle.make_label("武器军械架", 38, EditorialStyle.PAPER, 800, false, 4)
	title_col.add_child(heading)

	var wallet_box := PanelContainer.new()
	wallet_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wallet_box.add_theme_stylebox_override("panel",
		EditorialStyle.plaque(EditorialStyle.PAPER, EditorialStyle.INK, 2, Vector2(4, 4), Color(EditorialStyle.GOLD, 0.85), 22, 12))
	header_row.add_child(wallet_box)
	_wallet = EditorialStyle.make_label("", 20, EditorialStyle.INK, 800, true, 1)
	wallet_box.add_child(_wallet)

	_equipped_summary = EditorialStyle.make_label("", 15, EditorialStyle.ASH, 600, true, 1)
	panel.add_child(_equipped_summary)
	panel.add_child(EditorialStyle.make_rule(EditorialStyle.INK_TRACK, 2))

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 16)
	panel.add_child(grid)
	for spec in WeaponCatalog.all():
		grid.add_child(_card(spec))
	grid.add_child(_summary_card())


func _card(spec: WeaponCatalog.WeaponSpec) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(428, 250)
	var style := EditorialStyle.plaque(EditorialStyle.PAPER, EditorialStyle.INK, 2, Vector2(5, 5), Color(EditorialStyle.INK, 0.9), 0, 0)
	panel.add_theme_stylebox_override("panel", style)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	panel.add_child(outer)

	var accent_bar := ColorRect.new()
	accent_bar.color = EditorialStyle.PAPER_DIM
	accent_bar.custom_minimum_size.y = 5
	accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(accent_bar)

	var margin := MarginContainer.new()
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	outer.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	margin.add_child(box)

	var head := HBoxContainer.new()
	box.add_child(head)
	var title := EditorialStyle.make_label(spec.display_name, 22, EditorialStyle.INK, 800)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var status_tag := EditorialStyle.make_label("", 14, EditorialStyle.SLATE, 700, true)
	head.add_child(status_tag)

	var summary := EditorialStyle.make_label(spec.summary, 14, Color("2e323b"), 500)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(summary)

	var stats_label := EditorialStyle.make_label("", 13, EditorialStyle.INK_SOFT, 700, true)
	box.add_child(stats_label)

	var affix_label := EditorialStyle.make_label("", 13, EditorialStyle.SLATE, 500)
	affix_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	affix_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(affix_label)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	box.add_child(actions)

	var unlock_button := Button.new()
	unlock_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unlock_button.custom_minimum_size = Vector2(0, 40)
	EditorialStyle.style_button(unlock_button, true, true, 15)
	unlock_button.pressed.connect(_unlock.bind(spec.id))
	actions.add_child(unlock_button)

	var equip_button := Button.new()
	equip_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equip_button.custom_minimum_size = Vector2(0, 40)
	EditorialStyle.style_button(equip_button, false, true, 15)
	equip_button.pressed.connect(_equip.bind(spec.id))
	actions.add_child(equip_button)

	var upgrade_button := Button.new()
	upgrade_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upgrade_button.custom_minimum_size = Vector2(0, 40)
	EditorialStyle.style_button(upgrade_button, true, true, 15)
	upgrade_button.pressed.connect(_upgrade.bind(spec.id))
	actions.add_child(upgrade_button)

	_cards[spec.id] = {
		"title": title,
		"status": status_tag,
		"summary": summary,
		"stats": stats_label,
		"affix": affix_label,
		"unlock_button": unlock_button,
		"equip_button": equip_button,
		"upgrade_button": upgrade_button,
		"bar": accent_bar,
	}
	return panel


func _summary_card() -> PanelContainer:
	var summary_card := PanelContainer.new()
	summary_card.custom_minimum_size = Vector2(428, 250)
	summary_card.add_theme_stylebox_override("panel",
		EditorialStyle.plaque(EditorialStyle.INK_SOFT, EditorialStyle.INK_TRACK, 2, Vector2.ZERO, Color.TRANSPARENT, 22, 18))

	var summary := VBoxContainer.new()
	summary.add_theme_constant_override("separation", 14)
	summary.alignment = BoxContainer.ALIGNMENT_CENTER
	summary_card.add_child(summary)

	var rule_title := EditorialStyle.make_label("出征军械须知", 18, EditorialStyle.GOLD_BRIGHT, 700)
	summary.add_child(rule_title)

	_notice = EditorialStyle.make_label("消耗意志碎屑解锁新武器，消耗现实锚点强化等级（Lv.1~Lv.5）。所选武器在下次出征生效，局内不可切枪。", 15, EditorialStyle.ASH, 500)
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.size_flags_vertical = Control.SIZE_EXPAND_FILL
	summary.add_child(_notice)

	var button := Button.new()
	button.text = "返回静滞之门   /   ESC"
	button.custom_minimum_size = Vector2(0, 48)
	EditorialStyle.style_button(button, true, false, 16)
	button.pressed.connect(close)
	summary.add_child(button)
	return summary_card


func _refresh() -> void:
	if not is_instance_valid(store):
		return
	_wallet.text = "意志碎屑 %d   //   现实锚点 %d" % [store.will_shards, store.reality_anchors]
	var equipped_spec := WeaponCatalog.get_spec(store.equipped_weapon)
	var equipped_name := equipped_spec.display_name if equipped_spec != null else store.equipped_weapon
	var equipped_level := store.get_weapon_level(store.equipped_weapon)
	_equipped_summary.text = "当前出征武器：%s  (Lv.%d / %d)   ·   已解锁 %d / %d   ·   出征后锁定武器（局内不可切枪）" % [
		equipped_name,
		equipped_level,
		WeaponCatalog.MAX_LEVEL,
		store.unlocked_weapons.size(),
		WeaponCatalog.IDS.size(),
	]

	for spec in WeaponCatalog.all():
		var card: Dictionary = _cards[spec.id]
		var unlocked := store.is_weapon_unlocked(spec.id)
		var equipped := unlocked and store.equipped_weapon == spec.id
		var lvl := store.get_weapon_level(spec.id) if unlocked else WeaponCatalog.MIN_LEVEL
		var cur_spec := spec.level_spec(lvl)
		var next_spec := spec.level_spec(lvl + 1) if lvl < WeaponCatalog.MAX_LEVEL else null

		card.title.text = spec.display_name
		card.stats.text = "伤害 ×%.2f  ·  射速 ×%.2f  ·  弹匣 ×%.2f" % [
			cur_spec.damage_mul, cur_spec.fire_rate_mul, cur_spec.magazine_mul
		]

		var unlock_btn := card.unlock_button as Button
		var equip_btn := card.equip_button as Button
		var upgrade_btn := card.upgrade_button as Button

		if not unlocked:
			card.bar.color = EditorialStyle.PAPER_DIM
			card.status.text = "未解锁"
			card.status.add_theme_color_override("font_color", EditorialStyle.SLATE)
			card.affix.text = "Lv.1 词条：%s" % cur_spec.affix
			var blocker := store.unlock_weapon_blocker(spec.id)
			var will_cost := spec.unlock_will_cost
			unlock_btn.visible = true
			unlock_btn.disabled = not blocker.is_empty()
			unlock_btn.text = "解锁 · %d 碎屑" % will_cost if blocker.is_empty() else "%s · %d 碎屑" % [blocker, will_cost]
			unlock_btn.tooltip_text = "消耗 %d 意志碎屑解锁「%s」" % [will_cost, spec.display_name]
			equip_btn.visible = false
			equip_btn.disabled = true
			upgrade_btn.visible = false
			upgrade_btn.disabled = true
		else:
			if equipped:
				card.bar.color = EditorialStyle.GOLD_BRIGHT
				card.status.text = "已装备 · Lv.%d / %d" % [lvl, WeaponCatalog.MAX_LEVEL]
				card.status.add_theme_color_override("font_color", EditorialStyle.GOLD)
			elif lvl >= WeaponCatalog.MAX_LEVEL:
				card.bar.color = EditorialStyle.INK
				card.status.text = "Lv.%d / %d" % [lvl, WeaponCatalog.MAX_LEVEL]
				card.status.add_theme_color_override("font_color", EditorialStyle.INK)
			else:
				card.bar.color = EditorialStyle.SLATE
				card.status.text = "Lv.%d / %d" % [lvl, WeaponCatalog.MAX_LEVEL]
				card.status.add_theme_color_override("font_color", EditorialStyle.SLATE)

			if next_spec != null:
				card.affix.text = "Lv.%d：%s\n下级 Lv.%d：%s" % [lvl, cur_spec.affix, lvl + 1, next_spec.affix]
			else:
				card.affix.text = "Lv.%d 满级：%s" % [lvl, cur_spec.affix]

			unlock_btn.visible = false
			unlock_btn.disabled = true

			equip_btn.visible = true
			var equip_blocker := store.equip_weapon_blocker(spec.id)
			if equipped:
				equip_btn.disabled = true
				equip_btn.text = "当前已装备"
			else:
				equip_btn.disabled = not equip_blocker.is_empty()
				equip_btn.text = "装备此武器" if equip_blocker.is_empty() else equip_blocker

			upgrade_btn.visible = true
			if lvl >= WeaponCatalog.MAX_LEVEL:
				upgrade_btn.disabled = true
				upgrade_btn.text = "已满级"
				upgrade_btn.tooltip_text = "已达最高强化等级"
			else:
				var up_blocker := store.upgrade_weapon_blocker(spec.id)
				var anchor_cost := spec.anchor_cost_for_next_level(lvl)
				upgrade_btn.disabled = not up_blocker.is_empty()
				upgrade_btn.text = "升级 Lv.%d · %d 锚点" % [lvl + 1, anchor_cost] if up_blocker.is_empty() else "%s · %d 锚点" % [up_blocker, anchor_cost]
				upgrade_btn.tooltip_text = "消耗 %d 现实锚点强化至 Lv.%d" % [anchor_cost, lvl + 1]

	if not _status_notice.is_empty():
		_notice.text = _status_notice
	elif store.load_status == "recovered_backup":
		_notice.text = "主存档校验失败，已读取上次有效备份。"
	elif store.load_status == "invalid":
		_notice.text = "存档校验失败；原文件已保留，军械操作已锁定。"


func _unlock(id: String) -> void:
	if not is_instance_valid(store):
		return
	var spec := WeaponCatalog.get_spec(id)
	var label := spec.display_name if spec != null else id
	if store.unlock_weapon(id):
		_status_notice = "已解锁「%s」· 本地存档已保存" % label
	else:
		_status_notice = store.last_error
	_refresh()


func _upgrade(id: String) -> void:
	if not is_instance_valid(store):
		return
	var spec := WeaponCatalog.get_spec(id)
	var label := spec.display_name if spec != null else id
	if store.upgrade_weapon(id):
		if id == store.equipped_weapon and is_instance_valid(player):
			player.equip_weapon(id, store.get_weapon_level(id))
		_status_notice = "已强化「%s」至 Lv.%d · 本地存档已保存" % [label, store.get_weapon_level(id)]
	else:
		_status_notice = store.last_error
	_refresh()


func _equip(id: String) -> void:
	if not is_instance_valid(store):
		return
	var spec := WeaponCatalog.get_spec(id)
	var label := spec.display_name if spec != null else id
	if store.equip_weapon(id):
		if is_instance_valid(player):
			player.equip_weapon(id, store.get_weapon_level(id))
		_status_notice = "已装备「%s」· 枢纽持枪已刷新，下次出征生效" % label
	else:
		_status_notice = store.last_error
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not event.is_echo():
		close()
		get_viewport().set_input_as_handled()


func close() -> void:
	if _closed:
		return
	_closed = true
	if is_instance_valid(store):
		store.save()
	get_tree().paused = _was_paused
	Input.mouse_mode = _previous_mouse
	closed.emit()
	queue_free()


func _exit_tree() -> void:
	if is_instance_valid(store) and store.changed.is_connected(_refresh):
		store.changed.disconnect(_refresh)
	if not _closed and get_tree() != null:
		get_tree().paused = _was_paused
		Input.mouse_mode = _previous_mouse
