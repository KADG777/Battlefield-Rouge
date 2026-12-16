class_name MindDustBadge
extends Control
## Frameless Hades-style bottom-right combat HUD readout for in-run soft currency
## (Mind Dust): bold black-outlined count + 3D-baked mind_dust.png coin icon on
## the right, with inline golden "+N" gain feedback immediately to its left.
## Read-only consumer of RunDirector / RunState signals (see ARCHITECTURE.md).

const GOLD_CORE := Color("f5cc6b")
const GOLD_MIST := Color("d6b474")
const GOLD_GLOW := Color(0.96, 0.76, 0.34, 0.38)
const SPEND_TINT := Color(0.74, 0.70, 0.62, 0.92)
const POPUP_OUTLINE := Color(0.014, 0.018, 0.026, 0.94)

const POPUP_DURATION := 1.25
const POPUP_RISE := 6.0
const POPUP_LANE_STEP := 22.0
const POPUP_FADE_IN := 0.10
const POPUP_FADE_OUT := 0.38
const PULSE_DURATION := 0.42
const MAX_POPUPS := 6

var _amount: int = 0
var _pulse: float = 0.0
var _ambient_phase: float = 0.0
var _popups: Array[Dictionary] = []
var _last_popup_text: String = ""
var _sources: Array[Object] = []
var _label_font: Font
var _mono_font: Font
var _coin_tex: Texture2D


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	custom_minimum_size = Vector2(196, 36)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	_label_font = EditorialStyle.font_sans(600, 1)
	_mono_font = EditorialStyle.font_mono(800, 1)
	_coin_tex = CrystalIconBadge.icon_texture("mind_dust")
	tooltip_text = "思绪尘（局内货币）"
	queue_redraw()


func _exit_tree() -> void:
	_unbind_sources()


func bind(primary: Object, secondary: Object = null) -> void:
	_unbind_sources()
	var initial := 0
	if primary != null:
		initial = maxi(0, int(primary.get("mind_dust")))
		_connect_source(primary)
	if secondary != null and secondary != primary:
		if initial == 0:
			var secondary_amount := maxi(0, int(secondary.get("mind_dust")))
			if secondary_amount > 0:
				initial = secondary_amount
		_connect_source(secondary)
	_amount = initial
	_popups.clear()
	_pulse = 0.0
	queue_redraw()


func displayed_amount() -> int:
	return _amount


func active_popup_count() -> int:
	return _popups.size()


func last_popup_text() -> String:
	return _last_popup_text


func step_animation(delta: float) -> void:
	if delta <= 0.0:
		return
	var dirty := false
	if _pulse > 0.0:
		_pulse = maxf(0.0, _pulse - delta / PULSE_DURATION)
		dirty = true
	if not _popups.is_empty():
		var alive: Array[Dictionary] = []
		for entry in _popups:
			var next_elapsed := float(entry["elapsed"]) + delta
			if next_elapsed < float(entry["duration"]):
				entry["elapsed"] = next_elapsed
				alive.append(entry)
		_popups = alive
		dirty = true
	var previous_step := int(floor(_ambient_phase * 12.0))
	_ambient_phase = fmod(_ambient_phase + delta * 1.6, TAU)
	if dirty or int(floor(_ambient_phase * 12.0)) != previous_step:
		queue_redraw()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	step_animation(delta)


func _connect_source(source: Object) -> void:
	if not is_instance_valid(source) or not source.has_signal("mind_dust_changed"):
		return
	var cb := Callable(self, "_on_mind_dust_changed")
	if not source.is_connected("mind_dust_changed", cb):
		source.connect("mind_dust_changed", cb)
	_sources.append(source)


func _unbind_sources() -> void:
	var cb := Callable(self, "_on_mind_dust_changed")
	for source in _sources:
		if is_instance_valid(source) and source.is_connected("mind_dust_changed", cb):
			source.disconnect("mind_dust_changed", cb)
	_sources.clear()


func _on_mind_dust_changed(amount: int, delta: int) -> void:
	_amount = maxi(0, amount)
	if delta > 0:
		_pulse = 1.0
		_push_popup("+%d" % delta, true)
	elif delta < 0:
		_push_popup("%d" % delta, false)
	elif _amount == 0:
		_popups.clear()
		_pulse = 0.0
	queue_redraw()


func _push_popup(text: String, positive: bool) -> void:
	var used_lanes := {}
	for entry in _popups:
		used_lanes[int(entry["lane"])] = true
	var lane := 0
	while used_lanes.has(lane):
		lane += 1
	if _popups.size() >= MAX_POPUPS:
		_popups.pop_front()
	_last_popup_text = text
	_popups.append({
		"text": text,
		"positive": positive,
		"elapsed": 0.0,
		"duration": POPUP_DURATION,
		"lane": lane,
	})


func _draw() -> void:
	var w := size.x if size.x > 1.0 else custom_minimum_size.x
	var h := size.y if size.y > 1.0 else custom_minimum_size.y

	var mono := _mono_font if _mono_font != null else ThemeDB.fallback_font
	var icon_center := Vector2(w - 15.0, h * 0.5)
	_draw_dust_emblem(icon_center)

	var count_text := str(_amount)
	var count_size := 26 + int(round(_pulse * 2.0))
	var count_w := mono.get_string_size(count_text, HORIZONTAL_ALIGNMENT_LEFT, -1, count_size).x
	var count_right := icon_center.x - 14.0 - 10.0
	var count_x := count_right - count_w
	var count_baseline := h * 0.5 + float(count_size) * 0.34
	var count_color := GOLD_CORE.lerp(Color("fff0b8"), _pulse * 0.65)
	CrystalStyle.draw_engraved_text(
		self, mono, Vector2(count_x, count_baseline),
		count_text, count_size, count_color, CrystalStyle.TEXT_DROP_SHADOW, CrystalStyle.TEXT_ETCH_HI,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, true
	)

	for entry in _popups:
		_draw_popup(entry, mono, count_x - 8.0, count_baseline)


func _draw_dust_emblem(center: Vector2) -> void:
	draw_circle(center + Vector2(0.0, 2.0), 13.0, Color(0.0, 0.0, 0.0, 0.44))
	if _pulse > 0.01:
		draw_circle(center, 14.0 + _pulse * 3.5, Color(GOLD_GLOW.r, GOLD_GLOW.g, GOLD_GLOW.b, _pulse * 0.30))
	if _coin_tex == null:
		_coin_tex = CrystalIconBadge.icon_texture("mind_dust")
	var icon_half := 14.0 + _pulse * 1.6
	if _coin_tex != null:
		var dst := Rect2(center - Vector2(icon_half, icon_half), Vector2(icon_half * 2.0, icon_half * 2.0))
		draw_texture_rect(_coin_tex, dst, false, Color.WHITE)
	else:
		var r := 7.0 + _pulse * 0.9
		CrystalStyle.draw_faceted_diamond(self, center, r * 0.82, r, GOLD_MIST, GOLD_CORE)


func _draw_popup(entry: Dictionary, font: Font, anchor_right_x: float, base_y: float) -> void:
	var elapsed := float(entry["elapsed"])
	var duration := maxf(float(entry["duration"]), 0.001)
	var t := clampf(elapsed / duration, 0.0, 1.0)
	var alpha := 1.0
	if elapsed < POPUP_FADE_IN:
		alpha = clampf(elapsed / POPUP_FADE_IN, 0.0, 1.0)
	elif duration - elapsed < POPUP_FADE_OUT:
		alpha = clampf((duration - elapsed) / POPUP_FADE_OUT, 0.0, 1.0)
	var pop_scale := lerpf(1.14, 1.0, clampf(t / 0.16, 0.0, 1.0))
	var lane := int(entry["lane"])
	var rise := POPUP_RISE * ease(t, 0.55)
	var baseline_y := base_y - float(lane) * POPUP_LANE_STEP - rise * 0.5
	var text := str(entry["text"])
	var positive := bool(entry["positive"])
	var font_size := int(round(18.0 * pop_scale))
	var text_w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var draw_x := anchor_right_x - text_w
	var tint := GOLD_CORE if positive else SPEND_TINT
	var color := Color(tint.r, tint.g, tint.b, alpha)
	var outline := Color(POPUP_OUTLINE.r, POPUP_OUTLINE.g, POPUP_OUTLINE.b, alpha * 0.94)
	draw_string_outline(font, Vector2(draw_x, baseline_y + 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0.0, 0.0, 0.0, alpha * 0.80))
	draw_string_outline(font, Vector2(draw_x, baseline_y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, outline)
	draw_string(font, Vector2(draw_x, baseline_y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
