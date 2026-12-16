extends Node
## Headless regression test for:
## 1) Transparent PNG asset alpha integrity (Logo V1/V2 + 4 modal/menu ornaments)
## 2) Real-time 3D crystal protagonist TitleScreen (protagonist, Pride crown, obsidian pistol,
##    warm-gold temple stage, V1/V2 logo switcher, minimalist menu hover bar & diamond cursor)
## 3) CrystalModalOrnaments break-out frame & focus cursor integration across core modals
##    (MOUSE_FILTER_IGNORE, unclipped overhang, idempotency, CrystalModalMotion sync & teardown).

const TITLE_SCENE := preload("res://ui/title_screen/title_screen.tscn")
const KEEPSAKE_SCRIPT := preload("res://ui/keepsakes/keepsake_cabinet_ui.gd")
const EDICTS_SCRIPT := preload("res://ui/edicts/edicts_heat_ui.gd")
const ARMORY_SCRIPT := preload("res://ui/weapon_armory/weapon_armory.gd")
const INSPECTOR_SCRIPT := preload("res://ui/codex/build_inspector.gd")
const ENDING_SCRIPT := preload("res://ui/ending_menu.gd")

const EXPECTED_ASSETS := [
	"res://assets/ui/title/logo_mindfreak_v1.png",
	"res://assets/ui/title/logo_mindfreak_v2.png",
	"res://assets/ui/ornaments/corner_crown_obsidian.png",
	"res://assets/ui/ornaments/corner_amber_shards.png",
	"res://assets/ui/ornaments/menu_hover_bar.png",
	"res://assets/ui/ornaments/menu_cursor_diamond.png",
]

var _checks := 0
var _failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	tree.create_timer(60.0).timeout.connect(func(): tree.quit(2))

	_test_png_alpha_integrity()
	await _test_title_screen_3d_stage_and_menu()
	await _test_pause_menu_ornaments_and_motion()
	await _test_other_core_modals_ornaments()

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


func _test_png_alpha_integrity() -> void:
	for path in EXPECTED_ASSETS:
		_check("asset exists: " + path.get_file(), ResourceLoader.exists(path))
		var tex := load(path) as Texture2D
		_check("asset loads as Texture2D: " + path.get_file(), tex != null)
		if tex == null:
			continue
		var img := tex.get_image()
		if img == null:
			_check("asset image readable: " + path.get_file(), false)
			continue
		var w := img.get_width()
		var h := img.get_height()
		var c0 := img.get_pixel(0, 0).a
		var c1 := img.get_pixel(w - 1, 0).a
		var c2 := img.get_pixel(0, h - 1).a
		var c3 := img.get_pixel(w - 1, h - 1).a
		var corners_clear := c0 < 0.05 and c1 < 0.05 and c2 < 0.05 and c3 < 0.05
		_check("asset 4 corners transparent: " + path.get_file(), corners_clear,
			"corners=[%.2f, %.2f, %.2f, %.2f]" % [c0, c1, c2, c3])
		# Sample grid for solid body + transparent background presence
		var opaque := 0
		var clear := 0
		var total := 0
		var step_x := maxi(w / 32, 1)
		var step_y := maxi(h / 32, 1)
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
		_check("asset has intact solid body & alpha cutout: " + path.get_file(),
			opaque_ratio >= 0.15 and clear_ratio >= 0.20,
			"opaque=%.2f clear=%.2f" % [opaque_ratio, clear_ratio])


func _test_title_screen_3d_stage_and_menu() -> void:
	var original_path := GameSettings.settings_path
	GameSettings.settings_path = "user://ornaments_title_test_%d.cfg" % OS.get_process_id()

	var title := TITLE_SCENE.instantiate() as TitleScreen
	add_child(title)
	await get_tree().process_frame
	await get_tree().process_frame

	var state := title.bust_state()
	_check("title 3D stage mounts real protagonist body", is_instance_valid(title._body))
	_check("title 3D stage mounts Pride crown", is_instance_valid(title._crown))
	_check("title 3D stage mounts obsidian pistol in RightHand",
		bool(state.get("has_pistol", false)) and is_instance_valid(title._pistol)
		and is_instance_valid(title._pistol_mount) and title._pistol_mount.bone_name == "RightHand")
	_check("title 3D stage has warm-gold rim light and drifting kintsugi dust",
		title.find_child("WarmGoldRim", true, false) != null
		and title.find_child("KintsugiDustMotes", true, false) is MultiMeshInstance3D)

	# Verify V1 / V2 logo switching
	title.set_logo_variant(TitleScreen.LogoVariant.V1_CHAMPAGNE)
	_check("logo V1 variant assigns V1 texture", title.get_logo_texture() == TitleScreen.LOGO_V1)
	title.set_logo_variant(TitleScreen.LogoVariant.V2_OBSIDIAN)
	_check("logo V2 variant assigns V2 texture", title.get_logo_texture() == TitleScreen.LOGO_V2)

	# Verify minimalist menu cursor & hover bar
	var primary := title.find_child("Primary", true, false) as Button
	var settings_btn := title.find_child("Settings", true, false) as Button
	var p_cursor := primary.get_node_or_null(CrystalModalOrnaments.CURSOR_NAME) as Control
	var p_bar := primary.get_node_or_null(CrystalModalOrnaments.HOVER_BAR_NAME) as Control
	_check("title primary button has non-blocking cursor and hover bar",
		p_cursor != null and p_bar != null
		and p_cursor.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and p_bar.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	primary.grab_focus()
	await get_tree().process_frame
	_check("focused primary menu button reveals diamond cursor & hover bar",
		p_cursor.visible and p_bar.visible)
	settings_btn.grab_focus()
	await get_tree().process_frame
	var s_cursor := settings_btn.get_node_or_null(CrystalModalOrnaments.CURSOR_NAME) as Control
	_check("moving focus transfers diamond cursor to settings button",
		not p_cursor.visible and s_cursor != null and s_cursor.visible)

	title.queue_free()
	await get_tree().process_frame
	var cfg_abs := ProjectSettings.globalize_path(GameSettings.settings_path)
	if FileAccess.file_exists(cfg_abs):
		DirAccess.remove_absolute(cfg_abs)
	GameSettings.settings_path = original_path


func _test_pause_menu_ornaments_and_motion() -> void:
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
	_check("PauseMenu attaches CrystalModalOrnaments root inside panel",
		orn_root != null and panel.is_ancestor_of(orn_root) and not panel.clip_contents)
	_check("PauseMenu ornaments all use MOUSE_FILTER_IGNORE",
		orn_root != null and _all_ignore_mouse(orn_root))

	var tl := orn_root.get_node_or_null("CornerCrownObsidian") as Control
	var tr := orn_root.get_node_or_null("CornerAmberShards") as Control
	_check("PauseMenu corner ornaments break outward past frame borders",
		tl != null and tr != null
		and tl.position.x < -10.0 and tl.position.y < -10.0
		and (tr.position.x + tr.size.x) > panel.size.x + 10.0)

	# Verify idempotent re-attach does not duplicate ornament hosts
	CrystalModalOrnaments.attach_frame(panel, {"corner_scale": 1.04})
	var host_count := 0
	for c in panel.get_children():
		if c.name == CrystalModalOrnaments.HOST_NAME:
			host_count += 1
	_check("CrystalModalOrnaments.attach_frame is idempotent", host_count == 1)

	# Open and verify motion + footer hint + clean close teardown
	_check("PauseMenu opens cleanly", pause.try_open())
	await get_tree().create_timer(0.28).timeout
	_check("PauseMenu open settles with scale 1 and intact ornaments",
		pause.visible and panel.scale.is_equal_approx(Vector2.ONE)
		and is_equal_approx(panel.modulate.a, 1.0)
		and CrystalModalOrnaments.has_ornaments(panel))

	# Focus tab and check Hades-style single-line footer hint updates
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


func _test_other_core_modals_ornaments() -> void:
	var specs := [
		["KeepsakeCabinetUI", KEEPSAKE_SCRIPT, "CabinetFrame"],
		["EdictsHeatUI", EDICTS_SCRIPT, "EdictsShell"],
		["WeaponArmory", ARMORY_SCRIPT, ""],
		["BuildInspector", INSPECTOR_SCRIPT, ""],
		["EndingMenu", ENDING_SCRIPT, ""],
	]
	for spec in specs:
		var modal_name: String = spec[0]
		var script_res: GDScript = spec[1]
		var node := script_res.new() as Node
		add_child(node)
		await get_tree().process_frame
		var orn := node.find_child(CrystalModalOrnaments.ROOT_NAME, true, false) as Control
		_check("%s mounts CrystalModalOrnaments" % modal_name, orn != null)
		_check("%s ornaments all MOUSE_FILTER_IGNORE" % modal_name, orn != null and _all_ignore_mouse(orn))
		node.queue_free()
		await get_tree().process_frame
