extends Node
## Live GPU screenshot proof for two-stage Low-HP Warning (Restrained Matte Obsidian Crystal).
## Run with a native GPU display (writes PNGs outside git):
##   godot --path . res://tests/low_hp_warning_proof.tscn -- --out=/tmp/low_hp_verify
## Produces 3 full-HUD real-render 1920x1080 PNGs:
##   01_normal_full_hp.png
##   02_warning_30pct.png
##   03_critical_15pct.png

var _out_dir := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.is_empty():
		push_error("Missing --out=<dir>")
		get_tree().quit(1)
		return
	if _out_dir.begins_with("res://") or _out_dir.begins_with("user://"):
		_out_dir = ProjectSettings.globalize_path(_out_dir)
	if DisplayServer.get_name() == "headless":
		push_error("low_hp_warning_proof requires a live GPU display")
		get_tree().quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_out_dir) != OK:
		push_error("Cannot create output directory: " + _out_dir)
		get_tree().quit(1)
		return

	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	get_viewport().size = Vector2i(1920, 1080)
	await _frames(4)

	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(1042, false)
	RunDirector.order.assign([0, 1, 2, 3])
	RunDirector.add_mind_dust(180)

	var stage := (load("res://maps/realms/sloth_1.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	add_child(stage)
	await _frames(10)

	var player := stage.player
	player.set_process(false)
	player.set_physics_process(false)
	player.dash.set_physics_process(false)
	for enemy: Enemy in stage.enemies:
		if is_instance_valid(enemy):
			enemy.set_process(false)
			enemy.set_physics_process(false)

	var hud: RealmHUD = stage.hud
	var health := player.health
	health.shield_points = 0.0

	# 1) Normal full HP baseline (100%)
	health.health = health.max_health
	hud.vitals.setup(player)
	hud.combat_feedback.clear_low_hp()
	hud.hurt_feedback.clear()
	await _frames(8)
	var img_normal := await _grab()
	img_normal.save_png(_out_dir.path_join("01_normal_full_hp.png"))
	print("SHOT 01_normal_full_hp hp=%.0f/%.0f tier=%d alpha=%.3f" % [
		health.health, health.max_health, hud.combat_feedback.low_hp_tier, hud.hurt_feedback.color.a
	])

	# 2) Warning state (~30% HP)
	health.health = health.max_health * 0.30
	hud.vitals.delayed_health = health.health
	hud.vitals._trail.reset(health.health)
	for _i in 90:
		await get_tree().process_frame
		if hud.combat_feedback.low_hp_tier == LowHpState.Tier.WARNING and hud.hurt_feedback.color.a >= 0.24:
			break
	var img_warn := await _grab()
	img_warn.save_png(_out_dir.path_join("02_warning_30pct.png"))
	print("SHOT 02_warning_30pct hp=%.0f/%.0f tier=%d alpha=%.3f crit=%.3f vitals_warn=%s vitals_crit=%s" % [
		health.health, health.max_health, hud.combat_feedback.low_hp_tier,
		hud.hurt_feedback.color.a, hud.combat_feedback.low_hp_critical_blend,
		str(hud.vitals.warning), str(hud.vitals.critical)
	])

	# 3) Critical state (~15% HP)
	health.health = health.max_health * 0.15
	hud.vitals.delayed_health = health.health
	hud.vitals._trail.reset(health.health)
	for _i in 120:
		await get_tree().process_frame
		if hud.combat_feedback.low_hp_tier == LowHpState.Tier.CRITICAL \
			and hud.combat_feedback.low_hp_critical_blend >= 0.90 \
			and hud.hurt_feedback.color.a >= 0.46:
			break
	var img_crit := await _grab()
	img_crit.save_png(_out_dir.path_join("03_critical_15pct.png"))
	print("SHOT 03_critical_15pct hp=%.0f/%.0f tier=%d alpha=%.3f crit=%.3f vitals_warn=%s vitals_crit=%s" % [
		health.health, health.max_health, hud.combat_feedback.low_hp_tier,
		hud.hurt_feedback.color.a, hud.combat_feedback.low_hp_critical_blend,
		str(hud.vitals.warning), str(hud.vitals.critical)
	])

	# Pixel sanity check: center aiming pixel stays clear, outer edge tints cleanly
	var w := img_normal.get_width()
	var h := img_normal.get_height()
	var c_norm := img_normal.get_pixel(w / 2, h / 2)
	var c_warn := img_warn.get_pixel(w / 2, h / 2)
	var c_crit := img_crit.get_pixel(w / 2, h / 2)
	var e_norm := img_normal.get_pixel(16, h / 2)
	var e_warn := img_warn.get_pixel(16, h / 2)
	var e_crit := img_crit.get_pixel(16, h / 2)
	var center_diff_warn := Vector3(c_warn.r - c_norm.r, c_warn.g - c_norm.g, c_warn.b - c_norm.b).length()
	var center_diff_crit := Vector3(c_crit.r - c_norm.r, c_crit.g - c_norm.g, c_crit.b - c_norm.b).length()
	var edge_red_norm := e_norm.r - e_norm.g
	var edge_red_warn := e_warn.r - e_warn.g
	var edge_red_crit := e_crit.r - e_crit.g
	print("PIXELS center_diff_warn=%.4f center_diff_crit=%.4f edge_r_minus_g=[%.3f, %.3f, %.3f]" % [
		center_diff_warn, center_diff_crit, edge_red_norm, edge_red_warn, edge_red_crit
	])

	stage.queue_free()
	await _frames(3)
	get_tree().quit(0)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _grab() -> Image:
	await _frames(4)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()
