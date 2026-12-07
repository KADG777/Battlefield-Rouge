class_name MindDustBadge
extends Control
## Top-right combat HUD badge for in-run soft currency (Mind Dust) with a
## silver-white particle palette and lightweight floating "+N" delta feedback.
## Read-only consumer of RunDirector / RunState signals (see ARCHITECTURE.md).

const PANEL_BG := Color(0.075, 0.09, 0.12, 0.88)
const PANEL_BORDER := Color(0.82, 0.88, 0.96, 0.72)
const PANEL_SHADOW := Color(0.03, 0.04, 0.06, 0.52)
const SILVER_CORE := Color(0.95, 0.97, 1.0, 1.0)
const SILVER_MIST := Color(0.76, 0.83, 0.92, 0.94)
const SILVER_GLOW := Color(0.86, 0.93, 1.0, 0.45)
const SPEND_TINT := Color(0.66, 0.72, 0.80, 0.90)
const POPUP_OUTLINE := Color(0.05, 0.065, 0.09, 0.92)

const POPUP_DURATION := 1.15
const POPUP_RISE := 10.0
const POPUP_LANE_STEP := 26.0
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


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	custom_minimum_size = Vector2(180, 40)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	_label_font = EditorialStyle.font_sans(600, 1)
	_mono_font = EditorialStyle.font_mono(800, 1)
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
	var rect := Rect2(Vector2.ZERO, Vector2(w, h))

	# Drop shadow and cold-carbon backing plaque.
	draw_rect(Rect2(Vector2(-3.0, 3.0), Vector2(w, h)), PANEL_SHADOW, true)
	draw_rect(rect, PANEL_BG, true)

	# Silver gain sheen on increment.
	if _pulse > 0.0:
		draw_rect(rect, Color(SILVER_GLOW.r, SILVER_GLOW.g, SILVER_GLOW.b, SILVER_GLOW.a * _pulse), true)

	# Left architectural silver bar and thin silver frame.
	var border_color := PANEL_BORDER.lerp(SILVER_CORE, _pulse * 0.7)
	draw_rect(Rect2(Vector2.ZERO, Vector2(3.0, h)), border_color, true)
	draw_rect(rect, border_color, false, 1.5)

	# Silver-white dust emblem (faceted diamond core + floating dust motes).
	_draw_dust_emblem(Vector2(21.0, h * 0.5))

	var sans := _label_font if _label_font != null else ThemeDB.fallback_font
	var mono := _mono_font if _mono_font != null else ThemeDB.fallback_font

	# Currency label.
	var label_baseline := h * 0.5 + 5.0
	draw_string(sans, Vector2(38.0, label_baseline), "思绪尘", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, SILVER_MIST)

	# Monospace numeric balance, right-aligned.
	var count_text := str(_amount)
	var count_size := 20 + int(round(_pulse * 2.0))
	var count_baseline := h * 0.5 + 7.0
	var count_color := SILVER_CORE if _pulse <= 0.0 else SILVER_CORE.lerp(Color.WHITE, _pulse)
	draw_string(mono, Vector2(88.0, count_baseline), count_text, HORIZONTAL_ALIGNMENT_RIGHT, w - 102.0, count_size, count_color)

	# Lightweight "+N" / "-N" floating silver delta popups below the badge.
	for entry in _popups:
		_draw_popup(entry, mono, w, h)


func _draw_dust_emblem(center: Vector2) -> void:
	var glow_r := 9.5 + _pulse * 3.0
	draw_circle(center, glow_r, Color(SILVER_GLOW.r, SILVER_GLOW.g, SILVER_GLOW.b, 0.16 + _pulse * 0.24))

	var radius := 6.0 + _pulse * 1.1
	var diamond := PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius * 0.78, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-radius * 0.78, 0.0),
	])
	draw_colored_polygon(diamond, SILVER_CORE)
	var inner := PackedVector2Array([
		center + Vector2(0.0, -radius * 0.45),
		center + Vector2(radius * 0.35, 0.0),
		center + Vector2(0.0, radius * 0.45),
		center + Vector2(-radius * 0.35, 0.0),
	])
	draw_colored_polygon(inner, Color(0.75, 0.85, 0.96, 0.85))

	# Three silver micro-particles orbiting gently around the core.
	var mote_offsets := [
		Vector2(-8.0, -6.5 + sin(_ambient_phase) * 1.2),
		Vector2(8.5, -5.0 + cos(_ambient_phase * 1.3) * 1.2),
		Vector2(6.5, 6.5 + sin(_ambient_phase * 0.9 + 1.4) * 1.1),
	]
	var mote_radii := [1.6, 1.3, 1.1]
	for i in mote_offsets.size():
		var alpha := 0.65 + 0.35 * (0.5 + 0.5 * sin(_ambient_phase + float(i) * 2.1))
		draw_circle(center + mote_offsets[i], mote_radii[i], Color(SILVER_CORE.r, SILVER_CORE.g, SILVER_CORE.b, alpha))


func _draw_popup(entry: Dictionary, font: Font, w: float, h: float) -> void:
	var elapsed := float(entry["elapsed"])
	var duration := maxf(float(entry["duration"]), 0.001)
	var t := clampf(elapsed / duration, 0.0, 1.0)
	var alpha := 1.0
	if elapsed < POPUP_FADE_IN:
		alpha = clampf(elapsed / POPUP_FADE_IN, 0.0, 1.0)
	elif duration - elapsed < POPUP_FADE_OUT:
		alpha = clampf((duration - elapsed) / POPUP_FADE_OUT, 0.0, 1.0)
	var pop_scale := lerpf(1.18, 1.0, clampf(t / 0.16, 0.0, 1.0))
	var lane := int(entry["lane"])
	var rise := POPUP_RISE * ease(t, 0.55)
	var baseline_y := h + 30.0 + float(lane) * POPUP_LANE_STEP - rise
	var text := str(entry["text"])
	var positive := bool(entry["positive"])
	var font_size := int(round(19.0 * pop_scale))
	var tint := SILVER_CORE if positive else SPEND_TINT
	var color := Color(tint.r, tint.g, tint.b, alpha)
	var outline := Color(POPUP_OUTLINE.r, POPUP_OUTLINE.g, POPUP_OUTLINE.b, alpha * 0.92)

	# Trailing silver dust motes next to positive "+N" popups.
	if positive:
		var text_w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_RIGHT, -1, font_size).x
		var anchor_x := w - 12.0 - text_w - 10.0
		var drift := t * 8.0
		draw_circle(Vector2(anchor_x - drift, baseline_y - 6.0 - drift * 0.4), 2.1, Color(SILVER_CORE.r, SILVER_CORE.g, SILVER_CORE.b, alpha * 0.95))
		draw_circle(Vector2(anchor_x - 5.0 - drift * 1.4, baseline_y - 2.0 + drift * 0.3), 1.4, Color(SILVER_MIST.r, SILVER_MIST.g, SILVER_MIST.b, alpha * 0.78))

	draw_string_outline(font, Vector2(0.0, baseline_y), text, HORIZONTAL_ALIGNMENT_RIGHT, w - 12.0, font_size, 5, outline)
	draw_string(font, Vector2(0.0, baseline_y), text, HORIZONTAL_ALIGNMENT_RIGHT, w - 12.0, font_size, color)
