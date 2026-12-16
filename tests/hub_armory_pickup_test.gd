extends Node
## End-to-end headless verification of the StasisHub 5-weapon Hades-style physical
## ArmoryGallery: 5 real 3D weapon pedestals, spatial clearance & colliders, direct
## walk-up pickup/swap without modal, previous weapon returning to its pedestal,
## empty-slot crystal resonance sigil, locked weapon protection & direct unlock+equip,
## held-slot Aspect/Upgrade panel access, unarmed DepartureGate guard, and read-only pickup.

const PLAYER_SCENE := preload("res://actors/player/player.tscn")

var _checks := 0
var _failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	tree.create_timer(120).timeout.connect(func():
		push_error("hub_armory_pickup_test timed out")
		tree.quit(2)
	)
	tree.current_scene = null
	RunState.clear_fixture()
	RunDirector.randomize_realm_order = false

	_check("isolated MetaProgression profile is active", MetaProgression.isolated_profile)
	RunDirector.enter_hub("test_pickup")
	await _frames(3)

	var hub := tree.current_scene as StasisHub
	if not _check("RunDirector.enter_hub mounts StasisHub", hub != null):
		_finish()
		return
	await _physics_frames(3)

	var player := hub.player
	var gallery := hub.armory_gallery
	var weapon_hud := hub.get_node_or_null("HubInterface/HubWeaponPanel") as EditorialWeaponPanel
	var shadow_body := player.get_node("ShadowBody") as ProtagonistBody
	var skeleton := shadow_body._skeleton as Skeleton3D

	if not _check("StasisHub builds ArmoryGallery with all 5 weapon pedestals",
		gallery != null and gallery.slot_count() == 5 and gallery.slot_ids() == WeaponCatalog.IDS):
		_finish()
		return

	# 1. Verify all 5 3D weapon previews, independent colliders, and non-overlapping walkable layout.
	var all_models_loaded := true
	var all_colliders_valid := true
	var all_in_gallery_zone := true
	var min_pair_dist := INF
	var positions: Array[Vector3] = []
	for wid in WeaponCatalog.IDS:
		all_models_loaded = all_models_loaded and gallery.is_slot_showing_weapon(wid)
		var slot_root := gallery.slot_node(wid)
		var col_body := slot_root.get_node_or_null("Collider") as StaticBody3D if slot_root != null else null
		all_colliders_valid = all_colliders_valid and col_body != null and col_body.collision_layer == CollisionLayers.WORLD
		var wp := gallery.slot_world_position(wid)
		positions.append(wp)
		if wp.x < -5.8 or wp.x > -3.4 or wp.z < -9.7 or wp.z > -3.2:
			all_in_gallery_zone = false
	for i in positions.size():
		for j in range(i + 1, positions.size()):
			min_pair_dist = minf(min_pair_dist, positions[i].distance_to(positions[j]))

	_check("all 5 weapon pedestals display real 3D weapon views with independent colliders and clean spacing",
		all_models_loaded
		and all_colliders_valid
		and all_in_gallery_zone
		and min_pair_dist >= 1.15
		and gallery.slot_display("obsidian_pistol").get_child(0) is ObsidianPistolView
		and gallery.slot_state("obsidian_pistol") == ArmoryGallery.SlotState.AVAILABLE_ON_DISPLAY
		and not gallery.is_slot_sealed("obsidian_pistol")
		and gallery.slot_state("rifle") == ArmoryGallery.SlotState.LOCKED_UNAFFORDABLE
		and gallery.is_slot_sealed("rifle"))

	# 2. Entering StasisHub unarmed keeps hands lowered, weapon hidden, and combat blocked.
	_check("Hub starts unarmed with hidden weapon and hidden HubWeaponPanel",
		not hub.has_picked_weapon()
		and hub.armory_state == StasisHub.ArmoryState.ON_DISPLAY
		and not player.is_weapon_held()
		and not player.weapon.visible
		and not player.weapon.trigger_enabled
		and not shadow_body.armed
		and weapon_hud != null and not weapon_hud.visible
		and hub.find_children("*", "RealmHUD", true, false).is_empty())

	await skeleton.skeleton_updated
	var unarmed_grip := player.weapon.grip_transform()
	var unarmed_r_wrist := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("RightHand")).origin)
	var unarmed_l_wrist := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("LeftHand")).origin)
	var unarmed_r_shoulder := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("RightArm")).origin)
	var unarmed_l_shoulder := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("LeftArm")).origin)
	_check("unarmed Hub pose keeps both hands lowered and relaxed",
		unarmed_r_wrist.distance_to(unarmed_grip * ProtagonistBody.RIGHT_PISTOL_WRIST) > 0.25
		and unarmed_l_wrist.distance_to(unarmed_grip * ProtagonistBody.LEFT_PISTOL_WRIST) > 0.25
		and unarmed_r_wrist.y < unarmed_r_shoulder.y - 0.25
		and unarmed_l_wrist.y < unarmed_l_shoulder.y - 0.25)

	var ammo_before := player.weapon.ammo
	var fired_unarmed := player.weapon.try_fire()
	player.weapon.try_reload()
	await _physics_frames(2)
	_check("unarmed firing and reloading are blocked with ammo intact",
		not fired_unarmed and not player.weapon.is_reloading() and player.weapon.ammo == ammo_before)

	# Verify movement and dash still work while unarmed.
	var dash_fired := [false]
	player.dash.dashing.connect(func(_d, _s, _dur): dash_fired[0] = true)
	var start_pos := player.position
	Input.action_press(&"move_forward")
	Input.action_press(&"dash")
	await _physics_frames(6)
	Input.action_release(&"dash")
	Input.action_release(&"move_forward")
	await _physics_frames(2)
	_check("movement and dash work normally while unarmed in Hub",
		dash_fired[0] and player.position.distance_to(start_pos) > 0.5)

	# 3. Unarmed DepartureGate guard (both walk-through and [F] interact are blocked).
	var departures := [0]
	hub.departure_requested.connect(func(): departures[0] += 1)

	player.recover_from_fall(Vector3(0.0, 0.02, hub._gate.position.z - 1.2))
	await _physics_frames(2)
	_check("walking into DepartureGate unarmed is blocked with updated gallery guidance prompt",
		departures[0] == 0
		and not hub._departing
		and player.position.z >= hub._gate.position.z + 0.4
		and hub._prompt.visible
		and hub._prompt_label.text.contains("武器陈列台"))

	_place_player(player, Vector3(0.0, 0.02, hub._gate.position.z + 1.4), Vector3(0.0, 1.4, hub._gate.position.z - 1.0))
	await _physics_frames(2)
	_check("facing DepartureGate unarmed shows armed-required prompt",
		hub._prompt.visible and hub._prompt_label.text.contains("需先武装"))
	_send_action(&"interact")
	await _physics_frames(2)
	_check("pressing interact at DepartureGate unarmed does not depart",
		departures[0] == 0 and not hub._departing and tree.current_scene == hub)

	# 4. Walk up to unlocked obsidian_pistol pedestal and directly pick it up via [F] (NO modal!).
	_face_slot(player, gallery, "obsidian_pistol")
	await _physics_frames(2)
	_check("facing unlocked obsidian_pistol plinth shows direct pickup prompt and trait summary",
		hub._prompt.visible
		and hub._prompt_label.text.contains("黑晶手枪")
		and hub._prompt_label.text.contains("拿取")
		and hub._prompt_sub_label.visible
		and not hub._prompt_sub_label.text.is_empty())

	_send_action(&"interact")
	await _frames(2)
	_check("pressing [F] on obsidian_pistol plinth directly equips weapon without opening modal",
		hub.get_node_or_null("WeaponArmory") == null
		and not tree.paused
		and hub.has_picked_weapon()
		and hub.armory_state == StasisHub.ArmoryState.PICKED_UP
		and player.is_weapon_held()
		and player.equipped_weapon_id == "obsidian_pistol"
		and player.weapon.visible
		and not player.weapon.trigger_enabled
		and shadow_body.armed
		and weapon_hud.visible
		and weapon_hud.weapon == player.weapon
		and not gallery.is_slot_showing_weapon("obsidian_pistol")
		and gallery.is_slot_showing_held_sigil("obsidian_pistol")
		and gallery.slot_state("obsidian_pistol") == ArmoryGallery.SlotState.EQUIPPED_HELD
		and gallery.is_slot_showing_weapon("rifle")
		and gallery.active_vfx_count() >= 1)

	# Wait for pickup convergence VFX (~0.42s) to self-clean and skeleton to settle into armed grip.
	await _physics_frames(34)
	_check("per-pedestal pickup convergence VFX self-cleans with zero leaked nodes",
		gallery.active_vfx_count() == 0)

	await skeleton.skeleton_updated
	var armed_grip := player.weapon.grip_transform()
	var armed_r_wrist := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("RightHand")).origin)
	var armed_l_wrist := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("LeftHand")).origin)
	_check("armed Hub pose engages two-handed weapon grip while keeping firing disabled",
		armed_r_wrist.distance_to(armed_grip * ProtagonistBody.RIGHT_PISTOL_WRIST) < 0.08
		and armed_l_wrist.distance_to(armed_grip * ProtagonistBody.LEFT_PISTOL_WRIST) < 0.08
		and not player.weapon.try_fire())

	# 5. Locked unaffordable weapon protection: interacting with laser at 0 Will does NOT unlock, opens details modal.
	_face_slot(player, gallery, "laser")
	await _physics_frames(2)
	_check("facing locked unaffordable laser plinth shows sealed cost prompt",
		hub._prompt.visible
		and hub._prompt_label.text.contains("棱镜光束枪")
		and hub._prompt_label.text.contains("封存"))
	_send_action(&"interact")
	await _frames(2)
	var detail_armory := hub.get_node_or_null("WeaponArmory") as WeaponArmory
	_check("interacting with unaffordable locked weapon preserves lock and opens detail modal on laser",
		not MetaProgression.is_weapon_unlocked("laser")
		and detail_armory != null
		and tree.paused
		and detail_armory.selected_weapon_id == "laser")
	_send_key(KEY_ESCAPE)
	await _frames(2)

	# 6. MetaProgression.changed after pickup (funding & CrownForge upgrade) must NOT respawn held weapon on its plinth.
	MetaProgression.settle_run("hub-pickup-fund", 500, 30)
	MetaProgression.purchase("resolve")
	await _physics_frames(2)
	_check("MetaProgression.changed after pickup keeps held weapon off its plinth",
		hub.has_picked_weapon()
		and not gallery.is_slot_showing_weapon("obsidian_pistol")
		and gallery.is_slot_showing_held_sigil("obsidian_pistol")
		and player.is_weapon_held()
		and player.weapon.visible)

	# 7. Locked affordable weapon: walking up to rifle plinth (60 Will) directly unlocks & equips it,
	# returning obsidian_pistol back to its own pedestal!
	_face_slot(player, gallery, "rifle")
	await _physics_frames(2)
	_check("funded rifle plinth shows direct unseal-and-equip prompt",
		hub._prompt.visible
		and hub._prompt_label.text.contains("解封并装备")
		and hub._prompt_label.text.contains("晶振步枪"))
	var will_before := MetaProgression.will_shards
	_send_action(&"interact")
	await _frames(2)
	_check("interacting with affordable locked rifle directly unlocks, equips, and returns pistol to its plinth",
		hub.get_node_or_null("WeaponArmory") == null
		and not tree.paused
		and MetaProgression.is_weapon_unlocked("rifle")
		and MetaProgression.will_shards == will_before - 60
		and player.equipped_weapon_id == "rifle"
		and player.weapon._view.name == "RifleView"
		and weapon_hud._weapon_id == &"rifle"
		and not gallery.is_slot_showing_weapon("rifle")
		and gallery.is_slot_showing_held_sigil("rifle")
		and not gallery.is_slot_sealed("rifle")
		and gallery.is_slot_showing_weapon("obsidian_pistol")
		and not gallery.is_slot_showing_held_sigil("obsidian_pistol"))

	# 8. Direct 3D swap back to obsidian_pistol (already unlocked): returns rifle to its plinth!
	_face_slot(player, gallery, "obsidian_pistol")
	await _physics_frames(2)
	_check("facing returned obsidian_pistol plinth shows direct equip prompt",
		hub._prompt.visible
		and hub._prompt_label.text.contains("装备")
		and hub._prompt_label.text.contains("黑晶手枪"))
	_send_action(&"interact")
	await _frames(2)
	_check("direct swap back to obsidian_pistol updates hands and restores rifle onto its plinth",
		hub.get_node_or_null("WeaponArmory") == null
		and player.equipped_weapon_id == "obsidian_pistol"
		and gallery.is_slot_showing_weapon("rifle")
		and not gallery.is_slot_showing_held_sigil("rifle")
		and not gallery.is_slot_showing_weapon("obsidian_pistol")
		and gallery.is_slot_showing_held_sigil("obsidian_pistol"))

	# 9. North-edge laser plinth inside DepartureGate 3m radius must NOT be hijacked by DepartureGate!
	var laser_pos := gallery.slot_world_position("laser")
	var gate_overlap_pos := Vector3(-2.45, 0.02, -9.20)
	_place_player(player, gate_overlap_pos, laser_pos + Vector3(0.0, 1.38, 0.0))
	await _physics_frames(2)
	_check("facing north-edge laser plinth from inside gate 3m radius targets laser, not DepartureGate",
		hub._prompt.visible
		and hub._prompt_label.text.contains("棱镜光束枪")
		and not hub._prompt_label.text.contains("心智之门"))
	_send_action(&"reconcile")
	await _frames(2)
	var overlap_armory := hub.get_node_or_null("WeaponArmory") as WeaponArmory
	_check("pressing [E] at north-edge laser plinth inside gate radius opens WeaponArmory on laser",
		overlap_armory != null and tree.paused and overlap_armory.selected_weapon_id == "laser" and departures[0] == 0)
	_send_key(KEY_ESCAPE)
	await _frames(2)

	# Unlock & equip laser directly from the same gate-overlap vantage (must NOT trigger departure!),
	# then re-interact on held laser plinth to open its Aspect/Upgrade panel.
	_place_player(player, gate_overlap_pos, laser_pos + Vector3(0.0, 1.38, 0.0))
	await _physics_frames(2)
	_send_action(&"interact")
	await _frames(2)
	_check("directly unlocking and equipping laser from gate-overlap vantage equips laser without departing",
		departures[0] == 0
		and not hub._departing
		and MetaProgression.is_weapon_unlocked("laser")
		and player.equipped_weapon_id == "laser"
		and not gallery.is_slot_showing_weapon("laser")
		and gallery.is_slot_showing_held_sigil("laser")
		and gallery.is_slot_showing_weapon("obsidian_pistol"))

	await _physics_frames(2)
	_check("facing currently held laser plinth shows Aspect & Upgrade prompt",
		hub._prompt.visible
		and hub._prompt_label.text.contains("已携行")
		and hub._prompt_label.text.contains("形态与强化"))
	_send_action(&"interact")
	var armory := hub.get_node_or_null("WeaponArmory") as WeaponArmory
	if not _check("pressing [F] on held plinth opens WeaponArmory pre-selected to laser",
		armory != null and tree.paused and armory.selected_weapon_id == "laser"):
		_finish()
		return

	var ref_card: Dictionary = armory._aspect_cards["laser_refractor"]
	(ref_card["unlock_button"] as Button).pressed.emit()
	(ref_card["equip_button"] as Button).pressed.emit()
	await _frames(1)
	_check("equipping laser_refractor aspect updates held weapon & HUD while keeping laser plinth in held state",
		player.equipped_weapon_id == "laser"
		and player.equipped_aspect_id == "laser_refractor"
		and player.weapon.visible
		and str(player.weapon._view.get_meta(&"applied_aspect_id", "")) == "laser_refractor"
		and weapon_hud.visible
		and weapon_hud._weapon_id == &"laser"
		and not gallery.is_slot_showing_weapon("laser")
		and gallery.is_slot_showing_held_sigil("laser"))

	_send_key(KEY_ESCAPE)
	await _frames(2)
	_check("closing WeaponArmory unpauses Hub and keeps held laser active",
		not tree.paused and not gallery.is_slot_showing_weapon("laser") and player.weapon.visible)

	# 10. Armed departure through DepartureGate enters Floor 1 Room 1 with loadout preserved.
	_place_player(player, Vector3(0.0, 0.02, hub._gate.position.z + 1.4), Vector3(0.0, 1.4, hub._gate.position.z - 1.0))
	await _physics_frames(2)
	_check("facing DepartureGate while armed shows depart prompt",
		hub._prompt.visible and hub._prompt_label.text.contains("穿过心智之门"))

	player.position = Vector3(0.0, 0.02, hub._gate.position.z - 1.2)
	var waited := 0
	while waited < 180 and not (RunDirector.current_stage is RealmStage):
		await tree.process_frame
		waited += 1
	await _frames(4)

	var stage := RunDirector.current_stage as RealmStage
	if not _check("armed departure enters Floor 1 Room 1 once",
		departures[0] == 1 and stage != null and tree.current_scene == stage
		and RunDirector.floor_index == 0 and RunDirector.room_index == 0):
		_finish()
		return

	var combat_player := stage.player
	_check("Floor 1 Room 1 enters combat with weapon held, trigger enabled, and laser+refractor preserved",
		combat_player.combat_enabled
		and combat_player.is_weapon_held()
		and combat_player.weapon.visible
		and combat_player.weapon.trigger_enabled
		and combat_player.equipped_weapon_id == "laser"
		and combat_player.equipped_aspect_id == "laser_refractor")

	# 11. Direct combat player instantiation (skipping StasisHub) auto-equips persisted weapon cleanly.
	var direct_player := PLAYER_SCENE.instantiate() as Player
	add_child(direct_player)
	await _frames(2)
	var direct_body := direct_player.get_node("ShadowBody") as ProtagonistBody
	_check("direct combat Player instantiation defaults to armed and firing-ready with persisted weapon",
		direct_player.combat_enabled
		and direct_player.is_weapon_held()
		and direct_player.weapon.visible
		and direct_player.weapon.trigger_enabled
		and direct_body.armed
		and direct_player.equipped_weapon_id == "laser"
		and direct_player.equipped_aspect_id == "laser_refractor")
	direct_player.queue_free()
	await _frames(2)

	# 12. Read-only save protection must still allow direct walk-up pickup of the currently equipped weapon.
	var prev_read_only := MetaProgression._read_only
	MetaProgression._read_only = true
	var ro_hub := preload("res://levels/stasis_hub/stasis_hub.tscn").instantiate() as StasisHub
	add_child(ro_hub)
	await _physics_frames(3)
	var eq_id := MetaProgression.equipped_weapon
	_face_slot(ro_hub.player, ro_hub.armory_gallery, eq_id)
	await _physics_frames(2)
	_send_action(&"interact")
	await _frames(2)
	_check("read-only save protection still allows direct pedestal pickup of equipped weapon",
		ro_hub.has_picked_weapon()
		and ro_hub.player.is_weapon_held()
		and ro_hub.player.weapon.visible
		and not ro_hub.armory_gallery.is_slot_showing_weapon(eq_id)
		and ro_hub.armory_gallery.is_slot_showing_held_sigil(eq_id))
	ro_hub.queue_free()
	MetaProgression._read_only = prev_read_only
	await _frames(2)

	_finish()


func _face_slot(player: Player, gallery: ArmoryGallery, weapon_id: String) -> void:
	var slot_pos := gallery.slot_world_position(weapon_id)
	var stand_pos := slot_pos + Vector3(1.65, 0.02, 0.0)
	_place_player(player, stand_pos, slot_pos + Vector3(0.0, 1.38, 0.0))


func _place_player(player: Player, point: Vector3, look_target: Vector3) -> void:
	player.recover_from_fall(point)
	player.aim_at(look_target)


func _send_action(action: StringName) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		get_viewport().push_input(event)


func _send_key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		get_viewport().push_input(event)


func _frames(count := 2) -> void:
	for _i in count:
		await get_tree().process_frame


func _physics_frames(count := 2) -> void:
	for _i in count:
		await get_tree().physics_frame


func _check(label: String, passed: bool) -> bool:
	_checks += 1
	if not passed:
		_failures += 1
	print(("PASS " if passed else "FAIL ") + label)
	return passed


func _finish() -> void:
	print("RESULT %d/%d passed" % [_checks - _failures, _checks])
	get_tree().quit(0 if _failures == 0 else 1)
