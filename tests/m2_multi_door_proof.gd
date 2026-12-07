extends Node
## Visual proof generator for M2-1 (1280x720 real Godot renderer):
## 1) 2-door unlocked exit platform (x = -4.2, +4.2) + HUD 房间 1/6
## 2) 3-door unlocked exit platform (x = -5.6, 0.0, +5.6) with Shop / Miniboss / Pride + HUD 房间 2/6
## 3) Post-selection mutual exclusion: chosen door bright, other 2 doors locked & darkened
## 4) Close-up showcase of the 4 newly appended DoorRewardMarker icons (MIND_DUST, PRIDE, RIFT, HAMMER)

var _out_dir := ""
var _saved := 0


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("user://m2_multi_door_proof")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	await get_tree().process_frame
	get_tree().current_scene = null

	await _shot_two_doors()
	await _shot_three_doors_and_lock()
	await _shot_new_markers()

	print("M2 PROOF SAVED %d PNGs to %s" % [_saved, _out_dir])
	get_tree().quit(0 if _saved == 4 else 1)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame
	for _i in 3:
		await get_tree().process_frame


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _out_dir.path_join(filename)
	var err := img.save_png(path)
	if err == OK:
		_saved += 1
		print("SAVED %s (%dx%d)" % [path, img.get_width(), img.get_height()])
	else:
		push_error("Failed saving %s: %d" % [path, err])


func _shot_two_doors() -> void:
	var stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.room_index = 0
	stage.skip_entry_reward = true
	stage.configure_run(0, [], [], 100.0, [])
	stage.configure_exit_doors([
		{"room_index": 1, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.RESONANCE), "is_miniboss": false},
		{"room_index": 1, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.MIND_DUST), "is_miniboss": false},
	])
	add_child(stage)
	await _frames(6)
	stage.player.set_physics_process(false)
	for e in stage.enemies:
		e.queue_free()
	stage.enemies.clear()
	stage.cleared = true
	stage._unlock_gate()
	stage.player.position = Vector3(0.0, 0.1, -9.2)
	stage.player.aim_at(Vector3(0.0, 3.2, -20.0))
	await _frames(6)
	await _save_shot("m2_1_two_doors_unlocked.png")
	stage.queue_free()
	await _frames(3)


func _shot_three_doors_and_lock() -> void:
	# Use open Sloth courtyard at room_index=1 so all 3 exit doors (-5.6, 0, +5.6) are unobstructed.
	var stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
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
	await _frames(6)
	stage.player.set_physics_process(false)
	for e in stage.enemies:
		e.queue_free()
	stage.enemies.clear()
	stage.cleared = true
	stage._unlock_gate()
	stage.player.position = Vector3(0.0, 0.1, -6.5)
	stage.player.aim_at(Vector3(0.0, 3.2, -20.0))
	await _frames(6)
	await _save_shot("m2_2_three_doors_unlocked.png")

	# Select center door (index 1) -> left & right doors lock and dim immediately
	stage.request_exit_door(1)
	await _frames(6)
	await _save_shot("m2_3_door_selected_others_locked.png")
	stage.queue_free()
	await _frames(3)


func _shot_new_markers() -> void:
	var root := Node3D.new()
	add_child(root)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("10131a")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cfd8e6")
	env.ambient_light_energy = 1.0
	world.environment = env
	root.add_child(world)
	var cam := Camera3D.new()
	cam.fov = 48.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 0.2, 11.8), Vector3(0.0, 0.1, 0.0))
	cam.make_current()

	var rewards := [
		DoorRewardMarker.Reward.MIND_DUST,
		DoorRewardMarker.Reward.PRIDE,
		DoorRewardMarker.Reward.RIFT,
		DoorRewardMarker.Reward.HAMMER,
	]
	var xs := [-5.7, -1.9, 1.9, 5.7]
	for i in rewards.size():
		var marker := preload("res://zone/door/door_reward_marker.tscn").instantiate() as DoorRewardMarker
		marker.reward = rewards[i]
		marker.show_frame = true
		marker.hint = "枚举值 = %d" % int(rewards[i])
		marker.position = Vector3(xs[i], 0.9, 0.0)
		root.add_child(marker)
	await _frames(6)
	await _save_shot("m2_4_new_reward_markers.png")
	root.queue_free()
	await _frames(2)
