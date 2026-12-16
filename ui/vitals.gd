class_name Vitals
extends Control
## Bottom-left Hades-style frameless floating vitals strip (zero black box):
## - Revive pips (R3-A Defiance / R3-B Stubborn Ember / Anchor Watch / Rift) tucked
##   directly above the health bar; completely hidden when max revives == 0.
## - Continuous frosted crimson HP groove (plus conditional steel-blue shield groove).
## - Crisp black-outlined HP ratio ("95 / 100") immediately right of the bar.
## - 3D dash_wing.png icon + dash charge readout ("2 / 2") + subtle recharge hairline.

const SEGMENTS := 12
const LOW_FRACTION := LowHpState.WARNING_ENTER
const CRITICAL_FRACTION := LowHpState.CRITICAL_ENTER
const BAR_WIDTH := 222.0
const BAR_HEIGHT := 18.0
const BAR_RECT := Rect2(2.0, 50.0, BAR_WIDTH, BAR_HEIGHT)
const SHIELD_HEIGHT := 6.0
const REVIVE_PIP_SIZE := 25.0
const REVIVE_PIP_STEP := 29.0
const DASH_ICON_SIZE := 27.0
const DASH_ORIGIN := Vector2(336.0, 48.0)
const DASH_CELL := Vector2(36.0, 26.0)
const DASH_GAP := 6.0

const HP_BAR_CORE := Color("bf383f")
const HP_BAR_EDGE := Color("7d1e24")
const HP_TRAIL_BRIGHT := Color("ffe6c2")
const HURT_FLASH_SECONDS := 0.24
const HURT_SHAKE_SECONDS := 0.22
const HURT_SHAKE_MAX_PX := 5.0
const REVIVE_RIM_READY := Color("dfb96f")
const REVIVE_RIM_SPENT := Color(0.38, 0.41, 0.48, 0.72)
const BAR_FRAME_OUTER := Color(0.012, 0.015, 0.022, 0.96)
const BAR_FRAME_TRIM := Color(0.76, 0.65, 0.46, 0.84)

var player: Player
var displayed_health := 0.0
var delayed_health := 0.0
var max_health := 100.0
var health_number := 0
var low_hp_tier: LowHpState.Tier = LowHpState.Tier.NONE
var warning := false
var critical := false
var reduced_motion := false
var shield_visible := false
var shield_fraction := 0.0
var shield_amount := 0.0
var shield_max := 0.0
var shield_source: StringName = &""
var shield_counter_mode := false
var dash_charges := 0
var dash_max_charges := 0
var dash_recharge_fraction := 0.0
var revive_max_count := 0
var revive_remaining_count := 0
var revive_pips: Array[Dictionary] = []

var _trail := HealthTrail.new()
var _pulse := 0.0
var hurt_flash := 0.0
var hurt_shake_offset := 0.0
var _prev_health := -1.0
var _hurt_flash_left := 0.0
var _hurt_shake_left := 0.0
var _hurt_shake_amp := 0.0
var _hurt_shake_phase := 0.0

var _shield_groove: ColorRect
var _hp_groove: ColorRect
var _ghost_highlight: ColorRect
var _hp_flash_overlay: ColorRect
var _dash_tex: Texture2D
var _defiance_tex: Texture2D
var _ember_tex: Texture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	_load_icons()
	_ensure_visuals()


func setup(owner: Player) -> void:
	player = owner
	low_hp_tier = LowHpState.Tier.NONE
	warning = false
	critical = false
	hurt_flash = 0.0
	hurt_shake_offset = 0.0
	_hurt_flash_left = 0.0
	_hurt_shake_left = 0.0
	_hurt_shake_amp = 0.0
	_prev_health = player.health.health
	_trail.reset(player.health.health)
	advance(0.0)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_pulse += delta
	if player == null:
		return
	var health := player.health
	var current := health.health
	max_health = maxf(health.max_health, 1.0)
	if _prev_health < 0.0:
		_prev_health = current
	elif current < _prev_health - 0.01:
		var drop_frac := clampf((_prev_health - current) / max_health, 0.04, 0.50)
		_hurt_flash_left = HURT_FLASH_SECONDS
		hurt_flash = 1.0
		_hurt_shake_left = HURT_SHAKE_SECONDS
		_hurt_shake_phase = 0.0
		_hurt_shake_amp = 0.0 if reduced_motion else lerpf(3.0, HURT_SHAKE_MAX_PX, clampf(drop_frac / 0.28, 0.0, 1.0))
	_prev_health = current
	if _hurt_flash_left > 0.0:
		_hurt_flash_left = maxf(0.0, _hurt_flash_left - delta)
		hurt_flash = pow(_hurt_flash_left / HURT_FLASH_SECONDS, 1.35) if _hurt_flash_left > 0.0 else 0.0
	else:
		hurt_flash = 0.0
	if _hurt_shake_left > 0.0 and not reduced_motion:
		_hurt_shake_left = maxf(0.0, _hurt_shake_left - delta)
		_hurt_shake_phase += delta * 58.0
		var shake_fade := clampf(_hurt_shake_left / HURT_SHAKE_SECONDS, 0.0, 1.0)
		hurt_shake_offset = sin(_hurt_shake_phase) * _hurt_shake_amp * shake_fade if _hurt_shake_left > 0.0 else 0.0
	else:
		_hurt_shake_left = 0.0
		hurt_shake_offset = 0.0
	_trail.advance(current, delta)
	if health.unbuffered:
		_trail.reset(current)
	displayed_health = _trail.current
	delayed_health = _trail.delayed
	health_number = ceili(current)
	low_hp_tier = LowHpState.evaluate_tier(current, max_health, low_hp_tier)
	warning = low_hp_tier != LowHpState.Tier.NONE
	critical = low_hp_tier == LowHpState.Tier.CRITICAL

	var shield := player.shield
	shield_visible = shield != null and shield.is_active()
	shield_counter_mode = shield != null and shield.is_counter_mode()
	shield_fraction = 0.0
	shield_amount = 0.0
	shield_max = 0.0
	shield_source = &""
	if shield_visible:
		shield_source = &"active"
		if shield_counter_mode:
			shield_fraction = 1.0 - shield.charge_fraction()
			shield_max = shield.capacity()
			shield_amount = maxf(0.0, shield_max - shield.absorbed_damage())
		else:
			var duration := maxf(player.stats.get_value(Stats.SHIELD_DURATION), 0.01)
			shield_fraction = clampf(shield.active_remaining / duration, 0.0, 1.0)
	if not shield_visible:
		var boon_sh := 0.0
		var boon_cap := 0.0
		if player.boons != null and not health.unbuffered and player.boons.shield_amount > 0.05:
			boon_sh = player.boons.shield_amount
			boon_cap = player.boons.shield_display_max()
		var frag_sh := 0.0
		var frag_cap := 0.0
		if player.fragments != null and player.fragments.has_shard(PsycheFragments.SORROW) and player.fragments.barrier > 0.05:
			frag_sh = player.fragments.barrier
			frag_cap = PsycheFragments.TENDERNESS_CAPACITY
		var intrinsic_sh := 0.0
		var intrinsic_cap := 0.0
		if health.max_shield > 0.0 and not health.unbuffered and health.shield_points > 0.05:
			intrinsic_sh = health.shield_points
			intrinsic_cap = health.max_shield
		var total_sh := boon_sh + frag_sh + intrinsic_sh
		if total_sh > 0.05:
			var total_cap := maxf(boon_cap + frag_cap + intrinsic_cap, total_sh)
			shield_visible = true
			shield_counter_mode = false
			shield_amount = total_sh
			shield_max = total_cap
			shield_fraction = clampf(total_sh / maxf(total_cap, 1.0), 0.0, 1.0)
			if boon_sh > 0.05:
				shield_source = &"boon"
			elif frag_sh > 0.05:
				shield_source = &"fragment"
			else:
				shield_source = &"intrinsic"

	dash_charges = player.dash_charges()
	dash_max_charges = player.dash_max_charges()
	dash_recharge_fraction = player.dash_recharge_fraction()
	_sync_revives()
	_sync_visuals()
	queue_redraw()


func _sync_revives() -> void:
	revive_pips.clear()
	if MetaProgression != null:
		var def_max := MetaProgression.defiance_charges_max()
		var def_rem := MetaProgression.defiance_remaining()
		for i in def_max:
			revive_pips.append({
				"kind": "defiance",
				"available": i < def_rem,
				"icon_id": "mirror_defiance",
			})
		if MetaProgression.mirror_rank("stubborn_ember") > 0:
			revive_pips.append({
				"kind": "stubborn_ember",
				"available": not MetaProgression.stubborn_ember_used_in_room,
				"icon_id": "mirror_stubborn_ember",
			})
		if MetaProgression.equipped_keepsake == "anchor_watch" \
				and MetaProgression.is_keepsake_unlocked("anchor_watch"):
			revive_pips.append({
				"kind": "anchor_watch",
				"available": not MetaProgression.anchor_watch_used,
				"icon_id": "mirror_defiance",
			})
	if player != null and player.boons != null and player.boons.rift != null:
		var extra := maxi(0, player.boons.rift.extra_defiance_charges)
		for _j in extra:
			revive_pips.append({
				"kind": "rift_defiance",
				"available": true,
				"icon_id": "mirror_defiance",
			})
	revive_max_count = revive_pips.size()
	var rem := 0
	for pip in revive_pips:
		if bool(pip["available"]):
			rem += 1
	revive_remaining_count = rem


func _load_icons() -> void:
	if _dash_tex == null:
		_dash_tex = CrystalIconBadge.icon_texture("dash_wing")
	if _defiance_tex == null:
		_defiance_tex = CrystalIconBadge.icon_texture("mirror_defiance")
	if _ember_tex == null:
		_ember_tex = CrystalIconBadge.icon_texture("mirror_stubborn_ember")


func _ensure_visuals() -> void:
	if not is_inside_tree():
		return
	if not is_instance_valid(_shield_groove):
		_shield_groove = CrystalStyle.create_crystal_groove(
			self,
			Rect2(2.0, 38.0, BAR_WIDTH, SHIELD_HEIGHT),
			Vector4(2.5, 1.5, 2.5, 1.5),
			1.8,
			1.0,
			0.0,
			0.0,
			CrystalStyle.SHIELD_STEEL_CORE,
			CrystalStyle.SHIELD_STEEL_EDGE,
			CrystalStyle.SHIELD_STEEL_CORE,
			CrystalStyle.MUTED_SLATE_LIP,
			4.5,
			0.0,
			0.0,
			0.06,
			true
		)
		_shield_groove.visible = false
	if not is_instance_valid(_hp_groove):
		_hp_groove = CrystalStyle.create_crystal_groove(
			self,
			Rect2(2.0, 50.0, BAR_WIDTH, BAR_HEIGHT),
			Vector4(3.5, 1.5, 3.5, 1.5),
			2.4,
			1.0,
			1.0,
			1.0,
			CrystalStyle.HP_CRIMSON_CORE,
			CrystalStyle.HP_CRIMSON_EDGE,
			HP_TRAIL_BRIGHT,
			CrystalStyle.MUTED_SLATE_LIP,
			6.0,
			0.0,
			0.0,
			0.07,
			true
		)
	if not is_instance_valid(_ghost_highlight):
		_ghost_highlight = ColorRect.new()
		_ghost_highlight.name = "GhostDamageTrail"
		_ghost_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ghost_highlight.color = Color(1.0, 0.92, 0.78, 0.86)
		_ghost_highlight.visible = false
		add_child(_ghost_highlight)
	if not is_instance_valid(_hp_flash_overlay):
		_hp_flash_overlay = ColorRect.new()
		_hp_flash_overlay.name = "HpHurtFlash"
		_hp_flash_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hp_flash_overlay.color = Color(1.0, 0.94, 0.92, 0.0)
		_hp_flash_overlay.visible = false
		add_child(_hp_flash_overlay)


func _layout_metrics() -> Dictionary:
	var h := maxf(size.y, 76.0)
	var bar_w := minf(BAR_WIDTH, maxf(size.x * 0.48, 168.0))
	var hp_y := h - BAR_HEIGHT - 8.0
	var hp_x := 2.0 + hurt_shake_offset
	var hp_rect := Rect2(hp_x, hp_y, bar_w, BAR_HEIGHT)
	var shield_y := hp_y - SHIELD_HEIGHT - 4.0
	var shield_rect := Rect2(hp_x, shield_y, bar_w, SHIELD_HEIGHT)
	var revive_y := (shield_y if shield_visible else hp_y) - REVIVE_PIP_SIZE - 5.0
	return {
		"hp_rect": hp_rect,
		"shield_rect": shield_rect,
		"revive_y": maxf(revive_y, 2.0),
	}


func _tier_pulse() -> float:
	match low_hp_tier:
		LowHpState.Tier.WARNING:
			return 0.55 if reduced_motion else 0.5 + 0.5 * sin(_pulse * 4.6)
		LowHpState.Tier.CRITICAL:
			return 0.78 if reduced_motion else 0.5 + 0.5 * sin(_pulse * 7.8)
		_:
			return 0.0


func _sync_visuals() -> void:
	_ensure_visuals()
	if not is_instance_valid(_hp_groove):
		return
	var m := _layout_metrics()
	var pulse := _tier_pulse()
	var groove_shimmer := 0.08
	var hp_core := HP_BAR_CORE
	var hp_edge := HP_BAR_EDGE
	if low_hp_tier == LowHpState.Tier.CRITICAL:
		groove_shimmer = 0.24 + pulse * 0.36
		hp_core = Color("dc434b")
		hp_edge = Color("872229")
	elif low_hp_tier == LowHpState.Tier.WARNING:
		groove_shimmer = 0.12 + pulse * 0.28

	var hp_frac := clampf(displayed_health / maxf(max_health, 1.0), 0.0, 1.0)
	var trail_frac := clampf(delayed_health / maxf(max_health, 1.0), 0.0, 1.0)
	var flash_w := hurt_flash * (0.45 if reduced_motion else 1.0)
	if flash_w > 0.01:
		hp_core = hp_core.lerp(Color(1.0, 0.88, 0.85), flash_w * 0.72)
		hp_edge = hp_edge.lerp(Color(0.96, 0.24, 0.24), flash_w * 0.65)
		groove_shimmer = maxf(groove_shimmer, flash_w * 0.95)
	var hp_rect: Rect2 = m["hp_rect"]
	CrystalStyle.sync_groove(
		_hp_groove,
		hp_rect,
		hp_frac,
		maxf(trail_frac, hp_frac),
		groove_shimmer,
		hp_core,
		hp_edge,
		CrystalStyle.MUTED_SLATE_LIP.lerp(Color(1.0, 0.92, 0.88), flash_w)
	)
	if is_instance_valid(_ghost_highlight):
		var ghost_span := maxf(trail_frac - hp_frac, 0.0)
		_ghost_highlight.visible = ghost_span > 0.004
		if _ghost_highlight.visible:
			var gx := hp_rect.position.x + hp_rect.size.x * hp_frac
			var gw := maxf(hp_rect.size.x * ghost_span, 2.0)
			_ghost_highlight.position = Vector2(gx, hp_rect.position.y + 1.5)
			_ghost_highlight.size = Vector2(gw, maxf(hp_rect.size.y - 3.0, 4.0))
			_ghost_highlight.color = Color(1.0, 0.94, 0.80, 0.84 + 0.14 * flash_w)
	if is_instance_valid(_hp_flash_overlay):
		_hp_flash_overlay.visible = flash_w > 0.02
		if _hp_flash_overlay.visible:
			_hp_flash_overlay.position = hp_rect.position
			_hp_flash_overlay.size = hp_rect.size
			_hp_flash_overlay.color = Color(1.0, 0.90, 0.88, flash_w * 0.58)

	_shield_groove.visible = shield_visible
	if shield_visible:
		var sh_core := CrystalStyle.COUNTER_BRONZE_CORE if shield_counter_mode else CrystalStyle.SHIELD_STEEL_CORE
		var sh_edge := CrystalStyle.COUNTER_BRONZE_EDGE if shield_counter_mode else CrystalStyle.SHIELD_STEEL_EDGE
		var sh_frac := clampf(shield_fraction, 0.0, 1.0)
		var sh_rect: Rect2 = m["shield_rect"]
		if shield_amount > 0.05 and shield_source != &"active":
			sh_rect = Rect2(sh_rect.position, Vector2(maxf(sh_rect.size.x - 42.0, 48.0), sh_rect.size.y))
		CrystalStyle.sync_groove(
			_shield_groove,
			sh_rect,
			sh_frac,
			sh_frac,
			0.18,
			sh_core,
			sh_edge
		)


func _draw() -> void:
	_load_icons()
	_sync_visuals()
	var m := _layout_metrics()
	var hp_rect: Rect2 = m["hp_rect"]
	var pulse := _tier_pulse()

	# Crisp thin obsidian-gold trim around the HP bar (no outer black card!)
	var frame_rect := hp_rect.grow(2.0)
	draw_rect(Rect2(frame_rect.position + Vector2(0.0, 2.5), frame_rect.size), Color(0.0, 0.0, 0.0, 0.52), true)
	draw_rect(frame_rect, BAR_FRAME_OUTER, false, 2.0)
	var trim_col := BAR_FRAME_TRIM
	if low_hp_tier == LowHpState.Tier.CRITICAL:
		trim_col = Color("e05259").lerp(BAR_FRAME_TRIM, 0.25 * (1.0 - pulse))
	elif low_hp_tier == LowHpState.Tier.WARNING:
		trim_col = BAR_FRAME_TRIM.lerp(Color("d65a60"), 0.45 + 0.35 * pulse)
	if hurt_flash > 0.02:
		trim_col = trim_col.lerp(Color(1.0, 0.94, 0.90), hurt_flash * 0.88)
	draw_rect(hp_rect.grow(1.0), trim_col, false, 1.6 if hurt_flash > 0.1 else 1.1)

	# Conditional shield trim and numeric readout
	if shield_visible:
		var sh_rect: Rect2 = m["shield_rect"]
		var draw_sh := sh_rect
		if shield_amount > 0.05 and shield_source != &"active":
			draw_sh = Rect2(sh_rect.position, Vector2(maxf(sh_rect.size.x - 42.0, 48.0), sh_rect.size.y))
		draw_rect(draw_sh.grow(1.0), BAR_FRAME_OUTER, false, 1.4)
		if shield_amount > 0.05 and shield_source != &"active":
			var sh_font := EditorialStyle.font_mono(700)
			var sh_text := "+%d" % ceili(shield_amount)
			var sh_col := CrystalStyle.SHIELD_STEEL_CORE.lerp(CrystalStyle.TEXT_PRIMARY, 0.55)
			CrystalStyle.draw_engraved_text(
				self,
				sh_font,
				Vector2(sh_rect.position.x + sh_rect.size.x - 36.0, sh_rect.position.y + sh_rect.size.y + 1.0),
				sh_text,
				11,
				sh_col
			)

	# Revive pips directly above the left end of the health bar (zero space when 0)
	if revive_max_count > 0:
		var pip_y: float = m["revive_y"]
		for i in revive_pips.size():
			var pip := revive_pips[i]
			var center := Vector2(hp_rect.position.x + REVIVE_PIP_SIZE * 0.5 + float(i) * REVIVE_PIP_STEP,
				pip_y + REVIVE_PIP_SIZE * 0.5)
			var avail := bool(pip["available"])
			var icon_id := str(pip["icon_id"])
			_draw_revive_pip(center, avail, icon_id)

	# Crisp black-outlined HP ratio right of health bar ("95 / 100")
	var mono_hp := EditorialStyle.font_mono(800)
	var hp_text := "%d / %d" % [health_number, int(roundf(max_health))]
	var hp_col := Color("f5f3ed")
	if low_hp_tier == LowHpState.Tier.CRITICAL:
		hp_col = Color("ff6b72")
	elif low_hp_tier == LowHpState.Tier.WARNING:
		hp_col = Color("f09396")
	if hurt_flash > 0.05:
		hp_col = hp_col.lerp(Color(1.0, 0.42, 0.42), hurt_flash * 0.85)
	var hp_font_px := 21
	var hp_text_x := hp_rect.end.x + 12.0
	var hp_baseline := hp_rect.position.y + hp_rect.size.y - 1.0
	CrystalStyle.draw_engraved_text(
		self,
		mono_hp,
		Vector2(hp_text_x, hp_baseline),
		hp_text,
		hp_font_px,
		hp_col,
		CrystalStyle.TEXT_DROP_SHADOW,
		CrystalStyle.TEXT_ETCH_HI,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		true
	)
	var hp_text_w := mono_hp.get_string_size(hp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, hp_font_px).x

	# 3D dash_wing icon + intuitive dash charge count ("2 / 2") right next to HP
	if dash_max_charges > 0:
		var dash_x := hp_text_x + hp_text_w + 20.0
		var icon_center := Vector2(dash_x + DASH_ICON_SIZE * 0.5, hp_rect.position.y + hp_rect.size.y * 0.5 - 1.0)
		var has_charge := dash_charges > 0
		draw_circle(icon_center + Vector2(0.0, 2.0), DASH_ICON_SIZE * 0.42, Color(0.0, 0.0, 0.0, 0.45))
		if _dash_tex != null:
			var tint := Color.WHITE if has_charge else Color(0.55, 0.60, 0.68, 0.62)
			var dst := Rect2(icon_center - Vector2(DASH_ICON_SIZE * 0.5, DASH_ICON_SIZE * 0.5),
				Vector2(DASH_ICON_SIZE, DASH_ICON_SIZE))
			draw_texture_rect(_dash_tex, dst, false, tint)
		else:
			CrystalStyle.draw_faceted_diamond(self, icon_center, 7.0, 9.0,
				CrystalStyle.DASH_READY_EDGE, CrystalStyle.DASH_READY_CORE)

		var dash_text := "%d / %d" % [dash_charges, dash_max_charges]
		var dash_text_x := icon_center.x + DASH_ICON_SIZE * 0.5 + 7.0
		var dash_col := Color("eef4fa") if has_charge else Color(0.68, 0.73, 0.80, 0.82)
		var dash_font_px := 19
		CrystalStyle.draw_engraved_text(
			self,
			mono_hp,
			Vector2(dash_text_x, hp_baseline - 0.5),
			dash_text,
			dash_font_px,
			dash_col,
			CrystalStyle.TEXT_DROP_SHADOW,
			CrystalStyle.TEXT_ETCH_HI,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			true
		)
		if dash_charges < dash_max_charges:
			var dash_w := mono_hp.get_string_size(dash_text, HORIZONTAL_ALIGNMENT_LEFT, -1, dash_font_px).x
			var bar_rect := Rect2(dash_text_x, hp_rect.end.y + 3.0, maxf(dash_w, 34.0), 3.0)
			draw_rect(bar_rect.grow(0.8), BAR_FRAME_OUTER, true)
			var fill_w := bar_rect.size.x * clampf(dash_recharge_fraction, 0.0, 1.0)
			if fill_w > 0.5:
				draw_rect(Rect2(bar_rect.position, Vector2(fill_w, bar_rect.size.y)),
					CrystalStyle.DASH_READY_CORE, true)


func _draw_revive_pip(center: Vector2, available: bool, icon_id: String) -> void:
	var r := REVIVE_PIP_SIZE * 0.5
	draw_circle(center + Vector2(0.0, 1.8), r + 1.0, Color(0.0, 0.0, 0.0, 0.55))
	draw_circle(center, r, Color(0.04, 0.045, 0.058, 0.88 if available else 0.58))
	var tex: Texture2D = _ember_tex if icon_id == "mirror_stubborn_ember" else _defiance_tex
	if tex != null:
		var icon_sz := REVIVE_PIP_SIZE - 4.0
		var dst := Rect2(center - Vector2(icon_sz * 0.5, icon_sz * 0.5), Vector2(icon_sz, icon_sz))
		var tint := Color.WHITE if available else Color(0.36, 0.38, 0.44, 0.50)
		draw_texture_rect(tex, dst, false, tint)
	else:
		var fallback_col := REVIVE_RIM_READY if available else REVIVE_RIM_SPENT
		CrystalStyle.draw_faceted_diamond(self, center, 4.5, 5.5, fallback_col.darkened(0.3), fallback_col)
	draw_arc(center, r, 0.0, TAU, 24, REVIVE_RIM_READY if available else REVIVE_RIM_SPENT,
		1.5 if available else 1.1, true)
	if not available:
		draw_line(center + Vector2(-r * 0.62, r * 0.62), center + Vector2(r * 0.62, -r * 0.62),
			Color(0.58, 0.28, 0.30, 0.80), 1.4, true)
