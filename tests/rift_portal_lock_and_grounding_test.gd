extends Node
## Regression & acceptance suite for Subconscious Rift (Chaos Contract) portal:
## 1) Combat lock & clear unlock: portal rejects interaction & entry while initial enemies
##    are alive, while awaiting starter entry boon, and while position-triggered reinforcement
##    waves are still pending; unlocks upon final clear with awakening pulse + minimap blip;
##    normal entry deducts 20 true HP, keepsake free_entry deducts 0 HP; Rift Sanctuary
##    altar_mode 3-pick-1 contract and single return door remain intact.
## 2) Progressive spread & determinism across all 8 combat maps (Wrath/Sloth/Fear/Sorrow 1&2)
##    x 16 distinct seeds (128 samples):
##    - Distribution spreads across exit_plaza (dominant), mid_late_combat, and early_start
##    - Same seed is 100% reproducible; different seeds produce multiple distinct placements
##    - 100% of samples sit flush on walkable ground (|gap| <= 0.08m), full 8-point plinth rim
##      supported (r=1.82m), zero WORLD/BOUNDARY obstacle overlap, zero lava_hazard / FlipTile,
##      on reachable NavMesh, and safely clear of exit doors and player_spawn.
## 3) Rest & Shop rooms with rift_portal_enabled = true spawn unlocked nearby safe portals
##    clear of rest altar, shop pedestals, and exit doors; Rift sanctuaries stay flush.

const COMBAT_MAPS := [
	"res://maps/realms/wrath_1.tscn",
	"res://maps/realms/wrath_2.tscn",
	"res://maps/realms/sloth_1.tscn",
	"res://maps/realms/sloth_2.tscn",
	"res://maps/realms/fear_1.tscn",
	"res://maps/realms/fear_2.tscn",
	"res://maps/realms/sorrow_1.tscn",
	"res://maps/realms/sorrow_2.tscn",
]

const REST_MAPS := [
	"res://maps/realms/wrath_rest.tscn",
	"res://maps/realms/sloth_rest.tscn",
	"res://maps/realms/fear_rest.tscn",
	"res://maps/realms/sorrow_rest.tscn",
]

const SAMPLE_SEEDS: Array[int] = [
	1001, 2027, 3049, 4093,
	5119, 6173, 7219, 8263,
	9311, 10357, 11411, 12457,
	13513, 14561, 15607, 16651,
]

const MAX_GROUND_GAP := 0.08
const PLINTH_RADIUS := 1.82
const MIN_EXIT_DOOR_CLEARANCE := 5.0
const MIN_PLAYER_SPAWN_CLEARANCE := 3.7

var _passed := 0
var _failed := 0


func _check(label: String, condition: bool, detail := "") -> void:
	if condition:
		_passed += 1
		print("PASS: " + label)
	else:
		_failed += 1
		push_error("FAIL: " + label + ("" if detail.is_empty() else " — " + detail))


func _frames(count: int = 3) -> void:
	for _i in count:
		await get_tree().physics_frame
	await get_tree().process_frame


func _kill_all_living(stage: RealmStage) -> void:
	var list := stage.enemies.duplicate()
	for actor in list:
		if not is_instance_valid(actor):
			continue
		var h: Health = actor.get("health") as Health
		if h != null and not h.is_dead():
			h.apply_damage(99999.0, Hitbox.BodyPart.BODY)


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	await get_tree().process_frame
	get_tree().current_scene = null

	await _test_combat_lock_and_segmented_waves_wrath2()
	await _test_entry_boon_lock_sloth1()
	await _test_opening_room_and_resume_determinism()
	await _test_keepsake_free_rift_entry()
	await _test_enemy_never_stuck_at_rift_portal()
	await _test_rift_sanctuary_altar_and_return_door()
	await _test_progressive_spread_and_safety_across_all_realms()
	await _test_rest_and_shop_floor_rift_placement()
	await _test_rift_sanctuary_altar_grounding()

	RunDirector.reset_run()
	print("RIFT PORTAL LOCK & GROUNDING SUMMARY: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_combat_lock_and_segmented_waves_wrath2() -> void:
	RunDirector.reset_run()
	var stage := preload("res://maps/realms/wrath_2.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.room_index = 1
	stage.room_type = RunDirector.ROOM_TYPE_COMBAT
	stage.rift_portal_enabled = true
	stage.skip_entry_reward = true
	stage.run_seed = 4093
	stage.configure_run(2, [], [], 100.0, [])
	add_child(stage)
	await _frames(4)

	var portal := stage.rift_portal
	_check("Wrath 2 spawns floor RiftPortal", is_instance_valid(portal))
	if not is_instance_valid(portal):
		stage.queue_free()
		await _frames(2)
		return

	var entered_count := [0]
	var reject_msgs: Array[String] = []
	stage.rift_portal_entered.connect(func(_s): entered_count[0] += 1)
	stage.rift_entry_rejected.connect(func(_s, msg: String): reject_msgs.append(msg))

	# Stay at Wave 0 origin first so we do not prematurely cross Wave 1/2 thresholds.
	_check("Wrath 2 starts with living enemies and pending segmented waves",
		stage.living_enemies() > 0 and stage.has_pending_waves(),
		"living=%d pending=%s" % [stage.living_enemies(), stage.has_pending_waves()])
	_check("Portal is combat-locked and hidden on minimap during active Wave 0",
		stage.is_rift_portal_combat_locked() and not portal.can_enter(stage.player)
		and portal.unlock_awakening_count == 0
		and (stage.hud == null or stage.hud.minimap == null or not stage.hud.minimap.is_showing_rift_portal()))

	var direct_w0 := portal.try_enter(stage.player)
	_check("Direct RiftPortal.try_enter blocked while combat_locked",
		not bool(direct_w0.get("ok", false)) and String(direct_w0.get("reason", "")) == "combat_locked"
		and is_equal_approx(stage.player.health.health, 100.0) and not portal.consumed,
		"res=%s" % [direct_w0])

	# Clear Wave 0 completely -> living_enemies() == 0, but Wave 1 & 2 are still pending!
	_kill_all_living(stage)
	await _frames(3)
	_check("After Wave 0 kill, living_enemies == 0 while segmented waves remain pending",
		stage.living_enemies() == 0 and stage.has_pending_waves() and not stage.cleared,
		"living=%d pending=%s cleared=%s" % [stage.living_enemies(), stage.has_pending_waves(), stage.cleared])
	_check("Portal remains locked between segmented waves when pending waves exist",
		stage.is_rift_portal_combat_locked() and not portal.can_enter(stage.player)
		and portal.unlock_awakening_count == 0)

	# Trigger Wave 1 (z < 9.0) and kill Wave 1.
	stage.player.position = Vector3(0.0, 0.1, 4.0)
	await _frames(3)
	_kill_all_living(stage)
	await _frames(3)
	_check("After Wave 1 kill, Wave 2 still pending and portal stays locked",
		stage.has_pending_waves() and not stage.cleared and not portal.can_enter(stage.player))

	# Trigger Wave 2 (z < -22.0) and walk next to portal while Wave 2 enemies are still alive.
	stage.player.position = Vector3(0.0, 0.1, -26.0)
	await _frames(3)
	stage.player.position = portal.position + Vector3(0.0, 0.1, 1.2)
	await _frames(2)
	_check("Portal cannot be interacted while final-wave enemies are alive",
		stage.living_enemies() > 0 and not stage.can_interact_rift_portal() and not portal.can_enter(stage.player),
		"living=%d" % stage.living_enemies())
	var interact_w2 := stage.request_rift_interact()
	_check("Combat interact rejected with zero entry, zero HP loss, and clear message",
		not interact_w2 and entered_count[0] == 0 and not portal.consumed and not stage.transitioning
		and is_equal_approx(stage.player.health.health, 100.0)
		and not reject_msgs.is_empty() and reject_msgs[-1].contains("清除"),
		"ret=%s entered=%d hp=%s msgs=%s" % [interact_w2, entered_count[0], stage.player.health.health, reject_msgs])

	# Kill final wave -> room clears immediately!
	_kill_all_living(stage)
	await _frames(4)
	_check("After final wave defeated, room is cleared with 0 pending waves",
		stage.cleared and not stage.has_pending_waves() and stage.living_enemies() == 0,
		"cleared=%s pending=%s living=%d" % [stage.cleared, stage.has_pending_waves(), stage.living_enemies()])

	stage.player.position = portal.position + Vector3(0.0, 0.1, 1.2)
	await _frames(2)
	_check("Portal unlocks immediately upon room clear, fires awakening once, and appears on minimap",
		stage.can_interact_rift_portal() and portal.can_enter(stage.player)
		and portal.unlock_awakening_count == 1
		and stage.hud != null and stage.hud.minimap != null and stage.hud.minimap.is_showing_rift_portal(),
		"awakening=%d minimap=%s" % [
			portal.unlock_awakening_count,
			stage.hud.minimap.is_showing_rift_portal() if stage.hud != null and stage.hud.minimap != null else false
		])

	var interact_cleared := stage.request_rift_interact()
	_check("Cleared room interact enters Rift portal, deducts 20 true HP, and hides minimap blip",
		interact_cleared and entered_count[0] == 1 and portal.consumed and stage.transitioning
		and is_equal_approx(stage.player.health.health, 80.0)
		and not stage.hud.minimap.is_showing_rift_portal(),
		"ret=%s entered=%d consumed=%s hp=%s" % [interact_cleared, entered_count[0], portal.consumed, stage.player.health.health])

	stage.queue_free()
	await _frames(2)


func _test_entry_boon_lock_sloth1() -> void:
	RunDirector.reset_run()
	var stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.depth = 0
	stage.room_index = 0
	stage.room_type = RunDirector.ROOM_TYPE_COMBAT
	stage.rift_portal_enabled = true
	stage.skip_entry_reward = false
	stage.configure_run(0, [], [], 100.0, [])
	add_child(stage)
	await _frames(4)

	var portal := stage.rift_portal
	stage.player.position = portal.position + Vector3(0.0, 0.1, 1.2)
	await _frames(2)
	_check("Portal stays locked while awaiting_entry_boon before first encounter spawns",
		stage.awaiting_entry_boon and not stage.can_interact_rift_portal() and not portal.can_enter(stage.player))
	var ret := stage.request_rift_interact()
	_check("Entry-orb phase interact rejected with 0 HP lost",
		not ret and not portal.consumed and is_equal_approx(stage.player.health.health, 100.0))

	stage.queue_free()
	await _frames(2)


func _test_opening_room_and_resume_determinism() -> void:
	for path: String in [
		"res://maps/realms/wrath_1.tscn",
		"res://maps/realms/sorrow_1.tscn",
		"res://maps/realms/fear_2.tscn",
	]:
		var packed := load(path) as PackedScene
		var map_name := path.get_file()
		var test_seed := 1001

		RunDirector.reset_run()
		var stage_entry := packed.instantiate() as RealmStage
		stage_entry.campaign = true
		stage_entry.depth = 0
		stage_entry.room_index = 0
		stage_entry.room_type = RunDirector.ROOM_TYPE_COMBAT
		stage_entry.rift_portal_enabled = true
		stage_entry.skip_entry_reward = false
		stage_entry.run_seed = test_seed
		stage_entry.configure_run(0, [], [], 100.0, [])
		add_child(stage_entry)
		await _frames(5)
		var entry_pts := stage_entry._collect_rift_spawn_points().size()
		var entry_pos := stage_entry.rift_portal.position if is_instance_valid(stage_entry.rift_portal) else Vector3.INF
		var entry_band: StringName = stage_entry.rift_portal_spawn_info.get("zone_band", &"")
		var entry_awaiting := stage_entry.awaiting_entry_boon
		stage_entry.queue_free()
		await _frames(2)

		RunDirector.reset_run()
		var stage_resume := packed.instantiate() as RealmStage
		stage_resume.campaign = true
		stage_resume.depth = 0
		stage_resume.room_index = 0
		stage_resume.room_type = RunDirector.ROOM_TYPE_COMBAT
		stage_resume.rift_portal_enabled = true
		stage_resume.skip_entry_reward = true
		stage_resume.run_seed = test_seed
		stage_resume.configure_run(0, [], [], 100.0, [])
		add_child(stage_resume)
		await _frames(5)
		var resume_pts := stage_resume._collect_rift_spawn_points().size()
		var resume_pos := stage_resume.rift_portal.position if is_instance_valid(stage_resume.rift_portal) else Vector3.INF
		var resume_band: StringName = stage_resume.rift_portal_spawn_info.get("zone_band", &"")
		stage_resume.queue_free()
		await _frames(2)

		_check("%s 0:0 entry-orb vs resumed skip_entry_reward collects identical multi-wave points and reproduces exact portal coordinates" % map_name,
			entry_awaiting and entry_pts == resume_pts and entry_pts >= 10
			and entry_pos.is_equal_approx(resume_pos) and entry_band == resume_band,
			"awaiting=%s pts=%d/%d pos=%s/%s band=%s/%s" % [
				entry_awaiting, entry_pts, resume_pts, entry_pos, resume_pos, entry_band, resume_band
			])


func _test_keepsake_free_rift_entry() -> void:
	RunDirector.reset_run()
	var stage := preload("res://maps/realms/sloth_1.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.depth = 0
	stage.room_index = 1
	stage.room_type = RunDirector.ROOM_TYPE_COMBAT
	stage.rift_portal_enabled = true
	stage.keepsake_free_rift = true
	stage.skip_entry_reward = true
	stage.configure_run(0, [], [], 18.0, [])
	add_child(stage)
	await _frames(4)
	for _wave_pass in 6:
		if stage.cleared:
			break
		_kill_all_living(stage)
		await _frames(4)
	var portal := stage.rift_portal
	stage.player.position = portal.position + Vector3(0.0, 0.1, 1.2)
	await _frames(2)
	var entered := stage.request_rift_interact()
	_check("Keepsake free_entry allows <=20 HP clear entry with 0 HP cost",
		stage.cleared and entered and portal.consumed and is_equal_approx(stage.player.health.health, 18.0),
		"cleared=%s entered=%s hp=%s" % [stage.cleared, entered, stage.player.health.health])
	stage.queue_free()
	await _frames(2)


func _test_enemy_never_stuck_at_rift_portal() -> void:
	RunDirector.reset_run()
	var stage := preload("res://maps/realms/wrath_2.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.room_index = 1
	stage.room_type = RunDirector.ROOM_TYPE_COMBAT
	stage.rift_portal_enabled = true
	stage.skip_entry_reward = true
	stage.run_seed = 4093
	stage.configure_run(2, [], [], 100.0, [])
	add_child(stage)
	await _frames(5)

	var portal := stage.rift_portal
	var body_count := 0
	var shape_count := 0
	if is_instance_valid(portal):
		for child in portal.find_children("*", "", true, false):
			if child is PhysicsBody3D:
				body_count += 1
			if child is CollisionShape3D:
				shape_count += 1
	_check("RiftPortal subtree has zero PhysicsBody3D/CollisionShape3D (never blocks enemies)",
		is_instance_valid(portal) and body_count == 0 and shape_count == 0,
		"bodies=%d shapes=%d" % [body_count, shape_count])

	var mover: Enemy = null
	for actor in stage.enemies:
		if is_instance_valid(actor) and actor is Enemy and actor.health != null and not actor.health.is_dead():
			mover = actor as Enemy
			break

	if mover != null and is_instance_valid(portal):
		# Pick an open traversal axis across the portal center on verified solid floor.
		var space := stage.get_world_3d().direct_space_state
		var portal_pos := portal.global_position
		var axis := Vector3(1.0, 0.0, 0.0)
		for cand_axis: Vector3 in [Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.707, 0.0, 0.707)]:
			var a_pt := portal_pos - cand_axis * 1.9
			var b_pt := portal_pos + cand_axis * 1.9
			var ha := space.intersect_ray(PhysicsRayQueryParameters3D.create(a_pt + Vector3(0, 1.5, 0), a_pt + Vector3(0, -3.0, 0), CollisionLayers.WORLD))
			var hb := space.intersect_ray(PhysicsRayQueryParameters3D.create(b_pt + Vector3(0, 1.5, 0), b_pt + Vector3(0, -3.0, 0), CollisionLayers.WORLD))
			if not ha.is_empty() and not hb.is_empty():
				axis = cand_axis
				break
		var start_pos := portal_pos - axis * 1.9 + Vector3(0.0, 0.12, 0.0)
		var target_pos := portal_pos + axis * 1.9
		mover.set_physics_process(false)
		mover.global_position = start_pos
		var stalled_frames := 0
		var crossed_center := false
		for _step in 60:
			var to_target := target_pos - mover.global_position
			to_target.y = 0.0
			var dist := to_target.length()
			if dist < 0.45:
				crossed_center = true
				break
			var step_dir := to_target.normalized()
			mover.velocity = Vector3(step_dir.x * 5.0, -0.5, step_dir.z * 5.0)
			mover.move_and_slide()
			var horiz_speed := Vector2(mover.get_real_velocity().x, mover.get_real_velocity().z).length()
			if horiz_speed < 0.25:
				stalled_frames += 1
			var signed_proj := (mover.global_position - portal_pos).dot(axis)
			if signed_proj > 0.6:
				crossed_center = true
			await get_tree().physics_frame
		var final_proj := (mover.global_position - portal_pos).dot(axis)
		_check("Ground enemy traverses straight across RiftPortal coordinates without stalling",
			crossed_center and final_proj > 0.6 and stalled_frames <= 3,
			"crossed=%s final_proj=%.2f stalled_frames=%d pos=%s portal=%s" % [
				crossed_center, final_proj, stalled_frames, mover.global_position, portal_pos
			])
	else:
		_check("Ground enemy traverses straight across RiftPortal coordinates without stalling", false, "no living enemy")

	stage.queue_free()
	await _frames(2)


func _test_rift_sanctuary_altar_and_return_door() -> void:
	RunDirector.reset_run()
	var stage := preload("res://maps/realms/wrath_rest.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.rest_room = false
	stage.shop_room = false
	stage.rift_room = true
	stage.room_type = RunDirector.ROOM_TYPE_RIFT
	stage.room_index = 1
	stage.skip_entry_reward = true
	stage.configure_exit_doors([
		{"room_index": 2, "room_type": "combat", "reward_type": int(DoorRewardMarker.Reward.WRATH), "is_miniboss": false, "label": "归返主线"},
	])
	stage.configure_run(2, [], [], 80.0, [])
	add_child(stage)
	await _frames(4)

	var altar := stage.rift_portal
	_check("Rift Sanctuary spawns altar_mode RiftPortal", is_instance_valid(altar) and altar.altar_mode)
	stage.player.position = altar.position + Vector3(0.0, 0.1, 1.2)
	await _frames(2)
	_check("Rift Sanctuary altar is immediately interactable (not combat-locked)",
		stage.can_interact_rift_portal() and altar.can_enter(stage.player))

	var picker_opened := [false]
	stage.rift_picker_requested.connect(func(_s, _offers, _rr, _title):
		picker_opened[0] = true
		var picker := RiftPicker.new()
		stage.add_child(picker)
		picker.setup(_offers, _rr, _title)
		stage.attach_rift_picker(picker)
	)
	var ok := stage.request_rift_interact()
	await _frames(2)
	_check("Altar interact opens 3-pick-1 RiftPicker",
		ok and picker_opened[0] and is_instance_valid(stage.rift_selection))

	if is_instance_valid(stage.rift_selection):
		(stage.rift_selection as RiftPicker).choose_index(0)
		await _frames(3)
	_check("Choosing contract marks altar consumed and unlocks single return exit door",
		stage.rift_reward_claimed and altar.consumed and stage.exit_ready and stage.exit_door_options.size() == 1,
		"claimed=%s consumed=%s exit_ready=%s doors=%d" % [stage.rift_reward_claimed, altar.consumed, stage.exit_ready, stage.exit_door_options.size()])

	stage.queue_free()
	await _frames(2)


func _audit_portal_spot(
	stage: RealmStage,
	local_pos: Vector3,
	min_exit_dist: float,
	extra_avoid: Array[Vector3] = [],
	min_avoid_dist: float = 4.2
) -> Dictionary:
	var space := stage.get_world_3d().direct_space_state
	var p_pos := stage.to_global(local_pos)
	var q_center := PhysicsRayQueryParameters3D.create(
		p_pos + Vector3(0.0, 2.0, 0.0),
		p_pos + Vector3(0.0, -12.0, 0.0),
		CollisionLayers.WORLD
	)
	var hit_c := space.intersect_ray(q_center)
	var has_floor := not hit_c.is_empty() and (hit_c["normal"] as Vector3).y >= 0.75
	var center_hazard := hit_c.is_empty() or RiftPortalSpawnResolver._is_hazard_or_non_walkable(hit_c.get("collider"))
	var floor_y := (hit_c["position"] as Vector3).y if has_floor else -999.0
	var gap := absf(p_pos.y - floor_y)

	var rim_miss := 0
	var rim_hazard := 0
	var max_rim_gap := 0.0
	for i in 16:
		var ang := float(i) * (TAU / 16.0)
		var rp := p_pos + Vector3(cos(ang) * PLINTH_RADIUS, 0.0, sin(ang) * PLINTH_RADIUS)
		var qr := PhysicsRayQueryParameters3D.create(
			rp + Vector3(0.0, 1.5, 0.0),
			rp + Vector3(0.0, -6.0, 0.0),
			CollisionLayers.WORLD
		)
		var hr := space.intersect_ray(qr)
		if hr.is_empty() or (hr["normal"] as Vector3).y < 0.70:
			rim_miss += 1
		else:
			if RiftPortalSpawnResolver._is_hazard_or_non_walkable(hr.get("collider")):
				rim_hazard += 1
			max_rim_gap = maxf(max_rim_gap, absf((hr["position"] as Vector3).y - p_pos.y))

	var sq := PhysicsShapeQueryParameters3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.55
	cyl.height = 1.8
	sq.shape = cyl
	sq.collision_mask = CollisionLayers.WORLD | CollisionLayers.BOUNDARY
	sq.transform = Transform3D(Basis.IDENTITY, Vector3(p_pos.x, floor_y + 1.05, p_pos.z))
	var overlaps := space.intersect_shape(sq, 4)

	var nav_ok := true
	var nav_drift_xz := 0.0
	if is_instance_valid(stage._region):
		var nav_map := stage._region.get_navigation_map()
		if nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0:
			var closest := NavigationServer3D.map_get_closest_point(nav_map, p_pos)
			nav_drift_xz = Vector2(closest.x - p_pos.x, closest.z - p_pos.z).length()
			nav_ok = nav_drift_xz <= 0.95 and absf(closest.y - p_pos.y) <= 0.55

	var spawn_pos := stage._rift_portal_base_spawn()
	var spawn_dist := Vector2(local_pos.x - spawn_pos.x, local_pos.z - spawn_pos.z).length()
	var min_door_found := INF
	for dx in [-5.6, 0.0, 5.6]:
		var dp := Vector3(stage._exit_anchor.x + float(dx), stage._exit_anchor.y, stage._exit_anchor.z)
		min_door_found = minf(min_door_found, Vector2(local_pos.x - dp.x, local_pos.z - dp.z).length())

	var avoid_ok := true
	var min_avoid_found := INF
	for av in extra_avoid:
		var d := Vector2(local_pos.x - av.x, local_pos.z - av.z).length()
		min_avoid_found = minf(min_avoid_found, d)
		if d < min_avoid_dist:
			avoid_ok = false

	var ok := has_floor and not center_hazard and gap <= MAX_GROUND_GAP \
		and rim_miss == 0 and rim_hazard == 0 and max_rim_gap <= MAX_GROUND_GAP \
		and overlaps.is_empty() and nav_ok \
		and spawn_dist >= MIN_PLAYER_SPAWN_CLEARANCE \
		and min_door_found >= min_exit_dist and avoid_ok

	return {
		"ok": ok,
		"detail": "pos=%s gap=%.3f rim_miss=%d rim_haz=%d ctr_haz=%s rim_gap=%.3f ov=%d nav=%s(%.2f) spawn_d=%.2f door_d=%.2f avoid_d=%.2f" % [
			local_pos, gap, rim_miss, rim_hazard, center_hazard, max_rim_gap,
			overlaps.size(), nav_ok, nav_drift_xz, spawn_dist, min_door_found, min_avoid_found
		],
	}


func _test_progressive_spread_and_safety_across_all_realms() -> void:
	var total_samples := 0
	var total_exit_plaza := 0
	var total_mid_late := 0
	var total_early := 0
	var total_fallback := 0

	for path: String in COMBAT_MAPS:
		var packed := load(path) as PackedScene
		var stage := packed.instantiate() as RealmStage
		stage.campaign = true
		stage.room_index = 1
		stage.room_type = RunDirector.ROOM_TYPE_COMBAT
		stage.rift_portal_enabled = true
		stage.skip_entry_reward = true
		stage.run_seed = SAMPLE_SEEDS[0]
		stage.configure_exit_doors([
			{"room_index": 2, "room_type": "combat", "reward_type": 0, "is_miniboss": false},
			{"room_index": 2, "room_type": "combat", "reward_type": 1, "is_miniboss": false},
			{"room_index": 2, "room_type": "combat", "reward_type": 2, "is_miniboss": false},
		])
		stage.configure_run(stage.realm, [], [], 100.0, [])
		add_child(stage)
		await _frames(5)

		var map_name := path.get_file()
		var portal := stage.rift_portal
		if not is_instance_valid(portal):
			_check("%s spawns RiftPortal" % map_name, false, "portal null")
			stage.queue_free()
			await _frames(2)
			continue

		# 1. Verify initial live portal instance + plinth mesh flush check.
		var plinth := portal.get_node_or_null("ChiseledStonePlinth") as MeshInstance3D
		var plinth_bottom_y := (plinth.global_transform * plinth.get_aabb().position).y if plinth != null else portal.global_position.y
		var live_audit := _audit_portal_spot(stage, portal.position, MIN_EXIT_DOOR_CLEARANCE)
		var plinth_gap := absf(plinth_bottom_y - portal.global_position.y)
		_check("%s live RiftPortal grounded, hazard-free, on NavMesh, clear of doors" % map_name,
			bool(live_audit["ok"]) and plinth_gap <= 0.04,
			"plinth_gap=%.3f %s" % [plinth_gap, live_audit["detail"]])

		# 2. Sample 16 seeds on this map: check 100% physical/NavMesh/door safety,
		#    same-seed determinism, and multi-seed progressive spread.
		var map_ok := true
		var first_failure := ""
		var map_bands := {
			RiftPortalSpawnResolver.BAND_EXIT_PLAZA: 0,
			RiftPortalSpawnResolver.BAND_MID_LATE: 0,
			RiftPortalSpawnResolver.BAND_EARLY_START: 0,
			RiftPortalSpawnResolver.BAND_FALLBACK: 0,
		}
		var distinct_spots: Array[Vector3] = []
		var progressive_count := 0
		var same_seed_repro := true

		for s_idx in SAMPLE_SEEDS.size():
			stage.run_seed = SAMPLE_SEEDS[s_idx]
			var res := stage._resolve_floor_rift_portal_placement()
			var pos: Vector3 = res["position"]
			var band: StringName = res["zone_band"]
			var t_val: float = float(res["progress_t"])
			total_samples += 1
			map_bands[band] = int(map_bands.get(band, 0)) + 1
			if band == RiftPortalSpawnResolver.BAND_EXIT_PLAZA:
				total_exit_plaza += 1
			elif band == RiftPortalSpawnResolver.BAND_MID_LATE:
				total_mid_late += 1
			elif band == RiftPortalSpawnResolver.BAND_EARLY_START:
				total_early += 1
			else:
				total_fallback += 1

			if t_val >= 0.35:
				progressive_count += 1

			var is_new := true
			for prev in distinct_spots:
				if Vector2(prev.x - pos.x, prev.z - pos.z).length() < 2.0:
					is_new = false
					break
			if is_new:
				distinct_spots.append(pos)

			if s_idx == 0:
				var repeat := stage._resolve_floor_rift_portal_placement()
				if not pos.is_equal_approx(repeat["position"]) or band != repeat["zone_band"]:
					same_seed_repro = false

			var audit := _audit_portal_spot(stage, pos, MIN_EXIT_DOOR_CLEARANCE)
			if not bool(audit["ok"]) and map_ok:
				map_ok = false
				first_failure = "seed=%d band=%s t=%.2f %s" % [SAMPLE_SEEDS[s_idx], band, t_val, audit["detail"]]

		print("SPREAD[%s]: exit_plaza=%d mid_late=%d early=%d fallback=%d distinct=%d prog>=0.35=%d/16" % [
			map_name,
			map_bands[RiftPortalSpawnResolver.BAND_EXIT_PLAZA],
			map_bands[RiftPortalSpawnResolver.BAND_MID_LATE],
			map_bands[RiftPortalSpawnResolver.BAND_EARLY_START],
			map_bands[RiftPortalSpawnResolver.BAND_FALLBACK],
			distinct_spots.size(),
			progressive_count,
		])

		_check("%s 16/16 seeds pass floor, 8-rim, obstacle, non-lava, NavMesh, and exit-door safety" % map_name,
			map_ok, first_failure)
		_check("%s distributes across >=3 distinct spots with mid/late/exit dominance (prog>=0.35 >= 10/16)" % map_name,
			distinct_spots.size() >= 3 and progressive_count >= 10,
			"distinct=%d prog=%d/16" % [distinct_spots.size(), progressive_count])
		_check("%s same seed produces 100%% identical placement" % map_name, same_seed_repro)

		var expected_seed0_pos := portal.position
		stage.queue_free()
		await _frames(2)

		# Cross-instance cold reproducibility check on Wrath 2 & Fear 2.
		if map_name == "wrath_2.tscn" or map_name == "fear_2.tscn":
			var stage_b := packed.instantiate() as RealmStage
			stage_b.campaign = true
			stage_b.room_index = 1
			stage_b.room_type = RunDirector.ROOM_TYPE_COMBAT
			stage_b.rift_portal_enabled = true
			stage_b.skip_entry_reward = true
			stage_b.run_seed = SAMPLE_SEEDS[0]
			stage_b.configure_exit_doors([
				{"room_index": 2, "room_type": "combat", "reward_type": 0, "is_miniboss": false},
				{"room_index": 2, "room_type": "combat", "reward_type": 1, "is_miniboss": false},
				{"room_index": 2, "room_type": "combat", "reward_type": 2, "is_miniboss": false},
			])
			stage_b.configure_run(stage_b.realm, [], [], 100.0, [])
			add_child(stage_b)
			await _frames(5)
			var pos_b := stage_b.rift_portal.position if is_instance_valid(stage_b.rift_portal) else Vector3.INF
			_check("%s fresh scene instantiation reproduces identical RiftPortal coordinates for same seed" % map_name,
				pos_b.is_equal_approx(expected_seed0_pos),
				"a=%s b=%s" % [expected_seed0_pos, pos_b])
			stage_b.queue_free()
			await _frames(2)

	var exit_ratio := float(total_exit_plaza) / float(maxi(total_samples, 1))
	var mid_ratio := float(total_mid_late) / float(maxi(total_samples, 1))
	var early_ratio := float(total_early) / float(maxi(total_samples, 1))
	print("AGGREGATE SPREAD (%d samples): exit_plaza=%d (%.1f%%) mid_late=%d (%.1f%%) early=%d (%.1f%%) fallback=%d" % [
		total_samples, total_exit_plaza, exit_ratio * 100.0,
		total_mid_late, mid_ratio * 100.0,
		total_early, early_ratio * 100.0,
		total_fallback,
	])
	_check("Aggregate 128-sample distribution favors exit_plaza (40-70%%), covers mid_late (20-48%%), retains early (3-25%%), 0 fallbacks",
		total_samples == 128 and total_fallback == 0
		and exit_ratio >= 0.40 and exit_ratio <= 0.70
		and mid_ratio >= 0.20 and mid_ratio <= 0.48
		and early_ratio >= 0.03 and early_ratio <= 0.25,
		"exit=%.1f%% mid=%.1f%% early=%.1f%% fb=%d" % [exit_ratio * 100.0, mid_ratio * 100.0, early_ratio * 100.0, total_fallback])


func _test_rest_and_shop_floor_rift_placement() -> void:
	for path: String in REST_MAPS:
		var packed := load(path) as PackedScene
		var map_name := path.get_file()
		for is_shop in [false, true]:
			var stage := packed.instantiate() as RealmStage
			stage.campaign = true
			stage.rest_room = not is_shop
			stage.shop_room = is_shop
			stage.rift_room = false
			stage.room_type = RunDirector.ROOM_TYPE_SHOP if is_shop else RunDirector.ROOM_TYPE_REST
			stage.rift_portal_enabled = true
			stage.skip_entry_reward = true
			stage.run_seed = 7219
			stage.configure_run(stage.realm, [], [], 100.0, [])
			add_child(stage)
			await _frames(5)

			var portal := stage.rift_portal
			var mode_label := "shop" if is_shop else "rest"
			var rest_pos: Vector3 = stage.geometry.call("rest_position") if stage.geometry != null and stage.geometry.has_method("rest_position") else Vector3(0, 0, -2)
			var avoid: Array[Vector3] = [rest_pos]
			if is_shop:
				for off in RealmStage.SHOP_PEDESTAL_OFFSETS:
					avoid.append(rest_pos + off)
			var audit := _audit_portal_spot(stage, portal.position, 4.4, avoid, 4.2) if is_instance_valid(portal) else {"ok": false, "detail": "portal null"}
			var minimap_ok := stage.hud != null and stage.hud.minimap != null and stage.hud.minimap.is_showing_rift_portal()
			_check("%s (%s) optional floor RiftPortal spawns unlocked, grounded, clear of fixtures/doors, on minimap" % [map_name, mode_label],
				is_instance_valid(portal) and not portal.altar_mode and not portal.combat_locked
				and bool(audit["ok"]) and minimap_ok,
				"%s minimap=%s" % [audit["detail"], minimap_ok])

			stage.queue_free()
			await _frames(2)


func _test_rift_sanctuary_altar_grounding() -> void:
	for path: String in REST_MAPS:
		var packed := load(path) as PackedScene
		var stage := packed.instantiate() as RealmStage
		stage.campaign = true
		stage.rest_room = false
		stage.shop_room = false
		stage.rift_room = true
		stage.room_type = RunDirector.ROOM_TYPE_RIFT
		stage.skip_entry_reward = true
		stage.configure_run(stage.realm, [], [], 100.0, [])
		add_child(stage)
		await _frames(4)

		var altar := stage.rift_portal
		var map_name := path.get_file()
		var space := stage.get_world_3d().direct_space_state
		var p_pos := altar.global_position
		var plinth := altar.get_node_or_null("ChiseledStonePlinth") as MeshInstance3D
		var plinth_bottom_y := (plinth.global_transform * plinth.get_aabb().position).y if plinth != null else p_pos.y
		var q := PhysicsRayQueryParameters3D.create(
			p_pos + Vector3(0.0, 1.0, 0.0),
			p_pos + Vector3(0.0, -6.0, 0.0),
			CollisionLayers.WORLD
		)
		var h := space.intersect_ray(q)
		var floor_y := (h["position"] as Vector3).y if not h.is_empty() else -999.0
		var gap := absf(plinth_bottom_y - floor_y)
		_check("%s RiftSanctuary altar flush on floor/dais (|gap| <= %.2fm)" % [map_name, MAX_GROUND_GAP],
			not h.is_empty() and gap <= MAX_GROUND_GAP,
			"pos=%s plinth_bot=%.3f floor=%.3f gap=%.3f" % [p_pos, plinth_bottom_y, floor_y, gap])

		stage.queue_free()
		await _frames(2)
