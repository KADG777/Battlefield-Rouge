class_name HudStyle
## Shared HUD drawing helpers and palette (V3 Honed Matte Obsidian Carved Crystal).
## Preserves legacy constant names and method signatures for backward compatibility
## with existing HUD components and tests.

const ACCENT := Color("b8a482")
const WARNING := Color("c4474b")
const TEXT := Color("e5e2da")
const MUTED := Color("8d939e")
const PANEL_FILL := Color(0.036, 0.041, 0.052, 0.91)
const PANEL_LINE := Color("4c5361")
const DARK := Color(0.016, 0.019, 0.026, 0.96)


static func bevel_points(rect: Rect2, cut: float) -> PackedVector2Array:
	var c := minf(cut, minf(rect.size.x, rect.size.y) * 0.5)
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	return PackedVector2Array([
		Vector2(x0 + c, y0), Vector2(x1 - c, y0), Vector2(x1, y0 + c),
		Vector2(x1, y1 - c), Vector2(x1 - c, y1), Vector2(x0 + c, y1),
		Vector2(x0, y1 - c), Vector2(x0, y0 + c),
	])


static func draw_panel(ci: CanvasItem, rect: Rect2, border: Color, cut := 8.0,
		fill := PANEL_FILL) -> void:
	var c := cut if cut > 0.5 else 8.0
	var cuts := Vector4(c, maxf(c * 0.4, 2.0), c, maxf(c * 0.4, 2.0))
	CrystalStyle.draw_matte_slab_2d(ci, rect, border, cuts, fill)


static func draw_glow(ci: CanvasItem, rect: Rect2, color: Color, cut := 8.0) -> void:
	var c := cut if cut > 0.5 else 8.0
	var cuts := Vector4(c, maxf(c * 0.4, 2.0), c, maxf(c * 0.4, 2.0))
	var pts := CrystalStyle.chamfer_polygon(rect.grow(1.5), cuts)
	var loop := pts.duplicate()
	loop.append(pts[0])
	ci.draw_polyline(loop, Color(color.r, color.g, color.b, 0.32), 1.6, true)


## Largest rect with `texture`'s aspect ratio that fits inside `rect`.
static func fit_texture(texture: Texture2D, rect: Rect2) -> Rect2:
	if texture == null:
		return Rect2(rect.position, Vector2.ZERO)
	var tex_size := texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return Rect2(rect.position, Vector2.ZERO)
	var scale := minf(rect.size.x / tex_size.x, rect.size.y / tex_size.y)
	var draw_size := tex_size * scale
	return Rect2(rect.position + (rect.size - draw_size) * 0.5, draw_size)


static func draw_icon(ci: CanvasItem, texture: Texture2D, rect: Rect2, color: Color) -> void:
	if texture == null:
		return
	ci.draw_texture_rect(texture, fit_texture(texture, rect), false, color)


static func draw_text_centered(ci: CanvasItem, font: Font, center_x: float, baseline_y: float,
		text: String, font_size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	CrystalStyle.draw_engraved_text(ci, font, Vector2(center_x - width * 0.5, baseline_y),
		text, font_size, color)
