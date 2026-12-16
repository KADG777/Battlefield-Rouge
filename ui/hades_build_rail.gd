class_name HadesBuildRail
extends Control
## Left mid-edge Hades-style frameless obsidian-gold diamond build rail.
## - COMBAT mode: 4 compact vertical core boon diamonds (Gun/Blade/Dash/Pulse),
##   optional side "+N" auxiliary/trait boon diamond, active Keepsake crest with
##   star rating, and a quiet [Tab] BuildInspector hint.
## - HUB mode: hides combat boon slots and [Tab], showing only the equipped
##   Keepsake crest and stars (if equipped).
## Read-only consumer of Player.boons, RunDirector, and MetaProgression.

enum Mode { COMBAT, HUB }

const RAIL_CENTER_X := 26.0
const SLOT_HALF := 20.0
const SLOT_STEP := 46.0
const TOP_PADDING := 26.0
const SIDE_BADGE_OFFSET := Vector2(36.0, 22.0)
const SIDE_BADGE_HALF := 16.0
const KEEPSAKE_GAP := 16.0
const KEEPSAKE_HALF := 20.0

const OBSIDIAN_UNLIT := Color(0.032, 0.038, 0.048, 0.68)
const OBSIDIAN_LIT_BASE := Color(0.052, 0.058, 0.072, 0.88)
const RIM_GOLD_MUTED := Color(0.62, 0.54, 0.39, 0.62)
const RIM_GOLD_BRIGHT := Color("d6b46e")
const RIM_DUAL := Color("f4d989")
const STAR_LIT := Color("f2cb6c")
const STAR_DIM := Color(0.42, 0.45, 0.52, 0.58)
const UNLIT_ICON_TINT := Color(0.68, 0.72, 0.80, 0.38)
const TAB_HINT_COLOR := Color(0.84, 0.82, 0.77, 0.78)

const PULSE_SILHOUETTE := preload("res://assets/ui/abilities/mind_pulse.svg")

var mode: Mode = Mode.COMBAT
var _player: Player
var _slot_states: Array[Dictionary] = []
var _aux_count := 0
var _has_dual := false
var _keepsake_id := ""
var _keepsake_rank := 0
var _keepsake_unlocked := false
var _dash_tex: Texture2D
var _signals_bound := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	custom_minimum_size = Vector2(92.0, 304.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	_dash_tex = CrystalIconBadge.icon_texture("dash_wing")
	_bind_meta_signals()
	refresh()


func _exit_tree() -> void:
	_unbind_meta_signals()
	_unbind_player_signals()


func bind_combat(player: Player) -> void:
	_unbind_player_signals()
	mode = Mode.COMBAT
	_player = player
	if is_instance_valid(_player) and _player.boons != null:
		if not _player.boons.changed.is_connected(refresh):
			_player.boons.changed.connect(refresh)
	_bind_meta_signals()
	refresh()


func bind_hub() -> void:
	_unbind_player_signals()
	mode = Mode.HUB
	_player = null
	_bind_meta_signals()
	refresh()


func set_hub_mode(is_hub: bool) -> void:
	var target := Mode.HUB if is_hub else Mode.COMBAT
	if mode == target:
		refresh()
		return
	mode = target
	if is_hub:
		_unbind_player_signals()
		_player = null
	refresh()


func slot_states() -> Array[Dictionary]:
	return _slot_states.duplicate(true)


func auxiliary_boon_count() -> int:
	return _aux_count


func keepsake_id() -> String:
	return _keepsake_id


func keepsake_rank() -> int:
	return _keepsake_rank


func has_visible_keepsake() -> bool:
	return not _keepsake_id.is_empty() and _keepsake_unlocked


func refresh() -> void:
	_slot_states.clear()
	_aux_count = 0
	_has_dual = false
	if mode == Mode.COMBAT:
		var bm: BoonManager = _player.boons if is_instance_valid(_player) else null
		for i in BoonData.CORE_SLOTS.size():
			var slot_idx: int = BoonData.CORE_SLOTS[i]
			var card: BoonData = null
			var lv := 0
			if bm != null and slot_idx < bm.slots.size() and bm.slots[slot_idx] != null:
				card = bm.slots[slot_idx].data
				if card != null:
					lv = bm.get_boon_level(card.id)
			_slot_states.append({
				"slot": slot_idx,
				"equipped": card != null,
				"boon_id": card.id if card != null else "",
				"sin": int(card.sin) if card != null else -1,
				"rarity": int(card.rarity) if card != null else -1,
				"level": lv,
				"card": card,
			})
		if bm != null:
			_aux_count = bm.traits.size()
			for entry in bm.traits:
				var trait_card: BoonData = entry as BoonData
				if trait_card == null and entry != null and "data" in entry:
					trait_card = entry.get("data") as BoonData
				if trait_card != null and trait_card.rarity == BoonData.Rarity.DUAL:
					_has_dual = true
					break
			if not _has_dual:
				for st in _slot_states:
					if int(st["rarity"]) == int(BoonData.Rarity.DUAL):
						_has_dual = true
						break
	_sync_keepsake()
	queue_redraw()


func _sync_keepsake() -> void:
	var kid := ""
	var rank := 0
	if mode == Mode.COMBAT and RunDirector != null and RunDirector.active:
		kid = RunDirector.active_keepsake_id()
		rank = RunDirector.active_keepsake_rank()
	if kid.is_empty() and MetaProgression != null:
		kid = MetaProgression.equipped_keepsake
	if not kid.is_empty() and KeepsakeCatalog.is_valid(kid):
		var unlocked := MetaProgression == null or MetaProgression.is_keepsake_unlocked(kid)
		_keepsake_id = kid
		_keepsake_unlocked = unlocked
		if rank <= 0 and MetaProgression != null:
			rank = MetaProgression.keepsake_rank(kid)
		_keepsake_rank = clampi(rank, KeepsakeCatalog.MIN_RANK, KeepsakeCatalog.MAX_RANK)
	else:
		_keepsake_id = ""
		_keepsake_unlocked = false
		_keepsake_rank = 0


func _bind_meta_signals() -> void:
	if _signals_bound or MetaProgression == null:
		return
	if not MetaProgression.changed.is_connected(refresh):
		MetaProgression.changed.connect(refresh)
	if not MetaProgression.keepsake_equipped_changed.is_connected(_on_keepsake_changed):
		MetaProgression.keepsake_equipped_changed.connect(_on_keepsake_changed)
	if not MetaProgression.keepsake_ranked_up.is_connected(_on_keepsake_ranked):
		MetaProgression.keepsake_ranked_up.connect(_on_keepsake_ranked)
	_signals_bound = true


func _unbind_meta_signals() -> void:
	if not _signals_bound or MetaProgression == null:
		return
	if MetaProgression.changed.is_connected(refresh):
		MetaProgression.changed.disconnect(refresh)
	if MetaProgression.keepsake_equipped_changed.is_connected(_on_keepsake_changed):
		MetaProgression.keepsake_equipped_changed.disconnect(_on_keepsake_changed)
	if MetaProgression.keepsake_ranked_up.is_connected(_on_keepsake_ranked):
		MetaProgression.keepsake_ranked_up.disconnect(_on_keepsake_ranked)
	_signals_bound = false


func _unbind_player_signals() -> void:
	if is_instance_valid(_player) and _player.boons != null:
		if _player.boons.changed.is_connected(refresh):
			_player.boons.changed.disconnect(refresh)


func _on_keepsake_changed(_id: String) -> void:
	refresh()


func _on_keepsake_ranked(_id: String, _rank: int) -> void:
	refresh()


func _rarity_rim_color(rarity: int, sin_accent: Color) -> Color:
	match rarity:
		BoonData.Rarity.RARE:
			return Color("6ea6e8")
		BoonData.Rarity.EPIC:
			return Color("b47ef0")
		BoonData.Rarity.LEGENDARY:
			return Color("f0c45c")
		BoonData.Rarity.DUAL:
			return RIM_DUAL
		_:
			return sin_accent.lerp(RIM_GOLD_BRIGHT, 0.35)


func _diamond_points(center: Vector2, half: float) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(0.0, -half),
		center + Vector2(half, 0.0),
		center + Vector2(0.0, half),
		center + Vector2(-half, 0.0),
	])


func _draw_closed_outline(pts: PackedVector2Array, color: Color, width: float) -> void:
	if pts.size() < 2:
		return
	var loop := pts.duplicate()
	loop.append(pts[0])
	draw_polyline(loop, color, width, true)


func _draw() -> void:
	if mode == Mode.HUB:
		if has_visible_keepsake():
			var hub_center := Vector2(RAIL_CENTER_X, size.y * 0.5)
			_draw_keepsake_slot(hub_center)
		return

	# Vertical spine hairline joining the 4 core diamonds softly
	var top_y := TOP_PADDING
	var last_core_y := top_y + float(BoonData.CORE_SLOTS.size() - 1) * SLOT_STEP
	draw_line(
		Vector2(RAIL_CENTER_X, top_y - SLOT_HALF - 4.0),
		Vector2(RAIL_CENTER_X, last_core_y + SLOT_HALF + 4.0),
		Color(0.56, 0.49, 0.36, 0.28),
		1.2,
		true
	)

	# 4 core boon diamond slots
	for i in _slot_states.size():
		var st := _slot_states[i]
		var center := Vector2(RAIL_CENTER_X, top_y + float(i) * SLOT_STEP)
		_draw_core_slot(center, st)

	# Side "+N" diamond for auxiliary/trait/dual boons
	if _aux_count > 0:
		_draw_aux_diamond(Vector2(RAIL_CENTER_X, top_y) + SIDE_BADGE_OFFSET)

	var cursor_y := last_core_y + SLOT_HALF
	# Bottom Keepsake crest + star rating
	if has_visible_keepsake():
		var sep_y := cursor_y + 8.0
		var sep_pts := _diamond_points(Vector2(RAIL_CENTER_X, sep_y), 3.0)
		draw_colored_polygon(sep_pts, RIM_GOLD_MUTED)
		var ks_center := Vector2(RAIL_CENTER_X, sep_y + KEEPSAKE_GAP + KEEPSAKE_HALF * 0.65)
		_draw_keepsake_slot(ks_center)
		cursor_y = ks_center.y + KEEPSAKE_HALF + 16.0
	else:
		cursor_y += 10.0

	# Quiet [Tab] inspector hint
	var tab_key := KeyHint.of("inspect_build") if InputMap.has_action("inspect_build") else "Tab"
	var tab_font := EditorialStyle.font_mono(700, 1)
	var tab_text := "[%s]" % tab_key
	var tab_w := tab_font.get_string_size(tab_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	CrystalStyle.draw_engraved_text(
		self,
		tab_font,
		Vector2(RAIL_CENTER_X - tab_w * 0.5, cursor_y + 11.0),
		tab_text,
		10,
		TAB_HINT_COLOR
	)


func _draw_core_slot(center: Vector2, st: Dictionary) -> void:
	var card: BoonData = st["card"] as BoonData
	var equipped := bool(st["equipped"]) and card != null
	var outer := _diamond_points(center, SLOT_HALF)
	var inner := _diamond_points(center, SLOT_HALF - 2.6)

	# Grounded drop shadow
	draw_colored_polygon(_diamond_points(center + Vector2(0.0, 2.5), SLOT_HALF + 1.0), Color(0.0, 0.0, 0.0, 0.52))

	if equipped:
		var sin_col := CrystalStyle.sin_accent(card.sin)
		var rim_col := _rarity_rim_color(int(card.rarity), sin_col)
		var fill_col := OBSIDIAN_LIT_BASE.lerp(sin_col, 0.34)
		draw_colored_polygon(outer, Color(0.015, 0.018, 0.025, 0.94))
		draw_colored_polygon(inner, fill_col)
		# Top-left obsidian facet sheen
		var sheen := PackedVector2Array([
			center + Vector2(0.0, -(SLOT_HALF - 2.6)),
			center + Vector2(SLOT_HALF - 2.6, 0.0),
			center,
			center + Vector2(-(SLOT_HALF - 2.6), 0.0),
		])
		draw_colored_polygon(sheen, Color(sin_col.r, sin_col.g, sin_col.b, 0.16))
		_draw_closed_outline(outer, rim_col, 2.0 if int(card.rarity) >= int(BoonData.Rarity.EPIC) else 1.6)
		if int(card.rarity) == int(BoonData.Rarity.DUAL):
			_draw_closed_outline(_diamond_points(center, SLOT_HALF - 3.8), Color(RIM_DUAL.r, RIM_DUAL.g, RIM_DUAL.b, 0.65), 1.0)
		else:
			_draw_closed_outline(inner, Color(rim_col.r, rim_col.g, rim_col.b, 0.36), 1.0)

		var tex := BoonIdentity.icon(card)
		if tex != null:
			var icon_rect := Rect2(center - Vector2(10.5, 10.5), Vector2(21.0, 21.0))
			draw_texture_rect(tex, Rect2(icon_rect.position + Vector2(0.0, 1.5), icon_rect.size), false, Color(0.0, 0.0, 0.0, 0.62))
			draw_texture_rect(tex, icon_rect, false, Color(0.98, 0.97, 0.94, 0.98))

		var lv := int(st["level"])
		if lv > 1:
			var lv_font := EditorialStyle.font_mono(800)
			var lv_text := str(lv)
			var lv_pos := center + Vector2(SLOT_HALF - 6.0, SLOT_HALF - 2.0)
			CrystalStyle.draw_engraved_text(self, lv_font, lv_pos, lv_text, 11, RIM_GOLD_BRIGHT,
				CrystalStyle.TEXT_DROP_SHADOW, CrystalStyle.TEXT_ETCH_HI, HORIZONTAL_ALIGNMENT_LEFT, -1.0, true)
	else:
		draw_colored_polygon(outer, OBSIDIAN_UNLIT)
		_draw_closed_outline(outer, RIM_GOLD_MUTED, 1.3)
		_draw_closed_outline(inner, Color(0.32, 0.36, 0.44, 0.30), 0.9)
		_draw_slot_silhouette(center, int(st["slot"]))


func _draw_slot_silhouette(center: Vector2, slot_idx: int) -> void:
	match slot_idx:
		BoonData.Slot.GUN:
			# Minimal crisp pistol/reticle silhouette
			draw_arc(center, 6.2, 0.0, TAU, 20, UNLIT_ICON_TINT, 1.4, true)
			draw_line(center + Vector2(-9.5, 0.0), center + Vector2(-4.0, 0.0), UNLIT_ICON_TINT, 1.3, true)
			draw_line(center + Vector2(4.0, 0.0), center + Vector2(9.5, 0.0), UNLIT_ICON_TINT, 1.3, true)
			draw_line(center + Vector2(0.0, -9.5), center + Vector2(0.0, -4.0), UNLIT_ICON_TINT, 1.3, true)
			draw_line(center + Vector2(0.0, 4.0), center + Vector2(0.0, 9.5), UNLIT_ICON_TINT, 1.3, true)
			draw_circle(center, 1.5, UNLIT_ICON_TINT)
		BoonData.Slot.BLADE:
			# Minimal diagonal crystal blade
			var blade := PackedVector2Array([
				center + Vector2(7.5, -7.5),
				center + Vector2(3.0, 1.5),
				center + Vector2(-1.5, 3.0),
				center + Vector2(-1.5, -1.5),
			])
			draw_colored_polygon(blade, UNLIT_ICON_TINT)
			draw_line(center + Vector2(-4.5, 1.5), center + Vector2(-1.5, 4.5), UNLIT_ICON_TINT, 1.8, true)
			draw_line(center + Vector2(-3.0, 3.0), center + Vector2(-7.5, 7.5), UNLIT_ICON_TINT, 2.0, true)
		BoonData.Slot.DASH:
			if _dash_tex == null:
				_dash_tex = CrystalIconBadge.icon_texture("dash_wing")
			if _dash_tex != null:
				var r := Rect2(center - Vector2(9.0, 9.0), Vector2(18.0, 18.0))
				draw_texture_rect(_dash_tex, r, false, Color(0.75, 0.80, 0.88, 0.34))
			else:
				draw_line(center + Vector2(-6.0, 3.0), center + Vector2(6.0, -3.0), UNLIT_ICON_TINT, 1.8, true)
		BoonData.Slot.PULSE:
			var r := Rect2(center - Vector2(8.5, 8.5), Vector2(17.0, 17.0))
			draw_texture_rect(PULSE_SILHOUETTE, r, false, UNLIT_ICON_TINT)


func _draw_aux_diamond(center: Vector2) -> void:
	var outer := _diamond_points(center, SIDE_BADGE_HALF)
	var rim := RIM_DUAL if _has_dual else RIM_GOLD_BRIGHT
	draw_colored_polygon(_diamond_points(center + Vector2(0.0, 2.0), SIDE_BADGE_HALF + 0.8), Color(0.0, 0.0, 0.0, 0.50))
	draw_colored_polygon(outer, Color(0.032, 0.038, 0.050, 0.82))
	_draw_closed_outline(outer, Color(rim.r, rim.g, rim.b, 0.85), 1.4)
	var font := EditorialStyle.font_mono(800)
	var txt := "+%d" % _aux_count
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	CrystalStyle.draw_engraved_text(
		self,
		font,
		Vector2(center.x - w * 0.5, center.y + 4.8),
		txt,
		13,
		RIM_DUAL if _has_dual else CrystalStyle.TEXT_PRIMARY,
		CrystalStyle.TEXT_DROP_SHADOW,
		CrystalStyle.TEXT_ETCH_HI,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		true
	)


func _draw_keepsake_slot(center: Vector2) -> void:
	var accent := KeepsakeCatalog.accent_color(_keepsake_id)
	var outer := _diamond_points(center, KEEPSAKE_HALF)
	var inner := _diamond_points(center, KEEPSAKE_HALF - 2.6)
	draw_colored_polygon(_diamond_points(center + Vector2(0.0, 2.5), KEEPSAKE_HALF + 1.0), Color(0.0, 0.0, 0.0, 0.54))
	draw_colored_polygon(outer, Color(0.018, 0.021, 0.028, 0.92))
	draw_colored_polygon(inner, OBSIDIAN_LIT_BASE.lerp(accent, 0.24))
	_draw_closed_outline(outer, RIM_GOLD_BRIGHT, 1.7)
	_draw_closed_outline(inner, Color(accent.r, accent.g, accent.b, 0.50), 1.0)
	_draw_keepsake_glyph(center, KEEPSAKE_HALF * 0.56, accent)

	# 3-star rank pips directly beneath the keepsake diamond
	var star_y := center.y + KEEPSAKE_HALF + 8.5
	var star_gap := 10.5
	for s in 3:
		var sx := center.x + float(s - 1) * star_gap
		var lit := s < _keepsake_rank
		_draw_mini_star(Vector2(sx, star_y), 4.2 if lit else 3.5, STAR_LIT if lit else STAR_DIM, lit)


func _draw_mini_star(center: Vector2, radius: float, color: Color, filled: bool) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var ang := -PI * 0.5 + float(i) * TAU / 10.0
		var r := radius if (i % 2 == 0) else radius * 0.44
		pts.append(center + Vector2(cos(ang), sin(ang)) * r)
	var shadow_pts := PackedVector2Array()
	for p in pts:
		shadow_pts.append(p + Vector2(0.0, 1.2))
	draw_colored_polygon(shadow_pts, Color(0.0, 0.0, 0.0, 0.65))
	if filled:
		draw_colored_polygon(pts, color)
		_draw_closed_outline(pts, Color(0.05, 0.04, 0.02, 0.72), 0.8)
	else:
		draw_colored_polygon(pts, Color(0.04, 0.045, 0.055, 0.72))
		_draw_closed_outline(pts, color, 1.0)


func _draw_keepsake_glyph(c: Vector2, r: float, accent: Color) -> void:
	var metal := RIM_GOLD_BRIGHT
	var hi := Color(1.0, 0.98, 0.94, 0.82)
	match KeepsakeCatalog.icon_kind(_keepsake_id):
		"gear":
			for i in 8:
				var ang := float(i) * TAU / 8.0
				draw_line(c + Vector2(cos(ang), sin(ang)) * (r * 0.45),
					c + Vector2(cos(ang), sin(ang)) * (r * 0.82), metal, 1.9, true)
			draw_arc(c, r * 0.48, 0.0, TAU, 20, metal, 1.7, true)
			draw_colored_polygon(_diamond_points(c, r * 0.28), accent)
		"monocle":
			draw_circle(c + Vector2(-r * 0.08, -r * 0.06), r * 0.48, Color(accent.r, accent.g, accent.b, 0.45))
			draw_arc(c + Vector2(-r * 0.08, -r * 0.06), r * 0.50, 0.0, TAU, 20, metal, 1.7, true)
			draw_line(c + Vector2(-r * 0.42, -r * 0.22), c + Vector2(r * 0.28, r * 0.16), hi, 1.4, true)
			draw_line(c + Vector2(r * 0.34, r * 0.22), c + Vector2(r * 0.66, r * 0.72), metal, 1.8, true)
		"newsprint":
			var page := Rect2(c - Vector2(r * 0.58, r * 0.50), Vector2(r * 1.16, r * 1.0))
			draw_rect(page, Color(0.11, 0.13, 0.17, 0.95), true)
			draw_rect(page, metal, false, 1.3)
			draw_line(c + Vector2(-r * 0.38, -r * 0.18), c + Vector2(r * 0.38, -r * 0.18), accent, 1.6, true)
			draw_line(c + Vector2(-r * 0.38, r * 0.08), c + Vector2(r * 0.38, r * 0.08), accent, 1.4, true)
			draw_line(c + Vector2(-r * 0.38, r * 0.30), c + Vector2(r * 0.18, r * 0.30), hi, 1.2, true)
		"boat":
			var hull := PackedVector2Array([
				c + Vector2(-r * 0.76, r * 0.16),
				c + Vector2(r * 0.76, r * 0.16),
				c + Vector2(r * 0.46, r * 0.56),
				c + Vector2(-r * 0.46, r * 0.56),
			])
			var sail := PackedVector2Array([
				c + Vector2(0.0, -r * 0.72),
				c + Vector2(r * 0.44, r * 0.12),
				c + Vector2(-r * 0.44, r * 0.12),
			])
			draw_colored_polygon(hull, Color(0.14, 0.18, 0.24, 0.96))
			draw_colored_polygon(sail, accent)
			_draw_closed_outline(hull, metal, 1.4)
			_draw_closed_outline(sail, hi, 1.2)
		"emblem":
			var crown := PackedVector2Array([
				c + Vector2(-r * 0.66, r * 0.42),
				c + Vector2(-r * 0.72, -r * 0.24),
				c + Vector2(-r * 0.28, r * 0.04),
				c + Vector2(0.0, -r * 0.68),
				c + Vector2(r * 0.28, r * 0.04),
				c + Vector2(r * 0.72, -r * 0.24),
				c + Vector2(r * 0.66, r * 0.42),
			])
			draw_colored_polygon(crown, accent)
			_draw_closed_outline(crown, hi, 1.4)
			draw_line(c + Vector2(-r * 0.56, r * 0.56), c + Vector2(r * 0.56, r * 0.56), metal, 1.8, true)
		"hourglass":
			var top_t := PackedVector2Array([c + Vector2(-r * 0.48, -r * 0.56), c + Vector2(r * 0.48, -r * 0.56), c])
			var bot_t := PackedVector2Array([c, c + Vector2(r * 0.48, r * 0.56), c + Vector2(-r * 0.48, r * 0.56)])
			draw_colored_polygon(top_t, Color(accent.r, accent.g, accent.b, 0.85))
			draw_colored_polygon(bot_t, Color(accent.r, accent.g, accent.b, 0.55))
			_draw_closed_outline(top_t, metal, 1.3)
			_draw_closed_outline(bot_t, metal, 1.3)
			draw_line(c + Vector2(-r * 0.58, -r * 0.62), c + Vector2(r * 0.58, -r * 0.62), metal, 2.0, true)
			draw_line(c + Vector2(-r * 0.58, r * 0.62), c + Vector2(r * 0.58, r * 0.62), metal, 2.0, true)
		"pebble":
			var gem := PackedVector2Array([
				c + Vector2(0.0, -r * 0.72),
				c + Vector2(r * 0.58, -r * 0.08),
				c + Vector2(r * 0.36, r * 0.62),
				c + Vector2(-r * 0.36, r * 0.62),
				c + Vector2(-r * 0.58, -r * 0.08),
			])
			draw_colored_polygon(gem, accent)
			_draw_closed_outline(gem, hi, 1.4)
			draw_line(c + Vector2(-r * 0.42, -r * 0.04), c + Vector2(r * 0.42, r * 0.14), metal, 1.4, true)
		"watch":
			draw_circle(c + Vector2(0.0, r * 0.08), r * 0.58, Color(0.10, 0.13, 0.18, 0.96))
			draw_arc(c + Vector2(0.0, r * 0.08), r * 0.60, 0.0, TAU, 22, metal, 1.8, true)
			draw_line(c + Vector2(0.0, -r * 0.52), c + Vector2(0.0, -r * 0.78), metal, 2.0, true)
			draw_line(c + Vector2(0.0, r * 0.08), c + Vector2(0.0, -r * 0.30), accent, 1.8, true)
			draw_line(c + Vector2(0.0, r * 0.08), c + Vector2(r * 0.34, r * 0.08), hi, 1.6, true)
		_:
			draw_colored_polygon(_diamond_points(c, r * 0.55), accent)
