extends Node
## Real-rendered screenshot proof for M1-1:
## 1) HUD C-key Sloth PULSE icon/cooldown + 4.5m amber field VFX in zone_1
## 2) HUD C-key Sorrow PULSE icon/cooldown + 7m blue fan wave VFX in zone_1
## 3) Tab BuildInspector showing all 4 core slots (GUN / BLADE / DASH / PULSE)
## 4) BoonPicker showing PULSE cards and 4-slot owned strip

const ZONE_SCENE := preload("res://maps/zone_1.tscn")
const INSPECTOR_SCENE := preload("res://ui/codex/build_inspector.tscn")
const PICKER_SCRIPT := preload("res://ui/boon_picker/boon_picker.gd")

const SLOTH_GUN := preload("res://buffs/resources/sloth/sloth_gun_pulse.tres")
const FEAR_BLADE := preload("res://buffs/resources/fear/flash_backstab.tres")
const SORROW_DASH := preload("res://buffs/resources/sorrow/sorrow_dash_ribbon.tres")
const SLOTH_PULSE := preload("res://buffs/resources/sloth/sloth_pulse.tres")
const FEAR_PULSE := preload("res://buffs/resources/fear/fear_pulse.tres")
const WRATH_PULSE := preload("res://buffs/resources/wrath/wrath_pulse.tres")
const SORROW_PULSE := preload("res://buffs/resources/sorrow/sorrow_pulse.tres")


func _save(out_dir: String, filename: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var full := out_dir.path_join(filename)
	var err := img.save_png(full)
	print("SAVED %s (%dx%d) err=%d" % [full, img.get_width(), img.get_height(), err])


func _step(frames: int) -> void:
	for _i in frames:
		await get_tree().physics_frame


func _dismiss_pickers(node: Node) -> void:
	for child in node.get_children():
		if child is BoonPicker:
			(child as BoonPicker).dismiss_for_transition()
		else:
			_dismiss_pickers(child)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(45.0, true).timeout.connect(func(): get_tree().quit(2))
	var out_dir := ProjectSettings.globalize_path("res://verification/m1-1")
	DirAccess.make_dir_recursive_absolute(out_dir)

	var zone := ZONE_SCENE.instantiate()
	add_child(zone)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	_dismiss_pickers(get_tree().root)
	get_tree().paused = false
	await get_tree().process_frame

	var player := zone.get_node("Player") as Player
	var boons := player.boons
	var hud := zone.get_node("HUD") as CanvasLayer
	var mag_slot := hud.get_node("AbilityBar/Magazine") as AbilitySlot

	# Position player in clear open lane facing center courtyard.
	player.global_position = Vector3(0.0, 0.2, 12.0)
	player.rotation = Vector3.ZERO
	if "aim_camera" in player and is_instance_valid(player.aim_camera):
		player.aim_camera.rotation = Vector3(-0.14, 0.0, 0.0)
	var forward := Vector3(0.0, -0.14, -1.0).normalized()

	# 1. Sloth PULSE amber field (deployed 4.5m golden dome) + HUD C-key cooling state.
	boons.clear()
	boons.equip(SLOTH_PULSE)
	boons.try_cast_pulse(player.global_position + Vector3(0.0, 1.45, -1.0), Vector3(0.0, -0.26, -1.0).normalized())
	await _step(48)
	mag_slot.advance(0.016)
	await _save(out_dir, "01_hud_and_sloth_amber_vfx.png")

	# 2. Sorrow PULSE 7m fan wave + HUD C-key blue icon & cooldown bar.
	boons.equip(SORROW_PULSE)
	boons.try_cast_pulse(player.global_position + Vector3(0.0, 1.35, -0.8), Vector3(0.0, 0.0, -1.0))
	await _step(8)
	mag_slot.advance(0.016)
	await _save(out_dir, "02_hud_and_sorrow_surge_vfx.png")

	# 3. Tab BuildInspector showing all 4 core slots (GUN / BLADE / DASH / PULSE).
	boons.clear()
	boons.equip(SLOTH_GUN)
	boons.equip(FEAR_BLADE)
	boons.equip(SORROW_DASH)
	boons.equip(WRATH_PULSE)
	var insp_layer := CanvasLayer.new()
	insp_layer.layer = 12
	add_child(insp_layer)
	var inspector := INSPECTOR_SCENE.instantiate() as BuildInspector
	inspector.player = player
	insp_layer.add_child(inspector)
	inspector.try_open()
	await get_tree().process_frame
	await get_tree().create_timer(0.25, true).timeout
	await _save(out_dir, "03_tab_build_inspector_4slots.png")
	inspector.close()
	await get_tree().create_timer(0.25, true).timeout
	insp_layer.queue_free()
	get_tree().paused = false

	# 4. BoonPicker showing PULSE cards + 4-slot owned strip.
	var picker := PICKER_SCRIPT.new() as BoonPicker
	add_child(picker)
	picker.setup([SLOTH_PULSE, FEAR_PULSE, SORROW_PULSE], boons, "选择心魔脉冲赐福", 2)
	await get_tree().create_timer(0.3, true).timeout
	await _save(out_dir, "04_boon_picker_4slots.png")
	picker.dismiss_for_transition()
	picker.queue_free()

	print("PULSE SLOT PROOF DONE")
	get_tree().quit(0)
