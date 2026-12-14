class_name Vitals
extends Control
## Bottom-left V3 honed matte obsidian crystal vitals slab:
## Engraved numeric HP compartment + recessed concave grooves for continuous
## unsegmented HP (matte crimson + ash melt trail), steel-blue shield, and
## continuous SHIFT dash energy channels.

const SEGMENTS := 12
const LOW_FRACTION := LowHpState.WARNING_ENTER
const CRITICAL_FRACTION := LowHpState.CRITICAL_ENTER
const INK_BLOCK_WIDTH := 96.0
const BAR_RECT := Rect2(114.0, 26.0, 214.0, 18.0)
const DASH_CELL := Vector2(68.0, 6.0)
const DASH_GAP := 8.0
const DASH_ORIGIN := Vector2(114.0, 60.0)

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

var _trail := HealthTrail.new()
var _pulse := 0.0

var _slab: ColorRect
var _shield_groove: ColorRect
var _hp_groove: ColorRect
var _dash_grooves: Array[ColorRect] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_visuals()


func setup(owner: Player) -> void:
	player = owner
	low_hp_tier = LowHpState.Tier.NONE
	warning = false
	critical = false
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
	_sync_visuals()
	queue_redraw()


func _ensure_visuals() -> void:
	if not is_inside_tree():
		return
	if not is_instance_valid(_slab):
		_slab = CrystalStyle.attach_crystal_slab(self, {
			"cuts": Vector4(12.0, 4.0, 12.0, 4.0),
			"bevel_width": 5.0,
			"shadow_pad": 16.0,
			"accent": CrystalStyle.HP_CRIMSON_CORE,
			"crack_seed": 2.9,
			"inner_groove_alpha": 0.34,
		})
	if not is_instance_valid(_shield_groove):
		_shield_groove = CrystalStyle.create_crystal_groove(
			self,
			Rect2(114.0, 14.0, 214.0, 10.0),
			Vector4(4.0, 2.0, 4.0, 2.0),
			2.4,
			1.0,
			0.0,
			0.0,
			CrystalStyle.SHIELD_STEEL_CORE,
			CrystalStyle.SHIELD_STEEL_EDGE,
			CrystalStyle.SHIELD_STEEL_CORE,
			CrystalStyle.MUTED_SLATE_LIP,
			5.5,
			0.0,
			0.0,
			0.06,
			true
		)
		_shield_groove.visible = false
	if not is_instance_valid(_hp_groove):
		_hp_groove = CrystalStyle.create_crystal_groove(
			self,
			BAR_RECT,
			Vector4(5.0, 2.0, 5.0, 2.0),
			3.2,
			1.0,
			1.0,
			1.0,
			CrystalStyle.HP_CRIMSON_CORE,
			CrystalStyle.HP_CRIMSON_EDGE,
			CrystalStyle.HP_TRAIL_ASH,
			CrystalStyle.MUTED_SLATE_LIP,
			8.0,
			0.0,
			0.0,
			0.07,
			true
		)


func _ensure_dash_grooves(count: int) -> void:
	if not is_inside_tree():
		return
	var target := maxi(count, 0)
	while _dash_grooves.size() < target:
		var g := CrystalStyle.create_crystal_groove(
			self,
			Rect2(DASH_ORIGIN, Vector2(68.0, 9.0)),
			Vector4(3.0, 1.5, 3.0, 1.5),
			2.1,
			1.0,
			1.0,
			1.0,
			CrystalStyle.DASH_READY_CORE,
			CrystalStyle.DASH_READY_EDGE,
			CrystalStyle.DASH_CHARGING_CORE,
			CrystalStyle.MUTED_SLATE_LIP,
			4.5,
			0.0,
			0.0,
			0.06,
			true
		)
		_dash_grooves.append(g)
	for i in _dash_grooves.size():
		if is_instance_valid(_dash_grooves[i]):
			_dash_grooves[i].visible = i < target


func _layout_metrics() -> Dictionary:
	var w := maxf(size.x, 220.0)
	var h := maxf(size.y, 72.0)
	var left_w := clampf(w * 0.27, 84.0, 108.0)
	var right_x := left_w + 14.0
	var right_w := maxf(w - right_x - 16.0, 48.0)
	var hp_h := clampf(h * 0.23, 18.0, 24.0)
	var hp_y := clampf(h * 0.30, 24.0, 34.0)
	var shield_h := clampf(h * 0.11, 8.0, 11.0)
	var shield_y := maxf(hp_y - shield_h - 6.0, 10.0)
	var dash_h := clampf(h * 0.11, 8.0, 11.0)
	var dash_y := minf(hp_y + hp_h + 12.0, h - dash_h - 11.0)
	return {
		"left_w": left_w,
		"right_x": right_x,
		"right_w": right_w,
		"hp_rect": Rect2(right_x, hp_y, right_w, hp_h),
		"shield_rect": Rect2(right_x, shield_y, right_w, shield_h),
		"dash_y": dash_y,
		"dash_h": dash_h,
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
	if not is_instance_valid(_slab):
		return
	var m := _layout_metrics()
	var pulse := _tier_pulse()
	var slab_glow := 0.0
	var slab_accent := CrystalStyle.MUTED_BRONZE
	var slab_border := Color(0.40, 0.45, 0.53, 1.0)
	var groove_shimmer := 0.0
	var hp_core := CrystalStyle.HP_CRIMSON_CORE
	var hp_edge := CrystalStyle.HP_CRIMSON_EDGE
	if low_hp_tier == LowHpState.Tier.CRITICAL:
		slab_glow = 0.16 + pulse * 0.28
		slab_accent = Color("b83a40")
		slab_border = Color(0.74, 0.24, 0.27, 1.0)
		groove_shimmer = 0.20 + pulse * 0.36
		hp_core = Color("b2383e")
		hp_edge = Color("6b1e23")
	elif low_hp_tier == LowHpState.Tier.WARNING:
		slab_glow = pulse * 0.24
		slab_accent = CrystalStyle.HP_CRIMSON_CORE
		slab_border = Color(0.56, 0.26, 0.29, 1.0)
		groove_shimmer = pulse * 0.28

	CrystalStyle.sync_slab_rect(_slab, Rect2(Vector2.ZERO, size))
	CrystalStyle.update_slab_state(_slab, slab_glow, 0.0, slab_accent, slab_border)

	var hp_frac := clampf(displayed_health / maxf(max_health, 1.0), 0.0, 1.0)
	var trail_frac := clampf(delayed_health / maxf(max_health, 1.0), 0.0, 1.0)
	CrystalStyle.sync_groove(
		_hp_groove,
		m["hp_rect"],
		hp_frac,
		maxf(trail_frac, hp_frac),
		groove_shimmer,
		hp_core,
		hp_edge
	)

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

	var dash_count := maxi(dash_max_charges, 0)
	_ensure_dash_grooves(dash_count)
	if dash_count > 0:
		var label_w := 44.0
		var start_x: float = m["right_x"] + label_w
		var avail_w := maxf(float(m["right_w"]) - label_w, 32.0)
		var gap := 6.0
		var cell_w := maxf((avail_w - gap * float(dash_count - 1)) / float(dash_count), 12.0)
		var dash_y: float = m["dash_y"]
		var dash_h: float = m["dash_h"]
		for i in dash_count:
			var fill := 1.0 if i < dash_charges else (
				clampf(dash_recharge_fraction, 0.0, 1.0) if i == dash_charges else 0.0)
			var is_ready := i < dash_charges
			var d_rect := Rect2(start_x + float(i) * (cell_w + gap), dash_y, cell_w, dash_h)
			CrystalStyle.sync_groove(
				_dash_grooves[i],
				d_rect,
				fill,
				fill,
				0.10 if is_ready else 0.0,
				CrystalStyle.DASH_READY_CORE if is_ready else CrystalStyle.DASH_CHARGING_CORE,
				CrystalStyle.DASH_READY_EDGE if is_ready else CrystalStyle.DASH_CHARGING_EDGE
			)


func _draw() -> void:
	_sync_visuals()
	var m := _layout_metrics()
	var left_w: float = m["left_w"]
	var right_x: float = m["right_x"]

	# Carved vertical V-groove separating left numeric recess from right energy grooves
	CrystalStyle.draw_vertical_v_divider(self, left_w + 4.0, 12.0, size.y - 12.0)

	# Left low-HP hairline inlay inside obsidian plateau (two-stage)
	if low_hp_tier != LowHpState.Tier.NONE:
		var pulse := _tier_pulse()
		if low_hp_tier == LowHpState.Tier.CRITICAL:
			var inlay_col := Color(0.76, 0.24, 0.27, 0.62 + 0.34 * pulse)
			draw_rect(Rect2(7.0, 13.0, 3.0, size.y - 26.0), inlay_col)
			var tick_col := Color(0.72, 0.24, 0.27, 0.48 + 0.32 * pulse)
			draw_rect(Rect2(10.0, 13.0, 8.0, 1.5), tick_col)
			draw_rect(Rect2(10.0, size.y - 14.5, 8.0, 1.5), tick_col)
		else:
			var warn_col := Color(CrystalStyle.HP_CRIMSON_CORE.r, CrystalStyle.HP_CRIMSON_CORE.g, CrystalStyle.HP_CRIMSON_CORE.b, 0.48 + 0.34 * pulse)
			draw_rect(Rect2(7.0, 14.0, 2.5, size.y - 28.0), warn_col)

	# Crisp laser-etched numeric HP readout
	var mono_heavy := EditorialStyle.font_mono(800)
	var mono_sub := EditorialStyle.font_mono(600, 1)
	var num_col := CrystalStyle.TEXT_PRIMARY
	if low_hp_tier == LowHpState.Tier.CRITICAL:
		num_col = Color("f25c63")
	elif low_hp_tier == LowHpState.Tier.WARNING:
		num_col = Color("e27b7d")
	var sub_col := Color("b87376") if low_hp_tier == LowHpState.Tier.CRITICAL else CrystalStyle.TEXT_SECONDARY
	CrystalStyle.draw_engraved_text(
		self, mono_heavy, Vector2(16.0, size.y * 0.56),
		str(health_number), 32, num_col, CrystalStyle.TEXT_SHADOW, CrystalStyle.TEXT_ETCH_HI,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, true
	)
	CrystalStyle.draw_engraved_text(
		self, mono_sub, Vector2(17.0, size.y - 14.0),
		"HP / %d" % int(roundf(max_health)), 11, sub_col
	)

	# Restrained temporary/boon shield readout aligned cleanly right of shield groove
	if shield_visible and shield_amount > 0.05 and shield_source != &"active":
		var sh_rect: Rect2 = m["shield_rect"]
		var sh_text := "+%d" % ceili(shield_amount)
		var sh_col := CrystalStyle.SHIELD_STEEL_CORE.lerp(CrystalStyle.TEXT_PRIMARY, 0.55)
		CrystalStyle.draw_engraved_text(
			self, mono_sub, Vector2(sh_rect.position.x + sh_rect.size.x - 36.0, sh_rect.position.y + sh_rect.size.y - 0.5),
			sh_text, 10, sh_col
		)

	# Etched SHIFT caption aligned cleanly left of dash grooves
	if dash_max_charges > 0:
		var dash_y: float = m["dash_y"]
		var dash_h: float = m["dash_h"]
		CrystalStyle.draw_engraved_text(
			self, mono_sub, Vector2(right_x, dash_y + dash_h - 0.5),
			"SHIFT", 10, CrystalStyle.TEXT_MUTED
		)
