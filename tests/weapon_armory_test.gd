extends Node3D
## Headless integration test for M1 Hub WeaponArmory and Player dynamic weapon equip.

const HUB_SCENE := preload("res://levels/stasis_hub/stasis_hub.tscn")
const PLAYER_SCENE := preload("res://actors/player/player.tscn")

var _checks := 0
var _failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	tree.create_timer(90).timeout.connect(func(): tree.quit(2))

	_check("armory test uses an isolated MetaProgression profile", MetaProgression.isolated_profile)
	await _test_default_player_and_invalid_guard()
	await _test_hub_armory_flow()
	await _test_combat_persistence_and_no_in_run_switch()
	await _test_all_five_weapon_views()
	await _test_recovered_backup_write_failure_notice()

	tree.paused = false
	for child in get_children():
		child.queue_free()
	await tree.process_frame
	OS.delay_msec(100)
	await tree.process_frame
	print("WEAPON ARMORY: %d checks, %d failures" % [_checks, _failures])
	tree.quit(1 if _failures > 0 else 0)


func _test_default_player_and_invalid_guard() -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	await _frames(2)

	_check("default player equips obsidian_pistol Lv.1 with ObsidianPistolView",
		player.equipped_weapon_id == WeaponCatalog.DEFAULT_WEAPON_ID
		and player.equipped_weapon_level == WeaponCatalog.MIN_LEVEL
		and player.weapon.data.weapon_id == WeaponCatalog.DEFAULT_WEAPON_ID
		and player.weapon._view is ObsidianPistolView
		and is_equal_approx(player.stats.get_value(Stats.DAMAGE), 1.0)
		and is_equal_approx(player.stats.get_value(Stats.FIRE_RATE), 1.0)
		and is_equal_approx(player.stats.get_value(Stats.MAGAZINE_SIZE), 1.0))
	_check("equip_weapon rejects unknown weapon ID without mutating active weapon",
		not player.equip_weapon("unknown_blaster")
		and player.equipped_weapon_id == WeaponCatalog.DEFAULT_WEAPON_ID
		and player.weapon._view is ObsidianPistolView)

	player.queue_free()
	await _frames(2)


func _test_hub_armory_flow() -> void:
	var hub := HUB_SCENE.instantiate() as StasisHub
	add_child(hub)
	await _physics_frames(3)

	var altar := hub.get_node_or_null("ArmoryAltar") as Node3D
	var gallery := hub.armory_gallery
	var pistol_light := gallery.slot_light("obsidian_pistol") if gallery != null else null
	var rifle_light := gallery.slot_light("rifle") if gallery != null else null
	var all_five_displayed := gallery != null and gallery.slot_count() == 5
	if all_five_displayed:
		for wid in WeaponCatalog.IDS:
			all_five_displayed = all_five_displayed and gallery.is_slot_showing_weapon(wid)
	if not _check("Hub mounts ArmoryGallery with all 5 3D weapon displays and unarmed player",
		altar != null and gallery != null and pistol_light != null and rifle_light != null
		and all_five_displayed
		and gallery.slot_display("obsidian_pistol").get_child(0) is ObsidianPistolView
		and gallery.slot_state("obsidian_pistol") == ArmoryGallery.SlotState.AVAILABLE_ON_DISPLAY
		and not gallery.is_slot_sealed("obsidian_pistol")
		and gallery.slot_state("rifle") == ArmoryGallery.SlotState.LOCKED_UNAFFORDABLE
		and gallery.is_slot_sealed("rifle")
		and not hub.player.is_weapon_held() and not hub.player.weapon.visible
		and not hub.affordable_weapon_action):
		hub.queue_free()
		return

	# Fund 100 will_shards (enough for rifle=60 & shotgun=90, not enough for laser=180) and 0 anchors.
	_check("funding 100 will_shards activates affordable gold unlock state on rifle plinth",
		MetaProgression.settle_run("armory-fund-will", 100, 0)
		and hub.affordable_weapon_action
		and gallery.slot_state("rifle") == ArmoryGallery.SlotState.LOCKED_AFFORDABLE
		and gallery.slot_state("laser") == ArmoryGallery.SlotState.LOCKED_UNAFFORDABLE
		and rifle_light.light_color == ArmoryGallery.GOLD)

	var intensity := rifle_light.light_energy
	await _physics_frames(3)
	_check("affordable plinth light pulses when unlock or upgrade is affordable",
		not is_equal_approx(intensity, rifle_light.light_energy))

	var pistol_pos := gallery.slot_world_position("obsidian_pistol")
	var stand_pos := pistol_pos + Vector3(1.65, 0.02, 0.0)
	# Looking away from weapon plinth suppresses prompt and interaction.
	_place_player(hub.player, stand_pos, stand_pos + Vector3(3.0, 1.35, 0.0))
	await _physics_frames(2)
	_send_action(&"interact")
	_check("looking away from weapon plinth suppresses prompt and modal",
		not hub._prompt.visible and not get_tree().paused and hub.get_node_or_null("WeaponArmory") == null)

	# Facing weapon plinth shows weapon-specific prompt + trait summary, and [E] opens WeaponArmory modal.
	_place_player(hub.player, stand_pos, pistol_pos + Vector3(0.0, 1.35, 0.0))
	await _physics_frames(2)
	_check("facing weapon plinth displays weapon prompt and trait summary",
		hub._prompt.visible
		and hub._prompt_label.text.contains("黑晶手枪")
		and hub._prompt_sub_label.visible
		and not hub._prompt_sub_label.text.is_empty())

	_send_action(&"reconcile")
	var armory := hub.get_node_or_null("WeaponArmory") as WeaponArmory
	if not _check("secondary inspect action opens WeaponArmory modal pre-selected to the plinth weapon",
		armory != null and get_tree().paused and armory.selected_weapon_id == "obsidian_pistol"):
		hub.queue_free()
		return

	_check("WeaponArmory lists all 5 catalog weapons with expected unarmed initial states",
		armory._cards.size() == 5
		and not (armory._cards["obsidian_pistol"].equip_button as Button).disabled
		and (armory._cards["obsidian_pistol"].equip_button as Button).text == "拿取"
		and (armory._cards["rifle"].unlock_button as Button).visible
		and not (armory._cards["rifle"].unlock_button as Button).disabled
		and (armory._cards["laser"].unlock_button as Button).disabled)

	# Unlock rifle: deducts 60 will_shards -> 40 remaining.
	(armory._cards["rifle"].unlock_button as Button).pressed.emit()
	_check("unlocking rifle deducts exact 60 will_shards and switches card to unlocked state",
		MetaProgression.will_shards == 40
		and MetaProgression.is_weapon_unlocked("rifle")
		and MetaProgression.get_weapon_level("rifle") == 1
		and not (armory._cards["rifle"].unlock_button as Button).visible
		and (armory._cards["rifle"].equip_button as Button).visible
		and not (armory._cards["rifle"].equip_button as Button).disabled
		and (armory._cards["rifle"].upgrade_button as Button).disabled)

	# Fund 6 reality_anchors: upgrade rifle Lv.1->2 (1 anchor) and Lv.2->3 (2 anchors) => 3 left.
	MetaProgression.settle_run("armory-fund-anchors", 0, 6)
	_check("funding anchors enables rifle upgrade button",
		not (armory._cards["rifle"].upgrade_button as Button).disabled)
	(armory._cards["rifle"].upgrade_button as Button).pressed.emit()
	(armory._cards["rifle"].upgrade_button as Button).pressed.emit()
	var rifle_lv3 := WeaponCatalog.level_spec("rifle", 3)
	_check("upgrading rifle to Lv.3 deducts 1+2=3 reality_anchors and displays Lv.3 affix",
		MetaProgression.reality_anchors == 3
		and MetaProgression.get_weapon_level("rifle") == 3
		and (armory._cards["rifle"].affix as Label).text.contains(rifle_lv3.affix))

	# Equip rifle while in Hub: raises rifle in first-person, clears ArmoryDisplay, and keeps trigger disabled.
	(armory._cards["rifle"].equip_button as Button).pressed.emit()
	var rifle_spec := WeaponCatalog.get_spec("rifle")
	var base_rifle := load(rifle_spec.data_path) as WeaponData if rifle_spec != null and ResourceLoader.exists(rifle_spec.data_path) else WeaponData.new()
	_check("equipping rifle updates MetaProgression, raises held weapon in Hub, and keeps trigger disabled",
		MetaProgression.equipped_weapon == "rifle"
		and hub.has_picked_weapon()
		and hub.player.is_weapon_held()
		and hub.player.equipped_weapon_id == "rifle"
		and hub.player.equipped_weapon_level == 3
		and hub.player.weapon.data.weapon_id == "rifle"
		and hub.player.weapon._view.name == "RifleView"
		and hub.player.weapon.visible
		and not hub.player.weapon.trigger_enabled
		and is_instance_valid(hub._weapon_hud)
		and hub._weapon_hud.visible
		and is_equal_approx(hub.player.weapon.data.damage, base_rifle.damage * rifle_lv3.damage_mul)
		and is_equal_approx(hub.player.weapon.data.fire_interval, base_rifle.fire_interval / rifle_lv3.fire_rate_mul)
		and hub.player.weapon.data.magazine_size == ceili(float(base_rifle.magazine_size) * rifle_lv3.magazine_mul)
		and is_equal_approx(hub.player.stats.get_value(Stats.DAMAGE), 1.0)
		and is_equal_approx(hub.player.stats.get_value(Stats.FIRE_RATE), 1.0))
	_check("Hub rifle plinth clears weapon model and shows held sigil while pistol remains displayed",
		not gallery.is_slot_showing_weapon("rifle")
		and gallery.is_slot_showing_held_sigil("rifle")
		and gallery.slot_state("rifle") == ArmoryGallery.SlotState.EQUIPPED_HELD
		and gallery.is_slot_showing_weapon("obsidian_pistol"))

	# Upgrade currently equipped rifle Lv.3 -> Lv.4 (costs 3 anchors -> 0 left).
	(armory._cards["rifle"].upgrade_button as Button).pressed.emit()
	var rifle_lv4 := WeaponCatalog.level_spec("rifle", 4)
	_check("upgrading equipped weapon immediately refreshes weapon data and keeps rifle plinth in held state",
		MetaProgression.reality_anchors == 0
		and MetaProgression.get_weapon_level("rifle") == 4
		and hub.player.equipped_weapon_level == 4
		and not gallery.is_slot_showing_weapon("rifle")
		and gallery.is_slot_showing_held_sigil("rifle")
		and is_equal_approx(hub.player.weapon.data.damage, base_rifle.damage * rifle_lv4.damage_mul)
		and is_equal_approx(hub.player.weapon.data.fire_interval, base_rifle.fire_interval / rifle_lv4.fire_rate_mul)
		and hub.player.weapon.data.magazine_size == ceili(float(base_rifle.magazine_size) * rifle_lv4.magazine_mul)
		and is_equal_approx(hub.player.stats.get_value(Stats.DAMAGE), 1.0)
		and is_equal_approx(hub.player.stats.get_value(Stats.FIRE_RATE), 1.0))

	# Close modal with ESC and verify cold save reload.
	var close_count := [0]
	armory.closed.connect(func(): close_count[0] += 1)
	_send_key(KEY_ESCAPE)
	await _frames(2)
	_check("ESC closes WeaponArmory once and unpauses Hub",
		close_count[0] == 1 and not is_instance_valid(armory) and not get_tree().paused)

	var cold := MetaProgressionStore.new()
	cold.override_path = MetaProgression.save_path()
	add_child(cold)
	_check("cold reload persists unlocked weapons, Lv.4 rifle, equipped_weapon, and balances",
		cold.is_weapon_unlocked("rifle")
		and cold.get_weapon_level("rifle") == 4
		and cold.equipped_weapon == "rifle"
		and cold.will_shards == 40
		and cold.reality_anchors == 0)
	cold.queue_free()

	hub.queue_free()
	await _frames(3)


func _test_combat_persistence_and_no_in_run_switch() -> void:
	var combat_player := PLAYER_SCENE.instantiate() as Player
	combat_player.combat_enabled = true
	add_child(combat_player)
	combat_player.set_physics_process(false)
	combat_player.weapon.set_process(false)
	MetaProgression.apply_to_player(combat_player)

	var target := Node3D.new()
	target.position = Vector3(0.0, 1.6, -10.0)
	var health := Health.new()
	health.max_health = 1000.0
	target.add_child(health)
	var hitbox := Hitbox.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 3.0, 1.0)
	collision.shape = box
	hitbox.add_child(collision)
	target.add_child(hitbox)
	add_child(target)

	await _physics_frames(3)
	var rifle_lv4 := WeaponCatalog.level_spec("rifle", 4)
	var rifle_spec := WeaponCatalog.get_spec("rifle")
	var base_rifle := load(rifle_spec.data_path) as WeaponData if rifle_spec != null and ResourceLoader.exists(rifle_spec.data_path) else WeaponData.new()
	_check("combat player loads persisted rifle Lv.4 visible and ready to fire",
		combat_player.combat_enabled
		and combat_player.weapon.visible
		and combat_player.weapon.trigger_enabled
		and combat_player.equipped_weapon_id == "rifle"
		and combat_player.equipped_weapon_level == 4
		and combat_player.weapon.data.weapon_id == "rifle"
		and combat_player.weapon._view.name == "RifleView"
		and is_equal_approx(combat_player.weapon.data.damage, base_rifle.damage * rifle_lv4.damage_mul))

	combat_player.aim_at(target.global_position)
	combat_player.weapon.data.hip_spread = 0.0
	var hp_before := health.health
	var fired := combat_player.weapon.try_fire()
	var expected_damage := base_rifle.damage * rifle_lv4.damage_mul
	_check("combat shot deals Lv.4 multiplier-scaled damage to real Hitbox",
		fired and is_equal_approx(hp_before - health.health, expected_damage))

	# Firearm upgrades must never leak into MeleeWeapon damage or swing speed.
	var hp_before_melee := health.health
	combat_player.melee._strike_one(combat_player.melee.blade_data, hitbox, combat_player.eye_position(), Vector3.FORWARD)
	_check("firearm level upgrade does not buff MeleeWeapon damage or global Stats",
		is_equal_approx(hp_before_melee - health.health, combat_player.melee.blade_data.damage)
		and is_equal_approx(combat_player.stats.get_value(Stats.DAMAGE), 1.0)
		and is_equal_approx(combat_player.stats.get_value(Stats.FIRE_RATE), 1.0))

	# Pressing weapon-slot number keys in combat must not switch weapons.
	for keycode in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]:
		var ev := InputEventKey.new()
		ev.keycode = keycode
		ev.pressed = true
		combat_player._unhandled_input(ev)
	_check("number keys do not switch weapons during combat",
		combat_player.equipped_weapon_id == "rifle"
		and combat_player.weapon.data.weapon_id == "rifle"
		and combat_player.weapon._view.name == "RifleView")

	target.queue_free()
	combat_player.queue_free()
	await _frames(2)


func _test_all_five_weapon_views() -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	await _frames(2)

	var expected_views := {
		"obsidian_pistol": "ObsidianPistolView",
		"rifle": "RifleView",
		"shotgun": "ShotgunView",
		"gatling": "GatlingView",
		"laser": "LaserView",
	}
	var all_ok := true
	for id: String in WeaponCatalog.IDS:
		var spec := WeaponCatalog.get_spec(id)
		var ok := player.equip_weapon(id, 2)
		if not ok or player.weapon.data.weapon_id != id \
				or player.weapon.data.display_name != spec.display_name \
				or not is_instance_valid(player.weapon._view) \
				or player.weapon._view.name != expected_views[id]:
			all_ok = false
			push_error("Failed equipping %s: ok=%s view=%s" % [id, str(ok), str(player.weapon._view)])
	_check("all 5 catalog weapons load their matching Crystal *_view.tscn cleanly", all_ok)

	# Upgrading default pistol Lv.1 -> Lv.2 must not mutate shared obsidian_pistol.tres or MeleeWeapon.
	var pistol_tres := load("res://weapons/obsidian_pistol/obsidian_pistol.tres") as WeaponData
	var original_pistol_damage := pistol_tres.damage
	player.equip_weapon(WeaponCatalog.DEFAULT_WEAPON_ID, 2)
	var pistol_lv2 := WeaponCatalog.level_spec(WeaponCatalog.DEFAULT_WEAPON_ID, 2)
	_check("upgrading obsidian_pistol Lv.2 scales per-player WeaponData without mutating shared .tres or global Stats",
		is_equal_approx(player.weapon.data.damage, original_pistol_damage * pistol_lv2.damage_mul)
		and is_equal_approx(pistol_tres.damage, original_pistol_damage)
		and is_equal_approx(player.stats.get_value(Stats.DAMAGE), 1.0))

	player.queue_free()
	await _frames(2)


func _test_recovered_backup_write_failure_notice() -> void:
	var profile := "user://meta_test_armory_p2_%d.json" % OS.get_process_id()
	var seed_store := MetaProgressionStore.new()
	seed_store.override_path = profile
	add_child(seed_store)
	seed_store.settle_run("p2-fund", 100, 0)
	# Trigger a second write so .bak holds a verified snapshot with 100 will_shards.
	seed_store.save()
	seed_store.queue_free()
	await _frames(1)

	var corrupt := FileAccess.open(profile, FileAccess.WRITE)
	corrupt.store_string('{"payload":{"will_shards":999999},"checksum":"bad"}')
	corrupt.close()

	var recovered := MetaProgressionStore.new()
	recovered.override_path = profile
	add_child(recovered)
	var armory := preload("res://ui/weapon_armory/weapon_armory.tscn").instantiate() as WeaponArmory
	add_child(armory)
	armory.setup(recovered)
	var initial_notice := armory._notice.text

	var tmp_dir := ProjectSettings.globalize_path(profile + ".tmp")
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	(armory._cards["rifle"].unlock_button as Button).pressed.emit()
	_check("recovered-backup store surfaces write-failure reason instead of overwriting notice",
		recovered.load_status == "recovered_backup"
		and initial_notice.contains("备份")
		and not recovered.is_weapon_unlocked("rifle")
		and recovered.will_shards == 100
		and not recovered.last_error.is_empty()
		and armory._notice.text == recovered.last_error)

	armory.close()
	recovered.queue_free()
	await _frames(2)
	DirAccess.remove_absolute(tmp_dir)
	for suffix in ["", ".bak"]:
		var path := ProjectSettings.globalize_path(profile + suffix)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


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


func _frames(count: int = 2) -> void:
	for _i in count:
		await get_tree().process_frame


func _physics_frames(count: int = 2) -> void:
	for _i in count:
		await get_tree().physics_frame


func _check(label: String, ok: bool) -> bool:
	_checks += 1
	if ok:
		print("PASS %s" % label)
	else:
		_failures += 1
		printerr("FAIL %s" % label)
	return ok
