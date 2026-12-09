extends Node
## End-to-end headless verification of the StasisHub empty-hand entry,
## WeaponArmory weapon pickup & display clearing, unarmed DepartureGate guard,
## post-pickup weapon/aspect swapping, armed departure, and direct combat compatibility.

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
	var display := hub.get_node_or_null("ArmoryAltar/ArmoryDisplay") as Node3D
	var weapon_hud := hub.get_node_or_null("HubInterface/HubWeaponPanel") as EditorialWeaponPanel
	var shadow_body := player.get_node("ShadowBody") as ProtagonistBody
	var skeleton := shadow_body._skeleton as Skeleton3D

	# 1. Entering StasisHub unarmed while ArmoryDisplay showcases the weapon.
	_check("Hub starts unarmed with ArmoryDisplay showcase and hidden HubWeaponPanel",
		not hub.has_picked_weapon()
		and hub.armory_state == StasisHub.ArmoryState.ON_DISPLAY
		and not player.is_weapon_held()
		and not player.weapon.visible
		and not player.weapon.trigger_enabled
		and not shadow_body.armed
		and display != null and display.get_child_count() == 1
		and display.get_child(0) is ObsidianPistolView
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

	# 2. Unarmed DepartureGate checks (both walk-through and [F] interact are blocked).
	var departures := [0]
	hub.departure_requested.connect(func(): departures[0] += 1)

	# Walk-through block.
	player.recover_from_fall(Vector3(0.0, 0.02, hub._gate.position.z - 1.2))
	await _physics_frames(2)
	_check("walking into DepartureGate unarmed is blocked with guidance prompt",
		departures[0] == 0
		and not hub._departing
		and player.position.z >= hub._gate.position.z + 0.4
		and hub._prompt.visible
		and hub._prompt_label.text.contains("武器军械架"))

	# [F] interact block while facing gate.
	_place_player(player, Vector3(0.0, 0.02, hub._gate.position.z + 1.4), Vector3(0.0, 1.4, hub._gate.position.z - 1.0))
	await _physics_frames(2)
	_check("facing DepartureGate unarmed shows armed-required prompt",
		hub._prompt.visible and hub._prompt_label.text.contains("需先武装"))
	_send_action(&"interact")
	await _physics_frames(2)
	_check("pressing interact at DepartureGate unarmed does not depart",
		departures[0] == 0 and not hub._departing and tree.current_scene == hub)

	# 3. Opening WeaponArmory via [F] with only default obsidian_pistol unlocked.
	_place_player(player, Vector3(-4.2, 0.02, -4.35), Vector3(-4.2, 1.35, -6.5))
	await _physics_frames(2)
	_check("facing ArmoryAltar before pickup shows armory prompt",
		hub._prompt.visible and hub._prompt_label.text == "[ F ] 武器军械架")
	_send_action(&"interact")
	var armory := hub.get_node_or_null("WeaponArmory") as WeaponArmory
	if not _check("interact opens WeaponArmory modal and pauses Hub", armory != null and tree.paused):
		_finish()
		return

	var pistol_btn := armory._cards["obsidian_pistol"].equip_button as Button
	_check("default obsidian_pistol pickup button is enabled when entering Hub unarmed",
		not pistol_btn.disabled and pistol_btn.text == "拿取")

	pistol_btn.pressed.emit()
	_check("picking up default obsidian_pistol raises weapon, clears ArmoryDisplay, and shows HubWeaponPanel",
		hub.has_picked_weapon()
		and hub.armory_state == StasisHub.ArmoryState.PICKED_UP
		and player.is_weapon_held()
		and player.weapon.visible
		and not player.weapon.trigger_enabled
		and shadow_body.armed
		and display.get_child_count() == 0
		and weapon_hud.visible
		and weapon_hud.weapon == player.weapon
		and pistol_btn.disabled
		and pistol_btn.text == "已手持")

	# Close modal with ESC: triggers pending pickup VFX/audio cleanly and self-cleans.
	_send_key(KEY_ESCAPE)
	await _frames(2)
	var pickup_vfx_seen := hub.get_node_or_null("ArmoryAltar/ArmoryPickupVFX") != null
	_check("closing WeaponArmory unpauses Hub and plays crystal convergence pickup VFX",
		not tree.paused and not is_instance_valid(armory) and pickup_vfx_seen)

	# Wait for VFX (~0.36s) to self-clean and skeleton to update two-handed armed grip.
	await _physics_frames(32)
	_check("pickup convergence VFX self-cleans with zero leaked nodes",
		hub.get_node_or_null("ArmoryAltar/ArmoryPickupVFX") == null)

	await skeleton.skeleton_updated
	var armed_grip := player.weapon.grip_transform()
	var armed_r_wrist := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("RightHand")).origin)
	var armed_l_wrist := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("LeftHand")).origin)
	_check("armed Hub pose engages two-handed weapon grip while keeping firing disabled",
		armed_r_wrist.distance_to(armed_grip * ProtagonistBody.RIGHT_PISTOL_WRIST) < 0.08
		and armed_l_wrist.distance_to(armed_grip * ProtagonistBody.LEFT_PISTOL_WRIST) < 0.08
		and not player.weapon.try_fire())

	# 4. MetaProgression.changed after pickup (e.g. funding & CrownForge upgrade) must NOT respawn display.
	MetaProgression.settle_run("hub-pickup-fund", 500, 30)
	MetaProgression.purchase("resolve")
	await _physics_frames(2)
	_check("MetaProgression.changed after pickup never respawns ArmoryDisplay model",
		hub.has_picked_weapon()
		and display.get_child_count() == 0
		and player.is_weapon_held()
		and player.weapon.visible)

	# 5. Re-opening WeaponArmory after pickup to swap to laser + laser_refractor aspect.
	_place_player(player, Vector3(-4.2, 0.02, -4.35), Vector3(-4.2, 1.35, -6.5))
	await _physics_frames(2)
	_check("facing ArmoryAltar after pickup shows swap-weapon prompt",
		hub._prompt.visible and hub._prompt_label.text.contains("更换武器"))
	_send_action(&"interact")
	armory = hub.get_node_or_null("WeaponArmory") as WeaponArmory
	if not _check("ArmoryAltar can be re-opened after pickup", armory != null and tree.paused):
		_finish()
		return

	(armory._cards["laser"].unlock_button as Button).pressed.emit()
	(armory._cards["laser"].equip_button as Button).pressed.emit()
	armory.select_weapon("laser")
	await _frames(1)
	var ref_card: Dictionary = armory._aspect_cards["laser_refractor"]
	(ref_card["unlock_button"] as Button).pressed.emit()
	(ref_card["equip_button"] as Button).pressed.emit()
	await _frames(1)
	_check("swapping weapon and aspect after pickup updates live held view & HUD while keeping display empty",
		player.equipped_weapon_id == "laser"
		and player.equipped_aspect_id == "laser_refractor"
		and player.weapon.visible
		and str(player.weapon._view.get_meta(&"applied_aspect_id", "")) == "laser_refractor"
		and weapon_hud.visible
		and weapon_hud.weapon == player.weapon
		and weapon_hud._weapon_id == &"laser"
		and display.get_child_count() == 0)

	_send_key(KEY_ESCAPE)
	await _frames(2)
	_check("closing re-opened WeaponArmory keeps display empty and held weapon active",
		not tree.paused and display.get_child_count() == 0 and player.weapon.visible)

	# 6. Armed departure through DepartureGate succeeds and enters Floor 1 Room 1 with loadout preserved.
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

	# 7. Direct combat player instantiation (skipping StasisHub) auto-equips persisted weapon cleanly.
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

	# 8. Read-only save protection must still allow picking up the currently equipped showcase weapon and departing.
	var prev_read_only := MetaProgression._read_only
	MetaProgression._read_only = true
	var ro_hub := preload("res://levels/stasis_hub/stasis_hub.tscn").instantiate() as StasisHub
	add_child(ro_hub)
	await _physics_frames(3)
	var ro_armory := ro_hub.open_armory()
	await _frames(2)
	var eq_id := MetaProgression.equipped_weapon
	var ro_btn := ro_armory._cards[eq_id].equip_button as Button
	_check("read-only save protection still enables pickup button for currently equipped showcase weapon",
		not ro_btn.disabled and ro_btn.text == "拿取")
	ro_btn.pressed.emit()
	await _frames(2)
	var ro_display := ro_hub.get_node_or_null("ArmoryAltar/ArmoryDisplay") as Node3D
	_check("read-only pickup clears ArmoryDisplay, raises weapon, and unblocks departure",
		ro_hub.has_picked_weapon()
		and ro_hub.player.is_weapon_held()
		and ro_hub.player.weapon.visible
		and ro_display != null and ro_display.get_child_count() == 0)
	ro_armory.close()
	ro_hub.queue_free()
	MetaProgression._read_only = prev_read_only
	await _frames(2)

	_finish()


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
