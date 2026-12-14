extends Node
## Regression test for opening TalentOrb height and ground placement across all
## four realms (Sloth / Wrath / Fear / Sorrow), RunDirector new-game transitions,
## and OrbSpawnResolver overhead-arch / high-ledge / mid-jump safety.

const ENTRY_REALM_SCENES := [
	{"name": "sloth_1", "realm": 0, "path": "res://maps/realms/sloth_1.tscn"},
	{"name": "fear_1", "realm": 1, "path": "res://maps/realms/fear_1.tscn"},
	{"name": "wrath_1", "realm": 2, "path": "res://maps/realms/wrath_1.tscn"},
	{"name": "sorrow_1", "realm": 3, "path": "res://maps/realms/sorrow_1.tscn"},
]

const SECONDARY_REALM_SCENES := [
	{"name": "sloth_2", "realm": 0, "path": "res://maps/realms/sloth_2.tscn"},
	{"name": "fear_2", "realm": 1, "path": "res://maps/realms/fear_2.tscn"},
	{"name": "wrath_2", "realm": 2, "path": "res://maps/realms/wrath_2.tscn"},
	{"name": "sorrow_2", "realm": 3, "path": "res://maps/realms/sorrow_2.tscn"},
]

const MAX_REACHABLE_UP_Y := 0.45

var _passed := 0
var _failed := 0


func _ready() -> void:
	call_deferred("_run")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  [ok] %s" % label)
	else:
		_failed += 1
		push_error("FAIL: %s" % label)
		print("  [FAIL] %s" % label)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _player_floor_y(stage: Node3D, player: Node3D) -> float:
	var space := stage.get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	if player is CollisionObject3D:
		exclude.append((player as CollisionObject3D).get_rid())
	var ray := PhysicsRayQueryParameters3D.create(
		player.global_position + Vector3.UP * 0.6,
		player.global_position - Vector3.UP * 4.0,
		CollisionLayers.WORLD
	)
	ray.exclude = exclude
	var hit := space.intersect_ray(ray)
	if hit.is_empty():
		return player.global_position.y
	return (hit["position"] as Vector3).y


func _assert_entry_orb_reachable(label: String, stage: RealmStage) -> void:
	_check(stage.awaiting_entry_boon and stage.living_enemies() == 0,
		"%s: awaiting_entry_boon with 0 enemies" % label)
	_check(stage.selection == null and not get_tree().paused,
		"%s: no auto-popup modal or pause on room entry" % label)
	_check(is_instance_valid(stage.talent_orb) and stage.orb_role == RealmStage.OrbRole.ENTRY,
		"%s: entry TalentOrb spawned" % label)
	if not is_instance_valid(stage.talent_orb) or not is_instance_valid(stage.player):
		return

	var p := stage.player
	var orb := stage.talent_orb
	var p_floor := _player_floor_y(stage, p)
	var ground_y := float(stage.last_orb_spawn_info.get("ground_y", -999.0))
	var delta_ground := ground_y - p_floor
	var orb_above_floor := orb.global_position.y - p_floor
	var horiz := Vector2(orb.global_position.x - p.global_position.x, orb.global_position.z - p.global_position.z).length()
	var fwd := -p.global_basis.z
	fwd.y = 0.0
	var to_orb := orb.global_position - p.global_position
	to_orb.y = 0.0
	var dot := fwd.normalized().dot(to_orb.normalized()) if to_orb.length_squared() > 0.0001 else 0.0

	_check(absf(delta_ground) <= 0.25,
		"%s: orb ground_y matches player floor (ground_y=%.3f, player_floor=%.3f, dY=%.3f)"
		% [label, ground_y, p_floor, delta_ground])
	_check(orb_above_floor >= 1.0 and orb_above_floor <= 1.55,
		"%s: orb sits at standing chest/eye height (orb_y=%.3f, above_floor=%.3f)"
		% [label, orb.global_position.y, orb_above_floor])
	_check(horiz >= 1.8 and horiz <= 4.5 and dot > 0.85,
		"%s: orb sits cleanly ahead of player (dist=%.2f m, dot=%.2f, src=%s)"
		% [label, horiz, dot, stage.last_orb_spawn_info.get("source", &"?")])
	_check(absf(p.global_position.y - p_floor) <= 0.15,
		"%s: player stays grounded at spawn without Jolt ejection (p_y=%.3f, floor=%.3f)"
		% [label, p.global_position.y, p_floor])

	# Walking straight toward the orb along the floor must bring it inside INTERACT_RANGE
	# without jumping or climbing.
	var walk_spot := Vector3(orb.global_position.x, p_floor, orb.global_position.z) - to_orb.normalized() * 1.4
	var reach_dist := walk_spot.distance_to(orb.global_position)
	_check(reach_dist <= TalentOrb.INTERACT_RANGE,
		"%s: orb is directly interactable from flat floor (reach=%.2f m <= %.2f m)"
		% [label, reach_dist, TalentOrb.INTERACT_RANGE])


func _run() -> void:
	HitStop.restore()
	HitStop.allow_headless = false
	RunState.fixture = null

	await _test_all_four_realms_direct_entry()
	await _test_run_director_new_game_transitions()
	await _test_synthetic_arch_ledge_and_midjump()
	await _test_all_realms_interior_clear_height_cap()

	if _failed == 0:
		print("\nENTRY TALENT ORB HEIGHT TEST: ALL PASSED (%d checks, 0 failed)" % _passed)
		get_tree().quit(0)
	else:
		print("\nENTRY TALENT ORB HEIGHT TEST: FAILED (%d passed, %d failed)" % [_passed, _failed])
		get_tree().quit(1)


func _test_all_four_realms_direct_entry() -> void:
	print("== 1) All 4 realms Room 1 & Room 2 direct entry orb height")
	var all_entries := ENTRY_REALM_SCENES + SECONDARY_REALM_SCENES
	for entry in all_entries:
		var stage := (load(entry["path"]) as PackedScene).instantiate() as RealmStage
		stage.campaign = true
		stage.depth = 0
		stage.room_index = 0
		stage.skip_entry_reward = false
		add_child(stage)
		await _frames(5)
		_assert_entry_orb_reachable("direct/%s" % entry["name"], stage)
		# Verify yaw sweep around entry spawn never puts an orb on high geometry.
		if is_instance_valid(stage.talent_orb):
			stage.talent_orb.queue_free()
			stage.talent_orb = null
		await _frames(2)
		var p := stage.player
		var p_floor := _player_floor_y(stage, p)
		var nav_map: RID = stage._region.get_navigation_map() if is_instance_valid(stage._region) else RID()
		var anchor := stage.gate.position if is_instance_valid(stage.gate) else Vector3.ZERO
		var max_dy := -999.0
		for yaw_deg in [0.0, 30.0, -30.0, 60.0, -60.0, 90.0, -90.0, 180.0]:
			p.rotation.y = deg_to_rad(yaw_deg)
			var res := OrbSpawnResolver.resolve(stage, p, nav_map, anchor)
			var dy := float(res.get("ground_y", 0.0)) - p_floor
			max_dy = maxf(max_dy, dy)
		_check(max_dy <= MAX_REACHABLE_UP_Y + 0.05,
			"direct/%s yaw sweep stays within reachable elevation (max_dY=%.3f)" % [entry["name"], max_dy])
		stage.queue_free()
		await _frames(2)


func _test_run_director_new_game_transitions() -> void:
	print("== 2) RunDirector new-game transitions from StasisHub & TitleScreen across all 4 realms")
	var sources := [
		{"label": "hub", "path": "res://levels/stasis_hub/stasis_hub.tscn"},
		{"label": "title", "path": "res://ui/title_screen/title_screen.tscn"},
	]
	for src in sources:
		var src_packed := load(src["path"]) as PackedScene
		for realm_idx in [0, 1, 2, 3]:
			var prev := src_packed.instantiate()
			get_tree().root.add_child(prev)
			get_tree().current_scene = prev
			await _frames(3)
			RunDirector.randomize_realm_order = false
			RunDirector.begin_run(4200 + realm_idx, false)
			RunDirector.order = [realm_idx, (realm_idx + 1) % 4, (realm_idx + 2) % 4, (realm_idx + 3) % 4]
			RunDirector.floor_index = 0
			RunDirector.room_index = 0
			RunDirector.entry_reward_claimed = false
			var target_path := RunDirector.scene_path()
			var err := RunDirector.install_stage(load(target_path) as PackedScene)
			_check(err == OK, "%s->realm%d install_stage succeeds" % [src["label"], realm_idx])
			await _frames(5)
			var st := RunDirector.current_stage as RealmStage
			if is_instance_valid(st):
				_assert_entry_orb_reachable("%s->%s" % [src["label"], target_path.get_file().get_basename()], st)
				st.queue_free()
				RunDirector.current_stage = null
				get_tree().current_scene = self
			await _frames(2)


func _add_box(parent: Node3D, node_name: String, center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = center
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = CollisionLayers.NONE
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	parent.add_child(body)
	return body


func _test_synthetic_arch_ledge_and_midjump() -> void:
	print("== 3) Synthetic overhead arch, raised ledge, doorway fallback, and mid-jump safety")
	var arena := Node3D.new()
	arena.name = "OrbHeightArena"
	add_child(arena)
	_add_box(arena, "Floor", Vector3(0.0, -0.5, 0.0), Vector3(16.0, 1.0, 16.0))
	var dummy := Node3D.new()
	dummy.name = "DummyPlayer"
	arena.add_child(dummy)
	await _frames(2)

	# Case A: Overhead arch / lintel right above the forward sightline (underside 2.22m, top 2.38m).
	# Orb must resolve onto the floor directly beneath the arch (y = 0.0), NOT hit the arch roof!
	var arch := _add_box(arena, "OverheadArch", Vector3(0.0, 2.30, -1.4), Vector3(6.0, 0.16, 2.0))
	dummy.global_position = Vector3(0.0, 0.0, 2.0)
	dummy.rotation = Vector3.ZERO
	await _frames(2)
	var arch_res := OrbSpawnResolver.resolve(arena, dummy, RID(), Vector3(0.0, 0.0, -6.0))
	_check(absf(float(arch_res["ground_y"])) <= 0.15 and arch_res["source"] == &"forward",
		"Case A (overhead arch at y=2.0m) pierces arch to floor straight ahead (gy=%.2f, src=%s)"
		% [float(arch_res["ground_y"]), arch_res["source"]])
	arch.queue_free()
	await _frames(2)

	# Case B: Raised plinth/balcony directly ahead at top y = 1.35m (within old 2.0m delta, unreachable).
	# Orb must NOT spawn on top of the 1.35m plinth; it must divert to floor level (dY <= 0.45m).
	var plinth := _add_box(arena, "HighPlinth", Vector3(0.0, 0.675, -1.4), Vector3(3.0, 1.35, 3.0))
	dummy.global_position = Vector3(0.0, 0.0, 2.0)
	dummy.rotation = Vector3.ZERO
	await _frames(2)
	var plinth_res := OrbSpawnResolver.resolve(arena, dummy, RID(), Vector3(0.0, 0.0, -6.0))
	_check(float(plinth_res["ground_y"]) <= 0.45,
		"Case B (1.35m raised plinth ahead) avoids high plinth top (gy=%.2f, src=%s)"
		% [float(plinth_res["ground_y"]), plinth_res["source"]])
	plinth.queue_free()
	await _frames(2)

	# Case C: Tight pocket with low doorway roof directly over the player at y = 2.15m (forces player_fallback).
	# Even player_fallback must land on the floor (y = 0.0), NEVER on the roof above the player!
	var roof := _add_box(arena, "LowDoorRoof", Vector3(0.0, 2.15, 0.0), Vector3(5.0, 0.3, 5.0))
	var w1 := _add_box(arena, "PocketN", Vector3(0.0, 1.0, -1.1), Vector3(3.0, 2.0, 0.4))
	var w2 := _add_box(arena, "PocketS", Vector3(0.0, 1.0, 1.1), Vector3(3.0, 2.0, 0.4))
	var w3 := _add_box(arena, "PocketW", Vector3(-1.1, 1.0, 0.0), Vector3(0.4, 2.0, 3.0))
	var w4 := _add_box(arena, "PocketE", Vector3(1.1, 1.0, 0.0), Vector3(0.4, 2.0, 3.0))
	dummy.global_position = Vector3(0.0, 0.0, 0.0)
	await _frames(2)
	var pocket_res := OrbSpawnResolver.resolve(arena, dummy, RID(), Vector3(0.0, 0.0, -6.0))
	_check(absf(float(pocket_res["ground_y"])) <= 0.15,
		"Case C (boxed under 2.15m doorway roof) falls back to floor, not roof (gy=%.2f, src=%s)"
		% [float(pocket_res["ground_y"]), pocket_res["source"]])
	for n in [roof, w1, w2, w3, w4]:
		n.queue_free()
	await _frames(2)

	# Case D: Player is mid-jump (y = 1.4m above floor) with a 1.5m high ledge ahead.
	# Orb must anchor to the real floor below the player (y = 0.0), NOT float or snap to the 1.5m ledge!
	var ledge := _add_box(arena, "JumpLedge", Vector3(0.0, 0.75, -1.4), Vector3(3.0, 1.5, 3.0))
	dummy.global_position = Vector3(0.0, 1.4, 2.0)
	dummy.rotation = Vector3.ZERO
	await _frames(2)
	var jump_res := OrbSpawnResolver.resolve(arena, dummy, RID(), Vector3(0.0, 0.0, -6.0))
	_check(absf(float(jump_res["ground_y"])) <= 0.45,
		"Case D (mid-jump player near 1.5m ledge) anchors to floor, not ledge (gy=%.2f, src=%s)"
		% [float(jump_res["ground_y"]), jump_res["source"]])
	ledge.queue_free()

	arena.queue_free()
	await _frames(2)


func _test_all_realms_interior_clear_height_cap() -> void:
	print("== 4) All 4 realms interior spawn points cap clear-orb elevation delta <= +0.45m")
	for entry in ENTRY_REALM_SCENES:
		var stage := (load(entry["path"]) as PackedScene).instantiate() as RealmStage
		stage.campaign = true
		stage.depth = 0
		stage.room_index = 0
		stage.skip_entry_reward = true
		add_child(stage)
		await _frames(4)
		var p := stage.player
		var nav_map: RID = stage._region.get_navigation_map() if is_instance_valid(stage._region) else RID()
		var anchor := stage.gate.position if is_instance_valid(stage.gate) else Vector3.ZERO
		var points: Array[Vector3] = []
		if stage.geometry != null and stage.geometry.has_method("spawn_points"):
			for sp in stage.geometry.call("spawn_points"):
				points.append(sp)
		if points.is_empty() and stage.geometry != null and stage.geometry.has_method("wave_spawn_points"):
			for sp in stage.geometry.call("wave_spawn_points"):
				points.append(sp)
		var tested_points := 0
		var worst_dy := -999.0
		var worst_desc := ""
		for pt in points:
			p.position = pt + Vector3.UP * 0.05
			var p_floor := _player_floor_y(stage, p)
			if absf(p_floor - pt.y) > 0.5:
				continue
			tested_points += 1
			p.position.y = p_floor + 0.02
			for yaw_deg in [0.0, 45.0, -45.0, 90.0, -90.0, 180.0]:
				p.rotation.y = deg_to_rad(yaw_deg)
				var res := OrbSpawnResolver.resolve(stage, p, nav_map, anchor)
				var dy := float(res.get("ground_y", 0.0)) - p_floor
				if dy > worst_dy:
					worst_dy = dy
					worst_desc = "pt=%s yaw=%.0f src=%s gy=%.2f p_floor=%.2f" % [pt, yaw_deg, res["source"], float(res["ground_y"]), p_floor]
		_check(tested_points > 0 and worst_dy <= MAX_REACHABLE_UP_Y + 0.05,
			"interior/%s all %d room spawn points keep clear-orb dY <= 0.50m (worst=%.3f: %s)"
			% [entry["name"], tested_points, worst_dy, worst_desc])
		stage.queue_free()
		await _frames(2)
