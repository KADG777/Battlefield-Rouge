extends Node
## End-to-end verification suite for M4-1 Crown Dual Mirror:
## - MetaProgressionStore v1 -> v2 lossless migration + keepsake_slots anchor refund
## - 16 mirror nodes purchase costs, rank caps, free A/B toggling, inactive rank == 0
## - Pride first-time B-side reaction persistence
## - All 8 rows (16 nodes) real gameplay effects (R1..R8)
## - CrownForge dual-mirror UI interaction

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const ENEMY_SCENE := preload("res://actors/enemy/enemy.tscn")
const FORGE_SCENE := preload("res://ui/meta_forge/crown_forge.tscn")
const PICKER_SCENE := preload("res://ui/boon_picker/boon_picker.tscn")
const RESONANCE_SCENE := preload("res://ui/boon_picker/resonance_picker.tscn")
const SLOTH_STAGE := preload("res://maps/realms/sloth_1.tscn")
const REST_STAGE := preload("res://maps/realms/sloth_rest.tscn")

var checks := 0
var failures := 0
var files: Array[String] = []
var stores: Array[MetaProgressionStore] = []
var base_profile := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(120.0, true).timeout.connect(func():
		print("M4 CROWN MIRROR: TIMEOUT")
		get_tree().quit(2))
	base_profile = "user://m4_mirror_test_%d" % OS.get_process_id()

	await _test_v1_to_v2_migration_and_refund()
	await _test_16_nodes_costs_toggling_and_pride_reactions()
	await _test_r1_r2_r3_r4_r5_combat_effects()
	await _test_r6_r7_r8_economy_rarity_and_reroll()
	await _test_crown_forge_ui_interactions()

	await _cleanup()
	print("M4 CROWN MIRROR: %d checks, %d failed" % [checks, failures])
	OS.delay_msec(200)
	get_tree().quit(1 if failures > 0 else 0)


func _test_v1_to_v2_migration_and_refund() -> void:
	var helper := _make_store(base_profile + "_helper.json")
	var v1_path := base_profile + "_v1.json"
	files.append(v1_path)
	var v1_payload := {
		"version": 1,
		"will_shards": 430,
		"reality_anchors": 5,
		"levels": {
			"resolve": 4,
			"reflex": 2,
			"defiance": 1,
			"focus": 3,
			"reroll": 2,
			"first_edge": 1,
			"keepsake_slots": 2,
		},
		"unlocked_weapons": ["obsidian_pistol", "rifle"],
		"equipped_weapon": "rifle",
		"weapon_levels": {"obsidian_pistol": 2, "rifle": 3},
		"settled_runs": ["legacy-run-a", "legacy-run-b"],
		"history": {"run_count": 7, "last_depth": 3, "death_cause": "wrath"},
		"discovered_boons": ["sloth_core_gun", "wrath_core_blade"],
		"archive": {"visited_realms": [0, 2], "defeated_realms": [0], "introduced_realms": [0, 2], "reconciled": false},
		"opening_completed": true,
		"active_run": {},
	}
	_write_checksummed(helper, v1_path, v1_payload)

	var migrated := _make_store(v1_path)
	_check("v1 save loads cleanly and migrates lossless into v2",
		migrated.load_status == "loaded"
		and migrated.last_migrated_from_version == 1
		and migrated.last_migration_anchor_refund == 9)
	_check("v1 migration refunds full spent keepsake_slots anchors (Lv1=3 + Lv2=6 -> 5 + 9 = 14)",
		migrated.reality_anchors == 14 and migrated.will_shards == 430)
	_check("v1 migration moves all 6 legacy talents into their A-side mirror ranks",
		migrated.mirror_rank("resolve") == 4
		and migrated.mirror_rank("reflex") == 2
		and migrated.mirror_rank("defiance") == 1
		and migrated.mirror_rank("focus") == 3
		and migrated.mirror_rank("reroll") == 2
		and migrated.mirror_rank("first_edge") == 1)
	_check("v1 migration defaults all 8 rows to A side and preserves weapons/codex/history/runs",
		migrated.mirror_side("r1") == "A"
		and migrated.mirror_side("r8") == "A"
		and migrated.equipped_weapon == "rifle"
		and migrated.get_weapon_level("rifle") == 3
		and migrated.discovered_boons.size() == 2
		and migrated.settled_runs.size() == 2
		and int(migrated.history.run_count) == 7
		and migrated.defeated_realms == [0])
	_check("saving migrated v2 store persists version=2 without keepsake_slots and never double-refunds",
		migrated.save() and not migrated._payload().has("levels"))
	var reloaded := _make_store(v1_path)
	_check("reloading persisted v2 save keeps refunded 14 anchors without second refund",
		reloaded.load_status == "loaded"
		and reloaded.last_migrated_from_version == 0
		and reloaded.reality_anchors == 14
		and reloaded.mirror_rank("resolve") == 4
		and reloaded.mirror_rank("first_edge") == 1)

	# Version-less ultra-legacy save also migrates cleanly.
	var noversion_path := base_profile + "_noversion.json"
	files.append(noversion_path)
	var nv_payload := v1_payload.duplicate(true)
	nv_payload.erase("version")
	nv_payload.levels["keepsake_slots"] = 1
	nv_payload.levels["first_edge"] = 0
	_write_checksummed(helper, noversion_path, nv_payload)
	var nv_store := _make_store(noversion_path)
	_check("versionless legacy save migrates cleanly and refunds 1x3 anchors",
		nv_store.load_status == "loaded"
		and nv_store.reality_anchors == 8
		and nv_store.mirror_rank("defiance") == 1
		and nv_store.mirror_rank("first_edge") == 0)


func _test_16_nodes_costs_toggling_and_pride_reactions() -> void:
	var store := _make_store(base_profile + "_nodes.json")
	_check("store seeds wallet for full 16-node verification", store.settle_run("budget-all", 10000, 50))
	# Verify exact cost tables on representative rows (R1, R2, R3, R7, R8)
	_check("R1 first_edge costs 30/60/100 shards",
		store.mirror_cost("first_edge") == Vector2i(30, 0)
		and store.purchase_mirror("first_edge")
		and store.mirror_cost("first_edge") == Vector2i(60, 0)
		and store.purchase_mirror("first_edge")
		and store.mirror_cost("first_edge") == Vector2i(100, 0)
		and store.purchase_mirror("first_edge")
		and not store.purchase_mirror("first_edge"))
	_check("R3 defiance costs 50+1a / 100+2a / 150+3a",
		store.mirror_cost("defiance") == Vector2i(50, 1)
		and store.purchase_mirror("defiance")
		and store.mirror_cost("defiance") == Vector2i(100, 2)
		and store.purchase_mirror("defiance")
		and store.mirror_cost("defiance") == Vector2i(150, 3)
		and store.purchase_mirror("defiance")
		and not store.purchase_mirror("defiance"))
	_check("R3 stubborn_ember caps at rank 1 for 100+1a",
		store.mirror_cost("stubborn_ember") == Vector2i(100, 1)
		and store.purchase_mirror("stubborn_ember")
		and not store.purchase_mirror("stubborn_ember"))
	_check("R7 edict_selection and R8 reroute_authority charge +1 anchor only on rank 3",
		store.mirror_cost("edict_selection") == Vector2i(50, 0)
		and store.purchase_mirror("edict_selection")
		and store.mirror_cost("edict_selection") == Vector2i(100, 0)
		and store.purchase_mirror("edict_selection")
		and store.mirror_cost("edict_selection") == Vector2i(160, 1)
		and store.purchase_mirror("edict_selection")
		and store.mirror_cost("reroute_authority") == Vector2i(45, 0)
		and store.purchase_mirror("reroute_authority")
		and store.mirror_cost("reroute_authority") == Vector2i(95, 0)
		and store.purchase_mirror("reroute_authority")
		and store.mirror_cost("reroute_authority") == Vector2i(160, 1)
		and store.purchase_mirror("reroute_authority"))

	# Max out all remaining nodes and verify exclusivity on A/B toggle.
	for node_id in MetaProgressionStore.MIRROR_NODES:
		var guard := 0
		while store.purchase_mirror(node_id) and guard < 8:
			guard += 1
	var all_maxed := true
	for node_id in MetaProgressionStore.MIRROR_NODES:
		var max_r := int(MetaProgressionStore.MIRROR_NODES[node_id]["max_rank"])
		if store.raw_mirror_rank(node_id) != max_r:
			all_maxed = false
	_check("all 16 mirror nodes reach their exact configured max ranks", all_maxed)

	var pride_events: Array[Dictionary] = []
	store.mirror_b_first_flipped.connect(func(row_id: String, line: String):
		pride_events.append({"row": row_id, "line": line}))
	var shards_before := store.will_shards
	var anchors_before := store.reality_anchors
	_check("R1 on A: first_edge active=3, scar_resonance active=0 (stored=3)",
		store.active_node("r1") == "first_edge"
		and store.mirror_rank("first_edge") == 3
		and store.mirror_rank("scar_resonance") == 0
		and store.raw_mirror_rank("scar_resonance") == 3)
	_check("toggling R1 to B is free, flips active_node, zeros A rank, and emits first Pride reaction",
		store.toggle_mirror_side("r1")
		and store.will_shards == shards_before
		and store.reality_anchors == anchors_before
		and store.active_node("r1") == "scar_resonance"
		and store.mirror_rank("first_edge") == 0
		and store.mirror_rank("scar_resonance") == 3
		and pride_events.size() == 1
		and pride_events[0]["row"] == "r1"
		and not str(pride_events[0]["line"]).is_empty()
		and store.has_seen_mirror_b_intro("r1"))
	_check("toggling R1 A -> B a second time does not replay Pride first-time reaction",
		store.toggle_mirror_side("r1")
		and store.toggle_mirror_side("r1")
		and pride_events.size() == 1)

	var reloaded := _make_store(store.override_path)
	_check("mirror_sides, mirror_ranks, and pride_mirror_b_seen survive disk reload",
		reloaded.mirror_side("r1") == "B"
		and reloaded.mirror_rank("scar_resonance") == 3
		and reloaded.mirror_rank("first_edge") == 0
		and reloaded.has_seen_mirror_b_intro("r1"))


func _test_r1_r2_r3_r4_r5_combat_effects() -> void:
	var store := _make_store(base_profile + "_combat.json")
	store.settle_run("combat-budget", 10000, 50)
	for node_id in MetaProgressionStore.MIRROR_NODES:
		while store.purchase_mirror(node_id):
			pass
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	store.begin_run("mirror-combat-run")
	store.apply_to_player(player)

	# R1-A: Flawless Edge (+30% at full HP or with shield)
	var dummy := ENEMY_SCENE.instantiate() as Enemy
	add_child(dummy)
	dummy.global_position = Vector3(0, 0, -5)
	dummy.set_physics_process(false)
	player.boons.register_enemy(dummy)
	player.health.health = player.health.max_health
	var ctx_full := {"source": player, "target": dummy, "damage": 100.0, "body_part": Hitbox.BodyPart.BODY, "critical": true}
	player.boons.dispatch(&"hit_before", ctx_full)
	_check("R1-A Flawless Edge boosts full-HP damage by +30% (100 -> 130)", is_equal_approx(float(ctx_full.damage), 130.0))

	player.health.health = 50.0
	player.health.shield_points = 0.0
	var ctx_hurt := {"source": player, "target": dummy, "damage": 100.0, "body_part": Hitbox.BodyPart.BODY, "critical": true}
	player.boons.dispatch(&"hit_before", ctx_hurt)
	_check("R1-A Flawless Edge inactive when injured without shield (100 -> 100)", is_equal_approx(float(ctx_hurt.damage), 100.0))

	player.health.grant_shield(25.0)
	var ctx_shield := {"source": player, "target": dummy, "damage": 100.0, "body_part": Hitbox.BodyPart.BODY, "critical": true}
	player.boons.dispatch(&"hit_before", ctx_shield)
	_check("R1-A Flawless Edge active when injured but shielded (100 -> 130)", is_equal_approx(float(ctx_shield.damage), 130.0))
	player.health.break_shield()

	# R1-B: Scar Resonance (each 10% missing HP -> +8% dmg & +8% crit at rank 3)
	store.set_mirror_side("r1", "B")
	player.health.health = player.health.max_health * 0.5
	var ctx_scar := {"source": player, "target": dummy, "damage": 100.0, "body_part": Hitbox.BodyPart.BODY, "critical": true}
	player.boons.dispatch(&"hit_before", ctx_scar)
	_check("R1-B Scar Resonance at 50% missing HP adds +40% dmg and +40% crit chance",
		is_equal_approx(float(ctx_scar.damage), 140.0)
		and is_equal_approx(float(ctx_scar.get("crit_chance_add", 0.0)), 0.40))

	# R2-A vs R2-B: Resolve (+50 HP) vs Breathing Mend (32% missing HP per combat room clear)
	_check("R2-A Resolve rank 5 grants 150 max HP", is_equal_approx(player.health.max_health, 150.0))
	store.set_mirror_side("r2", "B")
	_check("switching R2 to B drops max HP back to 100 and activates Breathing Mend",
		is_equal_approx(player.health.max_health, 100.0)
		and is_equal_approx(store.breathing_mend_ratio(), 0.32))
	player.health.health = 50.0
	var healed := player.boons.apply_mirror_room_clear_mend("0:0:0")
	var healed_again := player.boons.apply_mirror_room_clear_mend("0:0:0")
	_check("R2-B Breathing Mend heals 32% of 50 missing HP (16) once per room",
		is_equal_approx(healed, 16.0)
		and is_equal_approx(player.health.health, 66.0)
		and is_equal_approx(healed_again, 0.0))

	# R3-A: Defiance (3 charges, 50% HP + 1.5s revival invulnerability)
	store.set_mirror_side("r3", "A")
	var deaths := [0]
	player.health.died.connect(func(_s): deaths[0] += 1)
	for charge in 3:
		player.health._revival_invulnerable_left = 0.0
		player.health.revival_invulnerable = false
		player.health.health = 40.0
		player.health.apply_damage(999.0, Hitbox.BodyPart.BODY, dummy)
	_check("R3-A Defiance rank 3 prevents 3 lethal hits with 50% HP + 1.5s invulnerability",
		deaths[0] == 0
		and store.defiance_used_count == 3
		and store.defiance_remaining() == 0
		and store.defiance_consumed
		and is_equal_approx(player.health.health, 50.0)
		and player.health.revival_invulnerable
		and is_equal_approx(player.health.revival_invulnerable_remaining(), 1.5))
	# Verify revival invulnerability actually blocks incoming damage.
	var blocked_dmg := player.health.apply_damage(50.0, Hitbox.BodyPart.BODY, dummy)
	_check("R3-A 1.5s revival invulnerability blocks follow-up hits", is_equal_approx(blocked_dmg, 0.0) and is_equal_approx(player.health.health, 50.0))

	# R3-B: Stubborn Ember (1 per-room 30% HP revival, resets across rooms, ignores global defiance count)
	store.set_mirror_side("r3", "B")
	store.begin_room("0:0:combat")
	player.health._revival_invulnerable_left = 0.0
	player.health.revival_invulnerable = false
	player.health.health = 40.0
	player.health.apply_damage(999.0, Hitbox.BodyPart.BODY, dummy)
	_check("R3-B Stubborn Ember revives to 30% HP without consuming global defiance charges",
		deaths[0] == 0
		and store.stubborn_ember_used_in_room
		and is_equal_approx(player.health.health, 30.0)
		and store.defiance_used_count == 3)
	# Same room second lethal kills player
	player.health._revival_invulnerable_left = 0.0
	player.health.revival_invulnerable = false
	player.health.apply_damage(999.0, Hitbox.BodyPart.BODY, dummy)
	_check("R3-B Stubborn Ember refuses second revival in the same room", player.health.is_dead() and deaths[0] == 1)
	# Cross-room resets Stubborn Ember
	player.health.health = 40.0
	store.begin_room("0:1:combat")
	player.health.apply_damage(999.0, Hitbox.BodyPart.BODY, dummy)
	_check("R3-B Stubborn Ember resets on new room entry",
		not player.health.is_dead() and is_equal_approx(player.health.health, 30.0))

	# Fresh live player for R4/R5 tests (previous player experienced a real death in R3-B).
	player.queue_free()
	await _frames(2)
	player = PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	store.apply_to_player(player)
	player.boons.register_enemy(dummy)

	# R4-A vs R4-B: Reflex (-25% CD + 1 charge) vs Unbalanced Counter (0.8s micro-slow + 2s +55% dmg)
	store.set_mirror_side("r4", "A")
	_check("R4-A Reflex rank 3 grants -25% dash CD (1.333x recharge) and +1 dash charge",
		is_equal_approx(player.stats.get_value(Stats.DASH_RECHARGE), 1.0 / 0.75)
		and player.dash.max_charges == 3)
	store.set_mirror_side("r4", "B")
	_check("switching R4 to B restores base dash charges (2) and recharge (1.0)",
		is_equal_approx(player.stats.get_value(Stats.DASH_RECHARGE), 1.0)
		and player.dash.max_charges == 2)
	var before_scale := Engine.time_scale
	player.boons._unbalanced_triggered_this_dash = false
	var triggered := player.boons.trigger_unbalanced_counter_graze()
	_check("R4-B Unbalanced Counter graze triggers 0.8s local slow, 2s +55% damage, never mutates Engine.time_scale",
		triggered
		and is_equal_approx(Engine.time_scale, before_scale)
		and is_equal_approx(player.boons.unbalanced_slow_remaining(), 0.8)
		and is_equal_approx(player.boons.unbalanced_damage_remaining(), 2.0)
		and is_equal_approx(dummy.boon_time_scale, 0.45)
		and is_equal_approx(player.stats.get_value(Stats.DAMAGE), 1.55))
	player.boons.remove_modifier(BoonManager.MIRROR_UNBALANCED_SOURCE)

	# R5-A vs R5-B: Focus (+36% weakpoint & crit multiplier) vs Emotion Confluence (+85% privileged)
	store.set_mirror_side("r1", "A")
	store.set_mirror_side("r5", "A")
	player.health.health = 50.0 # avoid R1-A full-HP bonus
	player.health.shield_points = 0.0
	var ctx_head := {"source": player, "target": dummy, "damage": 100.0, "body_part": Hitbox.BodyPart.HEAD, "critical": true}
	player.boons.dispatch(&"hit_before", ctx_head)
	_check("R5-A Focus rank 3 boosts CRIT_MULTIPLIER (+36%) and weakpoint HEAD damage (+36%)",
		is_equal_approx(player.stats.get_value(Stats.CRIT_MULTIPLIER), 1.35 * 1.36)
		and is_equal_approx(float(ctx_head.damage), 136.0))
	store.set_mirror_side("r5", "B")
	_check("R5-B Emotion Confluence rank 3 raises privileged status multiplier from 1.40x to 1.85x and clears Focus",
		is_equal_approx(player.stats.get_value(Stats.CRIT_MULTIPLIER), 1.35)
		and is_equal_approx(player.boons.privileged_status_multiplier(), 1.85))
	# Verify DualBoonManager live damage multiplication uses 1.85x when enemy has >= 2 sin statuses.
	var sloth_core: BoonData = null
	var fear_core: BoonData = null
	for card in BoonCatalog.all():
		if card.core and card.sin == BoonData.Sin.SLOTH and card.slot == BoonData.Slot.GUN:
			sloth_core = card
		elif card.core and card.sin == BoonData.Sin.FEAR and card.slot == BoonData.Slot.BLADE:
			fear_core = card
	player.boons.equip(sloth_core)
	player.boons.equip(fear_core)
	DualBoonManager.install(player.boons)
	var sloth_eff := DualBoonManager.family(player.boons, "sloth")
	var fear_eff := DualBoonManager.family(player.boons, "fear")
	if sloth_eff != null and sloth_eff.has_method("apply_latency"):
		sloth_eff.call("apply_latency", dummy)
	if fear_eff != null and fear_eff.has_method("apply_panic"):
		fear_eff.call("apply_panic", dummy, 4.0)
	var ctx_priv := {"source": player, "target": dummy, "damage": 100.0, "body_part": Hitbox.BodyPart.BODY, "critical": true}
	DualBoonManager.apply_privileged_status(&"enemy_damage_before", ctx_priv, player.boons)
	_check("DualBoonManager applies R5-B 1.85x privileged damage multiplier on 2+ sin statuses",
		bool(ctx_priv.get("privileged_applied", false)) and is_equal_approx(float(ctx_priv.damage), 185.0))

	dummy.queue_free()
	player.queue_free()
	await _frames(3)


func _test_r6_r7_r8_economy_rarity_and_reroll() -> void:
	# R6-A: Order Ration (+40/+80/+120 starting Mind Dust) via real MetaProgression + RunDirector
	var prev_meta_state := MetaProgression._payload()
	MetaProgression.reset_profile()
	MetaProgression.settle_run("m4-dir-budget", 10000, 50)
	for node_id in ["order_ration", "renunciation", "edict_selection", "twin_resonance", "reroll", "reroute_authority"]:
		while MetaProgression.purchase_mirror(node_id):
			pass
	MetaProgression.set_mirror_side("r6", "A")
	MetaProgression.set_mirror_side("r8", "A")
	RunDirector.begin_run(4401, false)
	var ks_start_dust := MetaProgression.keepsake_starting_mind_dust()
	_check("R6-A Order Ration rank 3 grants +120 starting Mind Dust on new run",
		RunDirector.mind_dust == 120 + ks_start_dust and MetaProgression.mirror_starting_mind_dust() == 120 and RunDirector.rerolls == 3 and RunDirector.door_rerolls == 0)

	# R6-B: Renunciation in BoonPicker -> permanent +25 max HP and +85 Mind Dust
	MetaProgression.set_mirror_side("r6", "B")
	RunDirector.begin_run(4402, false)
	_check("switching R6 to B zeros mirror starting Mind Dust (leaving only keepsake dust)",
		RunDirector.mind_dust == ks_start_dust and MetaProgression.mirror_starting_mind_dust() == 0)
	var stage := SLOTH_STAGE.instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	stage.run_seed = 4402
	stage.rerolls_remaining = 2
	add_child(stage)
	await _frames(3)
	MetaProgression.apply_to_player(stage.player)
	var hp_before := stage.player.health.max_health
	var dust_before := RunDirector.mind_dust
	stage.room_reward_granted.connect(func(_s, _rt, payload: Dictionary):
		RunDirector.add_mind_dust(int(payload.get("mind_dust", 0)))
		var hp_add := float(payload.get("max_health_add", 0.0))
		if hp_add > 0.0:
			RunDirector.bonus_max_health += hp_add
			stage.player.stats.set_modifier(&"run_vitality_bonus", {Stats.MAX_HEALTH: {"add": RunDirector.bonus_max_health}}))
	var sample_offers := BoonOffers.pick(stage.player.boons, RandomNumberGenerator.new(), 3)
	stage._reward_offer = sample_offers
	stage._reward_context = "clear"
	stage._build_picker("断舍离测试")
	await _frames(2)
	var picker: BoonPicker = stage.selection as BoonPicker
	_check("R6-B BoonPicker shows Renunciation skip button with +25 HP / +85 dust",
		picker != null and picker._continue.visible and picker._continue.text.contains("断舍离") and picker._continue.text.contains("25") and picker._continue.text.contains("85"))
	picker._continue.pressed.emit()
	await _frames(3)
	_check("R6-B clicking Renunciation grants +25 max HP and +85 Mind Dust and unlocks gate",
		is_equal_approx(stage.player.health.max_health, hp_before + 25.0)
		and RunDirector.mind_dust == dust_before + 85
		and stage.exit_ready)

	# R7-A & R7-B: Statistical rarity weight boost checks (deterministic RNG)
	var sample_player := stage.player
	var base_pride_rng := RandomNumberGenerator.new()
	base_pride_rng.seed = 7701
	var base_re_hits := 0
	for i in 400:
		if PrideEffect.roll_rarity(base_pride_rng, 0.0) >= BoonData.Rarity.RARE:
			base_re_hits += 1
	var boost_pride_rng := RandomNumberGenerator.new()
	boost_pride_rng.seed = 7701
	var boost_re_hits := 0
	for i in 400:
		if PrideEffect.roll_rarity(boost_pride_rng, 0.30) >= BoonData.Rarity.RARE:
			boost_re_hits += 1
	_check("R7-A Edict Selection significantly lifts Rare/Epic rate (+30% target)", boost_re_hits > base_re_hits + 70)

	# Equip 2 cores so Dual cards are eligible for R7-B test
	for card in BoonCatalog.all():
		if card.core and card.sin == BoonData.Sin.SLOTH and card.slot == BoonData.Slot.GUN:
			sample_player.boons.equip(card)
		elif card.core and card.sin == BoonData.Sin.WRATH and card.slot == BoonData.Slot.BLADE:
			sample_player.boons.equip(card)
	sample_player.boons.set_mirror_bonuses({"rare_epic_rate_bonus": 0.0, "dual_legendary_rate_bonus": 0.0})
	var rng_base_dual := RandomNumberGenerator.new()
	rng_base_dual.seed = 7702
	var base_dual_hits := 0
	for i in 300:
		for c in BoonOffers.pick(sample_player.boons, rng_base_dual, 3):
			if c.rarity == BoonData.Rarity.DUAL or c.rarity == BoonData.Rarity.LEGENDARY:
				base_dual_hits += 1
	sample_player.boons.set_mirror_bonuses({"rare_epic_rate_bonus": 0.0, "dual_legendary_rate_bonus": 0.24})
	var rng_boost_dual := RandomNumberGenerator.new()
	rng_boost_dual.seed = 7702
	var boost_dual_hits := 0
	for i in 300:
		for c in BoonOffers.pick(sample_player.boons, rng_boost_dual, 3):
			if c.rarity == BoonData.Rarity.DUAL or c.rarity == BoonData.Rarity.LEGENDARY:
				boost_dual_hits += 1
	_check("R7-B Twin Resonance significantly lifts Dual/Legendary rate (+24% target)", boost_dual_hits > base_dual_hits + 40)

	# R8-A: ResonancePicker reroll & Shop shelf reroll
	var res_picker := RESONANCE_SCENE.instantiate() as ResonancePicker
	stage.add_child(res_picker)
	var res_offers := BoonOffers.pick_resonance(sample_player.boons, RandomNumberGenerator.new(), 3)
	res_picker.setup(res_offers, sample_player.boons, "共振重抽测试", 1, 2)
	stage.rerolls_remaining = 2
	stage.attach_resonance_picker(res_picker)
	res_picker._reroll.pressed.emit()
	await _frames(2)
	_check("R8-A ResonancePicker reroll consumes 1 dice (2 -> 1)", stage.rerolls_remaining == 1 and res_picker._charges == 1)
	res_picker.dismiss_for_transition()
	await _frames(2)
	stage.queue_free()
	await _frames(3)

	# Shop shelf reroll verification
	var shop_stage := REST_STAGE.instantiate() as RealmStage
	shop_stage.rest_room = false
	shop_stage.shop_room = true
	shop_stage.run_seed = 4405
	shop_stage.rerolls_remaining = 2
	add_child(shop_stage)
	await _frames(3)
	var before_kinds := [shop_stage.shop_pedestals[0].item_kind, shop_stage.shop_pedestals[1].item_kind, shop_stage.shop_pedestals[2].item_kind]
	var shop_rerolled := shop_stage.request_shop_reroll()
	var after_kinds := [shop_stage.shop_pedestals[0].item_kind, shop_stage.shop_pedestals[1].item_kind, shop_stage.shop_pedestals[2].item_kind]
	var rebuilt := ShopPedestal.build_shop_offers(shop_stage.run_seed, shop_stage.depth, shop_stage.realm, shop_stage.room_index, shop_stage.player.boons, {"reroll_count": shop_stage.shop_reroll_count})
	var rebuilt_kinds := [int(rebuilt[0].item_kind), int(rebuilt[1].item_kind), int(rebuilt[2].item_kind)]
	_check("R8-A shop shelf reroll consumes 1 dice, increments shop_reroll_count, refreshes items, and rebuilds identically on resume",
		shop_rerolled and shop_stage.rerolls_remaining == 1 and shop_stage.shop_reroll_count == 1 and after_kinds != before_kinds and rebuilt_kinds == after_kinds)
	shop_stage.queue_free()
	await _frames(3)

	# R8-B: Reroute Authority (door rerolls, dedupe across doors, snapshot persistence)
	MetaProgression.set_mirror_side("r8", "B")
	RunDirector.begin_run(4410, false)
	RunDirector.prepare_departure(false)
	_check("R8-B Reroute Authority rank 3 starts with 3 door_rerolls and 0 card rerolls",
		RunDirector.door_rerolls == 3 and RunDirector.rerolls == 0)
	var live_stage := SLOTH_STAGE.instantiate() as RealmStage
	live_stage.campaign = true
	live_stage.skip_entry_reward = true
	live_stage.run_seed = RunDirector.run_seed
	live_stage.door_rerolls_remaining = RunDirector.door_rerolls
	live_stage.configure_exit_doors(RunDirector.exit_doors_for_current_room())
	add_child(live_stage)
	RunDirector.current_stage = live_stage
	live_stage.door_rerolled.connect(RunDirector._door_rerolled)
	await _frames(4)
	get_tree().paused = false
	live_stage._unlock_gate()
	await _frames(2)
	var door0_before := int(live_stage.exit_door_entries[0]["data"]["reward_type"])
	var door1_reward := int(live_stage.exit_door_entries[1]["data"]["reward_type"])
	# Simulate mid-room earned income after clearing combat before rerouting the door:
	# door reroll checkpoint patch MUST NOT leak mid-room earned_will into the room-start snapshot.
	var start_will_on_disk := int(MetaProgression.active_run.get("earned_will", 0))
	RunDirector.earned_will = start_will_on_disk + 45
	var rerouted := live_stage.request_reroll_exit_door(0)
	var door0_after := int(live_stage.exit_door_entries[0]["data"]["reward_type"])
	var marker0: DoorRewardMarker = live_stage.exit_door_entries[0]["marker"]
	_check("R8-B rerouting door 0 spends 1 door dice, changes reward & 3D marker, dedupes with door 1",
		rerouted
		and live_stage.door_rerolls_remaining == 2
		and RunDirector.door_rerolls == 2
		and door0_after != door0_before
		and door0_after != door1_reward
		and marker0 != null and int(marker0.reward) == door0_after)
	var snap := MetaProgression.active_run
	_check("R8-B door reroll persists updated door_rerolls, room_door_reroll_count, and pending_doors without leaking mid-room earned_will",
		int(snap.get("door_rerolls", -1)) == 2
		and int(snap.get("room_door_reroll_count", -1)) == 1
		and int(snap.pending_doors[0].get("reward_type", -1)) == door0_after
		and int(snap.get("earned_will", -1)) == start_will_on_disk)
	RunDirector.reset_run()
	if is_instance_valid(live_stage):
		live_stage.queue_free()
	MetaProgression._restore(prev_meta_state)
	await _frames(3)


func _test_crown_forge_ui_interactions() -> void:
	var store := _make_store(base_profile + "_ui.json")
	store.settle_run("ui-budget", 500, 10)
	var forge := FORGE_SCENE.instantiate() as CrownForge
	add_child(forge)
	forge.setup(store)
	await _frames(2)
	_check("CrownForge renders 8 single-side focus rows, 8 free flip toggles, and fixed detail panel",
		forge._rows.size() == 8 and forge._row_toggles.size() == 8 and is_instance_valid(forge._detail_panel))
	forge.get_active_upgrade_button("r1").pressed.emit()
	_check("CrownForge upgrade button spends shards and updates mirror rank",
		store.mirror_rank("first_edge") == 1 and store.will_shards == 470)
	(forge._row_toggles["r1"] as Button).pressed.emit()
	_check("CrownForge flip toggle switches R1 to B and lights Pride reaction banner",
		store.mirror_side("r1") == "B"
		and forge._showing_pride_reaction
		and forge._pride_tag.text.contains("R1")
		and forge._pride_label.text.contains("伤痕"))
	forge.close()
	await _frames(2)


func _make_store(path: String) -> MetaProgressionStore:
	if not files.has(path):
		files.append(path)
	var s := MetaProgressionStore.new()
	s.override_path = path
	add_child(s)
	stores.append(s)
	return s


func _write_checksummed(helper: MetaProgressionStore, path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"payload": data, "checksum": helper._checksum(data)}))
	f.close()


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _cleanup() -> void:
	for s in stores:
		if is_instance_valid(s):
			s.queue_free()
	await _frames(3)
	for path in files:
		for suffix in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
	print(("PASS " if passed else "FAIL ") + label)
