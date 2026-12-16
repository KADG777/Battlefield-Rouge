extends Node
## Regression suite for Boss post-combat PortableKeepsakeBox vs Exit Portal F-key gaze focus arbitration.
## Verifies:
## 1) InteractFocus unit grid across overlapping positions, back-facing guard, solo fallback, and multi-door focus.
## 2) Real Boss stage end-room integration: same overlap position looking at portal vs looking at keepsake box,
##    back-facing box in front of portal, solo keepsake box fallback, multi-door gaze switching, and
##    100% alignment between visual/HUD prompts and actual [F] interact dispatch.

const SLOTH_BOSS := preload("res://maps/realms/sloth_boss.tscn")

var _fails: Array[String] = []
var _checks := 0
var _capture_dir := ""


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			_capture_dir = arg.trim_prefix("--capture-dir=")
	if not _capture_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(_capture_dir)
	await _frames(2)

	_test_interact_focus_unit_grid()
	await _test_boss_transition_focus_and_dispatch()
	await _test_multi_door_gaze_focus()
	await _test_combat_locked_rift_rejection_dispatch()

	if _fails.is_empty():
		print("PASS boss_keepsake_portal_focus_test (%d checks)" % _checks)
		get_tree().quit(0)
	else:
		for f in _fails:
			printerr("FAIL: %s" % f)
		printerr("boss_keepsake_portal_focus_test FAILED (%d/%d)" % [_fails.size(), _checks])
		get_tree().quit(1)


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_fails.append("%s%s" % [label, "" if detail.is_empty() else " (%s)" % detail])


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame
		await get_tree().physics_frame


func _capture_if_enabled(filename: String) -> void:
	if _capture_dir.is_empty():
		return
	for _i in 6:
		await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var out_path := _capture_dir.path_join(filename)
		var err := img.save_png(out_path)
		_check("Capture screenshot %s succeeded" % filename, err == OK, "err=%d" % err)


func _make_interact_event() -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	return ev


func _test_interact_focus_unit_grid() -> void:
	var door_pos := Vector3(0.0, 1.6, 0.0)
	var box_pos := Vector3(3.2, 1.05, 2.4)

	# 1. Solo candidate fallback works even when facing directly away (preserves existing non-aimed tests).
	var solo_candidates: Array[Dictionary] = [
		InteractFocus.make_candidate(InteractFocus.Kind.KEEPSAKE_BOX, box_pos, 1.8, KeepsakeBox.INTERACT_RANGE),
	]
	var solo_res := InteractFocus.pick(Vector3(1.8, 1.6, 3.8), Vector3(-0.7, 0.0, 0.7).normalized(), solo_candidates)
	_check("Unit: solo keepsake box still focuses when facing away",
		int(solo_res["kind"]) == InteractFocus.Kind.KEEPSAKE_BOX and float(solo_res["dot"]) < 0.0,
		"got=%s" % str(solo_res))

	# 2. Multi-position overlap grid: looking at door always wins door; looking at box always wins box.
	var grid_points: Array[Vector3] = [
		Vector3(1.2, 1.6, 1.0),
		Vector3(1.6, 1.6, 1.3),
		Vector3(1.8, 1.6, 1.5),
		Vector3(2.0, 1.6, 1.8),
		Vector3(1.5, 1.6, 2.1),
	]
	for p in grid_points:
		var dist_door := Vector2(p.x, p.z).length()
		var dist_box := Vector2(p.x - box_pos.x, p.z - box_pos.z).length()
		var cands: Array[Dictionary] = [
			InteractFocus.make_candidate(InteractFocus.Kind.KEEPSAKE_BOX, box_pos, dist_box, KeepsakeBox.INTERACT_RANGE),
			InteractFocus.make_candidate(InteractFocus.Kind.EXIT_DOOR, door_pos, dist_door, RealmStage.EXIT_INTERACT_RANGE, 0),
		]
		var look_door := (door_pos - p).normalized()
		var look_box := (box_pos - p).normalized()
		var res_door := InteractFocus.pick(p, look_door, cands)
		var res_box := InteractFocus.pick(p, look_box, cands)
		_check("Unit grid %s looking at door picks EXIT_DOOR" % str(p),
			int(res_door["kind"]) == InteractFocus.Kind.EXIT_DOOR and int(res_door["index"]) == 0,
			"got=%s" % str(res_door))
		_check("Unit grid %s looking at box picks KEEPSAKE_BOX" % str(p),
			int(res_box["kind"]) == InteractFocus.Kind.KEEPSAKE_BOX,
			"got=%s" % str(res_box))

	# 3. Back-facing guard: player close to box but facing portal (box behind with dot < 0.35).
	var near_box_origin := Vector3(2.1, 1.6, 1.6)
	var back_cands: Array[Dictionary] = [
		InteractFocus.make_candidate(InteractFocus.Kind.KEEPSAKE_BOX, box_pos, 1.35, KeepsakeBox.INTERACT_RANGE),
		InteractFocus.make_candidate(InteractFocus.Kind.EXIT_DOOR, door_pos, 2.64, RealmStage.EXIT_INTERACT_RANGE, 0),
	]
	var res_back := InteractFocus.pick(near_box_origin, (door_pos - near_box_origin).normalized(), back_cands)
	_check("Unit: back-facing keepsake box cannot steal focus from looked-at portal even when closer",
		int(res_back["kind"]) == InteractFocus.Kind.EXIT_DOOR,
		"got=%s" % str(res_back))

	# 4. Headless dummy Node3D fallback (no camera / view_forward method -> uses -global_basis.z).
	var dummy := Node3D.new()
	add_child(dummy)
	dummy.global_position = Vector3(1.6, 0.0, 1.3)
	dummy.look_at(Vector3(0.0, 0.0, 0.0), Vector3.UP)
	var dummy_res := InteractFocus.pick_for_player(dummy, back_cands)
	_check("Unit: dummy Node3D without camera degrades cleanly to -global_basis.z",
		int(dummy_res["kind"]) == InteractFocus.Kind.EXIT_DOOR,
		"got=%s" % str(dummy_res))
	dummy.queue_free()

	# 5. Multi-door tie-break by gaze direction.
	var left_door := Vector3(-2.8, 1.6, 0.0)
	var right_door := Vector3(2.8, 1.6, 0.0)
	var mid := Vector3(0.0, 1.6, 1.0)
	var door_cands: Array[Dictionary] = [
		InteractFocus.make_candidate(InteractFocus.Kind.EXIT_DOOR, left_door, 2.97, RealmStage.EXIT_INTERACT_RANGE, 0),
		InteractFocus.make_candidate(InteractFocus.Kind.EXIT_DOOR, right_door, 2.97, RealmStage.EXIT_INTERACT_RANGE, 1),
	]
	var res_left := InteractFocus.pick(mid, (left_door - mid).normalized(), door_cands)
	var res_right := InteractFocus.pick(mid, (right_door - mid).normalized(), door_cands)
	_check("Unit: multi-door gaze picks left door (0)", int(res_left["index"]) == 0, "got=%s" % str(res_left))
	_check("Unit: multi-door gaze picks right door (1)", int(res_right["index"]) == 1, "got=%s" % str(res_right))


func _test_boss_transition_focus_and_dispatch() -> void:
	var prev_meta := MetaProgression._payload()
	MetaProgression.reset_profile()
	MetaProgression.equip_keepsake("pride_emblem", false)

	var stage := SLOTH_BOSS.instantiate() as RealmStage
	stage.campaign = true
	stage.boss_room = true
	stage.room_index = RunDirector.ROOM_BOSS
	stage.run_seed = 7701
	stage.active_keepsake_id = "pride_emblem"
	stage.boss_keepsake_swap_available = true
	add_child(stage)
	await _frames(5)

	# Clear boss & unlock post-boss transition gate (spawns PortableKeepsakeBox beside portal).
	if is_instance_valid(stage.boss):
		stage.boss.queue_free()
		stage.boss = null
	for e in stage.enemies:
		if is_instance_valid(e):
			e.queue_free()
	stage.enemies.clear()
	stage.boss_defeated = true
	stage.cleared = true
	stage._unlock_gate("前往下一领域")
	await _frames(4)

	_check("Boss end-room spawns PortableKeepsakeBox and exit door",
		is_instance_valid(stage.keepsake_box) and stage.exit_door_entries.size() == 1)
	if not is_instance_valid(stage.keepsake_box) or stage.exit_door_entries.is_empty():
		stage.queue_free()
		MetaProgression._restore(prev_meta)
		return

	var door_pos := stage.get_exit_door_position(0)
	var box_pos := stage.keepsake_box.global_position
	var sep := Vector2(box_pos.x - door_pos.x, box_pos.z - door_pos.z).length()
	_check("PortableKeepsakeBox stays conveniently close beside portal (not pushed far away)",
		sep >= 3.0 and sep <= 4.6, "sep=%.2fm" % sep)
	_check("KeepsakeBox.INTERACT_RANGE tightened to comfortable range [2.4, 2.7]",
		KeepsakeBox.INTERACT_RANGE >= 2.4 and KeepsakeBox.INTERACT_RANGE <= 2.7,
		"range=%.2f" % KeepsakeBox.INTERACT_RANGE)

	var portal := stage.exit_door_entries[0].get("portal") as ObsidianAstrolabePortal
	_check("Exit door entry holds valid ObsidianAstrolabePortal", is_instance_valid(portal))

	# Track real F-key dispatches via stage signals.
	var counts := {"exit": 0, "box": 0}
	stage.exit_requested.connect(func(_s: RealmStage, _d: Dictionary) -> void: counts["exit"] += 1)
	stage.keepsake_box_open_requested.connect(func(_s: RealmStage) -> void: counts["box"] += 1)

	stage.player.set_physics_process(false)

	# Compute a real overlap point inside BOTH door range (<=3.0m) and keepsake box range (<=2.6m).
	var overlap_pos := door_pos.lerp(box_pos, 0.50)
	overlap_pos.y = door_pos.y
	stage.player.global_position = overlap_pos
	await _frames(2)

	var dist_to_door := stage.player.global_position.distance_to(door_pos)
	var box_in_range := stage.keepsake_box.is_in_range(stage.player)
	_check("Overlap test position is inside BOTH portal and keepsake box ranges",
		dist_to_door <= RealmStage.EXIT_INTERACT_RANGE and box_in_range,
		"dist_door=%.2f box_in_range=%s" % [dist_to_door, str(box_in_range)])

	# --- Case 1: Overlap position looking at PORTAL ---
	stage.player.aim_at(door_pos + Vector3(0.0, 1.6, 0.0))
	await _frames(4)
	var focus_portal := stage.get_focused_interact()
	var prompt_portal := stage.get_active_interact_prompt()
	_check("Case 1 (overlap -> look at portal): unique focus is EXIT_DOOR",
		int(focus_portal["kind"]) == InteractFocus.Kind.EXIT_DOOR and int(focus_portal["index"]) == 0,
		"got=%s" % str(focus_portal))
	_check("Case 1 (overlap -> look at portal): portal highlighted, keepsake box prompt & focus OFF",
		portal.is_focused() and not stage.keepsake_box.is_focused() and not stage.keepsake_box.is_prompt_visible())
	_check("Case 1 (overlap -> look at portal): HUD prompt matches EXIT_DOOR [F] action",
		stage.hud._exit_hint.visible and stage.hud._exit_hint.text.contains("进入")
		and int(prompt_portal["kind"]) == InteractFocus.Kind.EXIT_DOOR,
		"hud_vis=%s hud_text=%s" % [str(stage.hud._exit_hint.visible), stage.hud._exit_hint.text])

	counts["exit"] = 0
	counts["box"] = 0
	stage._unhandled_input(_make_interact_event())
	await _frames(2)
	_check("Case 1 (overlap -> look at portal): pressing F enters portal and does NOT open keepsake box",
		counts["exit"] == 1 and counts["box"] == 0,
		"counts=%s" % str(counts))
	stage.cancel_exit_transition()
	await _frames(3)

	# --- Case 2: SAME overlap position turning to look at KEEPSAKE BOX ---
	stage.player.global_position = overlap_pos
	stage.player.aim_at(box_pos + Vector3(0.0, 1.05, 0.0))
	await _frames(4)
	var focus_box := stage.get_focused_interact()
	var prompt_box := stage.get_active_interact_prompt()
	_check("Case 2 (same overlap -> look at box): unique focus switches immediately to KEEPSAKE_BOX",
		int(focus_box["kind"]) == InteractFocus.Kind.KEEPSAKE_BOX,
		"got=%s" % str(focus_box))
	_check("Case 2 (same overlap -> look at box): keepsake box prompt & focus ON, portal focus OFF",
		stage.keepsake_box.is_focused() and stage.keepsake_box.is_prompt_visible() and not portal.is_focused())
	_check("Case 2 (same overlap -> look at box): HUD exit hint hides so only one [F] prompt is shown",
		not stage.hud._exit_hint.visible
		and int(prompt_box["kind"]) == InteractFocus.Kind.KEEPSAKE_BOX
		and str(prompt_box["text"]) == stage.keepsake_box.prompt_text(),
		"hud_vis=%s prompt=%s" % [str(stage.hud._exit_hint.visible), str(prompt_box)])

	counts["exit"] = 0
	counts["box"] = 0
	stage._unhandled_input(_make_interact_event())
	await _frames(2)
	_check("Case 2 (same overlap -> look at box): pressing F opens keepsake box and does NOT exit",
		counts["box"] == 1 and counts["exit"] == 0,
		"counts=%s" % str(counts))

	# --- Case 3: Standing in front of portal with BACK turned to keepsake box (still inside box range) ---
	var dir_to_box := Vector3(box_pos.x - door_pos.x, 0.0, box_pos.z - door_pos.z).normalized()
	var front_of_portal := box_pos - dir_to_box * (KeepsakeBox.INTERACT_RANGE - 0.35)
	front_of_portal.y = door_pos.y
	stage.player.global_position = front_of_portal
	stage.player.aim_at(door_pos + Vector3(0.0, 1.6, 0.0))
	await _frames(3)
	var back_dot := InteractFocus.gaze_alignment(
		InteractFocus.player_view_origin(stage.player),
		InteractFocus.player_view_forward(stage.player),
		box_pos + Vector3(0.0, 1.05, 0.0)
	)
	_check("Case 3 (back to keepsake box in front of portal): setup has box in range & back-facing",
		stage.keepsake_box.is_in_range(stage.player) and back_dot < InteractFocus.COMPETING_MIN_DOT,
		"box_in_range=%s back_dot=%.2f" % [str(stage.keepsake_box.is_in_range(stage.player)), back_dot])
	counts["exit"] = 0
	counts["box"] = 0
	stage._unhandled_input(_make_interact_event())
	await _frames(2)
	_check("Case 3 (back to keepsake box in front of portal): pressing F NEVER steals to keepsake box",
		counts["exit"] == 1 and counts["box"] == 0 and not stage.keepsake_box.is_prompt_visible(),
		"counts=%s" % str(counts))
	stage.cancel_exit_transition()
	await _frames(3)

	# --- Case 4: Solo keepsake box in range (outside portal range) even when looking away ---
	var solo_pos := box_pos + dir_to_box * 1.65
	solo_pos.y = box_pos.y
	stage.player.global_position = solo_pos
	stage.player.aim_at(solo_pos + dir_to_box * 5.0 + Vector3(0.0, 1.6, 0.0))
	await _frames(3)
	var solo_dist_door := stage.player.global_position.distance_to(door_pos)
	var focus_solo := stage.get_focused_interact()
	_check("Case 4 (solo keepsake box): outside portal range and inside box range",
		solo_dist_door > RealmStage.EXIT_INTERACT_RANGE and stage.keepsake_box.is_in_range(stage.player),
		"dist_door=%.2f" % solo_dist_door)
	_check("Case 4 (solo keepsake box): solo fallback focuses KEEPSAKE_BOX with prompt visible",
		int(focus_solo["kind"]) == InteractFocus.Kind.KEEPSAKE_BOX and stage.keepsake_box.is_prompt_visible(),
		"got=%s" % str(focus_solo))
	counts["exit"] = 0
	counts["box"] = 0
	stage._unhandled_input(_make_interact_event())
	await _frames(2)
	_check("Case 4 (solo keepsake box): pressing F opens keepsake box cleanly",
		counts["box"] == 1 and counts["exit"] == 0,
		"counts=%s" % str(counts))

	# --- Case 5 (R1-P1#2): Locked keepsake box (swap_available=false) in overlap yields to looked-at portal ---
	stage.boss_keepsake_swap_available = false
	stage.keepsake_box.set_swap_available(false)
	var near_box_overlap := door_pos.lerp(box_pos, 0.72)
	near_box_overlap.y = door_pos.y
	stage.player.global_position = near_box_overlap
	# Look slightly toward portal while both targets are in front (dot_door > dot_box >= 0.35).
	var mid_bias_door := door_pos.lerp(box_pos, 0.25) + Vector3(0.0, 1.4, 0.0)
	stage.player.aim_at(mid_bias_door)
	await _frames(3)
	var focus_locked_portal := stage.get_focused_interact()
	_check("Case 5 (locked box in overlap -> look toward portal): EXIT_DOOR beats closer locked box",
		int(focus_locked_portal["kind"]) == InteractFocus.Kind.EXIT_DOOR and not stage.keepsake_box.is_prompt_visible(),
		"focus=%s" % str(focus_locked_portal))

	# Looking directly at locked keepsake box still focuses it with explicit [F] view prompt.
	stage.player.aim_at(box_pos + Vector3(0.0, 1.05, 0.0))
	await _frames(3)
	var focus_locked_box := stage.get_focused_interact()
	var locked_prompt := stage.get_active_interact_prompt()
	_check("Case 5 (locked box -> look at box): focuses KEEPSAKE_BOX and prompt includes interact key",
		int(focus_locked_box["kind"]) == InteractFocus.Kind.KEEPSAKE_BOX
		and stage.keepsake_box.is_prompt_visible()
		and str(locked_prompt["text"]).contains(KeyHint.of("interact")),
		"focus=%s prompt=%s" % [str(focus_locked_box), str(locked_prompt)])

	if not _capture_dir.is_empty():
		stage.boss_keepsake_swap_available = true
		stage.keepsake_box.set_swap_available(true)
		await _capture_visual_comparison(stage, door_pos, box_pos)

	stage.queue_free()
	MetaProgression._restore(prev_meta)
	await _frames(2)


func _capture_visual_comparison(stage: RealmStage, door_pos: Vector3, box_pos: Vector3) -> void:
	# Stand at a true overlap vantage inside both portal (<=3.0m) and keepsake box (<=2.6m) radii
	# where looking toward the portal frames the lit portal alongside the side chest, and turning
	# in place switches the single [F] focus cleanly to the keepsake box.
	var dir_to_box := Vector3(box_pos.x - door_pos.x, 0.0, box_pos.z - door_pos.z)
	var sign_x := 1.0 if dir_to_box.x >= 0.0 else -1.0
	var vantage := Vector3(door_pos.x + sign_x * 0.90, door_pos.y, door_pos.z + 2.80)
	stage.player.global_position = vantage
	stage.player.aim_at(door_pos.lerp(box_pos, 0.16) + Vector3(0.0, 1.75, 0.0))
	await _frames(8)
	var f1 := stage.get_focused_interact()
	_check("Visual Shot 1 focuses EXIT_DOOR from overlap vantage",
		int(f1["kind"]) == InteractFocus.Kind.EXIT_DOOR and not stage.keepsake_box.is_prompt_visible(),
		"vantage=%s focus=%s" % [str(vantage), str(f1)])
	await _capture_if_enabled("01_looking_at_portal_focus.png")

	stage.player.global_position = vantage
	stage.player.aim_at(box_pos + Vector3(-sign_x * 0.18, 1.05, 0.0))
	await _frames(8)
	var f2 := stage.get_focused_interact()
	_check("Visual Shot 2 focuses KEEPSAKE_BOX from SAME overlap vantage",
		int(f2["kind"]) == InteractFocus.Kind.KEEPSAKE_BOX and stage.keepsake_box.is_prompt_visible() and not stage.hud._exit_hint.visible,
		"vantage=%s focus=%s" % [str(vantage), str(f2)])
	await _capture_if_enabled("02_looking_at_keepsake_box_focus.png")


func _test_multi_door_gaze_focus() -> void:
	var stage := SLOTH_BOSS.instantiate() as RealmStage
	stage.campaign = true
	stage.boss_room = false
	stage.run_seed = 7702
	stage.exit_door_options = [
		{"room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.SLOTH), "label": "怠惰回廊"},
		{"room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.WRATH), "label": "愤怒熔炉"},
		{"room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.FEAR), "label": "恐惧圣堂"},
	]
	add_child(stage)
	await _frames(5)

	if is_instance_valid(stage.boss):
		stage.boss.queue_free()
		stage.boss = null
	for e in stage.enemies:
		if is_instance_valid(e):
			e.queue_free()
	stage.enemies.clear()
	stage.cleared = true
	stage._unlock_gate()
	await _frames(4)

	_check("Multi-door test builds 3 exit doors", stage.exit_door_entries.size() == 3)
	if stage.exit_door_entries.size() != 3:
		stage.queue_free()
		return

	var d0 := stage.get_exit_door_position(0)
	var d1 := stage.get_exit_door_position(1)
	var p0 := stage.exit_door_entries[0].get("portal") as ObsidianAstrolabePortal
	var p1 := stage.exit_door_entries[1].get("portal") as ObsidianAstrolabePortal
	var p2 := stage.exit_door_entries[2].get("portal") as ObsidianAstrolabePortal
	# 3-door spacing is 5.6m (x=-5.6, 0.0, +5.6), so standing at mid + (0,0,0.8) is 2.91m from both door 0 and door 1.
	var mid := d0.lerp(d1, 0.5) + Vector3(0.0, 0.0, 0.8)
	mid.y = d0.y

	stage.player.set_physics_process(false)
	stage.player.global_position = mid
	stage.player.aim_at(d0 + Vector3(0.0, 1.6, 0.0))
	await _frames(3)
	_check("Multi-door gaze left selects door 0 and highlights only portal 0",
		int(stage.get_focused_interact()["index"]) == 0
		and stage.find_nearest_exit_door() == 0
		and int(stage.nearest_exit_door_info()["index"]) == 0
		and p0.is_focused() and not p1.is_focused() and not p2.is_focused(),
		"focus=%s" % str(stage.get_focused_interact()))

	stage.player.aim_at(d1 + Vector3(0.0, 1.6, 0.0))
	await _frames(3)
	_check("Multi-door gaze right selects door 1 and highlights only portal 1",
		int(stage.get_focused_interact()["index"]) == 1
		and stage.find_nearest_exit_door() == 1
		and int(stage.nearest_exit_door_info()["index"]) == 1
		and p1.is_focused() and not p0.is_focused() and not p2.is_focused(),
		"focus=%s" % str(stage.get_focused_interact()))

	stage.queue_free()
	await _frames(2)


func _test_combat_locked_rift_rejection_dispatch() -> void:
	const SLOTH_1 := preload("res://maps/realms/sloth_1.tscn")
	var stage := SLOTH_1.instantiate() as RealmStage
	stage.campaign = true
	stage.boss_room = false
	stage.rift_portal_enabled = true
	stage.skip_entry_reward = true
	stage.run_seed = 7703
	add_child(stage)
	await _frames(6)

	_check("R1-P1#1: combat room spawns combat-locked floor RiftPortal",
		is_instance_valid(stage.rift_portal) and stage.is_rift_portal_combat_locked())
	if not is_instance_valid(stage.rift_portal):
		stage.queue_free()
		await _frames(2)
		return

	var rejected := {"count": 0, "message": ""}
	stage.rift_entry_rejected.connect(func(_s: RealmStage, msg: String) -> void:
		rejected["count"] += 1
		rejected["message"] = msg
	)

	stage.player.set_physics_process(false)
	stage.player.global_position = stage.rift_portal.global_position + Vector3(0.0, 0.1, 1.2)
	stage.player.aim_at(stage.rift_portal.global_position + Vector3(0.0, 1.2, 0.0))
	await _frames(3)

	stage._unhandled_input(_make_interact_event())
	await _frames(2)
	_check("R1-P1#1: pressing F on combat-locked RiftPortal still emits combat-locked rejection feedback",
		int(rejected["count"]) == 1 and str(rejected["message"]) == RiftPortal.COMBAT_LOCKED_MESSAGE,
		"rejected=%s" % str(rejected))

	stage.queue_free()
	await _frames(2)
