class_name CrystalIconBadge
extends RefCounted
## Shared 3D-baked PNG icon registry and Ultra-1 Crystal UI badge builders.
## Pure presentation helper — holds no gameplay state and consumes no RNG.

const ICON_DIR := "res://assets/ui/icons"

const CORE_ICON_IDS: Array[String] = [
	"will_shard",
	"reality_anchor",
	"mind_dust",
	"reroll_die",
	"door_die",
	"vitality_heart",
	"shield_prism",
	"dash_wing",
]

const MIRROR_ICON_IDS: Array[String] = [
	"mirror_first_edge",
	"mirror_scar_resonance",
	"mirror_resolve",
	"mirror_breathing_mend",
	"mirror_defiance",
	"mirror_stubborn_ember",
	"mirror_reflex",
	"mirror_unbalanced_counter",
	"mirror_focus",
	"mirror_emotion_confluence",
	"mirror_order_ration",
	"mirror_renunciation",
	"mirror_edict_selection",
	"mirror_twin_resonance",
	"mirror_reroll",
	"mirror_reroute_authority",
]

static var _cache: Dictionary = {}


static func all_icon_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.append_array(CORE_ICON_IDS)
	ids.append_array(MIRROR_ICON_IDS)
	return ids


static func icon_path(icon_id: String) -> String:
	return "%s/%s.png" % [ICON_DIR, icon_id]


static func mirror_icon_id(node_id: String) -> String:
	return "mirror_%s" % node_id


static func icon_texture(icon_id: String) -> Texture2D:
	if icon_id.is_empty():
		return null
	if _cache.has(icon_id):
		return _cache[icon_id] as Texture2D
	var path := icon_path(icon_id)
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_cache[icon_id] = tex
	return tex


static func mirror_icon_texture(node_id: String) -> Texture2D:
	return icon_texture(mirror_icon_id(node_id))


static func sharp_style(bg: Color, border: Color, border_w: int = 1,
		pad_x: int = 10, pad_y: int = 5, shadow_offset: Vector2 = Vector2.ZERO) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(0)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	if shadow_offset != Vector2.ZERO:
		s.shadow_color = Color(0.015, 0.018, 0.028, 0.85)
		s.shadow_size = 1
		s.shadow_offset = shadow_offset
	return s


static func make_texture_rect(tex: Texture2D, px: int) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = tex
	rect.custom_minimum_size = Vector2(px, px)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return rect


static func make_icon_rect(icon_id: String, px: int) -> TextureRect:
	var rect := make_texture_rect(icon_texture(icon_id), px)
	rect.name = "Icon_%s" % icon_id
	return rect


static func make_icon_slot(tex: Texture2D, slot_px: int, icon_px: int,
		bg: Color, border: Color, border_w: int = 1, top_accent: Color = Color.TRANSPARENT) -> Dictionary:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(slot_px, slot_px)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := sharp_style(bg, border, border_w, 0, 0, Vector2(2, 2))
	frame.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(vbox)

	var accent_bar := ColorRect.new()
	accent_bar.custom_minimum_size = Vector2(0, 2)
	accent_bar.color = top_accent if top_accent.a > 0.01 else border
	accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(accent_bar)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(center)

	var rect := make_texture_rect(tex, icon_px)
	center.add_child(rect)

	return {
		"frame": frame,
		"accent": accent_bar,
		"icon": rect,
	}


static func make_stat_pill(icon_id: String, value_text: String, value_color: Color,
		bg: Color, border: Color, tooltip: String = "",
		icon_px: int = 24, font_size: int = 18, pad_x: int = 10, pad_y: int = 5) -> Dictionary:
	var panel := PanelContainer.new()
	panel.name = "Pill_%s" % icon_id
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", sharp_style(bg, border, 1, pad_x, pad_y, Vector2(2, 2)))
	panel.tooltip_text = tooltip

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 7)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hbox)

	var icon := make_icon_rect(icon_id, icon_px)
	hbox.add_child(icon)

	var lbl := CrystalStyle.make_etched_label(value_text, font_size, value_color, 800, true, 1)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(lbl)

	return {
		"panel": panel,
		"icon": icon,
		"label": lbl,
	}


static func make_cost_row(will_cost: int, anchor_cost: int, icon_px: int = 18,
		font_size: int = 15, text_color: Color = Color("f4f3ee"),
		anchor_color: Color = Color("e2b15a")) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if will_cost > 0 or anchor_cost <= 0:
		var w_box := HBoxContainer.new()
		w_box.add_theme_constant_override("separation", 4)
		w_box.alignment = BoxContainer.ALIGNMENT_CENTER
		w_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		w_box.add_child(make_icon_rect("will_shard", icon_px))
		var w_lbl := CrystalStyle.make_etched_label(str(will_cost), font_size, text_color, 800, true, 1)
		w_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		w_box.add_child(w_lbl)
		row.add_child(w_box)

	if anchor_cost > 0:
		var a_box := HBoxContainer.new()
		a_box.add_theme_constant_override("separation", 4)
		a_box.alignment = BoxContainer.ALIGNMENT_CENTER
		a_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		a_box.add_child(make_icon_rect("reality_anchor", icon_px))
		var a_lbl := CrystalStyle.make_etched_label(str(anchor_cost), font_size, anchor_color, 800, true, 1)
		a_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		a_box.add_child(a_lbl)
		row.add_child(a_box)

	return row


static func populate_bonus_chips(container: HBoxContainer, chips: Array,
		font_size: int = 16, icon_px: int = 20, default_color: Color = Color("f4f3ee")) -> void:
	for child in container.get_children():
		child.queue_free()
	for entry in chips:
		if not (entry is Dictionary):
			continue
		var item: Dictionary = entry
		var text := str(item.get("text", ""))
		var icon_id := str(item.get("icon", ""))
		var col: Color = item.get("color", default_color)
		var icon_before := bool(item.get("icon_before", false))

		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		chip.alignment = BoxContainer.ALIGNMENT_CENTER
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE

		if icon_before and not icon_id.is_empty():
			chip.add_child(make_icon_rect(icon_id, icon_px))
		if not text.is_empty():
			var lbl := CrystalStyle.make_etched_label(text, font_size, col, 800, true, 1)
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chip.add_child(lbl)
		if not icon_before and not icon_id.is_empty():
			chip.add_child(make_icon_rect(icon_id, icon_px))

		container.add_child(chip)
