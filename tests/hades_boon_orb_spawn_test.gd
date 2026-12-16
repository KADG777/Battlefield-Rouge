extends Node
## Automated scene test for Hades-style combat room clear hitstop, crystal impact
## feedback/audio, dynamic player-facing TalentOrb spawn, and obstacle/abyss
## fallback resolution.
##
## Run:  godot --headless --path . res://tests/hades_boon_orb_spawn_test.tscn

const SLOTH_STAGE := preload("res://maps/realms/sloth_1.tscn")

var _ok := 0
var _fail := 0


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	await _test_hitstop_escalation_and_deferred_spawn()
	await _test_fixture_skips_hitstop()
	await _test_teardown_restores_time_scale()
	await _test_directional_front_spawn_in_real_stage()
	await _test_obstacle_wall_abyss_corner_fallbacks()
	await _test_opening_entry_orb_then_combat_spawn()

	HitStop.allow_headless = false
	HitStop.restore()
	RunState.fixture = null
	print("")
	if _fail == 0:
		print("HADES BOON ORB SPAWN TEST: ALL PASSED (%d checks, 0 failed)" % _ok)
	else:
		print("HADES BOON ORB SPAWN TEST: FAILED (%d checks, %d failed)" % [_ok, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_ok += 1
		print("  [ok] ", label)
	else:
		_fail += 1
		print("  [FAIL] ", label)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _make_stage() -> RealmStage:
	var stage := SLOTH_STAGE.instantiate() as RealmStage
	stage.campaign = false
	stage.skip_entry_reward = true
	add_child(stage)
	await _frames(3)
	return stage


func _test_hitstop_escalation_and_deferred_spawn() -> void:
	print("== 1) Last-kill hitstop escalation, crystal impact VFX/audio, and deferred spawn")
	HitStop.restore()
	HitStop.allow_headless = true
	RunState.fixture = null
	var stage := await _make_stage()

	# Stand player in the middle of the arena facing north (-Z), far from the gate.
	stage.player.global_position = Vector3(0.0, 0.1, 6.0)
	stage.player.rotation = Vector3.ZERO
	stage.player._pitch = 0.0
	stage.player._apply_look()
	await _frames(2)

	var clear_events: Array[Dictionary] = []
	var materialize_events: Array[Dictionary] = []
	var hold_snapshot := {}
	var spawn_ticks := [0]
	var spawn_frames := [0]
	stage.combat_room_cleared.connect(func(s: RealmStage, p: Dictionary) -> void:
		clear_events.append(p)
		hold_snapshot["time_scale"] = Engine.time_scale
		hold_snapshot["hitstop_active"] = HitStop.is_active()
		hold_snapshot["orb_spawn_state"] = s.orb_spawn_state
		hold_snapshot["orb_null"] = s.talent_orb == null
		hold_snapshot["ticks_ms"] = Time.get_ticks_msec()
		hold_snapshot["frames"] = Engine.get_process_frames()
	)
	stage.orb_materializing.connect(func(_s: RealmStage, _o: TalentOrb, info: Dictionary) -> void:
		materialize_events.append(info)
		spawn_ticks[0] = Time.get_ticks_msec()
		spawn_frames[0] = Engine.get_process_frames()
	)

	# Simulate the normal kill hitstop firing on the lethal hit right BEFORE _check_clear runs.
	var normal_started := HitStop.request(get_tree(), 0.05, 0.04)
	_check(normal_started and HitStop.is_active(), "normal 50ms kill hitstop activates first")

	# Kill all enemies in the room so _check_clear triggers the last-enemy clear sequence.
	var last_actor: Enemy = null
	for actor in stage.enemies:
		if is_instance_valid(actor):
			last_actor = actor
	for actor in stage.enemies:
		if is_instance_valid(actor) and actor != last_actor:
			actor.queue_free()
	stage.enemies.clear()
	if is_instance_valid(last_actor):
		stage.enemies.append(last_actor)
		last_actor.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, stage.player)
	else:
		stage._check_clear()
	await get_tree().process_frame

	_check(stage.cleared, "stage marks cleared on final kill")
	_check(clear_events.size() == 1, "combat_room_cleared fires exactly once")
	_check(bool(clear_events[0].get("hitstop_active", false)), "last kill escalates into room-clear hitstop over 50ms kill stop")
	_check(bool(hold_snapshot.get("hitstop_active", false)) and float(hold_snapshot.get("time_scale", 1.0)) < 0.1,
		"Engine.time_scale dropped for Hades hitstop (%.3f)" % float(hold_snapshot.get("time_scale", 1.0)))
	_check(is_equal_approx(HitStop.last_requested, RealmStage.CLEAR_HITSTOP_DURATION),
		"HitStop records full room-clear duration (%.3fs)" % HitStop.last_requested)
	_check(int(hold_snapshot.get("orb_spawn_state", -1)) == RealmStage.OrbSpawnState.IMPACT_HOLD,
		"orb state enters IMPACT_HOLD during freeze")
	_check(bool(hold_snapshot.get("orb_null", false)),
		"TalentOrb waits until hitstop releases before rising")
	_check(is_instance_valid(stage.hud) and is_instance_valid(stage.hud.room_clear_feedback)
		and stage.hud.room_clear_feedback.pulse_count == 1,
		"RealmHUD fires RoomClearFeedback crystal shockwave")

	var audio := stage.get_node_or_null("RealmAudio") as RealmAudioDirector
	_check(audio != null and int(audio.cue_counts.get(&"room_clear_impact", 0)) == 1,
		"RealmAudioDirector plays room_clear_impact cue")

	# Wait for the 0.62s freeze-hold + slow-mo release hitstop to finish cleanly.
	var wait_deadline := Time.get_ticks_msec() + 2500
	while HitStop.is_active() and Time.get_ticks_msec() < wait_deadline:
		await get_tree().process_frame
	await get_tree().process_frame

	var elapsed_ms: int = spawn_ticks[0] - int(hold_snapshot.get("ticks_ms", 0))
	var elapsed_frames: int = spawn_frames[0] - int(hold_snapshot.get("frames", 0))
	print("     [diag] hitstop hold elapsed=%d ms, process_frames=%d" % [elapsed_ms, elapsed_frames])
	_check(elapsed_frames >= 2,
		"orb spawn waited across real process frames during hitstop (%d frames, %d ms)" % [elapsed_frames, elapsed_ms])

	_check(not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0),
		"Engine.time_scale restores cleanly to 1.0 after hitstop (%.3f)" % Engine.time_scale)
	_check(is_instance_valid(stage.talent_orb), "TalentOrb spawns automatically after hitstop ends")
	_check(stage.orb_spawn_state == RealmStage.OrbSpawnState.MATERIALIZING
		or stage.orb_spawn_state == RealmStage.OrbSpawnState.READY,
		"orb state transitions to MATERIALIZING/READY")
	_check(materialize_events.size() == 1, "orb_materializing signal fires on spawn")
	_check(audio != null and int(audio.cue_counts.get(&"orb_crystallize", 0)) == 1,
		"RealmAudioDirector plays orb_crystallize cue")
	if is_instance_valid(stage.talent_orb):
		_check(stage.talent_orb.is_rising() or stage.talent_orb.rise_progress() > 0.0,
			"TalentOrb drives deterministic crystal rise animation")
		_check(stage.get_node_or_null("OrbArrivalVFX") != null,
			"Crystal arrival VFX (octagonal sigil + 8-sided prism + splinters) mounts on spawn")

		# Verify orb spawned in front of player (around z=2.6), NOT fixed at gate (~z=-20).
		var orb_pos := stage.talent_orb.global_position
		var player_pos := stage.player.global_position
		var dist_to_player := Vector2(orb_pos.x - player_pos.x, orb_pos.z - player_pos.z).length()
		var dist_to_gate := Vector2(orb_pos.x - stage.gate.global_position.x, orb_pos.z - stage.gate.global_position.z).length()
		var forward := -stage.player.global_basis.z
		var to_orb := (orb_pos - player_pos)
		to_orb.y = 0.0
		var dot := forward.normalized().dot(to_orb.normalized())
		_check(dist_to_player >= 2.0 and dist_to_player <= 4.3,
			"orb spawns in comfortable front range of player (%.2f m)" % dist_to_player)
		_check(dot > 0.90, "orb sits directly along player's forward sightline (dot=%.2f)" % dot)
		_check(dist_to_gate > 6.0, "orb is no longer fixed at the distant exit gate (gate gap=%.2f m)" % dist_to_gate)
		_check(stage.last_orb_spawn_info.get("source", &"") == &"forward",
			"open floor resolves via primary &'forward' tier")

		# Claiming cleans up arrival VFX and unlocks exit doors after reward selection.
		stage.claim_talent()
		await get_tree().process_frame
		_check(stage.orb_spawn_state == RealmStage.OrbSpawnState.CLAIMED, "claim transitions state to CLAIMED")
		_check(stage.get_node_or_null("OrbArrivalVFX") == null, "claiming clears transient arrival VFX cleanly")

	stage.queue_free()
	await _frames(2)
	HitStop.allow_headless = false


func _test_fixture_skips_hitstop() -> void:
	print("== 2) Fixture replay skips hitstop and spawns deterministically")
	HitStop.restore()
	HitStop.allow_headless = true
	var fx := RunFixture.new()
	RunState.fixture = fx
	var stage := await _make_stage()

	for actor in stage.enemies:
		if is_instance_valid(actor):
			actor.queue_free()
	stage.enemies.clear()
	stage._check_clear()
	await get_tree().process_frame

	_check(not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0),
		"fixture mode never triggers wall-clock hitstop")
	_check(is_instance_valid(stage.talent_orb),
		"fixture mode spawns TalentOrb immediately without wall-clock delay")

	RunState.fixture = null
	HitStop.allow_headless = false
	stage.queue_free()
	await _frames(2)


func _test_teardown_restores_time_scale() -> void:
	print("== 3) Stage teardown during IMPACT_HOLD restores Engine.time_scale")
	HitStop.restore()
	HitStop.allow_headless = true
	RunState.fixture = null
	var stage := await _make_stage()

	for actor in stage.enemies:
		if is_instance_valid(actor):
			actor.queue_free()
	stage.enemies.clear()
	stage._check_clear()
	await get_tree().process_frame
	_check(HitStop.is_active() and stage.orb_spawn_state == RealmStage.OrbSpawnState.IMPACT_HOLD,
		"entered IMPACT_HOLD before forced teardown")

	stage.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not HitStop.is_active() and is_equal_approx(Engine.time_scale, 1.0),
		"stage teardown during IMPACT_HOLD immediately restores Engine.time_scale to 1.0")
	HitStop.allow_headless = false


func _test_directional_front_spawn_in_real_stage() -> void:
	print("== 4) Orb follows player yaw orientation dynamically")
	HitStop.allow_headless = false
	var stage := await _make_stage()
	stage.player.global_position = Vector3(0.0, 0.1, 4.0)
	var nav_map := stage._region.get_navigation_map()

	for yaw_deg in [0.0, 90.0, -90.0, 180.0]:
		stage.player.rotation.y = deg_to_rad(yaw_deg)
		stage.player._pitch = 0.0
		stage.player._apply_look()
		await _frames(1)
		var res := OrbSpawnResolver.resolve(stage, stage.player, nav_map, stage.gate.position)
		var local_pos: Vector3 = res["position"]
		var world_pos := stage.to_global(local_pos)
		var fwd := -stage.player.global_basis.z
		fwd.y = 0.0
		var delta := world_pos - stage.player.global_position
		delta.y = 0.0
		var aligned := fwd.normalized().dot(delta.normalized()) > 0.85
		_check(aligned and delta.length() >= 1.8 and delta.length() <= 4.5,
			"yaw %.0f° resolves in front of player (dist=%.2f m, src=%s)"
			% [yaw_deg, delta.length(), res["source"]])

	stage.queue_free()
	await _frames(2)


func _test_obstacle_wall_abyss_corner_fallbacks() -> void:
	print("== 5) Obstacle, wall, abyss lip, and U-corner safe fallback resolution")
	var arena := Node3D.new()
	arena.name = "SyntheticSpawnArena"
	add_child(arena)

	# 12x12 solid floor centered at (0, 0, 0): spans X in [-6, 6], Z in [-6, 6].
	# Beyond Z < -6 is an open abyss!
	_add_static_box(arena, "Floor", Vector3(0.0, -0.5, 0.0), Vector3(12.0, 1.0, 12.0))

	var dummy_player := Node3D.new()
	dummy_player.name = "DummyPlayer"
	arena.add_child(dummy_player)
	await _frames(2)

	# Case A: Open floor center, facing -Z.
	dummy_player.global_position = Vector3(0.0, 0.0, 2.0)
	dummy_player.rotation = Vector3.ZERO
	await _frames(1)
	var open_res := OrbSpawnResolver.resolve(arena, dummy_player, RID(), Vector3(0.0, 0.0, -5.0))
	_check(open_res["source"] == &"forward" and absf(float(open_res["angle_deg"])) < 1.0,
		"Case A (open floor) picks &'forward' straight ahead (dist=%.2f m)" % float(open_res["distance"]))

	# Case B: Wall directly in front of player at Z = 0.4 (1.6 m ahead).
	var front_wall := _add_static_box(arena, "FrontWall", Vector3(0.0, 1.5, 0.4), Vector3(3.0, 3.0, 0.6))
	await _frames(2)
	var wall_res := OrbSpawnResolver.resolve(arena, dummy_player, RID(), Vector3(0.0, 0.0, -5.0))
	var wall_pos: Vector3 = wall_res["position"]
	_check(wall_res["source"] == &"forward_fan" or wall_res["source"] == &"surround_fallback",
		"Case B (front wall) diverts via fan/surround fallback (src=%s, angle=%.0f°)"
		% [wall_res["source"], float(wall_res["angle_deg"])])
	_check(wall_pos.z > 0.7 or absf(wall_pos.x) > 1.7,
		"Case B never spawns inside or behind the blocking wall (pos=%s)" % wall_pos)
	front_wall.queue_free()
	await _frames(2)

	# Case C: Player standing near the abyss edge (Z = -5.0) facing directly into the abyss (-Z).
	dummy_player.global_position = Vector3(0.0, 0.0, -5.0)
	dummy_player.rotation = Vector3.ZERO
	await _frames(1)
	var abyss_res := OrbSpawnResolver.resolve(arena, dummy_player, RID(), Vector3(0.0, 0.0, 4.0))
	var abyss_pos: Vector3 = abyss_res["position"]
	_check(abyss_pos.z >= -5.35,
		"Case C (facing abyss at Z=-6) stays safely inside solid floor (z=%.2f, src=%s)"
		% [abyss_pos.z, abyss_res["source"]])
	_check(absf(abyss_pos.y) < 0.25,
		"Case C lands on real floor height (y=%.2f)" % abyss_pos.y)

	# Case D: U-shaped dead-end pocket (walls in front, left, and right) -> must fall back behind player.
	dummy_player.global_position = Vector3(0.0, 0.0, 0.0)
	dummy_player.rotation = Vector3.ZERO
	_add_static_box(arena, "CornerFront", Vector3(0.0, 1.5, -1.4), Vector3(4.0, 3.0, 0.5))
	_add_static_box(arena, "CornerLeft", Vector3(-1.4, 1.5, 0.2), Vector3(0.5, 3.0, 4.0))
	_add_static_box(arena, "CornerRight", Vector3(1.4, 1.5, 0.2), Vector3(0.5, 3.0, 4.0))
	await _frames(2)
	var corner_res := OrbSpawnResolver.resolve(arena, dummy_player, RID(), Vector3(0.0, 0.0, 4.0))
	var corner_pos: Vector3 = corner_res["position"]
	_check(corner_res["source"] == &"surround_fallback",
		"Case D (U-shaped dead-end) falls back to safe rear spot (src=%s, angle=%.0f°)"
		% [corner_res["source"], float(corner_res["angle_deg"])])
	_check(corner_pos.z > 1.2 and absf(corner_pos.x) < 1.1,
		"Case D spawns cleanly behind the player in the open corridor (pos=%s)" % corner_pos)

	arena.queue_free()
	await _frames(2)


func _test_opening_entry_orb_then_combat_spawn() -> void:
	print("== 6) Opening room places entry TalentOrb first; enemies spawn only after boon picked")
	HitStop.restore()
	HitStop.allow_headless = false
	RunState.fixture = null
	var stage := SLOTH_STAGE.instantiate() as RealmStage
	stage.campaign = true
	stage.depth = 0
	stage.room_index = 0
	stage.skip_entry_reward = false
	add_child(stage)
	await _frames(4)

	var combat_started := [0]
	stage.entry_combat_started.connect(func(_s: RealmStage) -> void: combat_started[0] += 1)

	_check(stage.selection == null and not get_tree().paused,
		"opening room does not auto-popup BoonPicker or pause gameplay")
	_check(stage.awaiting_entry_boon, "opening room enters awaiting_entry_boon state")
	_check(stage.living_enemies() == 0 and stage.enemies.is_empty(),
		"zero enemies spawn before the player claims the opening boon orb")
	_check(not stage.cleared and not stage.exit_ready,
		"empty pre-combat opening room is neither cleared nor unlocked")
	_check(is_instance_valid(stage.talent_orb) and stage.orb_pending(),
		"opening room spawns physical TalentOrb waiting for interact")
	_check(stage.orb_role == RealmStage.OrbRole.ENTRY and stage.last_orb_spawn_info.get("role", &"") == &"entry",
		"opening orb carries OrbRole.ENTRY metadata")
	_check(stage.objective_text().contains("初始天赋球"),
		"HUD objective guides player to the opening TalentOrb")

	if is_instance_valid(stage.talent_orb):
		var p_pos := stage.player.global_position
		var o_pos := stage.talent_orb.global_position
		var horiz := Vector2(o_pos.x - p_pos.x, o_pos.z - p_pos.z).length()
		var fwd := -stage.player.global_basis.z
		fwd.y = 0.0
		var to_orb := o_pos - p_pos
		to_orb.y = 0.0
		_check(horiz >= 1.8 and horiz <= 4.5 and fwd.normalized().dot(to_orb.normalized()) > 0.85,
			"opening TalentOrb sits cleanly in front of player (%.2f m)" % horiz)

	# Premature clear check must never clear the room while waiting for the opening boon.
	stage._check_clear()
	await _frames(2)
	_check(not stage.cleared and stage.awaiting_entry_boon,
		"clear gate ignores empty roster while awaiting_entry_boon")

	# Interacting with the opening orb opens the 3-core BoonPicker without spawning enemies yet.
	stage.claim_talent()
	await _frames(2)
	_check(is_instance_valid(stage.selection) and stage._reward_context == "enter",
		"claiming opening orb opens BoonPicker in 'enter' context")
	_check(stage.living_enemies() == 0,
		"enemies still stay unspawned while choosing the opening boon")

	# Confirming a starting boon closes the picker and spawns Room 1's encounter.
	if is_instance_valid(stage.selection) and not stage.selection._offered.is_empty():
		stage.selection._choose(stage.selection._offered[0])
	await _frames(4)
	_check(not get_tree().paused and not is_instance_valid(stage.selection),
		"confirming opening boon closes picker and resumes gameplay")
	_check(not stage.awaiting_entry_boon and combat_started[0] == 1,
		"entry_combat_started fires once after opening boon confirmation")
	_check(stage.living_enemies() > 0,
		"Room 1 combat enemies spawn immediately after opening boon chosen (count=%d)" % stage.living_enemies())
	_check(not stage.exit_ready and not stage.cleared,
		"exit gate stays sealed until spawned combat encounter is cleared")

	# Clearing the spawned encounter then drops the post-clear OrbRole.CLEAR orb!
	stage.room_reward = DoorRewardMarker.Reward.HAMMER
	while stage.living_enemies() > 0 or stage.has_pending_waves():
		var living := stage.enemies.duplicate()
		for actor in living:
			if is_instance_valid(actor) and not actor.health.is_dead():
				actor.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, stage.player)
		await _frames(3)
	_check(stage.cleared and is_instance_valid(stage.talent_orb) and stage.orb_role == RealmStage.OrbRole.CLEAR,
		"clearing the post-entry encounter drops a fresh OrbRole.CLEAR reward orb")
	var marker_facing_ok := false
	if is_instance_valid(stage.reward_marker) and is_instance_valid(stage.player):
		var marker_dir := stage.player.global_position - stage.reward_marker.global_position
		marker_dir.y = 0.0
		var marker_fwd := stage.reward_marker.global_basis.z
		marker_fwd.y = 0.0
		marker_facing_ok = marker_dir.length() < 0.05 or marker_fwd.normalized().dot(marker_dir.normalized()) > 0.7
	_check(marker_facing_ok, "TalentOrb DoorRewardMarker +Z front faces the player instead of mirrored back")

	stage.queue_free()
	await _frames(2)


func _add_static_box(parent: Node3D, node_name: String, center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = 0
	body.position = center
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	parent.add_child(body)
	return body
