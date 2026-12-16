class_name KeepsakeBox
extends Node3D
## Boss post-combat transition Portable Keepsake Box (Ultra-1 + Crystal 3D prop).
## Allows one free keepsake swap per floor before stepping through the exit gate.
## Displays its own localized prompt pill when approached without touching global HUD.

const INTERACT_RANGE := 2.6

var keepsake_id: String = KeepsakeCatalog.DEFAULT_KEEPSAKE_ID
var keepsake_rank: int = 1
var swap_available: bool = true

var _parts: Dictionary = {}
var _elapsed := 0.0
var _focused := false
var _collider: StaticBody3D
var _prompt_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _prompt_sub: Label


func _ready() -> void:
	_parts = KeepsakeVisuals.build_portable_box(self)
	_build_collider()
	_build_local_prompt()
	_rebuild_relic()
	_sync_visual_state()


func _build_collider() -> void:
	var body := StaticBody3D.new()
	body.name = "BoxCollider"
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.15, 1.15, 1.15)
	shape.shape = box
	shape.position = Vector3(0.0, 0.58, 0.0)
	body.add_child(shape)
	add_child(body)
	_collider = body


func collider_rid() -> RID:
	return _collider.get_rid() if is_instance_valid(_collider) else RID()


func _build_local_prompt() -> void:
	_prompt_layer = CanvasLayer.new()
	_prompt_layer.name = "KeepsakeBoxPromptLayer"
	_prompt_layer.layer = 28
	add_child(_prompt_layer)

	var anchor := Control.new()
	anchor.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	anchor.offset_top = -126
	anchor.offset_bottom = -58
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_layer.add_child(anchor)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.add_child(center)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.name = "KeepsakeBoxPrompt"
	_prompt_panel.visible = false
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.068, 0.098, 0.92)
	style.border_color = Color("e2b15a")
	style.set_border_width_all(2)
	style.border_width_top = 3
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	style.shadow_offset = Vector2(3, 3)
	_prompt_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_prompt_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_child(v)

	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_override("font", EditorialStyle.font_mono(700))
	_prompt_label.add_theme_font_size_override("font_size", 14)
	_prompt_label.add_theme_color_override("font_color", Color("f4f3ee"))
	v.add_child(_prompt_label)

	_prompt_sub = Label.new()
	_prompt_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_sub.add_theme_font_override("font", EditorialStyle.font_sans(500))
	_prompt_sub.add_theme_font_size_override("font_size", 12)
	_prompt_sub.add_theme_color_override("font_color", Color("e2b15a"))
	v.add_child(_prompt_sub)


func setup(id: String, rank: int, can_swap: bool) -> void:
	var changed_relic := (id != keepsake_id or rank != keepsake_rank)
	keepsake_id = id if KeepsakeCatalog.is_valid(id) else KeepsakeCatalog.DEFAULT_KEEPSAKE_ID
	keepsake_rank = clampi(rank, 1, 3)
	swap_available = can_swap
	if is_node_ready():
		if changed_relic:
			_rebuild_relic()
		_sync_visual_state()


func set_swap_available(can_swap: bool) -> void:
	swap_available = can_swap
	if is_node_ready():
		_sync_visual_state()


func is_in_range(player: Node3D) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var d := player.global_position - global_position
	return Vector2(d.x, d.z).length() <= INTERACT_RANGE and absf(d.y) <= 2.6


func prompt_text() -> String:
	if swap_available:
		return "[ %s ]  便携心锚盒 · 层间免费更换信物（本层余 1 次）" % KeyHint.of("interact")
	return "[ %s ]  便携心锚盒 · 本层已更换信物（已锁定 · 查看）" % KeyHint.of("interact")


func set_prompt_visible(show_prompt: bool) -> void:
	if is_instance_valid(_prompt_panel):
		_prompt_panel.visible = show_prompt


func is_prompt_visible() -> bool:
	return is_instance_valid(_prompt_panel) and _prompt_panel.visible


func set_focused(focused: bool) -> void:
	if _focused == focused:
		return
	_focused = focused
	if is_node_ready():
		_sync_visual_state()


func is_focused() -> bool:
	return _focused


func _rebuild_relic() -> void:
	var anchor := _parts.get("relic_anchor") as Node3D
	if not is_instance_valid(anchor):
		return
	for child in anchor.get_children():
		anchor.remove_child(child)
		child.queue_free()
	var relic := KeepsakeVisuals.build_keepsake_relic(keepsake_id, true, keepsake_rank, 1.35)
	anchor.add_child(relic)


func _sync_visual_state() -> void:
	var accent := KeepsakeCatalog.accent_color(keepsake_id)
	var lid := _parts.get("lid_pivot") as Node3D
	if is_instance_valid(lid):
		lid.rotation.x = -1.08 if swap_available else -0.18
	var status := _parts.get("status") as Label3D
	if is_instance_valid(status):
		if swap_available:
			if _focused:
				status.text = "[ %s ] 免费更换信物（本层余 1 次）\n当前：%s %s" % [
					KeyHint.of("interact"),
					KeepsakeCatalog.display_name(keepsake_id),
					KeepsakeCatalog.stars_text(keepsake_rank),
				]
				status.modulate = Color("f4cc78")
			else:
				status.text = "便携心锚盒 · 本层可免费换装\n当前：%s %s" % [
					KeepsakeCatalog.display_name(keepsake_id),
					KeepsakeCatalog.stars_text(keepsake_rank),
				]
				status.modulate = Color(0.76, 0.68, 0.50, 0.72)
		else:
			if _focused:
				status.text = "[ %s ] 本层已更换（已锁定 · 查看）\n当前：%s %s" % [
					KeyHint.of("interact"),
					KeepsakeCatalog.display_name(keepsake_id),
					KeepsakeCatalog.stars_text(keepsake_rank),
				]
				status.modulate = Color("c5cfdf")
			else:
				status.text = "本层已更换 · 已锁定\n当前：%s %s" % [
					KeepsakeCatalog.display_name(keepsake_id),
					KeepsakeCatalog.stars_text(keepsake_rank),
				]
				status.modulate = Color("9fa8b8")
	var light := _parts.get("light") as OmniLight3D
	if is_instance_valid(light):
		light.light_color = accent.lerp(Color("f5d38c"), 0.55) if swap_available else Color("70788c")
		if swap_available:
			light.light_energy = 1.55 if _focused else 1.12
		else:
			light.light_energy = 0.38
	if is_instance_valid(_prompt_label):
		_prompt_label.text = prompt_text()
	if is_instance_valid(_prompt_sub):
		_prompt_sub.text = "当前装备：%s %s  ·  换装新心魔信物可触发本局第二次定向门保底" % [
			KeepsakeCatalog.display_name(keepsake_id),
			KeepsakeCatalog.stars_text(keepsake_rank),
		] if swap_available else "当前装备：%s %s  ·  请穿过前方门扉前往下一领域" % [
			KeepsakeCatalog.display_name(keepsake_id),
			KeepsakeCatalog.stars_text(keepsake_rank),
		]


func _process(delta: float) -> void:
	_elapsed += delta
	var anchor := _parts.get("relic_anchor") as Node3D
	if is_instance_valid(anchor):
		anchor.position.y = (1.48 if swap_available else 1.32) + sin(_elapsed * 1.9) * (0.06 if swap_available else 0.02)
		anchor.rotation.y = _elapsed * (0.55 if swap_available else 0.16)
	var halo := _parts.get("halo") as MeshInstance3D
	if is_instance_valid(halo):
		halo.visible = swap_available
		halo.rotation.y = -_elapsed * 0.72
		halo.position.y = 1.46 + sin(_elapsed * 1.9) * 0.05
