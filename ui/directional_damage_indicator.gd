class_name DirectionalDamageIndicator
extends Control
## Faceted obsidian-crystal reticle-ring indicator for directional damage hits,
## untargeted omni-damage pulses, and off-screen ambush warnings (e.g. Sorrow Corroder).
## 0 rad = straight ahead (top of ring), +PI/2 = right, +/-PI = behind (bottom).

const LIFE := 0.88
const IMPACT_FLASH_SECONDS := 0.16
const OMNI_LIFE := 0.42
const MERGE_ARC_DEGREES := 20.0
const ARC_DEGREES := 38.0
const HEAVY_ARC_DEGREES := 48.0
const AMBUSH_ARC_DEGREES := 44.0
const RADIUS_FRACTION := 0.16
const AMBUSH_RADIUS_FRACTION := 0.195
const AMBUSH_SHOW_FOV_DEG := 44.0
const AMBUSH_HIDE_FOV_DEG := 36.0
const MAX_ENTRIES := 6
const MIN_ALPHA := 0.58
const FULL_ALPHA_DAMAGE := 22.0
const HEAVY_DAMAGE_FRACTION := 0.20

const OBSIDIAN_OUTLINE := Color(0.05, 0.01, 0.02, 0.92)
const ARC_CRIMSON := Color(0.96, 0.13, 0.15, 1.0)
const ARC_CRIMSON_HOT := Color(1.0, 0.62, 0.54, 1.0)
const ARC_HEAVY_SPLINTER := Color(1.0, 0.82, 0.76, 1.0)
const AMBUSH_DEFAULT_COLOR := Color(0.28, 0.88, 1.0, 1.0)
const AMBUSH_HIGHLIGHT := Color(0.86, 0.99, 1.0, 1.0)

var reduced_motion := false

var _player: Player
var _entries: Array[Dictionary] = []
var _ambush_warnings: Dictionary = {} # instance_id -> Dictionary
var _omni_pulse_left := 0.0
var _omni_pulse_peak := 0.0
var _pulse_time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not Events.ambush_warning.is_connected(_on_ambush_warning):
		Events.ambush_warning.connect(_on_ambush_warning)
	if not Events.ambush_warning_cleared.is_connected(_on_ambush_warning_cleared):
		Events.ambush_warning_cleared.connect(_on_ambush_warning_cleared)


func _exit_tree() -> void:
	if Events.ambush_warning.is_connected(_on_ambush_warning):
		Events.ambush_warning.disconnect(_on_ambush_warning)
	if Events.ambush_warning_cleared.is_connected(_on_ambush_warning_cleared):
		Events.ambush_warning_cleared.disconnect(_on_ambush_warning_cleared)
	clear()


## The HUD calls this once; the player is only read, never changed.
func setup(player: Player) -> void:
	_player = player


## 0 = straight ahead (top of the circle), +PI/2 = right, +/-PI = behind.
func add_hit(source: Node3D, damage: float) -> void:
	if _player == null or not is_instance_valid(source) or damage <= 0.0:
		return
	if _warnings_suppressed():
		return
	var max_hp := maxf(_player.health.max_health, 1.0) if _player.health != null else 100.0
	var is_heavy := damage >= max_hp * HEAVY_DAMAGE_FRACTION or damage >= FULL_ALPHA_DAMAGE
	var point := source.global_position
	var angle := _angle_to(point)
	for entry in _entries:
		var other: Vector3 = entry["position"]
		if absf(wrapf(angle - _angle_to(other), -PI, PI)) <= deg_to_rad(MERGE_ARC_DEGREES):
			entry["position"] = point
			entry["damage"] = maxf(float(entry["damage"]), damage)
			entry["life"] = LIFE
			entry["age"] = 0.0
			entry["heavy"] = bool(entry["heavy"]) or is_heavy
			queue_redraw()
			return
	if _entries.size() >= MAX_ENTRIES:
		_entries.pop_front()
	_entries.append({
		"position": point,
		"damage": damage,
		"life": LIFE,
		"age": 0.0,
		"heavy": is_heavy,
	})
	queue_redraw()


## Non-directional fallback pulse for damage with source == null (DoT, void, fall).
## Never adds a directional entry or mispoints at a fake bearing.
func add_untargeted_hit(damage: float) -> void:
	if _player == null or damage <= 0.0 or _warnings_suppressed():
		return
	var max_hp := maxf(_player.health.max_health, 1.0) if _player.health != null else 100.0
	var peak := clampf(0.45 + 1.4 * damage / max_hp, 0.45, 0.92)
	_omni_pulse_peak = maxf(_omni_pulse_peak * (_omni_pulse_left / OMNI_LIFE), peak)
	_omni_pulse_left = OMNI_LIFE
	queue_redraw()


func add_ambush_warning(source: Node3D, world_position: Vector3, duration: float, color: Color = AMBUSH_DEFAULT_COLOR) -> void:
	if _player == null or not is_instance_valid(source) or duration <= 0.0:
		return
	if _warnings_suppressed():
		return
	var key := source.get_instance_id()
	var angle := _angle_to(world_position)
	var offscreen := absf(angle) >= deg_to_rad(AMBUSH_HIDE_FOV_DEG)
	_ambush_warnings[key] = {
		"source": weakref(source),
		"position": world_position,
		"life": duration,
		"max_life": duration,
		"color": color,
		"offscreen": offscreen,
	}
	queue_redraw()


func clear_ambush_warning(source: Node3D) -> void:
	if source == null:
		return
	var key := source.get_instance_id()
	if _ambush_warnings.erase(key):
		queue_redraw()


func _on_ambush_warning(source: Node3D, world_position: Vector3, duration: float, color: Color) -> void:
	add_ambush_warning(source, world_position, duration, color)


func _on_ambush_warning_cleared(source: Node3D) -> void:
	clear_ambush_warning(source)


## Direction of each stored hit in the player's frame, for tests and proofs.
func entry_angle(index: int) -> float:
	if index < 0 or index >= _entries.size():
		return 0.0
	var point: Vector3 = _entries[index]["position"]
	return _angle_to(point)


func entry_count() -> int:
	return _entries.size()


func ambush_count() -> int:
	return _ambush_warnings.size()


func visible_ambush_count() -> int:
	var count := 0
	for entry: Dictionary in _ambush_warnings.values():
		if bool(entry.get("offscreen", false)):
			count += 1
	return count


func active_ambush_angles() -> Array[float]:
	var angles: Array[float] = []
	for entry: Dictionary in _ambush_warnings.values():
		if bool(entry.get("offscreen", false)):
			angles.append(_angle_to(entry["position"] as Vector3))
	return angles


func omni_pulse_alpha() -> float:
	if _omni_pulse_left <= 0.0:
		return 0.0
	return _omni_pulse_peak * clampf(_omni_pulse_left / OMNI_LIFE, 0.0, 1.0)


func clear() -> void:
	_entries.clear()
	_ambush_warnings.clear()
	_omni_pulse_left = 0.0
	_omni_pulse_peak = 0.0
	queue_redraw()


func _warnings_suppressed() -> bool:
	return _player != null and _player.realm_effects != null and not _player.realm_effects.warnings_enabled


func _process(delta: float) -> void:
	_pulse_time += delta
	if _warnings_suppressed():
		if not _entries.is_empty() or not _ambush_warnings.is_empty() or _omni_pulse_left > 0.0:
			clear()
		return
	var dirty := false
	if not _entries.is_empty():
		dirty = true
		for index in range(_entries.size() - 1, -1, -1):
			var entry := _entries[index]
			entry["life"] = float(entry["life"]) - delta
			entry["age"] = float(entry["age"]) + delta
			if float(entry["life"]) <= 0.0:
				_entries.remove_at(index)
	if _omni_pulse_left > 0.0:
		dirty = true
		_omni_pulse_left = maxf(0.0, _omni_pulse_left - delta)
		if _omni_pulse_left <= 0.0:
			_omni_pulse_peak = 0.0
	if not _ambush_warnings.is_empty():
		dirty = true
		var expired: Array = []
		for key in _ambush_warnings.keys():
			var entry: Dictionary = _ambush_warnings[key]
			entry["life"] = float(entry["life"]) - delta
			var src_ref := entry["source"] as WeakRef
			var src := src_ref.get_ref() as Node3D if src_ref != null else null
			var src_dead := false
			if src != null and is_instance_valid(src):
				if "health" in src and src.health != null and src.health.is_dead():
					src_dead = true
				elif src.is_inside_tree():
					# Follow resurfaced attacker live; keep pre-emerge spot while submerged.
					var is_submerged: bool = false
					if "visual" in src and src.visual != null and "submerged" in src.visual:
						is_submerged = bool(src.visual.submerged)
					if not is_submerged:
						entry["position"] = src.global_position
			else:
				src_dead = true
			if float(entry["life"]) <= 0.0 or src_dead:
				expired.append(key)
				continue
			var abs_ang := absf(_angle_to(entry["position"] as Vector3))
			if bool(entry["offscreen"]):
				if abs_ang <= deg_to_rad(AMBUSH_HIDE_FOV_DEG):
					entry["offscreen"] = false
			else:
				if abs_ang >= deg_to_rad(AMBUSH_SHOW_FOV_DEG):
					entry["offscreen"] = true
		for key in expired:
			_ambush_warnings.erase(key)
	if dirty:
		queue_redraw()


func _angle_to(point: Vector3) -> float:
	if _player == null:
		return 0.0
	var to := point - _player.global_position
	to.y = 0.0
	if to.length_squared() < 0.0001:
		return 0.0
	var forward := -_player.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := _player.global_basis.x
	right.y = 0.0
	right = right.normalized()
	return atan2(to.normalized().dot(right), to.normalized().dot(forward))


func _draw() -> void:
	if _player == null:
		return
	if _entries.is_empty() and _ambush_warnings.is_empty() and _omni_pulse_left <= 0.0:
		return
	var view_size := get_viewport_rect().size if size.y <= 0.0 else size
	var centre := view_size * 0.5
	var dmg_radius := view_size.y * RADIUS_FRACTION
	var ambush_radius := view_size.y * AMBUSH_RADIUS_FRACTION

	# 1. Non-directional omni-pulse (4 symmetric diagonal crystal brackets)
	if _omni_pulse_left > 0.0:
		var omni_a := omni_pulse_alpha()
		for deg in [45.0, 135.0, -135.0, -45.0]:
			var mid := deg_to_rad(deg) - PI * 0.5
			_draw_faceted_arc(
				centre, dmg_radius * 0.94, mid, deg_to_rad(14.0),
				6.5, 4.0,
				Color(ARC_CRIMSON, omni_a * 0.85),
				Color(OBSIDIAN_OUTLINE, OBSIDIAN_OUTLINE.a * omni_a),
				Color(ARC_CRIMSON_HOT, omni_a * 0.7),
				false
			)

	# 2. Off-screen Ambush Warning Arcs (twin-peak luminous ice-cyan crystal chevrons)
	for entry: Dictionary in _ambush_warnings.values():
		if not bool(entry.get("offscreen", false)):
			continue
		var point: Vector3 = entry["position"]
		var life_frac := clampf(float(entry["life"]) / maxf(float(entry["max_life"]), 0.05), 0.0, 1.0)
		var pulse := 0.90 if reduced_motion else (0.72 + 0.28 * (0.5 + 0.5 * sin(_pulse_time * 11.5)))
		var alpha := clampf(minf(life_frac * 4.0, 1.0) * pulse, 0.0, 1.0)
		var base_col: Color = entry.get("color", AMBUSH_DEFAULT_COLOR)
		var middle := _angle_to(point) - PI * 0.5
		var half := deg_to_rad(AMBUSH_ARC_DEGREES) * 0.5
		var radius_kick := 0.0 if reduced_motion else (3.5 * (0.5 + 0.5 * sin(_pulse_time * 11.5)))
		_draw_twin_peak_ambush_arc(centre, ambush_radius + radius_kick, middle, half, base_col, alpha)

	# 3. Directional Damage Arcs (faceted obsidian-crimson crystal chevrons)
	for entry in _entries:
		var point: Vector3 = entry["position"]
		var heavy := bool(entry.get("heavy", false))
		var fade := pow(clampf(float(entry["life"]) / LIFE, 0.0, 1.0), 0.78)
		var strength := lerpf(MIN_ALPHA, 1.0, clampf(float(entry["damage"]) / FULL_ALPHA_DAMAGE, 0.0, 1.0))
		var alpha := clampf(fade * strength, 0.0, 1.0)
		var hot := clampf(1.0 - float(entry.get("age", LIFE)) / IMPACT_FLASH_SECONDS, 0.0, 1.0)
		if reduced_motion:
			hot *= 0.45
		var middle := _angle_to(point) - PI * 0.5
		var half := deg_to_rad(HEAVY_ARC_DEGREES if heavy else ARC_DEGREES) * 0.5
		var thickness := 12.5 if heavy else 8.5
		var apex := 10.5 if heavy else 7.0
		var fill_col := ARC_CRIMSON.lerp(ARC_CRIMSON_HOT, hot * 0.55)
		fill_col.a = alpha
		var hot_col := Color(ARC_CRIMSON_HOT, alpha * (0.35 + 0.65 * hot))
		var out_col := Color(OBSIDIAN_OUTLINE, OBSIDIAN_OUTLINE.a * alpha)
		_draw_faceted_arc(centre, dmg_radius, middle, half, thickness, apex, fill_col, out_col, hot_col, true)
		if heavy:
			var outer_col := Color(ARC_HEAVY_SPLINTER, alpha * (0.65 + 0.35 * hot))
			_draw_faceted_arc(
				centre, dmg_radius + 13.5, middle, half * 0.62,
				5.5, 8.0, outer_col, out_col, Color(1.0, 1.0, 1.0, alpha * hot * 0.8), false
			)


func _draw_faceted_arc(
		centre: Vector2,
		radius: float,
		middle: float,
		half_span: float,
		thickness: float,
		apex_push: float,
		fill_col: Color,
		outline_col: Color,
		hot_col: Color,
		draw_ridge: bool) -> void:
	var segs := 10
	var out_pts := PackedVector2Array()
	var fill_pts := PackedVector2Array()
	var ridge_pts := PackedVector2Array()
	out_pts.resize((segs + 1) * 2)
	fill_pts.resize((segs + 1) * 2)
	ridge_pts.resize((segs + 1) * 2)
	var pad := 2.6
	for i in range(segs + 1):
		var u := float(i) / float(segs)
		var norm := (u - 0.5) * 2.0 # -1..1
		var ang := middle + norm * half_span
		var dir := Vector2(cos(ang), sin(ang))
		var taper := maxf(0.0, 1.0 - absf(norm))
		var profile := pow(taper, 0.72)
		var peak := pow(taper, 2.2) * apex_push
		var r_in := radius - thickness * 0.42 * profile
		var r_out := radius + thickness * 0.58 * profile + peak
		var r_mid := lerpf(r_in, r_out, 0.48)
		fill_pts[i] = centre + dir * r_out
		fill_pts[(segs + 1) * 2 - 1 - i] = centre + dir * r_in
		out_pts[i] = centre + dir * (r_out + pad)
		out_pts[(segs + 1) * 2 - 1 - i] = centre + dir * (r_in - pad)
		ridge_pts[i] = centre + dir * lerpf(r_mid, r_out, 0.55)
		ridge_pts[(segs + 1) * 2 - 1 - i] = centre + dir * lerpf(r_in, r_mid, 0.55)
	draw_colored_polygon(out_pts, outline_col)
	draw_colored_polygon(fill_pts, fill_col)
	if draw_ridge and hot_col.a > 0.02:
		draw_colored_polygon(ridge_pts, hot_col)


func _draw_twin_peak_ambush_arc(
		centre: Vector2,
		radius: float,
		middle: float,
		half_span: float,
		base_col: Color,
		alpha: float) -> void:
	var out_col := Color(OBSIDIAN_OUTLINE, OBSIDIAN_OUTLINE.a * alpha)
	var fill_col := Color(base_col, alpha * 0.96)
	var hi_col := Color(AMBUSH_HIGHLIGHT, alpha * 0.90)
	# Twin angled crystal warning blades flanking a crisp central beacon gap.
	var wing_offset := half_span * 0.44
	var wing_half := half_span * 0.46
	for side_sign: float in [-1.0, 1.0]:
		var wing_mid: float = middle + side_sign * wing_offset
		_draw_faceted_arc(centre, radius, wing_mid, wing_half, 8.0, 9.5, fill_col, out_col, hi_col, true)
	# Central outer diamond pip directly on the ambush bearing for instant focal lock.
	var dir := Vector2(cos(middle), sin(middle))
	var perp := Vector2(-dir.y, dir.x)
	var tip_c := centre + dir * (radius + 11.0)
	var diamond := PackedVector2Array([
		tip_c + dir * 7.5,
		tip_c + perp * 5.2,
		tip_c - dir * 5.5,
		tip_c - perp * 5.2,
	])
	var diamond_out := PackedVector2Array([
		tip_c + dir * 10.0,
		tip_c + perp * 7.4,
		tip_c - dir * 7.8,
		tip_c - perp * 7.4,
	])
	draw_colored_polygon(diamond_out, out_col)
	draw_colored_polygon(diamond, hi_col)
