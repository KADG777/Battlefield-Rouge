extends Node
## Headless regression test for embedded Noto Sans SC + JetBrains Mono typography
## and Hades-grade tiered outline/shadow relief across EditorialStyle and CrystalStyle.

const PAUSE_MENU_SCRIPT := preload("res://ui/pause_menu.gd")
const FORGE_SCENE := preload("res://ui/meta_forge/crown_forge.tscn")
const REQUIRED_CHARS := "门锻碎屑静滞暂停继续游戏皇冠双态圣镜返回扉骰0123456789"

var _checks := 0
var _failures := 0
var _finished := false


func _ready() -> void:
	await _run()
	var ok := _failures == 0 and _finished
	print("TYPOGRAPHY_RELIEF_TEST %s (%d checks, %d failed%s)" % [
		"ALL PASSED" if ok else "FAIL",
		_checks,
		_failures,
		"" if _finished else ", incomplete",
	])
	get_tree().quit(0 if ok else 1)


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if ok:
		print("  [ok] %s" % label)
	else:
		_failures += 1
		var suffix := (" -- " + detail) if not detail.is_empty() else ""
		print("  [FAIL] %s%s" % [label, suffix])


func _is_embedded_font(font: Font) -> bool:
	if font == null or font is SystemFont:
		return false
	if font is FontFile:
		return not font.resource_path.is_empty() and font.resource_path.begins_with("res://assets/fonts/")
	if font is FontVariation:
		return _is_embedded_font((font as FontVariation).base_font)
	return false


func _base_font_path(font: Font) -> String:
	var cur := font
	while cur is FontVariation:
		cur = (cur as FontVariation).base_font
	return cur.resource_path if cur != null else ""


func _glyph_ink(font: Font, ch: String, size_px := 48) -> float:
	var ts := TextServerManager.get_primary_interface()
	if ts == null or font == null:
		return 0.0
	var code := ch.unicode_at(0)
	for rid in font.get_rids():
		var glyph := ts.font_get_glyph_index(rid, size_px, code, 0)
		if glyph == 0:
			continue
		var tex_idx := ts.font_get_glyph_texture_idx(rid, Vector2i(size_px, 0), glyph)
		var uv := ts.font_get_glyph_uv_rect(rid, Vector2i(size_px, 0), glyph)
		var img := ts.font_get_texture_image(rid, Vector2i(size_px, 0), tex_idx)
		if img == null:
			continue
		var ink := 0.0
		for y in range(int(uv.position.y), mini(img.get_height(), int(uv.end.y))):
			for x in range(int(uv.position.x), mini(img.get_width(), int(uv.end.x))):
				ink += img.get_pixel(x, y).a
		return ink
	return 0.0


func _all_chars_supported(font: Font) -> String:
	var missing := ""
	for i in REQUIRED_CHARS.length():
		if not font.has_char(REQUIRED_CHARS.unicode_at(i)):
			missing += REQUIRED_CHARS[i]
	return missing


func _run() -> void:
	# 1. Embedded font provenance (no bare SystemFont anywhere)
	var sans_400 := EditorialStyle.font_sans(400)
	var sans_500 := EditorialStyle.font_sans(500)
	var sans_700 := EditorialStyle.font_sans(700)
	var sans_800 := EditorialStyle.font_sans(800)
	var mono_400 := EditorialStyle.font_mono(400)
	var mono_700 := EditorialStyle.font_mono(700)
	var mono_800 := EditorialStyle.font_mono(800)
	var serif_700 := EditorialStyle.font_serif(700)

	_check("font_sans loads from embedded NotoSansSC-VF.otf",
		_is_embedded_font(sans_500) and _base_font_path(sans_500) == EditorialStyle.FONT_SANS_PATH,
		_base_font_path(sans_500))
	_check("font_mono loads from embedded JetBrainsMono-VF.ttf",
		_is_embedded_font(mono_700) and _base_font_path(mono_700) == EditorialStyle.FONT_MONO_PATH,
		_base_font_path(mono_700))
	_check("font_serif loads from embedded NotoSansSC-VF.otf",
		_is_embedded_font(serif_700) and _base_font_path(serif_700) == EditorialStyle.FONT_SANS_PATH,
		_base_font_path(serif_700))
	_check("CrystalStyle font wrappers delegate identically",
		CrystalStyle.font_sans(700) == sans_700 and CrystalStyle.font_mono(700) == mono_700 and CrystalStyle.font_serif(700) == serif_700)

	var mono_var := mono_700 as FontVariation
	_check("font_mono configures embedded Noto Sans SC fallback",
		mono_var != null and mono_var.fallbacks.size() >= 1 and _is_embedded_font(mono_var.fallbacks[0])
		and _base_font_path(mono_var.fallbacks[0]) == EditorialStyle.FONT_SANS_PATH,
		"fallbacks=%d" % (mono_var.fallbacks.size() if mono_var != null else -1))

	var raw_lbl := Label.new()
	var resolved_default := raw_lbl.get_theme_font("font")
	raw_lbl.free()
	var ink_default := _glyph_ink(resolved_default, "门")
	_check("Runtime default UI font resolves embedded NotoSansSC-VF at Medium weight",
		_is_embedded_font(ThemeDB.fallback_font)
		and _is_embedded_font(resolved_default)
		and _base_font_path(resolved_default) == EditorialStyle.FONT_SANS_PATH
		and ink_default > 350.0,
		"path=%s ink=%.1f" % [_base_font_path(resolved_default), ink_default])

	# 2. CJK glyph coverage, variable weight ink scaling, and tabular metric alignment
	var miss_sans := _all_chars_supported(sans_500)
	var miss_mono := _all_chars_supported(mono_700)
	var miss_serif := _all_chars_supported(serif_700)
	_check("font_sans covers all required CJK & digit glyphs", miss_sans.is_empty(), "missing=" + miss_sans)
	_check("font_mono covers all required CJK & digit glyphs via embedded fallback", miss_mono.is_empty(), "missing=" + miss_mono)
	_check("font_serif covers all required CJK & digit glyphs", miss_serif.is_empty(), "missing=" + miss_serif)

	var ink_sans_400 := _glyph_ink(sans_400, "门")
	var ink_sans_700 := _glyph_ink(sans_700, "门")
	var ink_sans_800 := _glyph_ink(sans_800, "门")
	_check("NotoSansSC-VF wght axis increases stroke ink monotonically (400 < 700 < 800)",
		ink_sans_400 > 250.0 and ink_sans_700 > ink_sans_400 * 1.25 and ink_sans_800 > ink_sans_700,
		"400=%.1f 700=%.1f 800=%.1f" % [ink_sans_400, ink_sans_700, ink_sans_800])

	var ink_mono_cjk_400 := _glyph_ink(mono_400, "门")
	var ink_mono_cjk_700 := _glyph_ink(mono_700, "门")
	var ink_mono_num_400 := _glyph_ink(mono_400, "8")
	var ink_mono_num_800 := _glyph_ink(mono_800, "8")
	_check("font_mono fallback CJK weight tracks requested weight",
		ink_mono_cjk_400 > 250.0 and ink_mono_cjk_700 > ink_mono_cjk_400 * 1.25,
		"cjk 400=%.1f 700=%.1f" % [ink_mono_cjk_400, ink_mono_cjk_700])
	_check("JetBrainsMono-VF digit weight scales monotonically (400 < 800)",
		ink_mono_num_400 > 200.0 and ink_mono_num_800 > ink_mono_num_400 * 1.25,
		"num 400=%.1f 800=%.1f" % [ink_mono_num_400, ink_mono_num_800])

	var w1 := mono_700.get_string_size("1", HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
	var w8 := mono_700.get_string_size("8", HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
	var mixed_size := mono_700.get_string_size("返回静滞之门 4810", HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
	var ascent_diff := absf(mono_700.get_ascent(24) - sans_700.get_ascent(24))
	_check("font_mono digits are tabular equal-width", absf(w1 - w8) < 0.05 and w1 > 10.0,
		"w1=%.2f w8=%.2f" % [w1, w8])
	_check("font_mono and font_sans align cleanly on baseline", ascent_diff <= 1.5 and mixed_size.x > 100.0,
		"ascent_diff=%.2f mixed=%s" % [ascent_diff, str(mixed_size)])

	# 3. Layered outline + drop shadow relief on CrystalStyle & light-surface safety
	var title_lbl := CrystalStyle.make_title_label("皇冠双态圣镜", 36)
	var body_lbl := CrystalStyle.make_etched_label("返回静滞之门", 18, CrystalStyle.TEXT_PRIMARY, 700, true)
	var small_lbl := CrystalStyle.make_etched_label("选择", 12, CrystalStyle.TEXT_MUTED, 600)
	var paper_lbl := CrystalStyle.make_etched_label("浅底正文", 16, EditorialStyle.INK, 500, false, 0, true)

	_check("Display title (>=28px) receives 3px dark outline and crisp drop shadow",
		title_lbl.get_theme_constant("outline_size") == 3
		and title_lbl.get_theme_color("font_outline_color").a >= 0.85
		and title_lbl.get_theme_constant("shadow_offset_y") == 3
		and title_lbl.get_theme_constant("shadow_outline_size") >= 1
		and title_lbl.get_theme_color("font_shadow_color").a >= 0.75)
	_check("Standard dark label (18px) receives 2px dark outline and 2px drop shadow",
		body_lbl.get_theme_constant("outline_size") == 2
		and body_lbl.get_theme_constant("shadow_offset_x") == 0
		and body_lbl.get_theme_constant("shadow_offset_y") == 2
		and body_lbl.get_theme_constant("shadow_outline_size") == 1
		and body_lbl.get_theme_color("font_shadow_color").a >= 0.75)
	_check("Small caption (<=13px) uses restrained 1px outline and zero shadow outline",
		small_lbl.get_theme_constant("outline_size") == 1
		and small_lbl.get_theme_constant("shadow_offset_y") == 1
		and small_lbl.get_theme_constant("shadow_outline_size") == 0)
	_check("Light-surface label (on_light=true) receives zero dark outline or shadow",
		paper_lbl.get_theme_constant("outline_size") == 0
		and paper_lbl.get_theme_color("font_outline_color").a <= 0.01
		and paper_lbl.get_theme_color("font_shadow_color").a <= 0.01)

	var btn := Button.new()
	btn.text = "继续游戏"
	CrystalStyle.style_button(btn, true, CrystalStyle.MUTED_BRONZE, 18)
	var tab := Button.new()
	tab.text = "键位绑定"
	CrystalStyle.style_tab(tab, CrystalStyle.MUTED_BRONZE, 18)
	_check("CrystalStyle button and tab apply crisp dark outline",
		btn.get_theme_constant("outline_size") == 2
		and btn.get_theme_color("font_outline_color").a >= 0.85
		and tab.get_theme_constant("outline_size") == 2
		and tab.get_theme_color("font_outline_color").a >= 0.85)

	var crystal_theme := CrystalStyle.build_theme()
	var editorial_theme := EditorialStyle.build_theme()
	_check("CrystalStyle theme configures Label/RichTextLabel/Button relief",
		crystal_theme.get_constant("outline_size", "Label") == 2
		and crystal_theme.get_constant("shadow_offset_y", "Label") == 2
		and crystal_theme.get_constant("outline_size", "RichTextLabel") == 1
		and crystal_theme.get_constant("outline_size", "Button") == 2)
	_check("EditorialStyle light-paper theme keeps zero dark outline on Label/Button",
		editorial_theme.get_constant("outline_size", "Label") == 0
		and editorial_theme.get_constant("outline_size", "Button") == 0)

	# 4. Live UI tree smoke: PauseMenu & CrownForge use embedded fonts with valid sizes
	var pause_menu := PAUSE_MENU_SCRIPT.new() as PauseMenu
	add_child(pause_menu)
	await get_tree().process_frame
	var pause_system_fonts := _count_system_fonts(pause_menu)
	_check("PauseMenu tree uses zero SystemFont overrides", pause_system_fonts == 0,
		"system_fonts=%d" % pause_system_fonts)

	var forge := FORGE_SCENE.instantiate() as CrownForge
	add_child(forge)
	var store := MetaProgressionStore.new()
	var store_path := "user://typography_test_%d.json" % OS.get_process_id()
	store.override_path = store_path
	add_child(store)
	store.will_shards = 4810
	forge.setup(store)
	await get_tree().process_frame
	var forge_system_fonts := _count_system_fonts(forge)
	_check("CrownForge tree uses zero SystemFont overrides", forge_system_fonts == 0,
		"system_fonts=%d" % forge_system_fonts)

	for node in [title_lbl, body_lbl, small_lbl, paper_lbl, btn, tab]:
		node.free()
	forge.queue_free()
	pause_menu.queue_free()
	store.queue_free()
	await get_tree().process_frame
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(store_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(store_path + suffix))
	_finished = true


func _count_system_fonts(root: Node) -> int:
	var count := 0
	if root is Control:
		var ctrl := root as Control
		for key in ["font", "normal_font", "bold_font"]:
			if ctrl.has_theme_font_override(key):
				var f := ctrl.get_theme_font(key)
				if f is SystemFont:
					count += 1
	for child in root.get_children():
		count += _count_system_fonts(child)
	return count
