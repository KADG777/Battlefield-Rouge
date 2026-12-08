class_name CrystalStyle
## V3 Restrained Honed Matte Obsidian Carved Crystal UI/HUD design tokens, shaders,
## etched drawing helpers, self-syncing panel/groove binders, and headless-safe
## 3D SubViewport obsidian crystal shard builders.
## Pure presentation — holds no gameplay state and consumes no RNG.

enum SinKind {
	SLOTH,   # 怠惰 - 暗古铜
	FEAR,    # 恐惧 - 幽灰紫
	WRATH,   # 愤怒 - 沉铁红
	SORROW,  # 悲伤 - 冷钢蓝
}

const SLAB_SHADER: Shader = preload("res://ui/shaders/crystal_panel.gdshader")
const GROOVE_SHADER: Shader = preload("res://ui/shaders/crystal_groove.gdshader")

## Restrained muted Sin mineral accents (low-saturation architectural stone tones).
const SIN_PALETTES: Array[Dictionary] = [
	{
		"id": "sloth",
		"en": "SLOTH",
		"zh": "怠惰",
		"temp": "暗古铜",
		"core": Color("9a7946"),
		"rim": Color("bfb08e"),
		"deep": Color("241c10"),
		"icon": "res://assets/ui/boons/sloth.svg",
	},
	{
		"id": "fear",
		"en": "FEAR",
		"zh": "恐惧",
		"temp": "幽灰紫",
		"core": Color("6e5a94"),
		"rim": Color("9f92bd"),
		"deep": Color("1b1529"),
		"icon": "res://assets/ui/boons/fear.svg",
	},
	{
		"id": "wrath",
		"en": "WRATH",
		"zh": "愤怒",
		"temp": "沉铁红",
		"core": Color("964044"),
		"rim": Color("bf8587"),
		"deep": Color("291113"),
		"icon": "res://assets/ui/boons/wrath.svg",
	},
	{
		"id": "sorrow",
		"en": "SORROW",
		"zh": "悲伤",
		"temp": "冷钢蓝",
		"core": Color("476e94"),
		"rim": Color("86a4c0"),
		"deep": Color("101f2e"),
		"icon": "res://assets/ui/boons/sorrow.svg",
	},
]

# Muted frosted mineral bar & tactical accent constants (V3 approved)
const MUTED_BRONZE := Color("947647")
const MUTED_BRONZE_LIGHT := Color("b8a482")
const MUTED_SLATE_LIP := Color("424957")
const COLD_SLATE_RIM := Color("667185")

const OBSIDIAN_DEEP := Color(0.034, 0.039, 0.049, 0.91)
const OBSIDIAN_CARD := Color(0.037, 0.042, 0.053, 0.93)
const OBSIDIAN_BEVEL := Color(0.095, 0.106, 0.128, 0.78)
const BED_DARK := Color(0.016, 0.019, 0.026, 0.97)
const DIVIDER_SLATE := Color("4c5361")

const TEXT_PRIMARY := Color("e5e2da")
const TEXT_SECONDARY := Color("9b9fa8")
const TEXT_MUTED := Color("676d78")
const TEXT_SHADOW := Color(0.01, 0.012, 0.018, 0.94)
const TEXT_ETCH_HI := Color(0.62, 0.67, 0.76, 0.13)

const HP_CRIMSON_CORE := Color("9e353a")
const HP_CRIMSON_EDGE := Color("571c20")
const HP_TRAIL_ASH := Color("916f5d")

const SHIELD_STEEL_CORE := Color("4e779c")
const SHIELD_STEEL_EDGE := Color("253d54")
const COUNTER_BRONZE_CORE := Color("8c744c")
const COUNTER_BRONZE_EDGE := Color("4a3d27")

const DASH_READY_CORE := Color("877250")
const DASH_READY_EDGE := Color("4a3e2c")
const DASH_CHARGING_CORE := Color("635744")
const DASH_CHARGING_EDGE := Color("383128")

const BOSS_BRONZE_CORE := Color("967746")
const BOSS_BRONZE_EDGE := Color("4d3c20")
const BOSS_TRAIL_OXBLOOD := Color("783032")

const AMMO_STONE_CORE := Color("969084")
const AMMO_STONE_EDGE := Color("4c4841")

const THERMAL_COOL_CORE := Color("60768a")
const THERMAL_COOL_EDGE := Color("2f3b47")
const THERMAL_SWEET_CORE := Color("a8864c")
const THERMAL_SWEET_EDGE := Color("574424")
const THERMAL_HOT_CORE := Color("a63c40")
const THERMAL_HOT_EDGE := Color("591f22")

const CROSSHAIR_CORE := Color("ebe8e0")
const CROSSHAIR_ACCENT := Color("8e7a58")


static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


static func sin_data(kind: int) -> Dictionary:
	return SIN_PALETTES[clampi(kind, 0, SIN_PALETTES.size() - 1)]


static func sin_accent(kind: int) -> Color:
	return sin_data(kind)["core"]


static func sin_rim(kind: int) -> Color:
	return sin_data(kind)["rim"]


## Unified V3 Honed Matte Obsidian Carved Crystal design tokens.
static func tokens() -> Dictionary:
	return {
		"code": "V3 // HONED OBSIDIAN",
		"en": "RESTRAINED MATTE CARVED CRYSTAL",
		"zh": "哑光黑曜石微雕晶体",
		"obsidian_deep": OBSIDIAN_DEEP,
		"obsidian_card": OBSIDIAN_CARD,
		"obsidian_bevel": OBSIDIAN_BEVEL,
		"key_light": Color(0.62, 0.67, 0.76, 1.0),
		"rim_light": Color(0.26, 0.32, 0.42, 1.0),
		"edge_stone": Color(0.40, 0.45, 0.53, 1.0),
		"refract_bevel": 0.012,
		"refract_body": 0.003,
		"body_blur": 2.2,
		"inclusion_strength": 0.11,
		"text_primary": TEXT_PRIMARY,
		"text_secondary": TEXT_SECONDARY,
		"text_muted": TEXT_MUTED,
		"text_shadow": TEXT_SHADOW,
		"text_etch_hi": TEXT_ETCH_HI,
		"bed_dark": BED_DARK,
		"divider_slate": DIVIDER_SLATE,
		"crosshair_core": CROSSHAIR_CORE,
		"crosshair_accent": CROSSHAIR_ACCENT,
	}


## Ensure a single viewport BackBufferCopy sits behind crystal panels in a HUD CanvasLayer.
## Skipped in headless mode (dummy renderer has no screen backbuffer to copy).
static func ensure_back_buffer_copy(layer: Node, insert_at := 0) -> BackBufferCopy:
	if layer == null or is_headless():
		return null
	var existing := layer.get_node_or_null("CrystalBackBufferCopy") as BackBufferCopy
	if is_instance_valid(existing):
		return existing
	var bbc := BackBufferCopy.new()
	bbc.name = "CrystalBackBufferCopy"
	bbc.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	layer.add_child(bbc)
	var target_idx := clampi(insert_at, 0, maxi(layer.get_child_count() - 1, 0))
	layer.move_child(bbc, target_idx)
	return bbc


static func make_slab_material(
		panel_size: Vector2,
		cuts := Vector4(12.0, 4.0, 12.0, 4.0),
		bevel_width := 5.0,
		shadow_pad := 16.0,
		accent := MUTED_BRONZE,
		use_card_depth := false,
		crack_seed := 3.7,
		highlight_boost := 0.0,
		accent_inlay_width := 0.0,
		inner_groove_alpha := 0.36,
		disabled_dim := 0.0,
		edge_stone_override := Color(-1, -1, -1, -1)) -> ShaderMaterial:
	var t := tokens()
	var mat := ShaderMaterial.new()
	mat.shader = SLAB_SHADER
	mat.set_shader_parameter("panel_size", Vector2(maxf(panel_size.x, 12.0), maxf(panel_size.y, 12.0)))
	mat.set_shader_parameter("shadow_pad", shadow_pad)
	mat.set_shader_parameter("corner_cuts", cuts)
	mat.set_shader_parameter("bevel_width", bevel_width)
	mat.set_shader_parameter("obsidian_deep", t["obsidian_card"] if use_card_depth else t["obsidian_deep"])
	mat.set_shader_parameter("obsidian_bevel", t["obsidian_bevel"])
	mat.set_shader_parameter("key_light_color", t["key_light"])
	mat.set_shader_parameter("rim_light_color", t["rim_light"])
	mat.set_shader_parameter("accent_color", accent)
	mat.set_shader_parameter("edge_stone_color", edge_stone_override if edge_stone_override.r >= 0.0 else t["edge_stone"])
	mat.set_shader_parameter("refract_bevel", t["refract_bevel"])
	mat.set_shader_parameter("refract_body", t["refract_body"])
	mat.set_shader_parameter("body_blur", t["body_blur"])
	mat.set_shader_parameter("inclusion_strength", t["inclusion_strength"])
	mat.set_shader_parameter("crack_seed", crack_seed)
	mat.set_shader_parameter("inner_groove_alpha", inner_groove_alpha)
	mat.set_shader_parameter("highlight_boost", highlight_boost)
	mat.set_shader_parameter("accent_inlay_width", accent_inlay_width)
	mat.set_shader_parameter("shadow_strength", 0.78)
	mat.set_shader_parameter("disabled_dim", disabled_dim)
	return mat


## Creates a restrained honed matte obsidian slab ColorRect padded for grounded drop shadow.
static func create_crystal_slab(
		parent: Control,
		rect: Rect2,
		cuts := Vector4(12.0, 4.0, 12.0, 4.0),
		bevel_width := 5.0,
		shadow_pad := 16.0,
		accent := MUTED_BRONZE,
		use_card_depth := false,
		crack_seed := 3.7,
		highlight_boost := 0.0,
		accent_inlay_width := 0.0,
		inner_groove_alpha := 0.36,
		disabled_dim := 0.0,
		edge_stone_override := Color(-1, -1, -1, -1)) -> ColorRect:
	var bg := ColorRect.new()
	bg.position = rect.position - Vector2(shadow_pad, shadow_pad)
	bg.size = rect.size + Vector2(shadow_pad * 2.0, shadow_pad * 2.0)
	bg.color = Color.WHITE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.material = make_slab_material(
		rect.size,
		cuts,
		bevel_width,
		shadow_pad,
		accent,
		use_card_depth,
		crack_seed,
		highlight_boost,
		accent_inlay_width,
		inner_groove_alpha,
		disabled_dim,
		edge_stone_override
	)
	parent.add_child(bg)
	return bg


## Attaches an auto-resizing V3 obsidian crystal slab behind any Control or PanelContainer.
## Works cleanly with PanelContainer content margins without distorting layout size.
static func attach_crystal_slab(owner: Control, opts: Dictionary = {}) -> ColorRect:
	var cuts: Vector4 = opts.get("cuts", Vector4(10.0, 4.0, 10.0, 4.0))
	var bevel_width: float = float(opts.get("bevel_width", 4.8))
	var shadow_pad: float = float(opts.get("shadow_pad", 14.0))
	var accent: Color = opts.get("accent", MUTED_BRONZE)
	var use_card_depth: bool = bool(opts.get("use_card_depth", false))
	var crack_seed: float = float(opts.get("crack_seed", 3.7))
	var highlight_boost: float = float(opts.get("highlight_boost", 0.0))
	var accent_inlay_width: float = float(opts.get("accent_inlay_width", 0.0))
	var inner_groove_alpha: float = float(opts.get("inner_groove_alpha", 0.32))
	var disabled_dim: float = float(opts.get("disabled_dim", 0.0))
	var edge_stone_override: Color = opts.get("edge_stone_override", Color(-1, -1, -1, -1))
	var pad_x: float = float(opts.get("pad_x", 12.0))
	var pad_y: float = float(opts.get("pad_y", 8.0))
	var pad_left: float = float(opts.get("pad_left", pad_x))
	var pad_right: float = float(opts.get("pad_right", pad_x))
	var pad_top: float = float(opts.get("pad_top", pad_y))
	var pad_bottom: float = float(opts.get("pad_bottom", pad_y))

	var initial_sz := Vector2(maxf(owner.size.x, 24.0), maxf(owner.size.y, 24.0))
	var mat := make_slab_material(
		initial_sz, cuts, bevel_width, shadow_pad, accent, use_card_depth,
		crack_seed, highlight_boost, accent_inlay_width, inner_groove_alpha,
		disabled_dim, edge_stone_override
	)

	var bg := ColorRect.new()
	bg.name = "_CrystalSlabRect"
	bg.color = Color.WHITE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.material = mat
	bg.set_meta(&"shadow_pad", shadow_pad)

	if owner is PanelContainer:
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = pad_left
		empty.content_margin_right = pad_right
		empty.content_margin_top = pad_top
		empty.content_margin_bottom = pad_bottom
		owner.add_theme_stylebox_override("panel", empty)
		owner.clip_contents = false

		var host := Control.new()
		host.name = "_CrystalSlabHost"
		host.mouse_filter = Control.MOUSE_FILTER_IGNORE
		host.clip_contents = false
		host.custom_minimum_size = Vector2.ZERO
		owner.add_child(host)
		owner.move_child(host, 0)
		host.add_child(bg)
		bg.set_meta(&"pad_offset", Vector2(pad_left, pad_top))
	else:
		bg.show_behind_parent = true
		owner.clip_contents = false
		owner.add_child(bg)
		owner.move_child(bg, 0)
		bg.set_meta(&"pad_offset", Vector2.ZERO)

	var sync_fn := func() -> void:
		if not is_instance_valid(owner) or not is_instance_valid(bg):
			return
		sync_slab_rect(bg, Rect2(Vector2.ZERO, owner.size))

	owner.resized.connect(sync_fn)
	sync_fn.call()
	return bg


static func sync_slab_rect(slab: ColorRect, rect: Rect2) -> void:
	if not is_instance_valid(slab):
		return
	var shadow_pad := float(slab.get_meta(&"shadow_pad", 14.0))
	var pad_offset: Vector2 = slab.get_meta(&"pad_offset", Vector2.ZERO)
	var sz := Vector2(maxf(rect.size.x, 12.0), maxf(rect.size.y, 12.0))
	slab.position = rect.position - pad_offset - Vector2(shadow_pad, shadow_pad)
	slab.size = sz + Vector2(shadow_pad * 2.0, shadow_pad * 2.0)
	var mat := slab.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("panel_size", sz)


static func update_slab_state(
		slab: ColorRect,
		highlight_boost := -1.0,
		disabled_dim := -1.0,
		accent := Color(-1, -1, -1, -1),
		edge_stone := Color(-1, -1, -1, -1)) -> void:
	if not is_instance_valid(slab):
		return
	var mat := slab.material as ShaderMaterial
	if mat == null:
		return
	if highlight_boost >= 0.0:
		mat.set_shader_parameter("highlight_boost", highlight_boost)
	if disabled_dim >= 0.0:
		mat.set_shader_parameter("disabled_dim", disabled_dim)
	if accent.r >= 0.0:
		mat.set_shader_parameter("accent_color", accent)
	if edge_stone.r >= 0.0:
		mat.set_shader_parameter("edge_stone_color", edge_stone)


static func make_groove_material(
		panel_size: Vector2,
		cuts := Vector4(5.0, 2.0, 5.0, 2.0),
		wall_width := 3.4,
		bar_mode := 1.0,
		fill_frac := 0.74,
		trail_frac := 0.86,
		fill_core := HP_CRIMSON_CORE,
		fill_edge := HP_CRIMSON_EDGE,
		trail_col := HP_TRAIL_ASH,
		lip_accent := MUTED_SLATE_LIP,
		tip_skew := 7.0,
		active_glow := 0.0,
		notch_count := 0.0,
		cover_glass := 0.07) -> ShaderMaterial:
	var t := tokens()
	var mat := ShaderMaterial.new()
	mat.shader = GROOVE_SHADER
	mat.set_shader_parameter("panel_size", Vector2(maxf(panel_size.x, 8.0), maxf(panel_size.y, 8.0)))
	mat.set_shader_parameter("corner_cuts", cuts)
	mat.set_shader_parameter("wall_width", wall_width)
	mat.set_shader_parameter("bar_mode", bar_mode)
	mat.set_shader_parameter("fill_frac", clampf(fill_frac, 0.0, 1.0))
	mat.set_shader_parameter("trail_frac", clampf(trail_frac, 0.0, 1.0))
	mat.set_shader_parameter("tip_skew", tip_skew)
	mat.set_shader_parameter("bed_color", t["bed_dark"])
	mat.set_shader_parameter("fill_core_color", fill_core)
	mat.set_shader_parameter("fill_edge_color", fill_edge)
	mat.set_shader_parameter("trail_color", Color(trail_col.r, trail_col.g, trail_col.b, 0.88))
	mat.set_shader_parameter("lip_light_color", Color(0.42, 0.47, 0.56, 1.0))
	mat.set_shader_parameter("lip_accent_color", lip_accent)
	mat.set_shader_parameter("cover_glass_alpha", cover_glass)
	mat.set_shader_parameter("active_glow", active_glow)
	mat.set_shader_parameter("notch_count", notch_count)
	return mat


## Creates a physically carved concave matte obsidian groove / frosted continuous bar.
static func create_crystal_groove(
		parent: Control,
		rect: Rect2,
		cuts := Vector4(5.0, 2.0, 5.0, 2.0),
		wall_width := 3.4,
		bar_mode := 1.0,
		fill_frac := 0.74,
		trail_frac := 0.86,
		fill_core := HP_CRIMSON_CORE,
		fill_edge := HP_CRIMSON_EDGE,
		trail_col := HP_TRAIL_ASH,
		lip_accent := MUTED_SLATE_LIP,
		tip_skew := 7.0,
		active_glow := 0.0,
		notch_count := 0.0,
		cover_glass := 0.07,
		behind_parent := false) -> ColorRect:
	var pad := 2.0
	var g := ColorRect.new()
	g.position = rect.position - Vector2(pad, pad)
	g.size = Vector2(maxf(rect.size.x, 8.0), maxf(rect.size.y, 8.0)) + Vector2(pad * 2.0, pad * 2.0)
	g.color = Color.WHITE
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.show_behind_parent = behind_parent
	g.material = make_groove_material(
		rect.size,
		cuts,
		wall_width,
		bar_mode,
		fill_frac,
		trail_frac,
		fill_core,
		fill_edge,
		trail_col,
		lip_accent,
		tip_skew,
		active_glow,
		notch_count,
		cover_glass
	)
	parent.add_child(g)
	return g


static func sync_groove(
		groove: ColorRect,
		rect: Rect2,
		fill_frac := -1.0,
		trail_frac := -1.0,
		active_glow := -1.0,
		fill_core := Color(-1, -1, -1, -1),
		fill_edge := Color(-1, -1, -1, -1),
		lip_accent := Color(-1, -1, -1, -1),
		bar_mode := -1.0) -> void:
	if not is_instance_valid(groove):
		return
	var pad := 2.0
	var sz := Vector2(maxf(rect.size.x, 8.0), maxf(rect.size.y, 8.0))
	groove.position = rect.position - Vector2(pad, pad)
	groove.size = sz + Vector2(pad * 2.0, pad * 2.0)
	var mat := groove.material as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter("panel_size", sz)
	if fill_frac >= 0.0:
		mat.set_shader_parameter("fill_frac", clampf(fill_frac, 0.0, 1.0))
	if trail_frac >= 0.0:
		mat.set_shader_parameter("trail_frac", clampf(trail_frac, 0.0, 1.0))
	if active_glow >= 0.0:
		mat.set_shader_parameter("active_glow", clampf(active_glow, 0.0, 1.0))
	if fill_core.r >= 0.0:
		mat.set_shader_parameter("fill_core_color", fill_core)
	if fill_edge.r >= 0.0:
		mat.set_shader_parameter("fill_edge_color", fill_edge)
	if lip_accent.r >= 0.0:
		mat.set_shader_parameter("lip_accent_color", lip_accent)
	if bar_mode >= 0.0:
		mat.set_shader_parameter("bar_mode", bar_mode)


## Restrained matte obsidian StyleBoxFlat for compact chips, keycaps, badges and tags.
static func make_flat_stylebox(
		bg: Color = OBSIDIAN_DEEP,
		border: Color = MUTED_SLATE_LIP,
		border_w: int = 1,
		pad_x: int = 10,
		pad_y: int = 5,
		corner_r: int = 2) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_w)
	box.set_corner_radius_all(corner_r)
	box.content_margin_left = pad_x
	box.content_margin_right = pad_x
	box.content_margin_top = pad_y
	box.content_margin_bottom = pad_y
	box.shadow_color = Color(0.01, 0.012, 0.018, 0.55)
	box.shadow_size = 4
	box.shadow_offset = Vector2(2.0, 3.0)
	return box


## Style an in-combat button in restrained honed matte obsidian (never ivory paper).
static func style_button(button: Button, primary := false, accent := MUTED_BRONZE, font_size := 18) -> void:
	var border_normal := accent.lerp(COLD_SLATE_RIM, 0.35) if primary else MUTED_SLATE_LIP
	var bg_normal := Color(0.055, 0.062, 0.078, 0.94) if primary else Color(0.032, 0.037, 0.048, 0.92)
	var bg_hover := Color(0.088, 0.098, 0.122, 0.96).lerp(accent, 0.12 if primary else 0.05)
	var bg_pressed := Color(0.024, 0.028, 0.036, 0.96)

	var normal := make_flat_stylebox(bg_normal, border_normal, 2 if primary else 1, 18, 10, 2)
	if primary:
		normal.border_width_left = 4
	var hover := make_flat_stylebox(bg_hover, accent.lerp(TEXT_PRIMARY, 0.25), 2, 18, 10, 2)
	if primary:
		hover.border_width_left = 4
	var pressed := make_flat_stylebox(bg_pressed, accent, 2, 18, 10, 2)
	if primary:
		pressed.border_width_left = 4

	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_color_override("font_color", TEXT_PRIMARY)
	button.add_theme_color_override("font_hover_color", Color("f4f1ea"))
	button.add_theme_color_override("font_focus_color", Color("f4f1ea"))
	button.add_theme_color_override("font_pressed_color", TEXT_SECONDARY)
	button.add_theme_font_override("font", EditorialStyle.font_sans(700))
	button.add_theme_font_size_override("font_size", font_size)


static func make_etched_label(
		text: String,
		size_px := 16,
		color: Color = TEXT_PRIMARY,
		weight := 600,
		mono := false,
		spacing := 0) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_override("font", EditorialStyle.font_mono(weight, spacing) if mono else EditorialStyle.font_sans(weight, spacing))
	lbl.add_theme_font_size_override("font_size", size_px)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_shadow_color", TEXT_SHADOW)
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	return lbl


static func chamfer_polygon(rect: Rect2, cuts: Vector4) -> PackedVector2Array:
	var max_cut := minf(rect.size.x, rect.size.y) * 0.48
	var tl := minf(cuts.x, max_cut)
	var tr := minf(cuts.y, max_cut)
	var br := minf(cuts.z, max_cut)
	var bl := minf(cuts.w, max_cut)
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	return PackedVector2Array([
		Vector2(x0 + tl, y0),
		Vector2(x1 - tr, y0),
		Vector2(x1, y0 + tr),
		Vector2(x1, y1 - br),
		Vector2(x1 - br, y1),
		Vector2(x0 + bl, y1),
		Vector2(x0, y1 - bl),
		Vector2(x0, y0 + tl),
	])


## Immediate-mode V3 matte obsidian chamfered crystal slab (for CanvasItem _draw fallback).
## Replaces legacy 4px hard black shadow + paper boxes with restrained 4-5px cold-slate bevels.
static func draw_matte_slab_2d(
		ci: CanvasItem,
		rect: Rect2,
		border: Color = DIVIDER_SLATE,
		cuts := Vector4(8.0, 3.0, 8.0, 3.0),
		fill: Color = OBSIDIAN_DEEP) -> void:
	var sh_rect := Rect2(rect.position + Vector2(2.5, 4.0), rect.size)
	ci.draw_colored_polygon(chamfer_polygon(sh_rect, cuts), Color(0.008, 0.010, 0.016, 0.50))

	var outer := chamfer_polygon(rect, cuts)
	ci.draw_colored_polygon(outer, fill)

	# Subtle 4px recessed inner bevel plateau
	var inner_rect := rect.grow(-3.5)
	if inner_rect.size.x > 8.0 and inner_rect.size.y > 8.0:
		var inner_cuts := Vector4(
			maxf(cuts.x - 2.5, 1.0), maxf(cuts.y - 2.0, 1.0),
			maxf(cuts.z - 2.5, 1.0), maxf(cuts.w - 2.0, 1.0)
		)
		var inner := chamfer_polygon(inner_rect, inner_cuts)
		ci.draw_colored_polygon(inner, Color(fill.r * 0.85, fill.g * 0.86, fill.b * 0.88, clampf(fill.a + 0.03, 0.0, 0.96)))
		# Subtle inner V-groove
		var inner_loop := inner.duplicate()
		inner_loop.append(inner[0])
		ci.draw_polyline(inner_loop, Color(0.008, 0.010, 0.015, 0.72), 1.0, true)

	# Directional micro-bevel edges: lit cold-slate TL, shadowed deep charcoal BR
	var lit_col := border.lerp(Color(0.62, 0.67, 0.76, 1.0), 0.35)
	lit_col.a = clampf(border.a, 0.35, 0.88)
	var dark_col := Color(0.012, 0.015, 0.022, 0.88)
	# Top + TL chamfer + Left edges catch key light
	ci.draw_line(outer[7], outer[0], lit_col, 1.4, true)
	ci.draw_line(outer[0], outer[1], lit_col, 1.3, true)
	ci.draw_line(outer[6], outer[7], Color(lit_col.r, lit_col.g, lit_col.b, lit_col.a * 0.82), 1.2, true)
	# Right + BR chamfer + Bottom edges turn into dark obsidian shadow
	ci.draw_line(outer[1], outer[2], Color(border.r, border.g, border.b, border.a * 0.55), 1.0, true)
	ci.draw_line(outer[2], outer[3], dark_col, 1.3, true)
	ci.draw_line(outer[3], outer[4], dark_col, 1.4, true)
	ci.draw_line(outer[4], outer[5], dark_col, 1.3, true)
	ci.draw_line(outer[5], outer[6], Color(border.r, border.g, border.b, border.a * 0.45), 1.0, true)


## Draw a muted matte-mineral faceted diamond inlay (restrained stone contrast, zero bright glint).
static func draw_faceted_diamond(
		ci: CanvasItem,
		center: Vector2,
		rx: float,
		ry: float,
		core: Color,
		rim: Color) -> void:
	var top := center + Vector2(0.0, -ry)
	var right := center + Vector2(rx, 0.0)
	var bot := center + Vector2(0.0, ry)
	var left := center + Vector2(-rx, 0.0)
	var sh := PackedVector2Array([
		top + Vector2(-1.0, -1.0),
		right + Vector2(1.0, -1.0),
		bot + Vector2(1.0, 1.0),
		left + Vector2(-1.0, 1.0),
	])
	ci.draw_colored_polygon(sh, Color(0.01, 0.012, 0.018, 0.78))
	ci.draw_colored_polygon(PackedVector2Array([center, top, left]), rim.lerp(core, 0.35))
	ci.draw_colored_polygon(PackedVector2Array([center, top, right]), core)
	ci.draw_colored_polygon(PackedVector2Array([center, left, bot]), core.darkened(0.32))
	ci.draw_colored_polygon(PackedVector2Array([center, right, bot]), core.darkened(0.56))


## Draw an understated carved hairline V-groove divider (dark etched trench + cool-slate micro lip).
static func draw_carved_v_divider(
		ci: CanvasItem,
		x0: float,
		x1: float,
		y: float,
		accent: Color,
		diamond_size := 3.4) -> void:
	var mid := (x0 + x1) * 0.5
	var gap := diamond_size + 9.0
	var slate_lip := Color(0.36, 0.40, 0.48, 0.42)
	ci.draw_line(Vector2(x0, y - 0.7), Vector2(mid - gap, y - 0.7), Color(0.006, 0.007, 0.011, 0.90), 1.5, true)
	ci.draw_line(Vector2(x0, y + 0.8), Vector2(mid - gap, y + 0.8), slate_lip, 0.9, true)

	ci.draw_line(Vector2(mid + gap, y - 0.7), Vector2(x1, y - 0.7), Color(0.006, 0.007, 0.011, 0.90), 1.5, true)
	ci.draw_line(Vector2(mid + gap, y + 0.8), Vector2(x1, y + 0.8), slate_lip, 0.9, true)

	if diamond_size > 0.5:
		draw_faceted_diamond(ci, Vector2(mid, y), diamond_size, diamond_size, accent.darkened(0.18), accent.lerp(Color("9aa3b2"), 0.45))


## Draw a vertical carved V-groove hairline separating obsidian panel compartments.
static func draw_vertical_v_divider(ci: CanvasItem, x: float, y0: float, y1: float) -> void:
	ci.draw_line(Vector2(x - 0.6, y0), Vector2(x - 0.6, y1), Color(0.006, 0.008, 0.012, 0.90), 1.3, true)
	ci.draw_line(Vector2(x + 0.8, y0), Vector2(x + 0.8, y1), Color(0.38, 0.42, 0.50, 0.34), 0.9, true)


## Draw crisp laser-etched typography into matte dark obsidian (restrained inset shadow, no gold bloom).
static func draw_engraved_text(
		ci: CanvasItem,
		font: Font,
		pos: Vector2,
		text: String,
		font_size: int,
		color: Color,
		shadow_color: Color = TEXT_SHADOW,
		etch_rim: Color = TEXT_ETCH_HI,
		alignment := HORIZONTAL_ALIGNMENT_LEFT,
		width := -1.0,
		strong_chisel := false) -> void:
	if strong_chisel:
		ci.draw_string(font, pos + Vector2(-0.8, -1.0), text, alignment, width, font_size, Color(0.006, 0.008, 0.012, 0.88))
		ci.draw_string(font, pos + Vector2(0.8, 1.0), text, alignment, width, font_size, etch_rim)
	ci.draw_string(font, pos + Vector2(1.0, 1.5), text, alignment, width, font_size, shadow_color)
	ci.draw_string(font, pos, text, alignment, width, font_size, color)


# ==============================================================================
# Live 3D Smoked Matte Obsidian Carved Crystal Shard + SubViewport Renderer
# (Headless-safe: falls back to a lightweight 2D Control under dummy renderer)
# ==============================================================================

static func _push_oriented_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ref_dir: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	if n.dot(ref_dir) < 0.0:
		var tmp := b
		b = c
		c = tmp
		n = -n
	n = n.normalized()
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)


static func _push_oriented_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ref_dir: Vector3) -> void:
	_push_oriented_tri(st, a, b, c, ref_dir)
	_push_oriented_tri(st, a, c, d, ref_dir)


static func build_beveled_bezel_mesh(
		r_outer := 0.86,
		r_mid := 0.78,
		r_inner := 0.68,
		z_front := 0.14,
		z_rim := 0.03,
		z_back := -0.10,
		sides := 8) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var phase := PI / float(sides)
	for i in sides:
		var a0 := TAU * float(i) / float(sides) + phase
		var a1 := TAU * float(i + 1) / float(sides) + phase
		var a_mid := (a0 + a1) * 0.5
		var rad := Vector3(cos(a_mid), sin(a_mid), 0.0)
		var c0 := Vector2(cos(a0), sin(a0))
		var c1 := Vector2(cos(a1), sin(a1))

		var o_rim0 := Vector3(c0.x * r_outer, c0.y * r_outer, z_rim)
		var o_rim1 := Vector3(c1.x * r_outer, c1.y * r_outer, z_rim)
		var o_back0 := Vector3(c0.x * r_outer, c0.y * r_outer, z_back)
		var o_back1 := Vector3(c1.x * r_outer, c1.y * r_outer, z_back)

		var m_fr0 := Vector3(c0.x * r_mid, c0.y * r_mid, z_front)
		var m_fr1 := Vector3(c1.x * r_mid, c1.y * r_mid, z_front)
		var i_fr0 := Vector3(c0.x * r_inner * 1.08, c0.y * r_inner * 1.08, z_front * 0.92)
		var i_fr1 := Vector3(c1.x * r_inner * 1.08, c1.y * r_inner * 1.08, z_front * 0.92)
		var i_dp0 := Vector3(c0.x * r_inner, c0.y * r_inner, z_back * 0.72)
		var i_dp1 := Vector3(c1.x * r_inner, c1.y * r_inner, z_back * 0.72)

		_push_oriented_quad(st, o_rim0, o_rim1, m_fr1, m_fr0, (rad + Vector3(0.0, 0.0, 1.0)).normalized())
		_push_oriented_quad(st, o_back0, o_back1, o_rim1, o_rim0, rad)
		_push_oriented_quad(st, m_fr0, m_fr1, i_fr1, i_fr0, Vector3(0.0, 0.0, 1.0))
		_push_oriented_quad(st, i_fr0, i_fr1, i_dp1, i_dp0, (-rad + Vector3(0.0, 0.0, 0.7)).normalized())

	return st.commit()


static func build_obsidian_shard_mesh(
		radius := 0.42,
		crown_r := 0.19,
		crown_y := 0.64,
		girdle_y := 0.10,
		pavilion_y := -0.68,
		sides := 6) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top_apex := Vector3(0.0, crown_y + 0.14, 0.0)
	var bot_apex := Vector3(0.0, pavilion_y, 0.0)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var a_mid := (a0 + a1) * 0.5
		var g0 := Vector3(cos(a0) * radius, girdle_y, sin(a0) * radius)
		var g1 := Vector3(cos(a1) * radius, girdle_y, sin(a1) * radius)
		var g0b := Vector3(cos(a0) * radius * 0.94, -girdle_y * 0.75, sin(a0) * radius * 0.94)
		var g1b := Vector3(cos(a1) * radius * 0.94, -girdle_y * 0.75, sin(a1) * radius * 0.94)
		var cr0 := Vector3(cos(a0) * crown_r, crown_y, sin(a0) * crown_r)
		var cr1 := Vector3(cos(a1) * crown_r, crown_y, sin(a1) * crown_r)
		var mid_crown := Vector3(cos(a_mid) * (radius * 0.72), (crown_y + girdle_y) * 0.52, sin(a_mid) * (radius * 0.72))

		for tri: Array in [
			[top_apex, cr1, cr0],
			[cr0, cr1, mid_crown],
			[cr0, mid_crown, g0],
			[cr1, g1, mid_crown],
			[mid_crown, g1, g0],
			[g0, g1, g1b],
			[g0, g1b, g0b],
			[g0b, g1b, bot_apex],
		]:
			var ta: Vector3 = tri[0]
			var tb: Vector3 = tri[1]
			var tc: Vector3 = tri[2]
			var centroid := (ta + tb + tc) / 3.0
			_push_oriented_tri(st, ta, tb, tc, centroid)

	return st.commit()


## Creates a restrained dark-carved 3D SubViewport obsidian shard sculpture.
## Under headless/dummy renderer, returns a lightweight 2D Control stub without SubViewport.
static func create_3d_obsidian_shard(
		parent: Control,
		rect: Rect2,
		sin_accent_col: Color,
		sin_rim_col: Color,
		shard_sides := 6,
		bezel_sides := 8,
		render_scale := 2) -> Dictionary:
	if is_headless():
		var stub := Control.new()
		stub.position = rect.position
		stub.size = rect.size
		stub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(stub)
		return {
			"container": stub,
			"viewport": null,
			"rig": null,
			"gem": null,
			"bezel": null,
		}

	var svc := SubViewportContainer.new()
	svc.position = rect.position
	svc.size = rect.size
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(svc)

	var vp := SubViewport.new()
	vp.size = Vector2i(
		maxi(int(rect.size.x * float(render_scale)), 96),
		maxi(int(rect.size.y * float(render_scale)), 96)
	)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	svc.add_child(vp)

	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("2a3444")
	sky_mat.sky_horizon_color = Color("5a6475")
	sky_mat.ground_bottom_color = Color("0c0f15")
	sky_mat.ground_horizon_color = Color("202836")
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.56
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.90
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	vp.add_child(world_env)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 0.0, 4.55)
	cam.fov = 26.0
	cam.current = true
	vp.add_child(cam)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-38.0, -36.0, 0.0)
	key_light.light_color = Color("d8e1ee")
	key_light.light_energy = 1.18
	vp.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(24.0, 142.0, 0.0)
	rim_light.light_color = sin_rim_col.lerp(Color("6c829e"), 0.45)
	rim_light.light_energy = 0.78
	vp.add_child(rim_light)

	var ember_light := OmniLight3D.new()
	ember_light.position = Vector3(0.55, -0.45, 1.15)
	ember_light.light_color = sin_accent_col
	ember_light.light_energy = 0.42
	ember_light.omni_range = 3.6
	vp.add_child(ember_light)

	var rig := Node3D.new()
	rig.rotation_degrees = Vector3(4.0, -5.0, 0.0)
	vp.add_child(rig)

	var mount_ring := MeshInstance3D.new()
	mount_ring.mesh = build_beveled_bezel_mesh(0.84, 0.76, 0.66, 0.14, 0.03, -0.09, bezel_sides)
	var mount_mat := StandardMaterial3D.new()
	mount_mat.albedo_color = Color("242a35")
	mount_mat.metallic = 0.28
	mount_mat.roughness = 0.42
	mount_mat.clearcoat_enabled = true
	mount_mat.clearcoat = 0.16
	mount_mat.clearcoat_roughness = 0.35
	mount_ring.material_override = mount_mat
	rig.add_child(mount_ring)

	var shard := MeshInstance3D.new()
	shard.mesh = build_obsidian_shard_mesh(0.45, 0.21, 0.64, 0.11, -0.66, shard_sides)
	shard.position = Vector3(0.0, 0.0, 0.18)
	shard.rotation_degrees = Vector3(11.0, 24.0, 0.0)
	var shard_mat := StandardMaterial3D.new()
	shard_mat.albedo_color = Color("1e232e").lerp(sin_accent_col, 0.12)
	shard_mat.metallic = 0.22
	shard_mat.roughness = 0.28
	shard_mat.clearcoat_enabled = true
	shard_mat.clearcoat = 0.26
	shard_mat.clearcoat_roughness = 0.26
	shard_mat.emission_enabled = true
	shard_mat.emission = sin_accent_col.darkened(0.35)
	shard_mat.emission_energy_multiplier = 0.14
	shard_mat.rim_enabled = true
	shard_mat.rim = 0.48
	shard_mat.rim_tint = 0.85
	shard.material_override = shard_mat
	rig.add_child(shard)

	return {
		"container": svc,
		"viewport": vp,
		"rig": rig,
		"gem": shard,
		"bezel": mount_ring,
	}
