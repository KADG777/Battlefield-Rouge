class_name RewardPicker
extends CanvasLayer
## Shared paused reward-picker base used by BoonPicker, RiftPicker, HammerPicker, and ResonancePicker.

const PICKER_MAIN_W := 860.0
const PICKER_GAP_W := 24.0
const PICKER_PANEL_W := 420.0

var _offered: Array[BoonData] = []
var _buttons: Array[Button] = []


func _position_mechanic_panel(panel: Control, stage_top: float, box: Control = null) -> void:
	if not is_instance_valid(panel):
		return
	var local_x := PICKER_MAIN_W + PICKER_GAP_W
	if is_instance_valid(box) and is_inside_tree():
		var vp_w := get_viewport().get_visible_rect().size.x
		var max_local_x := vp_w - 20.0 - PICKER_PANEL_W - box.global_position.x
		if max_local_x < local_x:
			local_x = maxf(PICKER_MAIN_W + 12.0, max_local_x)
	panel.position = Vector2(local_x, stage_top)
	panel.custom_minimum_size = Vector2(PICKER_PANEL_W, 0.0)
	panel.size = Vector2(PICKER_PANEL_W, 0.0)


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
