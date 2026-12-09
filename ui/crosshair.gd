class_name Crosshair
extends Control
## Crosshair with four selectable styles tuned to V3 honed matte obsidian palette.
## The dot is what you headshot with; focused ADS renders a precision crystal diamond.

enum Style { CROSS, CROSS_DOT, DOT, RING }

@export var style := Style.CROSS_DOT
@export var line_length := 5.0
@export var thickness := 1.5
@export var color := Color(0.92, 0.91, 0.88, 0.92)
## Side of the centre dot, and the width of the dark outline around it (pixels).
@export var dot_size := 3.0
@export var outline := 1.0
## Smallest and largest gap that is ever drawn.
@export var min_gap := 2.0
@export var max_gap := 24.0

## The spread projected onto the screen in pixels, set by the HUD every frame.
var gap := 2.0
var show_lines := true
var focused := false
var overheated := false
var overheat_fraction := 0.0
var thermal_warning := 0.0
var spin_charge := 0.0
var spin_ready := false
## How many times each part has been drawn (tests read these).
var dot_draws := 0
var line_draws := 0
var ring_draws := 0

const OUTLINE_COLOR := Color(0.012, 0.015, 0.022, 0.88)
const THERMAL_OVERHEAT_COLOR := Color("e05852")
const THERMAL_WARN_COLOR := Color("e6a054")
const THERMAL_ARC_RADIUS := 13.5
const RING_RADIUS := 9.0
const RING_BASE_LENGTH := 5.0


## Syncs thermal warning / overheat cooldown ring from a weapon without mutating it.
func sync_weapon_thermal(weapon: Weapon) -> void:
	if weapon == null:
		overheated = false
		overheat_fraction = 0.0
		thermal_warning = 0.0
		spin_charge = 0.0
		spin_ready = false
		return
	overheated = weapon.is_overheated()
	overheat_fraction = weapon.get_overheat_cooldown_fraction()
	thermal_warning = weapon.get_beam_overheat_pressure() \
		if (weapon.data != null and weapon.data.is_beam) else 0.0
	if weapon.data != null and weapon.data.spin_up_time > 0.0:
		spin_charge = clampf(weapon.get_spin_progress(), 0.0, 1.0)
		spin_ready = weapon.is_spun_up() and spin_charge >= 0.99
	else:
		spin_charge = 0.0
		spin_ready = false


## The gap that is actually drawn.
func drawn_gap() -> float:
	return clampf(gap, min_gap, max_gap)


func _draw() -> void:
	var c := size * 0.5
	if focused:
		var diamond := PackedVector2Array([c + Vector2(0, -4.5), c + Vector2(4.5, 0),
			c + Vector2(0, 4.5), c + Vector2(-4.5, 0), c + Vector2(0, -4.5)])
		draw_polyline(diamond, OUTLINE_COLOR, thickness + 2.0, true)
		draw_polyline(diamond, color, thickness, true)
		var accent := Color(CrystalStyle.CROSSHAIR_ACCENT.r, CrystalStyle.CROSSHAIR_ACCENT.g, CrystalStyle.CROSSHAIR_ACCENT.b, 0.72)
		for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + dir * 7.0, c + dir * 10.0, OUTLINE_COLOR, 2.4, true)
			draw_line(c + dir * 7.0, c + dir * 10.0, accent, 1.1, true)
	else:
		match style:
			Style.CROSS:
				if show_lines:
					_draw_lines(c)
				else:
					_draw_dot(c)
			Style.CROSS_DOT:
				if show_lines:
					_draw_lines(c)
				_draw_dot(c)
			Style.DOT:
				_draw_dot(c)
			Style.RING:
				_draw_ring(c)
	_draw_thermal_arcs(c)


func _draw_thermal_arcs(c: Vector2) -> void:
	if overheated:
		var frac := clampf(overheat_fraction, 0.0, 1.0)
		if frac > 0.005:
			var start := -PI * 0.5
			var end := start + frac * TAU
			var pts := maxi(12, int(ceilf(48.0 * frac)))
			draw_arc(c, THERMAL_ARC_RADIUS, start, end, pts, OUTLINE_COLOR, 4.0, true)
			draw_arc(c, THERMAL_ARC_RADIUS, start, end, pts, THERMAL_OVERHEAT_COLOR, 2.0, true)
		return
	var warn := clampf(thermal_warning, 0.0, 1.0)
	if warn > 0.02:
		var half_span := lerpf(0.18, 0.85, warn)
		var col := THERMAL_WARN_COLOR.lerp(THERMAL_OVERHEAT_COLOR, warn)
		col.a = lerpf(0.55, 0.92, warn)
		var pts := maxi(8, int(ceilf(24.0 * half_span / PI)))
		draw_arc(c, THERMAL_ARC_RADIUS, -half_span, half_span, pts, OUTLINE_COLOR, 3.6, true)
		draw_arc(c, THERMAL_ARC_RADIUS, -half_span, half_span, pts, col, 1.8, true)
		draw_arc(c, THERMAL_ARC_RADIUS, PI - half_span, PI + half_span, pts, OUTLINE_COLOR, 3.6, true)
		draw_arc(c, THERMAL_ARC_RADIUS, PI - half_span, PI + half_span, pts, col, 1.8, true)
		return
	var spin := clampf(spin_charge, 0.0, 1.0)
	if spin > 0.02:
		var half_span := lerpf(0.14, 0.62, spin)
		var base_col := Color(CrystalStyle.CROSSHAIR_ACCENT.r, CrystalStyle.CROSSHAIR_ACCENT.g, CrystalStyle.CROSSHAIR_ACCENT.b, 1.0)
		var col := base_col.lerp(Color(0.76, 0.92, 0.98, 1.0), 0.35 if spin_ready else 0.12 * spin)
		col.a = lerpf(0.36, 0.80, spin)
		var pts := maxi(8, int(ceilf(24.0 * half_span / PI)))
		draw_arc(c, THERMAL_ARC_RADIUS, -half_span, half_span, pts, OUTLINE_COLOR, 3.2, true)
		draw_arc(c, THERMAL_ARC_RADIUS, -half_span, half_span, pts, col, 1.6, true)
		draw_arc(c, THERMAL_ARC_RADIUS, PI - half_span, PI + half_span, pts, OUTLINE_COLOR, 3.2, true)
		draw_arc(c, THERMAL_ARC_RADIUS, PI - half_span, PI + half_span, pts, col, 1.6, true)


func _draw_lines(c: Vector2) -> void:
	line_draws += 1
	var g := drawn_gap()
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var near := c + dir * g
		var far := c + dir * (g + line_length)
		var line := Rect2(near, Vector2.ZERO).expand(far).grow_individual(
			thickness * 0.5 * absf(dir.y), thickness * 0.5 * absf(dir.x),
			thickness * 0.5 * absf(dir.y), thickness * 0.5 * absf(dir.x))
		draw_rect(line.grow(outline), OUTLINE_COLOR)
		draw_rect(line, color)


func _draw_dot(c: Vector2) -> void:
	dot_draws += 1
	var dot := Rect2((c - Vector2.ONE * dot_size * 0.5).round(), Vector2.ONE * dot_size)
	draw_rect(dot.grow(outline), OUTLINE_COLOR)
	draw_rect(dot, color)


func _draw_ring(c: Vector2) -> void:
	ring_draws += 1
	var radius := maxf(RING_RADIUS * line_length / RING_BASE_LENGTH, drawn_gap() + thickness)
	draw_arc(c, radius, 0.0, TAU, 48, OUTLINE_COLOR, thickness + outline * 2.0, true)
	draw_arc(c, radius, 0.0, TAU, 48, color, thickness, true)
