extends Node
## M4-2 Comprehensive Headless Test Suite:
## - KeepsakeCatalog (8 keepsakes, 1★->2★->3★ clear-room thresholds)
## - MetaProgressionStore v2 persistence, unlock counters, v1->v2 compatibility
## - RunDirector guaranteed realm doors + boss inter-floor swap for 2nd guarantee
## - Pride Emblem starting Mind Dust (+60/100/150) & first Pride door Rare+ floor
## - Silent Hourglass free Rift entry (exempt <=20 HP gate) & Rift rarity boost (+15/25/35%)
## - Flawless Pebble per-clear damage/speed stack & zero-reset on swap-out
## - Anchor Watch lethal guard priority with Crown R3 Defiance (never swallowed, 1/run)
## - StasisHub 3D Cabinet, Boss Portable Keepsake Box, and 8-slot KeepsakeCabinetUI

const SLOTH_STAGE := preload("res://maps/realms/sloth_1.tscn")
const SLOTH_BOSS := preload("res://maps/realms/sloth_boss.tscn")
const HUB_SCENE := preload("res://levels/stasis_hub/stasis_hub.tscn")
const PLAYER_SCENE := preload("res://actors/player/player.tscn")

var _failed := 0
var _passed := 0


func _ready() -> void:
	await get_tree().process_frame
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	_test_catalog_and_ranks()
	_test_v2_persistence_and_unlocks()
	_test_v1_migration_keepsake_defaults()
	_test_pride_emblem_dust_and_rare_floor()
	_test_silent_hourglass_rift_free_and_rarity()
	await _test_flawless_pebble_stack_and_reset()
	await _test_anchor_watch_revive_priority()
	_test_guaranteed_doors_and_interfloor_swap()
	await _test_stasis_hub_cabinet_and_ui()
	await _test_boss_portable_box_flow()
	await _test_r1_review_regressions()

	print("M4-2 KEEPSAKES TEST SUMMARY: %d passed, %d failed" % [_passed, _failed])
	if _failed > 0:
		push_error("M4-2 keepsakes test failed with %d failures" % _failed)
		get_tree().quit(1)
		return
	get_tree().quit(0)


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		push_error("[FAIL] %s%s" % [label, (": " + detail) if not detail.is_empty() else ""])


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _make_isolated_store(tag: String) -> MetaProgressionStore:
	var store := MetaProgressionStore.new()
	store.override_path = "user://m4_ks_test_%s_%d.json" % [tag, OS.get_process_id()]
	add_child(store)
	store.reset_profile()
	return store


func _cleanup_store(store: MetaProgressionStore) -> void:
	if store == null:
		return
	var p := store.override_path
	store.queue_free()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(p + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p + suffix))


func _test_catalog_and_ranks() -> void:
	_check("KeepsakeCatalog defines exactly 8 keepsakes", KeepsakeCatalog.IDS.size() == 8)
	_check("Rank thresholds: 0..11 -> 1★, 12..27 -> 2★, 28+ -> 3★",
		KeepsakeCatalog.rank_for_clears(0) == 1
		and KeepsakeCatalog.rank_for_clears(11) == 1
		and KeepsakeCatalog.rank_for_clears(12) == 2
		and KeepsakeCatalog.rank_for_clears(27) == 2
		and KeepsakeCatalog.rank_for_clears(28) == 3
		and KeepsakeCatalog.rank_for_clears(99) == 3)
	_check("Progress text formats 7/12, 19/28, and maxed",
		KeepsakeCatalog.progress_text(7) == "7/12"
		and KeepsakeCatalog.progress_text(19) == "19/28"
		and KeepsakeCatalog.progress_text(28).contains("28/28"))
	_check("Sin keepsake rare/epic rates match +10%/15%/20%",
		is_equal_approx(KeepsakeCatalog.rare_epic_bonus("sloth_gear", 1), 0.10)
		and is_equal_approx(KeepsakeCatalog.rare_epic_bonus("fear_monocle", 2), 0.15)
		and is_equal_approx(KeepsakeCatalog.rare_epic_bonus("wrath_newsprint", 3), 0.20)
		and is_equal_approx(KeepsakeCatalog.rare_epic_bonus("sorrow_boat", 3), 0.20))
	_check("Pride Emblem starting dust matches +60/100/150",
		KeepsakeCatalog.starting_mind_dust("pride_emblem", 1) == 60
		and KeepsakeCatalog.starting_mind_dust("pride_emblem", 2) == 100
		and KeepsakeCatalog.starting_mind_dust("pride_emblem", 3) == 150)
	_check("Silent Hourglass rift rarity matches +15%/25%/35%",
		is_equal_approx(KeepsakeCatalog.rift_rarity_bonus("silent_hourglass", 1), 0.15)
		and is_equal_approx(KeepsakeCatalog.rift_rarity_bonus("silent_hourglass", 2), 0.25)
		and is_equal_approx(KeepsakeCatalog.rift_rarity_bonus("silent_hourglass", 3), 0.35))
	_check("Flawless Pebble damage/speed matches +2%/3%/4% and +1%",
		is_equal_approx(KeepsakeCatalog.flawless_damage_per_clear("flawless_pebble", 1), 0.02)
		and is_equal_approx(KeepsakeCatalog.flawless_damage_per_clear("flawless_pebble", 2), 0.03)
		and is_equal_approx(KeepsakeCatalog.flawless_damage_per_clear("flawless_pebble", 3), 0.04)
		and is_equal_approx(KeepsakeCatalog.flawless_speed_per_clear("flawless_pebble", 1), 0.01))
	_check("Anchor Watch revive heal matches 40/65/90 HP + 2s invuln",
		is_equal_approx(KeepsakeCatalog.anchor_revive_heal("anchor_watch", 1), 40.0)
		and is_equal_approx(KeepsakeCatalog.anchor_revive_heal("anchor_watch", 2), 65.0)
		and is_equal_approx(KeepsakeCatalog.anchor_revive_heal("anchor_watch", 3), 90.0)
		and is_equal_approx(KeepsakeCatalog.anchor_revive_invuln("anchor_watch"), 2.0))


func _test_v2_persistence_and_unlocks() -> void:
	var store := _make_isolated_store("unlocks")
	_check("Fresh profile unlocks and equips pride_emblem by default",
		store.unlocked_keepsakes == ["pride_emblem"]
		and store.equipped_keepsake == "pride_emblem"
		and not store.equip_keepsake("sloth_gear"))

	# Sloth: 2 encounters unlock
	store.record_realm_encounter(0)
	_check("1 Sloth encounter does not unlock sloth_gear yet", not store.is_keepsake_unlocked("sloth_gear"))
	store.record_realm_encounter(0)
	_check("2 Sloth encounters unlock sloth_gear", store.is_keepsake_unlocked("sloth_gear"))

	# Fear: first Boss defeat unlocks
	store.record_archive(1, true, false)
	_check("Defeating Fear boss unlocks fear_monocle immediately", store.is_keepsake_unlocked("fear_monocle"))

	# Wrath & Sorrow: 2 encounters / defeat
	store.record_realm_encounter(2)
	store.record_realm_encounter(2)
	store.record_archive(3, true, false)
	_check("Wrath & Sorrow keepsakes unlock via encounters/defeat",
		store.is_keepsake_unlocked("wrath_newsprint") and store.is_keepsake_unlocked("sorrow_boat"))

	# Silent Hourglass: first Rift entry
	store.record_rift_entry()
	_check("First Rift entry unlocks silent_hourglass", store.is_keepsake_unlocked("silent_hourglass"))

	# Flawless Pebble: 3 flawless clears
	store.record_flawless_clear()
	store.record_flawless_clear()
	_check("2 flawless clears do not unlock flawless_pebble yet", not store.is_keepsake_unlocked("flawless_pebble"))
	store.record_flawless_clear()
	_check("3 flawless clears unlock flawless_pebble", store.is_keepsake_unlocked("flawless_pebble"))

	# Anchor Watch: 3 deaths
	store.record_death_for_keepsakes()
	store.record_death_for_keepsakes()
	_check("2 deaths do not unlock anchor_watch yet", not store.is_keepsake_unlocked("anchor_watch"))
	store.record_death_for_keepsakes()
	_check("3 deaths unlock anchor_watch", store.is_keepsake_unlocked("anchor_watch"))

	# Climax route on separate store unlocks anchor_watch immediately
	var climax_store := _make_isolated_store("climax")
	climax_store.record_climax_reached()
	_check("Reaching climax unlocks anchor_watch even with 0 deaths", climax_store.is_keepsake_unlocked("anchor_watch"))
	_cleanup_store(climax_store)

	# Room clear accumulation 1★ -> 2★ -> 3★ and disk reload
	var rank_ups: Array[int] = []
	store.keepsake_ranked_up.connect(func(_id: String, r: int): rank_ups.append(r))
	_check("Can equip unlocked sloth_gear", store.equip_keepsake("sloth_gear"))
	for _i in 12:
		store.record_keepsake_clear("sloth_gear")
	_check("12 clears promote sloth_gear to 2★",
		store.keepsake_clear_count("sloth_gear") == 12
		and store.keepsake_rank("sloth_gear") == 2
		and rank_ups == [2])
	for _i in 16:
		store.record_keepsake_clear("sloth_gear")
	_check("28 total clears promote sloth_gear to 3★",
		store.keepsake_clear_count("sloth_gear") == 28
		and store.keepsake_rank("sloth_gear") == 3
		and rank_ups == [2, 3])

	# Reload from disk into a fresh store instance
	var reloaded := MetaProgressionStore.new()
	reloaded.override_path = store.override_path
	add_child(reloaded)
	_check("Reloaded v2 store preserves unlocked_keepsakes, equipped_keepsake, and keepsake_clears",
		reloaded.load_status == "loaded"
		and reloaded.equipped_keepsake == "sloth_gear"
		and reloaded.keepsake_clear_count("sloth_gear") == 28
		and reloaded.keepsake_rank("sloth_gear") == 3
		and reloaded.unlocked_keepsakes.size() == 8)

	reloaded.queue_free()
	_cleanup_store(store)


func _test_v1_migration_keepsake_defaults() -> void:
	var path := "user://m4_ks_v1_mig_%d.json" % OS.get_process_id()
	var helper := MetaProgressionStore.new()
	var legacy := {
		"version": 1,
		"will_shards": 200,
		"reality_anchors": 4,
		"levels": {
			"resolve": 2, "reflex": 1, "defiance": 1, "focus": 1,
			"reroll": 1, "first_edge": 1, "keepsake_slots": 2,
		},
		"settled_runs": ["legacy-ks-1"],
		"history": {"run_count": 2, "last_depth": 2, "death_cause": "combat"},
		"discovered_boons": [],
		"archive": {"visited_realms": [0], "defeated_realms": [], "introduced_realms": [], "reconciled": false},
		"opening_completed": true,
		"active_run": {},
	}
	var envelope := {"payload": legacy, "checksum": helper._checksum(legacy)}
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(envelope, "", true))
	f.close()
	helper.free()

	var migrated := MetaProgressionStore.new()
	migrated.override_path = path
	add_child(migrated)
	_check("v1->v2 migration preserves anchor refund and initializes default pride_emblem keepsake",
		migrated.load_status == "loaded"
		and migrated.reality_anchors == 13
		and migrated.unlocked_keepsakes == ["pride_emblem"]
		and migrated.equipped_keepsake == "pride_emblem"
		and migrated.keepsake_rank("pride_emblem") == 1)
	_cleanup_store(migrated)


func _test_pride_emblem_dust_and_rare_floor() -> void:
	var prev_meta := MetaProgression._payload()
	MetaProgression.reset_profile()
	# 1★ Pride Emblem = +60 dust
	RunDirector.begin_run(6101, false)
	_check("1★ Pride Emblem grants +60 starting Mind Dust", RunDirector.mind_dust == 60)

	# Promote to 2★ (12 clears) = +100 dust, 3★ (28 clears) = +150 dust
	for _i in 12:
		MetaProgression.record_keepsake_clear("pride_emblem", false)
	RunDirector.begin_run(6102, false)
	_check("2★ Pride Emblem grants +100 starting Mind Dust", RunDirector.mind_dust == 100)
	for _i in 16:
		MetaProgression.record_keepsake_clear("pride_emblem", false)
	RunDirector.begin_run(6103, false)
	_check("3★ Pride Emblem grants +150 starting Mind Dust", RunDirector.mind_dust == 150)

	# First Pride door guarantees Rare+ minimum rarity
	var all_rare_plus := true
	for s in 30:
		var rng := RandomNumberGenerator.new()
		rng.seed = 9000 + s
		var cards := BoonOffers.pick_pride(rng, [], 3, [], 0.0, BoonData.Rarity.RARE)
		for c in cards:
			if c.rarity < BoonData.Rarity.RARE:
				all_rare_plus = false
	_check("Pride Emblem first Pride door min_rarity=RARE produces zero COMMON cards across 90 rolls", all_rare_plus)

	# Verify RunDirector._handle_pride_reward consumes first-door guarantee only once
	var stage := SLOTH_STAGE.instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	stage.run_seed = 6105
	add_child(stage)
	RunDirector.current_stage = stage
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_COMBAT
	RunDirector.pride_emblem_first_door_used = false
	RunDirector._handle_pride_reward(stage, int(DoorRewardMarker.Reward.PRIDE))
	var first_offer_all_rare := not stage._reward_offer.is_empty()
	for card in stage._reward_offer:
		if card.rarity < BoonData.Rarity.RARE:
			first_offer_all_rare = false
	_check("RunDirector first Pride door offers all Rare+ cards and consumes pride_emblem_first_door_used",
		first_offer_all_rare and RunDirector.pride_emblem_first_door_used)
	if is_instance_valid(stage.selection):
		stage.selection.dismiss_for_transition()
	stage.queue_free()
	RunDirector.reset_run()
	MetaProgression._restore(prev_meta)


func _test_silent_hourglass_rift_free_and_rarity() -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.health.health = 15.0  # <= 20 HP gate

	var portal := RiftPortal.new()
	portal.altar_mode = false
	add_child(portal)
	var rejected := portal.try_enter(player)
	_check("Without Silent Hourglass, <=20 HP is rejected by RiftPortal",
		not bool(rejected.get("ok", false)) and is_equal_approx(player.health.health, 15.0))

	portal.set_free_entry(true)
	var free_res := portal.try_enter(player)
	_check("With Silent Hourglass (free_entry), <=20 HP enters Rift with 0 true HP cost",
		bool(free_res.get("ok", false))
		and is_equal_approx(float(free_res.get("dealt", -1.0)), 0.0)
		and is_equal_approx(player.health.health, 15.0))

	# Rift rarity boost (+15% / +25% / +35%) monotonic statistical verification
	var rm := RiftManager.new()
	var rates: Array[float] = []
	for bonus in [0.0, 0.15, 0.25, 0.35]:
		var non_common := 0
		var total := 0
		var rng := RandomNumberGenerator.new()
		rng.seed = 77001
		for _trial in 300:
			var offers := rm.roll_offers(rng, 3, bonus)
			for o in offers:
				var tier := int(o.get("tier", RiftManager.TIER_COMMON))
				if tier != RiftManager.TIER_LEGENDARY:
					total += 1
					if tier >= RiftManager.TIER_RARE:
						non_common += 1
		rates.append(float(non_common) / float(maxi(1, total)))
	_check("Silent Hourglass boosts Rift non-common rate monotonically (+15/+25/+35%)",
		rates[1] > rates[0] + 0.08 and rates[2] > rates[1] + 0.05 and rates[3] > rates[2] + 0.05,
		"rates=%.3f/%.3f/%.3f/%.3f" % [rates[0], rates[1], rates[2], rates[3]])

	portal.queue_free()
	player.queue_free()


func _test_flawless_pebble_stack_and_reset() -> void:
	var prev_meta := MetaProgression._payload()
	MetaProgression.reset_profile()
	MetaProgression.unlock_keepsake_direct("flawless_pebble", false)
	MetaProgression.unlock_keepsake_direct("sloth_gear", false)
	for _i in 28:
		MetaProgression.record_keepsake_clear("flawless_pebble", false)  # 3★ = +4% dmg / +1% speed per clear
	MetaProgression.equip_keepsake("flawless_pebble", false)

	RunDirector.begin_run(6201, false)
	var stage := SLOTH_STAGE.instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	stage.run_seed = 6201
	add_child(stage)
	await _frames(3)
	RunDirector.current_stage = stage
	RunDirector.restore_player(stage.player)

	var base_speed := stage.player.stats.get_value(Stats.MOVE_SPEED)
	# Simulate 2 flawless combat room clears (floor 0 room 0, floor 0 room 1)
	stage.cleared = true
	stage._room_player_damaged = false
	RunDirector._stage_cleared(stage)
	RunDirector.room_index = 1
	RunDirector._stage_cleared(stage)
	_check("2 flawless clears stack Flawless Pebble to 2 (+8% dmg, +2% move speed at 3★)",
		RunDirector.flawless_pebble_stacks == 2
		and is_equal_approx(float(stage.player.boons.keepsake_bonuses().get("flawless_damage_bonus", 0.0)), 0.08)
		and is_equal_approx(stage.player.stats.get_value(Stats.MOVE_SPEED), base_speed * 1.02))

	# Verify outgoing damage actually scales by +8%
	var ctx := {"source": stage.player, "damage": 100.0, "body_part": Hitbox.BodyPart.BODY}
	stage.player.boons._apply_mirror_outgoing_modifiers(ctx)
	_check("Flawless Pebble applies +8% outgoing damage in BoonManager pipeline",
		is_equal_approx(float(ctx.damage), 108.0))

	# Damaged room clear must NOT increment stack
	stage._room_player_damaged = true
	RunDirector.room_index = 2
	RunDirector._stage_cleared(stage)
	_check("Damaged room clear does not increment Flawless Pebble stacks",
		RunDirector.flawless_pebble_stacks == 2)

	# Swapping off Flawless Pebble clears stacks and modifiers immediately
	var swapped := RunDirector.swap_keepsake_in_run("sloth_gear", 0)
	_check("Swapping off Flawless Pebble zeroes stacks and removes damage/speed bonus",
		swapped
		and RunDirector.flawless_pebble_stacks == 0
		and stage.player.boons.keepsake_bonuses().is_empty()
		and is_equal_approx(stage.player.stats.get_value(Stats.MOVE_SPEED), base_speed))

	stage.queue_free()
	RunDirector.reset_run()
	MetaProgression._restore(prev_meta)
	await _frames(2)


func _test_anchor_watch_revive_priority() -> void:
	var store := _make_isolated_store("anchor_revive")
	store.will_shards = 1000
	store.reality_anchors = 10
	store.purchase_mirror("defiance")  # 1 charge of R3-A Defiance (50% HP + 1.5s invuln)
	store.set_mirror_side("r3", "A")
	store.unlock_keepsake_direct("anchor_watch")
	for _i in 12:
		store.record_keepsake_clear("anchor_watch")  # 2★ = 65 HP + 2.0s invuln
	store.equip_keepsake("anchor_watch")
	store.begin_run("anchor-priority-run")

	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	await _frames(2)
	store.apply_to_player(player)

	# Lethal hit #1 -> consumes R3-A Defiance first, Anchor Watch stays unspent
	player.health.apply_damage(999.0, Hitbox.BodyPart.BODY, null, {"bypass_osp": true, "ignore_hurt_grace": true})
	_check("Lethal #1 triggers Crown R3-A Defiance first without swallowing Anchor Watch",
		not player.health.is_dead()
		and store.defiance_used_count == 1
		and not store.anchor_watch_used
		and is_equal_approx(player.health.health, player.health.max_health * 0.5))

	# Clear revival invulnerability to simulate next hit after window expires
	player.health.revival_invulnerable = false
	player.health._revival_invulnerable_left = 0.0

	# Lethal hit #2 -> triggers 2★ Anchor Watch (65 HP + 2.0s invuln)
	player.health.apply_damage(999.0, Hitbox.BodyPart.BODY, null, {"bypass_osp": true, "ignore_hurt_grace": true})
	_check("Lethal #2 triggers 2★ Anchor Watch (65 HP + 2.0s invuln) and marks used",
		not player.health.is_dead()
		and store.anchor_watch_used
		and is_equal_approx(player.health.health, 65.0)
		and player.health.revival_invulnerable
		and is_equal_approx(player.health._revival_invulnerable_left, 2.0))

	# Lethal hit #3 -> both spent, player dies
	player.health.revival_invulnerable = false
	player.health._revival_invulnerable_left = 0.0
	player.health.apply_damage(999.0, Hitbox.BodyPart.BODY, null, {"bypass_osp": true, "ignore_hurt_grace": true})
	_check("Lethal #3 kills player once both Defiance and Anchor Watch are spent (1/run)",
		player.health.is_dead())

	player.queue_free()
	_cleanup_store(store)
	await _frames(2)


func _test_guaranteed_doors_and_interfloor_swap() -> void:
	var prev_meta := MetaProgression._payload()
	MetaProgression.reset_profile()
	MetaProgression.unlock_keepsake_direct("sloth_gear", false)
	MetaProgression.unlock_keepsake_direct("fear_monocle", false)
	MetaProgression.equip_keepsake("sloth_gear", false)

	RunDirector.begin_run(6301, false)
	# Room 0 exit doors must include a guaranteed SLOTH door
	var doors_r0 := RunDirector.exit_doors_for_current_room()
	var has_sloth_guarantee := false
	var sloth_door: Dictionary = {}
	for d in doors_r0:
		if int(d.get("reward_type", -1)) == int(DoorRewardMarker.Reward.SLOTH) and str(d.get("keepsake_guaranteed", "")) == "sloth_gear":
			has_sloth_guarantee = true
			sloth_door = d
	_check("Sloth Gear forces a guaranteed SLOTH exit door on Room 0", has_sloth_guarantee)

	# Advancing through door consumes sloth_gear guarantee once
	var adv_ok := RunDirector.advance_room(sloth_door)
	_check("Advancing consumes sloth_gear guarantee and prevents repeat forcing",
		adv_ok
		and RunDirector.used_keepsake_guarantees.has("sloth_gear")
		and not RunDirector.has_unused_keepsake_guarantee("sloth_gear"))

	# Verify active_run snapshot roundtrip preserves keepsake fields
	var snap := RunDirector.snapshot()
	_check("active_run snapshot includes valid keepsake state",
		MetaProgression._valid_active_run(snap, {})
		and str(snap.get("run_keepsake_id", "")) == "sloth_gear"
		and (snap.get("used_keepsake_guarantees", []) as Array).has("sloth_gear"))

	# Inter-floor Boss transition swap to Fear Monocle -> triggers 2nd guarantee on Floor 1!
	_check("Floor 0 swap available before first boss swap", RunDirector.can_swap_keepsake_on_floor(0))
	var swapped := RunDirector.swap_keepsake_in_run("fear_monocle", 0)
	_check("Boss box swap switches to fear_monocle and locks Floor 0 against 2nd swap",
		swapped
		and RunDirector.active_keepsake_id() == "fear_monocle"
		and not RunDirector.can_swap_keepsake_on_floor(0)
		and not RunDirector.swap_keepsake_in_run("sloth_gear", 0)
		and RunDirector.has_unused_keepsake_guarantee("fear_monocle"))

	# Move to Floor 1 Room 0 and verify Fear door is now guaranteed!
	var doors_f1_r0 := RunDirector.generate_exit_doors(1, RunDirector.ROOM_COMBAT_1)
	var has_fear_guarantee := false
	for d in doors_f1_r0:
		if int(d.get("reward_type", -1)) == int(DoorRewardMarker.Reward.FEAR) and str(d.get("keepsake_guaranteed", "")) == "fear_monocle":
			has_fear_guarantee = true
	_check("Swapping to Fear Monocle at Boss transition triggers 2nd guaranteed FEAR door on next floor",
		has_fear_guarantee)

	# Verify Sloth Gear rare/epic rate bonus statistically lifts rare/epic draws
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	for card in BoonCatalog.all():
		if card.sin == BoonData.Sin.SLOTH and card.core:
			player.boons.equip(card)
			break
	var base_re := 0
	var boost_re := 0
	var rng0 := RandomNumberGenerator.new()
	rng0.seed = 88101
	var rng1 := RandomNumberGenerator.new()
	rng1.seed = 88101
	for _i in 250:
		for c in BoonOffers.pick(player.boons, rng0, 3, BoonData.Sin.SLOTH, [], false, BoonData.Rarity.COMMON, 1, 0.0):
			if c.rarity == BoonData.Rarity.RARE or c.rarity == BoonData.Rarity.EPIC:
				base_re += 1
		for c in BoonOffers.pick(player.boons, rng1, 3, BoonData.Sin.SLOTH, [], false, BoonData.Rarity.COMMON, 1, 0.20):
			if c.rarity == BoonData.Rarity.RARE or c.rarity == BoonData.Rarity.EPIC:
				boost_re += 1
	_check("3★ Sloth Gear (+20% rare/epic) increases rare/epic draw rate over baseline",
		boost_re > base_re + 40,
		"base=%d boost=%d" % [base_re, boost_re])

	player.queue_free()
	RunDirector.reset_run()
	MetaProgression._restore(prev_meta)


func _test_stasis_hub_cabinet_and_ui() -> void:
	var prev_meta := MetaProgression._payload()
	MetaProgression.reset_profile()
	MetaProgression.unlock_keepsake_direct("sloth_gear", false)
	for _i in 7:
		MetaProgression.record_keepsake_clear("sloth_gear", false)

	var hub := HUB_SCENE.instantiate() as StasisHub
	add_child(hub)
	await _frames(4)
	_check("StasisHub mounts 3D KeepsakeCabinet with all 8 relic slot anchors",
		is_instance_valid(hub._cabinet)
		and (hub._cabinet_parts.get("slot_anchors", {}) as Dictionary).size() == 8
		and is_instance_valid(hub._cabinet_parts.get("featured_anchor")))

	# Open 8-slot UI and equip sloth_gear
	var ui := hub.open_keepsake_cabinet()
	await _frames(3)
	_check("KeepsakeCabinetUI renders all 8 slots and shows 7/12 rank progress",
		is_instance_valid(ui)
		and ui._slot_buttons.size() == 8
		and (ui._slot_progress_labels["sloth_gear"] as Label).text == "7/12")

	ui.select_keepsake("sloth_gear")
	await _frames(2)
	ui._action_button.pressed.emit()
	await _frames(2)
	_check("Equipping sloth_gear from StasisHub cabinet UI updates MetaProgression and closes cleanly",
		MetaProgression.equipped_keepsake == "sloth_gear")
	ui.close()
	await _frames(2)
	hub.queue_free()
	MetaProgression._restore(prev_meta)
	await _frames(2)


func _test_boss_portable_box_flow() -> void:
	var prev_meta := MetaProgression._payload()
	MetaProgression.reset_profile()
	MetaProgression.unlock_keepsake_direct("fear_monocle", false)
	MetaProgression.equip_keepsake("pride_emblem", false)
	RunDirector.begin_run(6401, false)

	var stage := SLOTH_BOSS.instantiate() as RealmStage
	stage.campaign = true
	stage.boss_room = true
	stage.room_index = RunDirector.ROOM_BOSS
	stage.run_seed = 6401
	stage.boss_keepsake_swap_available = true
	stage.active_keepsake_id = "pride_emblem"
	add_child(stage)
	await _frames(4)
	RunDirector.current_stage = stage
	stage.keepsake_swap_requested.connect(RunDirector._on_stage_keepsake_swap)
	stage.keepsake_box_open_requested.connect(RunDirector._on_stage_keepsake_box_open)
	var rs_text := FileAccess.get_file_as_string("res://zone/realm_stage.gd")
	_check("ARCHITECTURE boundary: zone/realm_stage.gd has no direct ui/keepsakes or KeepsakeCabinetUI dependency",
		not rs_text.contains("ui/keepsakes") and not rs_text.contains("KeepsakeCabinetUI"))

	# Simulate boss clear + shard collection unlocking exit gate -> spawns PortableKeepsakeBox
	stage.cleared = true
	stage._unlock_gate("前往下一领域")
	await _frames(3)
	_check("Boss room gate unlock spawns 3D PortableKeepsakeBox in exit transition zone",
		is_instance_valid(stage.keepsake_box) and stage.keepsake_box.swap_available)

	# Move player near portable box and open swap UI
	stage.player.global_position = stage.keepsake_box.global_position + Vector3(-1.4, 0.1, 1.4)
	await _frames(2)
	_check("Player in range can interact with PortableKeepsakeBox", stage.can_interact_keepsake_box())
	var ui := stage.open_boss_keepsake_box()
	await _frames(2)
	ui.select_keepsake("fear_monocle")
	await _frames(2)
	ui._action_button.pressed.emit()
	await _frames(2)
	_check("Boss PortableKeepsakeBox allows 1 free swap then locks for the rest of the floor",
		RunDirector.active_keepsake_id() == "fear_monocle"
		and not stage.boss_keepsake_swap_available
		and not stage.keepsake_box.swap_available
		and ui._action_button.disabled)
	ui.close()
	await _frames(2)
	stage.queue_free()
	RunDirector.reset_run()
	MetaProgression._restore(prev_meta)
	await _frames(2)


func _test_r1_review_regressions() -> void:
	var prev_meta := MetaProgression._payload()
	var prev_path := MetaProgression.override_path
	var reg_path := "user://m4_ks_r1_reg_%d.json" % OS.get_process_id()
	MetaProgression.override_path = reg_path
	MetaProgression.reset_profile()
	MetaProgression.unlock_keepsake_direct("sloth_gear")
	MetaProgression.unlock_keepsake_direct("flawless_pebble")
	MetaProgression.unlock_keepsake_direct("anchor_watch")

	# P1 #1: R8-B rerolling a guaranteed sin door strips keepsake_guaranteed and never consumes the guarantee
	MetaProgression.equip_keepsake("sloth_gear")
	RunDirector.begin_run(6301, false)
	RunDirector.prepare_departure()
	var stage_r1 := SLOTH_STAGE.instantiate() as RealmStage
	stage_r1.campaign = true
	stage_r1.skip_entry_reward = true
	stage_r1.run_seed = 6301
	stage_r1.door_rerolls_remaining = 2
	stage_r1.configure_exit_doors(RunDirector.exit_doors_for_current_room())
	add_child(stage_r1)
	await _frames(3)
	RunDirector.current_stage = stage_r1
	stage_r1.door_rerolled.connect(RunDirector._door_rerolled)
	stage_r1.cleared = true
	stage_r1._unlock_gate()
	var g_idx := -1
	for i in stage_r1.exit_door_entries.size():
		if str(stage_r1.exit_door_entries[i]["data"].get("keepsake_guaranteed", "")) == "sloth_gear":
			g_idx = i
			break
	var rerolled := g_idx >= 0 and stage_r1.request_reroll_exit_door(g_idx)
	var rerolled_data: Dictionary = stage_r1.exit_door_entries[g_idx]["data"] if g_idx >= 0 else {}
	var adv_after_reroll := RunDirector.advance_room(rerolled_data)
	_check("R1-P1#1: R8-B rerolling guaranteed door strips keepsake_guaranteed and preserves sloth_gear guarantee",
		rerolled
		and not rerolled_data.has("keepsake_guaranteed")
		and adv_after_reroll
		and not RunDirector.used_keepsake_guarantees.has("sloth_gear")
		and RunDirector.has_unused_keepsake_guarantee("sloth_gear"))
	stage_r1.queue_free()
	await _frames(2)

	# P1 #2: Quit-and-resume on same (run_id, room) never double-counts keepsake clears, flawless clears, or realm encounters
	MetaProgression.reset_profile()
	MetaProgression.unlock_keepsake_direct("flawless_pebble")
	MetaProgression.equip_keepsake("flawless_pebble")
	RunDirector.begin_run(6502, false)
	RunDirector.prepare_departure()
	var realm0 := RunDirector.current_realm()
	MetaProgression.record_realm_encounter_once(RunDirector.run_id, 0, realm0)
	var stage_dup := SLOTH_STAGE.instantiate() as RealmStage
	stage_dup.campaign = true
	stage_dup.skip_entry_reward = true
	stage_dup.run_seed = 6502
	add_child(stage_dup)
	await _frames(3)
	RunDirector.current_stage = stage_dup
	stage_dup.cleared = true
	stage_dup._room_player_damaged = false
	RunDirector._stage_cleared(stage_dup)
	var clears_after_first := MetaProgression.keepsake_clear_count("flawless_pebble")
	var flawless_after_first := int(MetaProgression.keepsake_unlock_counters().get("flawless_clears", 0))
	var enc_after_first := int((MetaProgression.keepsake_unlock_counters().get("realm_encounters", {}) as Dictionary).get(str(realm0), 0))
	# Simulate quit before exiting room and resuming the exact same checkpoint
	var saved_snap := MetaProgression.active_run.duplicate(true)
	RunDirector.restore_snapshot(saved_snap)
	MetaProgression.record_realm_encounter_once(RunDirector.run_id, 0, realm0)
	RunDirector.current_stage = stage_dup
	RunDirector._stage_cleared(stage_dup)
	_check("R1-P1#2: Resuming same room never double-counts keepsake clears, flawless clears, or encounters while keeping 1 in-run stack",
		MetaProgression.keepsake_clear_count("flawless_pebble") == clears_after_first
		and int(MetaProgression.keepsake_unlock_counters().get("flawless_clears", 0)) == flawless_after_first
		and int((MetaProgression.keepsake_unlock_counters().get("realm_encounters", {}) as Dictionary).get(str(realm0), 0)) == enc_after_first
		and RunDirector.flawless_pebble_stacks == 1)
	stage_dup.queue_free()
	await _frames(2)

	# P1 #3: Boss kill -> shard pickup -> PortableKeepsakeBox swap -> quit & resume restores cleared boss transition without respawning boss
	MetaProgression.reset_profile()
	MetaProgression.unlock_keepsake_direct("anchor_watch")
	MetaProgression.equip_keepsake("pride_emblem")
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(6503, false)
	RunDirector.floor_index = 0
	RunDirector.room_index = RunDirector.ROOM_BOSS
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_BOSS
	RunDirector._checkpoint_active_run()
	var boss_stage := SLOTH_BOSS.instantiate() as RealmStage
	boss_stage.campaign = true
	boss_stage.boss_room = true
	boss_stage.realm = 0
	boss_stage.room_index = RunDirector.ROOM_BOSS
	boss_stage.run_seed = 6503
	add_child(boss_stage)
	await _frames(3)
	RunDirector.current_stage = boss_stage
	RunDirector.defeated.append(0)
	RunDirector.deprivations.append(0)
	boss_stage.player.fragments.acquire(0)
	boss_stage.boss_defeated = true
	boss_stage.cleared = true
	boss_stage._unlock_gate("前往下一领域")
	var boss_swapped := RunDirector.swap_keepsake_in_run("anchor_watch", 0)
	var boss_snap := MetaProgression.active_run.duplicate(true)
	boss_stage.queue_free()
	await _frames(2)
	RunDirector.restore_snapshot(boss_snap)
	var resumed_boss := SLOTH_BOSS.instantiate() as RealmStage
	resumed_boss.campaign = true
	resumed_boss.boss_room = true
	resumed_boss.realm = 0
	resumed_boss.room_index = RunDirector.ROOM_BOSS
	resumed_boss.run_seed = 6503
	resumed_boss.boss_keepsake_swap_available = RunDirector.can_swap_keepsake_on_floor(0)
	resumed_boss.configure_run(0, RunDirector.deprivations, RunDirector.shards, RunDirector.hp, RunDirector.boons, RunDirector.boon_levels)
	add_child(resumed_boss)
	await _frames(4)
	_check("R1-P1#3: Post-boss swap checkpoint saves shard and resumes in cleared exit transition with locked box and no boss respawn",
		boss_swapped
		and (boss_snap.get("shards", []) as Array).has(0)
		and resumed_boss.cleared
		and resumed_boss.exit_ready
		and not is_instance_valid(resumed_boss.boss)
		and is_instance_valid(resumed_boss.keepsake_box)
		and not resumed_boss.keepsake_box.swap_available)
	resumed_boss.queue_free()
	await _frames(2)

	# P1 #4: Disk write failure during boss box swap atomically rolls back both MetaProgression and RunDirector (including active_hammers) and leaves box unlocked
	MetaProgression.reset_profile()
	MetaProgression.unlock_keepsake_direct("anchor_watch")
	MetaProgression.equip_keepsake("pride_emblem")
	RunDirector.begin_run(6504, false)
	RunDirector.prepare_departure()
	var p4_stage := SLOTH_STAGE.instantiate() as RealmStage
	p4_stage.campaign = true
	p4_stage.skip_entry_reward = true
	p4_stage.run_seed = 6504
	add_child(p4_stage)
	await _frames(3)
	p4_stage.player.set_active_hammers(["pistol_ricochet_trick"])
	RunDirector.current_stage = p4_stage
	var blocked_dir := "user://m4_ks_blocked_dir_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(blocked_dir))
	MetaProgression.override_path = blocked_dir  # Directory path cannot be opened as a file -> save() fails
	var fail_swap := RunDirector.swap_keepsake_in_run("anchor_watch", 0)
	_check("R1-P1#4: Failed disk write on keepsake swap rolls back RunDirector (incl. active_hammers), MetaProgression, and floor swap lock",
		not fail_swap
		and RunDirector.active_keepsake_id() == "pride_emblem"
		and MetaProgression.equipped_keepsake == "pride_emblem"
		and RunDirector.active_hammers.is_empty()
		and RunDirector.can_swap_keepsake_on_floor(0))
	RunDirector.current_stage = null
	p4_stage.queue_free()
	await _frames(2)

	# P1 #5: Failed checkpoint write after Anchor Watch revive never refunds anchor_watch_used
	MetaProgression.override_path = reg_path
	MetaProgression.reset_profile()
	MetaProgression.unlock_keepsake_direct("anchor_watch")
	MetaProgression.equip_keepsake("anchor_watch")
	RunDirector.begin_run(6505, false)
	RunDirector.prepare_departure()
	var p5 := PLAYER_SCENE.instantiate() as Player
	add_child(p5)
	await _frames(2)
	MetaProgression.apply_to_player(p5)
	p5.health.apply_damage(999.0, Hitbox.BodyPart.BODY, null, {"bypass_osp": true, "ignore_hurt_grace": true})
	MetaProgression.override_path = blocked_dir
	var failed_save := MetaProgression.save_active_run(RunDirector.snapshot())
	p5.health.revival_invulnerable = false
	p5.health._revival_invulnerable_left = 0.0
	p5.health.apply_damage(999.0, Hitbox.BodyPart.BODY, null, {"bypass_osp": true, "ignore_hurt_grace": true})
	_check("R1-P1#5: Failed revive checkpoint write preserves anchor_watch_used=true and prevents double revive",
		not failed_save
		and MetaProgression.anchor_watch_used
		and p5.health.is_dead())

	p5.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(blocked_dir))
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(reg_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(reg_path + suffix))
	RunDirector.randomize_realm_order = true
	RunDirector.reset_run()
	MetaProgression.override_path = prev_path
	MetaProgression._restore(prev_meta)
	await _frames(2)
