class_name RealmHUD
extends CanvasLayer
## Reads the injected stage/player. Architectural Editorial (Scheme B) combat HUD.

const SLOT_SHORT: Array[String] = ["枪", "刃", "步", "脉"]
const PANIC_BANNER_HALF_WIDTH := 178.0
const LETHARGY_BANNER_HALF_WIDTH := 162.0

const RESONANCE_PICKER := preload("res://ui/boon_picker/resonance_picker.tscn")
const RIFT_PICKER := preload("res://ui/boon_picker/rift_picker.tscn")
const HAMMER_PICKER := preload("res://ui/boon_picker/hammer_picker.tscn")

var stage: RealmStage
var settings: GameSettings
var vitals: Vitals
var weapon_panel: EditorialWeaponPanel
var crosshair: Crosshair
var damage_indicator: DamageIndicator
var inspector: BuildInspector
var pause_menu: PauseMenu
var mind_dust_badge: MindDustBadge
var minimap: Minimap
var _objective: Label
var _time_warp: SlumberTimeWarp
var _ammo: Label
var _boons: Label
var _boss_bar: RealmBossBar
var _boss_name: Label
var _boss_header: PanelContainer
var _boss_state: Label
var _boss_hp: Label
var _boss_code: Label
var _monochrome: ColorRect
var _stasis: ColorRect
var _stasis_strength := 0.0
var _panic_overlay: ColorRect
var _panic_strength := 0.0
var _panic_pulse := 0.0
var _panic_banner: PanelContainer
var _panic_title: Label
var _panic_detail: Label
var _panic_bar: ColorRect
var _lethargy_banner: PanelContainer
var _lethargy_title: Label
var _lethargy_detail: Label
var _lethargy_bar: ColorRect
var _base_sensitivity := 0.0022
var _root: Control
var _realm_plaque: HBoxContainer
var _realm_caption: Label
var _boon_strip: PanelContainer
var _slot_badges: Array[Label] = []
var _trait_count_badge: Label
var _tab_badge: Label
var ability_tray: AbilityStatusTray
var _exit_hint: Label
var _exit_hint_style_gate: StyleBoxFlat
var _exit_hint_style_orb: StyleBoxFlat
var _death_backdrop: ColorRect
var _death_panel: PanelContainer
var _death_reason: Label
var _hub_button: Button
var _fall_notice: Label
var _fall_notice_left := 0.0
var _wave_notice: Label
var cinematic_hidden := false
var _wave_notice_left := 0.0
var _rift_curse_bar: VBoxContainer
var _rift_curse_labels: Array[Label] = []
var _rift_transform_banner: PanelContainer
var _rift_transform_label: Label
var _rift_transform_left := 0.0
var _rift_reject_banner: PanelContainer
var _rift_reject_label: Label
var _rift_reject_left := 0.0
var _exit_hint_style_rift: StyleBoxFlat
var _exit_hint_style_rift_reject: StyleBoxFlat
var hurt_feedback: RealmHurtFeedback
var room_clear_feedback: RoomClearFeedback
var combat_feedback: CombatFeedbackLayer


func _ready() -> void:
	layer = 10
	CrystalStyle.ensure_back_buffer_copy(self, 0)
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	EditorialStyle.apply_theme(_root)
	add_child(_root)

	_monochrome = ColorRect.new()
	_monochrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_monochrome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader := Shader.new()
	shader.code = "shader_type canvas_item; uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap; uniform float amount=0.; void fragment(){vec4 c=textureLod(screen_texture,SCREEN_UV,0.);float l=dot(c.rgb,vec3(.299,.587,.114));COLOR=vec4(mix(c.rgb,vec3(l),amount),1.);}"
	var material_value := ShaderMaterial.new()
	material_value.shader = shader
	_monochrome.material = material_value
	_root.add_child(_monochrome)

	if stage.realm == PsycheFragments.SLOTH:
		_stasis = ColorRect.new()
		_stasis.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stasis.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var stasis_material := ShaderMaterial.new()
		stasis_material.shader = preload("res://ui/shaders/sloth_stasis.gdshader")
		_stasis.material = stasis_material
		_stasis.hide()
		_root.add_child(_stasis)

	_panic_overlay = ColorRect.new()
	_panic_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panic_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panic_material := ShaderMaterial.new()
	panic_material.shader = preload("res://ui/shaders/fear_panic.gdshader")
	_panic_overlay.material = panic_material
	_panic_overlay.hide()
	_root.add_child(_panic_overlay)

	hurt_feedback = RealmHurtFeedback.new()
	hurt_feedback.health = stage.player.health
	_root.add_child(hurt_feedback)

	room_clear_feedback = RoomClearFeedback.new()
	room_clear_feedback.name = "RoomClearFeedback"
	_root.add_child(room_clear_feedback)

	var enemy_bars := EnemyHealthBars.new()
	_root.add_child(enemy_bars)
	enemy_bars.setup(stage.player, stage, stage.enemies, EditorialStyle.realm_accent(stage.realm))

	_build_top_left_plaque()
	_build_top_left_minimap()
	_build_boss_ruler()
	_build_top_right_slots()
	_build_bottom_chrome()

	crosshair = Crosshair.new()
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(crosshair)

	damage_indicator = DamageIndicator.new()
	damage_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_indicator.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(damage_indicator)
	damage_indicator.setup(stage.player)

	combat_feedback = CombatFeedbackLayer.new()
	combat_feedback.name = "CombatFeedbackLayer"
	_root.add_child(combat_feedback)
	combat_feedback.setup(stage.player)
	hurt_feedback.combat_feedback = combat_feedback

	stage.player.health.damaged.connect(_damaged)
	BoonHitstop.attach(self, stage.player)

	settings = GameSettings.new()
	if DisplayServer.get_name() != "headless":
		settings.load_from(GameSettings.settings_path)
	_base_sensitivity = stage.player.mouse_sensitivity
	settings.changed.connect(_apply_settings)
	_apply_settings()

	pause_menu = PauseMenu.new()
	_root.add_child(pause_menu)
	pause_menu.setup(settings, stage.player, null)
	pause_menu.configure_exit_button(stage.campaign, "进度已保存至本房间起点")
	pause_menu.return_to_title_requested.connect(stage.request_title)

	inspector = preload("res://ui/codex/build_inspector.tscn").instantiate() as BuildInspector
	inspector.player = stage.player
	_root.add_child(inspector)

	stage.player.boons.changed.connect(_refresh_boons)
	if stage.player.boons.has_signal("rift_changed"):
		stage.player.boons.rift_changed.connect(_refresh_rift_curses)
	if stage.player.boons.has_signal("rift_transformed"):
		stage.player.boons.rift_transformed.connect(_on_rift_transformed)
	# 沉睡共鸣的全屏观感由 UI 层负责：components 只发 activated 信号，
	# 不反向依赖 ui/（ARCHITECTURE.md 的 ui → zone → actors → components）。
	stage.player.fragments.activated.connect(_on_fragment_activated)
	_refresh_boons()
	_build_rift_hud()
	_refresh_rift_curses()
	_build_exit_and_death_feedback()
	_build_panic_banner()
	_build_lethargy_banner()
	_root.move_child(inspector, _root.get_child_count() - 1)
	_root.move_child(pause_menu, _root.get_child_count() - 1)
	stage.wave_spawned.connect(_on_wave_spawned)
	stage.rest_healed.connect(_on_rest_healed)
	stage.resonance_requested.connect(_on_resonance_requested)
	stage.resonance_upgraded.connect(_on_resonance_upgraded)
	stage.resonance_fallback_granted.connect(_on_resonance_fallback)
	if stage.has_signal("shop_item_purchased"):
		stage.shop_item_purchased.connect(_on_shop_item_purchased)
	if stage.has_signal("shop_purchase_failed"):
		stage.shop_purchase_failed.connect(_on_shop_purchase_failed)
	if stage.has_signal("door_rerolled"):
		stage.door_rerolled.connect(_on_door_rerolled)
	if stage.has_signal("shop_rerolled"):
		stage.shop_rerolled.connect(_on_shop_rerolled)
	if stage.has_signal("boon_renounced"):
		stage.boon_renounced.connect(_on_boon_renounced)
	if stage.has_signal("rift_entry_rejected"):
		stage.rift_entry_rejected.connect(_on_rift_entry_rejected)
	if stage.has_signal("rift_picker_requested"):
		stage.rift_picker_requested.connect(_on_rift_picker_requested)
	if stage.has_signal("hammer_requested"):
		stage.hammer_requested.connect(_on_hammer_requested)
	if stage.has_signal("hammer_selected"):
		stage.hammer_selected.connect(_on_hammer_selected)
	if stage.has_signal("hammer_fallback_granted"):
		stage.hammer_fallback_granted.connect(_on_hammer_fallback)
	if stage.has_signal("combat_room_cleared"):
		stage.combat_room_cleared.connect(_on_combat_room_cleared)
	if stage.has_signal("realm_defeated"):
		stage.realm_defeated.connect(_on_realm_defeated)


func _on_combat_room_cleared(_room: RealmStage, payload: Dictionary) -> void:
	if not is_instance_valid(room_clear_feedback):
		return
	var accent: Color = payload.get("accent", CrystalStyle.sin_accent(stage.realm))
	var miniboss := bool(payload.get("is_miniboss", false))
	var tier := int(payload.get("clear_tier", RoomClearFeedback.Tier.MINIBOSS if miniboss else RoomClearFeedback.Tier.COMBAT))
	var pulse_duration := float(payload.get("pulse_duration", -1.0))
	var pulse_hold_ratio := float(payload.get("pulse_hold_ratio", -1.0))
	var pulse_peak := float(payload.get("pulse_peak", -1.0))
	room_clear_feedback.trigger_tier(accent, tier, pulse_duration, pulse_hold_ratio, pulse_peak)


func _on_realm_defeated(_room: RealmStage) -> void:
	if not is_instance_valid(room_clear_feedback):
		return
	var profile := RealmStage.clear_profile(RealmStage.ClearTier.BOSS)
	room_clear_feedback.trigger_tier(
		CrystalStyle.sin_accent(stage.realm),
		RoomClearFeedback.Tier.BOSS,
		float(profile["pulse_duration"]),
		float(profile["pulse_hold_ratio"]),
		float(profile["pulse_peak"])
	)


func _build_top_left_plaque() -> void:
	var accent := CrystalStyle.sin_accent(stage.realm)
	var rim := CrystalStyle.sin_rim(stage.realm)
	_realm_plaque = HBoxContainer.new()
	_realm_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_realm_plaque.add_theme_constant_override("separation", 0)
	_realm_plaque.position = Vector2(28, 24)
	_root.add_child(_realm_plaque)

	var slab_box := PanelContainer.new()
	slab_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	CrystalStyle.attach_crystal_slab(slab_box, {
		"cuts": Vector4(12.0, 4.0, 12.0, 4.0),
		"bevel_width": 5.0,
		"shadow_pad": 14.0,
		"accent": accent,
		"accent_inlay_width": 2.5,
		"crack_seed": 2.3 + float(stage.realm) * 1.4,
		"inner_groove_alpha": 0.34,
		"pad_left": 16.0,
		"pad_right": 18.0,
		"pad_top": 10.0,
		"pad_bottom": 10.0,
	})
	_realm_plaque.add_child(slab_box)

	var info_row := HBoxContainer.new()
	info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_theme_constant_override("separation", 12)
	slab_box.add_child(info_row)

	var idx_label := CrystalStyle.make_etched_label("%02d" % (stage.realm + 1), 22, rim, 800, true)
	idx_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	info_row.add_child(idx_label)

	var vrule := ColorRect.new()
	vrule.color = CrystalStyle.DIVIDER_SLATE
	vrule.custom_minimum_size = Vector2(1, 32)
	vrule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vrule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_child(vrule)

	var text_col := VBoxContainer.new()
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_theme_constant_override("separation", 2)
	info_row.add_child(text_col)

	var realm_caption := "%s  /  %s  ·  %s" % [EditorialStyle.realm_en(stage.realm), RealmStage.TITLES[stage.realm], stage.room_badge_text()]
	_realm_caption = CrystalStyle.make_etched_label(realm_caption, 11, CrystalStyle.TEXT_SECONDARY, 700, true, 1)
	text_col.add_child(_realm_caption)

	_objective = CrystalStyle.make_etched_label("", 17, CrystalStyle.TEXT_PRIMARY, 700)
	text_col.add_child(_objective)


func _build_top_left_minimap() -> void:
	minimap = Minimap.new()
	minimap.name = "Minimap"
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.position = Vector2(28, 102)
	minimap.custom_minimum_size = Vector2(154, 154)
	minimap.size = Vector2(154, 154)
	_root.add_child(minimap)
	minimap.setup_stage(stage, stage.player, Minimap.DEFAULT_STAGE_RANGE_METERS, CrystalStyle.sin_accent(stage.realm))


func _build_boss_ruler() -> void:
	var accent := CrystalStyle.sin_accent(stage.realm)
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
	_root.add_child(_boss_header)

	var boss_col := VBoxContainer.new()
	boss_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_col.add_theme_constant_override("separation", 12)
	_boss_header.add_child(boss_col)

	var header_row := HBoxContainer.new()
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 10)
	boss_col.add_child(header_row)

	var accent_tag := ColorRect.new()
	accent_tag.color = accent
	accent_tag.custom_minimum_size = Vector2(4, 16)
	accent_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	accent_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_child(accent_tag)

	_boss_name = CrystalStyle.make_etched_label(EditorialStyle.BOSS_NAMES[stage.realm], 17, CrystalStyle.TEXT_PRIMARY, 800, false, 3)
	_boss_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boss_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(_boss_name)

	_boss_state = CrystalStyle.make_etched_label("", 11, CrystalStyle.TEXT_PRIMARY, 700, true, 1)
	_boss_state.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_boss_state.hide()
	header_row.add_child(_boss_state)

	_boss_hp = CrystalStyle.make_etched_label("", 14, CrystalStyle.TEXT_PRIMARY, 700, true, 1)
	_boss_hp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(_boss_hp)

	_boss_code = CrystalStyle.make_etched_label("BOSS // %02d" % (stage.realm + 1), 11, CrystalStyle.TEXT_SECONDARY, 700, true, 2)
	_boss_code.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(_boss_code)

	_boss_bar = RealmBossBar.new()
	_boss_bar.name = "BossBar"
	_boss_bar.custom_minimum_size = Vector2(0, 22)
	_boss_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boss_col.add_child(_boss_bar)
	_boss_bar.setup(stage.boss.health if is_instance_valid(stage.boss) else null, accent)

	_sync_boss_header_visibility()
	_update_boss_readout()
	_boss_bar.visibility_changed.connect(_sync_boss_header_visibility)


func _update_boss_readout() -> void:
	if _boss_hp == null:
		return
	if not is_instance_valid(stage.boss) or stage.boss.health == null or stage.boss.health.is_dead():
		_boss_hp.text = ""
		if _boss_state != null:
			_boss_state.hide()
		return
	var h := stage.boss.health
	var cur := maxi(0, ceili(h.health))
	var max_h := maxi(1, ceili(h.max_health))
	var pct := clampi(roundi(100.0 * h.health / maxf(h.max_health, 1.0)), 0, 100)
	if h.shield_points > 0.0:
		_boss_hp.text = "%d / %d (+%d) · %d%%" % [cur, max_h, ceili(h.shield_points), pct]
	else:
		_boss_hp.text = "%d / %d · %d%%" % [cur, max_h, pct]
	if _boss_state != null:
		if stage.boss is FearOculus and (stage.boss as FearOculus).phase == 2:
			if _boss_state.text != "破绽":
				_boss_state.text = "破绽"
				_boss_state.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY)
				_boss_state.add_theme_stylebox_override("normal",
					CrystalStyle.make_flat_stylebox(Color("3b181b"), CrystalStyle.HP_CRIMSON_CORE, 1, 7, 2))
			_boss_state.show()
		elif h.shield_points > 0.0:
			if _boss_state.text != "护盾":
				_boss_state.text = "护盾"
				_boss_state.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY)
				_boss_state.add_theme_stylebox_override("normal",
					CrystalStyle.make_flat_stylebox(Color("162738"), CrystalStyle.SHIELD_STEEL_CORE, 1, 7, 2))
			_boss_state.show()
		elif int(stage.boss.get("boss_phase")) >= 2:
			if _boss_state.text != "二阶段":
				_boss_state.text = "二阶段"
				_boss_state.add_theme_color_override("font_color", CrystalStyle.MUTED_BRONZE_LIGHT)
				_boss_state.add_theme_stylebox_override("normal",
					CrystalStyle.make_flat_stylebox(Color("261e12"), CrystalStyle.BOSS_BRONZE_CORE, 1, 7, 2))
			_boss_state.show()
		else:
			_boss_state.text = ""
			_boss_state.hide()


func _sync_boss_header_visibility() -> void:
	_boss_header.visible = _boss_bar.visible
	_boss_name.visible = _boss_bar.visible


func _build_top_right_slots() -> void:
	_boon_strip = PanelContainer.new()
	_boon_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boon_strip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_boon_strip.offset_left = -268
	_boon_strip.offset_right = -28
	_boon_strip.offset_top = 24
	_boon_strip.offset_bottom = 66
	CrystalStyle.attach_crystal_slab(_boon_strip, {
		"cuts": Vector4(4.0, 10.0, 4.0, 10.0),
		"bevel_width": 4.4,
		"shadow_pad": 12.0,
		"accent": CrystalStyle.MUTED_BRONZE,
		"crack_seed": 5.9,
		"inner_groove_alpha": 0.28,
		"pad_left": 10.0,
		"pad_right": 10.0,
		"pad_top": 7.0,
		"pad_bottom": 7.0,
	})
	_root.add_child(_boon_strip)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 6)
	_boon_strip.add_child(row)

	_slot_badges.clear()
	for i in 4:
		var badge := CrystalStyle.make_etched_label(SLOT_SHORT[i], 12, CrystalStyle.TEXT_MUTED, 700)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.custom_minimum_size = Vector2(28, 26)
		badge.add_theme_stylebox_override("normal",
			CrystalStyle.make_flat_stylebox(CrystalStyle.BED_DARK, CrystalStyle.MUTED_SLATE_LIP, 1, 0, 0, 2))
		row.add_child(badge)
		_slot_badges.append(badge)

	_trait_count_badge = CrystalStyle.make_etched_label("", 12, CrystalStyle.MUTED_BRONZE_LIGHT, 700, true)
	_trait_count_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_trait_count_badge.hide()
	row.add_child(_trait_count_badge)

	_tab_badge = CrystalStyle.make_etched_label(KeyHint.of("inspect_build"), 11, CrystalStyle.TEXT_PRIMARY, 700, true, 1)
	_tab_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tab_badge.add_theme_stylebox_override("normal",
		CrystalStyle.make_flat_stylebox(Color(0.022, 0.026, 0.034, 0.94), CrystalStyle.DIVIDER_SLATE, 1, 8, 3, 2))
	row.add_child(_tab_badge)

	# Kept hidden for compatibility with any caller reading `_boons.text`.
	_boons = Label.new()
	_boons.visible = false
	_boons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_boons)

	mind_dust_badge = MindDustBadge.new()
	mind_dust_badge.name = "MindDustBadge"
	mind_dust_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	mind_dust_badge.offset_left = -208
	mind_dust_badge.offset_right = -28
	mind_dust_badge.offset_top = 74
	mind_dust_badge.offset_bottom = 114
	_root.add_child(mind_dust_badge)
	mind_dust_badge.bind(RunDirector)


func _build_bottom_chrome() -> void:
	vitals = Vitals.new()
	vitals.size = Vector2(384, 98)
	vitals.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	vitals.offset_left = 28
	vitals.offset_top = -124
	vitals.offset_right = 412
	vitals.offset_bottom = -26
	_root.add_child(vitals)
	vitals.setup(stage.player)

	ability_tray = AbilityStatusTray.create_above_vitals(
		vitals.offset_left, vitals.offset_top, vitals.offset_right, true
	)
	_root.add_child(ability_tray)
	ability_tray.setup(stage.player)

	weapon_panel = EditorialWeaponPanel.new()
	weapon_panel.name = "EditorialWeaponPanel"
	weapon_panel.size = Vector2(308, 98)
	weapon_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	weapon_panel.offset_left = -336
	weapon_panel.offset_top = -124
	weapon_panel.offset_right = -28
	weapon_panel.offset_bottom = -26
	_root.add_child(weapon_panel)
	weapon_panel.setup(stage.player.weapon)

	# Kept hidden for compatibility with any caller reading `_ammo.text`.
	_ammo = Label.new()
	_ammo.visible = false
	_ammo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_ammo)


func _build_exit_and_death_feedback() -> void:
	_fall_notice = CrystalStyle.make_etched_label("", 17, CrystalStyle.TEXT_PRIMARY, 700, false, 1)
	_fall_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_fall_notice.offset_left = -260
	_fall_notice.offset_right = 260
	_fall_notice.offset_top = 110
	_fall_notice.offset_bottom = 156
	_fall_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fall_notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var fall_style := CrystalStyle.make_flat_stylebox(CrystalStyle.OBSIDIAN_DEEP, CrystalStyle.HP_CRIMSON_CORE, 1, 16, 8, 2)
	fall_style.border_width_left = 4
	_fall_notice.add_theme_stylebox_override("normal", fall_style)
	_root.add_child(_fall_notice)
	_fall_notice.hide()

	_wave_notice = CrystalStyle.make_etched_label("", 17, CrystalStyle.TEXT_PRIMARY, 700, false, 1)
	_wave_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_wave_notice.offset_left = -220
	_wave_notice.offset_right = 220
	_wave_notice.offset_top = 112
	_wave_notice.offset_bottom = 152
	_wave_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var wave_style := CrystalStyle.make_flat_stylebox(CrystalStyle.OBSIDIAN_DEEP, CrystalStyle.sin_accent(stage.realm), 1, 16, 8, 2)
	wave_style.border_width_left = 4
	_wave_notice.add_theme_stylebox_override("normal", wave_style)
	_root.add_child(_wave_notice)
	_wave_notice.hide()

	_exit_hint_style_gate = CrystalStyle.make_flat_stylebox(CrystalStyle.OBSIDIAN_DEEP, CrystalStyle.MUTED_BRONZE, 1, 18, 10, 2)
	_exit_hint_style_gate.border_width_left = 4

	_exit_hint_style_orb = CrystalStyle.make_flat_stylebox(CrystalStyle.OBSIDIAN_CARD, CrystalStyle.MUTED_BRONZE_LIGHT, 1, 22, 12, 2)
	_exit_hint_style_orb.border_width_top = 3

	_exit_hint = CrystalStyle.make_etched_label("", 20, CrystalStyle.TEXT_PRIMARY, 700, false, 1)
	_exit_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_exit_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_exit_hint.size = Vector2(320, 68)
	_exit_hint.add_theme_stylebox_override("normal", _exit_hint_style_gate)
	_root.add_child(_exit_hint)
	_exit_hint.hide()

	_death_backdrop = ColorRect.new()
	_death_backdrop.color = Color(0.02, 0.025, 0.035, 0.78)
	_death_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_death_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_death_backdrop)
	_death_backdrop.hide()

	_death_panel = PanelContainer.new()
	_death_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_death_panel.offset_left = -270
	_death_panel.offset_right = 270
	_death_panel.offset_top = -150
	_death_panel.offset_bottom = 150
	var death_style := CrystalStyle.make_flat_stylebox(
		CrystalStyle.OBSIDIAN_CARD, CrystalStyle.DIVIDER_SLATE, 2, 36, 32, 3
	)
	death_style.border_width_top = 4
	death_style.border_color = CrystalStyle.HP_CRIMSON_CORE
	_death_panel.add_theme_stylebox_override("panel", death_style)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 24)
	_death_panel.add_child(column)

	_death_reason = CrystalStyle.make_etched_label("", 28, CrystalStyle.TEXT_PRIMARY, 800, false, 2)
	_death_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_death_reason)

	var retry_button := Button.new()
	retry_button.text = "重新挑战  ·  R"
	retry_button.custom_minimum_size = Vector2(280, 54)
	retry_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	CrystalStyle.style_button(retry_button, true, CrystalStyle.HP_CRIMSON_CORE, 20)
	retry_button.pressed.connect(stage.retry)
	column.add_child(retry_button)

	_hub_button = Button.new()
	_hub_button.text = "返回静滞之门"
	_hub_button.custom_minimum_size = Vector2(280, 48)
	_hub_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	CrystalStyle.style_button(_hub_button, false, CrystalStyle.MUTED_BRONZE, 17)
	_hub_button.pressed.connect(stage.request_hub)
	column.add_child(_hub_button)
	MetaProgression.changed.connect(_refresh_hub_exit)

	_root.add_child(_death_panel)
	_death_panel.hide()


func _build_panic_banner() -> void:
	_panic_banner = PanelContainer.new()
	_panic_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panic_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panic_banner.offset_left = -PANIC_BANNER_HALF_WIDTH
	_panic_banner.offset_right = PANIC_BANNER_HALF_WIDTH
	_panic_banner.offset_top = -176
	_panic_banner.offset_bottom = -104
	var panic_accent := CrystalStyle.sin_accent(CrystalStyle.SinKind.FEAR).lerp(Color("b84478"), 0.45)
	CrystalStyle.attach_crystal_slab(_panic_banner, {
		"cuts": Vector4(10.0, 4.0, 10.0, 4.0),
		"bevel_width": 4.6,
		"shadow_pad": 14.0,
		"accent": panic_accent,
		"accent_inlay_width": 2.5,
		"inner_groove_alpha": 0.32,
		"pad_left": 18.0,
		"pad_right": 18.0,
		"pad_top": 10.0,
		"pad_bottom": 10.0,
	})

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 4)
	_panic_banner.add_child(column)

	_panic_title = CrystalStyle.make_etched_label("陷入恐慌  ·  方向反转", 17, Color("e69ec4"), 800, false, 1)
	_panic_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_panic_title)

	_panic_detail = CrystalStyle.make_etched_label("W/S 互换  ·  A/D 互换  ·  0.0 s", 13, CrystalStyle.TEXT_PRIMARY, 700, false, 1)
	_panic_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_panic_detail)

	var bar_track := ColorRect.new()
	bar_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_track.custom_minimum_size = Vector2(0, 4)
	bar_track.color = Color(0.28, 0.06, 0.20, 0.85)
	column.add_child(bar_track)

	_panic_bar = ColorRect.new()
	_panic_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panic_bar.anchor_left = 0.0
	_panic_bar.anchor_top = 0.0
	_panic_bar.anchor_right = 1.0
	_panic_bar.anchor_bottom = 1.0
	_panic_bar.color = Color(1.0, 0.20, 0.62)
	bar_track.add_child(_panic_bar)

	_root.add_child(_panic_banner)
	_panic_banner.hide()


func _build_lethargy_banner() -> void:
	_lethargy_banner = PanelContainer.new()
	_lethargy_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lethargy_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_lethargy_banner.offset_left = -LETHARGY_BANNER_HALF_WIDTH
	_lethargy_banner.offset_right = LETHARGY_BANNER_HALF_WIDTH
	_lethargy_banner.offset_top = 114
	_lethargy_banner.offset_bottom = 176
	var sloth_accent := CrystalStyle.sin_accent(CrystalStyle.SinKind.SLOTH)
	CrystalStyle.attach_crystal_slab(_lethargy_banner, {
		"cuts": Vector4(9.0, 4.0, 9.0, 4.0),
		"bevel_width": 3.8,
		"shadow_pad": 12.0,
		"accent": sloth_accent,
		"accent_inlay_width": 2.0,
		"inner_groove_alpha": 0.28,
		"pad_left": 16.0,
		"pad_right": 16.0,
		"pad_top": 8.0,
		"pad_bottom": 8.0,
	})

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 3)
	_lethargy_banner.add_child(column)

	_lethargy_title = CrystalStyle.make_etched_label("怠惰重枷  ·  移速骤降", 15, Color("f0c478"), 800, false, 1)
	_lethargy_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_lethargy_title)

	_lethargy_detail = CrystalStyle.make_etched_label("按 [Shift] 冲刺挣脱  ·  0.0 s", 12, CrystalStyle.TEXT_PRIMARY, 700, false, 1)
	_lethargy_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_lethargy_detail)

	var bar_track := ColorRect.new()
	bar_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_track.custom_minimum_size = Vector2(0, 3)
	bar_track.color = Color(0.22, 0.14, 0.05, 0.85)
	column.add_child(bar_track)

	_lethargy_bar = ColorRect.new()
	_lethargy_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lethargy_bar.anchor_left = 0.0
	_lethargy_bar.anchor_top = 0.0
	_lethargy_bar.anchor_right = 1.0
	_lethargy_bar.anchor_bottom = 1.0
	_lethargy_bar.color = Color(0.96, 0.64, 0.18)
	bar_track.add_child(_lethargy_bar)

	_root.add_child(_lethargy_banner)
	_lethargy_banner.hide()


func _update_lethargy_feedback(player: Player, selecting: bool) -> void:
	if _lethargy_banner == null:
		return
	var active := not player.health.is_dead() and not selecting and not stage.fallen and player.is_lethargic()
	_lethargy_banner.visible = active
	if active:
		var dash_key := KeyHint.of("dash") if InputMap.has_action("dash") else "Shift"
		_lethargy_detail.text = "按 [%s] 冲刺挣脱  ·  %.1f s" % [dash_key, player.lethargy_remaining()]
		if _lethargy_bar != null and player.realm_effects != null:
			_lethargy_bar.anchor_right = player.realm_effects.lethargy_fraction()


func _update_panic_feedback(delta: float, player: Player, selecting: bool) -> void:
	if _panic_overlay == null or _panic_banner == null:
		return
	var panicked := not player.health.is_dead() and not selecting and not stage.fallen and player.is_controls_inverted()
	var target := 1.0 if panicked else 0.0
	_panic_strength = move_toward(_panic_strength, target, delta * (10.0 if panicked else 5.0))
	if panicked and not get_tree().paused:
		_panic_pulse += delta
	_panic_overlay.visible = _panic_strength > 0.001
	var panic_mat := _panic_overlay.material as ShaderMaterial
	if panic_mat != null:
		panic_mat.set_shader_parameter("amount", _panic_strength)
		panic_mat.set_shader_parameter("pulse_time", _panic_pulse)
	_panic_banner.visible = panicked
	if panicked:
		var fwd := KeyHint.of("move_forward") if InputMap.has_action("move_forward") else "W"
		var back := KeyHint.of("move_back") if InputMap.has_action("move_back") else "S"
		var left := KeyHint.of("move_left") if InputMap.has_action("move_left") else "A"
		var right := KeyHint.of("move_right") if InputMap.has_action("move_right") else "D"
		_panic_detail.text = "%s/%s 互换  ·  %s/%s 互换  ·  %.1f s" % [fwd, back, left, right, player.panic_remaining()]
		if _panic_bar != null and player.realm_effects != null:
			_panic_bar.anchor_right = player.realm_effects.panic_fraction()
		var jitter := sin(_panic_pulse * 42.0) * 1.6
		_panic_banner.offset_left = -PANIC_BANNER_HALF_WIDTH + jitter
		_panic_banner.offset_right = PANIC_BANNER_HALF_WIDTH + jitter
	else:
		_panic_banner.offset_left = -PANIC_BANNER_HALF_WIDTH
		_panic_banner.offset_right = PANIC_BANNER_HALF_WIDTH


func set_cinematic_hidden(hidden: bool) -> void:
	cinematic_hidden = hidden
	visible = not hidden
	if is_instance_valid(_root):
		_root.visible = not hidden
	if hidden:
		if is_instance_valid(pause_menu) and pause_menu.is_open():
			pause_menu.close()
		if is_instance_valid(inspector) and inspector.opened:
			inspector.close()
		if is_instance_valid(_death_backdrop):
			_death_backdrop.hide()
		if is_instance_valid(_death_panel):
			_death_panel.hide()


func _refresh_hub_exit() -> void:
	if not stage.fallen:
		return
	var affordable := MetaProgression.has_affordable_upgrade()
	_hub_button.text = "返回静滞之门 · 可锻造" if affordable else "返回静滞之门"


func _update_exit_and_death_feedback() -> void:
	# Death routes directly through the third-person crystal shatter into StasisHub.
	_death_backdrop.visible = false
	_death_panel.visible = false
	if stage.fallen:
		var abyss: bool = stage.player.health.last_damage_context.get("tag", &"") == &"abyss"
		_death_reason.text = "心智破碎\n%s" % ("坠入深渊" if abyss else "回归静滞之门")

	var orb := stage.talent_orb
	var orb_pending: bool = is_instance_valid(orb) and stage.orb_pending()
	var rift_near: bool = stage.has_method("can_interact_rift_portal") and bool(stage.call("can_interact_rift_portal"))
	var selecting: bool = is_instance_valid(stage.selection) or is_instance_valid(stage.resonance_selection) or is_instance_valid(stage.hammer_selection) or is_instance_valid(stage.rift_selection) or (is_instance_valid(inspector) and inspector.opened)
	var trapped: bool = stage.player.current_trapped
	_exit_hint.visible = (orb_pending or rift_near or stage.exit_ready or trapped) and not stage.fallen and not stage.transitioning and not selecting
	if not _exit_hint.visible:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	if trapped:
		_exit_hint.size = Vector2(320, 58)
		_exit_hint.position = Vector2(viewport_size.x * 0.5 - 160.0, viewport_size.y * 0.72)
		_exit_hint.add_theme_stylebox_override("normal", _exit_hint_style_gate)
		_exit_hint.add_theme_font_size_override("font_size", 20)
		_exit_hint.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY)
		_exit_hint.text = "[ %s ]  冲刺脱离漩涡" % KeyHint.of("dash")
		return
	if rift_near and is_instance_valid(stage.rift_portal):
		var portal: RiftPortal = stage.rift_portal
		var can_enter := portal.can_enter(stage.player)
		_exit_hint.size = Vector2(540, 84)
		_exit_hint.position = Vector2(viewport_size.x * 0.5 - 270.0, viewport_size.y * 0.72)
		_exit_hint.add_theme_stylebox_override("normal", _exit_hint_style_rift if can_enter else _exit_hint_style_rift_reject)
		_exit_hint.add_theme_font_size_override("font_size", 20)
		_exit_hint.add_theme_color_override("font_color", Color("f2e6ff") if can_enter else Color("ffd6de"))
		_exit_hint.text = portal.prompt_text_for(stage.player)
		return
	if stage.shop_room:
		var pedestal: ShopPedestal = stage.nearest_shop_pedestal() if stage.has_method("nearest_shop_pedestal") else null
		if pedestal != null:
			var dust := RunDirector.mind_dust
			var affordable := dust >= pedestal.price
			_exit_hint.size = Vector2(540, 96)
			_exit_hint.position = Vector2(viewport_size.x * 0.5 - 270.0, viewport_size.y * 0.72)
			_exit_hint.add_theme_stylebox_override("normal", _exit_hint_style_orb if affordable else _exit_hint_style_gate)
			_exit_hint.add_theme_font_size_override("font_size", 21)
			_exit_hint.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY if affordable else Color("d9787c"))
			if affordable:
				var reroll_suffix := "  ·  [ R ] 重抽货架(余%d)" % stage.rerolls_remaining if stage.can_reroll_shop() else ""
				_exit_hint.text = "[ %s ]  购买 · %s  (◆ %d 思绪尘)%s\n%s" % [KeyHint.of("interact"), pedestal.title, pedestal.price, reroll_suffix, pedestal.summary]
			else:
				var reroll_suffix := "  ·  [ R ] 重抽货架(余%d)" % stage.rerolls_remaining if stage.can_reroll_shop() else ""
				_exit_hint.text = "思绪尘不足  ·  %s  (需 %d / 当前 %d 尘)%s\n%s" % [pedestal.title, pedestal.price, dust, reroll_suffix, pedestal.summary]
			return
		var shop_door: Dictionary = stage.nearest_exit_door_info() if stage.has_method("nearest_exit_door_info") else {}
		var shop_door_pos: Vector3 = shop_door.get("position", stage.gate.global_position)
		if stage.player.global_position.distance_to(shop_door_pos) > 5.0:
			_exit_hint.hide()
			return
	if stage.rest_altar_pending():
		if stage.can_interact_rest():
			var max_health := roundi(stage.player.health.max_health)
			var current := roundi(stage.player.health.health)
			var expected_gain := stage.rest_heal_amount()
			var gain := roundi(expected_gain)
			var target := mini(max_health, roundi(stage.player.health.health + expected_gain))
			_exit_hint.size = Vector2(540, 92)
			_exit_hint.position = Vector2(viewport_size.x * 0.5 - 270.0, viewport_size.y * 0.72)
			_exit_hint.add_theme_stylebox_override("normal", _exit_hint_style_orb)
			_exit_hint.add_theme_font_size_override("font_size", 22)
			_exit_hint.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY)
			if gain > 0:
				_exit_hint.text = "[ %s ]  恢复 50%% 最大生命（+%d HP · %d → %d）" % [KeyHint.of("interact"), gain, current, target]
			elif current < max_health:
				_exit_hint.text = "[ %s ]  静息片刻  (+0 HP)" % KeyHint.of("interact")
			else:
				_exit_hint.text = "[ %s ]  静息片刻  (生命已满)" % KeyHint.of("interact")
			return
		# Keep the sanctuary vista unobstructed until the player either rests or approaches the boss gate.
		if stage.player.global_position.distance_to(stage.gate.global_position) > 5.0:
			_exit_hint.hide()
			return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var door_info: Dictionary = stage.nearest_exit_door_info() if stage.has_method("nearest_exit_door_info") else {}
	var door_pos: Vector3 = door_info.get("position", stage.gate.global_position)
	var focus: Vector3 = orb.global_position + Vector3.UP * 1.85 if orb_pending else door_pos + Vector3.UP * 2.0
	var target := focus
	if orb_pending:
		_exit_hint.size = Vector2(460, 92)
		_exit_hint.position = Vector2(viewport_size.x * 0.5 - 230.0, viewport_size.y * 0.72)
		_exit_hint.add_theme_stylebox_override("normal", _exit_hint_style_orb)
		_exit_hint.add_theme_font_size_override("font_size", 24)
		_exit_hint.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY)
		var orb_distance := stage.player.global_position.distance_to(orb.global_position)
		if stage.awaiting_entry_boon:
			if orb_distance <= TalentOrb.INTERACT_RANGE:
				_exit_hint.text = "[ %s ]  领取初始心智天赋" % KeyHint.of("interact")
			else:
				_exit_hint.text = "初始心智天赋  ·  前方 %.0f 米\n上前交互并开启战斗" % orb_distance
			return
		var orb_name := "心智天赋"
		var orb_action := "取回心智天赋"
		match stage.room_reward:
			DoorRewardMarker.Reward.RESONANCE:
				orb_name = "心智共振"
				orb_action = "开启心智共振"
			DoorRewardMarker.Reward.VITALITY:
				orb_name = "意志扩容"
				orb_action = "汲取意志扩容 (+25 生命)"
			DoorRewardMarker.Reward.MIND_DUST:
				orb_name = "思绪尘"
				orb_action = "收取思绪尘 (+100)"
			DoorRewardMarker.Reward.PRIDE:
				orb_name = "皇冠律令"
				orb_action = "领取皇冠律令"
			DoorRewardMarker.Reward.RIFT:
				orb_name = "潜意识裂隙"
				orb_action = "触碰潜意识裂隙"
			DoorRewardMarker.Reward.HAMMER:
				orb_name = "认知重铸锤"
				orb_action = "领取认知重铸锤"
		if orb_distance <= TalentOrb.INTERACT_RANGE:
			_exit_hint.text = "[ %s ]  %s" % [KeyHint.of("interact"), orb_action]
		else:
			_exit_hint.text = "%s  ·  前方 %.0f 米\n朝标记方向前进" % [orb_name, orb_distance]
		return

	var location := camera.unproject_position(target)
	if camera.is_position_behind(target):
		var side := 1.0 if camera.global_basis.x.dot(target - camera.global_position) >= 0 else -1.0
		location = Vector2(viewport_size.x * 0.5 + side * (viewport_size.x * 0.5 - 160), viewport_size.y * 0.5)
	_exit_hint.size = Vector2(340, 66)
	_exit_hint.add_theme_stylebox_override("normal", _exit_hint_style_gate)
	_exit_hint.add_theme_font_size_override("font_size", 20)
	_exit_hint.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY)
	_exit_hint.position = Vector2(clampf(location.x - 170, 24, viewport_size.x - 364), clampf(location.y - 72, 96, viewport_size.y - 180))
	var distance := stage.player.global_position.distance_to(door_pos)
	var default_name := "首领门扉" if stage.rest_room else "下一关门扉"
	var gate_name := str(door_info.get("title", default_name))
	if gate_name.is_empty():
		gate_name = default_name
	var door_idx := int(door_info.get("index", -1))
	var can_reroute: bool = door_idx >= 0 and stage.has_method("can_reroll_exit_door") and stage.can_reroll_exit_door(door_idx)
	var action_line := ""
	if distance <= RealmStage.EXIT_INTERACT_RANGE:
		if can_reroute:
			action_line = "[ %s ] 进入   ·   [ R ] 改道重掷 (余 %d 枚)" % [KeyHint.of("interact"), stage.door_rerolls_remaining]
		else:
			action_line = "[ %s ] 进入" % KeyHint.of("interact")
	elif can_reroute:
		action_line = "靠近按 %s 进入  ·  按 R 改道 (余 %d)" % [KeyHint.of("interact"), stage.door_rerolls_remaining]
	else:
		action_line = "朝标记方向前进"
	var box_w := 430.0 if can_reroute else 340.0
	_exit_hint.size = Vector2(box_w, 68)
	_exit_hint.position = Vector2(clampf(location.x - box_w * 0.5, 24, viewport_size.x - box_w - 24), clampf(location.y - 72, 96, viewport_size.y - 180))
	_exit_hint.text = "%s  ·  %.0f 米\n%s" % [gate_name, distance, action_line]


func _label(text_value: String, font_size: int) -> Label:
	var label := CrystalStyle.make_etched_label(text_value, font_size, CrystalStyle.TEXT_PRIMARY, 600)
	_root.add_child(label)
	return label


func _physics_process(delta: float) -> void:
	if not is_instance_valid(stage) or get_tree().paused:
		return
	if _wave_notice_left > 0.0:
		_wave_notice_left = maxf(0.0, _wave_notice_left - delta)


func _process(delta: float) -> void:
	if not is_instance_valid(stage) or not is_instance_valid(stage.player):
		return
	var player := stage.player
	var selecting := is_instance_valid(stage.selection) or is_instance_valid(stage.resonance_selection) or is_instance_valid(stage.hammer_selection) or is_instance_valid(stage.rift_selection)
	var show_chrome := not selecting and not stage.fallen
	if is_instance_valid(combat_feedback):
		combat_feedback.set_low_hp_suppressed(not show_chrome or stage.transitioning)
	if stage.fallen or stage.transitioning:
		if is_instance_valid(combat_feedback):
			combat_feedback.clear_low_hp()
		if is_instance_valid(hurt_feedback):
			hurt_feedback.clear()
	_realm_plaque.visible = show_chrome
	if is_instance_valid(minimap):
		minimap.visible = show_chrome
		minimap.position.y = maxf(102.0, _realm_plaque.position.y + _realm_plaque.size.y + 10.0)
	_boon_strip.visible = show_chrome
	mind_dust_badge.visible = show_chrome
	vitals.visible = show_chrome
	weapon_panel.visible = show_chrome
	if is_instance_valid(ability_tray):
		ability_tray.chrome_allowed = show_chrome
		ability_tray.sync_visibility()
	if is_instance_valid(_rift_curse_bar):
		_rift_curse_bar.visible = show_chrome and not _rift_curse_labels.is_empty()
		var top_y := 112.0 if is_instance_valid(_boss_bar) and _boss_bar.visible else 24.0
		_rift_curse_bar.offset_top = top_y
		_rift_curse_bar.offset_bottom = top_y + 120.0

	_fall_notice_left = maxf(0.0, _fall_notice_left - delta)
	_fall_notice.visible = _fall_notice_left > 0 and not stage.fallen and not selecting
	_wave_notice.visible = _wave_notice_left > 0 and not stage.fallen and not selecting
	_rift_transform_left = maxf(0.0, _rift_transform_left - delta)
	if is_instance_valid(_rift_transform_banner):
		_rift_transform_banner.visible = _rift_transform_left > 0.0 and not stage.fallen and not selecting
	_rift_reject_left = maxf(0.0, _rift_reject_left - delta)
	if is_instance_valid(_rift_reject_banner):
		_rift_reject_banner.visible = _rift_reject_left > 0.0 and not stage.fallen and not selecting
	_update_exit_and_death_feedback()

	_objective.text = stage.objective_text()
	if not stage.boss_room and stage.total_waves() > 1 and not stage.fallen \
		and not stage.transitioning and not stage.exit_ready and not stage.cleared \
		and not stage.awaiting_deep_kiln() and not stage.awaiting_yard_advance() \
		and not stage.awaiting_court_advance() and not stage.awaiting_crossing_advance() \
		and not stage.awaiting_entry_boon:
		_objective.text = "第 %d/%d 波 · 剩余 %d" % [stage.current_wave(), stage.total_waves(), stage.remaining_encounter_enemies()]
	_update_boss_readout()
	# Live caption: a boss kill grants the deprivation that removes the rest
	# room from every later floor, and the badge must follow in the same frame.
	if _realm_caption != null:
		_realm_caption.text = "%s  /  %s  ·  %s" % [EditorialStyle.realm_en(stage.realm), RealmStage.TITLES[stage.realm], stage.room_badge_text()]
	_ammo.text = "%d / %d\n%s" % [player.weapon.ammo, player.weapon.magazine_capacity(), "晶体重组…" if player.weapon.is_reloading() else "黑晶手枪"]

	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var half_height := get_viewport().get_visible_rect().size.y * 0.5
		crosshair.gap = 2.0 + half_height * tan(deg_to_rad(player.weapon.spread_degrees())) / tan(deg_to_rad(camera.fov) * 0.5) if settings.dynamic_gap else crosshair.min_gap
	crosshair.visible = not player.health.is_dead() and not selecting
	crosshair.show_lines = not player.is_aiming()
	crosshair.focused = player.is_aiming()
	crosshair.sync_weapon_thermal(player.weapon)
	crosshair.queue_redraw()

	damage_indicator.visible = player.realm_effects.warnings_enabled
	_monochrome.visible = player.realm_effects.monochrome > 0
	(_monochrome.material as ShaderMaterial).set_shader_parameter("amount", player.realm_effects.monochrome)
	if _stasis != null:
		var stasis_ratio := (1.0 - player.stasis_multiplier()) / 0.25
		var lethargy_ratio := 0.72 if player.is_lethargic() else 0.0
		var strength := 0.0 if player.health.is_dead() else maxf(stasis_ratio, lethargy_ratio)
		_stasis_strength = move_toward(_stasis_strength, strength, delta * 7.0)
		_stasis.visible = _stasis_strength > 0.0
		(_stasis.material as ShaderMaterial).set_shader_parameter("amount", _stasis_strength)
	_update_panic_feedback(delta, player, selecting)
	_update_lethargy_feedback(player, selecting)
	if "unbuffered" in player.health and player.health.get("unbuffered"):
		vitals.delayed_health = player.health.health
		vitals._trail.reset(player.health.health)


func _damaged(amount: float, _part: Hitbox.BodyPart, source: Node) -> void:
	if stage.player.health.last_damage_context.get("environmental_penalty", false):
		_fall_notice.text = "坠落 -%d 生命  ·  已返回安全平台" % int(amount)
		_fall_notice_left = 2.5
	if source is Node3D and stage.player.realm_effects.warnings_enabled:
		damage_indicator.add_hit(source, amount)


func _on_wave_spawned(_stage: RealmStage, wave_index: int, total_waves: int) -> void:
	if wave_index <= 1:
		return
	_wave_notice.text = "增援抵达 · 第 %d/%d 波" % [wave_index, total_waves]
	_wave_notice_left = 2.2


func _on_rest_healed(_stage: RealmStage, amount: float) -> void:
	if amount >= 0.5:
		_wave_notice.text = "恢复 50%% 最大生命（+%d HP）" % roundi(amount)
	else:
		_wave_notice.text = "心绪已平复  ·  生命已满"
	_wave_notice_left = 2.6


func _on_resonance_requested(target_stage: RealmStage, offers: Array[BoonData], title: String) -> void:
	if target_stage != stage or offers.is_empty():
		return
	var picker := RESONANCE_PICKER.instantiate() as ResonancePicker
	target_stage.add_child(picker)
	var delta := int(target_stage.get("pending_resonance_delta")) if "pending_resonance_delta" in target_stage else 1
	picker.setup(offers, target_stage.player.boons, title, maxi(delta, 1), target_stage.rerolls_remaining)
	target_stage.attach_resonance_picker(picker)


func _on_rift_picker_requested(target_stage: RealmStage, offers: Array[Dictionary], rerolls: int, title: String) -> void:
	if target_stage != stage or offers.is_empty():
		return
	var picker := RIFT_PICKER.instantiate() as RiftPicker
	picker.name = "RiftPicker"
	target_stage.add_child(picker)
	picker.setup(offers, rerolls, title)
	target_stage.attach_rift_picker(picker)


func _on_hammer_requested(
	target_stage: RealmStage,
	offers: Array[WeaponHammerCatalog.HammerSpec],
	weapon_id: String,
	equipped_hammers: Array[String],
	title: String
) -> void:
	if target_stage != stage or offers.is_empty():
		return
	var picker := HAMMER_PICKER.instantiate() as HammerPicker
	picker.name = "HammerPicker"
	target_stage.add_child(picker)
	picker.setup(offers, weapon_id, equipped_hammers, title)
	target_stage.attach_hammer_picker(picker)


func _on_hammer_selected(_stage: RealmStage, hammer_id: String) -> void:
	var spec := WeaponHammerCatalog.get_spec(hammer_id)
	if spec != null:
		_wave_notice.text = "认知重铸完成  ·  %s %s（%s）" % [spec.slot_code, spec.display_name, spec.badge]
	else:
		_wave_notice.text = "认知重铸完成"
	_wave_notice_left = 3.2


func _on_hammer_fallback(_stage: RealmStage, _amount: int, message: String) -> void:
	_wave_notice.text = message
	_wave_notice_left = 3.4


func _on_shop_item_purchased(_stage: RealmStage, _slot_index: int, item_kind: int, price: int, payload: Dictionary) -> void:
	var title := str(payload.get("title", "补给"))
	match item_kind:
		ShopPedestal.ItemKind.HEAL:
			var healed := roundi(float(payload.get("healed", 0.0)))
			_wave_notice.text = "已购入 · %s  +%d 生命  (-%d 思绪尘)" % [title, healed, price]
		ShopPedestal.ItemKind.VITALITY:
			var add_hp := roundi(float(payload.get("max_health_add", 25.0)))
			_wave_notice.text = "已购入 · %s  上限 +%d  (-%d 思绪尘)" % [title, add_hp, price]
		ShopPedestal.ItemKind.REROLL:
			var left := int(payload.get("rerolls_remaining", stage.rerolls_remaining))
			_wave_notice.text = "已购入 · %s  剩余重抽 %d 次  (-%d 思绪尘)" % [title, left, price]
		_:
			_wave_notice.text = "已购入 · %s  (-%d 思绪尘)" % [title, price]
	_wave_notice_left = 2.8


func _on_shop_purchase_failed(_stage: RealmStage, _slot_index: int, title: String, price: int, current_dust: int) -> void:
	_wave_notice.text = "思绪尘不足 · %s 需要 %d 尘（当前 %d 尘）" % [title, price, current_dust]
	_wave_notice_left = 2.6


func _on_door_rerolled(_stage: RealmStage, _door_index: int, new_door: Dictionary) -> void:
	var reward_val := int(new_door.get("reward_type", -1))
	var reward_name := DoorRewardMarker.title_for(reward_val) if reward_val >= 0 else "下一关门扉"
	_wave_notice.text = "改道权柄  ·  门扉重塑为「%s」（余 %d 枚）" % [reward_name, stage.door_rerolls_remaining]
	_wave_notice_left = 3.0


func _on_shop_rerolled(_stage: RealmStage, _count: int) -> void:
	_wave_notice.text = "重构决意  ·  商店货架已重抽（余 %d 枚）" % stage.rerolls_remaining
	_wave_notice_left = 2.6


func _on_boon_renounced(_stage: RealmStage, reward: Dictionary) -> void:
	_wave_notice.text = "断舍离  ·  永久 +%d 最大生命 / +%d 思绪尘" % [int(reward.get("max_health_add", 0)), int(reward.get("mind_dust", 0))]
	_wave_notice_left = 3.2


func _on_resonance_upgraded(_stage: RealmStage, card: BoonData, from_lv: int, to_lv: int) -> void:
	_wave_notice.text = "心智共振  ·  %s  Lv.%d → Lv.%d" % [card.name, from_lv, to_lv]
	_wave_notice_left = 3.0


func _on_resonance_fallback(_stage: RealmStage, _reward_kind: StringName, _amount: int, message: String) -> void:
	_wave_notice.text = message
	_wave_notice_left = 3.4


func _apply_settings() -> void:
	crosshair.style = settings.crosshair_style
	crosshair.line_length = 5 * settings.crosshair_size
	crosshair.thickness = settings.crosshair_thickness
	crosshair.color = Color(settings.crosshair_color, settings.crosshair_alpha)
	stage.player.set_look_sensitivity(_base_sensitivity * settings.mouse_sensitivity, settings.ads_sensitivity)
	KeyBindings.apply(settings.bindings)
	if _tab_badge != null:
		_tab_badge.text = KeyHint.of("inspect_build")
	if is_instance_valid(combat_feedback):
		combat_feedback.reduced_motion = settings.reduced_motion
	if is_instance_valid(vitals):
		vitals.reduced_motion = settings.reduced_motion


## 沉睡共鸣（Q）的"子弹时间"观感。components 只发信号，屏幕效果归 UI 层。
func _on_fragment_activated(realm: int) -> void:
	if realm != PsycheFragments.SLOTH:
		return
	if not is_instance_valid(_time_warp):
		_time_warp = SlumberTimeWarp.new()
		_time_warp.name = "SlumberTimeWarp"
		add_child(_time_warp)
	_time_warp.play(3.0)


func _refresh_boons() -> void:
	var names: PackedStringArray = []
	for card in stage.player.boons.all_equipped():
		var lv := stage.player.boons.get_boon_level(card.id)
		names.append("%s Lv.%d" % [card.name, lv] if lv > 1 else card.name)
	_boons.text = "%s 心智矩阵\n%s" % [KeyHint.of("inspect_build"), "\n".join(names)]

	for i in mini(_slot_badges.size(), BoonData.CORE_SLOTS.size()):
		var badge := _slot_badges[i]
		var slot_index := BoonData.CORE_SLOTS[i]
		var card: BoonData = stage.player.boons.slots[slot_index].data if slot_index < stage.player.boons.slots.size() else null
		if card != null:
			var lv := stage.player.boons.get_boon_level(card.id)
			badge.text = "%s%d" % [SLOT_SHORT[i], lv] if lv > 1 else SLOT_SHORT[i]
			var accent := CrystalStyle.MUTED_BRONZE_LIGHT if card.rarity == BoonData.Rarity.DUAL else CrystalStyle.sin_accent(card.sin)
			var bg_col := accent.darkened(0.68)
			var border_col := CrystalStyle.MUTED_BRONZE_LIGHT if lv > 1 else accent
			badge.add_theme_color_override("font_color", CrystalStyle.TEXT_PRIMARY)
			badge.add_theme_stylebox_override("normal",
				CrystalStyle.make_flat_stylebox(bg_col, border_col, 2 if lv > 1 else 1, 2 if lv > 1 else 0, 0, 2))
		else:
			badge.text = SLOT_SHORT[i]
			badge.add_theme_color_override("font_color", CrystalStyle.TEXT_MUTED)
			badge.add_theme_stylebox_override("normal",
				CrystalStyle.make_flat_stylebox(CrystalStyle.BED_DARK, CrystalStyle.MUTED_SLATE_LIP, 1, 0, 0, 2))

	var trait_count := stage.player.boons.traits.size()
	_trait_count_badge.visible = trait_count > 0
	if trait_count > 0:
		_trait_count_badge.text = "+%d" % trait_count


func _build_rift_hud() -> void:
	_exit_hint_style_rift = CrystalStyle.make_flat_stylebox(CrystalStyle.OBSIDIAN_DEEP, CrystalStyle.sin_accent(CrystalStyle.SinKind.FEAR), 1, 18, 10, 2)
	_exit_hint_style_rift.border_width_left = 4
	_exit_hint_style_rift_reject = CrystalStyle.make_flat_stylebox(CrystalStyle.OBSIDIAN_DEEP, CrystalStyle.HP_CRIMSON_CORE, 1, 18, 10, 2)
	_exit_hint_style_rift_reject.border_width_left = 4

	_rift_curse_bar = VBoxContainer.new()
	_rift_curse_bar.name = "RiftCurseStatusBar"
	_rift_curse_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rift_curse_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	_rift_curse_bar.add_theme_constant_override("separation", 6)
	_rift_curse_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_rift_curse_bar.offset_left = -250
	_rift_curse_bar.offset_right = 250
	_rift_curse_bar.offset_top = 24
	_rift_curse_bar.offset_bottom = 144
	_root.add_child(_rift_curse_bar)
	_rift_curse_bar.hide()

	_rift_transform_banner = PanelContainer.new()
	_rift_transform_banner.name = "RiftTransformBanner"
	_rift_transform_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rift_transform_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_rift_transform_banner.offset_left = -310
	_rift_transform_banner.offset_right = 310
	_rift_transform_banner.offset_top = 116
	_rift_transform_banner.offset_bottom = 172
	CrystalStyle.attach_crystal_slab(_rift_transform_banner, {
		"cuts": Vector4(10.0, 4.0, 10.0, 4.0),
		"bevel_width": 4.4,
		"shadow_pad": 12.0,
		"accent": CrystalStyle.MUTED_BRONZE_LIGHT,
		"accent_inlay_width": 2.5,
		"inner_groove_alpha": 0.30,
		"pad_left": 18.0,
		"pad_right": 18.0,
		"pad_top": 10.0,
		"pad_bottom": 10.0,
	})
	_rift_transform_label = CrystalStyle.make_etched_label("", 15, CrystalStyle.MUTED_BRONZE_LIGHT, 800, false, 1)
	_rift_transform_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rift_transform_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_rift_transform_banner.add_child(_rift_transform_label)
	_root.add_child(_rift_transform_banner)
	_rift_transform_banner.hide()

	_rift_reject_banner = PanelContainer.new()
	_rift_reject_banner.name = "RiftRejectBanner"
	_rift_reject_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rift_reject_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_rift_reject_banner.offset_left = -260
	_rift_reject_banner.offset_right = 260
	_rift_reject_banner.offset_top = 112
	_rift_reject_banner.offset_bottom = 164
	CrystalStyle.attach_crystal_slab(_rift_reject_banner, {
		"cuts": Vector4(10.0, 4.0, 10.0, 4.0),
		"bevel_width": 4.4,
		"shadow_pad": 12.0,
		"accent": CrystalStyle.HP_CRIMSON_CORE,
		"accent_inlay_width": 2.5,
		"inner_groove_alpha": 0.30,
		"pad_left": 16.0,
		"pad_right": 16.0,
		"pad_top": 10.0,
		"pad_bottom": 10.0,
	})
	_rift_reject_label = CrystalStyle.make_etched_label("", 15, Color("d9787c"), 800, false, 1)
	_rift_reject_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rift_reject_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_rift_reject_banner.add_child(_rift_reject_label)
	_root.add_child(_rift_reject_banner)
	_rift_reject_banner.hide()


func _refresh_rift_curses() -> void:
	if not is_instance_valid(_rift_curse_bar) or not is_instance_valid(stage) or not is_instance_valid(stage.player):
		return
	for child in _rift_curse_bar.get_children():
		_rift_curse_bar.remove_child(child)
		child.queue_free()
	_rift_curse_labels.clear()
	var rm: RiftManager = stage.player.boons.rift if stage.player.boons != null else null
	if rm == null or rm.active_rift_curses.is_empty():
		_rift_curse_bar.hide()
		return
	for entry in rm.active_rift_curses:
		var pill := PanelContainer.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		CrystalStyle.attach_crystal_slab(pill, {
			"cuts": Vector4(8.0, 3.0, 8.0, 3.0),
			"bevel_width": 3.8,
			"shadow_pad": 10.0,
			"accent": CrystalStyle.sin_accent(CrystalStyle.SinKind.FEAR),
			"accent_inlay_width": 2.0,
			"inner_groove_alpha": 0.24,
			"pad_left": 14.0,
			"pad_right": 14.0,
			"pad_top": 5.0,
			"pad_bottom": 5.0,
		})
		var lbl := CrystalStyle.make_etched_label(RiftManager.format_curse_hud_line(entry), 13, Color("d8cce8"), 800, false, 1)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pill.add_child(lbl)
		_rift_curse_bar.add_child(pill)
		_rift_curse_labels.append(lbl)
	_rift_curse_bar.visible = not stage.fallen and not is_instance_valid(stage.rift_selection)


func _on_rift_transformed(entry: Dictionary) -> void:
	_refresh_rift_curses()
	if not is_instance_valid(_rift_transform_banner) or not is_instance_valid(_rift_transform_label):
		return
	var c_id := String(entry.get("curse_id", ""))
	var b_id := String(entry.get("blessing_id", ""))
	var tier := int(entry.get("tier", RiftManager.TIER_COMMON))
	var c_name := String(RiftManager.curse_spec(c_id).get("name", c_id))
	var b_short := RiftManager.format_blessing_short(b_id, tier)
	_rift_transform_label.text = "✦ 裂隙蜕变完成 · 「%s」消散 → 永久激活「%s」" % [c_name, b_short]
	_rift_transform_left = 4.2
	_rift_transform_banner.visible = true


func _on_rift_entry_rejected(_stage: RealmStage, message: String) -> void:
	if not is_instance_valid(_rift_reject_banner) or not is_instance_valid(_rift_reject_label):
		return
	_rift_reject_label.text = "⚠  %s" % message
	_rift_reject_left = 3.2
	_rift_reject_banner.visible = true


func rift_curse_texts() -> Array[String]:
	var out: Array[String] = []
	for lbl in _rift_curse_labels:
		if is_instance_valid(lbl):
			out.append(lbl.text)
	return out


func rift_transform_text() -> String:
	return _rift_transform_label.text if is_instance_valid(_rift_transform_label) else ""


func rift_reject_text() -> String:
	return _rift_reject_label.text if is_instance_valid(_rift_reject_label) else ""
