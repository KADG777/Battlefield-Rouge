extends Node
## Real 1280x720 rendered visual proof generator for M5-2 Weapon Aspects.
## Captures:
## 1) docs/proof/m5-2/01_weapon_aspects_armory_ui.png
## 2) docs/proof/m5-2/02_prism_refractor_tower_360.png
## 3) docs/proof/m5-2/03_gatling_thermostat_zone.png

const HUB_SCENE := preload("res://levels/stasis_hub/stasis_hub.tscn")
const SLOTH_ARENA := preload("res://maps/realms/sloth_boss.tscn")
const SORROW_STAGE := preload("res://maps/realms/sorrow_1.tscn")
const ENEMY_SCENE := preload("res://actors/enemy/sloth/sloth_realm_enemy.tscn")

var _out_dir := ""


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("res://docs/proof/m5-2")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	await _frames(4)
	print("M5-2 PROOF START -> %s (viewport=%s)" % [_out_dir, str(get_viewport().get_visible_rect().size)])

	var prev_meta := MetaProgression._payload()
	MetaProgression.reset_profile()
	MetaProgression.settle_run("m5-2-proof-seed", 600, 48)
	for wid in ["rifle", "shotgun", "gatling", "laser"]:
		MetaProgression.unlock_weapon(wid)
	MetaProgression.upgrade_weapon("laser")
	MetaProgression.upgrade_weapon("laser")
	MetaProgression.unlock_aspect("laser_refractor")
	MetaProgression.upgrade_aspect("laser_refractor")
	MetaProgression.upgrade_aspect("laser_refractor") # Rank 3
	MetaProgression.unlock_aspect("laser_slumber")
	MetaProgression.upgrade_aspect("laser_slumber") # Rank 2
	MetaProgression.equip_weapon("laser")
	MetaProgression.equip_aspect("laser", "laser_refractor")
	MetaProgression.unlock_aspect("gatling_thermostat")
	MetaProgression.upgrade_aspect("gatling_thermostat")
	MetaProgression.upgrade_aspect("gatling_thermostat") # Rank 3
	MetaProgression.equip_aspect("gatling", "gatling_thermostat")

	# --- Shot 1: StasisHub WeaponArmory 3-Aspect UI + Side-by-Side 3D Crystal Gun Material Comparison ---
	var hub := HUB_SCENE.instantiate() as StasisHub
	add_child(hub)
	await _frames(8)
	var armory := load("res://ui/weapon_armory/weapon_armory.tscn").instantiate() as WeaponArmory
	hub.add_child(armory)
	armory.setup(MetaProgression, hub.player)
	armory.select_weapon("laser")
	await _frames(14)
	await _capture("01_weapon_aspects_armory_ui.png")
	armory.close()
	await _frames(3)
	hub.queue_free()
	await _frames(5)

	# --- Shot 2: Prism Laser "律令·折射塔" (C-key Platinum Prism Tower + 360-deg 5-Beam Homing Split) ---
	var stage2 := SLOTH_ARENA.instantiate() as RealmStage
	stage2.campaign = false
	stage2.boss_room = false
	stage2.run_seed = 5202
	add_child(stage2)
	await _frames(10)
	stage2.set_process(false)
	stage2.set_physics_process(false)
	var p2 := stage2.player
	p2.set_physics_process(false)
	p2.weapon.set_process(false)
	p2.combat_enabled = true
	p2.weapon.visible = true
	p2.weapon.trigger_enabled = true
	p2.equip_weapon("laser", 3, "laser_refractor", 3)
	p2.global_position = Vector3(0.0, 0.1, 15.0)
	p2.rotation = Vector3.ZERO
	p2._head.rotation = Vector3(-0.08, 0.0, 0.0)
	p2._camera.rotation = Vector3.ZERO

	# Clear default enemies and place 5 real realm enemies in a wide 360-deg ring around the prism tower
	for node in stage2.find_children("*", "Enemy", true, false):
		node.queue_free()
	await _frames(3)
	var tower_pos := Vector3(0.0, 0.05, 7.6)
	var ring_positions: Array[Vector3] = [
		Vector3(-4.8, 0.1, 8.8),
		Vector3(4.8, 0.1, 8.8),
		Vector3(-3.8, 0.1, 3.6),
		Vector3(3.8, 0.1, 3.6),
		Vector3(0.0, 0.1, 1.8),
	]
	for epos in ring_positions:
		var enemy := ENEMY_SCENE.instantiate() as Node3D
		enemy.position = epos
		stage2.add_child(enemy)
		if "boon_stunned" in enemy:
			enemy.boon_stunned = true
		enemy.look_at(Vector3(tower_pos.x, epos.y, tower_pos.z), Vector3.UP)
	await _physics_frames(3)

	# Deploy Platinum Prism Tower via real C-key aspect pipeline and fire main laser beam directly into its crystal core
	var tower := p2.weapon.aspect_behaviors._deploy_prism_tower(tower_pos + Vector3(0.0, 2.0, 0.0), Vector3.DOWN)
	if is_instance_valid(tower):
		tower.global_position = tower_pos
	await _physics_frames(3)
	var aim_pt := tower.core_global_position() if is_instance_valid(tower) else tower_pos + Vector3.UP * 1.4
	p2._camera.look_at(aim_pt, Vector3.UP)
	p2.view_camera.global_transform = p2._camera.global_transform
	p2.weapon.beam_heat = 0.85
	for _tick in 4:
		p2.weapon._step_beam(0.04)
		if is_instance_valid(tower):
			tower._process(0.04)
		await _frames(1)
	await _frames(4)
	await _capture("02_prism_refractor_tower_360.png")
	stage2.queue_free()
	await _frames(5)

	# --- Shot 3: Obsidian Gatling "律令·恒温芯" (45%-75% Golden Zone Gauge + Diegetic Rail + Combat Showcase) ---
	var stage3 := SORROW_STAGE.instantiate() as RealmStage
	stage3.campaign = false
	stage3.run_seed = 5203
	add_child(stage3)
	await _frames(10)
	stage3.set_process(false)
	stage3.set_physics_process(false)
	var p3 := stage3.player
	p3.set_physics_process(false)
	p3.weapon.set_process(false)
	p3.combat_enabled = true
	p3.weapon.visible = true
	p3.weapon.trigger_enabled = true
	p3.equip_weapon("gatling", 4, "gatling_thermostat", 3)
	p3.global_position = Vector3(0.0, 0.1, 15.2)
	p3.rotation = Vector3.ZERO
	p3._head.rotation = Vector3(-0.04, 0.0, 0.0)
	p3._camera.rotation = Vector3.ZERO
	p3.weapon.spin_progress = 1.0
	p3.weapon.overheat_heat = 0.62 # Dead-center inside 45%-75% Golden Zone!
	p3.weapon.ammo = 78
	p3.weapon.aspect_behaviors.step_aspect(0.02)

	# Stage enemies + active tracer & Sorrow tide curtain ring along the open reflective water aisle
	for node in stage3.find_children("*", "Enemy", true, false):
		node.queue_free()
	await _frames(3)
	for pos3 in [Vector3(-2.6, 0.1, 6.2), Vector3(0.0, 0.1, 4.4), Vector3(2.8, 0.1, 6.0)]:
		var e3 := ENEMY_SCENE.instantiate() as Node3D
		e3.position = pos3
		stage3.add_child(e3)
		if "boon_stunned" in e3:
			e3.boon_stunned = true
		e3.look_at(Vector3(0.0, pos3.y, 15.2), Vector3.UP)
	await _physics_frames(2)
	p3._camera.look_at(Vector3(0.0, 1.35, 4.4), Vector3.UP)
	p3.view_camera.global_transform = p3._camera.global_transform
	# Fire a golden-zone shot (0 ammo spent) + spawn one crystalline tide curtain ahead for mechanism showcase
	p3.weapon._cooldown = 0.0
	p3.weapon.try_fire()
	p3.weapon.overheat_heat = 0.62
	p3.weapon.aspect_behaviors.step_aspect(0.02)
	var wave := WeaponAspectVFX.spawn_tide_curtain(stage3, Vector3(0.0, 0.06, 7.6), 5.6)
	if is_instance_valid(wave) and wave is WeaponAspectVFX.ExpandingVFX:
		(wave as WeaponAspectVFX.ExpandingVFX)._process(0.18)
	await _frames(4)
	await _capture("03_gatling_thermostat_zone.png")
	stage3.queue_free()

	MetaProgression._restore(prev_meta)
	await _frames(3)
	print("M5-2 PROOF COMPLETE")
	get_tree().quit(0)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _physics_frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _capture(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var full := _out_dir.path_join(filename)
	var err := img.save_png(full)
	if err != OK:
		push_error("Failed to save proof screenshot: %s (err=%d)" % [full, err])
		return
	print("SAVED PROOF: %s (%dx%d)" % [full, img.get_width(), img.get_height()])
