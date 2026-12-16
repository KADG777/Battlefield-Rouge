class_name ResourceWalletHUD
extends Control
## Bottom-right frameless Hades-style floating 3D resource stack (zero black box).
## - HUB mode: full meta-progression wallet stack:
##   will_shard, reality_anchor, reroll_die, door_die.
## - COMBAT mode: collapses meta currencies (showing them briefly if freshly
##   gained during a run), keeping reroll_die (> 0), door_die (> 0), and an
##   embedded MindDustBadge at the bottom row (single source of truth for Mind
##   Dust count and inline golden "+N" gain feedback).
## Read-only consumer of MetaProgression, RunDirector, and RunState.

enum Mode { HUB, COMBAT }

const ROW_HEIGHT := 34.0
const ROW_GAP := 4.0
const ICON_SIZE := 28.0
const ICON_TEXT_GAP := 10.0
const DELTA_GAP := 8.0
const TRANSIENT_DURATION := 3.2
const DELTA_DURATION := 1.45

const TEXT_PRIMARY := Color("f4f2ec")
const GOLD_DELTA := Color("f5cc6b")
const SPEND_DELTA := Color(0.76, 0.72, 0.64, 0.92)

var mode: Mode = Mode.COMBAT
var mind_dust_badge: MindDustBadge

var _entries: Array[Dictionary] = []
var _last_amounts: Dictionary = {}
var _deltas: Dictionary = {}
var _transient_until: Dictionary = {}
var _elapsed := 0.0
var _meta_bound := false
var _icons: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	custom_minimum_size = Vector2(228.0, 160.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	_ensure_dust_badge()
	_load_icons()
	_bind_meta()
	refresh()


func _exit_tree() -> void:
	_unbind_meta()


func _ensure_dust_badge() -> void:
	if is_instance_valid(mind_dust_badge):
		return
	mind_dust_badge = MindDustBadge.new()
	mind_dust_badge.name = "MindDustBadge"
	mind_dust_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mind_dust_badge)
	_layout_dust_badge()


func _layout_dust_badge() -> void:
	if not is_instance_valid(mind_dust_badge):
		return
	var w := size.x if size.x > 1.0 else custom_minimum_size.x
	var h := size.y if size.y > 1.0 else custom_minimum_size.y
	mind_dust_badge.position = Vector2(0.0, h - ROW_HEIGHT)
	mind_dust_badge.size = Vector2(w, ROW_HEIGHT)
	mind_dust_badge.visible = (mode == Mode.COMBAT)


func setup_hub() -> void:
	_ensure_dust_badge()
	mode = Mode.HUB
	_bind_meta()
	_snapshot_baseline()
	refresh()


func setup_combat(primary_dust: Object = null, secondary_dust: Object = null) -> void:
	_ensure_dust_badge()
	mode = Mode.COMBAT
	_bind_meta()
	var src1: Object = primary_dust if primary_dust != null else RunDirector
	mind_dust_badge.bind(src1, secondary_dust)
	_snapshot_baseline()
	refresh()


func set_mode(new_mode: Mode) -> void:
	if new_mode == Mode.HUB:
		setup_hub()
	else:
		setup_combat(RunDirector, RunState)


func visible_resource_ids() -> Array[String]:
	var ids: Array[String] = []
	for entry in _entries:
		ids.append(str(entry["id"]))
	if mode == Mode.COMBAT and is_instance_valid(mind_dust_badge) and mind_dust_badge.visible:
		ids.append("mind_dust")
	return ids


func displayed_amount(resource_id: String) -> int:
	if resource_id == "mind_dust":
		if mode == Mode.COMBAT and is_instance_valid(mind_dust_badge):
			return mind_dust_badge.displayed_amount()
		return -1
	for entry in _entries:
		if str(entry["id"]) == resource_id:
			return int(entry["amount"])
	return -1


func active_delta_text(resource_id: String) -> String:
	if resource_id == "mind_dust":
		if is_instance_valid(mind_dust_badge) and mind_dust_badge.active_popup_count() > 0:
			return mind_dust_badge.last_popup_text()
		return ""
	if not _deltas.has(resource_id):
		return ""
	var d: Dictionary = _deltas[resource_id]
	return str(d.get("text", ""))


func notify_delta(resource_id: String, delta: int) -> void:
	if delta == 0:
		return
	if resource_id == "mind_dust":
		return
	_deltas[resource_id] = {
		"text": "+%d" % delta if delta > 0 else "%d" % delta,
		"positive": delta > 0,
		"elapsed": 0.0,
		"duration": DELTA_DURATION,
	}
	if mode == Mode.COMBAT and (resource_id == "will_shard" or resource_id == "reality_anchor") and delta > 0:
		_transient_until[resource_id] = _elapsed + TRANSIENT_DURATION
	refresh()


func step_animation(delta: float) -> void:
	if delta <= 0.0:
		return
	_elapsed += delta
	var dirty := false
	for key in _deltas.keys():
		var d: Dictionary = _deltas[key]
		d["elapsed"] = float(d["elapsed"]) + delta
		if float(d["elapsed"]) >= float(d["duration"]):
			_deltas.erase(key)
		dirty = true
	for key in _transient_until.keys():
		if _elapsed >= float(_transient_until[key]):
			_transient_until.erase(key)
			dirty = true
	if dirty:
		refresh()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if _detect_value_changes():
		refresh()
	step_animation(delta)


func refresh() -> void:
	_ensure_dust_badge()
	_layout_dust_badge()
	_load_icons()
	_entries.clear()
	var shards := MetaProgression.will_shards if MetaProgression != null else 0
	var anchors := MetaProgression.reality_anchors if MetaProgression != null else 0
	var rerolls := _current_rerolls()
	var door_rerolls := _current_door_rerolls()

	if mode == Mode.HUB:
		_entries.append({"id": "will_shard", "amount": shards})
		_entries.append({"id": "reality_anchor", "amount": anchors})
		_entries.append({"id": "reroll_die", "amount": rerolls})
		_entries.append({"id": "door_die", "amount": door_rerolls})
	else:
		if _transient_until.has("will_shard"):
			_entries.append({"id": "will_shard", "amount": shards})
		if _transient_until.has("reality_anchor"):
			_entries.append({"id": "reality_anchor", "amount": anchors})
		if rerolls > 0:
			_entries.append({"id": "reroll_die", "amount": rerolls})
		if door_rerolls > 0:
			_entries.append({"id": "door_die", "amount": door_rerolls})

	_last_amounts["will_shard"] = shards
	_last_amounts["reality_anchor"] = anchors
	_last_amounts["reroll_die"] = rerolls
	_last_amounts["door_die"] = door_rerolls
	queue_redraw()


func _snapshot_baseline() -> void:
	_deltas.clear()
	_transient_until.clear()
	_last_amounts = {
		"will_shard": MetaProgression.will_shards if MetaProgression != null else 0,
		"reality_anchor": MetaProgression.reality_anchors if MetaProgression != null else 0,
		"reroll_die": _current_rerolls(),
		"door_die": _current_door_rerolls(),
	}


func _detect_value_changes() -> bool:
	var dirty := false
	var current := {
		"will_shard": MetaProgression.will_shards if MetaProgression != null else 0,
		"reality_anchor": MetaProgression.reality_anchors if MetaProgression != null else 0,
		"reroll_die": _current_rerolls(),
		"door_die": _current_door_rerolls(),
	}
	for k in current.keys():
		var prev := int(_last_amounts.get(k, current[k]))
		var now := int(current[k])
		if now != prev:
			var diff := now - prev
			_last_amounts[k] = now
			_deltas[k] = {
				"text": "+%d" % diff if diff > 0 else "%d" % diff,
				"positive": diff > 0,
				"elapsed": 0.0,
				"duration": DELTA_DURATION,
			}
			if mode == Mode.COMBAT and (k == "will_shard" or k == "reality_anchor") and diff > 0:
				_transient_until[k] = _elapsed + TRANSIENT_DURATION
			dirty = true
	return dirty


func _current_rerolls() -> int:
	if mode == Mode.HUB:
		return MetaProgression.starting_rerolls() if MetaProgression != null else 0
	if RunDirector != null and RunDirector.active:
		return maxi(0, RunDirector.rerolls)
	return MetaProgression.starting_rerolls() if MetaProgression != null else 0


func _current_door_rerolls() -> int:
	if mode == Mode.HUB:
		return MetaProgression.starting_door_rerolls() if MetaProgression != null else 0
	if RunDirector != null and RunDirector.active:
		return maxi(0, RunDirector.door_rerolls)
	return MetaProgression.starting_door_rerolls() if MetaProgression != null else 0


func _load_icons() -> void:
	for id in ["will_shard", "reality_anchor", "reroll_die", "door_die"]:
		if not _icons.has(id) or _icons[id] == null:
			_icons[id] = CrystalIconBadge.icon_texture(id)


func _bind_meta() -> void:
	if _meta_bound or MetaProgression == null:
		return
	if not MetaProgression.changed.is_connected(_on_meta_changed):
		MetaProgression.changed.connect(_on_meta_changed)
	_meta_bound = true


func _unbind_meta() -> void:
	if not _meta_bound or MetaProgression == null:
		return
	if MetaProgression.changed.is_connected(_on_meta_changed):
		MetaProgression.changed.disconnect(_on_meta_changed)
	_meta_bound = false


func _on_meta_changed() -> void:
	_detect_value_changes()
	refresh()


func _draw() -> void:
	_layout_dust_badge()
	if _entries.is_empty():
		return
	var w := size.x if size.x > 1.0 else custom_minimum_size.x
	var h := size.y if size.y > 1.0 else custom_minimum_size.y
	var bottom_anchor := h - (ROW_HEIGHT + ROW_GAP if mode == Mode.COMBAT else 0.0)
	var count := _entries.size()
	var total_h := float(count) * ROW_HEIGHT + float(maxi(count - 1, 0)) * ROW_GAP
	var start_y := bottom_anchor - total_h
	var num_font := EditorialStyle.font_mono(800)
	var delta_font := EditorialStyle.font_mono(800)

	for i in count:
		var entry := _entries[i]
		var res_id := str(entry["id"])
		var amount := int(entry["amount"])
		var row_y := start_y + float(i) * (ROW_HEIGHT + ROW_GAP)
		var icon_center := Vector2(w - 15.0, row_y + ROW_HEIGHT * 0.5)

		draw_circle(icon_center + Vector2(0.0, 2.0), ICON_SIZE * 0.44, Color(0.0, 0.0, 0.0, 0.44))
		var tex: Texture2D = _icons.get(res_id) as Texture2D
		if tex != null:
			var icon_rect := Rect2(icon_center - Vector2(ICON_SIZE * 0.5, ICON_SIZE * 0.5), Vector2(ICON_SIZE, ICON_SIZE))
			draw_texture_rect(tex, icon_rect, false, Color.WHITE)
		else:
			CrystalStyle.draw_faceted_diamond(self, icon_center, 8.0, 10.0, CrystalStyle.MUTED_BRONZE, GOLD_DELTA)

		var num_str := str(amount)
		var font_px := 22
		var num_w := num_font.get_string_size(num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
		var num_right := icon_center.x - 14.0 - ICON_TEXT_GAP
		var num_x := num_right - num_w
		var baseline_y := row_y + ROW_HEIGHT * 0.5 + float(font_px) * 0.34
		CrystalStyle.draw_engraved_text(
			self,
			num_font,
			Vector2(num_x, baseline_y),
			num_str,
			font_px,
			TEXT_PRIMARY,
			CrystalStyle.TEXT_DROP_SHADOW,
			CrystalStyle.TEXT_ETCH_HI,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			true
		)

		if _deltas.has(res_id):
			var d: Dictionary = _deltas[res_id]
			var el := float(d["elapsed"])
			var dur := maxf(float(d["duration"]), 0.001)
			var alpha := 1.0
			if el < 0.10:
				alpha = clampf(el / 0.10, 0.0, 1.0)
			elif dur - el < 0.36:
				alpha = clampf((dur - el) / 0.36, 0.0, 1.0)
			var delta_txt := str(d["text"])
			var delta_px := 17
			var delta_w := delta_font.get_string_size(delta_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, delta_px).x
			var delta_x := num_x - DELTA_GAP - delta_w
			var tint := GOLD_DELTA if bool(d["positive"]) else SPEND_DELTA
			var col := Color(tint.r, tint.g, tint.b, alpha)
			var sh_col := Color(0.0, 0.0, 0.0, alpha * 0.88)
			CrystalStyle.draw_engraved_text(
				self,
				delta_font,
				Vector2(delta_x, baseline_y - 1.0),
				delta_txt,
				delta_px,
				col,
				sh_col,
				Color.TRANSPARENT,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1.0,
				true
			)
