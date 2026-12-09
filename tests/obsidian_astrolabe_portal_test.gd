extends Node
## Acceptance test for Scheme B production rollout (ObsidianAstrolabePortal):
## 1) ArrayMesh batching budget & cross-door mesh sharing
## 2) LOCKED / UNLOCKED / SELECTED visual state machine & counter-rotation
## 3) 3-door RealmStage clearance (zero interpenetration, zero legacy plaque/duplicate prompt)
## 4) StasisHub DepartureGate unarmed LOCKED -> armed UNLOCKED synchronization
## 5) RiftPortal Astrolabe veil & halo harmonization

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool) -> void:
	_checks += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_failures += 1


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _count_meshes(node: Node) -> int:
	var n := 1 if node is MeshInstance3D else 0
	for c in node.get_children():
		n += _count_meshes(c)
	return n


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	get_tree().current_scene = null
	MetaProgression.reset_profile()

	await _test_batching_and_state_machine()
	await _test_three_door_clearance_and_states()
	await _test_stasis_hub_departure_portal()
	await _test_rift_portal_harmonization()

	print("OBSIDIAN ASTROLABE PORTAL TEST: %s (%d checks, %d failures)" % [
		"ALL PASSED" if _failures == 0 else "FAIL", _checks, _failures
	])
	get_tree().quit(0 if _failures == 0 else 1)


func _test_batching_and_state_machine() -> void:
	var p1 := ObsidianAstrolabePortal.new()
	p1.configure(ObsidianAstrolabePortal.Preset.COMBAT_DOOR, "sloth", Color("e06666"), ObsidianAstrolabePortal.PortalState.UNLOCKED, 0.0)
	add_child(p1)
	var p2 := ObsidianAstrolabePortal.new()
	p2.configure(ObsidianAstrolabePortal.Preset.COMBAT_DOOR, "fear", Color("b07af5"), ObsidianAstrolabePortal.PortalState.LOCKED, 1.0)
	add_child(p2)
	await _frames(3)

	var m_count := _count_meshes(p1)
	_check("Astrolabe portal batches meshes to <= 11 MeshInstance3D (actual=%d)" % m_count, m_count <= 11 and m_count >= 7)
	_check("Sibling doors share cached batched ArrayMesh resources",
		p1._outer_ring_mesh_node.mesh == p2._outer_ring_mesh_node.mesh
		and p1._inner_ring_mesh_node.mesh == p2._inner_ring_mesh_node.mesh)

	# Verify unlocked rings counter-rotate and iris is hidden
	var o_before := p1._outer_ring.rotation.z
	var i_before := p1._inner_ring.rotation.z
	for _k in 8:
		p1._process(0.05)
	_check("UNLOCKED portal outer & inner rings counter-rotate and iris hides",
		p1._outer_ring.rotation.z > o_before
		and p1._inner_ring.rotation.z < i_before
		and not p1._iris_lock.visible
		and float(p1._veil_mat.get_shader_parameter("locked_amount")) < 0.05)

	# Verify locked portal shows iris and collapses veil
	_check("LOCKED portal closes basalt iris and sets locked_amount=1.0",
		p2._iris_lock.visible
		and is_equal_approx(float(p2._veil_mat.get_shader_parameter("locked_amount")), 1.0)
		and is_equal_approx(p2._outer_ring.rotation.z, 0.0))

	# Verify smooth transition UNLOCKED -> SELECTED -> LOCKED
	p1.set_state(ObsidianAstrolabePortal.PortalState.SELECTED)
	for _k in 15:
		p1._process(0.05)
	_check("SELECTED state raises selected_boost above 0.7",
		float(p1._veil_mat.get_shader_parameter("selected_boost")) > 0.7)

	p1.set_state(ObsidianAstrolabePortal.PortalState.LOCKED)
	for _k in 40:
		p1._process(0.05)
	_check("Transitioning to LOCKED closes basalt iris and lifts locked_amount > 0.95",
		p1._iris_lock.visible
		and float(p1._veil_mat.get_shader_parameter("locked_amount")) > 0.95)

	p1.queue_free()
	p2.queue_free()
	await _frames(2)


func _test_three_door_clearance_and_states() -> void:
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
		if is_instance_valid(e):
			e.set_physics_process(false)

	# Sealed gate before unlock uses ObsidianAstrolabePortal in LOCKED state
	_check("Sealed room gate uses ObsidianAstrolabePortal in LOCKED state",
		stage._sealed_portal != null and stage._sealed_portal.state == ObsidianAstrolabePortal.PortalState.LOCKED)

	stage._unlock_gate()
	await _frames(3)
	_check("3-door unlock spawns 3 ObsidianAstrolabePortal instances",
		stage.exit_door_entries.size() == 3
		and stage.exit_door_entries[0].get("portal") is ObsidianAstrolabePortal
		and stage.exit_door_entries[1].get("portal") is ObsidianAstrolabePortal
		and stage.exit_door_entries[2].get("portal") is ObsidianAstrolabePortal)

	var p0: ObsidianAstrolabePortal = stage.exit_door_entries[0]["portal"]
	var p1: ObsidianAstrolabePortal = stage.exit_door_entries[1]["portal"]
	var p2: ObsidianAstrolabePortal = stage.exit_door_entries[2]["portal"]
	var gap_01 := absf(p1.position.x - p0.position.x) - (p0.footprint_radius() + p1.footprint_radius())
	var gap_12 := absf(p2.position.x - p1.position.x) - (p1.footprint_radius() + p2.footprint_radius())
	_check("3-door row maintains >= 1.0m non-overlapping air gap between portals (gaps=%.2fm, %.2fm)" % [gap_01, gap_12],
		gap_01 >= 1.0 and gap_12 >= 1.0)

	# Verify no redundant prompt clutter inside unlocked reward doors
	var lbl0: Label3D = stage.exit_door_entries[0]["label"]
	var mk0: DoorRewardMarker = stage.exit_door_entries[0]["marker"]
	_check("Unlocked reward door hides redundant inner prompt and mounts octagonal medallion cleanly",
		not lbl0.visible and mk0.show_medallion and mk0.position.y >= 5.0)

	# Commit center door choice -> center SELECTED, left/right LOCKED
	stage.request_exit_door(1)
	await _frames(2)
	_check("Choosing center door sets center SELECTED and siblings LOCKED",
		p1.state == ObsidianAstrolabePortal.PortalState.SELECTED
		and p0.state == ObsidianAstrolabePortal.PortalState.LOCKED
		and p2.state == ObsidianAstrolabePortal.PortalState.LOCKED
		and lbl0.visible and lbl0.text == "已锁定")

	stage.queue_free()
	await _frames(3)


func _test_stasis_hub_departure_portal() -> void:
	var hub := preload("res://levels/stasis_hub/stasis_hub.tscn").instantiate() as StasisHub
	add_child(hub)
	await _frames(6)
	hub.player.set_physics_process(false)

	var dp: ObsidianAstrolabePortal = hub._departure_portal
	_check("StasisHub DepartureGate mounts HUB_THRESHOLD ObsidianAstrolabePortal",
		is_instance_valid(dp) and dp.preset == ObsidianAstrolabePortal.Preset.HUB_THRESHOLD)
	_check("StasisHub DepartureGate portal starts LOCKED while player is unarmed",
		is_instance_valid(dp) and not hub.has_picked_weapon() and dp.state == ObsidianAstrolabePortal.PortalState.LOCKED)

	hub.confirm_armory_pickup(false)
	await _frames(3)
	_check("StasisHub DepartureGate portal switches to UNLOCKED upon weapon pickup",
		is_instance_valid(dp) and hub.has_picked_weapon() and dp.state == ObsidianAstrolabePortal.PortalState.UNLOCKED)

	hub.queue_free()
	await _frames(3)


func _test_rift_portal_harmonization() -> void:
	var rift := RiftPortal.new()
	add_child(rift)
	await _frames(2)
	var veil := rift.get_node_or_null("RiftAstrolabeVeil") as MeshInstance3D
	var halo := rift.get_node_or_null("RiftAstrolabeHalo") as Node3D
	_check("RiftPortal embeds horizontal Astrolabe void veil and canted obsidian halo",
		is_instance_valid(veil) and is_instance_valid(halo) and rift._veil_mat != null)
	rift.mark_consumed(true)
	_check("Consumed RiftPortal collapses Astrolabe veil locked_amount to 1.0",
		is_equal_approx(float(rift._veil_mat.get_shader_parameter("locked_amount")), 1.0))
	rift.queue_free()
	await _frames(2)
