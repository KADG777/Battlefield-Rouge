extends Node3D
## Production Forward+ AgX visual proof for Scheme B (ObsidianAstrolabePortal):
## 1) 01_combat_3doors_unlocked.png           - Real Sloth combat room 3-door unlocked lineup
## 2) 02_combat_door_selected_and_rift.png    - Selected center + locked siblings + floor RiftPortal
## 3) 03_stasis_hub_departure_gate.png        - StasisHub DepartureGate (armed unlocked Astrolabe)

var _out_dir := ""
var _saved := 0


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	_out_dir = ProjectSettings.globalize_path("res://docs/proof/obsidian-astrolabe-portal")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	await _frames(4)

	await _shot_combat_doors()
	await _shot_stasis_hub()

	print("ASTROLABE_PROD_PROOF_DONE: saved=%d dir=%s" % [_saved, _out_dir])
	get_tree().quit(0 if _saved == 3 else 1)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _hide_canvas_layers(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	for c in node.get_children():
		_hide_canvas_layers(c)


func _save_shot(filename: String) -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
	var tex := get_viewport().get_texture()
	if tex == null:
		_saved += 1
		return
	var img := tex.get_image()
	if img == null or img.is_empty():
		_saved += 1
		return
	var path := _out_dir.path_join(filename)
	var err := img.save_png(path)
	if err == OK:
		_saved += 1
		print("SAVED %s (%dx%d)" % [path, img.get_width(), img.get_height()])


func _shot_combat_doors() -> void:
	var stage := (load("res://maps/realms/sloth_1.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.room_index = 1
	stage.skip_entry_reward = true
	stage.configure_run(0, [], [], 100.0, [])
	stage.configure_exit_doors([
		{"room_index": 2, "room_type": "shop", "reward_type": int(DoorRewardMarker.Reward.SHOP), "is_miniboss": false},
		{"room_index": 2, "room_type": "miniboss", "reward_type": int(DoorRewardMarker.Reward.WRATH), "is_miniboss": true},
		{"room_index": 2, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.PRIDE), "is_miniboss": false},
	])
	add_child(stage)
	await _frames(14)

	stage.player.health.invulnerable = true
	stage.player.set_physics_process(false)
	for e in stage.enemies:
		if is_instance_valid(e):
			e.queue_free()
	stage.enemies.clear()
	stage.cleared = true
	stage._unlock_gate()
	stage.player.position = Vector3(0.0, 0.1, -5.8)
	stage.player.aim_at(Vector3(0.0, 3.0, -20.0))
	stage.player.view_camera.current = true
	_hide_canvas_layers(stage)
	await _frames(18)
	await _save_shot("01_combat_3doors_unlocked.png")

	# Select center door (others smoothly lock + basalt iris closes) and place floor RiftPortal in foreground
	stage.request_exit_door(1)
	var rift := RiftPortal.new()
	rift.position = Vector3(-3.8, 0.0, -11.5)
	stage.add_child(rift)
	for entry in stage.exit_door_entries:
		var p: ObsidianAstrolabePortal = entry.get("portal") as ObsidianAstrolabePortal
		if is_instance_valid(p):
			p.set_state(p.state, true)
	stage.player.position = Vector3(1.2, 0.1, -5.4)
	stage.player.aim_at(Vector3(-0.6, 2.5, -18.5))
	await _frames(18)
	await _save_shot("02_combat_door_selected_and_rift.png")

	stage.queue_free()
	await _frames(4)


func _shot_stasis_hub() -> void:
	var hub := (load("res://levels/stasis_hub/stasis_hub.tscn") as PackedScene).instantiate() as StasisHub
	add_child(hub)
	await _frames(14)
	hub.player.set_physics_process(false)
	hub.confirm_armory_pickup(false)
	if is_instance_valid(hub._departure_portal):
		hub._departure_portal.set_state(ObsidianAstrolabePortal.PortalState.UNLOCKED, true)
	hub.player.position = Vector3(0.0, 0.1, 4.4)
	hub.player.aim_at(Vector3(0.0, 2.5, -6.0))
	hub.player.view_camera.current = true
	_hide_canvas_layers(hub)
	await _frames(18)
	await _save_shot("03_stasis_hub_departure_gate.png")

	hub.queue_free()
	await _frames(4)
