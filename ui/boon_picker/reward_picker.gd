class_name RewardPicker
extends CanvasLayer
## Shared paused reward-picker base used by BoonPicker, RiftPicker, HammerPicker, and ResonancePicker.

const PICKER_MAIN_W := 860.0
const PICKER_MAIN_MIN_W := 660.0
const PICKER_GAP_W := 24.0
const PICKER_GAP_MIN_W := 16.0
const PICKER_PANEL_W := 420.0
const PICKER_PANEL_MIN_W := 340.0
const PICKER_EDGE_MARGIN := 32.0

var _offered: Array[BoonData] = []
var _buttons: Array[Button] = []
var _layout_main_w: float = PICKER_MAIN_W
var _layout_gap_w: float = PICKER_GAP_W
var _layout_panel_w: float = PICKER_PANEL_W


func _picker_viewport_size() -> Vector2:
	if is_inside_tree() and get_viewport() != null:
		var sz := get_viewport().get_visible_rect().size
		if sz.x > 0.0 and sz.y > 0.0:
			return sz
	return Vector2(1920.0, 1080.0)


func _compute_picker_layout(frame_h: float) -> Dictionary:
	var vp := _picker_viewport_size()
	var vp_w := vp.x
	var vp_h := vp.y
	var main_w := PICKER_MAIN_W
	var gap_w := PICKER_GAP_W
	var panel_w := PICKER_PANEL_W
	var box_x := 0.0
	var wide_threshold := PICKER_MAIN_W + 2.0 * (PICKER_GAP_W + PICKER_PANEL_W + PICKER_EDGE_MARGIN)
	if vp_w >= wide_threshold:
		box_x = floorf((vp_w - main_w) * 0.5)
	else:
		var margin := PICKER_EDGE_MARGIN if vp_w >= 1160.0 else 20.0
		var usable_w := maxf(vp_w - 2.0 * margin, 600.0)
		if main_w + gap_w + panel_w > usable_w:
			gap_w = PICKER_GAP_MIN_W if vp_w <= 1320.0 else 20.0
			var ratio := usable_w / (PICKER_MAIN_W + gap_w + PICKER_PANEL_W)
			panel_w = clampf(floorf(PICKER_PANEL_W * ratio), PICKER_PANEL_MIN_W, PICKER_PANEL_W)
			main_w = clampf(floorf(usable_w - gap_w - panel_w), PICKER_MAIN_MIN_W, PICKER_MAIN_W)
			if main_w + gap_w + panel_w > usable_w:
				panel_w = maxf(260.0, floorf(usable_w - gap_w - main_w))
			if main_w + gap_w + panel_w > usable_w:
				main_w = maxf(460.0, floorf(usable_w - gap_w - panel_w))
		var total_w := main_w + gap_w + panel_w
		box_x = maxf(margin, floorf((vp_w - total_w) * 0.5))
	var box_y := maxf(12.0, floorf((vp_h - frame_h) * 0.5))
	return {
		"main_w": main_w,
		"gap_w": gap_w,
		"panel_w": panel_w,
		"box_x": box_x,
		"box_y": box_y,
		"vp_w": vp_w,
		"vp_h": vp_h,
	}


func _apply_picker_box_layout(box: Control, frame_h: float) -> Dictionary:
	var layout := _compute_picker_layout(frame_h)
	_layout_main_w = float(layout["main_w"])
	_layout_gap_w = float(layout["gap_w"])
	_layout_panel_w = float(layout["panel_w"])
	if is_instance_valid(box):
		box.position = Vector2(float(layout["box_x"]), float(layout["box_y"]))
		box.custom_minimum_size = Vector2(_layout_main_w, frame_h)
		box.size = Vector2(_layout_main_w, frame_h)
	return layout


func _bind_viewport_reflow(callback: Callable) -> void:
	if not is_inside_tree() or get_viewport() == null:
		return
	var vp := get_viewport()
	if not vp.size_changed.is_connected(callback):
		vp.size_changed.connect(callback)


func _position_mechanic_panel(panel: Control, stage_top: float, box: Control = null) -> void:
	if not is_instance_valid(panel):
		return
	var main_w := _layout_main_w
	var gap_w := _layout_gap_w
	var panel_w := _layout_panel_w
	var local_x := main_w + gap_w
	var local_y := stage_top
	if is_instance_valid(box) and is_inside_tree():
		var vp := _picker_viewport_size()
		var margin := PICKER_EDGE_MARGIN if vp.x >= 1160.0 else 20.0
		var box_x := box.global_position.x
		var avail_right := vp.x - margin - (box_x + main_w + gap_w)
		if avail_right < panel_w:
			gap_w = minf(gap_w, PICKER_GAP_MIN_W)
			avail_right = vp.x - margin - (box_x + main_w + gap_w)
			if avail_right < panel_w:
				panel_w = maxf(260.0, floorf(avail_right))
		local_x = main_w + gap_w
		var max_local_x := vp.x - margin - panel_w - box_x
		if max_local_x < local_x:
			local_x = maxf(main_w + 12.0, max_local_x)
	if panel.has_method("set_panel_width"):
		panel.call("set_panel_width", panel_w)
	else:
		panel.custom_minimum_size = Vector2(panel_w, 0.0)
		panel.size = Vector2(panel_w, 0.0)
	panel.position = Vector2(local_x, local_y)
	panel.set_meta(&"_picker_stage_top", stage_top)
	panel.set_meta(&"_picker_box", box)
	var on_resized := Callable(self, "_on_mechanic_panel_resized").bind(panel)
	if not panel.resized.is_connected(on_resized):
		panel.resized.connect(on_resized)
	if panel.visible:
		_clamp_mechanic_panel_vertical.call_deferred(panel, stage_top, box)


func _on_mechanic_panel_resized(panel: Control) -> void:
	if not is_instance_valid(panel) or not panel.visible:
		return
	var stage_top := float(panel.get_meta(&"_picker_stage_top", panel.position.y))
	var box := panel.get_meta(&"_picker_box", null) as Control
	_clamp_mechanic_panel_vertical(panel, stage_top, box)


func _clamp_mechanic_panel_vertical(panel: Control, stage_top: float, box: Control = null) -> void:
	if not is_instance_valid(panel) or not is_instance_valid(box) or not is_inside_tree():
		return
	var vp := _picker_viewport_size()
	var panel_h := panel.size.y
	if panel_h <= 0.0:
		return
	var box_y := box.global_position.y
	var bottom_limit := vp.y - 16.0
	var local_y := stage_top
	if box_y + local_y + panel_h > bottom_limit:
		local_y = maxf(12.0 - box_y, bottom_limit - panel_h - box_y)
	panel.position.y = local_y


func _sync_mechanic_panel_bounds(panel: Control, stage_top: float, box: Control = null) -> void:
	if not is_instance_valid(panel) or not panel.visible or not is_instance_valid(box) or not is_inside_tree():
		return
	var min_sz := panel.get_combined_minimum_size()
	var target_w := maxf(_layout_panel_w, min_sz.x)
	if panel.size.y > min_sz.y + 1.0 or absf(panel.size.x - target_w) > 1.0:
		panel.size = Vector2(target_w, min_sz.y)
	var vp := _picker_viewport_size()
	var margin := PICKER_EDGE_MARGIN if vp.x >= 1160.0 else 20.0
	var actual_w := maxf(panel.size.x, _layout_panel_w)
	var max_local_x := vp.x - margin - actual_w - box.global_position.x
	if panel.position.x > max_local_x:
		panel.position.x = maxf(_layout_main_w + 12.0, max_local_x)
	_clamp_mechanic_panel_vertical(panel, stage_top, box)


func _choose(_data: BoonData) -> void:
	pass


func _skip_empty() -> void:
	pass


func _request_reroll() -> void:
	pass


func confirm_replacement(_accept: bool) -> void:
	pass


func dismiss_for_transition() -> void:
	queue_free()
