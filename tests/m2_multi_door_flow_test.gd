extends Node
## M2-1 acceptance suite: DoorRewardMarker enum/icons, RealmStage 2-3 door
## mutual exclusion & promised reward settlement, and RunDirector 5-6 room
## deterministic progression graph (shop guarantee, Pride anti-drought, Sloth
## rest-room removal, inter-floor hook, snapshot save/restore).

var checks := 0
var failures := 0


func check(label: String, ok: bool) -> void:
	checks += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		failures += 1


func frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	get_tree().current_scene = null
	MetaProgression.reset_profile()

	await _test_enum_and_markers()
	await _test_multi_door_layout_and_exclusion()
	await _test_sorrow_exit_approaches()
	await _test_promised_reward_fulfillment()
	await _test_run_director_graph_and_guarantees()
	await _test_snapshot_branch_persistence()

	OS.delay_msec(250)
	print("M2 MULTI-DOOR FLOW: %s (%d checks, %d failures)" % ["ALL PASSED" if failures == 0 else "FAIL", checks, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _test_enum_and_markers() -> void:
	check("DoorRewardMarker 0..6 zero-offset preserved",
		int(DoorRewardMarker.Reward.SLOTH) == 0
		and int(DoorRewardMarker.Reward.FEAR) == 1
		and int(DoorRewardMarker.Reward.WRATH) == 2
		and int(DoorRewardMarker.Reward.SORROW) == 3
		and int(DoorRewardMarker.Reward.RESONANCE) == 4
		and int(DoorRewardMarker.Reward.VITALITY) == 5
		and int(DoorRewardMarker.Reward.SHOP) == 6)
	check("DoorRewardMarker appends MIND_DUST=7, PRIDE=8, RIFT=9, HAMMER=10",
		int(DoorRewardMarker.Reward.MIND_DUST) == 7
		and int(DoorRewardMarker.Reward.PRIDE) == 8
		and int(DoorRewardMarker.Reward.RIFT) == 9
		and int(DoorRewardMarker.Reward.HAMMER) == 10)
	var all_ok := true
	for r in 11:
		var marker := preload("res://zone/door/door_reward_marker.tscn").instantiate() as DoorRewardMarker
		marker.reward = r as DoorRewardMarker.Reward
		marker.hint = "测试提示"
		add_child(marker)
		all_ok = all_ok and marker._icon.texture != null \
			and marker._title.text.begins_with(DoorRewardMarker.TITLES[r]) \
			and DoorRewardMarker.color_for(r).a > 0.9
		if r == int(DoorRewardMarker.Reward.MIND_DUST):
			marker.set_dimmed(true)
			check("DoorRewardMarker set_dimmed darkens icon and title",
				marker.dimmed and marker._icon.modulate.r < 0.5 and marker._title.modulate.r < 0.5)
		marker.queue_free()
	await frames(2)
	check("all 11 DoorRewardMarker rewards render valid icons, titles and colors", all_ok)


func _test_multi_door_layout_and_exclusion() -> void:
	# 2-door layout (-4.2, +4.2) + deduplication guard
	var stage2 := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	stage2.campaign = true
	stage2.skip_entry_reward = true
	stage2.configure_run(0, [], [], 100.0, [])
	stage2.configure_exit_doors([
		{"room_index": 1, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.VITALITY), "is_miniboss": false},
		{"room_index": 1, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.VITALITY), "is_miniboss": false},
		{"room_index": 1, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.MIND_DUST), "is_miniboss": false},
	])
	add_child(stage2)
	await frames(4)
	stage2.player.set_physics_process(false)
	for e in stage2.enemies:
		e.set_physics_process(false)
	check("configure_exit_doors deduplicates identical rewards", stage2.exit_door_options.size() == 2)
	stage2._unlock_gate()
	await frames(2)
	check("2-door layout spawns exactly 2 doors at x = -4.2 and +4.2",
		stage2.exit_door_nodes.size() == 2
		and is_equal_approx(stage2.exit_door_nodes[0].position.x, -4.2)
		and is_equal_approx(stage2.exit_door_nodes[1].position.x, 4.2)
		and is_equal_approx(stage2.exit_door_nodes[0].position.z, stage2._exit_anchor.z))
	stage2.queue_free()
	await frames(2)

	# 3-door layout (-5.6, 0.0, +5.6) + mutual exclusion + signal payload
	var stage3 := preload("res://maps/realms/sloth_2.tscn").instantiate() as RealmStage
	stage3.campaign = true
	stage3.skip_entry_reward = true
	stage3.configure_run(0, [], [], 100.0, [])
	stage3.configure_exit_doors([
		{"room_index": 2, "room_type": "shop", "reward_type": int(DoorRewardMarker.Reward.SHOP), "is_miniboss": false},
		{"room_index": 2, "room_type": "miniboss", "reward_type": int(DoorRewardMarker.Reward.WRATH), "is_miniboss": true},
		{"room_index": 2, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.PRIDE), "is_miniboss": false},
	])
	add_child(stage3)
	await frames(4)
	stage3.player.set_physics_process(false)
	for e in stage3.enemies:
		e.set_physics_process(false)
	stage3._unlock_gate()
	await frames(2)
	check("3-door layout spawns at x = -5.6, 0.0, +5.6",
		stage3.exit_door_nodes.size() == 3
		and is_equal_approx(stage3.exit_door_nodes[0].position.x, -5.6)
		and is_equal_approx(stage3.exit_door_nodes[1].position.x, 0.0)
		and is_equal_approx(stage3.exit_door_nodes[2].position.x, 5.6))
	var mb_marker: DoorRewardMarker = stage3.exit_door_entries[1]["marker"]
	check("miniboss door displays miniboss badge on DoorRewardMarker",
		is_instance_valid(mb_marker) and mb_marker.badge.contains("中Boss"))

	var received: Array[Dictionary] = []
	stage3.exit_requested.connect(func(_s: RealmStage, door: Dictionary) -> void:
		received.append(door.duplicate(true)))
	# Stand in front of door 1 (center miniboss door) and interact
	stage3.player.position = stage3.get_exit_door_position(1) + Vector3(0.0, 0.1, 1.4)
	await frames(2)
	check("request_exit triggers nearest door and emits chosen_door payload",
		stage3.request_exit()
		and received.size() == 1
		and str(received[0].get("room_type", "")) == "miniboss"
		and int(received[0].get("reward_type", -1)) == int(DoorRewardMarker.Reward.WRATH)
		and bool(received[0].get("is_miniboss", false)))
	check("unselected doors lock and dim immediately after one door is chosen",
		stage3.is_door_locked(0) and not stage3.is_door_locked(1) and stage3.is_door_locked(2)
		and (stage3.exit_door_entries[0]["marker"] as DoorRewardMarker).dimmed
		and not (stage3.exit_door_entries[1]["marker"] as DoorRewardMarker).dimmed
		and (stage3.exit_door_entries[2]["marker"] as DoorRewardMarker).dimmed
		and (stage3.exit_door_entries[0]["label"] as Label3D).text == "已锁定")
	check("rapid repeated exit attempts on other doors are blocked",
		not stage3.request_exit() and not stage3.request_exit_door(0) and not stage3.request_exit_door(2) and received.size() == 1)
	stage3.queue_free()
	await frames(2)


func _test_sorrow_exit_approaches() -> void:
	for scene in [preload("res://maps/realms/sorrow_1.tscn"), preload("res://maps/realms/sorrow_2.tscn")]:
		var stage := scene.instantiate() as RealmStage
		stage.campaign = true
		stage.skip_entry_reward = true
		stage.configure_run(stage.realm, [], [], 100.0, [])
		add_child(stage)
		var player := stage.player
		player.set_physics_process(false)
		stage._waves_spawned = stage.total_waves()
		for enemy in stage.enemies:
			enemy.queue_free()
		stage.enemies.clear()
		await frames(3)
		stage._unlock_gate()
		var space := stage.get_world_3d().direct_space_state
		var front := BoxShape3D.new()
		front.size = Vector3(2.0 * ObsidianAstrolabePortal.COMBAT_FOOTPRINT_RADIUS, 2.0, RealmStage.EXIT_INTERACT_RANGE)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = front
		query.collision_mask = CollisionLayers.WORLD | CollisionLayers.BOUNDARY
		var options: Array[Dictionary] = []
		for count in [1, 2, 3]:
			options.append({"room_index": stage.room_index + 1, "reward_type": count - 1})
			stage.configure_exit_doors(options)
			await frames(2)
			var label := "%s %d-door layout" % [stage.name, count]
			check(label + " opens all exits", stage.exit_door_nodes.size() == count)
			for i in stage.exit_door_nodes.size():
				var door := stage.get_exit_door_position(i)
				var portal := stage.exit_door_entries[i].get("portal") as ObsidianAstrolabePortal
				var door_exclude: Array[RID] = []
				if is_instance_valid(portal) and portal.collider_rid().is_valid():
					door_exclude.append(portal.collider_rid())
				query.exclude = door_exclude
				query.transform.origin = door + Vector3(0, 1.05, front.size.z * 0.5)
				check(label + " keeps door %d clear across its full width" % i,
					space.intersect_shape(query, 1).is_empty())
				# Sweep the actual player capsule down each lane up to the portal's solid face.
				var stop_clearance := ObsidianAstrolabePortal.COLLIDER_HALF_DEPTH + 0.40
				player.global_position = door + Vector3(0, 0.06, 11)
				check(label + " has a straight approach to door %d" % i,
					not player.test_move(player.global_transform, Vector3.FORWARD * (11.0 - stop_clearance)))
				check(label + " stops player capsule at door %d solid collider" % i,
					player.test_move(player.global_transform, Vector3.FORWARD * 11.0))
				player.global_position = door + Vector3(0, 0.06, 2.8)
				player.aim_at(door + Vector3.UP)
				check(label + " can focus door %d from inside interaction range" % i,
					stage.find_nearest_exit_door() == i)
		stage.queue_free()
		await frames(2)


func _test_promised_reward_fulfillment() -> void:
	# 1) Sin Boon door -> BoonPicker offers cards matching that sin
	var boon_stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	boon_stage.campaign = true
	boon_stage.room_reward = int(DoorRewardMarker.Reward.WRATH)
	boon_stage.configure_run(1, [], [], 100.0, [])
	add_child(boon_stage)
	await frames(4)
	boon_stage.player.set_physics_process(false)
	await _clear_stage(boon_stage)
	check("boon room spawns orb before exit doors unlock", boon_stage.orb_pending() and not boon_stage.exit_ready)
	boon_stage.claim_talent()
	await frames(2)
	var wrath_match := is_instance_valid(boon_stage.selection) and not boon_stage.selection._offered.is_empty() \
		and boon_stage.selection._offered.all(func(card: BoonData) -> bool:
			return card.sin == int(DoorRewardMarker.Reward.WRATH) or (card.rarity == BoonData.Rarity.DUAL and card.required_sins.has(int(DoorRewardMarker.Reward.WRATH))))
	check("WRATH promised door reward opens WRATH boon choices", wrath_match)
	if is_instance_valid(boon_stage.selection):
		boon_stage.selection._choose(boon_stage.selection._offered[0])
	await frames(2)
	check("claiming boon unlocks next exit doors", boon_stage.exit_ready and not get_tree().paused)
	boon_stage.queue_free()
	await frames(2)

	# 2) RESONANCE door -> ResonancePicker when cards exist (and fallback when 0 cards)
	var res_stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	res_stage.campaign = true
	res_stage.room_reward = int(DoorRewardMarker.Reward.RESONANCE)
	var starter_card: BoonData = BoonCatalog.all().filter(func(c: BoonData) -> bool: return c.core and c.prerequisites.is_empty())[0]
	res_stage.configure_run(1, [], [], 100.0, [starter_card])
	add_child(res_stage)
	await frames(4)
	res_stage.player.set_physics_process(false)
	await _clear_stage(res_stage)
	res_stage.claim_talent()
	await frames(2)
	check("RESONANCE promised door reward opens ResonancePicker",
		is_instance_valid(res_stage.resonance_selection) and get_tree().paused)
	if is_instance_valid(res_stage.resonance_selection):
		res_stage.resonance_selection._choose(res_stage.resonance_selection._offered[0])
	await frames(2)
	check("RESONANCE upgrades boon level and unlocks exit doors",
		res_stage.player.boons.get_boon_level(starter_card.id) == 2 and res_stage.exit_ready)
	res_stage.queue_free()
	await frames(2)

	# 3) VITALITY door -> +25 max HP and equal +25 heal, persisted by RunDirector
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(33445)
	RunDirector.order.assign([0, 1, 2, 3])
	RunDirector.prepare_departure()
	RunDirector.current_room_reward = int(DoorRewardMarker.Reward.VITALITY)
	RunDirector._reward_bound_floor = 0
	RunDirector._reward_bound_room = 0
	RunDirector.entry_reward_claimed = true
	RunDirector.hp = 60.0
	RunDirector.install_stage(preload("res://maps/realms/sloth_1.tscn"))
	await frames(4)
	var vit_stage := RunDirector.current_stage as RealmStage
	vit_stage.player.set_physics_process(false)
	var max_before := vit_stage.player.health.max_health
	var hp_before := vit_stage.player.health.health
	await _clear_stage(vit_stage)
	vit_stage.claim_talent()
	await frames(2)
	check("VITALITY promised door adds +25 max HP and heals +25 immediately",
		is_equal_approx(vit_stage.player.health.max_health, max_before + 25.0)
		and is_equal_approx(vit_stage.player.health.health, hp_before + 25.0)
		and is_equal_approx(RunDirector.bonus_max_health, 25.0)
		and vit_stage.exit_ready)

	# 4) MIND_DUST door -> RunDirector.add_mind_dust(DUST_DOOR_REWARD = 100)
	RunDirector.current_room_reward = int(DoorRewardMarker.Reward.MIND_DUST)
	RunDirector._reward_bound_floor = 0
	RunDirector._reward_bound_room = 0
	RunDirector.install_stage(preload("res://maps/realms/sloth_1.tscn"))
	await frames(4)
	var dust_stage := RunDirector.current_stage as RealmStage
	dust_stage.player.set_physics_process(false)
	check("VITALITY bonus_max_health persists across stage handoff",
		is_equal_approx(dust_stage.player.health.max_health, max_before + 25.0))
	await _clear_stage(dust_stage)
	var dust_before_claim := RunDirector.mind_dust
	dust_stage.claim_talent()
	await frames(2)
	check("MIND_DUST promised door grants +100 mind dust and unlocks exits",
		RunDirector.mind_dust == dust_before_claim + RunDirector.DUST_DOOR_REWARD
		and dust_stage.exit_ready)

	# 5) PRIDE / RIFT / HAMMER placeholder hooks flow cleanly to unlocked doors
	var special_events: Array[int] = []
	for special_reward in [DoorRewardMarker.Reward.PRIDE, DoorRewardMarker.Reward.RIFT, DoorRewardMarker.Reward.HAMMER]:
		var sp_stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
		sp_stage.campaign = true
		sp_stage.room_reward = int(special_reward)
		sp_stage.configure_run(1, [], [], 100.0, [])
		sp_stage.special_reward_requested.connect(func(_s: RealmStage, rt: int, _ctx: Dictionary) -> void:
			special_events.append(rt))
		add_child(sp_stage)
		await frames(4)
		sp_stage.player.set_physics_process(false)
		await _clear_stage(sp_stage)
		sp_stage.claim_talent()
		await frames(2)
		if is_instance_valid(sp_stage.selection):
			sp_stage.selection._choose(sp_stage.selection._offered[0])
			await frames(2)
		check("placeholder reward %d settles cleanly and unlocks exit doors" % int(special_reward), sp_stage.exit_ready)
		sp_stage.queue_free()
		await frames(2)
	check("special_reward_requested fires for PRIDE, RIFT and HAMMER hooks",
		special_events == [int(DoorRewardMarker.Reward.PRIDE), int(DoorRewardMarker.Reward.RIFT), int(DoorRewardMarker.Reward.HAMMER)])
	if is_instance_valid(RunDirector.current_stage):
		RunDirector.current_stage.free()
		RunDirector.current_stage = null
		get_tree().current_scene = null


func _test_run_director_graph_and_guarantees() -> void:
	# Determinism check: identical seed produces identical door graphs
	RunDirector.randomize_realm_order = true
	RunDirector.begin_run(20261207)
	var snap_a := _collect_floor_doors(0)
	RunDirector.begin_run(20261207)
	var snap_b := _collect_floor_doors(0)
	check("same seed generates identical multi-door progression graph", snap_a == snap_b)

	# Deduplication + Shop guarantee + Pride 2-floor anti-drought across 50 seeds
	var dedup_ok := true
	var shop_guarantee_ok := true
	var pride_drought_ok := true
	for s in 50:
		RunDirector.begin_run(50000 + s * 37)
		RunDirector.prepare_departure()
		var consecutive_no_pride := 0
		for f in 4:
			var saw_pride_this_floor := false
			for step in [RunDirector.ROOM_COMBAT_1, RunDirector.ROOM_COMBAT_2, RunDirector.ROOM_BRANCH]:
				var doors := RunDirector.exit_doors_for_current_room()
				var seen: Dictionary = {}
				for d in doors:
					var rt := int(d.get("reward_type", -1))
					if rt >= 0 and seen.has(rt):
						dedup_ok = false
					seen[rt] = true
					if rt == int(DoorRewardMarker.Reward.PRIDE):
						saw_pride_this_floor = true
				# Deliberately avoid SHOP at Room 2->3 to verify Room 3->4 Shop guarantee!
				var pick := doors[0]
				if step == RunDirector.ROOM_COMBAT_2:
					for d in doors:
						if str(d.get("room_type", "")) != RunDirector.ROOM_TYPE_SHOP:
							pick = d
							break
				elif step == RunDirector.ROOM_BRANCH:
					var has_shop := doors.any(func(d: Dictionary) -> bool:
						return str(d.get("room_type", "")) == RunDirector.ROOM_TYPE_SHOP)
					if not RunDirector.floor_shop_visited and not has_shop:
						shop_guarantee_ok = false
				RunDirector.advance_room(pick)
			if saw_pride_this_floor:
				consecutive_no_pride = 0
			else:
				consecutive_no_pride += 1
				if consecutive_no_pride >= 2:
					pride_drought_ok = false
			# Finish floor (Room 4 -> optional Rest -> Boss -> Next floor)
			if RunDirector.has_rest_room():
				RunDirector.advance_room() # to ROOM_REST
				RunDirector.advance_room() # to ROOM_BOSS
			else:
				RunDirector.advance_room() # straight to ROOM_BOSS
			var realm := RunDirector.current_realm()
			RunDirector.defeat_realm(realm)
			RunDirector.shards.append(realm)
			RunDirector.advance_room()
	check("all 2-3 exit doors strictly deduplicate rewards across 50 seeds", dedup_ok)
	check("Room 4 guarantees a SHOP door whenever Room 3 was not a shop (50 seeds)", shop_guarantee_ok)
	check("Pride anti-drought guarantees >= 1 PRIDE door every 2 floors (50 seeds)", pride_drought_ok)

	# Sloth deprivation skips Room 5 (6 rooms -> 5 rooms) + inter-floor hook fires
	var hook_calls: Array[String] = []
	RunDirector.inter_floor_hook = func(done_floor: int, next_floor: int) -> void:
		hook_calls.append("%d->%d" % [done_floor, next_floor])
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(88991)
	RunDirector.order.assign([0, 1, 2, 3])
	RunDirector.prepare_departure()
	check("Sloth alive -> 6 rooms/floor", RunDirector.has_rest_room() and RunDirector.rooms_in_floor() == 6)
	RunDirector.advance_room() # 0 -> 1
	RunDirector.advance_room() # 1 -> 2
	RunDirector.advance_room() # 2 -> 3
	RunDirector.advance_room() # 3 -> 4 (ROOM_REST)
	check("Sloth alive -> Room 4 advances to ROOM_REST (slot 4)", RunDirector.room_index == RunDirector.ROOM_REST and RunDirector.is_rest_room())
	RunDirector.advance_room() # 4 -> 5 (ROOM_BOSS)
	RunDirector.defeat_realm(PsycheFragments.SLOTH)
	RunDirector.shards.append(PsycheFragments.SLOTH)
	RunDirector.advance_room() # Floor 0 -> Floor 1
	check("inter-floor hook fires on Boss -> next floor transition", hook_calls == ["0->1"])
	check("Sloth deprived -> collapses to 5 rooms/floor", not RunDirector.has_rest_room() and RunDirector.rooms_in_floor() == 5)
	RunDirector.advance_room() # 0 -> 1
	RunDirector.advance_room() # 1 -> 2
	RunDirector.advance_room() # 2 -> 3
	var r4_doors := RunDirector.exit_doors_for_current_room()
	var r4_expected_count := 2 if RunDirector.is_shop_room() else 1
	check("Sloth deprived -> Room 4 exit door points directly to ROOM_BOSS",
		r4_doors.size() == r4_expected_count and r4_doors.all(func(d: Dictionary) -> bool:
			return int(d.get("room_index", -1)) == RunDirector.ROOM_BOSS))
	RunDirector.advance_room() # 3 -> 5 (skips ROOM_REST!)
	check("Sloth deprived -> Room 4 jumps straight to ROOM_BOSS skipping Room 5",
		RunDirector.room_index == RunDirector.ROOM_BOSS and RunDirector.display_room_number() == 5)
	RunDirector.inter_floor_hook = Callable()


func _test_snapshot_branch_persistence() -> void:
	MetaProgression.reset_profile()
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(44556)
	RunDirector.order.assign([1, 2, 0, 3])
	RunDirector.prepare_departure()
	RunDirector.advance_room() # 0 -> 1
	var r1_doors := RunDirector.exit_doors_for_current_room()
	var chosen := r1_doors[0]
	for d in r1_doors:
		if bool(d.get("is_miniboss", false)):
			chosen = d
			break
	RunDirector.advance_room(chosen) # 1 -> 2 (miniboss branch!)
	RunDirector.bonus_max_health = 50.0
	check("branch checkpoint saves cleanly to disk", RunDirector._checkpoint_active_run())
	var expected_doors := RunDirector.exit_doors_for_current_room()
	var expected_reward := RunDirector.current_room_reward
	var expected_type := RunDirector.current_room_type
	var expected_mb := RunDirector.current_is_miniboss

	var cold := MetaProgressionStore.new()
	cold.override_path = MetaProgression.save_path()
	add_child(cold)
	var restored = load("res://autoload/run_director.gd").new()
	add_child(restored)
	check("snapshot restore preserves branch room_index, room_type, reward, miniboss, vitality and pending_doors",
		restored.restore_snapshot(cold.active_run)
		and restored.room_index == RunDirector.ROOM_BRANCH
		and restored.current_room_type == expected_type
		and restored.current_room_reward == expected_reward
		and restored.current_is_miniboss == expected_mb
		and is_equal_approx(restored.bonus_max_health, 50.0)
		and restored.exit_doors_for_current_room() == expected_doors)
	restored.queue_free()
	cold.queue_free()
	await frames(2)

	# Schema invariants reject duplicate door rewards and post-Sloth rest doors
	var dup_snap := RunDirector._active_run_snapshot()
	dup_snap["pending_doors"] = [
		{"index": 0, "room_index": 3, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.VITALITY), "is_miniboss": false},
		{"index": 1, "room_index": 3, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.VITALITY), "is_miniboss": false},
	]
	check("schema rejects pending_doors with duplicate rewards", not MetaProgression.save_active_run(dup_snap))
	var post_sloth_door := RunDirector._active_run_snapshot()
	post_sloth_door["deprivations"] = [0]
	post_sloth_door["pending_doors"] = [
		{"index": 0, "room_index": RunDirector.ROOM_REST, "room_type": "rest", "reward_type": -1, "is_miniboss": false},
	]
	check("schema rejects post-Sloth pending_doors pointing to rest sanctuary", not MetaProgression.save_active_run(post_sloth_door))

	# Real shop_room entry fires SHOP placeholder hook & handler while unlocking exits
	var shop_stage := preload("res://maps/realms/sloth_rest.tscn").instantiate() as RealmStage
	shop_stage.campaign = true
	shop_stage.room_index = RunDirector.ROOM_BRANCH
	shop_stage.room_type = RunDirector.ROOM_TYPE_SHOP
	shop_stage.shop_room = true
	shop_stage.rest_room = false
	shop_stage.configure_run(0, [], [], 100.0, [])
	var shop_signals: Array[Dictionary] = []
	var shop_handler_calls: Array[int] = []
	shop_stage.special_reward_requested.connect(func(_s: RealmStage, rt: int, ctx: Dictionary) -> void:
		shop_signals.append({"reward": rt, "shop_room": bool(ctx.get("shop_room", false))}))
	shop_stage.special_reward_handler = func(_s: RealmStage, rt: int) -> void:
		shop_handler_calls.append(rt)
	add_child(shop_stage)
	await frames(3)
	check("real shop_room entry fires SHOP special_reward_requested and handler with open exits",
		shop_stage.enemies.is_empty() and shop_stage.cleared and shop_stage.exit_ready
		and shop_signals.size() == 1
		and int(shop_signals[0]["reward"]) == int(DoorRewardMarker.Reward.SHOP)
		and bool(shop_signals[0]["shop_room"])
		and shop_handler_calls == [int(DoorRewardMarker.Reward.SHOP)])
	shop_stage.queue_free()
	await frames(2)

	# Save-failure retry must NOT dismiss while disk writes remain blocked, and must persist once disk recovers
	var tmp_blocker := ProjectSettings.globalize_path(MetaProgression.save_path() + ".tmp")
	DirAccess.make_dir_recursive_absolute(tmp_blocker)
	RunDirector.earned_will += 45
	check("advance_room rolls back and opens retry overlay when disk write fails",
		not RunDirector.advance_room() and is_instance_valid(RunDirector._save_notice))
	check("checkpoint retry refuses to dismiss while disk is still blocked",
		not RunDirector._flush_pending_checkpoint() and is_instance_valid(RunDirector._save_notice))
	DirAccess.remove_absolute(tmp_blocker)
	check("checkpoint retry persists to disk and dismisses overlay once disk recovers",
		RunDirector._flush_pending_checkpoint()
		and not is_instance_valid(RunDirector._save_notice)
		and int(MetaProgression.active_run.get("earned_will", -1)) == RunDirector.earned_will)


func _collect_floor_doors(f: int) -> Array:
	var out: Array = []
	for r in [RunDirector.ROOM_COMBAT_1, RunDirector.ROOM_COMBAT_2, RunDirector.ROOM_BRANCH, RunDirector.ROOM_COMBAT_4]:
		out.append(RunDirector.generate_exit_doors(f, r))
	return out


func _clear_stage(stage: RealmStage) -> void:
	stage.wave_spawned.connect(func(s: RealmStage, _w: int, _t: int) -> void:
		for actor in s.enemies:
			actor.set_physics_process(false))
	var guard := 0
	while (stage.living_enemies() > 0 or stage.has_pending_waves()) and guard < 16:
		for actor in stage.enemies:
			actor.set_physics_process(false)
			if is_instance_valid(actor) and not actor.health.is_dead():
				actor.health.apply_damage(100000, Hitbox.BodyPart.BODY, stage.player, {"true_damage": true})
		await frames(4)
		guard += 1
