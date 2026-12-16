class_name ClimaxCombatHUD
extends CanvasLayer
## The climax composition root injects the player (and optionally the final boss)
## and owns visibility/lifetime. Styled in Scheme B (Architectural Editorial).

class ScopedPauseMenu extends PauseMenu:
	func _exit_tree() -> void:
		if is_open():
			close()

var player: Player
var boss: Enemy
var settings: GameSettings
var crosshair: Crosshair
var damage_indicator: DirectionalDamageIndicator
var vitals: Vitals
var weapon_panel: EditorialWeaponPanel
var ammo: Label
var combat_root: Control
var hurt_feedback: RealmHurtFeedback
var combat_feedback: CombatFeedbackLayer
var pause_layer: CanvasLayer
var inspector: BuildInspector
var pause_menu: PauseMenu
var mind_dust_badge: MindDustBadge
var resource_wallet: ResourceWalletHUD
var build_rail: HadesBuildRail
var minimap: Minimap
var _top_left_plaque: HBoxContainer
var _boss_header: PanelContainer
var _boss_name: Label
var _boss_hp: Label
var _boss_state: Label
var _boss_bar: RealmBossBar
var ability_tray: AbilityStatusTray
var combat_visible := false
var _finished := false
var _base_sensitivity := 0.0022


func setup(value: Player, boss_target: Enemy = null) -> void:
	player = value
	boss = boss_target


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_PAUSABLE
	CrystalStyle.ensure_back_buffer_copy(self, 0)
	combat_root = Control.new()
	combat_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	combat_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	EditorialStyle.apply_theme(combat_root)
	add_child(combat_root)

	hurt_feedback = RealmHurtFeedback.new()
	hurt_feedback.health = player.health
	combat_root.add_child(hurt_feedback)
	combat_root.move_child(hurt_feedback, 0)

	var enemy_bars := EnemyHealthBars.new()
	combat_root.add_child(enemy_bars)
	enemy_bars.setup(player, player.get_parent())

	_build_top_left_minimap()
	_build_top_left_plaque()
	_build_boss_ruler()
	_build_left_build_rail()

	crosshair = Crosshair.new()
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combat_root.add_child(crosshair)

	damage_indicator = DirectionalDamageIndicator.new()
	damage_indicator.name = "DirectionalDamageIndicator"
	damage_indicator.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	damage_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combat_root.add_child(damage_indicator)
	damage_indicator.setup(player)

	vitals = Vitals.new()
	vitals.size = Vector2(456, 78)
	vitals.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	vitals.offset_left = 28
	vitals.offset_top = -100
	vitals.offset_right = 484
	vitals.offset_bottom = -22
	vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combat_root.add_child(vitals)
	vitals.setup(player)

	BoonHitstop.attach(self, player)

	ability_tray = AbilityStatusTray.create_above_vitals(
		vitals.offset_left, vitals.offset_top, vitals.offset_right, true
	)
	combat_root.add_child(ability_tray)
	ability_tray.setup(player)

	weapon_panel = EditorialWeaponPanel.new()
	weapon_panel.name = "EditorialWeaponPanel"
	weapon_panel.size = Vector2(244, 76)
	weapon_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	weapon_panel.offset_left = -272
	weapon_panel.offset_top = -98
	weapon_panel.offset_right = -28
	weapon_panel.offset_bottom = -22
	combat_root.add_child(weapon_panel)
	weapon_panel.setup(player.weapon)

	resource_wallet = ResourceWalletHUD.new()
	resource_wallet.name = "ResourceWalletHUD"
	resource_wallet.size = Vector2(228, 168)
	resource_wallet.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	resource_wallet.offset_left = -256
	resource_wallet.offset_top = -274
	resource_wallet.offset_right = -28
	resource_wallet.offset_bottom = -106
	combat_root.add_child(resource_wallet)
	resource_wallet.setup_combat(RunDirector)
	mind_dust_badge = resource_wallet.mind_dust_badge

	# Kept hidden for compatibility with callers inspecting `ammo.text`.
	ammo = Label.new()
	ammo.visible = false
	ammo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combat_root.add_child(ammo)

	combat_feedback = CombatFeedbackLayer.new()
	combat_feedback.name = "CombatFeedbackLayer"
	add_child(combat_feedback)
	combat_feedback.setup(player)
	hurt_feedback.combat_feedback = combat_feedback
	player.health.damaged.connect(_on_player_damaged)

	settings = GameSettings.new()
	if DisplayServer.get_name() != "headless":
		settings.load_from(GameSettings.settings_path)
	_base_sensitivity = player.mouse_sensitivity
	settings.changed.connect(_apply_settings)
	_apply_settings()

	# Keep Esc above the print/nova flash, and outside the hidden combat panel.
	pause_layer = CanvasLayer.new()
	pause_layer.layer = 90
	add_child(pause_layer)
	pause_menu = ScopedPauseMenu.new()
	pause_layer.add_child(pause_menu)
	pause_menu.setup(settings, player, null)
	inspector = preload("res://ui/codex/build_inspector.tscn").instantiate() as BuildInspector
	inspector.player = player
	inspector.can_open = func(): return combat_visible and not _finished
	pause_layer.add_child(inspector)
	if is_instance_valid(player.boons):
		player.boons.changed.connect(_refresh_boons)
		_refresh_boons()
	set_combat_visible(false)


func _build_top_left_plaque() -> void:
	_top_left_plaque = HBoxContainer.new()
	_top_left_plaque.name = "TopLeftObjectiveLine"
	_top_left_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_left_plaque.add_theme_constant_override("separation", 8)
	_top_left_plaque.position = Vector2(176, 26)
	combat_root.add_child(_top_left_plaque)

	var caption := CrystalStyle.make_etched_label("心智终局 ·", 15, Color("dfd8c8"), 700, false, 1)
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_top_left_plaque.add_child(caption)

	var goal := CrystalStyle.make_etched_label("破盾 · 破绽暴击", 16, Color("e6d09c"), 800)
	goal.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_top_left_plaque.add_child(goal)


func _build_top_left_minimap() -> void:
	minimap = Minimap.new()
	minimap.name = "Minimap"
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.position = Vector2(24, 22)
	minimap.custom_minimum_size = Vector2(140, 140)
	minimap.size = Vector2(140, 140)
	combat_root.add_child(minimap)
	minimap.setup_room(player.get_parent(), player, boss, 36.0, CrystalStyle.MUTED_BRONZE)


func _build_boss_ruler() -> void:
	_boss_header = PanelContainer.new()
	_boss_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_header.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_boss_header.offset_left = -310
	_boss_header.offset_right = 310
	_boss_header.offset_top = 20
	_boss_header.offset_bottom = 106
	CrystalStyle.attach_crystal_slab(_boss_header, {
		"cuts": Vector4(12.0, 12.0, 6.0, 6.0),
		"bevel_width": 5.0,
		"shadow_pad": 16.0,
		"accent": CrystalStyle.BOSS_BRONZE_CORE,
		"crack_seed": 7.3,
		"inner_groove_alpha": 0.34,
		"pad_left": 18.0,
		"pad_right": 18.0,
		"pad_top": 10.0,
		"pad_bottom": 12.0,
	})
	combat_root.add_child(_boss_header)

	var boss_col := VBoxContainer.new()
	boss_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_col.add_theme_constant_override("separation", 12)
	_boss_header.add_child(boss_col)

	var header_row := HBoxContainer.new()
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 10)
	boss_col.add_child(header_row)

	var accent_tag := ColorRect.new()
	accent_tag.color = CrystalStyle.MUTED_BRONZE
	accent_tag.custom_minimum_size = Vector2(4, 16)
	accent_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	accent_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_child(accent_tag)

	_boss_name = CrystalStyle.make_etched_label("完美替身", 17, CrystalStyle.TEXT_PRIMARY, 800, false, 3)
	_boss_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boss_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(_boss_name)

	_boss_state = CrystalStyle.make_etched_label("", 11, CrystalStyle.TEXT_PRIMARY, 800, false, 1)
	_boss_state.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_boss_state.hide()
	header_row.add_child(_boss_state)

	_boss_hp = CrystalStyle.make_etched_label("", 14, CrystalStyle.TEXT_PRIMARY, 700, true, 1)
	_boss_hp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(_boss_hp)

	var code := CrystalStyle.make_etched_label("FINAL // 05", 11, CrystalStyle.TEXT_SECONDARY, 700, true, 2)
	code.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(code)

	_boss_bar = RealmBossBar.new()
	_boss_bar.name = "BossBar"
	_boss_bar.custom_minimum_size = Vector2(0, 22)
	_boss_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boss_col.add_child(_boss_bar)
	_boss_bar.setup(boss.health if is_instance_valid(boss) else null, CrystalStyle.BOSS_BRONZE_CORE)

	_boss_header.visible = _boss_bar.visible
	_boss_bar.visibility_changed.connect(func() -> void: _boss_header.visible = _boss_bar.visible)
	_update_boss_readout()


func _build_left_build_rail() -> void:
	build_rail = HadesBuildRail.new()
	build_rail.name = "HadesBuildRail"
	build_rail.anchor_left = 0.0
	build_rail.anchor_right = 0.0
	build_rail.anchor_top = 0.5
	build_rail.anchor_bottom = 0.5
	build_rail.offset_left = 18.0
	build_rail.offset_right = 110.0
	build_rail.offset_top = -152.0
	build_rail.offset_bottom = 152.0
	combat_root.add_child(build_rail)
	build_rail.bind_combat(player)


func _refresh_boons() -> void:
	if is_instance_valid(build_rail):
		build_rail.refresh()


func _update_boss_readout() -> void:
	if _boss_hp == null:
		return
	if not is_instance_valid(boss) or boss.health == null or boss.health.is_dead():
		_boss_hp.text = ""
		_boss_state.text = ""
		_boss_state.hide()
		return
	var h := boss.health
	var cur := maxi(0, ceili(h.health))
	var max_h := maxi(1, ceili(h.max_health))
	var pct := clampi(roundi(100.0 * h.health / maxf(h.max_health, 1.0)), 0, 100)
	_boss_hp.text = "%d / %d  ·  %d%%" % [cur, max_h, pct]
	if boss is FlawlessDoppelganger:
		var dop := boss as FlawlessDoppelganger
		match dop.phase:
			FlawlessDoppelganger.Phase.GUARD:
				if _boss_state.text != "护盾":
					_boss_state.text = "护盾"
					_boss_state.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY)
					_boss_state.add_theme_stylebox_override("normal",
						CrystalStyle.make_flat_stylebox(Color("162738"), CrystalStyle.SHIELD_STEEL_CORE, 1, 7, 2))
				_boss_state.show()
			FlawlessDoppelganger.Phase.EXPOSED:
				if _boss_state.text != "破绽":
					_boss_state.text = "破绽"
					_boss_state.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY)
					_boss_state.add_theme_stylebox_override("normal",
						CrystalStyle.make_flat_stylebox(Color("3b181b"), CrystalStyle.HP_CRIMSON_CORE, 1, 7, 2))
				_boss_state.show()
			_:
				_boss_state.text = ""
				_boss_state.hide()


func set_combat_visible(value: bool) -> void:
	var was_visible := combat_root.visible
	combat_visible = value and not _finished
	combat_root.visible = combat_visible and not player.health.is_dead()
	if not combat_root.visible and was_visible and not _finished and not player.health.is_dead() \
			and is_instance_valid(boss) and boss.health.is_dead():
		combat_feedback.finish_with_kill_numbers()
	else:
		combat_feedback.set_enabled(combat_root.visible)
	if not combat_root.visible and is_instance_valid(hurt_feedback):
		hurt_feedback.clear()
	if not combat_root.visible and is_instance_valid(damage_indicator):
		damage_indicator.clear()


func _on_player_damaged(amount: float, _part: Hitbox.BodyPart, source: Node) -> void:
	if not combat_root.visible or not is_instance_valid(damage_indicator):
		return
	if source is Node3D:
		damage_indicator.add_hit(source as Node3D, amount)
	else:
		damage_indicator.add_untargeted_hit(amount)


func _process(_delta: float) -> void:
	if _finished or not is_instance_valid(player):
		return
	combat_root.visible = combat_visible and not player.health.is_dead()
	if not combat_root.visible:
		return
	_update_boss_readout()
	if is_instance_valid(ability_tray):
		ability_tray.chrome_allowed = combat_root.visible
		ability_tray.sync_visibility()
	ammo.text = "%d / %d\n%s" % [player.weapon.ammo, player.weapon.magazine_capacity(), "晶体重组…" if player.weapon.is_reloading() else "黑晶手枪"]
	var half_height := get_viewport().get_visible_rect().size.y * 0.5
	crosshair.gap = 2.0 + half_height * tan(deg_to_rad(player.weapon.spread_degrees())) / tan(deg_to_rad(player.view_camera.fov) * 0.5) if settings.dynamic_gap else crosshair.min_gap
	crosshair.show_lines = not player.is_aiming()
	crosshair.focused = player.is_aiming()
	crosshair.sync_weapon_thermal(player.weapon)
	crosshair.queue_redraw()


func _apply_settings() -> void:
	crosshair.style = settings.crosshair_style
	crosshair.line_length = 5 * settings.crosshair_size
	crosshair.thickness = settings.crosshair_thickness
	crosshair.color = Color(settings.crosshair_color, settings.crosshair_alpha)
	player.set_look_sensitivity(_base_sensitivity * settings.mouse_sensitivity, settings.ads_sensitivity)
	KeyBindings.apply(settings.bindings)
	if is_instance_valid(build_rail):
		build_rail.queue_redraw()
	if is_instance_valid(combat_feedback):
		combat_feedback.reduced_motion = settings.reduced_motion
	if is_instance_valid(vitals):
		vitals.reduced_motion = settings.reduced_motion
	if is_instance_valid(damage_indicator):
		damage_indicator.reduced_motion = settings.reduced_motion
	if is_instance_valid(hurt_feedback):
		hurt_feedback.reduced_motion = settings.reduced_motion
	if is_instance_valid(player):
		player.reduced_motion = settings.reduced_motion
	var bus := AudioServer.get_bus_index(MusicDirector.BUS)
	if bus >= 0:
		AudioServer.set_bus_mute(bus, settings.music_volume <= 0.001)
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(settings.music_volume, 0.001)))


func finish() -> void:
	if is_instance_valid(inspector):
		inspector.close(true)
		inspector.queue_free()
	_finished = true
	set_combat_visible(false)
	if is_instance_valid(hurt_feedback):
		hurt_feedback.clear()
	vitals.set_process(false)
	if is_instance_valid(ability_tray):
		ability_tray.set_process_all(false)
	if is_instance_valid(weapon_panel):
		weapon_panel.set_process(false)
	if is_instance_valid(pause_menu):
		pause_menu.close()
		pause_menu.set_process_input(false)
		pause_menu.set_process_unhandled_input(false)
		pause_menu.queue_free()
	pause_layer.hide()
	set_process(false)
