extends Node
## Headless regression test for:
## 1) Four-crystal poster logo PNG alpha integrity & removal of old ornament PNGs
## 2) Restored minimalist TitleScreen (orthogonal bright white faceted 3D crystal protagonist,
##    glowing 6-peak Pride crown, dark charcoal pillar gallery, frameless left column with only
##    crowned self, one-line wordmark and clean vertical options)
## 3) Restrained pure-code geometric CrystalModalOrnaments across core modals
##    (MOUSE_FILTER_IGNORE, zero textured baroque clusters, idempotency, CrystalModalMotion sync).

const TITLE_SCENE := preload("res://ui/title_screen/title_screen.tscn")
const KEEPSAKE_SCRIPT := preload("res://ui/keepsakes/keepsake_cabinet_ui.gd")
const EDICTS_SCRIPT := preload("res://ui/edicts/edicts_heat_ui.gd")
const ARMORY_SCRIPT := preload("res://ui/weapon_armory/weapon_armory.gd")
const INSPECTOR_SCRIPT := preload("res://ui/codex/build_inspector.gd")
const ENDING_SCRIPT := preload("res://ui/ending_menu.gd")

const LOGO_ASSET := "res://assets/ui/title/logo_mindfreak.png"
const REMOVED_AI_ASSETS := [
	"res://assets/ui/title/logo_mindfreak_v1.png",
	"res://assets/ui/title/logo_mindfreak_v2.png",
	"res://assets/ui/ornaments/corner_crown_obsidian.png",
	"res://assets/ui/ornaments/corner_amber_shards.png",
	"res://assets/ui/ornaments/menu_hover_bar.png",
	"res://assets/ui/ornaments/menu_cursor_diamond.png",
]
const FORBIDDEN_TITLE_COPY := [
	"THRESHOLD // 静滞之门",
	"在停摆的那一刻，醒来。",
	"不再完美，但终于完整。",
]

var _checks := 0
var _failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	tree.create_timer(60.0).timeout.connect(func(): tree.quit(2))

	_test_logo_alpha_and_ai_asset_cleanup()
	await _test_minimal_title_screen_and_3d_portrait()
	await _test_pause_menu_minimal_ornaments_and_motion()
	await _test_other_core_modals_minimal_ornaments()

	var ok := _failures == 0
	print("TITLE_AND_MODAL_ORNAMENTS_TEST %s (%d checks, %d failed)" % [
		"ALL PASSED" if ok else "FAIL", _checks, _failures])
	tree.quit(0 if ok else 1)


func _check(label: String, passed: bool, detail := "") -> void:
	_checks += 1
	if not passed:
		_failures += 1
		var suffix := (" -- " + detail) if not detail.is_empty() else ""
		print("[FAIL] %s%s" % [label, suffix])
	else:
		print("[ok] %s" % label)


func _all_ignore_mouse(node: Node) -> bool:
	if node is Control and (node as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return false
	for child in node.get_children():
		if not _all_ignore_mouse(child):
			return false
	return true


func _has_any_texture_rect(node: Node) -> bool:
	if node is TextureRect:
		return true
	for child in node.get_children():
		if _has_any_texture_rect(child):
			return true
	return false


func _collect_visible_label_texts(node: Node, out: Array[String]) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return
	if node is Label:
		var text := (node as Label).text.strip_edges()
		if not text.is_empty():
			out.append(text)
	for child in node.get_children():
		if child.name == "PauseMenu" or child.name == "Confirmation":
			continue
		_collect_visible_label_texts(child, out)


func _test_logo_alpha_and_ai_asset_cleanup() -> void:
	for old_path in REMOVED_AI_ASSETS:
		_check("removed AI ornament asset: " + old_path.get_file(), not ResourceLoader.exists(old_path))

	_check("poster logo exists", ResourceLoader.exists(LOGO_ASSET))
	var tex := load(LOGO_ASSET) as Texture2D
	_check("poster logo loads as Texture2D", tex != null)
	if tex == null:
		return
	var img := tex.get_image()
	_check("poster logo image readable", img != null)
	if img == null:
		return
	var w := img.get_width()
	var h := img.get_height()
	_check("poster logo is wide high-res render", w >= 1200 and h >= 300, "%dx%d" % [w, h])
	var c0 := img.get_pixel(0, 0).a
	var c1 := img.get_pixel(w - 1, 0).a
	var c2 := img.get_pixel(0, h - 1).a
	var c3 := img.get_pixel(w - 1, h - 1).a
	_check("poster logo 4 corners are transparent",
		c0 < 0.05 and c1 < 0.05 and c2 < 0.05 and c3 < 0.05,
		"corners=[%.2f, %.2f, %.2f, %.2f]" % [c0, c1, c2, c3])

	var opaque := 0
	var clear := 0
	var total := 0
	var step_x := maxi(w / 48, 1)
	var step_y := maxi(h / 24, 1)
	for y in range(0, h, step_y):
		for x in range(0, w, step_x):
			var a := img.get_pixel(x, y).a
			total += 1
			if a > 0.90:
				opaque += 1
			elif a < 0.05:
				clear += 1
	var opaque_ratio := float(opaque) / maxf(float(total), 1.0)
	var clear_ratio := float(clear) / maxf(float(total), 1.0)
	_check("poster logo has crisp opaque letter body & clean alpha cutout",
		opaque_ratio >= 0.14 and clear_ratio >= 0.35,
		"opaque=%.2f clear=%.2f" % [opaque_ratio, clear_ratio])


func _test_minimal_title_screen_and_3d_portrait() -> void:
	var original_path := GameSettings.settings_path
	GameSettings.settings_path = "user://ornaments_title_test_%d.cfg" % OS.get_process_id()

	var title := TITLE_SCENE.instantiate() as TitleScreen
	add_child(title)
	await get_tree().process_frame
	await get_tree().process_frame

	_check("title 3D stage mounts real protagonist body", is_instance_valid(title._body))
	_check("title 3D stage mounts Pride crown", is_instance_valid(title._crown))
	_check("title camera restored to original orthogonal close-up bust",
		title._camera.projection == Camera3D.PROJECTION_ORTHOGONAL
		and is_equal_approx(title._camera.size, 0.99))
	var world_env := title.get_node("Gallery/WorldEnvironment") as WorldEnvironment
	_check("title backdrop restored to dark charcoal #0c0e14",
		world_env.environment.background_color.is_equal_approx(Color("0c0e14")))
	_check("title removes ornate warm rim and floating dust motes",
		title.find_child("WarmGoldRim", true, false) == null
		and title.find_child("KintsugiDustMotes", true, false) == null)
	var wordmark := title.get_logo_texture() as AtlasTexture
	_check("one-line wordmark uses the poster PNG without the empty top and bottom margins",
		wordmark != null and wordmark == TitleScreen.LOGO_TEXTURE
		and wordmark.atlas == load(LOGO_ASSET)
		and wordmark.get_width() > 5 * wordmark.get_height()
		and Rect2(Vector2.ZERO, wordmark.atlas.get_size()).encloses(wordmark.region))
	var emblem := title.find_child("CrownedSelf", true, false) as TextureRect
	var logo := title.find_child("TitleLogo", true, false) as TextureRect
	_check("crowned self sits above the wordmark, clear of the buttons",
		emblem != null and emblem.texture == TitleScreen.CROWN_MARK and emblem.is_visible_in_tree()
		and logo != null and logo.is_visible_in_tree() and _all_ignore_mouse(logo.get_parent())
		and emblem.get_global_rect().end.y <= logo.global_position.y
		and logo.get_global_rect().end.y <= title._primary.global_position.y)

	var visible_labels: Array[String] = []
	_collect_visible_label_texts(title, visible_labels)
	for bad_copy in FORBIDDEN_TITLE_COPY:
		var found := visible_labels.any(func(t: String) -> bool: return t.contains(bad_copy))
		_check("title omits redundant slogan '%s'" % bad_copy, not found, str(visible_labels))

	var primary := title.find_child("Primary", true, false) as Button
	var settings_btn := title.find_child("Settings", true, false) as Button
	_check("title buttons have zero textured AI hover bars or diamond cursors",
		primary != null and not _has_any_texture_rect(primary)
		and settings_btn != null and not _has_any_texture_rect(settings_btn))

	primary.grab_focus()
	await get_tree().process_frame
	var focused_sb := primary.get_theme_stylebox("normal") as StyleBoxFlat
	_check("focused title button shows restrained left accent line",
		focused_sb != null and focused_sb.border_width_left == 3)
	settings_btn.grab_focus()
	await get_tree().process_frame
	var unfocused_sb := primary.get_theme_stylebox("normal") as StyleBoxFlat
	_check("moving focus restores primary button idle border width",
		unfocused_sb != null and unfocused_sb.border_width_left == 2)

	title.queue_free()
	await get_tree().process_frame
	var cfg_abs := ProjectSettings.globalize_path(GameSettings.settings_path)
	if FileAccess.file_exists(cfg_abs):
		DirAccess.remove_absolute(cfg_abs)
	GameSettings.settings_path = original_path


func _test_pause_menu_minimal_ornaments_and_motion() -> void:
	PauseMenu.allow_headless = true
	var prev_instant := CrystalModalMotion.headless_instant_close
	CrystalModalMotion.headless_instant_close = false
	var prev_path := GameSettings.settings_path
	GameSettings.settings_path = "user://ornaments_pause_test_%d.cfg" % OS.get_process_id()

	var settings := GameSettings.new()
	settings.reduced_motion = false
	var pause := PauseMenu.new()
	add_child(pause)
	pause.setup(settings)
	await get_tree().process_frame

	var panel := pause._panel
	var orn_root := CrystalModalOrnaments.get_ornaments_root(panel)
	_check("PauseMenu attaches minimal CrystalModalOrnaments inside panel",
		orn_root != null and panel.is_ancestor_of(orn_root))
	_check("PauseMenu ornaments use MOUSE_FILTER_IGNORE",
		orn_root != null and _all_ignore_mouse(orn_root))
	_check("PauseMenu ornaments are pure-code geometric lines with zero AI TextureRect clusters",
		orn_root != null and not _has_any_texture_rect(orn_root)
		and orn_root.get_node_or_null("MinimalFrameGeometry") != null)

	# Verify idempotent re-attach does not duplicate ornament hosts
	CrystalModalOrnaments.attach_frame(panel, {"show_finials": true})
	var host_count := 0
	for c in panel.get_children():
		if c.name == CrystalModalOrnaments.HOST_NAME:
			host_count += 1
	_check("CrystalModalOrnaments.attach_frame is idempotent", host_count == 1)

	# Open and verify motion + footer hint + clean close teardown
	_check("PauseMenu opens cleanly", pause.try_open())
	await get_tree().create_timer(0.28).timeout
	_check("PauseMenu open settles with scale 1 and intact minimal ornaments",
		pause.visible and panel.scale.is_equal_approx(Vector2.ONE)
		and is_equal_approx(panel.modulate.a, 1.0)
		and CrystalModalOrnaments.has_ornaments(panel))

	pause._tab_bindings.grab_focus()
	await get_tree().process_frame
	_check("PauseMenu footer hint updates on tab focus",
		is_instance_valid(pause._footer_hint) and pause._footer_hint.text.contains("快捷键"))

	pause.close()
	await get_tree().create_timer(0.22).timeout
	_check("PauseMenu close via CrystalModalMotion hides cleanly without ghosting",
		not pause.visible and not pause.is_open()
		and panel.scale.is_equal_approx(Vector2.ONE)
		and is_equal_approx(panel.modulate.a, 1.0))

	pause.queue_free()
	await get_tree().process_frame
	CrystalModalMotion.headless_instant_close = prev_instant
	var cfg_abs := ProjectSettings.globalize_path(GameSettings.settings_path)
	if FileAccess.file_exists(cfg_abs):
		DirAccess.remove_absolute(cfg_abs)
	GameSettings.settings_path = prev_path


func _test_other_core_modals_minimal_ornaments() -> void:
	var specs := [
		["KeepsakeCabinetUI", KEEPSAKE_SCRIPT],
		["EdictsHeatUI", EDICTS_SCRIPT],
		["WeaponArmory", ARMORY_SCRIPT],
		["BuildInspector", INSPECTOR_SCRIPT],
		["EndingMenu", ENDING_SCRIPT],
	]
	for spec in specs:
		var modal_name: String = spec[0]
		var script_res: GDScript = spec[1]
		var node := script_res.new() as Node
		add_child(node)
		await get_tree().process_frame
		var orn := node.find_child(CrystalModalOrnaments.ROOT_NAME, true, false) as Control
		_check("%s mounts minimal CrystalModalOrnaments" % modal_name, orn != null)
		_check("%s ornaments are non-blocking pure geometry" % modal_name,
			orn != null and _all_ignore_mouse(orn) and not _has_any_texture_rect(orn))
		node.queue_free()
		await get_tree().process_frame
