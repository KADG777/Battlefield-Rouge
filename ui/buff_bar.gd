class_name BuffBar
extends Control
## Current boon slots/traits and any restored legacy fixture buffs. Read-only.
## Styled in V3 honed matte obsidian carved crystal tiles.

const ICON_SIZE := 56.0
const GAP := 10.0

var entries: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	refresh()


func refresh() -> void:
	entries.clear()
	var index: Dictionary = {}
	for buff: Buff in RunState.buffs:
		var key := _buff_key(buff)
		if index.has(key):
			var seen: Dictionary = entries[index[key]]
			seen["count"] = int(seen["count"]) + 1
		else:
			index[key] = entries.size()
			entries.append({"buff": buff, "count": 1, "accent": _accent(buff)})
	for boon: BoonData in RunState.boons:
		entries.append({"buff": boon, "count": 1, "accent": BoonIdentity.accent(boon)})
	var count := entries.size()
	visible = count > 0
	offset_right = offset_left + (float(count) * (ICON_SIZE + GAP) - GAP if count > 0 else 0.0)
	offset_bottom = offset_top + ICON_SIZE
	queue_redraw()


func stack_count(id: StringName) -> int:
	for entry: Dictionary in entries:
		var buff: Resource = entry["buff"]
		if buff.id == id:
			return int(entry["count"])
	return 0


func accent_for(id: StringName) -> Color:
	for entry: Dictionary in entries:
		if entry["buff"].id == id:
			return entry["accent"]
	return Color.TRANSPARENT


func count_label(index: int) -> String:
	var card: Resource = entries[index]["buff"]
	if card is BoonData:
		return ["枪", "刃", "步", "·", "脉"][card.slot]
	return "×%d" % int(entries[index]["count"])


func icon_at(index: int) -> Texture2D:
	var card: Resource = entries[index]["buff"]
	return BoonIdentity.icon(card) if card is BoonData else card.icon


func icon_rect(index: int) -> Rect2:
	return Rect2(Vector2(float(index) * (ICON_SIZE + GAP), 0.0), Vector2(ICON_SIZE, ICON_SIZE))


func _accent(buff: Buff) -> Color:
	var school := SchoolCatalog.find(buff.school_id)
	return school.accent if school != null else HudStyle.MUTED


func _buff_key(buff: Buff) -> String:
	return String(buff.id) if buff.id != &"" else buff.resource_path + buff.title


func _draw() -> void:
	var font := EditorialStyle.font_mono(700)
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var box := icon_rect(i)
		var accent: Color = entry["accent"]
		var muted_accent := accent.lerp(CrystalStyle.MUTED_SLATE_LIP, 0.30)

		CrystalStyle.draw_matte_slab_2d(
			self, box, muted_accent, Vector4(7.0, 3.0, 7.0, 3.0), CrystalStyle.OBSIDIAN_DEEP
		)
		# Restrained left mineral hairline inlay
		draw_rect(Rect2(box.position.x + 4.0, box.position.y + 8.0, 2.0, box.size.y - 16.0),
			Color(muted_accent.r, muted_accent.g, muted_accent.b, 0.85))
		HudStyle.draw_icon(self, icon_at(i), box.grow(-10.0), CrystalStyle.TEXT_PRIMARY)

		var text := count_label(i)
		var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var badge := Rect2(box.end.x - text_width - 10.0, box.end.y - 20.0, text_width + 8.0, 17.0)
		var b_pts := CrystalStyle.chamfer_polygon(badge, Vector4(3.0, 1.5, 3.0, 1.5))
		draw_colored_polygon(b_pts, CrystalStyle.BED_DARK)
		var b_loop := b_pts.duplicate()
		b_loop.append(b_pts[0])
		draw_polyline(b_loop, Color(muted_accent.r, muted_accent.g, muted_accent.b, 0.72), 1.0, true)
		CrystalStyle.draw_engraved_text(
			self, font, Vector2(badge.position.x + 4.0, badge.position.y + 13.0),
			text, 12, CrystalStyle.TEXT_PRIMARY
		)
