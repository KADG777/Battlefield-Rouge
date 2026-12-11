class_name AbilityStatusTray
extends HBoxContainer
## Minimal Hades-style bottom-left dynamic crystal status tray anchored directly
## above Vitals. Collapses completely (visible = false) when every tracked ability
## is locked or ready/idle, surfacing only compact unlabeled crystal cells for
## abilities actively cooling down or charging/holding stacks.

const SLOT_SIZE := AbilitySlot.COMPACT_SIZE
const SLOT_GAP := 8
const VITALS_CLEARANCE := 10.0

const SHIELD_ICON := preload("res://assets/ui/abilities/shield.svg")
const MAGAZINE_ICON := preload("res://assets/ui/abilities/mind_pulse.svg")
const RESONANCE_ICON := preload("res://assets/ui/boons/sloth.svg")

var chrome_allowed := true


static func create_above_vitals(vitals_left: float, vitals_top: float, vitals_right: float,
		include_resonance := true) -> AbilityStatusTray:
	var tray := AbilityStatusTray.new()
	tray.name = "AbilityStatusTray"
	tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tray.alignment = BoxContainer.ALIGNMENT_BEGIN
	tray.add_theme_constant_override("separation", SLOT_GAP)
	tray.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	tray.offset_left = vitals_left
	tray.offset_right = vitals_right
	tray.offset_bottom = vitals_top - VITALS_CLEARANCE
	tray.offset_top = tray.offset_bottom - SLOT_SIZE.y

	tray.add_child(_make_slot("ShieldSlot", AbilitySlot.Mode.SHIELD, SHIELD_ICON))
	tray.add_child(_make_slot("MeleeSlot", AbilitySlot.Mode.MELEE, null))
	tray.add_child(_make_slot("PulseSlot", AbilitySlot.Mode.MAGAZINE, MAGAZINE_ICON))
	if include_resonance:
		var res_slot := _make_slot("ResonanceSlot", AbilitySlot.Mode.RESONANCE, RESONANCE_ICON)
		res_slot.sin_kind = CrystalStyle.SinKind.SLOTH
		tray.add_child(res_slot)
	return tray


static func _make_slot(slot_name: String, slot_mode: AbilitySlot.Mode, slot_icon: Texture2D) -> AbilitySlot:
	var slot := AbilitySlot.new()
	slot.name = slot_name
	slot.mode = slot_mode
	slot.icon = slot_icon
	slot.custom_minimum_size = SLOT_SIZE
	slot.size = SLOT_SIZE
	return slot


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_BEGIN
	add_theme_constant_override("separation", SLOT_GAP)
	sync_visibility()


func setup(owner: Player) -> void:
	for slot: AbilitySlot in all_slots():
		slot.setup(owner)
	sync_visibility()


func advance_all(delta: float) -> void:
	for slot: AbilitySlot in all_slots():
		slot.advance(delta)
	sync_visibility()


func set_process_all(enabled: bool) -> void:
	set_process(enabled)
	for slot: AbilitySlot in all_slots():
		slot.set_process(enabled)


func all_slots() -> Array[AbilitySlot]:
	var result: Array[AbilitySlot] = []
	for child in get_children():
		if child is AbilitySlot:
			result.append(child as AbilitySlot)
	return result


func visible_slots() -> Array[AbilitySlot]:
	var result: Array[AbilitySlot] = []
	for slot: AbilitySlot in all_slots():
		if slot.visible and slot.should_display():
			result.append(slot)
	return result


func sync_visibility() -> void:
	var any_active := false
	for slot: AbilitySlot in all_slots():
		if slot.should_display():
			any_active = true
			break
	visible = chrome_allowed and any_active
