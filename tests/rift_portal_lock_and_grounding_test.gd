extends Node
## Regression & acceptance suite for Subconscious Rift (Chaos Contract) portal:
## 1) Combat lock: portal rejects interaction & entry while initial enemies are alive,
##    while awaiting starter entry boon, and while position-triggered reinforcement
##    waves are still pending (even when living_enemies() == 0 between waves).
## 2) Clear unlock: portal unlocks the instant all waves/enemies are defeated; normal
##    entry deducts 20 true HP and emits rift_portal_entered; Rift Sanctuary altar_mode
##    3-pick-1 contract and single return door remain intact.
## 3) Grounding audit across all 8 combat maps (Wrath 1/2, Sloth 1/2, Fear 1/2, Sorrow 1/2)
##    and all 4 Rift sanctuaries: plinth base sits flush on solid floor (|gap| <= 0.08m),
##    full 8-point perimeter sits on flat ground (no abyss overhang), zero obstacle clipping.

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

const MAX_GROUND_GAP := 0.08
const PLINTH_RADIUS := 1.82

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
	await _test_rift_sanctuary_altar_and_return_door()
	await _test_grounding_across_all_realms()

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

	# Move player right next to portal during active Wave 0 combat.
	stage.player.position = portal.position + Vector3(0.0, 0.1, 1.2)
	await _frames(2)
	_check("Wrath 2 starts with living enemies and pending segmented waves",
		stage.living_enemies() > 0 and stage.has_pending_waves(),
		"living=%d pending=%s" % [stage.living_enemies(), stage.has_pending_waves()])
	_check("Portal cannot be interacted during active combat",
		not stage.can_interact_rift_portal() and not portal.can_enter(stage.player))

	var interact_w0 := stage.request_rift_interact()
	_check("Combat interact rejected with zero entry, zero HP loss, and clear message",
		not interact_w0 and entered_count[0] == 0 and not portal.consumed and not stage.transitioning
		and is_equal_approx(stage.player.health.health, 100.0)
		and not reject_msgs.is_empty() and reject_msgs[-1].contains("清除"),
		"ret=%s entered=%d hp=%s msgs=%s" % [interact_w0, entered_count[0], stage.player.health.health, reject_msgs])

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
	stage.player.position = portal.position + Vector3(0.0, 0.1, 1.2)
	await _frames(2)
	_check("Portal remains locked between segmented waves when pending waves exist",
		not stage.can_interact_rift_portal() and not portal.can_enter(stage.player))
	var interact_between := stage.request_rift_interact()
	_check("Between-wave interact still rejected with 0 HP lost",
		not interact_between and entered_count[0] == 0 and not portal.consumed
		and is_equal_approx(stage.player.health.health, 100.0))

	# Trigger Wave 1 (z < 9.0) and kill Wave 1.
	stage.player.position = Vector3(0.0, 0.1, 4.0)
	await _frames(3)
	_kill_all_living(stage)
	await _frames(3)
	_check("After Wave 1 kill, Wave 2 still pending and portal stays locked",
		stage.has_pending_waves() and not stage.cleared and not portal.can_enter(stage.player))

	# Trigger Wave 2 (z < -22.0) and kill final wave -> room clears!
	stage.player.position = Vector3(0.0, 0.1, -26.0)
	await _frames(3)
	_kill_all_living(stage)
	await _frames(4)
	_check("After final wave defeated, room is cleared with 0 pending waves",
		stage.cleared and not stage.has_pending_waves() and stage.living_enemies() == 0,
		"cleared=%s pending=%s living=%d" % [stage.cleared, stage.has_pending_waves(), stage.living_enemies()])

	# Move back to portal: must immediately be unlocked and enterable!
	stage.player.position = portal.position + Vector3(0.0, 0.1, 1.2)
	await _frames(2)
	_check("Portal unlocks immediately upon room clear",
		stage.can_interact_rift_portal() and portal.can_enter(stage.player))

	var interact_cleared := stage.request_rift_interact()
	_check("Cleared room interact enters Rift portal and deducts 20 true HP",
		interact_cleared and entered_count[0] == 1 and portal.consumed and stage.transitioning
		and is_equal_approx(stage.player.health.health, 80.0),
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


func _test_grounding_across_all_realms() -> void:
	for path: String in COMBAT_MAPS:
		var packed := load(path) as PackedScene
		var stage := packed.instantiate() as RealmStage
		stage.campaign = true
		stage.room_type = RunDirector.ROOM_TYPE_COMBAT
		stage.rift_portal_enabled = true
		stage.skip_entry_reward = true
		stage.configure_run(stage.realm, [], [], 100.0, [])
		add_child(stage)
		await _frames(4)

		var portal := stage.rift_portal
		var map_name := path.get_file()
		if not is_instance_valid(portal):
			_check("%s spawns RiftPortal" % map_name, false, "portal null")
			stage.queue_free()
			await _frames(2)
			continue

		var space := stage.get_world_3d().direct_space_state
		var p_pos := portal.global_position
		var plinth := portal.get_node_or_null("ChiseledStonePlinth") as MeshInstance3D
		var plinth_bottom_y := p_pos.y
		if plinth != null:
			plinth_bottom_y = (plinth.global_transform * plinth.get_aabb().position).y

		var q_center := PhysicsRayQueryParameters3D.create(
			p_pos + Vector3(0.0, 2.0, 0.0),
			p_pos + Vector3(0.0, -12.0, 0.0),
			CollisionLayers.WORLD
		)
		var hit_c := space.intersect_ray(q_center)
		var has_floor := not hit_c.is_empty() and (hit_c["normal"] as Vector3).y >= 0.75
		var floor_y := (hit_c["position"] as Vector3).y if has_floor else -999.0
		var gap := absf(plinth_bottom_y - floor_y)

		var rim_miss := 0
		var max_rim_gap := 0.0
		for i in 8:
			var ang := float(i) * (TAU / 8.0)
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
				max_rim_gap = maxf(max_rim_gap, absf((hr["position"] as Vector3).y - plinth_bottom_y))

		var sq := PhysicsShapeQueryParameters3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 1.55
		cyl.height = 1.8
		sq.shape = cyl
		sq.collision_mask = CollisionLayers.WORLD
		sq.transform = Transform3D(Basis.IDENTITY, Vector3(p_pos.x, floor_y + 1.05, p_pos.z))
		var overlaps := space.intersect_shape(sq, 4)

		_check("%s RiftPortal flush on floor (|gap| <= %.2fm), full rim supported, zero obstacle overlap" % [map_name, MAX_GROUND_GAP],
			has_floor and gap <= MAX_GROUND_GAP and rim_miss == 0 and max_rim_gap <= MAX_GROUND_GAP and overlaps.is_empty(),
			"pos=%s plinth_bot=%.3f floor=%.3f gap=%.3f rim_miss=%d max_rim_gap=%.3f overlaps=%d" % [
				p_pos, plinth_bottom_y, floor_y, gap, rim_miss, max_rim_gap, overlaps.size()
			])

		stage.queue_free()
		await _frames(2)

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
