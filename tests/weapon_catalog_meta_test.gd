extends Node

var checks := 0
var failures := 0
var files: Array[String] = []
var stores: Array[MetaProgressionStore] = []
var base_profile := ""
var helper_store: MetaProgressionStore


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(90, true).timeout.connect(func(): get_tree().quit(2))
	base_profile = "user://meta_weapon_catalog_test_%d" % OS.get_process_id()
	helper_store = _make_store(base_profile + "_helper.json")

	_test_weapon_catalog()
	_test_weapon_data_compat()
	_test_store_defaults_and_transactions()
	_test_has_profile_weapon_only()
	_test_legacy_v1_compat()
	_test_tamper_protection_and_backup_recovery()
	_test_disk_failure_rollback()

	for s in stores:
		if is_instance_valid(s):
			s.queue_free()
	await _frames(4)
	for path in files:
		for suffix in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	OS.delay_msec(150)
	if failures == 0:
		print("ALL PASSED (%d checks)" % checks)
	else:
		print("FAIL (%d/%d failed)" % [failures, checks])
	get_tree().quit(1 if failures else 0)


func _test_weapon_catalog() -> void:
	var expected_ids: Array[String] = ["obsidian_pistol", "rifle", "shotgun", "gatling", "laser"]
	_check("catalog exposes exact 5 weapon IDs", WeaponCatalog.IDS == expected_ids)
	var specs := WeaponCatalog.all()
	_check("catalog all() returns 5 specs", specs.size() == 5)
	var order_ok := true
	for i in expected_ids.size():
		if specs[i].id != expected_ids[i]:
			order_ok = false
	_check("catalog all() preserves IDS order", order_ok)
	specs.clear()
	_check("catalog all() returns a shallow copy", WeaponCatalog.all().size() == 5)

	var expected_names := {
		"obsidian_pistol": "黑晶手枪",
		"rifle": "晶振步枪",
		"shotgun": "碎晶霰弹枪",
		"gatling": "黑曜加特林",
		"laser": "棱镜光束枪",
	}
	var all_specs_valid := true
	for id in expected_ids:
		var spec := WeaponCatalog.get_spec(id)
		if spec == null:
			all_specs_valid = false
			continue
		if not WeaponCatalog.is_valid(id):
			all_specs_valid = false
		if spec.display_name != expected_names[id] or spec.summary.is_empty() or spec.data_path.is_empty():
			all_specs_valid = false
		if id == WeaponCatalog.DEFAULT_WEAPON_ID:
			if not spec.default_unlocked or spec.unlock_will_cost != 0 or WeaponCatalog.unlock_cost(id) != 0:
				all_specs_valid = false
		else:
			if spec.default_unlocked or spec.unlock_will_cost <= 0 or WeaponCatalog.unlock_cost(id) != spec.unlock_will_cost:
				all_specs_valid = false
		if spec.upgrade_anchor_costs != [1, 2, 3, 4]:
			all_specs_valid = false
		for lvl in range(1, 5):
			if spec.anchor_cost_for_next_level(lvl) != lvl or WeaponCatalog.upgrade_anchor_cost(id, lvl) != lvl:
				all_specs_valid = false
		if spec.anchor_cost_for_next_level(5) != -1 or WeaponCatalog.upgrade_anchor_cost(id, 5) != -1:
			all_specs_valid = false
		if spec.levels.size() != WeaponCatalog.MAX_LEVEL:
			all_specs_valid = false
		var prev_damage := 0.0
		for lvl in range(WeaponCatalog.MIN_LEVEL, WeaponCatalog.MAX_LEVEL + 1):
			var lspec := WeaponCatalog.level_spec(id, lvl)
			var mults := WeaponCatalog.level_multipliers(id, lvl)
			if lspec == null or mults.is_empty():
				all_specs_valid = false
				continue
			if lspec.level != lvl or lspec.special_stat_key.is_empty() or lspec.affix.is_empty():
				all_specs_valid = false
			if lvl == 1:
				if not (is_equal_approx(lspec.damage_mul, 1.0) and is_equal_approx(lspec.fire_rate_mul, 1.0) and is_equal_approx(lspec.magazine_mul, 1.0) and is_equal_approx(lspec.special_stat_value, 1.0)):
					all_specs_valid = false
			elif lspec.damage_mul <= prev_damage:
				all_specs_valid = false
			prev_damage = lspec.damage_mul
			if not is_equal_approx(float(mults.get("damage_mul", 0.0)), lspec.damage_mul):
				all_specs_valid = false
			if not is_equal_approx(float(mults.get("fire_rate_mul", 0.0)), lspec.fire_rate_mul):
				all_specs_valid = false
			if not is_equal_approx(float(mults.get("magazine_mul", 0.0)), lspec.magazine_mul):
				all_specs_valid = false
			if str(mults.get("special_stat_key", "")) != lspec.special_stat_key:
				all_specs_valid = false
			if not is_equal_approx(float(mults.get("special_stat_value", 0.0)), lspec.special_stat_value):
				all_specs_valid = false
			if str(mults.get("affix", "")) != lspec.affix:
				all_specs_valid = false
	_check("all 5 weapon specs satisfy names, costs, [1,2,3,4] anchor curve, and Lv.1..5 monotonic multipliers", all_specs_valid)

	_check("invalid ID guards return safe sentinels",
		not WeaponCatalog.is_valid("railgun")
		and WeaponCatalog.get_spec("railgun") == null
		and WeaponCatalog.unlock_cost("railgun") == -1
		and WeaponCatalog.upgrade_anchor_cost("railgun", 1) == -1
		and WeaponCatalog.level_spec("railgun", 1) == null
		and WeaponCatalog.level_multipliers("railgun", 1).is_empty())
	_check("out-of-range level guards return safe sentinels",
		WeaponCatalog.upgrade_anchor_cost("obsidian_pistol", 0) == -1
		and WeaponCatalog.upgrade_anchor_cost("obsidian_pistol", 5) == -1
		and WeaponCatalog.level_spec("obsidian_pistol", 0) == null
		and WeaponCatalog.level_spec("obsidian_pistol", 6) == null
		and WeaponCatalog.level_multipliers("obsidian_pistol", 0).is_empty()
		and WeaponCatalog.level_multipliers("obsidian_pistol", 6).is_empty())

	var original_cost := WeaponCatalog.unlock_cost("rifle")
	var original_anchor := WeaponCatalog.upgrade_anchor_cost("rifle", 1)
	var original_dmg := WeaponCatalog.level_spec("rifle", 2).damage_mul
	var all_copy := WeaponCatalog.all()
	all_copy[1].unlock_will_cost = -1
	all_copy[1].upgrade_anchor_costs[0] = 0
	all_copy[1].levels[1].damage_mul = 999.0
	var spec_copy := WeaponCatalog.get_spec("rifle")
	spec_copy.unlock_will_cost = -5
	spec_copy.upgrade_anchor_costs[0] = 0
	var lvl_copy := WeaponCatalog.level_spec("rifle", 2)
	lvl_copy.damage_mul = 888.0
	var zero_store := _make_store(base_profile + "_immutable_guard.json")
	_check("mutating returned catalog specs cannot poison global costs or zero-balance unlocks",
		WeaponCatalog.unlock_cost("rifle") == original_cost
		and WeaponCatalog.upgrade_anchor_cost("rifle", 1) == original_anchor
		and is_equal_approx(WeaponCatalog.level_spec("rifle", 2).damage_mul, original_dmg)
		and not zero_store.unlock_weapon("rifle")
		and zero_store.will_shards == 0
		and not zero_store.is_weapon_unlocked("rifle"))


func _test_weapon_data_compat() -> void:
	var pistol := load("res://weapons/obsidian_pistol/obsidian_pistol.tres") as WeaponData
	_check("existing obsidian_pistol.tres loads with backward-compatible defaults and original stats",
		pistol != null
		and pistol.weapon_id == "obsidian_pistol"
		and pistol.display_name == "黑晶手枪"
		and pistol.secondary_mode == WeaponData.SecondaryMode.ADS
		and not pistol.is_beam
		and is_equal_approx(pistol.damage, 35.0)
		and pistol.magazine_size == 8
		and is_equal_approx(pistol.fan_fire_interval, 0.08)
		and is_equal_approx(pistol.fan_spread_per_shot, 1.8)
		and is_equal_approx(pistol.fan_max_spread, 10.0)
		and is_equal_approx(pistol.fan_damage_scale, 0.85)
		and is_equal_approx(pistol.fan_camera_kick, 1.6)
		and is_equal_approx(pistol.spin_up_time, 0.0)
		and is_equal_approx(pistol.spin_move_scale, 1.0)
		and is_equal_approx(pistol.beam_max_damage_scale, 1.0)
		and is_equal_approx(pistol.beam_tick_interval, 0.1))

	var custom := WeaponData.new()
	custom.weapon_id = "laser"
	custom.secondary_mode = WeaponData.SecondaryMode.NONE
	custom.is_beam = true
	custom.beam_dps = 95.0
	custom.beam_heat_rate = 0.25
	custom.beam_cool_rate = 0.4
	custom.beam_max_damage_scale = 1.6
	custom.beam_ramp_time = 2.0
	custom.beam_tick_interval = 0.05
	custom.spin_up_time = 0.6
	custom.spin_down_time = 0.3
	custom.spin_move_scale = 0.7
	custom.overheat_per_shot = 0.04
	custom.overheat_cool_rate = 0.2
	custom.overheat_cooldown_time = 1.5
	var fan_mode_distinct := WeaponData.SecondaryMode.ADS != WeaponData.SecondaryMode.FAN_HAMMER and WeaponData.SecondaryMode.FAN_HAMMER != WeaponData.SecondaryMode.NONE
	_check("new WeaponData secondary/fan/spin-up/beam fields are assignable",
		fan_mode_distinct
		and custom.weapon_id == "laser"
		and custom.secondary_mode == WeaponData.SecondaryMode.NONE
		and custom.is_beam
		and is_equal_approx(custom.beam_dps, 95.0)
		and is_equal_approx(custom.beam_heat_rate, 0.25)
		and is_equal_approx(custom.beam_cool_rate, 0.4)
		and is_equal_approx(custom.beam_max_damage_scale, 1.6)
		and is_equal_approx(custom.beam_ramp_time, 2.0)
		and is_equal_approx(custom.beam_tick_interval, 0.05)
		and is_equal_approx(custom.spin_up_time, 0.6)
		and is_equal_approx(custom.spin_down_time, 0.3)
		and is_equal_approx(custom.spin_move_scale, 0.7)
		and is_equal_approx(custom.overheat_per_shot, 0.04)
		and is_equal_approx(custom.overheat_cool_rate, 0.2)
		and is_equal_approx(custom.overheat_cooldown_time, 1.5))


func _test_store_defaults_and_transactions() -> void:
	var path := base_profile + "_main.json"
	var store := _make_store(path)
	_check("fresh store defaults to obsidian_pistol Lv.1 equipped and has_profile() == false",
		store.load_status == "new"
		and store.unlocked_weapons == ["obsidian_pistol"]
		and store.equipped_weapon == "obsidian_pistol"
		and store.is_weapon_unlocked("obsidian_pistol")
		and store.get_weapon_level("obsidian_pistol") == 1
		and not store.is_weapon_unlocked("rifle")
		and store.get_weapon_level("rifle") == 0
		and store.get_weapon_level("unknown") == 0
		and not store.has_profile())

	# Unlock fails when shards are insufficient.
	var rifle_cost := WeaponCatalog.unlock_cost("rifle")
	_check("unlock fails without enough will_shards and makes no mutation",
		not store.unlock_weapon_blocker("rifle").is_empty()
		and not store.unlock_weapon("rifle")
		and not store.last_error.is_empty()
		and not store.is_weapon_unlocked("rifle")
		and store.will_shards == 0)

	# Grant funds and test unlock.
	_check("settle_run funds wallet for weapon transactions", store.settle_run("weapon-run-1", rifle_cost + 50, 12))
	var changed_count := [0]
	store.changed.connect(func(): changed_count[0] += 1)
	_check("unlock_weapon deducts exact will_shards, unlocks at Lv.1, sets has_profile",
		store.unlock_weapon("rifle")
		and store.is_weapon_unlocked("rifle")
		and store.get_weapon_level("rifle") == 1
		and store.will_shards == 50
		and store.has_profile()
		and changed_count[0] == 1)
	_check("duplicate unlock and unknown ID fail safely without charging",
		not store.unlock_weapon("rifle")
		and not store.unlock_weapon("obsidian_pistol")
		and not store.unlock_weapon("railgun")
		and store.will_shards == 50
		and store.unlocked_weapons.size() == 2)

	# Upgrade transactions.
	_check("locked weapon and unknown weapon cannot be upgraded",
		not store.upgrade_weapon("shotgun")
		and not store.upgrade_weapon("railgun")
		and store.reality_anchors == 12)
	var upgrade_ok := true
	var expected_anchors := 12
	for target_lvl in range(2, 6):
		var step_cost := target_lvl - 1
		expected_anchors -= step_cost
		if not store.upgrade_weapon("rifle"):
			upgrade_ok = false
		if store.get_weapon_level("rifle") != target_lvl or store.reality_anchors != expected_anchors:
			upgrade_ok = false
	_check("upgrade Lv.1->5 deducts 1+2+3+4=10 anchors cleanly", upgrade_ok and store.get_weapon_level("rifle") == 5 and store.reality_anchors == 2)
	_check("Lv.5 cap rejects further upgrade without spending anchors",
		not store.upgrade_weapon_blocker("rifle").is_empty()
		and not store.upgrade_weapon("rifle")
		and store.get_weapon_level("rifle") == 5
		and store.reality_anchors == 2)

	# Upgrade insufficient anchors on pistol (have 2 anchors: Lv.1->2 costs 1, leaves 1; Lv.2->3 costs 2 -> fail).
	_check("pistol Lv.1->2 succeeds with 1 anchor and Lv.2->3 rejects insufficient anchors",
		store.upgrade_weapon("obsidian_pistol")
		and store.get_weapon_level("obsidian_pistol") == 2
		and store.reality_anchors == 1
		and not store.upgrade_weapon("obsidian_pistol")
		and store.get_weapon_level("obsidian_pistol") == 2
		and store.reality_anchors == 1)

	# Equip transactions.
	_check("equip rejects locked and unknown weapons",
		not store.equip_weapon("shotgun")
		and not store.equip_weapon("railgun")
		and store.equipped_weapon == "obsidian_pistol")
	var pre_equip_emits: int = changed_count[0]
	_check("equip unlocked weapon succeeds and emits changed",
		store.equip_weapon("rifle")
		and store.equipped_weapon == "rifle"
		and changed_count[0] == pre_equip_emits + 1)
	store.last_error = "stale"
	var post_equip_emits: int = changed_count[0]
	_check("re-equipping active weapon is idempotent and clears last_error",
		store.equip_weapon("rifle")
		and store.equipped_weapon == "rifle"
		and store.last_error.is_empty()
		and changed_count[0] == post_equip_emits)

	# Reload from disk in fresh store.
	var reloaded := _make_store(path)
	_check("fresh reload preserves unlocked_weapons, equipped_weapon, weapon_levels, and balances",
		reloaded.load_status == "loaded"
		and reloaded.unlocked_weapons == ["obsidian_pistol", "rifle"]
		and reloaded.equipped_weapon == "rifle"
		and reloaded.get_weapon_level("obsidian_pistol") == 2
		and reloaded.get_weapon_level("rifle") == 5
		and reloaded.get_weapon_level("shotgun") == 0
		and reloaded.will_shards == 50
		and reloaded.reality_anchors == 1)

	# Reset profile restores weapon defaults and backs up previous file to .bak.
	var before_reset := FileAccess.get_file_as_string(path)
	_check("reset_profile restores weapon defaults, clears has_profile, and preserves .bak",
		store.reset_profile()
		and store.unlocked_weapons == ["obsidian_pistol"]
		and store.equipped_weapon == "obsidian_pistol"
		and store.weapon_levels == {"obsidian_pistol": 1}
		and store.get_weapon_level("rifle") == 0
		and not store.has_profile()
		and FileAccess.get_file_as_string(path + ".bak") == before_reset)


func _test_has_profile_weapon_only() -> void:
	# Verify has_profile() returns true solely from a non-default weapon unlock (zero wallet/runs/talents).
	var unlock_only := _make_store(base_profile + "_profile_unlock.json")
	unlock_only.will_shards = WeaponCatalog.unlock_cost("rifle")
	_check("has_profile() is true when only a non-default weapon is unlocked",
		unlock_only.unlock_weapon("rifle")
		and unlock_only.will_shards == 0
		and unlock_only.reality_anchors == 0
		and unlock_only.settled_runs.is_empty()
		and unlock_only.has_profile())

	# Verify has_profile() returns true solely from upgrading the default pistol (zero wallet/runs/talents).
	var upgrade_only := _make_store(base_profile + "_profile_upgrade.json")
	upgrade_only.reality_anchors = 1
	_check("has_profile() is true when only the default weapon is upgraded above Lv.1",
		upgrade_only.upgrade_weapon("obsidian_pistol")
		and upgrade_only.will_shards == 0
		and upgrade_only.reality_anchors == 0
		and upgrade_only.unlocked_weapons.size() == 1
		and upgrade_only.has_profile())


func _test_legacy_v1_compat() -> void:
	var legacy_path := base_profile + "_legacy_v1.json"
	files.append(legacy_path)
	var legacy_levels := {}
	for id in MetaProgressionStore.IDS:
		legacy_levels[id] = 2 if id == "resolve" else 0
	var legacy_payload := {
		"version": 1,
		"will_shards": 120,
		"reality_anchors": 3,
		"levels": legacy_levels,
		"settled_runs": ["legacy-run-1"],
		"history": {"run_count": 2, "last_depth": 2, "death_cause": "sloth"},
		"discovered_boons": [],
		"archive": {"visited_realms": [0], "defeated_realms": [], "introduced_realms": [], "reconciled": false},
		"opening_completed": true,
		"active_run": {},
	}
	_write_checksummed(legacy_path, legacy_payload)
	var raw_legacy := FileAccess.get_file_as_string(legacy_path)

	var legacy_store := _make_store(legacy_path)
	_check("legacy v1 save without weapon fields loads cleanly with default pistol state",
		legacy_store.load_status == "loaded"
		and legacy_store.will_shards == 120
		and legacy_store.reality_anchors == 3
		and legacy_store.level("resolve") == 2
		and legacy_store.unlocked_weapons == ["obsidian_pistol"]
		and legacy_store.equipped_weapon == "obsidian_pistol"
		and legacy_store.get_weapon_level("obsidian_pistol") == 1
		and not legacy_store.is_weapon_unlocked("rifle"))

	var rifle_cost := WeaponCatalog.unlock_cost("rifle")
	_check("unlocking a weapon on a loaded legacy v1 save writes cleanly and preserves legacy .bak",
		legacy_store.unlock_weapon("rifle")
		and legacy_store.will_shards == 120 - rifle_cost
		and legacy_store.is_weapon_unlocked("rifle")
		and FileAccess.file_exists(legacy_path + ".bak")
		and FileAccess.get_file_as_string(legacy_path + ".bak") == raw_legacy)


func _test_tamper_protection_and_backup_recovery() -> void:
	var base_valid := _valid_weapon_payload()
	var invalid_cases := [
		{"name": "equipped locked weapon", "patch": {"unlocked_weapons": ["obsidian_pistol"], "equipped_weapon": "rifle"}},
		{"name": "level for locked weapon", "patch": {"unlocked_weapons": ["obsidian_pistol"], "weapon_levels": {"obsidian_pistol": 1, "rifle": 2}}},
		{"name": "level above MAX_LEVEL", "patch": {"weapon_levels": {"obsidian_pistol": 6}}},
		{"name": "level below MIN_LEVEL", "patch": {"weapon_levels": {"obsidian_pistol": 0}}},
		{"name": "missing default obsidian_pistol", "patch": {"unlocked_weapons": ["rifle"], "equipped_weapon": "rifle", "weapon_levels": {"rifle": 1}}},
		{"name": "duplicate unlocked weapon", "patch": {"unlocked_weapons": ["obsidian_pistol", "obsidian_pistol"]}},
		{"name": "unknown weapon in unlocked_weapons", "patch": {"unlocked_weapons": ["obsidian_pistol", "railgun"]}},
	]
	var idx := 0
	for case_item in invalid_cases:
		idx += 1
		var bad_path := "%s_tamper_%d.json" % [base_profile, idx]
		files.append(bad_path)
		var payload := base_valid.duplicate(true)
		payload.merge(case_item.patch, true)
		_write_checksummed(bad_path, payload)
		var original_text := FileAccess.get_file_as_string(bad_path)
		var s := _make_store(bad_path)
		_check("tampered save rejected (%s) and enters read-only invalid mode blocking all 3 weapon mutations" % case_item.name,
			s.load_status == "invalid"
			and not s.unlock_weapon("rifle")
			and not s.upgrade_weapon("obsidian_pistol")
			and not s.equip_weapon("obsidian_pistol")
			and FileAccess.get_file_as_string(bad_path) == original_text)

	# Verify tampered main file recovers valid .bak.
	var bak_path := base_profile + "_recover.json"
	files.append(bak_path)
	var good_store := _make_store(bak_path)
	good_store.settle_run("recover-run", 200, 5)
	good_store.unlock_weapon("rifle")
	good_store.upgrade_weapon("rifle")
	good_store.equip_weapon("rifle")
	# Overwrite main file with checksummed-but-illegal weapon payload; .bak has valid pre-equip state.
	var bad_main := _valid_weapon_payload()
	bad_main["equipped_weapon"] = "laser"
	_write_checksummed(bak_path, bad_main)
	var recovered := _make_store(bak_path)
	_check("tampered weapon main file recovers verified .bak",
		recovered.load_status == "recovered_backup"
		and recovered.is_weapon_unlocked("rifle")
		and recovered.get_weapon_level("rifle") == 2)


func _test_disk_failure_rollback() -> void:
	var good_path := base_profile + "_rollback_seed.json"
	var barrier := base_profile + "_barrier"
	files.append(barrier)
	var barrier_file := FileAccess.open(barrier, FileAccess.WRITE)
	barrier_file.store_string("barrier-file")
	barrier_file.close()

	var store := _make_store(good_path)
	store.settle_run("rb-run", 200, 5)
	store.unlock_weapon("rifle")
	store.begin_run("live-run")
	store.active_run = {
		"run_id": "live-run",
		"room_schema": MetaProgressionStore.ACTIVE_RUN_ROOM_SCHEMA,
		"order": [0, 1, 2, 3],
		"floor_index": 0,
		"room_index": 0,
		"defeated": [],
		"deprivations": [],
		"shards": [],
		"boon_ids": [],
		"hp": 100.0,
		"rerolls": 1,
		"earned_will": 0,
		"earned_anchors": 0,
		"entry_reward_claimed": false,
		"defiance_consumed": false,
	}
	store.defiance_consumed = true
	var shards_before := store.will_shards
	var anchors_before := store.reality_anchors
	var unlocked_before := store.unlocked_weapons.duplicate()
	var equipped_before := store.equipped_weapon
	var rifle_lvl_before := store.get_weapon_level("rifle")

	store.override_path = barrier + "/cannot-save.json"
	_check("disk failure rolls back unlock_weapon atomically without altering live run state",
		not store.unlock_weapon("shotgun")
		and store.will_shards == shards_before
		and store.unlocked_weapons == unlocked_before
		and not store.is_weapon_unlocked("shotgun")
		and store.active_run_id == "live-run"
		and store.defiance_consumed)
	_check("disk failure rolls back upgrade_weapon atomically without altering live run state",
		not store.upgrade_weapon("rifle")
		and store.reality_anchors == anchors_before
		and store.get_weapon_level("rifle") == rifle_lvl_before
		and store.active_run_id == "live-run"
		and store.defiance_consumed)
	_check("disk failure rolls back equip_weapon atomically without altering live run state",
		not store.equip_weapon("rifle")
		and store.equipped_weapon == equipped_before
		and store.active_run_id == "live-run"
		and store.defiance_consumed)

	# Also verify active_run empty + live begin_run preserves active_run_id on failed tx.
	store.active_run = {}
	_check("disk failure with empty checkpoint still preserves active_run_id",
		not store.equip_weapon("rifle")
		and store.active_run_id == "live-run"
		and store.defiance_consumed)


func _valid_weapon_payload() -> Dictionary:
	var lvls := {}
	for id in MetaProgressionStore.IDS:
		lvls[id] = 0
	return {
		"version": 1,
		"will_shards": 200,
		"reality_anchors": 5,
		"levels": lvls,
		"unlocked_weapons": ["obsidian_pistol"],
		"equipped_weapon": "obsidian_pistol",
		"weapon_levels": {"obsidian_pistol": 1},
		"settled_runs": [],
		"history": {"run_count": 0, "last_depth": 0, "death_cause": ""},
		"discovered_boons": [],
		"archive": {"visited_realms": [], "defeated_realms": [], "introduced_realms": [], "reconciled": false},
		"opening_completed": false,
		"active_run": {},
	}


func _make_store(path: String) -> MetaProgressionStore:
	if not files.has(path):
		files.append(path)
	var s := MetaProgressionStore.new()
	s.override_path = path
	add_child(s)
	stores.append(s)
	return s


func _write_checksummed(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"payload": data, "checksum": helper_store._checksum(data)}))
	file.close()


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
	print(("PASS " if passed else "FAIL ") + label)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
