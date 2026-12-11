extends Node
## M3-1 acceptance suite:
## 1) WeaponHammerCatalog 5 weapons x 6 mods (30 IDs), 5 exclusive pairs, pick_offers filtering.
## 2) WeaponCatalog Lv1-5 strict orthogonality (zero pollution) + Weapon strategy hook API.
## 3) RunDirector 2-floor band Hammer guarantee, 2-hammer hard cap (door + shop removal),
##    snapshot validation/restore, and reset_run() zeroing.
## 4) End-to-end HAMMER door room clear -> HammerPicker -> Weapon.has_hammer() + BuildInspector,
##    Shop slot 1 (220 mind dust) Hammer purchase, and 2/2 fallback (+100 mind dust).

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

	_test_catalog_and_mutual_exclusion()
	_test_weapon_catalog_orthogonality_and_hooks()
	_test_run_director_band_guarantees_and_cap()
	_test_snapshot_persistence_and_schema()
	await _test_e2e_door_shop_picker_and_inspector()
	await _test_shop_second_hammer_refreshes_hammer_exit_door()

	RunDirector.reset_run()
	OS.delay_msec(200)
	print("M3 HAMMER CORE: %s (%d checks, %d failures)" % ["ALL PASSED" if failures == 0 else "FAIL", checks, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _test_catalog_and_mutual_exclusion() -> void:
	var all_specs := WeaponHammerCatalog.all()
	check("Catalog registers exactly 30 Cognitive Reforge Hammers", all_specs.size() == 30)

	var expected_by_weapon := {
		"obsidian_pistol": [
			"pistol_finale_six", "pistol_wild_fan", "pistol_rail_hammer",
			"pistol_deflect_reload", "pistol_ricochet_trick", "pistol_exec_refund",
		],
		"rifle": [
			"rifle_resonant_burst", "rifle_sniper_core", "rifle_zero_suppression",
			"rifle_dash_recharge", "rifle_crystal_grenade", "rifle_shatter_overpen",
		],
		"shotgun": [
			"shotgun_rail_slug", "shotgun_wide_fan", "shotgun_double_barrel",
			"shotgun_recoil_leap", "shotgun_blade_synergy", "shotgun_delayed_detonate",
		],
		"gatling": [
			"gatling_maglev_spin", "gatling_critical_melt", "gatling_vent_blast",
			"gatling_casing_mines", "gatling_twin_ap", "gatling_vamp_cool",
		],
		"laser": [
			"laser_tri_prism", "laser_pulse_cannon", "laser_heat_lock",
			"laser_scorch_trail", "laser_mirror_bounce", "laser_critical_implode",
		],
	}
	var all_ids_match := true
	var metadata_ok := true
	for wid in WeaponCatalog.IDS:
		var specs := WeaponHammerCatalog.for_weapon(wid)
		var got_ids: Array[String] = []
		for s in specs:
			got_ids.append(s.id)
			if s.display_name.is_empty() or s.description.is_empty() or s.badge.is_empty() or s.slot_code.is_empty():
				metadata_ok = false
		if got_ids != expected_by_weapon[wid]:
			all_ids_match = false
	check("All 5 weapons expose exact 6 expected hammer IDs each", all_ids_match)
	check("All 30 hammers have Chinese display_name, badge, slot_code, and description", metadata_ok)

	var pairs := WeaponHammerCatalog.exclusive_pairs()
	check("Catalog defines exactly 5 mutually exclusive pairs (1 per weapon)", pairs.size() == 5)
	var expected_pairs := [
		["pistol_wild_fan", "pistol_rail_hammer"],
		["rifle_resonant_burst", "rifle_sniper_core"],
		["shotgun_rail_slug", "shotgun_wide_fan"],
		["gatling_critical_melt", "gatling_vent_blast"],
		["laser_tri_prism", "laser_pulse_cannon"],
	]
	var pairs_ok := true
	for p in expected_pairs:
		if not WeaponHammerCatalog.are_mutually_exclusive(p[0], p[1]) \
				or not WeaponHammerCatalog.are_mutually_exclusive(p[1], p[0]):
			pairs_ok = false
	check("All 5 exclusive pairs are symmetric in are_mutually_exclusive()", pairs_ok)
	check("Non-exclusive pair returns false", not WeaponHammerCatalog.are_mutually_exclusive("pistol_finale_six", "pistol_wild_fan"))

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261207
	var pick_ok := true
	for wid in WeaponCatalog.IDS:
		var weapon_specs := WeaponHammerCatalog.for_weapon(wid)
		for _trial in 25:
			var first_offers := WeaponHammerCatalog.pick_offers(rng, wid, [], 3)
			if first_offers.size() != 3:
				pick_ok = false
			var seen := {}
			for o in first_offers:
				if o.weapon_id != wid or seen.has(o.id):
					pick_ok = false
				seen[o.id] = true
			# Equip an exclusive mod and verify neither it nor its partner appears.
			var excl_mod := ""
			for s in weapon_specs:
				if not s.exclusive_with.is_empty():
					excl_mod = s.id
					break
			var partner := WeaponHammerCatalog.exclusive_partner(excl_mod)
			var second_offers := WeaponHammerCatalog.pick_offers(rng, wid, [excl_mod], 3)
			if second_offers.size() != 3:
				pick_ok = false
			for o in second_offers:
				if o.weapon_id != wid or o.id == excl_mod or o.id == partner:
					pick_ok = false
			# At 2 equipped hammers, pick_offers returns empty.
			var cap_offers := WeaponHammerCatalog.pick_offers(rng, wid, [excl_mod, second_offers[0].id], 3)
			if not cap_offers.is_empty():
				pick_ok = false
	check("pick_offers strictly filters equipped, mutually exclusive, cross-weapon, and cap>=2", pick_ok)


func _test_weapon_catalog_orthogonality_and_hooks() -> void:
	var before_mults := {}
	for wid in WeaponCatalog.IDS:
		var lvl_table := []
		for lv in range(WeaponCatalog.MIN_LEVEL, WeaponCatalog.MAX_LEVEL + 1):
			lvl_table.append(WeaponCatalog.level_multipliers(wid, lv))
		before_mults[wid] = lvl_table

	var weapon := Weapon.new()
	weapon.data = preload("res://weapons/obsidian_pistol/obsidian_pistol.tres").duplicate()
	var changed_events: Array[Array] = []
	weapon.hammers_changed.connect(func(ids: Array[String]) -> void:
		changed_events.append(ids.duplicate()))
	# Feed mixed invalid, cross-weapon, mutually-exclusive, and valid IDs.
	weapon.set_active_hammers([
		"pistol_wild_fan",
		"pistol_rail_hammer", # mutually exclusive with wild_fan -> rejected
		"rifle_sniper_core",  # cross-weapon -> rejected
		"fake_hammer_id",     # invalid -> rejected
		"pistol_finale_six",  # valid 2nd hammer
		"pistol_exec_refund", # exceeds cap 2 -> rejected
	])
	check("Weapon.set_active_hammers sanitizes conflicts, cross-weapon, and cap=2",
		weapon.get_active_hammers() == ["pistol_wild_fan", "pistol_finale_six"]
		and weapon.has_hammer("pistol_wild_fan")
		and weapon.has_hammer("pistol_finale_six")
		and not weapon.has_hammer("pistol_rail_hammer")
		and changed_events.size() == 1)

	var hook_log: Array[StringName] = []
	weapon.hammer_hook = func(ev: StringName, ctx: Dictionary) -> void:
		hook_log.append(ev)
		ctx["hook_seen"] = true
	var test_ctx := {"weapon": weapon}
	weapon._hammer(&"fire_before", test_ctx)
	check("Weapon._hammer strategy hook dispatches cleanly when hammers are active",
		hook_log == [&"fire_before"] and bool(test_ctx.get("hook_seen", false)))

	var after_ok := true
	for wid in WeaponCatalog.IDS:
		for lv in range(WeaponCatalog.MIN_LEVEL, WeaponCatalog.MAX_LEVEL + 1):
			if WeaponCatalog.level_multipliers(wid, lv) != before_mults[wid][lv - 1]:
				after_ok = false
	check("WeaponCatalog Lv1-5 progression table remains strictly untouched", after_ok)
	weapon.free()


func _test_run_director_band_guarantees_and_cap() -> void:
	var band1_ok := true
	var band2_ok := true
	var cap_removes_doors := true
	var cap_removes_shop := true

	for s in 60:
		RunDirector.randomize_realm_order = true
		RunDirector.begin_run(90000 + s * 41, false)
		RunDirector.prepare_departure()

		# Simulate Floors 0-1 (Band 1) with 0 hammers -> must see >=1 HAMMER door.
		var saw_band1_hammer := false
		for f in [0, 1]:
			for step in [RunDirector.ROOM_COMBAT_1, RunDirector.ROOM_COMBAT_2, RunDirector.ROOM_BRANCH]:
				var doors := RunDirector.exit_doors_for_current_room()
				for d in doors:
					if int(d.get("reward_type", -1)) == int(DoorRewardMarker.Reward.HAMMER):
						saw_band1_hammer = true
				RunDirector.advance_room(doors[0])
			if RunDirector.has_rest_room():
				RunDirector.advance_room()
				RunDirector.advance_room()
			else:
				RunDirector.advance_room()
			var rlm := RunDirector.current_realm()
			RunDirector.defeat_realm(rlm)
			RunDirector.shards.append(rlm)
			RunDirector.advance_room()
		if not saw_band1_hammer:
			band1_ok = false

		# Grant 1st hammer entering Band 2 (Floors 2-3) -> must see >=1 HAMMER door for 2nd hammer.
		RunDirector.add_active_hammer("pistol_finale_six", "obsidian_pistol")
		var saw_band2_hammer := false
		for f in [2, 3]:
			for step in [RunDirector.ROOM_COMBAT_1, RunDirector.ROOM_COMBAT_2, RunDirector.ROOM_BRANCH]:
				var doors := RunDirector.exit_doors_for_current_room()
				for d in doors:
					if int(d.get("reward_type", -1)) == int(DoorRewardMarker.Reward.HAMMER):
						saw_band2_hammer = true
				RunDirector.advance_room(doors[0])
			if RunDirector.has_rest_room():
				RunDirector.advance_room()
				RunDirector.advance_room()
			else:
				RunDirector.advance_room()
			var rlm := RunDirector.current_realm()
			RunDirector.defeat_realm(rlm)
			RunDirector.shards.append(rlm)
			if f == 2:
				RunDirector.advance_room()
		if not saw_band2_hammer:
			band2_ok = false

		# At 2 hammers, HAMMER must be completely absent from all doors and shop slot 1.
		RunDirector.add_active_hammer("pistol_wild_fan", "obsidian_pistol")
		if RunDirector.can_offer_hammer_in_shop():
			cap_removes_shop = false
		var shelf := ShopPedestal.build_shop_offers(90000 + s * 41, 2, s % 4, 2, null, {
			"pride_pool_available": true,
			"allow_hammer": RunDirector.can_offer_hammer_in_shop(),
		})
		if int(shelf[0].get("item_kind", -1)) == ShopPedestal.ItemKind.HAMMER:
			cap_removes_shop = false
		for f in 4:
			for r in [RunDirector.ROOM_COMBAT_1, RunDirector.ROOM_COMBAT_2, RunDirector.ROOM_BRANCH]:
				var capped_doors := RunDirector.generate_exit_doors(f, r, false, false, 1, null, RunDirector.ROOM_TYPE_COMBAT, 2, false)
				for d in capped_doors:
					if int(d.get("reward_type", -1)) == int(DoorRewardMarker.Reward.HAMMER):
						cap_removes_doors = false

	check("Floors 1-2 (Band 1) guarantee >= 1 HAMMER door across 60 seeds", band1_ok)
	check("Floors 3-4 (Band 2) guarantee >= 1 HAMMER door for 2nd hammer across 60 seeds", band2_ok)
	check("Reaching 2 hammers immediately removes HAMMER from all exit door pools", cap_removes_doors)
	check("Reaching 2 hammers immediately removes HAMMER from Shop slot 1", cap_removes_shop)


func _test_snapshot_persistence_and_schema() -> void:
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(44556, false)
	RunDirector.order.assign([0, 1, 2, 3])
	RunDirector.prepare_departure()
	RunDirector.add_active_hammer("pistol_finale_six", "obsidian_pistol")
	RunDirector.add_active_hammer("pistol_wild_fan", "obsidian_pistol")
	RunDirector.floor_hammer_offered = true
	RunDirector.hammers_offered_floor_band = {"band_1_2": true, "band_3_4": false}

	var snap := RunDirector.snapshot()
	check("Snapshot passes MetaProgression._valid_active_run with active_hammers",
		MetaProgression._valid_active_run(snap, {}))

	# Schema rejects malformed / conflicting / cross-weapon / over-cap snapshots.
	var bad_conflict := snap.duplicate(true)
	bad_conflict["active_hammers"] = ["pistol_wild_fan", "pistol_rail_hammer"]
	var bad_cross := snap.duplicate(true)
	bad_cross["active_hammers"] = ["pistol_finale_six", "rifle_sniper_core"]
	var bad_cap := snap.duplicate(true)
	bad_cap["active_hammers"] = ["pistol_finale_six", "pistol_wild_fan", "pistol_exec_refund"]
	check("Schema rejects mutually exclusive, cross-weapon, and >2 active_hammers",
		not MetaProgression._valid_active_run(bad_conflict, {})
		and not MetaProgression._valid_active_run(bad_cross, {})
		and not MetaProgression._valid_active_run(bad_cap, {}))

	RunDirector.reset_run()
	check("reset_run() zeroes active_hammers and floor band trackers",
		RunDirector.active_hammers.is_empty()
		and not RunDirector.floor_hammer_offered
		and not bool(RunDirector.hammers_offered_floor_band.get("band_1_2", true))
		and not bool(RunDirector.hammers_offered_floor_band.get("band_3_4", true)))

	var restored_ok := RunDirector.restore_snapshot(snap)
	check("restore_snapshot() restores active_hammers and band tracking intact",
		restored_ok
		and RunDirector.active_hammers == ["pistol_finale_six", "pistol_wild_fan"]
		and RunDirector.floor_hammer_offered
		and bool(RunDirector.hammers_offered_floor_band.get("band_1_2", false)))


func _test_e2e_door_shop_picker_and_inspector() -> void:
	# 1) HAMMER door room clear -> HammerPicker opens -> pick 1st hammer -> syncs to Weapon & BuildInspector.
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(77889, false)
	RunDirector.order.assign([0, 1, 2, 3])
	RunDirector.prepare_departure()
	RunDirector.current_room_reward = int(DoorRewardMarker.Reward.HAMMER)
	RunDirector._reward_bound_floor = 0
	RunDirector._reward_bound_room = 0
	RunDirector.entry_reward_claimed = true
	RunDirector.install_stage(preload("res://maps/realms/sloth_1.tscn"))
	await frames(5)

	var stage := RunDirector.current_stage as RealmStage
	stage.player.set_physics_process(false)
	var guard := 0
	while (stage.living_enemies() > 0 or stage.has_pending_waves()) and guard < 12:
		for e in stage.enemies.duplicate():
			if is_instance_valid(e):
				e.set_physics_process(false)
				if not e.health.is_dead():
					e.health.apply_damage(100000.0, Hitbox.BodyPart.BODY, stage.player, {"true_damage": true})
		await frames(4)
		guard += 1
	await frames(4)
	check("HAMMER room clear spawns talent orb with HAMMER reward",
		stage.orb_pending() and stage.room_reward == int(DoorRewardMarker.Reward.HAMMER))

	stage.claim_talent()
	await frames(3)
	check("Claiming HAMMER orb opens paused 3-pick-1 HammerPicker",
		is_instance_valid(stage.hammer_selection)
		and stage.hammer_selection is HammerPicker
		and get_tree().paused
		and (stage.hammer_selection as HammerPicker).offers_snapshot().size() == 3)

	var first_offers := (stage.hammer_selection as HammerPicker).offers_snapshot()
	var first_id := first_offers[0].id
	(stage.hammer_selection as HammerPicker).choose_index(0)
	await frames(3)
	check("Selecting 1st hammer applies to Weapon.has_hammer(), RunDirector, and unlocks exit doors",
		stage.player.weapon.has_hammer(first_id)
		and RunDirector.active_hammers == [first_id]
		and stage.exit_ready
		and not get_tree().paused)

	# Verify Tab BuildInspector reflects the equipped hammer.
	var insp_snap := stage.hud.inspector.snapshot()
	check("BuildInspector snapshot exposes equipped weapon and active_hammers",
		insp_snap.get("active_hammers", []) == [first_id]
		and str(insp_snap.get("weapon_id", "")) == WeaponCatalog.DEFAULT_WEAPON_ID)

	# 2) Shop room Slot 1 Hammer (220 mind dust) -> purchase opens HammerPicker -> equips 2nd hammer.
	RunDirector.add_mind_dust(300)
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_SHOP
	RunDirector.room_index = RunDirector.ROOM_BRANCH
	RunDirector.install_stage(preload("res://maps/realms/sloth_rest.tscn"))
	await frames(4)
	var shop_stage := RunDirector.current_stage as RealmStage
	shop_stage.player.set_physics_process(false)
	# Force slot 1 to HAMMER deterministically via override for E2E purchase test.
	shop_stage.shop_offer_options = {
		"override_offers": [
			ShopPedestal.ItemKind.HAMMER,
			ShopPedestal.ItemKind.VITALITY,
			ShopPedestal.ItemKind.HEAL,
		],
	}
	shop_stage._build_shop_pedestals()
	await frames(2)
	check("Shop room inherits 1st hammer onto player Weapon after stage handoff",
		shop_stage.player.weapon.has_hammer(first_id))
	check("Shop slot 1 HAMMER pedestal priced at 220 Mind Dust",
		shop_stage.shop_pedestals.size() == 3
		and shop_stage.shop_pedestals[0].item_kind == ShopPedestal.ItemKind.HAMMER
		and shop_stage.shop_pedestals[0].price == 220)

	var dust_before := RunDirector.mind_dust
	var bought := shop_stage.purchase_shop_pedestal(0)
	await frames(3)
	check("Buying Shop slot 1 HAMMER deducts 220 dust and opens HammerPicker",
		bought
		and RunDirector.mind_dust == dust_before - 220
		and is_instance_valid(shop_stage.hammer_selection)
		and shop_stage.hammer_selection is HammerPicker)

	var second_offers := (shop_stage.hammer_selection as HammerPicker).offers_snapshot()
	var excl_partner := WeaponHammerCatalog.exclusive_partner(first_id)
	var second_filtered_ok := second_offers.size() == 3 and second_offers.all(func(s: WeaponHammerCatalog.HammerSpec) -> bool:
		return s.id != first_id and (excl_partner.is_empty() or s.id != excl_partner))
	check("2nd HammerPicker excludes already-equipped hammer and any mutually exclusive partner", second_filtered_ok)

	var second_id := second_offers[0].id
	(shop_stage.hammer_selection as HammerPicker).choose_index(0)
	await frames(3)
	check("Selecting 2nd hammer syncs both hammers to Weapon, RunDirector, and BuildInspector",
		shop_stage.player.weapon.has_hammer(first_id)
		and shop_stage.player.weapon.has_hammer(second_id)
		and RunDirector.active_hammers == [first_id, second_id]
		and not RunDirector.can_offer_hammer_in_shop()
		and shop_stage.hud.inspector.snapshot().get("active_hammers", []) == [first_id, second_id])

	# 3) Fallback test when already at 2/2 hammers -> +100 Mind Dust, NO empty modal opened.
	var dust_before_fb := RunDirector.mind_dust
	RunDirector._handle_hammer_reward(shop_stage, int(DoorRewardMarker.Reward.HAMMER))
	await frames(2)
	check("Triggering hammer reward at 2/2 grants +100 Mind Dust fallback without opening empty modal",
		RunDirector.mind_dust == dust_before_fb + WeaponHammerCatalog.FALLBACK_DUST_AMOUNT
		and not is_instance_valid(shop_stage.hammer_selection)
		and not get_tree().paused)

	# 4) Weapon swap cleans mismatched hammers and re-syncs cleanly.
	shop_stage.player.equip_weapon("rifle", 1)
	check("Equipping a different weapon clears mismatched previous-weapon hammers",
		shop_stage.player.weapon.get_active_hammers().is_empty())
	shop_stage.player.set_active_hammers(["rifle_sniper_core"])
	check("Installing rifle hammer syncs to Weapon.has_hammer()",
		shop_stage.player.weapon.has_hammer("rifle_sniper_core"))

	if is_instance_valid(RunDirector.current_stage):
		RunDirector.current_stage.free()
		RunDirector.current_stage = null
		get_tree().current_scene = null


func _test_shop_second_hammer_refreshes_hammer_exit_door() -> void:
	# Exact regression for shop 2/2 hammer purchase when exit doors are already
	# unlocked (exit_ready == true) and include a HAMMER exit door.
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(88421, false)
	RunDirector.order.assign([0, 1, 2, 3])
	RunDirector.prepare_departure()
	RunDirector.entry_reward_claimed = true
	MetaProgression.equipped_weapon = "rifle"
	RunDirector.run_weapon_id = "rifle"
	RunDirector.active_hammers.assign(["rifle_dash_recharge"])
	RunDirector.add_mind_dust(300)
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_SHOP
	RunDirector.room_index = RunDirector.ROOM_BRANCH
	RunDirector.install_stage(preload("res://maps/realms/sloth_rest.tscn"))
	await frames(4)

	var shop_stage := RunDirector.current_stage as RealmStage
	shop_stage.player.set_physics_process(false)
	shop_stage.shop_offer_options = {
		"override_offers": [
			ShopPedestal.ItemKind.HAMMER,
			ShopPedestal.ItemKind.VITALITY,
			ShopPedestal.ItemKind.HEAL,
		],
	}
	shop_stage._build_shop_pedestals()
	await frames(2)

	# Bind current shop exit doors to explicitly contain a HAMMER door while exit_ready == true.
	var seeded_doors: Array[Dictionary] = [
		{
			"room_type": RunDirector.ROOM_TYPE_COMBAT,
			"reward_type": int(DoorRewardMarker.Reward.HAMMER),
			"is_miniboss": false,
		},
		{
			"room_type": RunDirector.ROOM_TYPE_COMBAT,
			"reward_type": int(DoorRewardMarker.Reward.VITALITY),
			"is_miniboss": false,
		},
	]
	RunDirector.pending_doors.assign(seeded_doors)
	RunDirector._doors_bound_floor = RunDirector.floor_index
	RunDirector._doors_bound_room = RunDirector.room_index
	RunDirector._doors_bound_has_rest = RunDirector.has_rest_room()
	RunDirector._doors_bound_room_type = RunDirector.current_room_type
	shop_stage.configure_exit_doors(RunDirector.exit_doors_for_current_room())
	await frames(2)

	var had_hammer_before := shop_stage.exit_door_options.any(func(d: Dictionary) -> bool:
		return int(d.get("reward_type", -1)) == int(DoorRewardMarker.Reward.HAMMER))
	check("Shop regression precondition: 1/2 rifle hammer, exit_ready == true, HAMMER exit door present",
		shop_stage.exit_ready
		and not shop_stage.transitioning
		and had_hammer_before
		and RunDirector.active_hammers == ["rifle_dash_recharge"]
		and shop_stage.player.equipped_weapon_id == "rifle")

	var unlock_count := [0]
	shop_stage.exit_doors_unlocked.connect(func(_s: RealmStage, _doors: Array[Dictionary]) -> void:
		unlock_count[0] += 1)
	var changed_count := [0]
	var on_changed := func() -> void:
		changed_count[0] += 1
	RunDirector.changed.connect(on_changed)

	var bought := shop_stage.purchase_shop_pedestal(0)
	await frames(3)
	check("Buying 2nd hammer in shop with HAMMER exit door opens HammerPicker",
		bought and is_instance_valid(shop_stage.hammer_selection) and shop_stage.hammer_selection is HammerPicker)

	changed_count[0] = 0
	var offers := (shop_stage.hammer_selection as HammerPicker).offers_snapshot()
	var second_id := offers[0].id
	(shop_stage.hammer_selection as HammerPicker).choose_index(0)
	await frames(4)
	if RunDirector.changed.is_connected(on_changed):
		RunDirector.changed.disconnect(on_changed)

	var pending_has_hammer := RunDirector.pending_doors.any(func(d: Dictionary) -> bool:
		return int(d.get("reward_type", -1)) == int(DoorRewardMarker.Reward.HAMMER))
	var stage_opts_has_hammer := shop_stage.exit_door_options.any(func(d: Dictionary) -> bool:
		return int(d.get("reward_type", -1)) == int(DoorRewardMarker.Reward.HAMMER))
	var stage_entries_has_hammer := shop_stage.exit_door_entries.any(func(e: Dictionary) -> bool:
		var data: Dictionary = e.get("data", {})
		return int(data.get("reward_type", -1)) == int(DoorRewardMarker.Reward.HAMMER))

	check("Picking 2nd hammer in shop completes _hammer_selected (RunDirector.changed emitted) and syncs player/RunDirector",
		changed_count[0] >= 1
		and RunDirector.active_hammers.size() == RunDirector.MAX_HAMMERS_PER_RUN
		and RunDirector.active_hammers.has("rifle_dash_recharge")
		and RunDirector.active_hammers.has(second_id)
		and shop_stage.player.weapon.has_hammer(second_id)
		and not get_tree().paused)
	check("Refreshed shop exit doors replace HAMMER door cleanly and stay unlocked",
		not pending_has_hammer
		and not stage_opts_has_hammer
		and not stage_entries_has_hammer
		and shop_stage.exit_ready
		and not shop_stage.transitioning
		and shop_stage.exit_door_entries.size() >= 1)
	check("configure_exit_doors refreshes gate exactly once without duplicate _unlock_gate()",
		unlock_count[0] == 1)

	# Verify refreshed exit door remains usable (does not leave gate broken/locked).
	var first_entry: Dictionary = shop_stage.exit_door_entries[0]
	check("Refreshed shop exit door entry is unlocked and selectable",
		not bool(first_entry.get("locked", true))
		and not bool(first_entry.get("selected", true))
		and is_instance_valid(first_entry.get("node")))

	if is_instance_valid(RunDirector.current_stage):
		RunDirector.current_stage.free()
		RunDirector.current_stage = null
		get_tree().current_scene = null
