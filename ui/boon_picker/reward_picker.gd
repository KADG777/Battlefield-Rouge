class_name RewardPicker
extends CanvasLayer
## Shared paused reward-picker base used by BoonPicker and ResonancePicker.

var _offered: Array[BoonData] = []
var _buttons: Array[Button] = []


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
