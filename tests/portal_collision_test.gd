extends Node
## Regression suite verifying physical collision on ObsidianAstrolabePortal
## (sealed gate, unlocked single/multi combat doors, StasisHub DepartureGate)
## under both normal walking and Shift dash, while keeping focus/interaction
## and floor RiftPortal enemy traversal intact.

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	var suffix := "" if detail.is_empty() else " (%s)" % detail
	print("%s %s%s" % ["PASS" if ok else "FAIL", label, suffix])
	if not ok:
		_failures += 1


func _physics_frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _make_interact_event() -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = &"interact"
	ev.pressed = true
	return ev


func _freeze_enemies(stage: RealmStage) -> void:
	for e in stage.enemies:
		if is_instance_valid(e):
			e.set_physics_process(false)
			e.set_process(false)


func _place_and_face(player: Player, pos: Vector3, look_target: Vector3) -> void:
	player.cancel_forced_movement()
	player.velocity = Vector3.ZERO
	player.global_position = pos
	player.reset_physics_interpolation()
	player.aim_at(look_target)


func _walk_forward_frames(frames: int) -> void:
	Input.action_press(&"move_forward")
	await _physics_frames(frames)
	Input.action_release(&"move_forward")


func _dash_forward_frames(player: Player, frames: int) -> bool:
	var dashed := [false]
	var cb := func(_dir: Vector3, _spd: float, _dur: float) -> void:
		dashed[0] = true
	player.dash.dashing.connect(cb)
	Input.action_press(&"move_forward")
	Input.action_press(&"dash")
	await _physics_frames(2)
	Input.action_release(&"dash")
	await _physics_frames(maxi(frames - 2, 1))
	Input.action_release(&"move_forward")
	if player.dash.dashing.is_connected(cb):
		player.dash.dashing.disconnect(cb)
	return bool(dashed[0])


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	get_tree().current_scene = null
	MetaProgression.reset_profile()

	await _test_sealed_portal_blocks_walk_and_dash()
	await _test_unlocked_doors_block_dash_keep_focus_and_clear_hidden_sealed()
	await _test_stasis_hub_gate_locked_vs_unlocked()

	print("PORTAL COLLISION TEST: %s (%d checks, %d failures)" % [
		"ALL PASSED" if _failures == 0 else "FAIL", _checks, _failures
	])
	get_tree().quit(0 if _failures == 0 else 1)


func _test_sealed_portal_blocks_walk_and_dash() -> void:
	var stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.room_index = 1
	stage.skip_entry_reward = true
	stage.configure_run(0, [], [], 100.0, [])
	add_child(stage)
	await _physics_frames(3)
	_freeze_enemies(stage)

	var sealed: ObsidianAstrolabePortal = stage._sealed_portal
	var door_pos := sealed.global_position
	var bodies := sealed.find_children("*", "StaticBody3D", true, false)
	var first_body: StaticBody3D = bodies[0] as StaticBody3D if not bodies.is_empty() else null
	_check("Sealed combat portal creates StaticBody3D collider on BOUNDARY layer aligned to portal",
		first_body != null
		and (first_body.collision_layer & CollisionLayers.BOUNDARY) != 0
		and (first_body.collision_layer & CollisionLayers.WORLD) == 0
		and first_body.global_position.distance_to(door_pos) < 0.05,
		"bodies=%d" % bodies.size())

	var player := stage.player
	player.set_physics_process(true)
	var start_pos := door_pos + Vector3(0.0, 0.06, 2.2)
	_place_and_face(player, start_pos, door_pos + Vector3(0.0, 1.5, 0.0))
	await _physics_frames(2)

	await _walk_forward_frames(45)
	var walk_z := player.global_position.z
	_check("Walking into sealed portal is blocked before portal plane",
		walk_z > door_pos.z + 0.35 and walk_z < start_pos.z - 0.5,
		"walk_z=%.3f door_z=%.3f" % [walk_z, door_pos.z])

	_place_and_face(player, start_pos, door_pos + Vector3(0.0, 1.5, 0.0))
	await _physics_frames(2)
	var did_dash := await _dash_forward_frames(player, 24)
	var dash_z := player.global_position.z
	_check("Dashing straight into sealed portal is blocked without tunneling",
		did_dash and dash_z > door_pos.z + 0.35,
		"dashed=%s dash_z=%.3f door_z=%.3f" % [str(did_dash), dash_z, door_pos.z])

	var side_start := door_pos + Vector3(1.15, 0.06, 2.2)
	_place_and_face(player, side_start, door_pos + Vector3(1.15, 1.5, 0.0))
	await _physics_frames(2)
	var side_dash := await _dash_forward_frames(player, 24)
	var side_z := player.global_position.z
	_check("Dashing into off-center outer ring of sealed portal is also blocked",
		side_dash and side_z > door_pos.z + 0.35,
		"dashed=%s side_z=%.3f door_z=%.3f" % [str(side_dash), side_z, door_pos.z])

	stage.queue_free()
	await _frames(3)


func _test_unlocked_doors_block_dash_keep_focus_and_clear_hidden_sealed() -> void:
	var stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.room_index = 1
	stage.skip_entry_reward = true
	stage.configure_run(0, [], [], 100.0, [])
	stage.configure_exit_doors([
		{"room_index": 2, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.WRATH), "is_miniboss": false},
		{"room_index": 2, "room_type": "shop", "reward_type": int(DoorRewardMarker.Reward.SHOP), "is_miniboss": false},
	])
	add_child(stage)
	await _physics_frames(4)
	stage._waves_spawned = stage.total_waves()
	for e in stage.enemies:
		if is_instance_valid(e):
			e.queue_free()
	stage.enemies.clear()
	stage._unlock_gate()
	await _physics_frames(3)

	var player := stage.player
	player.set_physics_process(true)

	# 1. Hidden _sealed_portal in 2-door layout must not leave a phantom blocker at center x=0.
	var anchor_pos: Vector3 = stage._sealed_portal.global_position
	var center_start := anchor_pos + Vector3(0.0, 0.06, 2.0)
	_place_and_face(player, center_start, anchor_pos + Vector3(0.0, 1.5, -2.0))
	await _physics_frames(2)
	await _walk_forward_frames(45)
	_check("Hidden _sealed_portal in 2-door mode leaves center gap clear",
		player.global_position.z < anchor_pos.z - 0.4,
		"player_z=%.3f anchor_z=%.3f" % [player.global_position.z, anchor_pos.z])

	# 2. Unlocked ExitDoor_0 blocks both walk and dash.
	var door0_pos := stage.get_exit_door_position(0)
	var d0_start := door0_pos + Vector3(0.0, 0.06, 2.2)
	_place_and_face(player, d0_start, door0_pos + Vector3(0.0, 1.5, 0.0))
	await _physics_frames(2)
	await _walk_forward_frames(45)
	var d0_walk_z := player.global_position.z
	_check("Walking into unlocked combat exit door is blocked",
		d0_walk_z > door0_pos.z + 0.35 and d0_walk_z < d0_start.z - 0.5,
		"walk_z=%.3f door_z=%.3f" % [d0_walk_z, door0_pos.z])

	_place_and_face(player, d0_start, door0_pos + Vector3(0.0, 1.5, 0.0))
	await _physics_frames(2)
	var d0_dashed := await _dash_forward_frames(player, 24)
	var d0_dash_z := player.global_position.z
	_check("Dashing into unlocked combat exit door is blocked without tunneling",
		d0_dashed and d0_dash_z > door0_pos.z + 0.35,
		"dashed=%s dash_z=%.3f door_z=%.3f" % [str(d0_dashed), d0_dash_z, door0_pos.z])

	# 3. Standing right at the blocked portal still allows gaze focus and interact trigger.
	player.aim_at(door0_pos + Vector3(0.0, 1.6, 0.0))
	await _physics_frames(3)
	var focused := stage.get_focused_interact()
	var near_idx := stage.find_nearest_exit_door()
	var exit_count := [0]
	var exit_idx := [-1]
	stage.exit_requested.connect(func(_s: RealmStage, d: Dictionary) -> void:
		exit_count[0] += 1
		exit_idx[0] = int(d.get("index", -1))
	)
	stage._unhandled_input(_make_interact_event())
	await _frames(2)
	_check("Blocked player standing at unlocked exit door still focuses and triggers interact",
		near_idx == 0
		and int(focused.get("kind", -1)) == InteractFocus.Kind.EXIT_DOOR
		and int(focused.get("index", -1)) == 0
		and exit_count[0] == 1
		and exit_idx[0] == 0,
		"near=%d focused=%s exits=%d idx=%d" % [near_idx, str(focused), exit_count[0], exit_idx[0]])

	stage.queue_free()
	await _frames(3)


func _test_stasis_hub_gate_locked_vs_unlocked() -> void:
	var hub := preload("res://levels/stasis_hub/stasis_hub.tscn").instantiate() as StasisHub
	add_child(hub)
	await _physics_frames(6)

	var player := hub.player
	var portal: ObsidianAstrolabePortal = hub._departure_portal
	var portal_z := portal.global_position.z
	var departures := [0]
	hub.departure_requested.connect(func() -> void: departures[0] += 1)

	# 1. Unarmed (LOCKED): dashing straight into DepartureGate is physically blocked before the portal plane.
	var start_pos := Vector3(0.0, 0.02, portal_z + 2.4)
	_place_and_face(player, start_pos, Vector3(0.0, 1.5, portal_z - 2.0))
	await _physics_frames(2)
	var unarmed_dashed := await _dash_forward_frames(player, 24)
	var unarmed_z := player.global_position.z
	await _physics_frames(2)
	_check("Unarmed StasisHub DepartureGate physically blocks dash without crossing portal",
		unarmed_dashed and unarmed_z > portal_z + 0.35 and departures[0] == 0 and not hub._departing
		and hub._prompt.visible and hub._prompt_label.text.contains("需先武装"),
		"dashed=%s z=%.3f portal_z=%.3f dep=%d prompt=%s" % [
			str(unarmed_dashed), unarmed_z, portal_z, departures[0], hub._prompt_label.text if hub._prompt.visible else "hidden"
		])

	# 2. Armed (UNLOCKED): reset position first, unlock gate, then dash passes through to depart.
	_place_and_face(player, start_pos, Vector3(0.0, 1.5, portal_z - 2.0))
	await _physics_frames(2)
	hub.confirm_armory_pickup(false)
	await _physics_frames(2)
	Input.action_press(&"move_forward")
	Input.action_press(&"dash")
	var steps := 0
	while steps < 90 and departures[0] == 0:
		await get_tree().physics_frame
		if steps == 2:
			Input.action_release(&"dash")
		steps += 1
	Input.action_release(&"move_forward")
	Input.action_release(&"dash")
	_check("Armed StasisHub DepartureGate opens collider so dash passes through to depart",
		departures[0] == 1 and player.position.z < hub._gate.position.z - 0.7,
		"dep=%d z=%.3f steps=%d" % [departures[0], player.position.z, steps])

	hub.queue_free()
	await _frames(3)
